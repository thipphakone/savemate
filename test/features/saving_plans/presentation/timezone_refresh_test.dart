import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/app.dart';
import 'package:savemate/core/platform/device_timezone_events.dart';
import 'package:savemate/features/saving_plans/domain/entities/saving_plan.dart';
import 'package:savemate/features/saving_plans/domain/repositories/saving_plan_repository.dart';
import 'package:savemate/features/saving_plans/presentation/providers/saving_plan_providers.dart';
import 'package:savemate/features/notifications/domain/services/notification_lifecycle_synchronizer.dart';
import 'package:savemate/features/notifications/domain/services/pending_notification_manager.dart';
import 'package:savemate/features/notifications/presentation/providers/notification_providers.dart';
import 'package:savemate/features/savings/domain/entities/saving_occurrence.dart';
import 'package:savemate/features/savings/domain/repositories/saving_occurrence_repository.dart';
import 'package:savemate/features/savings/presentation/providers/savings_providers.dart';
import 'package:savemate/features/savings/domain/services/occurrence_status_calculator.dart';

void main() {
  test('timezone event reloads timezone and refreshes plan queries', () async {
    final events = StreamController<int>();
    var timezoneReads = 0;
    var planLoads = 0;
    var currentTimezone = 'Asia/Bangkok';
    final notificationSync = _CountingNotificationSynchronizer();
    final repository = _CountingPlanRepository(() => planLoads++);
    final container = ProviderContainer(
      overrides: [
        deviceTimezoneChangeEventsProvider.overrideWith((ref) => events.stream),
        deviceTimezoneIdProvider.overrideWith((ref) async {
          timezoneReads++;
          return currentTimezone;
        }),
        savingPlanRepositoryProvider.overrideWith((ref) => repository),
        notificationLifecycleSynchronizerProvider.overrideWith(
          (ref) => notificationSync,
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await events.close();
    });

    final refreshSubscription = container.listen(
      timezoneChangeRefreshProvider,
      (_, _) {},
      fireImmediately: true,
    );
    final plansSubscription = container.listen(savingPlansProvider, (_, _) {});
    addTearDown(refreshSubscription.close);
    addTearDown(plansSubscription.close);
    await container.read(savingPlansProvider.future);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    currentTimezone = 'America/New_York';
    events.add(1);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(timezoneReads, 2);
    expect(repository.refreshCalls, 2);
    expect(repository.lastTimezoneId, 'America/New_York');
    expect(planLoads, 2);
    expect(notificationSync.calls, 1);
  });

  test(
    'timezone event recreates local midnight timer and refreshes date',
    () async {
      final events = StreamController<int>();
      final scheduledTimers = <_FakeTimer>[];
      var now = DateTime(2026, 11, 15, 23, 30);
      final container = ProviderContainer(
        overrides: [
          deviceTimezoneChangeEventsProvider.overrideWith(
            (ref) => events.stream,
          ),
          deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
          savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
          notificationLifecycleSynchronizerProvider.overrideWith(
            (ref) => _CountingNotificationSynchronizer(),
          ),
          localCalendarNowProvider.overrideWith(
            (ref) =>
                () => now,
          ),
          localCalendarTimerFactoryProvider.overrideWith((ref) {
            return (duration, callback) {
              final timer = _FakeTimer(duration);
              scheduledTimers.add(timer);
              return timer;
            };
          }),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await events.close();
      });

      final dateSubscription = container.listen(
        localCalendarDateProvider,
        (_, _) {},
      );
      final refreshSubscription = container.listen(
        timezoneChangeRefreshProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(refreshSubscription.close);
      addTearDown(dateSubscription.close);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(container.read(localCalendarDateProvider).value, '2026-11-15');
      expect(scheduledTimers, hasLength(1));
      expect(
        scheduledTimers.single.scheduledDuration,
        const Duration(minutes: 30),
      );

      now = DateTime(2026, 11, 16, 1);
      events.add(2);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(scheduledTimers.first.isActive, isFalse);
      expect(scheduledTimers, hasLength(2));
      expect(scheduledTimers.last.scheduledDuration, const Duration(hours: 23));
      expect(container.read(localCalendarDateProvider).value, '2026-11-16');
    },
  );

  test('timezone event refreshes active occurrence queries', () async {
    final events = StreamController<int>();
    final repository = _CountingOccurrenceRepository();
    final notificationSync = _CountingNotificationSynchronizer();
    var now = DateTime(2026, 11, 15, 12);
    final container = ProviderContainer(
      overrides: [
        deviceTimezoneChangeEventsProvider.overrideWith((ref) => events.stream),
        deviceTimezoneIdProvider.overrideWith((ref) async => 'Asia/Bangkok'),
        savingPlanTimezoneRefreshProvider.overrideWith((ref) async {}),
        notificationLifecycleSynchronizerProvider.overrideWith(
          (ref) => notificationSync,
        ),
        savingOccurrenceRepositoryProvider.overrideWith((ref) => repository),
        localCalendarNowProvider.overrideWith(
          (ref) =>
              () => now,
        ),
        localCalendarTimerFactoryProvider.overrideWith(
          (ref) =>
              (_, _) => _FakeTimer(Duration.zero),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await events.close();
    });

    final refreshSubscription = container.listen(
      timezoneChangeRefreshProvider,
      (_, _) {},
      fireImmediately: true,
    );
    final occurrenceSubscription = container.listen(
      savingOccurrencesByPlanProvider('plan-1'),
      (_, _) {},
    );
    addTearDown(refreshSubscription.close);
    addTearDown(occurrenceSubscription.close);
    await container.read(savingOccurrencesByPlanProvider('plan-1').future);
    final initialQueryCount = repository.planQueries;

    now = DateTime(2026, 11, 16, 1);
    events.add(1);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(repository.planQueries, initialQueryCount + 1);
    expect(notificationSync.calls, 1);
  });
}

class _FakeTimer implements Timer {
  _FakeTimer(this.scheduledDuration);

  final Duration scheduledDuration;
  bool _isActive = true;

  @override
  bool get isActive => _isActive;

  @override
  int get tick => 0;

  @override
  void cancel() => _isActive = false;
}

class _CountingNotificationSynchronizer
    implements NotificationLifecycleSynchronizer {
  int calls = 0;

  @override
  Future<NotificationLifecycleSyncResult> reconcileAll() async {
    calls++;
    return const NotificationLifecycleSyncResult(
      reconciliation: NotificationReconciliationResult(
        candidates: [],
        cancellationErrors: {},
      ),
    );
  }

  @override
  Future<NotificationLifecycleSyncResult> reconcileOccurrence(
    String occurrenceId,
  ) => reconcileAll();

  @override
  Future<NotificationLifecycleSyncResult> reconcilePlan(String planId) =>
      reconcileAll();
}

class _CountingOccurrenceRepository implements SavingOccurrenceRepository {
  int planQueries = 0;

  @override
  Future<List<SavingOccurrence>> getAll() async => [];

  @override
  Future<List<SavingOccurrence>> getByDate(String date) async => [];

  @override
  Future<List<SavingOccurrence>> getByDateRange({
    required String startDate,
    required String endDateInclusive,
  }) async => [];

  @override
  Future<List<SavingOccurrence>> getByPlanId(String planId) async {
    planQueries++;
    return [];
  }

  @override
  Future<List<SavingOccurrence>> getByStatus(OccurrenceStatus status) async =>
      [];
}

class _CountingPlanRepository implements SavingPlanRepository {
  _CountingPlanRepository(this.onLoad);

  final void Function() onLoad;
  int refreshCalls = 0;
  String? lastTimezoneId;

  @override
  Future<void> create(
    SavingPlan plan, {
    bool synchronizeNotifications = true,
  }) async {}

  @override
  Future<void> refreshUpcomingOccurrences({required String timezoneId}) async {
    refreshCalls++;
    lastTimezoneId = timezoneId;
  }

  @override
  Future<void> update(
    SavingPlan plan, {
    bool synchronizeNotifications = true,
  }) async {}

  @override
  Future<void> archive(String id) async {}

  @override
  Future<void> complete(String id) async {}

  @override
  Future<void> restore(String id, {required String timezoneId}) async {}

  @override
  Future<void> pause(String id) async {}

  @override
  Future<void> resume(String id, {required String timezoneId}) async {}

  @override
  Future<List<SavingPlan>> getAll({bool includeArchived = false}) async {
    onLoad();
    return [];
  }

  @override
  Future<SavingPlan?> getById(String id) async => null;

  @override
  Future<List<SavingPlan>> getCompleted() async => [];
}
