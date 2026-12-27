import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart' show IterableExtension, MapEquality;
import 'package:crypto/crypto.dart' show sha256;
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show Episode;

import '../db/app_database.dart';
import '../portable/change_log.dart';
import '../portable/portable_record.dart' show PortableKind;
import 'store_support.dart';

/// A mark on an episode: watched or not, and when it was put there, in
/// milliseconds since the epoch.
typedef EpisodeMark = ({bool watched, int atMs});

/// What an [EpisodeWatchStore.change] wrote, and what it wrote over: all that
/// [EpisodeWatchStore.takeBack] needs. A key that had no mark isn't in
/// [before].
typedef MarksChange = ({
  Map<String, bool> written,
  int atMs,
  Map<String, EpisodeMark> before,
});

/// The key of [episode]'s mark, in the title at [titleUrl]: the sha256 of both,
/// as v2 made it, so that v2's marks count on.
///
/// An episode is known by its season, its number and its dub kind, so its mark
/// stays when its address changes. One without a number of its own
/// ([Episode.hasNumber]) is known by its address and its name. v2 took its
/// place in the list for a number, and a new episode at the top came up as
/// watched. The marks it set on such entries are under [episodeMarkKeyByPlace].
///
/// A hash is work: for a thousand episodes, let the event loop turn between.
String episodeMarkKey(String titleUrl, Episode episode) {
  final dub = episode.dubStatus.name;
  final own = episode.hasNumber
      ? '${episode.season}:${episode.episode}:$dub'
      : '${episode.url}:${episode.name}:$dub';
  return _keyOf(titleUrl, own);
}

/// The key under which v2 kept the mark of an [episode] it knew by another
/// number or in another season: those v2 gave it ([Episode.v2Number],
/// [Episode.v2Season]). Null for any other, and where another entry of the same
/// season and dub kind has that number for its own: the key is that one's.
///
/// Such a mark counts, as it did there, until the episode has one under its own
/// key ([episodeMarkKey]).
String? episodeMarkKeyByPlace(String titleUrl, Episode episode) =>
    switch (episode.v2Number) {
      null => null,
      final number => _keyOf(
        titleUrl,
        '${episode.v2Season ?? episode.season}:$number:'
        '${episode.dubStatus.name}',
      ),
    };

String _keyOf(String titleUrl, String own) =>
    sha256.convert(utf8.encode('$titleUrl|$own')).toString();

/// The marks a user puts on episodes by hand, watched or not watched: one row
/// per mark in `EpisodeWatchOverrides`, as v2 kept them in `settings_box`
/// under `episode_watch_overrides_v1`, a map from an episode's key to a bool
/// (`episode_watch_repository.dart:41-82` at f5523ae0, now
/// `StorageService._readEpisodeWatchOverrides`).
///
/// **Keys.** A mark's key is the sha256 hex v2 derives from the title's URL and
/// the episode's identity (`episode_watch_repository.dart:45-51` at f5523ae0).
/// It cannot be turned back into those URLs, so the store keeps it as it is,
/// and the caller derives it the way v2 does.
///
/// **Times.** Each [putAll] and [change] reads the clock once and stamps all its
/// marks with that time, `updatedAtMs`.
///
/// **Bounds.** [prune] keeps the newest `maxEntries` marks: newest first by
/// `updatedAtMs`, then by ascending key, so of marks tied in time at the
/// boundary the smaller keys stay. [putAll] prunes, in the same transaction
/// that wrote the marks, when they then exceed `maxEntries + 1000`, 5% of the
/// default bound, so that a write past the bound does not prune every time; if
/// the prune fails, the write is undone too. That prune goes by age alone, as
/// [prune] does: it does not spare the marks the call wrote, so ones stamped
/// older than the boundary (a clock running behind) go with the rest.
///
/// **The synchronous view**, for the v2 adapters only. After [warm] the store
/// keeps every mark in memory and answers [peek] at once; before that it
/// throws a [StateError]. The view changes only after a write's transaction
/// commits, and the write's future completes only after the view has changed,
/// so a caller that awaits a write reads it back. The writes and the warm-up
/// run one at a time, so a write issued while [warm] pages lands after the view
/// is built, and is in it. The view sees only writes made through this store:
/// the v2 importer writes the table directly, so the app warms the view after
/// the import. Call the writes outside any transaction of your own, which could
/// still roll back after the view has changed.
class EpisodeWatchStore {
  /// A store over [db]'s marks, bounded to [maxEntries] (not negative). Each
  /// [putAll] stamps its marks with [clock], the device's clock when none is
  /// given.
  EpisodeWatchStore(
    AppDatabase db, {
    int maxEntries = 20000,
    DateTime Function()? clock,
  }) : _db = db,
       _maxEntries = RangeError.checkNotNegative(maxEntries, 'maxEntries'),
       _clock = clock ?? DateTime.now;

