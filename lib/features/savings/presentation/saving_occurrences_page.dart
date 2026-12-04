import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/currency_amount.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../saving_plans/presentation/providers/saving_plan_providers.dart';
import '../domain/entities/saving.dart';
import '../domain/entities/saving_occurrence.dart';
import '../domain/services/occurrence_status_calculator.dart';
import 'providers/savings_providers.dart';

class SavingOccurrencesPage extends ConsumerWidget {
  const SavingOccurrencesPage({
    required this.planId,
    required this.planName,
    super.key,
  });

  final String planId;
  final String planName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final occurrences = ref.watch(savingOccurrencesByPlanProvider(planId));
    final statusCalculator = ref.watch(occurrenceStatusCalculatorProvider);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: Text(planName)),
      body: occurrences.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load saving occurrences.'),
                const SizedBox(height: 8),
                Text('$error', textAlign: TextAlign.center),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(savingOccurrencesByPlanProvider(planId)),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
        data: (items) => RefreshIndicator(
          onRefresh: () async =>
              ref.refresh(savingOccurrencesByPlanProvider(planId).future),
          child: items.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 120),
                    EmptyState(
                      icon: Icons.event_note_outlined,
                      title: 'No occurrences yet',
                      message: 'Scheduled occurrences will appear here.',
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final occurrence = items[index];
                    final status = statusCalculator.calculate(
                      occurrence: occurrence,
                      now: now,
                    );
                    return _OccurrenceCard(
                      occurrence: occurrence,
                      status: status,
                      onRecord: () => _edit(context, ref, occurrence),
                      onEdit: occurrence.saving == null
                          ? null
                          : () => _edit(context, ref, occurrence),
                      onDelete: occurrence.saving == null
                          ? null
                          : () => _delete(context, ref, occurrence.saving!),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    SavingOccurrence occurrence,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _SavingEditorDialog(occurrence: occurrence),
    );
    if (saved == true) _invalidateSavingQueries(ref);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Saving saving,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this Saving?'),
        content: const Text(
          'The Saving record will be deleted. The scheduled occurrence will remain.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(savingRepositoryProvider).delete(saving.id);
      _invalidateSavingQueries(ref);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete the Saving: $error')),
      );
    }
  }

  void _invalidateSavingQueries(WidgetRef ref) {
    ref.invalidate(savingPlansProvider);
    ref.invalidate(completedSavingPlansProvider);
    ref.invalidate(dashboardActivePlanCountProvider);
    ref.invalidate(dashboardMyPlansProvider);
    ref.invalidate(dashboardTodayOccurrencesProvider);
    ref.invalidate(dashboardMissedOccurrencesProvider);
    ref.invalidate(savingTotalsByCurrencyProvider);
    ref.invalidate(savingTotalsByPlanProvider);
    ref.invalidate(recentSavingActivitiesProvider);
    ref.invalidate(savingOccurrencesByPlanProvider(planId));
    ref.invalidate(savingOccurrencesProvider);
    ref.invalidate(savingsProvider);
    for (final status in OccurrenceStatus.values) {
      ref.invalidate(savingOccurrencesByStatusProvider(status));
    }
  }
}

class _OccurrenceCard extends StatelessWidget {
  const _OccurrenceCard({
    required this.occurrence,
    required this.status,
    required this.onRecord,
    required this.onEdit,
    required this.onDelete,
  });

