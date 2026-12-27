/// Where the downloads are on this device, and what the disk says of their
/// files (plan 5A, R4 and R13): the disk is asked, and not remembered.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:collection/collection.dart'
    show IterableComparableExtension, IterableExtension;
import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show DownloadFile, PrefKeys, inDocumentsOfToday;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'saved_files.g.dart';

/// What the disk says of one file: [FileThere], [FileGone] or
/// [FileOutOfReach]. Equal by value.
@immutable
sealed class FileLook {
  const FileLook();
}

/// The file is there.
final class FileThere extends FileLook {
  const FileThere({
    required this.path,
    required this.bytes,
    required this.changedAtMs,
  });

  /// Its full path, to play it by.
  final String path;

  /// How large it is.
  final int bytes;

  /// When it was last written to, in milliseconds since the epoch.
  final int changedAtMs;

  @override
  bool operator ==(Object other) =>
      other is FileThere &&
      other.path == path &&
      other.bytes == bytes &&
      other.changedAtMs == changedAtMs;

  @override
  int get hashCode => Object.hash(path, bytes, changedAtMs);

  @override
  String toString() => 'FileThere($path, $bytes bytes)';
}

/// The file was moved or deleted, or it is empty, which is as good as none.
/// That is certain: the folder above `Skystream` can be read
/// ([folderAboveSkystream]), and the file isn't there.
final class FileGone extends FileLook {
  const FileGone();

  // By type: one that comes from another isolate need not be the same object.
  @override
  bool operator ==(Object other) => other is FileGone;

  @override
  int get hashCode => (FileGone).hashCode;

  @override
  String toString() => 'FileGone';
}

/// Nobody can say: its card or its drive is out, the app may not read there, or
/// no answer came in time. The file may well be there.
final class FileOutOfReach extends FileLook {
  const FileOutOfReach();

  @override
  bool operator ==(Object other) => other is FileOutOfReach;

  @override
  int get hashCode => (FileOutOfReach).hashCode;

  @override
  String toString() => 'FileOutOfReach';
}

/// The folders of this device that downloads are in, null where there is none.
@immutable
final class DownloadFolders {
  const DownloadFolders({this.chosen, this.usual, this.documents});

  /// The one the person chose in the settings. On iOS only v2 let them, and one
  /// of the app's own is the same one in [documents] here ([inDocumentsOfToday]).
  final String? chosen;

  /// The one that v2 took without a choice.
  final String? usual;

  /// The app's own Documents folder on iOS, which has another path after each
  /// update of the app.
  final String? documents;

  /// Where v2 would look for a file today, the chosen folder first.
  List<String> get ofV2 => [
    ...{?chosen, ?usual},
  ];

  /// The full path of [file], or null when it starts from a folder that this
  /// device doesn't have. Nothing else makes a path full.
  String? pathOf(DownloadFile file) => file.fullPath(documents: documents);

  /// Whether the app can save into [folder] at all. On iOS it reaches nothing
  /// but its own [documents]. Elsewhere only a try says it.
  bool canReach(String folder) => switch (documents) {
    null => true,
    final own => folder == own || p.isWithin(own, folder),
  };

  /// Whether the person chose a folder that films can't go to any more, so that
  /// they go to the usual one.
  bool get hasLostChosen => switch (chosen) {
    null => false,
    final folder => !canReach(folder),
  };
}

/// The [DownloadFolders] of a device with the system [os]
/// (`Platform.operatingSystem`) whose person chose [chosen], by v2's rule. A
/// name of nothing but spaces is no choice, and a folder that the system doesn't
/// give is left out. A test gives its own [downloads] and [documents].
Future<DownloadFolders> downloadFoldersOn(
  String os, {
  String? chosen,
  Future<Directory?> Function() downloads = getDownloadsDirectory,
  Future<Directory?> Function() documents = getApplicationDocumentsDirectory,
}) async {
  final folder = chosen?.trim() ?? '';
  final own = os == 'ios' ? await _pathOf(documents) : null;
  return DownloadFolders(
    chosen: folder.isEmpty
        ? null
        : own == null
        ? folder
        : inDocumentsOfToday(folder, documents: own) ?? folder,
    usual: switch (os) {
      'android' => '/storage/emulated/0/Download',
      'ios' => own,
      _ => await _pathOf(downloads) ?? await _pathOf(documents),
    },
    documents: own,
  );
}

