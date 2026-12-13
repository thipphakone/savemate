import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/utils/currency_amount.dart';
import '../../notifications/domain/entities/reminder_configuration.dart';
import '../../notifications/domain/services/notification_permission_manager.dart';
import '../../notifications/presentation/providers/notification_providers.dart';
import '../../savings/presentation/providers/savings_providers.dart';
import '../domain/entities/saving_plan.dart';
import '../domain/services/schedule_generator.dart';
import '../domain/services/smart_saving_calculator.dart';
import 'providers/saving_plan_providers.dart';

class SavingPlanFormPage extends ConsumerStatefulWidget {
  const SavingPlanFormPage({super.key, this.initialPlan});

  final SavingPlan? initialPlan;

  @override
  ConsumerState<SavingPlanFormPage> createState() => _SavingPlanFormPageState();
}

class _SavingPlanFormPageState extends ConsumerState<SavingPlanFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _intervalController;
  late final TextEditingController _dayController;
  late final TextEditingController _monthController;
  late final TextEditingController _yearDayController;
  late final TextEditingController _targetAmountController;

  late SavingFrequency _frequency;
  late String _currencyCode;
  late DateTime _startDate;
  DateTime? _endDate;
  late Set<int> _weekdays;
  late bool _isSmartPlan;
  bool _isSaving = false;
  bool _saveCompleted = false;
  bool _reminderEnabled = false;
  bool _reminderLoading = false;
  int _daysBefore = 1;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 8, minute: 0);
  ReminderConfiguration? _storedReminder;
  NotificationPermissionStatus? _permissionStatus;
  String? _reminderLoadError;

  bool get _isEditing => widget.initialPlan != null;

  @override
  void initState() {
    super.initState();
    final plan = widget.initialPlan;
    _nameController = TextEditingController(text: plan?.name ?? '');
    _amountController = TextEditingController(
      text: plan == null
          ? ''
          : formatMinorUnits(plan.amountMinor, plan.currencyCode),
    );
    _intervalController = TextEditingController(
      text:
          '${plan?.scheduleConfig?['interval'] ?? plan?.scheduleConfig?['intervalDays'] ?? 1}',
    );
    _dayController = TextEditingController(
      text: '${plan?.scheduleConfig?['dayOfMonth'] ?? 1}',
    );
    _monthController = TextEditingController(
      text: '${plan?.scheduleConfig?['month'] ?? 1}',
    );
    _yearDayController = TextEditingController(
      text: '${plan?.scheduleConfig?['day'] ?? 1}',
    );
    _targetAmountController = TextEditingController(
      text: plan?.targetAmountMinor == null
          ? ''
          : formatMinorUnits(plan!.targetAmountMinor!, plan.currencyCode),
    );
    _isSmartPlan = plan?.isSmartPlan ?? false;
    _frequency = plan?.frequency ?? SavingFrequency.daily;
    _currencyCode = plan?.currencyCode ?? 'LAK';
    _startDate = plan == null
        ? _dateOnly(DateTime.now())
        : DateTime.parse(plan.startDate);
    _endDate = plan?.endDate == null ? null : DateTime.parse(plan!.endDate!);
    final selectedDays = plan?.scheduleConfig?['daysOfWeek'];
    _weekdays = selectedDays is List
        ? selectedDays.whereType<int>().toSet()
        : {DateTime.monday};
    if (plan != null) {
      _reminderLoading = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadReminder(plan.id),
      );
    }
  }

  Future<void> _loadReminder(String planId) async {
    try {
      final reminder = await ref.read(
        reminderConfigurationProvider(planId).future,
      );
      NotificationPermissionStatus? status;
      if (reminder?.enabled == true) {
        try {
          status = await ref
              .read(notificationPermissionManagerProvider)
              .permissionStatus();
        } catch (_) {
          status = NotificationPermissionStatus.unknown;
        }
      }
      if (!mounted) return;
      setState(() {
        _storedReminder = reminder;
        _reminderEnabled = reminder?.enabled ?? false;
        _daysBefore = reminder?.daysBefore ?? 1;
        final parts = reminder?.reminderTime.split(':');
        if (parts != null && parts.length == 2) {
          _reminderTime = TimeOfDay(
            hour: int.parse(parts[0]),
            minute: int.parse(parts[1]),
          );
        }
        _permissionStatus = status;
        _reminderLoadError = null;
        _reminderLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _reminderLoading = false;
        _reminderLoadError = 'Could not load reminder settings: $error';
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _intervalController.dispose();
    _dayController.dispose();
    _monthController.dispose();
    _yearDayController.dispose();
    _targetAmountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit saving plan' : 'New saving plan'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Plan name'),
              textCapitalization: TextCapitalization.sentences,
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a plan name.'
                  : null,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _isSmartPlan
                        ? _targetAmountController
                        : _amountController,
                    decoration: InputDecoration(
                      labelText: _isSmartPlan
                          ? 'Target amount'
                          : 'Amount per occurrence',
                      helperText:
                          'Enter in $_currencyCode; use . for grouping and , for decimals.',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) =>
                        parseMinorUnits(value ?? '', _currencyCode) == null
                        ? 'Enter a positive amount with up to ${currencyExponents[_currencyCode]} decimal places.'
                        : _isSmartPlan &&
                              (_previewDates().isEmpty ||
                                  parseMinorUnits(value ?? '', _currencyCode)! <
                                      _previewDates().length)
                        ? 'Target must provide at least one minor unit per scheduled occurrence.'
                        : null,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: DropdownButtonFormField<String>(
                    initialValue: _currencyCode,
                    decoration: const InputDecoration(labelText: 'Currency'),
                    items: currencyExponents.keys
                        .map(
                          (code) =>
                              DropdownMenuItem(value: code, child: Text(code)),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _currencyCode = value);
                    },
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Save toward a target'),
              subtitle: const Text(
                'Distribute a target total across scheduled dates.',
              ),
              value: _isSmartPlan,
              onChanged: (value) => setState(() {
                _isSmartPlan = value;
                if (value &&
                    _frequency != SavingFrequency.daily &&
                    _frequency != SavingFrequency.weekly) {
                  _frequency = SavingFrequency.daily;
                }
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<SavingFrequency>(
              initialValue: _frequency,
              decoration: const InputDecoration(labelText: 'Frequency'),
              items:
                  (_isSmartPlan
                          ? const [
                              SavingFrequency.daily,
                              SavingFrequency.weekly,
                            ]
                          : SavingFrequency.values)
                      .map(
                        (frequency) => DropdownMenuItem(
                          value: frequency,
                          child: Text(_frequencyLabel(frequency)),
                        ),
                      )
                      .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _frequency = value);
              },
            ),
            const SizedBox(height: 8),
            ..._scheduleFields(),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Start date'),
              subtitle: Text(_formatDate(_startDate)),
              trailing: const Icon(Icons.calendar_month),
              onTap: () => _pickDate(isStart: true),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_isSmartPlan ? 'Target date' : 'End date'),
              subtitle: Text(
                _endDate == null
                    ? (_isSmartPlan ? 'Select a target date' : 'No end date')
                    : _formatDate(_endDate!),
              ),
              trailing: _endDate == null
                  ? const Icon(Icons.calendar_month)
                  : IconButton(
                      tooltip: 'Clear end date',
                      onPressed: () => setState(() => _endDate = null),
                      icon: const Icon(Icons.close),
                    ),
              onTap: () => _pickDate(isStart: false),
            ),
            if (_isSmartPlan) _buildSmartPreview(),
            if (_endDate != null && _endDate!.isBefore(_startDate))
              Text(
                'End date must be on or after the start date.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reminder'),
              subtitle: const Text('Get a generic reminder before saving.'),
              value: _reminderEnabled,
              onChanged: _reminderLoading
                  ? null
                  : (value) => setState(() => _reminderEnabled = value),
            ),
            if (_reminderEnabled) ...[
              DropdownButtonFormField<int>(
                key: ValueKey(_daysBefore),
                initialValue: _daysBefore,
                decoration: const InputDecoration(labelText: 'Days before'),
                items: const [0, 1, 2, 3, 7]
                    .map(
                      (days) => DropdownMenuItem(
                        value: days,
                        child: Text('$days ${days == 1 ? 'day' : 'days'}'),
                      ),
                    )
                    .toList(),
                onChanged: (days) {
                  if (days != null) setState(() => _daysBefore = days);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reminder time'),
                subtitle: Text(_reminderTime.format(context)),
                trailing: const Icon(Icons.schedule),
                onTap: _pickReminderTime,
              ),
              if (_permissionStatus != null)
                Text(
                  _permissionMessage(_permissionStatus!),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
            if (_reminderLoading) const LinearProgressIndicator(),
            if (_reminderLoadError != null)
              Text(
                _reminderLoadError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed:
                  _isSaving ||
                      _saveCompleted ||
                      _reminderLoading ||
                      _reminderLoadError != null
                  ? null
                  : _save,
              icon: _isSaving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(
                _saveCompleted
                    ? 'Saved'
                    : (_isEditing ? 'Save changes' : 'Create plan'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _scheduleFields() {
    switch (_frequency) {
      case SavingFrequency.daily:
        return _isSmartPlan
            ? const []
            : [_intervalField('Repeat every N days', allowOne: true)];
      case SavingFrequency.custom:
        return [_intervalField('Repeat every N days', allowOne: true)];
      case SavingFrequency.weekly:
        const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return [
          const Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Repeat on'),
            ),
          ),
          Wrap(
            spacing: 4,
            children: [
              for (var index = 0; index < labels.length; index++)
                FilterChip(
                  label: Text(labels[index]),
                  selected: _weekdays.contains(index + 1),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _weekdays.add(index + 1);
                    } else {
                      _weekdays.remove(index + 1);
                    }
                  }),
                ),
            ],
          ),
          if (_weekdays.isEmpty)
            Text(
              'Select at least one weekday.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ];
      case SavingFrequency.monthly:
        return [
          _numberField(_dayController, 'Day of month (1 to 31)', 1, 31),
          const Text('Months with fewer days use their last calendar day.'),
        ];
      case SavingFrequency.yearly:
        return [
          _numberField(_monthController, 'Month (1 to 12)', 1, 12),
          _numberField(_yearDayController, 'Day (1 to 31)', 1, 31),
          const Text('Invalid calendar dates use the last day of that month.'),
        ];
    }
  }

  List<DateTime> _previewDates() {
    if (_endDate == null || _endDate!.isBefore(_startDate)) return const [];
    return const ScheduleGenerator().generate(
      frequency: _frequency,
      startDate: _startDate,
      endDate: _endDate,
      from: _startDate,
      to: _endDate!,
      scheduleConfig: _frequency == SavingFrequency.weekly
          ? {'daysOfWeek': _weekdays.toList()..sort()}
          : {'interval': 1},
    );
  }

  Widget _buildSmartPreview() {
    final target = parseMinorUnits(_targetAmountController.text, _currencyCode);
    final dates = _previewDates();
    if (target == null || dates.isEmpty || target < dates.length) {
      return const ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.calculate_outlined),
        title: Text('Calculation preview'),
        subtitle: Text(
          'Choose a valid target amount, schedule, and target date.',
        ),
      );
    }
    final amounts = const SmartSavingCalculator().allocate(
      targetAmountMinor: target,
      dates: dates,
    );
    final sum = amounts.fold<int>(0, (total, amount) => total + amount);
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Calculation preview',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              '${dates.length} ${dates.length == 1 ? 'occurrence' : 'occurrences'} · ${_formatDate(dates.first)} to ${_formatDate(dates.last)}',
            ),
            Text(
              'Average ${formatMinorUnits(target ~/ dates.length, _currencyCode)} · min ${formatMinorUnits(amounts.reduce((a, b) => a < b ? a : b), _currencyCode)} · max ${formatMinorUnits(amounts.reduce((a, b) => a > b ? a : b), _currencyCode)} $_currencyCode',
            ),
            Text(
              'Allocated total ${formatMinorUnits(sum, _currencyCode)} $_currencyCode',
            ),
          ],
        ),
      ),
    );
  }

  Widget _intervalField(String label, {required bool allowOne}) {
    return TextFormField(
      controller: _intervalController,
      decoration: InputDecoration(labelText: label),
      keyboardType: TextInputType.number,
      validator: (value) {
        final interval = int.tryParse(value ?? '');
        if (interval == null || interval < 1) {
          return 'Enter a positive whole number.';
        }
        if (!allowOne && interval < 2) {
          return 'Custom interval must be at least 2 days.';
        }
        return null;
      },
    );
  }

  Widget _numberField(
    TextEditingController controller,
    String label,
    int minimum,
    int maximum,
  ) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      keyboardType: TextInputType.number,
      validator: (value) {
        final number = int.tryParse(value ?? '');
        return number == null || number < minimum || number > maximum
            ? 'Enter a whole number from $minimum to $maximum.'
            : null;
      },
    );
  }

  Future<void> _pickDate({required bool isStart}) async {
    final current = isStart ? _startDate : (_endDate ?? _startDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = _dateOnly(picked);
      } else {
        _endDate = _dateOnly(picked);
      }
    });
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
    );
    if (picked != null && mounted) setState(() => _reminderTime = picked);
  }

  String _permissionMessage(
    NotificationPermissionStatus status,
  ) => switch (status) {
    NotificationPermissionStatus.granted => 'Notifications are allowed.',
    NotificationPermissionStatus.denied => 'Notifications are blocked. The reminder is saved; allow notifications in system settings.',
    NotificationPermissionStatus.systemDisabled =>
      'Notifications are turned off in system settings. The reminder is saved.',
    NotificationPermissionStatus.notDetermined =>
      'Notification permission has not been requested.',
    NotificationPermissionStatus.unknown =>
      'Notification permission status is unavailable. The reminder is saved.',
  };

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_frequency == SavingFrequency.weekly && _weekdays.isEmpty) {
      setState(() {});
      return;
    }
    if (_endDate != null && _endDate!.isBefore(_startDate)) {
      setState(() {});
      return;
    }
    if (_isSmartPlan && _endDate == null) {
      setState(() {});
      return;
    }

    if (!_isEditing) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Create this plan?'),
          content: Text(
            _isSmartPlan
                ? 'Create a target plan for ${formatMinorUnits(parseMinorUnits(_targetAmountController.text, _currencyCode)!, _currencyCode)} $_currencyCode across ${_previewDates().length} ${_previewDates().length == 1 ? 'occurrence' : 'occurrences'} (${_formatDate(_previewDates().first)} to ${_formatDate(_previewDates().last)})?'
                : 'Create “${_nameController.text.trim()}” with the selected schedule?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Review'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Create plan'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _isSaving = true);
    var planPersisted = false;
    try {
      final now = DateTime.now();
      ref.invalidate(deviceTimezoneIdProvider);
      final timezoneId = await ref.read(deviceTimezoneIdProvider.future);
      final oldPlan = widget.initialPlan;
      final baseConfig = switch (_frequency) {
        SavingFrequency.daily => {
          'interval': _isSmartPlan ? 1 : int.parse(_intervalController.text),
        },
        SavingFrequency.weekly => {'daysOfWeek': (_weekdays.toList()..sort())},
        SavingFrequency.monthly => {
          'dayOfMonth': int.parse(_dayController.text),
        },
        SavingFrequency.yearly => {
          'month': int.parse(_monthController.text),
          'day': int.parse(_yearDayController.text),
        },
        SavingFrequency.custom => {
          'intervalDays': int.parse(_intervalController.text),
        },
      };
      final targetAmount = _isSmartPlan
          ? parseMinorUnits(_targetAmountController.text, _currencyCode)!
          : null;
      final dates = _isSmartPlan ? _previewDates() : const <DateTime>[];
      final scheduleConfig = _isSmartPlan
          ? {
              ...baseConfig,
              'calculatorMode': 'target',
              'targetAmountMinor': targetAmount,
            }
          : baseConfig;
      final plan = SavingPlan(
        id: oldPlan?.id ?? const Uuid().v4(),
        name: _nameController.text.trim(),
        frequency: _frequency,
        amountMinor: _isSmartPlan
            ? targetAmount! ~/ dates.length
            : parseMinorUnits(_amountController.text, _currencyCode)!,
        currencyCode: _currencyCode,
        startDate: _formatDate(_startDate),
        endDate: _endDate == null ? null : _formatDate(_endDate!),
        scheduleConfig: scheduleConfig,
        timezoneId: timezoneId,
        status: oldPlan?.status ?? SavingPlanStatus.active,
        createdAt: oldPlan?.createdAt ?? now,
        updatedAt: now,
      );

      final repository = ref.read(savingPlanRepositoryProvider);
      if (oldPlan == null) {
        await repository.create(plan, synchronizeNotifications: false);
      } else {
        await repository.update(plan, synchronizeNotifications: false);
      }
      planPersisted = true;
      NotificationPermissionStatus? permissionStatus;
      final storedReminder = _storedReminder;
      if (_reminderEnabled || storedReminder != null) {
        final time =
            '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}';
        permissionStatus = await ref
            .read(reminderConfigurationManagerProvider)
            .save(
              ReminderConfiguration(
                id: storedReminder?.id ?? const Uuid().v4(),
                planId: plan.id,
                enabled: _reminderEnabled,
                daysBefore: _daysBefore,
                reminderTime: time,
                createdAt: storedReminder?.createdAt ?? now.toUtc(),
                updatedAt: now.toUtc(),
              ),
            );
      }
      ref.invalidate(savingPlansProvider);
      ref.invalidate(reminderConfigurationProvider(plan.id));
      if (oldPlan != null && oldPlan.name != plan.name) {
        ref.invalidate(recentSavingActivitiesProvider);
      }
      if (mounted) {
        if (permissionStatus != null &&
            permissionStatus != NotificationPermissionStatus.granted) {
          setState(() {
            _permissionStatus = permissionStatus;
            _saveCompleted = true;
          });
        } else {
          Navigator.of(context).pop();
        }
      }
    } catch (error) {
      if (!mounted) return;
      if (planPersisted) {
        setState(() {
          _saveCompleted = true;
          _reminderLoadError =
              'The Plan was saved, but its Reminder settings could not be saved: $error';
        });
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save the plan: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _frequencyLabel(SavingFrequency frequency) => switch (frequency) {
    SavingFrequency.daily => 'Daily',
    SavingFrequency.weekly => 'Weekly',
    SavingFrequency.monthly => 'Monthly',
    SavingFrequency.yearly => 'Yearly',
    SavingFrequency.custom => 'Custom interval',
  };

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}
