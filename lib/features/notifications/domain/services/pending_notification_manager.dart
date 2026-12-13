import 'dart:async';

import 'notification_permission_manager.dart';
import 'notification_scheduling_gateway.dart';
import 'reminder_scheduling_policy.dart';
import 'stable_notification_id_generator.dart';

enum NotificationCandidateDisposition { scheduled, skipped, deferred, failed }

class NotificationCandidateResult {
  const NotificationCandidateResult(
    this.decision,
    this.disposition, {
    this.error,
  });

  final ReminderScheduleDecision decision;
  final NotificationCandidateDisposition disposition;
  final Object? error;
}

class NotificationReconciliationResult {
  const NotificationReconciliationResult({
    required this.candidates,
    required this.cancellationErrors,
  });

  final List<NotificationCandidateResult> candidates;
  final Map<int, Object> cancellationErrors;
}

class PendingNotificationManager {
  PendingNotificationManager({
    required this._gateway,
    required this._permissionStatus,
  });

  static const maxPendingCount = 60;
  final NotificationSchedulingGateway _gateway;
  final Future<NotificationPermissionStatus> Function() _permissionStatus;
  Future<void> _tail = Future<void>.value();

  Future<NotificationReconciliationResult> reconcile(
    Iterable<ReminderScheduleDecision> decisions, {
    Set<String>? scopeNotificationPayloads,
  }) {
    final completer = Completer<NotificationReconciliationResult>();
    final input = decisions.toList(growable: false);
    final scopePayloads = scopeNotificationPayloads == null
        ? null
        : Set<String>.of(scopeNotificationPayloads);
    _tail = _tail.then((_) async {
      try {
        completer.complete(
          await _reconcile(input, scopeNotificationPayloads: scopePayloads),
        );
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<NotificationReconciliationResult> _reconcile(
    List<ReminderScheduleDecision> input, {
    required Set<String>? scopeNotificationPayloads,
  }) async {
    final results = <NotificationCandidateResult>[];
    final candidates = <ReminderScheduleCandidate>[];
    for (final decision in input) {
      if (decision is SkippedReminderSchedule) {
        results.add(
          NotificationCandidateResult(
            decision,
            NotificationCandidateDisposition.skipped,
          ),
        );
      } else {
        candidates.add(decision as ReminderScheduleCandidate);
      }
    }

    NotificationPermissionStatus? permission;
    Object? permissionError;
    try {
      permission = await _permissionStatus();
    } catch (error) {
      permissionError = error;
    }

    late final List<PendingNotification> pending;
    try {
      pending = await _gateway.pendingNotifications();
    } catch (error) {
      return NotificationReconciliationResult(
        candidates: List.unmodifiable([
          ...results,
          ...candidates.map(
            (candidate) => NotificationCandidateResult(
              candidate,
              NotificationCandidateDisposition.failed,
              error: error,
            ),
          ),
        ]),
        cancellationErrors: const {},
      );
    }
    final desired = <int, ReminderScheduleCandidate>{};
    final collisions = <int>{};
    for (final candidate in candidates) {
      final previous = desired[candidate.notificationId];
      if (previous != null && previous.payload != candidate.payload) {
        collisions.add(candidate.notificationId);
      } else {
        desired[candidate.notificationId] = candidate;
      }
    }
    for (final id in collisions) {
      desired.remove(id);
    }

    final ordered = desired.values.toList()..sort(_compareCandidates);
    final selected = ordered.take(maxPendingCount).toList();
    final selectedIds = selected
        .map((candidate) => candidate.notificationId)
        .toSet();
    final pendingById = {for (final request in pending) request.id: request};
    final cancellationErrors = <int, Object>{};
    for (final request in pending) {
      if (!_isSaveMate(request.payload)) continue;
      if (scopeNotificationPayloads != null &&
          !scopeNotificationPayloads.contains(
            reminderIdentityFromPayload(request.payload),
          )) {
        continue;
      }
      if (collisions.contains(request.id)) continue;
      final selectedCandidate = selected
          .where((candidate) => candidate.notificationId == request.id)
          .firstOrNull;
      if (selectedCandidate != null &&
          request.payload == selectedCandidate.payload) {
        continue;
      }
      if (selectedCandidate != null &&
          reminderIdentityFromPayload(request.payload) !=
              selectedCandidate.identity.value &&
          scopeNotificationPayloads != null) {
        continue;
      }
      // Drop stale items and farther items outside the nearest 60 desired slots.
      try {
        await _gateway.cancel(request.id);
        pendingById.remove(request.id);
      } catch (error) {
        cancellationErrors[request.id] = error;
      }
    }

    if (permissionError != null ||
        permission != NotificationPermissionStatus.granted) {
      final error =
          permissionError ??
          StateError('Notification permission is $permission.');
      results.addAll(
        candidates.map(
          (candidate) => NotificationCandidateResult(
            candidate,
            NotificationCandidateDisposition.failed,
            error: error,
          ),
        ),
      );
      return NotificationReconciliationResult(
        candidates: List.unmodifiable(results),
        cancellationErrors: Map.unmodifiable(cancellationErrors),
      );
    }

    final blockedIds = <int>{...collisions};
    for (final candidate in candidates) {
      final existing = pendingById[candidate.notificationId];
      if (existing != null &&
          reminderIdentityFromPayload(existing.payload) !=
              candidate.identity.value) {
        blockedIds.add(candidate.notificationId);
      }
    }

    final managedPending = pendingById.values
        .where((request) => _isSaveMate(request.payload))
        .length;
    var available = (maxPendingCount - managedPending)
        .clamp(0, maxPendingCount)
        .toInt();
    for (final candidate in ordered.where(
      (item) => !selectedIds.contains(item.notificationId),
    )) {
      results.add(
        NotificationCandidateResult(
          candidate,
          NotificationCandidateDisposition.deferred,
        ),
      );
    }
    for (final candidate in selected) {
      if (blockedIds.contains(candidate.notificationId) &&
          collisions.contains(candidate.notificationId)) {
        continue;
      }
      if (blockedIds.contains(candidate.notificationId)) {
        results.add(
          NotificationCandidateResult(
            candidate,
            NotificationCandidateDisposition.failed,
            error: StateError('Stable notification ID collision.'),
          ),
        );
        continue;
      }
      final existing = pendingById[candidate.notificationId];
      if (existing?.payload == candidate.payload) {
        results.add(
          NotificationCandidateResult(
            candidate,
            NotificationCandidateDisposition.scheduled,
          ),
        );
        continue;
      }
      if (available == 0) {
        results.add(
          NotificationCandidateResult(
            candidate,
            NotificationCandidateDisposition.deferred,
          ),
        );
        continue;
      }
      try {
        await _gateway.schedule(candidate);
        pendingById[candidate.notificationId] = PendingNotification(
          id: candidate.notificationId,
          payload: candidate.payload,
        );
        available--;
        results.add(
          NotificationCandidateResult(
            candidate,
            NotificationCandidateDisposition.scheduled,
          ),
        );
      } catch (error) {
        results.add(
          NotificationCandidateResult(
            candidate,
            NotificationCandidateDisposition.failed,
            error: error,
          ),
        );
      }
    }
    for (final candidate in candidates.where(
      (candidate) => collisions.contains(candidate.notificationId),
    )) {
      results.add(
        NotificationCandidateResult(
          candidate,
          NotificationCandidateDisposition.failed,
          error: StateError('Stable notification ID collision.'),
        ),
      );
    }

    return NotificationReconciliationResult(
      candidates: List.unmodifiable(results),
      cancellationErrors: Map.unmodifiable(cancellationErrors),
    );
  }

  bool _isSaveMate(String? payload) =>
      reminderIdentityFromPayload(payload) != null;

  int _compareCandidates(
    ReminderScheduleCandidate a,
    ReminderScheduleCandidate b,
  ) {
    final byTime = a.scheduledAtUtc.compareTo(b.scheduledAtUtc);
    return byTime != 0 ? byTime : a.identity.value.compareTo(b.identity.value);
  }
}
