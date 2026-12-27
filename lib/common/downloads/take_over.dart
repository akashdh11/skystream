/// v2's unfinished downloads change hands (plan 5B, R19 and R20).
library;

import 'dart:async';
import 'dart:io' show FileStat, FileSystemEntityType;
import 'dart:isolate' show Isolate;

import 'package:sky_core/sky_core.dart' show DownloadPhase, StreamResult;
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadRecord,
        DownloadRecordStore,
        RunInWorker,
        V2Arrival,
        V2Begun,
        V2DownloadFiles,
        V2DownloadFolders,
        V2Finished,
        V2Left,
        V2Waiting,
        v2ArrivalsAmong,
        v2LeftOf;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/v2_parts.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Takes over what v2 had begun to download, on Android and the desktops, so
/// that our own engine goes on with it. On iOS the package that began them goes
/// on with them.
///
/// **A person has waited hours for these bytes.** So the order is what counts,
/// and a kill or a power cut may come behind each step:
///
/// 1. Every part is moved to where no cancel deletes it ([V2Parts.gather]). A
///    job that still writes goes on into the moved file.
/// 2. Its task is ended ([V2Tasks.end]), and nothing moves any more. The
///    package says that a job has ended before it has, and the job's last step,
///    the copy to its place, goes on all the same.
/// 3. The films that are there and whole are finished.
/// 4. Of the others it is written down where their parts are, and only then
///    does the row change, in one write, from the package's task to a link of
///    ours. It gets a place of its own too: v2 gave one to all titles without a
///    Latin letter.
/// 5. What the package has written down goes, and with the last one all that
///    it has left but its records of finished films ([V2Tasks.cleanUp]).
///
/// Until step 4 nothing of a download has changed but where its part lies, and
/// the next look does it all again.
class V2TakeOver {
  V2TakeOver({
    required this._store,
    required this._tasks,
    required this._parts,
    required this._places,
    required this._sites,
    required this._importIsDone,
    required this._isAllRead,
    required this._folders,
    required this._saved,
    required this._installedAt,
    this.beforeTaken,
    this.isAskedFor,
    this.onTaken,
    this.stillFor = const Duration(seconds: 10),
    this.mostWait = const Duration(minutes: 2),
    this.pause = const Duration(seconds: 2),
    this._runInWorker = Isolate.run,
    this._now = DateTime.now,
  });

  final DownloadRecordStore _store;
  final V2Tasks _tasks;
  final V2Parts _parts;
  final DownloadPlaces _places;
  final DownloadSites _sites;

  final bool Function() _importIsDone;

  /// Whether the import has read all that the package had written down
  /// (`V2Importer.hasReadDownloads`).
  final Future<bool> Function() _isAllRead;

  /// Where v2's downloader keeps its files.
  final Future<V2DownloadFolders> Function() _folders;

  /// Where the downloads are now.
  final Future<DownloadFolders> Function() _saved;

  /// When this app was installed, or null when that says nothing: what is older
  /// came with a backup from another device.
  final Future<DateTime?> Function() _installedAt;

  /// Runs before the first one becomes ours. When it fails, none does.
  Future<void> Function()? beforeTaken;

  /// Whether a person has just asked for the download with this id: it goes on,
  /// also when it came with a backup.
  bool Function(String id)? isAskedFor;

  /// Is told of those that are ours from now on.
  void Function(Set<String> taskIds)? onTaken;

  /// How long nothing may have changed before a job counts as stopped.
  final Duration stillFor;

  /// How long that is waited for. After it the next look tries again.
  final Duration mostWait;

  /// How long to wait between two looks at whether something changes.
  final Duration pause;

  final RunInWorker _runInWorker;
  final DateTime Function() _now;

  Future<void>? _running;

  /// Whether nothing is left to do in this run of the app.
  bool _isOver = false;

  /// Begins, unless it has begun or nothing is left to do, and answers at once:
  /// nothing may wait for the seconds this takes. It never throws.
  void look() {
    if (_isOver || _running != null) return;
    _running = _work().whenComplete(() => _running = null);
  }

  /// Ends when what [look] has begun is over.
  Future<void> get over => _running ?? Future.value();

  Future<void> _work() async {
    try {
      if (!_importIsDone()) return;
      var waiting = await _store.waitingForV2();
      if (waiting.isEmpty && !await _tasks.hasLeftAnything()) {
        // Nearly everybody, every day. What was brought over may still have
        // something here.
        await _sweep(keepNameless: false);
        _isOver = true;
        return;
      }
      final folders = await _folders();
      if (folders.operatingSystem == 'ios') {
        _isOver = true;
        return;
      }
      if (waiting.isNotEmpty) {
        await beforeTaken?.call();
        final taken = await _takeOver(waiting, folders);
        if (taken.isNotEmpty) onTaken?.call(taken);
        waiting = await _store.waitingForV2();
      }
      final isLeft = waiting.isNotEmpty || await _isAnyLeaving();
      // What nobody could read stays: it is all there is of somebody's downloads.
      final isAllRead = !isLeft && await _isAllRead();
      // v2 left a dead part each time it was killed, most of them where nothing
      // is unfinished. Only what the package has written down says that there
      // may be any, so that goes last, and on the days after nobody looks.
      final areGathered =
          !isAllRead ||
          folders.operatingSystem != 'android' ||
          (await _gather(v2PartFolders(folders))).isEmpty;
      await _sweep(keepNameless: isLeft);
      _isOver = !isLeft && (!isAllRead || areGathered && await _cleanUp());
    } on Object catch (error) {
      // Its type alone: the text could hold a link or a title.
      talker.warning(
        "Downloads: v2's were not taken over (${error.runtimeType})",
      );
    }
  }

