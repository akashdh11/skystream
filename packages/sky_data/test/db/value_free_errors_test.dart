import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show
        ApplyInterceptorConnection,
        ArgumentsForBatchedStatement,
        BatchedStatements,
        CancellationException,
        CouldNotRollBackException,
        QueryExecutor,
        QueryInterceptor,
        TransactionExecutor,
        Variable;
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:drift/native.dart' show NativeDatabase, SqliteException;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/db/value_free_errors.dart' show ValueFreeErrors;

import '../support/full_disk.dart';
import '../support/open_file.dart';

// What a failed statement throws (1I Ruling 47). The database's own error ends
// with the statement and its values. A write nobody awaits that fails is an
// uncaught error, and the app's error capture keeps the text of an uncaught
// error in its crash records and its log. So what the database throws names
// the operation and the type of the error, and nothing else, and keeps the
// error itself as its cause.
//
// Two things pass as they are: an Error, a fault in the code, and drift's
// CancellationException (1I Ruling 49). Drift cancels the fetch of a watched
// query that a write has made stale, and it knows the cancelled fetch by the
// exception's type: wrapped, the exception reaches every listener of the
// query as an error. Its text is fixed, so no value leaks with it.

/// A debrid add-on's address: its path holds the user's key.
const _addonUrl =
    'https://addon.test/realdebrid=RDKEY1234567890ABCDEF/manifest.json';

/// A debrid download link.
const _streamUrl = 'https://download.test/d/STREAMSECRET42/movie.mkv';

/// A title's address with a session in it.
const _titleUrl = 'https://catalog.test/title/42?session=TITLESESSION99';

/// A mark's key: the sha256 hex v2 makes of an episode's addresses.
const _markKey =
    '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';

const _title = HistoryEntry(
  titleUrl: _titleUrl,
  title: 'A Film',
  posterUrl: '',
  contentType: 'movie',
  addonUrl: _addonUrl,
  lastStreamUrl: _streamUrl,
  positionMs: 1,
  durationMs: 2,
  updatedAtMs: 3,
);

final _bookmark = Bookmark(
  url: _titleUrl,
  title: 'A Film',
  posterUrl: '',
  contentType: 'movie',
  addedAtMs: 4,
);

/// What [future] fails with, and its stack; null when it does not fail.
Future<(Object, StackTrace)?> failureOf(Future<Object?> future) =>
    future.then<(Object, StackTrace)?>(
      (_) => null,
      onError: (Object error, StackTrace stack) => (error, stack),
    );

/// From here every [event] on [table], `INSERT`, `UPDATE` or `DELETE`, fails,
/// as a full disk fails it.
Future<void> refuseWrites(AppDatabase db, String event, String table) =>
    db.customStatement(
      'CREATE TRIGGER refuse_${event.toLowerCase()}_$table '
      'BEFORE $event ON $table '
      "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
    );

/// From here every read of the history's titles fails while it runs, after
/// its values are bound, as a damaged page fails it: a view whose rows cannot
/// be computed stands in the table's place.
Future<void> breakTitleReads(AppDatabase db) async {
  await db.customStatement(
    'ALTER TABLE history_entries RENAME TO history_entries_kept',
  );
  await db.customStatement(
    'CREATE VIEW history_entries AS SELECT * FROM history_entries_kept '
    "WHERE json('{') IS NOT NULL",
  );
}

/// A transaction whose every statement, commit and rollback fails with
/// [error]: thrown at once when [synchronously] (drift's isolate client does
/// that for a cancelled `runCustom`), else as a failed future (as it does for
/// the rest).
class _Failing implements TransactionExecutor {
  _Failing(this.error, {required this.synchronously});

  final Exception error;
  final bool synchronously;

