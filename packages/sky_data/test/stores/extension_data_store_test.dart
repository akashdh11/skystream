import 'dart:async';

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        QueryExecutor,
        QueryInterceptor,
        TableUpdateQuery,
        Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
// The generated companions, to seed rows faster than the store writes them.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_data/src/import/row_mappers.dart' show mapExtensionData;
import 'package:sky_data/src/stores/extension_data_store.dart'
    show extensionDataRow;
import 'package:sky_test/sky_test.dart';

import '../support/held_select.dart';
import '../support/not_warm.dart';
import '../support/open_file.dart';
import '../support/select_log.dart';
import '../support/stepping_clock.dart';

/// Writes one row per `(key, value, time)`, faster than the store does, each
/// with the owner the store would give its key.
Future<void> seed(AppDatabase db, Iterable<(String, String, int)> rows) =>
    db.batch((b) {
      b.insertAll(db.extensionData, [
        for (final (key, value, at) in rows)
          ExtensionDataCompanion.insert(
            key: key,
            owner: Value(ExtensionDataStore.ownerOf(key)),
            value: value,
            updatedAtMs: at,
          ),
      ]);
    });

/// Every row of the table, by key.
Future<Map<String, ExtensionDataRow>> rowsOf(AppDatabase db) async => {
  for (final row in await db.select(db.extensionData).get()) row.key: row,
};

/// Every value in the table, by key.
Future<Map<String, String>> valuesOf(AppDatabase db) async => {
  for (final MapEntry(:key, :value) in (await rowsOf(db)).entries)
    key: value.value,
};

/// Checks the synchronous view against the database: every row, and each of
/// [probes] whether the database has it or not (a key the database no longer
/// has must be gone from the view too).
Future<void> expectViewMatches(
  ExtensionDataStore store,
  AppDatabase db,
  Iterable<String> probes, {
  String? step,
}) async {
  final values = await valuesOf(db);
  for (final key in {...values.keys, ...probes}) {
    expect(store.peek(key), values[key], reason: '$step: $key view');
    expect(await store.get(key), values[key], reason: '$step: $key read');
  }
}

/// The test's in-memory database and a store over it, made on first use: a
/// test on a database file then opens no second database, which drift's debug
/// build would warn about. The store reads a stepping clock.
AppDatabase? _memory;
ExtensionDataStore? _store;
AppDatabase get db => _memory ??= AppDatabase.memory();
ExtensionDataStore get store =>
    _store ??= ExtensionDataStore(db, clock: steppingClock());

/// The rows [writeDuringWarm] starts from: one owner with both key shapes, two
/// more owners, and a key with no owner.
const seeded = [
  ('a::x', 'ax', 1),
  ('a:y', 'ay', 2),
  ('b:y', 'by', 3),
  ('c:z', 'cz', 4),
  ('flat', 'f', 5),
];

