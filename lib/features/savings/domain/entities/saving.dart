/// A single recorded saving for one scheduled occurrence.
///
/// Amounts are stored in the smallest currency unit. The occurrence's planned
/// amount is not changed when this actual amount differs from the plan.
class Saving {
  final String id;
  final String occurrenceId;
  final String? goalId;
  final int amountMinor;
  final String currencyCode;
  final DateTime savedAt;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  Saving({
    required this.id,
    required this.occurrenceId,
    this.goalId,
    required this.amountMinor,
    required this.currencyCode,
    required this.savedAt,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  }) {
    if (amountMinor <= 0) {
      throw ArgumentError.value(
        amountMinor,
        'amountMinor',
        'Must be positive.',
      );
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Must be a three-letter uppercase currency code.',
      );
    }
  }
}