Future<String?> _pathOf(Future<Directory?> Function() ask) async {
  try {
    return (await ask())?.path;
  } on Object catch (error) {
    // An Error too: that is how a system without such a folder says so.
    talker.warning('Downloads: a folder is unknown (${error.runtimeType})');
    return null;
  }
}

/// The folder that has the `Skystream` in it that the file at [path] is below:
/// what is above the last folder of that name, however it is spelled. It is the
/// one that says whether a file is gone, since a person can delete the title's
/// folder, or all of `Skystream`, but a card takes this one with it.
///
/// Of a path without a `Skystream` it is the parent of the file's own folder.
/// [context] is the way paths are written, the platform's unless a test gives
/// another.
String folderAboveSkystream(String path, {p.Context? context}) {
  final paths = context ?? p.context;
  final parts = paths.split(path);
  // Not the file's own name, the last part.
  final at = parts.lastIndexWhere(
    (part) => part.toLowerCase() == 'skystream',
    parts.length - 2,
  );
  return at > 0
      ? paths.joinAll(parts.take(at))
      : paths.dirname(paths.dirname(path));
}

/// The one way to ask the disk about saved files.
///
/// **Never on the isolate that asks.** A call to a drive that is gone can hold
/// its thread for minutes, and nothing can stop it. So the files below one
/// folder ([folderAboveSkystream]) are looked at on an isolate of their own,
/// which can be left behind, and the other folders' files don't wait for it.
///
/// **One at a time for a folder.** A look waits for the one before it, but not
/// for all of a long one: that gives way after every hundred files. While one
/// hangs, past its limit, nothing new is started there: its files are out of
/// reach at once, until the system lets go.
class SavedFiles {
  SavedFiles({
    required this.folders,
    this.limit = const Duration(seconds: 3),
    @visibleForTesting this._stat = FileStat.statSync,
    @visibleForTesting this._canTell = folderCanTell,
  });

  /// The folders that downloads are in, as they are now.
  final Future<DownloadFolders> Function() folders;

  /// How long a disk may say nothing before it counts as hanging.
  final Duration limit;

  /// Runs on the folder's isolate, so it is a top-level or static function.
  final FileStat Function(String path) _stat;

  /// Runs there too: [folderCanTell], unless a test wants to know of it.
  final Future<bool> Function(String path) _canTell;

  /// The look that runs in each folder.
  final Map<String, _FolderLook> _running = {};

  /// What the disk says of each of [files]. It answers when the disk has said
  /// everything, or nothing for [limit]: a slow disk gets the time a long list
  /// needs, and one that hangs doesn't. With [within] it answers by then,
  /// whatever the disk does. What it hasn't said is out of reach. This never
  /// throws for what is wrong with a file or its folder.
  ///
  /// Who only wants to play a file has no use for the difference between one
  /// that is gone and one out of reach, and asks with [saysGone] false: then
  /// both are out of reach, and no folder is listed. On a Mac that listing has
  /// the system ask the person whether SkyStream may see their Downloads
  /// folder, and it would ask over the film.
  Future<Map<DownloadFile, FileLook>> look(
    Iterable<DownloadFile> files, {
    Duration? within,
    bool saysGone = true,
  }) async {
    final wanted = files.toSet();
    if (wanted.isEmpty) return const {};
    final patience = _Patience(limit, within);
    final looks = <DownloadFile, FileLook>{};
    try {
      await Future.any([
        _lookAt(wanted, looks, patience, saysGone: saysGone),
        patience.over,
      ]);
    } finally {
      patience.end();
    }
    return Map.unmodifiable({
      for (final file in wanted) file: looks[file] ?? const FileOutOfReach(),
    });
  }

