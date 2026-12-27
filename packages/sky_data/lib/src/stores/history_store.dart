import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show kCompletedFraction, placeOnceSeen;

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';
import '../models/history_models.dart';
import '../portable/change_log.dart';
import '../portable/portable_record.dart' show PortableKind;
import 'store_support.dart';

/// A title of the whole history ([HistoryStore.watchAll]), and whether it is
/// finished.
typedef WatchedTitle = ({HistoryEntry entry, bool isFinished});

/// Where a finished title was left ([HistoryStore.peekFinished]): the place of the
/// film, or of the one episode that its row names. It [isMarked] when this device or
/// another one has ended it, and not when only its place says so.
typedef FinishedPlace = ({
  int positionMs,
  int durationMs,
  int updatedAtMs,
  String? episodeUrl,
  int? season,
  int? episode,
  String? streamUrl,
  bool isMarked,
});

/// What a [HistoryStore.change] did: the title's row before and after it, and
/// the episodes' rows it deleted. Only [HistoryStore.takeBack] reads it.
final class HistoryChange {
  const HistoryChange._(this._titleUrl, this._before, this._after, this._gone);

  final String _titleUrl;
  final HistoryRow? _before;
  final HistoryRow? _after;
  final List<EpisodeProgressRow> _gone;
}

/// The titles whose add-on's address a [HistoryStore.readdress] changed. Only
/// [HistoryStore.restore] reads which they are. It shows no address.
final class ReaddressedHistory {
  const ReaddressedHistory._(
    this._titleUrls,
    this._left, [
    this._of = const {},
  ]);

  /// Those of several histories, each by the id of the profile it is of.
  const ReaddressedHistory.each(Map<String, ReaddressedHistory> of)
    : this._(const [], null, of);

  /// Of no title.
  static const ReaddressedHistory none = ReaddressedHistory._([], null);

  final List<String> _titleUrls;

  /// What their rows were left with.
  final String? _left;

  final Map<String, ReaddressedHistory> _of;

  /// Those of the profile [id].
  ReaddressedHistory of(String id) => _of[id] ?? none;

  /// How many titles there are.
  int get count =>
      _of.values.fold(_titleUrls.length, (sum, each) => sum + each.count);
}

/// Where the address of an add-on stands with what was watched from it.
abstract interface class WatchedAddresses {
  /// Puts [to] in the place of the add-on's address [from] in every title that
  /// has it, or forgets it there with null. When a write fails, all of it is as
  /// it was.
  Future<ReaddressedHistory> readdress(String from, String? to);

  /// The add-on at [address] is there again: the titles of [rows] get it back.
  Future<void> restore(ReaddressedHistory rows, String address);
}

/// Rows a [HistoryStore] removed: title URLs and episode URLs.
typedef _Removed = ({List<String> titles, List<String> episodes});

/// The watch history behind Continue Watching and every resume position: one
/// row per title in `HistoryEntries` and one per episode in `EpisodeProgress`,
/// as v2's `history_box` held them under the title URL and under `EP_` + the
/// episode URL.
///
/// **Times.** The store reads no clock. Every write carries its own time: the
/// entries' `updatedAtMs` and [touch]'s `timestampMs`, stamped by the caller
/// as v2's `saveProgress` stamped its rows.
///
/// **Order.** [recent], [watchRecent] and [peekNewestFirst] list titles newest
/// first by `updatedAtMs`; rows written at the same millisecond come in
/// ascending URL order, comparing code point by code point, which is how
/// SQLite compares text. [episodesOf] and [watchEpisodesOf] use the same order
/// for a title's episodes: newest first, then ascending episode URL.
///
/// **Finished titles.** [finish] keeps the title's row and marks it: it stays in
/// the person's history, which is [watchAll]'s, and nothing else sees it. Every
/// other read and the synchronous view leave it out, as if it had been removed,
/// so it is not in Continue Watching. It has no episode rows either. Playing it
/// again takes the mark away ([saveProgress]).
///
/// It keeps the place where it was left, for whoever opens that film or that
/// episode again: [anyTitle] and [peekFinished] give it, and [keepPlace] puts
/// another one over it.
///
/// A film stored at [kCompletedFraction] of its length or more is finished without
/// the mark too, whoever wrote it so: v2, whose line was later, a backup, or another
/// device. An episode there isn't the end of its series, and what comes after it is
/// for whoever has the list to say.
///
/// **Chosen tracks.** The sound and the subtitle that a person chose in a title are
/// on its row ([keepTracks], [peekTracks]) and in no [HistoryEntry]: whoever writes
/// one can't know of them, and every write leaves them as they are. They go when
/// the row goes.
///
/// **Bounds.** [prune] keeps the newest `maxTitles` titles, finished ones only
/// where the others leave room, and, separately, the newest `maxEpisodes`
/// episodes, in the order above, so of rows tied in time at the boundary the
/// smaller URLs stay. The bounds do not touch each
/// other: pruning a title leaves its episode rows, as v2's orphan `EP_` rows
/// still answered `getPosition`. [saveProgress] prunes when titles exceed
/// `maxTitles + 50` or episodes exceed `maxEpisodes + 500`, and that prune
/// never removes the rows the save wrote, however old their time: they count
/// as kept, and the oldest other rows go instead.
///
/// **The synchronous view**, for the v2 adapters only. After [warm] the store
/// keeps every row in memory and answers [peekTitle], [peekEpisode] and
/// [peekNewestFirst] at once; before that they throw a [StateError]. The view
/// changes only after a write's transaction commits, and the write's future
/// completes only after the view has changed, so a caller that awaits a write
/// reads it back. The writes and the warm-up run one at a time, so a write
/// issued while [warm] pages lands after the view is built, and is in it. The
/// view sees only writes made through this store: the v2 importer writes the
/// tables directly, so the app warms the view after the import. Call the
/// writes outside any transaction of your own, which could still roll back
/// after the view has changed.
///
/// Lists the store returns cannot be modified.
class HistoryStore implements WatchedAddresses {
  /// A store over [db]'s history tables, bounded to [maxTitles] titles and
  /// [maxEpisodes] episodes (neither may be negative).
  ///
  /// [onTitlesGone] hears which titles have no row any more, or null when all of
  /// them went, whoever took them out: a person, the bounds, a backup or a sync.
  HistoryStore(
    AppDatabase db, {
    int maxTitles = 1000,
    int maxEpisodes = 10000,
    this._onTitlesGone,
  }) : _db = db,
       _maxTitles = RangeError.checkNotNegative(maxTitles, 'maxTitles'),
       _maxEpisodes = RangeError.checkNotNegative(maxEpisodes, 'maxEpisodes');

