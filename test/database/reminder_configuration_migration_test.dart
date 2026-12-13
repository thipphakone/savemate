import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';

void main() {
  test(
    'schema 3 migration rejects and preserves legacy duplicate reminders',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'savemate-reminders-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/legacy.sqlite');
      final legacy = _LegacyDatabase(NativeDatabase(file));
      await _addPlan(legacy);
      await _addReminder(legacy, 'legacy-1', '08:00');
      await _addReminder(legacy, 'legacy-2', '09:00');
      await legacy.close();

      final upgraded = AppDatabase.forTesting(NativeDatabase(file));
      await expectLater(
        upgraded.select(upgraded.savingPlans).get(),
        throwsStateError,
      );
      await upgraded.close();

      final reopened = _LegacyDatabase(NativeDatabase(file));
      expect(await reopened.select(reopened.notifications).get(), hasLength(2));
      await reopened.close();
    },
  );

  test('schema 3 migration installs the per-Plan unique index', () async {
    final directory = await Directory.systemTemp.createTemp(
      'savemate-reminders-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/legacy.sqlite');
    final legacy = _LegacyDatabase(NativeDatabase(file));
    await _addPlan(legacy);
    await _addReminder(legacy, 'legacy-1', '08:00');
    await legacy.close();

    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    expect(await upgraded.select(upgraded.notifications).get(), hasLength(1));
    await expectLater(
      _addReminder(upgraded, 'new', '09:00'),
      throwsA(anything),
    );
    await upgraded.close();
  });
}

Future<void> _addPlan(AppDatabase database) => database
    .into(database.savingPlans)
    .insert(
      SavingPlansCompanion.insert(
        id: 'plan',
        name: 'Plan',
        frequency: 'daily',
        amountMinor: 100,
        currencyCode: 'LAK',
        startDate: '2026-12-08',
        timezoneId: 'Asia/Bangkok',
      ),
    );

Future<void> _addReminder(AppDatabase database, String id, String time) =>
    database
        .into(database.notifications)
        .insert(
          NotificationsCompanion.insert(
            id: id,
            planId: 'plan',
            reminderTime: time,
          ),
        );

class _LegacyDatabase extends AppDatabase {
  _LegacyDatabase(super.executor) : super.forTesting();

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    onUpgrade: (migrator, from, to) async {},
  );
}