  /// How far the marks may pass their bound before a [putAll] prunes: 5% of the
  /// default bound.
  static const int _slack = 1000;

  /// Marks a write puts into one statement batch, so that no task the main
  /// isolate runs builds more than this many statements.
  static const int _writeChunk = 250;

  final AppDatabase _db;

  /// Every mark that a person sets or takes back gets its mark of change here, for
  /// a backup and a sync.
  late final ChangeLog _log = ChangeLog.of(_db);
  final int _maxEntries;
  final DateTime Function() _clock;

  /// Every write and the warm-up run through this queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  final WarmUp _warmUp = WarmUp('EpisodeWatchStore');
  Map<String, bool> _marks = {};

  // --- Writes ---

  /// Writes each of [overrides], key to watched, replacing the mark of the same
  /// key whole, as v2's `setWatched` and `setManyWatched` replaced it in the
  /// map. All the marks get one time, read from the clock when the write runs,
  /// and go in one transaction: all or none.
  ///
  /// Prunes in the same transaction when the marks then exceed
  /// `maxEntries + 1000`, so if pruning fails the marks are not written
  /// either. The count comes from the database, warm or not.
  ///
  /// The map is read when [putAll] is called: later changes to it are not
  /// written.
  Future<void> putAll(Map<String, bool> overrides) =>
      _put(overrides, tellBefore: false);

  /// Writes [marks] as [putAll] does, and tells what was there before, so that
  /// [takeBack] can put it back.
  ///
  /// Marks that this write's prune took, once there are more than the store
  /// keeps, are not told and don't come back.
  Future<MarksChange> change(Map<String, bool> marks) =>
      _put(marks, tellBefore: true);

  /// Puts back what was there before [change]: the old marks with their old
  /// times, and no mark where there was none. All in one transaction.
  ///
  /// A mark that has been written or removed since stays as it is now, so a
  /// change can be taken back at any time after it, and twice does no more than
  /// once.
  Future<void> takeBack(MarksChange change) {
    if (change.written.isEmpty) return Future<void>.value();
    final keys = change.written.keys.toList(growable: false);
    final marks = _db.episodeWatchOverrides;
    return _queue.run(() async {
      final (written, removed) = await _db.transaction(() async {
        final written = <EpisodeWatchOverrideRow>[];
        final removed = <String>[];
        for (var from = 0; from < keys.length; from += _writeChunk) {
          final still =
              await (_db.select(marks)..where(
                    (t) =>
                        t.key.isIn(_chunkOf(keys, from)) &
                        t.updatedAtMs.equals(change.atMs),
                  ))
                  .get();
          final old = <EpisodeWatchOverrideRow>[];
          final gone = <String>[];
          for (final EpisodeWatchOverrideRow(:key, :watched) in still) {
            if (watched != change.written[key]) continue;
            if (change.before[key] case final mark?) {
              old.add(
                EpisodeWatchOverrideRow(
                  key: key,
                  watched: mark.watched,
                  updatedAtMs: mark.atMs,
                ),
              );
            } else {
              gone.add(key);
            }
          }
          if (old.isNotEmpty) {
            await _db.batch(
              (b) => b.insertAll(marks, old, mode: InsertMode.insertOrReplace),
            );
            written.addAll(old);
          }
          if (gone.isNotEmpty) {
            await (_db.delete(marks)..where((t) => t.key.isIn(gone))).go();
            removed.addAll(gone);
          }
        }
        await _log.changed(PortableKind.watched, [
          for (final row in written) row.key,
        ]);
        await _log.deleted(PortableKind.watched, removed);
        return (written, removed);
      });
      _updateView(written: written, removed: removed);
    });
  }

  /// Completes once every change asked for before it has ended, well or not, as
  /// `HistoryStore.settled`: the player marks an episode and waits for nothing.
  Future<void> settled() => _queue.run(() async {});

