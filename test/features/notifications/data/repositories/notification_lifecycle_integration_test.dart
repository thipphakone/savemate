import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart' hide SavingPlan;
import 'package:savemate/features/notifications/data/datasources/notification_local_data_source.dart';
import 'package:savemate/features/notifications/domain/services/device_timezone_resolver.dart';
import 'package:savemate/features/notifications/domain/services/notification_permission_manager.dart';
import 'package:savemate/features/notifications/domain/services/notification_scheduling_gateway.dart';
import 'package:savemate/features/notifications/domain/services/pending_notification_manager.dart';
import 'package:savemate/features/notifications/domain/services/reminder_lifecycle_coordinator.dart';
import 'package:savemate/features/notifications/domain/services/reminder_scheduling_policy.dart';
import 'package:savemate/features/notifications/domain/services/stable_notification_id_generator.dart';
import 'package:savemate/features/saving_plans/data/datasources/saving_plan_local_datasource.dart';
import 'package:savemate/features/saving_plans/data/repositories/saving_plan_repository_impl.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:savemate/features/savings/data/datasources/savings_local_data_source.dart';
import 'package:savemate/features/savings/data/repositories/saving_repository_impl.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

void main() {
  setUpAll(timezone_data.initializeTimeZones);

  late AppDatabase database;
  late FakeGateway gateway;
  late SavingPlanRepositoryImpl plans;
  late SavingRepositoryImpl savings;
  late DateTime now;

  setUp(() {
    now = DateTime.utc(2026, 12, 8, 2); // 09:00 in Asia/Bangkok.
    database = AppDatabase.forTesting(NativeDatabase.memory());
    gateway = FakeGateway();
    const idGenerator = Fnv1aNotificationIdGenerator();
    final coordinator = ReminderLifecycleCoordinator(
      repository: NotificationLocalDataSource(database),
      timezoneResolver: const BangkokTimezoneResolver(),
      policy: ReminderSchedulingPolicy(idGenerator: idGenerator),
      pendingManager: PendingNotificationManager(
        gateway: gateway,
        permissionStatus: () async => NotificationPermissionStatus.granted,
      ),
      now: () => now,
    );
    plans = SavingPlanRepositoryImpl(
      SavingPlanLocalDataSource(database),
      notificationSynchronizer: coordinator,
      now: () => now,
    );
    savings = SavingRepositoryImpl(
      SavingsLocalDataSource(database),
      notificationSynchronizer: coordinator,
      now: () => now,
    );
  });

  tearDown(() async => database.close());

  SavingPlan plan({
    required String id,
    String? endDate,
    SavingPlanStatus status = SavingPlanStatus.active,
  }) => SavingPlan(
    id: id,
    name: id,
    frequency: SavingFrequency.daily,
    amountMinor: 1000,
    currencyCode: 'LAK',
    startDate: '2026-12-08',
    endDate: endDate,
    timezoneId: 'Asia/Bangkok',
    status: status,
    createdAt: now,
    updatedAt: now,
  );

  Future<void> addReminder(String planId, {String time = '20:00'}) async {
    await database
        .into(database.notifications)
        .insert(
          NotificationsCompanion.insert(
            id: 'reminder-$planId',
            planId: planId,
            reminderTime: time,
            enabled: const Value(true),
          ),
        );
  }

  Future<SavingPlan> createPlan(String id, {String? endDate}) async {
    final value = plan(id: id, endDate: endDate);
    await plans.create(value);
    return value;
  }

  Future<void> refreshPlan(SavingPlan value) => plans.update(value);

  test(
    'pause, resume, archive, restore, and complete synchronize after commit',
    () async {
      final active = await createPlan('lifecycle');
      await addReminder(active.id);
      await refreshPlan(active);
      expect(gateway.pending, hasLength(60));
      final initialOccurrences = await database
          .select(database.savingOccurrences)
          .get();
      expect(initialOccurrences, hasLength(90));

      await plans.pause(active.id);
      expect(gateway.pending, isEmpty);

      await plans.resume(active.id, timezoneId: 'Asia/Bangkok');
      expect(gateway.pending, hasLength(60));
      expect(
        await database.select(database.savingOccurrences).get(),
        hasLength(90),
      );

      await plans.archive(active.id);
      expect(gateway.pending, isEmpty);
      await plans.restore(active.id, timezoneId: 'Asia/Bangkok');
      expect(gateway.pending, hasLength(60));

      await plans.complete(active.id);
      expect(gateway.pending, isEmpty);
      final configuration = await (database.select(
        database.notifications,
      )..where((row) => row.planId.equals(active.id))).getSingle();
      expect(configuration.enabled, isFalse);
      expect(await plans.getById(active.id), isNotNull);
    },
  );

  test(
    'restoring a previously paused Plan stays unscheduled until resumed',
    () async {
      final active = await createPlan('paused-restore');
      await addReminder(active.id);
      await refreshPlan(active);
      expect(gateway.pending, hasLength(60));

      await plans.pause(active.id);
      await plans.archive(active.id);
      await plans.restore(active.id, timezoneId: 'Asia/Bangkok');

      expect(gateway.pending, isEmpty);
      expect((await plans.getById(active.id))!.status, SavingPlanStatus.paused);
      expect(
        await database.select(database.savingOccurrences).get(),
        hasLength(90),
      );

      await plans.resume(active.id, timezoneId: 'Asia/Bangkok');
      expect(gateway.pending, hasLength(60));
    },
  );

  test('Saving create cancels one Occurrence, edit keeps it cancelled, delete recalculates', () async {
    final value = await createPlan('saving', endDate: '2026-12-09');
    await addReminder(value.id);
    await refreshPlan(value);
    final todayOccurrence =
        await (database.select(database.savingOccurrences)..where(
              (row) =>
                  row.planId.equals(value.id) &
                  row.scheduledDate.equals('2026-12-08'),
            ))
            .getSingle();
    final tomorrowOccurrence =
        await (database.select(database.savingOccurrences)..where(
              (row) =>
                  row.planId.equals(value.id) &
                  row.scheduledDate.equals('2026-12-09'),
            ))
            .getSingle();
    final todayId = const Fnv1aNotificationIdGenerator().generate(
      ReminderNotificationIdentity(
        reminderConfigurationId: 'reminder-${value.id}',
        occurrenceId: todayOccurrence.id,
      ),
    );

    final saving = await savings.create(
      occurrenceId: todayOccurrence.id,
      amountMinor: 500,
    );
    expect(gateway.pending.map((item) => item.id), isNot(contains(todayId)));
    expect(gateway.pending, hasLength(1));

    await savings.update(
      id: saving.id,
      amountMinor: 600,
      note: 'edited',
      goalId: null,
    );
    expect(gateway.pending.map((item) => item.id), isNot(contains(todayId)));

    expect(await savings.delete(saving.id), isTrue);
    expect(gateway.pending.map((item) => item.id), contains(todayId));
    expect(
      gateway.pending.map((item) => item.id),
      contains(
        const Fnv1aNotificationIdGenerator().generate(
          ReminderNotificationIdentity(
            reminderConfigurationId: 'reminder-${value.id}',
            occurrenceId: tomorrowOccurrence.id,
          ),
        ),
      ),
    );

    final savingAgain = await savings.create(
      occurrenceId: todayOccurrence.id,
      amountMinor: 500,
    );
    now = DateTime.utc(2026, 12, 8, 14); // 21:00 local, after the reminder.
    expect(await savings.delete(savingAgain.id), isTrue);
    expect(gateway.pending.map((item) => item.id), isNot(contains(todayId)));
    expect(gateway.pending, hasLength(1));

    final occurrenceAfter = await (database.select(
      database.savingOccurrences,
    )..where((row) => row.id.equals(todayOccurrence.id))).getSingle();
    expect(occurrenceAfter.scheduledDate, '2026-12-08');
    expect(occurrenceAfter.plannedAmountMinor, 1000);
  });

  test('plan-scoped cancellation preserves another Plan reminder', () async {
    final first = await createPlan('first', endDate: '2026-12-08');
    final second = await createPlan('second', endDate: '2026-12-08');
    await addReminder(first.id);
    await addReminder(second.id);
    await refreshPlan(first);
    await refreshPlan(second);
    expect(gateway.pending, hasLength(2));

    final secondOccurrence = await (database.select(
      database.savingOccurrences,
    )..where((row) => row.planId.equals(second.id))).getSingle();
    final secondId = const Fnv1aNotificationIdGenerator().generate(
      ReminderNotificationIdentity(
        reminderConfigurationId: 'reminder-${second.id}',
        occurrenceId: secondOccurrence.id,
      ),
    );

    await plans.pause(first.id);

    expect(gateway.pending, hasLength(1));
    expect(gateway.pending.single.id, secondId);
  });

  test(
    'Plan edit cancels reminders for eligible Occurrences removed by the edit',
    () async {
      final value = await createPlan('edit', endDate: '2026-12-09');
      await addReminder(value.id);
      await refreshPlan(value);
      expect(gateway.pending, hasLength(2));
      final tomorrow =
          await (database.select(database.savingOccurrences)..where(
                (row) =>
                    row.planId.equals(value.id) &
                    row.scheduledDate.equals('2026-12-09'),
              ))
              .getSingle();
      final removedId = const Fnv1aNotificationIdGenerator().generate(
        ReminderNotificationIdentity(
          reminderConfigurationId: 'reminder-${value.id}',
          occurrenceId: tomorrow.id,
        ),
      );

      await plans.update(plan(id: value.id, endDate: '2026-12-08'));

      expect(gateway.pending, hasLength(1));
      expect(
        gateway.pending.map((item) => item.id),
        isNot(contains(removedId)),
      );
      expect(gateway.cancelled, contains(removedId));
      expect(
        await database.select(database.savingOccurrences).get(),
        hasLength(1),
      );
    },
  );

  test(
    'notification failures do not roll back successful Plan or Saving writes',
    () async {
      final value = await createPlan('failure', endDate: '2026-12-08');
      await addReminder(value.id);
      gateway.scheduleError = StateError('OS scheduler unavailable');

      await refreshPlan(value);
      expect(await plans.getById(value.id), isNotNull);
      gateway.scheduleError = null;
      await refreshPlan(value);
      expect(gateway.pending, hasLength(1));
      gateway.cancelError = StateError('OS cancellation unavailable');
      final occurrence = await (database.select(
        database.savingOccurrences,
      )..where((row) => row.planId.equals(value.id))).getSingle();
      final saving = await savings.create(
        occurrenceId: occurrence.id,
        amountMinor: 500,
      );

      expect(saving.amountMinor, 500);
      expect(await savings.getById(saving.id), isNotNull);
      expect(await database.select(database.savings).get(), hasLength(1));
      expect(gateway.pending, hasLength(1));
    },
  );
}

class BangkokTimezoneResolver implements DeviceTimezoneResolver {
  const BangkokTimezoneResolver();

  @override
  Future<String> currentTimezoneId() async => 'Asia/Bangkok';
}

class FakeGateway implements NotificationSchedulingGateway {
  final pending = <PendingNotification>[];
  final cancelled = <int>[];
  Object? scheduleError;
  Object? cancelError;

  @override
  Future<List<PendingNotification>> pendingNotifications() async => [
    ...pending,
  ];

  @override
  Future<void> schedule(ReminderScheduleCandidate candidate) async {
    if (scheduleError case final error?) throw error;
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
