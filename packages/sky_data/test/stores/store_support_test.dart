import 'dart:async';

import 'package:drift/drift.dart' show ApplyInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
// The generated companions, to seed rows faster than a store writes them.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_data/src/stores/store_support.dart';

import '../support/not_warm.dart';
import '../support/select_log.dart';

// The helpers are shared by every store, so they are tested on their own. The
// episode table is the vehicle: they need only a text key and a time.

/// A key that sorts as its number does.
String keyOf(int i) => 'e${i.toString().padLeft(5, '0')}';

/// Writes one row per `(key, time)` pair.
Future<void> seedRows(AppDatabase db, Iterable<(String, int)> rows) =>
    db.batch((b) {
      b.insertAll(db.episodeProgress, [
        for (final (key, at) in rows)
          EpisodeProgressCompanion.insert(
            episodeUrl: key,
            titleUrl: 't',
            positionMs: 0,
            durationMs: 0,
            updatedAtMs: at,
          ),
      ]);
    });

/// Every key [readPages] hands over, in the order it hands them over.
Future<List<String>> pagedKeys(AppDatabase db) async {
  final keys = <String>[];
  await readPages(
    db,
    db.episodeProgress,
    (t) => t.episodeUrl,
    (row) => row.episodeUrl,
    (row) => keys.add(row.episodeUrl),
  );
  return keys;
}

/// [deleteBeyond] over the episode table, in a transaction as the stores run
/// it.
Future<List<String>> deleteBeyondOf(
  AppDatabase db,
  int keep, {
  String? spare,
}) => db.transaction(
  () => deleteBeyond(
    db,
    db.episodeProgress,
    db.episodeProgress.episodeUrl,
    db.episodeProgress.updatedAtMs,
    (row) => row.episodeUrl,
    keep,
    spare: spare,
  ),
);

