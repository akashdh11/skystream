import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, kCompletedFraction;

import '../db/app_database.dart';
import '../models/bookmark.dart';
import '../portable/change_log.dart';
import '../portable/portable_record.dart' show PortableKind;
import 'store_support.dart';

/// A bookmark in a list, and how much of it has been watched, from 0 to 1: of a
/// film that was begun and isn't finished, and null for every other title.
typedef ListedBookmark = ({Bookmark bookmark, double? progress});

/// The library: the titles the user bookmarked, one row per title in
/// `Bookmarks`, as v2's `library_box` held them under the title's URL (or its
/// md5 above 250 characters, [Bookmark.legacyKey]).
///
/// **Times.** The store reads no clock. The caller stamps each bookmark's
/// `addedAtMs`.
///
/// **Order.** [all] and [watchAll] list the newest first by `addedAtMs`. Of
/// bookmarks added at the same time, which is every bookmark imported from v2,
/// the order is v2's: by `legacyKey`, compared as Hive compared its String keys
/// (`String.compareTo`, UTF-16 code units, not SQLite's code points), so
/// imported bookmarks keep the order v2 listed them in. Bookmarks that also
/// share a key (only a damaged v2 box has them) come in URL order, so the order
/// is the same whichever was written first. [peekAllInLegacyOrder] lists by
/// `legacyKey`, whatever the times, which is how v2's `getLibraryItems` listed.
/// [watchNewest] has [all]'s order, but for a few characters: see there.
///
/// **No bound.** v2 never pruned the library, and neither does the store.
///
/// **The synchronous view**, for the v2 adapters only. After [warm] the store
/// keeps every bookmark in memory and answers [peekContains] and
/// [peekAllInLegacyOrder] at once; before that they throw a [StateError]. The
/// view changes only after a write has committed, and the write's future
/// completes only after the view has changed, so a caller that awaits a write
/// reads it back. The writes and the warm-up run one at a time, so a write
/// issued while [warm] pages lands after the view is built, and is in it. The
/// view sees only writes made through this store: the v2 importer writes the
/// table directly, so the app warms the view after the import. Call the writes
/// outside any transaction of your own, which could still roll back after the
/// view has changed.
///
/// Lists the store returns cannot be modified.
class BookmarkStore {
  /// A store over [db]'s bookmarks.
  BookmarkStore(AppDatabase db) : _db = db;

  final AppDatabase _db;

  /// Every change that a person makes gets its mark here, for a backup and a
  /// sync.
  late final ChangeLog _log = ChangeLog.of(_db);

  /// Every write and the warm-up run through this queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  final WarmUp _warmUp = WarmUp('BookmarkStore');
  Map<String, Bookmark> _byUrl = {};

  /// The rows that left the collections with their bookmarks, by the bookmarks'
  /// addresses, for as long as the app runs: whoever takes a bookmark back finds it
  /// where it was.
  final Map<String, List<CollectionTitleRow>> _takenOut = {};

  /// The bookmarks in [peekAllInLegacyOrder]'s order, built on demand and kept
  /// until the bookmarks change.
  List<Bookmark>? _inLegacyOrder;

  // --- Writes ---

  /// Saves [b], replacing the whole row of its URL, as Hive's `put` replaced
  /// the whole map.
  Future<void> add(Bookmark b) {
    return _queue.run(() async {
      final row = await _db.transaction(() async {
        await _log.changed(PortableKind.bookmark, [b.url]);
        final row = await _db
            .into(_db.bookmarks)
            .insertReturning(bookmarkRow(b), mode: InsertMode.insertOrReplace);
        await _putBack(b.url);
        return row;
      });
      _takenOut.remove(b.url);
      _updateView(added: [row]);
    });
  }

