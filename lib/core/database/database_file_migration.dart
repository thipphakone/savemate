import 'dart:io';

/// Moves the existing Drift database and its SQLite sidecars into a dedicated
/// directory before the database is opened.
Future<void> migrateLegacyDatabaseFiles({
  required Directory legacyDirectory,
  required Directory destinationDirectory,
  required String databaseName,
}) async {
  final sidecars = [
    '$databaseName-wal',
    '$databaseName-shm',
    '$databaseName-journal',
  ];
  final fileNames = [...sidecars, databaseName];
  final legacyFiles = [
    for (final name in fileNames)
      File('${legacyDirectory.path}${Platform.pathSeparator}$name'),
  ];
  final existingLegacyFiles = <File>[];
  for (final file in legacyFiles) {
    if (await file.exists()) existingLegacyFiles.add(file);
  }
  if (existingLegacyFiles.isEmpty) return;

  final legacyDatabase = File(
    '${legacyDirectory.path}${Platform.pathSeparator}$databaseName',
  );
  if (!await legacyDatabase.exists()) {
    throw FileSystemException(
      'SQLite sidecars exist without the database; migration was stopped to preserve them.',
      legacyDirectory.path,
    );
  }

  await destinationDirectory.create(recursive: true);
  for (final source in existingLegacyFiles) {
    final destination = File(
      '${destinationDirectory.path}${Platform.pathSeparator}${source.uri.pathSegments.last}',
    );
    if (await destination.exists()) {
      throw FileSystemException(
        'Both legacy and destination database files exist; migration was stopped to preserve both.',
        destination.path,
      );
    }
  }

  // Move WAL/journal files before the main database so a retry can finish a
  // partially completed migration without opening an incomplete database.
  for (final source in existingLegacyFiles) {
    await source.rename(
      '${destinationDirectory.path}${Platform.pathSeparator}${source.uri.pathSegments.last}',
    );
  }
}
