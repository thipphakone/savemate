/// Allocates a target total evenly over scheduled occurrences using minor units.
class SmartSavingCalculator {
  const SmartSavingCalculator();

  List<int> allocate({
    required int targetAmountMinor,
    required List<DateTime> dates,
  }) {
    if (targetAmountMinor <= 0 ||
        dates.isEmpty ||
        targetAmountMinor < dates.length) {
      throw ArgumentError(
        'The target must provide at least one minor unit per occurrence.',
      );
    }

    final base = targetAmountMinor ~/ dates.length;
    final remainder = targetAmountMinor % dates.length;
    return List<int>.generate(
      dates.length,
      (index) => base + (index < remainder ? 1 : 0),
      growable: false,
    );
  }
}
