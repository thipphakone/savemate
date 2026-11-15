import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/savings/domain/entities/saving.dart';
import 'package:savemate/features/savings/domain/entities/saving_occurrence.dart';
import 'package:savemate/features/savings/domain/services/occurrence_status_calculator.dart';

void main() {
  const calculator = OccurrenceStatusCalculator();
  final createdAt = DateTime(2026, 11, 10);

  SavingOccurrence occurrence({Saving? saving, String date = '2026-11-10'}) =>
      SavingOccurrence(
        id: 'occurrence-001',
        planId: 'plan-001',
        scheduledDate: date,
        plannedAmountMinor: 50000,
        currencyCode: 'LAK',
        createdAt: createdAt,
        saving: saving,
      );

  test('a saving makes the occurrence saved even after its deadline', () {
    final saved = Saving(
      id: 'saving-001',
      occurrenceId: 'occurrence-001',
      amountMinor: 1,
      currencyCode: 'LAK',
      savedAt: DateTime(2026, 11, 12),
      createdAt: DateTime(2026, 11, 12),
      updatedAt: DateTime(2026, 11, 12),
    );

    expect(
      calculator.calculate(
        occurrence: occurrence(saving: saved),
        now: DateTime(2026, 11, 13),
      ),
      OccurrenceStatus.saved,
    );
  });

  test('remains pending throughout its scheduled local calendar day', () {
    for (final time in [
      DateTime(2026, 11, 10),
      DateTime(2026, 11, 10, 12),
      DateTime(2026, 11, 10, 23, 59, 59, 999),
    ]) {
      expect(
        calculator.calculate(occurrence: occurrence(), now: time),
        OccurrenceStatus.pending,
      );
    }
  });

  test('future occurrences remain pending before their scheduled day', () {
    expect(
      calculator.calculate(
        occurrence: occurrence(date: '2026-11-11'),
        now: DateTime(2026, 11, 10, 23, 59),
      ),
      OccurrenceStatus.pending,
    );
  });
  test('becomes missed exactly at the next local calendar day start', () {
    expect(
      calculator.calculate(
        occurrence: occurrence(),
        now: DateTime(2026, 11, 11),
      ),
      OccurrenceStatus.missed,
    );
  });

  test('deleting a saving allows status to be derived from the deadline', () {
    final saved = Saving(
      id: 'saving-001',
      occurrenceId: 'occurrence-001',
      amountMinor: 50000,
      currencyCode: 'LAK',
      savedAt: DateTime(2026, 11, 10, 10),
      createdAt: DateTime(2026, 11, 10, 10),
      updatedAt: DateTime(2026, 11, 10, 10),
    );

    expect(
      calculator.calculate(
        occurrence: occurrence(saving: saved),
        now: DateTime(2026, 11, 10, 18),
      ),
      OccurrenceStatus.saved,
    );
    expect(
      calculator.calculate(
        occurrence: occurrence(),
        now: DateTime(2026, 11, 10, 18),
      ),
      OccurrenceStatus.pending,
    );
    expect(
      calculator.calculate(
        occurrence: occurrence(),
        now: DateTime(2026, 11, 12),
      ),
      OccurrenceStatus.missed,
    );
  });

  test('rejects an invalid scheduled date', () {
    expect(
      () => calculator.calculate(
        occurrence: occurrence(date: '2026-02-30'),
        now: DateTime(2026, 3, 1),
      ),
      throwsFormatException,
    );
  });

  test('saving amount must be positive and currency code well formed', () {
    Saving createSaving({int amountMinor = 1, String currencyCode = 'LAK'}) =>
        Saving(
          id: 'saving-001',
          occurrenceId: 'occurrence-001',
          amountMinor: amountMinor,
          currencyCode: currencyCode,
          savedAt: createdAt,
          createdAt: createdAt,
          updatedAt: createdAt,
        );

    expect(() => createSaving(amountMinor: 0), throwsArgumentError);
    expect(() => createSaving(amountMinor: -1), throwsArgumentError);
    expect(() => createSaving(currencyCode: 'lak'), throwsArgumentError);
  });
  test('uses the simulated 23-hour spring-forward local day boundary', () {
    final deadline = DateTime.utc(2026, 3, 9, 7);
    final dstCalculator = OccurrenceStatusCalculator.withNextLocalDayStart(
      (_) => deadline,
    );
    final dstOccurrence = occurrence(date: '2026-03-08');

    expect(
      dstCalculator.calculate(
        occurrence: dstOccurrence,
        now: deadline.subtract(const Duration(microseconds: 1)),
      ),
      OccurrenceStatus.pending,
    );
    expect(
      dstCalculator.calculate(occurrence: dstOccurrence, now: deadline),
      OccurrenceStatus.missed,
    );
  });

  test('uses the simulated 25-hour fall-back local day boundary', () {
    final deadline = DateTime.utc(2026, 11, 2, 8);
    final dstCalculator = OccurrenceStatusCalculator.withNextLocalDayStart(
      (_) => deadline,
    );
    final dstOccurrence = occurrence(date: '2026-11-01');

    expect(
      dstCalculator.calculate(
        occurrence: dstOccurrence,
        now: deadline.subtract(const Duration(microseconds: 1)),
      ),
      OccurrenceStatus.pending,
    );
    expect(
      dstCalculator.calculate(occurrence: dstOccurrence, now: deadline),
      OccurrenceStatus.missed,
    );
  });

  test('recomputes status when the device timezone boundary changes', () {
    final dstOccurrence = occurrence(date: '2026-11-10');
    final now = DateTime.utc(2026, 11, 11, 2);
    final easternDevice = OccurrenceStatusCalculator.withNextLocalDayStart(
      (_) => DateTime.utc(2026, 11, 10, 17),
    );
    final westernDevice = OccurrenceStatusCalculator.withNextLocalDayStart(
      (_) => DateTime.utc(2026, 11, 11, 8),
    );

    expect(
      easternDevice.calculate(occurrence: dstOccurrence, now: now),
      OccurrenceStatus.missed,
    );
    expect(
      westernDevice.calculate(occurrence: dstOccurrence, now: now),
      OccurrenceStatus.pending,
    );
  });
}
