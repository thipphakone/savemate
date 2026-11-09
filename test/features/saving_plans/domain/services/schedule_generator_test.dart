import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:savemate/features/saving_plans/domain/services/schedule_generator.dart';

void main() {
  const generator = ScheduleGenerator();

  group('ScheduleGenerator - Daily', () {
    test('generates daily occurrences', () {
      final result = generator.generate(
        frequency: SavingFrequency.daily,
        startDate: DateTime(2026, 11, 1),
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 3),
      );

      expect(result, [
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 2),
        DateTime(2026, 11, 3),
      ]);
    });

    test('supports daily interval', () {
      final result = generator.generate(
        frequency: SavingFrequency.daily,
        startDate: DateTime(2026, 11, 1),
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 7),
        scheduleConfig: {'interval': 3},
      );

      expect(result, [
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 4),
        DateTime(2026, 11, 7),
      ]);
    });
  });

  group('ScheduleGenerator - Weekly', () {
    test('generates occurrences on selected weekdays', () {
      final result = generator.generate(
        frequency: SavingFrequency.weekly,
        startDate: DateTime(2026, 11, 1),
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 8),
        scheduleConfig: {
          'daysOfWeek': [1, 5],
        },
      );

      expect(result, [DateTime(2026, 11, 2), DateTime(2026, 11, 6)]);
    });

    test('rejects invalid weekdays', () {
      expect(
        () => generator.generate(
          frequency: SavingFrequency.weekly,
          startDate: DateTime(2026, 11, 1),
          from: DateTime(2026, 11, 1),
          to: DateTime(2026, 11, 7),
          scheduleConfig: {
            'daysOfWeek': [0, 8],
          },
        ),
        throwsArgumentError,
      );
    });
  });

  group('ScheduleGenerator - Monthly', () {
    test('clamps day 31 to the last day of each month', () {
      final result = generator.generate(
        frequency: SavingFrequency.monthly,
        startDate: DateTime(2026, 1, 1),
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 4, 30),
        scheduleConfig: {'dayOfMonth': 31},
      );

      expect(result, [
        DateTime(2026, 1, 31),
        DateTime(2026, 2, 28),
        DateTime(2026, 3, 31),
        DateTime(2026, 4, 30),
      ]);
    });

    test('uses February 29 in leap years', () {
      final result = generator.generate(
        frequency: SavingFrequency.monthly,
        startDate: DateTime(2028, 1, 1),
        from: DateTime(2028, 1, 1),
        to: DateTime(2028, 3, 31),
        scheduleConfig: {'dayOfMonth': 31},
      );

      expect(result, [
        DateTime(2028, 1, 31),
        DateTime(2028, 2, 29),
        DateTime(2028, 3, 31),
      ]);
    });
  });

  group('ScheduleGenerator - Yearly', () {
    test('clamps February 29 in non-leap years', () {
      final result = generator.generate(
        frequency: SavingFrequency.yearly,
        startDate: DateTime(2027, 1, 1),
        from: DateTime(2027, 1, 1),
        to: DateTime(2029, 12, 31),
        scheduleConfig: {'month': 2, 'day': 29},
      );

      expect(result, [
        DateTime(2027, 2, 28),
        DateTime(2028, 2, 29),
        DateTime(2029, 2, 28),
      ]);
    });
  });

  group('ScheduleGenerator - Custom', () {
    test('generates occurrences every N days', () {
      final result = generator.generate(
        frequency: SavingFrequency.custom,
        startDate: DateTime(2026, 11, 1),
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 10),
        scheduleConfig: {'intervalDays': 3},
      );

      expect(result, [
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 4),
        DateTime(2026, 11, 7),
        DateTime(2026, 11, 10),
      ]);
    });
  });

  group('ScheduleGenerator - Date boundaries', () {
    test('does not generate before start date', () {
      final result = generator.generate(
        frequency: SavingFrequency.daily,
        startDate: DateTime(2026, 11, 5),
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 7),
      );

      expect(result, [
        DateTime(2026, 11, 5),
        DateTime(2026, 11, 6),
        DateTime(2026, 11, 7),
      ]);
    });

    test('does not generate after end date', () {
      final result = generator.generate(
        frequency: SavingFrequency.daily,
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 3),
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 7),
      );

      expect(result, [
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 2),
        DateTime(2026, 11, 3),
      ]);
    });

    test('returns empty list when ranges do not overlap', () {
      final result = generator.generate(
        frequency: SavingFrequency.daily,
        startDate: DateTime(2026, 11, 10),
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 5),
      );

      expect(result, isEmpty);
    });

    test('rejects reversed date range', () {
      expect(
        () => generator.generate(
          frequency: SavingFrequency.daily,
          startDate: DateTime(2026, 11, 1),
          from: DateTime(2026, 11, 10),
          to: DateTime(2026, 11, 1),
        ),
        throwsArgumentError,
      );
    });

    test('rejects end date before start date', () {
      expect(
        () => generator.generate(
          frequency: SavingFrequency.daily,
          startDate: DateTime(2026, 11, 10),
          endDate: DateTime(2026, 11, 1),
          from: DateTime(2026, 11, 1),
          to: DateTime(2026, 11, 30),
        ),
        throwsArgumentError,
      );
    });
  });
}
