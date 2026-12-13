class ReminderConfiguration {
  const ReminderConfiguration({
    required this.id,
    required this.planId,
    required this.enabled,
    required this.daysBefore,
    required this.reminderTime,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String planId;
  final bool enabled;
  final int daysBefore;
  final String reminderTime;
  final DateTime createdAt;
  final DateTime updatedAt;
}
