import 'dart:developer' as developer;

import '../../domain/entities/saving_plan.dart';
import '../../domain/repositories/saving_plan_repository.dart';
import '../../domain/services/schedule_generator.dart';
import '../../domain/services/smart_saving_calculator.dart';
import '../../../notifications/domain/services/notification_lifecycle_synchronizer.dart';
import '../datasources/saving_plan_local_datasource.dart';
import '../models/saving_plan_model.dart';

class SavingPlanRepositoryImpl implements SavingPlanRepository {
  final SavingPlanLocalDataSource localDataSource;
  final ScheduleGenerator scheduleGenerator;
  final SmartSavingCalculator smartSavingCalculator;
  final NotificationLifecycleSynchronizer? notificationSynchronizer;
  final DateTime Function() _now;

  SavingPlanRepositoryImpl(
    this.localDataSource, {
    this.scheduleGenerator = const ScheduleGenerator(),
    this.smartSavingCalculator = const SmartSavingCalculator(),
    this.notificationSynchronizer,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  @override
  Future<void> create(
    SavingPlan plan, {
    bool synchronizeNotifications = true,
  }) async {
    final model = SavingPlanModel.fromEntity(plan);
    final scheduledDates = plan.status == SavingPlanStatus.active
        ? _generateUpcomingDates(plan)
        : const <DateTime>[];

    await localDataSource.insertWithOccurrences(
      model,
      scheduledDates,
      _plannedAmountsByDate(plan, scheduledDates),
    );
    if (synchronizeNotifications) await _syncAll();
  }

  @override
  Future<void> refreshUpcomingOccurrences({required String timezoneId}) async {
    await localDataSource.updateDeviceTimezone(timezoneId);
    final plans = await getAll();

    for (final plan in plans.where(
      (plan) => plan.status == SavingPlanStatus.active,
    )) {
      final model = SavingPlanModel.fromEntity(plan);
      final dates = _generateUpcomingDates(plan);
      await localDataSource.insertOccurrencesIfMissing(
        model,
        dates,
        _plannedAmountsByDate(plan, dates),
      );
    }
  }

  List<DateTime> _generateUpcomingDates(SavingPlan plan) {
    final today = _dateOnly(_now());
    // The rolling window contains today and the following 89 calendar days.
    final windowEnd = DateTime(today.year, today.month, today.day + 89);
    final startDate = DateTime.parse(plan.startDate);
    final endDate = plan.endDate == null ? null : DateTime.parse(plan.endDate!);
    return scheduleGenerator.generate(
      frequency: plan.frequency,
      startDate: startDate,
      endDate: endDate,
      from: today,
      to: windowEnd,
      scheduleConfig: plan.scheduleConfig,
    );
  }

  @override
  Future<void> update(
    SavingPlan plan, {
    bool synchronizeNotifications = true,
  }) async {
    final model = SavingPlanModel.fromEntity(plan);
    final dates = _generateUpcomingDates(plan);
    final updated = await localDataSource.updateWithOccurrences(
      model,
      today: _formatDate(_dateOnly(_now())),
      scheduledDates: dates,
      plannedAmountsByDate: _plannedAmountsByDate(plan, dates),
      insertMissing: plan.status == SavingPlanStatus.active,
    );

    if (!updated) {
      throw StateError('Cannot update saving plan: ${plan.id} was not found.');
    }
    if (synchronizeNotifications) await _syncAll();
  }

  @override
  Future<void> archive(String id) async {
    final archived = await localDataSource.archive(id, _now().toUtc());

    if (!archived) {
      throw StateError('Cannot archive saving plan: $id was not found.');
    }
    await _syncPlan(id);
  }

  @override
  Future<void> complete(String id) async {
    final completed = await localDataSource.complete(id, _now().toUtc());
    if (!completed) {
      throw StateError(
        'Cannot complete saving plan: $id was not found or is not active.',
      );
    }
    await _syncPlan(id);
  }

  @override
  Future<void> restore(String id, {required String timezoneId}) async {
    final archivedPlan = await getById(id);
    if (archivedPlan == null ||
        archivedPlan.status != SavingPlanStatus.archived) {
      throw StateError('Cannot restore saving plan: $id is not archived.');
    }

    final restoredStatus =
        archivedPlan.statusBeforeArchive ?? SavingPlanStatus.paused;
    final restoredPlan = SavingPlan(
      id: archivedPlan.id,
      name: archivedPlan.name,
      frequency: archivedPlan.frequency,
      amountMinor: archivedPlan.amountMinor,
      currencyCode: archivedPlan.currencyCode,
      startDate: archivedPlan.startDate,
      endDate: archivedPlan.endDate,
      scheduleConfig: archivedPlan.scheduleConfig,
      timezoneId: timezoneId,
      status: restoredStatus,
      createdAt: archivedPlan.createdAt,
      updatedAt: _now().toUtc(),
    );
    final scheduledDates = restoredStatus == SavingPlanStatus.active
        ? _generateUpcomingDates(restoredPlan)
        : const <DateTime>[];

    final restored = await localDataSource.restoreWithOccurrences(
      SavingPlanModel.fromEntity(restoredPlan),
      scheduledDates,
      _plannedAmountsByDate(restoredPlan, scheduledDates),
    );
    if (!restored) {
      throw StateError('Cannot restore saving plan: $id changed state.');
    }
    if (restoredStatus == SavingPlanStatus.active) {
      await _syncAll();
    } else {
      await _syncPlan(id);
    }
  }

  @override
  Future<void> pause(String id) async {
    final paused = await localDataSource.pause(id, _now().toUtc());
    if (!paused) {
      throw StateError('Cannot pause saving plan: $id was not found.');
    }
    await _syncPlan(id);
  }

  @override
  Future<void> resume(String id, {required String timezoneId}) async {
    final plan = await getById(id);
    if (plan == null) {
      throw StateError('Cannot resume saving plan: $id was not found.');
    }
    final resumedPlan = SavingPlan(
      id: plan.id,
      name: plan.name,
      frequency: plan.frequency,
      amountMinor: plan.amountMinor,
      currencyCode: plan.currencyCode,
      startDate: plan.startDate,
      endDate: plan.endDate,
      scheduleConfig: plan.scheduleConfig,
      timezoneId: timezoneId,
      status: SavingPlanStatus.active,
      createdAt: plan.createdAt,
      updatedAt: _now().toUtc(),
    );
    final scheduledDates = _generateUpcomingDates(resumedPlan);
    final resumed = await localDataSource.resumeWithOccurrences(
      SavingPlanModel.fromEntity(resumedPlan),
      scheduledDates,
      _plannedAmountsByDate(resumedPlan, scheduledDates),
    );
    if (!resumed) {
      throw StateError('Cannot resume saving plan: $id was not found.');
    }
    await _syncAll();
  }

  Future<void> _syncPlan(String id) async {
    await _sync(() => notificationSynchronizer?.reconcilePlan(id), 'Plan $id');
  }

  Future<void> _syncAll() async {
    await _sync(notificationSynchronizer?.reconcileAll, 'Saving Plans');
  }

  Future<void> _sync(
    Future<NotificationLifecycleSyncResult>? Function()? operation,
    String source,
  ) async {
    try {
      final result = await operation?.call();
      if (result != null && !result.succeeded) {
        developer.log(
          '$source mutation succeeded, but its reminder schedule needs reconciliation.',
          name: 'savemate.notifications',
          error: result.error ?? result.reconciliation,
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        '$source mutation succeeded, but reminder synchronization failed.',
        name: 'savemate.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<List<SavingPlan>> getAll({bool includeArchived = false}) async {
    final models = await localDataSource.getAll(
      includeArchived: includeArchived,
    );

    return models.map((model) => model.toEntity()).toList();
  }

  @override
  Future<SavingPlan?> getById(String id) async {
    final model = await localDataSource.getById(id);

    return model?.toEntity();
  }

  @override
  Future<List<SavingPlan>> getCompleted() async =>
      (await localDataSource.getCompleted())
          .map((model) => model.toEntity())
          .toList();

  Map<String, int> _plannedAmountsByDate(
    SavingPlan plan,
    List<DateTime> requestedDates,
  ) {
    if (!plan.isSmartPlan) {
      return {
        for (final date in requestedDates) _formatDate(date): plan.amountMinor,
      };
    }

    final target = plan.targetAmountMinor;
    final endDate = plan.endDate;
    if (target == null || endDate == null) {
      throw ArgumentError(
        'A target-based plan requires a positive target and end date.',
      );
    }
    final allDates = scheduleGenerator.generate(
      frequency: plan.frequency,
      startDate: DateTime.parse(plan.startDate),
      endDate: DateTime.parse(endDate),
      from: DateTime.parse(plan.startDate),
      to: DateTime.parse(endDate),
      scheduleConfig: plan.scheduleConfig,
    );
    final allocations = smartSavingCalculator.allocate(
      targetAmountMinor: target,
      dates: allDates,
    );
    final allByDate = <String, int>{
      for (var index = 0; index < allDates.length; index++)
        _formatDate(allDates[index]): allocations[index],
    };
    return {
      for (final date in requestedDates)
        _formatDate(date): allByDate[_formatDate(date)] ?? plan.amountMinor,
    };
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