  /// How far the titles, and the episodes, may pass their bound before a save
  /// prunes: 5% of the default bounds, so that a save past a bound does not
  /// prune every time.
  static const int _titleSlack = 50;
  static const int _episodeSlack = 500;

  /// Episodes a [takeBack] writes into one statement batch, so that no task the
  /// main isolate runs builds more than this many statements, and titles a
  /// [readdress] changes in one statement, whose rows it reads back.
  static const int _writeChunk = 250;

  final AppDatabase _db;
  final void Function(List<String>? titles)? _onTitlesGone;

  /// Every change that a person makes gets its mark here, for a backup and a
  /// sync. A [prune] takes the marks of what goes with it, and [readdress] makes
  /// none: what was watched is the same.
  late final ChangeLog _log = ChangeLog.of(_db);
  final int _maxTitles;
  final int _maxEpisodes;

  /// Every write and the warm-up run through this queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  final MovedAddresses _moved = MovedAddresses();

  final WarmUp _warmUp = WarmUp('HistoryStore');
  Map<String, HistoryEntry> _titles = {};
  Map<String, EpisodeProgressEntry> _episodes = {};

  /// Where the finished titles were left.
  Map<String, FinishedPlace> _finished = {};

  /// The chosen tracks of the titles that have any, the finished ones too.
  Map<String, ChosenTracks> _tracks = {};

  /// The titles newest first, built on demand and kept until the titles change.
  List<HistoryEntry>? _newestFirst;

  // --- Writes ---

  /// Writes [title] and, for an episode of a series, [episode], each replacing
  /// its whole row, as Hive's `put` replaced the whole map, but for the title's
  /// chosen tracks. [episode] must belong to [title].
  ///
  /// A finished title is being watched again, and is unfinished from then on:
  /// unless [title] is at [kCompletedFraction] of its length or more. That is
  /// the player's last word on a title that it has just ended, so the title stays
  /// finished, and [episode] isn't written.
  ///
  /// Prunes in the same transaction when titles then exceed `maxTitles + 50`
  /// or episodes exceed `maxEpisodes + 500`, so if pruning fails the save is
  /// undone too. Both counts come from the database, warm or not. That prune
  /// keeps the rows this save wrote, even when a clock running behind made
  /// them the oldest, and removes the oldest other rows in their place.
  Future<void> saveProgress(
    HistoryEntry title, {
    EpisodeProgressEntry? episode,
  }) {
    _checkEpisodeOf(title, episode);
    return _queue.run(() async {
      final (
        savedTitle,
        savedEpisode,
        pruned,
      ) = await _db.transaction(() async {
        final before = await _rowOf(title.titleUrl);
        final finishedAtMs = _isPlayedOut(title) ? before?.finishedAtMs : null;
        final savedTitle = await _db
            .into(_db.historyEntries)
            .insertReturning(
              historyTitleRow(title).copyWith(
                finishedAtMs: Value(finishedAtMs),
                chosenAudio: Value(before?.chosenAudio),
                chosenSubtitle: Value(before?.chosenSubtitle),
              ),
              mode: InsertMode.insertOrReplace,
            );
        final savedEpisode = episode == null || finishedAtMs != null
            ? null
            : await _db
                  .into(_db.episodeProgress)
                  .insertReturning(
                    episodeProgressRow(episode),
                    mode: InsertMode.insertOrReplace,
                  );
        await _log.changed(PortableKind.title, [savedTitle.titleUrl]);
        await _log.changed(PortableKind.episode, [?savedEpisode?.episodeUrl]);
        final titles = await _db.historyEntries.count().getSingle();
        final episodes = await _db.episodeProgress.count().getSingle();
        final overBounds =
            titles > _maxTitles + _titleSlack ||
            episodes > _maxEpisodes + _episodeSlack;
        final pruned = overBounds
            ? await _deleteBeyondBounds(
                savedTitleUrl: title.titleUrl,
                savedEpisodeUrl: episode?.episodeUrl,
              )
            : _nothingRemoved;
        return (savedTitle, savedEpisode, pruned);
      });
      _updateView(
        titles: [savedTitle],
        episodes: [?savedEpisode],
        removed: pruned,
      );
    });
  }

  static void _checkEpisodeOf(
    HistoryEntry title,
    EpisodeProgressEntry? episode,
  ) {
    if (episode != null && episode.titleUrl != title.titleUrl) {
      throw ArgumentError.value(
        episode.titleUrl,
        'episode.titleUrl',
        'is not the URL of the title saved with it, ${title.titleUrl}',
      );
    }
  }

