import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

import '../models/download_file.dart';
import '../models/download_models.dart';
import 'v2_download_files.dart';
import 'v2_places.dart';

// Why something of v2's downloads becomes no row. They become import notes, so
// they are short and stable, and none of them ever holds a value.
const String _sameDownload = 'another row has the same download';
const String _untitled = 'a record without a title that is no finished film';

/// A download as v2's box has it: its record, which has no state yet, and the
/// names as the source wrote them, which v2 made its file's path of. Null when
/// the box doesn't have them as texts.
@internal
typedef V2DownloadTitle = ({
  DownloadRecord record,
  ({String title, String? episode})? names,
});

/// What [joinV2Downloads] made: the rows; the task ids of those among them that
/// v2 had finished and whose file is certainly gone; how many of the package's
/// records have no title; and how many titles and records became no row, by
/// reason.
@internal
typedef V2Joined = ({
  List<DownloadRecord> rows,
  Set<String> gone,
  int withoutTitle,
  Map<String, int> leftOut,
});

/// The shape of [joinV2Downloads].
@internal
typedef V2Join = V2Joined Function({
  required List<V2DownloadTitle> titles,
  required Map<String, V2TaskRecord> records,
  required V2Look look,
});

/// v2's downloads as v3 keeps them (5A-R5): what v2's box has of each, joined
/// by task id with what the package that fetched it says, in its [records] and
/// in what [look] has.
///
/// One after another:
/// 1. How each task stood last. What the preferences say is newer than the
///    record; but a film that the record calls complete stays so, unless they
///    name it and it isn't whole.
/// 2. One that isn't done, but whose whole file has come since: it is.
/// 3. A title that no record knows is looked for where v2 put its files.
/// 4. A finished file whose title is gone gets a row that is named after it.
/// 5. Each file belongs to one download.
/// 6. Of several rows of one download those that are finished stay, and the
///    newest that is to go on. Two whose film would lie at the very same places
///    are one, when nobody knows yet whether it is there.
///
/// It is a function of what it is given and of the disk, which it asks through
/// [look] alone, and it never throws.
@internal
V2Joined joinV2Downloads({
  required List<V2DownloadTitle> titles,
  required Map<String, V2TaskRecord> records,
  required V2Look look,
}) {
  final join = _Join(records, look);
  final found = [for (final title in titles) join.stateOf(title)];
  join
    ..finishArrived(found)
    ..findUnrecorded(found);
  final titled = {for (final title in titles) title.record.taskId};
  final untitled = [
    for (final record in records.values)
      if (!titled.contains(record.task.id)) record,
  ];
  final named = join.nameUntitled(untitled, beside: found);
  join.giveEachFileOneOwner(found);
  final kept = join.oneForEachDownload(found);
  return (
    rows: [for (final download in kept.followedBy(named)) join.rowOf(download)],
    gone: {
      for (final download in kept)
        if (join.isGone(download)) download.record.taskId,
    },
    withoutTitle: untitled.length,
    leftOut: {
      if (kept.length < found.length) _sameDownload: found.length - kept.length,
      if (named.length < untitled.length)
        _untitled: untitled.length - named.length,
    },
  );
}

/// A download on its way to its row.
final class _Found {
  _Found(
    this.record, {
    this.names,
    this.task,
    this.phase,
    this.problem,
    this.path,
    this.hasFailed = false,
  });

  /// Its title, its episode and its key.
  final DownloadRecord record;
  final ({String title, String? episode})? names;

  /// The package's task, or null when nothing of the package's knows it.
  final V2Task? task;

  /// Whether a try of its task ended without the file, wherever that leaves the
  /// row.
  final bool hasFailed;

  DownloadPhase? phase;
  DownloadProblem? problem;

  /// The full path of its file, or of the place it is going to. Null for a
  /// finished one whose file is another's.
  String? path;

  /// Where v2 would have put the film of one that has no [task], in order.
  List<String> places = const [];

  bool get isDone => phase == DownloadPhase.done;

