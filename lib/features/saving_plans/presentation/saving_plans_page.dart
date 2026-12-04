import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/currency_amount.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../savings/domain/services/occurrence_status_calculator.dart';
import '../../savings/presentation/providers/savings_providers.dart';
import '../domain/entities/saving_plan.dart';
import 'plan_schedule_label.dart';
import 'providers/saving_plan_providers.dart';

class SavingPlansPage extends ConsumerWidget {
  const SavingPlansPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(savingPlansProvider);
    final totals = ref.watch(savingTotalsByPlanProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Saving plans'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Plan history',
            onSelected: (value) => context.push('/plans/$value'),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'archived', child: Text('Archived')),
              PopupMenuItem(value: 'completed', child: Text('Completed')),
            ],
          ),
        ],
      ),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load saving plans.'),
                const SizedBox(height: 8),
                Text('$error', textAlign: TextAlign.center),
                TextButton(
                  onPressed: () => ref.invalidate(savingPlansProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
        data: (items) => items.isEmpty
            ? Center(
                child: EmptyState(
                  icon: Icons.savings_outlined,
                  title: 'No saving plans yet',
                  message:
                      'Create a plan to start building your savings habit.',
                  action: FilledButton.icon(
                    onPressed: () => context.push('/plans/new'),
                    icon: const Icon(Icons.add),
                    label: const Text('Create plan'),
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: () async => ref.refresh(savingPlansProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final plan = items[index];
                    final savedMinor = totals.maybeWhen(
                      data: (values) => values
                          .where(
                            (value) =>
                                value.planId == plan.id &&
                                value.currencyCode == plan.currencyCode,
                          )
                          .fold<int>(
                            0,
                            (sum, value) => sum + value.amountMinor,
                          ),
                      orElse: () => 0,
                    );
                    return _SavingPlanCard(
                      plan: plan,
                      targetReached: plan.hasReachedTarget(savedMinor),
                      onTap: () =>
                          context.push('/plans/${plan.id}/edit', extra: plan),
                      onArchive: () => _archive(context, ref, plan),
                      onTogglePause: () => _togglePause(context, ref, plan),
                      onComplete: () => _complete(context, ref, plan),
                      onTrackOccurrences: () => context.push(
                        '/plans/${plan.id}/occurrences',
                        extra: plan.name,
                      ),
                    );
                  },
                ),
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/plans/new'),
        icon: const Icon(Icons.add),
        label: const Text('New plan'),
      ),
    );
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    SavingPlan plan,
  ) async {
    final shouldArchive = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive this plan?'),
        content: Text(
          'Archive “${plan.name}”? It will be removed from active Dashboard sections. Existing occurrences and savings history will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );

    if (shouldArchive != true || !context.mounted) return;

    try {
      await ref.read(savingPlanRepositoryProvider).archive(plan.id);
      ref.invalidate(savingPlansProvider);
      ref.invalidate(archivedSavingPlansProvider);
      ref.invalidate(savingTotalsByPlanProvider);
      ref.invalidate(savingOccurrencesByPlanProvider(plan.id));
      ref.invalidate(savingOccurrencesProvider);
      for (final status in OccurrenceStatus.values) {
        ref.invalidate(savingOccurrencesByStatusProvider(status));
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not archive the plan: $error')),
      );
    }
  }

  Future<void> _togglePause(
    BuildContext context,
    WidgetRef ref,
    SavingPlan plan,
  ) async {
    try {
      final repository = ref.read(savingPlanRepositoryProvider);
      if (plan.status == SavingPlanStatus.active) {
        await repository.pause(plan.id);
      } else {
        ref.invalidate(deviceTimezoneIdProvider);
        final timezoneId = await ref.read(deviceTimezoneIdProvider.future);
        await repository.resume(plan.id, timezoneId: timezoneId);
      }
      ref.invalidate(savingPlansProvider);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update the plan: $error')),
      );
    }
  }

  Future<void> _complete(
    BuildContext context,
    WidgetRef ref,
    SavingPlan plan,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Complete this plan?'),
        content: Text(
          'Complete “${plan.name}”? Existing Savings and Occurrences will be kept, and no more Savings can be added.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(savingPlanRepositoryProvider).complete(plan.id);
      ref.invalidate(savingPlansProvider);
      ref.invalidate(completedSavingPlansProvider);
      ref.invalidate(dashboardActivePlanCountProvider);
      ref.invalidate(dashboardMyPlansProvider);
      ref.invalidate(dashboardTodayOccurrencesProvider);
      ref.invalidate(dashboardMissedOccurrencesProvider);
      ref.invalidate(savingOccurrencesByPlanProvider(plan.id));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not complete the plan: $error')),
      );
    }
  }
}

