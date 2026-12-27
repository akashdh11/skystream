/// v2's unfinished downloads on iOS (plan 5B, R19 and R21).
library;

import 'dart:async';
import 'dart:isolate' show Isolate;

import 'package:sky_core/sky_core.dart' show DownloadPhase, StreamResult;
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadRecordStore,
        RunInWorker,
        V2Arrival,
        V2DownloadFiles,
        V2DownloadFolders,
        V2Finished,
        V2Left,
        V2Waiting,
        v2ArrivalsAmong,
        v2LeftOf;
import 'package:sky_downloads/sky_downloads.dart' show isDownloadId;
import 'package:skystream/common/downloads/download_folder.dart'
    show newDownloadFolder;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/v2_tasks.dart' show V2Tasks;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Takes the links out of the records that v2's downloader has left on iOS, and
/// the records of all that isn't finished ([V2Tasks.cleanUp]). Once is enough,
/// and elsewhere this does nothing.
///
/// Until none of v2's waits any more they say how each stands, so until then
/// they stay, and also when the import couldn't read them ([isAllRead]).
Future<void> cleanUpV2OnIos({
  required V2Tasks tasks,
  required DownloadRecordStore store,
  required Future<bool> Function() isAllRead,
}) async {
  if (!tasks.isOnIos || !await tasks.hasLeftAnything()) return;
  if ((await store.waitingForV2()).isNotEmpty ||
      (await store.removing()).any((row) => row.holdsV2Task) ||
      !await isAllRead()) {
    return;
  }
  await tasks.cleanUp(
    finished: {
      for (final row in await store.watchList().first)
        if (row.phase == DownloadPhase.done) row.taskId,
    },
  );
}

/// Makes those of v2's downloads ours that the system doesn't run any more:
/// the paused, the failed, and those that ended while nobody heard it.
///
/// Each keeps its id, and by that the system finds the part that v2 has left. So
/// here only the row changes, and nothing is moved.
///
/// **One that still runs is left alone.** To stop it would take away what has
/// arrived when its site gives no ranges, and v2's rows are finished by a look
/// at the disk as well (`V2Arrivals`). When it fails, the next start of the app
/// takes it, and a person's Pause does at once ([pause]).
class V2OnIos {
  V2OnIos({
    required this._store,
    required this._importIsDone,
    required this._folders,
    required this._saved,
    required this._running,
    required this._bytesOf,
    this._pauseThere,
    this._installedAt,
    this._secondLook = const Duration(seconds: 5),
    this._sites = const DownloadSites(),
    DownloadPlaces? places,
    this._runInWorker = Isolate.run,
  }) : _places = places ?? DownloadPlaces();

  final DownloadRecordStore _store;
  final bool Function() _importIsDone;

  /// Where v2's downloader keeps its files.
  final Future<V2DownloadFolders> Function() _folders;

  /// Where the downloads are now.
  final Future<DownloadFolders> Function() _saved;

  /// The ids of those that the system still runs.
  final Future<Set<String>> Function() _running;

  /// How much the system has kept of one, when that is known.
  final Future<int?> Function(String id) _bytesOf;

  /// Has the system stop one, and ends when it stands still.
  final Future<void> Function(String id)? _pauseThere;

  /// When this app was installed on this phone, when that is known.
  final Future<DateTime?> Function()? _installedAt;

  /// How long iOS gets to hand over what ended while the app was dead.
  final Duration _secondLook;
  final DownloadSites _sites;

  /// Not the manager's own one. Two films that get one name all the same are told
  /// apart when they arrive: no film takes the place of a file.
  final DownloadPlaces _places;
  final RunInWorker _runInWorker;

  /// Takes them over. It never throws: what stays v2's is taken the next time.
  Future<void> take() async {
    try {
      if (!_importIsDone()) return;
      if ((await _store.waitingForV2()).isEmpty) return;
      final running = await _running();
      final folders = await _folders();
      final waiting = [
        for (final row in await _store.waitingForV2())
          if (!running.contains(row.taskId) && isDownloadId(row.taskId)) row,
      ];
      var (arrivals, left) = await _lookFor(waiting, folders);
      if (await _canStillCome(waiting, arrivals)) {
        await Future<void>.delayed(_secondLook);
        (arrivals, left) = await _lookFor(waiting, folders);
      }
      if (arrivals.isNotEmpty) await _store.finishArrived(arrivals);
      final arrived = {for (final arrival in arrivals) arrival.taskId};
      final byId = {for (final it in left) it.begun.taskId: it};
      await _sites.ready();
      final installedAt = await _installedAt?.call();
      for (final (taskId: id, link: _, hasFailed: _) in waiting) {
        if (arrived.contains(id)) continue;
        try {
          final it = byId[id];
          await _take(
            id,
            it,
            folders,
            // It came with a backup from another phone. Nobody wants thirty films
            // to start on the new one's mobile data (R19).
            isPaused:
                it != null &&
                installedAt != null &&
                it.begun.startedAtMs < installedAt.millisecondsSinceEpoch &&
                await _goesOn(id),
          );
        } on Object catch (error) {
          // The others don't wait for it.
          talker.warning(
            "Downloads: one of v2's was not taken over (${error.runtimeType})",
          );
        }
      }
    } on Object catch (error) {
      // Its type alone: the text could hold a link or a title.
      talker.warning(
        "Downloads: v2's were not taken over (${error.runtimeType})",
      );
    }
  }

