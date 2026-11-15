import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/saving_plans.dart';
import 'tables/saving_occurrences.dart';
import 'tables/goals.dart';
import 'tables/savings.dart';
import 'tables/notifications.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [SavingPlans, Goals, SavingOccurrences, Savings, Notifications],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  // Current database schema version
  @override
  int get schemaVersion => 2;

  // Database migration configuration
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await migrator.createAll();
    },
    onUpgrade: (Migrator migrator, int from, int to) async {
      if (from < 2) {
        await migrator.addColumn(savingPlans, savingPlans.statusBeforeArchive);
      }
    },
    beforeOpen: (details) async {
      // Enable SQLite foreign key constraints
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // Open the local SQLite database
  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'savemate');
  }
}