  /// Saves [b], unless its title is bookmarked already, and says whether it
  /// did.
  ///
  /// A bookmark that is there keeps its time, its place and its words, and
  /// takes from [b] what it lacks, as one from v2 lacks what opens an add-on's
  /// title. Only [Bookmark.madeFrom] is [b]'s when it has one: a title can be
  /// listed by several addresses, and the card that was pressed has to show
  /// that it is bookmarked.
  Future<bool> addOrKeep(Bookmark b) {
    return _queue.run(() async {
      final (row, isNew) = await _db.transaction(() async {
        final there = await _urlQuery(b.url).getSingleOrNull();
        final kept = there == null ? null : _bookmarkOf(there);
        final filled = kept == null ? b : _filled(kept, b);
        if (filled == kept) return (there!, false);
        await _log.changed(PortableKind.bookmark, [filled.url]);
        final row = await _db
            .into(_db.bookmarks)
            .insertReturning(
              bookmarkRow(filled),
              mode: InsertMode.insertOrReplace,
            );
        // Taken out while it was still under its card's address ([settle]), and
        // added under its key.
        if (kept == null) await _putBack(b.url, orOf: b.madeFrom);
        return (row, kept == null);
      });
      if (_takenOut.remove(b.url) == null && isNew) {
        _takenOut.remove(b.madeFrom);
      }
      _updateView(added: [row]);
      return isNew;
    });
  }

  /// The title that was bookmarked under [early], the address of its card, is [b]:
  /// its page has loaded and says the key that it is kept under. The bookmark goes
  /// there in one step, with its time, its collections, and what [b] lacks of it.
  /// Where the title was bookmarked under its key before, that one stays, as
  /// [addOrKeep] says.
  ///
  /// Nothing happens when there is none under [early] any more: a person has taken it
  /// out meanwhile. Nor with one that doesn't say it was made from there, as v2's.
  Future<void> settle(String early, Bookmark b) {
    if (early == b.url) return _fillIn(b);
    return _queue.run(() async {
      final row = await _db.transaction(() async {
        final first = await _urlQuery(early).getSingleOrNull();
        final there = await _urlQuery(b.url).getSingleOrNull();
        if (first == null && there?.madeFrom == early) {
          // It went there before. Another device that hadn't heard of it yet may
          // have sorted it into a collection meanwhile.
          await _moveInCollections(early, b.url);
        }
        if (first == null || first.madeFrom != early) return null;
        final row = await _db
            .into(_db.bookmarks)
            .insertReturning(
              there == null
                  ? bookmarkRow(_filled(b, _bookmarkOf(first)))
                        .copyWith(addedAtMs: Value(first.addedAtMs))
                  : bookmarkRow(_filled(_bookmarkOf(there), b))
                        .copyWith(madeFrom: Value(early)),
              mode: InsertMode.insertOrReplace,
            );
        await (_db.delete(
          _db.bookmarks,
        )..where((t) => t.url.equals(early))).go();
        await _log.changed(PortableKind.bookmark, [row.url]);
        await _log.deleted(PortableKind.bookmark, [early]);
        await _moveInCollections(early, row.url);
        if (there == null) await _putBack(row.url);
        return row;
      });
      if (row == null) return;
      _takenOut.remove(row.url);
      _updateView(added: [row], removed: [early]);
    });
  }

  /// Gives the bookmark of [b]'s title what it lacks and [b] has, where there is one.
  Future<void> _fillIn(Bookmark b) => _queue.run(() async {
    final row = await _db.transaction(() async {
      final there = await _urlQuery(b.url).getSingleOrNull();
      if (there == null) return null;
      final kept = _bookmarkOf(there);
      final filled = _filled(kept, b);
      if (filled == kept) return null;
      await _log.changed(PortableKind.bookmark, [filled.url]);
      return _db
          .into(_db.bookmarks)
          .insertReturning(
            bookmarkRow(filled),
            mode: InsertMode.insertOrReplace,
          );
    });
    if (row != null) _updateView(added: [row]);
  });

  /// The title that the collections have as [early] is [url] there from now on.
  Future<void> _moveInCollections(String early, String url) async {
    final rows = await (_db.delete(
      _db.collectionTitles,
    )..where((t) => t.titleUrl.equals(early))).goAndReturn();
    await _log.deleted(
      PortableKind.collectionTitle,
      rows.map(collectionTitleKey),
    );
    for (final row in rows) {
      final moved = await _db
          .into(_db.collectionTitles)
          .insertReturningOrNull(
            row.copyWith(titleUrl: url),
            mode: InsertMode.insertOrIgnore,
          );
      await _log.changed(PortableKind.collectionTitle, [
        if (moved != null) collectionTitleKey(moved),
      ]);
    }
  }

