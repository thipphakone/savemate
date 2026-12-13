import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/adapters/flutter_local_notifications_adapter.dart';
import '../../data/datasources/notification_local_data_source.dart';
import '../../data/services/flutter_device_timezone_resolver.dart';
import '../../data/services/notification_timezone_database.dart';
import '../../domain/services/device_timezone_resolver.dart';
import '../../domain/services/notification_permission_manager.dart';
import '../../domain/services/reminder_configuration_manager.dart';
import '../../domain/entities/reminder_configuration.dart';
import '../../domain/repositories/reminder_configuration_repository.dart';
import '../../domain/services/notification_lifecycle_synchronizer.dart';
import '../../domain/services/notification_scheduling_gateway.dart';
import '../../domain/services/pending_notification_manager.dart';
import '../../domain/services/reminder_lifecycle_coordinator.dart';
import '../../domain/repositories/reminder_schedule_repository.dart';
import '../../domain/services/reminder_scheduling_policy.dart';
import '../../domain/services/stable_notification_id_generator.dart';

final flutterLocalNotificationsAdapterProvider =
    Provider<FlutterLocalNotificationsAdapter>(
      (ref) => FlutterLocalNotificationsAdapter(),
    );

final notificationPlatformAdapterProvider =
    Provider<NotificationPermissionGateway>(
      (ref) => ref.watch(flutterLocalNotificationsAdapterProvider),
    );

final notificationSchedulingGatewayProvider =
    Provider<NotificationSchedulingGateway>(
      (ref) => ref.watch(flutterLocalNotificationsAdapterProvider),
    );

final notificationTimezoneDatabaseProvider =
    Provider<NotificationTimezoneDatabase>((ref) {
      final database = NotificationTimezoneDatabase()..initialize();
      return database;
    });

final deviceTimezoneResolverProvider = Provider<DeviceTimezoneResolver>(
  (ref) => FlutterDeviceTimezoneResolver(
    database: ref.watch(notificationTimezoneDatabaseProvider),
  ),
);

final notificationIdGeneratorProvider = Provider<NotificationIdGenerator>(
  (ref) => const Fnv1aNotificationIdGenerator(),
);

final reminderSchedulingPolicyProvider = Provider<ReminderSchedulingPolicy>((
  ref,
) {
  ref.watch(notificationTimezoneDatabaseProvider);
  return ReminderSchedulingPolicy(
    idGenerator: ref.watch(notificationIdGeneratorProvider),
  );
});

final pendingNotificationManagerProvider = Provider<PendingNotificationManager>(
  (ref) => PendingNotificationManager(
    gateway: ref.watch(notificationSchedulingGatewayProvider),
    permissionStatus: () =>
        ref.read(notificationPermissionManagerProvider).permissionStatus(),
  ),
);

final notificationLocalDataSourceProvider =
    Provider<NotificationLocalDataSource>(
      (ref) => NotificationLocalDataSource(ref.watch(databaseProvider)),
    );

final reminderConfigurationRepositoryProvider =
    Provider<ReminderConfigurationRepository>(
      (ref) => ref.watch(notificationLocalDataSourceProvider),
    );

final reminderConfigurationProvider =
    FutureProvider.family<ReminderConfiguration?, String>((ref, planId) {
      return ref
          .watch(reminderConfigurationRepositoryProvider)
          .getByPlanId(planId);
    });

final reminderConfigurationManagerProvider =
    Provider<ReminderConfigurationManager>(
      (ref) => ReminderConfigurationManager(
        repository: ref.watch(reminderConfigurationRepositoryProvider),
        permissionManager: ref.watch(notificationPermissionManagerProvider),
        synchronizer: ref.watch(notificationLifecycleSynchronizerProvider),
      ),
    );

final reminderScheduleRepositoryProvider = Provider<ReminderScheduleRepository>(
  (ref) => ref.watch(notificationLocalDataSourceProvider),
);

final notificationLifecycleSynchronizerProvider =
    Provider<NotificationLifecycleSynchronizer>(
      (ref) => ReminderLifecycleCoordinator(
        repository: ref.watch(reminderScheduleRepositoryProvider),
        timezoneResolver: ref.watch(deviceTimezoneResolverProvider),
        policy: ref.watch(reminderSchedulingPolicyProvider),
        pendingManager: ref.watch(pendingNotificationManagerProvider),
      ),
    );

final notificationPermissionRequestHistoryProvider =
    Provider<PermissionRequestHistory>(
      (ref) => SharedPreferencesPermissionRequestHistory(),
    );

final notificationPermissionManagerProvider =
    Provider<NotificationPermissionManager>(
      (ref) => NotificationPermissionManager(
        gateway: ref.watch(notificationPlatformAdapterProvider),
        requestHistory: ref.watch(notificationPermissionRequestHistoryProvider),
      ),
    );

final notificationInitializationProvider = FutureProvider<void>(
  (ref) => ref.watch(notificationPermissionManagerProvider).initialize(),
);

final notificationPermissionStatusProvider =
    FutureProvider<NotificationPermissionStatus>(
      (ref) =>
          ref.watch(notificationPermissionManagerProvider).permissionStatus(),
    );
