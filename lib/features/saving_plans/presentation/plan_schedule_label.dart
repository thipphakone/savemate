import '../domain/entities/saving_plan.dart';

String formatPlanSchedule(SavingPlan plan) {
  final config = plan.scheduleConfig ?? const <String, Object?>{};
  switch (plan.frequency) {
    case SavingFrequency.daily:
      final interval = (config['interval'] as int?) ?? 1;
      return interval == 1 ? 'Daily' : 'Every $interval days';
    case SavingFrequency.custom:
      final interval = (config['intervalDays'] as int?) ?? 2;
      return 'Every $interval days';
    case SavingFrequency.weekly:
      const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      final days = config['daysOfWeek'];
      if (days is! List) return 'Weekly';
      final labels = days
          .whereType<int>()
          .where((day) => day >= 1 && day <= weekdays.length)
          .map((day) => weekdays[day - 1])
          .join(', ');
      return labels.isEmpty ? 'Weekly' : 'Weekly · $labels';
    case SavingFrequency.monthly:
      return 'Monthly · day ${(config['dayOfMonth'] as int?) ?? 1}';
    case SavingFrequency.yearly:
      return 'Yearly · ${(config['month'] as int?) ?? 1}/${(config['day'] as int?) ?? 1}';
  }
}
