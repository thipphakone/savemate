import 'saving.dart';

/// A recent Saving enriched with its scheduled occurrence and plan context.
class RecentSavingActivity {
  const RecentSavingActivity({
    required this.saving,
    required this.planId,
    required this.planName,
    required this.occurrenceDate,
  });

  final Saving saving;
  final String planId;
  final String planName;
  final String occurrenceDate;
}
