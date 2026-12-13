import '../entities/reminder_schedule_record.dart';

abstract interface class ReminderScheduleRepository {
  Future<List<ReminderScheduleRecord>> getScheduleRecords({
    String? planId,
    String? occurrenceId,
  });
}
