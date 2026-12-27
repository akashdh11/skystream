import 'dart:math' as math;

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
import '../support/select_log.dart';

/// A clock that reads one millisecond later each time it is read, from [first].
DateTime Function() steppingClock([int first = 1000]) {
  var next = first;
  return () => DateTime.fromMillisecondsSinceEpoch(next++);
}

/// A clock that always reads [ms].
DateTime Function() stuckClock(int ms) =>
    () => DateTime.fromMillisecondsSinceEpoch(ms);

/// v2's `SearchHistory.add` on a plain list, copied from
/// `search_history_provider.dart:41-79` as the test's own oracle. [state] is
/// the list before, newest first.
List<String> v2Add(List<String> state, String query, {required int max}) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return state;
  final folded = trimmed.toLowerCase();
  final next = <String>[
    trimmed,
    ...state.where((entry) => entry.toLowerCase() != folded),
  ];
  if (next.length > max) next.removeRange(max, next.length);
  return next;
}

/// v2's `SearchHistory.remove` on a plain list, copied from the same place.
List<String> v2Remove(List<String> state, String query) {
  final folded = query.trim().toLowerCase();
  return state.where((entry) => entry.toLowerCase() != folded).toList();
}

/// Writes one row per `(query, time)` pair, folded as the store folds, faster
/// than the store does and without its bound.
Future<void> seed(AppDatabase db, Iterable<(String, int)> rows) =>
    db.batch((b) {
      b.insertAll(db.searchHistory, [
        for (final (query, at) in rows)
          SearchHistoryCompanion.insert(
            folded: query.toLowerCase(),
            query: query,
            usedAtMs: at,
          ),
      ]);
    });

/// Every row of the table, by folded key.
Future<Map<String, SearchHistoryRow>> rowsOf(AppDatabase db) async => {
  for (final row in await db.select(db.searchHistory).get()) row.folded: row,
};

/// The queries in the table, newest first, rows tied in time by ascending
/// folded key: the order the store promises, worked out here from the raw rows.
Future<List<String>> queriesOf(AppDatabase db) async {
  final rows = await db.select(db.searchHistory).get();
  rows.sort((a, b) {
    final byTime = b.usedAtMs.compareTo(a.usedAtMs);
    return byTime != 0 ? byTime : a.folded.compareTo(b.folded);
  });
  return [for (final row in rows) row.query];
}

/// Checks what every row the store wrote must be, and the synchronous view
/// against the database: the whole list, newest first, and what [recent]
/// reads. A row is trimmed, not empty, folded as `toLowerCase` folds it, and
/// has a time of its own.
Future<void> expectViewMatches(
  SearchHistoryStore store,
  AppDatabase db, {
  String? step,
}) async {
  final rows = await db.select(db.searchHistory).get();
  for (final row in rows) {
    expect(row.query, row.query.trim(), reason: '$step: ${row.query}');
    expect(row.query, isNotEmpty, reason: step);
    expect(row.folded, row.query.toLowerCase(), reason: '$step: ${row.query}');
  }
  expect(
    {for (final row in rows) row.usedAtMs},
    hasLength(rows.length),
    reason: '$step: no two rows share a time',
  );
  final expected = await queriesOf(db);
  expect(store.peekAll(), expected, reason: '$step: view');
  expect(await store.recent(limit: 1 << 20), expected, reason: '$step: recent');
}

/// The test's in-memory database and a store over it, made on first use: a
/// test on a database file then opens no second database, which drift's debug
/// build would warn about. The store reads the device's clock.
AppDatabase? _memory;
SearchHistoryStore? _store;
AppDatabase get db => _memory ??= AppDatabase.memory();
SearchHistoryStore get store => _store ??= SearchHistoryStore(db);

