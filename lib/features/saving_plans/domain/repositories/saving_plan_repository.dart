import '../entities/saving_plan.dart';

abstract interface class SavingPlanRepository {
  // Create a new saving plan.
  Future<void> create(SavingPlan plan);

  // Update an existing saving plan.
  // The implementation must preserve historical occurrences
  // and update affected future occurrences atomically.
  Future<void> update(SavingPlan plan);

  // Archive a plan without deleting its history.
  Future<void> archive(String id);

  // Retrieve all plans.
  // Archived plans are excluded by default.
  Future<List<SavingPlan>> getAll({bool includeArchived = false});

  // Retrieve a plan by ID.
  Future<SavingPlan?> getById(String id);
}
