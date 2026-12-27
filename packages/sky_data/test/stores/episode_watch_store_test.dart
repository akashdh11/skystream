import 'dart:async' show StreamIterator, unawaited;
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show ApplyInterceptor, TableOrViewStatements;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:sky_data/sky_data.dart';
// The generated companions, to seed rows faster than the store writes them.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_test/sky_test.dart';

import '../support/held_select.dart';
import '../support/not_warm.dart';
import '../support/open_file.dart';
import '../support/select_log.dart';

/// A key that sorts as its number does.
String markKey(int i) => 'k${i.toString().padLeft(5, '0')}';

/// [count] marks named [prefix]00000, [prefix]00001, and so on.
Map<String, bool> marks(String prefix, int count, {bool watched = true}) => {
  for (var i = 0; i < count; i++)
    '$prefix${i.toString().padLeft(5, '0')}': watched,
};

/// A clock that reads one millisecond later each time it is read, from [first].
DateTime Function() steppingClock([int first = 1]) {
  var next = first;
  return () => DateTime.fromMillisecondsSinceEpoch(next++);
}

/// Writes [count] marks (k00000 and up, all watched) at time [at], faster than
/// the store does.
Future<void> seed(AppDatabase db, int count, {int at = 0}) => db.batch((b) {
  b.insertAll(db.episodeWatchOverrides, [
    for (var i = 0; i < count; i++)
      EpisodeWatchOverridesCompanion.insert(
        key: markKey(i),
        watched: true,
        updatedAtMs: at,
      ),
  ]);
});

/// Every row of the table, by key.
Future<Map<String, EpisodeWatchOverrideRow>> rowsOf(AppDatabase db) async => {
  for (final row in await db.select(db.episodeWatchOverrides).get())
    row.key: row,
};

Future<int> countOf(AppDatabase db) =>
    db.episodeWatchOverrides.count().getSingle();

/// Checks the synchronous view against the database: every row, and each of
/// [keys] whether the database has it or not (a key the database no longer
/// has must be gone from the view too).
Future<void> expectViewMatches(
  EpisodeWatchStore store,
  AppDatabase db,
  Iterable<String> keys, {
  String? step,
}) async {
  final rows = await rowsOf(db);
  final mismatches = <String>[];
  for (final key in {...rows.keys, ...keys}) {
    final inView = store.peek(key);
    final inDatabase = rows[key]?.watched;
    if (inView != inDatabase) {
      mismatches.add('$key: view $inView, database $inDatabase');
    }
  }
  expect(mismatches, isEmpty, reason: step);
}

/// The test's in-memory database and a store over it, made on first use: a
/// test on a database file then opens no second database, which drift's debug
/// build would warn about. The store reads a stepping clock, so each write is
/// one millisecond later than the one before.
AppDatabase? _memory;
EpisodeWatchStore? _store;
AppDatabase get db => _memory ??= AppDatabase.memory();
EpisodeWatchStore get store =>
    _store ??= EpisodeWatchStore(db, clock: steppingClock());