/// Runs [write] on a store whose warm-up has read its rows and is held there,
/// the moment a write that skipped the store's queue would commit between the
/// warm-up's read and its end. The table holds the [seeded] rows.
///
/// The write must wait behind the warm-up (the table is as it was seeded while
/// the read is held), and when both are done the table and the view must hold
/// [expected].
Future<void> writeDuringWarm(
  Future<void> Function(ExtensionDataStore store) write, {
  required Map<String, String> expected,
}) async {
  final held = HeldSelect('extension_data');
  addTearDown(held.release);
  final database = AppDatabase(NativeDatabase.memory().interceptWith(held));
  addTearDown(database.close);
  await seed(database, seeded);
  final before = await valuesOf(database);
  final racing = ExtensionDataStore(database, clock: steppingClock(100));

  held.arm();
  final warming = racing.warm();
  await held.reached;
  expect(racing.isWarm, isFalse);
  final writing = write(racing);
  // A write that skipped the queue would have committed by now.
  await pumpEventQueue();
  expect(
    await valuesOf(database),
    before,
    reason: 'the write waits behind the warm-up',
  );

  held.release();
  await warming;
  await writing;
  expect(await valuesOf(database), expected);
  await expectViewMatches(racing, database, [...before.keys, ...expected.keys]);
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

  test('ownerOf reads both v2 key shapes', () {
    expect(ExtensionDataStore.ownerOf('com_foo_bar::token'), 'com_foo_bar');
    expect(ExtensionDataStore.ownerOf('com.foo.bar:quality'), 'com.foo.bar');
    expect(
      ExtensionDataStore.ownerOf('com.foo.bar:_provider_enabled_sub1'),
      'com.foo.bar',
    );
    expect(ExtensionDataStore.ownerOf('flat'), isNull);
  });

  test('ownerOf is the text before the first colon, when there is any', () {
    // The first colon decides, so a key part that holds colons, or '::', does
    // not change the owner.
    const owners = {
      'com.foo.bar:a:b': 'com.foo.bar',
      'com.foo.bar:a::b': 'com.foo.bar',
      'com_foo_bar::a::b': 'com_foo_bar',
      'com_foo_bar::': 'com_foo_bar',
      'a:': 'a',
      'é:k': 'é',
      'a b:k': 'a b',
    };
    for (final MapEntry(:key, :value) in owners.entries) {
      expect(ExtensionDataStore.ownerOf(key), value, reason: key);
    }
    // No text before the first colon is no owner, and so is no colon.
    for (final key in ['', ':', ':x', '::x', 'no colon', 'a.b-c_d']) {
      expect(ExtensionDataStore.ownerOf(key), isNull, reason: "'$key'");
    }
  });

  group('valuesOf', () {
    test(
      'gives every key of one owner, in both shapes, and no other',
      () async {
        await seed(db, [
          ('com.a::session', 's', 1),
          ('com.a:quality', '1080p', 2),
          ('com.a:_provider_enabled_sub1', 'false', 3),
          ('com.a:x:y', 'xy', 4),
          ('com.b:quality', '720p', 5),
          ('com_a::session', 'other shape', 6),
          ('flat', 'f', 7),
        ]);
        expect(await store.valuesOf('com.a'), {
          'com.a::session': 's',
          'com.a:_provider_enabled_sub1': 'false',
          'com.a:quality': '1080p',
          'com.a:x:y': 'xy',
        });
        // The keys come whole, in key order.
        expect((await store.valuesOf('com.a')).keys.toList(), [
          'com.a::session',
          'com.a:_provider_enabled_sub1',
          'com.a:quality',
          'com.a:x:y',
        ]);
        expect(await store.valuesOf('com_a'), {
          'com_a::session': 'other shape',
        });
      },
    );

    test('matches the owner whole and exactly', () async {
      await seed(db, [
        ('a:x', 'v', 1),
        ('ab:x', 'v', 2),
        ('A:x', 'v', 3),
        ('b:a:x', 'v', 4),
        ('a', 'v', 5),
      ]);
      expect(await store.valuesOf('a'), {'a:x': 'v'});
      // An owner with no keys gives nothing; so do the empty string and a
      // whole key.
      expect(await store.valuesOf('nobody'), isEmpty);
      expect(await store.valuesOf(''), isEmpty);
      expect(await store.valuesOf('a:x'), isEmpty);
    });

    test('gives the keys of an owner set by setOwned', () async {
      await store.setOwned('nuvio/x', 'v', owner: 'nuvio/x');
      await store.set('nuvio/y', 'w');
      expect(await store.valuesOf('nuvio/x'), {'nuvio/x': 'v'});
    });

    test('holds every write issued before it, and needs no warm-up', () async {
      // No write is awaited: the read waits behind all three in the queue.
      unawaited(store.set('a:k', 'v'));
      unawaited(store.set('a:gone', 'x'));
      unawaited(store.set('a:gone', null));
      expect(store.isWarm, isFalse);
      expect(await store.valuesOf('a'), {'a:k': 'v'});
    });
  });

  test('a value is kept as it is, and the empty string is a value', () async {
    final values = {
      'a:empty': '',
      'a:padded': '  {} \n',
      'a:multi-line': 'one\ntwo\r\nthree',
      'a:unicode': 'é 😀 日本語',
      'a:quotes': '{"a":"it\'s"}',
      'a:long': 'x' * 100000,
    };
    for (final MapEntry(:key, :value) in values.entries) {
      await store.set(key, value);
    }
    for (final MapEntry(:key, :value) in values.entries) {
      expect(await store.get(key), value, reason: key);
    }
    expect(await store.get('a:unknown'), isNull);
    // Only null deletes: '' stays, and replaces what was there.
    await store.set('a:padded', '');
    expect(await store.get('a:padded'), '');
    expect(await rowsOf(db), hasLength(values.length));
  });

  test('keys are kept as they are, and told apart', () async {
    final keys = [
      'a::x',
      'a:x',
      'A::x',
      'a::X',
      'a: x',
      'a::x ',
      'flat',
      'Flat',
      'com.foo.bar:quality',
      'com_foo_bar::quality',
    ];
    for (var i = 0; i < keys.length; i++) {
      await store.set(keys[i], 'v$i');
    }
    for (var i = 0; i < keys.length; i++) {
      expect(await store.get(keys[i]), 'v$i', reason: keys[i]);
    }
    expect(await rowsOf(db), hasLength(keys.length));
    expect(await store.get('a:'), isNull, reason: 'a prefix is not a key');
  });

  test('set(null) deletes; removeOwner leaves other owners', () async {
    await store.set('a::x', 'ax');
    await store.set('b:y', 'by');
    await store.set('c:z', 'cz');

    await store.set('a::x', null);
    expect(await store.get('a::x'), isNull);
    expect((await rowsOf(db)).keys, unorderedEquals(['b:y', 'c:z']));
    // Deleting what is not there is no error.
    await store.set('a::x', null);
    await store.set('never:written', null);

    await store.removeOwner('b');
    expect(await store.get('b:y'), isNull);
    expect(await store.get('c:z'), 'cz');
    expect((await rowsOf(db)).keys, ['c:z']);
  });

  test('removeOwner takes every key of the owner, in either shape', () async {
    await seed(db, [
      ('a::x', 'v', 1),
      ('a:y', 'v', 2),
      ('a:z:w', 'v', 3),
      ('a::z::w', 'v', 4),
      ('b:y', 'v', 5),
      ('flat', 'v', 6),
    ]);
    await store.removeOwner('a');
    expect((await rowsOf(db)).keys, unorderedEquals(['b:y', 'flat']));
    // An owner that has no keys is no error.
    await store.removeOwner('a');
    await store.removeOwner('nobody');
    expect((await rowsOf(db)).keys, unorderedEquals(['b:y', 'flat']));
  });

  test('removeOwner matches the owner whole and exactly', () async {
    await seed(db, [
      ('a:x', 'v', 1),
      ('ab:x', 'v', 2),
      ('A:x', 'v', 3),
      ('a.b:x', 'v', 4),
      ('b:a:x', 'v', 5),
      ('b:a::x', 'v', 6),
      ('a', 'v', 7),
      ('flat', 'v', 8),
    ]);
    await store.removeOwner('a');
    // Not a prefix of the owner, not another case, not the owner inside a key,
    // and not a flat key that happens to read like the owner.
    expect(
      (await rowsOf(db)).keys,
      unorderedEquals(['ab:x', 'A:x', 'a.b:x', 'b:a:x', 'b:a::x', 'a', 'flat']),
    );
  });

  test('removeOwner with no owner text removes nothing', () async {
    await seed(db, [('a:x', 'v', 1), ('flat', 'v', 2), (':odd', 'v', 3)]);
    // Keys with no owner have none to match, whatever the text.
    await store.removeOwner('');
    await store.removeOwner('flat');
    await store.removeOwner(':odd');
    await store.removeOwner('odd');
    expect((await rowsOf(db)).keys, unorderedEquals(['a:x', 'flat', ':odd']));
  });

  test('each row carries the owner of its key', () async {
    for (final key in [
      'com_foo_bar::token',
      'com.foo.bar:quality',
      'com.foo.bar:_provider_enabled_sub1',
      'flat',
      ':odd',
    ]) {
      await store.set(key, 'v');
    }
    final rows = await rowsOf(db);
    expect(
      {for (final MapEntry(:key, :value) in rows.entries) key: value.owner},
      {
        'com_foo_bar::token': 'com_foo_bar',
        'com.foo.bar:quality': 'com.foo.bar',
        'com.foo.bar:_provider_enabled_sub1': 'com.foo.bar',
        'flat': null,
        ':odd': null,
      },
    );
  });

  test('a write replaces the whole row', () async {
    await store.set('a:k', 'first');
    final first = (await rowsOf(db))['a:k']!;
    await store.set('a:k', 'second');
    final rows = await rowsOf(db);
    expect(rows, hasLength(1), reason: 'one row for one key');
    expect(rows['a:k']!.value, 'second');
    expect(rows['a:k']!.owner, 'a');
    expect(rows['a:k']!.updatedAtMs, greaterThan(first.updatedAtMs));

    // Every column is written, null ones too: a row that came with an owner
    // its key does not give (here a stale one) leaves no trace of it.
    await seed(db, [('flat', 'old', 1)]);
    await db.customStatement(
      "UPDATE extension_data SET owner = 'stale' WHERE key = 'flat'",
    );
    expect((await rowsOf(db))['flat']!.owner, 'stale');
    await store.set('flat', 'new');
    final flat = (await rowsOf(db))['flat']!;
    expect(flat.value, 'new');
    expect(flat.owner, isNull);
  });

  test(
    'each write is stamped with a clock reading taken when it runs',
    () async {
      var reads = 0;
      final timed = ExtensionDataStore(
        db,
        clock: () {
          reads++;
          return DateTime.fromMillisecondsSinceEpoch(1700000000000 + reads);
        },
      );
      expect(reads, 0, reason: 'the clock is not read before a write');
      await timed.set('a:one', 'x');
      await timed.set('a:two', 'y');
      expect(reads, 2);
      final rows = await rowsOf(db);
      expect(rows['a:one']!.updatedAtMs, 1700000000001);
      expect(rows['a:two']!.updatedAtMs, 1700000000002);

      await timed.set('a:one', 'z');
      expect(
        (await rowsOf(db))['a:one']!.updatedAtMs,
        1700000000003,
        reason: 'a rewrite is stamped again',
      );
    },
  );

  test('without a clock the time is the device\'s', () async {
    final before = DateTime.now().millisecondsSinceEpoch;
    await ExtensionDataStore(db).set('a:k', 'v');
    final after = DateTime.now().millisecondsSinceEpoch;
    final at = (await rowsOf(db))['a:k']!.updatedAtMs;
    expect(at, inInclusiveRange(before, after));
  });

  test(
    'writes made without waiting apply in the order they were made',
    () async {
      await store.warm();
      final writes = [
        store.set('a:k', '1'),
        store.set('a:k', null),
        store.set('a:k', '3'),
        store.set('b:k', 'x'),
        store.removeOwner('b'),
        store.set('b:j', 'y'),
      ];
      await Future.wait(writes);
      expect(await store.get('a:k'), '3');
      expect(await store.get('b:k'), isNull);
      expect(await store.get('b:j'), 'y');
      await expectViewMatches(store, db, ['a:k', 'b:k', 'b:j']);
    },
  );

  test('peeks agree with the database and throw before warm', () async {
    await store.set('a::x', 'ax');
    expect(store.isWarm, isFalse);
    expect(() => store.peek('a::x'), throwsStateError);

    await store.warm();
    expect(store.isWarm, isTrue);
    const probes = [
      'a::x',
      'a:y',
      'b:y',
      'b::z',
      'c:z',
      'flat',
      'nothing',
      'never:written',
    ];
    Future<void> check(String step) =>
        expectViewMatches(store, db, probes, step: step);
    await check('warm');
    expect(store.peek('a::x'), 'ax');

    final steps = <String, Future<void> Function()>{
      'a new key': () => store.set('a:y', 'ay'),
      'overwrite': () => store.set('a::x', 'changed'),
      'the other owner': () => store.set('b:y', 'by'),
      'the other shape of that owner': () => store.set('b::z', 'bz'),
      'the empty string': () => store.set('c:z', ''),
      'a key with no owner': () => store.set('flat', 'f'),
      'delete': () => store.set('a:y', null),
      'delete what is not there': () => store.set('nothing', null),
      'remove an owner': () => store.removeOwner('b'),
      'remove an owner with no keys': () => store.removeOwner('nobody'),
      'write after the remove': () => store.set('b:y', 'again'),
      'remove an owner of two shapes': () => store.removeOwner('a'),
      'overwrite with the empty string': () => store.set('b:y', ''),
      'delete a key with no owner': () => store.set('flat', null),
    };
    for (final MapEntry(key: step, value: write) in steps.entries) {
      await write();
      await check(step);
    }
  });

  test('every peek before warm throws an error that names the store', () {
    expect(() => store.peek('a:k'), throwsNotWarm('ExtensionDataStore'));
  });

  test('a failed warm leaves the view cold, and can be tried again', () async {
    await store.set('a:k', 'v');
    await db.customStatement('ALTER TABLE extension_data RENAME TO hidden');
    await expectLater(store.warm(), throwsA(anything));
    expect(store.isWarm, isFalse);
    expect(() => store.peek('a:k'), throwsStateError);

    await db.customStatement('ALTER TABLE hidden RENAME TO extension_data');
    await store.warm();
    expect(store.peek('a:k'), 'v');
  });

  test('warm reads the table in pages of 500 rows', () async {
    final log = SelectLog();
    final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(counted.close);
    // 1,200 rows: two full pages, then the short page that ends the read.
    await seed(counted, [
      for (var i = 0; i < 1200; i++)
        ('com.example.one:k${i.toString().padLeft(5, '0')}', 'v$i', i),
    ]);
    log.statements.clear();

    final paged = ExtensionDataStore(counted);
    await paged.warm();
    expect(log.statements, hasLength(3), reason: log.statements.join('\n'));
    expect(paged.peek('com.example.one:k00000'), 'v0');
    expect(paged.peek('com.example.one:k01199'), 'v1199');
    expect(paged.peek('com.example.one:k01200'), isNull);
  });

  test('a set that lands while the warm-up reads is in the view', () async {
    // A new key, then one over a row the warm-up has read.
    await writeDuringWarm(
      (s) => s.set('a:new', 'n'),
      expected: {for (final (k, v, _) in seeded) k: v, 'a:new': 'n'},
    );
    await writeDuringWarm(
      (s) => s.set('a::x', 'changed'),
      expected: {for (final (k, v, _) in seeded) k: v, 'a::x': 'changed'},
    );
  });

  test(
    'a set(null) that lands while the warm-up reads is in the view',
    () async {
      await writeDuringWarm(
        (s) => s.set('a::x', null),
        expected: {
          for (final (k, v, _) in seeded)
            if (k != 'a::x') k: v,
        },
      );
    },
  );

  test(
    'a removeOwner that lands while the warm-up reads is in the view',
    () async {
      // 'a' owns two of the rows the warm-up has read, in either shape.
      await writeDuringWarm(
        (s) => s.removeOwner('a'),
        expected: {
          for (final (k, v, _) in seeded)
            if (ExtensionDataStore.ownerOf(k) != 'a') k: v,
        },
      );
    },
  );

  test('the view holds the rows the database returned, which can differ from what was given', () async {
    // The database keeps text as UTF-8, and a lone surrogate cannot be: it
    // comes back as U+FFFD. So the row returned is not what was given, and a
    // view built from what was given would not be what the database holds.
    await store.warm();
    await store.set('a:k', 'a\uD800b');
    expect(await store.get('a:k'), 'a�b');
    expect(store.peek('a:k'), 'a�b');

    // The same for the keys a removal returns: the key or the owner given is
    // not the key or the owner the row has.
    await store.set('x\uD800y:k', 'v');
    expect(store.peek('x�y:k'), 'v');
    await store.removeOwner('x\uD800y');
    expect(await store.get('x�y:k'), isNull);
    expect(store.peek('x�y:k'), isNull);
    await store.set('p\uD800q:k', 'v');
    expect(store.peek('p�q:k'), 'v');
    await store.set('p\uD800q:k', null);
    expect(await store.get('p�q:k'), isNull);
    expect(store.peek('p�q:k'), isNull);
    await expectViewMatches(store, db, ['a:k', 'x�y:k', 'p�q:k']);
  });

  test('a failed write leaves the view as it was', () async {
    await store.set('a:k', 'kept');
    await store.set('a::j', 'also kept');
    await store.set('b:k', 'other');
    await store.warm();
    final before = await rowsOf(db);
    Future<void> expectUnchanged(String name) async {
      expect(await rowsOf(db), before, reason: '$name: database');
      expect(store.peek('a:k'), 'kept', reason: '$name: view');
      expect(store.peek('a::j'), 'also kept', reason: '$name: view');
      expect(store.peek('b:k'), 'other', reason: '$name: view');
      expect(store.peek('a:new'), isNull, reason: '$name: view');
    }

    // From here SQLite refuses every INSERT, which a write over a row is as well.
    await db.customStatement(
      'CREATE TRIGGER refuse_insert BEFORE INSERT ON extension_data '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(store.set('a:new', 'x'), throwsA(anything));
    await expectUnchanged('a new key');
    await expectLater(store.set('a:k', 'x'), throwsA(anything));
    await expectUnchanged('over a row');
    await db.customStatement('DROP TRIGGER refuse_insert');

    // From here SQLite refuses every DELETE.
    await db.customStatement(
      'CREATE TRIGGER refuse_delete BEFORE DELETE ON extension_data '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(store.set('a:k', null), throwsA(anything));
    await expectUnchanged('a delete');
    await expectLater(store.removeOwner('a'), throwsA(anything));
    await expectUnchanged('removeOwner');
    await db.customStatement('DROP TRIGGER refuse_delete');

    // The failures leave the store working.
    await store.removeOwner('a');
    expect(store.peek('a:k'), isNull);
    expect(store.peek('a::j'), isNull);
    expect(store.peek('b:k'), 'other');
    await store.set('a:new', 'x');
    expect(store.peek('a:new'), 'x');
    await expectViewMatches(store, db, ['a:k', 'a::j', 'a:new']);
  });

  test('removeOwner is one statement, so it removes all or none', () async {
    final log = SelectLog();
    final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(logged.close);
    await seed(logged, [
      for (var i = 0; i < 1000; i++) ('a:k$i', 'v', i),
      ('b:k', 'v', 0),
    ]);
    final logging = ExtensionDataStore(logged);
    await logging.warm();
    log.statements.clear();

    // A DELETE that returns the rows it removed goes through runSelect, so it
    // shows in the log; one statement for the whole owner.
    await logging.removeOwner('a');
    expect(
      log.statements.where((s) => s.startsWith('DELETE')),
      hasLength(1),
      reason: log.statements.join('\n'),
    );
    expect((await rowsOf(logged)).keys, ['b:k']);

    // And a statement that fails half way undoes what it had removed.
    for (var i = 0; i < 5; i++) {
      await logging.set('a:j$i', 'v');
    }
    await logged.customStatement(
      'CREATE TRIGGER refuse_last BEFORE DELETE ON extension_data '
      "WHEN old.key = 'a:j4' BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(logging.removeOwner('a'), throwsA(anything));
    expect(
      (await rowsOf(logged)).keys,
      unorderedEquals(['b:k', for (var i = 0; i < 5; i++) 'a:j$i']),
    );
    expect(logging.peek('a:j0'), 'v', reason: 'the view kept them too');
  });

  test(
    'writing and reading a large value keeps the isolate responsive',
    () async {
      final file = openFile('gap.db');
      // Rows for the warm-up to page through.
      await seed(file, [
        for (var i = 0; i < 2000; i++)
          ('com.example.other:k${i.toString().padLeft(5, '0')}', 'v$i', i),
      ]);
      final writer = ExtensionDataStore(file);
      await writer.warm();
      // A megabyte, far more than a plugin's setting holds.
      final big = 'x' * (1 << 20);

      String? read;
      final gap = await lowestMaxHold(() async {
        await writer.set('com.example.one:big', big);
        read = await writer.get('com.example.one:big');
        await ExtensionDataStore(file).warm();
        await writer.removeOwner('com.example.one');
      });
      expect(gap, lessThan(kFrameBudget));
      expect(read, big);
      expect(writer.peek('com.example.one:big'), isNull);
      expect(writer.peek('com.example.other:k00000'), 'v0');
    },
  );

  group('explicit owners', () {
    test(
      'setOwned stores the owner it is given, whatever the key holds',
      () async {
        // A Nuvio scraper's settings, under the key and owner `nuvio/<id>`:
        // the key holds no owner of its own, or, with a `:` in the scraper id,
        // another one (`nuvio/y`).
        await store.setOwned('nuvio/x', 'v', owner: 'nuvio/x');
        await store.setOwned('nuvio/y:k', 'w', owner: 'nuvio/y:k');
        final rows = await rowsOf(db);
        expect(rows['nuvio/x']!.owner, 'nuvio/x');
        expect(rows['nuvio/y:k']!.owner, 'nuvio/y:k');
        expect(await store.get('nuvio/x'), 'v');
        await store.removeOwner('nuvio/x');
        expect(await valuesOf(db), {'nuvio/y:k': 'w'});
      },
    );

    test('setOwned with null deletes the key', () async {
      await store.setOwned('nuvio/x', 'v', owner: 'nuvio/x');
      await store.setOwned('nuvio/x', null, owner: 'nuvio/x');
      expect(await valuesOf(db), isEmpty);
    });

    test('the warm view follows setOwned', () async {
      await store.warm();
      await store.setOwned('k', 'v', owner: 'p');
      expect(store.peek('k'), 'v');
      await store.setOwned('k', 'w', owner: 'p');
      expect(store.peek('k'), 'w');
      await store.setOwned('k', null, owner: 'p');
      expect(store.peek('k'), isNull);
      await expectViewMatches(store, db, ['k']);
    });

    test("the view has none of a Nuvio scraper's settings, which can be a "
        'password', () async {
      await store.setOwned('nuvio/x', 'v', owner: 'nuvio/x');
      await store.warm();
      expect(store.peek('nuvio/x'), isNull);
      await store.setOwned('nuvio/y', 'v', owner: 'nuvio/y');
      expect(store.peek('nuvio/y'), isNull);
      expect(await store.get('nuvio/y'), 'v');
    });

    test("a Nuvio scraper's own settings are neither given nor taken, nor the "
        'note of whose the others are', () async {
      const slug = '0123456789ab';
      for (final (key, owner) in [
        ('/nuvio/$slug/a', '/nuvio/$slug'),
        ('/shared/', '/shared/'),
        ('/shared/$slug', '/shared/'),
      ]) {
        await db
            .into(db.extensionData)
            .insert(
              ExtensionDataCompanion.insert(
                key: key,
                owner: Value(owner),
                value: 'v',
                updatedAtMs: 1,
              ),
            );
        expect(await store.get(key), isNull, reason: key);
        expect(await store.valuesOf(owner), isEmpty, reason: key);
        expect(() => store.set(key, null), throwsArgumentError, reason: key);
        expect(
          () => store.setOwned(key, 'w', owner: owner),
          throwsArgumentError,
          reason: key,
        );
      }
      await store.warm();
      for (final key in (await rowsOf(db)).keys) {
        expect(store.peek(key), isNull, reason: key);
      }
    });

    test('v2StorageNamespace matches v2 for awkward names', () {
      // v2: every [^a-zA-Z0-9] to `_` (extension_manager.dart:105-108), then
      // cut at the first `__` (js_engine.dart:938-943).
      String namespaceOf(String name) =>
          ExtensionDataStore.v2StorageNamespace(name);
      expect(namespaceOf('com.foo.bar'), 'com_foo_bar');
      expect(namespaceOf('com.foo-bar'), 'com_foo_bar');
      expect(namespaceOf('com.a__b'), 'com_a');
      expect(namespaceOf('a___b'), 'a');
      expect(namespaceOf('_a1'), '_a1');
      // Empty after the cut: no row can have that owner.
      expect(namespaceOf('__x'), '');
    });

    test('an empty owner is stored as no owner', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final store = ExtensionDataStore(db);
      await store.setOwned('k', 'v', owner: '');
      final row = await (db.select(
        db.extensionData,
      )..where((t) => t.key.equals('k'))).getSingle();
      expect(row.owner, isNull);
    });

    // No two names have one storage (plan 6C, 6C-13): v2's namespace belongs to
    // the name that is spelled with a dot wherever it has a `_`.
    test('skyStreamOwners gives the package name and its own storage', () {
      expect(ExtensionDataStore.skyStreamOwners('com.foo.bar'), [
        'com.foo.bar',
        'com_foo_bar',
      ]);
      expect(ExtensionDataStore.skyStreamOwners('site'), ['site', 'site']);
      for (final name in [
        'com.foo-bar',
        'com_foo_bar',
        'com.foo.bar_',
        'com.a__b',
        'a___b',
        '_a1',
        '__x',
      ]) {
        expect(ExtensionDataStore.skyStreamOwners(name), [name, '$name/']);
      }
    });

    test('removeOwners removes several owners in one statement', () async {
      await seed(db, seeded);
      await store.warm();
      await store.removeOwners(['a', 'b', 'nobody']);
      expect(await valuesOf(db), {'c:z': 'cz', 'flat': 'f'});
      expect(store.peek('a::x'), isNull);
      expect(store.peek('b:y'), isNull);
      expect(store.peek('c:z'), 'cz');
      await store.removeOwners(const []);
      expect(await valuesOf(db), {'c:z': 'cz', 'flat': 'f'});
    });

    // What a screen asks before it offers to delete it (plan 6C-7).
    test('keepsSettingsOf says whether a plugin has a value of its own, '
        "but for the app's own two", () async {
      await seed(db, [
        ('com.foo.one:k', 'v', 1),
        ('com_foo_two::k', 'v', 1),
        for (final key in ExtensionDataStore.appsOwnKeys)
          ('com.foo.three:$key', '[]', 1),
      ]);
      expect(await store.keepsSettingsOf('com.foo.one'), isTrue);
      expect(await store.keepsSettingsOf('com.foo.two'), isTrue);
      expect(await store.keepsSettingsOf('com.foo.three'), isFalse);
      expect(await store.keepsSettingsOf('com.foo'), isFalse);
      await store.removeSettingsOf('com.foo.two');
      expect(await store.keepsSettingsOf('com.foo.two'), isFalse);
      expect(await store.keepsSettingsOf('com.foo.one'), isTrue);
    });

    // A repository takes hundreds with it (plan 6C, 6C-14).
    group('keepingSettings', () {
      test('says of each of many what keepsSettingsOf says of one', () async {
        await seed(db, [
          ('com.foo.one:k', 'v', 1),
          ('com_foo_two::k', 'v', 1),
          for (final key in ExtensionDataStore.appsOwnKeys)
            ('com.foo.three:$key', '[]', 1),
          // Another's storage, whose name is spelled as its namespace.
          ('com_foo_four::k', 'v', 1),
          ('com_foo_five:k', 'v', 1),
        ]);
        await db.batch((b) {
          b.insertAll(db.extensionData, [
            for (final (key, name) in [
              ('/kept/com.foo.six/x/k', 'com.foo.six'),
              // The app's own marks.
              ('/from/com.foo.seven', 'com.foo.seven'),
              ('/moved/com.foo.seven', 'com.foo.seven'),
            ])
              extensionDataRow(key, 'v', updatedAtMs: 1, owner: '/$name'),
          ]);
        });
        const names = [
          'com.foo.one',
          'com.foo.two',
          'com.foo.three',
          'com.foo.four',
          'com_foo_four',
          'com_foo_five',
          'com.foo.six',
          'com.foo.seven',
          'com.foo',
          "it's",
        ];
        const keeping = {
          'com.foo.one',
          'com.foo.two',
          'com.foo.four',
          'com_foo_five',
          'com.foo.six',
        };
        expect(await store.keepingSettings(names), keeping);
        expect({
          for (final name in names)
            if (await store.keepsSettingsOf(name)) name,
        }, keeping);
      });

      test('reads once for 300, twice for 301 and never for none', () async {
        final log = _Selects();
        final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
        addTearDown(counted.close);
        final over = ExtensionDataStore(counted);
        final names = [for (var i = 0; i < 301; i++) 'com.many.n$i'];
        await seed(counted, [
          for (final name in names) ('$name:password', 'made-up', 1),
        ]);
        for (final (count, reads) in [(300, 1), (301, 2), (0, 0)]) {
          log.statements.clear();
          final found = await over.keepingSettings(names.take(count));
          expect(found, names.take(count).toSet());
          expect(log.statements, hasLength(reads));
        }
      });
    });
  });

  // Plan 6D, 6D-R1: v2's switch for each provider inside a SkyStream
  // extension, which its form wrote as the text `true` or `false`.
  group('providersOff', () {
    /// [text] as the switch of [id] in the extension [package].
    (String, String, int) switchOf(String package, String id, String text) =>
        ('$package:_provider_enabled_$id', text, 1);

    /// What [of] tells, as it tells it, from now to the test's end.
    List<Map<String, Set<String>>> heard(ExtensionDataStore of) {
      final told = <Map<String, Set<String>>>[];
      final listening = of.providersOff.listen(told.add);
      addTearDown(listening.cancel);
      return told;
    }

    /// Waits until [told] holds [count] values, 10 s at most.
    Future<void> until(List<Object?> told, int count) async {
      final watch = Stopwatch()..start();
      while (told.length < count) {
        if (watch.elapsed > const Duration(seconds: 10)) {
          fail('told ${told.length} of $count: $told');
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }

    /// Waits until the store has read whatever [of] was asked before this:
    /// what it would tell of it, it has told.
    Future<void> settled(ExtensionDataStore of) async {
      for (var i = 0; i < 3; i++) {
        await pumpEventQueue();
        await of.valuesOf('nobody');
      }
      await pumpEventQueue();
    }

    test("reads the keys an import writes as v2 did: on when missing or "
        "'true', else off", () async {
      final box = <Object, Object?>{
        'com.example.multi:_provider_enabled_on': 'true',
        'com.example.multi:_provider_enabled_off': 'false',
        // v2 took nothing but `true` for on (`_isSubProviderEnabled`).
        'com.example.multi:_provider_enabled_shout': 'TRUE',
        'com.example.multi:_provider_enabled_one': '1',
        'com.example.multi:_provider_enabled_empty': '',
        // An id is any text, a colon and v2's own mark among it.
        'com.example.multi:_provider_enabled_a:b': 'false',
        'com.example.multi:_provider_enabled_x:_provider_enabled_y': 'false',
        'com.example.allon:_provider_enabled_main': 'true',
        'com.example.none:quality': 'false',
      };
      await db.batch((b) {
        b.insertAll(db.extensionData, [
          for (final (key, value) in mapExtensionData(box).rows)
            extensionDataRow(key, value, updatedAtMs: 1),
        ]);
      });
      expect(await store.providersOff.first, {
        'com.example.multi': {
          'off',
          'shout',
          'one',
          'empty',
          'a:b',
          'x:_provider_enabled_y',
        },
      });
    });

    test('takes only a switch for a switch', () async {
      await seed(db, [
        // One word is its package name and its namespace: with two colons it
        // is the extension's own storage, with one its switch.
        ('word::_provider_enabled_own', 'false', 1),
        switchOf('word', 'real', 'false'),
        // Another extension's, whose name is this one's namespace.
        ('com_example_a::_provider_enabled_own', 'false', 1),
        switchOf('com_example_a', 'x', 'false'),
        switchOf('com.example.a', 'y', 'false'),
        // Not where v2 kept it, not spelled as v2 spelled it, or of nobody.
        ('com.example.a:my:_provider_enabled_z', 'false', 1),
        ('com.example.a:_PROVIDER_ENABLED_z', 'false', 1),
        ('com.example.a:_provider-enabled-z', 'false', 1),
        ('com.example.a:_provider_enabled_', 'false', 1),
        (':_provider_enabled_z', 'false', 1),
        ('_provider_enabled_z', 'false', 1),
      ]);
      // A Nuvio scraper's settings, whose id may hold anything.
      await store.setOwned(
        'nuvio/made:_provider_enabled_up',
        '{}',
        owner: 'nuvio/made:_provider_enabled_up',
      );
      expect(await store.providersOff.first, {
        'word': {'real'},
        'com_example_a': {'x'},
        'com.example.a': {'y'},
      });
    });

    test('tells the first value at once, with nothing switched off too, and '
        'to each listener', () async {
      final first = heard(store);
      await until(first, 1);
      expect(first, [<String, Set<String>>{}]);
      await store.set('com.a:_provider_enabled_x', 'false');
      await until(first, 2);
      // One that comes later starts with what stands.
      final second = heard(store);
      await until(second, 1);
      expect(second, [
        {
          'com.a': {'x'},
        },
      ]);
      expect(first, hasLength(2));
    });

    test('tells a switch thrown, and one thrown back', () async {
      final told = heard(store);
      await until(told, 1);
      await store.set('com.a:_provider_enabled_x', 'false');
      await until(told, 2);
      await store.set('com.a:_provider_enabled_y', 'false');
      await until(told, 3);
      await store.set('com.a:_provider_enabled_x', 'true');
      await until(told, 4);
      await store.set('com.a:_provider_enabled_y', null);
      await until(told, 5);
      expect(told, [
        <String, Set<String>>{},
        {
          'com.a': {'x'},
        },
        {
          'com.a': {'x', 'y'},
        },
        {
          'com.a': {'y'},
        },
        <String, Set<String>>{},
      ]);
    });

    test('tells nothing for a write that switches nothing', () async {
      await seed(db, [switchOf('com.a', 'x', 'false')]);
      final told = heard(store);
      await until(told, 1);
      await store.set('com.a:quality', 'false');
      await store.set('com_a::cache', 'v');
      await store.set('com.a:_provider_enabled_y', 'true');
      await store.set('com.a:_provider_enabled_x', 'false'); // as it was
      await store.set('com.a:_provider_enabled_x', 'no'); // off, as it was
      await store.removeOwner('com_a');
      await settled(store);
      expect(told, hasLength(1));
      // It was listening all the while.
      await store.set('com.a:_provider_enabled_x', 'true');
      await until(told, 2);
      expect(told.last, isEmpty);
    });

    // The writes called together: each is a transaction of its own.
    test('tells a burst of writes once, and reads once for it', () async {
      final log = SelectLog();
      final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(counted.close);
      final over = ExtensionDataStore(counted);
      final told = heard(over);
      await until(told, 1);
      log.statements.clear();
      await Future.wait([
        for (var i = 0; i < 8; i++)
          over.set('com.a:_provider_enabled_s$i', 'false'),
      ]);
      await settled(over);
      expect(log.statements.where((s) => s.contains('instr')), hasLength(1));
      expect(told, [
        <String, Set<String>>{},
        {
          'com.a': {for (var i = 0; i < 8; i++) 's$i'},
        },
      ]);
    });

    test('a removed extension takes its switches with it', () async {
      await seed(db, [
        switchOf('com.foo.bar', 'x', 'false'),
        ('com_foo_bar::token', 't', 1),
        switchOf('com.other', 'x', 'false'),
      ]);
      final told = heard(store);
      await until(told, 1);
      await store.removeOwners(
        ExtensionDataStore.skyStreamOwners('com.foo.bar'),
      );
      await until(told, 2);
      expect(told.last, {
        'com.other': {'x'},
      });
    });

    // The v2 importer writes the table itself, and not through a store.
    test('tells what was written past the store', () async {
      final told = heard(store);
      await until(told, 1);
      await seed(db, [
        switchOf('com.a', 'x', 'false'),
        switchOf('com.b', 'y', 'false'),
      ]);
      await until(told, 2);
      expect(told.last, {
        'com.a': {'x'},
        'com.b': {'y'},
      });
    });

    test('gives a failed read as its error, and the next change after '
        'it', () async {
      final failing = _FailingSelects();
      final broken = AppDatabase(
        NativeDatabase.memory().interceptWith(failing),
      );
      addTearDown(broken.close);
      final over = ExtensionDataStore(broken);
      final told = <Object?>[];
      final listening = over.providersOff.listen(told.add, onError: told.add);
      addTearDown(listening.cancel);
      await until(told, 1);
      failing.on = true;
      await over.set('com.a:_provider_enabled_x', 'false');
      await until(told, 2);
      expect(told.last, isA<StateError>());
      failing.on = false;
      await over.set('com.a:_provider_enabled_y', 'false');
      await until(told, 3);
      expect(told.last, {
        'com.a': {'x', 'y'},
      });
    });

    test('reads nothing once its listener has gone', () async {
      final log = SelectLog();
      final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(counted.close);
      final over = ExtensionDataStore(counted);
      expect(await over.providersOff.first, isEmpty);
      log.statements.clear();
      await over.set('com.a:_provider_enabled_x', 'false');
      await pumpEventQueue();
      expect(
        log.statements.where((s) => s.startsWith('SELECT')),
        isEmpty,
        reason: log.statements.join('\n'),
      );
    });

    // Plan 6D §5: keys from the index, and values for its hits only.
    test('finds the switches in the index of the keys, and reads no other '
        "row's value", () async {
      final log = SelectLog();
      final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(counted.close);
      await seed(counted, [switchOf('com.a', 'x', 'false')]);
      log.statements.clear();
      expect(await ExtensionDataStore(counted).providersOff.first, {
        'com.a': {'x'},
      });
      final asked = log.statements.single;
      final plan = [
        for (final row
            in await counted.customSelect('EXPLAIN QUERY PLAN $asked').get())
          row.read<String>('detail'),
      ];
      // One walk through the index, which holds the keys alone, then each hit
      // by its key.
      expect(plan.where((step) => step.contains('SCAN')), [
        contains('USING COVERING INDEX'),
      ], reason: plan.join('\n'));
      expect(plan.where((step) => step.startsWith('SEARCH')), [
        contains('(key=?)'),
      ], reason: plan.join('\n'));
    });

    test('tells of several that one save of the settings form switches off '
        'once', () async {
      final told = heard(store);
      await until(told, 1);
      await store.saveForm(
        const ExtensionId(ExtensionSystem.skystream, 'com.example.a'),
        {
          '_provider_enabled_one': 'false',
          '_provider_enabled_two': 'false',
          '_provider_enabled_three': 'true',
        },
      );
      await until(told, 2);
      await settled(store);
      expect(told, [
        <String, Set<String>>{},
        {
          'com.example.a': {'one', 'two'},
        },
      ]);
    });

    /// 10,000 rows of 200 extensions, 400 of them switches, half of these
    /// off, and every other value of 2 KB.
    Iterable<(String, String, int)> tenThousand() sync* {
      final long = 'v' * 2048;
      for (var i = 0; i < 10000; i++) {
        final package = 'com.example.p${i % 200}';
        yield i < 400
            ? switchOf(package, 's$i', i.isEven ? 'false' : 'true')
            : ('$package:key$i', long, 1);
      }
    }

    // In memory the database runs on this isolate, so the longest hold of it
    // has the whole of the query in it.
    test('takes 5 ms at most for 10,000 rows, its query included', () async {
      await seed(db, tenThousand());
      expect(await store.providersOff.first, hasLength(100)); // warmed up
      const most = Duration(milliseconds: 5);
      final hold = await lowestMaxHold(
        () => store.providersOff.first,
        enough: most,
      );
      expect(hold, lessThan(most));
    });

    test('leaves the isolate free with 10,000 rows in a file', () async {
      final file = openFile('providers_off.db');
      await seed(file, tenThousand());
      final over = ExtensionDataStore(file);
      final hold = await lowestMaxHold(() => over.providersOff.first);
      expect(hold, lessThan(kFrameBudget));
      expect(await over.providersOff.first, hasLength(100));
    });
  });

  // The settings form's save: values in this table, the website address in
  // extension_plugins (plan 6D, 6D-R3).
  group('change', () {
    test('gives what stands and writes what comes back, with its owner, its '
        'time and the view', () async {
      await store.warm();
      await store.set('p:a', 'one');
      final seen = <String?>[];
      await store.change('p:a', (old) {
        seen.add(old);
        return '$old two';
      });
      await store.change('p:b', (old) async {
        seen.add(old);
        return 'new';
      });
      await store.change('k', (_) => 'own', owner: 'x');
      expect(seen, ['one', null]);
      expect(await valuesOf(db), {'p:a': 'one two', 'p:b': 'new', 'k': 'own'});
      final rows = await rowsOf(db);
      expect(
        [
          for (final key in ['p:a', 'p:b', 'k']) rows[key]!.owner,
        ],
        ['p', 'p', 'x'],
      );
      expect(rows['p:b']!.updatedAtMs, greaterThan(rows['p:a']!.updatedAtMs));
      await expectViewMatches(store, db, ['p:a', 'p:b', 'k']);
      await store.change('p:a', (_) => null);
      expect((await valuesOf(db)).keys, unorderedEquals(['p:b', 'k']));
      await expectViewMatches(store, db, ['p:a']);
    });

    test('writes nothing for the same text, or for none where there was '
        'none', () async {
      await store.set('p:a', 'one');
      final before = (await rowsOf(db))['p:a'];
      var told = 0;
      final heard = db
          .tableUpdates(TableUpdateQuery.onTable(db.extensionData))
          .listen((_) => told++);
      addTearDown(heard.cancel);
      await store.change('p:a', (old) => old, owner: 'someone');
      await store.change('p:b', (old) => old);
      await pumpEventQueue();
      expect(told, 0);
      expect(await rowsOf(db), {'p:a': before});
    });

    test('is one step of the queue: what is called meanwhile lands after '
        'it', () async {
      await store.set('p:a', 'one');
      await store.set('p:b', 'one');
      final wait = Completer<void>();
      final changing = store.change('p:a', (old) async {
        await wait.future;
        return '$old, changed';
      });
      final reached = store.change('p:b', (old) => '$old, changed');
      final others = [
        store.set('p:a', 'saved later'),
        store.removeOwner('p'),
        store.change('p:b', (old) => old == null ? null : 'back again'),
      ];
      await pumpEventQueue();
      expect(await valuesOf(db), {'p:a': 'one', 'p:b': 'one'});
      wait.complete();
      await changing;
      await reached;
      expect((await store.keysUnder('p:')), isEmpty);
      await Future.wait(others);
      expect(await valuesOf(db), isEmpty);
    });

    test('whose maker throws writes nothing and stops nobody', () async {
      await store.set('p:a', 'one');
      await expectLater(
        store.change('p:a', (_) => throw StateError('no')),
        throwsStateError,
      );
      await expectLater(
        store.change('p:a', (_) async => throw StateError('no')),
        throwsStateError,
      );
      await store.change('p:a', (old) => '$old two');
      expect(await valuesOf(db), {'p:a': 'one two'});
    });

    test('called while the store warms waits behind it', () async {
      await writeDuringWarm(
        (store) => store.change(seeded.last.$1, (old) => '$old changed'),
        expected: {
          for (final (key, value, _) in seeded) key: value,
          seeded.last.$1: '${seeded.last.$2} changed',
        },
      );
    });
  });

  test('keysUnder gives the keys with a prefix, in their order, and by the '
      'start of their values', () async {
    await seed(db, const [
      ('nuvio', '[1', 1),
      ('nuvio.x:a', '[1', 1),
      ('nuvio/', '[1', 1),
      ('nuvio/b', '[1,2]', 1),
      ('nuvio/a:c', '{"a":"[1"}', 1),
      ('nuvio/\u{1F511}', '[1', 1),
      ('nuvio0', '[1', 1),
      ('Nuvio/a', '[1', 1),
    ]);
    expect(await store.keysUnder('nuvio/'), [
      'nuvio/',
      'nuvio/a:c',
      'nuvio/b',
      'nuvio/\u{1F511}',
    ]);
    expect(await store.keysUnder('nuvio/', value: '[1'), [
      'nuvio/',
      'nuvio/b',
      'nuvio/\u{1F511}',
    ]);
    expect(await store.keysUnder('nuvio/', value: '[1,'), ['nuvio/b']);
    expect(await store.keysUnder('none/'), isEmpty);
    // It knows of what was issued before it.
    final writing = store.setOwned('none/a', 'x', owner: 'none/a');
    expect(await store.keysUnder('none/'), ['none/a']);
    await writing;
  });

  group('saveForm', () {
    const id = ExtensionId(ExtensionSystem.skystream, 'com.example.site');

    Future<Object?> storedAddress() async =>
        (await ExtensionPluginStore(db).get(id))?.customBaseUrl;

    test(
      'writes the values and the address, and removes what is null',
      () async {
        await store.warm();
        await store.set('com.example.site:quality', '720');
        await store.set('com.example.site:lang', 'en');
        await store.set('com.example.site.more:quality', 'other');
        await store.set('com_example_site::quality', 'its own');
        final moved = await store.saveForm(
          id,
          {'quality': '1080', 'lang': null, 'user': 'someone', 'gone': null},
          address: (url: 'https://b.test'),
        );
        expect(moved, isTrue);
        expect(await valuesOf(db), {
          'com.example.site:quality': '1080',
          'com.example.site:user': 'someone',
          'com.example.site.more:quality': 'other',
          'com_example_site::quality': 'its own',
        });
        expect(await storedAddress(), 'https://b.test');
        // Each row has its owner, by which a plugin's values are read.
        expect(await store.valuesOf('com.example.site'), {
          'com.example.site:quality': '1080',
          'com.example.site:user': 'someone',
        });
        await expectViewMatches(store, db, [
          'com.example.site:lang',
          'com.example.site:gone',
        ]);
      },
    );

    test('tells whether the stored address moved, and writes no row when it '
        'did not', () async {
      final plugins = ExtensionPluginStore(db);
      await plugins.setCustomBaseUrl(id, 'https://a.test');
      var told = 0;
      final heard = db
          .tableUpdates(TableUpdateQuery.onTable(db.extensionPlugins))
          .listen((_) => told++);
      addTearDown(heard.cancel);

      Future<bool> save({({String? url})? address}) async {
        final moved = await store.saveForm(id, {'a': '1'}, address: address);
        await pumpEventQueue();
        return moved;
      }

      expect((await save(), told), (false, 0), reason: 'values alone');
      expect(
        (await save(address: (url: 'https://a.test')), told),
        (false, 0),
        reason: 'the address that is stored',
      );
      expect((await save(address: (url: null)), told), (true, 1));
      expect(await storedAddress(), isNull);
      expect((await save(address: (url: null)), told), (false, 1));
    });

    test('a disk that fills up between the two tables leaves both as they '
        'were, and the view', () async {
      final plugins = ExtensionPluginStore(db);
      await plugins.setCustomBaseUrl(id, 'https://a.test');
      await store.set('com.example.site:quality', '720');
      await store.set('com.example.site:lang', 'en');
      await store.warm();
      // The values go first, so they are written when the address fails.
      for (final event in ['INSERT', 'UPDATE']) {
        await db.customStatement(
          'CREATE TRIGGER full_$event BEFORE $event ON extension_plugins '
          "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
        );
      }
      const typed = 'Gorse-7-heather';
      Object? failure;
      try {
        await store.saveForm(
          id,
          {'quality': '1080', 'lang': null, 'password': typed},
          address: (url: 'https://b.test'),
        );
      } on Object catch (error) {
        failure = error;
      }
      expect(failure, isNotNull);
      expect(
        '$failure'.contains(typed),
        isFalse,
        reason: 'a value is in the error',
      );
      // First, and by yes or no: the comparisons below would print it.
      expect(
        (await valuesOf(db)).containsValue(typed),
        isFalse,
        reason: 'the password is in the table',
      );
      expect(
        store.peek('com.example.site:password') == null,
        isTrue,
        reason: 'the password is in the view',
      );
      expect(await valuesOf(db), {
        'com.example.site:quality': '720',
        'com.example.site:lang': 'en',
      });
      expect(await storedAddress(), 'https://a.test');
      await expectViewMatches(store, db, ['com.example.site:password']);

      // There is room again.
      await db.customStatement('DROP TRIGGER full_INSERT');
      await db.customStatement('DROP TRIGGER full_UPDATE');
      expect(
        await store.saveForm(
          id,
          {'quality': '1080'},
          address: (url: 'https://b.test'),
        ),
        isTrue,
      );
    });

    test('refuses a key that would be of the other spelling, and a plugin of '
        'another system, and writes nothing', () async {
      for (final key in ['', ':token']) {
        await expectLater(
          () => store.saveForm(id, {'a': '1', key: 'x'}),
          throwsArgumentError,
        );
      }
      await expectLater(
        () => store.saveForm(const ExtensionId(ExtensionSystem.nuvio, 'one'), {
          'a': '1',
        }),
        throwsArgumentError,
      );
      expect(await valuesOf(db), isEmpty);
    });
  });
}

/// Fails every SELECT while [on], as a disk that can't be read does.
final class _FailingSelects extends QueryInterceptor {
  bool on = false;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (on && statement.startsWith('SELECT')) {
      throw StateError('the disk is gone');
    }
    return super.runSelect(executor, statement, args);
  }
}

/// Every reading, as it was asked.
final class _Selects extends QueryInterceptor {
  final statements = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runSelect(executor, statement, args);
  }
}
