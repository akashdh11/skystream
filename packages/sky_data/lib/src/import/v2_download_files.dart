import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show DownloadProblem;

import '../models/download_file.dart';
import '../path_case.dart';
import 'v2_download_problems.dart';

// v2 downloaded with the package `background_downloader` (9.6.4), and only the
// package's own files say how far a download came. They are read here as they
// lie on the disk. The package itself is never asked: it would start to clean
// up, and run again what the system stopped, before anything has been read.
//
// Its folders, in the app's support folder, hold one JSON file for each task:
// - `backgroundDownloaderTaskRecords`: the task and how it stood when Dart last
//   heard of it. They are written in place, so a kill can leave one half
//   written or empty.
// - `backgroundDownloaderResumeData`: the part of a task that stopped on its
//   way, and where it stands.
//
// On Android its native side works on while the app is gone, and keeps what
// happened in four maps in the app's preferences, until Dart asks for it. That
// is newer than the records.

/// Where v2, and the package it downloaded with, left their files. Plain data,
/// so that it can be sent to a worker.
@immutable
final class V2DownloadFolders {
  V2DownloadFolders({
    required this.support,
    this.preferences,
    this.parts = const [],
    this.moved,
    this.downloads = const [],
    this.documents,
    String? operatingSystem,
  }) : operatingSystem = operatingSystem ?? Platform.operatingSystem;

  /// The app's support folder, which holds the package's own.
  final String support;

  /// On Android the XML file of the app's preferences, where the package's
  /// native side keeps what happened while the app was gone. Null on every
  /// other system: nothing is kept there, or nobody but the package can read
  /// it.
  final String? preferences;

  /// The folders in which the package keeps what has arrived of a film until it
  /// is whole: `cache` and `files` on Android, the temporary folder on a
  /// desktop. None on iOS, where the system keeps it.
  final List<String> parts;

  /// The folder into which the app itself has moved such parts, under their own
  /// names, or will: until then it isn't there.
  final String? moved;

  /// The folders v2 saved into: first the one a person chose, if any, then the
  /// usual one.
  final List<String> downloads;

  /// On iOS the app's Documents folder ([DownloadFile.at]), and null elsewhere.
  final String? documents;

  /// The system, as [Platform.operatingSystem] names it: this one, unless a
  /// test gives another.
  final String operatingSystem;

  /// The way this system writes paths.
  p.Context get paths => operatingSystem == 'windows' ? p.windows : p.posix;
}

/// How a task of the package stands. The package's files hold the place in this
/// list, so the order is the package's.
enum V2TaskStatus {
  enqueued,
  running,
  complete,
  notFound,
  failed,
  canceled,
  waitingToRetry,
  paused;

  static V2TaskStatus? _at(Object? place) =>
      place is int && place >= 0 && place < values.length
      ? values[place]
      : null;

  /// Whether the task ended without its file.
  bool get isFailure => this == failed || this == notFound;

  /// Whether a try of the task did, though it was to have another.
  bool get hasFailed => isFailure || this == waitingToRetry;
}

/// One task of the package's: what it was to fetch, and where to.
///
/// **It can hold cookies and tokens,** in its headers and in its address. No
/// text of this class shows any.
@immutable
final class V2Task {
  const V2Task._({
    required this.json,
    required this.id,
    required this.path,
    required this.startedAtMs,
    required this.hasTriesLeft,
    required this.hasFailedBefore,
    required this.isInParts,
    required this.isPiece,
  });

