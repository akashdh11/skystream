import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        DatabaseConnectionUser,
        LazyDatabase,
        Migrator,
        OpeningDetails,
        QueryExecutor,
        QueryExecutorUser,
        QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';

import '../drift/app_database/generated/schema_v1.dart' as v1;
import '../drift/app_database/generated/schema_v2.dart' as v2;
import '../drift/app_database/generated/schema_v3.dart' as v3;
import '../drift/app_database/generated/schema_v4.dart' as v4;
import '../drift/app_database/generated/schema_v5.dart' as v5;

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sky_data_db_');
  });
  tearDown(() {
    tmp.deleteSync(recursive: true);
  });

  /// Opens [file] the way the app does, on a background isolate, and closes it
  /// when the test ends, so no isolate outlives its test. The teardown added
  /// here runs before the one that deletes [tmp].
  AppDatabase open(File file) {
    final db = AppDatabase.open(file);
    addTearDown(db.close);
    return db;
  }

  test(
    'opens on a background isolate, in WAL mode, with foreign keys on',
    () async {
      final file = File(p.join(tmp.path, kDatabaseFileName));
      final db = open(file);
      final mode = await db.customSelect('PRAGMA journal_mode').getSingle();
      expect(mode.read<String>('journal_mode'), 'wal');
      final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
      expect(fk.read<int>('foreign_keys'), 1);
      expect(db.schemaVersion, 7);
      expect(file.existsSync(), isTrue);
    },
  );

  test(
    'a new file vacuums incrementally, and keeps its WAL to 4 MiB',
    () async {
      final file = File(p.join(tmp.path, kDatabaseFileName));
      for (var opening = 1; opening <= 2; opening++) {
        final db = open(file);
        // 2 is INCREMENTAL. SQLite takes it only before the first table is
        // made, so the file keeps what it was made with.
        final vacuum = await db.customSelect('PRAGMA auto_vacuum').getSingle();
        expect(vacuum.read<int>('auto_vacuum'), 2, reason: 'opening $opening');
        // The limit is the connection's: each open sets it.
        final limit = await db
            .customSelect('PRAGMA journal_size_limit')
            .getSingle();
        expect(
          limit.read<int>('journal_size_limit'),
          4194304,
          reason: 'opening $opening',
        );
        // 2 is FAST. It is the connection's too.
        final wipes = await db.customSelect('PRAGMA secure_delete').getSingle();
        expect(wipes.read<int>('secure_delete'), 2, reason: 'opening $opening');
        await db.close();
      }
    },
  );

  test(
    'what was replaced is not in the file any more, nor in the WAL',
    () async {
      final file = File(p.join(tmp.path, kDatabaseFileName));
      final store = ExtensionDataStore(open(file));
      // Some take pages of their own, which are freed as a whole.
      String before(int i) =>
          'before-$i-${'x' * (i % 90 + (i % 7 == 0 ? 6000 : 0))}-';
      for (var i = 0; i < 200; i++) {
        await store.set('k$i', before(i));
      }
      for (var i = 0; i < 200; i++) {
        await store.change(
          'k$i',
          (_) => i % 5 == 0 ? null : 'after-$i-${'y' * (i * 7 % 150)}-',
          wipes: true,
        );
      }
      await store.dropReplaced();

      final disk = [
        for (final path in [file.path, '${file.path}-wal'])
          if (File(path).existsSync())
            latin1.decode(File(path).readAsBytesSync()),
      ].join();
      expect(disk, contains('after-7-'), reason: 'the file is looked through');
      expect([
        for (var i = 0; i < 200; i++)
          if (disk.contains('before-$i-')) i,
      ], isEmpty);
    },
  );

  test(
    'a small write after a large transaction cuts the WAL back to 4 MiB',
    () async {
      final file = File(p.join(tmp.path, kDatabaseFileName));
      final wal = File('${file.path}-wal');
      final db = open(file);

      // About 30 MiB in one transaction: the WAL grows to hold it all.
      final value = 'x' * (256 * 1024);
      await db.transaction(() async {
        for (var i = 0; i < 120; i++) {
          await db.customStatement(
            'INSERT INTO extension_data (key, owner, updated_at_ms, value) '
            'VALUES (?, ?, ?, ?)',
            ['k$i', 'o', i, value],
          );
        }
      });
      expect(wal.lengthSync(), greaterThan(4194304));

      // Its commit checkpointed it, so the next write starts the WAL over, and
      // cuts the file back to the limit.
      await db.customStatement(
        'INSERT INTO search_history (folded, query, used_at_ms) '
        'VALUES (?, ?, ?)',
        ['q', 'q', 1],
      );
      expect(wal.lengthSync(), lessThanOrEqualTo(4194304));
    },
  );

  test('a long statement does not block the calling isolate', () async {
    final db = open(File(p.join(tmp.path, 'gap.db')));
    // Opens the isolate first, so the measured work is the statement alone.
    await db.customStatement('CREATE TABLE t(x INTEGER)');
    final gap = await lowestMaxHold(
      () => db.customStatement(
        'WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c '
        'WHERE x < 300000) INSERT INTO t SELECT x FROM c',
      ),
    );
    expect(gap, lessThan(kFrameBudget));
  });

  test('a reopened file keeps its rows', () async {
    final file = File(p.join(tmp.path, kDatabaseFileName));
    final first = open(file);
    await first.customStatement('CREATE TABLE t(x INTEGER)');
    await first.customStatement('INSERT INTO t(x) VALUES (3), (1), (2)');
    await first.close();

    final second = open(file);
    final rows = await second.customSelect('SELECT x FROM t ORDER BY x').get();
    expect(rows.map((row) => row.read<int>('x')), [1, 2, 3]);
    // Foreign keys are a per-connection setting: the second open turns them on
    // again.
    final fk = await second.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.read<int>('foreign_keys'), 1);
  });

  test('lowestMaxHold sees a stall on the calling isolate', () async {
    // A synchronous 40 ms busy loop on this isolate fails every attempt.
    final gap = await lowestMaxHold(() async {
      final start = threadClock().used;
      while ((threadClock().used - start).inMilliseconds < 40) {}
    });
    expect(gap, greaterThanOrEqualTo(const Duration(milliseconds: 30)));
  });

  test('the in-memory variant opens with foreign keys on', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.read<int>('foreign_keys'), 1);
    expect(db.schemaVersion, 7);
  });

  test('onUpgrade refuses with an UnsupportedError naming both versions', () {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    expect(
      () => db.migration.onUpgrade(Migrator(db), 8, 7),
      throwsA(
        isA<UnsupportedError>().having(
          (error) => error.message,
          'message',
          allOf(contains('version 8'), contains('is at 7')),
        ),
      ),
    );
  });

  test('a file written by a newer schema is refused, and keeps its version and rows', () async {
    final file = File(p.join(tmp.path, kDatabaseFileName));
    final newer = open(file);
    await newer.customStatement('CREATE TABLE t(x INTEGER)');
    await newer.customStatement('INSERT INTO t(x) VALUES (7)');
    await newer.customStatement('PRAGMA user_version = 8');
    await newer.close();

    // drift hands a downgrade to onUpgrade, so the open fails, and every
    // statement after it fails the same way. Through the background isolate
    // the refusal is a DriftRemoteException that carries its text, and the app
    // tells it from other failures by that text (1G Ruling 24).
    final refused = open(file);
    for (var statement = 0; statement < 2; statement++) {
      await expectLater(
        refused.customSelect('SELECT x FROM t').get(),
        throwsA(
          allOf(
            predicate<Object>(
              (error) => error.toString().contains('schema version 8'),
              'names the version of the file',
            ),
            predicate<Object>(
              AppDatabase.isNewerSchemaRefusal,
              'is the refusal of a file a newer build wrote',
            ),
          ),
        ),
      );
    }
    await refused.close();

    // Read with the version check off: the version and the row are untouched.
    final raw = AppDatabase(NativeDatabase(file, enableMigrations: false));
    addTearDown(raw.close);
    final version = await raw.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 8);
    final rows = await raw.customSelect('SELECT x FROM t').get();
    expect(rows.map((row) => row.read<int>('x')), [7]);
  });

  // Ruling 2C-18. drift runs onUpgrade outside any transaction. Without one of
  // its own, each ADD COLUMN of a step would commit by itself, and a step that
  // failed part-way would leave its first columns on a file still at the old
  // version, where every later open fails on a duplicate column.
  test('an upgrade that fails part-way leaves the file wholly at its old '
      'version, and the next open upgrades it', () async {
    final file = File(p.join(tmp.path, kDatabaseFileName));
    // A file at version 1, as a build at version 1 made it, with a row. It has
    // `extension_plugins.name` already, added by hand: the step from 1 to 2
    // adds the five columns of extension_repositories, then fails on that one.
    final old = v1.DatabaseAtV1(NativeDatabase(file));
    await old.customStatement(
      'INSERT INTO extension_repositories (system, url, kind, state, '
      "added_at_ms) VALUES ('skystream', 'https://repo.test/index.json', "
      "'repository', 'active', 1)",
    );
    await old.customStatement(
      'ALTER TABLE extension_plugins ADD COLUMN name TEXT',
    );
    final atVersion1 = await _columns(old);
    await old.close();

    final failed = open(file);
    await expectLater(
      failed.customSelect('SELECT 1').get(),
      throwsA(
        predicate<Object>(
          (error) => '$error'.contains('duplicate column name'),
          'fails on the column that was there already',
        ),
      ),
    );
    await failed.close();

    // Nothing of the step stayed: every table is as it was, at version 1.
    await _raw(file, (db) async {
      expect(await _userVersion(db), 1);
      expect(await _columns(db), atVersion1);
    });
    // So a build at version 1 still opens it, and reads its row.
    final stillOld = v1.DatabaseAtV1(NativeDatabase(file));
    final kept = await stillOld.select(stillOld.extensionRepositories).get();
    expect(kept.map((row) => row.url), ['https://repo.test/index.json']);
    await stillOld.close();

    // Once the cause is gone, the next open upgrades the file to this build's
    // version, with its row.
    await _raw(
      file,
      (db) =>
          db.customStatement('ALTER TABLE extension_plugins DROP COLUMN name'),
    );
    final upgraded = open(file);
    expect(await _userVersion(upgraded), upgraded.schemaVersion);
    final created = AppDatabase.memory();
    addTearDown(created.close);
    expect(await _columns(upgraded), await _columns(created));
    final row = await upgraded
        .customSelect(
          'SELECT url, position, enabled FROM extension_repositories',
        )
        .getSingle();
    expect(row.data, {
      'url': 'https://repo.test/index.json',
      'position': 0,
      'enabled': 1,
    });
  });

  // Ruling 3D-3 (M2 of plan 3D's pre-flight). The step from 2 to 3 makes the
  // snapshots' table, adds the bookmarks' column, then makes that column's
  // index. An index of that name made by hand fails the third statement, after
  // the table and the column were made, so both must go back with it.
  test('an upgrade from 2 that fails part-way leaves the file wholly at 2, '
      'and the next open upgrades it', () async {
    final file = File(p.join(tmp.path, kDatabaseFileName));
    // A file at version 2, as a build at version 2 made it, with a bookmark
    // and an index named `bookmarks_made_from`, made by hand on another column.
    final old = v2.DatabaseAtV2(NativeDatabase(file));
    await old.customStatement(
      'INSERT INTO bookmarks (url, legacy_key, title, poster_url, '
      "content_type, added_at_ms) VALUES ('https://site.test/details/1', "
      "'https://site.test/details/1', 'One', '', 'movie', 1)",
    );
    await old.customStatement(
      'CREATE INDEX bookmarks_made_from ON bookmarks (title)',
    );
    final atVersion2 = await _columns(old);
    final indexesAtVersion2 = await _indexes(old);
    await old.close();

    final failed = open(file);
    await expectLater(
      failed.customSelect('SELECT 1').get(),
      throwsA(
        predicate<Object>(
          (error) =>
              '$error'.contains('index bookmarks_made_from already exists'),
          'fails on the index that was there already',
        ),
      ),
    );
    await failed.close();

    // Nothing of the step stayed: no table, no column, the indexes as they
    // were, at version 2, and the bookmark is there.
    await _raw(file, (db) async {
      expect(await _userVersion(db), 2);
      final columns = await _columns(db);
      expect(columns.keys, isNot(contains('home_snapshots')));
      expect(columns['bookmarks'], isNot(contains('made_from')));
      expect(columns, atVersion2);
      expect(await _indexes(db), indexesAtVersion2);
      final rows = await db.customSelect('SELECT url FROM bookmarks').get();
      expect(rows.map((row) => row.read<String>('url')), [
        'https://site.test/details/1',
      ]);
    });

    // Once the cause is gone, the next open upgrades the file to this build's
    // version: its tables, columns and indexes are a new file's, and the
    // bookmark is kept, made from no address.
    await _raw(
      file,
      (db) => db.customStatement('DROP INDEX bookmarks_made_from'),
    );
    final upgraded = open(file);
    expect(await _userVersion(upgraded), upgraded.schemaVersion);
    final created = AppDatabase.memory();
    addTearDown(created.close);
    expect(await _columns(upgraded), await _columns(created));
    expect(await _indexes(upgraded), await _indexes(created));
    final row = await upgraded
        .customSelect('SELECT url, title, made_from FROM bookmarks')
        .getSingle();
    expect(row.data, {
      'url': 'https://site.test/details/1',
      'title': 'One',
      'made_from': null,
    });
  });

  // Review 7A, C1. What a first start leaves that is killed in the creation, or
  // that finds no more room: before each statement of it in turn.
  group('a creation that is cut off before any of its statements', () {
    AppDatabase over(File file, void Function(int statement) before) =>
        AppDatabase(
          NativeDatabase(
            file,
            setup: (raw) => raw.execute('PRAGMA journal_mode = WAL'),
          ).interceptWith(_BeforeEach(before)),
        );

    Future<void> isWhole(File file, String reason) async {
      final db = open(file);
      final created = AppDatabase.memory();
      expect(await _userVersion(db), db.schemaVersion, reason: reason);
      expect(await _columns(db), await _columns(created), reason: reason);
      expect(await _indexes(db), await _indexes(created), reason: reason);
      await created.close();
      await db.close();
    }

    test('by a kill, is begun anew at the next open', () async {
      final file = File(p.join(tmp.path, kDatabaseFileName));
      var statements = 0;
      File killedAt(int i) => File(p.join(tmp.path, 'killed-$i.db'));
      final db = over(file, (i) {
        statements = i;
        // What a kill leaves is what is on the disk now.
        file.copySync(killedAt(i).path);
        final log = File('${file.path}-wal');
        if (log.existsSync()) log.copySync('${killedAt(i).path}-wal');
      });
      await db.customSelect('SELECT 1').get();
      await db.close();
      expect(statements, greaterThan(25));
      for (var i = 1; i <= statements; i++) {
        await isWhole(killedAt(i), 'killed before statement $i');
      }
    });

    test('by an error, too', () async {
      for (var i = 1; i <= 28; i++) {
        final file = File(p.join(tmp.path, 'full-$i.db'));
        final db = over(file, (statement) {
          if (statement == i) throw StateError('no room');
        });
        await expectLater(
          db.customSelect('SELECT 1').get(),
          throwsA(isStateError),
        );
        await db.close();
        await isWhole(file, 'an error in statement $i');
      }
    });
  });

  // Plan 5A. The step from 3 to 4 adds its columns, says where the bookmarks
  // came from, then makes two indexes. An index of the second one's name, made
  // by hand, fails its last statement: everything before it must go back, the
  // rewritten rows too.
  test('an upgrade from 3 that is cut off at its last statement leaves the '
      'file wholly at 3, and the next open upgrades it', () async {
    final file = File(p.join(tmp.path, kDatabaseFileName));
    final old = v3.DatabaseAtV3(NativeDatabase(file));
    await old.customStatement(
      'INSERT INTO bookmarks (url, legacy_key, title, poster_url, '
      "content_type, added_at_ms, made_from) VALUES ('tmdb:movie:42', "
      "'tmdb:movie:42', 'One', '', 'movie', 1, 'tmdb:movie:42')",
    );
    await old.customStatement(
      'INSERT INTO download_records (task_id, title_url, item_hash, '
      "created_at_ms) VALUES ('task-1', 'https://site.test/1', 'hash', 7)",
    );
    await old.customStatement(
      'CREATE INDEX download_records_unfinished ON bookmarks (title)',
    );
    final atVersion3 = await _columns(old);
    final indexesAtVersion3 = await _indexes(old);
    await old.close();

    final failed = open(file);
    await expectLater(
      failed.customSelect('SELECT 1').get(),
      throwsA(
        predicate<Object>(
          (error) => '$error'.contains(
            'index download_records_unfinished already exists',
          ),
          'fails on the index that was there already',
        ),
      ),
    );
    await failed.close();

    await _raw(file, (db) async {
      expect(await _userVersion(db), 3);
      expect(await _columns(db), atVersion3);
      expect(await _indexes(db), indexesAtVersion3);
    });

    await _raw(
      file,
      (db) => db.customStatement('DROP INDEX download_records_unfinished'),
    );
    final upgraded = open(file);
    expect(await _userVersion(upgraded), upgraded.schemaVersion);
    final created = AppDatabase.memory();
    addTearDown(created.close);
    expect(await _columns(upgraded), await _columns(created));
    expect(await _indexes(upgraded), await _indexes(created));
    final bookmark = await upgraded
        .customSelect('SELECT title, made_from, source FROM bookmarks')
        .getSingle();
    expect(bookmark.data, {
      'title': 'One',
      'made_from': 'tmdb:movie:42',
      'source': 'tmdb',
    });
    final download = await upgraded
        .customSelect('SELECT task_id, phase, removing FROM download_records')
        .getSingle();
    expect(download.data, {'task_id': 'task-1', 'phase': null, 'removing': 0});
  });

  // Plan 6D. The step from 4 to 5 makes one table. An index of that name, made
  // by hand, fails it: the file stays at the version it had, and so does one
  // from version 3, whose step to 4 went through a moment before.
  for (final (from, open3or4) in [
    (3, v3.DatabaseAtV3.new),
    (4, v4.DatabaseAtV4.new),
  ]) {
    test('an upgrade from $from that is cut off in the step to 5 leaves the '
        'file wholly at $from, and the next open upgrades it', () async {
      final file = File(p.join(tmp.path, kDatabaseFileName));
      final old = open3or4(NativeDatabase(file));
      await old.customStatement(
        'INSERT INTO extension_repositories (system, url, kind, state, '
        "added_at_ms, listing_json) VALUES ('nuvio', 'https://repo.test/m', "
        "'repository', 'active', 7, '{}')",
      );
      await old.customStatement(
        'CREATE INDEX extension_repository_notes ON bookmarks (title)',
      );
      final columnsBefore = await _columns(old);
      final indexesBefore = await _indexes(old);
      await old.close();

      final failed = open(file);
      await expectLater(
        failed.customSelect('SELECT 1').get(),
        throwsA(
          predicate<Object>(
            (error) => '$error'.contains('extension_repository_notes'),
            'fails on the name that was taken',
          ),
        ),
      );
      await failed.close();

      await _raw(file, (db) async {
        expect(await _userVersion(db), from);
        expect(await _columns(db), columnsBefore);
        expect(await _indexes(db), indexesBefore);
      });

      await _raw(
        file,
        (db) => db.customStatement('DROP INDEX extension_repository_notes'),
      );
      final upgraded = open(file);
      expect(await _userVersion(upgraded), upgraded.schemaVersion);
      final created = AppDatabase.memory();
      addTearDown(created.close);
      expect(await _columns(upgraded), await _columns(created));
      expect(await _indexes(upgraded), await _indexes(created));
      final repository = await upgraded
          .customSelect('SELECT url, listing_json FROM extension_repositories')
          .getSingle();
      expect(repository.data, {
        'url': 'https://repo.test/m',
        'listing_json': '{}',
      });
      final notes = await upgraded
          .customSelect('SELECT * FROM extension_repository_notes')
          .get();
      expect(notes, isEmpty);
    });
  }

  // Batch 1, part 0. What every early 3.0 leaves is a file at schema 5, and the
  // steps to 6 and 7 are the first thing an update does to it.
  group('an upgrade from 5 that is cut off before any of its statements leaves '
      'the file wholly at 5, and the next open upgrades it with every row', () {
    late File early;
    late Map<String, Object?> rows;
    late Map<String, String> columns;

    /// The rows of every table that version 5 has, by the columns that it has.
    Future<Map<String, Object?>> rowsOf(DatabaseConnectionUser db) async => {
      for (final name in rows.isEmpty ? (await _columns(db)).keys : rows.keys)
        name: [
          for (final row
              in await db
                  .customSelect('SELECT ${columns[name] ?? '*'} FROM "$name"')
                  .get())
            row.data,
        ],
    };

    setUp(() async {
      columns = {};
      early = File(p.join(tmp.path, 'early.db'));
      final old = v5.DatabaseAtV5(NativeDatabase(early));
      for (final name in (await _columns(old)).keys) {
        final has = await old.customSelect('PRAGMA table_info("$name")').get();
        columns[name] = [
          for (final column in has) '"${column.read<String>('name')}"',
        ].join(', ');
        for (var i = 1; i <= 3; i++) {
          final values = [
            for (final column in has)
              column.read<String>('type').toUpperCase() == 'TEXT'
                  ? "'row $i'"
                  : '1',
          ];
          await old.customStatement(
            'INSERT INTO "$name" VALUES (${values.join(', ')})',
          );
        }
      }
      rows = {};
      rows = await rowsOf(old);
      await old.close();
      expect(rows.values.map((it) => (it! as List).length).toSet(), {3});
    });

    AppDatabase over(File file, void Function(int statement) before) =>
        AppDatabase(
          NativeDatabase(
            file,
            setup: (raw) => raw.execute('PRAGMA journal_mode = WAL'),
          ).interceptWith(_BeforeEach(before)),
        );

    Future<void> goesOn(File file, String reason) async {
      await _raw(file, (db) async {
        expect(await _userVersion(db), 5, reason: reason);
        expect((await _columns(db)).keys, rows.keys, reason: reason);
        expect(await rowsOf(db), rows, reason: reason);
      });
      final db = open(file);
      final created = AppDatabase.memory();
      expect(await _userVersion(db), db.schemaVersion, reason: reason);
      expect(await _columns(db), await _columns(created), reason: reason);
      expect(await _indexes(db), await _indexes(created), reason: reason);
      expect(await rowsOf(db), rows, reason: reason);
      await created.close();
      await db.close();
    }

    test('by a kill', () async {
      final file = File(p.join(tmp.path, kDatabaseFileName));
      early.copySync(file.path);
      var statements = 0;
      File killedAt(int i) => File(p.join(tmp.path, 'killed-$i.db'));
      final db = over(file, (i) {
        statements = i;
        file.copySync(killedAt(i).path);
        final log = File('${file.path}-wal');
        if (log.existsSync()) log.copySync('${killedAt(i).path}-wal');
      });
      await db.customSelect('SELECT 1').get();
      expect(await rowsOf(db), rows);
      await db.close();
      // Four tables, an index, two columns, and the version: by drift after each
      // step, and by the app.
      expect(statements, greaterThanOrEqualTo(10));
      var cut = 0;
      for (var i = 1; i <= statements; i++) {
        // What comes after the step finds it done.
        var isDone = false;
        await _raw(
          killedAt(i),
          (db) async => isDone = await _userVersion(db) == db.schemaVersion,
        );
        if (isDone) continue;
        cut++;
        await goesOn(killedAt(i), 'killed before statement $i');
      }
      expect(cut, greaterThanOrEqualTo(10));
    });

    test('by an error, too', () async {
      for (var i = 1; i <= 10; i++) {
        final file = File(p.join(tmp.path, 'full-$i.db'));
        early.copySync(file.path);
        // A full disk stays full: drift goes on when the version it sets
        // itself, the sixth statement and the ninth, fails.
        final db = over(file, (statement) {
          if (statement >= i) throw StateError('no room');
        });
        await expectLater(
          db.customSelect('SELECT 1').get(),
          throwsA(isStateError),
          reason: 'an error in statement $i',
        );
        await db.close();
        await goesOn(file, 'an error in statement $i');
      }
    });
  });

  test(
    'isNewerSchemaRefusal tells the newer-build refusal from other failures',
    () {
      expect(AppDatabase.isNewerSchemaRefusal(StateError('disk')), isFalse);
      expect(
        AppDatabase.isNewerSchemaRefusal(UnsupportedError('no migration')),
        isFalse,
        reason: 'only the refusal names both versions and no migration between',
      );
      final db = AppDatabase.memory();
      addTearDown(db.close);
      Object? refusal;
      try {
        db.migration.onUpgrade(Migrator(db), 8, 7);
      } on Object catch (error) {
        refusal = error;
      }
      expect(refusal, isA<UnsupportedError>());
      expect(AppDatabase.isNewerSchemaRefusal(refusal!), isTrue);
    },
  );

  // Plan 1G's final wave, W3's D2: the app's Retry after a failed open closes
  // the database, and then its provider lets it go, which closes it again.
  test('a second close is the first one, and closes nothing more', () async {
    final connection = _CountingClose(NativeDatabase.memory());
    final db = AppDatabase(connection);
    await db.customSelect('SELECT 1').get(); // opened
    final first = db.close();
    expect(identical(db.close(), first), isTrue);
    await first;
    await db.close();
    expect(connection.closes, 1);
  });
}

