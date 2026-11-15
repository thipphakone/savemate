import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/features/savings/data/datasources/savings_local_data_source.dart';
import 'package:savemate/features/savings/data/repositories/saving_occurrence_repository_impl.dart';
import 'package:savemate/features/savings/data/repositories/saving_repository_impl.dart';
import 'package:savemate/features/saving_plans/data/datasources/saving_plan_local_datasource.dart';
import 'package:savemate/features/saving_plans/data/repositories/saving_plan_repository_impl.dart';
import 'package:savemate/features/savings/domain/entities/saving.dart'
    as domain;
import 'package:savemate/features/savings/domain/errors/saving_errors.dart';
import 'package:savemate/features/savings/domain/services/occurrence_status_calculator.dart';

void main() {
  late AppDatabase database;
  late SavingRepositoryImpl repository;
  late DateTime now;

  Future<void> insertPlanAndOccurrence({
    required String planId,
    required String occurrenceId,
    required String scheduledDate,
    required String status,
  }) async {
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: planId,
            name: planId,
            frequency: 'daily',
            amountMinor: 1000,
            currencyCode: 'LAK',
            startDate: scheduledDate,
            timezoneId: 'Asia/Vientiane',
            status: Value(status),
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: occurrenceId,
            planId: planId,
            scheduledDate: scheduledDate,
            plannedAmountMinor: 1000,
            currencyCode: 'LAK',
          ),
        );
  }

  setUp(() async {
    now = DateTime(2026, 11, 12, 9);
    database = AppDatabase.forTesting(NativeDatabase.memory());
    repository = SavingRepositoryImpl(
      SavingsLocalDataSource(database),
      now: () => now,
    );
    await insertPlanAndOccurrence(
      planId: 'active-plan',
      occurrenceId: 'late-occurrence',
      scheduledDate: '2026-11-10',
      status: 'active',
    );
  });

  tearDown(() async => database.close());

  test(
    'records a late Saving with current saved_at and inherited currency',
    () async {
      final saving = await repository.create(
        occurrenceId: 'late-occurrence',
        amountMinor: 1500,
        note: 'Late deposit',
      );

      expect(saving.savedAt, now.toUtc());
      expect(saving.currencyCode, 'LAK');
      expect(saving.amountMinor, 1500);
      expect(saving.note, 'Late deposit');
      final occurrences = SavingOccurrenceRepositoryImpl(
        SavingsLocalDataSource(database),
        now: () => now,
      );
      expect(
        await occurrences.getByStatus(OccurrenceStatus.saved),
        hasLength(1),
      );
      final occurrence = await (database.select(
        database.savingOccurrences,
      )..where((table) => table.id.equals('late-occurrence'))).getSingle();
      expect(occurrence.scheduledDate, '2026-11-10');
      expect(occurrence.plannedAmountMinor, 1000);
    },
  );

  test(
    'exposes currency totals and recent activity through the repository',
    () async {
      await repository.create(
        occurrenceId: 'late-occurrence',
        amountMinor: 1250,
        note: 'Repository query',
      );

      expect(await repository.getTotalsByCurrency(), {'LAK': 1250});
      final planTotals = await repository.getTotalsByPlan();
      expect(planTotals, hasLength(1));
      expect(planTotals.single.planId, 'active-plan');
      expect(planTotals.single.amountMinor, 1250);
      expect(planTotals.single.savingCount, 1);
      final recent = await repository.getRecentActivities(limit: 1);
      expect(recent, hasLength(1));
      expect(recent.single.saving.amountMinor, 1250);
      expect(recent.single.planId, 'active-plan');
      expect(recent.single.planName, 'active-plan');
      expect(recent.single.occurrenceDate, '2026-11-10');
      expect(recent.single.saving.note, 'Repository query');
    },
  );

  test('allows recording against existing occurrences for paused and archived plans', () async {
    await insertPlanAndOccurrence(
      planId: 'paused-plan',
      occurrenceId: 'paused-occurrence',
      scheduledDate: '2026-11-11',
      status: 'paused',
    );
    await insertPlanAndOccurrence(
      planId: 'archived-plan',
      occurrenceId: 'archived-occurrence',
      scheduledDate: '2026-11-12',
      status: 'active',
    );

    await SavingPlanRepositoryImpl(
      SavingPlanLocalDataSource(database),
      now: () => now,
    ).archive('archived-plan');

    await repository.create(occurrenceId: 'paused-occurrence', amountMinor: 1);
    await repository.create(
      occurrenceId: 'archived-occurrence',
      amountMinor: 1,
    );

    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(3),
    );
    expect(await database.select(database.savings).get(), hasLength(2));
    expect(
      (await (database.select(
        database.savingPlans,
      )..where((plan) => plan.id.equals('archived-plan'))).getSingle()).status,
      'archived',
    );
  });

  test(
    'rejects non-positive amount, missing occurrence, and duplicate record',
    () async {
      await expectLater(
        repository.create(occurrenceId: 'late-occurrence', amountMinor: 0),
        throwsA(isA<InvalidSavingAmountException>()),
      );
      await expectLater(
        repository.create(occurrenceId: 'missing', amountMinor: 10),
        throwsA(isA<SavingOccurrenceNotFoundException>()),
      );

      await repository.create(occurrenceId: 'late-occurrence', amountMinor: 10);
      await expectLater(
        repository.create(occurrenceId: 'late-occurrence', amountMinor: 20),
        throwsA(isA<SavingAlreadyExistsException>()),
      );
    },
  );

  test('requires a linked Goal currency to match the occurrence', () async {
    await database
        .into(database.goals)
        .insert(
          GoalsCompanion.insert(
            id: 'goal-lak',
            name: 'LAK goal',
            targetAmountMinor: 1000,
            currencyCode: 'LAK',
          ),
        );
    final saving = await repository.create(
      occurrenceId: 'late-occurrence',
      amountMinor: 10,
      goalId: 'goal-lak',
    );
    expect(saving.goalId, 'goal-lak');

    await database
        .into(database.goals)
        .insert(
          GoalsCompanion.insert(
            id: 'goal-usd',
            name: 'USD goal',
            targetAmountMinor: 1000,
            currencyCode: 'USD',
          ),
        );
    await insertPlanAndOccurrence(
      planId: 'goal-mismatch-plan',
      occurrenceId: 'goal-mismatch-occurrence',
      scheduledDate: '2026-11-11',
      status: 'active',
    );
    await expectLater(
      repository.create(
        occurrenceId: 'goal-mismatch-occurrence',
        amountMinor: 10,
        goalId: 'goal-usd',
      ),
      throwsA(isA<SavingGoalCurrencyMismatchException>()),
    );
  });
  test(
    'edits amount, note, and goal while preserving occurrence and currency',
    () async {
      await database
          .into(database.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'edit-goal',
              name: 'Edit goal',
              targetAmountMinor: 1000,
              currencyCode: 'LAK',
            ),
          );
      final created = await repository.create(
        occurrenceId: 'late-occurrence',
        amountMinor: 500,
        note: 'Before edit',
      );
      now = DateTime(2026, 11, 13, 10);

      final updated = await repository.update(
        id: created.id,
        amountMinor: 1500,
        note: 'After edit',
        goalId: 'edit-goal',
      );
      expect(updated.amountMinor, 1500);
      expect(updated.note, 'After edit');
      expect(updated.goalId, 'edit-goal');
      expect(updated.occurrenceId, created.occurrenceId);
      expect(updated.currencyCode, created.currencyCode);
      expect(updated.savedAt, created.savedAt);
      expect(updated.createdAt, created.createdAt);
      expect(updated.updatedAt, now.toUtc());

      final cleared = await repository.update(
        id: created.id,
        amountMinor: 250,
        note: null,
        goalId: null,
      );
      expect(cleared.note, isNull);
      expect(cleared.goalId, isNull);
    },
  );

  test(
    'rejects invalid edits and keeps the existing Saving unchanged',
    () async {
      await database
          .into(database.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'wrong-edit-goal',
              name: 'Wrong currency',
              targetAmountMinor: 1000,
              currencyCode: 'USD',
            ),
          );
      final created = await repository.create(
        occurrenceId: 'late-occurrence',
        amountMinor: 500,
        note: 'Original',
      );
      await expectLater(
        repository.update(
          id: created.id,
          amountMinor: 0,
          note: 'Invalid amount',
          goalId: null,
        ),
        throwsA(isA<InvalidSavingAmountException>()),
      );
      await expectLater(
        repository.update(
          id: created.id,
          amountMinor: 700,
          note: 'Invalid goal',
          goalId: 'wrong-edit-goal',
        ),
        throwsA(isA<SavingGoalCurrencyMismatchException>()),
      );
      final unchanged = await repository.getById(created.id);
      expect(unchanged?.amountMinor, 500);
      expect(unchanged?.note, 'Original');
      expect(unchanged?.goalId, isNull);
    },
  );

  test(
    'deleting a Saving preserves occurrence and status follows the deadline',
    () async {
      await insertPlanAndOccurrence(
        planId: 'today-plan',
        occurrenceId: 'today-occurrence',
        scheduledDate: '2026-11-12',
        status: 'active',
      );
      now = DateTime(2026, 11, 12, 12);
      final saving = await repository.create(
        occurrenceId: 'today-occurrence',
        amountMinor: 100,
      );
      expect(await repository.delete(saving.id), isTrue);

      final occurrences = SavingOccurrenceRepositoryImpl(
        SavingsLocalDataSource(database),
        now: () => now,
      );
      expect(
        (await occurrences.getByStatus(OccurrenceStatus.pending))
            .map((item) => item.id),
        contains('today-occurrence'),
      );

      now = DateTime(2026, 11, 13);
      expect(
        (await occurrences.getByStatus(OccurrenceStatus.missed))
            .map((item) => item.id),
        contains('today-occurrence'),
      );
      expect(
        await (database.select(database.savingOccurrences)
              ..where((table) => table.id.equals('today-occurrence')))
            .getSingleOrNull(),
        isNotNull,
      );
    },
  );
  test('concurrent duplicate attempts create exactly one Saving', () async {
    Future<Object> attempt() async {
      try {
        return await repository.create(
          occurrenceId: 'late-occurrence',
          amountMinor: 10,
        );
      } on Object catch (error) {
        return error;
      }
    }

    final results = await Future.wait<Object>([attempt(), attempt()]);
    expect(results.whereType<domain.Saving>().length, 1);
    expect(results.whereType<SavingAlreadyExistsException>().length, 1);
    expect(await database.select(database.savings).get(), hasLength(1));
  });
}