void main() {
  tearDown(() async {
    await _memory?.close();
    _memory = null;
    _store = null;
  });

  test(
    'putAll writes many marks in one transaction and the view follows',
    () async {
      await store.warm();
      await store.putAll({'a': true, 'b': false});
      expect(store.peek('a'), isTrue);
      expect(store.peek('b'), isFalse);
      expect(store.peek('c'), isNull);
      expect(await store.get('a'), isTrue);
      expect(await store.get('b'), isFalse);
      expect(await store.get('c'), isNull);
      expect(await countOf(db), 2);
    },
  );

  group('marksOf', () {
    test('gives the marks with their times, and nothing for a key without '
        'one', () async {
      await store.putAll({'a': true, 'other': true});
      await store.putAll({'b': false});
      expect(await store.marksOf(['a', 'b', 'c', 'a']), {
        'a': (watched: true, atMs: 1),
        'b': (watched: false, atMs: 2),
      });
      expect(await store.marksOf(const []), isEmpty);
    });

    test('has no half of a write that is asked for while it reads', () async {
      final held = HeldSelect('episode_watch_overrides');
      final slow = AppDatabase(NativeDatabase.memory().interceptWith(held));
      addTearDown(slow.close);
      await seed(slow, 1300);
      final marks = EpisodeWatchStore(slow, clock: steppingClock());
      held.arm();
      final asked = marks.marksOf([for (var i = 0; i < 1300; i++) markKey(i)]);
      await held.reached;
      final written = marks.putAll({markKey(0): false, markKey(1299): false});
      held.release();
      final told = await asked;
      expect(told, hasLength(1300));
      expect(
        (told[markKey(0)]!.watched, told[markKey(1299)]!.watched),
        (true, true),
      );
      await written;
      expect(
        (await marks.marksOf([markKey(1299)])).values.single.watched,
        isFalse,
      );
    });
  });

  group('watchKeys', () {
    test('gives the marks that are there on listen, with their times, then '
        'each change', () async {
      await store.putAll({'a': true});
      await store.putAll({'b': false, 'other': true});
      final told = StreamIterator(store.watchKeys(['a', 'b', 'c', 'a']));
      addTearDown(told.cancel);
      await told.moveNext();
      expect(told.current, {
        'a': (watched: true, atMs: 1),
        'b': (watched: false, atMs: 2),
      });
      await store.putAll({'c': true});
      await told.moveNext();
      expect(told.current, {
        'a': (watched: true, atMs: 1),
        'b': (watched: false, atMs: 2),
        'c': (watched: true, atMs: 3),
      });
      // The same mark at a later time is news: what was watched since counts
      // again.
      await store.putAll({'a': true});
      await told.moveNext();
      expect(told.current['a'], (watched: true, atMs: 4));
    });

    test('says nothing for another title\'s mark', () async {
      final told = <Map<String, EpisodeMark>>[];
      final heard = store.watchKeys(['a']).listen(told.add);
      addTearDown(heard.cancel);
      await pumpEventQueue();
      await store.putAll({'other': true});
      await pumpEventQueue();
      expect(told, [isEmpty]);
      await store.putAll({'a': true});
      await pumpEventQueue();
      expect(told, hasLength(2));
    });

    test('of no key is empty at once', () async {
      expect(await store.watchKeys(const []).first, isEmpty);
    });

    test('of more keys than one query asks for has them all, in as many '
        'queries as it takes', () async {
      final log = SelectLog();
      final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(logged.close);
      await seed(logged, 1300, at: 7);
      log.statements.clear();
      final marks = await EpisodeWatchStore(logged)
          .watchKeys([for (var i = 0; i < 1300; i += 2) markKey(i)])
          .first;
      expect(marks, hasLength(650));
      expect(marks[markKey(1298)], (watched: true, atMs: 7));
      expect(log.statements, hasLength(2));
    });

    test('never tells half of a write that lands while it reads', () async {
      final held = HeldSelect('episode_watch_overrides');
      final slow = AppDatabase(NativeDatabase.memory().interceptWith(held));
      addTearDown(slow.close);
      await seed(slow, 1300);
      final marks = EpisodeWatchStore(slow, clock: steppingClock());
      held.arm();
      final first = marks.watchKeys([
        for (var i = 0; i < 1300; i++) markKey(i),
      ]).first;
      // The first 500 have been read, and the last of them not.
      await held.reached;
      await marks.putAll({markKey(0): false, markKey(1299): false});
      held.release();
      final told = await first;
      expect(
        (told[markKey(0)]!.watched, told[markKey(1299)]!.watched),
        (false, false),
      );
    });

    test('tells a write that lands during a read that then fails', () async {
      final held = HeldSelect('episode_watch_overrides');
      final log = SelectLog();
      final slow = AppDatabase(
        NativeDatabase.memory().interceptWith(log).interceptWith(held),
      );
      addTearDown(slow.close);
      await seed(slow, 1);
      final marks = EpisodeWatchStore(slow, clock: steppingClock());
      final told = <Map<String, EpisodeMark>>[];
      final failures = <Object>[];
      held.arm();
      final heard = marks
          .watchKeys([markKey(0)])
          .listen(told.add, onError: failures.add);
      addTearDown(heard.cancel);
      await held.reached;
      await marks.putAll({markKey(0): false});
      log.statements.clear();
      held.fail();
      await pumpEventQueue();
      expect(failures, hasLength(1));
      expect(told.single[markKey(0)]!.watched, isFalse);
      expect(log.statements, hasLength(1), reason: 'it reads once more');
    });

    test('a read that fails is not tried again by itself', () async {
      final held = HeldSelect('episode_watch_overrides');
      final log = SelectLog();
      final slow = AppDatabase(
        NativeDatabase.memory().interceptWith(log).interceptWith(held),
      );
      addTearDown(slow.close);
      await seed(slow, 1);
      final failures = <Object>[];
      held.arm();
      final heard = EpisodeWatchStore(slow)
          .watchKeys([markKey(0)])
          .listen((_) {}, onError: failures.add);
      addTearDown(heard.cancel);
      await held.reached;
      log.statements.clear();
      held.fail();
      await pumpEventQueue();
      expect(failures, hasLength(1));
      expect(log.statements, isEmpty);
    });

    test('reads nothing while its listener is paused, and once when it goes '
        'on', () async {
      final log = SelectLog();
      final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(logged.close);
      final marks = EpisodeWatchStore(logged, clock: steppingClock());
      final told = <Map<String, EpisodeMark>>[];
      final heard = marks.watchKeys(['a', 'b']).listen(told.add);
      addTearDown(heard.cancel);
      await pumpEventQueue();
      expect(told, [isEmpty]);
      heard.pause();
      await seed(logged, 1);
      await marks.putAll({'a': true});
      await marks.putAll({'b': true});
      await pumpEventQueue();
      expect(told, hasLength(1));
      log.statements.clear();
      heard.resume();
      await pumpEventQueue();
      expect(told, hasLength(2));
      expect(told.last.keys, unorderedEquals(['a', 'b']));
      expect(log.statements, hasLength(1));
    });

    test('a mark that is pruned is gone', () async {
      final small = EpisodeWatchStore(
        db,
        maxEntries: 1,
        clock: steppingClock(),
      );
      await small.putAll({'a': true});
      await small.putAll({'b': true});
      final told = StreamIterator(small.watchKeys(['a', 'b']));
      addTearDown(told.cancel);
      await told.moveNext();
      expect(told.current.keys, unorderedEquals(['a', 'b']));
      await small.prune();
      await told.moveNext();
      expect(told.current.keys, ['b']);
    });

    test('asks for nothing more once nobody listens', () async {
      final log = SelectLog();
      final logged = AppDatabase(NativeDatabase.memory().interceptWith(log));
      addTearDown(logged.close);
      final heard = EpisodeWatchStore(logged)
          .watchKeys([markKey(0)])
          .listen((_) {});
      await pumpEventQueue();
      await heard.cancel();
      log.statements.clear();
      await seed(logged, 1);
      await pumpEventQueue();
      expect(log.statements, isEmpty);
    });
  });

  group('a change', () {
    /// Every mark with its time.
    Future<Map<String, EpisodeMark>> told() async => {
      for (final MapEntry(:key, :value) in (await rowsOf(db)).entries)
        key: (watched: value.watched, atMs: value.updatedAtMs),
    };

    for (final warm in [false, true]) {
      test('gives back what it replaced, the old times and "no mark" with it, '
          '${warm ? 'warm' : 'cold'}', () async {
        if (warm) await store.warm();
        await store.putAll({'seen': true, 'unseen': false}); // at 1
        await store.putAll({'other': true}); // at 2
        final before = await told();

        final change = await store.change({
          'seen': true,
          'unseen': true,
          'new': true,
        }); // at 3
        expect(await told(), {
          'seen': (watched: true, atMs: 3),
          'unseen': (watched: true, atMs: 3),
          'new': (watched: true, atMs: 3),
          'other': (watched: true, atMs: 2),
        });

        await store.takeBack(change);
        expect(await told(), before);
        await store.warm();
        await expectViewMatches(store, db, ['new', ...before.keys]);
      });
    }

    test('leaves alone what was marked since, the same way or the other, and '
        'what has gone', () async {
      await store.warm();
      await store.putAll({'a': false, 'b': false, 'c': false}); // at 1
      final change = await store.change({
        'a': true,
        'b': true,
        'c': true,
        'd': true,
      }); // at 2
      await store.putAll({'a': false}); // at 3
      await store.putAll({'b': true}); // at 4
      await db.customStatement(
        "DELETE FROM episode_watch_overrides WHERE \"key\" = 'c'",
      );

      await store.takeBack(change);
      expect(await told(), {
        'a': (watched: false, atMs: 3),
        'b': (watched: true, atMs: 4),
      });
    });

    test('taken back twice changes nothing more', () async {
      final change = await store.change({'a': true});
      await store.takeBack(change);
      await store.takeBack(change);
      expect(await told(), isEmpty);
    });

    test('of nothing writes nothing', () async {
      final change = await store.change({});
      await store.takeBack(change);
      expect(await told(), isEmpty);
    });

    test('is heard by who watches, and so is taking it back', () async {
      final marks = StreamIterator(store.watchKeys(['a']));
      addTearDown(marks.cancel);
      expect(await marks.moveNext(), isTrue);
      expect(marks.current, isEmpty);
      final change = await store.change({'a': true});
      expect(await marks.moveNext(), isTrue);
      expect(marks.current, {'a': (watched: true, atMs: 1)});
      await store.takeBack(change);
      expect(await marks.moveNext(), isTrue);
      expect(marks.current, isEmpty);
    });

    test('of 1,200 marks, and taking it back, keep the isolate responsive, '
        'and miss none', () async {
      final file = openFile('change.db');
      final big = EpisodeWatchStore(file, clock: steppingClock(100));
      await big.warm();
      await big.putAll(marks('m', 600, watched: false));
      final before = await rowsOf(file);
      final all = marks('m', 1200);

      final gap = await lowestMaxHold(() async {
        final change = await big.change(all);
        expect(big.peek('m01199'), isTrue);
        await big.takeBack(change);
      });
      expect(gap, lessThan(kFrameBudget));
      expect(await rowsOf(file), before);
      await expectViewMatches(big, file, all.keys);
    });

    test('that fails half way is not there, nor is half of one taken '
        'back', () async {
      await store.warm();
      await store.putAll(marks('a', 300, watched: false)); // at 1
      final before = await rowsOf(db);
      await db.customStatement(
        'CREATE TRIGGER refuse_poison BEFORE INSERT ON episode_watch_overrides '
        'WHEN NEW."key" = \'poison\' '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
      await expectLater(
        store.change({...marks('a', 300), 'poison': true}),
        throwsA(anything),
      );
      expect(await rowsOf(db), before);
      await expectViewMatches(store, db, [...before.keys, 'poison']);

      final change = await store.change({...marks('a', 300), 'z': true});
      final after = await rowsOf(db);
      await db.customStatement(
        'CREATE TRIGGER refuse_delete BEFORE DELETE ON episode_watch_overrides '
        'WHEN OLD."key" = \'z\' '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
      await expectLater(store.takeBack(change), throwsA(anything));
      expect(await rowsOf(db), after);
      await expectViewMatches(store, db, after.keys);
    });
  });

  test('a mark is kept as it is, under the key v2 derived', () async {
    // v2's key: the sha256 hex of the title's URL and the episode's identity
    // (episode_watch_repository.dart:45-51 at f5523ae0). It cannot be
    // reversed, so the store must neither shorten nor change it.
    final v2Key = sha256
        .convert(utf8.encode('https://p.test/show|1:2:none'))
        .toString();
    expect(v2Key, hasLength(64));
    await store.putAll({v2Key: true});
    expect(await store.get(v2Key), isTrue);
    expect((await rowsOf(db)).keys, [v2Key]);

    // Any text is a key: nothing about it is folded, cut or changed.
    final odd = ['Mixed-Case', 'ÉCOLE é 😀', 'x' * 300];
    await store.putAll({for (final key in odd) key: false});
    for (final key in odd) {
      expect(await store.get(key), isFalse, reason: key);
    }
    expect((await rowsOf(db)).keys, unorderedEquals([v2Key, ...odd]));
  });

  test(
    'a mark\'s key is v2\'s, but for an entry without a number of its own',
    () {
      const show = 'https://p.test/show';
      Episode entry(
        int number, {
        String name = 'Pilot',
        String url = 'https://p.test/1',
        DubStatus dub = DubStatus.none,
        bool isPlace = false,
        int? inV2,
        int? seasonInV2,
      }) => Episode(
        name: name,
        url: url,
        season: 1,
        episode: number,
        dubStatus: dub,
        numberIsPlace: isPlace,
        v2Number: inV2,
        v2Season: seasonInV2,
      );
      String v2(String own) =>
          sha256.convert(utf8.encode('$show|$own')).toString();

      expect(episodeMarkKey(show, entry(2)), v2('1:2:none'));
      expect(
        episodeMarkKey(show, entry(2, dub: DubStatus.dubbed)),
        v2('1:2:dubbed'),
      );
      expect(
        episodeMarkKey(show, entry(2, url: 'moved', name: 'Renamed')),
        v2('1:2:none'),
        reason: 'its address and its name can change',
      );
      expect(
        episodeMarkKey(show, entry(0)),
        v2('https://p.test/1:Pilot:none'),
        reason: 'no number at all',
      );
      // Its place in the list, which the next entry above it takes over.
      expect(
        episodeMarkKey(show, entry(1, isPlace: true)),
        v2('https://p.test/1:Pilot:none'),
      );
      expect(
        episodeMarkKey(show, entry(2, isPlace: true)),
        episodeMarkKey(show, entry(1, isPlace: true)),
      );
      // v2 took the place in the whole list for a number.
      expect(
        episodeMarkKeyByPlace(show, entry(2, isPlace: true, inV2: 7)),
        v2('1:7:none'),
      );
      expect(
        episodeMarkKeyByPlace(show, entry(2, isPlace: true)),
        isNull,
        reason: 'another one has that number for its own',
      );
      expect(episodeMarkKeyByPlace(show, entry(2)), isNull);
      expect(episodeMarkKeyByPlace(show, entry(0)), isNull);
      // Or had it in another season.
      expect(
        episodeMarkKeyByPlace(show, entry(2, inV2: 2, seasonInV2: 0)),
        v2('0:2:none'),
      );
    },
  );

  test('a later mark replaces an earlier one', () async {
    await store.warm();
    await store.putAll({'a': true});
    expect(await store.get('a'), isTrue);

    await store.putAll({'a': false});
    expect(await store.get('a'), isFalse);
    expect(store.peek('a'), isFalse);

    await store.putAll({'a': true});
    expect(await store.get('a'), isTrue);
    expect(store.peek('a'), isTrue);
    expect(await countOf(db), 1, reason: 'one row for one mark');
  });

  test('every mark of one putAll gets one time, read from the clock', () async {
    var reads = 0;
    final stamped = EpisodeWatchStore(
      db,
      clock: () {
        reads++;
        return DateTime.fromMillisecondsSinceEpoch(1700000000000 + reads);
      },
    );
    // More marks than one write chunk holds, so a clock read per chunk shows.
    await stamped.putAll(marks('m', 600));
    expect(reads, 1);
    expect((await rowsOf(db)).values.map((row) => row.updatedAtMs).toSet(), {
      1700000000001,
    });

    await stamped.putAll({'m00000': false, 'new': true});
    expect(reads, 2);
    final rows = await rowsOf(db);
    expect(rows['m00000']!.updatedAtMs, 1700000000002);
    expect(rows['m00000']!.watched, isFalse);
    expect(rows['new']!.updatedAtMs, 1700000000002);
    expect(rows['m00001']!.updatedAtMs, 1700000000001, reason: 'untouched');
  });

  test('without a clock the time is the device\'s', () async {
    final before = DateTime.now().millisecondsSinceEpoch;
    await EpisodeWatchStore(db).putAll({'a': true});
    final after = DateTime.now().millisecondsSinceEpoch;
    final at = (await rowsOf(db))['a']!.updatedAtMs;
    expect(at, inInclusiveRange(before, after));
  });

  test(
    'putAll takes the marks it is given, not what the map becomes',
    () async {
      final given = {'a': true};
      final writing = store.putAll(given);
      given['a'] = false;
      given['b'] = true;
      await writing;
      expect(await store.get('a'), isTrue);
      expect(await store.get('b'), isNull);
    },
  );

  test('a putAll with no marks does nothing, not even a prune', () async {
    var reads = 0;
    final small = EpisodeWatchStore(
      db,
      maxEntries: 3,
      clock: () => DateTime.fromMillisecondsSinceEpoch(++reads),
    );
    await seed(db, 1010); // over the trigger of 3 + 1,000
    await small.putAll({});
    expect(reads, 0);
    expect(await countOf(db), 1010);
  });

  test(
    'the view holds the rows the database returned, not the marks asked for',
    () async {
      await store.warm();
      // A trigger that rewrites one mark as it is written, so that what SQLite
      // holds is not what was asked for.
      await db.customStatement(
        'CREATE TRIGGER rewrite AFTER INSERT ON episode_watch_overrides '
        'WHEN NEW."key" = \'rewritten\' '
        'BEGIN UPDATE episode_watch_overrides SET watched = 0 '
        'WHERE "key" = NEW."key"; END',
      );
      await store.putAll({'rewritten': true, 'plain': true});
      expect(await store.get('rewritten'), isFalse);
      expect(store.peek('rewritten'), isFalse);
      expect(store.peek('plain'), isTrue);
      await expectViewMatches(store, db, ['rewritten', 'plain']);
    },
  );

  test('prune keeps the newest 20,000 marks', () async {
    final big = EpisodeWatchStore(db, clock: steppingClock());
    await big.warm();
    // The ten oldest marks sit in the middle of the key range, so that neither
    // ascending nor descending key order would pick them. 20,010 marks are 990
    // short of the trigger (21,000), so no write prunes.
    await big.putAll({for (var i = 10000; i < 10010; i++) markKey(i): true});
    for (final (from, to) in [
      (0, 5000),
      (5000, 10000),
      (10010, 15010),
      (15010, 20010),
    ]) {
      await big.putAll({for (var i = from; i < to; i++) markKey(i): i.isEven});
    }
    expect(await countOf(db), 20010);

    expect(await big.prune(), 10);
    expect(await countOf(db), 20000);
    for (var i = 10000; i < 10010; i++) {
      expect(await big.get(markKey(i)), isNull, reason: markKey(i));
    }
    expect(await big.get(markKey(9999)), isFalse);
    expect(await big.get(markKey(10010)), isTrue);
    expect(await big.get(markKey(20009)), isFalse);
    await expectViewMatches(big, db, [
      for (var i = 0; i < 20010; i++) markKey(i),
    ]);

    expect(await big.prune(), 0);
    expect(() => EpisodeWatchStore(db, maxEntries: -1), throwsRangeError);
  });

  test('prune keeps the newest marks, ties kept by key', () async {
    final small = EpisodeWatchStore(db, maxEntries: 3, clock: steppingClock());
    await small.warm();
    await small.putAll({'old': true}); // time 1
    await small.putAll({'d': true, 'b': false, 'c': true, 'a': true}); // time 2
    await small.putAll({'new': false}); // time 3

    // Newest first: new, then the tie a, b, c, d, then old. Three stay: of the
    // tie, the smaller keys.
    expect(await small.prune(), 3);
    expect((await rowsOf(db)).keys.toSet(), {'new', 'a', 'b'});
    expect(small.peek('new'), isFalse);
    expect(small.peek('b'), isFalse);
    expect(small.peek('c'), isNull);
    expect(small.peek('old'), isNull);
    await expectViewMatches(small, db, ['old', 'a', 'b', 'c', 'd', 'new']);
  });

  test('putAll prunes once the marks pass the bound by 5 %', () async {
    // The slack is fixed at 1,000, so the trigger is 3 + 1,000.
    final small = EpisodeWatchStore(db, maxEntries: 3, clock: steppingClock());
    await small.warm();
    await small.putAll(marks('a', 1000)); // time 1
    await small.putAll(marks('b', 3)); // time 2
    expect(await countOf(db), 1003, reason: '3 + 1,000 is not over the bound');
    expect(small.peek('a00000'), isTrue);

    await small.putAll({'c': true}); // time 3: 1,004 marks
    // The bound holds exactly: the newest mark, then of the tie at time 2 the
    // smaller keys.
    expect((await rowsOf(db)).keys.toSet(), {'c', 'b00000', 'b00001'});
    await expectViewMatches(small, db, [
      ...marks('a', 1000).keys,
      ...marks('b', 3).keys,
      'c',
    ]);
  });

  test(
    'the prune a putAll sets off keeps to the bound even for its own marks',
    () async {
      // One putAll of more marks than the bound allows: they share one time, so
      // the smaller keys stay.
      final small = EpisodeWatchStore(
        db,
        maxEntries: 2,
        clock: steppingClock(),
      );
      await small.warm();
      await small.putAll(marks('x', 1003));
      expect((await rowsOf(db)).keys.toSet(), {'x00000', 'x00001'});
      await expectViewMatches(small, db, marks('x', 1003).keys);
    },
  );

  test('peeks agree with the database and throw before warm', () async {
    final small = EpisodeWatchStore(db, maxEntries: 2, clock: steppingClock());
    await small.putAll({'a': true});
    expect(small.isWarm, isFalse);
    expect(() => small.peek('a'), throwsStateError);

    await small.warm();
    expect(small.isWarm, isTrue);
    final universe = ['a', 'b', 'c', 'd', ...marks('x', 1003).keys];
    Future<void> check(String step) =>
        expectViewMatches(small, db, universe, step: step);
    await check('warm');

    final steps = <String, Future<Object?> Function()>{
      'new marks': () => small.putAll({'b': false, 'c': true}),
      'a mark flipped': () => small.putAll({'a': false}),
      'marks repeated and new': () => small.putAll({'a': true, 'd': false}),
      'prune': small.prune,
      'a mark after the prune': () => small.putAll({'b': true}),
      'a putAll that prunes': () => small.putAll(marks('x', 1003)),
      'a mark after that': () => small.putAll({'c': false}),
      'prune again': small.prune,
    };
    for (final MapEntry(key: step, value: write) in steps.entries) {
      await write();
      await check(step);
    }
  });

  test('a peek before warm throws an error that names the store', () {
    expect(() => store.peek('a'), throwsNotWarm('EpisodeWatchStore'));
  });

  test('a failed warm leaves the view cold, and can be tried again', () async {
    await store.putAll({'a': true});
    await db.customStatement(
      'ALTER TABLE episode_watch_overrides RENAME TO hidden',
    );
    await expectLater(store.warm(), throwsA(anything));
    expect(store.isWarm, isFalse);
    expect(() => store.peek('a'), throwsStateError);

    await db.customStatement(
      'ALTER TABLE hidden RENAME TO episode_watch_overrides',
    );
    await store.warm();
    expect(store.peek('a'), isTrue);
  });

  test('warm reads the marks in pages of 500 rows', () async {
    final log = SelectLog();
    final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(counted.close);
    // 1,200 marks: two full pages, then the short page that ends the read.
    await seed(counted, 1200);
    log.statements.clear();

    final paged = EpisodeWatchStore(counted);
    await paged.warm();
    expect(log.statements, hasLength(3), reason: log.statements.join('\n'));
    expect(paged.peek(markKey(0)), isTrue);
    expect(paged.peek(markKey(1199)), isTrue);
    expect(paged.peek(markKey(1200)), isNull);
  });

  test('warming 20,000 marks keeps the isolate responsive', () async {
    final file = openFile('warm.db');
    await seed(file, 20000);

    final gap = await lowestMaxHold(() => EpisodeWatchStore(file).warm());
    expect(gap, lessThan(kFrameBudget));

    final warmed = EpisodeWatchStore(file);
    await warmed.warm();
    expect(warmed.peek(markKey(0)), isTrue);
    expect(warmed.peek(markKey(19999)), isTrue);
  });

  test('writing 5,000 marks keeps the isolate responsive', () async {
    final file = openFile('write.db');
    final writer = EpisodeWatchStore(file);
    await writer.warm();
    final many = marks('m', 5000);

    // The same marks each time: a repeat replaces its rows.
    final gap = await lowestMaxHold(() => writer.putAll(many));
    expect(gap, lessThan(kFrameBudget));
    expect(await countOf(file), 5000);
    expect(writer.peek('m04999'), isTrue);
  });

  test('a write that lands while warm pages is in the view', () async {
    final file = openFile('race.db');
    // Several pages, so the warm-up takes many turns.
    await seed(file, 3000);
    final racing = EpisodeWatchStore(file, clock: steppingClock(100));

    final warming = racing.warm();
    var warmed = false;
    final marked = warming.then((_) => warmed = true);
    // Six pages take more than one turn of the event loop, and until the last
    // is in, the view does not answer.
    await Future<void>.delayed(Duration.zero);
    expect(racing.isWarm, isFalse);
    expect(() => racing.peek('a0'), throwsStateError);
    // One write per turn of the event loop until the warm-up is done. Their
    // keys sort before every seeded one, behind pages already read.
    final writes = <Future<void>>[];
    while (!warmed && writes.length < 1000) {
      writes.add(racing.putAll({'a${writes.length}': writes.length.isEven}));
      await Future<void>.delayed(Duration.zero);
    }
    await marked;
    await Future.wait(writes);

    expect(writes, isNotEmpty);
    for (var i = 0; i < writes.length; i++) {
      expect(racing.peek('a$i'), i.isEven, reason: 'a$i');
    }
    await expectViewMatches(racing, file, [
      for (var i = 0; i < writes.length; i++) 'a$i',
    ]);
  });

  test('a prune issued while warm pages lands in the view', () async {
    final file = openFile('prune_race.db');
    // 3,000 marks at one time: ties, so the smaller keys stay.
    await seed(file, 3000);
    final racing = EpisodeWatchStore(file, maxEntries: 10);

    final warming = racing.warm();
    var warmed = false;
    final marked = warming.then((_) => warmed = true);
    await Future<void>.delayed(Duration.zero);
    expect(racing.isWarm, isFalse);
    expect(warmed, isFalse);
    // It waits behind the warm-up, so it removes rows the warm-up has read, and
    // the view must lose them too.
    final pruning = racing.prune();
    await marked;
    expect(await pruning, 2990);

    expect((await rowsOf(file)).keys.toSet(), {
      for (var i = 0; i < 10; i++) markKey(i),
    });
    await expectViewMatches(racing, file, [
      for (var i = 0; i < 3000; i++) markKey(i),
    ]);
  });

  test('a failed write leaves the view as it was', () async {
    final small = EpisodeWatchStore(db, maxEntries: 3, clock: steppingClock());
    await small.putAll({...marks('a', 1000), 'keep': true}); // 1,001 marks
    await small.warm();
    expect(await countOf(db), 1001);
    final universe = [...marks('a', 1000).keys, 'keep', ...marks('b', 4).keys];

    // SQLite refuses a row named 'poison'. The marks around it are written
    // first, in the chunks before it, so the transaction must undo them.
    await db.customStatement(
      'CREATE TRIGGER refuse_poison BEFORE INSERT ON episode_watch_overrides '
      'WHEN NEW."key" = \'poison\' '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    final before = await rowsOf(db);
    await expectLater(
      small.putAll({...marks('b', 600), 'a00000': false, 'poison': true}),
      throwsA(anything),
    );
    expect(await rowsOf(db), before, reason: 'putAll is one transaction');
    expect(small.peek('a00000'), isTrue);
    expect(small.peek('b00000'), isNull);
    await expectViewMatches(small, db, universe, step: 'putAll');

    // A prune that fails undoes the putAll that set it off: 1,001 marks plus
    // 4 are over the trigger of 3 + 1,000.
    await db.customStatement('DROP TRIGGER refuse_poison');
    // It refuses the row named 'keep', the last in the order a prune takes
    // them. Each delete statement removes 500 rows, so the statements before
    // the one that fails have run, and the transaction must undo them.
    await db.customStatement(
      'CREATE TRIGGER refuse_delete BEFORE DELETE ON episode_watch_overrides '
      'WHEN OLD."key" = \'keep\' '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(
      small.putAll(marks('b', 4, watched: false)),
      throwsA(anything),
    );
    expect(await rowsOf(db), before, reason: 'the write and its prune are one');
    await expectViewMatches(small, db, universe, step: 'putAll and prune');

    await expectLater(small.prune(), throwsA(anything));
    expect(await rowsOf(db), before);
    await expectViewMatches(small, db, universe, step: 'prune');

    // The failures leave the store working.
    await db.customStatement('DROP TRIGGER refuse_delete');
    await small.putAll({'later': true});
    expect(small.peek('later'), isTrue);
    expect(await small.get('later'), isTrue);
    expect(await small.prune(), 999);
    expect((await rowsOf(db)).keys.toSet(), {'later', 'a00000', 'a00001'});
    await expectViewMatches(small, db, universe, step: 'after the failures');
  });

  test('is settled once what was asked for before is written', () async {
    final done = <String>[];
    unawaited(store.putAll({'a': true}).then((_) => done.add('written')));
    await store.settled().then((_) => done.add('settled'));
    expect(done, ['written', 'settled']);
    expect(await store.get('a'), isTrue);
  });
}