  /// Puts the place of [title], and of [episode], over the one the history has of
  /// that same film or episode, and moves nothing by it: no row is made, a series
  /// that stands on another episode stays there, and a finished title stays
  /// finished. Nothing but the place and its time changes.
  ///
  /// The title's row is of the same episode when it names the address of [title]'s.
  /// Where one of them has none it is told by its season and number: give none that
  /// is only a place in a list. The Sub and the Dub of an episode have one number.
  Future<void> keepPlace(HistoryEntry title, {EpisodeProgressEntry? episode}) {
    _checkEpisodeOf(title, episode);
    return _queue.run(() async {
      final (titles, episodes) = await _db.transaction(() async {
        final before = await _rowOf(title.titleUrl);
        final titles = before == null || !_isAtSame(before, title)
            ? const <HistoryRow>[]
            : await (_db.update(_db.historyEntries)
                    ..where((t) => t.titleUrl.equals(title.titleUrl)))
                  .writeReturning(
                    HistoryEntriesCompanion(
                      positionMs: Value(title.positionMs),
                      durationMs: Value(title.durationMs),
                      updatedAtMs: Value(title.updatedAtMs),
                      // One that was finished by its place alone needs the mark now.
                      finishedAtMs: Value(
                        before.finishedAtMs ??
                            (_isOver(before) ? before.updatedAtMs : null),
                      ),
                    ),
                  );
        final episodes = episode == null
            ? const <EpisodeProgressRow>[]
            : await (_db.update(_db.episodeProgress)
                    ..where((t) => t.episodeUrl.equals(episode.episodeUrl)))
                  .writeReturning(
                    EpisodeProgressCompanion(
                      positionMs: Value(episode.positionMs),
                      durationMs: Value(episode.durationMs),
                      updatedAtMs: Value(episode.updatedAtMs),
                    ),
                  );
        await _log.changed(PortableKind.title, [
          for (final row in titles) row.titleUrl,
        ]);
        await _log.changed(PortableKind.episode, [
          for (final row in episodes) row.episodeUrl,
        ]);
        return (titles, episodes);
      });
      _updateView(titles: titles, episodes: episodes);
    });
  }

  /// Whether [row] is at what [title] is at.
  static bool _isAtSame(HistoryRow row, HistoryEntry title) {
    if (!_episodic.contains(title.contentType)) return true;
    if (title.lastEpisodeUrl != null && row.lastEpisodeUrl != null) {
      return row.lastEpisodeUrl == title.lastEpisodeUrl;
    }
    return title.season != null &&
        title.episode != null &&
        row.season == title.season &&
        row.episode == title.episode;
  }

  /// Notes what a person chose in the title at [titleUrl], finished or not, with its
  /// row: the title has it for its next time, on this device and on their others.
  /// What [tracks] says nothing of stays as it is.
  ///
  /// Nothing else of the row changes, nor its place in any list. A title without a
  /// row gets none, and nothing is kept of it.
  Future<void> keepTracks(String titleUrl, ChosenTracks tracks) {
    if (tracks.audio == null && tracks.subtitle == null) return Future.value();
    return _queue.run(() async {
      final rows = await _db.transaction(() async {
        final rows =
            await (_db.update(
              _db.historyEntries,
            )..where((t) => t.titleUrl.equals(titleUrl))).writeReturning(
              HistoryEntriesCompanion(
                chosenAudio: _chosen(tracks.audio),
                chosenSubtitle: _chosen(tracks.subtitle),
              ),
            );
        await _log.changed(PortableKind.title, [
          for (final row in rows) row.titleUrl,
        ]);
        return rows;
      });
      if (_warmUp.isWarm) rows.forEach(_noteTracks);
    });
  }

  static Value<String?> _chosen(String? track) => track == null
      ? const Value.absent()
      : Value(track.isEmpty ? null : track);

  /// Ends the title: it was played to its end at [atMs]. Its row stays and is
  /// marked as finished, and its episodes' rows go, as [remove] would take them.
  /// A title without a row gets none.
  ///
  /// Its `updatedAtMs` stays, so it keeps its place in [watchAll]. So does where
  /// it was left; with [startsOver] it was left at its end, whatever the row says.
  Future<void> finish(
    String titleUrl, {
    required int atMs,
    bool startsOver = false,
  }) {
    return _queue.run(() async {
      final (titles, episodes) = await _db.transaction(() async {
        final before = startsOver ? await _rowOf(titleUrl) : null;
        final titles =
            await (_db.update(
              _db.historyEntries,
            )..where((t) => t.titleUrl.equals(titleUrl))).writeReturning(
              HistoryEntriesCompanion(
                finishedAtMs: Value(atMs),
                positionMs: before == null
                    ? const Value.absent()
                    : Value(
                        placeOnceSeen(
                          Duration(milliseconds: before.positionMs),
                          duration: Duration(milliseconds: before.durationMs),
                        ).inMilliseconds,
                      ),
              ),
            );
        final episodes = await (_db.delete(
          _db.episodeProgress,
        )..where((t) => t.titleUrl.equals(titleUrl))).goAndReturn();
        final gone = [for (final row in episodes) row.episodeUrl];
        await _log.changed(PortableKind.title, [
          for (final row in titles) row.titleUrl,
        ]);
        await _log.deleted(PortableKind.episode, gone);
        return (titles, gone);
      });
      _updateView(
        titles: titles,
        removed: (titles: const [], episodes: episodes),
      );
    });
  }