  /// Stops [id], which the system still runs, and makes it ours as paused: it
  /// goes on from its part, when its site has let the system keep one.
  Future<void> pause(String id) async {
    if (!_importIsDone() || !isDownloadId(id)) return;
    await _pauseThere?.call(id);
    final waiting = [
      for (final row in await _store.waitingForV2())
        if (row.taskId == id) row,
    ];
    if (waiting.isEmpty) return;
    final folders = await _folders();
    final (arrivals, left) = await _lookFor(waiting, folders);
    // Its last bytes came before the order did.
    if (arrivals.isNotEmpty) return _store.finishArrived(arrivals);
    await _sites.ready();
    await _take(id, left.firstOrNull, folders, isPaused: true);
  }

  /// Whether one of [waiting] was to go on, and nothing is left of it: neither
  /// the film nor a part. iOS hands over what has ended meanwhile only once its
  /// session is made, and that has begun with the question for what runs.
  Future<bool> _canStillCome(
    List<V2Waiting> waiting,
    List<V2Arrival> arrivals,
  ) async {
    final arrived = {for (final arrival in arrivals) arrival.taskId};
    for (final (taskId: id, link: _, hasFailed: _) in waiting) {
      if (arrived.contains(id)) continue;
      if (await _goesOn(id) && await _bytesOf(id) == null) return true;
    }
    return false;
  }

  Future<bool> _goesOn(String id) async =>
      switch ((await _store.record(id))?.phase) {
        null ||
        DownloadPhase.failed ||
        DownloadPhase.paused ||
        DownloadPhase.done => false,
        _ => true,
      };

  /// Looks on the disk for what v2 has left of [waiting].
  Future<(List<V2Arrival>, List<V2Left>)> _lookFor(
    List<V2Waiting> waiting,
    V2DownloadFolders folders,
  ) async => _look(_runInWorker, waiting, folders, [
    for (final row in await _store.watchList().first)
      if (row.phase == DownloadPhase.done)
        if (row.file case final file?)
          (taskId: row.taskId, file: file, atMs: row.finishedAtMs),
  ]);

  /// A function of its own, so that the worker is sent nothing but what is given
  /// here.
  static Future<(List<V2Arrival>, List<V2Left>)> _look(
    RunInWorker run,
    List<V2Waiting> waiting,
    V2DownloadFolders folders,
    List<V2Finished> finished,
  ) => run(() {
    final files = V2DownloadFiles(folders);
    return (
      v2ArrivalsAmong(waiting, files: files, finished: finished),
      v2LeftOf(waiting, files: files, finished: finished),
    );
  });

  /// Without [left] nobody can read what v2 had asked for: the row waits for
  /// nobody any more, and says that it needs another link.
  Future<void> _take(
    String id,
    V2Left? left,
    V2DownloadFolders folders, {
    required bool isPaused,
  }) async {
    final record = await _store.record(id);
    if (record == null) return;
    if (left == null) {
      await _store.takeOver(
        id,
        link: null,
        file: record.file,
        totalBytes: record.totalBytes,
        receivedBytes: null,
      );
      return;
    }
    final V2Left(:begun, :size) = left;
    final link = StreamResult(
      url: begun.address,
      source: '',
      providerName: '',
      headers: begun.headers,
    );
    final address = SavedLink.of(link, siteOf: _sites.siteOf)?.address;
    final own = address == null
        ? null
        : SavedLink.of(
            link,
            siteOf: _sites.siteOf,
            // As a download of ours keeps it: they are put in anew each time.
            checkCookies: {..._sites.cookiesFor(address).keys},
            bytes: size,
          );
    final bytes = await _bytesOf(id);
    final saved = await _saved();
    final old = folderAboveSkystream(begun.path, context: folders.paths);
    await _places.choose(
      item: record.title.toItem(),
      episode: record.episode?.toEpisode(),
      key: record.key,
      // The part is the system's until the end, so it is there wherever the film
      // goes to.
      folder: saved.canReach(old)
          ? old
          : (await newDownloadFolder(saved, isAndroid: false))!.path,
      rows: () async => [
        for (final row in await _store.watchList().first)
          if (row.taskId != id) row,
      ],
      pathOf: saved.pathOf,
      use: (place) => _store.takeOver(
        id,
        link: own?.toLink(),
        file: DownloadFile.at(
          place ?? folders.paths.withoutExtension(begun.path),
          documents: saved.documents,
        ),
        totalBytes: size,
        receivedBytes: bytes,
        isPaused: isPaused,
      ),
    );
  }
}
