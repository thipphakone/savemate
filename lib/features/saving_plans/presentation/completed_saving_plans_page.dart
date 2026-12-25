import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_amount.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/status_badge.dart';
import 'plan_schedule_label.dart';
import 'providers/saving_plan_providers.dart';

class CompletedSavingPlansPage extends ConsumerWidget {
  const CompletedSavingPlansPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(completedSavingPlansProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Completed plans')),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load completed plans.'),
              TextButton(
                onPressed: () => ref.invalidate(completedSavingPlansProvider),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
        data: (items) => items.isEmpty
            ? const Center(
                child: EmptyState(
                  icon: Icons.task_alt,
                  title: 'No completed plans',
                  message: 'Plans you complete will be kept here.',
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final plan = items[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      title: Text(
                        plan.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${plan.isSmartPlan ? 'Target ${formatMinorUnits(plan.targetAmountMinor ?? plan.amountMinor, plan.currencyCode)}' : '${formatMinorUnits(plan.amountMinor, plan.currencyCode)} per occurrence'} ${plan.currencyCode} · ${formatPlanSchedule(plan)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontFeatures: AppTheme.tabularNumbers),
                        ),
                      ),
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary
                              .withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.task_alt,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      trailing: StatusBadge(
                        label: 'Completed',
                        icon: Icons.check_circle_outline,
                        color: statusBadgeColor(StatusBadgeTone.success),
                      ),
                      onTap: () => context.push(
                        '/plans/${plan.id}/occurrences',
                        extra: plan.name,
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