  /// Changes what the history says of the title at [titleUrl], in one
  /// transaction, and tells what [takeBack] needs to undo it:
  ///
  /// - [title] takes the place of the title's row, whole. A title without a row
  ///   gets none.
  /// - The rows of its episodes in [forget] go.
  /// - With [finishedAtMs] the title is finished, as [finish] does it. Not
  ///   together with [title].
  ///
  /// With [onlyIf] nothing changes, and the answer is null, unless the title's
  /// row is still that one: it was read a while ago, and what is asked for here
  /// was worked out from it.
  Future<HistoryChange?> change(
    String titleUrl, {
    HistoryEntry? title,
    Set<String> forget = const {},
    int? finishedAtMs,
    HistoryEntry? onlyIf,
  }) {
    if (title != null && title.titleUrl != titleUrl) {
      throw ArgumentError.value(
        title.titleUrl,
        'title.titleUrl',
        'is not the URL of the title to change, $titleUrl',
      );
    }
    if (title != null && finishedAtMs != null) {
      throw ArgumentError(
        'A finished title keeps its row: give one of the two',
      );
    }
    final episodes = forget.toList(growable: false);
    final h = _db.historyEntries;
    final e = _db.episodeProgress;
    return _queue.run(() async {
      final change = await _db.transaction(() async {
        final before = await _rowOf(titleUrl);
        if (onlyIf != null &&
            (before == null || _isOver(before) || _titleOf(before) != onlyIf)) {
          return null;
        }
        final HistoryEntriesCompanion? row;
        if (before == null) {
          row = null;
        } else if (title != null) {
          row = historyTitleRow(title)
              .copyWith(finishedAtMs: const Value(null));
        } else if (finishedAtMs != null) {
          row = HistoryEntriesCompanion(finishedAtMs: Value(finishedAtMs));
        } else {
          row = null;
        }
        final after = row == null
            ? before
            : (await (_db.update(h)..where((t) => t.titleUrl.equals(titleUrl)))
                      .writeReturning(row))
                  .single;
        final gone = <EpisodeProgressRow>[];
        if (finishedAtMs != null) {
          gone.addAll(
            await (_db.delete(
              e,
            )..where((t) => t.titleUrl.equals(titleUrl))).goAndReturn(),
          );
        } else {
          for (final some in episodes.slices(kStorePageSize)) {
            gone.addAll(
              await (_db.delete(e)..where(
                    (t) =>
                        t.titleUrl.equals(titleUrl) & t.episodeUrl.isIn(some),
                  ))
                  .goAndReturn(),
            );
          }
        }
        if (row != null) await _log.changed(PortableKind.title, [titleUrl]);
        await _log.deleted(PortableKind.episode, [
          for (final row in gone) row.episodeUrl,
        ]);
        return HistoryChange._(titleUrl, before, after, gone);
      });
      if (change != null) {
        _updateView(
          titles: [?change._after],
          removed: (
            titles: const [],
            episodes: [for (final row in change._gone) row.episodeUrl],
          ),
        );
      }
      return change;
    });
  }

  /// Undoes [change], in one transaction, but for what has been written since:
  ///
  /// - The title's row goes back only if it is still the one the change left.
  /// - An episode's row comes back only if there is none by now, and not at all
  ///   for a title that was removed or finished meanwhile: those have none.
  ///
  /// The rows are what they were, times and all, so what comes back may be over
  /// the bounds again until the next save.
  Future<void> takeBack(HistoryChange change) {
    final HistoryChange(_titleUrl: titleUrl, _before: before, _after: after) =
        change;
    return _queue.run(() async {
      final (titles, episodes) = await _db.transaction(() async {
        final now = await _rowOf(titleUrl);
        final titles = [
          if (before != null && before != after && now == after) before,
        ];
        for (final row in titles) {
          await _db
              .into(_db.historyEntries)
              .insert(row, mode: InsertMode.insertOrReplace);
        }
        final hasNone = now != after && (now == null || _isOver(now));
        final episodes = <EpisodeProgressRow>[];
        if (!hasNone) {
          for (final some in change._gone.slices(_writeChunk)) {
            await _db.batch(
              (b) => b.insertAll(
                _db.episodeProgress,
                some,
                mode: InsertMode.insertOrIgnore,
              ),
            );
            episodes.addAll(
              await (_db.select(_db.episodeProgress)..where(
                    (t) => t.episodeUrl.isIn([
                      for (final row in some) row.episodeUrl,
                    ]),
                  ))
                  .get(),
            );
          }
        }
        await _log.changed(PortableKind.title, [
          for (final row in titles) row.titleUrl,
        ]);
        await _log.changed(PortableKind.episode, [
          for (final row in episodes) row.episodeUrl,
        ]);
        return (titles, episodes);
      });
      _updateView(titles: titles, episodes: episodes);
    });
  }

  /// Sets the time and position of the title row, and of the episode row at
  /// [episodeUrl] when one is given, as v2's
  /// `updateHistoryItemTimestampAndPosition` did: only rows that exist change,
  /// and the episode row only when the title row exists
  /// (`storage_service.dart:581-607`). No row is created, and a finished title
  /// stays as it is.
  Future<void> touch(
    String titleUrl, {
    String? episodeUrl,
    required int timestampMs,
    required int positionMs,
  }) {
    return _queue.run(() async {
      final (titles, episodes) = await _db.transaction(() async {
        final titles =
            await (_db.update(_db.historyEntries)..where(
                  (t) => t.titleUrl.equals(titleUrl) & _isOverIn(t).not(),
                ))
                .writeReturning(
                  HistoryEntriesCompanion(
                    updatedAtMs: Value(timestampMs),
                    positionMs: Value(positionMs),
                  ),
                );
        await _log.changed(PortableKind.title, [
          for (final row in titles) row.titleUrl,
        ]);
        if (titles.isEmpty || episodeUrl == null) {
          return (titles, const <EpisodeProgressRow>[]);
        }
        final episodes =
            await (_db.update(
              _db.episodeProgress,
            )..where((t) => t.episodeUrl.equals(episodeUrl))).writeReturning(
              EpisodeProgressCompanion(
                updatedAtMs: Value(timestampMs),
                positionMs: Value(positionMs),
              ),
            );
        await _log.changed(PortableKind.episode, [
          for (final row in episodes) row.episodeUrl,
        ]);
        return (titles, episodes);
      });
      _updateView(titles: titles, episodes: episodes);
    });
  }

  /// Removes the title row, finished or not, and every episode row of the title,
  /// as v2's `removeFromHistory` removed the `EP_` rows whose `url` matched.
  Future<void> remove(String titleUrl) {
    return _queue.run(() async {
      final removed = await _db.transaction(() async {
        final titles = await (_db.delete(
          _db.historyEntries,
        )..where((t) => t.titleUrl.equals(titleUrl))).goAndReturn();
        final episodes = await (_db.delete(
          _db.episodeProgress,
        )..where((t) => t.titleUrl.equals(titleUrl))).goAndReturn();
        final removed = (
          titles: [for (final row in titles) row.titleUrl],
          episodes: [for (final row in episodes) row.episodeUrl],
        );
        await _log.deleted(PortableKind.title, removed.titles);
        await _log.deleted(PortableKind.episode, removed.episodes);
        return removed;
      });
      _updateView(removed: removed);
    });
  }

