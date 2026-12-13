import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/notifications/domain/entities/reminder_schedule_record.dart';
import 'package:savemate/features/notifications/domain/repositories/reminder_schedule_repository.dart';
import 'package:savemate/features/notifications/domain/services/device_timezone_resolver.dart';
import 'package:savemate/features/notifications/domain/services/notification_permission_manager.dart';
import 'package:savemate/features/notifications/domain/services/notification_scheduling_gateway.dart';
import 'package:savemate/features/notifications/domain/services/pending_notification_manager.dart';
import 'package:savemate/features/notifications/domain/services/reminder_lifecycle_coordinator.dart';
import 'package:savemate/features/notifications/domain/services/reminder_scheduling_policy.dart';
import 'package:savemate/features/notifications/domain/services/stable_notification_id_generator.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

void main() {
  setUpAll(timezone_data.initializeTimeZones);

  late FakeReminderRepository repository;
  late FakeGateway gateway;
  late ReminderLifecycleCoordinator coordinator;
  var timezoneId = 'Asia/Bangkok';
  var timezoneError = false;
  final now = DateTime.utc(2026, 12, 8, 2);

  setUp(() {
    repository = FakeReminderRepository();
    gateway = FakeGateway();
    timezoneId = 'Asia/Bangkok';
    timezoneError = false;
    const ids = Fnv1aNotificationIdGenerator();
    coordinator = ReminderLifecycleCoordinator(
      repository: repository,
      timezoneResolver: FakeTimezoneResolver(() {
        if (timezoneError) throw StateError('timezone unavailable');
        return timezoneId;
      }),
      policy: ReminderSchedulingPolicy(idGenerator: ids),
      pendingManager: PendingNotificationManager(
        gateway: gateway,
        permissionStatus: () async => NotificationPermissionStatus.granted,
      ),
      now: () => now,
    );
  });

  ReminderScheduleRecord row({
    String config = 'config',
    String plan = 'plan',
    SavingPlanStatus status = SavingPlanStatus.active,
    bool enabled = true,
    String occurrence = 'occurrence',
    String date = '2026-12-08',
    String time = '20:00',
    int daysBefore = 0,
    bool saved = false,
  }) => ReminderScheduleRecord(
    reminderConfigurationId: config,
    planId: plan,
    planStatus: status,
    enabled: enabled,
    reminderTime: time,
    daysBefore: daysBefore,
    occurrenceId: occurrence,
    occurrenceDate: date,
    hasSaving: saved,
  );

  test(
    'reconciles only active, enabled, unsaved future or today occurrences',
    () async {
      repository.records = [
        row(),
        row(config: 'saved', occurrence: 'saved-occ', saved: true),
        row(
          config: 'paused',
          plan: 'paused-plan',
          status: SavingPlanStatus.paused,
        ),
        row(
          config: 'archived',
          plan: 'archived-plan',
          status: SavingPlanStatus.archived,
        ),
        row(
          config: 'completed',
          plan: 'completed-plan',
          status: SavingPlanStatus.completed,
        ),
        row(config: 'disabled', enabled: false),
        row(config: 'invalid', time: '8:00'),
        row(config: 'past', occurrence: 'past-occ', time: '08:00'),
      ];

      final result = await coordinator.reconcileAll();

      expect(gateway.scheduled.map((item) => item.payload), [isNotNull]);
      expect(result.reconciliation!.candidates, hasLength(3));
      expect(gateway.scheduled, hasLength(1));
      expect(
        result.reconciliation!.candidates.map((item) => item.disposition),
        containsAll([
          NotificationCandidateDisposition.scheduled,
          NotificationCandidateDisposition.skipped,
          NotificationCandidateDisposition.skipped,
        ]),
      );
      expect(repository.lastPlanId, isNull);
      expect(repository.lastOccurrenceId, isNull);
    },
  );

  test(
    'plan and occurrence reconciliation scope cancellation to their own IDs',
    () async {
      repository.records = [
        row(config: 'config-a', plan: 'plan-a', occurrence: 'occ-a'),
        row(config: 'config-b', plan: 'plan-b', occurrence: 'occ-b'),
      ];
      await coordinator.reconcileAll();
      expect(gateway.pending, hasLength(2));

      repository.records = [
        row(
          config: 'config-a',
          plan: 'plan-a',
          occurrence: 'occ-a',
          status: SavingPlanStatus.paused,
        ),
        row(config: 'config-b', plan: 'plan-b', occurrence: 'occ-b'),
      ];
      await coordinator.reconcilePlan('plan-a');

      expect(gateway.pending, hasLength(1));
      expect(gateway.pending.single.payload, contains('Y29uZmlnLWI'));
      expect(repository.lastPlanId, 'plan-a');
    },
  );

  test(
    'timezone changes replace a reminder while keeping its stable ID',
    () async {
      repository.records = [row(time: '20:00')];

      await coordinator.reconcileAll();
      final first = gateway.scheduled.single;
      timezoneId = 'Asia/Tokyo';
      await coordinator.reconcileAll();
      final updated = gateway.scheduled.last;

      expect(updated.notificationId, first.notificationId);
      expect(updated.scheduledAtUtc, isNot(first.scheduledAtUtc));
      expect(gateway.cancelled, [first.notificationId]);
      expect(gateway.pending, hasLength(1));
      expect(gateway.pending.single.payload, updated.payload);
    },
  );

  test('timezone change skips a reminder that is now in the past', () async {
    timezoneId = 'UTC';
    repository.records = [row(time: '08:00')];
    await coordinator.reconcileAll();
    expect(gateway.pending, hasLength(1));

    timezoneId = 'Asia/Bangkok';
    final result = await coordinator.reconcileAll();

    expect(gateway.pending, isEmpty);
    expect(
      result.reconciliation!.candidates.single.disposition,
      NotificationCandidateDisposition.skipped,
    );
  });

  test(
    'timezone and platform failures are returned without throwing',
    () async {
      repository.records = [row()];
      await coordinator.reconcilePlan('plan');
      timezoneId = 'Mars/Olympus';
      final invalidTimezone = await coordinator.reconcilePlan('plan');
      expect(invalidTimezone.succeeded, isFalse);
      expect(gateway.pending, hasLength(1));

      timezoneId = 'Asia/Bangkok';
      timezoneError = true;
      final timezoneResult = await coordinator.reconcilePlan('plan');
      expect(timezoneResult.succeeded, isFalse);
      expect(timezoneResult.error, isA<StateError>());

      timezoneError = false;
      gateway.pending.clear();
      gateway.scheduleError = StateError('schedule failed');
      final scheduleResult = await coordinator.reconcilePlan('plan');
      expect(scheduleResult.succeeded, isFalse);
      expect(
        scheduleResult.reconciliation!.candidates.single.disposition,
        NotificationCandidateDisposition.failed,
      );
    },
  );

  test('a later full reconciliation rebuilds candidates previously deferred by the limit', () async {
    repository.records = List.generate(
      61,
      (index) => row(
        config: 'config-$index',
        occurrence: 'occ-$index',
        date: DateTime.utc(
          2026,
          12,
          8 + index,
        ).toIso8601String().substring(0, 10),
      ),
    );
    final initial = await coordinator.reconcileAll();
    expect(gateway.pending, hasLength(60));
    expect(
      initial.reconciliation!.candidates.where(
        (item) => item.disposition == NotificationCandidateDisposition.deferred,
      ),
      hasLength(1),
    );

    gateway.pending.removeAt(0);
    final later = await coordinator.reconcileAll();
    expect(gateway.pending, hasLength(60));
    expect(
      later.reconciliation!.candidates.where(
        (item) =>
            item.disposition == NotificationCandidateDisposition.scheduled,
      ),
      hasLength(60),
    );
  });
}

class FakeReminderRepository implements ReminderScheduleRepository {
  List<ReminderScheduleRecord> records = [];
  String? lastPlanId;
  String? lastOccurrenceId;

  @override
  Future<List<ReminderScheduleRecord>> getScheduleRecords({
    String? planId,
    String? occurrenceId,
  }) async {
    lastPlanId = planId;
    lastOccurrenceId = occurrenceId;
    return records.where((item) {
      return (planId == null || item.planId == planId) &&
          (occurrenceId == null || item.occurrenceId == occurrenceId);
    }).toList();
  }
}

class FakeTimezoneResolver implements DeviceTimezoneResolver {
  FakeTimezoneResolver(this.resolve);
  final String Function() resolve;
  @override
  Future<String> currentTimezoneId() async => resolve();
}

class FakeGateway implements NotificationSchedulingGateway {
  final pending = <PendingNotification>[];
  final scheduled = <ReminderScheduleCandidate>[];
  final cancelled = <int>[];
  Object? scheduleError;

  @override
  Future<List<PendingNotification>> pendingNotifications() async => [
    ...pending,
  ];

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
    cancelled.add(id);
    pending.removeWhere((item) => item.id == id);
  }
}
