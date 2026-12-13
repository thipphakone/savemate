import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/features/notifications/data/datasources/notification_local_data_source.dart';
import 'package:savemate/features/notifications/domain/entities/reminder_configuration.dart';

void main() {
  late AppDatabase database;
  late NotificationLocalDataSource source;
  final now = DateTime.utc(2026, 1, 4);

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    source = NotificationLocalDataSource(database, now: () => now);
  });

  tearDown(() async => database.close());

  Future<void> addPlan(String id) => database
      .into(database.savingPlans)
      .insert(
        SavingPlansCompanion.insert(
          id: id,
          name: id,
          frequency: 'daily',
          amountMinor: 100,
          currencyCode: 'LAK',
          startDate: '2026-12-08',
          timezoneId: 'Asia/Bangkok',
        ),
      );

  ReminderConfiguration config({
    String id = 'config-1',
    String planId = 'plan-1',
    bool enabled = true,
    int daysBefore = 1,
    String reminderTime = '08:00',
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => ReminderConfiguration(
    id: id,
    planId: planId,
    enabled: enabled,
    daysBefore: daysBefore,
    reminderTime: reminderTime,
    createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
    updatedAt: updatedAt ?? DateTime.utc(2026, 1, 1),
  );

  test('creates and reads a Reminder configuration by Plan ID', () async {
    await addPlan('plan-1');
    await source.save(config());

    final result = await source.getByPlanId('plan-1');
    expect(result?.id, 'config-1');
    expect(result?.daysBefore, 1);
    expect(result?.reminderTime, '08:00');
    expect(result?.enabled, isTrue);
  });

  test('upsert updates the existing row without duplicates and preserves createdAt', () async {
    await addPlan('plan-1');
    final createdAt = DateTime.utc(2026, 1, 2);
    await source.save(config(createdAt: createdAt));
    await source.save(
      config(
        id: 'new-client-id',
        enabled: false,
        daysBefore: 3,
        reminderTime: '09:15',
        createdAt: DateTime.utc(2030),
        updatedAt: DateTime.utc(2026, 1, 3),
      ),
    );

    final rows = await database.select(database.notifications).get();
    final result = await source.getByPlanId('plan-1');
    expect(rows, hasLength(1));
    expect(result?.id, 'config-1');
    expect(result?.createdAt.toUtc(), createdAt);
    expect(result?.updatedAt.toUtc(), now);
    expect(result?.enabled, isFalse);
    expect(result?.daysBefore, 3);
    expect(result?.reminderTime, '09:15');
  });

  test('setEnabled changes the stored flag and updatedAt', () async {
    await addPlan('plan-1');
    await source.save(config());
    await source.setEnabled('plan-1', false);

    final result = await source.getByPlanId('plan-1');
    expect(result?.enabled, isFalse);
    expect(result!.updatedAt.isAfter(result.createdAt), isTrue);
  });

  test('delete removes only the selected Plan configuration', () async {
    await addPlan('plan-1');
    await addPlan('plan-2');
    await source.save(config());
    await source.save(config(id: 'config-2', planId: 'plan-2'));
    await source.deleteByPlanId('plan-1');

    expect(await source.getByPlanId('plan-1'), isNull);
    expect(await source.getByPlanId('plan-2'), isNotNull);
  });

  test('getAllEnabled excludes disabled configurations', () async {
    await addPlan('plan-1');
    await addPlan('plan-2');
    await source.save(config());
    await source.save(config(id: 'config-2', planId: 'plan-2', enabled: false));

    expect((await source.getAllEnabled()).map((item) => item.planId), [
      'plan-1',
    ]);
  });

  test('concurrent upserts leave one configuration for a Plan', () async {
    await addPlan('plan-1');

    await Future.wait([
      source.save(config(id: 'first', reminderTime: '08:00')),
      source.save(config(id: 'second', reminderTime: '09:00')),
    ]);

    expect(await database.select(database.notifications).get(), hasLength(1));
    expect(await source.getByPlanId('plan-1'), isNotNull);
  });

  test('rejects invalid calendar offset and local time', () async {
    await addPlan('plan-1');
    await expectLater(source.save(config(daysBefore: -1)), throwsArgumentError);
    await expectLater(
      source.save(config(reminderTime: '24:00')),
      throwsArgumentError,
    );
    expect(await database.select(database.notifications).get(), isEmpty);
  });
}