  Future<T> _fail<T>() => synchronously ? throw error : Future<T>.error(error);

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) => _fail();

  @override
  Future<int> runInsert(String statement, List<Object?> args) => _fail();

  @override
  Future<int> runUpdate(String statement, List<Object?> args) => _fail();

  @override
  Future<int> runDelete(String statement, List<Object?> args) => _fail();

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) => _fail();

  @override
  Future<void> runBatched(BatchedStatements statements) => _fail();

  @override
  Future<void> send() => _fail();

  @override
  Future<void> rollback() => _fail();

  // Nothing else of a transaction is called.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A call that [ValueFreeErrors] guards, and the operation it names when the
/// call fails.
typedef _GuardedCall = ({
  String operation,
  Future<Object?> Function(ValueFreeErrors guard, TransactionExecutor inner)
  run,
});

/// Every call [ValueFreeErrors] guards, by the name of the interceptor method.
final _guardedCalls = <String, _GuardedCall>{
  'runSelect': (
    operation: 'select',
    run: (guard, inner) => guard.runSelect(inner, 'SELECT 1', const []),
  ),
  'runInsert': (
    operation: 'insert',
    run: (guard, inner) => guard.runInsert(inner, 'INSERT INTO t', const []),
  ),
  'runUpdate': (
    operation: 'update',
    run: (guard, inner) =>
        guard.runUpdate(inner, 'UPDATE t SET a = 1', const []),
  ),
  'runDelete': (
    operation: 'delete',
    run: (guard, inner) => guard.runDelete(inner, 'DELETE FROM t', const []),
  ),
  'runCustom': (
    operation: 'custom statement',
    run: (guard, inner) =>
        guard.runCustom(inner, 'PRAGMA user_version', const []),
  ),
  'runBatched': (
    operation: 'batch',
    run: (guard, inner) => guard.runBatched(
      inner,
      BatchedStatements(
        ['INSERT INTO t VALUES (?)'],
        [
          ArgumentsForBatchedStatement(0, const [1]),
        ],
      ),
    ),
  ),
  'commitTransaction': (
    operation: 'commit',
    run: (guard, inner) => guard.commitTransaction(inner),
  ),
  'rollbackTransaction': (
    operation: 'rollback',
    run: (guard, inner) => guard.rollbackTransaction(inner),
  ),
};

/// Holds the first SELECT of one table at the gate, before it goes on to the
/// database, until [release]; every other statement passes at once.
///
/// Put between `ValueFreeErrors` and the connection to a background isolate, it
/// makes one moment of a watched query happen on demand. The held call is the
/// query's first fetch. A write that lands now makes drift cancel the fetch and
/// fetch again; and when the gate lets the held call go on, it reaches the
/// isolate client with a cancelled token, which the client answers with a bare
/// `CancellationException` (`checkIfCancelled` in `_runRequest`). That is the
/// fetch cancelled in flight on a slow device. Nothing here depends on timing:
/// the call waits for the test.
class _SelectGate extends QueryInterceptor {
  /// Holds a SELECT that mentions [table], the table's SQL name.
  _SelectGate(this.table);

  final String table;

  final Completer<void> _reached = Completer<void>();
  final Completer<void> _released = Completer<void>();
  final Completer<void> _settled = Completer<void>();
  bool _taken = false;

  /// What the connection below threw for the held call; null until it has
  /// thrown.
  Object? failure;

  /// Completes when the held SELECT has reached the gate.
  Future<void> get reached => _reached.future;

  /// Completes when the held call has come back from the connection, with rows
  /// or with an error.
  Future<void> get settled => _settled.future;

  /// Lets the held call go on. Calling it again does nothing.
  void release() {
    if (!_released.isCompleted) _released.complete();
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (_taken ||
        !statement.startsWith('SELECT') ||
        !statement.contains(table)) {
      return super.runSelect(executor, statement, args);
    }
    _taken = true;
    _reached.complete();
    await _released.future;
    try {
      return await executor.runSelect(statement, args);
    } catch (error) {
      failure = error;
      rethrow;
    } finally {
      _settled.complete();
    }
  }
}