  Future<bool> _cleanUp() async => _tasks.cleanUp(
    finished: {
      for (final row in await _store.watchList().first)
        if (row.phase == DownloadPhase.done) row.taskId,
    },
  );

  /// Whether one of v2's is being removed: its task is ended there, and its
  /// file is looked for.
  Future<bool> _isAnyLeaving() async =>
      (await _store.removing()).any((row) => row.holdsV2Task);

  /// Moves the parts in [places] to where they are safe, and answers which stay
  /// where they are.
  Future<Set<String>> _gather(List<String> places) async {
    final staying = await _parts.gather(places);
    if (staying.isNotEmpty) {
      final counts = <String, int>{};
      for (final trouble in staying.values) {
        counts.update(trouble.name, (count) => count + 1, ifAbsent: () => 1);
      }
      final list = [
        for (final MapEntry(:key, :value) in counts.entries) '$value ($key)',
      ];
      talker.warning(
        "Downloads: parts of v2's that couldn't be moved: ${list.join(', ')}",
      );
    }
    return {...staying.keys};
  }

  /// Deletes the parts of those that are done or gone.
  Future<void> _sweep({required bool keepNameless}) async {
    final unfinished = {
      for (final row in await _store.watchList().first)
        if (row.phase != null && row.phase != DownloadPhase.done) row.taskId,
    };
    await _parts.sweep(unfinished, keepNameless: keepNameless, now: _now());
  }

  Future<Set<String>> _takeOver(
    List<V2Waiting> before,
    V2DownloadFolders folders,
  ) async {
    final isAndroid = folders.operatingSystem == 'android';
    var refused = const <String>{};
    if (isAndroid) {
      final places = v2PartFolders(folders);
      final staying = await _gather(places);
      final keptBack = staying.isEmpty
          ? const <String>{}
          : await _keptBackBy(_runInWorker, staying, before, folders);
      final ready = [
        for (final row in before)
          if (!keptBack.contains(row.taskId)) row,
      ];
      if (ready.isEmpty) return const {};
      refused = {
        ...keptBack,
        ...await _tasks.end([
          for (final row in ready) row.taskId,
        ], keepsRecords: true),
      };
      if (!await _isStill(ready, folders, places, staying)) return const {};
    }

    // They may have been removed meanwhile.
    final waiting = [
      for (final row in await _store.waitingForV2())
        if (!refused.contains(row.taskId)) row,
    ];
    final rows = await _store.watchList().first;
    final finished = [
      for (final row in rows)
        if (row.phase == DownloadPhase.done)
          if (row.file case final file?)
            (taskId: row.taskId, file: file, atMs: row.finishedAtMs),
    ];
    final (arrivals, left) = await _inWorker(
      _runInWorker,
      waiting,
      folders,
      finished,
    );
    if (arrivals.isNotEmpty) await _store.finishArrived(arrivals);
    final arrived = {for (final arrival in arrivals) arrival.taskId};
    await _tasks.forget(arrived, haveArrived: true);

    await _sites.ready();
    final installedAt = isAndroid ? await _installedAt() : null;
    final owns = {for (final it in left) ?it.own};
    // Without one, no site has to be asked whose it is. On a desktop those of
    // other apps lie beside ours, so there nobody looks.
    final isAnyNameless =
        isAndroid &&
        (await _parts.nameless()).any((path) => !owns.contains(path));
    final byId = {for (final it in left) it.begun.taskId: it};
    final taken = <String>{};
    for (final (taskId: id, link: _, hasFailed: _) in waiting) {
      if (arrived.contains(id)) continue;
      final it = byId[id];
      try {
        final isTaken = it == null
            ? await _takeWithoutTask(id)
            : await _take(
                it,
                folders,
                isOfBackup:
                    installedAt != null &&
                    it.begun.startedAtMs < installedAt.millisecondsSinceEpoch,
                mayBeNameless: isAnyNameless && !it.begun.isInParts,
              );
        if (!isTaken) continue;
        taken.add(id);
        await _tasks.forget([id]);
      } on Object catch (error) {
        // It is as it was, or it is ours. The others don't wait for it.
        talker.warning(
          "Downloads: one of v2's was not taken over (${error.runtimeType})",
        );
      }
    }
    return taken;
  }

