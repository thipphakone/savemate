import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';
import 'package:savemate/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/savings/presentation/saving_occurrences_page.dart';
import 'package:savemate/features/savings/presentation/providers/savings_providers.dart';
import 'package:savemate/features/savings/domain/services/occurrence_status_calculator.dart';

void main() {
  testWidgets('records, edits, and deletes a Saving through the UI', (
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
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan-001',
            name: 'Emergency fund',
            frequency: 'daily',
            amountMinor: 100000,
            currencyCode: 'LAK',
            startDate: today,
            timezoneId: 'Asia/Vientiane',
          ),
        );
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: 'occurrence-001',
            planId: 'plan-001',
            scheduledDate: today,
            plannedAmountMinor: 100000,
            currencyCode: 'LAK',
          ),
        );
    await database
        .into(database.goals)
        .insert(
          GoalsCompanion.insert(
            id: 'goal-001',
            name: 'Travel',
            targetAmountMinor: 500000,
            currencyCode: 'LAK',
          ),
        );
    await database
        .into(database.goals)
        .insert(
          GoalsCompanion.insert(
            id: 'goal-usd',
            name: 'USD only',
            targetAmountMinor: 500,
            currencyCode: 'USD',
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: SavingOccurrencesPage(
            planId: 'plan-001',
            planName: 'Emergency fund',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsOneWidget);
    expect(
      await container.read(savingTotalsByCurrencyProvider.future),
      isEmpty,
    );
    expect(
      await container.read(recentSavingActivitiesProvider.future),
      isEmpty,
    );
    expect(await container.read(savingTotalsByPlanProvider.future), isEmpty);
    expect(
      (await container.read(dashboardTodayOccurrencesProvider.future))
          .single
          .status,
      OccurrenceStatus.pending,
    );
    await tester.tap(find.text('Record saving'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Actual amount'),
      '25000',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Note'), 'first');
    await tester.tap(find.text('No goal'));
    await tester.pumpAndSettle();
    expect(find.text('Travel (LAK)'), findsOneWidget);
    expect(find.text('USD only (USD)'), findsNothing);
    await tester.tap(find.text('Travel (LAK)'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Record saving').last);
    await tester.pumpAndSettle();

    var savings = await database.select(database.savings).get();
    expect(savings, hasLength(1));
    final original = savings.single;
    expect(original.amountMinor, 25000);
    expect(original.note, 'first');
    expect(original.goalId, 'goal-001');
    expect(original.currencyCode, 'LAK');
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(await container.read(savingTotalsByCurrencyProvider.future), {
      'LAK': 25000,
    });
    final totalAfterCreate = (await container.read(
      savingTotalsByPlanProvider.future,
    )).single;
    expect(totalAfterCreate.planId, 'plan-001');
    expect(totalAfterCreate.currencyCode, 'LAK');
    expect(totalAfterCreate.amountMinor, 25000);
    expect(totalAfterCreate.savingCount, 1);
    expect(
      (await container.read(recentSavingActivitiesProvider.future))
          .single
          .saving
          .note,
      'first',
    );
    expect(
      (await container.read(dashboardTodayOccurrencesProvider.future))
          .single
          .status,
      OccurrenceStatus.saved,
    );

    await tester.tap(find.byTooltip('Edit saving'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Actual amount'),
      '30000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Note'),
      'edited',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
    await tester.pumpAndSettle();

    savings = await database.select(database.savings).get();
    expect(savings, hasLength(1));
    expect(savings.single.id, original.id);
    expect(savings.single.occurrenceId, original.occurrenceId);
    expect(savings.single.currencyCode, original.currencyCode);
    expect(savings.single.amountMinor, 30000);
    expect(savings.single.note, 'edited');
    expect(savings.single.goalId, 'goal-001');
    expect(savings.single.savedAt, original.savedAt);
    expect(await container.read(savingTotalsByCurrencyProvider.future), {
      'LAK': 30000,
    });
    final totalAfterEdit = (await container.read(
      savingTotalsByPlanProvider.future,
    )).single;
    expect(totalAfterEdit.amountMinor, 30000);
    expect(totalAfterEdit.savingCount, 1);
    expect(
      (await container.read(recentSavingActivitiesProvider.future))
          .single
          .saving
          .note,
      'edited',
    );

    await tester.tap(find.byTooltip('Delete saving'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(await database.select(database.savings).get(), isEmpty);
    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(1),
    );
    expect(find.text('Pending'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsOneWidget);
    expect(
      await container.read(savingTotalsByCurrencyProvider.future),
      isEmpty,
    );
    expect(await container.read(savingTotalsByPlanProvider.future), isEmpty);
    expect(
      await container.read(recentSavingActivitiesProvider.future),
      isEmpty,
    );
    expect(
      (await container.read(dashboardTodayOccurrencesProvider.future))
          .single
          .status,
      OccurrenceStatus.pending,
    );
  });

  testWidgets(
    'archived occurrence remains accessible but stays out of Dashboard Missed',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      final scheduledDate =
          '${yesterday.year.toString().padLeft(4, '0')}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';
      await database
          .into(database.savingPlans)
          .insert(
            SavingPlansCompanion.insert(
              id: 'archived-plan',
              name: 'Archived travel plan',
              frequency: 'daily',
              amountMinor: 1000,
              currencyCode: 'LAK',
              startDate: scheduledDate,
              timezoneId: 'Asia/Bangkok',
              status: const Value('archived'),
            ),
          );
      await database
          .into(database.savingOccurrences)
          .insert(
            SavingOccurrencesCompanion.insert(
              id: 'missed-occurrence',
              planId: 'archived-plan',
              scheduledDate: scheduledDate,
              plannedAmountMinor: 1000,
              currencyCode: 'LAK',
            ),
          );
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

      expect(
        await container.read(dashboardMissedOccurrencesProvider.future),
        isEmpty,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SavingOccurrencesPage(
              planId: 'archived-plan',
              planName: 'Archived travel plan',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Missed'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Record saving').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Record saving').last);
      await tester.pumpAndSettle();

      expect(await database.select(database.savings).get(), hasLength(1));
      expect(
        await container.read(dashboardMissedOccurrencesProvider.future),
        isEmpty,
      );
    },
  );
}
