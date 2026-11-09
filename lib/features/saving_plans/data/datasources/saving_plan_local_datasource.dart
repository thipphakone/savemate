import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart' as db;
import '../models/saving_plan_model.dart';

class SavingPlanLocalDataSource {
  final db.AppDatabase database;

  SavingPlanLocalDataSource(this.database);

  // Insert a new saving plan.
  Future<void> insert(SavingPlanModel model) async {
    await database.into(database.savingPlans).insert(model.toCompanion());
  }

  // Update an existing saving plan.
  Future<bool> update(SavingPlanModel model) async {
    final rowsAffected = await (database.update(
      database.savingPlans,
    )..where((table) => table.id.equals(model.id))).write(model.toCompanion());

    return rowsAffected > 0;
  }

  // Archive a plan without deleting its history.
  Future<bool> archive(String id, DateTime updatedAt) async {
    final rowsAffected =
        await (database.update(
          database.savingPlans,
        )..where((table) => table.id.equals(id))).write(
          db.SavingPlansCompanion(
            status: const Value('archived'),
            updatedAt: Value(updatedAt),
          ),
        );

    return rowsAffected > 0;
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
}
