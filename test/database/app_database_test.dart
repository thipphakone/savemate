import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('Database can insert and retrieve a saving plan', () async {
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan-001',
            name: 'Daily Saving',
            frequency: 'daily',
            amountMinor: 50000,
            currencyCode: 'LAK',
            startDate: '2026-11-09',
            timezoneId: 'Asia/Vientiane',
          ),
        );

    final plans = await database.select(database.savingPlans).get();

    expect(plans, hasLength(1));
    expect(plans.first.name, 'Daily Saving');
    expect(plans.first.amountMinor, 50000);
    expect(plans.first.currencyCode, 'LAK');
  });

  test('Database enforces foreign key constraints', () async {
    expect(() async {
      await database
          .into(database.savingOccurrences)
          .insert(
            SavingOccurrencesCompanion.insert(
              id: 'occurrence-001',
              planId: 'non-existent-plan',
              scheduledDate: '2026-11-09',
              plannedAmountMinor: 50000,
              currencyCode: 'LAK',
            ),
          );
    }, throwsA(anything));
  });

  test('Database prevents duplicate saving occurrences', () async {
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan-002',
            name: 'Weekly Saving',
            frequency: 'weekly',
            amountMinor: 100000,
            currencyCode: 'LAK',
            startDate: '2026-11-09',
            timezoneId: 'Asia/Vientiane',
          ),
        );

    final occurrence = SavingOccurrencesCompanion.insert(
      id: 'occurrence-002',
      planId: 'plan-002',
      scheduledDate: '2026-11-09',
      plannedAmountMinor: 100000,
      currencyCode: 'LAK',
    );

    await database.into(database.savingOccurrences).insert(occurrence);

    expect(() async {
      await database
          .into(database.savingOccurrences)
          .insert(
            SavingOccurrencesCompanion.insert(
              id: 'occurrence-003',
              planId: 'plan-002',
              scheduledDate: '2026-11-09',
              plannedAmountMinor: 100000,
              currencyCode: 'LAK',
            ),
          );
    }, throwsA(anything));
  });
  test('Database enforces one Saving per occurrence', () async {
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan-saving-unique',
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
            id: 'occurrence-saving-unique',
            planId: 'plan-saving-unique',
            scheduledDate: '2026-11-10',
            plannedAmountMinor: 1000,
            currencyCode: 'LAK',
          ),
        );
    Future<int> insertSaving(String id) => database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: id,
            occurrenceId: 'occurrence-saving-unique',
            amountMinor: 500,
            currencyCode: 'LAK',
          ),
        );

    await insertSaving('saving-unique-1');
    expect(() => insertSaving('saving-unique-2'), throwsA(anything));
    expect(await database.select(database.savings).get(), hasLength(1));
  });
}
