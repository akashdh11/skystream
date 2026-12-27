/// The package `background_downloader` as iOS's [SystemDownloader] (plan 5B,
/// R21): Apple lets only a session of its own go on while the app sleeps, and
/// the package has one.
///
/// This and `v2_tasks.dart` are the only files that know the package
/// (`test/architecture/v2_downloader_owner_test.dart`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel, Uint8List;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:skystream/common/downloads/package_executor.dart';

/// The app's one downloader of the package on iOS, with our storage in front of
/// it. That counts on the package's very first call only, so on iOS nobody makes
/// one but by this.
FileDownloader _package() => _made ??= FileDownloader(persistentStorage: _kept);

FileDownloader? _made;
final KeptParts _kept = KeptParts();

/// Says where [_kept] writes, which has to be known before the package is made.
Future<void> _findFolder() async =>
    _kept.support ??= await getApplicationSupportDirectory();

/// What the package says in this run of the app.
final PackageNews _said = PackageNews(
  () => _package().updates,
  endRetry: (id) => _package().cancelTasksWithIds([id]),
);

/// Begins to hear what iOS says of downloads, ours and v2's, and has their parts
/// written below [support]. It makes no session and asks for nothing. The second
/// call in the life of the process does nothing.
void hearDownloadsOnIos(Directory support) {
  _kept.support ??= support;
  _said.listen();
}

/// Puts another request into what iOS has kept (`KeptDownload.swift`).
@visibleForTesting
const MethodChannel keptDownloadChannel = MethodChannel(
  'dev.akash.skystream/kept_download',
);

/// [part] with [order]'s request in the place of the one that iOS would send
/// again, or null where iOS keeps it in a way that the app doesn't know.
@visibleForTesting
Future<ResumeData?> askingFor(SystemOrder order, ResumeData part) async {
  try {
    final data = await keptDownloadChannel.invokeMethod<Uint8List>('ask', {
      'kept': base64Decode(part.data),
      'address': order.address,
      'headers': order.headers,
    });
    if (data == null) return null;
    return ResumeData(
      part.task,
      base64Encode(data),
      part.requiredStartByte,
      part.eTag,
    );
  } on Object {
    return null;
  }
}

/// Hears the package for the life of the process: its stream has one listener,
/// and iOS and the package let go of what was answered once. Whoever downloads
/// comes later, and after the app's own Restart comes a new one.
///
/// Until then this knows how each of ours has ended, and no more: how far one is
/// comes again. After a kill the disk says it, and always for v2's: a film was
/// moved to its place before it was told, and a part is written while it is told
/// ([KeptParts]).
///
/// **It ends each try of the package's own.** v2 had ordered three for each of
/// its downloads, and by then the row can be ours, with the same id. What goes on
/// is what a row says, and the part stays.
final class PackageNews {
  PackageNews(this._updates, {required this._endRetry});

  final Stream<TaskUpdate> Function() _updates;

  /// Has the package not try the download again that waits for it.
  final Future<void> Function(String id) _endRetry;
  final Map<String, TaskStatusUpdate> _unheard = {};
  StreamSubscription<TaskUpdate>? _heard;
  void Function(TaskUpdate update)? _to;

  /// Begins. More calls do nothing.
  void listen() => _heard ??= _updates().listen(_onUpdate);

  void _onUpdate(TaskUpdate update) {
    if (update case TaskStatusUpdate(
      status: TaskStatus.waitingToRetry,
      task: Task(taskId: final id),
    )) {
      return _endRetry(id).ignore();
    }
    if (_to case final to?) return to(update);
    if (update is! TaskStatusUpdate) return;
    final TaskStatusUpdate(:status, task: Task(taskId: id, :group)) = update;
    if (group != PackageDownloader._group) return;
    if (status.isFinalState || status == TaskStatus.paused) {
      _unheard[id] = update;
    } else {
      // It runs again.
      _unheard.remove(id);
    }
  }

  /// Tells [to] everything from now on, and first what nobody has heard.
  void tell(void Function(TaskUpdate update) to) {
    listen();
    _to = to;
    final unheard = [..._unheard.values];
    _unheard.clear();
    unheard.forEach(to);
  }

  /// Tells [to] nothing more. What comes now waits for the next one.
  void leave(void Function(TaskUpdate update) to) {
    if (_to == to) _to = null;
  }

  /// Forgets what nobody has heard: it was all erased.
  void forget() => _unheard.clear();
}

