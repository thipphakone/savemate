import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

import 'package:savemate/features/notifications/domain/services/reminder_scheduling_policy.dart';
import 'package:savemate/features/notifications/domain/services/stable_notification_id_generator.dart';

void main() {
  setUpAll(timezone_data.initializeTimeZones);

  late ReminderSchedulingPolicy policy;

  setUp(() {
    policy = ReminderSchedulingPolicy(
      idGenerator: Fnv1aNotificationIdGenerator(),
    );
  });

  ReminderScheduleDecision calculate({
    String occurrenceId = 'occurrence-1',
    String reminderConfigurationId = 'reminder-1',
    String occurrenceDate = '2026-12-10',
    int daysBefore = 0,
    String reminderTime = '08:00',
    String timeZoneId = 'Asia/Vientiane',
    DateTime? now,
    bool occurrenceEligible = true,
  }) => policy.evaluate(
    ReminderScheduleRequest(
      occurrenceId: occurrenceId,
      reminderConfigurationId: reminderConfigurationId,
      occurrenceDate: occurrenceDate,
      daysBefore: daysBefore,
      reminderTime: reminderTime,
      timeZoneId: timeZoneId,
      now: now ?? DateTime.utc(2025, 1, 1),
      occurrenceEligible: occurrenceEligible,
    ),
  );

  ReminderScheduleCandidate scheduled(ReminderScheduleDecision decision) {
    expect(decision, isA<ReminderScheduleCandidate>());
    return decision as ReminderScheduleCandidate;
  }

  void expectSkipped(
    ReminderScheduleDecision decision,
    ReminderScheduleSkipReason reason,
  ) {
    expect(decision, isA<SkippedReminderSchedule>());
    expect((decision as SkippedReminderSchedule).reason, reason);
  }

  test('daysBefore zero schedules on the occurrence local date', () {
    final candidate = scheduled(calculate());

    expect(candidate.scheduledLocalDate, '2026-12-10');
    expect(candidate.scheduledLocalTime, '08:00');
    expect(candidate.scheduledAtUtc, DateTime.utc(2026, 12, 10, 1));
  });

  test('daysBefore subtracts calendar dates by one or more days', () {
    expect(
      scheduled(calculate(daysBefore: 1)).scheduledLocalDate,
      '2026-12-09',
    );
    expect(
      scheduled(calculate(daysBefore: 3)).scheduledLocalDate,
      '2026-12-07',
    );
  });

  test(
    'calendar subtraction handles month, year, and leap-year boundaries',
    () {
      expect(
        scheduled(calculate(occurrenceDate: '2026-03-01', daysBefore: 1))
            .scheduledLocalDate,
        '2026-02-28',
      );
      expect(
        scheduled(calculate(occurrenceDate: '2026-01-01', daysBefore: 1))
            .scheduledLocalDate,
        '2025-12-31',
      );
      expect(
        scheduled(
          calculate(
            occurrenceDate: '2024-03-01',
            daysBefore: 1,
            now: DateTime.utc(2024, 1, 1),
          ),
        ).scheduledLocalDate,
        '2024-02-29',
      );
    },
  );

  test('rejects invalid time, negative daysBefore, date, and timezone', () {
    expectSkipped(
      calculate(reminderTime: '8:00'),
      ReminderScheduleSkipReason.invalidReminderConfiguration,
    );
    expectSkipped(
      calculate(reminderTime: '24:00'),
      ReminderScheduleSkipReason.invalidReminderConfiguration,
    );
    expectSkipped(
      calculate(reminderTime: '12:60'),
      ReminderScheduleSkipReason.invalidReminderConfiguration,
    );
    expectSkipped(
      calculate(daysBefore: -1),
      ReminderScheduleSkipReason.invalidReminderConfiguration,
    );
    expectSkipped(
      calculate(daysBefore: 1 << 60),
      ReminderScheduleSkipReason.invalidReminderConfiguration,
    );
    expectSkipped(
      calculate(occurrenceDate: '2026-02-30'),
      ReminderScheduleSkipReason.invalidOccurrenceDate,
    );
    expectSkipped(
      calculate(timeZoneId: 'Mars/Olympus'),
      ReminderScheduleSkipReason.invalidTimezone,
    );
  });

  test('skips an occurrence supplied as no longer eligible', () {
    expectSkipped(
      calculate(occurrenceEligible: false),
      ReminderScheduleSkipReason.occurrenceNotEligible,
    );
  });

  test('uses each supplied IANA timezone for the same wall-clock time', () {
    final vientiane = scheduled(calculate(timeZoneId: 'Asia/Vientiane'));
    final bangkok = scheduled(calculate(timeZoneId: 'Asia/Bangkok'));
    final utc = scheduled(calculate(timeZoneId: 'UTC'));
    final newYork = scheduled(calculate(timeZoneId: 'America/New_York'));

    expect(vientiane.scheduledAtUtc, DateTime.utc(2026, 12, 10, 1));
    expect(bangkok.scheduledAtUtc, vientiane.scheduledAtUtc);
    expect(utc.scheduledAtUtc, DateTime.utc(2026, 12, 10, 8));
    expect(newYork.scheduledAtUtc, DateTime.utc(2026, 12, 10, 13));
  });

  test('moves a DST gap reminder to the next valid local wall time', () {
    final candidate = scheduled(
      calculate(
        occurrenceDate: '2026-03-08',
        reminderTime: '02:30',
        timeZoneId: 'America/New_York',
      ),
    );

    expect(candidate.scheduledLocalDate, '2026-03-08');
    expect(candidate.scheduledLocalTime, '03:30');
    expect(candidate.scheduledAtUtc, DateTime.utc(2026, 3, 8, 7, 30));
    expectSkipped(
      calculate(
        occurrenceDate: '2026-03-08',
        reminderTime: '02:30',
        timeZoneId: 'America/New_York',
        now: DateTime.utc(2026, 3, 8, 7, 30),
      ),
      ReminderScheduleSkipReason.reminderTimePassed,
    );
  });

  test('chooses the earlier instant during a DST overlap', () {
    final candidate = scheduled(
      calculate(
        occurrenceDate: '2026-11-01',
        reminderTime: '01:30',
        timeZoneId: 'America/New_York',
      ),
    );

    expect(candidate.scheduledLocalTime, '01:30');
    expect(candidate.scheduledAtUtc, DateTime.utc(2026, 11, 1, 5, 30));
  });

  test('uses the occurrence calendar date around a DST transition', () {
    final candidate = scheduled(
      calculate(
        occurrenceDate: '2026-03-09',
        daysBefore: 1,
        reminderTime: '08:00',
        timeZoneId: 'America/New_York',
      ),
    );

    expect(candidate.scheduledLocalDate, '2026-03-08');
    expect(candidate.scheduledAtUtc, DateTime.utc(2026, 3, 8, 12));
  });

  test('skips past and exactly-current reminders without moving them', () {
    expectSkipped(
      calculate(timeZoneId: 'UTC', now: DateTime.utc(2026, 12, 10, 8)),
      ReminderScheduleSkipReason.reminderTimePassed,
    );
    expectSkipped(
      calculate(timeZoneId: 'UTC', now: DateTime.utc(2026, 12, 10, 8, 1)),
      ReminderScheduleSkipReason.reminderTimePassed,
    );
    expect(
      scheduled(
        calculate(timeZoneId: 'UTC', now: DateTime.utc(2026, 12, 10, 7, 59)),
      ).scheduledAtUtc,
      DateTime.utc(2026, 12, 10, 8),
    );
  });
}
