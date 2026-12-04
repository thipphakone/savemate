/// Base class for expected Saving workflow failures.
sealed class SavingException implements Exception {
  final String message;

  const SavingException(this.message);

  @override
  String toString() => message;
}

class InvalidSavingAmountException extends SavingException {
  const InvalidSavingAmountException(int amountMinor)
    : super('Saving amount must be greater than zero: $amountMinor.');
}

class SavingOccurrenceNotFoundException extends SavingException {
  const SavingOccurrenceNotFoundException(String occurrenceId)
    : super('Saving occurrence was not found: $occurrenceId.');
}

class SavingAlreadyExistsException extends SavingException {
  const SavingAlreadyExistsException(String occurrenceId)
    : super('Occurrence already has a Saving: $occurrenceId.');
}

class SavingPlanCompletedException extends SavingException {
  const SavingPlanCompletedException(String planId)
    : super('Saving plan is completed: $planId.');
}

class SavingGoalNotFoundException extends SavingException {
  const SavingGoalNotFoundException(String goalId)
    : super('Saving goal was not found: $goalId.');
}

class SavingGoalCurrencyMismatchException extends SavingException {
  const SavingGoalCurrencyMismatchException({
    required String savingCurrency,
    required String goalCurrency,
  }) : super(
         'Goal currency ($goalCurrency) must match Saving currency ($savingCurrency).',
       );
}

class SavingNotFoundException extends SavingException {
  const SavingNotFoundException(String id)
    : super('Saving record was not found: $id.');
}

class SavingCurrencyMismatchException extends SavingException {
  const SavingCurrencyMismatchException({
    required String savingCurrency,
    required String occurrenceCurrency,
  }) : super(
         'Saving currency ($savingCurrency) must match occurrence currency ($occurrenceCurrency).',
       );
}
