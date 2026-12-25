import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_amount.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../saving_plans/presentation/providers/saving_plan_providers.dart';
import '../domain/entities/saving.dart';
import '../domain/entities/saving_occurrence.dart';
import '../domain/services/occurrence_status_calculator.dart';
import 'occurrence_window.dart';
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
    final today = _dateKey(now);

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
        data: (items) {
          OccurrenceStatus statusOf(SavingOccurrence occurrence) =>
              statusCalculator.calculate(occurrence: occurrence, now: now);
          Widget buildRow(SavingOccurrence occurrence) => _OccurrenceCard(
            occurrence: occurrence,
            status: statusOf(occurrence),
            relativeLabel: _relativeLabel(occurrence.scheduledDate, now),
            onRecord: () => _edit(context, ref, occurrence),
            onEdit: occurrence.saving == null
                ? null
                : () => _edit(context, ref, occurrence),
            onDelete: occurrence.saving == null
                ? null
                : () => _delete(context, ref, occurrence.saving!),
          );

          return RefreshIndicator(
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
                : _OccurrenceLedger(
                    window: splitOccurrenceWindow(items, today: today),
                    statusOf: statusOf,
                    buildRow: buildRow,
                  ),
          );
        },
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

String _dateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

String? _relativeLabel(String scheduledDate, DateTime now) {
  if (scheduledDate == _dateKey(now)) return 'Today';
  if (scheduledDate == _dateKey(DateTime(now.year, now.month, now.day - 1))) {
    return 'Yesterday';
  }
  if (scheduledDate == _dateKey(DateTime(now.year, now.month, now.day + 1))) {
    return 'Tomorrow';
  }
  return null;
}

String _plural(int count, String one, String many) =>
    '$count ${count == 1 ? one : many}';

class _OccurrenceLedger extends StatefulWidget {
  const _OccurrenceLedger({
    required this.window,
    required this.statusOf,
    required this.buildRow,
  });

  final OccurrenceWindow window;
  final OccurrenceStatus Function(SavingOccurrence) statusOf;
  final Widget Function(SavingOccurrence) buildRow;

  @override
  State<_OccurrenceLedger> createState() => _OccurrenceLedgerState();
}

class _OccurrenceLedgerState extends State<_OccurrenceLedger> {
  bool _showOlder = false;
  // A plan that has not started yet has nothing recent, so show what is next.
  late bool _showUpcoming = widget.window.recent.isEmpty;

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    final past = [...window.recent, ...window.older];

    List<Widget> rows(List<SavingOccurrence> items) => [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        widget.buildRow(items[i]),
      ],
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _ProgressSummary(
          past: past,
          statusOf: widget.statusOf,
          nextDate: window.upcoming.isEmpty
              ? null
              : window.upcoming.first.scheduledDate,
        ),
        if (window.recent.isNotEmpty) ...[
          const _LedgerLabel('Latest days'),
          ...rows(window.recent),
        ],
        if (window.older.isNotEmpty) ...[
          const SizedBox(height: 12),
          _RevealButton(
            icon: Icons.history_rounded,
            expanded: _showOlder,
            showLabel:
                'Show ${_plural(window.older.length, 'earlier day', 'earlier days')}',
            hideLabel: 'Hide earlier days',
            onPressed: () => setState(() => _showOlder = !_showOlder),
          ),
          if (_showOlder) ...[
            const _LedgerLabel('Earlier days'),
            ...rows(window.older),
          ],
        ],
        if (window.upcoming.isNotEmpty) ...[
          const SizedBox(height: 8),
          _RevealButton(
            icon: Icons.event_outlined,
            expanded: _showUpcoming,
            showLabel:
                'Show ${_plural(window.upcoming.length, 'upcoming day', 'upcoming days')}',
            hideLabel: 'Hide upcoming days',
            onPressed: () => setState(() => _showUpcoming = !_showUpcoming),
          ),
          if (_showUpcoming) ...[
            const _LedgerLabel('Upcoming days'),
            ...rows(window.upcoming),
          ],
        ],
      ],
    );
  }
}

class _ProgressSummary extends StatelessWidget {
  const _ProgressSummary({
    required this.past,
    required this.statusOf,
    required this.nextDate,
  });

