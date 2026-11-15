import '../entities/saving.dart';
import '../entities/saving_goal_option.dart';
import '../entities/recent_saving_activity.dart';
import '../entities/saving_plan_total.dart';

/// Local repository contract for Saving records.
abstract interface class SavingRepository {
  /// Records a Saving for an existing occurrence.
  /// Currency is inherited from that occurrence and cannot be selected here.
  Future<Saving> create({
    required String occurrenceId,
    required int amountMinor,
    String? goalId,
    String? note,
  });

  /// Updates amount, note, and goal while preserving occurrence and currency.
  Future<Saving> update({
    required String id,
    required int amountMinor,
    required String? note,
    required String? goalId,
  });

  Future<List<SavingGoalOption>> getGoalsByCurrency(String currencyCode);

  Future<Saving?> getById(String id);

  Future<Saving?> getByOccurrenceId(String occurrenceId);

  /// Hard-deletes a Saving; its occurrence remains in the database.
  Future<bool> delete(String id);

  /// Returns records whose savedAt is in `[start, endExclusive)`.
  Future<List<Saving>> getByDateRange({
    required DateTime start,
    required DateTime endExclusive,
  });

  /// Returns the actual saved minor-unit total, independently for each currency.
  Future<Map<String, int>> getTotalsByCurrency();

  /// Returns actual totals grouped by plan and Saving currency.
  Future<List<SavingPlanTotal>> getTotalsByPlan();

  /// Returns recent actual Saving records with plan and occurrence context.
  Future<List<RecentSavingActivity>> getRecentActivities({required int limit});
}
