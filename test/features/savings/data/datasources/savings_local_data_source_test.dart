import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/features/savings/data/datasources/savings_local_data_source.dart';
import 'package:savemate/features/savings/domain/errors/saving_errors.dart';

void main() {
  late AppDatabase database;
  late SavingsLocalDataSource dataSource;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    dataSource = SavingsLocalDataSource(database);
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan-001',
            name: 'Plan',
            frequency: 'daily',
            amountMinor: 1000,
            currencyCode: 'LAK',
            startDate: '2026-11-10',
            timezoneId: 'Asia/Vientiane',
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'occurrence-001',
            planId: 'plan-001',
            scheduledDate: '2026-11-10',
            plannedAmountMinor: 1000,
            currencyCode: 'LAK',
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'occurrence-002',
            planId: 'plan-001',
            scheduledDate: '2026-11-11',
            plannedAmountMinor: 1000,
            currencyCode: 'LAK',
          ),
        );
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-001',
            occurrenceId: 'occurrence-001',
            amountMinor: 1200,
            currencyCode: 'LAK',
            savedAt: Value(DateTime(2026, 11, 10, 9)),
          ),
        );
  });

  tearDown(() async => database.close());

  test(
    'creates a Saving with occurrence currency and unchanged planned amount',
    () async {
      final savedAt = DateTime(2026, 11, 11, 10).toUtc();
      final model = await dataSource.createSaving(
        id: 'saving-002',
        occurrenceId: 'occurrence-002',
        amountMinor: 500,
        savedAt: savedAt,
        createdAt: savedAt,
        updatedAt: savedAt,
      );

      final occurrence = await (database.select(
        database.savingOccurrences,
      )..where((table) => table.id.equals('occurrence-002'))).getSingle();
      expect(model.currencyCode, 'LAK');
      expect(model.amountMinor, 500);
      expect(occurrence.plannedAmountMinor, 1000);
    },
  );

  test(
    'rejects an invalid amount, missing occurrence, and duplicate',
    () async {
      final timestamp = DateTime(2026, 11, 11).toUtc();
      expect(
        () => dataSource.createSaving(
          id: 'zero',
          occurrenceId: 'occurrence-002',
          amountMinor: 0,
          savedAt: timestamp,
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
        throwsA(isA<InvalidSavingAmountException>()),
      );
      await expectLater(
        dataSource.createSaving(
          id: 'missing',
          occurrenceId: 'no-such-occurrence',
          amountMinor: 500,
          savedAt: timestamp,
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
        throwsA(isA<SavingOccurrenceNotFoundException>()),
      );
      await expectLater(
        dataSource.createSaving(
          id: 'duplicate',
          occurrenceId: 'occurrence-001',
          amountMinor: 500,
          savedAt: timestamp,
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
        throwsA(isA<SavingAlreadyExistsException>()),
      );
    },
  );

  test('rejects a Goal whose currency differs from the occurrence', () async {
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
    final timestamp = DateTime(2026, 11, 11).toUtc();

    await expectLater(
      dataSource.createSaving(
        id: 'saving-wrong-goal-currency',
        occurrenceId: 'occurrence-002',
        amountMinor: 500,
        goalId: 'goal-usd',
        savedAt: timestamp,
        createdAt: timestamp,
        updatedAt: timestamp,
      ),
      throwsA(isA<SavingGoalCurrencyMismatchException>()),
    );
    expect(await dataSource.getSavingByOccurrenceId('occurrence-002'), isNull);
  });

  test('hard delete removes only the Saving row', () async {
    expect(await dataSource.deleteSaving('saving-001'), isTrue);
    expect(await dataSource.getSavingById('saving-001'), isNull);
    expect(
      await (database.select(
        database.savingOccurrences,
      )..where((table) => table.id.equals('occurrence-001'))).getSingleOrNull(),
      isNotNull,
    );
  });

  test(
    'loads all occurrences with an optional Saving via a left join',
    () async {
      final occurrences = await dataSource.getAllOccurrences();

      expect(occurrences, hasLength(2));
      expect(occurrences.first.saving?.amountMinor, 1200);
      expect(occurrences.last.saving, isNull);
    },
  );

  test('filters occurrences by date, date range, and plan', () async {
    expect(await dataSource.getOccurrencesByDate('2026-11-10'), hasLength(1));
    expect(
      await dataSource.getOccurrencesByDateRange(
        startDate: '2026-11-10',
        endDateInclusive: '2026-11-10',
      ),
      hasLength(1),
    );
    expect(await dataSource.getOccurrencesByPlanId('plan-001'), hasLength(2));
  });

  test('loads savings by occurrence and saved-at range', () async {
    expect(
      (await dataSource.getSavingByOccurrenceId('occurrence-001'))?.id,
      'saving-001',
    );
    expect(await dataSource.getSavingById('saving-001'), isNotNull);
    expect(
      await dataSource.getSavingsByDateRange(
        start: DateTime(2026, 11, 10),
        endExclusive: DateTime(2026, 11, 11),
      ),
      hasLength(1),
    );
  });

  test('groups actual totals by currency and returns newest activities with plan context', () async {
    await (database.update(database.savingPlans)
          ..where((plan) => plan.id.equals('plan-001')))
        .write(const SavingPlansCompanion(status: Value('archived')));
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-002',
            occurrenceId: 'occurrence-002',
            amountMinor: 305,
            currencyCode: 'LAK',
            savedAt: Value(DateTime.utc(2026, 11, 12, 8)),
            note: const Value('Extra deposit'),
          ),
        );

    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'paused-plan',
            name: 'Paused plan',
            frequency: 'daily',
            amountMinor: 1000,
            currencyCode: 'LAK',
            startDate: '2026-11-11',
            timezoneId: 'Asia/Vientiane',
            status: const Value('paused'),
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'paused-occurrence',
            planId: 'paused-plan',
            scheduledDate: '2026-11-11',
            plannedAmountMinor: 1000,
            currencyCode: 'LAK',
          ),
        );
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-paused',
            occurrenceId: 'paused-occurrence',
            amountMinor: 50,
            currencyCode: 'LAK',
            savedAt: Value(DateTime.utc(2026, 11, 11, 8)),
          ),
        );

    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'usd-plan',
            name: 'USD plan',
            frequency: 'daily',
            amountMinor: 100,
            currencyCode: 'USD',
            startDate: '2026-11-09',
            timezoneId: 'America/New_York',
            status: const Value('archived'),
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'usd-occurrence',
            planId: 'usd-plan',
            scheduledDate: '2026-11-09',
            plannedAmountMinor: 100,
            currencyCode: 'USD',
          ),
        );
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-usd',
            occurrenceId: 'usd-occurrence',
            amountMinor: 999,
            currencyCode: 'USD',
            savedAt: Value(DateTime.utc(2026, 11, 9, 8)),
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'old-currency-occurrence',
            planId: 'plan-001',
            scheduledDate: '2026-11-12',
            plannedAmountMinor: 100,
            currencyCode: 'USD',
          ),
        );
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'old-currency-saving',
            occurrenceId: 'old-currency-occurrence',
            amountMinor: 71,
            currencyCode: 'USD',
            savedAt: Value(DateTime.utc(2026, 11, 10, 8)),
          ),
        );

    expect(await dataSource.getSavingTotalsByCurrency(), {
      'LAK': 1555,
      'USD': 1070,
    });

    final totalsByPlan = await dataSource.getSavingTotalsByPlan();
    final totalsByPlanAndCurrency = {
      for (final total in totalsByPlan)
        '${total.planId}:${total.currencyCode}': (
          total.amountMinor,
          total.savingCount,
        ),
    };
    expect(totalsByPlanAndCurrency, {
      'plan-001:LAK': (1505, 2),
      'plan-001:USD': (71, 1),
      'paused-plan:LAK': (50, 1),
      'usd-plan:USD': (999, 1),
    });

    await dataSource.updateSaving(
      id: 'saving-002',
      amountMinor: 405,
      note: 'Edited amount',
      goalId: null,
      updatedAt: DateTime.utc(2026, 11, 13),
    );
    final afterEdit = await dataSource.getSavingTotalsByPlan();
    expect(
      afterEdit
          .singleWhere(
            (total) =>
                total.planId == 'plan-001' && total.currencyCode == 'LAK',
          )
          .amountMinor,
      1605,
    );

    expect(
      (await dataSource.getRecentSavingActivities(limit: 10))
          .any((activity) => activity.planName == 'USD plan'),
      isTrue,
    );
    await dataSource.deleteSaving('saving-usd');
    expect(
      (await dataSource.getSavingTotalsByPlan()).any(
        (total) => total.planId == 'usd-plan',
      ),
      isFalse,
    );

    final recent = await dataSource.getRecentSavingActivities(limit: 2);
    expect(recent.map((activity) => activity.saving.id), [
      'saving-002',
      'saving-paused',
    ]);
    expect(recent.map((activity) => activity.planName), [
      'Plan',
      'Paused plan',
    ]);
    expect(recent.map((activity) => activity.occurrenceDate), [
      '2026-11-11',
      '2026-11-11',
    ]);
    expect(recent.first.saving.note, 'Edited amount');
    expect(await dataSource.getRecentSavingActivities(limit: 0), isEmpty);
  });
}