/// Tells [before] of each statement without rows, by its number, before it
/// runs.
class _BeforeEach extends QueryInterceptor {
  _BeforeEach(this.before);

  final void Function(int statement) before;
  int _count = 0;

  // The creation runs on what the opening hands on, so it is heard there.
  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) =>
      super.ensureOpen(executor, _Hearing(user, this));

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    before(++_count);
    return super.runCustom(executor, statement, args);
  }
}

/// [_user], whose work as the database opens goes through [_through].
class _Hearing implements QueryExecutorUser {
  _Hearing(this._user, this._through);

  final QueryExecutorUser _user;
  final QueryInterceptor _through;

  @override
  int get schemaVersion => _user.schemaVersion;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) =>
      _user.beforeOpen(executor.interceptWith(_through), details);
}

/// Every table of [db], with its columns in their order.
Future<Map<String, List<String>>> _columns(DatabaseConnectionUser db) async {
  final tables = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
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

/// Every index of [db] by name, with the statement that made it: null for the
/// ones SQLite makes itself, for a primary key.
Future<Map<String, String?>> _indexes(DatabaseConnectionUser db) async {
  final rows = await db
      .customSelect(
        "SELECT name, sql FROM sqlite_master WHERE type = 'index' "
        'ORDER BY name',
      )
      .get();
  return {
    for (final row in rows) row.read<String>('name'): row.read<String?>('sql'),
  };
}

Future<int> _userVersion(DatabaseConnectionUser db) async =>
    (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
      'user_version',
    );

/// Runs [body] on [file], opened with no migration and no version check, and
/// closes it.
Future<void> _raw(File file, Future<void> Function(AppDatabase db) body) async {
  final db = AppDatabase(NativeDatabase(file, enableMigrations: false));
  try {
    await body(db);
  } finally {
    await db.close();
  }
}

/// A connection that counts its closes.
class _CountingClose extends LazyDatabase {
  _CountingClose(QueryExecutor executor) : super(() => executor);

  int closes = 0;

  @override
  Future<void> close() {
    closes++;
    return super.close();
  }
}
