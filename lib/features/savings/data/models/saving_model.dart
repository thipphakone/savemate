import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart' as db;
import '../../domain/entities/saving.dart' as domain;

class SavingModel {
  final String id;
  final String occurrenceId;
  final String? goalId;
  final int amountMinor;
  final String currencyCode;
  final DateTime savedAt;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SavingModel({
    required this.id,
    required this.occurrenceId,
    this.goalId,
    required this.amountMinor,
    required this.currencyCode,
    required this.savedAt,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SavingModel.fromData(db.Saving data) => SavingModel(
    id: data.id,
    occurrenceId: data.occurrenceId,
    goalId: data.goalId,
    amountMinor: data.amountMinor,
    currencyCode: data.currencyCode,
    savedAt: data.savedAt.toUtc(),
    note: data.note,
    createdAt: data.createdAt.toUtc(),
    updatedAt: data.updatedAt.toUtc(),
  );

  factory SavingModel.fromEntity(domain.Saving entity) => SavingModel(
    id: entity.id,
    occurrenceId: entity.occurrenceId,
    goalId: entity.goalId,
    amountMinor: entity.amountMinor,
    currencyCode: entity.currencyCode,
    savedAt: entity.savedAt,
    note: entity.note,
    createdAt: entity.createdAt,
    updatedAt: entity.updatedAt,
  );

  domain.Saving toEntity() => domain.Saving(
    id: id,
    occurrenceId: occurrenceId,
    goalId: goalId,
    amountMinor: amountMinor,
    currencyCode: currencyCode,
    savedAt: savedAt,
    note: note,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  db.SavingsCompanion toCompanion() => db.SavingsCompanion.insert(
    id: id,
    occurrenceId: occurrenceId,
    goalId: Value(goalId),
    amountMinor: amountMinor,
    currencyCode: currencyCode,
    savedAt: Value(savedAt),
    note: Value(note),
    createdAt: Value(createdAt),
    updatedAt: Value(updatedAt),
  );
}