  /// Notes that the title of the bookmark [url] is listed by [address], if the
  /// bookmark doesn't know an address yet: from then on a card listed by it
  /// shows that its title is bookmarked ([watchMadeFrom]). For a bookmark of
  /// v2's whose title was opened from such a card.
  Future<void> noteMadeFrom(String url, String address) async {
    if (address.trim().isEmpty || address == url) return;
    await _queue.run(() async {
      final changed = await _db.transaction(() async {
        final changed =
            await (_db.update(_db.bookmarks)..where(
                  (t) =>
                      t.url.equals(url) &
                      (t.madeFrom.isNull() | t.madeFrom.trim().equals('')),
                ))
                .writeReturning(BookmarksCompanion(madeFrom: Value(address)));
        await _log.changed(PortableKind.bookmark, [
          for (final row in changed) row.url,
        ]);
        return changed;
      });
      _updateView(added: changed);
    });
  }

  /// Removes the bookmark of [url], if there is one, and takes the title out of
  /// every collection. [add] with the very bookmark brings it back to its place, in
  /// the collections too, as [addOrKeep] does there.
  Future<void> remove(String url) {
    return _queue.run(() => _remove((t) => t.url.equals(url)));
  }

  /// Removes the bookmark [b], and with it any other of the same title: v2 kept
  /// one title under a card's address and once more under its page's, and with
  /// one of them left the card would still show it as bookmarked
  /// ([noteMadeFrom] has joined them). Gives what it removed, which [add] brings
  /// back to its place.
  Future<List<Bookmark>> removeTitle(Bookmark b) {
    final listed = b.madeFrom ?? '';
    final addresses = {b.url, if (listed.trim().isNotEmpty) listed};
    return _queue.run(
      () => _remove((t) => t.url.isIn(addresses) | t.madeFrom.isIn(addresses)),
    );
  }

  /// Removes the bookmarks that [which] says, on the queue, and gives them.
  Future<List<Bookmark>> _remove(
    Expression<bool> Function($BookmarksTable t) which,
  ) async {
    final (removed, sorted) = await _db.transaction(() async {
      final removed = await (_db.delete(
        _db.bookmarks,
      )..where(which)).goAndReturn();
      final urls = [for (final row in removed) row.url];
      await _log.deleted(PortableKind.bookmark, urls);
      final sorted = await (_db.delete(
        _db.collectionTitles,
      )..where((t) => t.titleUrl.isIn(urls))).goAndReturn();
      await _log.deleted(
        PortableKind.collectionTitle,
        sorted.map(collectionTitleKey),
      );
      return (removed, sorted);
    });
    _takenOut.addAll(sorted.groupListsBy((row) => row.titleUrl));
    _updateView(removed: [for (final row in removed) row.url]);
    return [for (final row in removed) _bookmarkOf(row)];
  }

  /// Puts the title of the bookmark [url] back into the collections that it left
  /// with it, or with its bookmark [orOf], as far as they are still there.
  Future<void> _putBack(String url, {String? orOf}) async {
    final rows = _takenOut[url] ?? _takenOut[orOf];
    if (rows == null) return;
    final there =
        await (_db.select(_db.collections)..where(
              (t) => t.id.isIn([for (final row in rows) row.collectionId]),
            ))
            .get();
    final ids = {for (final row in there) row.id};
    for (final taken in rows) {
      if (!ids.contains(taken.collectionId)) continue;
      final row = taken.copyWith(titleUrl: url);
      await _db
          .into(_db.collectionTitles)
          .insert(row, mode: InsertMode.insertOrIgnore);
      await _log.changed(PortableKind.collectionTitle, [
        collectionTitleKey(row),
      ]);
    }
  }

  /// Removes every bookmark, and leaves the collections empty.
  Future<void> clear() {
    return _queue.run(() async {
      await _db.transaction(() async {
        await _log.deletesAll(
          PortableKind.bookmark,
          _db.bookmarks,
          _db.bookmarks.url,
        );
        await _db.delete(_db.bookmarks).go();
        final sorted = await _db.delete(_db.collectionTitles).goAndReturn();
        await _log.deleted(
          PortableKind.collectionTitle,
          sorted.map(collectionTitleKey),
        );
      });
      _takenOut.clear();
      _byUrl = {};
      _inLegacyOrder = null;
    });
  }