  final SavingOccurrence occurrence;
  final OccurrenceStatus status;
  final VoidCallback onRecord;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final saving = occurrence.saving;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              occurrence.scheduledDate,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Planned: ${formatMinorUnits(occurrence.plannedAmountMinor, occurrence.currencyCode)} ${occurrence.currencyCode}',
            ),
            if (saving != null) ...[
              const SizedBox(height: 4),
              Text(
                'Saved: ${formatMinorUnits(saving.amountMinor, saving.currencyCode)} ${saving.currencyCode}',
              ),
              if (saving.note?.isNotEmpty == true) Text(saving.note!),
            ],
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                _statusBadge(status),
                if (saving == null)
                  FilledButton.tonal(
                    onPressed: onRecord,
                    child: const Text('Record saving'),
                  )
                else ...[
                  IconButton(
                    tooltip: 'Edit saving',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    tooltip: 'Delete saving',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  StatusBadge _statusBadge(OccurrenceStatus status) {
    final (label, icon, color) = switch (status) {
      OccurrenceStatus.pending => (
        'Pending',
        Icons.schedule,
        statusBadgeColor(StatusBadgeTone.warning),
      ),
      OccurrenceStatus.saved => (
        'Saved',
        Icons.check_circle_outline,
        statusBadgeColor(StatusBadgeTone.success),
      ),
      OccurrenceStatus.missed => (
        'Missed',
        Icons.error_outline,
        statusBadgeColor(StatusBadgeTone.danger),
      ),
    };
    return StatusBadge(label: label, icon: icon, color: color);
  }
}

class _SavingEditorDialog extends ConsumerStatefulWidget {
  const _SavingEditorDialog({required this.occurrence});

  final SavingOccurrence occurrence;

  @override
  ConsumerState<_SavingEditorDialog> createState() =>
      _SavingEditorDialogState();
}

class _SavingEditorDialogState extends ConsumerState<_SavingEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  String? _goalId;
  String? _error;
  bool _isSaving = false;

  Saving? get _existingSaving => widget.occurrence.saving;

  @override
  void initState() {
    super.initState();
    final existing = _existingSaving;
    _amountController = TextEditingController(
      text: formatMinorUnits(
        existing?.amountMinor ?? widget.occurrence.plannedAmountMinor,
        widget.occurrence.currencyCode,
      ),
    );
    _noteController = TextEditingController(text: existing?.note ?? '');
    _goalId = existing?.goalId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(
      savingGoalsByCurrencyProvider(widget.occurrence.currencyCode),
    );

    return AlertDialog(
      title: Text(_existingSaving == null ? 'Record saving' : 'Edit saving'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _amountController,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Actual amount',
                    helperText:
                        'Enter in ${widget.occurrence.currencyCode}; use . for grouping and , for decimals.',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) =>
                      parseMinorUnits(
                            value ?? '',
                            widget.occurrence.currencyCode,
                          ) ==
                          null
                      ? 'Enter a positive amount with valid precision.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _noteController,
                  decoration: const InputDecoration(labelText: 'Note'),
                  maxLength: 300,
                ),
                const SizedBox(height: 8),
                goals.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, stackTrace) => Column(
                    children: [
                      const Text('Could not load Goals.'),
                      TextButton(
                        onPressed: () => ref.invalidate(
                          savingGoalsByCurrencyProvider(
                            widget.occurrence.currencyCode,
                          ),
                        ),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                  data: (items) => DropdownButtonFormField<String>(
                    initialValue: _goalId ?? '',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Goal'),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('No goal')),
                      for (final goal in items)
                        DropdownMenuItem(
                          value: goal.id,
                          child: Text('${goal.name} (${goal.currencyCode})'),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _goalId = value;
                    }),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSaving || !goals.hasValue ? null : _save,
          child: _isSaving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _existingSaving == null ? 'Record saving' : 'Save changes',
                ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amountMinor = parseMinorUnits(
      _amountController.text,
      widget.occurrence.currencyCode,
    );
    if (amountMinor == null) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final repository = ref.read(savingRepositoryProvider);
      final goalId = _goalId == null || _goalId!.isEmpty ? null : _goalId;
      final note = _noteController.text.trim();
      final existing = _existingSaving;
      if (existing == null) {
        await repository.create(
          occurrenceId: widget.occurrence.id,
          amountMinor: amountMinor,
          note: note.isEmpty ? null : note,
          goalId: goalId,
        );
      } else {
        await repository.update(
          id: existing.id,
          amountMinor: amountMinor,
          note: note.isEmpty ? null : note,
          goalId: goalId,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _isSaving = false;
      });
    }
  }
}
