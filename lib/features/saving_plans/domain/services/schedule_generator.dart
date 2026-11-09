import '../entities/saving_plan.dart';

/// Generates saving occurrence dates without accessing the database.
///
/// All input DateTime values are interpreted using their calendar
/// year/month/day components. Pass device-local dates from the caller.
class ScheduleGenerator {
  const ScheduleGenerator();

  List<DateTime> generate({
    required SavingFrequency frequency,
    required DateTime startDate,
    DateTime? endDate,
    required DateTime from,
    required DateTime to,
    Map<String, Object?>? scheduleConfig,
  }) {
    final start = _dateOnly(startDate);
    final end = endDate == null ? null : _dateOnly(endDate);
    final rangeStart = _dateOnly(from);
    final rangeEnd = _dateOnly(to);

    if (_isAfter(rangeStart, rangeEnd)) {
      throw ArgumentError('The from date must not be after the to date.');
    }

    if (end != null && _isAfter(start, end)) {
      throw ArgumentError('The end date must not be before the start date.');
    }

    final effectiveStart = _isAfter(start, rangeStart) ? start : rangeStart;

    final effectiveEnd = end != null && _isBefore(end, rangeEnd)
        ? end
        : rangeEnd;

    if (_isAfter(effectiveStart, effectiveEnd)) {
      return [];
    }

    final config = scheduleConfig ?? <String, Object?>{};

    switch (frequency) {
      case SavingFrequency.daily:
        return _generateInterval(
          effectiveStart: effectiveStart,
          effectiveEnd: effectiveEnd,
          anchor: start,
          interval: _positiveInt(config, 'interval', defaultValue: 1),
        );

      case SavingFrequency.weekly:
        return _generateWeekly(
          effectiveStart: effectiveStart,
          effectiveEnd: effectiveEnd,
          daysOfWeek: _weeklyDays(config),
        );

      case SavingFrequency.monthly:
        return _generateMonthly(
          effectiveStart: effectiveStart,
          effectiveEnd: effectiveEnd,
          dayOfMonth: _requiredInt(config, 'dayOfMonth', min: 1, max: 31),
        );

      case SavingFrequency.yearly:
        return _generateYearly(
          effectiveStart: effectiveStart,
          effectiveEnd: effectiveEnd,
          month: _requiredInt(config, 'month', min: 1, max: 12),
          day: _requiredInt(config, 'day', min: 1, max: 31),
        );

      case SavingFrequency.custom:
        return _generateInterval(
          effectiveStart: effectiveStart,
          effectiveEnd: effectiveEnd,
          anchor: start,
          interval: _positiveInt(config, 'intervalDays'),
        );
    }
  }

  List<DateTime> _generateInterval({
    required DateTime effectiveStart,
    required DateTime effectiveEnd,
    required DateTime anchor,
    required int interval,
  }) {
    final results = <DateTime>[];

    var current = _utcDate(effectiveStart);
    final last = _utcDate(effectiveEnd);
    final anchorUtc = _utcDate(anchor);

    while (!current.isAfter(last)) {
      final difference = current.difference(anchorUtc).inDays;

      if (difference >= 0 && difference % interval == 0) {
        results.add(_dateOnly(current));
      }

      current = current.add(const Duration(days: 1));
    }

    return results;
  }

  List<DateTime> _generateWeekly({
    required DateTime effectiveStart,
    required DateTime effectiveEnd,
    required Set<int> daysOfWeek,
  }) {
    final results = <DateTime>[];

    var current = _utcDate(effectiveStart);
    final last = _utcDate(effectiveEnd);

    while (!current.isAfter(last)) {
      // DateTime weekday: Monday = 1, Sunday = 7.
      if (daysOfWeek.contains(current.weekday)) {
        results.add(_dateOnly(current));
      }

      current = current.add(const Duration(days: 1));
    }

    return results;
  }

  List<DateTime> _generateMonthly({
    required DateTime effectiveStart,
    required DateTime effectiveEnd,
    required int dayOfMonth,
  }) {
    final results = <DateTime>[];

    var year = effectiveStart.year;
    var month = effectiveStart.month;

    while (year < effectiveEnd.year ||
        (year == effectiveEnd.year && month <= effectiveEnd.month)) {
      final date = _clampedDate(year, month, dayOfMonth);

      if (!_isBefore(date, effectiveStart) && !_isAfter(date, effectiveEnd)) {
        results.add(date);
      }

      if (month == 12) {
        year++;
        month = 1;
      } else {
        month++;
      }
    }

    return results;
  }

  List<DateTime> _generateYearly({
    required DateTime effectiveStart,
    required DateTime effectiveEnd,
    required int month,
    required int day,
  }) {
    final results = <DateTime>[];

    for (var year = effectiveStart.year; year <= effectiveEnd.year; year++) {
      final date = _clampedDate(year, month, day);

      if (!_isBefore(date, effectiveStart) && !_isAfter(date, effectiveEnd)) {
        results.add(date);
      }
    }

    return results;
  }

  DateTime _clampedDate(int year, int month, int requestedDay) {
    final lastDay = DateTime.utc(year, month + 1, 0).day;
    final day = requestedDay > lastDay ? lastDay : requestedDay;

    return DateTime(year, month, day);
  }

  Set<int> _weeklyDays(Map<String, Object?> config) {
    final value = config['daysOfWeek'];

    if (value is! List || value.isEmpty) {
      throw ArgumentError(
        'daysOfWeek must be a non-empty list of integers from 1 to 7.',
      );
    }

    final days = <int>{};

    for (final item in value) {
      if (item is! int || item < 1 || item > 7) {
        throw ArgumentError(
          'Each daysOfWeek value must be an integer from 1 to 7.',
        );
      }

      days.add(item);
    }

    return days;
  }

  int _requiredInt(
    Map<String, Object?> config,
    String key, {
    required int min,
    required int max,
  }) {
    final value = config[key];

    if (value is! int || value < min || value > max) {
      throw ArgumentError('$key must be an integer between $min and $max.');
    }

    return value;
  }

  int _positiveInt(
    Map<String, Object?> config,
    String key, {
    int? defaultValue,
  }) {
    final value = config[key] ?? defaultValue;

    if (value is! int || value < 1) {
      throw ArgumentError('$key must be a positive integer.');
    }

    return value;
  }

  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  DateTime _utcDate(DateTime date) {
    return DateTime.utc(date.year, date.month, date.day);
  }

  bool _isBefore(DateTime a, DateTime b) => a.isBefore(b);

  bool _isAfter(DateTime a, DateTime b) => a.isAfter(b);
}
