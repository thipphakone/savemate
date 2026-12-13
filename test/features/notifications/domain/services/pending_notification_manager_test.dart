import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/notifications/domain/services/notification_permission_manager.dart';
import 'package:savemate/features/notifications/domain/services/notification_scheduling_gateway.dart';
import 'package:savemate/features/notifications/domain/services/pending_notification_manager.dart';
import 'package:savemate/features/notifications/domain/services/reminder_scheduling_policy.dart';
import 'package:savemate/features/notifications/domain/services/stable_notification_id_generator.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

void main() {
  setUpAll(timezone_data.initializeTimeZones);

  late FakeGateway gateway;
  var permission = NotificationPermissionStatus.granted;
  late PendingNotificationManager manager;
  late ReminderSchedulingPolicy policy;

  setUp(() {
    gateway = FakeGateway();
    permission = NotificationPermissionStatus.granted;
    manager = PendingNotificationManager(
      gateway: gateway,
      permissionStatus: () async => permission,
    );
    policy = ReminderSchedulingPolicy(
      idGenerator: const Fnv1aNotificationIdGenerator(),
    );
  });

  ReminderScheduleDecision candidate(
    int day, {
    String config = 'config',
    String time = '08:00',
  }) {
    final date = DateTime.utc(2027, 1, 1).add(Duration(days: day - 1));
    return policy.evaluate(
      ReminderScheduleRequest(
        occurrenceId: 'occ-$day',
        reminderConfigurationId: config,
        occurrenceDate:
            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        daysBefore: 0,
        reminderTime: time,
        timeZoneId: 'UTC',
        now: DateTime.utc(2026, 12, 1),
      ),
    );
  }

  List<NotificationCandidateDisposition> dispositions(
    NotificationReconciliationResult result,
  ) => result.candidates.map((item) => item.disposition).toList();

  test(
    'empty queue and fewer than limit candidates schedule normally',
    () async {
      final result = await manager.reconcile([candidate(1), candidate(2)]);

      expect(
        gateway.scheduled.map((item) => item.notificationId),
        hasLength(2),
      );
      expect(
        dispositions(result),
        everyElement(NotificationCandidateDisposition.scheduled),
      );
    },
  );

  test(
    'keeps nearest 60 and defers the remaining candidates deterministically',
    () async {
      final result = await manager.reconcile(
        List.generate(65, (index) => candidate(index + 1)),
      );

      expect(gateway.scheduled, hasLength(60));
      expect(
        result.candidates.where(
          (item) =>
              item.disposition == NotificationCandidateDisposition.deferred,
        ),
        hasLength(5),
      );
      final deferred = result.candidates
          .where(
            (item) =>
                item.disposition == NotificationCandidateDisposition.deferred,
          )
          .map((item) => item.decision as ReminderScheduleCandidate)
          .toList();
      expect(deferred.last.request.occurrenceDate, '2027-03-06');
      expect((gateway.scheduled.first.request.occurrenceDate), '2027-01-01');
    },
  );

  test(
    'replaces farther pending reminders when nearer ones become desired',
    () async {
      await manager.reconcile(
        List.generate(60, (index) => candidate(index + 2)),
      );

      final result = await manager.reconcile(
        List.generate(61, (index) => candidate(index + 1)),
      );

      expect(gateway.pending, hasLength(60));
      expect(gateway.cancelled, hasLength(1));
      expect(gateway.scheduled, hasLength(61));
      expect(
        result.candidates.where(
          (item) =>
              item.disposition == NotificationCandidateDisposition.deferred,
        ),
        hasLength(1),
      );
    },
  );

  test(
    'same-time candidates have stable tie ordering and remain independent',
    () async {
      final sameTime = [candidate(1, config: 'b'), candidate(1, config: 'a')];
      final result = await manager.reconcile(sameTime);

      expect(gateway.scheduled, hasLength(2));
      expect(gateway.scheduled.first.request.reminderConfigurationId, 'a');
      expect(
        dispositions(result),
        everyElement(NotificationCandidateDisposition.scheduled),
      );
    },
  );

  test(
    'reconciliation is idempotent and repeated cancellation is safe',
    () async {
      final item = candidate(1);
      await manager.reconcile([item]);
      final result = await manager.reconcile([item]);
      await manager.reconcile([]);
      await manager.reconcile([]);

      expect(gateway.scheduled, hasLength(1));
      expect(gateway.cancelled, hasLength(1));
      expect(dispositions(result), [
        NotificationCandidateDisposition.scheduled,
      ]);
    },
  );

  test(
    'reschedules the same identity when its resolved time changes',
    () async {
      await manager.reconcile([candidate(1)]);
      final updated = candidate(1, time: '09:00') as ReminderScheduleCandidate;

      final result = await manager.reconcile([updated]);

      expect(gateway.cancelled, [updated.notificationId]);
      expect(gateway.scheduled, hasLength(2));
      expect(gateway.pending.single.payload, updated.payload);
      expect(dispositions(result), [
        NotificationCandidateDisposition.scheduled,
      ]);
    },
  );

  test(
    'serializes concurrent reconciliations to prevent duplicate schedules',
    () async {
      final item = candidate(1);
      await Future.wait([
        manager.reconcile([item]),
        manager.reconcile([item]),
      ]);

      expect(gateway.scheduled, hasLength(1));
    },
  );

  test(
    'unrelated pending requests are preserved and excluded from limit',
    () async {
      gateway.pending.add(
        const PendingNotification(id: 99, payload: 'other.app'),
      );
      final result = await manager.reconcile([candidate(1)]);

      expect(gateway.pending.map((item) => item.id), contains(99));
      expect(dispositions(result), [
        NotificationCandidateDisposition.scheduled,
      ]);
    },
  );

  test(
    'foreign request with colliding ID is never replaced or cancelled',
    () async {
      final item = candidate(1) as ReminderScheduleCandidate;
      gateway.pending.add(
        PendingNotification(id: item.notificationId, payload: 'other.app'),
      );
      final result = await manager.reconcile([item]);

      expect(dispositions(result), [NotificationCandidateDisposition.failed]);
      expect(gateway.scheduled, isEmpty);
      expect(gateway.cancelled, isEmpty);
      expect(gateway.pending.single.payload, 'other.app');
    },
  );

  test(
    'scoped reconciliation does not cancel another reminder ID collision',
    () async {
      final collidingPolicy = ReminderSchedulingPolicy(
        idGenerator: const ConstantIdGenerator(7),
      );
      final target = _candidate(collidingPolicy, 'target');
      final otherPlan = _candidate(collidingPolicy, 'other-plan');
      gateway.pending.add(
        PendingNotification(id: 7, payload: otherPlan.payload),
      );

      final result = await manager.reconcile(
        [target],
        scopeNotificationPayloads: {target.identity.value},
      );

      expect(dispositions(result), [NotificationCandidateDisposition.failed]);
      expect(gateway.cancelled, isEmpty);
      expect(gateway.pending.single.payload, otherPlan.payload);
    },
  );

  test(
    'denied permission fails candidates without scheduling or changing config',
    () async {
      permission = NotificationPermissionStatus.denied;
      final result = await manager.reconcile([candidate(1)]);

      expect(dispositions(result), [NotificationCandidateDisposition.failed]);
      expect(gateway.scheduled, isEmpty);
    },
  );

  test(
    'cancels stale reminders even after notification permission is denied',
    () async {
      await manager.reconcile([candidate(1)]);
      permission = NotificationPermissionStatus.denied;

      await manager.reconcile([]);

      expect(gateway.pending, isEmpty);
      expect(gateway.cancelled, hasLength(1));
    },
  );

  test('platform scheduling and cancellation failures are reported', () async {
    gateway.scheduleError = StateError('schedule failed');
    var result = await manager.reconcile([candidate(1)]);
    expect(dispositions(result), [NotificationCandidateDisposition.failed]);

    gateway.scheduleError = null;
    await manager.reconcile([candidate(1)]);
    gateway.cancelError = StateError('cancel failed');
    result = await manager.reconcile([]);
    expect(result.cancellationErrors, contains(gateway.pending.first.id));
  });

  test(
    'pending queue query failure is returned as failed candidates',
    () async {
      gateway.pendingError = StateError('pending list failed');
      final result = await manager.reconcile([candidate(1)]);

      expect(dispositions(result), [NotificationCandidateDisposition.failed]);
    },
  );

  test(
    'different payload with same numeric ID is reported as collision',
    () async {
      final collidingPolicy = ReminderSchedulingPolicy(
        idGenerator: const ConstantIdGenerator(7),
      );
      final first = _candidate(collidingPolicy, 'one');
      final second = _candidate(collidingPolicy, 'two');
      final result = await manager.reconcile([first, second]);

      expect(gateway.scheduled, isEmpty);
      expect(dispositions(result), [
        NotificationCandidateDisposition.failed,
        NotificationCandidateDisposition.failed,
      ]);
    },
  );
}

