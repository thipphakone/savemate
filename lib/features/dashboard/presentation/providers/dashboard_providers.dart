import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../saving_plans/domain/entities/saving_plan.dart';
import '../../../saving_plans/presentation/providers/saving_plan_providers.dart';
import '../../../savings/domain/entities/saving_occurrence.dart';
import '../../../savings/domain/services/occurrence_status_calculator.dart';
import '../../../savings/presentation/providers/savings_providers.dart';

class DashboardOccurrence {
  const DashboardOccurrence({
    required this.occurrence,
    required this.status,
    required this.planName,
  });

  final SavingOccurrence occurrence;
  final OccurrenceStatus status;
  final String planName;
}

class DashboardPlanSummary {
  const DashboardPlanSummary({
    required this.plan,
    required this.totalsByCurrency,
    required this.savingCount,
  });

  final SavingPlan plan;
  final Map<String, int> totalsByCurrency;
  final int savingCount;
}

final dashboardActivePlanCountProvider = FutureProvider<int>((ref) async {
  final plans = await ref.watch(savingPlansProvider.future);
  return plans.where((plan) => plan.status == SavingPlanStatus.active).length;
});

final dashboardMyPlansProvider = FutureProvider<List<DashboardPlanSummary>>((
  ref,
) async {
  final plans = await ref.watch(savingPlansProvider.future);
  final planTotals = await ref.watch(savingTotalsByPlanProvider.future);
  final totalsByPlan = <String, Map<String, int>>{};
  final countsByPlan = <String, int>{};
  for (final total in planTotals) {
    totalsByPlan.putIfAbsent(total.planId, () => {})[total.currencyCode] =
        total.amountMinor;
    countsByPlan.update(
      total.planId,
      (count) => count + total.savingCount,
      ifAbsent: () => total.savingCount,
    );
  }

  return plans
      .where((plan) => plan.status == SavingPlanStatus.active)
      .map(
        (plan) => DashboardPlanSummary(
          plan: plan,
          totalsByCurrency: totalsByPlan[plan.id] ?? {plan.currencyCode: 0},
          savingCount: countsByPlan[plan.id] ?? 0,
        ),
      )
      .toList();
});

final dashboardTodayOccurrencesProvider =
    FutureProvider<List<DashboardOccurrence>>((ref) async {
      final plans = await ref.watch(savingPlansProvider.future);
      ref.listen(localCalendarDateProvider, (previous, next) {
        if (previous?.value != null && previous?.value != next.value) {
          ref.invalidateSelf();
        }
      });
      final today = await ref.read(localCalendarDateProvider.future);
      final occurrences = await ref
          .watch(savingOccurrenceRepositoryProvider)
          .getByDate(today);
      return _enrichOccurrences(ref, occurrences, plans);
    });

final dashboardMissedOccurrencesProvider =
    FutureProvider<List<DashboardOccurrence>>((ref) async {
      final plans = await ref.watch(savingPlansProvider.future);
      ref.listen(localCalendarDateProvider, (previous, next) {
        if (previous?.value != null && previous?.value != next.value) {
          ref.invalidateSelf();
        }
      });
      final today = await ref.read(localCalendarDateProvider.future);
      final occurrences = await ref
          .watch(savingOccurrenceRepositoryProvider)
          .getByStatus(OccurrenceStatus.missed);
      return _enrichOccurrences(
        ref,
        occurrences
            .where((item) => item.scheduledDate.compareTo(today) < 0)
            .toList(),
        plans,
      );
    });

List<DashboardOccurrence> _enrichOccurrences(
  Ref ref,
  List<SavingOccurrence> occurrences,
  List<SavingPlan> plans,
) {
  final calculator = ref.read(occurrenceStatusCalculatorProvider);
  final now = DateTime.now();
  final plansById = {for (final plan in plans) plan.id: plan};
  return occurrences
      .where((occurrence) => plansById.containsKey(occurrence.planId))
      .map((occurrence) {
        final plan = plansById[occurrence.planId];
        return DashboardOccurrence(
          occurrence: occurrence,
          status: calculator.calculate(occurrence: occurrence, now: now),
          planName: plan?.name ?? 'Saving plan',
        );
      })
      .toList();
}
