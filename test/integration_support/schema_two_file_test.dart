// writeSchemaTwoDatabase (plan 3D, Task 3D-9:
// integration_test/support/schema_two_file.dart) on the host: the file the
// upgrade suite, integration_test/home/home_upgrade_test.dart, starts the app
// on (Ruling 3D-21).
// - Its structure is schema 2's exactly: its tables, each table's columns in
//   order, and its index names are those of drift's own snapshot,
//   drift_schema_v2.json, read here from the file, and its user_version is 2.
// - The app's database opens it at 6, every row it wrote kept, its bookmarks
//   made from no address.
//
// Every file is in a temporary folder of the test's own.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase, BookmarkStore;

import '../../integration_test/support/schema_two_file.dart';

/// drift's snapshot of schema 2, the version the file is cut back to.
const _snapshotV2 =
    'packages/sky_data/drift_schemas/app_database/drift_schema_v2.json';

/// A database's structure: each table's columns in order, by the table's
/// name, and its index names, sorted.
typedef _Structure = ({Map<String, List<String>> tables, List<String> indexes});

/// A database file's place in a temporary folder of its own, deleted after
/// the test.
File _file() {
  final folder = Directory.systemTemp.createTempSync('schema_two_file_');
  addTearDown(() => folder.delete(recursive: true));
  return File('${folder.path}/skystream.db');
}

/// The structure drift's snapshot at [path] records: its tables, with their
/// columns in the order it lists them, and its indexes.
_Structure _snapshot(String path) {
  final json =
      jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;
  final tables = <String, List<String>>{};
  final indexes = <String>[];
  for (final entity
      in (json['entities']! as List).cast<Map<String, Object?>>()) {
    final data = entity['data']! as Map<String, Object?>;
    switch (entity['type']) {
      case 'table':
        tables[data['name']! as String] = [
          for (final column
              in (data['columns']! as List).cast<Map<String, Object?>>())
            column['name']! as String,
        ];
      case 'index':
        indexes.add(data['name']! as String);
    }
  }
  return (tables: tables, indexes: indexes..sort());
}

/// The structure of [file] and its `user_version`, read with no migration
/// and no version check, as sky_data's own tests open a file raw. SQLite's
/// own tables and indexes, `sqlite_…`, are left out.
Future<(_Structure, int)> _read(File file) async {
  final db = AppDatabase(NativeDatabase(file, enableMigrations: false));
  try {
    Future<List<String>> names(String type) async => [
      for (final row
          in await db
              .customSelect(
                'SELECT name FROM sqlite_master WHERE type = ? '
                "AND name NOT LIKE 'sqlite_%' ORDER BY name",
                variables: [Variable.withString(type)],
              )
              .get())
        row.read<String>('name'),
    ];
    final tables = {
      for (final table in await names('table'))
        table: [
          for (final column
              in await db.customSelect('PRAGMA table_info($table)').get())
            column.read<String>('name'),
        ],
    };
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    return (
      (tables: tables, indexes: await names('index')),
      version.read<int>('user_version'),
    );
  } finally {
    await db.close();
  }
}

void main() {
  test('writeSchemaTwoDatabase makes a file of schema 2 exactly', () async {
    final file = _file();
    await writeSchemaTwoDatabase(file);

    final want = _snapshot(_snapshotV2);
    expect(want.tables, hasLength(14), reason: "the snapshot's tables");
    expect(want.indexes, hasLength(8), reason: "the snapshot's indexes");
    final (got, version) = await _read(file);
    expect(got.tables, want.tables, reason: 'each column in its place');
    expect(got.indexes, want.indexes);
    expect(version, 2);
  });

  test("the app's database opens it at 7, every row kept", () async {
    final file = _file();
    final wrote = await writeSchemaTwoDatabase(file);

    final db = AppDatabase.open(file);
    addTearDown(db.close);
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 7);

    // The three titles: the provider's film, the add-on's and TMDB's.
    final titles = {
      for (final row in await db.select(db.historyEntries).get())
        row.titleUrl: row,
    };
    expect(wrote.titles, hasLength(3));
    expect(titles.keys, unorderedEquals(wrote.titles));
    expect(wrote.titles.skip(1), ['tt0000003', 'tmdb:movie:1']);
    expect(
      [
        for (final key in wrote.titles)
          (titles[key]!.provider, titles[key]!.source, titles[key]!.addonUrl),
      ],
      [
        ('sample.provider.alpha', null, null),
        ('Sample Add-on', 'addon', 'https://addon.invalid/manifest.json'),
        ('Unknown', 'tmdb', null),
      ],
    );

    // The one episode row, the provider's film's.
    final episodes = await db.select(db.episodeProgress).get();
    expect(wrote.episodes, hasLength(1));
    expect(episodes.map((row) => row.episodeUrl), wrote.episodes);
    expect(episodes.single.titleUrl, wrote.titles.first);

    // The two bookmarks, made from no address: schema 2 kept none. The
    // column is read by its name too, since the store's select reads a
    // column the file lacks as null: so the upgrade added it.
    final bookmarks = await BookmarkStore(db).all();
    expect(wrote.bookmarks, hasLength(2));
    expect(bookmarks.map((b) => b.url), unorderedEquals(wrote.bookmarks));
    expect(bookmarks.map((b) => b.madeFrom), everyElement(isNull));
    final madeFrom = await db
        .customSelect('SELECT made_from FROM bookmarks')
        .get();
    expect(madeFrom.map((row) => row.read<String?>('made_from')), [null, null]);
  });
}
