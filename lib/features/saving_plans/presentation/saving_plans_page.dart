import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/currency_amount.dart';
import '../domain/entities/saving_plan.dart';
import 'providers/saving_plan_providers.dart';

class SavingPlansPage extends ConsumerWidget {
  const SavingPlansPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(savingPlansProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Saving plans')),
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
            ? const Center(
                child: Text('No saving plans yet. Create one to begin.'),
              )
            : RefreshIndicator(
                onRefresh: () async => ref.refresh(savingPlansProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _SavingPlanCard(
                    plan: items[index],
                    onTap: () => context.push(
                      '/plans/${items[index].id}/edit',
                      extra: items[index],
                    ),
                    onArchive: () => _archive(context, ref, items[index]),
                    onTogglePause: () =>
                        _togglePause(context, ref, items[index]),
                    onTrackOccurrences: () => context.push(
                      '/plans/${items[index].id}/occurrences',
                      extra: items[index].name,
                    ),
                  ),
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
        content: const Text(
          'The plan will be hidden from this list. Its occurrences and savings history will be kept.',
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
}

class _SavingPlanCard extends StatelessWidget {
  const _SavingPlanCard({
    required this.plan,
    required this.onTap,
    required this.onArchive,
    required this.onTogglePause,
    required this.onTrackOccurrences,
  });

  final SavingPlan plan;
  final VoidCallback onTap;
  final VoidCallback onArchive;
  final VoidCallback onTogglePause;
  final VoidCallback onTrackOccurrences;

  @override
  Widget build(BuildContext context) {
    final endDate = plan.endDate == null
        ? 'No end date'
        : 'Ends ${plan.endDate}';

    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const CircleAvatar(child: Icon(Icons.savings_outlined)),
        title: Text(plan.name),
        subtitle: Text(
          '${formatMinorUnits(plan.amountMinor, plan.currencyCode)} ${plan.currencyCode} Â· ${plan.frequency.name} Â· ${plan.status.name} Â· $endDate',
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') onTap();
            if (value == 'archive') onArchive();
            if (value == 'pause' || value == 'resume') onTogglePause();
            if (value == 'track') onTrackOccurrences();
          },
          itemBuilder: (context) => [
            const PopupMenuItem(value: 'edit', child: Text('Edit')),
            const PopupMenuItem(
              value: 'track',
              child: Text('Track occurrences'),
            ),
            PopupMenuItem(
              value: plan.status == SavingPlanStatus.paused
                  ? 'resume'
                  : 'pause',
              child: Text(
                plan.status == SavingPlanStatus.paused ? 'Resume' : 'Pause',
              ),
            ),
            const PopupMenuItem(value: 'archive', child: Text('Archive')),
          ],
        ),
      ),
    );
  }
}
