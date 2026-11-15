/// Currency exponents used by amount parsing and display formatting.
const currencyExponents = <String, int>{
  'LAK': 0,
  'USD': 2,
  'THB': 2,
  'JPY': 0,
  'KWD': 3,
};

/// Parses an amount using SaveMate's `1.234,56` display convention.
///
/// Ungrouped input is accepted. Legacy decimal-dot input such as `12.50`
/// remains accepted when it cannot be mistaken for a valid thousands group.
/// Malformed grouping and unsupported precision are rejected.
int? parseMinorUnits(String input, String currencyCode) {
  final exponent = currencyExponents[currencyCode];
  if (exponent == null) return null;

  final value = input.trim();
  final localizedPattern = exponent == 0
      ? RegExp(r'^(?:\d+|\d{1,3}(?:\.\d{3})+)$')
      : RegExp(
          r'^(?:\d+|\d{1,3}(?:\.\d{3})+)(?:,\d{1,' +
              exponent.toString() +
              r'})?$',
        );
  var normalized = value;
  if (localizedPattern.hasMatch(value)) {
    normalized = value.replaceAll('.', '').replaceAll(',', '.');
  } else if (exponent > 0 &&
      RegExp(r'^\d+\.\d{1,' + exponent.toString() + r'}$').hasMatch(value)) {
    // Preserve the previous raw decimal-dot input for values that are not
    // valid three-digit grouping (for example `12.50`).
    normalized = value;
  } else {
    return null;
  }

  final parts = normalized.split('.');
  final whole = BigInt.tryParse(parts.first);
  if (whole == null) return null;

  final scale = BigInt.from(10).pow(exponent);
  final fractionText = parts.length == 1
      ? ''
      : parts.last.padRight(exponent, '0');
  final fraction = fractionText.isEmpty
      ? BigInt.zero
      : BigInt.parse(fractionText);
  final minor = whole * scale + fraction;

  if (minor <= BigInt.zero || minor > BigInt.from(0x7fffffffffffffff)) {
    return null;
  }
  return minor.toInt();
}

String formatMinorUnits(int amountMinor, String currencyCode) {
  final exponent = currencyExponents[currencyCode];
  if (exponent == null) return amountMinor.toString();

  final scale = BigInt.from(10).pow(exponent);
  final amount = BigInt.from(amountMinor);
  final negative = amount.isNegative;
  final absolute = amount.abs();
  final whole = absolute ~/ scale;
  final groupedWhole = _groupThousands(whole.toString());
  final sign = negative ? '-' : '';
  if (exponent == 0) return '$sign$groupedWhole';

  final fraction = (absolute % scale).toString().padLeft(exponent, '0');
  return '$sign$groupedWhole,$fraction';
}

String _groupThousands(String digits) {
  final firstGroupLength = digits.length % 3;
  if (digits.length <= 3) return digits;

  final groups = <String>[];
  var index = 0;
  if (firstGroupLength != 0) {
    groups.add(digits.substring(0, firstGroupLength));
    index = firstGroupLength;
  }
  while (index < digits.length) {
    groups.add(digits.substring(index, index + 3));
    index += 3;
  }
  return groups.join('.');
}
