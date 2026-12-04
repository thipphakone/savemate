import 'package:drift/native.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:savemate/features/saving_plans/presentation/archived_saving_plans_page.dart';
import 'package:savemate/features/saving_plans/presentation/saving_plans_page.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/savings/presentation/saving_occurrences_page.dart';

void main() {
  testWidgets(
    'refreshes the cached Archived Plans result after archiving a plan',
    (tester) async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      await _insertPlan(
        database,
        id: 'plan-to-archive',
        name: 'Plan to archive',
        status: 'active',
      );

      final router = GoRouter(
        initialLocation: '/plans',
        routes: [
          GoRoute(path: '/plans', builder: (_, _) => const SavingPlansPage()),
          GoRoute(
            path: '/plans/archived',
            builder: (_, _) => const ArchivedSavingPlansPage(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWith((ref) => database),
            deviceTimezoneIdProvider.overrideWith(
              (ref) async => 'Asia/Bangkok',
            ),
            savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archived'));
      await tester.pumpAndSettle();
      expect(find.text('No archived plans'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Archive'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Archive “Plan to archive”? It will be removed from active Dashboard sections. Existing occurrences and savings history will be preserved.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(
        (await database.select(database.savingPlans).get()).single.status,
        'active',
      );
      await tester.tap(find.widgetWithText(TextButton, 'Archive'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archived'));
      await tester.pumpAndSettle();
      expect(find.text('Plan to archive'), findsOneWidget);
    },
  );

  testWidgets('filters archived plans and opens their existing occurrences', (
    tester,
  ) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await _insertPlan(
      database,
      id: 'archived-1',
      name: 'Old plan',
      status: 'archived',
    );
    await _insertPlan(
      database,
      id: 'active-1',
      name: 'Current plan',
      status: 'active',
    );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'occurrence-archived-1',
            planId: 'archived-1',
            scheduledDate: '2026-11-15',
            plannedAmountMinor: 1000,
            currencyCode: 'THB',
          ),
        );

    final router = GoRouter(
      initialLocation: '/plans',
      routes: [
        GoRoute(path: '/plans', builder: (_, _) => const SavingPlansPage()),
        GoRoute(
          path: '/plans/archived',
          builder: (_, _) => const ArchivedSavingPlansPage(),
        ),
        GoRoute(
          path: '/plans/:planId/occurrences',
          builder: (_, state) => SavingOccurrencesPage(
            planId: state.pathParameters['planId']!,
            planName: state.extra! as String,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWith((ref) => database),
          deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
          savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.text('Old plan'), findsOneWidget);
    expect(find.text('Current plan'), findsNothing);
    expect(find.text('Archived'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Track'));
    await tester.pumpAndSettle();

    expect(find.text('Old plan'), findsOneWidget);
    expect(find.text('2026-11-15'), findsOneWidget);
    await tester.tap(find.text('Record saving'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record saving').last);
    await tester.pumpAndSettle();

    expect(await database.select(database.savings).get(), hasLength(1));
    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(1),
    );
  });

  testWidgets('restores archived plans to their saved statuses', (
    tester,
  ) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await _insertPlan(
      database,
      id: 'active-restore',
      name: 'Was active',
      status: 'archived',
      statusBeforeArchive: 'active',
    );
    await _insertPlan(
      database,
      id: 'paused-restore',
      name: 'Was paused',
      status: 'archived',
      statusBeforeArchive: 'paused',
    );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'saved-history',
            planId: 'active-restore',
            scheduledDate: '2026-11-01',
            plannedAmountMinor: 1000,
            currencyCode: 'THB',
          ),
        );
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saved-history-record',
            occurrenceId: 'saved-history',
            amountMinor: 1250,
            currencyCode: 'THB',
          ),
        );
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) => database),
        deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '/plans/archived',
      routes: [
        GoRoute(
          path: '/plans/archived',
          builder: (_, _) => const ArchivedSavingPlansPage(),
        ),
        GoRoute(path: '/plans', builder: (_, _) => const SavingPlansPage()),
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

    expect(find.text('Was Active before archiving'), findsOneWidget);
    expect(find.text('Was Paused before archiving'), findsOneWidget);
    expect(find.text('12,50 THB'), findsOneWidget);
    expect(find.text('1 Saving record'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Restore').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Restore “Was active”'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Restore').last);
    await tester.pumpAndSettle();

    expect(
      (await database.select(database.savingPlans).get())
          .singleWhere((plan) => plan.id == 'active-restore')
          .status,
      'active',
    );
    expect(await container.read(dashboardActivePlanCountProvider.future), 1);
    expect(find.text('0 THB'), findsOneWidget);
    expect(find.text('0 Saving records'), findsOneWidget);
    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(91),
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Restore').last);
    await tester.pumpAndSettle();
    final plans = await database.select(database.savingPlans).get();
    expect(
      plans.singleWhere((plan) => plan.id == 'paused-restore').status,
      'paused',
    );
    expect(await container.read(dashboardActivePlanCountProvider.future), 1);
    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(91),
    );
  });
}

Future<void> _insertPlan(
  AppDatabase database, {
  required String id,
  required String name,
  required String status,
  String? statusBeforeArchive,
}) async {
  await database
      .into(database.savingPlans)
      .insert(
        SavingPlansCompanion.insert(
          id: id,
          name: name,
          frequency: 'daily',
          amountMinor: 1000,
          currencyCode: 'THB',
          startDate: '2026-11-01',
          scheduleConfig: const Value('{}'),
          timezoneId: 'Asia/Bangkok',
          status: Value(status),
          statusBeforeArchive: Value(statusBeforeArchive),
          createdAt: Value(DateTime(2026, 11, 1)),
          updatedAt: Value(DateTime(2026, 11, 1)),
        ),
      );
}
