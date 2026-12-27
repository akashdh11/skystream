/// What stands where under Library's Downloads (plan 5A, 5A-R7, 5A-R8 and
/// 5A-R13): a pure function from the downloads, what the disk said of their
/// files and which shows are open, to one flat list.
///
/// Nothing here asks a clock, a store or a `BuildContext`, and nothing is in
/// words: an entry has the numbers and the names, and its row the language.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DownloadProblem,
        DubStatus,
        MultimediaContentType,
        MultimediaItem,
        TmdbKind,
        TmdbTitle,
        titleKeyOf;
import 'package:sky_data/sky_data.dart'
    show DownloadEpisode, DownloadFile, DownloadKey, DownloadRow;
import 'package:skystream/common/downloads/download_matching.dart'
    show DownloadWish, isForResumeAll;
import 'package:skystream/common/downloads/saved_files.dart';

/// The two parts of the list.
enum DownloadsSection {
  /// Everything unfinished or failed, the oldest first.
  inProgress,

  /// Everything finished, the newest finish first.
  downloaded,
}

/// How a download stands, as its row says it: how far it has come, and of a
/// finished one what the disk said of its file.
enum DownloadStand {
  queued,
  starting,
  downloading,
  waiting,
  paused,
  failed,

  /// Finished, and its file is there, as far as anybody knows.
  completed,

  /// Finished, and its file was moved or deleted ([FileGone]).
  gone,

  /// Finished, and nobody can say whether its file is there
  /// ([FileOutOfReach]).
  outOfReach;

  /// Whether it is on its way, so that its row has a bar. One that has failed
  /// isn't: it goes no further by itself, or when the person says so.
  bool get isOnItsWay => switch (this) {
    queued || starting || downloading || waiting || paused => true,
    failed || completed || gone || outOfReach => false,
  };

  /// Whether it is finished, wherever its file is now.
  bool get isFinished => switch (this) {
    completed || gone || outOfReach => true,
    _ => false,
  };
}

/// What the first button of a download's row does. It is one button that comes
/// to mean something else, so focus stays on it from phase to phase.
enum RowAction {
  pause,
  resume,

  /// Starts it again with its own link and what has arrived.
  retry,
  play,

  /// Opens the title at it, for another link: its file is gone, or its link is
  /// of no more use.
  again,
}

/// What the button over the list does with all of it.
enum QueueAction { pause, resume }

/// How many downloads that aren't finished stand how, each episode counted.
/// One that is starting counts as downloading.
typedef DownloadsTally = ({
  int downloading,
  int queued,
  int waiting,
  int paused,
  int failed,
});

/// What an episode is called: "S2 E5: The Ash Road". A part that isn't there
/// is null; one of [number], [name] and [voice] always is.
///
/// - [season] is null for one without a season, and for one without a number.
/// - [number] is the episode's own, or, for one that has neither a number nor a
///   name, its place in the list, as its title's page calls it.
/// - [name] is null when all it says is the number again: "Episode 5".
/// - [voice] is the dub's or the sub's, where the provider tells the two apart.
///   Somebody can have both, and deletes one of them by this name.
typedef EpisodeLabel = ({
  int? season,
  int? number,
  String? name,
  DubStatus voice,
});

/// One line of the list. Equal by value, over everything its row draws, so a
/// change of one download changes one entry.
@immutable
sealed class DownloadsEntry {
  const DownloadsEntry();

  /// Its name in the list, which it keeps wherever it stands: `task:<id>`,
  /// `show:<key>` or `head:<section>`.
  String get key;

  /// The key of the download [taskId], as a row and as an episode in a card.
  static String keyOfTask(String taskId) => 'task:$taskId';

  /// The key of the card of the show [showKey].
  static String keyOfShow(String showKey) => 'show:$showKey';
}

/// The head of a section, which is there while the section has a row.
sealed class DownloadsHead extends DownloadsEntry {
  const DownloadsHead();

  /// The section it is the head of.
  DownloadsSection get section;

  @override
  String get key => 'head:${section.name}';
}

