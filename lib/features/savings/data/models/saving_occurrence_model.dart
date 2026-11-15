import '../../../../core/database/app_database.dart' as db;
import '../../domain/entities/saving_occurrence.dart' as domain;
import 'saving_model.dart';

class SavingOccurrenceModel {
  final String id;
  final String planId;
  final String scheduledDate;
  final int plannedAmountMinor;
  final String currencyCode;
  final DateTime createdAt;
  final SavingModel? saving;

  const SavingOccurrenceModel({
    required this.id,
    required this.planId,
    required this.scheduledDate,
    required this.plannedAmountMinor,
    required this.currencyCode,
    required this.createdAt,
    this.saving,
  });

  factory SavingOccurrenceModel.fromJoinedData(
    db.SavingOccurrence occurrence,
    db.Saving? saving,
  ) => SavingOccurrenceModel(
    id: occurrence.id,
    planId: occurrence.planId,
    scheduledDate: occurrence.scheduledDate,
    plannedAmountMinor: occurrence.plannedAmountMinor,
    currencyCode: occurrence.currencyCode,
    createdAt: occurrence.createdAt,
    saving: saving == null ? null : SavingModel.fromData(saving),
  );

  domain.SavingOccurrence toEntity() => domain.SavingOccurrence(
    id: id,
    planId: planId,
    scheduledDate: scheduledDate,
    plannedAmountMinor: plannedAmountMinor,
    currencyCode: currencyCode,
    createdAt: createdAt,
    saving: saving?.toEntity(),
  );
}
