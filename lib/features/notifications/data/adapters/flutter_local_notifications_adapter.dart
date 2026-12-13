import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/services/notification_permission_manager.dart';
import '../../domain/services/notification_scheduling_gateway.dart';
import '../../domain/services/reminder_scheduling_policy.dart';

class FlutterLocalNotificationsAdapter
    implements NotificationPermissionGateway, NotificationSchedulingGateway {
  FlutterLocalNotificationsAdapter({
    FlutterLocalNotificationsPlugin? plugin,
    DeviceInfoPlugin? deviceInfo,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  static const channelId = 'savemate_reminders';
  static const channelName = 'SaveMate Reminders';
  static const _requestHistoryKey =
      'notifications.permission_request_attempted';

  final FlutterLocalNotificationsPlugin _plugin;
  final DeviceInfoPlugin _deviceInfo;
  Future<void>? _initializing;
  bool _initialized = false;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    final pending = _initializing;
    if (pending != null) return pending;
    final initialization = _initializePlatform();
    _initializing = initialization;
    try {
      await initialization;
      _initialized = true;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _initializePlatform() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final initialized = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      if (initialized != true) {
        throw StateError('Android notification plugin initialization failed.');
      }
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              channelId,
              channelName,
              description: 'Generic reminders for your savings plans.',
              importance: Importance.defaultImportance,
            ),
          );
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
        ),
      );
    }
  }

  @override
  Future<NotificationPermissionStatus> getPermissionStatus({
    required bool permissionRequestAttempted,
  }) async {
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _androidPermissionStatus(
        permissionRequestAttempted: permissionRequestAttempted,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final options = await ios?.checkPermissions();
      if (options == null) return NotificationPermissionStatus.unknown;
      if (options.isEnabled || options.isProvisionalEnabled) {
        return NotificationPermissionStatus.granted;
      }
      return permissionRequestAttempted
          ? NotificationPermissionStatus.denied
          : NotificationPermissionStatus.notDetermined;
    }
    return NotificationPermissionStatus.unknown;
  }

  Future<NotificationPermissionStatus> _androidPermissionStatus({
    required bool permissionRequestAttempted,
  }) async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return NotificationPermissionStatus.unknown;
    final enabled = await android.areNotificationsEnabled();
    if (enabled == null) return NotificationPermissionStatus.unknown;
    final channels = await android.getNotificationChannels();
    final channel = channels?.where((item) => item.id == channelId).firstOrNull;
    if (channel?.importance == Importance.none) {
      return NotificationPermissionStatus.systemDisabled;
    }

    final apiLevel = (await _deviceInfo.androidInfo).version.sdkInt;
    if (enabled) return NotificationPermissionStatus.granted;
    if (apiLevel < 33) return NotificationPermissionStatus.systemDisabled;
    return permissionRequestAttempted
        ? NotificationPermissionStatus.denied
        : NotificationPermissionStatus.notDetermined;
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return NotificationPermissionStatus.unknown;
      await android.requestNotificationsPermission();
      return _androidPermissionStatus(permissionRequestAttempted: true);
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios == null) return NotificationPermissionStatus.unknown;
      await ios.requestPermissions(alert: true, sound: true, badge: false);
      return getPermissionStatus(permissionRequestAttempted: true);
    }
    return NotificationPermissionStatus.unknown;
  }

  @override
  Future<List<PendingNotification>> pendingNotifications() async {
    await initialize();
    final requests = await _plugin.pendingNotificationRequests();
    return requests
        .map(
          (request) =>
              PendingNotification(id: request.id, payload: request.payload),
        )
        .toList(growable: false);
  }

  @override
  Future<void> schedule(ReminderScheduleCandidate candidate) async {
    await initialize();
    final location = tz.getLocation(candidate.request.timeZoneId);
    await _plugin.zonedSchedule(
      id: candidate.notificationId,
      title: 'SaveMate',
      body: "It's time to save according to your plan.",
      scheduledDate: tz.TZDateTime.from(candidate.scheduledAtUtc, location),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'Generic reminders for your savings plans.',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: false,
          presentBadge: false,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexact,
      payload: candidate.payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await initialize();
    await _plugin.cancel(id: id);
  }
}

class SharedPreferencesPermissionRequestHistory
    implements PermissionRequestHistory {
  SharedPreferencesPermissionRequestHistory({
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<bool> get wasRequested async =>
      await _preferences.getBool(
        FlutterLocalNotificationsAdapter._requestHistoryKey,
      ) ??
      false;

  @override
  Future<void> markRequested() => _preferences.setBool(
    FlutterLocalNotificationsAdapter._requestHistoryKey,
    true,
  );
}
