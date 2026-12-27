import 'package:drift/drift.dart' show ApplyInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
// The generated companions, to seed rows faster than the store writes them.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_test/sky_test.dart';

import '../support/held_select.dart';
import '../support/not_warm.dart';
import '../support/open_file.dart';

/// A clock that reads one millisecond later each time it is read, from [first].
DateTime Function() steppingClock([int first = 1000]) {
  var next = first;
  return () => DateTime.fromMillisecondsSinceEpoch(next++);
}

const outboxService = TrackerSyncStore.outboxService;
const outboxKey = TrackerSyncStore.outboxKey;

/// A value pair the tests use: a service and a key.
typedef Pair = (String, String);

/// Writes one row per `(service, key, value, time)`, faster than the store.
Future<void> seed(
  AppDatabase db,
  Iterable<(String, String, String, int)> rows,
) => db.batch((b) {
  b.insertAll(db.trackerSync, [
    for (final (service, key, value, at) in rows)
      TrackerSyncCompanion.insert(
        service: service,
        key: key,
        value: value,
        updatedAtMs: at,
      ),
  ]);
});

/// Every row of the table, by service and key.
Future<Map<Pair, TrackerSyncRow>> rowsOf(AppDatabase db) async => {
  for (final row in await db.select(db.trackerSync).get())
    (row.service, row.key): row,
};

/// Every value in the table, by service and key.
Future<Map<Pair, String>> valuesOf(AppDatabase db) async => {
  for (final MapEntry(:key, :value) in (await rowsOf(db)).entries)
    key: value.value,
};

/// Checks the synchronous view against the database: every row, and each of
/// [probes] whether the database has it or not (a pair the database no longer
/// has must be gone from the view too).
Future<void> expectViewMatches(
  TrackerSyncStore store,
  AppDatabase db,
  Iterable<Pair> probes, {
  String? step,
}) async {
  final values = await valuesOf(db);
  for (final pair in {...values.keys, ...probes}) {
    final (service, key) = pair;
    expect(store.peek(service, key), values[pair], reason: '$step: $pair view');
    expect(
      await store.read(service, key),
      values[pair],
      reason: '$step: $pair read',
    );
  }
}

/// The test's in-memory database and a store over it, made on first use: a
/// test on a database file then opens no second database, which drift's debug
/// build would warn about. The store reads a stepping clock.
AppDatabase? _memory;
TrackerSyncStore? _store;
AppDatabase get db => _memory ??= AppDatabase.memory();
TrackerSyncStore get store =>
    _store ??= TrackerSyncStore(db, clock: steppingClock());

/// Runs [write] on a store whose warm-up has read its rows and is held there,
/// the moment a write that skipped the store's queue would commit between the
/// warm-up's read and its end. The table holds three values: `svc`/`k1`,
/// `svc`/`k2` and `other`/`k1`.
///
/// The write must wait behind the warm-up (the table is as it was seeded while
/// the read is held), and when both are done the table and the view must hold
/// [expected].
Future<void> writeDuringWarm(
  Future<void> Function(TrackerSyncStore store) write, {
  required Map<Pair, String> expected,
}) async {
  final held = HeldSelect('tracker_sync');
  addTearDown(held.release);
  final database = AppDatabase(NativeDatabase.memory().interceptWith(held));
  addTearDown(database.close);
  await seed(database, [
    ('svc', 'k1', 'v1', 1),
    ('svc', 'k2', 'v2', 2),
    ('other', 'k1', 'o1', 3),
  ]);
  final seeded = await valuesOf(database);
  final racing = TrackerSyncStore(database, clock: steppingClock(100));

  held.arm();
  final warming = racing.warm();
  await held.reached;
  expect(racing.isWarm, isFalse);
  final writing = write(racing);
  // A write that skipped the queue would have committed by now.
  await pumpEventQueue();
  expect(
    await valuesOf(database),
    seeded,
    reason: 'the write waits behind the warm-up',
  );

  held.release();
  await warming;
  await writing;
  expect(await valuesOf(database), expected);
  await expectViewMatches(racing, database, [...seeded.keys, ...expected.keys]);
  // Closed here, not only at the end of the test, so that a test which calls
  // this twice never has two databases open, which drift's debug build warns
  // about.
  await database.close();
}

