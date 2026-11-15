import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/utils/currency_amount.dart';

void main() {
  group('parseMinorUnits', () {
    test('respects currencies with zero, two, and three decimal places', () {
      expect(parseMinorUnits('125', 'LAK'), 125);
      expect(parseMinorUnits('1.234,50', 'USD'), 123450);
      expect(parseMinorUnits('10,5', 'USD'), 1050);
      expect(parseMinorUnits('10.5', 'USD'), 1050);
      expect(parseMinorUnits('1,025', 'KWD'), 1025);
    });

    test('rejects unsupported precision and non-positive amounts', () {
      expect(parseMinorUnits('1.01', 'JPY'), isNull);
      expect(parseMinorUnits('1.001,000', 'USD'), isNull);
      expect(parseMinorUnits('12.34,5', 'USD'), isNull);
      expect(parseMinorUnits('1,234.50', 'USD'), isNull);
      expect(parseMinorUnits('0', 'USD'), isNull);
      expect(parseMinorUnits('-1', 'USD'), isNull);
    });
  });

  test('formats grouped amounts with currency-specific precision', () {
    expect(formatMinorUnits(1000, 'LAK'), '1.000');
    expect(formatMinorUnits(10000, 'LAK'), '10.000');
    expect(formatMinorUnits(1000000, 'LAK'), '1.000.000');
    expect(formatMinorUnits(1234567, 'LAK'), '1.234.567');
    expect(formatMinorUnits(0, 'THB'), '0,00');
    expect(formatMinorUnits(123450, 'THB'), '1.234,50');
    expect(formatMinorUnits(123450, 'USD'), '1.234,50');
    expect(formatMinorUnits(1000, 'JPY'), '1.000');
    expect(formatMinorUnits(1234567, 'KWD'), '1.234,567');
    expect(formatMinorUnits(1, 'USD'), '0,01');
    expect(formatMinorUnits(-123450, 'USD'), '-1.234,50');
    expect(
      formatMinorUnits(9223372036854775807, 'USD'),
      '92.233.720.368.547.758,07',
    );
  });

  test('parse and format preserve integer minor units', () {
    for (final (amount, currency) in [
      (123456789, 'LAK'),
      (123450, 'THB'),
      (1234567, 'KWD'),
    ]) {
      expect(
        parseMinorUnits(formatMinorUnits(amount, currency), currency),
        amount,
      );
    }
  });
}
