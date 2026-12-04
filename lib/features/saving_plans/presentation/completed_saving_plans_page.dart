import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
                      title: Text(plan.name),
                      subtitle: Text(
                        '${plan.isSmartPlan ? 'Target ${formatMinorUnits(plan.targetAmountMinor ?? plan.amountMinor, plan.currencyCode)}' : '${formatMinorUnits(plan.amountMinor, plan.currencyCode)} per occurrence'} ${plan.currencyCode} · ${formatPlanSchedule(plan)}',
                      ),
                      leading: const Icon(Icons.task_alt),
                      trailing: const StatusBadge(
                        label: 'Completed',
                        icon: Icons.check_circle_outline,
                        color: Colors.teal,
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
