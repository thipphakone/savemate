import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/features/saving_plans/presentation/saving_plan_form_page.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';

void main() {
  testWidgets('shows validation errors before creating an incomplete plan', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SavingPlanFormPage())),
    );

    await tester.tap(find.text('Create plan'));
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
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '100');
    await tester.tap(find.text('Create plan'));
    await tester.pumpAndSettle();

    expect(await database.select(database.savingPlans).get(), hasLength(1));
    expect(
      await database.select(database.savingOccurrences).get(),
      hasLength(90),
    );
  });
}
