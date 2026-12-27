import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../db/app_database.dart';
import 'store_support.dart';

/// The recent search queries, newest first, one row per query in
/// `SearchHistory`, as v2 kept them: a list of strings in `settings_box` under
/// `search_history`, edited by `SearchHistory` in `search_history_provider.dart`
/// (lines 41-79), whose rules this store keeps.
///
/// **Rules.**
/// - [add] trims the query and drops it when nothing is left. It folds the
///   query with Dart's `toLowerCase()`: a query that differs from an earlier one
///   only in case is a repeat, which moves to the front and keeps the casing
///   just typed.
/// - [remove] folds the same way, so the row the user tapped goes whatever its
///   casing, and a part of a query is not the query.
/// - The store keeps at most `maxEntries` queries, the newest.
/// - [replaceAll] sets the whole list at once, for the importer and for the v2
///   adapter's `setSearchHistory`. It applies [add]'s rules to each entry,
///   keeping the first (newest) of those that fold alike, and the given order.
///
/// **Times.** Every row has a time of its own, `usedAtMs`, and the list is in
/// the order of those times. [add] stamps its row with the clock's reading when
/// the write runs, or with one more than the newest time in the table when the
/// clock reads no later than that (two adds in one millisecond, or a clock set
/// back since the last add), so a repeat always moves to the front and no order
/// depends on a tie. [replaceAll] reads the clock once: the newest entry gets
/// that time, and each older one a millisecond less than the one before it. Rows
/// tied in time, which only an import that stamped them alike could leave, come
/// in ascending folded order.
///
/// **The synchronous view**, for the v2 adapters only. After [warm] the store
/// keeps every row in memory and answers [peekAll] at once; before that it
/// throws a [StateError]. The view changes only after a write's transaction
/// commits, and is built from the rows the database returned. The write's
/// future completes only after the view has changed, so a caller that awaits a
/// write reads it back. The writes and the warm-up run one at a time, so a write
/// issued while [warm] reads lands after the view is built, and is in it. A
/// write that fails changes neither the table nor the view. The view sees only
/// writes made through this store, so a view warmed before an import into the
/// table would miss it: the app warms the view after the import. Call the
/// writes outside any transaction of your own, which could still roll back
/// after the view has changed.
///
/// Lists the store returns cannot be modified.
class SearchHistoryStore {
  /// A store over [db]'s search history, keeping at most [maxEntries] queries
  /// (not negative). Each write is stamped with [clock], the device's clock
  /// when none is given.
  SearchHistoryStore(
    AppDatabase db, {
    int maxEntries = searchHistoryMaxEntries,
    DateTime Function()? clock,
  }) : _db = db,
       _maxEntries = RangeError.checkNotNegative(maxEntries, 'maxEntries'),
       _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final int _maxEntries;
  final DateTime Function() _clock;

  /// Every write and the warm-up run through this queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  final WarmUp _warmUp = WarmUp('SearchHistoryStore');
  Map<String, SearchHistoryRow> _rows = {};

  // --- Writes ---

