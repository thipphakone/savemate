import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = EventChannel('savemate/device_timezone_changes');

  test(
    'maps mocked native events and cancels the platform subscription',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      MockStreamHandlerEventSink? eventSink;
      var listenCount = 0;
      var cancelCount = 0;
      messenger.setMockStreamHandler(
        channel,
        MockStreamHandler.inline(
          onListen: (_, events) {
            listenCount++;
            eventSink = events;
          },
          onCancel: (_) => cancelCount++,
        ),
      );
      addTearDown(() => messenger.setMockStreamHandler(channel, null));

      final container = ProviderContainer(
        overrides: [
          deviceTimezoneEventsProvider.overrideWith(
            (ref) => DeviceTimezoneEvents(channel: channel),
          ),
        ],
      );
      addTearDown(container.dispose);
      final events = <int>[];
      final first = container.listen(deviceTimezoneChangeEventsProvider, (
        _,
        next,
      ) {
        if (next.hasValue) events.add(next.requireValue);
      });
      final second = container.listen(deviceTimezoneChangeEventsProvider, (
        _,
        next,
      ) {
        if (next.hasValue) events.add(next.requireValue);
      });
      await Future<void>.delayed(Duration.zero);
      eventSink!.success('timezone changed');
      await Future<void>.delayed(Duration.zero);

      expect(listenCount, 1);
      expect(events, hasLength(2));
      expect(events.first, greaterThan(0));

      first.close();
      await Future<void>.delayed(Duration.zero);
      expect(cancelCount, 0);
      second.close();
      await container.pump();
      expect(cancelCount, 1);
    },
  );
}