  /// Completes once every change asked for before it has ended, well or not. The
  /// player writes a place and waits for nothing, so whoever ends the app does.
  Future<void> settled() => _queue.run(() async {});

  /// Removes every title and every episode, as v2's `clearAllHistory` cleared
  /// the box.
  Future<void> clear() {
    return _queue.run(() async {
      await _db.transaction(() async {
        final h = _db.historyEntries;
        final e = _db.episodeProgress;
        await _log.deletesAll(PortableKind.title, h, h.titleUrl);
        await _log.deletesAll(PortableKind.episode, e, e.episodeUrl);
        await _db.delete(_db.historyEntries).go();
        await _db.delete(_db.episodeProgress).go();
      });
      _onTitlesGone?.call(null);
      if (!_warmUp.isWarm) return;
      _titles = {};
      _episodes = {};
      _finished = {};
      _tracks = {};
      _newestFirst = null;
    });
  }

  /// Removes the oldest titles beyond `maxTitles`, finished ones first, and the
  /// oldest episodes beyond `maxEpisodes`, in one transaction, and returns how
  /// many rows went. See the class doc for the order and the ties.
  Future<int> prune() {
    return _queue.run(() async {
      final removed = await _db.transaction(_deleteBeyondBounds);
      _updateView(removed: removed);
      return removed.titles.length + removed.episodes.length;
    });
  }

  // --- The address of a title's Stremio add-on ---

  /// Puts [to] in the place of the add-on's address [from] in every title that
  /// has it, finished ones too, in one transaction. With null the address is
  /// forgotten: the title keeps its type and id, by which another add-on opens
  /// it. Nothing else of a row changes, so the order stays.
  ///
  /// [from] is found in whatever form it was stored
  /// ([ExtensionIds.normalizeStremioAddress]), and [to] is written normalised. A
  /// blank [from] is no address, and a second call finds nothing.
  ///
  /// From the call on, [addressNow] says it to whoever still holds [from]. When
  /// the write fails, all of it is as it was, that too.
  ///
  /// An address can hold a person's key. Neither the answer nor an error shows
  /// one.
  @override
  Future<ReaddressedHistory> readdress(String from, String? to) async {
    final old = ExtensionIds.normalizeStremioAddress(from);
    final next = to == null ? null : ExtensionIds.normalizeStremioAddress(to);
    if (old.isEmpty || old == next) return ReaddressedHistory.none;
    final undo = _moved.move(old, next);
    try {
      return await _queue.run(() async {
        final h = _db.historyEntries;
        final isOld = isStremioAddress(old);
        final rows = await _db.transaction(() async {
          final all = await _db
              .customSelect(
                'SELECT title_url, addon_url FROM history_entries '
                'WHERE addon_url IS NOT NULL ORDER BY title_url',
              )
              .get();
          return _setAddress(
            [
              for (final row in all)
                if (isOld(row.data['addon_url'] as String?))
                  row.data['title_url']! as String,
            ],
            next,
            where: h.addonUrl.isNotNull(),
          );
        });
        _updateView(titles: rows);
        return ReaddressedHistory._([
          for (final row in rows) row.titleUrl,
        ], next);
      });
    } on Object {
      undo();
      rethrow;
    }
  }

  /// The add-on at [address] is there again: [addressNow] gives its address as it
  /// is, and the titles of [rows] get it back, in one transaction.
  ///
  /// Only a row that is as [readdress] left it does: not one that is gone, or
  /// that another add-on has by now. Who added the add-on anew, by its address,
  /// has no rows to give back and passes [ReaddressedHistory.none].
  @override
  Future<void> restore(ReaddressedHistory rows, String address) async {
    final back = ExtensionIds.normalizeStremioAddress(address);
    if (back.isEmpty) return;
    _moved.isBack(back);
    if (rows._titleUrls.isEmpty) return;
    await _queue.run(() async {
      final a = _db.historyEntries.addonUrl;
      final left = rows._left;
      final changed = await _db.transaction(
        () => _setAddress(
          rows._titleUrls,
          back,
          where: left == null ? a.isNull() : a.equals(left),
        ),
      );
      _updateView(titles: changed);
    });
  }

  /// What a title's row may keep of [address], for whoever holds one for a
  /// while, as an open page and the player do: null once [readdress] forgot it,
  /// the one that took its place, or else [address] as it is.
  String? addressNow(String? address) => _moved.now(address);

  // --- Reads ---

  /// The title's row, or null when there is none or it is finished.
  Future<HistoryEntry?> title(String titleUrl) async {
    final row = await _titleQuery(titleUrl).getSingleOrNull();
    return row == null ? null : _titleOf(row);
  }

  /// The title's row as it changes. It emits the current row (null when there
  /// is none or it is finished) on listen, then only when that row changes:
  /// writes to other titles cause no event.
  Stream<HistoryEntry?> watchTitle(String titleUrl) =>
      _titleQuery(titleUrl)
          .watchSingleOrNull()
          .map((row) => row == null ? null : _titleOf(row))
          .distinct();

  /// The title's row and whether it is finished, or null when there is none.
  Future<WatchedTitle?> anyTitle(String titleUrl) async =>
      _watchedOf(await _rowOf(titleUrl));

  /// [anyTitle] as it changes, as [watchTitle] says it of an unfinished one.
  Stream<WatchedTitle?> watchAnyTitle(String titleUrl) =>
      (_db.select(_db.historyEntries)
            ..where((t) => t.titleUrl.equals(titleUrl)))
          .watchSingleOrNull()
          .map(_watchedOf)
          .distinct();

