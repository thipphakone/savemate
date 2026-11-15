import 'saving.dart';

/// A scheduled saving occurrence with its optional actual saving record.
///
/// [scheduledDate] is a local calendar date in `YYYY-MM-DD` form. Occurrence
/// status is deliberately not stored here or in SQLite; it is derived by the
/// occurrence status service.
class SavingOccurrence {
  final String id;
  final String planId;
  final String scheduledDate;
  final int plannedAmountMinor;
  final String currencyCode;
  final DateTime createdAt;
  final Saving? saving;

  const SavingOccurrence({
    required this.id,
    required this.planId,
    required this.scheduledDate,
    required this.plannedAmountMinor,
    required this.currencyCode,
    required this.createdAt,
    this.saving,
  });
}