/// The head over what isn't finished, with how many stand how.
final class InProgressHead extends DownloadsHead {
  const InProgressHead(this.tally);

  final DownloadsTally tally;

  @override
  DownloadsSection get section => DownloadsSection.inProgress;

  @override
  bool operator ==(Object other) =>
      other is InProgressHead && other.tally == tally;

  @override
  int get hashCode => tally.hashCode;

  @override
  String toString() => 'InProgressHead$tally';
}

/// The head over what is finished, with how much of it is on the disk.
final class DownloadedHead extends DownloadsHead {
  const DownloadedHead({this.bytes});

  /// The sum of the files of the section that are there, each counted once;
  /// null when there are none, or nobody knows their size.
  final int? bytes;

  @override
  DownloadsSection get section => DownloadsSection.downloaded;

  @override
  bool operator ==(Object other) =>
      other is DownloadedHead && other.bytes == bytes;

  @override
  int get hashCode => bytes.hashCode;

  @override
  String toString() => 'DownloadedHead($bytes)';
}

/// A download: a film, the only saved episode of a show, or, with [show], an
/// episode in the open card of one.
///
/// How much of an unfinished one has arrived isn't here. It changes all the
/// time, and only the row's bar says it (`downloadRowsByIdProvider`).
final class DownloadEntry extends DownloadsEntry {
  const DownloadEntry({
    required this.taskId,
    required this.title,
    required this.posterUrl,
    this.episode,
    this.show,
    required this.stand,
    this.problem,
    this.bytes,
  });

  final String taskId;

  /// The name of the film or the show.
  final String title;
  final String posterUrl;

  /// Which episode it is, or null for a film, and for an episode nobody knows
  /// more of than its show.
  final EpisodeLabel? episode;

  /// The key of the show in whose open card it stands, or null for a row of its
  /// own.
  final String? show;

  final DownloadStand stand;

  /// Why it failed or waits, when that is known.
  final DownloadProblem? problem;

  /// How large its file is, by the disk, else as it was stored. Null for one
  /// that isn't finished, whose file isn't there, or whose size nobody knows.
  final int? bytes;

  /// What the row's first button does, or null for none. [opens] says whether
  /// its title can be opened: without that there is no [RowAction.again], and a
  /// file that went keeps its Play, which looks again.
  RowAction? action({required bool opens}) => switch (stand) {
    DownloadStand.queued ||
    DownloadStand.starting ||
    DownloadStand.downloading ||
    DownloadStand.waiting => RowAction.pause,
    DownloadStand.paused => RowAction.resume,
    DownloadStand.failed when needsLink => opens ? RowAction.again : null,
    DownloadStand.failed => RowAction.retry,
    DownloadStand.completed => RowAction.play,
    DownloadStand.gone => opens ? RowAction.again : RowAction.play,
    DownloadStand.outOfReach => null,
  };

  /// Whether it goes on only with another link, which a person has to pick: one
  /// whose link no longer works finds the next by itself.
  bool get needsLink =>
      stand == DownloadStand.failed && problem == DownloadProblem.unsupported;

  @override
  String get key => DownloadsEntry.keyOfTask(taskId);

  @override
  bool operator ==(Object other) =>
      other is DownloadEntry &&
      other.taskId == taskId &&
      other.title == title &&
      other.posterUrl == posterUrl &&
      other.episode == episode &&
      other.show == show &&
      other.stand == stand &&
      other.problem == problem &&
      other.bytes == bytes;

  @override
  int get hashCode => Object.hash(
    taskId,
    title,
    posterUrl,
    episode,
    show,
    stand,
    problem,
    bytes,
  );

  // Without [show], which can be an address.
  @override
  String toString() =>
      'DownloadEntry($taskId, $title, episode: $episode, '
      'inCard: ${show != null}, ${stand.name}, problem: ${problem?.name}, bytes: $bytes)';
}

/// The card of a show or an anime with two downloads or more. While it
/// [isOpen], its episodes follow it, each a [DownloadEntry] of its own.
final class ShowEntry extends DownloadsEntry {
  const ShowEntry({
    required this.show,
    required this.title,
    required this.posterUrl,
    required this.episodes,
    required this.done,
    required this.failed,
    this.bytes,
    required this.isOpen,
  });

