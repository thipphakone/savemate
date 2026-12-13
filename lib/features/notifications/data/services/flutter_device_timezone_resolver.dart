import 'package:flutter_timezone/flutter_timezone.dart';

import 'notification_timezone_database.dart';
import '../../domain/services/device_timezone_resolver.dart';

class FlutterDeviceTimezoneResolver implements DeviceTimezoneResolver {
  FlutterDeviceTimezoneResolver({NotificationTimezoneDatabase? database})
    : _database = database ?? NotificationTimezoneDatabase();

  final NotificationTimezoneDatabase _database;

  @override
  Future<String> currentTimezoneId() async {
    _database.initialize();
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  }
}