void main() {
  for (final onFile in [true, false]) {
    group(onFile ? 'on a file' : 'in memory', () {
      /// The database's error type as the text names it: a file answers
      /// through its isolate, which sends SQLite's error back wrapped.
      final type = onFile
          ? 'DriftRemoteException(SqliteException)'
          : 'SqliteException';

      AppDatabase database() {
        if (onFile) return openFile('errors.db');
        final db = AppDatabase.memory();
        addTearDown(db.close);
        return db;
      }

      /// Checks that [failure] is a [DataStoreException] for [operation]
      /// whose text is that and nothing more, and whose cause is the
      /// database's own error, which holds every one of [values].
      void expectValueFree(
        (Object, StackTrace)? failure,
        String operation,
        List<String> values,
      ) {
        expect(failure, isNotNull, reason: 'the statement must fail');
        final (error, stack) = failure!;
        expect(error, isA<DataStoreException>(), reason: '$error');
        final thrown = error as DataStoreException;
        expect(thrown.operation, operation);
        expect(thrown.errorType, type);
        // The whole text: no statement, and no value.
        expect('$thrown', 'DataStoreException: $operation failed ($type)');

        // The cause is the error as the database threw it: the statement and
        // its values are there, for a debugger.
        final cause = thrown.cause;
        expect(
          cause,
          onFile
              ? isA<DriftRemoteException>().having(
                  (e) => e.remoteCause,
                  'remoteCause',
                  isA<SqliteException>(),
                )
              : isA<SqliteException>(),
        );
        for (final value in values) {
          expect('$cause', contains(value));
          expect('$thrown', isNot(contains(value)));
        }
        if (!onFile) {
          // The stack is the one SQLite's error was thrown with.
          expect('$stack', contains('package:sqlite3/'));
        }
      }

      test(
        'a write there is no room for says so, and no other failure',
        () async {
          final db = database();
          // SQLite's own limit stands in for the disk's: the file may not grow
          // past the pages it has.
          final pages = await db
              .customSelect('PRAGMA page_count')
              .map((row) => row.read<int>('page_count'))
              .getSingle();
          await db.customSelect('PRAGMA max_page_count = $pages').get();
          const url = 'https://a.test/repo.json';
          final name = 'x' * 1024 * 1024;
          Future<void> write() => ExtensionRepositoryStore(db).upsert(
            ExtensionRepository(
              system: ExtensionSystem.skystream,
              url: url,
              kind: ExtensionRepository.repositoryKind,
              state: ExtensionRepository.activeState,
              addedAt: DateTime.utc(2026, 11),
              position: 0,
              name: name,
            ),
          );
          // One statement by itself, one in a transaction, and a store's write,
          // which is a transaction or is none: SQLite ends one itself, and then
          // drift's rollback fails.
          Future<void> statement() => db.customUpdate(
            'INSERT INTO extension_repositories (system, url, kind, state, '
            'added_at_ms, position, name) VALUES (?, ?, ?, ?, 1, 0, ?)',
            variables: [
              for (final value in [
                'skystream',
                url,
                'repository',
                'active',
                name,
              ])
                Variable<String>(value),
            ],
          );
          final bare = isA<DataStoreException>();
          final around = isA<CouldNotRollBackException>();
          for (final (tried, form) in [
            (statement, bare),
            (() => db.transaction(statement), around),
            (write, anyOf(bare, around)),
            (() => db.transaction(write), around),
          ]) {
            final failure = await failureOf(tried());
            expect(failure!.$1, form);
            expect(isDataStoreFull(failure.$1), isTrue);
            // The whole text, with what failed inside it: no value.
            expect(
              '${failure.$1}',
              isNot(anyOf(contains(url), contains('xxxx'))),
            );
          }

          await refuseWrites(db, 'INSERT', 'history_entries');
          final refused = await failureOf(
            HistoryStore(db).saveProgress(_title),
          );
          expect(refused!.$1, isA<DataStoreException>());
          expect(isDataStoreFull(refused.$1), isFalse);
        },
      );

      test('a failed insert: a history save', () async {
        final db = database();
        await refuseWrites(db, 'INSERT', 'history_entries');

        final failure = await failureOf(HistoryStore(db).saveProgress(_title));

        // drift runs an insert with RETURNING (insertReturning) as a
        // statement that returns rows, and the first word of the statement
        // names it.
        expectValueFree(failure, 'insert', [_titleUrl, _addonUrl, _streamUrl]);
      });

      test('a failed update: a history touch', () async {
        final db = database();
        final store = HistoryStore(db);
        await store.saveProgress(_title);
        await refuseWrites(db, 'UPDATE', 'history_entries');

        // An update with RETURNING (writeReturning).
        final failure = await failureOf(
          store.touch(_titleUrl, timestampMs: 5, positionMs: 6),
        );

        expectValueFree(failure, 'update', [_titleUrl]);
      });

      test('a failed delete: a history removal', () async {
        final db = database();
        final store = HistoryStore(db);
        await store.saveProgress(_title);
        await refuseWrites(db, 'DELETE', 'history_entries');

        // A delete with RETURNING (goAndReturn).
        final failure = await failureOf(store.remove(_titleUrl));

        expectValueFree(failure, 'delete', [_titleUrl]);
      });

      test('a failed batch: a write of marks', () async {
        final db = database();
        await refuseWrites(db, 'INSERT', 'episode_watch_overrides');

        final failure = await failureOf(
          EpisodeWatchStore(db).putAll({_markKey: true}),
        );

        expectValueFree(failure, 'batch', [_markKey]);
      });

      test('a failed select: a title read', () async {
        final db = database();
        await breakTitleReads(db);

        final failure = await failureOf(HistoryStore(db).title(_titleUrl));

        expectValueFree(failure, 'select', [_titleUrl]);
      });

      test('a failed stream: a watched title', () async {
        final db = database();
        await breakTitleReads(db);

        final failure = await failureOf(
          HistoryStore(db).watchTitle(_titleUrl).first,
        );

        expectValueFree(failure, 'select', [_titleUrl]);
      });
    });
  }

  test('an Error is a fault in the code, and passes as it is', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    // SQLite cannot bind the object: the statement never runs.
    await expectLater(
      db.customStatement('SELECT ?', [Object()]),
      throwsA(isA<ArgumentError>()),
    );
  });

  group('no room on the device (7A-R3) is told', () {
    test('by the database, bare, wrapped, and with an extended code', () {
      SqliteException error(int code) =>
          SqliteException(extendedResultCode: code, message: 'made up');
      for (final code in [13, 13 | 1 << 8]) {
        final full = error(code);
        final wrapped = DataStoreException('insert', 'SqliteException', full);
        expect(isNoRoom(full), isTrue, reason: '$code');
        expect(isNoRoom(wrapped), isTrue);
        expect(
          isNoRoom(
            CouldNotRollBackException(wrapped, StackTrace.empty, 'no rollback'),
          ),
          isTrue,
        );
      }
      // Input and output, a constraint, a file that can't be opened.
      for (final code in [10, 19, 14, 10 | 13 << 8]) {
        expect(isNoRoom(error(code)), isFalse, reason: '$code');
      }
    });

    test(
      'by the small file beside the database, and by the device itself where '
      'the database has only a general word',
      () async {
        SqliteException error(int code) =>
            SqliteException(extendedResultCode: code, message: 'made up');
        // SQLITE_IOERR_SHMSIZE.
        expect(isNoRoom(error(4874)), isTrue);

        final folder = Directory.systemTemp.createTempSync('no_room_');
        addTearDown(() => folder.deleteSync(recursive: true));
        final disk = FullDisk();
        // A file that can't be opened, input and output, and a write of that.
        for (final code in [14, 10, 10 | 3 << 8]) {
          for (final failure in <Object>[
            error(code),
            DataStoreException('commit', 'SqliteException', error(code)),
          ]) {
            for (final isFull in [true, false]) {
              disk.isFull = isFull;
              expect(isNoRoom(failure), isFalse);
              expect(
                await disk.run(() => isNoRoomIn(folder, failure)),
                isFull,
                reason: '$code',
              );
              expect(folder.listSync(), isEmpty, reason: 'nothing stays');
            }
          }
        }

        // The device isn't asked about anything else.
        disk
          ..isFull = true
          ..written.clear();
        for (final other in [error(19), StateError('made up'), null]) {
          expect(await disk.run(() => isNoRoomIn(folder, other)), isFalse);
        }
        expect(await disk.run(() => isNoRoomIn(folder, error(13))), isTrue);
        expect(disk.written, isEmpty);
        // One that says no for another reason isn't full.
        final gone = Directory(p.join(folder.path, 'gone'));
        expect(await isNoRoomIn(gone, error(14)), isFalse);
      },
    );

    test('by a database on its own isolate', () async {
      final db = openFile('full.db');
      await db.customStatement('PRAGMA max_page_count = 1');
      final failure = await db
          .customStatement("CREATE TABLE more AS SELECT zeroblob(100000) AS b")
          .then<Object?>((_) => null, onError: (Object error) => error);

      final cause = (failure! as DataStoreException).cause;
      expect(cause, isA<DriftRemoteException>());
      expect(isNoRoom(cause), isTrue);
      expect(isNoRoom(failure), isTrue);
    });

    test("by the system, with each system's own number", () {
      FileSystemException file(int code) =>
          FileSystemException('made up', 'x', OSError('made up', code));
      for (final (system, code, isFull) in [
        ('android', 28, true),
        ('linux', 122, true),
        ('macos', 69, true),
        ('ios', 28, true),
        ('windows', 112, true),
        ('windows', 39, true),
        ('windows', 28, false),
        ('linux', 112, false),
        ('android', 13, false),
      ]) {
        expect(isNoRoom(file(code), system: system), isFull, reason: '$code');
      }
      expect(isNoRoom(const FileSystemException('made up')), isFalse);
      expect(isNoRoom(file(Platform.isWindows ? 112 : 28)), isTrue);
    });

    test("by the text of a plugin's error, wherever it stands", () {
      for (final (code, message, details, isFull) in [
        ('IOException', 'write failed: ENOSPC', null, true),
        ('IOException', 'x: No space left on device', null, true),
        ('error', null, 'Cause: android.system.ErrnoException: ENOSPC', true),
        ('error', 'EACCES (Permission denied)', null, false),
        ('error', null, 7, false),
      ]) {
        final error = PlatformException(
          code: code,
          message: message,
          details: details,
        );
        expect(isNoRoom(error), isFull, reason: '$message $details');
      }
    });

    test('and by nothing else', () {
      expect(isNoRoom(null), isFalse);
      expect(isNoRoom(StateError('No space left on device')), isFalse);
    });
  });

  group("drift's CancellationException passes as it is (1I Ruling 49)", () {
    for (final MapEntry(key: name, value: call) in _guardedCalls.entries) {
      test(name, () async {
        for (final synchronously in [false, true]) {
          // A new object, not the canonical const one, so that `same` shows
          // that the very exception came back.
          // ignore: prefer_const_constructors
          final cancelled = CancellationException();

          await expectLater(
            call.run(
              ValueFreeErrors(),
              _Failing(cancelled, synchronously: synchronously),
            ),
            throwsA(same(cancelled)),
            reason: synchronously ? 'thrown at once' : 'a failed future',
          );
        }
      });
    }
  });

  group('any other exception is still a DataStoreException', () {
    for (final MapEntry(key: name, value: call) in _guardedCalls.entries) {
      test('$name names ${call.operation}', () async {
        for (final synchronously in [false, true]) {
          // The text of this exception holds a value.
          const error = FormatException(_addonUrl);

          final failure = await failureOf(
            call.run(
              ValueFreeErrors(),
              _Failing(error, synchronously: synchronously),
            ),
          );

          expect(
            failure?.$1,
            isA<DataStoreException>()
                .having((e) => e.operation, 'operation', call.operation)
                .having((e) => e.errorType, 'errorType', 'FormatException')
                .having((e) => e.cause, 'cause', same(error))
                .having(
                  (e) => '$e',
                  'text',
                  'DataStoreException: ${call.operation} failed '
                      '(FormatException)',
                ),
            reason: synchronously ? 'thrown at once' : 'a failed future',
          );
        }
      });
    }
  });

  group('a statement that returns rows is named by its first word', () {
    // The statement, and the operation it is named. Only one of the four words
    // can reach the text, whatever the statement holds.
    const named = <String, String>{
      'SELECT * FROM "t"': 'select',
      'INSERT INTO "t" ("a") VALUES (?) RETURNING *': 'insert',
      'INSERT OR REPLACE INTO "t" ("a") VALUES (?) RETURNING *': 'insert',
      'UPDATE "t" SET "a" = ? WHERE "b" = ? RETURNING *': 'update',
      'DELETE FROM "t" WHERE "b" = ? RETURNING *': 'delete',
      // Leading whitespace is skipped, and the case of the letters is not
      // looked at.
      '  \n\tinsert into t values (1)': 'insert',
      'Update t set a = 1': 'update',
      'dElEtE from t': 'delete',
      // A value in the statement is not part of the name.
      "UPDATE t SET url = 'https://addon.test/realdebrid=RDKEY1234567890ABCDEF'":
          'update',
      "select 'DELETE FROM t'": 'select',
      // Any other statement is a select, as is one that only begins with the
      // letters of a word in the set.
      'WITH w AS (SELECT 1) SELECT * FROM w': 'select',
      'PRAGMA user_version': 'select',
      'insertion': 'select',
      'updated_at': 'select',
      '': 'select',
    };

    for (final MapEntry(key: statement, value: operation) in named.entries) {
      test('${jsonEncode(statement)} is a $operation', () async {
        final failure = await failureOf(
          ValueFreeErrors().runSelect(
            _Failing(const FormatException('boom'), synchronously: false),
            statement,
            const [],
          ),
        );

        expect(
          failure?.$1,
          isA<DataStoreException>().having(
            (e) => e.operation,
            'operation',
            operation,
          ),
        );
        // The whole text, which holds no part of the statement.
        expect(
          '${failure?.$1}',
          'DataStoreException: $operation failed (FormatException)',
        );
      });
    }
  });

  group('a watched query whose fetch a write cancels', () {
    test('emits no error, then the new rows (1I Ruling 49)', () async {
      final dir = Directory.systemTemp.createTempSync('sky_data_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      // The stack AppDatabase.open builds, with the gate between the isolate's
      // connection and ValueFreeErrors, the outermost layer.
      final gate = _SelectGate('bookmarks');
      final db = AppDatabase(
        NativeDatabase.createBackgroundConnection(
          File(p.join(dir.path, 'cancelled.db')),
        ).interceptWith(gate).interceptWith(ValueFreeErrors()),
      );
      addTearDown(db.close);
      // A test that fails half-way must not leave the fetch held.
      addTearDown(gate.release);

      final store = BookmarkStore(db);
      final emissions = <List<Bookmark>>[];
      final errors = <Object>[];
      final rowsArrived = Completer<void>();
      final subscription = store.watchAll().listen((bookmarks) {
        emissions.add(bookmarks);
        if (bookmarks.isNotEmpty && !rowsArrived.isCompleted) {
          rowsArrived.complete();
        }
      }, onError: errors.add);
      addTearDown(subscription.cancel);

      // The first fetch is at the gate, not yet sent to the isolate.
      await gate.reached;
      // A write lands while it is held. Drift cancels the held fetch and
      // fetches again, and that second fetch is not held.
      await store.add(_bookmark);
      await rowsArrived.future;
      // The held fetch goes on, with its token cancelled. Its call has come
      // back once the gate settles; what follows is microtasks only, which a
      // turn of the event loop runs to the end.
      gate.release();
      await gate.settled;
      await pumpEventQueue();

      expect(
        gate.failure,
        isA<CancellationException>(),
        reason: 'the held fetch must reach the isolate client cancelled',
      );
      expect(
        errors,
        isEmpty,
        reason: 'a fetch that drift cancelled is not a failure of the query',
      );
      expect(emissions.last, [_bookmark]);
    });
  });
}
