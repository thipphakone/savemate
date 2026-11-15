import 'package:uuid/uuid.dart';

import '../../domain/entities/saving.dart';
import '../../domain/entities/saving_goal_option.dart';
import '../../domain/entities/recent_saving_activity.dart';
import '../../domain/entities/saving_plan_total.dart';
import '../../domain/errors/saving_errors.dart';
import '../../domain/repositories/saving_repository.dart';
import '../datasources/savings_local_data_source.dart';

class SavingRepositoryImpl implements SavingRepository {
  final SavingsLocalDataSource localDataSource;
  final DateTime Function() _now;

  SavingRepositoryImpl(this.localDataSource, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  @override
  Future<Saving> create({
    required String occurrenceId,
    required int amountMinor,
    String? goalId,
    String? note,
  }) async {
    if (amountMinor <= 0) {
      throw InvalidSavingAmountException(amountMinor);
    }
    final recordedAt = _now().toUtc();
    final model = await localDataSource.createSaving(
      id: const Uuid().v4(),
      occurrenceId: occurrenceId,
      amountMinor: amountMinor,
      goalId: goalId,
      note: note,
      savedAt: recordedAt,
      createdAt: recordedAt,
      updatedAt: recordedAt,
    );
    return model.toEntity();
  }

  @override
  Future<Saving> update({
    required String id,
    required int amountMinor,
    required String? note,
    required String? goalId,
  }) async {
    if (amountMinor <= 0) {
      throw InvalidSavingAmountException(amountMinor);
    }
    final model = await localDataSource.updateSaving(
      id: id,
      amountMinor: amountMinor,
      note: note,
      goalId: goalId,
      updatedAt: _now().toUtc(),
    );
    return model.toEntity();
  }

  @override
  Future<List<SavingGoalOption>> getGoalsByCurrency(String currencyCode) =>
      localDataSource.getGoalsByCurrency(currencyCode);
  @override
  Future<Saving?> getById(String id) async =>
      (await localDataSource.getSavingById(id))?.toEntity();

  @override
  Future<Saving?> getByOccurrenceId(String occurrenceId) async =>
      (await localDataSource.getSavingByOccurrenceId(occurrenceId))?.toEntity();

  @override
  Future<bool> delete(String id) => localDataSource.deleteSaving(id);

  @override
  Future<List<Saving>> getByDateRange({
    required DateTime start,
    required DateTime endExclusive,
  }) async => (await localDataSource.getSavingsByDateRange(
    start: start,
    endExclusive: endExclusive,
  )).map((model) => model.toEntity()).toList();

  @override
  Future<Map<String, int>> getTotalsByCurrency() =>
      localDataSource.getSavingTotalsByCurrency();

  @override
  Future<List<SavingPlanTotal>> getTotalsByPlan() =>
      localDataSource.getSavingTotalsByPlan();

  @override
  Future<List<RecentSavingActivity>> getRecentActivities({
    required int limit,
  }) async =>
      (await localDataSource.getRecentSavingActivities(limit: limit))
          .map((model) => model.toEntity())
          .toList();
}
