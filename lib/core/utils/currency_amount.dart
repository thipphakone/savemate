/// Currency exponents used by the initial SaveMate UI.
const currencyExponents = <String, int>{
  'LAK': 0,
  'USD': 2,
  'THB': 2,
  'JPY': 0,
  'KWD': 3,
};

/// Parses a user-entered major-unit amount into integer minor units.
int? parseMinorUnits(String input, String currencyCode) {
  final exponent = currencyExponents[currencyCode];
  if (exponent == null) return null;

  final value = input.trim();
  final pattern = exponent == 0
      ? RegExp(r'^\d+$')
      : RegExp('^\\d+(?:\\.\\d{1,$exponent})?\$');
  if (!pattern.hasMatch(value)) return null;

  final parts = value.split('.');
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
  final whole = amount ~/ scale;
  if (exponent == 0) return whole.toString();

  final fraction = (amount % scale).toString().padLeft(exponent, '0');
  return '$whole.$fraction';
}
