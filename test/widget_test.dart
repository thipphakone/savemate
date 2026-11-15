import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:savemate/app.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/savings/presentation/providers/savings_providers.dart';

void main() {
  testWidgets('SaveMate app renders successfully', (WidgetTester tester) async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.pumpWidget(
      ProviderScope(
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
        child: const SaveMateApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify that the application is rendered.
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
