import 'package:drift/drift.dart';

import 'saving_occurrences.dart';
import 'goals.dart';

class Savings extends Table {
  // Primary Key: UUID
  TextColumn get id => text()();

  // The occurrence this saving belongs to.
  // One occurrence can have at most one saving record.
  TextColumn get occurrenceId =>
      text().references(SavingOccurrences, #id, onDelete: KeyAction.restrict)();

  // Optional goal reference.
  // A saving can exist without belonging to a goal.
  TextColumn get goalId =>
      text().nullable().references(Goals, #id, onDelete: KeyAction.setNull)();

  // Actual amount saved
  IntColumn get amountMinor => integer()();

  // ISO 4217 currency code: LAK, USD, THB, etc.
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();

  // Actual date and time the money was saved
  DateTimeColumn get savedAt => dateTime().withDefault(currentDateAndTime)();

  // Optional note
  TextColumn get note => text().nullable()();

  // Record timestamps
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  // Prevent multiple saving records for one occurrence
  @override
  List<Set<Column>> get uniqueKeys => [
    {occurrenceId},
  ];
}
