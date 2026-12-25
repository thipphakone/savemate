import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart' hide SavingOccurrence;
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/savings/domain/entities/saving_occurrence.dart';
import 'package:savemate/features/savings/presentation/occurrence_window.dart';
import 'package:savemate/features/savings/presentation/providers/savings_providers.dart';
import 'package:savemate/features/savings/presentation/saving_occurrences_page.dart';

SavingOccurrence _occ(String date) => SavingOccurrence(
  id: date,
  planId: 'p',
  scheduledDate: date,
  plannedAmountMinor: 100,
  currencyCode: 'LAK',
  createdAt: DateTime(2026),
);

String _key(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  test('keeps the latest 3 days up to today, newest first', () {
    final window = splitOccurrenceWindow([
      _occ('2026-12-27'),
      _occ('2026-12-20'),
      _occ('2026-12-25'),
      _occ('2026-12-21'),
      _occ('2026-12-24'),
      _occ('2026-12-26'),
      _occ('2026-12-23'),
    ], today: '2026-12-25');

    expect(window.recent.map((o) => o.scheduledDate), [
      '2026-12-25',
      '2026-12-24',
      '2026-12-23',
    ]);
    expect(window.older.map((o) => o.scheduledDate), [
      '2026-12-21',
      '2026-12-20',
    ]);
    expect(window.upcoming.map((o) => o.scheduledDate), [
      '2026-12-26',
      '2026-12-27',
    ]);
  });

  test('a plan with fewer than 3 past days has nothing older', () {
    final window = splitOccurrenceWindow([
      _occ('2026-12-25'),
      _occ('2026-12-26'),
    ], today: '2026-12-25');
    expect(window.recent, hasLength(1));
    expect(window.older, isEmpty);
    expect(window.upcoming, hasLength(1));
  });

  testWidgets('shows 3 latest days and reveals earlier days on request', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    final now = DateTime.now();
    final dates = [
      for (var offset = 5; offset >= -1; offset--)
        _key(DateTime(now.year, now.month, now.day - offset)),
    ];
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: 'plan-window',
            name: 'Window plan',
            frequency: 'daily',
            amountMinor: 1000,
            currencyCode: 'LAK',
            startDate: dates.first,
            timezoneId: 'Asia/Bangkok',
          ),
        );
    for (final date in dates) {
      await database
          .into(database.savingOccurrences)
          .insert(
            SavingOccurrencesCompanion.insert(
              id: 'occ-$date',
              planId: 'plan-window',
              scheduledDate: date,
              plannedAmountMinor: 1000,
              currencyCode: 'LAK',
            ),
          );
    }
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
        child: const MaterialApp(
          home: SavingOccurrencesPage(
            planId: 'plan-window',
            planName: 'Window plan',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // dates: today-5 .. today (6 past) + tomorrow (1 upcoming).
    for (final date in dates.sublist(3, 6)) {
      expect(find.text(date), findsOneWidget);
    }
    for (final date in [...dates.sublist(0, 3), dates.last]) {
      expect(find.text(date), findsNothing);
    }
    expect(find.text('Today'), findsOneWidget);

    await tester.tap(find.text('Show 3 earlier days'));
    await tester.pumpAndSettle();
    for (final date in dates.sublist(0, 3)) {
      expect(find.text(date), findsOneWidget);
    }
    expect(find.text('Hide earlier days'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Show 1 upcoming day'), 200);
    await tester.ensureVisible(find.text('Show 1 upcoming day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show 1 upcoming day'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(dates.last), 200);
    expect(find.text(dates.last), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
