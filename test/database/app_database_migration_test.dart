import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart' hide SavingPlan;

void main() {
  test(
    'schema v1 upgrades without losing plans or assigning prior status',
    () async {
      final executor = NativeDatabase.memory(
        setup: (database) {
          database.execute('''
          CREATE TABLE saving_plans (
            id TEXT NOT NULL PRIMARY KEY,
            name TEXT NOT NULL,
            frequency TEXT NOT NULL,
            amount_minor INTEGER NOT NULL,
            currency_code TEXT NOT NULL,
            start_date TEXT NOT NULL,
            end_date TEXT,
            schedule_config TEXT,
            timezone_id TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'active',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
          database.execute('''
          INSERT INTO saving_plans (
            id, name, frequency, amount_minor, currency_code, start_date,
            timezone_id, status, created_at, updated_at
          ) VALUES
            ('active-plan', 'Active plan', 'daily', 1000, 'LAK',
             '2026-11-01', 'Asia/Bangkok', 'active', 0, 0),
            ('legacy-archived', 'Legacy archived', 'weekly', 2500, 'THB',
             '2026-11-01', 'Asia/Bangkok', 'archived', 0, 0)
        ''');
          database.execute('PRAGMA user_version = 1');
        },
      );
      final database = AppDatabase.forTesting(executor);
      addTearDown(database.close);

      final plans = await database.select(database.savingPlans).get();
      expect(plans, hasLength(2));
      expect(
        plans.singleWhere((plan) => plan.id == 'active-plan').status,
        'active',
      );
      final legacy = plans.singleWhere((plan) => plan.id == 'legacy-archived');
      expect(legacy.status, 'archived');
      expect(legacy.statusBeforeArchive, isNull);
      expect(
        (await database.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        3,
      );
    },
  );
}