/// Runs [write] on a store whose warm-up has read its rows and is held there,
/// the moment a write that skipped the store's queue would commit between the
/// warm-up's read and its end. The table holds [seeded]; the store keeps at
/// most [maxEntries].
///
/// The write must wait behind the warm-up (the table is as it was seeded while
/// the read is held), and when both are done the table and the view must hold
/// [expected], newest first.
Future<void> writeDuringWarm(
  Future<void> Function(SearchHistoryStore store) write, {
  required List<String> expected,
  int maxEntries = 50,
  List<(String, int)> seeded = const [('a', 1), ('b', 2), ('c', 3)],
}) async {
  final held = HeldSelect('search_history');
  addTearDown(held.release);
  final database = AppDatabase(NativeDatabase.memory().interceptWith(held));
  addTearDown(database.close);
  await seed(database, seeded);
  final seededQueries = await queriesOf(database);
  final racing = SearchHistoryStore(
    database,
    maxEntries: maxEntries,
    clock: steppingClock(100),
  );

  held.arm();
  final warming = racing.warm();
  await held.reached;
  expect(racing.isWarm, isFalse);
  final writing = write(racing);
  // A write that skipped the queue would have committed by now.
  await pumpEventQueue();
  expect(
    await queriesOf(database),
    seededQueries,
    reason: 'the write waits behind the warm-up',
  );

  held.release();
  await warming;
  await writing;
  expect(racing.peekAll(), expected);
  expect(await queriesOf(database), expected);
  await expectViewMatches(racing, database);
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

  test('a repeat moves to the front with its new casing', () async {
    await store.add('Dune');
    await store.add('alien');
    await store.add('dune');
    expect(await store.recent(), ['dune', 'alien']);

    final rows = await rowsOf(db);
    expect(rows.keys, unorderedEquals(['dune', 'alien']));
    expect(rows['dune']!.query, 'dune');
    expect(rows['dune']!.usedAtMs, greaterThan(rows['alien']!.usedAtMs));
    await store.warm();
    await expectViewMatches(store, db);
  });

  test('only the newest 50 are kept', () async {
    for (var i = 0; i < 55; i++) {
      await store.add('query $i');
    }
    final newest = [for (var i = 54; i >= 5; i--) 'query $i'];
    expect(await store.recent(), newest);
    expect(await queriesOf(db), newest, reason: 'the table holds 50, not more');
    for (var i = 0; i < 5; i++) {
      expect(newest, isNot(contains('query $i')));
    }
  });

  test('the 51st query pushes out the oldest, and not before', () async {
    for (var i = 0; i < 50; i++) {
      await store.add('q$i');
    }
    expect(await queriesOf(db), hasLength(50));
    expect(await queriesOf(db), contains('q0'));

    await store.add('q50');
    final kept = await queriesOf(db);
    expect(kept, hasLength(50));
    expect(kept, isNot(contains('q0')));
    expect(kept.first, 'q50');
    expect(kept.last, 'q1');

    // A repeat at the bound pushes nothing out.
    await store.add('Q1');
    expect(await queriesOf(db), hasLength(50));
    expect((await store.recent()).first, 'Q1');
    expect(await store.recent(), isNot(contains('q1')));
    expect(await store.recent(), contains('q2'));
  });

  test('a store keeps at most the bound it was given', () async {
    final small = SearchHistoryStore(db, maxEntries: 3, clock: steppingClock());
    for (final query in ['a', 'b', 'c', 'd']) {
      await small.add(query);
    }
    expect(await small.recent(), ['d', 'c', 'b']);

    // The oldest goes by age, whatever its key: a repeat of it brings it back.
    await small.add('B');
    await small.add('e');
    expect(await small.recent(), ['e', 'B', 'd']);

    expect(() => SearchHistoryStore(db, maxEntries: -1), throwsRangeError);
  });

  test('a bound of 0 keeps nothing', () async {
    final none = SearchHistoryStore(db, maxEntries: 0);
    await none.warm();
    await none.add('a');
    expect(await none.recent(), isEmpty);
    expect(none.peekAll(), isEmpty);

    await none.replaceAll(['a', 'b']);
    expect(await none.recent(), isEmpty);
    expect(none.peekAll(), isEmpty);
    expect(await rowsOf(db), isEmpty);
  });

  test('replaceAll keeps the given order', () async {
    await store.replaceAll(['c', 'b', 'a']);
    expect(await store.recent(), ['c', 'b', 'a']);
    await store.warm();
    expect(store.peekAll(), ['c', 'b', 'a']);
    await expectViewMatches(store, db);

    // The order is the list's, not the alphabet's or the last write's.
    await store.replaceAll(['b', 'z', 'a']);
    expect(await store.recent(), ['b', 'z', 'a']);
    expect(store.peekAll(), ['b', 'z', 'a']);
  });

  test('a query is trimmed, and an empty or blank one is dropped', () async {
    await store.add('  Dune \t');
    await store.add('');
    await store.add('   ');
    await store.add('  \n');
    expect(await store.recent(), ['Dune']);
    expect((await rowsOf(db)).keys, ['dune']);

    // Only the ends are trimmed: the inside of a query is kept as typed.
    await store.add('Mad  Max');
    await store.add('mad max');
    expect(await store.recent(), ['mad max', 'Mad  Max', 'Dune']);

    // A padded repeat is a repeat.
    await store.add(' DUNE ');
    expect(await store.recent(), ['DUNE', 'mad max', 'Mad  Max']);
  });

  test('queries fold as Dart\'s toLowerCase folds them', () async {
    await store.add('ÉCOLE');
    await store.add('école');
    // KELVIN SIGN lower-cases to a plain k; DOTLESS I lower-cases to itself, so
    // it is not an i. A fold by upper case, or by ASCII only, splits the first
    // pair and joins the second.
    await store.add('K');
    await store.add('k');
    await store.add('ı');
    await store.add('I');
    expect(await store.recent(), ['I', 'ı', 'k', 'école']);
  });

  test('a repeat of the newest query takes the casing just typed', () async {
    await store.add('dune');
    await store.add('dune');
    expect(await store.recent(), ['dune']);
    await store.add('Dune');
    expect(await store.recent(), ['Dune']);
    expect(await rowsOf(db), hasLength(1));
  });

  test('every add gets a time of its own, from the clock', () async {
    var now = 1700000000000;
    final timed = SearchHistoryStore(
      db,
      clock: () => DateTime.fromMillisecondsSinceEpoch(now),
    );
    await timed.add('a');
    now += 5000;
    await timed.add('b');
    final rows = await rowsOf(db);
    expect(rows['a']!.usedAtMs, 1700000000000);
    expect(rows['b']!.usedAtMs, 1700000005000, reason: 'the clock moved on');
  });

  test('adds in one millisecond keep the order they were made in', () async {
    final stuck = SearchHistoryStore(db, clock: stuckClock(5000));
    for (final query in ['a', 'b', 'c']) {
      await stuck.add(query);
    }
    await stuck.add('A');
    expect(await stuck.recent(), ['A', 'c', 'b']);
    expect(
      {for (final row in (await rowsOf(db)).values) row.usedAtMs},
      hasLength(3),
      reason: 'no two rows share a time',
    );
  });

  test('a clock set back does not put a new query behind older ones', () async {
    var now = 10000;
    final timed = SearchHistoryStore(
      db,
      clock: () => DateTime.fromMillisecondsSinceEpoch(now),
    );
    await timed.add('a');
    now = 2000;
    await timed.add('b');
    await timed.add('c');
    expect(await timed.recent(), ['c', 'b', 'a']);
    await timed.add('A');
    expect(await timed.recent(), ['A', 'c', 'b']);
  });

  test('without a clock the time is the device\'s', () async {
    final before = DateTime.now().millisecondsSinceEpoch;
    await store.add('a');
    final after = DateTime.now().millisecondsSinceEpoch;
    expect((await rowsOf(db))['a']!.usedAtMs, inInclusiveRange(before, after));
  });

  test('remove matches the trimmed, lower-cased query, as v2 did', () async {
    await store.add('Dune');
    await store.add('Alien');
    await store.add('Mad Max');

    await store.remove('  DUNE ');
    expect(await store.recent(), ['Mad Max', 'Alien']);

    // Whole queries only: a prefix, or a part, is not the query.
    await store.remove('mad');
    await store.remove('ien');
    expect(await store.recent(), ['Mad Max', 'Alien']);

    await store.remove('alien');
    expect(await store.recent(), ['Mad Max']);

    // Nothing to remove is no error and no change.
    await store.remove('nothing');
    await store.remove('');
    await store.remove('   ');
    expect(await store.recent(), ['Mad Max']);

    await store.remove('MAD MAX');
    expect(await store.recent(), isEmpty);
    expect(await rowsOf(db), isEmpty);
  });

  test('clear removes every row', () async {
    await store.clear(); // an empty history clears too
    for (final query in ['a', 'b', 'c']) {
      await store.add(query);
    }
    await store.warm();
    await store.clear();
    expect(await store.recent(), isEmpty);
    expect(await rowsOf(db), isEmpty);
    expect(store.peekAll(), isEmpty);

    await store.add('d');
    expect(await store.recent(), ['d']);
    expect(store.peekAll(), ['d']);
  });

  test('replaceAll folds and dedupes, keeps the newest of each, and drops empty strings', () async {
    await store.replaceAll([
      'b',
      '',
      'A',
      'a',
      '   ',
      'B',
      'c',
      'C',
      ' a ',
      '\t',
    ]);
    expect(await store.recent(), ['b', 'A', 'c']);
    final rows = await rowsOf(db);
    expect(rows.keys, unorderedEquals(['a', 'b', 'c']));
    expect(rows['a']!.query, 'A', reason: 'the newest casing');
  });

  test('replaceAll trims what it keeps', () async {
    await store.replaceAll(['  Dune ', 'alien\n']);
    expect(await store.recent(), ['Dune', 'alien']);
    await store.remove('dune'); // so it can be removed again
    expect(await store.recent(), ['alien']);
  });

  test('replaceAll dedupes before it caps, and caps at the bound', () async {
    final small = SearchHistoryStore(db, maxEntries: 3);
    await small.replaceAll(['a', 'A', 'b', 'B', 'c', 'd', 'e']);
    expect(await small.recent(), ['a', 'b', 'c']);

    // The default bound is 50: the first (newest) 50 stay, in order.
    final sixty = [for (var i = 0; i < 60; i++) 'query $i'];
    await store.replaceAll(sixty);
    expect(await store.recent(), sixty.take(50).toList());
    expect(await rowsOf(db), hasLength(50));
    await store.warm();
    expect(store.peekAll(), sixty.take(50).toList());
  });

  test(
    'replaceAll replaces what was there, and an empty list clears',
    () async {
      await store.replaceAll(['b', 'a']);
      await store.replaceAll(['c']);
      expect((await rowsOf(db)).keys, ['c']);
      await store.replaceAll(['a']); // a returns as a new row
      expect(await store.recent(), ['a']);

      await store.replaceAll([]);
      expect(await rowsOf(db), isEmpty);
      await store.replaceAll(['', '  ']);
      expect(await rowsOf(db), isEmpty);
      await store.warm();
      expect(store.peekAll(), isEmpty);
    },
  );

  test('replaceAll gives every row a time of its own, newest first', () async {
    var reads = 0;
    final timed = SearchHistoryStore(
      db,
      clock: () {
        reads++;
        return DateTime.fromMillisecondsSinceEpoch(1700000000000);
      },
    );
    final queries = [for (var i = 0; i < 50; i++) 'query $i'];
    await timed.replaceAll(queries);
    expect(reads, 1);

    final rows = await rowsOf(db);
    final times = [for (final query in queries) rows[query]!.usedAtMs];
    expect(times.first, 1700000000000, reason: 'the newest is stamped now');
    for (var i = 1; i < times.length; i++) {
      expect(times[i], lessThan(times[i - 1]), reason: 'query $i');
    }
  });

  test(
    'a query added after replaceAll comes first, in the same millisecond',
    () async {
      final stuck = SearchHistoryStore(db, clock: stuckClock(5000));
      await stuck.replaceAll(['b', 'a']);
      await stuck.add('c');
      expect(await stuck.recent(), ['c', 'b', 'a']);
      await stuck.replaceAll(await stuck.recent());
      await stuck.add('A');
      expect(await stuck.recent(), ['A', 'c', 'b']);
    },
  );

  test(
    'replaceAll takes the list it is given, not what the list becomes',
    () async {
      final given = ['b', 'a'];
      final writing = store.replaceAll(given);
      given
        ..clear()
        ..add('z');
      await writing;
      expect(await store.recent(), ['b', 'a']);
    },
  );

  test('after any sequence of writes the list is the one v2 would hold', () async {
    const words = [
      'dune',
      'Dune',
      'DUNE',
      ' dune ',
      'alien',
      'Alien',
      'mad max',
      'Mad Max',
      'ÉCOLE',
      'école',
      '',
      '   ',
      'a',
      'A',
      'b',
      'B',
      'c',
      'd',
      'e',
      'f',
    ];
    final random = math.Random(8);
    final small = SearchHistoryStore(db, maxEntries: 5);
    await small.warm();
    var model = <String>[];
    for (var step = 0; step < 400; step++) {
      final word = words[random.nextInt(words.length)];
      final roll = random.nextInt(25);
      final String what;
      if (roll == 0) {
        what = 'clear';
        model = [];
        await small.clear();
      } else if (roll < 6) {
        what = 'remove "$word"';
        model = v2Remove(model, word);
        await small.remove(word);
      } else {
        what = 'add "$word"';
        model = v2Add(model, word, max: 5);
        await small.add(word);
      }
      expect(await small.recent(), model, reason: 'step $step: $what');
      expect(small.peekAll(), model, reason: 'step $step: $what (view)');
      if (step % 7 == 0) {
        // What a set of v2's list does, once the adapter backs it: the list as
        // it is.
        await small.replaceAll(model);
        expect(await small.recent(), model, reason: 'step $step: replaceAll');
        expect(small.peekAll(), model, reason: 'step $step: replaceAll (view)');
      }
    }
  });

  test(
    'replaceAll alone also keeps v2\'s list, as the adapter writes it',
    () async {
      const words = ['x', 'X', 'y', 'Y', 'z', 'w', 'v', 'u', ' x ', '', 'q'];
      final random = math.Random(21);
      await store.warm();
      var model = <String>[];
      for (var step = 0; step < 200; step++) {
        final word = words[random.nextInt(words.length)];
        model = random.nextInt(5) == 0
            ? v2Remove(model, word)
            : v2Add(model, word, max: 5);
        await store.replaceAll(model);
        expect(await store.recent(), model, reason: 'step $step');
        expect(store.peekAll(), model, reason: 'step $step (view)');
      }
    },
  );

  test(
    'recent takes the newest limit, and a negative limit is refused',
    () async {
      final stepping = SearchHistoryStore(db, clock: steppingClock());
      for (var i = 1; i <= 5; i++) {
        await stepping.add('q$i');
      }
      expect(await stepping.recent(limit: 2), ['q5', 'q4']);
      expect(await stepping.recent(limit: 0), isEmpty);
      expect(await stepping.recent(limit: 100), ['q5', 'q4', 'q3', 'q2', 'q1']);
      expect(await stepping.recent(), hasLength(5));
      expect(await stepping.watchRecent(limit: 3).first, ['q5', 'q4', 'q3']);
      await expectLater(stepping.recent(limit: -1), throwsRangeError);
      expect(() => stepping.watchRecent(limit: -1), throwsRangeError);

      final listed = await stepping.recent();
      expect(() => listed.add('x'), throwsUnsupportedError);
    },
  );

  test(
    'recent and watchRecent list 50 queries unless told otherwise',
    () async {
      // 60 rows, past the bound a store keeps, written directly.
      await seed(db, [for (var i = 0; i < 60; i++) ('query $i', i)]);
      final newest = [for (var i = 59; i >= 10; i--) 'query $i'];
      expect(await store.recent(), newest);
      expect(await store.watchRecent().first, newest);
    },
  );

  test('watchRecent emits each different list, not each write', () async {
    final seen = <List<String>>[];
    final subscription = store.watchRecent(limit: 2).listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    await store.add('a');
    await pumpEventQueue();
    await store.add('b');
    await pumpEventQueue();
    await store.add('b'); // the same list again
    await pumpEventQueue();
    await store.add('c'); // pushes a out of the top two
    await pumpEventQueue();
    await store.remove('nothing');
    await pumpEventQueue();
    await store.add('a');
    await pumpEventQueue();
    // replaceAll deletes and writes in one transaction: no half-way list shows.
    await store.replaceAll(['q', 'p', 'o']);
    await pumpEventQueue();
    await store.clear();
    await pumpEventQueue();

    expect(seen, [
      <String>[],
      ['a'],
      ['b', 'a'],
      ['c', 'b'],
      ['a', 'c'],
      ['q', 'p'],
      <String>[],
    ]);
  });

  test('peeks agree with the database and throw before warm', () async {
    final small = SearchHistoryStore(db, maxEntries: 4, clock: steppingClock());
    await small.add('a');
    expect(small.isWarm, isFalse);
    expect(small.peekAll, throwsStateError);

    await small.warm();
    expect(small.isWarm, isTrue);
    Future<void> check(String step) => expectViewMatches(small, db, step: step);
    await check('warm');
    expect(small.peekAll(), ['a']);

    final steps = <String, Future<void> Function()>{
      'a new query': () => small.add('b'),
      'a repeat in new casing': () => small.add('A'),
      'the newest again': () => small.add('A'),
      'a blank query': () => small.add('   '),
      'two more queries': () async {
        await small.add('c');
        await small.add('d');
      },
      'a query past the bound': () => small.add('e'),
      'a repeat of the oldest': () => small.add('C'),
      'remove': () => small.remove('E'),
      'remove what is not there': () => small.remove('nothing'),
      'replaceAll': () => small.replaceAll(['z', 'Y', 'y', '', 'x', 'w', 'v']),
      'a query after replaceAll': () => small.add('Z'),
      'replaceAll with the same list': () => small.replaceAll(['Z', 'Y']),
      'clear': small.clear,
      'a query after clear': () => small.add('f'),
      'replaceAll to nothing': () => small.replaceAll(const []),
    };
    for (final MapEntry(key: step, value: write) in steps.entries) {
      await write();
      await check(step);
    }
  });

  test('every peek before warm throws an error that names the store', () {
    expect(store.peekAll, throwsNotWarm('SearchHistoryStore'));
  });

  test('peekAll cannot be modified', () async {
    await store.add('a');
    await store.warm();
    expect(() => store.peekAll().add('x'), throwsUnsupportedError);
    expect(store.peekAll(), ['a']);
  });

  test('a failed warm leaves the view cold, and can be tried again', () async {
    await store.add('a');
    await db.customStatement('ALTER TABLE search_history RENAME TO hidden');
    await expectLater(store.warm(), throwsA(anything));
    expect(store.isWarm, isFalse);
    expect(store.peekAll, throwsStateError);

    await db.customStatement('ALTER TABLE hidden RENAME TO search_history');
    await store.warm();
    expect(store.peekAll(), ['a']);
  });

  test('warm reads the table in pages of 500 rows', () async {
    final log = SelectLog();
    final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(counted.close);
    // 1,200 rows, past the bound a store keeps: two full pages, then the short
    // page that ends the read.
    await seed(counted, [for (var i = 0; i < 1200; i++) ('query $i', i)]);
    log.statements.clear();

    final paged = SearchHistoryStore(counted);
    await paged.warm();
    expect(log.statements, hasLength(3), reason: log.statements.join('\n'));
    expect(paged.peekAll(), hasLength(1200));
    expect(paged.peekAll().first, 'query 1199');
  });

  test('rows tied in time come in ascending folded order', () async {
    // Only an import that stamped its rows alike can leave a tie. The order must
    // not depend on which row was written first, or on the view.
    await seed(db, [('b', 5), ('a', 5), ('c', 5), ('d', 6)]);
    expect(await store.recent(), ['d', 'a', 'b', 'c']);
    expect(await store.watchRecent().first, ['d', 'a', 'b', 'c']);
    await store.warm();
    expect(store.peekAll(), ['d', 'a', 'b', 'c']);
  });

  test('an add that lands while the warm-up reads is in the view', () async {
    await writeDuringWarm(
      (s) => s.add('new'),
      expected: ['new', 'c', 'b', 'a'],
    );
  });

  test('an add that prunes while the warm-up reads takes the pruned rows out of the view', () async {
    await writeDuringWarm(
      (s) => s.add('new'),
      maxEntries: 3,
      seeded: [
        for (final (i, q) in ['a', 'b', 'c', 'd', 'e', 'f'].indexed) (q, i),
      ],
      expected: ['new', 'f', 'e'],
    );
  });

  test('a remove that lands while the warm-up reads is in the view', () async {
    await writeDuringWarm((s) => s.remove('B'), expected: ['c', 'a']);
  });

  test('a clear that lands while the warm-up reads is in the view', () async {
    await writeDuringWarm((s) => s.clear(), expected: []);
  });

  test(
    'a replaceAll that lands while the warm-up reads is in the view',
    () async {
      await writeDuringWarm(
        (s) => s.replaceAll(['x', 'C', 'c']),
        expected: ['x', 'C'],
      );
    },
  );

  test('the view holds the rows the database returned, which can differ from the query given', () async {
    // The database keeps text as UTF-8, and a lone surrogate cannot be: it comes
    // back as U+FFFD. So the row returned is not the query given, and a view
    // built from the query would not be what the database holds.
    await store.warm();
    await store.add('a\uD800b');
    expect(await store.recent(), ['a�b']);
    expect(store.peekAll(), ['a�b']);

    await store.add('A\uD800B');
    expect(await store.recent(), ['A�B']);
    expect(store.peekAll(), ['A�B']);
    await store.remove('a\uD800b');
    expect(store.peekAll(), isEmpty);
    await store.replaceAll(['c\uD800d']);
    expect(store.peekAll(), ['c�d']);
    await expectViewMatches(store, db);
  });

  test('a failed write leaves the view as it was', () async {
    final small = SearchHistoryStore(db, maxEntries: 3, clock: steppingClock());
    for (final query in ['a', 'b', 'c']) {
      await small.add(query);
    }
    await small.warm();
    final before = await rowsOf(db);
    Future<void> expectUnchanged(String name) async {
      expect(await rowsOf(db), before, reason: '$name: database');
      expect(small.peekAll(), ['c', 'b', 'a'], reason: '$name: view');
    }

    // From here SQLite refuses every INSERT. A replaceAll has deleted the rows
    // by then, so its transaction must bring them back.
    await db.customStatement(
      'CREATE TRIGGER refuse_insert BEFORE INSERT ON search_history '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    final inserts = <String, Future<void> Function()>{
      'add a new query': () => small.add('d'),
      'add a repeat': () => small.add('A'),
      'replaceAll': () => small.replaceAll(['x', 'y']),
    };
    for (final MapEntry(key: name, value: write) in inserts.entries) {
      await expectLater(write(), throwsA(anything), reason: name);
      await expectUnchanged(name);
    }
    await db.customStatement('DROP TRIGGER refuse_insert');

    // From here SQLite refuses every DELETE. An add past the bound has inserted
    // its row by then, so its transaction must take that back.
    await db.customStatement(
      'CREATE TRIGGER refuse_delete BEFORE DELETE ON search_history '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    final deletes = <String, Future<void> Function()>{
      'remove': () => small.remove('b'),
      'clear': small.clear,
      'replaceAll': () => small.replaceAll(['x']),
      'add past the bound': () => small.add('d'),
    };
    for (final MapEntry(key: name, value: write) in deletes.entries) {
      await expectLater(write(), throwsA(anything), reason: name);
      await expectUnchanged(name);
    }
    await db.customStatement('DROP TRIGGER refuse_delete');

    // The failures leave the store working.
    await small.add('d');
    expect(small.peekAll(), ['d', 'c', 'b']);
    expect(await small.recent(), ['d', 'c', 'b']);
    await expectViewMatches(small, db);
  });

  test('a failed write while cold leaves the table as it was, and warm finds it so', () async {
    await store.add('a');
    await db.customStatement(
      'CREATE TRIGGER refuse_insert BEFORE INSERT ON search_history '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(store.add('b'), throwsA(anything));
    await expectLater(store.replaceAll(['b']), throwsA(anything));
    await db.customStatement('DROP TRIGGER refuse_insert');
    await store.warm();
    expect(store.peekAll(), ['a']);
  });

  test(
    'warming and rewriting a full history keeps the isolate responsive',
    () async {
      final file = openFile('gap.db');
      final queries = [for (var i = 0; i < 50; i++) 'query number $i'];
      final writer = SearchHistoryStore(file);

      final gap = await lowestMaxHold(() async {
        await writer.replaceAll(queries);
        await SearchHistoryStore(file).warm();
        await writer.add('one more');
      });
      expect(gap, lessThan(kFrameBudget));
      expect(await writer.recent(), hasLength(50));
    },
  );
}
