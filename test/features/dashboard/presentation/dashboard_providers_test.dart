import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_provider.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';
import 'package:savemate/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/savings/domain/services/occurrence_status_calculator.dart';

void main() {
  late AppDatabase database;
  late ProviderContainer container;

  String date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) => database),
        deviceTimezoneChangeEventsProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
      ],
    );

    for (final (id, status) in [
      ('active', 'active'),
      ('active-zero', 'active'),
      ('paused', 'paused'),
      ('archived', 'archived'),
      ('completed', 'completed'),
    ]) {
      await database
          .into(database.savingPlans)
          .insert(
            SavingPlansCompanion.insert(
              id: id,
              name: '$status plan',
              frequency: 'daily',
              amountMinor: 1000,
              currencyCode: 'LAK',
              startDate: date(DateTime.now()),
              timezoneId: 'Asia/Bangkok',
              status: Value(status),
            ),
          );
    }

    final now = DateTime.now();
    final today = date(now);
    final yesterday = date(DateTime(now.year, now.month, now.day - 1));
    final twoDaysAgo = date(DateTime(now.year, now.month, now.day - 2));
    final tomorrow = date(DateTime(now.year, now.month, now.day + 1));
    final rows = [
      ('today-saved', 'active', today),
      ('today-pending', 'paused', today),
      ('today-archived', 'archived', today),
      ('today-completed', 'completed', today),
      ('missed-active', 'active', yesterday),
      ('missed-paused', 'paused', yesterday),
      ('missed-archived', 'archived', yesterday),
      ('missed-completed', 'completed', yesterday),
      ('missed-but-saved', 'active', twoDaysAgo),
      ('future', 'active', tomorrow),
    ];
    for (final (id, planId, scheduledDate) in rows) {
      await database
          .into(database.savingOccurrences)
          .insert(
            SavingOccurrencesCompanion.insert(
              id: id,
              planId: planId,
              scheduledDate: scheduledDate,
              plannedAmountMinor: 1000,
              currencyCode: 'LAK',
            ),
          );
    }
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-today',
            occurrenceId: 'today-saved',
            amountMinor: 250,
            currencyCode: 'LAK',
            savedAt: Value(now),
          ),
        );
    await database
        .into(database.savings)
        .insert(
          SavingsCompanion.insert(
            id: 'saving-yesterday',
            occurrenceId: 'missed-but-saved',
            amountMinor: 500,
            currencyCode: 'LAK',
            savedAt: Value(now),
          ),
        );
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  test(
    'counts only active plans and derives today Saved and Pending',
    () async {
      expect(await container.read(dashboardActivePlanCountProvider.future), 2);

      final items = await container.read(
        dashboardTodayOccurrencesProvider.future,
      );
      expect(items, hasLength(2));
      expect(items.map((item) => item.status).toSet(), {
        OccurrenceStatus.saved,
        OccurrenceStatus.pending,
      });
      expect(
        items.every(
          (item) => item.occurrence.scheduledDate == date(DateTime.now()),
        ),
        isTrue,
      );
    },
  );

  test(
    'My Plans shows actual grouped totals, count, and zero totals',
    () async {
      final plans = await container.read(dashboardMyPlansProvider.future);
      expect(plans, hasLength(2));

      final activePlan = plans.singleWhere(
        (summary) => summary.plan.id == 'active',
      );
      expect(activePlan.totalsByCurrency, {'LAK': 750});
      expect(activePlan.savingCount, 2);

      final zeroPlan = plans.singleWhere(
        (summary) => summary.plan.id == 'active-zero',
      );
      expect(zeroPlan.totalsByCurrency, {'LAK': 0});
      expect(zeroPlan.savingCount, 0);
    },
  );

  test('excludes archived and completed plans from Today and Missed while keeping paused plans', () async {
    final items = await container.read(
      dashboardMissedOccurrencesProvider.future,
    );

    expect(items.map((item) => item.occurrence.id).toSet(), {
      'missed-active',
      'missed-paused',
    });
    expect(
      items.every((item) => item.status == OccurrenceStatus.missed),
      isTrue,
    );
    expect(items.map((item) => item.planName).toSet(), {
      'active plan',
      'paused plan',
    });
    final today = await container.read(
      dashboardTodayOccurrencesProvider.future,
    );
    expect(today.map((item) => item.occurrence.id).toSet(), {
      'today-saved',
      'today-pending',
    });
  });

  test(
    'refreshes the active count when saving plans are invalidated',
    () async {
      expect(await container.read(dashboardActivePlanCountProvider.future), 2);

      await (database.update(database.savingPlans)
            ..where((row) => row.id.equals('active')))
          .write(const SavingPlansCompanion(status: Value('paused')));
      container.invalidate(savingPlansProvider);
      expect(await container.read(dashboardActivePlanCountProvider.future), 1);

      await database
          .into(database.savingPlans)
          .insert(
            SavingPlansCompanion.insert(
              id: 'new-active',
              name: 'New plan',
              frequency: 'daily',
              amountMinor: 2000,
              currencyCode: 'LAK',
              startDate: date(DateTime.now()),
              timezoneId: 'Asia/Bangkok',
            ),
          );
      container.invalidate(savingPlansProvider);
      expect(await container.read(dashboardActivePlanCountProvider.future), 2);
    },
  );
}
