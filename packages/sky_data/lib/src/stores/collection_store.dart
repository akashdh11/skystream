import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../models/title_collection.dart';
import '../portable/change_log.dart';
import '../portable/portable_record.dart' show PortableKind;
import 'bookmark_store.dart';
import 'store_support.dart' show randomId;

/// The collections that a person made of their bookmarks, one row each in
/// `Collections`, with their titles in `CollectionTitles` by the bookmarks'
/// addresses.
///
/// A title in a collection is always a bookmark: `BookmarkStore` takes one out of
/// all of them with its bookmark. A sync may bring a title without its bookmark, or
/// without its collection: it is neither shown nor counted.
///
/// Every change gets its mark (`ChangeLog`), for a backup and a sync.
final class CollectionStore {
  /// A store over [db]'s collections. [clock] says when something was made.
  CollectionStore(AppDatabase db, {DateTime Function()? clock, this._random})
    : _db = db,
      _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final math.Random? _random;

  late final ChangeLog _log = ChangeLog.of(_db);

  /// The rows that [put] took out, by their keys, for as long as the app runs:
  /// whoever puts a title back finds it where it was.
  final Map<String, CollectionTitleRow> _takenOut = {};

  /// How far apart the places in a collection are. A title that is moved finds one
  /// between two others, and is the only one that changes.
  static const int _step = 1 << 16;

  // --- The collections ---

  /// Every collection as it changes, in the order they were made, each with how
  /// many titles it has and the first of them.
  Stream<List<TitleCollection>> watchAll() => _db
      .customSelect(
        _selectAll,
        variables: [Variable.withInt(TitleCollection.mostFirst)],
        readsFrom: {_db.collections, _db.collectionTitles, _db.bookmarks},
      )
      .watch()
      .map(_collectionsOf)
      .distinct(const ListEquality<TitleCollection>().equals);

  /// Makes a collection called [name] behind all the others, and gives its id. The
  /// title whose bookmark is kept under [url] is in it from the start, if one is
  /// given: there are both, or neither.
  Future<String> make(String name, {String? url}) {
    final id = randomId(_random);
    final called = _nameOf(name);
    return _db.transaction(() async {
      final last = _db.collections.position.max();
      final there = await (_db.selectOnly(
        _db.collections,
      )..addColumns([last])).getSingle();
      await _db
          .into(_db.collections)
          .insert(
            CollectionsCompanion.insert(
              id: id,
              name: called,
              position: (there.read(last) ?? 0) + 1,
              madeAtMs: _clock().millisecondsSinceEpoch,
            ),
          );
      await _log.changed(PortableKind.collection, [id]);
      if (url != null) await _putInto(await _keptAs(url), {id});
      return id;
    });
  }

  /// Calls the collection [id] [name].
  Future<void> rename(String id, String name) {
    final called = _nameOf(name);
    return _db.transaction(() async {
      final renamed =
          await (_db.update(_db.collections)..where((t) => t.id.equals(id)))
              .write(CollectionsCompanion(name: Value(called)));
      if (renamed > 0) await _log.changed(PortableKind.collection, [id]);
    });
  }

  /// Deletes the collection [id]. Its titles stay bookmarked.
  ///
  /// Another device that hasn't heard of it yet may give the collection a name
  /// meanwhile, and so bring it back. For that its titles stay, unseen, until the
  /// deletion is forgotten (`ChangeLog.forgetOldDeletions`). On a device in no sync
  /// they go at once.
  Future<void> remove(String id) => _db.transaction(() async {
    final gone = await (_db.delete(
      _db.collections,
    )..where((t) => t.id.equals(id))).go();
    if (gone > 0) await _log.deleted(PortableKind.collection, [id]);
    if (await _log.hasMetOthers()) return;
    await _takeOut((t) => t.collectionId.equals(id));
  });

  static String _nameOf(String name) => TitleCollection.isName(name)
      ? name.trim()
      : throw ArgumentError(
          'A name has 1 to ${TitleCollection.longestName} characters',
        );

  // --- Their titles ---

  /// The first [limit] titles of the collection [id] as they change, in the
  /// person's order, or all of them without a limit.
  Stream<List<ListedBookmark>> watchTitles(String id, {int? limit}) =>
      watchListed(
        _db,
        join:
            'JOIN collection_titles ct '
            'ON ct.title_url = b.url AND ct.collection_id = ? '
            'JOIN collections c ON c.id = ct.collection_id',
        order: 'ct.position, ct.added_at_ms, ct.title_url',
        variables: [Variable.withString(id)],
        limit: limit,
        readsFrom: {_db.collectionTitles, _db.collections},
      );

  /// What the title is kept under that somebody has as [url]: [url] itself, or, where
  /// its bookmark has gone under the title's own key meanwhile
  /// (`BookmarkStore.settle`), that key.
  Future<String> _keptAs(String url) async {
    final b = _db.bookmarks;
    final keys =
        await (_db.selectOnly(b)
              ..addColumns([b.url])
              ..where(b.url.equals(url) | b.madeFrom.equals(url)))
            .map((row) => row.read(b.url)!)
            .get();
    return keys.contains(url) ? url : keys.firstOrNull ?? url;
  }

  /// The collections that have the title whose bookmark is kept under [url].
  Future<Set<String>> having(String url) async {
    final kept = await _keptAs(url);
    final titles = _db.collectionTitles;
    final id = titles.collectionId;
    final rows =
        await (_db.selectOnly(titles)
              ..addColumns([id])
              ..join([
                innerJoin(
                  _db.collections,
                  _db.collections.id.equalsExp(id),
                  useColumns: false,
                ),
              ])
              ..where(titles.titleUrl.equals(kept)))
            .get();
    return {for (final row in rows) row.read(id)!};
  }

