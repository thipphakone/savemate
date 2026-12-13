import 'pending_notification_manager.dart';

class NotificationLifecycleSyncResult {
  const NotificationLifecycleSyncResult({
    required this.reconciliation,
    this.error,
  });

  final NotificationReconciliationResult? reconciliation;
  final Object? error;

  bool get succeeded {
    final result = reconciliation;
    return error == null &&
        result != null &&
        result.candidates.every(
          (candidate) =>
              candidate.disposition != NotificationCandidateDisposition.failed,
        ) &&
        result.cancellationErrors.isEmpty;
  }
}

abstract interface class NotificationLifecycleSynchronizer {
  Future<NotificationLifecycleSyncResult> reconcileAll();
  Future<NotificationLifecycleSyncResult> reconcilePlan(String planId);
  Future<NotificationLifecycleSyncResult> reconcileOccurrence(
    String occurrenceId,
  );
}
