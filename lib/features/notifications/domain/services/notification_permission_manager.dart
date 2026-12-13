enum NotificationPermissionStatus {
  granted,
  denied,
  notDetermined,
  systemDisabled,
  unknown,
}

abstract interface class NotificationPermissionGateway {
  Future<void> initialize();
  Future<NotificationPermissionStatus> getPermissionStatus({
    required bool permissionRequestAttempted,
  });
  Future<NotificationPermissionStatus> requestPermission();
}

abstract interface class PermissionRequestHistory {
  Future<bool> get wasRequested;
  Future<void> markRequested();
}

class NotificationPermissionManager {
  NotificationPermissionManager({
    required this.gateway,
    required this.requestHistory,
  });

  final NotificationPermissionGateway gateway;
  final PermissionRequestHistory requestHistory;
  Future<void>? _initializing;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    final pending = _initializing;
    if (pending != null) return pending;
    final initialization = gateway.initialize();
    _initializing = initialization;
    try {
      await initialization;
      _initialized = true;
    } finally {
      _initializing = null;
    }
  }

  Future<NotificationPermissionStatus> permissionStatus() async {
    await initialize();
    return gateway.getPermissionStatus(
      permissionRequestAttempted: await requestHistory.wasRequested,
    );
  }

  Future<NotificationPermissionStatus> requestPermission() async {
    final current = await permissionStatus();
    if (current != NotificationPermissionStatus.notDetermined) return current;
    // Save before prompting so relaunches never repeat a denied prompt.
    await requestHistory.markRequested();
    return gateway.requestPermission();
  }
}
