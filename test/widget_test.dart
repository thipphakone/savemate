import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:savemate/app.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';
import 'package:savemate/features/notifications/domain/services/notification_lifecycle_synchronizer.dart';
import 'package:savemate/features/notifications/domain/services/pending_notification_manager.dart';
import 'package:savemate/features/notifications/domain/services/notification_permission_manager.dart';
import 'package:savemate/features/notifications/presentation/providers/notification_providers.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/savings/presentation/providers/savings_providers.dart';

void main() {
  testWidgets(
    'startup, app resume, and timezone changes reconcile notifications',
    (WidgetTester tester) async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      final timezoneEvents = StreamController<int>.broadcast();
      addTearDown(timezoneEvents.close);
      final synchronizer = FakeLifecycleSynchronizer();
      var permissionChecks = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWith((ref) => database),
            notificationInitializationProvider.overrideWith((ref) async {}),
            notificationLifecycleSynchronizerProvider.overrideWith(
              (ref) => synchronizer,
            ),
            notificationPermissionStatusProvider.overrideWith((ref) async {
              permissionChecks++;
              return NotificationPermissionStatus.granted;
            }),
            deviceTimezoneChangeEventsProvider.overrideWith(
              (ref) => timezoneEvents.stream,
            ),
            deviceTimezoneIdProvider.overrideWith(
              (ref) async => 'Asia/Bangkok',
            ),
            savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
            localCalendarTimerFactoryProvider.overrideWith(
              (ref) =>
                  (duration, callback) => Timer(Duration.zero, () {}),
            ),
          ],
          child: const SaveMateApp(),
        ),
      );

      expect(find.byType(MaterialApp), findsOneWidget);
      await tester.pumpAndSettle();
      expect(synchronizer.fullReconciliations, 1);

      timezoneEvents.add(1);
      await tester.pumpAndSettle();
      expect(synchronizer.fullReconciliations, 2);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(permissionChecks, 1);
      expect(synchronizer.fullReconciliations, 3);

      expect(find.byType(MaterialApp), findsOneWidget);
    },
  );

  testWidgets('notification startup failure does not block app rendering', (
    WidgetTester tester,
  ) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWith((ref) => database),
          notificationInitializationProvider.overrideWith(
            (ref) async => throw StateError('plugin init failed'),
          ),
          deviceTimezoneChangeEventsProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
          localCalendarTimerFactoryProvider.overrideWith(
            (ref) =>
                (duration, callback) => Timer(Duration.zero, () {}),
          ),
        ],
        child: const SaveMateApp(),
      ),
    );

    expect(find.byType(MaterialApp), findsOneWidget);
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}

class FakeLifecycleSynchronizer implements NotificationLifecycleSynchronizer {
  var fullReconciliations = 0;

  @override
  Future<NotificationLifecycleSyncResult> reconcileAll() async {
    fullReconciliations++;
    return const NotificationLifecycleSyncResult(
      reconciliation: NotificationReconciliationResult(
        candidates: [],
        cancellationErrors: {},
      ),
    );
  }

  @override
  Future<NotificationLifecycleSyncResult> reconcileOccurrence(
    String occurrenceId,
  ) => reconcileAll();

  @override
  Future<NotificationLifecycleSyncResult> reconcilePlan(String planId) =>
      reconcileAll();
}