  // --- Reads ---

  /// Whether [url] is bookmarked.
  Future<bool> contains(String url) async =>
      await _urlQuery(url).getSingleOrNull() != null;

  /// [contains] as it changes: the current answer on listen, then only when the
  /// answer changes. Writes to other bookmarks, and a rewrite of this one, cause
  /// no event.
  Stream<bool> watchContains(String url) =>
      _urlQuery(url).watchSingleOrNull().map((row) => row != null).distinct();

  /// Every bookmark, newest first. See the class doc for the order.
  Future<List<Bookmark>> all() async =>
      _newestFirst(await _db.select(_db.bookmarks).get());

  /// [all] as it changes: the current list on listen, then each different list.
  Stream<List<Bookmark>> watchAll() => _db
      .select(_db.bookmarks)
      .watch()
      .map(_newestFirst)
      .distinct(const ListEquality<Bookmark>().equals);

  /// The newest [limit] bookmarks as they change, each with how much of it has
  /// been watched: the current list on listen, then each different one. Later
  /// pages are read by asking for more.
  ///
  /// The database sorts, so that a page of a large library is read without the
  /// rest. Of bookmarks added at the same time it compares the keys by code
  /// point, where [all] and v2 compare them by UTF-16 code unit: that differs
  /// for a character above U+FFFF, as an emoji, against one in U+E000..U+FFFF.
  Stream<List<ListedBookmark>> watchNewest({required int limit}) => watchListed(
    _db,
    order: 'b.added_at_ms DESC, b.legacy_key, b.url',
    limit: limit,
  );

  /// How many bookmarks there are, as it changes: the number on listen, then
  /// only when it is another. The database counts, and no bookmark is read.
  Stream<int> watchCount() => _db.bookmarks.count().watchSingle().distinct();

  /// The bookmark that a card listed by [address] shows: the newest one made
  /// from it ([Bookmark.madeFrom], the listing address it was added from) or
  /// kept under it (its [Bookmark.url], as v2 kept many), or null when there is
  /// none. It gives the answer on listen, then only when the answer changes.
  /// Writes to other bookmarks, and a rewrite of the answer that changes
  /// nothing, cause no event.
  ///
  /// Newest is by `addedAtMs`. Of bookmarks added at the same time, the answer
  /// is the first in ascending URL order, comparing code point by code point,
  /// which is how SQLite compares text. A blank [address] finds none: its
  /// stream gives null, and ends.
  Stream<Bookmark?> watchMadeFrom(String address) {
    if (address.trim().isEmpty) {
      return Stream<Bookmark?>.multi(
        (listener) => listener
          ..add(null)
          ..close(),
        isBroadcast: true,
      );
    }
    return (_db.select(_db.bookmarks)
          // Every card on screen asks this. Each half has an index of its own.
          ..where((t) => t.madeFrom.equals(address) | t.url.equals(address))
          ..orderBy([
            (t) => OrderingTerm.desc(t.addedAtMs),
            (t) => OrderingTerm.asc(t.url),
          ])
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row == null ? null : _bookmarkOf(row))
        .distinct();
  }

  // --- The synchronous view ---

  /// Reads the table into the view, in primary-key order, 500 rows a query,
  /// yielding to the event loop between queries. Later calls share the first
  /// one's future; after a failure the next call starts again.
  Future<void> warm() => _warmUp.run(_queue, _load);

  /// Whether [warm] has completed, so the `peek` methods answer.
  bool get isWarm => _warmUp.isWarm;

  /// Whether [url] is bookmarked, as [contains] would answer, at once. Throws a
  /// [StateError] before [warm] has completed.
  bool peekContains(String url) {
    _warmUp.check();
    return _byUrl.containsKey(url);
  }

  /// Every bookmark in the order v2's `getLibraryItems` listed them: by
  /// `legacyKey`, as `String.compareTo` compares. The same list until a write
  /// changes the bookmarks. Throws a [StateError] before [warm] has completed.
  List<Bookmark> peekAllInLegacyOrder() {
    _warmUp.check();
    return _inLegacyOrder ??= List.unmodifiable(
      _byUrl.values.toList()..sort(_legacyOrder),
    );
  }

