import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/utils/currency_amount.dart';

void main() {
  group('parseMinorUnits', () {
    test('respects currencies with zero, two, and three decimal places', () {
      expect(parseMinorUnits('125', 'LAK'), 125);
      expect(parseMinorUnits('10.5', 'USD'), 1050);
      expect(parseMinorUnits('1.025', 'KWD'), 1025);
    });

    test('rejects unsupported precision and non-positive amounts', () {
      expect(parseMinorUnits('1.01', 'JPY'), isNull);
      expect(parseMinorUnits('1.001', 'USD'), isNull);
      expect(parseMinorUnits('0', 'USD'), isNull);
      expect(parseMinorUnits('-1', 'USD'), isNull);
    });
  });

  test('formats minor units using the configured currency exponent', () {
    expect(formatMinorUnits(1050, 'USD'), '10.50');
    expect(formatMinorUnits(1025, 'KWD'), '1.025');
    expect(formatMinorUnits(125, 'LAK'), '125');
  });
}