  /// Puts the title whose bookmark is kept under [url] into the collections [into],
  /// behind their other titles, and takes it out of [outOf]. One that this took out
  /// before goes back to its place.
  Future<void> put(
    String url, {
    Set<String> into = const {},
    Set<String> outOf = const {},
  }) async {
    final gone = await _db.transaction(() async {
      final kept = await _keptAs(url);
      final gone = await _takeOut(
        (t) => t.titleUrl.equals(kept) & t.collectionId.isIn(outOf),
      );
      await _putInto(kept, into);
      return gone;
    });
    _takenOut.addAll({for (final row in gone) collectionTitleKey(row): row});
  }

  Future<void> _putInto(String url, Set<String> into) async {
    var isIn = false;
    for (final id in into) {
      final before = _takenOut['$id/$url'];
      final last = _db.collectionTitles.position.max();
      final there =
          await (_db.selectOnly(_db.collectionTitles)
                ..addColumns([last])
                ..where(_db.collectionTitles.collectionId.equals(id)))
              .getSingle();
      final row = await _db
          .into(_db.collectionTitles)
          .insertReturningOrNull(
            CollectionTitlesCompanion.insert(
              collectionId: id,
              titleUrl: url,
              position: before?.position ?? (there.read(last) ?? 0) + _step,
              addedAtMs: before?.addedAtMs ?? _clock().millisecondsSinceEpoch,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      if (row == null) continue;
      isIn = true;
      await _log.changed(PortableKind.collectionTitle, [
        collectionTitleKey(row),
      ]);
    }
    // Another device may have removed the bookmark meanwhile. Whoever sorts it in
    // afterwards wants to keep it.
    if (isIn) await _log.changed(PortableKind.bookmark, [url]);
  }

  Future<List<CollectionTitleRow>> _takeOut(
    Expression<bool> Function($CollectionTitlesTable t) which,
  ) async {
    final gone = await (_db.delete(
      _db.collectionTitles,
    )..where(which)).goAndReturn();
    await _log.deleted(
      PortableKind.collectionTitle,
      gone.map(collectionTitleKey),
    );
    return gone;
  }

  /// Moves the title [url] of the collection [id] to the place before [before], or
  /// behind all the others, and says whether it did: one of the two may have gone
  /// meanwhile, or it is there already.
  Future<bool> move(String id, String url, {String? before}) =>
      _db.transaction(() async {
        final rows =
            await (_db.select(_db.collectionTitles)
                  ..where((t) => t.collectionId.equals(id))
                  ..orderBy([
                    (t) => OrderingTerm.asc(t.position),
                    (t) => OrderingTerm.asc(t.addedAtMs),
                    (t) => OrderingTerm.asc(t.titleUrl),
                  ]))
                .get();
        final from = rows.indexWhere((row) => row.titleUrl == url);
        if (from < 0) return false;
        final moved = rows.removeAt(from);
        final to = before == null
            ? rows.length
            : rows.indexWhere((row) => row.titleUrl == before);
        if (to < 0 || to == from) return false;
        final low = to == 0 ? null : rows[to - 1].position;
        final high = to == rows.length ? null : rows[to].position;
        final place = switch ((low, high)) {
          (final low?, final high?) => low + (high - low) ~/ 2,
          (final low?, null) => low + _step,
          (null, final high?) => high - _step,
          (null, null) => moved.position,
        };
        rows.insert(to, moved);
        final hasRoom =
            (low == null || place > low) && (high == null || place < high);
        await _place(id, {
          if (hasRoom)
            url: place
          else
            for (final (index, row) in rows.indexed)
              if (row.position != (index + 1) * _step)
                row.titleUrl: (index + 1) * _step,
        });
        return true;
      });

  Future<void> _place(String id, Map<String, int> places) async {
    await _db.batch((batch) {
      for (final MapEntry(key: url, value: place) in places.entries) {
        batch.update(
          _db.collectionTitles,
          CollectionTitlesCompanion(position: Value(place)),
          where: (t) => t.collectionId.equals(id) & t.titleUrl.equals(url),
        );
      }
    });
    await _log.changed(PortableKind.collectionTitle, [
      for (final url in places.keys) '$id/$url',
    ]);
  }
}

/// A row for each of the first titles of each collection, and one for a collection
/// that has none.
const String _selectAll = '''
SELECT c.id, c.name, t.title, t.poster_url, COALESCE(t.total, 0) AS total
FROM collections c
LEFT JOIN (
  SELECT ct.collection_id, b.title, b.poster_url,
    ROW_NUMBER() OVER (
      PARTITION BY ct.collection_id
      ORDER BY ct.position, ct.added_at_ms, ct.title_url
    ) AS place,
    COUNT(*) OVER (PARTITION BY ct.collection_id) AS total
  FROM collection_titles ct JOIN bookmarks b ON b.url = ct.title_url
) t ON t.collection_id = c.id AND t.place <= ?
ORDER BY c.position, c.made_at_ms, c.id, t.place''';

List<TitleCollection> _collectionsOf(List<QueryRow> rows) => List.unmodifiable([
  for (final some in rows.splitBetween((a, b) => a.data['id'] != b.data['id']))
    TitleCollection(
      id: some.first.data['id'] as String,
      name: some.first.data['name'] as String,
      count: some.first.data['total'] as int,
      first: [
        for (final QueryRow(:data) in some)
          if (data['title'] case final String title)
            (title: title, posterUrl: data['poster_url'] as String),
      ],
    ),
]);