  // --- A backup and a sync, which write the table themselves ---

  /// As `HistoryStore.exclusively`.
  @internal
  Future<T> exclusively<T>(Future<T> Function() work) => _queue.run(work);

  /// As `HistoryStore.refresh`.
  @internal
  Future<void> refresh(Set<String> urls) async {
    if (!_warmUp.isWarm) return;
    for (final some in urls.slices(kStorePageSize)) {
      final rows = await (_db.select(
        _db.bookmarks,
      )..where((t) => t.url.isIn(some))).get();
      _updateView(
        added: rows,
        removed: some.toSet().difference({
          for (final row in rows) row.url,
        }).toList(),
      );
    }
  }

  // --- Internals ---

  Future<void> _load() async {
    final bookmarks = <String, Bookmark>{};
    await readPages(
      _db,
      _db.bookmarks,
      (t) => t.url,
      (row) => row.url,
      (row) => bookmarks[row.url] = _bookmarkOf(row),
    );
    _byUrl = bookmarks;
    _inLegacyOrder = null;
  }

  /// Applies a committed write to the view: the rows the database returned,
  /// then the rows it removed. Nothing to do before [warm], which reads the
  /// database itself.
  void _updateView({
    List<BookmarkRow> added = const [],
    List<String> removed = const [],
  }) {
    if (!_warmUp.isWarm) return;
    var changed = added.isNotEmpty;
    for (final row in added) {
      _byUrl[row.url] = _bookmarkOf(row);
    }
    for (final url in removed) {
      if (_byUrl.remove(url) != null) changed = true;
    }
    if (changed) _inLegacyOrder = null;
  }

  SimpleSelectStatement<$BookmarksTable, BookmarkRow> _urlQuery(String url) =>
      _db.select(_db.bookmarks)..where((t) => t.url.equals(url));
}

/// [BookmarkStore.all]'s order: newest first, then by v2's key, then by URL.
/// The sort is here rather than in SQL because SQLite compares text by code
/// point and Hive compared it by UTF-16 code unit: they differ for a character
/// above U+FFFF against one in U+E000..U+FFFF.
int _newestFirstOrder(Bookmark a, Bookmark b) {
  final byTime = b.addedAtMs.compareTo(a.addedAtMs);
  return byTime != 0 ? byTime : _legacyOrder(a, b);
}

/// [BookmarkStore.peekAllInLegacyOrder]'s order: by v2's key as Hive compared
/// it (`String.compareTo`), then by URL.
int _legacyOrder(Bookmark a, Bookmark b) {
  final byKey = a.legacyKey.compareTo(b.legacyKey);
  return byKey != 0 ? byKey : a.url.compareTo(b.url);
}

List<Bookmark> _newestFirst(List<BookmarkRow> rows) =>
    List.unmodifiable(rows.map(_bookmarkOf).toList()..sort(_newestFirstOrder));

/// The bookmarks `b` that [join] leaves, in [order], as they change: the first
/// [limit] of them, or all without one. [variables] are those of [join], which may
/// read [readsFrom] too.
///
/// A film's history is the row of the same address. A finished film shows no bar,
/// by its mark or by its place ([HistoryStore]), and nor does one whose length
/// isn't known.
///
/// It is plain SQL, and [_listedOf] takes the values as they come: a typed read
/// of drift's looks each value up by its column, which takes many times as long
/// for a page of a hundred, on the caller's isolate.
@internal
Stream<List<ListedBookmark>> watchListed(
  AppDatabase db, {
  required String order,
  required int? limit,
  String join = '',
  List<Variable<Object>> variables = const [],
  Set<ResultSetImplementation<Object?, Object?>> readsFrom = const {},
}) => db
    .customSelect(
      '''
SELECT b.*, CAST(h.position_ms AS REAL) / h.duration_ms AS progress
FROM bookmarks b $join
LEFT JOIN history_entries h ON h.title_url = b.url
  AND b.content_type = 'movie'
  AND h.finished_at_ms IS NULL AND h.position_ms > 0 AND h.duration_ms > 0
  AND CAST(h.position_ms AS REAL) / h.duration_ms < $kCompletedFraction
ORDER BY $order
LIMIT ?''',
      variables: [...variables, Variable.withInt(limit ?? -1)],
      readsFrom: {db.bookmarks, db.historyEntries, ...readsFrom},
    )
    .watch()
    .map(
      (rows) => List<ListedBookmark>.unmodifiable([
        for (final row in rows) _listedOf(row.data),
      ]),
    )
    .distinct(const ListEquality<ListedBookmark>().equals);

