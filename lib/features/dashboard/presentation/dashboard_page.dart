import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/currency_amount.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_badge.dart';
import '../../savings/domain/entities/recent_saving_activity.dart';
import '../../savings/domain/services/occurrence_status_calculator.dart';
import '../../savings/presentation/providers/savings_providers.dart';
import '../../saving_plans/presentation/plan_schedule_label.dart';
import 'providers/dashboard_providers.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totals = ref.watch(savingTotalsByCurrencyProvider);
    final activePlans = ref.watch(dashboardActivePlanCountProvider);
    final myPlans = ref.watch(dashboardMyPlansProvider);
    final today = ref.watch(dashboardTodayOccurrencesProvider);
    final missed = ref.watch(dashboardMissedOccurrencesProvider);
    final recent = ref.watch(recentSavingActivitiesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('SaveMate'),
        actions: [
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: () => _refresh(ref),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _refresh(ref);
          await Future.wait([
            ref.read(savingTotalsByCurrencyProvider.future),
            ref.read(dashboardActivePlanCountProvider.future),
            ref.read(dashboardMyPlansProvider.future),
            ref.read(dashboardTodayOccurrencesProvider.future),
            ref.read(dashboardMissedOccurrencesProvider.future),
            ref.read(recentSavingActivitiesProvider.future),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Text(
              'Your savings at a glance',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            _DashboardSection(
              title: 'Total savings',
              icon: Icons.account_balance_wallet_outlined,
              child: totals.when(
                loading: _loading,
                error: (error, _) => _error(
                  () => ref.invalidate(savingTotalsByCurrencyProvider),
                ),
                data: (values) => values.isEmpty
                    ? const EmptyState(
                        compact: true,
                        icon: Icons.savings_outlined,
                        title: 'No savings yet',
                        message: 'Record a saving to see totals by currency.',
                      )
                    : Column(
                        children: values.entries
                            .map(
                              (entry) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.savings_outlined),
                                title: Text(entry.key),
                                trailing: Text(
                                  '${formatMinorUnits(entry.value, entry.key)} ${entry.key}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                            )
                            .toList(),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            _DashboardSection(
              title: 'Active plans',
              icon: Icons.flag_outlined,
              action: TextButton(
                onPressed: () => context.push('/plans'),
                child: const Text('Plans'),
              ),
              child: activePlans.when(
                loading: _loading,
                error: (error, _) => _error(
                  () => ref.invalidate(dashboardActivePlanCountProvider),
                ),
                data: (count) => Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      color: statusBadgeColor(StatusBadgeTone.success),
                    ),
                    Text(
                      '$count active ${count == 1 ? 'plan' : 'plans'}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _DashboardSection(
              title: 'My plans',
              icon: Icons.savings_outlined,
              action: TextButton(
                onPressed: () => context.push('/plans'),
                child: const Text('View all'),
              ),
              child: myPlans.when(
                loading: _loading,
                error: (error, _) =>
                    _error(() => ref.invalidate(dashboardMyPlansProvider)),
                data: (plans) => plans.isEmpty
                    ? EmptyState(
                        compact: true,
                        icon: Icons.flag_outlined,
                        title: 'No active plans',
                        message: 'Create a plan to start saving toward a goal.',
                        action: FilledButton.icon(
                          onPressed: () => context.push('/plans/new'),
                          icon: const Icon(Icons.add),
                          label: const Text('Create plan'),
                        ),
                      )
                    : Column(
                        children: [
                          for (
                            var index = 0;
                            index < plans.length;
                            index++
                          ) ...[
                            if (index > 0) const Divider(height: 20),
                            _MyPlanTile(summary: plans[index]),
                          ],
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            _DashboardSection(
              title: "Today's progress",
              icon: Icons.today_outlined,
              child: today.when(
                loading: _loading,
                error: (error, _) => _error(
                  () => ref.invalidate(dashboardTodayOccurrencesProvider),
                ),
                data: (items) {
                  final saved = items
                      .where((e) => e.status == OccurrenceStatus.saved)
                      .length;
                  final pending = items
                      .where((e) => e.status == OccurrenceStatus.pending)
                      .length;
                  if (items.isEmpty) {
                    return const EmptyState(
                      compact: true,
                      icon: Icons.event_available_outlined,
                      title: 'Nothing scheduled today',
                      message: 'Your plan occurrences will appear here.',
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _occurrenceBadge(
                            'Saved $saved',
                            OccurrenceStatus.saved,
                          ),
                          _occurrenceBadge(
                            'Pending $pending',
                            OccurrenceStatus.pending,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...items.map((item) => _OccurrenceTile(item: item)),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            _DashboardSection(
              title: 'Missed savings',
              icon: Icons.warning_amber_outlined,
              child: missed.when(
                loading: _loading,
                error: (error, _) => _error(
                  () => ref.invalidate(dashboardMissedOccurrencesProvider),
                ),
                data: (items) => items.isEmpty
                    ? const EmptyState(
                        compact: true,
                        icon: Icons.check_circle_outline,
                        title: 'You are up to date',
                        message: 'There are no missed occurrences.',
                      )
                    : Column(
                        children: items
                            .map((item) => _OccurrenceTile(item: item))
                            .toList(),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            _DashboardSection(
              title: 'Recent savings',
              icon: Icons.history,
              child: recent.when(
                loading: _loading,
                error: (error, _) => _error(
                  () => ref.invalidate(recentSavingActivitiesProvider),
                ),
                data: (items) => items.isEmpty
                    ? const EmptyState(
                        compact: true,
                        icon: Icons.history,
                        title: 'No recent activity',
                        message: 'Your recorded savings will appear here.',
                      )
                    : Column(
                        children: items
                            .map((item) => _RecentSavingTile(activity: item))
                            .toList(),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _loading() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 12),
    child: Center(child: CircularProgressIndicator()),
  );

  static Widget _error(VoidCallback retry) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Could not load this section.'),
      TextButton(onPressed: retry, child: const Text('Try again')),
    ],
  );

  static void _refresh(WidgetRef ref) {
    ref.invalidate(savingTotalsByCurrencyProvider);
    ref.invalidate(savingTotalsByPlanProvider);
    ref.invalidate(recentSavingActivitiesProvider);
    ref.invalidate(dashboardActivePlanCountProvider);
    ref.invalidate(dashboardMyPlansProvider);
    ref.invalidate(dashboardTodayOccurrencesProvider);
    ref.invalidate(dashboardMissedOccurrencesProvider);
  }

  static Widget _occurrenceBadge(String label, OccurrenceStatus status) {
    final (icon, color) = switch (status) {
      OccurrenceStatus.saved => (
        Icons.check_circle_outline,
        statusBadgeColor(StatusBadgeTone.success),
      ),
      OccurrenceStatus.pending => (
        Icons.schedule,
        statusBadgeColor(StatusBadgeTone.warning),
      ),
      OccurrenceStatus.missed => (
        Icons.error_outline,
        statusBadgeColor(StatusBadgeTone.danger),
      ),
    };
    return StatusBadge(label: label, icon: icon, color: color);
  }
}

class _DashboardSection extends StatelessWidget {
  const _DashboardSection({
    required this.title,
    required this.icon,
    required this.child,
    this.action,
  });
  final String title;
  final IconData icon;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: title, icon: icon, action: action),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class _MyPlanTile extends StatelessWidget {
  const _MyPlanTile({required this.summary});

  final DashboardPlanSummary summary;

  @override
  Widget build(BuildContext context) {
    final plan = summary.plan;
    final totals = summary.totalsByCurrency.entries.toList()
      ..sort((first, second) => first.key.compareTo(second.key));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          plan.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusBadge(
              label: 'Active',
              icon: Icons.play_circle_outline,
              color: statusBadgeColor(StatusBadgeTone.success),
            ),
            if (plan.hasReachedTarget(
              summary.totalsByCurrency[plan.currencyCode] ?? 0,
            ))
              StatusBadge(
                label: 'Target reached',
                icon: Icons.flag_circle_outlined,
                color: statusBadgeColor(StatusBadgeTone.success),
              ),
            Text(formatPlanSchedule(plan)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          plan.isSmartPlan
              ? 'Target ${formatMinorUnits(plan.targetAmountMinor ?? plan.amountMinor, plan.currencyCode)} ${plan.currencyCode}'
              : 'Planned ${formatMinorUnits(plan.amountMinor, plan.currencyCode)} ${plan.currencyCode}',
        ),
        const SizedBox(height: 6),
        Text('Total saved', style: Theme.of(context).textTheme.labelLarge),
        for (final total in totals)
          Text(
            '${formatMinorUnits(total.value, total.key)} ${total.key}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        Text(
          '${summary.savingCount} ${summary.savingCount == 1 ? 'Saving record' : 'Saving records'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () =>
                context.push('/plans/${plan.id}/occurrences', extra: plan.name),
            icon: const Icon(Icons.list_alt),
            label: const Text('Track occurrences'),
          ),
        ),
      ],
    );
  }
}

class _OccurrenceTile extends StatelessWidget {
  const _OccurrenceTile({required this.item});
  final DashboardOccurrence item;

  @override
  Widget build(BuildContext context) {
    final occurrence = item.occurrence;
    final status = item.status;
    final (label, icon, color) = switch (status) {
      OccurrenceStatus.saved => (
        'Saved',
        Icons.check_circle_outline,
        statusBadgeColor(StatusBadgeTone.success),
      ),
      OccurrenceStatus.pending => (
        'Pending',
        Icons.schedule,
        statusBadgeColor(StatusBadgeTone.warning),
      ),
      OccurrenceStatus.missed => (
        'Missed',
        Icons.error_outline,
        statusBadgeColor(StatusBadgeTone.danger),
      ),
    };
    final statusBadge = StatusBadge(label: label, icon: icon, color: color);
    final actionLabel = status == OccurrenceStatus.missed ? 'Record' : 'View';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final planName = Text(
                item.planName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              );
              if (constraints.maxWidth >= 340) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: planName),
                    const SizedBox(width: 8),
                    statusBadge,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [planName, const SizedBox(height: 6), statusBadge],
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            '${occurrence.scheduledDate} · Planned ${formatMinorUnits(occurrence.plannedAmountMinor, occurrence.currencyCode)} ${occurrence.currencyCode}',
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => context.push(
                '/plans/${occurrence.planId}/occurrences',
                extra: item.planName,
              ),
              icon: Icon(
                status == OccurrenceStatus.missed
                    ? Icons.edit_note
                    : Icons.visibility_outlined,
              ),
              label: Text(actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentSavingTile extends StatelessWidget {
  const _RecentSavingTile({required this.activity});
  final RecentSavingActivity activity;

  @override
  Widget build(BuildContext context) {
    final saving = activity.saving;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const CircleAvatar(child: Icon(Icons.savings_outlined)),
      title: Text(
        activity.planName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        'Saved ${_dateTime(saving.savedAt)} · Occurrence ${activity.occurrenceDate}${saving.note?.isNotEmpty == true ? '\n${saving.note}' : ''}',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: saving.note?.isNotEmpty == true,
      trailing: Text(
        '${formatMinorUnits(saving.amountMinor, saving.currencyCode)} ${saving.currencyCode}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => context.push(
        '/plans/${activity.planId}/occurrences',
        extra: activity.planName,
      ),
    );
  }
}

String _dateTime(DateTime value) {
  final local = value.toLocal();
  final date =
      '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  final time =
      '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  return '$date $time';
}
