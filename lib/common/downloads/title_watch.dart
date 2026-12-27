/// What a title's page is told of its downloads (contract 2,
/// `TitleDownloads.watchTitle`; plan 5B, R3 and R17).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DownloadProblem,
        Episode,
        MultimediaItem,
        downloadKeysOf;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadRecordStore, DownloadRow, DownloadRowIndex;
import 'package:skystream/common/downloads/download_ticks.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadId, DownloadState;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// How the download of [row] stands, with [tick], its numbers now, when it has
/// some. Null for a row that nobody has looked at yet, as v2 left it.
DownloadState? downloadStateOf(DownloadRow row, DownloadTick? tick) {
  final phase = row.phase;
  if (phase == null) return null;
  final isDone = phase == DownloadPhase.done;
  final bytes = isDone ? row.receivedBytes : tick?.bytes ?? row.receivedBytes;
  final total = isDone ? row.totalBytes : tick?.total ?? row.totalBytes;
  final isRunning = phase == DownloadPhase.running;
  return DownloadState(
    phase: phase,
    progress: total == null || total <= 0 || bytes == null
        ? null
        : (bytes / total).clamp(0, 1).toDouble(),
    receivedBytes: bytes,
    totalBytes: total,
    isSizeGuess: !isDone && isSizeGuessOf(row, tick),
    isWithoutLink:
        row.hasNoLink &&
        (phase == DownloadPhase.queued || phase == DownloadPhase.starting),
    bytesPerSecond: isRunning ? tick?.speed : null,
    left: isRunning ? tick?.timeLeft : null,
    problem: switch (phase) {
      // Nobody knows why, and the page needs a word.
      DownloadPhase.failed => row.problem ?? DownloadProblem.other,
      DownloadPhase.waiting => row.problem,
      _ => null,
    },
  );
}

/// Whether the size of [row] is only a guess, with [tick], its numbers now. One
/// that says no size doesn't say it of the row's either.
bool isSizeGuessOf(DownloadRow row, DownloadTick? tick) => switch (tick) {
  DownloadTick(total: _?, :final isTotalGuess) => isTotalGuess,
  _ => row.isSizeGuess,
};

/// Finds the rows of a title's entries. It is made once for each list. A list can
/// have a thousand entries, and each of them a row, so neither is looked through
/// for each of the other: that would hold up a frame at every change.
final class TitleEntries {
  TitleEntries(this._item);

  final MultimediaItem _item;
  late final DownloadId _own = DownloadId.of(_item);

  /// The ids of the entries, in the order of the list.
  late final List<DownloadId> _ids = [
    for (final (:title, :episode) in downloadKeysOf(_item))
      DownloadId(title, episode),
  ];

  /// The row of each entry that has one, by the entry's id today. Those of
  /// [gone] are left out, as if they weren't there.
  Map<DownloadId, DownloadRow> among(
    List<DownloadRow> rows, {
    bool Function(DownloadRow row)? gone,
  }) {
    final there = [
      for (final row in rows)
        if (row.phase != null && !(gone?.call(row) ?? false)) row,
    ];
    if (there.isEmpty) return const {};
    final index = DownloadRowIndex(there);
    final found = <DownloadId, DownloadRow>{};
    void look(DownloadId id, Episode? entry) {
      final key = (title: id.title, episode: id.episode);
      if (index.rowFor(key, entry) case final row?) found[id] = row;
    }

    final own = _own;
    final listed = _item.episodes;
    // Whoever asks knows no list, as before a page has loaded: all that was
    // saved of the title, each by the id it was saved with.
    if (listed == null) {
      look(own, null);
      for (final row in there) {
        if (row.key case (:final title, :final episode)?
            when title == own.title) {
          look(DownloadId(title, episode), null);
        }
      }
      return found;
    }
    // A film, or a list of one: both have the title's own id.
    if (listed.length <= 1) {
      look(own, own.episode == null ? null : listed.single);
      return found;
    }
    for (final (place, entry) in listed.indexed) {
      look(_ids[place], entry);
    }
    return found;
  }

  /// The entries whose own row ([among]) is a finished one, in the list's order.
  List<Episode> finishedAmong(
    List<DownloadRow> rows, {
    bool Function(DownloadRow row)? gone,
  }) {
    final found = among(rows, gone: gone);
    bool isDone(DownloadId id) => found[id]?.phase == DownloadPhase.done;
    return switch (_item.episodes) {
      null => const [],
      [final only] => [if (isDone(_own)) only],
      final listed => [
        for (final (place, entry) in listed.indexed)
          if (isDone(_ids[place])) entry,
      ],
    };
  }
}

/// The film of a finished download. One that is fetched anew can come to the same
/// place, at another time.
typedef _Film = (DownloadFile? file, int? finishedAtMs);

_Film _filmOf(DownloadRow row) => (row.file, row.finishedAtMs);

