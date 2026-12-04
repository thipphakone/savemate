import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/database/app_database.dart' as db;
import '../models/saving_plan_model.dart';

class SavingPlanLocalDataSource {
  final db.AppDatabase database;

  SavingPlanLocalDataSource(this.database);

  // Insert a plan and its initial occurrences atomically.
  Future<void> insertWithOccurrences(
    SavingPlanModel model,
    List<DateTime> scheduledDates,
    Map<String, int> plannedAmountsByDate,
  ) async {
    await database.transaction(() async {
      await database.into(database.savingPlans).insert(model.toCompanion());

      if (scheduledDates.isEmpty) return;

      final occurrences = scheduledDates.map((date) {
        return db.SavingOccurrencesCompanion.insert(
          id: const Uuid().v4(),
          planId: model.id,
          scheduledDate: _formatDate(date),
          plannedAmountMinor:
              plannedAmountsByDate[_formatDate(date)] ?? model.amountMinor,
          currencyCode: model.currencyCode,
        );
      }).toList();

      await database.batch((batch) {
        batch.insertAll(
          database.savingOccurrences,
          occurrences,
          mode: InsertMode.insertOrIgnore,
        );
      });
    });
  }

  // Add dates to an existing plan without duplicating its occurrences.
  Future<void> insertOccurrencesIfMissing(
    SavingPlanModel model,
    List<DateTime> scheduledDates,
    Map<String, int> plannedAmountsByDate,
  ) async {
    if (scheduledDates.isEmpty) return;

    final occurrences = scheduledDates.map((date) {
      return db.SavingOccurrencesCompanion.insert(
        id: const Uuid().v4(),
        planId: model.id,
        scheduledDate: _formatDate(date),
        plannedAmountMinor:
            plannedAmountsByDate[_formatDate(date)] ?? model.amountMinor,
        currencyCode: model.currencyCode,
      );
    }).toList();

    await database.batch((batch) {
      batch.insertAll(
        database.savingOccurrences,
        occurrences,
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  // Update a plan and reconcile only future occurrences without savings.
  Future<bool> updateWithOccurrences(
    SavingPlanModel model, {
    required String today,
    required List<DateTime> scheduledDates,
    required Map<String, int> plannedAmountsByDate,
    required bool insertMissing,
  }) async {
    return database.transaction(() async {
      final rowsAffected =
          await (database.update(database.savingPlans)
                ..where((table) => table.id.equals(model.id)))
              .write(model.toCompanion());

      if (rowsAffected == 0) return false;

      final occurrenceRows =
          database.select(database.savingOccurrences).join([
            leftOuterJoin(
              database.savings,
              database.savings.occurrenceId.equalsExp(
                database.savingOccurrences.id,
              ),
            ),
          ])..where(
            database.savingOccurrences.planId.equals(model.id) &
                database.savingOccurrences.scheduledDate.isBiggerOrEqualValue(
                  today,
                ),
          );
      final existingRows = await occurrenceRows.get();
      final datesToInsert = scheduledDates.map(_formatDate).toSet();

      for (final row in existingRows) {
        final occurrence = row.readTable(database.savingOccurrences);
        final saving = row.readTableOrNull(database.savings);

        if (saving != null) continue;

        if (datesToInsert.remove(occurrence.scheduledDate)) {
          await (database.update(
            database.savingOccurrences,
          )..where((table) => table.id.equals(occurrence.id))).write(
            db.SavingOccurrencesCompanion(
              plannedAmountMinor: Value(
                plannedAmountsByDate[occurrence.scheduledDate] ??
                    model.amountMinor,
              ),
              currencyCode: Value(model.currencyCode),
            ),
          );
        } else {
          await (database.delete(
            database.savingOccurrences,
          )..where((table) => table.id.equals(occurrence.id))).go();
        }
      }

      if (insertMissing && datesToInsert.isNotEmpty) {
        await insertOccurrencesIfMissing(
          model,
          datesToInsert.map(DateTime.parse).toList(),
          plannedAmountsByDate,
        );
      }

      return true;
    });
  }

  // Archive a plan without deleting its history.
  Future<bool> archive(String id, DateTime updatedAt) async {
    return database.transaction(() async {
      final plan = await (database.select(
        database.savingPlans,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (plan == null ||
          (plan.status != 'active' && plan.status != 'paused')) {
        return false;
      }

      final rowsAffected =
          await (database.update(database.savingPlans)..where(
                (table) =>
                    table.id.equals(id) & table.status.equals(plan.status),
              ))
              .write(
                db.SavingPlansCompanion(
                  status: const Value('archived'),
                  statusBeforeArchive: Value(plan.status),
                  updatedAt: Value(updatedAt),
                ),
              );
      return rowsAffected > 0;
    });
  }

  Future<bool> complete(String id, DateTime updatedAt) async {
    return database.transaction(() async {
      final rowsAffected =
          await (database.update(database.savingPlans)..where(
                (table) =>
                    table.id.equals(id) &
                    (table.status.equals('active') |
                        table.status.equals('paused')),
              ))
              .write(
                db.SavingPlansCompanion(
                  status: const Value('completed'),
                  updatedAt: Value(updatedAt),
                ),
              );
      if (rowsAffected == 0) return false;

      await (database.update(database.notifications)
            ..where((table) => table.planId.equals(id)))
          .write(const db.NotificationsCompanion(enabled: Value(false)));
      return true;
    });
  }

  // Keep the stored device timezone current for all non-archived plans.
  Future<void> updateDeviceTimezone(String timezoneId) async {
    await (database.update(database.savingPlans)
          ..where((table) => table.status.equals('archived').not()))
        .write(db.SavingPlansCompanion(timezoneId: Value(timezoneId)));
  }

  Future<bool> pause(String id, DateTime updatedAt) async {
    final rowsAffected =
        await (database.update(database.savingPlans)..where(
              (table) => table.id.equals(id) & table.status.equals('active'),
            ))
            .write(
              db.SavingPlansCompanion(
                status: const Value('paused'),
                updatedAt: Value(updatedAt),
              ),
            );
    return rowsAffected > 0;
  }

  Future<bool> resumeWithOccurrences(
    SavingPlanModel model,
    List<DateTime> scheduledDates,
    Map<String, int> plannedAmountsByDate,
  ) async {
    return database.transaction(() async {
      final rowsAffected =
          await (database.update(database.savingPlans)..where(
                (table) =>
                    table.id.equals(model.id) & table.status.equals('paused'),
              ))
              .write(
                db.SavingPlansCompanion(
                  status: const Value('active'),
                  timezoneId: Value(model.timezoneId),
                  updatedAt: Value(model.updatedAt),
                ),
              );
      if (rowsAffected == 0) return false;

      await insertOccurrencesIfMissing(
        model,
        scheduledDates,
        plannedAmountsByDate,
      );
      return true;
    });
  }

  /// Restores an Archived Plan and inserts eligible occurrences atomically.
  /// The caller chooses the persisted prior status, defaulting legacy rows to
  /// Paused. Existing dates remain protected by the unique constraint.
  Future<bool> restoreWithOccurrences(
    SavingPlanModel model,
    List<DateTime> scheduledDates,
    Map<String, int> plannedAmountsByDate,
  ) async {
    if (model.status != 'active' && model.status != 'paused') return false;

    return database.transaction(() async {
      final current = await (database.select(
        database.savingPlans,
      )..where((table) => table.id.equals(model.id))).getSingleOrNull();
      if (current == null || current.status != 'archived') return false;

      final storedStatus = current.statusBeforeArchive;
      final expectedStatus =
          storedStatus == 'active' || storedStatus == 'paused'
          ? storedStatus!
          : 'paused';
      if (model.status != expectedStatus) return false;

      final rowsAffected =
          await (database.update(database.savingPlans)..where(
                (table) =>
                    table.id.equals(model.id) & table.status.equals('archived'),
              ))
              .write(
                db.SavingPlansCompanion(
                  status: Value(expectedStatus),
                  statusBeforeArchive: const Value(null),
                  timezoneId: Value(model.timezoneId),
                  updatedAt: Value(model.updatedAt),
                ),
              );
      if (rowsAffected == 0) return false;

      if (expectedStatus == 'active') {
        await insertOccurrencesIfMissing(
          model,
          scheduledDates,
          plannedAmountsByDate,
        );
      }
      return true;
    });
  }

  // Retrieve all plans.
  Future<List<SavingPlanModel>> getAll({bool includeArchived = false}) async {
    final query = database.select(database.savingPlans)
      ..orderBy([(table) => OrderingTerm.desc(table.createdAt)]);

    if (!includeArchived) {
      query.where((table) => table.status.equals('archived').not());
    }

    final rows = await query.get();

    return rows.map(SavingPlanModel.fromData).toList();
  }

  // Retrieve a plan by ID.
  Future<SavingPlanModel?> getById(String id) async {
    final query = database.select(database.savingPlans)
      ..where((table) => table.id.equals(id));

    final row = await query.getSingleOrNull();

    if (row == null) {
      return null;
    }

    return SavingPlanModel.fromData(row);
  }

  Future<List<SavingPlanModel>> getCompleted() async {
    final rows =
        await (database.select(database.savingPlans)
              ..where((table) => table.status.equals('completed'))
              ..orderBy([(table) => OrderingTerm.desc(table.createdAt)]))
            .get();
    return rows.map(SavingPlanModel.fromData).toList();
  }
}