  /// Records [query] as the most recent search, replacing the whole row of an
  /// earlier query that folds to the same text, so a repeat reads as it was just
  /// typed. A query with nothing but whitespace in it is dropped.
  ///
  /// The row and the prune to `maxEntries` go in one transaction, so if pruning
  /// fails the query is not recorded either.
  Future<void> add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return Future<void>.value();
    final folded = trimmed.toLowerCase();
    return _queue.run(() async {
      final now = _clock().millisecondsSinceEpoch;
      final (saved, removed) = await _db.transaction(() async {
        final newest = await _newestTime();
        // After every row there is, even when the clock reads no later.
        final stamp = newest == null ? now : math.max(now, newest + 1);
        final saved = await _db
            .into(_db.searchHistory)
            .insertReturning(
              searchHistoryRow((
                folded: folded,
                query: trimmed,
              ), usedAtMs: stamp),
              mode: InsertMode.insertOrReplace,
            );
        return (saved, await _deleteBeyondBound());
      });
      _updateView(written: [saved], removed: removed);
    });
  }

  /// Removes the query that folds to the same text as [query], trimmed, if
  /// there is one.
  Future<void> remove(String query) {
    final folded = query.trim().toLowerCase();
    return _queue.run(() async {
      final removed = await (_db.delete(
        _db.searchHistory,
      )..where((t) => t.folded.equals(folded))).goAndReturn();
      _updateView(removed: [for (final row in removed) row.folded]);
    });
  }

  /// Removes every query.
  Future<void> clear() {
    return _queue.run(() async {
      await _db.delete(_db.searchHistory).go();
      if (!_warmUp.isWarm) return;
      _rows = {};
    });
  }

  /// Makes [newestFirst] the whole history, in that order, in one transaction:
  /// all of it is written or none.
  ///
  /// Each entry is trimmed and dropped when nothing is left. Of entries that
  /// fold alike the first is kept, with its casing, and the later ones are
  /// dropped. The first `maxEntries` that remain are written, newest first,
  /// each with a time of its own (see the class doc).
  ///
  /// The list is read when [replaceAll] is called: later changes to it are not
  /// written.
  Future<void> replaceAll(List<String> newestFirst) {
    final kept = normalizeSearchHistory(newestFirst, maxEntries: _maxEntries);
    return _queue.run(() async {
      final now = _clock().millisecondsSinceEpoch;
      final rows = await _db.transaction(() async {
        await _db.delete(_db.searchHistory).go();
        await _db.batch((b) {
          b.insertAll(_db.searchHistory, [
            for (var i = 0; i < kept.length; i++)
              searchHistoryRow(kept[i], usedAtMs: now - i),
          ], mode: InsertMode.insertOrReplace);
        });
        return _db.select(_db.searchHistory).get();
      });
      if (!_warmUp.isWarm) return;
      _rows = {for (final row in rows) row.folded: row};
    });
  }

  // --- Reads ---

  /// The newest [limit] queries, newest first. See the class doc for the order.
  /// A negative [limit] is a [RangeError].
  Future<List<String>> recent({int limit = 50}) async {
    RangeError.checkNotNegative(limit, 'limit');
    return _newestFirst(await _db.select(_db.searchHistory).get(), limit);
  }

  /// [recent] as it changes: the current list on listen, then each different
  /// list. A negative [limit] is a [RangeError].
  Stream<List<String>> watchRecent({int limit = 50}) {
    RangeError.checkNotNegative(limit, 'limit');
    return _db
        .select(_db.searchHistory)
        .watch()
        .map((rows) => _newestFirst(rows, limit))
        .distinct(const ListEquality<String>().equals);
  }

  // --- The synchronous view ---

  /// Reads the table into the view, in primary-key order, 500 rows a query,
  /// yielding to the event loop between queries. Later calls share the first
  /// one's future; after a failure the next call starts again.
  Future<void> warm() => _warmUp.run(_queue, _load);

  /// Whether [warm] has completed, so [peekAll] answers.
  bool get isWarm => _warmUp.isWarm;

  /// Every query, newest first, as [recent] would list them, at once. Throws a
  /// [StateError] before [warm] has completed.
  List<String> peekAll() {
    _warmUp.check();
    return _newestFirst(_rows.values, _rows.length);
  }

  // --- A backup, which writes the table itself ---

  /// As `HistoryStore.exclusively`.
  @internal
  Future<T> exclusively<T>(Future<T> Function() work) => _queue.run(work);

  /// Reads the whole table into the view again, after the work of [exclusively]
  /// was stored, and before that ends. What is beyond the bound goes.
  @internal
  Future<void> refresh() async {
    await _deleteBeyondBound();
    if (_warmUp.isWarm) await _load();
  }

  // --- Internals ---

  Future<void> _load() async {
    final rows = <String, SearchHistoryRow>{};
    await readPages(
      _db,
      _db.searchHistory,
      (t) => t.folded,
      (row) => row.folded,
      (row) => rows[row.folded] = row,
    );
    _rows = rows;
  }

  /// The newest time any row holds, or null when the table is empty. Runs
  /// inside the caller's transaction.
  Future<int?> _newestTime() async {
    final newest = _db.searchHistory.usedAtMs.max();
    final row = await (_db.selectOnly(
      _db.searchHistory,
    )..addColumns([newest])).getSingle();
    return row.read(newest);
  }

  /// Deletes the oldest queries beyond `maxEntries` and returns their keys. Runs
  /// inside the caller's transaction.
  Future<List<String>> _deleteBeyondBound() {
    final history = _db.searchHistory;
    return deleteBeyond(
      _db,
      history,
      history.folded,
      history.usedAtMs,
      (row) => row.folded,
      _maxEntries,
    );
  }

  /// Applies a committed write to the view: the rows the database returned,
  /// then the keys it removed. Nothing to do before [warm], which reads the
  /// database itself.
  void _updateView({
    List<SearchHistoryRow> written = const [],
    List<String> removed = const [],
  }) {
    if (!_warmUp.isWarm) return;
    for (final row in written) {
      _rows[row.folded] = row;
    }
    removed.forEach(_rows.remove);
  }
}

/// The newest [limit] queries of [rows], newest first, rows tied in time by
/// ascending folded key. The one place the order is made, so a read from the
/// database and the view cannot disagree.
List<String> _newestFirst(Iterable<SearchHistoryRow> rows, int limit) {
  final sorted = rows.toList()
    ..sort((a, b) {
      final byTime = b.usedAtMs.compareTo(a.usedAtMs);
      return byTime != 0 ? byTime : a.folded.compareTo(b.folded);
    });
  return List.unmodifiable(sorted.take(limit).map((row) => row.query));
}

/// The most queries a [SearchHistoryStore] keeps unless it is given another
/// bound: v2's `SearchHistory` kept 50.
@internal
const int searchHistoryMaxEntries = 50;

/// [newestFirst] as [SearchHistoryStore.replaceAll] keeps it: trimmed, without
/// empty entries, the first of those that fold alike, with its casing, and no
/// more than [maxEntries]; newest first, each with its folded key. The one
/// place those rules are made: the store and the v2 importer keep a list
/// through it.
@internal
List<({String folded, String query})> normalizeSearchHistory(
  Iterable<String> newestFirst, {
  required int maxEntries,
}) {
  final kept = <({String folded, String query})>[];
  final seen = <String>{};
  for (final entry in newestFirst) {
    if (kept.length >= maxEntries) break;
    final query = entry.trim();
    if (query.isEmpty) continue;
    final folded = query.toLowerCase();
    if (seen.add(folded)) kept.add((folded: folded, query: query));
  }
  return kept;
}

/// [entry], a query and its folded key, used at [usedAtMs], as a row with every
/// column set, so that it is written whole. The one place a query's columns
/// are mapped: the store and the v2 importer write through it.
@internal
SearchHistoryCompanion searchHistoryRow(
  ({String folded, String query}) entry, {
  required int usedAtMs,
}) => SearchHistoryCompanion(
  folded: Value(entry.folded),
  query: Value(entry.query),
  usedAtMs: Value(usedAtMs),
);
