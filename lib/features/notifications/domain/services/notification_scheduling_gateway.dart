import 'reminder_scheduling_policy.dart';

class PendingNotification {
  const PendingNotification({required this.id, required this.payload});

  final int id;
  final String? payload;
}

abstract interface class NotificationSchedulingGateway {
  Future<List<PendingNotification>> pendingNotifications();
  Future<void> schedule(ReminderScheduleCandidate candidate);
  Future<void> cancel(int id);
}
