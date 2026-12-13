import 'dart:convert';

const saveMateReminderPayloadPrefix = 'savemate.reminder:v1:';

String? reminderIdentityFromPayload(String? payload) {
  if (payload == null || !payload.startsWith(saveMateReminderPayloadPrefix)) {
    return null;
  }
  final scheduleSeparator = payload.indexOf('|');
  return scheduleSeparator < 0
      ? payload
      : payload.substring(0, scheduleSeparator);
}

class ReminderNotificationIdentity {
  const ReminderNotificationIdentity({
    required this.reminderConfigurationId,
    required this.occurrenceId,
  });

  final String reminderConfigurationId;
  final String occurrenceId;

  String get value =>
      '$saveMateReminderPayloadPrefix${_encode(reminderConfigurationId)}.${_encode(occurrenceId)}';

  static String _encode(String value) =>
      base64Url.encode(utf8.encode(value)).replaceAll('=', '');
}

abstract interface class NotificationIdGenerator {
  int generate(ReminderNotificationIdentity identity);
}

class Fnv1aNotificationIdGenerator implements NotificationIdGenerator {
  const Fnv1aNotificationIdGenerator();

  static const _offsetBasis = 0x811c9dc5;
  static const _prime = 0x01000193;
  static const _maxPluginId = 0x7fffffff;

  @override
  int generate(ReminderNotificationIdentity identity) {
    var hash = _offsetBasis;
    for (final byte in utf8.encode(identity.value)) {
      hash = ((hash ^ byte) * _prime) & 0xffffffff;
    }
    return hash & _maxPluginId;
  }
}