/// The key that a title in a collection has in a mark and a record.
@internal
String collectionTitleKey(CollectionTitleRow row) =>
    '${row.collectionId}/${row.titleUrl}';

ListedBookmark _listedOf(Map<String, Object?> row) => (
  bookmark: Bookmark(
    url: row['url']! as String,
    legacyKey: row['legacy_key']! as String,
    title: row['title']! as String,
    posterUrl: row['poster_url']! as String,
    bannerUrl: row['banner_url'] as String?,
    description: row['description'] as String?,
    contentType: row['content_type']! as String,
    provider: row['provider'] as String?,
    addedAtMs: row['added_at_ms']! as int,
    madeFrom: row['made_from'] as String?,
    source: row['source'] as String?,
    addonType: row['addon_type'] as String?,
    addonRef: row['addon_ref'] as String?,
  ),
  progress: switch (row['progress'] as double?) {
    final progress? => math.min(progress, 1),
    null => null,
  },
);

/// [kept] as [BookmarkStore.addOrKeep] leaves it when [b], a bookmark of the
/// same title, is added again.
Bookmark _filled(Bookmark kept, Bookmark b) {
  bool isBlank(String? text) => text == null || text.trim().isEmpty;
  String? either(String? first, String? second) =>
      isBlank(first) ? second ?? first : first;
  // The provider, the source and the add-on's fields say together what opens
  // the title. Half of one answer and half of another would open a third.
  final opensAlike =
      kept.source == b.source || isBlank(kept.source) && isBlank(kept.provider);
  final opener = opensAlike ? b : kept;
  return Bookmark(
    url: kept.url,
    legacyKey: kept.legacyKey,
    title: either(kept.title, b.title)!,
    posterUrl: either(kept.posterUrl, b.posterUrl)!,
    bannerUrl: either(kept.bannerUrl, b.bannerUrl),
    description: either(kept.description, b.description),
    // `other` is what is written when nobody said.
    contentType: kept.contentType == MultimediaContentType.other.name
        ? b.contentType
        : either(kept.contentType, b.contentType)!,
    provider: either(kept.provider, opener.provider),
    addedAtMs: kept.addedAtMs,
    madeFrom: either(b.madeFrom, kept.madeFrom),
    source: either(kept.source, opener.source),
    addonType: either(kept.addonType, opener.addonType),
    addonRef: either(kept.addonRef, opener.addonRef),
  );
}

Bookmark _bookmarkOf(BookmarkRow row) => Bookmark(
  url: row.url,
  legacyKey: row.legacyKey,
  title: row.title,
  posterUrl: row.posterUrl,
  bannerUrl: row.bannerUrl,
  description: row.description,
  contentType: row.contentType,
  provider: row.provider,
  addedAtMs: row.addedAtMs,
  madeFrom: row.madeFrom,
  source: row.source,
  addonType: row.addonType,
  addonRef: row.addonRef,
);

/// [b] as a row, with every column set, null or not, so that it is written
/// whole. The one place a bookmark's columns are mapped: the store and the v2
/// importer write through it.
@internal
BookmarksCompanion bookmarkRow(Bookmark b) => BookmarksCompanion(
  url: Value(b.url),
  legacyKey: Value(b.legacyKey),
  title: Value(b.title),
  posterUrl: Value(b.posterUrl),
  bannerUrl: Value(b.bannerUrl),
  description: Value(b.description),
  contentType: Value(b.contentType),
  provider: Value(b.provider),
  addedAtMs: Value(b.addedAtMs),
  madeFrom: Value(b.madeFrom),
  source: Value(b.source),
  addonType: Value(b.addonType),
  addonRef: Value(b.addonRef),
);
