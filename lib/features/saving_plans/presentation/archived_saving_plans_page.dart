import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_amount.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../../savings/domain/services/occurrence_status_calculator.dart';
import '../../savings/presentation/providers/savings_providers.dart';
import '../domain/entities/saving_plan.dart';
import 'plan_schedule_label.dart';
import 'providers/saving_plan_providers.dart';

class ArchivedSavingPlansPage extends ConsumerWidget {
  const ArchivedSavingPlansPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(archivedSavingPlansProvider);
    final totals = ref.watch(savingTotalsByPlanProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Archived plans')),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load archived plans.'),
                const SizedBox(height: 8),
                Text('$error', textAlign: TextAlign.center),
                TextButton(
                  onPressed: () => ref.invalidate(archivedSavingPlansProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
        data: (items) => totals.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(savingTotalsByPlanProvider),
              child: const Text('Could not load plan totals. Try again'),
            ),
          ),
          data: (planTotals) => items.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 120),
                    EmptyState(
                      icon: Icons.archive_outlined,
                      title: 'No archived plans',
                      message: 'Plans you archive will remain available here.',
                    ),
                  ],
                )
              : RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(archivedSavingPlansProvider);
                    ref.invalidate(savingTotalsByPlanProvider);
                    await Future.wait([
                      ref.read(archivedSavingPlansProvider.future),
                      ref.read(savingTotalsByPlanProvider.future),
                    ]);
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final plan = items[index];
                      final amounts = planTotals
                          .where((total) => total.planId == plan.id)
                          .toList();
                      final savingCount = amounts.fold<int>(
                        0,
                        (sum, total) => sum + total.savingCount,
                      );
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    plan.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  StatusBadge(
                                    label: 'Archived',
                                    icon: Icons.archive_outlined,
                                    color: statusBadgeColor(
                                      StatusBadgeTone.neutral,
                                    ),
                                  ),
                                ],
                              ),
                              if (plan.statusBeforeArchive != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Was ${_statusLabel(plan.statusBeforeArchive!)} before archiving',
                                ),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                '${formatPlanSchedule(plan)} · Planned ${formatMinorUnits(plan.amountMinor, plan.currencyCode)} ${plan.currencyCode}',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontFeatures: AppTheme.tabularNumbers,
                                    ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Total saved',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              const SizedBox(height: 2),
                              if (amounts.isEmpty)
                                Text(
                                  '0 ${plan.currencyCode}',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontFeatures: AppTheme.tabularNumbers,
                                      ),
                                )
                              else
                                for (final total in amounts)
                                  Text(
                                    '${formatMinorUnits(total.amountMinor, total.currencyCode)} ${total.currencyCode}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontFeatures: AppTheme.tabularNumbers,
                                        ),
                                  ),
                              Text(
                                '$savingCount ${savingCount == 1 ? 'Saving record' : 'Saving records'}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => context.push(
                                      '/plans/${plan.id}/occurrences',
                                      extra: plan.name,
                                    ),
                                    icon: const Icon(Icons.list_alt),
                                    label: const Text('Track'),
                                  ),
                                  FilledButton.tonalIcon(
                                    onPressed: () =>
                                        _restore(context, ref, plan),
                                    icon: const Icon(Icons.unarchive_outlined),
                                    label: const Text('Restore'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ),
    );
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    SavingPlan plan,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore this plan?'),
        content: Text(
          'Restore “${plan.name}” to its previous status? Its savings history will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      ref.invalidate(deviceTimezoneIdProvider);
      final timezoneId = await ref.read(deviceTimezoneIdProvider.future);
      await ref
          .read(savingPlanRepositoryProvider)
          .restore(plan.id, timezoneId: timezoneId);
      ref.invalidate(savingPlansProvider);
      ref.invalidate(archivedSavingPlansProvider);
      ref.invalidate(savingTotalsByPlanProvider);
      ref.invalidate(savingOccurrencesProvider);
      ref.invalidate(savingOccurrencesByPlanProvider);
      for (final status in OccurrenceStatus.values) {
        ref.invalidate(savingOccurrencesByStatusProvider(status));
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not restore the plan: $error')),
      );
    }
  }

  String _statusLabel(SavingPlanStatus status) => switch (status) {
    SavingPlanStatus.active => 'Active',
    SavingPlanStatus.paused => 'Paused',
    SavingPlanStatus.archived => 'Archived',
    SavingPlanStatus.completed => 'Completed',
  };
}