  Future<MarksChange> _put(
    Map<String, bool> overrides, {
    required bool tellBefore,
  }) {
    final wanted = Map.of(overrides);
    if (wanted.isEmpty) {
      return Future.value((
        written: wanted,
        atMs: 0,
        before: const <String, EpisodeMark>{},
      ));
    }
    final keys = wanted.keys.toList(growable: false);
    final marks = _db.episodeWatchOverrides;
    return _queue.run(() async {
      final stamp = _clock().millisecondsSinceEpoch;
      final (before, written, removed) = await _db.transaction(() async {
        final before = <String, EpisodeMark>{};
        final written = <EpisodeWatchOverrideRow>[];
        for (var from = 0; from < keys.length; from += _writeChunk) {
          final chunk = _chunkOf(keys, from);
          final there = _db.select(marks)..where((t) => t.key.isIn(chunk));
          if (tellBefore) {
            for (final row in await there.get()) {
              before[row.key] = (watched: row.watched, atMs: row.updatedAtMs);
            }
          }
          await _db.batch((b) {
            b.insertAll(marks, [
              for (final key in chunk)
                episodeWatchRow(key, watched: wanted[key]!, updatedAtMs: stamp),
            ], mode: InsertMode.insertOrReplace);
          });
          written.addAll(await there.get());
        }
        await _log.changed(PortableKind.watched, keys);
        final count = await marks.count().getSingle();
        final removed = count > _maxEntries + _slack
            ? await _deleteBeyondBound()
            : const <String>[];
        return (before, written, removed);
      });
      _updateView(written: written, removed: removed);
      return (written: wanted, atMs: stamp, before: before);
    });
  }

  static List<String> _chunkOf(List<String> keys, int from) =>
      keys.sublist(from, math.min(from + _writeChunk, keys.length));

  /// Removes the oldest marks beyond `maxEntries`, in one transaction, and
  /// returns how many went. See the class doc for the order and the ties.
  Future<int> prune() {
    return _queue.run(() async {
      final removed = await _db.transaction(_deleteBeyondBound);
      _updateView(removed: removed);
      return removed.length;
    });
  }

  // --- Reads ---

