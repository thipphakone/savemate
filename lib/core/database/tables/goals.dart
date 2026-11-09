import 'package:drift/drift.dart';

class Goals extends Table {
  // Primary Key: UUID
  TextColumn get id => text()();

  // Goal information
  TextColumn get name => text()();

  // Target amount stored in the smallest currency unit
  IntColumn get targetAmountMinor => integer()();

  // ISO 4217 currency code: LAK, USD, THB, etc.
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();

  // Optional target date (YYYY-MM-DD)
  TextColumn get targetDate => text().nullable()();

  // active, archived
  TextColumn get status => text().withDefault(const Constant('active'))();

  // Record timestamps
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
