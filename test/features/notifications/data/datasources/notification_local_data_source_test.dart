import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/features/notifications/data/datasources/notification_local_data_source.dart';

void main() {
  late AppDatabase database;
  late NotificationLocalDataSource source;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    source = NotificationLocalDataSource(database);
  });

  tearDown(() async => database.close());

  Future<void> addPlan(String id, String status) async {
    await database
        .into(database.savingPlans)
        .insert(
          SavingPlansCompanion.insert(
            id: id,
            name: id,
            frequency: 'daily',
            amountMinor: 1000,
            currencyCode: 'LAK',
            startDate: '2026-12-08',
            timezoneId: 'Asia/Bangkok',
            status: Value(status),
          ),
        );
  }

  Future<void> addOccurrence(
    String id,
    String planId, {
    required String scheduledDate,
  }) async {
    await database
        .into(database.savingOccurrences)
        .insert(
          SavingOccurrencesCompanion.insert(
            id: id,
            planId: planId,
            scheduledDate: scheduledDate,
            plannedAmountMinor: 1000,
            currencyCode: 'LAK',
          ),
        );
  }

  Future<void> addReminder(
    String id,
    String planId, {
    bool enabled = true,
    String time = '20:00',
  }) => database
      .into(database.notifications)
      .insert(
        NotificationsCompanion.insert(
          id: id,
          planId: planId,
          reminderTime: time,
          enabled: Value(enabled),
        ),
      );

  test(
    'joins reminder, plan, existing occurrences, and Saving in one read',
    () async {
      await addPlan('active', 'active');
      await addPlan('paused', 'paused');
      await addPlan('disabled', 'active');
      await addOccurrence('unsaved', 'active', scheduledDate: '2026-12-08');
      await addOccurrence('saved', 'active', scheduledDate: '2026-12-09');
      await addOccurrence('paused-occ', 'paused', scheduledDate: '2026-12-08');
      await addReminder('active-reminder', 'active');
      await addReminder('disabled-reminder', 'disabled', enabled: false);
      await addReminder('paused-reminder', 'paused');
      await database
          .into(database.savings)
          .insert(
            SavingsCompanion.insert(
              id: 'saving',
              occurrenceId: 'saved',
              amountMinor: 500,
              currencyCode: 'LAK',
            ),
          );

      final rows = await source.getScheduleRecords();
      final activeRows = rows
          .where((row) => row.reminderConfigurationId == 'active-reminder')
          .toList();
      final scoped = await source.getScheduleRecords(
        planId: 'active',
        occurrenceId: 'unsaved',
      );

      expect(rows, hasLength(4));
      expect(activeRows, hasLength(2));
      expect(activeRows.where((row) => row.hasSaving), hasLength(1));
      expect(activeRows.map((row) => row.planStatus.name).toSet(), {'active'});
      expect(
        rows
            .where((row) => row.reminderConfigurationId == 'disabled-reminder')
            .every((row) => !row.enabled),
        isTrue,
      );
      expect(
        rows
            .singleWhere(
              (row) => row.reminderConfigurationId == 'paused-reminder',
            )
            .planStatus
            .name,
        'paused',
      );
      expect(scoped, hasLength(1));
      expect(scoped.every((row) => row.occurrenceId == 'unsaved'), isTrue);
    },
  );

  test('returns an enabled configuration with no occurrences for cancellation scope', () async {
    await addPlan('empty', 'archived');
    await addReminder('reminder', 'empty');

    final records = await source.getScheduleRecords(planId: 'empty');

    expect(records, hasLength(1));
    expect(records.single.occurrenceId, isNull);
    expect(records.single.planStatus.name, 'archived');
  });
}
