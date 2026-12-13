import 'package:timezone/timezone.dart' as tz;

import 'stable_notification_id_generator.dart';

class ReminderScheduleRequest {
  const ReminderScheduleRequest({
    required this.occurrenceId,
    required this.reminderConfigurationId,
    required this.occurrenceDate,
    required this.daysBefore,
    required this.reminderTime,
    required this.timeZoneId,
    required this.now,
    this.occurrenceEligible = true,
  });

  final String occurrenceId;
  final String reminderConfigurationId;
  final String occurrenceDate;
  final int daysBefore;
  final String reminderTime;
  final String timeZoneId;
  final DateTime now;
  final bool occurrenceEligible;
}

enum ReminderScheduleSkipReason {
  occurrenceNotEligible,
  invalidReminderConfiguration,
  invalidOccurrenceDate,
  invalidTimezone,
  reminderTimePassed,
}

sealed class ReminderScheduleDecision {
  const ReminderScheduleDecision({required this.request});

  final ReminderScheduleRequest request;
}

class SkippedReminderSchedule extends ReminderScheduleDecision {
  const SkippedReminderSchedule(ReminderScheduleRequest request, this.reason)
    : super(request: request);

  final ReminderScheduleSkipReason reason;
}

class ReminderScheduleCandidate extends ReminderScheduleDecision {
  const ReminderScheduleCandidate({
    required super.request,
    required this.identity,
    required this.notificationId,
    required this.scheduledAtUtc,
    required this.scheduledLocalDate,
    required this.scheduledLocalTime,
  });

  final ReminderNotificationIdentity identity;
  final int notificationId;
  final DateTime scheduledAtUtc;
  final String scheduledLocalDate;
  final String scheduledLocalTime;

  String get payload =>
      '${identity.value}|${scheduledAtUtc.millisecondsSinceEpoch}';
}

class ReminderSchedulingPolicy {
  ReminderSchedulingPolicy({required this._idGenerator});

  static const _maxCalendarOffsetDays = 100000000;
  static final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _timePattern = RegExp(r'^(\d{2}):(\d{2})$');

  final NotificationIdGenerator _idGenerator;

  ReminderScheduleDecision evaluate(ReminderScheduleRequest request) {
    if (!request.occurrenceEligible) {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.occurrenceNotEligible,
      );
    }

    if (request.reminderConfigurationId.isEmpty ||
        request.occurrenceId.isEmpty ||
        request.daysBefore < 0 ||
        request.daysBefore > _maxCalendarOffsetDays) {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidReminderConfiguration,
      );
    }

    final timeMatch = _timePattern.firstMatch(request.reminderTime);
    if (timeMatch == null) {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidReminderConfiguration,
      );
    }
    final hour = int.parse(timeMatch[1]!);
    final minute = int.parse(timeMatch[2]!);
    if (hour > 23 || minute > 59) {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidReminderConfiguration,
      );
    }

    final dateMatch = _datePattern.firstMatch(request.occurrenceDate);
    if (dateMatch == null) {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidOccurrenceDate,
      );
    }
    final year = int.parse(dateMatch[0]!.substring(0, 4));
    final month = int.parse(dateMatch[0]!.substring(5, 7));
    final day = int.parse(dateMatch[0]!.substring(8, 10));
    if (year == 0 ||
        _dateString(DateTime.utc(year, month, day)) != request.occurrenceDate) {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidOccurrenceDate,
      );
    }

    late final tz.Location location;
    try {
      location = tz.getLocation(request.timeZoneId);
    } on tz.LocationNotFoundException {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidTimezone,
      );
    }

    late final DateTime reminderDate;
    try {
      reminderDate = DateTime.utc(year, month, day - request.daysBefore);
    } on RangeError {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidReminderConfiguration,
      );
    } on ArgumentError {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.invalidReminderConfiguration,
      );
    }

    // TZDateTime resolves gaps forward and picks the earlier instant in overlaps.
    final local = tz.TZDateTime(
      location,
      reminderDate.year,
      reminderDate.month,
      reminderDate.day,
      hour,
      minute,
    );
    final scheduledAtUtc = DateTime.fromMillisecondsSinceEpoch(
      local.millisecondsSinceEpoch,
      isUtc: true,
    );
    if (!scheduledAtUtc.isAfter(request.now.toUtc())) {
      return SkippedReminderSchedule(
        request,
        ReminderScheduleSkipReason.reminderTimePassed,
      );
    }

    final identity = ReminderNotificationIdentity(
      reminderConfigurationId: request.reminderConfigurationId,
      occurrenceId: request.occurrenceId,
    );
    return ReminderScheduleCandidate(
      request: request,
      identity: identity,
      notificationId: _idGenerator.generate(identity),
      scheduledAtUtc: scheduledAtUtc,
      scheduledLocalDate: _dateString(
        DateTime.utc(local.year, local.month, local.day),
      ),
      scheduledLocalTime:
          '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}',
    );
  }

  String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
