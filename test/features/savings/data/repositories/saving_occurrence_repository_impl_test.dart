import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/features/savings/data/datasources/savings_local_data_source.dart';
import 'package:savemate/features/savings/data/repositories/saving_occurrence_repository_impl.dart';
import 'package:savemate/features/savings/domain/services/occurrence_status_calculator.dart';

void main() {
  late AppDatabase database;
  late SavingOccurrenceRepositoryImpl repository;
  var now = DateTime(2026, 11, 10, 12);

  setUp(() async {
    now = DateTime(2026, 11, 10, 12);
    database = AppDatabase.forTesting(NativeDatabase.memory());
    repository = SavingOccurrenceRepositoryImpl(
      SavingsLocalDataSource(database),
      now: () => now,
    );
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
    for (final date in ['2026-11-10', '2026-11-11', '2026-11-12']) {
      await database
          .into(database.savingOccurrences)
          .insert(
            SavingOccurrencesCompanion.insert(
              id: 'occurrence-$date',
              planId: 'plan-001',
              scheduledDate: date,
              plannedAmountMinor: 1000,
              currencyCode: 'LAK',
            ),
          );
    }
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-001',
            occurrenceId: 'occurrence-2026-11-10',
            amountMinor: 500,
            currencyCode: 'LAK',
            savedAt: Value(DateTime(2026, 11, 10, 10)),
          ),
        );
  });

  tearDown(() async => database.close());

  test('reads all, date, range, and plan occurrence queries', () async {
    expect(await repository.getAll(), hasLength(3));
    expect(await repository.getByDate('2026-11-11'), hasLength(1));
    expect(
      await repository.getByDateRange(
        startDate: '2026-11-10',
        endDateInclusive: '2026-11-11',
      ),
      hasLength(2),
    );
    expect(await repository.getByPlanId('plan-001'), hasLength(3));
  });

  test('filters saved, pending, and missed from current local time', () async {
    now = DateTime(2026, 11, 11);
    expect(
      (await repository.getByStatus(OccurrenceStatus.saved)).map((e) => e.id),
      ['occurrence-2026-11-10'],
    );
    expect(
      (await repository.getByStatus(OccurrenceStatus.pending)).map((e) => e.id),
      ['occurrence-2026-11-11', 'occurrence-2026-11-12'],
    );

    now = DateTime(2026, 11, 12);
    expect(
      (await repository.getByStatus(OccurrenceStatus.missed)).map((e) => e.id),
      ['occurrence-2026-11-11'],
    );
  });
}
