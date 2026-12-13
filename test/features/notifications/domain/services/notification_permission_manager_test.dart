import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/notifications/domain/services/notification_permission_manager.dart';

class FakeNotificationGateway implements NotificationPermissionGateway {
  int initializeCalls = 0;
  int requestCalls = 0;
  NotificationPermissionStatus status =
      NotificationPermissionStatus.notDetermined;
  NotificationPermissionStatus requestResult =
      NotificationPermissionStatus.granted;
  Object? initializationError;
  Object? statusError;
  Object? requestError;

  @override
  Future<void> initialize() async {
    initializeCalls++;
    if (initializationError != null) throw initializationError!;
  }

  @override
  Future<NotificationPermissionStatus> getPermissionStatus({
    required bool permissionRequestAttempted,
  }) async {
    if (statusError != null) throw statusError!;
    return status;
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestCalls++;
    if (requestError != null) throw requestError!;
    status = requestResult;
    return requestResult;
  }
}

class FakePermissionRequestHistory implements PermissionRequestHistory {
  bool requested = false;

  @override
  Future<bool> get wasRequested async => requested;

  @override
  Future<void> markRequested() async {
    requested = true;
  }
}

void main() {
  group('NotificationPermissionManager', () {
    test('initializes once without requesting permission', () async {
      final gateway = FakeNotificationGateway();
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: FakePermissionRequestHistory(),
      );
      await manager.initialize();
      await manager.initialize();
      expect(gateway.initializeCalls, 1);
      expect(gateway.requestCalls, 0);
    });

    test('propagates initialization failure and allows retry', () async {
      final gateway = FakeNotificationGateway()
        ..initializationError = StateError('init failed');
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: FakePermissionRequestHistory(),
      );
      await expectLater(manager.initialize(), throwsStateError);
      gateway.initializationError = null;
      await manager.initialize();
      expect(gateway.initializeCalls, 2);
    });

    test('requests once for not determined and persists the attempt', () async {
      final gateway = FakeNotificationGateway();
      final history = FakePermissionRequestHistory();
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: history,
      );
      expect(
        await manager.requestPermission(),
        NotificationPermissionStatus.granted,
      );
      expect(history.requested, isTrue);
      expect(gateway.requestCalls, 1);
    });

    test('records a denied request and does not prompt again', () async {
      final gateway = FakeNotificationGateway()
        ..requestResult = NotificationPermissionStatus.denied;
      final history = FakePermissionRequestHistory();
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: history,
      );
      expect(
        await manager.requestPermission(),
        NotificationPermissionStatus.denied,
      );
      expect(history.requested, isTrue);
      expect(
        await manager.requestPermission(),
        NotificationPermissionStatus.denied,
      );
      expect(gateway.requestCalls, 1);
    });

    test('does not request again after denial', () async {
      final gateway = FakeNotificationGateway()
        ..status = NotificationPermissionStatus.denied;
      final history = FakePermissionRequestHistory()..requested = true;
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: history,
      );
      expect(
        await manager.requestPermission(),
        NotificationPermissionStatus.denied,
      );
      expect(gateway.requestCalls, 0);
      expect(
        await manager.permissionStatus(),
        NotificationPermissionStatus.denied,
      );
    });

    test('returns not determined until permission is requested', () async {
      final manager = NotificationPermissionManager(
        gateway: FakeNotificationGateway(),
        requestHistory: FakePermissionRequestHistory(),
      );
      expect(
        await manager.permissionStatus(),
        NotificationPermissionStatus.notDetermined,
      );
    });

    test('does not request if notifications are system-disabled', () async {
      final gateway = FakeNotificationGateway()
        ..status = NotificationPermissionStatus.systemDisabled;
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: FakePermissionRequestHistory(),
      );
      expect(
        await manager.requestPermission(),
        NotificationPermissionStatus.systemDisabled,
      );
      expect(gateway.requestCalls, 0);
    });

    test('re-reads permission status on each check', () async {
      final gateway = FakeNotificationGateway();
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: FakePermissionRequestHistory(),
      );
      expect(
        await manager.permissionStatus(),
        NotificationPermissionStatus.notDetermined,
      );
      gateway.status = NotificationPermissionStatus.granted;
      expect(
        await manager.permissionStatus(),
        NotificationPermissionStatus.granted,
      );
    });

    test('propagates status and permission request adapter failures', () async {
      final statusGateway = FakeNotificationGateway()
        ..statusError = StateError('status failed');
      final statusManager = NotificationPermissionManager(
        gateway: statusGateway,
        requestHistory: FakePermissionRequestHistory(),
      );
      await expectLater(statusManager.permissionStatus(), throwsStateError);

      final requestGateway = FakeNotificationGateway()
        ..requestError = StateError('request failed');
      final history = FakePermissionRequestHistory();
      final requestManager = NotificationPermissionManager(
        gateway: requestGateway,
        requestHistory: history,
      );
      await expectLater(requestManager.requestPermission(), throwsStateError);
      expect(history.requested, isTrue);
    });

    test('propagates gateway failures', () async {
      final gateway = FakeNotificationGateway()
        ..initializationError = StateError('init failed');
      final manager = NotificationPermissionManager(
        gateway: gateway,
        requestHistory: FakePermissionRequestHistory(),
      );
      await expectLater(manager.permissionStatus(), throwsStateError);
    });
  });
}
