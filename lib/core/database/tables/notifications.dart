import 'package:drift/drift.dart';

import 'saving_plans.dart';

class Notifications extends Table {
  // Primary Key: UUID
  TextColumn get id => text()();

  // Reference to the parent saving plan
  TextColumn get planId =>
      text().references(SavingPlans, #id, onDelete: KeyAction.restrict)();

  // Reminder time in HH:mm format.
  // Example: 08:00
  TextColumn get reminderTime => text()();

  // Number of days before the scheduled saving date.
  // 0 = remind on the scheduled date.
  // 1 = remind one day before.
  IntColumn get daysBefore => integer().withDefault(const Constant(0))();

  // Whether this reminder is enabled
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  // Record timestamps
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  // Prevent duplicate reminder configurations
  @override
  List<Set<Column>> get uniqueKeys => [
    {planId, reminderTime, daysBefore},
  ];
}
