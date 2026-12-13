import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/notifications/data/services/flutter_device_timezone_resolver.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_timezone');

  test('reads the current native IANA timezone ID on every request', () async {
    var current = 'Asia/Vientiane';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => current);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final resolver = FlutterDeviceTimezoneResolver();

    expect(await resolver.currentTimezoneId(), 'Asia/Vientiane');
    current = 'America/New_York';
    expect(await resolver.currentTimezoneId(), 'America/New_York');
  });
}