class _SavingPlanCard extends StatelessWidget {
  const _SavingPlanCard({
    required this.plan,
    required this.targetReached,
    required this.onTap,
    required this.onArchive,
    required this.onTogglePause,
    required this.onComplete,
    required this.onTrackOccurrences,
  });

  final SavingPlan plan;
  final bool targetReached;
  final VoidCallback onTap;
  final VoidCallback onArchive;
  final VoidCallback onTogglePause;
  final VoidCallback onComplete;
  final VoidCallback onTrackOccurrences;

  @override
  Widget build(BuildContext context) {
    final endDate = plan.endDate == null
        ? 'No end date'
        : 'Ends ${plan.endDate}';

    return Card(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            onTap: onTap,
            leading: const CircleAvatar(child: Icon(Icons.savings_outlined)),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(plan.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _planStatusBadge(plan.status),
                    if (targetReached)
                      StatusBadge(
                        label: 'Target reached',
                        icon: Icons.flag_circle_outlined,
                        color: statusBadgeColor(StatusBadgeTone.success),
                      ),
                  ],
                ),
              ],
            ),
            subtitle: Text(
              '${plan.isSmartPlan ? 'Target ${formatMinorUnits(plan.targetAmountMinor ?? plan.amountMinor, plan.currencyCode)}' : '${formatMinorUnits(plan.amountMinor, plan.currencyCode)} per occurrence'} ${plan.currencyCode} • ${_planScheduleSummary(plan)} • $endDate',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonalIcon(
                  onPressed: onTrackOccurrences,
                  icon: const Icon(Icons.list_alt),
                  label: const Text('Track'),
                ),
                OutlinedButton.icon(
                  onPressed: onTap,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
                if (plan.status == SavingPlanStatus.active)
                  TextButton.icon(
                    onPressed: onTogglePause,
                    icon: const Icon(Icons.pause_circle_outline),
                    label: const Text('Pause'),
                  )
                else if (plan.status == SavingPlanStatus.paused)
                  TextButton.icon(
                    onPressed: onTogglePause,
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('Resume'),
                  ),
                if (plan.status != SavingPlanStatus.archived)
                  TextButton.icon(
                    onPressed: onArchive,
                    icon: const Icon(Icons.archive_outlined),
                    label: const Text('Archive'),
                  ),
                if (plan.status == SavingPlanStatus.active ||
                    plan.status == SavingPlanStatus.paused)
                  TextButton.icon(
                    onPressed: onComplete,
                    icon: const Icon(Icons.task_alt),
                    label: const Text('Complete'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  StatusBadge _planStatusBadge(SavingPlanStatus status) {
    final (label, icon, color) = switch (status) {
      SavingPlanStatus.active => (
        'Active',
        Icons.play_circle_outline,
        statusBadgeColor(StatusBadgeTone.success),
      ),
      SavingPlanStatus.paused => (
        'Paused',
        Icons.pause_circle_outline,
        statusBadgeColor(StatusBadgeTone.danger),
      ),
      SavingPlanStatus.archived => (
        'Archived',
        Icons.archive_outlined,
        statusBadgeColor(StatusBadgeTone.neutral),
      ),
      SavingPlanStatus.completed => (
        'Completed',
        Icons.task_alt,
        statusBadgeColor(StatusBadgeTone.neutral),
      ),
    };
    return StatusBadge(label: label, icon: icon, color: color);
  }
}

String _planScheduleSummary(SavingPlan plan) {
  return formatPlanSchedule(plan);
}
