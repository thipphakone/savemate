import '../entities/saving_occurrence.dart';

enum OccurrenceStatus { pending, saved, missed }

typedef NextLocalDayStartResolver = DateTime Function(DateTime scheduledDate);

/// Derives an occurrence's status from its Saving record and device-local time.
///
/// Pass [now] in the device's current local timezone. By default, the next
/// midnight is constructed as a local calendar date, not as a fixed 24-hour
/// duration. [withNextLocalDayStart] allows tests or a timezone adapter to
/// supply an explicit boundary without putting IANA timezone handling here.
class OccurrenceStatusCalculator {
  final NextLocalDayStartResolver? _nextLocalDayStartResolver;

  const OccurrenceStatusCalculator() : _nextLocalDayStartResolver = null;

  const OccurrenceStatusCalculator.withNextLocalDayStart(
    this._nextLocalDayStartResolver,
  );

  OccurrenceStatus calculate({
    required SavingOccurrence occurrence,
    required DateTime now,
  }) {
    if (occurrence.saving != null) return OccurrenceStatus.saved;

    final scheduledDate = _parseDateOnly(occurrence.scheduledDate);
    final nextLocalDayStart =
        _nextLocalDayStartResolver?.call(scheduledDate) ??
        DateTime(
          scheduledDate.year,
          scheduledDate.month,
          scheduledDate.day + 1,
        );

    return now.isBefore(nextLocalDayStart)
        ? OccurrenceStatus.pending
        : OccurrenceStatus.missed;
  }

  DateTime _parseDateOnly(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) {
      throw FormatException('Expected a YYYY-MM-DD scheduled date.', value);
    }

    final year = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw FormatException('Invalid calendar date.', value);
    }
    return parsed;
  }
}
