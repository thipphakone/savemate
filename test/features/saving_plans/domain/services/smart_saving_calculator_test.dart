import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/saving_plans/domain/services/smart_saving_calculator.dart';

void main() {
  const calculator = SmartSavingCalculator();

  test('allocates exact minor-unit total deterministically', () {
    final dates = [
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 2),
      DateTime(2026, 1, 3),
    ];

    final first = calculator.allocate(targetAmountMinor: 100, dates: dates);
    final second = calculator.allocate(targetAmountMinor: 100, dates: dates);

    expect(first, [34, 33, 33]);
    expect(first, second);
    expect(first.reduce((a, b) => a + b), 100);
  });

  test(
    'rejects empty schedules and targets too small for positive entries',
    () {
      expect(
        () => calculator.allocate(targetAmountMinor: 1, dates: const []),
        throwsArgumentError,
      );
      expect(
        () => calculator.allocate(
          targetAmountMinor: 2,
          dates: [
            DateTime(2026, 1, 1),
            DateTime(2026, 1, 2),
            DateTime(2026, 1, 3),
          ],
        ),
        throwsArgumentError,
      );
    },
  );
}