  /// What the show is known by: its TMDB number with its kind, else its id.
  final String show;
  final String title;
  final String posterUrl;

  /// How many downloads it has, and how many of them are finished and have
  /// failed.
  final int episodes;
  final int done;
  final int failed;

  /// How much of it is on the disk, as [DownloadedHead.bytes].
  final int? bytes;

  final bool isOpen;

  @override
  String get key => DownloadsEntry.keyOfShow(show);

  @override
  bool operator ==(Object other) =>
      other is ShowEntry &&
      other.show == show &&
      other.title == title &&
      other.posterUrl == posterUrl &&
      other.episodes == episodes &&
      other.done == done &&
      other.failed == failed &&
      other.bytes == bytes &&
      other.isOpen == isOpen;

  @override
  int get hashCode => Object.hash(
    show,
    title,
    posterUrl,
    episodes,
    done,
    failed,
    bytes,
    isOpen,
  );

  // Without [show], as above.
  @override
  String toString() =>
      'ShowEntry($title, $done of $episodes done, $failed failed, '
      'bytes: $bytes, isOpen: $isOpen)';
}

/// What the disk said of a finished download's file, with the finish it said it
/// of ([DownloadRow.finishedAtMs]). A film that is saved again keeps its id, and
/// what was said of the one before it, as that it is gone, says nothing of it.
typedef DownloadLook = ({FileLook look, int finishedAtMs});

/// The downloads as far as the list goes by them. Equal by value, so that a
/// change it doesn't go by, as how much of a download has arrived, doesn't make
/// the list again.
@immutable
final class ListedDownloads {
  /// What the list goes by of [rows], which may be in any order.
  ListedDownloads(Iterable<DownloadRow> rows)
    : _rows = [for (final row in rows) _listed(row)];

  final List<_Listed> _rows;

  /// Those of [looks], by task id, that are of the films that are there now: a
  /// download that was finished again since has none.
  Map<String, FileLook> lookedAt(Map<String, DownloadLook> looks) => {
    for (final row in _rows)
      if (looks[row.taskId] case (:final look, :final finishedAtMs)
          when row.finishedAtMs <= finishedAtMs)
        row.taskId: look,
  };

  @override
  bool operator ==(Object other) =>
      other is ListedDownloads && listEquals(other._rows, _rows);

  @override
  int get hashCode => Object.hashAll(_rows);
}

/// Everything the list may know of a row.
typedef _Listed = ({
  String taskId,
  DownloadKey? key,
  String titleUrl,
  String title,
  String posterUrl,
  MultimediaContentType contentType,
  int? tmdbId,
  String? source,
  DownloadEpisode? episode,
  DownloadPhase phase,
  DownloadProblem? problem,
  DownloadFile? file,
  int? bytes,
  int createdAtMs,
  int finishedAtMs,
});

_Listed _listed(DownloadRow row) {
  // One without a phase is from before schema 4. It was finished, and the look
  // at the disk says so in a moment (`SavedRows.look`).
  final phase = row.phase ?? DownloadPhase.done;
  return (
    taskId: row.taskId,
    key: row.key,
    titleUrl: row.titleUrl,
    title: row.title,
    posterUrl: row.posterUrl,
    contentType: row.contentType,
    tmdbId: row.tmdbId,
    source: row.source,
    episode: row.episode,
    phase: phase,
    problem: row.problem,
    file: row.file,
    bytes: phase == DownloadPhase.done ? row.totalBytes : null,
    createdAtMs: row.createdAtMs,
    finishedAtMs: row.finishedAtMs ?? row.createdAtMs,
  );
}

/// The whole list, equal by value, with the ways to find an entry in it.
@immutable
final class DownloadsList {
  DownloadsList._(this.entries, this._episodes, {this.queueAction});

  /// The list of somebody who has downloaded nothing.
  static final DownloadsList empty = DownloadsList._(const [], const {});

  /// Every line, from the top.
  final List<DownloadsEntry> entries;

