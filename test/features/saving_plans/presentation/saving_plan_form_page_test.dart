import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:savemate/core/database/app_database.dart' hide SavingPlan;
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:savemate/features/saving_plans/presentation/saving_plan_form_page.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';

void main() {
  testWidgets('shows validation errors before creating an incomplete plan', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SavingPlanFormPage())),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create plan').first);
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
    await tester.drag(find.byType(ListView), const Offset(0, -800));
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
  });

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