  /// The task in [json], which the package wrote, or null when it is none that
  /// v2 can have made.
  static V2Task? of(Object? json, V2DownloadFolders folders) {
    if (json is! Map<String, Object?>) return null;
    final id = json['taskId'];
    final name = json['filename'];
    final folder = json['directory'] ?? '';
    final base = switch (json['baseDirectory'] ?? 0) {
      // v2 used two of the package's five: the Documents folder, on iOS, and
      // the root, with a full path behind it. On Windows that has its drive.
      0 => folders.documents,
      4 => folders.operatingSystem == 'windows' ? '' : '/',
      _ => null,
    };
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.isEmpty || folder is! String) return null;
    if (base == null) return null;
    // Android leaves out a number that is 0.
    final triesLeft = _int(json['retriesRemaining']) ?? 0;
    return V2Task._(
      json: json,
      id: id,
      path: _inThisContainer(folders.paths.join(base, folder, name), folders),
      startedAtMs: _int(json['creationTime']) ?? 0,
      hasTriesLeft: triesLeft > 0,
      hasFailedBefore: triesLeft < (_int(json['retries']) ?? 0),
      isInParts: (_int(json['chunks']) ?? 1) > 1,
      isPiece: json['group'] == 'chunk',
    );
  }

  /// The task as the package wrote it, with nothing changed or left out.
  final Map<String, Object?> json;

  final String id;

  /// The full path it saves to.
  final String path;

  /// When it was made, in milliseconds since the epoch.
  final int startedAtMs;

  /// Whether the package would have tried again by itself.
  final bool hasTriesLeft;

  /// Whether this is a later try: the ones before ended without the file.
  final bool hasFailedBefore;

  /// Whether it fetches its film in several parts, which lie elsewhere and are
  /// joined at the end.
  final bool isInParts;

  /// Whether it is one of those parts, which is no download of its own.
  final bool isPiece;

  @override
  String toString() => 'V2Task($id)';
}

/// iOS gives the app another container with every update: a full path into an
/// old one's Documents folder means the same file in today's.
String _inThisContainer(String path, V2DownloadFolders folders) {
  final documents = folders.documents;
  if (documents == null) return path;
  return inDocumentsOfToday(path, documents: documents) ?? path;
}

/// What a record file of the package says: a task, and how it stood when Dart
/// last heard of it.
@immutable
final class V2TaskRecord {
  const V2TaskRecord({required this.task, required this.status, this.problem});

  /// The record in [json], or null when that is none.
  static V2TaskRecord? of(Object? json, V2DownloadFolders folders) {
    if (json is! Map<String, Object?>) return null;
    final status = V2TaskStatus._at(json['status']);
    // The package puts these four beside the task's own keys.
    final task = V2Task.of({
      for (final MapEntry(:key, :value) in json.entries)
        if (!const {
          'status',
          'progress',
          'expectedFileSize',
          'exception',
        }.contains(key))
          key: value,
    }, folders);
    if (status == null || task == null) return null;
    return V2TaskRecord(
      task: task,
      status: status,
      problem: v2ProblemOf(json['exception']),
    );
  }

  final V2Task task;
  final V2TaskStatus status;

  /// Why it failed, when that is certain.
  final DownloadProblem? problem;
}

/// What Android's preferences say of one task.
@immutable
final class V2TaskEntry {
  const V2TaskEntry({
    this.task,
    this.status,
    this.problem,
    this.size,
    this.isTorn = false,
  });

  /// The task as the package's native side wrote it: without what has its usual
  /// value.
  final V2Task? task;

  /// How the task stands, or null when the preferences name it without saying
  /// so, as they do for one that runs or is paused.
  final V2TaskStatus? status;

  /// Why it failed, when that is certain.
  final DownloadProblem? problem;

  /// The length of the whole file, when the site has said it.
  final int? size;

  /// Whether some of what they say of it can't be read.
  final bool isTorn;
}

/// Where a task that stopped on its way can go on.
@immutable
final class V2Resume {
  const V2Resume({this.part, this.start = 0, this.eTag});

  static V2Resume? _of(Map<String, Object?>? json) {
    final data = json?['data'];
    if (data is! String) return null;
    final eTag = json?['eTag'];
    return V2Resume(
      // iOS writes its own bytes here, and a download in several parts the list
      // of its pieces.
      part: isV2Part(_nameOf(data)) ? data : null,
      start: _int(json?['requiredStartByte']) ?? 0,
      eTag: eTag is String ? eTag : null,
    );
  }

  /// The full path of what has arrived.
  final String? part;

  /// How much of [part] counts, in bytes.
  final int start;

  /// The site's mark of the file, by which it is known again.
  final String? eTag;
}