  /// What can be done with all that isn't finished: [QueueAction.pause] while
  /// anything is to go on, else [QueueAction.resume] while anything can. Null
  /// when neither would do a thing.
  final QueueAction? queueAction;

  /// The downloads of each show that has a card, open or closed, in the order
  /// they are watched in.
  final Map<String, List<String>> _episodes;

  late final Map<String, int> _places = {
    for (final (index, entry) in entries.indexed) entry.key: index,
  };

  late final Map<String, String> _showOf = {
    for (final MapEntry(key: show, value: tasks) in _episodes.entries)
      for (final task in tasks) task: show,
  };

  /// The task id of every download, those in closed cards too, as they stand
  /// in the list.
  late final List<String> tasks = List.unmodifiable([
    for (final entry in entries) ...tasksOf(entry),
  ]);

  /// The task ids that [entry] stands for by itself: its download, or, of a
  /// card, all its episodes. An episode in an open card is its card's.
  List<String> tasksOf(DownloadsEntry entry) => switch (entry) {
    DownloadsHead() => const [],
    ShowEntry(:final show) => episodesOf(show),
    DownloadEntry(:final show?) when _episodes.containsKey(show) => const [],
    DownloadEntry(:final taskId) => [taskId],
  };

  bool get isEmpty => entries.isEmpty;

  /// Whether nothing in it is unfinished or failed: then it is no queue.
  bool get isAllDone => entries.firstOrNull is! InProgressHead;

  /// The entry [key], or null when it isn't in the list.
  DownloadsEntry? operator [](String key) => switch (_places[key]) {
    final place? => entries[place],
    null => null,
  };

  /// Where the entry [key] is in [entries], or null when it isn't there.
  int? placeOf(String key) => _places[key];

  /// The key of the first row or card, or null when there is none.
  String? get first => _nextRow(entries, -1, 1)?.key;

  /// The task ids of the downloads in the card of the show [show], open or
  /// closed, in the order they are watched in; none when it has no card.
  List<String> episodesOf(String show) => _episodes[show] ?? const [];

  /// The key of the row that the download [taskId] has: its own, or the card of
  /// its show while that is closed. Null when it isn't in the list.
  String? rowOf(String taskId) {
    final own = DownloadsEntry.keyOfTask(taskId);
    if (_places.containsKey(own)) return own;
    final show = _showOf[taskId];
    return show == null ? null : DownloadsEntry.keyOfShow(show);
  }

  /// Which row stands now where the row [key] of the list [before] did, so that
  /// focus can go there: itself; the card a row went into, or the row a card
  /// has become; else the next row of [before] that is still there, else the
  /// one before it. Null when no row of [before] is left.
  String? standInFor(String key, {required DownloadsList before}) {
    final same = _sameAs(key, before);
    final from = before._places[key];
    if (same != null || from == null) return same;
    for (final step in const [1, -1]) {
      var row = _nextRow(before.entries, from, step);
      while (row != null) {
        if (_sameAs(row.key, before) case final still?) return still;
        row = _nextRow(before.entries, before._places[row.key]!, step);
      }
    }
    return null;
  }

  /// Whether the row [key] stands under "In progress". An episode stands where
  /// its card does.
  bool _isInProgress(String key) {
    final place = _places[key];
    if (place == null) return false;
    final downloaded = _places['head:${DownloadsSection.downloaded.name}'];
    return downloaded == null || place < downloaded;
  }

  /// Which row takes the place under "In progress" that the row [key] had in
  /// [before], now that it is done and stands under "Downloaded". Null when it
  /// hasn't gone there, and when nothing took its place: then it is the first
  /// of the finished ones, and still where it was.
  ///
  /// An episode in an open card goes nowhere by itself. When its card does, it
  /// stays in it.
  String? successorOf(String key, {required DownloadsList before}) {
    final entry = before[key];
    if (entry == null || entry is DownloadEntry && entry.show != null) {
      return null;
    }
    if (!before._isInProgress(key) ||
        !_places.containsKey(key) ||
        _isInProgress(key)) {
      return null;
    }
    var row = _nextRow(before.entries, before._places[key]!, 1);
    while (row != null && before._isInProgress(row.key)) {
      final now = _sameAs(row.key, before);
      if (now != null && _isInProgress(now)) return now;
      row = _nextRow(before.entries, before._places[row.key]!, 1);
    }
    return null;
  }