  static WatchedTitle? _watchedOf(HistoryRow? row) =>
      row == null ? null : (entry: _titleOf(row), isFinished: _isOver(row));

  /// The newest [limit] titles that aren't finished. See the class doc for the
  /// order.
  Future<List<HistoryEntry>> recent({int limit = 20}) async =>
      _titlesOf(await _recentQuery(limit).get());

  /// [recent] as it changes: the current list on listen, then each different
  /// list.
  Stream<List<HistoryEntry>> watchRecent({int limit = 20}) =>
      _recentQuery(limit)
          .watch()
          .map(_titlesOf)
          .distinct(const ListEquality<HistoryEntry>().equals);

  /// The newest [limit] titles of the whole history, finished ones too, in
  /// [recent]'s order: the current list on listen, then each different list.
  Stream<List<WatchedTitle>> watchAll({required int limit}) =>
      _newestQuery(limit)
          .watch()
          .map(
            (rows) => List<WatchedTitle>.unmodifiable([
              for (final row in rows) ?_watchedOf(row),
            ]),
          )
          .distinct(const ListEquality<WatchedTitle>().equals);

  /// The newest [limit] finished titles, which no other read but [watchAll]
  /// gives, in [recent]'s order.
  Future<List<HistoryEntry>> finished({required int limit}) async =>
      _titlesOf(await (_newestQuery(limit)..where(_isOverIn)).get());

  /// Whether the history holds no title at all, as it changes: the answer on
  /// listen, then only when it is another one.
  Stream<bool> watchIsEmpty() =>
      _newestQuery(1).watch().map((rows) => rows.isEmpty).distinct();

  /// The episode's row, or null when there is none.
  Future<EpisodeProgressEntry?> episode(String episodeUrl) async {
    final row = await (_db.select(
      _db.episodeProgress,
    )..where((t) => t.episodeUrl.equals(episodeUrl))).getSingleOrNull();
    return row == null ? null : _episodeOf(row);
  }

  /// The title's episodes, newest first, then by ascending episode URL.
  Future<List<EpisodeProgressEntry>> episodesOf(String titleUrl) async =>
      _episodesOf(await _episodesQuery(titleUrl).get());

  /// [episodesOf] as it changes: the current list on listen, then each
  /// different list.
  Stream<List<EpisodeProgressEntry>> watchEpisodesOf(String titleUrl) =>
      _episodesQuery(titleUrl)
          .watch()
          .map(_episodesOf)
          .distinct(const ListEquality<EpisodeProgressEntry>().equals);

  // --- The synchronous view ---

  /// Reads both tables into the view, in primary-key order, 500 rows a query,
  /// yielding to the event loop between queries. Later calls share the first
  /// one's future; after a failure the next call starts again.
  Future<void> warm() => _warmUp.run(_queue, _load);

  /// Whether [warm] has completed, so the `peek` methods answer.
  bool get isWarm => _warmUp.isWarm;

  /// The title's row, as [title] would give it, at once. Throws a [StateError]
  /// before [warm] has completed.
  HistoryEntry? peekTitle(String titleUrl) {
    _warmUp.check();
    return _titles[titleUrl];
  }

  /// Where the title at [titleUrl] was left, at once, if it is finished, and null
  /// if it isn't or has no row. Throws a [StateError] before [warm] has completed.
  FinishedPlace? peekFinished(String titleUrl) {
    _warmUp.check();
    return _finished[titleUrl];
  }

  /// The episode's row, as [episode] would give it, at once. Throws a
  /// [StateError] before [warm] has completed.
  EpisodeProgressEntry? peekEpisode(String episodeUrl) {
    _warmUp.check();
    return _episodes[episodeUrl];
  }

  /// What a person chose in the title at [titleUrl], finished or not, at once: null
  /// where they chose nothing. Throws a [StateError] before [warm] has completed.
  ChosenTracks? peekTracks(String titleUrl) {
    _warmUp.check();
    return _tracks[titleUrl];
  }

  /// Every title, newest first, in [recent]'s order. The same list until a
  /// write changes the titles. Throws a [StateError] before [warm] has
  /// completed.
  List<HistoryEntry> peekNewestFirst() {
    _warmUp.check();
    return _newestFirst ??= List.unmodifiable(
      _titles.values.toList()..sort(_newestFirstOrder),
    );
  }

  // --- A backup and a sync, which write the tables themselves ---

  /// Runs [work], which writes the tables, while nobody else does.
  @internal
  Future<T> exclusively<T>(Future<T> Function() work) => _queue.run(work);

  /// Reads the rows of [titles] and [episodes] into the view again, after [work]
  /// of [exclusively] was stored, and before that ends.
  @internal
  Future<void> refresh({
    required Set<String> titles,
    required Set<String> episodes,
  }) async {
    if (!_warmUp.isWarm) return;
    final h = _db.historyEntries;
    final e = _db.episodeProgress;
    for (final some in titles.slices(kStorePageSize)) {
      final rows = await (_db.select(
        h,
      )..where((t) => t.titleUrl.isIn(some))).get();
      _updateView(
        titles: rows,
        removed: (
          titles: some.toSet().difference({
            for (final row in rows) row.titleUrl,
          }).toList(),
          episodes: const [],
        ),
      );
    }
    for (final some in episodes.slices(kStorePageSize)) {
      final rows = await (_db.select(
        e,
      )..where((t) => t.episodeUrl.isIn(some))).get();
      _updateView(
        episodes: rows,
        removed: (
          titles: const [],
          episodes: some.toSet().difference({
            for (final row in rows) row.episodeUrl,
          }).toList(),
        ),
      );
    }
  }

  // --- Internals ---