/// The downloader, once it may make the system's session. That comes with the
/// first call that needs it, and has these settings for the life of the app.
Future<FileDownloader> _ready() async {
  await _findFolder();
  final package = _package();
  await (_isReady ??= () async {
    await package.ready;
    await package.configure(
      iOSConfig: [
        // The package allows four hours in all, which a big film on a slow line
        // doesn't make.
        (Config.resourceTimeout, const Duration(days: 7)),
        (Config.excludeFromCloudBackup, Config.always),
      ],
    );
  }());
  return package;
}

Future<void>? _isReady;

/// Ends the task [id] on iOS: one of v2's that a person has removed.
Future<bool> endOnIos(String id) async =>
    (await _ready()).cancelTasksWithIds([id]);

/// The ids of those of v2's downloads that the system still runs. The pieces of
/// one that v2 fetched in several end here: only v2 could have joined them.
Future<Set<String>> runningOfV2OnIos() async {
  final package = await _ready();
  final paused = {
    for (final task in await _kept.retrieveAllPausedTasks()) task.taskId,
  };
  final running = <String>{};
  for (final Task(taskId: id, :group) in await package.allTasks(
    allGroups: true,
  )) {
    if (group == FileDownloader.chunkGroup) {
      await package.cancelTasksWithIds([id]);
    } else if (group != PackageDownloader._group && !paused.contains(id)) {
      running.add(id);
    }
  }
  return running;
}

/// How much the system has kept of the download [id], when that is known.
Future<int?> keptBytesOnIos(String id) async {
  await _findFolder();
  return switch (await _kept.retrieveResumeData(id)) {
    final kept? => await _kept.bytesOf(kept),
    null => null,
  };
}

