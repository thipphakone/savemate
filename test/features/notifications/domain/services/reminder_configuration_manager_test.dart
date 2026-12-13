import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/features/notifications/data/datasources/notification_local_data_source.dart';
import 'package:savemate/features/notifications/domain/entities/reminder_configuration.dart';
import 'package:savemate/features/notifications/domain/services/notification_lifecycle_synchronizer.dart';
import 'package:savemate/features/notifications/domain/services/notification_permission_manager.dart';
import 'package:savemate/features/notifications/domain/services/pending_notification_manager.dart';
import 'package:savemate/features/notifications/domain/services/reminder_configuration_manager.dart';

void main() {
  late AppDatabase database;
  late NotificationLocalDataSource repository;
  late _PermissionGateway gateway;
  late _RequestHistory history;
  late _Synchronizer synchronizer;
  late ReminderConfigurationManager manager;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan',
            name: 'Plan',
            frequency: 'daily',
            amountMinor: 100,
            currencyCode: 'LAK',
            startDate: '2026-12-08',
            timezoneId: 'Asia/Bangkok',
          ),
        );
    repository = NotificationLocalDataSource(database);
    gateway = _PermissionGateway();
    history = _RequestHistory();
    synchronizer = _Synchronizer();
    manager = ReminderConfigurationManager(
      repository: repository,
      permissionManager: NotificationPermissionManager(
        gateway: gateway,
        requestHistory: history,
      ),
      synchronizer: synchronizer,
    );
  });

  tearDown(() async => database.close());

  ReminderConfiguration config({bool enabled = true}) => ReminderConfiguration(
    id: 'config',
    planId: 'plan',
    enabled: enabled,
    daysBefore: 1,
    reminderTime: '08:00',
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  test(
    'first enable requests permission after saving and reconciles',
    () async {
      gateway.requestResult = NotificationPermissionStatus.denied;

      final status = await manager.save(config());

      expect(status, NotificationPermissionStatus.denied);
      expect((await repository.getByPlanId('plan'))?.enabled, isTrue);
      expect(gateway.requestCalls, 1);
      expect(synchronizer.planIds, ['plan']);
    },
  );

  test(
    'editing an enabled configuration does not request permission again',
    () async {
      await repository.save(config());
      await manager.save(config());

      expect(gateway.requestCalls, 0);
      expect(gateway.statusCalls, 1);
      expect(synchronizer.planIds, ['plan']);
    },
  );

  test(
    'disabling reconciles only the selected Plan and retains its values',
    () async {
      await repository.save(config());

      await manager.setEnabled('plan', false);

      final result = await repository.getByPlanId('plan');
      expect(result?.enabled, isFalse);
      expect(result?.daysBefore, 1);
      expect(result?.reminderTime, '08:00');
      expect(synchronizer.planIds, ['plan']);
    },
  );

  test('permission failure does not undo the saved configuration', () async {
    gateway.statusError = StateError('platform unavailable');

    await manager.save(config());

    expect((await repository.getByPlanId('plan'))?.enabled, isTrue);
    expect(synchronizer.planIds, ['plan']);
  });

  test('delete removes the configuration and reconciles its Plan', () async {
    await repository.save(config());

    await manager.deleteByPlanId('plan');

    expect(await repository.getByPlanId('plan'), isNull);
    expect(synchronizer.planIds, ['plan']);
  });

  test(
    'synchronization failure does not roll back configuration changes',
    () async {
      synchronizer.error = StateError('platform unavailable');

      await manager.save(config(enabled: false));

      expect((await repository.getByPlanId('plan'))?.enabled, isFalse);
      expect(synchronizer.planIds, ['plan']);
    },
  );
}

class _PermissionGateway implements NotificationPermissionGateway {
  NotificationPermissionStatus requestResult =
      NotificationPermissionStatus.granted;
  NotificationPermissionStatus currentStatus =
      NotificationPermissionStatus.notDetermined;
  Object? statusError;
  int requestCalls = 0;
  int statusCalls = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<NotificationPermissionStatus> getPermissionStatus({
    required bool permissionRequestAttempted,
  }) async {
    statusCalls++;
    if (statusError != null) throw statusError!;
    return currentStatus;
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestCalls++;
    currentStatus = requestResult;
    return requestResult;
  }
}

class _RequestHistory implements PermissionRequestHistory {
  @override
  Future<bool> get wasRequested async => false;

  @override
  Future<void> markRequested() async {}
}

class _Synchronizer implements NotificationLifecycleSynchronizer {
  final planIds = <String>[];
  Object? error;

  @override
  Future<NotificationLifecycleSyncResult> reconcilePlan(String planId) async {
    planIds.add(planId);
    if (error != null) throw error!;
    return const NotificationLifecycleSyncResult(
      reconciliation: NotificationReconciliationResult(
        candidates: [],
        cancellationErrors: {},
      ),
    );
  }

  @override
  Future<NotificationLifecycleSyncResult> reconcileAll() async =>
      reconcilePlan('all');

  @override
  Future<NotificationLifecycleSyncResult> reconcileOccurrence(
    String occurrenceId,
  ) async => reconcilePlan(occurrenceId);
}
