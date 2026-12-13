import 'package:timezone/data/latest_all.dart' as timezone_data;

class NotificationTimezoneDatabase {
  bool _initialized = false;

  void initialize() {
    if (_initialized) return;
    timezone_data.initializeTimeZones();
    _initialized = true;
  }
}
