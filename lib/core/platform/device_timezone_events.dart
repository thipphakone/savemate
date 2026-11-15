import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Streams operating-system timezone changes while the app process is alive.
///
/// Platform implementations listen only while this broadcast stream has an
/// active subscriber. Errors are logged and swallowed so a platform channel
/// failure cannot crash the application.
class DeviceTimezoneEvents {
  DeviceTimezoneEvents({EventChannel? channel})
    : _channel = channel ?? const EventChannel(_channelName);

  static const _channelName = 'savemate/device_timezone_changes';

  final EventChannel _channel;

  Stream<int> changes() => _channel
      .receiveBroadcastStream()
      .map<int>((_) => DateTime.now().microsecondsSinceEpoch)
      .transform(
        StreamTransformer<int, int>.fromHandlers(
          handleError: (error, stackTrace, sink) {
            debugPrint('Timezone change event failed: $error');
          },
        ),
      );
}

final deviceTimezoneEventsProvider = Provider<DeviceTimezoneEvents>(
  (ref) => DeviceTimezoneEvents(),
);

final deviceTimezoneChangeEventsProvider = StreamProvider.autoDispose<int>((
  ref,
) {
  return ref.watch(deviceTimezoneEventsProvider).changes();
});
