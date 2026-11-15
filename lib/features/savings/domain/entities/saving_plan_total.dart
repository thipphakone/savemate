/// Actual Saving totals for a plan and a single currency.
///
/// A plan can have multiple rows if the currency snapshot of its historical
/// occurrences differs from the plan's current currency.
class SavingPlanTotal {
  const SavingPlanTotal({
    required this.planId,
    required this.currencyCode,
    required this.amountMinor,
    required this.savingCount,
  });

  final String planId;
  final String currencyCode;
  final int amountMinor;
  final int savingCount;
}