  /// Puts what the disk says into [looks] as it comes.
  Future<void> _lookAt(
    Set<DownloadFile> files,
    Map<DownloadFile, FileLook> looks,
    _Patience patience, {
    required bool saysGone,
  }) async {
    final folders = await this.folders();
    final byFolder = <String, List<_FileAt>>{};
    for (final slice in files.slices(_atOnce)) {
      for (final file in slice) {
        if (folders.pathOf(file) case final path?) {
          (byFolder[folderAboveSkystream(path)] ??= []).add((
            file: file,
            path: path,
          ));
        }
      }
      // With thousands of files this would take more than a frame's time.
      await Future<void>(() {});
    }
    await Future.wait([
      for (final MapEntry(key: folder, value: files) in byFolder.entries)
        _lookIn(folder, files, looks, patience, saysGone: saysGone),
    ]);
  }

  Future<void> _lookIn(
    String folder,
    List<_FileAt> files,
    Map<DownloadFile, FileLook> looks,
    _Patience patience, {
    required bool saysGone,
  }) async {
    for (final slice in files.slices(_atOnce)) {
      for (var at = _running[folder]; at != null; at = _running[folder]) {
        if (at.quiet.elapsed >= limit) return;
        // Until its turn it hears the disk by the answers to that one.
        at.heardBy.add(patience);
        await at.ended.future;
      }
      // Nobody is there any more to hear the answer.
      if (patience.isOver) return;
      await _lookAtSlice(folder, slice, looks, patience, saysGone: saysGone);
      // Who has waited for this one goes before the next hundred.
      await Future<void>(() {});
    }
  }

  Future<void> _lookAtSlice(
    String folder,
    List<_FileAt> files,
    Map<DownloadFile, FileLook> looks,
    _Patience patience, {
    required bool saysGone,
  }) async {
    final running = _running[folder] = _FolderLook()..heardBy.add(patience);
    final answers = ReceivePort('saved files');
    try {
      await Isolate.spawn(
        _lookInFolder,
        (
          answers: answers.sendPort,
          folder: folder,
          paths: [for (final (file: _, :path) in files) path],
          limit: limit,
          stat: _stat,
          canTell: saysGone ? _canTell : null,
        ),
        onExit: answers.sendPort,
        debugName: 'saved files',
      );
      await for (final answer in answers) {
        // Not an answer: the isolate has ended.
        if (answer is! (int, FileLook)) break;
        final (index, look) = answer;
        looks[files[index].file] = look;
        running.answered();
      }
    } on IsolateSpawnException {
      talker.warning('Downloads: no isolate to look at the files with');
    } finally {
      answers.close();
      _running.remove(folder);
      running.ended.complete();
    }
  }
}

/// The app's one [SavedFiles]: it knows which folders hang.
@Riverpod(keepAlive: true)
SavedFiles savedFiles(Ref ref) {
  final prefs = ref.watch(preferencesProvider);
  // Asked for once: Linux starts a program for each answer, and waits for it.
  Future<Directory?>? downloads;
  return SavedFiles(
    folders: () => downloadFoldersOn(
      Platform.operatingSystem,
      chosen: prefs.peek(PrefKeys.downloadDirectory),
      downloads: () => downloads ??= getDownloadsDirectory(),
    ),
  );
}

typedef _FileAt = ({DownloadFile file, String path});

/// How many files are looked at in one go.
const int _atOnce = 100;

/// A look that runs in one folder.
class _FolderLook {
  /// Since it began, or since the disk's last answer.
  final Stopwatch quiet = Stopwatch()..start();
  final Completer<void> ended = Completer<void>();

  /// Who waits for the disk's answers here: the one that asked, and those whose
  /// turn comes after it.
  final Set<_Patience> heardBy = {};

  void answered() {
    quiet.reset();
    for (final patience in heardBy) {
      patience.heard();
    }
  }
}

/// How long a look is waited for: until nothing has been [heard] for [limit],
/// but no longer than [within], if that is given.
class _Patience {
  _Patience(this.limit, this.within) {
    _wait();
  }

  final Duration limit;
  final Duration? within;

