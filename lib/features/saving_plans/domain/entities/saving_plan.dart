enum SavingFrequency { daily, weekly, monthly, yearly, custom }

enum SavingPlanStatus { active, paused, archived, completed }

class SavingPlan {
  final String id;
  final String name;
  final SavingFrequency frequency;

  // Monetary value in the smallest currency unit.
  final int amountMinor;

  // ISO 4217 currency code.
  final String currencyCode;

  // Date-only values in YYYY-MM-DD format.
  final String startDate;
  final String? endDate;

  // Additional schedule configuration.
  final Map<String, Object?>? scheduleConfig;

  // IANA timezone, e.g. Asia/Vientiane.
  final String timezoneId;

  final SavingPlanStatus status;
  final SavingPlanStatus? statusBeforeArchive;
  final DateTime createdAt;
  final DateTime updatedAt;

  SavingPlan({
    required this.id,
    required this.name,
    required this.frequency,
    required this.amountMinor,
    required this.currencyCode,
    required this.startDate,
    this.endDate,
    Map<String, Object?>? scheduleConfig,
    required this.timezoneId,
    this.status = SavingPlanStatus.active,
    this.statusBeforeArchive,
    required this.createdAt,
    required this.updatedAt,
  }) : scheduleConfig = scheduleConfig == null
           ? null
           : Map.unmodifiable(scheduleConfig);

  bool get isSmartPlan => scheduleConfig?['calculatorMode'] == 'target';

  int? get targetAmountMinor {
    final value = scheduleConfig?['targetAmountMinor'];
    return value is int && value > 0 ? value : null;
  }

  bool hasReachedTarget(int actualSavingsMinor) {
    final target = targetAmountMinor;
    return isSmartPlan && target != null && actualSavingsMinor >= target;
  }
}
