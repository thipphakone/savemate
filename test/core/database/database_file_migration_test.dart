import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/core/database/app_database.dart';
import 'package:savemate/core/database/database_file_migration.dart';

void main() {
  late Directory root;
  late Directory documents;
  late Directory applicationSupport;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('savemate-database-migration');
    documents = Directory('${root.path}${Platform.pathSeparator}Documents');
    applicationSupport = Directory(
      '${root.path}${Platform.pathSeparator}Application Support${Platform.pathSeparator}SaveMate',
    );
    await documents.create(recursive: true);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('moves the database and SQLite sidecars without changing bytes', () async {
    const fileNames = [
      'savemate.sqlite',
      'savemate.sqlite-wal',
      'savemate.sqlite-shm',
      'savemate.sqlite-journal',
    ];
    for (var index = 0; index < fileNames.length; index++) {
      await File(
        '${documents.path}${Platform.pathSeparator}${fileNames[index]}',
      ).writeAsBytes([index, index + 1, index + 2]);
    }

    await migrateLegacyDatabaseFiles(
      legacyDirectory: documents,
      destinationDirectory: applicationSupport,
      databaseName: 'savemate.sqlite',
    );

    for (var index = 0; index < fileNames.length; index++) {
      final migrated = File(
        '${applicationSupport.path}${Platform.pathSeparator}${fileNames[index]}',
      );
      expect(await migrated.readAsBytes(), [index, index + 1, index + 2]);
      expect(
        await File(
          '${documents.path}${Platform.pathSeparator}${fileNames[index]}',
        ).exists(),
        isFalse,
      );
    }
  });

  test('a SQLite row remains readable after the database move', () async {
    final legacyPath =
        '${documents.path}${Platform.pathSeparator}savemate.sqlite';
    final legacyDatabase = AppDatabase.forTesting(
      NativeDatabase(File(legacyPath)),
    );
    await legacyDatabase
        .into(legacyDatabase.goals)
        .insert(
          GoalsCompanion.insert(
            id: 'goal-1',
            name: 'Emergency fund',
            targetAmountMinor: 50000,
            currencyCode: 'THB',
          ),
        );
    await legacyDatabase.close();

    await migrateLegacyDatabaseFiles(
      legacyDirectory: documents,
      destinationDirectory: applicationSupport,
      databaseName: 'savemate.sqlite',
    );

    final migratedDatabase = AppDatabase.forTesting(
      NativeDatabase(
        File(
          '${applicationSupport.path}${Platform.pathSeparator}savemate.sqlite',
        ),
      ),
    );
    addTearDown(migratedDatabase.close);
    final goals = await migratedDatabase.select(migratedDatabase.goals).get();
    expect(goals, hasLength(1));
    expect(goals.single.name, 'Emergency fund');
    expect(goals.single.targetAmountMinor, 50000);
  });

  test(
    'fails without deleting either copy when destination conflicts',
    () async {
      await applicationSupport.create(recursive: true);
      final source = File(
        '${documents.path}${Platform.pathSeparator}savemate.sqlite',
      );
      final destination = File(
        '${applicationSupport.path}${Platform.pathSeparator}savemate.sqlite',
      );
      await source.writeAsBytes([1, 2, 3]);
      await destination.writeAsBytes([4, 5, 6]);

      await expectLater(
        migrateLegacyDatabaseFiles(
          legacyDirectory: documents,
          destinationDirectory: applicationSupport,
          databaseName: 'savemate.sqlite',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await source.readAsBytes(), [1, 2, 3]);
      expect(await destination.readAsBytes(), [4, 5, 6]);
    },
  );
}
