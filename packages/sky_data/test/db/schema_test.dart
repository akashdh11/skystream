import 'package:drift/native.dart' show NativeDatabase;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

import '../drift/app_database/generated/schema.dart';

// Each version of the schema is frozen in
// drift_schemas/app_database/drift_schema_vN.json, and test/drift/app_database/
// generated/ holds the Dart classes drift_dev made from those files. A change
// to a table, a column, an index or a default in the code fails the snapshot
// test below, and a change of a table's column order fails the column-order
// test. A deliberate change is a schema change: AppDatabase's class doc lists
// its steps.

/// The tables the rest of the app reads and writes by name, as SQLite names
/// them: the snake_case of each table class. The list is written by hand, so
/// that a table dropped or renamed in the code and in a regenerated snapshot
/// at once still fails here.
const _contractTables = [
  'history_entries',
  'episode_progress',
  'episode_watch_overrides',
  'bookmarks',
  'download_titles',
  'download_records',
  'search_history',
  'extension_data',
  'extension_repositories',
  'extension_repository_notes',
  'extension_plugins',
  'extension_failures',
  'tracker_sync',
  'http_cache_entries',
  'import_checkpoints',
  'home_snapshots',
];

void main() {
  test(
    'the schema the code builds matches the snapshot of schemaVersion',
    () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      // Empty, so onCreate builds the schema from the code.
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      // By default the check ignores a table, an index or a trigger that the
      // code has and the snapshot lacks; validateDropped makes them fail too.
      await verifier.migrateAndValidate(
        db,
        db.schemaVersion,
        options: const ValidationOptions(validateDropped: true),
      );
    },
  );

  test('the columns of every table are in the snapshot\'s order', () async {
    // migrateAndValidate compares columns by name, not by position, and the
    // order matters (large_columns_last_test.dart): so compare PRAGMA
    // table_info with the newest snapshot's own file, for a new file and for
    // one upgraded from each older version, where ADD COLUMN puts a column
    // last. The versions are the snapshots', so a bump needs no change here.
    const versions = GeneratedHelper.versions;
    final current = versions.last;
    final verifier = SchemaVerifier(GeneratedHelper());
    Future<Map<String, List<String>>> orders(AppDatabase db) async {
      final tables = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%'",
          )
          .get();
      return {
        for (final table in tables.map((row) => row.read<String>('name')))
          table: [
            for (final column
                in await db.customSelect('PRAGMA table_info($table)').get())
              column.read<String>('name'),
          ],
      };
    }

    final snapshot = AppDatabase(
      (await verifier.schemaAt(current)).newConnection(),
    );
    addTearDown(snapshot.close);
    final expected = await orders(snapshot);

    final created = AppDatabase(NativeDatabase.memory());
    addTearDown(created.close);
    expect(
      created.schemaVersion,
      current,
      reason: "the newest snapshot is this build's schema",
    );
    expect(await orders(created), expected, reason: 'a new file');

    final older = versions.where((version) => version < current).toList();
    expect(older, isNotEmpty, reason: 'there is a version to upgrade from');
    for (final version in older) {
      final upgraded = AppDatabase(await verifier.startAt(version));
      addTearDown(upgraded.close);
      expect(
        await orders(upgraded),
        expected,
        reason: 'a file upgraded from v$version',
      );
    }
  });

  test('every contract table exists', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final rows = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .get();
    final names = [for (final row in rows) row.read<String>('name')];
    expect(names, containsAll(_contractTables));
  });
}