/// The length of a file, and when it was last written, in milliseconds since
/// the epoch.
typedef V2File = ({int length, int modifiedMs});

/// The disk, as [V2Look] asks it. A test gives another.
abstract interface class V2Disk {
  /// The file at [path], or null when none is seen there.
  V2File? file(String path);

  /// The names of what lies in [folder], or null when it can't be listed: it
  /// isn't there, or it is out of reach.
  List<String>? list(String folder);
}

final class _LocalDisk implements V2Disk {
  const _LocalDisk();

  @override
  V2File? file(String path) {
    try {
      final FileStat(:type, :size, :modified) = File(path).statSync();
      return type == FileSystemEntityType.file
          ? (length: size, modifiedMs: modified.millisecondsSinceEpoch)
          : null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  List<String>? list(String folder) {
    try {
      return [
        for (final entity in Directory(folder).listSync(followLinks: false))
          _nameOf(entity.path),
      ];
    } on FileSystemException {
      return null;
    }
  }
}

/// What the preferences say of v2's downloads, and what lies on the disk:
/// enough to say whether one has come whole (5A-R4).
///
/// Each file is asked for once, so make a new one for each look. It waits for
/// the disk: only ever use it in a worker.
class V2Look {
  V2Look(
    this.folders, {
    this.entries = const {},
    this.hasAllEntries = true,
    this.resumes = const {},
    this.partsOf = const {},
    this.unreadable = 0,
    this._disk = const _LocalDisk(),
  });

  final V2DownloadFolders folders;

  /// What Android's preferences say, by task id. Empty on any other system.
  final Map<String, V2TaskEntry> entries;

  /// Whether the preferences could be read to their end. If not, any download
  /// may have an entry that isn't among the [entries].
  final bool hasAllEntries;

  /// Where the tasks that stopped on their way stand, by task id.
  final Map<String, V2Resume> resumes;

  /// What else is known of whose part is whose: the task's id by the part's
  /// name.
  final Map<String, String> partsOf;

  /// How many files and entries were left out because they can't be read.
  final int unreadable;

  final V2Disk _disk;
  final Map<String, V2File?> _files = {};
  final Map<String, bool> _reached = {};

  /// The file at [path], or null when none is seen there.
  ///
  /// Nothing is asked of a folder that turned out to be out of reach: a network
  /// drive that is gone can take many seconds for each answer.
  V2File? fileAt(String path) => _files.putIfAbsent(path, () {
    final folder = folderAboveSkystream(path, context: folders.paths);
    if (_reached[folder] == false) return null;
    final file = _disk.file(path);
    if (file == null) _isInReach(folder);
    return file;
  });

  /// Whether the file at [path] is known to be gone: the folder that v2 saved
  /// into can be listed, and the file isn't there. A card that is out is no
  /// proof.
  bool isGone(String path) =>
      fileAt(path) == null &&
      _isInReach(folderAboveSkystream(path, context: folders.paths));

  /// Whether [folder] can be listed. On a desktop something has to lie in it
  /// too: where a drive is mounted at a folder of its own, that folder is still
  /// there without it, and empty.
  bool _isInReach(String folder) =>
      _reached[folder] ??= switch (_disk.list(folder)) {
        null => false,
        [] => const {'android', 'ios'}.contains(folders.operatingSystem),
        _ => true,
      };

  /// The films of those of [downloads] that have come since, by task id: each
  /// newer than its task, and whole ([isWhole]).
  ///
  /// v2 gave one place to whatever it couldn't tell apart: a dub and a sub of
  /// an episode, and all titles that have no Latin letters. Where several
  /// downloads were to go, or a finished one has its film, a file is given to
  /// one only when it is certain whose it is: v2's downloader says that it has
  /// finished that one, or it is as long as that one's film. [finished] are the
  /// places of the finished ones, each with when it was done: a file that isn't
  /// newer, or where nobody knows when, is theirs.
  Map<String, V2File> arrivedAmong(
    Iterable<V2Unfinished> downloads, {
    required Iterable<({String path, int? atMs})> finished,
  }) {
    final done = <String, int>{};
    for (final (:path, :atMs) in finished) {
      final at = atMs ?? _never, place = keyOf(path);
      if (at >= (done[place] ?? at)) done[place] = at;
    }
    final arrived = <String, V2File>{};
    final byPlace = groupBy(downloads, (it) => keyOf(it.task.path));
    for (final MapEntry(key: place, value: going) in byPlace.entries) {
      final file = fileAt(going.first.task.path);
      if (file == null) continue;
      final doneAt = done[place];
      if (doneAt != null && file.modifiedMs - v2ClockGraceMs <= doneAt) {
        continue;
      }
      final isShared =
          doneAt != null || {for (final it in going) it.download}.length > 1;
      final owners = [
        for (final it in going)
          if (_isFilmOf(it, file, isShared: isShared)) it.task,
      ];
      if (owners.isEmpty) continue;
      final owner = owners.reduce(
        (a, b) => b.startedAtMs >= a.startedAtMs ? b : a,
      );
      arrived[owner.id] = file;
    }
    return arrived;
  }

  /// Whether [file], which lies where [download] was to go, is its film.
  bool _isFilmOf(V2Unfinished download, V2File file, {required bool isShared}) {
    final V2Unfinished(:task, :otherAtMs) = download;
    if (file.modifiedMs < task.startedAtMs - v2ClockGraceMs) return false;
    final entry = entries[task.id];
    final size = entry?.size ?? download.size;
    final isCertain = size != null || entry?.status == V2TaskStatus.complete;
    if (!isCertain) {
      if (isShared) return false;
      if (otherAtMs != null && file.modifiedMs <= otherAtMs) return false;
    }
    return isWhole(
      task,
      file,
      hasFailed: download.hasFailed || (entry?.status?.hasFailed ?? false),
      size: size,
    );
  }

  late final bool _ignoreCase = pathsIgnoreCase(folders.operatingSystem);

  /// [path] as two that mean one file have it alike.
  String keyOf(String path) {
    final normal = folders.paths.normalize(path);
    return _ignoreCase ? normal.toLowerCase() : normal;
  }

  /// Whether [file], which lies where [task] saves to, is all of its film. The
  /// package copies it there at the end, so it can be short: for minutes, or
  /// for good when the app was killed or the disk was full.
  ///
  /// - An empty file is none.
  /// - Where the site has said the size, that alone decides.
  /// - A task that the preferences call complete has copied its file.
  /// - Else one that came in several parts isn't: they lie elsewhere, and a kill
  ///   can come while they are joined.
  /// - Nor is that of a task that [hasFailed], now or at a try before: a full
  ///   disk leaves a short film and no part beside it. iOS moves a film into
  ///   its place in one step, so there it is.
  /// - Any other is, unless a longer part lies about that can be its own.
  ///
  /// When in doubt it isn't whole: when the preferences may say more of the
  /// task than could be read, or a folder of parts can't be listed.
  ///
  /// [size] is how long the film is, for one of which the preferences no longer
  /// say it.
  bool isWhole(V2Task task, V2File file, {bool hasFailed = false, int? size}) {
    if (file.length <= 0) return false;
    final entry = entries[task.id];
    if (entry?.size ?? size case final length?) return file.length == length;
    if (entry?.status == V2TaskStatus.complete) return true;
    if (task.isInParts) return false;
    if (folders.operatingSystem == 'ios') return true;
    if (hasFailed || task.hasFailedBefore) return false;
    if (!hasAllEntries || (entry?.isTorn ?? false)) return false;
    final parts = _parts;
    final beside = _partsIn([folders.paths.dirname(task.path)]);
    if (parts == null || beside == null) return false;
    return !parts
        .followedBy(beside)
        .any(
          (part) =>
              part.file.length > file.length &&
              part.file.modifiedMs >= task.startedAtMs &&
              (_owners[part.name] ?? task.id) == task.id,
        );
  }

  /// Where [task] can go on, or null when it can only start over: nothing says
  /// where it stands, its part isn't there any more, or it came in several.
  V2Resume? resumeOf(V2Task task) {
    final resume = task.isInParts ? null : resumes[task.id];
    final part = resume?.part;
    return part == null || _disk.file(part) != null ? resume : null;
  }

  /// The parts that lie about, or null when a folder can't be listed. Those that
  /// were [V2DownloadFolders.moved] come last: one that is being moved in this
  /// very moment is then seen at one of its two places at least.
  late final List<_Part>? _parts = switch (_partsIn(folders.parts)) {
    final parts? => [
      ...parts,
      if (folders.moved case final moved?) ...?_partsIn([moved]),
    ],
    null => null,
  };

  /// The parts in [places], or null when one of these can't be listed. A
  /// desktop whose temporary folder can't be written keeps them beside the
  /// film, hidden by a dot.
  List<_Part>? _partsIn(List<String> places) {
    final parts = <_Part>[];
    for (final place in places) {
      final names = _disk.list(place);
      if (names == null) return null;
      for (final name in names.where(isV2Part)) {
        final file = _disk.file(folders.paths.join(place, name));
        if (file != null) parts.add((name: name, file: file));
      }
    }
    return parts;
  }

  /// The id of the task that names a part, by the part's name.
  late final Map<String, String> _owners = {
    ...partsOf,
    for (final MapEntry(key: id, value: resume) in resumes.entries)
      if (resume.part case final part?) _nameOf(part): id,
  };
}

typedef _Part = ({String name, V2File file});

/// Later than any file was written.
const int _never = 1 << 52;

/// One of v2's downloads that isn't done, for [V2Look.arrivedAmong], with what
/// is known of it beside what the preferences say now.
@immutable
final class V2Unfinished {
  const V2Unfinished(
    this.task, {
    required this.download,
    this.hasFailed = false,
    this.size,
    this.otherAtMs,
  });

  final V2Task task;

  /// Which download it is. Two equal ones are to fetch the same film.
  final Object download;

  /// Whether a try of its task ended without the film.
  final bool hasFailed;

  /// How long the film is, when the site has said it.
  final int? size;

  /// When the file was written that the import found in its place, and that
  /// wasn't its film: a part of it, or another one. As long as it lies there,
  /// nothing has come. That it was no more than a part can't be seen for ever:
  /// the system clears away the longer part beside it.
  final int? otherAtMs;
}

/// By how much a file can bear a time from before its task was made: a memory
/// card counts in steps of two seconds.
@internal
const int v2ClockGraceMs = 2000;

/// Reads what the package that v2 downloaded with has left. It changes nothing,
/// and a file or an entry that can't be read is left out and counted.
///
/// It throws a [FileSystemException] when the system refuses the folder that its
/// files lie in, or the preferences. That is another thing than none being
/// there: taken for it, half a film would pass for a whole one, and what a
/// paused one needs to go on would be lost.
///
/// It waits for the disk: only ever use it in a worker. It has two doors.
/// [read] is the import's, and gets everything; [look] is for whoever only
/// wants to know whether a download has come whole since.
class V2DownloadFiles {
  const V2DownloadFiles(this.folders, {this._disk = const _LocalDisk()});

  final V2DownloadFolders folders;

  /// The disk on which the films and their parts lie. The package's own files
  /// are always read from the real one.
  final V2Disk _disk;

  /// The package's records by task id, without the pieces of a download in
  /// several parts, and how many of the files can't be read; and the [look].
  ({Map<String, V2TaskRecord> records, int unreadable, V2Look look}) read() {
    final records = <String, V2TaskRecord>{};
    var unreadable = 0;
    for (final json in _objectsIn('backgroundDownloaderTaskRecords')) {
      final record = V2TaskRecord.of(json, folders);
      if (record == null) {
        unreadable++;
      } else if (!record.task.isPiece) {
        records[record.task.id] = record;
      }
    }
    return (records: records, unreadable: unreadable, look: look());
  }

  /// What the preferences say now, and the disk. [partsOf] says whose a part is,
  /// by its name, where the package's own files no longer do.
  V2Look look({Map<String, String> partsOf = const {}}) {
    var unreadable = 0;
    final resumes = <String, V2Resume>{};
    for (final json in _objectsIn('backgroundDownloaderResumeData')) {
      final resume = V2Resume._of(json);
      if (json case {'task': {'taskId': final String id}} when resume != null) {
        resumes[id] = resume;
      } else {
        unreadable++;
      }
    }

    /// The JSON object of [id] in [map], or null when there is none.
    Map<String, Object?>? entryIn(Map<String, Object?> map, String id) {
      final entry = map[id];
      if (entry == null) return null;
      final json = _objectIn(entry);
      if (json == null) unreadable++;
      return json;
    }

    final maps = _preferences();
    if (!maps.isWhole) unreadable++;
    final (:tasks, :statuses, :progresses, :resumeData, isWhole: _) = maps;
    final entries = <String, V2TaskEntry>{};
    for (final id in {
      ...tasks.keys,
      ...statuses.keys,
      ...progresses.keys,
      ...resumeData.keys,
    }) {
      final unreadableBefore = unreadable;
      final task = entryIn(tasks, id);
      final status = entryIn(statuses, id);
      final progress = entryIn(progresses, id);
      final resume = entryIn(resumeData, id);
      entries[id] = V2TaskEntry(
        task: V2Task.of(
          status?['task'] ?? progress?['task'] ?? resume?['task'] ?? task,
          folders,
        ),
        status: V2TaskStatus._at(status?['taskStatus']),
        problem: v2ProblemOf(status?['exception']),
        size: _sizeIn(status, progress),
        isTorn: unreadable > unreadableBefore,
      );
      if (V2Resume._of(resume) case final newer?) resumes[id] = newer;
    }
    return V2Look(
      folders,
      entries: entries,
      hasAllEntries: maps.isWhole,
      resumes: resumes,
      partsOf: partsOf,
      unreadable: unreadable,
      disk: _disk,
    );
  }

  /// The JSON object of each file in the package's folder [name], or null for a
  /// file that holds none.
  Iterable<Map<String, Object?>?> _objectsIn(String name) sync* {
    final List<FileSystemEntity> files;
    try {
      files = Directory(folders.paths.join(folders.support, name)).listSync();
    } on PathNotFoundException {
      return; // v2 never downloaded, or never stopped on the way
    }
    for (final file in files.whereType<File>()) {
      yield _objectIn(_textOf(file));
    }
  }

  /// The package's four maps in Android's preferences, by task id, and whether
  /// the file is whole. Empty without one.
  ({
    Map<String, Object?> tasks,
    Map<String, Object?> statuses,
    Map<String, Object?> progresses,
    Map<String, Object?> resumeData,
    bool isWhole,
  })
  _preferences() {
    final path = folders.preferences;
    final xml = path == null ? null : _preferencesIn(path);
    final strings = xml == null ? const <String, String>{} : _stringsIn(xml);
    var isWhole = xml == null || _end.hasMatch(xml);
    Map<String, Object?> map(String name) {
      final text = strings['com.bbflight.background_downloader.$name.v2'];
      final json = text == null ? null : _objectIn(text);
      if (text != null && json == null) isWhole = false;
      return json ?? const {};
    }

    return (
      tasks: map('taskMap'),
      statuses: map('statusUpdateMap'),
      progresses: map('progressUpdateMap'),
      resumeData: map('resumeDataMap'),
      isWhole: isWhole,
    );
  }
}

/// The text of Android's preferences at [path], or null when there are none.
///
/// While Android writes them anew, and after it was killed on the way, the file
/// as it was lies beside them as a `.bak`, and that one counts. It can come
/// between the two reads: when the new one isn't whole, it is asked for again.
String? _preferencesIn(String path) {
  final before = File('$path.bak');
  if (_textIfThere(before) case final text?) return text;
  final text = _textIfThere(File(path));
  return text != null && _end.hasMatch(text)
      ? text
      : _textIfThere(before) ?? text;
}

/// The text of [file], or null when it isn't there. What the system refuses it
/// throws.
String? _textIfThere(File file) {
  try {
    return _read(file) ?? '';
  } on PathNotFoundException {
    return null;
  }
}

/// The text of [file], or null when it can't be read.
String? _textOf(File file) {
  try {
    return _read(file);
  } on FileSystemException {
    return null;
  }
}

/// The text of [file], or null for one that is none of the package's: its own
/// are about a thousand bytes long, and the preferences hold a few thousand for
/// each task.
String? _read(File file) => file.lengthSync() > _mostBytes
    ? null
    : utf8.decode(file.readAsBytesSync(), allowMalformed: true);

const int _mostBytes = 32 * 1024 * 1024;

/// [value] when it is a JSON object, or the one in it when it is a text.
Map<String, Object?>? _objectIn(Object? value) {
  Object? json = value;
  if (value is String) {
    try {
      json = jsonDecode(value);
    } on FormatException {
      return null;
    }
  }
  return json is Map<String, Object?> ? json : null;
}

int? _int(Object? value) => value is int ? value : null;

/// The strings in Android's preferences, by name. Of a file that was cut off
/// those that are whole.
Map<String, String> _stringsIn(String xml) => {
  for (final entry in _string.allMatches(xml)) entry[1]!: _plain(entry[2]!),
};

final RegExp _string = RegExp('<string name="([^"]*)">([^<]*)</string>');
final RegExp _end = RegExp(r'</map>|<map\s*/>');

/// [text] without XML's escapes, read once from left to right, so that a
/// `&amp;lt;` stays the `&lt;` it was.
String _plain(String text) => text.replaceAllMapped(_escape, (match) {
  final (hex, decimal, name) = (match[1], match[2], match[3]);
  final code = hex != null
      ? int.tryParse(hex, radix: 16)
      : decimal != null
      ? int.tryParse(decimal)
      : const {
          'amp': 0x26,
          'lt': 0x3c,
          'gt': 0x3e,
          'quot': 0x22,
          'apos': 0x27,
        }[name];
  return code == null || code > 0x10ffff
      ? match[0]!
      : String.fromCharCode(code);
});

final RegExp _escape = RegExp(
  '&(?:#x([0-9a-fA-F]+)|#([0-9]+)|(amp|lt|gt|quot|apos));',
);

/// The length of the whole file, when the entry [status] or [progress] says it.
int? _sizeIn(Map<String, Object?>? status, Map<String, Object?>? progress) {
  if (status?['responseHeaders'] case final Map<String, Object?> headers) {
    final range = '${headers['content-range']}';
    final total = int.tryParse(range.substring(range.lastIndexOf('/') + 1));
    if (total != null && total > 0) return total;
    // Of an answer with a part of the file, as a download that goes on gets, it
    // is the length of that part; of a refusal that of the refusal.
    final code = switch (status) {
      {'responseStatusCode': final int code} => code,
      {'exception': {'httpResponseCode': final int code}} when code > 0 => code,
      _ => null,
    };
    if (code == null || code == 200) {
      final length = int.tryParse('${headers['content-length']}');
      if (length != null && length > 0) return length;
    }
  }
  final expected = _int(progress?['expectedFileSize']) ?? 0;
  return expected > 0 ? expected : null;
}

/// Whether a file called [name] is what the package has of an unfinished film.
/// Whether a file called [name] is one of the package's unfinished films, or a
/// piece of one. Nothing else has such a name.
bool isV2Part(String name) => _part.hasMatch(name);
final RegExp _part = RegExp(r'^\.?com\.bbflight\.background_downloader');

/// The name of the part at [path], by which it is known wherever it lies.
String v2PartName(String path) => _nameOf(path);

/// The last piece of [path], in whichever way it is written.
String _nameOf(String path) => path.substring(path.lastIndexOf(_slash) + 1);
final RegExp _slash = RegExp(r'[/\\]');

/// The folder that holds v2's `Skystream`, in which the file at [path] lies:
/// the one a person chose, or the usual one. Of a path without it the parent of
/// its own folder.
@internal
String folderAboveSkystream(String path, {required p.Context context}) {
  final folder = context.dirname(path);
  final names = context.split(folder);
  final at = names.lastIndexWhere((name) => name.toLowerCase() == 'skystream');
  return at > 0 ? context.joinAll(names.take(at)) : context.dirname(folder);
}
