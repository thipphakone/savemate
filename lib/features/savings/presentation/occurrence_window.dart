import '../domain/entities/saving_occurrence.dart';

/// How the Track Occurrences screen groups a plan's schedule.
///
/// [recent]: the latest [recentCount] days up to and including today, newest
/// first, so today's entry is always at the top and easy to record.
/// [older]: every earlier day, newest first (hidden until requested).
/// [upcoming]: days after today, soonest first (hidden until requested).
typedef OccurrenceWindow = ({
  List<SavingOccurrence> recent,
  List<SavingOccurrence> older,
  List<SavingOccurrence> upcoming,
});

/// [today] is a local calendar date in `YYYY-MM-DD`, which sorts as text.
OccurrenceWindow splitOccurrenceWindow(
  List<SavingOccurrence> items, {
  required String today,
  int recentCount = 3,
}) {
  final sorted = [...items]
    ..sort((a, b) => a.scheduledDate.compareTo(b.scheduledDate));
  final past = [
    for (final item in sorted)
      if (item.scheduledDate.compareTo(today) <= 0) item,
  ];
  final upcoming = [
    for (final item in sorted)
      if (item.scheduledDate.compareTo(today) > 0) item,
  ];
  final split = past.length > recentCount ? past.length - recentCount : 0;
  return (
    recent: past.sublist(split).reversed.toList(),
    older: past.sublist(0, split).reversed.toList(),
    upcoming: upcoming,
  );
}
