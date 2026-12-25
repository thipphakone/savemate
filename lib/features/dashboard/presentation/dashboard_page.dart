import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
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
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppTheme.coin(context),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.savings_rounded,
                color: AppTheme.ink,
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            const Text('SaveMate'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: () => _refresh(ref),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          children: [
            Text(
              'Your savings at a glance',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 14),
            _HeroSavingsCard(
              totals: totals,
              onRetry: () => ref.invalidate(savingTotalsByCurrencyProvider),
              onCreatePlan: () => context.push('/plans/new'),
              onOpenPlans: () => context.push('/plans'),
            ),
            const SizedBox(height: 14),
            _QuickMetricsRow(
              activePlans: activePlans,
              today: today,
              missed: missed,
              onOpenPlans: () => context.push('/plans'),
              onRetryActivePlans: () =>
                  ref.invalidate(dashboardActivePlanCountProvider),
            ),
            const SizedBox(height: 14),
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
                            if (index > 0) const SizedBox(height: 12),
                            _MyPlanTile(summary: plans[index]),
                          ],
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 14),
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
                  final ratio = items.isEmpty ? 0.0 : saved / items.length;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                        ),
                      ),
                      const SizedBox(height: 10),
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
                      const SizedBox(height: 12),
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _OccurrenceTile(item: items[i]),
                      ],
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            _DashboardSection(
              title: 'Missed savings',
              icon: Icons.warning_amber_outlined,
              borderColor: missed.maybeWhen(
                data: (items) => items.isNotEmpty
                    ? statusBadgeColor(StatusBadgeTone.danger)
                          .withValues(alpha: 0.35)
                    : null,
                orElse: () => null,
              ),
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
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            _OccurrenceTile(item: items[i]),
                          ],
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 14),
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
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            if (i > 0)
                              Divider(height: 1, color: scheme.outlineVariant),
                            _RecentSavingTile(activity: items[i]),
                          ],
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _loading() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 16),
    child: Center(child: CircularProgressIndicator()),
  );

  static Widget _error(VoidCallback retry) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Could not load this section.'),
      const SizedBox(height: 4),
      TextButton.icon(
        onPressed: retry,
        icon: const Icon(Icons.refresh, size: 18),
        label: const Text('Try again'),
      ),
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

class _HeroSavingsCard extends StatelessWidget {
  const _HeroSavingsCard({
    required this.totals,
    required this.onRetry,
    required this.onCreatePlan,
    required this.onOpenPlans,
  });

  final AsyncValue<Map<String, int>> totals;
  final VoidCallback onRetry;
  final VoidCallback onCreatePlan;
  final VoidCallback onOpenPlans;

