import '../entities/saving_occurrence.dart';
import '../services/occurrence_status_calculator.dart';

/// Read access to occurrences, with status filters derived at query time.
abstract interface class SavingOccurrenceRepository {
  Future<List<SavingOccurrence>> getAll();

  Future<List<SavingOccurrence>> getByDate(String date);

  Future<List<SavingOccurrence>> getByDateRange({
    required String startDate,
    required String endDateInclusive,
  });

  Future<List<SavingOccurrence>> getByPlanId(String planId);

  Future<List<SavingOccurrence>> getByStatus(OccurrenceStatus status);
}
