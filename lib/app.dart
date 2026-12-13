import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/platform/device_timezone_events.dart';
import 'features/notifications/domain/services/notification_permission_manager.dart';
import 'features/notifications/domain/services/notification_lifecycle_synchronizer.dart';
import 'features/notifications/presentation/providers/notification_providers.dart';
import 'features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'features/savings/presentation/providers/savings_providers.dart';

final timezoneChangeRefreshProvider = Provider<void>((ref) {
  ref.listen(deviceTimezoneChangeEventsProvider, (previous, next) {
    if (!next.hasValue || previous?.value == next.value) return;
    ref.invalidate(deviceTimezoneIdProvider);
    _refreshPlansAndReconcileNotifications(
      ref.read(savingPlanTimezoneRefreshProvider.future),
      ref.read(notificationLifecycleSynchronizerProvider),
      'timezone change',
    );
  });
});

final notificationStartupProvider = FutureProvider<void>((ref) async {
  await ref.read(notificationInitializationProvider.future);
  ref.read(notificationTimezoneDatabaseProvider).initialize();
  await ref.read(deviceTimezoneIdProvider.future);
  await ref.read(savingPlanTimezoneRefreshProvider.future);
  final result = await ref
      .read(notificationLifecycleSynchronizerProvider)
      .reconcileAll();
  _logNotificationSyncResult('startup', result);
});

void _refreshPlansAndReconcileNotifications(
  Future<void> refresh,
  NotificationLifecycleSynchronizer synchronizer,
  String reason,
) {
  unawaited(() async {
    try {
      await refresh;
      _logNotificationSyncResult(reason, await synchronizer.reconcileAll());
    } catch (error, stackTrace) {
      debugPrint('Could not reconcile reminders after $reason: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }());
}

void _logNotificationSyncResult(
  String reason,
  NotificationLifecycleSyncResult result,
) {
  if (!result.succeeded) {
    debugPrint(
      'Notification reconciliation after $reason was incomplete: '
      '${result.error ?? result.reconciliation}',
    );
  }
}

class SaveMateApp extends ConsumerStatefulWidget {
  const SaveMateApp({super.key});

  @override
  ConsumerState<SaveMateApp> createState() => _SaveMateAppState();
}

class _SaveMateAppState extends ConsumerState<SaveMateApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        ref.invalidate(deviceTimezoneIdProvider);
        ref.invalidate(localCalendarDateProvider);
        ref.invalidate(notificationPermissionStatusProvider);
        unawaited(
          ref.read(notificationPermissionStatusProvider.future).catchError((
            Object error,
            StackTrace stackTrace,
          ) {
            debugPrint(
              'Could not refresh notification permission status: $error',
            );
            return NotificationPermissionStatus.unknown;
          }),
        );
        _refreshPlansAndReconcileNotifications(
          ref.read(savingPlanTimezoneRefreshProvider.future),
          ref.read(notificationLifecycleSynchronizerProvider),
          'app resume',
        );
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(timezoneChangeRefreshProvider);
    ref.listen(notificationStartupProvider, (previous, next) {
      if (next.hasError) {
        debugPrint('Notification startup reconciliation failed: ${next.error}');
      }
    });
    return MaterialApp.router(
      title: 'SaveMate',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      routerConfig: appRouter,
    );
  }
}
