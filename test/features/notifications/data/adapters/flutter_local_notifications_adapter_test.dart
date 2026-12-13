import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/notifications/data/adapters/flutter_local_notifications_adapter.dart';
import 'package:savemate/features/notifications/domain/services/reminder_scheduling_policy.dart';
import 'package:savemate/features/notifications/domain/services/stable_notification_id_generator.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final calls = <MethodCall>[];

  setUpAll(timezone_data.initializeTimeZones);
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'initialize') return true;
          if (call.method == 'pendingNotificationRequests') return <Object>[];
          return null;
        });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'uses generic content and one-shot inexact Android scheduling',
    () async {
      final candidate =
          ReminderSchedulingPolicy(
                idGenerator: const Fnv1aNotificationIdGenerator(),
              ).evaluate(
                ReminderScheduleRequest(
                  occurrenceId: 'occ-1',
                  reminderConfigurationId: 'config-1',
                  occurrenceDate: '2027-01-01',
                  daysBefore: 0,
                  reminderTime: '08:00',
                  timeZoneId: 'Asia/Bangkok',
                  now: DateTime.utc(2026, 12, 1),
                ),
              )
              as ReminderScheduleCandidate;

      await FlutterLocalNotificationsAdapter().schedule(candidate);

      final schedule = calls.singleWhere(
        (call) => call.method == 'zonedSchedule',
      );
      final arguments = Map<Object?, Object?>.from(schedule.arguments as Map);
      expect(arguments['title'], 'SaveMate');
      expect(arguments['body'], "It's time to save according to your plan.");
      expect(arguments['payload'], startsWith('savemate.reminder:v1:'));
      expect(
        Map<Object?, Object?>.from(
          arguments['platformSpecifics'] as Map,
        )['scheduleMode'],
        'inexact',
      );
      expect(arguments.containsKey('matchDateTimeComponents'), isFalse);
      expect(
        calls.map((call) => call.method),
        contains('createNotificationChannel'),
      );
    },
  );

  test('lists and cancels individual pending notifications', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'initialize') return true;
          if (call.method == 'pendingNotificationRequests') {
            return [
              {'id': 12, 'payload': 'savemate.reminder:v1:x.y'},
            ];
          }
          return null;
        });
    final adapter = FlutterLocalNotificationsAdapter();

    final pending = await adapter.pendingNotifications();
    await adapter.cancel(12);

    expect(pending.single.id, 12);
    expect(pending.single.payload, 'savemate.reminder:v1:x.y');
    expect(
      calls.any(
        (call) =>
            call.method == 'cancel' &&
            (call.arguments as Map<Object?, Object?>)['id'] == 12,
      ),
      isTrue,
    );
    expect(calls.any((call) => call.method == 'cancelAll'), isFalse);
  });
}