  int get addedAtMs =>
      record.createdAtMs != 0 ? record.createdAtMs : task?.startedAtMs ?? 0;

  int get startedAtMs => task?.startedAtMs ?? record.createdAtMs;

  void finish() {
    phase = DownloadPhase.done;
    problem = null;
  }
}

final class _Join {
  _Join(this._records, this._look);

  final Map<String, V2TaskRecord> _records;
  final V2Look _look;

  V2DownloadFolders get _folders => _look.folders;
  // --- 1. How each task stood last ---

  /// The download of [title], in the state its task was in last. Without a
  /// state when the package doesn't know it.
  _Found stateOf(V2DownloadTitle title) {
    final (:record, :names) = title;
    final entry = _look.entries[record.taskId];
    // A record that can't be read is none; but the preferences may know the
    // task too.
    final task = _records[record.taskId]?.task ?? entry?.task;
    if (task == null) return _Found(record, names: names);

    final (:status, :problem) = _lastStateOf(task);
    // Trying again was Dart's work, and so was joining several parts. One that
    // failed while the app was gone would have gone on at v2's next start.
    final wouldGoOn =
        !(_records[task.id]?.status.isFailure ?? false) &&
        (task.isInParts || (entry?.task ?? task).hasTriesLeft);
    final (phase, reason) = switch (status) {
      V2TaskStatus.complete => (DownloadPhase.done, null),
      V2TaskStatus.enqueued ||
      V2TaskStatus.running ||
      V2TaskStatus.waitingToRetry => (DownloadPhase.queued, null),
      // v2 took the title of one that a person cancelled in the app, so the
      // system or a notification ended this one. Nobody can say which, so only
      // the person starts it again.
      V2TaskStatus.paused ||
      V2TaskStatus.canceled => (DownloadPhase.paused, null),
      V2TaskStatus.notFound => (
        DownloadPhase.failed,
        DownloadProblem.linkExpired,
      ),
      V2TaskStatus.failed
          when wouldGoOn && problem != DownloadProblem.linkExpired =>
        (DownloadPhase.queued, null),
      V2TaskStatus.failed => (DownloadPhase.failed, problem),
    };
    return _Found(
      record,
      names: names,
      task: task,
      phase: phase,
      problem: reason,
      path: task.path,
      hasFailed: status.hasFailed,
    );
  }

  ({V2TaskStatus status, DownloadProblem? problem}) _lastStateOf(V2Task task) {
    final record = _records[task.id];
    final entry = _look.entries[task.id];
    final wasComplete = record?.status == V2TaskStatus.complete;
    if (wasComplete) {
      // v2 called a film complete as soon as a file was there, also one that a
      // kill had cut short in the last copy, or that is empty.
      final file = _look.fileAt(task.path);
      if (entry == null
          ? file == null || file.length > 0
          : file != null && _look.isWhole(task, file)) {
        return (status: V2TaskStatus.complete, problem: null);
      }
    }
    if (entry?.status case final status?) {
      return (status: status, problem: entry!.problem);
    }
    return record == null || wasComplete
        ? (status: V2TaskStatus.running, problem: null)
        : (status: record.status, problem: record.problem);
  }

  // --- 2. Those whose file has come since ---

  void finishArrived(List<_Found> found) {
    final arrived = _look.arrivedAmong(
      [
        for (final download in found)
          if (download case _Found(
            :final task?,
            isDone: false,
            :final hasFailed,
          ))
            V2Unfinished(
              task,
              download: download.record.key,
              hasFailed: hasFailed,
            ),
      ],
      // Nothing says when v2 finished one.
      finished: [
        for (final download in found)
          if (download.isDone) (path: download.path!, atMs: null),
      ],
    );
    for (final download in found) {
      if (arrived.containsKey(download.task?.id)) download.finish();
    }
  }

  // --- 3. Titles that no record knows ---

