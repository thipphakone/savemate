import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart' as db;
import '../../domain/entities/saving_goal_option.dart';
import '../../domain/entities/saving_plan_total.dart';
import '../../domain/errors/saving_errors.dart';
import '../models/saving_model.dart';
import '../models/saving_occurrence_model.dart';
import '../models/recent_saving_activity_model.dart';

/// Local persistence queries and transactional Saving writes.
class SavingsLocalDataSource {
  final db.AppDatabase database;

  SavingsLocalDataSource(this.database);

  /// Creates a Saving using its occurrence's currency snapshot.
  ///
  /// Eligibility is based on an existing occurrence. Plan status is deliberately
  /// not restricted: existing occurrences remain recordable while paused or
  /// archived plans are not given new occurrences by this operation.
  Future<SavingModel> createSaving({
    required String id,
    required String occurrenceId,
    required int amountMinor,
    required DateTime savedAt,
    required DateTime createdAt,
    required DateTime updatedAt,
    String? goalId,
    String? note,
  }) async {
    if (amountMinor <= 0) {
      throw InvalidSavingAmountException(amountMinor);
    }

    return database.transaction(() async {
      final occurrence = await (database.select(
        database.savingOccurrences,
      )..where((table) => table.id.equals(occurrenceId))).getSingleOrNull();
      if (occurrence == null) {
        throw SavingOccurrenceNotFoundException(occurrenceId);
      }
      final plan =
          await (database.select(database.savingPlans)
                ..where((table) => table.id.equals(occurrence.planId)))
              .getSingleOrNull();
      if (plan?.status == 'completed') {
        throw SavingPlanCompletedException(occurrence.planId);
      }

      final existingSaving =
          await (database.select(database.savings)
                ..where((table) => table.occurrenceId.equals(occurrenceId)))
              .getSingleOrNull();
      if (existingSaving != null) {
        throw SavingAlreadyExistsException(occurrenceId);
      }

      if (goalId != null) {
        final goal = await (database.select(
          database.goals,
        )..where((table) => table.id.equals(goalId))).getSingleOrNull();
        if (goal == null) throw SavingGoalNotFoundException(goalId);
        if (goal.currencyCode != occurrence.currencyCode) {
          throw SavingGoalCurrencyMismatchException(
            savingCurrency: occurrence.currencyCode,
            goalCurrency: goal.currencyCode,
          );
        }
      }

      final model = SavingModel(
        id: id,
        occurrenceId: occurrenceId,
        goalId: goalId,
        amountMinor: amountMinor,
        currencyCode: occurrence.currencyCode,
        savedAt: savedAt,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
      await database.into(database.savings).insert(model.toCompanion());
      return model;
    });
  }

  /// Updates editable fields while keeping occurrence, currency, and savedAt fixed.
  Future<SavingModel> updateSaving({
    required String id,
    required int amountMinor,
    required String? note,
    required String? goalId,
    required DateTime updatedAt,
  }) async {
    if (amountMinor <= 0) {
      throw InvalidSavingAmountException(amountMinor);
    }

    return database.transaction(() async {
      final existing = await (database.select(
        database.savings,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (existing == null) throw SavingNotFoundException(id);

      final occurrence =
          await (database.select(database.savingOccurrences)
                ..where((table) => table.id.equals(existing.occurrenceId)))
              .getSingleOrNull();
      if (occurrence == null) {
        throw SavingOccurrenceNotFoundException(existing.occurrenceId);
      }
      if (existing.currencyCode != occurrence.currencyCode) {
        throw SavingCurrencyMismatchException(
          savingCurrency: existing.currencyCode,
          occurrenceCurrency: occurrence.currencyCode,
        );
      }

      if (goalId != null) {
        final goal = await (database.select(
          database.goals,
        )..where((table) => table.id.equals(goalId))).getSingleOrNull();
        if (goal == null) throw SavingGoalNotFoundException(goalId);
        if (goal.currencyCode != occurrence.currencyCode) {
          throw SavingGoalCurrencyMismatchException(
            savingCurrency: occurrence.currencyCode,
            goalCurrency: goal.currencyCode,
          );
        }
      }

      final updated = existing.copyWith(
        amountMinor: amountMinor,
        goalId: Value(goalId),
        note: Value(note),
        updatedAt: updatedAt,
      );
      await (database.update(
        database.savings,
      )..where((table) => table.id.equals(id))).write(
        db.SavingsCompanion(
          amountMinor: Value(amountMinor),
          goalId: Value(goalId),
          note: Value(note),
          updatedAt: Value(updatedAt),
        ),
      );
      return SavingModel.fromData(updated);
    });
  }

  /// Hard-deletes the Saving record and leaves its occurrence untouched.
  Future<bool> deleteSaving(String id) async {
    return await deleteSavingAndGetOccurrenceId(id) != null;
  }

  /// Deletes a Saving transactionally and returns its preserved occurrence ID.
  Future<String?> deleteSavingAndGetOccurrenceId(String id) async {
    return database.transaction(() async {
      final existing = await (database.select(
        database.savings,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (existing == null) return null;
      final rowsDeleted = await (database.delete(
        database.savings,
      )..where((table) => table.id.equals(id))).go();
      return rowsDeleted == 0 ? null : existing.occurrenceId;
    });
  }

  Future<SavingModel?> getSavingById(String id) async {
    final row = await (database.select(
      database.savings,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    return row == null ? null : SavingModel.fromData(row);
  }

  Future<SavingModel?> getSavingByOccurrenceId(String occurrenceId) async {
    final row =
        await (database.select(database.savings)
              ..where((table) => table.occurrenceId.equals(occurrenceId)))
            .getSingleOrNull();
    return row == null ? null : SavingModel.fromData(row);
  }

  /// Returns savings whose [savedAt] is in `[start, endExclusive)`.
  Future<List<SavingModel>> getSavingsByDateRange({
    required DateTime start,
    required DateTime endExclusive,
  }) async {
    if (!start.isBefore(endExclusive)) {
      throw ArgumentError('start must be before endExclusive.');
    }
    final rows =
        await (database.select(database.savings)
              ..where(
                (table) =>
                    table.savedAt.isBiggerOrEqualValue(start) &
                    table.savedAt.isSmallerThanValue(endExclusive),
              )
              ..orderBy([(table) => OrderingTerm.asc(table.savedAt)]))
            .get();
    return rows.map(SavingModel.fromData).toList();
  }

  Future<Map<String, int>> getSavingTotalsByCurrency() async {
    final savings = database.savings;
    final occurrences = database.savingOccurrences;
    final plans = database.savingPlans;
    final currencyCode = savings.currencyCode;
    final totalAmount = savings.amountMinor.sum();
    final rows =
        await (database.selectOnly(savings).join([
                innerJoin(
                  occurrences,
                  occurrences.id.equalsExp(savings.occurrenceId),
                ),
                innerJoin(plans, plans.id.equalsExp(occurrences.planId)),
              ])
              ..addColumns([currencyCode, totalAmount])
              ..where(plans.status.isNotValue('completed'))
              ..groupBy([currencyCode]))
            .get();

    return {
      for (final row in rows)
        row.read(currencyCode)!: row.read(totalAmount) ?? 0,
    };
  }

  /// Aggregates actual Savings in one joined SQL query, grouped by plan and
  /// currency so historical currency snapshots are never combined.
  Future<List<SavingPlanTotal>> getSavingTotalsByPlan() async {
    final savings = database.savings;
    final occurrences = database.savingOccurrences;
    final plans = database.savingPlans;
    final planId = plans.id;
    final currencyCode = savings.currencyCode;
    final amountTotal = savings.amountMinor.sum();
    final savingCount = savings.id.count();
    final rows =
        await (database.selectOnly(savings).join([
                innerJoin(
                  occurrences,
                  occurrences.id.equalsExp(savings.occurrenceId),
                ),
                innerJoin(plans, plans.id.equalsExp(occurrences.planId)),
              ])
              ..addColumns([planId, currencyCode, amountTotal, savingCount])
              ..groupBy([planId, currencyCode])
              ..orderBy([
                OrderingTerm.asc(planId),
                OrderingTerm.asc(currencyCode),
              ]))
            .get();

    return rows
        .map(
          (row) => SavingPlanTotal(
            planId: row.read(planId)!,
            currencyCode: row.read(currencyCode)!,
            amountMinor: row.read(amountTotal) ?? 0,
            savingCount: row.read(savingCount) ?? 0,
          ),
        )
        .toList();
  }

  Future<List<RecentSavingActivityModel>> getRecentSavingActivities({
    required int limit,
  }) async {
    if (limit < 0) throw ArgumentError.value(limit, 'limit');
    if (limit == 0) return [];

    final savingTable = database.savings;
    final occurrenceTable = database.savingOccurrences;
    final planTable = database.savingPlans;
    final rows =
        await (database.select(savingTable).join([
                innerJoin(
                  occurrenceTable,
                  occurrenceTable.id.equalsExp(savingTable.occurrenceId),
                ),
                innerJoin(
                  planTable,
                  planTable.id.equalsExp(occurrenceTable.planId),
                ),
              ])
              ..orderBy([
                OrderingTerm.desc(savingTable.savedAt),
                OrderingTerm.desc(savingTable.id),
              ])
              ..limit(limit))
            .get();

    return rows
        .map(
          (row) => RecentSavingActivityModel.fromJoinedData(
            row.readTable(savingTable),
            row.readTable(occurrenceTable),
            row.readTable(planTable),
          ),
        )
        .toList();
  }

  Future<List<SavingGoalOption>> getGoalsByCurrency(String currencyCode) async {
    final rows =
        await (database.select(database.goals)
              ..where((table) => table.currencyCode.equals(currencyCode))
              ..orderBy([(table) => OrderingTerm.asc(table.name)]))
            .get();
    return rows
        .map(
          (goal) => SavingGoalOption(
            id: goal.id,
            name: goal.name,
            currencyCode: goal.currencyCode,
          ),
        )
        .toList();
  }

  Future<List<SavingOccurrenceModel>> getAllOccurrences() => _getOccurrences();

  Future<List<SavingOccurrenceModel>> getOccurrencesByDate(String date) =>
      _getOccurrences(
        predicate: (occurrence) => occurrence.scheduledDate.equals(date),
      );

  Future<List<SavingOccurrenceModel>> getOccurrencesByDateRange({
    required String startDate,
    required String endDateInclusive,
  }) {
    if (startDate.compareTo(endDateInclusive) > 0) {
      throw ArgumentError('startDate must not be after endDateInclusive.');
    }
    return _getOccurrences(
      predicate: (occurrence) =>
          occurrence.scheduledDate.isBiggerOrEqualValue(startDate) &
          occurrence.scheduledDate.isSmallerOrEqualValue(endDateInclusive),
    );
  }

  Future<List<SavingOccurrenceModel>> getOccurrencesByPlanId(String planId) =>
      _getOccurrences(
        predicate: (occurrence) => occurrence.planId.equals(planId),
      );

  Future<List<SavingOccurrenceModel>> _getOccurrences({
    Expression<bool> Function(db.$SavingOccurrencesTable occurrence)? predicate,
  }) async {
    final occurrenceTable = database.savingOccurrences;
    final savingTable = database.savings;
    final query = database.select(occurrenceTable).join([
      leftOuterJoin(
        savingTable,
        savingTable.occurrenceId.equalsExp(occurrenceTable.id),
      ),
    ]);
    final filter = predicate?.call(occurrenceTable);
    if (filter != null) query.where(filter);

    final rows =
        await (query..orderBy([
              OrderingTerm.asc(occurrenceTable.scheduledDate),
              OrderingTerm.asc(occurrenceTable.id),
            ]))
            .get();
    return rows
        .map(
          (row) => SavingOccurrenceModel.fromJoinedData(
            row.readTable(occurrenceTable),
            row.readTableOrNull(savingTable),
          ),
        )
        .toList();
  }
}