  Future<void> _load() async {
    final titles = <String, HistoryEntry>{};
    _finished = {};
    _tracks = {};
    await readPages(
      _db,
      _db.historyEntries,
      (t) => t.titleUrl,
      (row) => row.titleUrl,
      (row) {
        if (!_isOver(row)) titles[row.titleUrl] = _titleOf(row);
        _noteFinished(row);
        _noteTracks(row);
      },
    );
    final episodes = <String, EpisodeProgressEntry>{};
    await readPages(
      _db,
      _db.episodeProgress,
      (t) => t.episodeUrl,
      (row) => row.episodeUrl,
      (row) => episodes[row.episodeUrl] = _episodeOf(row),
    );
    _titles = titles;
    _episodes = episodes;
    _newestFirst = null;
  }

  /// Deletes the titles and the episodes beyond the bounds. Runs inside the
  /// caller's transaction. A save passes the rows it has just written, which
  /// this prune then keeps (see [deleteBeyond]).
  Future<_Removed> _deleteBeyondBounds({
    String? savedTitleUrl,
    String? savedEpisodeUrl,
  }) async {
    final h = _db.historyEntries;
    final e = _db.episodeProgress;
    final removed = (
      titles: await deleteBeyond(
        _db,
        h,
        h.titleUrl,
        h.updatedAtMs,
        (row) => row.titleUrl,
        _maxTitles,
        spare: savedTitleUrl,
        goesFirst: _isOverIn(h),
      ),
      episodes: await deleteBeyond(
        _db,
        e,
        e.episodeUrl,
        e.updatedAtMs,
        (row) => row.episodeUrl,
        _maxEpisodes,
        spare: savedEpisodeUrl,
      ),
    );
    await _log.dropped(PortableKind.title, removed.titles);
    await _log.dropped(PortableKind.episode, removed.episodes);
    return removed;
  }

  /// Gives those of [titleUrls] whose row is as [where] says the add-on's address
  /// [address], and returns their rows. Runs inside the caller's transaction.
  Future<List<HistoryRow>> _setAddress(
    List<String> titleUrls,
    String? address, {
    required Expression<bool> where,
  }) async => [
    for (final some in titleUrls.slices(_writeChunk))
      ...await (_db.update(_db.historyEntries)
            ..where((t) => t.titleUrl.isIn(some) & where))
          .writeReturning(HistoryEntriesCompanion(addonUrl: Value(address))),
  ];

  /// Applies a committed write to the view: the rows the database returned,
  /// then the rows it removed. Nothing to do before [warm], which reads the
  /// database itself.
  void _updateView({
    List<HistoryRow> titles = const [],
    List<EpisodeProgressRow> episodes = const [],
    _Removed removed = _nothingRemoved,
  }) {
    if (removed.titles.isNotEmpty) _onTitlesGone?.call(removed.titles);
    if (!_warmUp.isWarm) return;
    for (final row in titles) {
      if (!_isOver(row)) {
        _titles[row.titleUrl] = _titleOf(row);
      } else {
        _titles.remove(row.titleUrl);
      }
      _noteFinished(row);
      _noteTracks(row);
    }
    for (final row in episodes) {
      _episodes[row.episodeUrl] = _episodeOf(row);
    }
    var titlesChanged = titles.isNotEmpty;
    for (final url in removed.titles) {
      if (_titles.remove(url) != null) titlesChanged = true;
      _finished.remove(url);
      _tracks.remove(url);
    }
    for (final url in removed.episodes) {
      _episodes.remove(url);
    }
    if (titlesChanged) _newestFirst = null;
  }

  void _noteFinished(HistoryRow row) {
    if (!_isOver(row)) {
      _finished.remove(row.titleUrl);
      return;
    }
    _finished[row.titleUrl] = (
      positionMs: row.positionMs,
      durationMs: row.durationMs,
      updatedAtMs: row.updatedAtMs,
      episodeUrl: row.lastEpisodeUrl,
      season: row.season,
      episode: row.episode,
      streamUrl: row.lastStreamUrl,
      isMarked: row.finishedAtMs != null,
    );
  }

  void _noteTracks(HistoryRow row) {
    final HistoryRow(:titleUrl, :chosenAudio, :chosenSubtitle) = row;
    if (chosenAudio == null && chosenSubtitle == null) {
      _tracks.remove(titleUrl);
    } else {
      _tracks[titleUrl] = (audio: chosenAudio, subtitle: chosenSubtitle);
    }
  }

  static bool _isPlayedOut(HistoryEntry title) =>
      _isPastLine(title.positionMs, title.durationMs);

  static bool _isPastLine(int positionMs, int durationMs) =>
      durationMs > 0 && positionMs / durationMs >= kCompletedFraction;

  /// The types of a title whose row holds the place of one episode.
  static const List<String> _episodic = ['series', 'anime'];

  /// Whether the title of [row] is finished: by its mark, or, of a film, by its
  /// place. [_isOverIn] asks the database the same.
  static bool _isOver(HistoryRow row) =>
      row.finishedAtMs != null ||
      !_episodic.contains(row.contentType) &&
          _isPastLine(row.positionMs, row.durationMs);

  static Expression<bool> _isOverIn($HistoryEntriesTable t) =>
      t.finishedAtMs.isNotNull() |
      (t.contentType.isNotIn(_episodic) &
          t.durationMs.isBiggerThanValue(0) &
          (t.positionMs.cast<double>() / t.durationMs.cast<double>())
              .isBiggerOrEqualValue(kCompletedFraction));

  /// The title's row, finished or not.
  Future<HistoryRow?> _rowOf(String titleUrl) => (_db.select(
    _db.historyEntries,
  )..where((t) => t.titleUrl.equals(titleUrl))).getSingleOrNull();

  SimpleSelectStatement<$HistoryEntriesTable, HistoryRow> _titleQuery(
    String titleUrl,
  ) =>
      _db.select(_db.historyEntries)
        ..where((t) => t.titleUrl.equals(titleUrl) & _isOverIn(t).not());

