import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart' hide SavingPlan;
import 'package:savemate/features/saving_plans/data/datasources/saving_plan_local_datasource.dart';
import 'package:savemate/features/saving_plans/data/repositories/saving_plan_repository_impl.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';

void main() {
  late AppDatabase database;
  late SavingPlanRepositoryImpl repository;
  var today = DateTime(2026, 11, 10);

  setUp(() {
    today = DateTime(2026, 11, 10);
    database = AppDatabase.forTesting(NativeDatabase.memory());
    repository = SavingPlanRepositoryImpl(
      SavingPlanLocalDataSource(database),
      now: () => today,
    );
  });

  tearDown(() async {
    await database.close();
  });

  SavingPlan plan({
    String? endDate,
    SavingFrequency frequency = SavingFrequency.daily,
    int amountMinor = 50000,
    String currencyCode = 'LAK',
    Map<String, Object?>? scheduleConfig,
    SavingPlanStatus status = SavingPlanStatus.active,
  }) => SavingPlan(
    id: 'plan-001',
    name: 'Daily Saving',
    frequency: frequency,
    amountMinor: amountMinor,
    currencyCode: currencyCode,
    startDate: '2026-11-10',
    endDate: endDate,
    scheduleConfig: scheduleConfig,
    timezoneId: 'Asia/Vientiane',
    status: status,
    createdAt: today,
    updatedAt: today,
  );

  test('creates occurrences for a 90-calendar-day rolling window', () async {
    await repository.create(plan());

    final occurrences = await (database.select(
      database.savingOccurrences,
    )..orderBy([(row) => OrderingTerm.asc(row.scheduledDate)])).get();

    expect(occurrences, hasLength(90));
    expect(occurrences.first.scheduledDate, '2026-11-10');
    expect(occurrences.last.scheduledDate, '2027-02-07');
    expect(occurrences.every((row) => row.plannedAmountMinor == 50000), isTrue);
    expect(occurrences.every((row) => row.currencyCode == 'LAK'), isTrue);
  });

  test('includes the plan end date and creates no later occurrences', () async {
    await repository.create(plan(endDate: '2026-11-12'));

    final occurrences = await database.select(database.savingOccurrences).get();

    expect(occurrences.map((row) => row.scheduledDate).toSet(), {
      '2026-11-10',
      '2026-11-11',
      '2026-11-12',
    });
  });

  test('refreshes the rolling window idempotently as time advances', () async {
    await repository.create(plan());
    today = DateTime(2027, 1, 9);

    await repository.refreshUpcomingOccurrences(timezoneId: 'Asia/Bangkok');
    await repository.refreshUpcomingOccurrences(timezoneId: 'Asia/Bangkok');

    final occurrences = await (database.select(
      database.savingOccurrences,
    )..orderBy([(row) => OrderingTerm.asc(row.scheduledDate)])).get();

    expect(occurrences, hasLength(150));
    expect(occurrences.first.scheduledDate, '2026-11-10');
    expect(occurrences.last.scheduledDate, '2027-04-08');
    expect(
      occurrences.map((row) => row.scheduledDate).toSet(),
      hasLength(occurrences.length),
    );
    expect((await repository.getById('plan-001'))?.timezoneId, 'Asia/Bangkok');
  });

  test('rolls back the plan insert if occurrence insertion fails', () async {
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan-001',
            name: 'Existing plan',
            frequency: 'daily',
            amountMinor: 1,
            currencyCode: 'LAK',
            startDate: '2026-11-10',
            timezoneId: 'Asia/Vientiane',
          ),
        );

    await expectLater(repository.create(plan()), throwsA(anything));

    final plans = await database.select(database.savingPlans).get();
    final occurrences = await database.select(database.savingOccurrences).get();
    expect(plans, hasLength(1));
    expect(plans.single.name, 'Existing plan');
    expect(occurrences, isEmpty);
  });

  test('updates only future unsaved occurrences in one operation', () async {
    await repository.create(plan());
    final futureSavedOccurrence = await (database.select(
      database.savingOccurrences,
    )..where((row) => row.scheduledDate.equals('2026-11-12'))).getSingle();
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-001',
            occurrenceId: futureSavedOccurrence.id,
            amountMinor: 40000,
            currencyCode: 'LAK',
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'historical-occurrence',
            planId: 'plan-001',
            scheduledDate: '2026-11-09',
            plannedAmountMinor: 123,
            currencyCode: 'LAK',
          ),
        );

    await repository.update(
      plan(
        frequency: SavingFrequency.weekly,
        amountMinor: 75000,
        currencyCode: 'USD',
        scheduleConfig: {
          'daysOfWeek': [1],
        },
      ),
    );

    final occurrences = await database.select(database.savingOccurrences).get();
    final byDate = {for (final row in occurrences) row.scheduledDate: row};

    expect(byDate['2026-11-09']?.plannedAmountMinor, 123);
    expect(byDate['2026-11-11'], isNull);
    expect(byDate['2026-11-12']?.plannedAmountMinor, 50000);
    expect(byDate['2026-11-12']?.currencyCode, 'LAK');
    expect(byDate['2026-11-16']?.plannedAmountMinor, 75000);
    expect(byDate['2026-11-16']?.currencyCode, 'USD');
    expect(await database.select(database.savings).get(), hasLength(1));
  });

  test('archiving preserves all generated occurrences', () async {
    await repository.create(plan());
    final occurrencesBefore = await database
        .select(database.savingOccurrences)
        .get();

    await repository.archive('plan-001');

    final persistedPlan = await (database.select(
      database.savingPlans,
    )..where((row) => row.id.equals('plan-001'))).getSingle();
    expect(persistedPlan.status, 'archived');
    expect(persistedPlan.statusBeforeArchive, 'active');
    expect(
      await database.select(database.savingOccurrences).get(),
      occurrencesBefore,
    );
    final archivedPlan = await repository.getById('plan-001');
    expect(archivedPlan?.status, SavingPlanStatus.archived);
    expect(archivedPlan?.updatedAt.toUtc(), today.toUtc());
    expect(await repository.getAll(), isEmpty);
    expect(
      (await repository.getAll(includeArchived: true)).map((plan) => plan.id),
      ['plan-001'],
    );
  });

  test(
    'pause preserves occurrences and resume fills the current window',
    () async {
      await repository.create(plan());
      await repository.pause('plan-001');
      today = DateTime(2027, 2, 8);

      await repository.refreshUpcomingOccurrences(timezoneId: 'Asia/Bangkok');
      expect(
        await database.select(database.savingOccurrences).get(),
        hasLength(90),
      );

      await repository.resume('plan-001', timezoneId: 'Asia/Bangkok');

      final occurrences = await database
          .select(database.savingOccurrences)
          .get();
      expect(occurrences, hasLength(180));
      expect(
        (await repository.getById('plan-001'))?.status,
        SavingPlanStatus.active,
      );
      expect(
        (await repository.getById('plan-001'))?.timezoneId,
        'Asia/Bangkok',
      );
    },
  );

  test(
    'restores an archived Paused Plan without generating occurrences',
    () async {
      await repository.create(plan());
      await repository.pause('plan-001');
      await repository.archive('plan-001');
      final occurrencesBefore = await database
          .select(database.savingOccurrences)
          .get();
      today = DateTime(2027, 2, 8);

      await repository.restore('plan-001', timezoneId: 'Asia/Bangkok');

      final restored = await repository.getById('plan-001');
      expect(restored?.status, SavingPlanStatus.paused);
      expect(restored?.statusBeforeArchive, isNull);
      expect(
        await database.select(database.savingOccurrences).get(),
        occurrencesBefore,
      );
    },
  );

  test(
    'restores an archived Active Plan and fills only missing dates',
    () async {
      await repository.create(plan());
      final savedOccurrence = await (database.select(
        database.savingOccurrences,
      )..where((row) => row.scheduledDate.equals('2026-11-11'))).getSingle();
      await database
          .into(database.savings)
          .insert(
            SavingsCompanion.insert(
              id: 'saved-before-archive',
              occurrenceId: savedOccurrence.id,
              amountMinor: 123,
              currencyCode: 'LAK',
            ),
          );
      await repository.archive('plan-001');
      today = DateTime(2026, 11, 12);
      await repository.refreshUpcomingOccurrences(timezoneId: 'Asia/Bangkok');
      expect(
        await database.select(database.savingOccurrences).get(),
        hasLength(90),
      );

      await repository.restore('plan-001', timezoneId: 'Asia/Bangkok');

      final restored = await repository.getById('plan-001');
      final occurrences = await database
          .select(database.savingOccurrences)
          .get();
      expect(restored?.status, SavingPlanStatus.active);
      expect(restored?.statusBeforeArchive, isNull);
      expect(occurrences, hasLength(92));
      expect(
        occurrences.map((occurrence) => occurrence.scheduledDate).toSet(),
        hasLength(occurrences.length),
      );
      expect(
        (await database.select(database.savings).get()).single.amountMinor,
        123,
      );
    },
  );

  test('restores legacy Archived Plans as Paused', () async {
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'legacy-plan',
            name: 'Legacy archive',
            frequency: 'daily',
            amountMinor: 1000,
            currencyCode: 'LAK',
            startDate: '2026-11-10',
            timezoneId: 'Asia/Vientiane',
            status: const Value('archived'),
          ),
        );

    await repository.restore('legacy-plan', timezoneId: 'Asia/Bangkok');

    final restored = await repository.getById('legacy-plan');
    expect(restored?.status, SavingPlanStatus.paused);
    expect(restored?.statusBeforeArchive, isNull);
    expect(await database.select(database.savingOccurrences).get(), isEmpty);
  });

  test(
    'preserves restore status across closing and reopening the database',
    () async {
      final previousWarningSetting =
          driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final directory = await Directory.systemTemp.createTemp(
        'savemate-restore-status-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}save_mate.db',
      );
      var durableDatabase = AppDatabase.forTesting(NativeDatabase(file));
      var durableRepository = SavingPlanRepositoryImpl(
        SavingPlanLocalDataSource(durableDatabase),
        now: () => today,
      );
      try {
        final durablePlan = plan(status: SavingPlanStatus.paused);
        await durableRepository.create(durablePlan);
        await durableRepository.archive(durablePlan.id);
        await durableDatabase.close();

        durableDatabase = AppDatabase.forTesting(NativeDatabase(file));
        durableRepository = SavingPlanRepositoryImpl(
          SavingPlanLocalDataSource(durableDatabase),
          now: () => today,
        );
        expect(
          (await durableRepository.getById(durablePlan.id))
              ?.statusBeforeArchive,
          SavingPlanStatus.paused,
        );

        await durableRepository.restore(
          durablePlan.id,
          timezoneId: 'Asia/Bangkok',
        );
        expect(
          (await durableRepository.getById(durablePlan.id))?.status,
          SavingPlanStatus.paused,
        );
      } finally {
        await durableDatabase.close();
        await directory.delete(recursive: true);
        driftRuntimeOptions.dontWarnAboutMultipleDatabases =
            previousWarningSetting;
      }
    },
  );
}
