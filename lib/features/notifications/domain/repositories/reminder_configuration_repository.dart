import '../entities/reminder_configuration.dart';

abstract interface class ReminderConfigurationRepository {
  Future<ReminderConfiguration?> getByPlanId(String planId);
  Future<void> save(ReminderConfiguration configuration);
  Future<void> setEnabled(String planId, bool enabled);
  Future<void> deleteByPlanId(String planId);
  Future<List<ReminderConfiguration>> getAllEnabled();
}