void main() {
  tearDown(() async {
    await _memory?.close();
    _memory = null;
    _store = null;
  });

  test('the outbox string round-trips and null deletes', () async {
    const outbox = '[{"key":"a","op":"markWatched","enqueuedAtMs":1}]';
    expect(await store.read(outboxService, outboxKey), isNull);

    await store.write(outboxService, outboxKey, outbox);
    expect(await store.read(outboxService, outboxKey), outbox);
    expect((await rowsOf(db)).keys, [(outboxService, outboxKey)]);

    await store.write(outboxService, outboxKey, null);
    expect(await store.read(outboxService, outboxKey), isNull);
    expect(await rowsOf(db), isEmpty);

    // Deleting what is not there is no error.
    await store.write(outboxService, outboxKey, null);
    expect(await rowsOf(db), isEmpty);
  });

  test('the outbox is kept under v2\'s key', () async {
    expect(TrackerSyncStore.outboxService, 'outbox');
    expect(TrackerSyncStore.outboxKey, 'tracking_sync_outbox_v1');
  });

  test('a value is kept as it is, and the empty string is a value', () async {
    final values = {
      'empty': '',
      'padded': '  [] \n',
      'multi-line': 'one\ntwo\r\nthree',
      'unicode': 'é 😀 日本語',
      'quotes': '{"a":"it\'s"}',
      'long': 'x' * 100000,
    };
    for (final MapEntry(:key, :value) in values.entries) {
      await store.write('svc', key, value);
    }
    for (final MapEntry(:key, :value) in values.entries) {
      expect(await store.read('svc', key), value, reason: key);
    }
    // Only null deletes: '' stays, and replaces what was there.
    await store.write('svc', 'padded', '');
    expect(await store.read('svc', 'padded'), '');
    expect(await rowsOf(db), hasLength(values.length));
  });

  test('a service and a key together name a value', () async {
    await store.write('a', 'k', 'ak');
    await store.write('b', 'k', 'bk');
    await store.write('a', 'j', 'aj');
    // Neither a joined name nor the case may blur two pairs.
    await store.write('a:b', 'c', 'colon in service');
    await store.write('a', 'b:c', 'colon in key');
    await store.write('A', 'k', 'upper');
    expect(await rowsOf(db), hasLength(6));
    expect(await store.read('a', 'k'), 'ak');
    expect(await store.read('b', 'k'), 'bk');
    expect(await store.read('a', 'j'), 'aj');
    expect(await store.read('a:b', 'c'), 'colon in service');
    expect(await store.read('a', 'b:c'), 'colon in key');
    expect(await store.read('A', 'k'), 'upper');
    expect(await store.read('a', 'zz'), isNull);
    expect(await store.read('zz', 'k'), isNull);

    // A delete takes exactly its pair.
    await store.write('a', 'k', null);
    expect(await store.read('a', 'k'), isNull);
    expect(await store.read('b', 'k'), 'bk', reason: 'same key, other service');
    expect(await store.read('a', 'j'), 'aj', reason: 'same service, other key');
    expect(await store.read('A', 'k'), 'upper');
    expect(await rowsOf(db), hasLength(5));
  });

  test('a write replaces the whole row', () async {
    await store.write('svc', 'k', 'first');
    final first = (await rowsOf(db))[('svc', 'k')]!;
    await store.write('svc', 'k', 'second');
    final rows = await rowsOf(db);
    expect(rows, hasLength(1), reason: 'one row for one pair');
    expect(rows[('svc', 'k')]!.value, 'second');
    expect(rows[('svc', 'k')]!.updatedAtMs, greaterThan(first.updatedAtMs));
  });

  test(
    'each write is stamped with a clock reading taken when it runs',
    () async {
      var reads = 0;
      final timed = TrackerSyncStore(
        db,
        clock: () {
          reads++;
          return DateTime.fromMillisecondsSinceEpoch(1700000000000 + reads);
        },
      );
      expect(reads, 0, reason: 'the clock is not read before a write');
      await timed.write('svc', 'a', 'x');
      await timed.write('svc', 'b', 'y');
      expect(reads, 2);
      final rows = await rowsOf(db);
      expect(rows[('svc', 'a')]!.updatedAtMs, 1700000000001);
      expect(rows[('svc', 'b')]!.updatedAtMs, 1700000000002);

      await timed.write('svc', 'a', 'z');
      expect(
        (await rowsOf(db))[('svc', 'a')]!.updatedAtMs,
        1700000000003,
        reason: 'a rewrite is stamped again',
      );
    },
  );

  test('without a clock the time is the device\'s', () async {
    final before = DateTime.now().millisecondsSinceEpoch;
    await TrackerSyncStore(db).write('svc', 'k', 'v');
    final after = DateTime.now().millisecondsSinceEpoch;
    final at = (await rowsOf(db))[('svc', 'k')]!.updatedAtMs;
    expect(at, inInclusiveRange(before, after));
  });

  test('peeks agree with the database and throw before warm', () async {
    await store.write(outboxService, outboxKey, 'a');
    expect(store.isWarm, isFalse);
    expect(() => store.peek(outboxService, outboxKey), throwsStateError);

    await store.warm();
    expect(store.isWarm, isTrue);
    const probes = [
      ('outbox', 'tracking_sync_outbox_v1'),
      ('outbox', 'other'),
      ('svc', 'k1'),
      ('svc', 'k2'),
      ('other', 'k1'),
    ];
    Future<void> check(String step) =>
        expectViewMatches(store, db, probes, step: step);
    await check('warm');
    expect(store.peek(outboxService, outboxKey), 'a');

    final steps = <String, Future<void> Function()>{
      'overwrite the outbox': () => store.write(outboxService, outboxKey, 'b'),
      'a new key': () => store.write('outbox', 'other', 'o'),
      'a new service': () => store.write('svc', 'k1', 'v1'),
      'the same key in another service': () => store.write('other', 'k1', 'o1'),
      'the empty string': () => store.write('svc', 'k2', ''),
      'delete the outbox': () => store.write(outboxService, outboxKey, null),
      'delete what is not there': () => store.write('svc', 'nothing', null),
      'write after a delete': () => store.write(outboxService, outboxKey, 'c'),
      'delete a pair of two in a service': () => store.write('svc', 'k1', null),
      'overwrite with the empty string': () =>
          store.write(outboxService, outboxKey, ''),
    };
    for (final MapEntry(key: step, value: write) in steps.entries) {
      await write();
      await check(step);
    }
  });

  test('every peek before warm throws an error that names the store', () {
    expect(
      () => store.peek(outboxService, outboxKey),
      throwsNotWarm('TrackerSyncStore'),
    );
  });

  // Plan 6E, Ruling 6E-R2: what a tracker without a mark means.
  test("secretsImported tells v2's import from a new install", () async {
    /// The record the importer leaves for [step].
    Future<void> record(ImportStep step, {String state = 'done'}) => db
        .into(db.importCheckpoints)
        .insertOnConflictUpdate(
          ImportCheckpointsCompanion.insert(
            step: step.name,
            version: 1,
            state: state,
            readCount: 0,
            writtenCount: 0,
            skippedCount: 0,
            prunedCount: 0,
            verified: true,
            updatedAtMs: 1,
            notesJson: '[]',
          ),
        );
    Future<bool> imported() async {
      final launched = TrackerSyncStore(db);
      await launched.warm();
      return launched.secretsImported;
    }

    expect(() => store.secretsImported, throwsNotWarm('TrackerSyncStore'));
    expect(await imported(), isFalse, reason: 'a new install');
    await record(ImportStep.settings);
    expect(await imported(), isFalse, reason: 'an import on its way');
    for (final state in ['reading', 'writing']) {
      await record(ImportStep.secrets, state: state);
      expect(await imported(), isFalse, reason: 'they are still in its box');
    }
    await record(ImportStep.secrets);
    expect(await imported(), isTrue);
  });

  test('a failed warm leaves the view cold, and can be tried again', () async {
    await store.write('svc', 'k', 'v');
    await db.customStatement('ALTER TABLE tracker_sync RENAME TO hidden');
    await expectLater(store.warm(), throwsA(anything));
    expect(store.isWarm, isFalse);
    expect(() => store.peek('svc', 'k'), throwsStateError);

    await db.customStatement('ALTER TABLE hidden RENAME TO tracker_sync');
    await store.warm();
    expect(store.peek('svc', 'k'), 'v');
  });

  test('a write that lands while the warm-up reads is in the view', () async {
    await writeDuringWarm(
      (s) => s.write('svc', 'k1', 'changed'),
      expected: {
        ('svc', 'k1'): 'changed',
        ('svc', 'k2'): 'v2',
        ('other', 'k1'): 'o1',
      },
    );
    await writeDuringWarm(
      (s) => s.write(outboxService, outboxKey, '[]'),
      expected: {
        ('svc', 'k1'): 'v1',
        ('svc', 'k2'): 'v2',
        ('other', 'k1'): 'o1',
        (outboxService, outboxKey): '[]',
      },
    );
  });

  test('a delete that lands while the warm-up reads is in the view', () async {
    await writeDuringWarm(
      (s) => s.write('svc', 'k1', null),
      expected: {('svc', 'k2'): 'v2', ('other', 'k1'): 'o1'},
    );
  });

  test('the view holds the row the database returned, which can differ from the value given', () async {
    // The database keeps text as UTF-8, and a lone surrogate cannot be: it comes
    // back as U+FFFD. So the row returned is not the value given, and a view
    // built from the value would not be what the database holds.
    await store.warm();
    await store.write('svc', 'k', 'a\uD800b');
    expect(await store.read('svc', 'k'), 'a�b');
    expect(store.peek('svc', 'k'), 'a�b');
    await expectViewMatches(store, db, [('svc', 'k')]);
  });

  test('a failed write leaves the view as it was', () async {
    await store.write('svc', 'k', 'kept');
    await store.write('svc', 'j', 'also kept');
    await store.warm();
    final before = await rowsOf(db);
    Future<void> expectUnchanged(String name) async {
      expect(await rowsOf(db), before, reason: '$name: database');
      expect(store.peek('svc', 'k'), 'kept', reason: '$name: view');
      expect(store.peek('svc', 'j'), 'also kept', reason: '$name: view');
      expect(store.peek('svc', 'new'), isNull, reason: '$name: view');
    }

    // From here SQLite refuses every INSERT, which a write over a row is as well.
    await db.customStatement(
      'CREATE TRIGGER refuse_insert BEFORE INSERT ON tracker_sync '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(store.write('svc', 'new', 'x'), throwsA(anything));
    await expectUnchanged('a new pair');
    await expectLater(store.write('svc', 'k', 'x'), throwsA(anything));
    await expectUnchanged('over a row');
    await db.customStatement('DROP TRIGGER refuse_insert');

    // From here SQLite refuses every DELETE.
    await db.customStatement(
      'CREATE TRIGGER refuse_delete BEFORE DELETE ON tracker_sync '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(store.write('svc', 'k', null), throwsA(anything));
    await expectUnchanged('a delete');
    await db.customStatement('DROP TRIGGER refuse_delete');

    // The failures leave the store working.
    await store.write('svc', 'k', null);
    expect(store.peek('svc', 'k'), isNull);
    await store.write('svc', 'new', 'x');
    expect(store.peek('svc', 'new'), 'x');
    await expectViewMatches(store, db, [('svc', 'k'), ('svc', 'new')]);
  });

  test(
    'writing and reading a large outbox keeps the isolate responsive',
    () async {
      final file = openFile('gap.db');
      final writer = TrackerSyncStore(file);
      await writer.warm();
      // A megabyte, ten times what the outbox's 100 entries hold.
      final outbox = '[${'{"key":"movie","op":"markWatched"},' * 30000}{}]';
      expect(outbox.length, greaterThan(1 << 20));

      String? read;
      final gap = await lowestMaxHold(() async {
        await writer.write(outboxService, outboxKey, outbox);
        read = await writer.read(outboxService, outboxKey);
        await TrackerSyncStore(file).warm();
      });
      expect(gap, lessThan(kFrameBudget));
      expect(read, outbox);
      expect(writer.peek(outboxService, outboxKey), outbox);
    },
  );
}
