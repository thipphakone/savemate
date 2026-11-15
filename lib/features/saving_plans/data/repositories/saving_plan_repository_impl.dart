import '../../domain/entities/saving_plan.dart';
import '../../domain/repositories/saving_plan_repository.dart';
import '../../domain/services/schedule_generator.dart';
import '../datasources/saving_plan_local_datasource.dart';
import '../models/saving_plan_model.dart';

class SavingPlanRepositoryImpl implements SavingPlanRepository {
  final SavingPlanLocalDataSource localDataSource;
  final ScheduleGenerator scheduleGenerator;
  final DateTime Function() _now;

  SavingPlanRepositoryImpl(
    this.localDataSource, {
    this.scheduleGenerator = const ScheduleGenerator(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  @override
  Future<void> create(SavingPlan plan) async {
    final model = SavingPlanModel.fromEntity(plan);
    final scheduledDates = _generateUpcomingDates(plan);

    await localDataSource.insertWithOccurrences(model, scheduledDates);
  }

  @override
  Future<void> refreshUpcomingOccurrences({required String timezoneId}) async {
    await localDataSource.updateDeviceTimezone(timezoneId);
    final plans = await getAll();

    for (final plan in plans.where(
      (plan) => plan.status == SavingPlanStatus.active,
    )) {
      final model = SavingPlanModel.fromEntity(plan);
      await localDataSource.insertOccurrencesIfMissing(
        model,
        _generateUpcomingDates(plan),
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
  Future<void> update(SavingPlan plan) async {
    final model = SavingPlanModel.fromEntity(plan);
    final updated = await localDataSource.updateWithOccurrences(
      model,
      today: _formatDate(_dateOnly(_now())),
      scheduledDates: _generateUpcomingDates(plan),
      insertMissing: plan.status == SavingPlanStatus.active,
    );

    if (!updated) {
      throw StateError('Cannot update saving plan: ${plan.id} was not found.');
    }
  }

  @override
  Future<void> archive(String id) async {
    final archived = await localDataSource.archive(id, _now().toUtc());

    if (!archived) {
      throw StateError('Cannot archive saving plan: $id was not found.');
    }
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
    );
    if (!restored) {
      throw StateError('Cannot restore saving plan: $id changed state.');
    }
  }

  @override
  Future<void> pause(String id) async {
    final paused = await localDataSource.pause(id, _now().toUtc());
    if (!paused) {
      throw StateError('Cannot pause saving plan: $id was not found.');
    }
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
    final resumed = await localDataSource.resumeWithOccurrences(
      SavingPlanModel.fromEntity(resumedPlan),
      _generateUpcomingDates(resumedPlan),
    );
    if (!resumed) {
      throw StateError('Cannot resume saving plan: $id was not found.');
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

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
