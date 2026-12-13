import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/platform/device_timezone_events.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../data/datasources/savings_local_data_source.dart';
import '../../data/repositories/saving_occurrence_repository_impl.dart';
import '../../data/repositories/saving_repository_impl.dart';
import '../../domain/entities/saving.dart';
import '../../domain/entities/saving_goal_option.dart';
import '../../domain/entities/saving_occurrence.dart';
import '../../domain/entities/recent_saving_activity.dart';
import '../../domain/entities/saving_plan_total.dart';
import '../../domain/repositories/saving_occurrence_repository.dart';
import '../../domain/repositories/saving_repository.dart';
import '../../domain/services/occurrence_status_calculator.dart';

final occurrenceStatusCalculatorProvider = Provider<OccurrenceStatusCalculator>(
  (ref) => const OccurrenceStatusCalculator(),
);

final savingsLocalDataSourceProvider = Provider<SavingsLocalDataSource>(
  (ref) => SavingsLocalDataSource(ref.watch(databaseProvider)),
);

final savingRepositoryProvider = Provider<SavingRepository>(
  (ref) => SavingRepositoryImpl(
    ref.watch(savingsLocalDataSourceProvider),
    notificationSynchronizer: ref.watch(
      notificationLifecycleSynchronizerProvider,
    ),
  ),
);

const recentSavingActivitiesLimit = 5;

final savingTotalsByCurrencyProvider = FutureProvider<Map<String, int>>((ref) {
  return ref.watch(savingRepositoryProvider).getTotalsByCurrency();
});

final savingTotalsByPlanProvider = FutureProvider<List<SavingPlanTotal>>((ref) {
  return ref.watch(savingRepositoryProvider).getTotalsByPlan();
});

final recentSavingActivitiesProvider =
    FutureProvider<List<RecentSavingActivity>>((ref) {
      return ref
          .watch(savingRepositoryProvider)
          .getRecentActivities(limit: recentSavingActivitiesLimit);
    });

final savingOccurrenceRepositoryProvider = Provider<SavingOccurrenceRepository>(
  (ref) => SavingOccurrenceRepositoryImpl(
    ref.watch(savingsLocalDataSourceProvider),
    statusCalculator: ref.watch(occurrenceStatusCalculatorProvider),
  ),
);

/// Emits the current device-local calendar date and again at each local midnight.
///
/// Rebuilding the timer after app resume handles timezone changes made while the
/// app was backgrounded. DateTime's local calendar constructor accounts for
/// the device timezone and DST; no IANA timezone conversion is done in Domain.
final localCalendarNowProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

typedef LocalCalendarTimerFactory = Timer Function(
  Duration duration,
  void Function() callback,
);

final localCalendarTimerFactoryProvider = Provider<LocalCalendarTimerFactory>(
  (ref) => Timer.new,
);

final localCalendarDateProvider = StreamProvider.autoDispose<String>((ref) {
  final nowProvider = ref.watch(localCalendarNowProvider);
  final createTimer = ref.watch(localCalendarTimerFactoryProvider);
  final controller = StreamController<String>();
  Timer? midnightTimer;

  String formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  late void Function() scheduleNextMidnight;
  scheduleNextMidnight = () {
    midnightTimer?.cancel();
    final now = nowProvider();
    controller.add(formatDate(now));
    final nextLocalMidnight = DateTime(now.year, now.month, now.day + 1);
    midnightTimer = createTimer(
      nextLocalMidnight.difference(now),
      scheduleNextMidnight,
    );
  };

  ref.listen(deviceTimezoneChangeEventsProvider, (previous, next) {
    if (next.hasValue && previous?.value != next.value) {
      scheduleNextMidnight();
    }
  });

  scheduleNextMidnight();
  ref.onDispose(() {
    midnightTimer?.cancel();
    controller.close();
  });
  return controller.stream;
});

final savingGoalsByCurrencyProvider =
    FutureProvider.family<List<SavingGoalOption>, String>((ref, currencyCode) {
      return ref
          .watch(savingRepositoryProvider)
          .getGoalsByCurrency(currencyCode);
    });

final savingOccurrencesByPlanProvider =
    FutureProvider.family<List<SavingOccurrence>, String>((ref, planId) {
      ref.watch(localCalendarDateProvider);
      return ref.watch(savingOccurrenceRepositoryProvider).getByPlanId(planId);
    });
final savingOccurrencesProvider = FutureProvider<List<SavingOccurrence>>((ref) {
  ref.watch(localCalendarDateProvider);
  return ref.watch(savingOccurrenceRepositoryProvider).getAll();
});

final savingOccurrencesByStatusProvider =
    FutureProvider.family<List<SavingOccurrence>, OccurrenceStatus>((
      ref,
      status,
    ) {
      ref.watch(localCalendarDateProvider);
      return ref.watch(savingOccurrenceRepositoryProvider).getByStatus(status);
    });

final savingsProvider = FutureProvider<List<Saving>>((ref) async {
  ref.watch(localCalendarDateProvider);
  final repository = ref.watch(savingRepositoryProvider);
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day);
  final end = DateTime(now.year, now.month, now.day + 1);
  return repository.getByDateRange(start: start, endExclusive: end);
});