  /// Whether the episode with this key is marked watched (true) or not watched
  /// (false), or null when it has no mark.
  Future<bool?> get(String key) async {
    final row = await (_db.select(
      _db.episodeWatchOverrides,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.watched;
  }

  /// The marks of [keys] with their times, once. A key without a mark is left
  /// out.
  ///
  /// They are read as [watchKeys] reads them, a part at a time, but in turn with
  /// this store's writes: no part is older than another.
  Future<Map<String, EpisodeMark>> marksOf(Iterable<String> keys) {
    final wanted = {...keys}.toList(growable: false);
    return _queue.run(() async {
      final marks = <String, EpisodeMark>{};
      for (var from = 0; from < wanted.length; from += kStorePageSize) {
        if (from > 0) await Future<void>.delayed(Duration.zero);
        marks.addAll(await _part(wanted, from));
      }
      return marks;
    });
  }

  /// The marks of a page of [keys], the one that begins at [from].
  Future<Map<String, EpisodeMark>> _part(List<String> keys, int from) async {
    final some = keys.sublist(
      from,
      math.min(from + kStorePageSize, keys.length),
    );
    final rows = await (_db.select(
      _db.episodeWatchOverrides,
    )..where((t) => t.key.isIn(some))).get();
    return {
      for (final row in rows)
        row.key: (watched: row.watched, atMs: row.updatedAtMs),
    };
  }

  /// The marks of [keys] with their times, as they change: those that are there
  /// on listen, then each different answer. A key without a mark is left out, so
  /// that is no error and may come later.
  ///
  /// [keys] are read when this is called. They are asked for [kStorePageSize] at
  /// a time, and the event loop turns between, so a title with a thousand marks
  /// holds up no frame. A write that lands while they are read starts the read
  /// again: what is told is never half of it.
  ///
  /// Every write to the marks asks again, another title's too. They are rare:
  /// one when an episode ends, and what a person marks.
  Stream<Map<String, EpisodeMark>> watchKeys(Iterable<String> keys) {
    final wanted = {...keys}.toList(growable: false);
    late final StreamController<Map<String, EpisodeMark>> told;
    late final StreamSubscription<void> writes;
    var stale = true;
    var reading = false;

    Future<void> read() async {
      if (reading) return;
      reading = true;
      try {
        // Nobody hears an answer while the listener is paused, as a page's is
        // that another covers: one is read when it goes on.
        while (stale && told.hasListener && !told.isPaused) {
          stale = false;
          final marks = <String, EpisodeMark>{};
          for (var from = 0; from < wanted.length; from += kStorePageSize) {
            if (from > 0) await Future<void>.delayed(Duration.zero);
            if (stale || !told.hasListener) break;
            marks.addAll(await _part(wanted, from));
          }
          if (!stale && told.hasListener) told.add(marks);
        }
      } catch (error, stack) {
        if (told.hasListener) told.addError(error, stack);
      } finally {
        reading = false;
      }
      // Only a write makes it stale, so one came while a read failed. Nobody
      // else would read what it wrote until the next one.
      if (stale && told.hasListener && !told.isPaused) unawaited(read());
    }

    told = StreamController<Map<String, EpisodeMark>>(
      onListen: () {
        writes = _db
            .tableUpdates(TableUpdateQuery.onTable(_db.episodeWatchOverrides))
            .listen((_) {
              stale = true;
              unawaited(read());
            });
        unawaited(read());
      },
      onResume: () => unawaited(read()),
      onCancel: () => writes.cancel(),
    );
    return told.stream.distinct(
      const MapEquality<String, EpisodeMark>().equals,
    );
  }

  // --- The synchronous view ---

  /// Reads the table into the view, in primary-key order, 500 rows a query,
  /// yielding to the event loop between queries. Later calls share the first
  /// one's future; after a failure the next call starts again.
  Future<void> warm() => _warmUp.run(_queue, _load);

  /// Whether [warm] has completed, so [peek] answers.
  bool get isWarm => _warmUp.isWarm;

  /// The mark for this key, as [get] would give it, at once. Throws a
  /// [StateError] before [warm] has completed.
  bool? peek(String key) {
    _warmUp.check();
    return _marks[key];
  }

  // --- A backup and a sync, which write the table themselves ---

  /// As `HistoryStore.exclusively`.
  @internal
  Future<T> exclusively<T>(Future<T> Function() work) => _queue.run(work);

  /// As `HistoryStore.refresh`.
  @internal
  Future<void> refresh(Set<String> keys) async {
    if (!_warmUp.isWarm) return;
    for (final some in keys.slices(kStorePageSize)) {
      final rows = await (_db.select(
        _db.episodeWatchOverrides,
      )..where((t) => t.key.isIn(some))).get();
      _updateView(
        written: rows,
        removed: some.toSet().difference({
          for (final row in rows) row.key,
        }).toList(),
      );
    }
  }

  // --- Internals ---

  Future<void> _load() async {
    final marks = <String, bool>{};
    await readPages(
      _db,
      _db.episodeWatchOverrides,
      (t) => t.key,
      (row) => row.key,
      (row) => marks[row.key] = row.watched,
    );
    _marks = marks;
  }

  /// Deletes the marks beyond `maxEntries` and returns their keys. Runs inside
  /// the caller's transaction.
  Future<List<String>> _deleteBeyondBound() async {
    final marks = _db.episodeWatchOverrides;
    final removed = await deleteBeyond(
      _db,
      marks,
      marks.key,
      marks.updatedAtMs,
      (row) => row.key,
      _maxEntries,
    );
    await _log.dropped(PortableKind.watched, removed);
    return removed;
  }

  /// Applies a committed write to the view: the rows the database returned,
  /// then the keys it removed. Nothing to do before [warm], which reads the
  /// database itself.
  void _updateView({
    List<EpisodeWatchOverrideRow> written = const [],
    List<String> removed = const [],
  }) {
    if (!_warmUp.isWarm) return;
    for (final row in written) {
      _marks[row.key] = row.watched;
    }
    removed.forEach(_marks.remove);
  }
}

/// The mark of the episode [key], watched or not, stamped [updatedAtMs], as a
/// row with every column set, so that it is written whole. The one place a
/// mark's columns are mapped: the store and the v2 importer write through it.
@internal
EpisodeWatchOverridesCompanion episodeWatchRow(
  String key, {
  required bool watched,
  required int updatedAtMs,
}) => EpisodeWatchOverridesCompanion(
  key: Value(key),
  watched: Value(watched),
  updatedAtMs: Value(updatedAtMs),
);
