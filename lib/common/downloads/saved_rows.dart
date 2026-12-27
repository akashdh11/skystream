/// The look at the files of a list of downloads, and what is kept of what it
/// finds (plan 5A, R4 and §3).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, kTmdbItemSource, parseTmdbKey;
import 'package:sky_data/sky_data.dart'
    show
        DataStoreException,
        DownloadFile,
        DownloadRecord,
        DownloadRecordStore,
        DownloadRow,
        DownloadTitle,
        V2Arrival,
        v2PlacesOf;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/v2_arrivals.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'saved_rows.g.dart';

/// Looks at the files of the downloads that Library lists.
class SavedRows {
  const SavedRows({
    required this._store,
    required this._files,
    required this._arrivals,
  });

  final DownloadRecordStore _store;
  final SavedFiles _files;
  final V2Arrivals _arrivals;

  /// What the disk says of the files of [rows], by task id. Give it the whole
  /// list: it is one look, off this isolate, and takes no longer than one
  /// ([SavedFiles.look]). When it has answered, what it found is kept.
  ///
  /// - **A finished one** has an answer. How large its file is now is kept, so
  ///   that its row can still say so while the card is out.
  /// - **One without a phase** is from before schema 4, and so far nobody knows
  ///   where its file is. It is looked for where v2 put it, and the row becomes
  ///   a finished one with an id, a phase and a file. A row whose file is
  ///   nowhere gets the place v2 would have used, and is gone. While a folder is
  ///   out of reach that may have it, nothing is kept, and the next look
  ///   searches again.
  /// - **One that isn't finished** has no answer: what lies in its place may be
  ///   half a film. Only one of v2's, which its own downloader may have finished
  ///   since ([V2Arrivals]), is finished once its film is there and whole. A
  ///   finished one that it was written over has no file from then on, and is
  ///   gone.
  Future<Map<String, FileLook>> look(Iterable<DownloadRow> rows) async {
    final finished = [
      for (final row in rows)
        if (row.phase == DownloadPhase.done) row,
    ];
    final old = await _oldOnes(rows);
    final (found, arrived) = await (
      _files.look([
        for (final row in finished) ?row.file,
        for (final (record: _, :places) in old) ...places,
      ]),
      _arrivedOf(rows, finished),
    ).wait;

    final looks = <String, FileLook>{};
    final sizes = <String, int>{};
    final lost = {for (final arrival in arrived) ...arrival.writtenOver};
    for (final row in finished) {
      final look = row.file == null || lost.contains(row.taskId)
          ? const FileGone()
          : found[row.file] ?? const FileOutOfReach();
      looks[row.taskId] = look;
      if (look is FileThere &&
          (look.bytes != row.totalBytes || look.bytes != row.receivedBytes)) {
        sizes[row.taskId] = look.bytes;
      }
    }
    for (final arrival in arrived) {
      looks[arrival.taskId] = FileThere(
        path: arrival.path,
        bytes: arrival.bytes,
        changedAtMs: arrival.writtenAtMs,
      );
    }
    final kept = [
      if (sizes.isNotEmpty) _keep(() => _store.setSizes(sizes)),
      if (arrived.isNotEmpty) _keep(() => _store.finishArrived(arrived)),
    ];
    for (final (:record, :places) in old) {
      final file = _fileAmong(places, found);
      looks[record.taskId] = found[file] ?? const FileOutOfReach();
      if (file != null) {
        kept.add(_keep(() => _finish(record.taskId, file, found[file])));
      }
    }
    await Future.wait(kept);
    return Map.unmodifiable(looks);
  }

  /// Those of v2's unfinished ones among [rows] that are there and whole by now.
  /// Without any of them neither the disk nor the downloader's files are asked:
  /// that is nearly everybody, every day.
  Future<List<V2Arrival>> _arrivedOf(
    Iterable<DownloadRow> rows,
    List<DownloadRow> finished,
  ) async {
    if (rows.every(
      (row) => row.phase == null || row.phase == DownloadPhase.done,
    )) {
      return const [];
    }
    return _arrivals.among(
      await _store.waitingForV2(),
      finished: [
        for (final row in finished)
          if (row.file case final file?)
            (taskId: row.taskId, file: file, atMs: row.finishedAtMs),
      ],
    );
  }

  /// The records of those of [rows] that have no phase, each with the places
  /// its file can be in, the likeliest first: v2's own rule, over the folders of
  /// today and every one that another row names.
  Future<List<({DownloadRecord record, List<DownloadFile> places})>> _oldOnes(
    Iterable<DownloadRow> rows,
  ) async {
    final ids = [
      for (final row in rows)
        if (row.phase == null) row.taskId,
    ];
    if (ids.isEmpty) return const [];
    final folders = await _files.folders();
    final searched = [
      ...folders.ofV2,
      for (final row in rows)
        if (row.file case final file?)
          if (folders.pathOf(file) case final path?) folderAboveSkystream(path),
    ];
    return [
      for (final id in ids)
        if (await _store.record(id) case final record?)
          (
            record: record,
            places: v2PlacesOf(
              record.title.toItem(),
              record.episode?.toEpisode(),
              searched,
              documents: folders.documents,
            ).files,
          ),
    ];
  }

  /// Which of [places] a row without a phase gets: the first that has a file;
  /// when it is certain that none has, the first; else none yet.
  static DownloadFile? _fileAmong(
    List<DownloadFile> places,
    Map<DownloadFile, FileLook> found,
  ) {
    for (final place in places) {
      if (found[place] is FileThere) return place;
    }
    return places.every((place) => found[place] is FileGone)
        ? places.firstOrNull
        : null;
  }

  /// Makes the row of [taskId] a finished one, saved as [file], whose [look] is
  /// known, unless another look has done it by now, or the person removed it.
  Future<void> _finish(String taskId, DownloadFile file, FileLook? look) async {
    final record = await _store.record(taskId);
    if (record == null || record.phase != null) return;
    final there = look is FileThere ? look : null;
    await _store.saveState(
      DownloadRecord(
        taskId: taskId,
        title: _titleOf(record),
        episode: record.episode,
        createdAtMs: record.createdAtMs,
        key: record.key,
        phase: DownloadPhase.done,
        file: file,
        totalBytes: there?.bytes,
        receivedBytes: there?.bytes,
        // v2 kept no time for the end of a download.
        finishedAtMs: there?.changedAtMs,
        sideFiles: record.sideFiles,
      ),
    );
  }

  /// The title of [record] as v3 keeps it. Of one that v2 saved from a TMDB page
  /// nothing says that its id is TMDB's, and no page could be opened by it.
  static DownloadTitle _titleOf(DownloadRecord record) {
    final title = record.title;
    if ((title.source ?? '').isNotEmpty) return title;
    if (parseTmdbKey(record.key.title) == null) return title;
    return DownloadTitle.fromItem(
      title.toItem().copyWith(source: kTmdbItemSource),
    );
  }

  /// Runs [write]. When the store refuses it, as on a full disk, the look's
  /// answer still counts, and the next look writes it.
  static Future<void> _keep(Future<void> Function() write) async {
    try {
      await write();
    } on DataStoreException catch (error) {
      talker.warning('Downloads: what a look found was not kept: $error');
    }
  }
}

/// The app's one [SavedRows].
@Riverpod(keepAlive: true)
SavedRows savedRows(Ref ref) => SavedRows(
  store: ref.watch(downloadRecordStoreProvider),
  files: ref.watch(savedFilesProvider),
  arrivals: ref.watch(v2ArrivalsProvider),
);