  /// Which row focus goes to once the person has deleted the row [key] of
  /// [before], among others maybe: itself while it is still there, else the row
  /// that [standInFor] says. But who deletes episodes of an open show stays with
  /// that show: on the next episode, else on the one before, or on the row that
  /// its card has become. The card itself can be hundreds of rows away.
  String? heirOf(String key, {required DownloadsList before}) {
    final entry = before[key];
    if (_places.containsKey(key) ||
        entry is! DownloadEntry ||
        entry.show == null) {
      return standInFor(key, before: before);
    }
    final show = entry.show!;
    final episodes = before.episodesOf(show).toList();
    final at = episodes.indexOf(entry.taskId);
    return episodes
            .skip(at + 1)
            .followedBy(episodes.take(at).toList().reversed)
            .map(rowOf)
            .nonNulls
            .firstOrNull ??
        standInFor(key, before: before);
  }

  /// What the row [key] of [before] is here, or null when it is gone.
  String? _sameAs(String key, DownloadsList before) {
    if (_places.containsKey(key)) return key;
    return switch (before[key]) {
      DownloadEntry(:final taskId) => rowOf(taskId),
      ShowEntry(:final show) =>
        before.episodesOf(show).map(rowOf).nonNulls.firstOrNull,
      DownloadsHead() || null => null,
    };
  }

