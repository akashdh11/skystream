import 'package:drift/drift.dart' show QueryRow;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

// SQLite keeps a row's columns in the order they are declared, and a value of
// more than about 4 KiB continues on overflow pages. A column declared after a
// large one can then only be reached by following those pages: with a 1 MiB
// body ahead of them, a scan that wants only a time reads the whole body. So a
// table that holds a large column declares it last.

/// The columns of [table] as the database has them, in order, as
/// `PRAGMA table_info` lists them.
Future<List<QueryRow>> columnsOf(AppDatabase db, String table) =>
    db.customSelect('PRAGMA table_info($table)').get();

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.memory());
  tearDown(() => db.close());

  /// The large column of each table that has one.
  const largeColumns = {
    'http_cache_entries': 'body',
    'download_titles': 'episodes_json',
    'download_records': 'link_json',
    'extension_data': 'value',
    'tracker_sync': 'value',
    'import_checkpoints': 'notes_json',
    'extension_repositories': 'listing_json',
    'extension_repository_notes': 'seen_json',
    'extension_plugins': 'details_json',
    'home_snapshots': 'body',
  };
  for (final MapEntry(key: table, value: column) in largeColumns.entries) {
    test('$table declares $column, which can be large, last', () async {
      final names = [
        for (final row in await columnsOf(db, table)) row.read<String>('name'),
      ];
      expect(names, contains(column));
      expect(names.last, column, reason: 'the columns are $names');
    });
  }

  test('no table declares a column after a blob', () async {
    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    final blobs = <String>[];
    for (final table in tables.map((row) => row.read<String>('name'))) {
      final columns = await columnsOf(db, table);
      for (var i = 0; i < columns.length; i++) {
        if (columns[i].read<String>('type').toUpperCase() != 'BLOB') continue;
        final name = columns[i].read<String>('name');
        blobs.add('$table.$name');
        expect(
          i,
          columns.length - 1,
          reason: '$table.$name is a blob, so it comes last',
        );
      }
    }
    expect(blobs, contains('http_cache_entries.body'));
  });
}
