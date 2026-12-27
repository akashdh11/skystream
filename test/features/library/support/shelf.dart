// A person's bookmarks and their history for Library's tests: real stores over
// a database in memory (plan 5A, tasks 5A-6 and 5A-7).
import 'dart:async' show unawaited;

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        BatchedStatements,
        DatabaseConnection,
        QueryExecutor,
        QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show kTmdbItemSource;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        Bookmark,
        BookmarkStore,
        CollectionStore,
        DataStoreException,
        HistoryEntry,
        HistoryStore,
        WatchedTitle;

/// The bookmark of a film that is at [place] when [Shelf.fill] puts it there,
/// called `Film <place>`. It has no poster, since `pumpRouterApp` has nothing to
/// fetch one with.
Bookmark filmAt(int place) => Bookmark(
  url: 'tmdb:movie:${place + 1}',
  title: 'Film $place',
  posterUrl: '',
  contentType: 'movie',
  addedAtMs: 1000000 - place,
  source: kTmdbItemSource,
);

/// The film [filmAt] gives at [place] as the history has it when [Shelf.watch]
/// puts it there: watched for ten minutes of its hour.
HistoryEntry watchedAt(int place) => HistoryEntry(
  titleUrl: 'tmdb:movie:${place + 1}',
  title: 'Film $place',
  posterUrl: '',
  contentType: 'movie',
  positionMs: 600000,
  durationMs: 3600000,
  updatedAtMs: 1000000 - place,
  source: kTmdbItemSource,
);

/// The stores Library reads, over one database that closes at the case's end.
final class Shelf {
  Shelf() {
    addTearDown(_db.close);
  }

  final _removals = _Removals();

  late final _db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory().interceptWith(_removals),
      closeStreamsSynchronously: true,
    ),
  );

  late final bookmarks = BookmarkStore(_db);
  late final history = HistoryStore(_db);
  late final collections = CollectionStore(_db);

  /// Bookmarks [count] films, [filmAt] 0 first in the grid.
  Future<void> fill(int count) async {
    for (var place = 0; place < count; place++) {
      await bookmarks.add(filmAt(place));
    }
  }

  /// Puts [count] films into the history, [watchedAt] 0 first in the grid, and
  /// each at a place in [finished] as watched to its end.
  Future<void> watch(int count, {Set<int> finished = const {}}) async {
    for (var place = 0; place < count; place++) {
      final entry = watchedAt(place);
      await history.saveProgress(entry);
      if (finished.contains(place)) {
        await history.finish(entry.titleUrl, atMs: entry.updatedAtMs);
      }
    }
  }

  /// Has the database refuse to take anything out of [table], as it does on a
  /// full disk.
  void refuseRemovals(String table) =>
      _removals.refused = 'DELETE FROM "$table"';

  /// The same for what is put into [table].
  void refuseAdditions(String table) =>
      _removals.refused = 'INSERT OR REPLACE INTO "$table"';

  /// Has the database refuse whatever changes [table].
  void refuseChanges(String table) => _removals.locked = table;

  /// Has the database fail to read the collections.
  void breakCollections() => _removals.unread = 'collections';

  /// Whether [film] is bookmarked, asked as [watched] is.
  Future<bool> has(WidgetTester tester, Bookmark film) async =>
      (await tester.runAsync(() => bookmarks.contains(film.url)))!;

  /// What the history has, the newest first.
  ///
  /// It is asked on the real event loop: a stream's first answer that is waited
  /// for in the test's own time comes in the middle of a flush of that time, and
  /// what the case does next never ends.
  Future<List<WatchedTitle>> watched(WidgetTester tester) async =>
      (await tester.runAsync(() => history.watchAll(limit: 9).first))!;
}

/// Refuses the statements that begin with [refused], with the error the app's
/// own database gives.
final class _Removals extends QueryInterceptor {
  String? refused;

  /// A table that takes no change, and one that can't be read.
  String? locked, unread;

  void _look(String statement) {
    final isRead =
        statement.startsWith('SELECT') || statement.startsWith('WITH');
    if (refused case final refused? when statement.startsWith(refused)) {
      throw const DataStoreException('write', 'SqliteException', 'refused');
    }
    if (locked case final locked? when !isRead && statement.contains(locked)) {
      throw const DataStoreException('write', 'SqliteException', 'refused');
    }
    if (unread case final unread? when isRead && statement.contains(unread)) {
      throw const DataStoreException('read', 'SqliteException', 'broken');
    }
  }

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    _look(statement);
    return super.runUpdate(executor, statement, args);
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    _look(statement);
    return super.runInsert(executor, statement, args);
  }

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    _look(statement);
    return super.runDelete(executor, statement, args);
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) async {
    statements.statements.forEach(_look);
    return super.runBatched(executor, statements);
  }

  /// Also a delete that gives what it took out.
  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    _look(statement);
    return super.runSelect(executor, statement, args);
  }
}

/// Lets the stores say what was written, which they do on the real event loop
/// and not in the test's time, and the app draw it.
Future<void> settleShelf(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
  }
}

/// Has a store [write] while a page is open: by turns on the real event loop and in
/// the test's time, for a query of the page's own may be what it waits for. The
/// test's clock stands still meanwhile.
Future<void> writeBeside(
  WidgetTester tester,
  Future<void> Function() write,
) async {
  var isDone = false;
  unawaited(write().whenComplete(() => isDone = true));
  for (var i = 0; i < 100 && !isDone; i++) {
    await tester.runAsync(pumpEventQueue);
    await tester.pump(Duration.zero);
  }
  expect(isDone, isTrue, reason: 'the store is still at it');
}
