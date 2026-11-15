import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/features/savings/presentation/saving_occurrences_page.dart';

void main() {
  testWidgets('records, edits, and deletes a Saving through the UI', (
    tester,
  ) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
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
      ProviderScope(
        overrides: [databaseProvider.overrideWith((ref) => database)],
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
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    var savings = await database.select(database.savings).get();
    expect(savings, hasLength(1));
    final original = savings.single;
    expect(original.amountMinor, 25000);
    expect(original.note, 'first');
    expect(original.goalId, 'goal-001');
    expect(original.currencyCode, 'LAK');
    expect(find.text('Saved'), findsOneWidget);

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
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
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
  });
}
