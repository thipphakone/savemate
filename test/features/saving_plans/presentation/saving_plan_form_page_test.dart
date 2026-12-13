import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart' show Value;
import 'package:savemate/core/database/app_database.dart' hide SavingPlan;
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:savemate/features/saving_plans/presentation/saving_plan_form_page.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/notifications/domain/services/notification_lifecycle_synchronizer.dart';
import 'package:savemate/features/notifications/domain/services/notification_permission_manager.dart';
import 'package:savemate/features/notifications/domain/services/pending_notification_manager.dart';
import 'package:savemate/features/notifications/presentation/providers/notification_providers.dart';

void main() {
  testWidgets('shows validation errors before creating an incomplete plan', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SavingPlanFormPage())),
    );

    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView), const Offset(0, -1000), 2000);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create plan').first);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView), const Offset(0, 1000), 2000);
    await tester.pumpAndSettle();

    expect(find.text('Enter a plan name.'), findsOneWidget);
    expect(
      find.text('Enter a positive amount with up to 0 decimal places.'),
      findsOneWidget,
    );
  });

  testWidgets('creates a saving plan and its initial occurrences', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWith((ref) => database),
          deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        ],
        child: const MaterialApp(home: SavingPlanFormPage()),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Plan name'),
      'Daily',
    );
    await tester.enterText(find.byType(TextFormField).at(1), '100');
    await tester.fling(find.byType(ListView), const Offset(0, -1000), 2000);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create plan').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create plan').last);
    await tester.pumpAndSettle();

    expect(await database.select(database.savingPlans).get(), hasLength(1));
    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(90),
    );
    expect(await database.select(database.notifications).get(), isEmpty);
  });

  testWidgets(
    'creates an enabled reminder and retains it when permission is denied',
    (tester) async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      final permission = _TestPermissionManager(
        NotificationPermissionStatus.denied,
      );
      final synchronizer = _TestSynchronizer();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWith((ref) => database),
            deviceTimezoneIdProvider.overrideWith(
              (ref) async => 'Asia/Bangkok',
            ),
            notificationPermissionManagerProvider.overrideWith(
              (ref) => permission.manager,
            ),
            notificationLifecycleSynchronizerProvider.overrideWith(
              (ref) => synchronizer,
            ),
          ],
          child: const MaterialApp(home: SavingPlanFormPage()),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Plan name'),
        'Reminder plan',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '100');
      await tester.fling(find.byType(ListView), const Offset(0, -1000), 2000);
      await tester.pumpAndSettle();
      expect(find.text('Reminder'), findsOneWidget);
      await tester.tap(
        find.ancestor(
          of: find.text('Reminder'),
          matching: find.byType(SwitchListTile),
        ),
      );
      await tester.pumpAndSettle();
      await tester.fling(find.byType(ListView), const Offset(0, -1000), 2000);
      await tester.tap(find.text('Create plan').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create plan').last);
      await tester.pumpAndSettle();

      final configs = await database.select(database.notifications).get();
      expect(configs, hasLength(1));
      expect(configs.single.enabled, isTrue);
      expect(configs.single.daysBefore, 1);
      expect(configs.single.reminderTime, '08:00');
      expect(permission.requestCalls, 1);
      expect(synchronizer.planIds, hasLength(1));
      await tester.fling(find.byType(ListView), const Offset(0, -300), 1000);
      await tester.pumpAndSettle();
      expect(find.textContaining('Notifications are blocked'), findsOneWidget);
    },
  );

  testWidgets(
    'loads existing Reminder settings without requesting permission',
    (tester) async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      final plan = SavingPlan(
        id: 'plan',
        name: 'Existing',
        frequency: SavingFrequency.daily,
        amountMinor: 100,
        currencyCode: 'LAK',
        startDate: '2026-12-08',
        timezoneId: 'Asia/Bangkok',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      await database
          .into(database.savingPlans)
          .insert(
            SavingPlansCompanion.insert(
              id: plan.id,
              name: plan.name,
              frequency: 'daily',
              amountMinor: 100,
              currencyCode: 'LAK',
              startDate: plan.startDate,
              timezoneId: plan.timezoneId,
            ),
          );
      await database
          .into(database.notifications)
          .insert(
            NotificationsCompanion.insert(
              id: 'config',
              planId: plan.id,
              reminderTime: '09:30',
              daysBefore: const Value(2),
            ),
          );
      final permission = _TestPermissionManager(
        NotificationPermissionStatus.granted,
      );
      final synchronizer = _TestSynchronizer();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWith((ref) => database),
            deviceTimezoneIdProvider.overrideWith(
              (ref) async => 'Asia/Bangkok',
            ),
            notificationPermissionManagerProvider.overrideWith(
              (ref) => permission.manager,
            ),
            notificationLifecycleSynchronizerProvider.overrideWith(
              (ref) => synchronizer,
            ),
          ],
          child: MaterialApp(home: SavingPlanFormPage(initialPlan: plan)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.fling(find.byType(ListView), const Offset(0, -1000), 2000);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not load reminder settings'),
        findsNothing,
      );
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile).last).value,
        isTrue,
      );
      expect(find.text('2 days'), findsOneWidget);
      expect(find.text('9:30 AM'), findsOneWidget);
      expect(find.text('Notifications are allowed.'), findsOneWidget);
      expect(permission.requestCalls, 0);

      await tester.tap(
        find.ancestor(
          of: find.text('Reminder'),
          matching: find.byType(SwitchListTile),
        ),
      );
      await tester.fling(find.byType(ListView), const Offset(0, -1000), 2000);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      final saved = await database.select(database.notifications).getSingle();
      expect(saved.enabled, isFalse);
      expect(saved.daysBefore, 2);
      expect(saved.reminderTime, '09:30');
      expect(permission.requestCalls, 0);
      expect(synchronizer.planIds, ['plan']);
    },
  );

  testWidgets('smart plan form previews an exact target allocation', (
    tester,
  ) async {
    final plan = SavingPlan(
      id: 'smart-plan',
      name: 'Short target',
      frequency: SavingFrequency.daily,
      amountMinor: 100,
      currencyCode: 'LAK',
      startDate: '2026-11-10',
      endDate: '2026-11-10',
      scheduleConfig: const {
        'calculatorMode': 'target',
        'targetAmountMinor': 100,
        'interval': 1,
      },
      timezoneId: 'Asia/Bangkok',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    await tester.pumpWidget(
      MaterialApp(home: SavingPlanFormPage(initialPlan: plan)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Calculation preview'), findsOneWidget);
    expect(find.textContaining('1 occurrence · 2026-11-10'), findsOneWidget);
    expect(find.text('Allocated total 100 LAK'), findsOneWidget);
  });
}

class _TestPermissionManager extends NotificationPermissionManager {
  _TestPermissionManager(this.status)
    : super(gateway: _TestPermissionGateway(), requestHistory: _TestHistory());

  final NotificationPermissionStatus status;
  int requestCalls = 0;

  NotificationPermissionManager get manager => this;

  @override
  Future<NotificationPermissionStatus> permissionStatus() async => status;

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestCalls++;
    return status;
  }
}

class _TestPermissionGateway implements NotificationPermissionGateway {
  @override
  Future<void> initialize() async {}

  @override
  Future<NotificationPermissionStatus> getPermissionStatus({
    required bool permissionRequestAttempted,
  }) async => NotificationPermissionStatus.granted;

  @override
  Future<NotificationPermissionStatus> requestPermission() async =>
      NotificationPermissionStatus.granted;
}

class _TestHistory implements PermissionRequestHistory {
  @override
  Future<bool> get wasRequested async => false;

  @override
  Future<void> markRequested() async {}
}

class _TestSynchronizer implements NotificationLifecycleSynchronizer {
  final planIds = <String>[];

  @override
  Future<NotificationLifecycleSyncResult> reconcilePlan(String planId) async {
    planIds.add(planId);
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
