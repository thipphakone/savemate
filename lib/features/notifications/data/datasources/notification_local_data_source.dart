import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart' as db;
import '../../../saving_plans/domain/entities/saving_plan.dart';
import '../../domain/entities/reminder_configuration.dart';
import '../../domain/repositories/reminder_configuration_repository.dart';
import '../../domain/entities/reminder_schedule_record.dart';
import '../../domain/repositories/reminder_schedule_repository.dart';

class NotificationLocalDataSource
    implements ReminderScheduleRepository, ReminderConfigurationRepository {
  NotificationLocalDataSource(this.database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final db.AppDatabase database;
  final DateTime Function() _now;

  @override
  Future<ReminderConfiguration?> getByPlanId(String planId) async {
    final rows = await (database.select(
      database.notifications,
    )..where((row) => row.planId.equals(planId))).get();
    if (rows.length > 1) {
      throw StateError(
        'Multiple reminder configurations exist for Plan $planId.',
      );
    }
    return rows.isEmpty ? null : _configuration(rows.single);
  }

  @override
  Future<void> save(ReminderConfiguration configuration) async {
    _validate(configuration);
    await database.transaction(() async {
      final rows = await (database.select(
        database.notifications,
      )..where((row) => row.planId.equals(configuration.planId))).get();
      if (rows.length > 1) {
        throw StateError(
          'Multiple reminder configurations exist for Plan ${configuration.planId}; resolve them before editing.',
        );
      }
      final existing = rows.isEmpty ? null : rows.first;
      if (existing == null) {
        await database
            .into(database.notifications)
            .insert(
              db.NotificationsCompanion.insert(
                id: configuration.id,
                planId: configuration.planId,
                reminderTime: configuration.reminderTime,
                daysBefore: Value(configuration.daysBefore),
                enabled: Value(configuration.enabled),
                createdAt: Value(configuration.createdAt.toUtc()),
                updatedAt: Value(_now().toUtc()),
              ),
            );
        return;
      }
      await (database.update(
        database.notifications,
      )..where((row) => row.id.equals(existing.id))).write(
        db.NotificationsCompanion(
          reminderTime: Value(configuration.reminderTime),
          daysBefore: Value(configuration.daysBefore),
          enabled: Value(configuration.enabled),
          updatedAt: Value(_now().toUtc()),
        ),
      );
    });
  }

  @override
  Future<void> setEnabled(String planId, bool enabled) async {
    await database.transaction(() async {
      final rows = await (database.select(
        database.notifications,
      )..where((row) => row.planId.equals(planId))).get();
      if (rows.length > 1) {
        throw StateError(
          'Multiple reminder configurations exist for Plan $planId.',
        );
      }
      if (rows.isEmpty || rows.single.enabled == enabled) return;
      await (database.update(
        database.notifications,
      )..where((row) => row.id.equals(rows.single.id))).write(
        db.NotificationsCompanion(
          enabled: Value(enabled),
          updatedAt: Value(_now().toUtc()),
        ),
      );
    });
  }

  @override
  Future<void> deleteByPlanId(String planId) async {
    await database.transaction(() async {
      final rows = await (database.select(
        database.notifications,
      )..where((row) => row.planId.equals(planId))).get();
      if (rows.length > 1) {
        throw StateError(
          'Multiple reminder configurations exist for Plan $planId.',
        );
      }
      if (rows.isNotEmpty) {
        await (database.delete(
          database.notifications,
        )..where((row) => row.planId.equals(planId))).go();
      }
    });
  }

  @override
  Future<List<ReminderConfiguration>> getAllEnabled() async {
    final rows =
        await (database.select(database.notifications)
              ..where((row) => row.enabled.equals(true))
              ..orderBy([(row) => OrderingTerm.asc(row.planId)]))
            .get();
    final seenPlans = <String>{};
    for (final row in rows) {
      if (!seenPlans.add(row.planId)) {
        throw StateError(
          'Multiple enabled reminder configurations exist for Plan ${row.planId}.',
        );
      }
    }
    return rows.map(_configuration).toList(growable: false);
  }

  ReminderConfiguration _configuration(db.Notification row) =>
      ReminderConfiguration(
        id: row.id,
        planId: row.planId,
        enabled: row.enabled,
        daysBefore: row.daysBefore,
        reminderTime: row.reminderTime,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  void _validate(ReminderConfiguration configuration) {
    if (configuration.id.trim().isEmpty ||
        configuration.planId.trim().isEmpty) {
      throw ArgumentError('Reminder and Plan IDs must not be empty.');
    }
    if (configuration.daysBefore < 0) {
      throw ArgumentError.value(configuration.daysBefore, 'daysBefore');
    }
    final match = RegExp(r'^(\d{2}):(\d{2})$')
        .firstMatch(configuration.reminderTime);
    final hour = int.tryParse(match?.group(1) ?? '');
    final minute = int.tryParse(match?.group(2) ?? '');
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      throw ArgumentError.value(configuration.reminderTime, 'reminderTime');
    }
  }

  @override
  Future<List<ReminderScheduleRecord>> getScheduleRecords({
    String? planId,
    String? occurrenceId,
  }) async {
    final reminders = database.notifications;
    final plans = database.savingPlans;
    final occurrences = database.savingOccurrences;
    final savings = database.savings;
    final query = database.select(reminders).join([
      innerJoin(plans, plans.id.equalsExp(reminders.planId)),
      leftOuterJoin(occurrences, occurrences.planId.equalsExp(plans.id)),
      leftOuterJoin(savings, savings.occurrenceId.equalsExp(occurrences.id)),
    ]);
    if (planId != null) query.where(reminders.planId.equals(planId));
    if (occurrenceId != null) {
      query.where(occurrences.id.equals(occurrenceId));
    }
    query.orderBy([
      OrderingTerm.asc(reminders.planId),
      OrderingTerm.asc(reminders.id),
      OrderingTerm.asc(occurrences.scheduledDate),
    ]);

    final rows = await query.get();
    return rows
        .map((row) {
          final reminder = row.readTable(reminders);
          final plan = row.readTable(plans);
          final occurrence = row.readTableOrNull(occurrences);
          final saving = row.readTableOrNull(savings);
          return ReminderScheduleRecord(
            reminderConfigurationId: reminder.id,
            planId: reminder.planId,
            planStatus: SavingPlanStatus.values.firstWhere(
              (status) => status.name == plan.status,
              orElse: () => SavingPlanStatus.paused,
            ),
            enabled: reminder.enabled,
            reminderTime: reminder.reminderTime,
            daysBefore: reminder.daysBefore,
            occurrenceId: occurrence?.id,
            occurrenceDate: occurrence?.scheduledDate,
            hasSaving: saving != null,
          );
        })
        .toList(growable: false);
  }
}