  /// Which of [waiting] have to wait, since a part in [staying] couldn't be moved
  /// and would be deleted with its task: the one whose part it is. When nobody
  /// has written down whose it is, that can be any that has none of its own.
  static Future<Set<String>> _keptBackBy(
    RunInWorker run,
    Set<String> staying,
    List<V2Waiting> waiting,
    V2DownloadFolders folders,
  ) => run(() {
    final paths = folders.paths;
    final names = {for (final path in staying) paths.basename(path)};
    final resumes = V2DownloadFiles(folders).look().resumes;
    final own = {
      for (final (:taskId, :link, hasFailed: _) in waiting)
        taskId: {
          for (final part in [
            V2Begun.of(taskId, link, folders)?.part,
            resumes[taskId]?.part,
          ])
            if (part != null) paths.basename(part),
        },
    };
    final named = {for (final parts in own.values) ...parts};
    final isAnyNameless = names.any((name) => !named.contains(name));
    return {
      for (final MapEntry(key: id, value: parts) in own.entries)
        if (parts.any(names.contains) || parts.isEmpty && isAnyNameless) id,
    };
  });

  /// Makes one ours whose task can't be read: it waits for nobody any more, and
  /// says that it needs another link.
  Future<bool> _takeWithoutTask(String id) async {
    final record = await _store.record(id);
    if (record == null) return false;
    return _store.takeOver(
      id,
      link: null,
      file: record.file,
      totalBytes: record.totalBytes,
      receivedBytes: null,
    );
  }

  /// A function of its own, so that the worker is sent nothing but what is given
  /// here.
  static Future<(List<V2Arrival>, List<V2Left>)> _inWorker(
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

  /// Makes one ours: first where its part is, then the row. Answers whether that
  /// was done; not when its film has come meanwhile, or it was removed.
  Future<bool> _take(
    V2Left left,
    V2DownloadFolders folders, {
    required bool isOfBackup,
    required bool mayBeNameless,
  }) async {
    final V2Left(:begun, :size, :own, :ownBytes, :maybe) = left;
    final id = begun.taskId;
    final record = await _store.record(id);
    if (record == null) return false;
    await _parts.give(id, own: own, maybe: maybe, mayBeNameless: mayBeNameless);
    final link = _linkOf(begun, size);
    final saved = await _saved();
    return _places.choose(
      item: record.title.toItem(),
      episode: record.episode?.toEpisode(),
      key: record.key,
      folder: folderAboveSkystream(begun.path, context: folders.paths),
      rows: () async => [
        for (final row in await _store.watchList().first)
          if (row.taskId != id) row,
      ],
      pathOf: saved.pathOf,
      use: (place) => _store.takeOver(
        id,
        link: link?.toLink(),
        file: DownloadFile.at(
          // Its folder can't be looked at now. The engine says so when its turn
          // comes, and when the card is back it goes on there.
          place ?? folders.paths.withoutExtension(begun.path),
          documents: saved.documents,
        ),
        totalBytes: size,
        receivedBytes: ownBytes > 0 ? ownBytes : null,
        // Nobody wants thirty films to start on a new phone's mobile data.
        isPaused:
            isOfBackup && _goesOn(record) && !(isAskedFor?.call(id) ?? false),
      ),
    );
  }

  static bool _goesOn(DownloadRecord record) => switch (record.phase) {
    DownloadPhase.failed || DownloadPhase.paused => false,
    _ => true,
  };

  SavedLink? _linkOf(V2Begun begun, int? size) {
    final link = StreamResult(
      url: begun.address,
      source: '',
      providerName: '',
      headers: begun.headers,
    );
    final address = SavedLink.of(link, siteOf: _sites.siteOf)?.address;
    return address == null
        ? null
        : SavedLink.of(
            link,
            siteOf: _sites.siteOf,
            checkCookies: {..._sites.cookiesFor(address).keys},
            bytes: size,
          );
  }

  /// Waits until neither the parts nor the places that the films of [waiting] go
  /// to have changed for [stillFor], and answers whether they did. What a job
  /// has begun meanwhile in [places] is moved too, but for what is [staying]
  /// there.
  Future<bool> _isStill(
    List<V2Waiting> waiting,
    V2DownloadFolders folders,
    List<String> places,
    Set<String> staying,
  ) async {
    final targets = {
      for (final (:taskId, :link, hasFailed: _) in waiting)
        ?V2Begun.of(taskId, link, folders)?.path,
    };
    final clock = Stopwatch()..start();
    var since = Duration.zero;
    String? last;
    while (true) {
      final still = await _parts.gather(places);
      if (!staying.containsAll(still.keys)) return false;
      final now = await _stateOf(_runInWorker, {
        ...await _parts.nameless(),
        ...targets,
      });
      if (now != last) {
        last = now;
        since = clock.elapsed;
      } else if (clock.elapsed - since >= stillFor) {
        return true;
      }
      if (clock.elapsed >= mostWait) return false;
      await Future<void>.delayed(pause);
    }
  }

  /// How long each file of [paths] is, and when it was last written to, as one
  /// text.
  static Future<String> _stateOf(RunInWorker run, Set<String> paths) => run(
    () => [
      for (final path in paths.toList()..sort())
        if (FileStat.statSync(path) case FileStat(
          type: FileSystemEntityType.file,
          :final size,
          :final modified,
        ))
          '$path $size ${modified.microsecondsSinceEpoch}',
    ].join('\n'),
  );
}