/// Tells one listener of the downloads of one title.
///
/// - **The first answer is the database's,** at once. Then the disk is asked for
///   the finished ones, and those whose file is gone leave with the next answer.
/// - **After that** a new phase is told at once, and the numbers of those that
///   run twice a second at most, all together.
/// - A state that didn't change is the same object, and an answer that didn't
///   change isn't given.
/// - While the listener is paused, as behind another screen, nothing is counted
///   for it. It hears how things stand when it goes on.
final class TitleWatch {
  TitleWatch({
    required MultimediaItem item,
    required this._out,
    required this._store,
    required this._files,
    required this._ticks,
    required this._onFound,
    required this._onShown,
  }) : _entries = TitleEntries(item),
       _title = DownloadId.of(item).title;

  final MultiStreamController<Map<DownloadId, DownloadState>> _out;
  final DownloadRecordStore _store;
  final SavedFiles _files;
  final DownloadTicks _ticks;

  /// Told the task id of each entry that has a download.
  final void Function(Map<DownloadId, DownloadRow> found) _onFound;

  /// Told the title's rows once, after the first answer.
  final void Function(List<DownloadRow> rows) _onShown;

  final TitleEntries _entries;
  final String _title;

  List<DownloadRow> _rows = const [];
  Map<DownloadId, DownloadRow> _found = const {};

  /// The finished ones that were looked at, with the film that was looked for,
  /// and whether it was gone.
  final Map<String, (_Film, bool)> _looked = {};
  final Set<String> _looking = {};

  Map<DownloadId, DownloadState>? _last;
  StreamSubscription<List<DownloadRow>>? _changes;
  final Map<String, void Function()> _counting = {};

  /// Runs for half a second after each answer. What comes meanwhile waits.
  Timer? _pause;
  bool _hasNews = false;
  bool _isOver = false;

  static const Duration _atMostEvery = Duration(milliseconds: 500);

  Future<void> start() async {
    _out
      ..onPause = _stopCounting
      ..onResume = _goOn
      ..onCancel = _end;
    try {
      _take(await _store.rowsOf(_title));
    } on Object catch (error) {
      talker.warning('Downloads: a title was not read: ${error.runtimeType}');
      _take(const []);
    }
    if (_isOver) return;
    _onShown(_rows);
    _changes = _store.watchList().listen(
      (rows) => _take([
        for (final row in rows)
          if (row.key?.title == _title) row,
      ]),
      onError: (Object error) => talker.warning(
        'Downloads: a title was not read: ${error.runtimeType}',
      ),
    );
  }

  void _end() {
    _isOver = true;
    _pause?.cancel();
    _stopCounting();
    unawaited(_changes?.cancel());
  }

  void _goOn() {
    _count();
    if (_hasNews) _tell();
  }

  void _take(List<DownloadRow> rows) {
    if (_isOver) return;
    _rows = rows;
    _match();
    _tell();
    unawaited(_look());
  }

  void _match() {
    _found = _entries.among(
      _rows,
      gone: (row) =>
          row.phase == DownloadPhase.done &&
          _looked[row.taskId] == (_filmOf(row), true),
    );
    _onFound(_found);
    _count();
  }

  /// Asks the disk for the finished ones it wasn't asked for yet.
  Future<void> _look() async {
    final asked = [
      for (final row in _found.values)
        if (row.phase == DownloadPhase.done &&
            _looked[row.taskId]?.$1 != _filmOf(row) &&
            _looking.add(row.taskId))
          row,
    ];
    if (asked.isEmpty) return;
    final looks = await _files.look([for (final row in asked) ?row.file]);
    for (final row in asked) {
      _looking.remove(row.taskId);
      // One that is out of reach is still a download.
      final isGone = row.file == null || looks[row.file] is FileGone;
      _looked[row.taskId] = (_filmOf(row), isGone);
    }
    if (_isOver) return;
    _match();
    _tell();
    // Behind one that is gone there can be another.
    unawaited(_look());
  }

  /// Listens to the numbers of those that go on, and to no others.
  void _count() {
    final wanted = {
      if (!_isOver && !_out.isPaused)
        for (final row in _found.values)
          if (row.phase != DownloadPhase.done) row.taskId,
    };
    for (final id in [..._counting.keys]) {
      if (!wanted.contains(id)) _counting.remove(id)!();
    }
    for (final id in wanted) {
      _counting[id] ??= _ticks.listen(id, _onTick);
    }
  }

  void _stopCounting() {
    for (final stop in [..._counting.values]) {
      stop();
    }
    _counting.clear();
  }

  void _onTick() {
    if (_pause == null) {
      _tell();
    } else {
      _hasNews = true;
    }
  }

  void _tell() {
    if (_isOver) return;
    if (_out.isPaused) {
      _hasNews = true;
      return;
    }
    _hasNews = false;
    final last = _last;
    final now = <DownloadId, DownloadState>{};
    for (final MapEntry(key: id, value: row) in _found.entries) {
      final state = downloadStateOf(row, _ticks[row.taskId]);
      if (state == null) continue;
      final before = last?[id];
      now[id] = before == state ? before! : state;
    }
    if (last != null && mapEquals(last, now)) return;
    _out.add(_last = Map.unmodifiable(now));
    _pause?.cancel();
    _pause = Timer(_atMostEvery, () {
      _pause = null;
      if (_hasNews) _tell();
    });
  }
}
