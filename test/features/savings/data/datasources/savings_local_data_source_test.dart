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
}