ReminderScheduleCandidate _candidate(
  ReminderSchedulingPolicy policy,
  String occurrence,
) => policy.evaluate(
  ReminderScheduleRequest(
    occurrenceId: occurrence,
    reminderConfigurationId: 'config',
    occurrenceDate: '2027-01-01',
    daysBefore: 0,
    reminderTime: '08:00',
    timeZoneId: 'UTC',
    now: DateTime.utc(2026, 12, 1),
  ),
) as ReminderScheduleCandidate;

class ConstantIdGenerator implements NotificationIdGenerator {
  const ConstantIdGenerator(this.id);
  final int id;
  @override
  int generate(ReminderNotificationIdentity identity) => id;
}

class FakeGateway implements NotificationSchedulingGateway {
  final pending = <PendingNotification>[];
  final scheduled = <ReminderScheduleCandidate>[];
  final cancelled = <int>[];
  Object? scheduleError;
  Object? cancelError;
  Object? pendingError;

  @override
  Future<List<PendingNotification>> pendingNotifications() async {
    if (pendingError case final error?) throw error;
    return [...pending];
  }

  @override
  Future<void> schedule(ReminderScheduleCandidate candidate) async {
    if (scheduleError case final error?) throw error;
    scheduled.add(candidate);
    pending.removeWhere((item) => item.id == candidate.notificationId);
    pending.add(
      PendingNotification(
        id: candidate.notificationId,
        payload: candidate.payload,
      ),
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (cancelError case final error?) throw error;
    cancelled.add(id);
    pending.removeWhere((item) => item.id == id);
  }
}
