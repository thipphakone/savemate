import 'package:drift/drift.dart';

import 'saving_plans.dart';

class SavingOccurrences extends Table {
  // Primary Key: UUID
  TextColumn get id => text()();

  // Reference to the parent saving plan
  TextColumn get planId =>
      text().references(SavingPlans, #id, onDelete: KeyAction.restrict)();

  // Format: YYYY-MM-DD
  TextColumn get scheduledDate => text()();

  // Deadline for completing this occurrence
  DateTimeColumn get deadlineAt => dateTime().nullable()();

  // Snapshot of the planned amount
  IntColumn get plannedAmountMinor => integer()();

  // Currency snapshot
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();

  // Record timestamp
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  // Prevent duplicate occurrences for the same plan and date
  @override
  List<Set<Column>> get uniqueKeys => [
    {planId, scheduledDate},
  ];
}
