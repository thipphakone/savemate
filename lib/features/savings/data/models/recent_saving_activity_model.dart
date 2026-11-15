import '../../../../core/database/app_database.dart' as db;
import '../../domain/entities/recent_saving_activity.dart' as domain;
import 'saving_model.dart';

class RecentSavingActivityModel {
  const RecentSavingActivityModel({
    required this.saving,
    required this.planId,
    required this.planName,
    required this.occurrenceDate,
  });

  final SavingModel saving;
  final String planId;
  final String planName;
  final String occurrenceDate;

  factory RecentSavingActivityModel.fromJoinedData(
    db.Saving saving,
    db.SavingOccurrence occurrence,
    db.SavingPlan plan,
  ) => RecentSavingActivityModel(
    saving: SavingModel.fromData(saving),
    planId: plan.id,
    planName: plan.name,
    occurrenceDate: occurrence.scheduledDate,
  );

  domain.RecentSavingActivity toEntity() => domain.RecentSavingActivity(
    saving: saving.toEntity(),
    planId: planId,
    planName: planName,
    occurrenceDate: occurrenceDate,
  );
}