  /// The first row or card of [entries] from [place] on, not counting it, by
  /// [step], 1 down and -1 up.
  static DownloadsEntry? _nextRow(
    List<DownloadsEntry> entries,
    int place,
    int step,
  ) {
    for (var i = place + step; i >= 0 && i < entries.length; i += step) {
      if (entries[i] is! DownloadsHead) return entries[i];
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is DownloadsList &&
      other.queueAction == queueAction &&
      listEquals(other.entries, entries) &&
      other._episodes.length == _episodes.length &&
      _episodes.entries.every(
        (show) => listEquals(other._episodes[show.key], show.value),
      );

  @override
  int get hashCode => Object.hashAll(entries);
}

/// The list of [rows], with [looks], what the disk said of the finished ones by
/// task id, as far as it has, and the shows of [open] opened, by their keys.
DownloadsList downloadsListOf(
  ListedDownloads rows, {
  Map<String, FileLook> looks = const {},
  Set<String> open = const {},
}) {
  final showOf = _showsOf(rows._rows);
  final shows = <String, List<_Listed>>{};
  for (final row in rows._rows) {
    if (showOf[row.taskId] case final show?) (shows[show] ??= []).add(row);
  }
  shows.removeWhere((_, episodes) => episodes.length < 2);
  final cards = {
    for (final MapEntry(key: show, value: episodes) in shows.entries)
      show: _Card(show, episodes, looks, isOpen: open.contains(show)),
  };

  final unfinished = <_Block>[], finished = <_Block>[];
  for (final row in rows._rows) {
    if (cards.containsKey(showOf[row.taskId])) continue;
    (row.phase == DownloadPhase.done ? finished : unfinished).add((
      at: row,
      rows: [row],
      entries: [_entryOf(row, looks[row.taskId])],
    ));
  }
  for (final card in cards.values) {
    final oldest = card.oldestUnfinished;
    (oldest == null ? finished : unfinished).add((
      at: oldest ?? card.newestFinish,
      rows: card.episodes,
      entries: card.entries,
    ));
  }
  unfinished.sort((a, b) => _byStart(a.at, b.at));
  finished.sort((a, b) => _byFinish(a.at, b.at));

  return DownloadsList._(
    List.unmodifiable([
      if (unfinished.isNotEmpty) ...[
        InProgressHead(_tallyOf(rows._rows)),
        for (final block in unfinished) ...block.entries,
      ],
      if (finished.isNotEmpty) ...[
        DownloadedHead(
          bytes: _bytesOf(finished.expand((block) => block.rows), looks),
        ),
        for (final block in finished) ...block.entries,
      ],
    ]),
    {
      for (final MapEntry(key: show, value: card) in cards.entries)
        show: List.unmodifiable([for (final row in card.episodes) row.taskId]),
    },
    queueAction: _queueActionOf(rows._rows),
  );
}

QueueAction? _queueActionOf(List<_Listed> rows) {
  var canResume = false;
  for (final row in rows) {
    if (DownloadWish.of(row.phase) == DownloadWish.goesOn) {
      return QueueAction.pause;
    }
    canResume |= isForResumeAll(row.phase, row.problem);
  }
  return canResume ? QueueAction.resume : null;
}

/// What stands together in the list: the download [at] whose time it has its
/// place, all its downloads, and its lines.
typedef _Block = ({
  _Listed at,
  List<_Listed> rows,
  List<DownloadsEntry> entries,
});

/// A show with a card.
class _Card {
  _Card(this.show, List<_Listed> rows, this.looks, {required this.isOpen})
    : episodes = _inOrder(rows);

  final String show;

  /// Its downloads, in the order they are watched in.
  final List<_Listed> episodes;
  final Map<String, FileLook> looks;
  final bool isOpen;

  /// The first of those that aren't done, by when they were added, or null when
  /// all are.
  _Listed? get oldestUnfinished {
    final unfinished = episodes.where((row) => row.phase != DownloadPhase.done);
    return unfinished.isEmpty
        ? null
        : unfinished.reduce((a, b) => _byStart(a, b) <= 0 ? a : b);
  }

  _Listed get newestFinish =>
      episodes.reduce((a, b) => _byFinish(a, b) <= 0 ? a : b);

  List<DownloadsEntry> get entries {
    // Two providers can call one show two things: the newest has the word.
    final newest = episodes.reduce((a, b) => _byStart(a, b) >= 0 ? a : b);
    int count(DownloadPhase phase) =>
        episodes.where((row) => row.phase == phase).length;
    return [
      ShowEntry(
        show: show,
        title: newest.title,
        posterUrl: newest.posterUrl,
        episodes: episodes.length,
        done: count(DownloadPhase.done),
        failed: count(DownloadPhase.failed),
        bytes: _bytesOf(episodes, looks),
        isOpen: isOpen,
      ),
      if (isOpen)
        for (final row in episodes)
          _entryOf(row, looks[row.taskId], show: show),
    ];
  }
}

/// The oldest first. The task id settles a tie, or two rows of one moment would
/// change places from one list to the next.
int _byStart(_Listed a, _Listed b) {
  final time = a.createdAtMs.compareTo(b.createdAtMs);
  return time != 0 ? time : a.taskId.compareTo(b.taskId);
}

/// The newest finish first.
int _byFinish(_Listed a, _Listed b) {
  final time = b.finishedAtMs.compareTo(a.finishedAtMs);
  return time != 0 ? time : a.taskId.compareTo(b.taskId);
}

/// [MultimediaItem.source] of a title that v2 opened from AniList. Where v2
/// knew no TMDB number for one, it kept AniList's in its place.
const String _aniListSource = 'anilist';

/// What the show of each of [rows] is known by, by the row's task id: the TMDB
/// number with its kind, written as a title's key is, else the title's id. A
/// film has none.
///
/// A download is an episode when its id says so ([DownloadKey.episode]): v2
/// kept an entry with a film too, and a provider that gives no type lists a
/// series as a film. A series or an anime saved without its episode is one as
/// well.
///
/// A provider often learns a title's number late, so of one show some rows can
/// have it and others not. They have one address, and so one card. Where the
/// rows of one address have two numbers, each goes by what it has itself.
Map<String, String> _showsOf(List<_Listed> rows) {
  final episodes = [...rows.where(_isEpisode)];
  final numbers = <String, String?>{};
  for (final row in episodes) {
    if (row.titleUrl.isEmpty) continue;
    if (_numberKeyOf(row) case final number?) {
      numbers.update(
        row.titleUrl,
        (other) => other == number ? number : null,
        ifAbsent: () => number,
      );
    }
  }
  return {
    for (final row in episodes)
      row.taskId:
          _numberKeyOf(row) ??
          numbers[row.titleUrl] ??
          // A row from before schema 4 has no id yet. This is the one it will
          // get.
          row.key?.title ??
          (row.titleUrl.isEmpty ? row.title : row.titleUrl),
  };
}

String? _numberKeyOf(_Listed row) {
  final number = row.source == _aniListSource ? null : row.tmdbId;
  final kind = row.contentType == MultimediaContentType.movie
      ? TmdbKind.movie
      : TmdbKind.tv;
  return number == null ? null : titleKeyOf(TmdbTitle(kind, number));
}

bool _isEpisode(_Listed row) =>
    row.key?.episode != null ||
    switch (row.contentType) {
      MultimediaContentType.series || MultimediaContentType.anime => true,
      _ => false,
    };

DownloadEntry _entryOf(_Listed row, FileLook? look, {String? show}) {
  final stand = switch (row.phase) {
    DownloadPhase.queued => DownloadStand.queued,
    DownloadPhase.starting => DownloadStand.starting,
    DownloadPhase.running => DownloadStand.downloading,
    DownloadPhase.waiting => DownloadStand.waiting,
    DownloadPhase.paused => DownloadStand.paused,
    DownloadPhase.failed => DownloadStand.failed,
    DownloadPhase.done => switch (look) {
      FileThere() || null => DownloadStand.completed,
      FileGone() => DownloadStand.gone,
      FileOutOfReach() => DownloadStand.outOfReach,
    },
  };
  return DownloadEntry(
    taskId: row.taskId,
    title: row.title,
    posterUrl: row.posterUrl,
    episode: _isEpisode(row) ? _labelOf(row.episode) : null,
    show: show,
    stand: stand,
    problem: row.problem,
    bytes: _sizeOf(row, look),
  );
}

/// How large the file of [row] is, null when it isn't on the disk, isn't
/// finished, or nobody knows. Until the disk has answered it is what was
/// stored.
int? _sizeOf(_Listed row, FileLook? look) {
  if (row.phase != DownloadPhase.done) return null;
  final bytes = switch (look) {
    FileThere(:final bytes) => bytes,
    FileGone() || FileOutOfReach() => null,
    null => row.bytes,
  };
  return bytes == null || bytes <= 0 ? null : bytes;
}

/// The size of all the files of [rows] that are on the disk, each once: a dub
/// and a sub can have one file. Null when that is nothing.
int? _bytesOf(Iterable<_Listed> rows, Map<String, FileLook> looks) {
  final counted = <DownloadFile>{};
  var sum = 0;
  for (final row in rows) {
    final bytes = _sizeOf(row, looks[row.taskId]);
    if (bytes == null) continue;
    final file = row.file;
    if (file == null || counted.add(file)) sum += bytes;
  }
  return sum == 0 ? null : sum;
}

DownloadsTally _tallyOf(List<_Listed> rows) {
  final counts = <DownloadPhase, int>{};
  for (final row in rows) {
    counts.update(row.phase, (count) => count + 1, ifAbsent: () => 1);
  }
  int of(DownloadPhase phase) => counts[phase] ?? 0;
  return (
    downloading: of(DownloadPhase.starting) + of(DownloadPhase.running),
    queued: of(DownloadPhase.queued),
    waiting: of(DownloadPhase.waiting),
    paused: of(DownloadPhase.paused),
    failed: of(DownloadPhase.failed),
  );
}

/// Which episode the download [row] is, or null for a film: as its line says
/// it, also while that is in a closed card.
EpisodeLabel? episodeLabelOf(DownloadRow row) =>
    _entryOf(_listed(row), null).episode;

EpisodeLabel? _labelOf(DownloadEpisode? episode) {
  if (episode == null) return null;
  final name = episode.name.trim();
  final voice = episode.dubStatus;
  // An entry without a number of its own is known by its name.
  if (!_hasNumber(episode) && name.isNotEmpty) {
    return (season: null, number: null, name: name, voice: voice);
  }
  if (episode.episode <= 0) {
    return voice == DubStatus.none
        ? null
        : (season: null, number: null, name: null, voice: voice);
  }
  return (
    season: episode.season > 0 ? episode.season : null,
    number: episode.episode,
    name: name.isEmpty || _onlySaysNumber(name, episode) ? null : name,
    voice: voice,
  );
}

/// `Episode.hasNumber`.
bool _hasNumber(DownloadEpisode episode) =>
    episode.episode > 0 && !episode.numberIsPlace;

/// A name with nothing in it but a number, and maybe the season before it and
/// the word for an episode, in the app's languages and those of many sources.
final RegExp _numberName = RegExp(
  r'^(?:(?:season|s)\s*0*(\d+)(?!\d)[\s,.:·-]*)?'
  r'(?:episode|épisode|episodio|episódio|folge|ep|e|एपिसोड|ಸಂಚಿಕೆ|#)?'
  r'\.?\s*0*(\d+)$',
  caseSensitive: false,
);

/// Whether [name] says the number of [episode] again, and nothing more.
bool _onlySaysNumber(String name, DownloadEpisode episode) {
  final match = _numberName.firstMatch(name);
  if (match == null || match[2] != '${episode.episode}') return false;
  final season = match[1];
  return season == null || season == '${episode.season}';
}

/// The episodes [rows] in the order they are watched in.
List<_Listed> _inOrder(List<_Listed> rows) {
  final sorted = [for (final row in rows) _Placed(row)]..sort();
  return [for (final placed in sorted) placed.row];
}

/// An episode by what puts it before or after another. A number that is only a
/// place counts for nothing here but where there is no name either.
class _Placed implements Comparable<_Placed> {
  _Placed(this.row)
    : episode = row.episode ?? const DownloadEpisode(name: '', url: '');

  final _Listed row;
  final DownloadEpisode episode;

  /// The name in small letters, cut where its numbers begin and end.
  late final List<String> nameParts = [
    for (final part in _nameParts.allMatches(episode.name.trim().toLowerCase()))
      part[0]!,
  ];

  static final RegExp _nameParts = RegExp(r'\d+|\D+');

  @override
  int compareTo(_Placed other) {
    final numbered = _hasNumber(episode);
    final others = _hasNumber(other.episode);
    if (numbered != others) return numbered ? -1 : 1;
    if (numbered) {
      final season = _season.compareTo(other._season);
      if (season != 0) return season;
    } else {
      final name = _byName(other);
      if (name != 0) return name;
    }
    final number = episode.episode.compareTo(other.episode.episode);
    if (number != 0) return number;
    final dub = _dub.compareTo(other._dub);
    if (dub != 0) return dub;
    final name = _byName(other);
    return name != 0 ? name : _byStart(row, other.row);
  }

  /// Season 0 holds the specials, which come last.
  int get _season => episode.season > 0 ? episode.season : 1 << 30;

  /// The dub before the sub, as the enum has them.
  int get _dub => episode.dubStatus.index;

  /// By name, a number in it compared as one: "2" before "10".
  int _byName(_Placed other) {
    final a = nameParts, b = other.nameParts;
    for (var i = 0; i < math.min(a.length, b.length); i++) {
      final order = _byPart(a[i], b[i]);
      if (order != 0) return order;
    }
    return a.length.compareTo(b.length);
  }

  static int _byPart(String a, String b) {
    if (!_startsWithDigit(a) || !_startsWithDigit(b)) return a.compareTo(b);
    // Compared as text, so that no number is too long.
    final x = a.replaceFirst(_zeros, ''), y = b.replaceFirst(_zeros, '');
    final digits = x.length.compareTo(y.length);
    return digits != 0 ? digits : x.compareTo(y);
  }

  static final RegExp _zeros = RegExp('^0+');

  static bool _startsWithDigit(String text) =>
      text.codeUnitAt(0) >= 0x30 && text.codeUnitAt(0) <= 0x39;
}
