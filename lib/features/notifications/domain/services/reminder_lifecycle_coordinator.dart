import 'dart:async';
import 'dart:developer' as developer;

import '../../../saving_plans/domain/entities/saving_plan.dart';
import '../entities/reminder_schedule_record.dart';
import '../repositories/reminder_schedule_repository.dart';
import 'device_timezone_resolver.dart';
import 'notification_lifecycle_synchronizer.dart';
import 'pending_notification_manager.dart';
import 'reminder_scheduling_policy.dart';
import 'stable_notification_id_generator.dart';

class ReminderLifecycleCoordinator
    implements NotificationLifecycleSynchronizer {
  ReminderLifecycleCoordinator({
    required this._repository,
    required this._timezoneResolver,
    required this._policy,
    required this._pendingManager,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final ReminderScheduleRepository _repository;
  final DeviceTimezoneResolver _timezoneResolver;
  final ReminderSchedulingPolicy _policy;
  final PendingNotificationManager _pendingManager;
  final DateTime Function() _now;
  Future<void> _tail = Future<void>.value();

  @override
  Future<NotificationLifecycleSyncResult> reconcileAll() =>
      _enqueue(() => _reconcile());

  @override
  Future<NotificationLifecycleSyncResult> reconcilePlan(String planId) =>
      _enqueue(() => _reconcile(planId: planId));

  @override
  Future<NotificationLifecycleSyncResult> reconcileOccurrence(
    String occurrenceId,
  ) => _enqueue(() => _reconcile(occurrenceId: occurrenceId));

  Future<NotificationLifecycleSyncResult> _enqueue(
    Future<NotificationLifecycleSyncResult> Function() action,
  ) {
    final completer = Completer<NotificationLifecycleSyncResult>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        developer.log(
          'Notification lifecycle synchronization failed.',
          name: 'savemate.notifications',
          error: error,
          stackTrace: stackTrace,
        );
        completer.complete(
          NotificationLifecycleSyncResult(reconciliation: null, error: error),
        );
      }
    });
    return completer.future;
  }

  Future<NotificationLifecycleSyncResult> _reconcile({
    String? planId,
    String? occurrenceId,
  }) async {
    try {
      final records = await _repository.getScheduleRecords(
        planId: planId,
        occurrenceId: occurrenceId,
      );
      final scoped = planId != null || occurrenceId != null;
      final scopePayloads = <String>{};
      final activeReminders = <ReminderScheduleRecord>[];
      for (final record in records) {
        final id = record.occurrenceId;
        if (id == null) continue;
        scopePayloads.add(
          ReminderNotificationIdentity(
            reminderConfigurationId: record.reminderConfigurationId,
            occurrenceId: id,
          ).value,
        );
        if (record.enabled &&
            record.planStatus == SavingPlanStatus.active &&
            !record.hasSaving &&
            record.occurrenceDate != null) {
          activeReminders.add(record);
        }
      }

      final timezoneId = activeReminders.isEmpty
          ? ''
          : await _timezoneResolver.currentTimezoneId();
      final now = _now();
      final decisions = activeReminders.map(
        (record) => _policy.evaluate(
          ReminderScheduleRequest(
            occurrenceId: record.occurrenceId!,
            reminderConfigurationId: record.reminderConfigurationId,
            occurrenceDate: record.occurrenceDate!,
            daysBefore: record.daysBefore,
            reminderTime: record.reminderTime,
            timeZoneId: timezoneId,
            now: now,
          ),
        ),
      );
      final evaluated = decisions.toList(growable: false);
      if (evaluated.any(
        (decision) =>
            decision is SkippedReminderSchedule &&
            decision.reason == ReminderScheduleSkipReason.invalidTimezone,
      )) {
        return NotificationLifecycleSyncResult(
          reconciliation: null,
          error: StateError('Device timezone is not a recognized IANA ID.'),
        );
      }
      final reconciliation = await _pendingManager.reconcile(
        evaluated,
        scopeNotificationPayloads: scoped ? scopePayloads : null,
      );
      final invalidRecords = reconciliation.candidates.where((result) {
        final decision = result.decision;
        return decision is SkippedReminderSchedule &&
            decision.reason != ReminderScheduleSkipReason.reminderTimePassed;
      }).toList();
      if (invalidRecords.isNotEmpty) {
        developer.log(
          'Some reminder configurations or occurrence dates were skipped.',
          name: 'savemate.notifications',
          error: invalidRecords.map((result) => result.decision).toList(),
        );
      }
      return NotificationLifecycleSyncResult(reconciliation: reconciliation);
    } catch (error, stackTrace) {
      developer.log(
        'Notification lifecycle synchronization failed.',
        name: 'savemate.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      return NotificationLifecycleSyncResult(
        reconciliation: null,
        error: error,
      );
    }
  }
}