  @override
  Widget build(BuildContext context) {
    final coin = AppTheme.coin(context);
    const onHero = Colors.white;
    final onHeroMuted = Colors.white.withValues(alpha: 0.72);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.heroColor(context),
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Total savings',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: onHeroMuted),
                ),
              ),
              // Coin mark: the one gold moment on the screen.
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: coin,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 3,
                  ),
                ),
                child: const Icon(
                  Icons.savings_rounded,
                  color: AppTheme.ink,
                  size: 22,
                ),
              ),
            ],
          ),
          totals.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator(color: onHero)),
            ),
            error: (error, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Could not load this section.',
                  style: TextStyle(color: onHero),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.ink,
                    backgroundColor: coin,
                  ),
                  child: const Text('Try again'),
                ),
              ],
            ),
            data: (values) {
              if (values.isEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No savings yet',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(color: onHero),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Record a saving to see totals by currency.',
                      style: TextStyle(color: onHeroMuted, fontSize: 13),
                    ),
                  ],
                );
              }
              final entries = values.entries.toList()
                ..sort((a, b) => a.key.compareTo(b.key));
              final first = entries.first;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${formatMinorUnits(first.value, first.key)} ${first.key}',
                      style: Theme.of(context).textTheme.displaySmall
                          ?.copyWith(color: onHero),
                    ),
                  ),
                  for (final entry in entries.skip(1)) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${formatMinorUnits(entry.value, entry.key)} ${entry.key}',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: onHero,
                        fontFeatures: AppTheme.tabularNumbers,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    entries.length == 1
                        ? 'Kept separately per currency'
                        : '${entries.length} currencies, kept separately',
                    style: TextStyle(color: onHeroMuted, fontSize: 12),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onCreatePlan,
                style: FilledButton.styleFrom(
                  backgroundColor: coin,
                  foregroundColor: AppTheme.ink,
                ),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('New plan'),
              ),
              TextButton.icon(
                onPressed: onOpenPlans,
                style: TextButton.styleFrom(foregroundColor: onHero),
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text('Manage plans'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickMetricsRow extends StatelessWidget {
  const _QuickMetricsRow({
    required this.activePlans,
    required this.today,
    required this.missed,
    required this.onOpenPlans,
    required this.onRetryActivePlans,
  });

  final AsyncValue<int> activePlans;
  final AsyncValue<List<DashboardOccurrence>> today;
  final AsyncValue<List<DashboardOccurrence>> missed;
  final VoidCallback onOpenPlans;
  final VoidCallback onRetryActivePlans;

  @override
  Widget build(BuildContext context) {
    final activeCard = _MetricCard(
      icon: Icons.flag_outlined,
      iconColor: AppTheme.jade,
      label: 'Active plans',
      onTap: onOpenPlans,
      value: activePlans.when(
        loading: () => '—',
        error: (_, _) => '!',
        data: (count) => '$count',
      ),
      subtitle: activePlans.when(
        loading: () => 'Loading...',
        error: (_, _) => 'Tap to retry',
        data: (count) => '$count active ${count == 1 ? 'plan' : 'plans'}',
      ),
    );

    final dueCount = today.maybeWhen(
      data: (items) =>
          items.where((e) => e.status == OccurrenceStatus.pending).length,
      orElse: () => null,
    );
    final missedCount = missed.maybeWhen(
      data: (items) => items.length,
      orElse: () => null,
    );
    final hasMissed = (missedCount ?? 0) > 0;

    final attentionCard = _MetricCard(
      icon: hasMissed
          ? Icons.warning_amber_rounded
          : Icons.check_circle_outline,
      iconColor: hasMissed
          ? statusBadgeColor(StatusBadgeTone.danger)
          : statusBadgeColor(StatusBadgeTone.success),
      label: hasMissed ? 'Needs attention' : 'Due today',
      value: hasMissed
          ? '$missedCount'
          : (dueCount == null ? '—' : '$dueCount'),
      subtitle: hasMissed
          ? 'Missed ${missedCount == 1 ? 'saving' : 'savings'}'
          : (dueCount == 0 ? 'All caught up' : 'Pending today'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 300) {
          return Column(
            children: [activeCard, const SizedBox(height: 10), attentionCard],
          );
        }
        return Row(
          children: [
            Expanded(child: activeCard),
            const SizedBox(width: 10),
            Expanded(child: attentionCard),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Color.lerp(iconColor, Colors.white, 0.35)! : iconColor;
    final card = Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: fg.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: fg),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontFeatures: AppTheme.tabularNumbers),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: card,
    );
  }
}

class _DashboardSection extends StatelessWidget {
  const _DashboardSection({
    required this.title,
    required this.icon,
    required this.child,
    this.action,
    this.borderColor,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? action;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Card(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: borderColor ?? AppTheme.subtleBorder(context)),
    ),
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
    final savedInPlanCurrency =
        summary.totalsByCurrency[plan.currencyCode] ?? 0;
    final targetMinor = plan.targetAmountMinor;
    final hasTargetProgress =
        plan.isSmartPlan && targetMinor != null && targetMinor > 0;
    final progress = hasTargetProgress
        ? (savedInPlanCurrency / targetMinor).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.mutedSurface(context).withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.subtleBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            plan.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(
                label: 'Active',
                icon: Icons.play_circle_outline,
                color: statusBadgeColor(StatusBadgeTone.success),
              ),
              if (plan.hasReachedTarget(savedInPlanCurrency))
                StatusBadge(
                  label: 'Target reached',
                  icon: Icons.flag_circle_outlined,
                  color: statusBadgeColor(StatusBadgeTone.success),
                ),
              Text(
                formatPlanSchedule(plan),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            plan.isSmartPlan
                ? 'Target ${formatMinorUnits(plan.targetAmountMinor ?? plan.amountMinor, plan.currencyCode)} ${plan.currencyCode}'
                : 'Planned ${formatMinorUnits(plan.amountMinor, plan.currencyCode)} ${plan.currencyCode}',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontFeatures: AppTheme.tabularNumbers),
          ),
          if (hasTargetProgress) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(value: progress, minHeight: 7),
            ),
            const SizedBox(height: 4),
            Text(
              '${(progress * 100).round()}% of target',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 10),
          Text('Total saved', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 2),
          for (final total in totals)
            Text(
              '${formatMinorUnits(total.value, total.key)} ${total.key}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontFeatures: AppTheme.tabularNumbers,
              ),
            ),
          Text(
            '${summary.savingCount} ${summary.savingCount == 1 ? 'Saving record' : 'Saving records'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => context.push(
                '/plans/${plan.id}/occurrences',
                extra: plan.name,
              ),
              icon: const Icon(Icons.list_alt, size: 18),
              label: const Text('Track occurrences'),
            ),
          ),
        ],
      ),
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

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 6),
      decoration: BoxDecoration(
        color: AppTheme.mutedSurface(context).withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.subtleBorder(context)),
      ),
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
              if (constraints.maxWidth >= 280) {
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
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontFeatures: AppTheme.tabularNumbers),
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
                size: 18,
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
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.savings_outlined, color: scheme.primary, size: 20),
      ),
      title: Text(
        activity.planName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleSmall,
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
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
          fontFeatures: AppTheme.tabularNumbers,
        ),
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
