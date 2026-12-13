import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'database_file_migration.dart';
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
  int get schemaVersion => 3;

  // Database migration configuration
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await migrator.createAll();
      await _createReminderPlanUniqueIndex();
    },
    onUpgrade: (Migrator migrator, int from, int to) async {
      if (from < 2) {
        await migrator.addColumn(savingPlans, savingPlans.statusBeforeArchive);
      }
      if (from < 3) {
        final notificationTable = await customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'notifications'",
        ).get();
        if (notificationTable.isNotEmpty) {
          final duplicates = await customSelect(
            'SELECT plan_id FROM notifications GROUP BY plan_id HAVING COUNT(*) > 1',
          ).get();
          if (duplicates.isNotEmpty) {
            final planIds = duplicates.map(
              (row) => row.read<String>('plan_id'),
            );
            throw StateError(
              'Cannot enforce one reminder per Plan; duplicate configurations exist for: ${planIds.join(', ')}. Existing records were preserved.',
            );
          }
          await _createReminderPlanUniqueIndex();
        }
      }
    },
    beforeOpen: (details) async {
      // Enable SQLite foreign key constraints
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _createReminderPlanUniqueIndex() => customStatement(
    'CREATE UNIQUE INDEX IF NOT EXISTS notifications_plan_id_unique ON notifications (plan_id)',
  );

  // Open the local SQLite database
  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'savemate',
      native: DriftNativeOptions(
        databaseDirectory: () async {
          final documentsDirectory = await getApplicationDocumentsDirectory();
          if (!Platform.isIOS) return documentsDirectory;

          final applicationSupportDirectory =
              await getApplicationSupportDirectory();
          final databaseDirectory = Directory(
            '${applicationSupportDirectory.path}${Platform.pathSeparator}SaveMate',
          );
          await migrateLegacyDatabaseFiles(
            legacyDirectory: documentsDirectory,
            destinationDirectory: databaseDirectory,
            databaseName: 'savemate.sqlite',
          );
          return databaseDirectory;
        },
      ),
    );
  }
}