  final Stopwatch _whole = Stopwatch()..start();
  final Stopwatch _quiet = Stopwatch()..start();
  final Completer<void> _over = Completer<void>();
  Timer? _timer;

  Future<void> get over => _over.future;
  bool get isOver => _over.isCompleted;

  void heard() => _quiet.reset();

  void _wait() {
    final left = [
      limit - _quiet.elapsed,
      if (within case final within?) within - _whole.elapsed,
    ].min;
    if (left <= Duration.zero) return end();
    _timer = Timer(left, _wait);
  }

  void end() {
    _timer?.cancel();
    if (!isOver) _over.complete();
  }
}

/// What a folder's isolate is given.
typedef _Order = ({
  SendPort answers,
  String folder,
  List<String> paths,
  Duration limit,
  FileStat Function(String path) stat,

  /// Null when nobody asks whether a file that isn't there is gone.
  Future<bool> Function(String path)? canTell,
});

/// Runs on the folder's isolate: answers each path's index with what the system
/// says of the file, as soon as it knows, so that what comes before a call that
/// hangs still counts.
Future<void> _lookInFolder(_Order order) async {
  final call = Stopwatch()..start();
  bool? canTell;
  for (final (index, path) in order.paths.indexed) {
    var look = _lookAtFile(path, order.stat);
    if (look is FileGone) {
      canTell ??= await order.canTell?.call(order.folder) ?? false;
      if (!canTell) look = const FileOutOfReach();
    }
    order.answers.send((index, look));
    // That one hung. Nobody waits for the rest, and as long as this runs, no
    // other look can.
    if (call.elapsed >= order.limit) return;
    call.reset();
  }
}

/// What the disk says of the file at [path], asked here and now. It waits for
/// the disk, so only call it on an isolate that may: everybody else asks
/// [SavedFiles.look].
Future<FileLook> lookAtSavedFile(String path) async {
  final look = _lookAtFile(path, FileStat.statSync);
  return look is FileGone && !await folderCanTell(folderAboveSkystream(path))
      ? const FileOutOfReach()
      : look;
}

/// What the system says of the file at [path]: [FileGone] when it says that
/// there is none, which proves nothing yet.
FileLook _lookAtFile(String path, FileStat Function(String path) stat) {
  try {
    final found = stat(path);
    if (found.type == FileSystemEntityType.file) {
      if (found.size == 0) return const FileGone();
      return FileThere(
        path: path,
        bytes: found.size,
        changedAtMs: found.modified.millisecondsSinceEpoch,
      );
    }
    // A folder has its name.
    if (found.type != FileSystemEntityType.notFound) return const FileGone();
    // Dart's `stat` says "not found" whatever is wrong. This throws the reason.
    File(path).lengthSync();
    // It came just now: the next look finds it.
    return const FileOutOfReach();
  } on PathNotFoundException {
    return const FileGone();
  } on FileSystemException catch (error) {
    return _noSuchFile.contains(error.osError?.errorCode)
        ? const FileGone()
        : const FileOutOfReach();
  }
}

/// What the system says, besides "not found", when no file can have such a
/// path: ENOTDIR, a part of it is a file, and ENAMETOOLONG, on Linux and
/// Android and on Apple's. Windows says "not found" for both.
const _noSuchFile = {20, 36, 63};

/// Whether the folder at [path] can tell that something below it is gone: it
/// can be listed, and on a desktop something lies in it. Where a drive is
/// mounted at a folder of its own, that folder is still there without it, and
/// empty.
///
/// The first entries are enough: all of a folder with 20,000 files took 150
/// times as long.
///
/// On a Mac the system asks the person before it lists their Downloads folder
/// for the first time, and holds this up until they have answered. A file's own
/// `stat` asks nobody.
@visibleForTesting
Future<bool> folderCanTell(String path) async {
  try {
    final isEmpty = await Directory(path).list(followLinks: false).isEmpty;
    return !isEmpty || Platform.isAndroid || Platform.isIOS;
  } on FileSystemException {
    return false;
  }
}
