import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:savemate/core/database/app_database.dart' hide SavingPlan;
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';
import 'package:savemate/features/dashboard/presentation/dashboard_page.dart';
import 'package:savemate/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/savings/presentation/providers/savings_providers.dart';

void main() {
  testWidgets('shows independent dashboard sections and empty states', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) => database),
        deviceTimezoneChangeEventsProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
        localCalendarTimerFactoryProvider.overrideWith(
          (ref) =>
              (duration, callback) => Timer(Duration.zero, () {}),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DashboardPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total savings'), findsOneWidget);
    expect(find.text('No savings yet'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('My plans'), 250);
    expect(find.text('No active plans'), findsOneWidget);
    await tester.scrollUntilVisible(find.text("Today's progress"), 250);
    expect(find.text("Today's progress"), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Missed savings'), 250);
    expect(find.text('Missed savings'), findsOneWidget);
    expect(find.text('You are up to date'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Recent savings'), 250);
    expect(find.text('Recent savings'), findsOneWidget);
    expect(find.text('No recent activity'), findsOneWidget);
  });

  testWidgets('My Plans shows totals and navigates to track and View All', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final plan = SavingPlan(
      id: 'plan-dashboard',
      name: 'Rainy day fund',
      frequency: SavingFrequency.daily,
      amountMinor: 1500,
      currencyCode: 'LAK',
      startDate: '2026-01-01',
      timezoneId: 'Asia/Bangkok',
      createdAt: now,
      updatedAt: now,
    );
    final container = ProviderContainer(
      overrides: [
        savingTotalsByCurrencyProvider.overrideWith(
          (ref) async => {'LAK': 750},
        ),
        dashboardActivePlanCountProvider.overrideWith((ref) async => 1),
        dashboardMyPlansProvider.overrideWith(
          (ref) async => [
            DashboardPlanSummary(
              plan: plan,
              totalsByCurrency: const {'LAK': 750},
              savingCount: 2,
            ),
          ],
        ),
        dashboardTodayOccurrencesProvider.overrideWith((ref) async => []),
        dashboardMissedOccurrencesProvider.overrideWith((ref) async => []),
        recentSavingActivitiesProvider.overrideWith((ref) async => []),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const DashboardPage()),
        GoRoute(
          path: '/plans',
          builder: (_, _) => const Scaffold(body: Text('All plans route')),
        ),
        GoRoute(
          path: '/plans/:planId/occurrences',
          builder: (_, state) => Scaffold(
            body: Text('Tracking ${state.pathParameters['planId']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Rainy day fund'), 250);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Daily'), findsOneWidget);
    expect(find.text('Planned 1.500 LAK'), findsOneWidget);
    expect(find.text('750 LAK'), findsNWidgets(2));
    expect(find.text('2 Saving records'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('View all'), 250);
    await tester.tap(find.text('View all'));
    await tester.pumpAndSettle();
    expect(find.text('All plans route'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Track occurrences'), 250);
    await tester.tap(find.text('Track occurrences'));
    await tester.pumpAndSettle();
    expect(find.text('Tracking plan-dashboard'), findsOneWidget);
  });

  testWidgets('Dashboard section error exposes a working retry action', (
    tester,
  ) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    var attempts = 0;
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) => database),
        deviceTimezoneChangeEventsProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
        localCalendarTimerFactoryProvider.overrideWith(
          (ref) =>
              (duration, callback) => Timer(Duration.zero, () {}),
        ),
        savingTotalsByCurrencyProvider.overrideWith((ref) async {
          attempts++;
          if (attempts == 1) throw StateError('temporary read error');
          return {'USD': 1234};
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DashboardPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load this section.'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('12,34 USD'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets('Dashboard section shows loading while its data is pending', (
    tester,
  ) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    final totalsCompleter = Completer<Map<String, int>>();
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) => database),
        deviceTimezoneChangeEventsProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
        localCalendarTimerFactoryProvider.overrideWith(
          (ref) =>
              (duration, callback) => Timer(Duration.zero, () {}),
        ),
        savingTotalsByCurrencyProvider.overrideWith(
          (ref) => totalsCompleter.future,
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DashboardPage()),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    totalsCompleter.complete({'USD': 1000});
    await tester.pumpAndSettle();
    expect(find.text('10,00 USD'), findsOneWidget);
  });
}