void main() {
  group('SerialQueue', () {
    test(
      'runs actions one at a time, in the order they were submitted',
      () async {
        final queue = SerialQueue();
        final log = <String>[];
        final gate = Completer<void>();
        final first = queue.run(() async {
          log.add('first starts');
          await gate.future;
          log.add('first ends');
          return 1;
        });
        final second = queue.run(() async {
          log.add('second starts');
          return 2;
        });
        final third = queue.run(() async {
          log.add('third starts');
          return 3;
        });
        await pumpEventQueue();
        expect(log, ['first starts'], reason: 'the others wait for the first');

        gate.complete();
        expect(await Future.wait<int>([first, second, third]), [1, 2, 3]);
        expect(log, [
          'first starts',
          'first ends',
          'second starts',
          'third starts',
        ]);
      },
    );

    test(
      'a failed action fails its own caller only, and the queue goes on',
      () async {
        final queue = SerialQueue();
        final failing = queue.run<void>(() async => throw StateError('later'));
        final throwing = queue.run<void>(() => throw ArgumentError('at once'));
        final next = queue.run(() async => 'ran');
        await expectLater(failing, throwsStateError);
        await expectLater(throwing, throwsArgumentError);
        expect(await next, 'ran');
        expect(await queue.run(() async => 'still'), 'still');
      },
    );
  });

  group('WarmUp', () {
    test('is warm only once the load has finished, and names the store that is not', () async {
      final queue = SerialQueue();
      final warmUp = WarmUp('Thing');
      expect(warmUp.isWarm, isFalse);
      expect(
        () => warmUp.check(),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Thing.warm() has not completed',
          ),
        ),
      );

      final gate = Completer<void>();
      final warming = warmUp.run(queue, () => gate.future);
      await pumpEventQueue();
      expect(warmUp.isWarm, isFalse, reason: 'the load is still running');
      expect(() => warmUp.check(), throwsStateError);

      gate.complete();
      await warming;
      expect(warmUp.isWarm, isTrue);
      warmUp.check(); // answers, does not throw
    });

    test('each warm-up names the store it was made for', () {
      expect(() => WarmUp('First').check(), throwsNotWarm('First'));
      expect(() => WarmUp('Second').check(), throwsNotWarm('Second'));
    });

    test(
      'later runs share the first one\'s future, and the load runs once',
      () async {
        final queue = SerialQueue();
        final warmUp = WarmUp('Thing');
        var loads = 0;
        final first = warmUp.run(queue, () async => loads++);
        final second = warmUp.run(queue, () async => loads += 10);
        expect(identical(second, first), isTrue);
        await first;

        // Even when it is done, a later run neither loads again nor changes the
        // answer.
        final third = warmUp.run(queue, () async => loads += 100);
        expect(identical(third, first), isTrue);
        await third;
        expect(loads, 1);
        expect(warmUp.isWarm, isTrue);
      },
    );

    test('the load runs through the queue: after earlier actions, before later ones', () async {
      final queue = SerialQueue();
      final warmUp = WarmUp('Thing');
      final log = <String>[];
      final gate = Completer<void>();
      final earlier = queue.run(() async {
        log.add('earlier starts');
        await gate.future;
        log.add('earlier ends');
      });
      final warming = warmUp.run(queue, () async => log.add('load'));
      final later = queue.run(() async => log.add('later'));
      await pumpEventQueue();
      expect(log, ['earlier starts'], reason: 'the load waits its turn');

      gate.complete();
      await Future.wait<void>([earlier, warming, later]);
      expect(log, ['earlier starts', 'earlier ends', 'load', 'later']);
    });

    test('a failed load leaves it cold, reaches every caller with its own stack, and the next run starts again', () async {
      final queue = SerialQueue();
      final warmUp = WarmUp('Thing');
      var loads = 0;
      StackTrace? thrownAt;
      Future<void> failing() async {
        loads++;
        try {
          throw StateError('no disk');
        } catch (_, stack) {
          thrownAt = stack;
          rethrow;
        }
      }

      final first = warmUp.run(queue, failing);
      final second = warmUp.run(queue, failing);
      expect(identical(second, first), isTrue);
      Object? error;
      StackTrace? seenAt;
      try {
        await first;
      } catch (caught, stack) {
        error = caught;
        seenAt = stack;
      }
      await expectLater(second, throwsStateError);
      expect(error, isA<StateError>());
      expect(
        seenAt,
        same(thrownAt),
        reason: 'the original stack, not the rethrow\'s',
      );
      expect(loads, 1);
      expect(warmUp.isWarm, isFalse);
      expect(() => warmUp.check(), throwsStateError);

      // The failure is forgotten: the next run loads again, and can succeed.
      await warmUp.run(queue, () async => loads++);
      expect(loads, 2);
      expect(warmUp.isWarm, isTrue);
    });
  });

  group('readPages', () {
    test(
      'reads 500 rows a query, in key order, and stops at the first short page',
      () async {
        final log = SelectLog();
        final db = AppDatabase(NativeDatabase.memory().interceptWith(log));
        addTearDown(db.close);

        // A full page is followed by one more query; a short page, or none at
        // all, ends the read. Together these pin the page size at 500.
        for (final (rows, queries) in [
          (0, 1),
          (1, 1),
          (499, 1),
          (500, 2),
          (501, 2),
          (999, 2),
          (1000, 3),
          (1001, 3),
        ]) {
          await db.delete(db.episodeProgress).go();
          // Written backwards, so that key order is not the order of writing.
          await seedRows(db, [
            for (var i = rows - 1; i >= 0; i--) (keyOf(i), i),
          ]);
          log.statements.clear();

          final keys = await pagedKeys(db);
          expect(keys, [
            for (var i = 0; i < rows; i++) keyOf(i),
          ], reason: '$rows');
          expect(
            log.statements,
            hasLength(queries),
            reason: '$rows rows: ${log.statements.join('\n')}',
          );
        }
      },
    );

    test('yields to the event loop between pages', () async {
      // An in-memory database shares this isolate, so nothing but the read
      // itself can let a waiting event run.
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await seedRows(db, [for (var i = 0; i < 1500; i++) (keyOf(i), i)]);

      var eventRan = false;
      Timer.run(() => eventRan = true);
      final ranBeforeRow = <bool>[];
      await readPages(
        db,
        db.episodeProgress,
        (t) => t.episodeUrl,
        (row) => row.episodeUrl,
        (row) => ranBeforeRow.add(eventRan),
      );

      expect(ranBeforeRow, hasLength(1500));
      expect(
        ranBeforeRow.skip(500),
        everyElement(isTrue),
        reason: 'the event ran before the second page was read',
      );
    });
  });

  // A database in memory has no auto-vacuum, as a file that an old version made
  // has none: its free pages never go.
  test('giveRoomBack ends where nothing can be given back', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await seedRows(db, [for (var i = 0; i < 5000; i++) (keyOf(i), i)]);
    await db.delete(db.episodeProgress).go();
    Future<int> free() async =>
        (await db.customSelect('PRAGMA freelist_count').getSingle()).read<int>(
          'freelist_count',
        );
    final before = await free();
    expect(before, greaterThan(0));
    await giveRoomBack(db);
    expect(await free(), before);
  });

  group('deleteBeyond', () {
    test(
      'removes the oldest rows beyond the newest keep, 500 to a statement',
      () async {
        final log = SelectLog();
        final db = AppDatabase(NativeDatabase.memory().interceptWith(log));
        addTearDown(db.close);

        // A full statement is followed by one more; a short one, or none at
        // all, ends the deletion. Together these pin the statement at 500.
        for (final (over, statements) in [
          (1, 1),
          (499, 1),
          (500, 2),
          (999, 2),
          (1000, 3),
          (1001, 3),
          (1200, 3),
        ]) {
          await db.delete(db.episodeProgress).go();
          // keyOf(0) is the oldest row.
          await seedRows(db, [
            for (var i = 0; i < over + 100; i++) (keyOf(i), i),
          ]);
          log.statements.clear();

          final removed = await deleteBeyondOf(db, 100);

          expect(removed, hasLength(over), reason: '$over over');
          expect(removed.toSet(), {
            for (var i = 0; i < over; i++) keyOf(i),
          }, reason: '$over over');
          expect(
            log.statements.where((s) => s.startsWith('DELETE')),
            hasLength(statements),
            reason: '$over over: ${log.statements.join('\n')}',
          );
          expect(await pagedKeys(db), [
            for (var i = over; i < over + 100; i++) keyOf(i),
          ], reason: '$over over');
        }
      },
    );

    test(
      'of rows tied in time at the boundary the smaller keys stay',
      () async {
        final db = AppDatabase.memory();
        addTearDown(db.close);
        await seedRows(db, [('a', 1), ('b', 2), ('c', 2), ('d', 2), ('e', 3)]);

        // Newest first: e, then the tie b, c, d, then a. Three stay.
        expect(await deleteBeyondOf(db, 3), unorderedEquals(['d', 'a']));
        expect(await pagedKeys(db), ['b', 'c', 'e']);
      },
    );

    test('removes nothing from a table within its bound', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await seedRows(db, [('a', 1), ('b', 2)]);

      expect(await deleteBeyondOf(db, 2), isEmpty);
      expect(await deleteBeyondOf(db, 5), isEmpty);
      expect(await pagedKeys(db), ['a', 'b']);
    });

    test(
      'the spared row stays however old, and counts as one of the kept',
      () async {
        final db = AppDatabase.memory();
        addTearDown(db.close);
        await seedRows(db, [
          for (var i = 0; i < 10; i++) (keyOf(i), 100 + i),
          ('old', 1),
        ]);

        // 'old' is the oldest row, so keeping the newest 3 would drop it. It stays
        // and takes one of the three places: the two newest others stay beside it.
        final removed = await deleteBeyondOf(db, 3, spare: 'old');
        expect(removed.toSet(), {for (var i = 0; i < 8; i++) keyOf(i)});
        expect(await pagedKeys(db), [keyOf(8), keyOf(9), 'old']);
      },
    );

    test('with nothing to keep the spared row still stays', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await seedRows(db, [('a', 1), ('b', 2), ('c', 3)]);

      expect(
        await deleteBeyondOf(db, 0, spare: 'a'),
        unorderedEquals(['b', 'c']),
      );
      expect(await pagedKeys(db), ['a']);
    });

    test(
      'a spared row in the first statement does not end the deletion early',
      () async {
        final db = AppDatabase.memory();
        addTearDown(db.close);
        // The spared row is the newest, so it falls among the first 500 rows an
        // unfiltered statement would take, and a statement that deleted 499 of
        // them would look like the last. 1,000 others must still all go.
        await seedRows(db, [for (var i = 0; i < 1001; i++) (keyOf(i), i)]);

        final removed = await deleteBeyondOf(db, 0, spare: keyOf(1000));
        expect(removed, hasLength(1000));
        expect(await pagedKeys(db), [keyOf(1000)]);
      },
    );
  });

  test('what is overwritten goes on being it after one within', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    Future<int> mode() async =>
        (await db.customSelect('PRAGMA secure_delete').getSingle()).read<int>(
          'secure_delete',
        );

    await wiping(db, () async {
      expect(await mode(), 1);
      await wiping(db, () async => expect(await mode(), 1));
      expect(await mode(), 1);
      await expectLater(
        wiping(db, () async => throw StateError('it fails')),
        throwsStateError,
      );
      expect(await mode(), 1);
    });
    expect(await mode(), 2, reason: 'FAST, as the app opens it');
  });
}