  /// Each is done: at the first place where v2 would have found its file, or,
  /// when it is certain that no place has it, where v2 would have put it, so
  /// that the row says that it isn't there.
  ///
  /// One whose file may lie on a card that is out, or for which no folder is
  /// known, stays without a state. Library goes on looking for it.
  void findUnrecorded(List<_Found> found) {
    final folders = {
      ..._folders.downloads,
      for (final record in _records.values)
        folderAboveSkystream(record.task.path, context: _folders.paths),
    }.toList();
    for (final download in found) {
      if (download.task != null) continue;
      final record = download.record;
      final places = [
        for (final file in v2PlacesOf(
          record.title.toItem(),
          record.episode?.toEpisode(),
          folders,
          raw: download.names,
          context: _folders.paths,
        ).files)
          file.path,
      ];
      download.places = places;
      final path =
          places.firstWhereOrNull(
            (path) => (_look.fileAt(path)?.length ?? 0) > 0,
          ) ??
          (places.every(_look.isGone) ? places.firstOrNull : null);
      if (path == null) continue;
      download
        ..path = path
        ..finish();
    }
  }

  // --- 4. Finished files without a title ---

  /// A download for each finished file of [records], whose titles are gone.
  /// None for a file that a download [beside] them has or is going to: one that
  /// was cancelled and started again leaves such a record, and v2 called it
  /// complete once the film was there.
  List<_Found> nameUntitled(
    List<V2TaskRecord> records, {
    required List<_Found> beside,
  }) {
    final taken = {
      for (final download in beside)
        if (download.path case final path?) _look.keyOf(path),
    };
    final finished = [
      for (final V2TaskRecord(:task) in records)
        if (_lastStateOf(task).status == V2TaskStatus.complete &&
            _look.fileAt(task.path) != null &&
            !taken.contains(_look.keyOf(task.path)))
          _Found(
            DownloadRecord(
              taskId: task.id,
              title: DownloadTitle(
                url: '',
                title: _titleFrom(task.path),
                posterUrl: '',
                contentType: MultimediaContentType.movie,
              ),
              createdAtMs: task.startedAtMs,
              key: (title: 'v2:${task.id}', episode: null),
            ),
            task: task,
            phase: DownloadPhase.done,
            path: task.path,
          ),
    ];
    return [for (final same in _byFile(finished)) _ownerOf(same)];
  }

  /// The name of the file at [path]. v2 called an episode's `S1-E2 Pilot`, in
  /// its show's folder, so that name goes before it.
  String _titleFrom(String path) {
    final paths = _folders.paths;
    final name = paths.basenameWithoutExtension(path);
    if (!_episodeName.hasMatch(name)) return name;
    final folders = paths.split(paths.dirname(path));
    final show = folders.lastWhereOrNull((it) => !_seasonFolder.hasMatch(it));
    return show == null || show.toLowerCase() == 'skystream'
        ? name
        : '$show $name';
  }

  // --- 5. One owner for each file ---

  /// Takes the path from each finished download whose file is another's: its
  /// own was written over, so it is gone.
  void giveEachFileOneOwner(List<_Found> found) {
    for (final same in _byFile(found.where((download) => download.isDone))) {
      final owner = _ownerOf(same);
      for (final download in same) {
        if (!identical(download, owner)) download.path = null;
      }
    }
  }

  Iterable<List<_Found>> _byFile(Iterable<_Found> found) => groupBy(
    found.where((download) => download.path != null),
    (download) => _look.keyOf(download.path!),
  ).values;

  /// Whose of [same] the file at their one path is: that of the download that
  /// was started last before the file was written, or the newest's when nothing
  /// says so.
  _Found _ownerOf(List<_Found> same) {
    if (same.length == 1) return same.single;
    final written = _look.fileAt(same.first.path!)?.modifiedMs;
    final before = [
      if (written != null)
        for (final download in same)
          if (download.startedAtMs <= written + v2ClockGraceMs) download,
    ];
    return before.isEmpty
        ? _newestOf(same)
        : before.reduce((a, b) => b.startedAtMs >= a.startedAtMs ? b : a);
  }

  _Found _newestOf(Iterable<_Found> found) =>
      found.reduce((a, b) => b.addedAtMs >= a.addedAtMs ? b : a);