  SimpleSelectStatement<$HistoryEntriesTable, HistoryRow> _recentQuery(
    int limit,
  ) => _newestQuery(limit)..where((t) => _isOverIn(t).not());

  SimpleSelectStatement<$HistoryEntriesTable, HistoryRow> _newestQuery(
    int limit,
  ) => _db.select(_db.historyEntries)
    ..orderBy([
      (t) => OrderingTerm.desc(t.updatedAtMs),
      (t) => OrderingTerm.asc(t.titleUrl),
    ])
    ..limit(limit);

  SimpleSelectStatement<$EpisodeProgressTable, EpisodeProgressRow>
  _episodesQuery(String titleUrl) => _db.select(_db.episodeProgress)
    ..where((t) => t.titleUrl.equals(titleUrl))
    ..orderBy([
      (t) => OrderingTerm.desc(t.updatedAtMs),
      (t) => OrderingTerm.asc(t.episodeUrl),
    ]);
}

const _Removed _nothingRemoved = (titles: [], episodes: []);

/// [HistoryStore.recent]'s order: newest first, then ascending URL in the
/// order SQLite compares text.
int _newestFirstOrder(HistoryEntry a, HistoryEntry b) {
  final byTime = b.updatedAtMs.compareTo(a.updatedAtMs);
  return byTime != 0 ? byTime : _compareCodePoints(a.titleUrl, b.titleUrl);
}

/// Compares [a] and [b] code point by code point: the order of SQLite's
/// `BINARY` collation on UTF-8 text. [String.compareTo] compares UTF-16 code
/// units instead, which puts a character above U+FFFF before one in
/// U+E000..U+FFFF.
int _compareCodePoints(String a, String b) {
  final x = a.runes.iterator;
  final y = b.runes.iterator;
  for (;;) {
    final hasX = x.moveNext();
    final hasY = y.moveNext();
    if (!hasX || !hasY) return (hasX ? 1 : 0) - (hasY ? 1 : 0);
    final byCodePoint = x.current - y.current;
    if (byCodePoint != 0) return byCodePoint;
  }
}

List<HistoryEntry> _titlesOf(List<HistoryRow> rows) =>
    List.unmodifiable(rows.map(_titleOf));

List<EpisodeProgressEntry> _episodesOf(List<EpisodeProgressRow> rows) =>
    List.unmodifiable(rows.map(_episodeOf));

HistoryEntry _titleOf(HistoryRow row) => HistoryEntry(
  titleUrl: row.titleUrl,
  title: row.title,
  posterUrl: row.posterUrl,
  bannerUrl: row.bannerUrl,
  description: row.description,
  contentType: row.contentType,
  provider: row.provider,
  tmdbId: row.tmdbId,
  imdbId: row.imdbId,
  source: row.source,
  addonUrl: row.addonUrl,
  addonType: row.addonType,
  positionMs: row.positionMs,
  durationMs: row.durationMs,
  lastStreamUrl: row.lastStreamUrl,
  lastEpisodeUrl: row.lastEpisodeUrl,
  season: row.season,
  episode: row.episode,
  episodeTitle: row.episodeTitle,
  episodePosterUrl: row.episodePosterUrl,
  updatedAtMs: row.updatedAtMs,
);

/// [entry] as a title row, with every column of its own set, null or not, so that it
/// is written whole. The one place a title's columns are mapped: the store and the
/// v2 importer write through it. It says nothing of the end and of the chosen
/// tracks, which no entry knows.
@internal
HistoryEntriesCompanion historyTitleRow(HistoryEntry entry) =>
    HistoryEntriesCompanion(
      titleUrl: Value(entry.titleUrl),
      title: Value(entry.title),
      posterUrl: Value(entry.posterUrl),
      bannerUrl: Value(entry.bannerUrl),
      description: Value(entry.description),
      contentType: Value(entry.contentType),
      provider: Value(entry.provider),
      tmdbId: Value(entry.tmdbId),
      imdbId: Value(entry.imdbId),
      source: Value(entry.source),
      addonUrl: Value(entry.addonUrl),
      addonType: Value(entry.addonType),
      positionMs: Value(entry.positionMs),
      durationMs: Value(entry.durationMs),
      lastStreamUrl: Value(entry.lastStreamUrl),
      lastEpisodeUrl: Value(entry.lastEpisodeUrl),
      season: Value(entry.season),
      episode: Value(entry.episode),
      episodeTitle: Value(entry.episodeTitle),
      episodePosterUrl: Value(entry.episodePosterUrl),
      updatedAtMs: Value(entry.updatedAtMs),
    );

EpisodeProgressEntry _episodeOf(EpisodeProgressRow row) => EpisodeProgressEntry(
  episodeUrl: row.episodeUrl,
  titleUrl: row.titleUrl,
  season: row.season,
  episode: row.episode,
  episodeTitle: row.episodeTitle,
  episodePosterUrl: row.episodePosterUrl,
  lastStreamUrl: row.lastStreamUrl,
  positionMs: row.positionMs,
  durationMs: row.durationMs,
  updatedAtMs: row.updatedAtMs,
);

/// [entry] as an episode row, with every column set, null or not, so that it is
/// written whole. The one place an episode's columns are mapped: the store and
/// the v2 importer write through it.
@internal
EpisodeProgressCompanion episodeProgressRow(EpisodeProgressEntry entry) =>
    EpisodeProgressCompanion(
      episodeUrl: Value(entry.episodeUrl),
      titleUrl: Value(entry.titleUrl),
      season: Value(entry.season),
      episode: Value(entry.episode),
      episodeTitle: Value(entry.episodeTitle),
      episodePosterUrl: Value(entry.episodePosterUrl),
      lastStreamUrl: Value(entry.lastStreamUrl),
      positionMs: Value(entry.positionMs),
      durationMs: Value(entry.durationMs),
      updatedAtMs: Value(entry.updatedAtMs),
    );
