import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart' hide SavingPlan;
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:savemate/features/savings/domain/entities/saving_plan_total.dart';
import 'package:savemate/features/savings/presentation/providers/savings_providers.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/saving_plans/presentation/saving_plans_page.dart';

void main() {
  testWidgets('Saving Plan cards label Active and Paused with icons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    SavingPlan makePlan(String id, SavingPlanStatus status) => SavingPlan(
      id: id,
      name: '$id plan',
      frequency: SavingFrequency.daily,
      amountMinor: 25000,
      currencyCode: 'LAK',
      startDate: '2026-01-01',
      timezoneId: 'Asia/Bangkok',
      status: status,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savingTotalsByPlanProvider.overrideWith((ref) async => []),
          savingPlansProvider.overrideWith(
            (ref) async => [
              makePlan('active', SavingPlanStatus.active),
              makePlan('paused', SavingPlanStatus.paused),
            ],
          ),
        ],
        child: const MaterialApp(home: SavingPlansPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_outline), findsNWidgets(2));
    expect(find.byIcon(Icons.pause_circle_outline), findsNWidgets(2));
    expect(find.textContaining('LAK'), findsNWidgets(2));

    expect(find.text('Track'), findsNWidgets(2));
    expect(find.text('Edit'), findsNWidgets(2));
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Archive'), findsNWidgets(2));
    expect(find.text('Complete'), findsNWidgets(2));
    expect(find.byType(PopupMenuButton<String>), findsOneWidget);
  });

  testWidgets('Saving Plans empty state offers plan creation', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savingPlansProvider.overrideWith((ref) async => []),
          savingTotalsByPlanProvider.overrideWith((ref) async => []),
        ],
        child: const MaterialApp(home: SavingPlansPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No saving plans yet'), findsOneWidget);
    expect(find.text('Create plan'), findsOneWidget);
  });

  testWidgets('Target Reached is shown without changing Active status', (
    tester,
  ) async {
    final now = DateTime.now();
    final plan = SavingPlan(
      id: 'target-plan',
      name: 'Target plan',
      frequency: SavingFrequency.daily,
      amountMinor: 100,
      currencyCode: 'LAK',
      startDate: '2026-01-01',
      scheduleConfig: const {
        'calculatorMode': 'target',
        'targetAmountMinor': 1000,
        'interval': 1,
      },
      timezoneId: 'Asia/Bangkok',
      createdAt: now,
      updatedAt: now,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savingPlansProvider.overrideWith((ref) async => [plan]),
          savingTotalsByPlanProvider.overrideWith(
            (ref) async => [
              const SavingPlanTotal(
                planId: 'target-plan',
                currencyCode: 'LAK',
                amountMinor: 1000,
                savingCount: 1,
              ),
            ],
          ),
        ],
        child: const MaterialApp(home: SavingPlansPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Target reached'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Complete'), findsOneWidget);
  });

  testWidgets('Canceling manual completion leaves the plan Active', (
    tester,
  ) async {
    final now = DateTime.now();
    final plan = SavingPlan(
      id: 'active-plan',
      name: 'Active plan',
      frequency: SavingFrequency.daily,
      amountMinor: 100,
      currencyCode: 'LAK',
      startDate: '2026-01-01',
      timezoneId: 'Asia/Bangkok',
      createdAt: now,
      updatedAt: now,
    );
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: plan.id,
            name: plan.name,
            frequency: 'daily',
            amountMinor: plan.amountMinor,
            currencyCode: plan.currencyCode,
            startDate: plan.startDate,
            timezoneId: plan.timezoneId,
          ),
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWith((ref) => database),
          deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
          savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
        ],
        child: const MaterialApp(home: SavingPlansPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Complete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(
      (await database.select(database.savingPlans).get()).single.status,
      'active',
    );
  });

  testWidgets('Pause, Resume, and Archive quick actions persist status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    for (final (id, status) in [
      ('active-plan', 'active'),
      ('paused-plan', 'paused'),
    ]) {
      await database
          .into(database.savingPlans)
          .insert(
            SavingPlansCompanion.insert(
              id: id,
              name: id,
              frequency: 'daily',
              amountMinor: 1000,
              currencyCode: 'LAK',
              startDate: '2026-01-01',
              timezoneId: 'Asia/Bangkok',
              status: Value(status),
            ),
          );
    }
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) => database),
        deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SavingPlansPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Pause').first);
    await tester.pumpAndSettle();
    var plans = await database.select(database.savingPlans).get();
    expect(
      plans.singleWhere((plan) => plan.id == 'active-plan').status,
      'paused',
    );

    final activePlanCard = find.ancestor(
      of: find.text('active-plan'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(
        of: activePlanCard.first,
        matching: find.widgetWithText(TextButton, 'Resume'),
      ),
    );
    await tester.pumpAndSettle();
    plans = await database.select(database.savingPlans).get();
    expect(
      plans.singleWhere((plan) => plan.id == 'active-plan').status,
      'active',
    );

    await tester.tap(
      find.descendant(
        of: activePlanCard.first,
        matching: find.widgetWithText(TextButton, 'Archive'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Archive this plan?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
    await tester.pumpAndSettle();
    plans = await database.select(database.savingPlans).get();
    expect(
      plans.singleWhere((plan) => plan.id == 'active-plan').status,
      'archived',
    );

    final pausedPlanCard = find.ancestor(
      of: find.text('paused-plan'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(
        of: pausedPlanCard,
        matching: find.widgetWithText(TextButton, 'Complete'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    plans = await database.select(database.savingPlans).get();
    expect(
      plans.singleWhere((plan) => plan.id == 'paused-plan').status,
      'paused',
    );

    await tester.tap(
      find.descendant(
        of: pausedPlanCard,
        matching: find.widgetWithText(TextButton, 'Complete'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Complete'));
    await tester.pumpAndSettle();
    plans = await database.select(database.savingPlans).get();
    expect(
      plans.singleWhere((plan) => plan.id == 'paused-plan').status,
      'completed',
    );
  });
}
