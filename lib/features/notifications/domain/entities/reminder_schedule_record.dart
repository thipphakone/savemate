import '../../../saving_plans/domain/entities/saving_plan.dart';

/// One reminder configuration joined with an existing occurrence and Saving.
class ReminderScheduleRecord {
  const ReminderScheduleRecord({
    required this.reminderConfigurationId,
    required this.planId,
    required this.planStatus,
    required this.enabled,
    required this.reminderTime,
    required this.daysBefore,
    required this.occurrenceId,
    required this.occurrenceDate,
    required this.hasSaving,
  });

  final String reminderConfigurationId;
  final String planId;
  final SavingPlanStatus planStatus;
  final bool enabled;
  final String reminderTime;
  final int daysBefore;
  final String? occurrenceId;
  final String? occurrenceDate;
  final bool hasSaving;
}
