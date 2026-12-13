import '../entities/saving_plan.dart';

abstract interface class SavingPlanRepository {
  // Create a new saving plan.
  Future<void> create(SavingPlan plan, {bool synchronizeNotifications = true});

  // Extend the upcoming occurrence window for all non-archived plans.
  Future<void> refreshUpcomingOccurrences({required String timezoneId});

  // Update an existing saving plan.
  // The implementation must preserve historical occurrences
  // and update affected future occurrences atomically.
  Future<void> update(SavingPlan plan, {bool synchronizeNotifications = true});

  // Archive a plan without deleting its history.
  Future<void> archive(String id);

  // Complete an Active or Paused Plan while preserving its history.
  Future<void> complete(String id);

  // Restore an archived plan to its previous status. Legacy archives without
  // a preserved status are restored as paused by the data implementation.
  Future<void> restore(String id, {required String timezoneId});

  // Pause without deleting occurrences already generated.
  Future<void> pause(String id);

  // Resume and fill the current rolling window without duplicating dates.
  Future<void> resume(String id, {required String timezoneId});

  // Retrieve all plans.
  // Archived plans are excluded by default.
  Future<List<SavingPlan>> getAll({bool includeArchived = false});

  // Retrieve a plan by ID.
  Future<SavingPlan?> getById(String id);

  // Retrieve completed plans, including completed plans later archived.
  Future<List<SavingPlan>> getCompleted();
}
