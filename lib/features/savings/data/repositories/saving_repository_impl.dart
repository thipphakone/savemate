import 'dart:developer' as developer;

import 'package:uuid/uuid.dart';

import '../../domain/entities/saving.dart';
import '../../domain/entities/saving_goal_option.dart';
import '../../domain/entities/recent_saving_activity.dart';
import '../../domain/entities/saving_plan_total.dart';
import '../../domain/errors/saving_errors.dart';
import '../../domain/repositories/saving_repository.dart';
import '../../../notifications/domain/services/notification_lifecycle_synchronizer.dart';
import '../datasources/savings_local_data_source.dart';

class SavingRepositoryImpl implements SavingRepository {
  final SavingsLocalDataSource localDataSource;
  final NotificationLifecycleSynchronizer? notificationSynchronizer;
  final DateTime Function() _now;

  SavingRepositoryImpl(
    this.localDataSource, {
    DateTime Function()? now,
    this.notificationSynchronizer,
  }) : _now = now ?? DateTime.now;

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
    await _syncOccurrence(model.occurrenceId);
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
    await _syncOccurrence(model.occurrenceId);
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
  Future<bool> delete(String id) async {
    final occurrenceId = await localDataSource.deleteSavingAndGetOccurrenceId(
      id,
    );
    if (occurrenceId == null) return false;
    await _syncAll();
    return true;
  }

  Future<void> _syncAll() async {
    try {
      final result = await notificationSynchronizer?.reconcileAll();
      if (result != null && !result.succeeded) {
        developer.log(
          'Saving deletion succeeded, but the reminder schedule needs reconciliation.',
          name: 'savemate.notifications',
          error: result.error ?? result.reconciliation,
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Saving deletion succeeded, but reminder synchronization failed.',
        name: 'savemate.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _syncOccurrence(String occurrenceId) async {
    try {
      final result = await notificationSynchronizer?.reconcileOccurrence(
        occurrenceId,
      );
      if (result != null && !result.succeeded) {
        developer.log(
          'Saving mutation succeeded, but reminder $occurrenceId needs reconciliation.',
          name: 'savemate.notifications',
          error: result.error ?? result.reconciliation,
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Saving mutation succeeded, but reminder synchronization failed.',
        name: 'savemate.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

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