/// Stops the download [id] of v2's on iOS, and ends when it stands still. What
/// has arrived is kept when its site gives ranges; one that can't be paused is
/// stopped all the same (R17).
Future<void> pauseOfV2OnIos(
  String id, {
  Duration within = const Duration(seconds: 10),
}) async {
  final package = await _ready();
  final task = await package.taskForId(id);
  if (task is! DownloadTask) return;
  // v2's pieces can only be joined by v2.
  final isPausing = task is! ParallelDownloadTask && await package.pause(task);
  if (!isPausing) await package.cancelTasksWithIds([id]);
  final until = DateTime.now().add(within);
  while (await _kept.retrievePausedTask(id) == null &&
      await package.taskForId(id) != null) {
    if (DateTime.now().isAfter(until)) {
      throw TimeoutException('It runs on.', within);
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Asks the person, once in the life of the app, whether the system may tell
/// them of a download that has ended. It never throws.
Future<void> askForNoticesOnIos() async {
  try {
    await _findFolder();
    final permissions = _package().permissions;
    const kind = PermissionType.notifications;
    if (await permissions.status(kind) == PermissionStatus.undetermined) {
      await permissions.request(kind);
    }
  } on Object {
    // It downloads without them.
  }
}

/// Where the package keeps what it couldn't tell the app, among the system's own
/// settings: whole orders, with their addresses and the names of their files. It
/// takes them out once in the life of the process, so a reset deletes them by
/// name. They are maps, which `Preferences.names` doesn't list.
const List<String> kUndeliveredOnIos = [
  'com.bbflight.background_downloader.resumeDataMap.v2',
  'com.bbflight.background_downloader.statusUpdateMap.v2',
  'com.bbflight.background_downloader.progressUpdateMap.v2',
];

/// Ends all that the package has on iOS, ours and v2's, deletes what has arrived
/// of it, and answers whether the system has nothing left. What the package has
/// written down of paused ones and their parts goes too.
Future<bool> endAllOnIos({
  Duration within = const Duration(seconds: 10),
}) async {
  final package = await _ready();
  for (final task in await package.allTasks(allGroups: true)) {
    await package.cancelTasksWithIds([task.taskId]);
    await _kept.release(task.taskId);
  }
  // Also of those that had failed: they are no tasks any more.
  for (final kept in await _kept.retrieveAllResumeData()) {
    await _kept.release(kept.taskId);
  }
  final until = DateTime.now().add(within);
  while ((await package.allTasks(allGroups: true)).isNotEmpty) {
    if (DateTime.now().isAfter(until)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  _said.forget();
  return true;
}

/// Our downloads with the package.
final class PackageDownloader implements SystemDownloader {
  PackageDownloader({required this._documents});

  /// The app's documents. The package is given all paths below them, since iOS
  /// gives the app another folder with an update.
  final String _documents;

  /// How long an end is waited for that has been ordered.
  static const Duration _endsWithin = Duration(seconds: 10);

  /// What an ordered end takes when there was nothing to end.
  static const Duration _endsSoon = Duration(milliseconds: 500);

  static const String _group = 'skystream-v3';

  // Whoever waits for the end of a [stop] has to have heard it before.
  final StreamController<SystemNews> _news = StreamController.broadcast(
    sync: true,
  );
  final Map<String, DownloadTask> _tasks = {};

  @override
  Stream<SystemNews> get news => _news.stream;

  @override
  Future<Map<String, int?>> open() async {
    await _findFolder();
    final package = _package();
    // Heard before anything else: the first call that needs the system's session
    // brings all that has ended meanwhile.
    _said.tell(_onUpdate);
    await _ready();
    await package.resumeFromBackground();
    // The paused ones come from the storage, the others from the system.
    final paused = [
      for (final task in await _kept.retrieveAllPausedTasks()) task.taskId,
    ];
    final there = <String, int?>{};
    for (final task in await package.allTasks(allGroups: true)) {
      if (paused.remove(task.taskId)) continue;
      if (task is! DownloadTask) continue;
      _tasks[task.taskId] = task;
      there[task.taskId] = noteOf(task).number;
    }
    return there;
  }

  @override
  Future<bool> hand(
    SystemOrder order, {
    required bool withPart,
    bool leadsElsewhere = false,
  }) async {
    final folder = p.dirname(order.file);
    if (!p.isWithin(_documents, folder)) return false;
    final task = DownloadTask(
      taskId: order.id,
      url: order.address,
      headers: order.headers,
      filename: p.basename(order.file),
      directory: p.relative(folder, from: _documents),
      group: _group,
      updates: Updates.statusAndProgress,
      // The executor tries again, and knows when that is of use.
      retries: 0,
      allowPause: true,
      metaData: '${order.number} ${order.linkMark}',
      displayName: order.words?.title ?? '',
    );
    final package = _package();
    if (order.words case final words?) {
      // None while it runs or stands still: the package puts a Cancel on it,
      // and can't tell its press from a swipe.
      package.configureNotificationForTask(
        task,
        complete: TaskNotification(words.title, words.finished),
        error: switch (words.stopped) {
          final stopped? => TaskNotification(words.title, stopped),
          null => null,
        },
      );
    }
    _tasks[order.id] = task;
    if (!withPart) return package.enqueue(task);
    var part = await _kept.retrieveResumeData(order.id);
    if (part != null && leadsElsewhere) {
      part = await askingFor(order, part);
      if (part == null) return false;
      await _kept.storeResumeData(part);
    }
    final isTaken = await package.resume(task);
    // It is the system's now. Whatever the site says, it can't be used again.
    if (part != null) await _kept.forgetHanded(part);
    return isTaken;
  }

  @override
  Future<KeptPart?> partOf(String id) async {
    final kept = await _kept.retrieveResumeData(id);
    if (kept == null || kept.task is ParallelDownloadTask) return null;
    return KeptPart(
      address: kept.task.url,
      headers: kept.task.headers,
      linkMark: noteOf(kept.task).linkMark,
      bytes: await _kept.bytesOf(kept),
    );
  }

  @override
  Future<void> dropPart(String id) => _kept.release(id);

  @override
  Future<void> stop(String id, {required bool keepsPart}) async {
    final package = _package();
    final task = _tasks[id] ?? await package.taskForId(id);
    if (task is! DownloadTask) return;
    final ended = Completer<void>();
    final hears = _news.stream.listen((news) {
      if (news.id == id && news is SystemEnd && !ended.isCompleted) {
        ended.complete();
      }
    });
    try {
      final isStopping = keepsPart
          ? await package.pause(task)
          : await package.taskForId(id) != null &&
                await package.cancelTasksWithIds([id]);
      await ended.future.timeout(
        isStopping ? _endsWithin : _endsSoon,
        onTimeout: () {},
      );
      // One that can't be paused, or was not found, must not run on.
      if (!isStopping && keepsPart && await _isWithSystem(id)) {
        await package.cancelTasksWithIds([id]);
        await ended.future.timeout(_endsWithin, onTimeout: () {});
      }
    } finally {
      await hears.cancel();
      _tasks.remove(id);
    }
  }

  Future<bool> _isWithSystem(String id) async =>
      await _kept.retrievePausedTask(id) == null &&
      await _package().taskForId(id) != null;

  @override
  Future<void> close() async {
    _tasks.clear();
    _said.leave(_onUpdate);
    await _news.close();
  }

  /// What [task] was handed over with: [SystemOrder.number] and
  /// [SystemOrder.linkMark]. One of v2's has neither.
  @visibleForTesting
  static ({int? number, String? linkMark}) noteOf(Task task) {
    if (task.group != _group) return (number: null, linkMark: null);
    final said = task.metaData.split(' ');
    return (
      number: int.tryParse(said.first),
      linkMark: said.length > 1 ? said[1] : null,
    );
  }

  void _onUpdate(TaskUpdate update) {
    final task = update.task;
    // A piece of one that v2 fetched in several.
    if (task is! DownloadTask) return;
    final news = newsOf(update, number: noteOf(task).number);
    if (news == null || _news.isClosed) return;
    if (news is SystemEnd) _tasks.remove(task.taskId);
    _news.add(news);
  }

  /// What [update] says, or null when it is nothing new. Of an error only its
  /// type and the site's status: its text can hold a link, or the whole page.
  @visibleForTesting
  static SystemNews? newsOf(TaskUpdate update, {required int? number}) {
    final id = update.task.taskId;
    switch (update) {
      case TaskProgressUpdate(:final progress, :final expectedFileSize):
        if (progress < 0 || progress >= 1 || !update.hasExpectedFileSize) {
          return null;
        }
        return SystemRuns(
          id,
          number,
          bytes: (progress * expectedFileSize).floor(),
          total: expectedFileSize,
        );
      case TaskStatusUpdate(:final status, :final exception):
        return switch (status) {
          TaskStatus.enqueued || TaskStatus.waitingToRetry => null,
          TaskStatus.running => SystemRuns(id, number),
          TaskStatus.complete => SystemArrived(id, number),
          TaskStatus.notFound => SystemFailed(id, number, status: 404),
          TaskStatus.failed => SystemFailed(
            id,
            number,
            status: switch (exception) {
              TaskHttpException(:final httpResponseCode)
                  when httpResponseCode >= 100 =>
                httpResponseCode,
              _ => null,
            },
          ),
          TaskStatus.canceled => SystemCancelled(id, number),
          TaskStatus.paused => SystemPaused(id, number),
        };
    }
  }
}

/// What the package keeps of downloads that were cut off, in its own folders and
/// its own form, so that v2's can be read.
///
/// **The package forgets a part with every failure, and also when it only
/// thinks that a film is done.** Here an entry stays until [release]. And one
/// file that isn't its own can't hide the others: the package reads all of them
/// for every question.
///
/// **What it is given is on the disk when the call returns, not only when its
/// future ends.** The package waits for neither: it says "paused" at once, and
/// tells iOS that all was heard, which then forgets it.
final class KeptParts implements PersistentStorage {
  KeptParts([this.support]);

  /// The app's support folder, once it is known. Nothing is kept before.
  Directory? support;

  String get _at =>
      support?.path ?? (throw StateError('Nobody has said where it writes.'));

  static const String _resumes = LocalStorePersistentStorage.resumeDataPath;
  static const String _paused = LocalStorePersistentStorage.pausedTasksPath;

  /// The folders, below the support folder, into which this writes requests with
  /// their headers and cookies.
  static const List<String> folders = [_resumes, _paused];

  /// Those that only v2 has written into.
  static const List<String> foldersOfV2 = [
    LocalStorePersistentStorage.taskRecordsPath,
    // The package has no public name for this one.
    'backgroundDownloaderDatabase',
  ];

  /// Forgets what is kept of [id], and deletes what has arrived: the system
  /// would leave that file for good.
  Future<void> release(String id) async {
    if (await retrieveResumeData(id) case final kept?) {
      _delete(await _arrivedOf(kept));
    }
    _delete(_file(_resumes, id));
    _delete(_file(_paused, id));
  }

  /// Forgets the [part] that the system has taken. What it has kept since is a
  /// new one, and stays.
  Future<void> forgetHanded(ResumeData part) async {
    final now = await retrieveResumeData(part.taskId);
    if (now?.data != part.data) return;
    _delete(_file(_resumes, part.taskId));
  }

  /// How much of [kept] has arrived, when the system's file is found.
  Future<int?> bytesOf(ResumeData kept) async {
    try {
      return await (await _arrivedOf(kept))?.length();
    } on FileSystemException {
      return null;
    }
  }

  static final RegExp _nameOfArrived = RegExp(
    r'CFNetworkDownload_[A-Za-z0-9]+\.tmp',
  );

  /// The file in which the system has what arrived: its name stands in [kept],
  /// and it lies in the app's own folders.
  Future<File?> _arrivedOf(ResumeData kept) async {
    final String said;
    try {
      said = latin1.decode(base64Decode(kept.data));
    } on FormatException {
      return null;
    }
    final name = _nameOfArrived.stringMatch(said);
    if (name == null) return null;
    // `<app>/Library/Application Support`.
    final library = p.dirname(_at);
    final ofSystem = Directory(
      p.join(library, 'Caches', 'com.apple.nsurlsessiond', 'Downloads'),
    );
    final folders = [
      p.join(p.dirname(library), 'tmp'),
      ofSystem.path,
      if (await ofSystem.exists())
        await for (final entry in ofSystem.list())
          if (entry is Directory) entry.path,
    ];
    for (final folder in folders) {
      final file = File(p.join(folder, name));
      if (await file.exists()) return file;
    }
    return null;
  }

  // -- Its files -------------------------------------------------------------

  /// As the package names them.
  static final RegExp _notInNames = RegExp(r'[\\/:*?"<>|]');

  File _file(String folder, String id) =>
      File(p.join(_at, folder, id.replaceAll(_notInNames, '_')));

  void _write(File file, Map<String, dynamic> what) {
    try {
      file.parent.createSync(recursive: true);
      File('${file.path}.new')
        ..writeAsStringSync(jsonEncode(what), flush: true)
        ..renameSync(file.path);
    } on FileSystemException {
      // A full disk. Without it the film begins again.
    }
  }

  Future<T?> _read<T>(File file, T Function(Map<String, dynamic>) read) async {
    try {
      final it = read(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
      return it;
    } on Object {
      // There is none, or it is somebody else's.
      return null;
    }
  }

  Future<List<T>> _readAll<T>(
    String folder,
    T Function(Map<String, dynamic>) read,
  ) async {
    final all = Directory(p.join(_at, folder));
    if (!await all.exists()) return [];
    return [
      await for (final entry in all.list())
        if (entry is File && !entry.path.endsWith('.new'))
          ?await _read(entry, read),
    ];
  }

  void _delete(File? file) {
    try {
      file?.deleteSync();
    } on FileSystemException {
      // There was none.
    }
  }

  // -- The package's questions -----------------------------------------------

  @override
  Future<void> storeResumeData(ResumeData resumeData) async =>
      _write(_file(_resumes, resumeData.taskId), resumeData.toJson());

  @override
  Future<ResumeData?> retrieveResumeData(String taskId) async =>
      _read(_file(_resumes, taskId), ResumeData.fromJson);

  @override
  Future<List<ResumeData>> retrieveAllResumeData() =>
      _readAll(_resumes, ResumeData.fromJson);

  /// Nothing goes for the package: only [release] says that a part is no use.
  @override
  Future<void> removeResumeData(String? taskId) async {}

  @override
  Future<void> storePausedTask(Task task) async =>
      _write(_file(_paused, task.taskId), task.toJson());

  @override
  Future<Task?> retrievePausedTask(String taskId) async =>
      _read(_file(_paused, taskId), Task.createFromJson);

  @override
  Future<List<Task>> retrieveAllPausedTasks() =>
      _readAll(_paused, Task.createFromJson);

  /// This one goes: a task that runs again and still counts as paused could not
  /// be cancelled.
  @override
  Future<void> removePausedTask(String? taskId) async {
    if (taskId != null) return _delete(_file(_paused, taskId));
    for (final task in await retrieveAllPausedTasks()) {
      await removePausedTask(task.taskId);
    }
  }

  // Nothing here follows a task by its records: each would hold a link and its
  // cookies, and be written at every step of a download.

  @override
  Future<void> storeTaskRecord(TaskRecord record) async {}

  @override
  Future<TaskRecord?> retrieveTaskRecord(String taskId) async => null;

  @override
  Future<List<TaskRecord>> retrieveAllTaskRecords() async => [];

  @override
  Future<void> removeTaskRecord(String? taskId) async {}

  @override
  (String, int) get currentDatabaseVersion => ('Localstore', 1);

  @override
  Future<(String, int)> get storedDatabaseVersion async =>
      currentDatabaseVersion;

  @override
  Future<void> initialize() async {}
}
