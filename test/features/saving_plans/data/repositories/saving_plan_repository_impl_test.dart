import 'package:drift/drift.dart' show OrderingTerm;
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

    await repository.archive('plan-001');

    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(90),
    );
    final archivedPlan = await repository.getById('plan-001');
    expect(archivedPlan?.status, SavingPlanStatus.archived);
    expect(archivedPlan?.updatedAt.toUtc(), today.toUtc());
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
}