  // --- 6. Several rows of one download ---

  /// Every finished one stays, unless its file is known to be gone, and so does
  /// the newest that is to go on: the person had asked for it again. One without
  /// a state stays too, but of several with the same [_Found.places], in the
  /// same order, only the newest: whatever is found there later is one film.
  /// Without any of these it is the newest of the rest.
  List<_Found> oneForEachDownload(List<_Found> found) => [
    for (final same in groupBy(found, (it) => it.record.key).values)
      if (same.length == 1) same.single else ..._stayingOf(same),
  ];

  List<_Found> _stayingOf(List<_Found> same) {
    final unfinished = same.where(
      (it) =>
          it.phase == DownloadPhase.queued || it.phase == DownloadPhase.paused,
    );
    final open = groupBy(
      same.where((it) => it.phase == null),
      // Without a folder nobody can say that two have the same.
      (it) => it.places.isEmpty ? it.record.taskId : it.places.join('\n'),
    ).values.map(_newestOf).toSet();
    final staying = [
      for (final download in same)
        if (open.contains(download) ||
            download.isDone &&
                download.path != null &&
                !_look.isGone(download.path!))
          download,
      if (unfinished.isNotEmpty) _newestOf(unfinished),
    ];
    return staying.isEmpty ? [_newestOf(same)] : staying;
  }

  /// Whether [download] is a finished one that has no file any more.
  bool isGone(_Found download) =>
      download.isDone &&
      (download.path == null || _look.isGone(download.path!));

  // --- The rows ---

  DownloadRecord rowOf(_Found download) {
    final _Found(:record, :task, :phase, :path, :isDone) = download;
    final file = isDone && path != null ? _look.fileAt(path) : null;
    final size = _look.entries[record.taskId]?.size;
    final start = isDone || task == null ? 0 : _look.resumeOf(task)?.start ?? 0;
    return DownloadRecord(
      taskId: record.taskId,
      title: record.title,
      episode: record.episode,
      createdAtMs: download.addedAtMs,
      key: record.key,
      phase: phase,
      problem: download.problem,
      file: path == null
          ? null
          : DownloadFile.at(
              path,
              documents: _folders.documents,
              context: _folders.paths,
            ),
      totalBytes: file?.length ?? size,
      receivedBytes: file?.length ?? (start > 0 ? start : null),
      finishedAtMs: file?.modifiedMs,
      link: isDone || task == null
          ? null
          : _linkOf(
              task,
              size,
              failedBefore: download.hasFailed && phase != DownloadPhase.failed,
            ),
    );
  }

  /// What going on with [task] needs: the task as the package wrote it, since
  /// iOS hands it back to the package, and where it stands. One in several
  /// parts starts over.
  ///
  /// The rest is for the later look at whether it has come (`v2ArrivalsAmong`):
  /// `size`; `failed`, when a try of one that is to go on ended without the film
  /// ([failedBefore]), which the row doesn't say, and the task only once the
  /// next try has begun; and `other`, the time of a file that lies in its place
  /// and isn't its film. That one's `otherSize` is for removing this one, since a
  /// memory card's times can shift.
  DownloadLink? _linkOf(V2Task task, int? size, {required bool failedBefore}) {
    final resume = _look.resumeOf(task);
    final other = _look.fileAt(task.path);
    try {
      return DownloadLink({
        'v2': {
          'task': task.json,
          if (!task.isInParts) ...{
            'part': ?resume?.part,
            if (resume != null && resume.start > 0) 'start': resume.start,
            'eTag': ?resume?.eTag,
          },
          'size': ?size,
          if (failedBefore) 'failed': true,
          'other': ?other?.modifiedMs,
          // An empty one is as good as none.
          if (other != null && other.length > 0) 'otherSize': other.length,
        },
      });
    } on ArgumentError {
      return null; // it holds a number that JSON has no way to write
    }
  }
}

final RegExp _episodeName = RegExp(r'^S\d+-E\d+\b');
final RegExp _seasonFolder = RegExp(r'^Season \d+$');
