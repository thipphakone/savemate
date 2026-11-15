import '../../domain/entities/saving_occurrence.dart';
import '../../domain/repositories/saving_occurrence_repository.dart';
import '../../domain/services/occurrence_status_calculator.dart';
import '../datasources/savings_local_data_source.dart';

class SavingOccurrenceRepositoryImpl implements SavingOccurrenceRepository {
  final SavingsLocalDataSource localDataSource;
  final OccurrenceStatusCalculator statusCalculator;
  final DateTime Function() _now;

  SavingOccurrenceRepositoryImpl(
    this.localDataSource, {
    this.statusCalculator = const OccurrenceStatusCalculator(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  @override
  Future<List<SavingOccurrence>> getAll() async =>
      (await localDataSource.getAllOccurrences())
          .map((model) => model.toEntity())
          .toList();

  @override
  Future<List<SavingOccurrence>> getByDate(String date) async =>
      (await localDataSource.getOccurrencesByDate(date))
          .map((model) => model.toEntity())
          .toList();

  @override
  Future<List<SavingOccurrence>> getByDateRange({
    required String startDate,
    required String endDateInclusive,
  }) async => (await localDataSource.getOccurrencesByDateRange(
    startDate: startDate,
    endDateInclusive: endDateInclusive,
  )).map((model) => model.toEntity()).toList();

  @override
  Future<List<SavingOccurrence>> getByPlanId(String planId) async =>
      (await localDataSource.getOccurrencesByPlanId(planId))
          .map((model) => model.toEntity())
          .toList();

  @override
  Future<List<SavingOccurrence>> getByStatus(OccurrenceStatus status) async {
    final occurrences = await getAll();
    final now = _now();
    return occurrences
        .where(
          (occurrence) =>
              statusCalculator.calculate(occurrence: occurrence, now: now) ==
              status,
        )
        .toList();
  }
}
