import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart' as db;
import '../../domain/entities/saving_plan.dart' as domain;

class SavingPlanModel {
  final String id;
  final String name;
  final String frequency;
  final int amountMinor;
  final String currencyCode;
  final String startDate;
  final String? endDate;
  final Map<String, Object?>? scheduleConfig;
  final String timezoneId;
  final String status;
  final String? statusBeforeArchive;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Convert a domain entity into a data model.
  factory SavingPlanModel.fromEntity(domain.SavingPlan entity) {
    return SavingPlanModel(
      id: entity.id,
      name: entity.name,
      frequency: entity.frequency.name,
      amountMinor: entity.amountMinor,
      currencyCode: entity.currencyCode,
      startDate: entity.startDate,
      endDate: entity.endDate,
      scheduleConfig: entity.scheduleConfig,
      timezoneId: entity.timezoneId,
      status: entity.status.name,
      statusBeforeArchive: entity.statusBeforeArchive?.name,
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
    );
  }

  const SavingPlanModel({
    required this.id,
    required this.name,
    required this.frequency,
    required this.amountMinor,
    required this.currencyCode,
    required this.startDate,
    this.endDate,
    this.scheduleConfig,
    required this.timezoneId,
    required this.status,
    this.statusBeforeArchive,
    required this.createdAt,
    required this.updatedAt,
  });

  // Convert Drift database row into a model.
  factory SavingPlanModel.fromData(db.SavingPlan data) {
    final configJson = data.scheduleConfig;

    Map<String, Object?>? config;

    if (configJson != null) {
      config = Map<String, Object?>.from(jsonDecode(configJson) as Map);
    }

    return SavingPlanModel(
      id: data.id,
      name: data.name,
      frequency: data.frequency,
      amountMinor: data.amountMinor,
      currencyCode: data.currencyCode,
      startDate: data.startDate,
      endDate: data.endDate,
      scheduleConfig: config,
      timezoneId: data.timezoneId,
      status: data.status,
      statusBeforeArchive: data.statusBeforeArchive,
      createdAt: data.createdAt,
      updatedAt: data.updatedAt,
    );
  }

  // Convert model into a domain entity.
  domain.SavingPlan toEntity() {
    return domain.SavingPlan(
      id: id,
      name: name,
      frequency: domain.SavingFrequency.values.byName(frequency),
      amountMinor: amountMinor,
      currencyCode: currencyCode,
      startDate: startDate,
      endDate: endDate,
      scheduleConfig: scheduleConfig,
      timezoneId: timezoneId,
      status: domain.SavingPlanStatus.values.byName(status),
      statusBeforeArchive: switch (statusBeforeArchive) {
        'active' => domain.SavingPlanStatus.active,
        'paused' => domain.SavingPlanStatus.paused,
        _ => null,
      },
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  // Convert model into a Drift companion for insertion.
  db.SavingPlansCompanion toCompanion() {
    return db.SavingPlansCompanion.insert(
      id: id,
      name: name,
      frequency: frequency,
      amountMinor: amountMinor,
      currencyCode: currencyCode,
      startDate: startDate,
      endDate: Value(endDate),
      scheduleConfig: Value(
        scheduleConfig == null ? null : jsonEncode(scheduleConfig),
      ),
      timezoneId: timezoneId,
      status: Value(status),
      statusBeforeArchive: Value(statusBeforeArchive),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }
}
