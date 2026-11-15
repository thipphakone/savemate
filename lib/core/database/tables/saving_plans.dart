import 'package:drift/drift.dart';

class SavingPlans extends Table {
  // Primary Key: UUID
  TextColumn get id => text()();

  // Basic information
  TextColumn get name => text()();

  // daily, weekly, monthly, yearly, custom
  TextColumn get frequency => text()();

  // Store monetary value in the smallest currency unit.
  // Example: USD 10.50 = 1050
  IntColumn get amountMinor => integer()();

  // ISO 4217 currency code: LAK, USD, THB, etc.
  TextColumn get currencyCode => text().withLength(min: 3, max: 3)();

  // Date-only values in YYYY-MM-DD format
  TextColumn get startDate => text()();

  TextColumn get endDate => text().nullable()();

  // Additional schedule configuration stored as JSON.
  TextColumn get scheduleConfig => text().nullable()();

  // IANA timezone, e.g. Asia/Vientiane
  TextColumn get timezoneId => text()();

  // active, paused, archived
  TextColumn get status => text().withDefault(const Constant('active'))();

  // Previous non-archived status, retained so archived plans can be restored.
  TextColumn get statusBeforeArchive => text().nullable()();

  // Record timestamps
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