  final List<SavingOccurrence> past;
  final OccurrenceStatus Function(SavingOccurrence) statusOf;
  final String? nextDate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final recorded = past.where((o) => o.saving != null).length;
    final missedCount = past
        .where((o) => statusOf(o) == OccurrenceStatus.missed)
        .length;
    final ratio = past.isEmpty ? 0.0 : recorded / past.length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            past.isEmpty
                ? 'Not started yet'
                : '$recorded of ${_plural(past.length, 'day', 'days')} recorded',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: scheme.onPrimaryContainer,
              fontFeatures: AppTheme.tabularNumbers,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: scheme.surface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            missedCount > 0
                ? '${_plural(missedCount, 'missed day', 'missed days')} can still be recorded'
                : nextDate != null && past.isEmpty
                ? 'First saving day is $nextDate'
                : 'Nothing overdue. Nice and steady.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerLabel extends StatelessWidget {
  const _LedgerLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _RevealButton extends StatelessWidget {
  const _RevealButton({
    required this.icon,
    required this.expanded,
    required this.showLabel,
    required this.hideLabel,
    required this.onPressed,
  });

  final IconData icon;
  final bool expanded;
  final String showLabel;
  final String hideLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(expanded ? Icons.expand_less_rounded : icon, size: 20),
      label: Text(expanded ? hideLabel : showLabel),
    ),
  );
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

class _DateStamp extends StatelessWidget {
  const _DateStamp({required this.date, required this.color});

  final String date;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final parsed = DateTime.tryParse(date);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Color.lerp(color, Colors.white, 0.45)! : color;
    return ExcludeSemantics(
      child: Container(
        width: 54,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: fg.withValues(alpha: isDark ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              parsed == null ? '' : _weekdays[parsed.weekday - 1],
              style: TextStyle(
                color: fg,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              parsed == null ? '?' : '${parsed.day}',
              style: TextStyle(
                color: fg,
                fontSize: 22,
                height: 1.1,
                fontWeight: FontWeight.w800,
                fontFeatures: AppTheme.tabularNumbers,
              ),
            ),
            Text(
              parsed == null ? '' : _months[parsed.month - 1],
              style: TextStyle(
                color: fg,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OccurrenceCard extends StatelessWidget {
  const _OccurrenceCard({
    required this.occurrence,
    required this.status,
    required this.relativeLabel,
    required this.onRecord,
    required this.onEdit,
    required this.onDelete,
  });

  final SavingOccurrence occurrence;
  final OccurrenceStatus status;
  final String? relativeLabel;
  final VoidCallback onRecord;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final saving = occurrence.saving;
    final isToday = relativeLabel == 'Today';
    final accentColor = switch (status) {
      OccurrenceStatus.saved => statusBadgeColor(StatusBadgeTone.success),
      OccurrenceStatus.pending => statusBadgeColor(StatusBadgeTone.warning),
      OccurrenceStatus.missed => statusBadgeColor(StatusBadgeTone.danger),
    };
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isToday ? scheme.primary : AppTheme.subtleBorder(context),
          width: isToday ? 1.6 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DateStamp(date: occurrence.scheduledDate, color: accentColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            occurrence.scheduledDate,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontFeatures: AppTheme.tabularNumbers,
                                ),
                          ),
                          if (relativeLabel != null)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: isToday
                                    ? scheme.primary
                                    : AppTheme.mutedSurface(context),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                child: Text(
                                  relativeLabel!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isToday
                                        ? scheme.onPrimary
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Planned: ${formatMinorUnits(occurrence.plannedAmountMinor, occurrence.currencyCode)} ${occurrence.currencyCode}',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(fontFeatures: AppTheme.tabularNumbers),
                      ),
                      if (saving != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Saved: ${formatMinorUnits(saving.amountMinor, saving.currencyCode)} ${saving.currencyCode}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTheme.tabularNumbers,
                              ),
                        ),
                        if (saving.note?.isNotEmpty == true) ...[
                          const SizedBox(height: 4),
                          Text(
                            saving.note!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                _statusBadge(status),
                if (saving == null)
                  FilledButton.tonal(
                    onPressed: onRecord,
                    child: const Text('Record saving'),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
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
                  ),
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
