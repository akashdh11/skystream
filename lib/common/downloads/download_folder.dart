/// Whether downloads can go into a folder, and what the person has to allow for
/// it (plan 5B, R13).
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:device_info_plus/device_info_plus.dart' show DeviceInfoPlugin;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show RunInWorker;
import 'package:sky_downloads/sky_downloads.dart'
    show DiskTrouble, diskTroubleOf;
import 'package:skystream/common/downloads/download_places.dart'
    show kDownloadsFolder;
import 'package:skystream/common/downloads/free_space.dart' show storageChannel;
import 'package:skystream/common/downloads/saved_files.dart'
    show DownloadFolders;

part 'download_folder.g.dart';

/// Whether downloads can go into a folder.
enum FolderAnswer {
  /// They can.
  ready,

  /// Its drive hasn't even room for one small file.
  full,

  /// The system doesn't let the app write there, and the person has said no to
  /// that. Its settings can change it.
  notAllowed,

  /// The app can't write there, whatever the person allows: another folder is
  /// needed.
  unwritable,

  /// It isn't there, or its drive doesn't answer.
  gone,
}

/// What came of asking a person for a leave.
enum LeaveAnswer {
  given,
  refused,

  /// The system has no question or no screen for it, as some TVs don't.
  cannotAsk,
}

/// The leave to write into folders that everybody shares.
abstract interface class StorageLeave {
  /// Whether the system asks by itself while a file is written, so that a
  /// refused one means the person's no.
  bool get systemAsks;

  /// Whether the leave can open [folder]. It can't where there is none, and not
  /// for a folder that no leave opens. [isThere] says whether the folder was
  /// seen.
  Future<bool> canOpen(String folder, {required bool isThere});

  /// Whether the person has given it already.
  Future<bool> isGiven();

  /// Asks the person. One who has said no for good isn't asked by the system
  /// again, and has refused.
  Future<LeaveAnswer> ask();
}

/// No system but Android has one: iOS gives the app a folder of its own, macOS
/// asks by itself ([systemAsks]), and Windows and Linux ask nobody.
final class NoStorageLeave implements StorageLeave {
  const NoStorageLeave({this.systemAsks = false});

  @override
  final bool systemAsks;

  @override
  Future<bool> canOpen(String folder, {required bool isThere}) async => false;

  @override
  Future<bool> isGiven() async => false;

  @override
  Future<LeaveAnswer> ask() async => LeaveAnswer.cannotAsk;
}

/// Android's leave.
///
/// - **From Android 11 on** it is the access to all files, which opens the shared
///   storage, a memory card and a stick.
/// - **Up to Android 10** it is the storage permission. It opens the device's own
///   shared storage; a card or a stick can't be written there by path, whatever
///   the person allows (`phase-5/research/5-older-android.md`).
final class AndroidStorageLeave implements StorageLeave {
  AndroidStorageLeave({
    this.answersWithin = const Duration(seconds: 2),
    this.opensWithin = const Duration(seconds: 10),
    @visibleForTesting Future<int> Function()? sdk,
    @visibleForTesting this._ownFolder = androidOwnFolder,
  }) : _askSdk = sdk ?? _readSdk;

  /// How soon the system says what the person chose, once the app is in front
  /// again.
  final Duration answersWithin;

  /// How soon the system's question is there. A slow TV needs a while to open
  /// its settings.
  final Duration opensWithin;

  final Future<int> Function() _askSdk;
  final Future<String> Function() _ownFolder;

  late final Future<int> _sdk = _askSdk();

  Future<Permission> _permission() async =>
      await _sdk >= 30 ? Permission.manageExternalStorage : Permission.storage;

  @override
  bool get systemAsks => false;

  /// Up to Android 10 a folder can't even be seen without the leave. From 11 on
  /// it can, so one that isn't there is on a drive that has gone.
  @override
  Future<bool> canOpen(String folder, {required bool isThere}) async {
    if (await _sdk >= 30) return isThere;
    final own = await _ownFolder();
    return folder == own || p.isWithin(own, folder);
  }

  @override
  Future<bool> isGiven() async => (await _permission()).isGranted;

  /// The answer always comes. The system can cut its question off, or have none
  /// to show, and then says nothing at all: when the app is in front and nothing
  /// was said, what is allowed by then is the answer.
  @override
  Future<LeaveAnswer> ask() async {
    final permission = await _permission();
    final silence = _Silence(once: answersWithin, atFirst: opensWithin);
    try {
      return await Future.any([
        _request(permission),
        silence.over.then((_) => permission.isGranted).then(_meaningOf),
      ]);
    } finally {
      silence.end();
    }
  }

  static Future<LeaveAnswer> _request(Permission permission) async {
    try {
      return _meaningOf(await permission.request().isGranted);
    } on PlatformException catch (error) {
      // The plugin's own word: it asks for something else just now, or the app
      // has no window. Android's "no such screen" has another one, as on a TV.
      return error.code == 'PermissionHandler.PermissionManager'
          ? LeaveAnswer.refused
          : LeaveAnswer.cannotAsk;
    }
  }

  static LeaveAnswer _meaningOf(bool isGranted) =>
      isGranted ? LeaveAnswer.given : LeaveAnswer.refused;

  static Future<int> _readSdk() async =>
      (await DeviceInfoPlugin().androidInfo).version.sdkInt;
}

/// Waits until the app has been in front for a while without a break: [once] it
/// comes back from behind the system's question, or [atFirst], when none has
/// opened.
class _Silence {
  _Silence({required Duration once, required Duration atFirst}) {
    void wait(Duration time) => _timer = Timer(time, _over.complete);
    _app = AppLifecycleListener(
      onStateChange: (state) {
        _timer?.cancel();
        if (state == AppLifecycleState.resumed && !_over.isCompleted) {
          wait(once);
        }
      },
    );
    final now = WidgetsBinding.instance.lifecycleState;
    if (now == null || now == AppLifecycleState.resumed) wait(atFirst);
  }

  final _over = Completer<void>();
  late final AppLifecycleListener _app;
  Timer? _timer;

  Future<void> get over => _over.future;

  void end() {
    _timer?.cancel();
    _app.dispose();
  }
}

/// The shared storage of the Android user who runs the app. A device can have
/// several, and none of them may write into another's.
Future<String> androidOwnFolder() async {
  try {
    if (await storageChannel.invokeMethod<String>('ownFolder') case final own?
        when own.isNotEmpty) {
      return own;
    }
  } on Object {
    // The first user's, as almost everywhere.
  }
  return '/storage/emulated/0';
}

/// Which folder a new download goes into: a full path, and whether it is the
/// one that is taken without a choice, or on iOS any of the app's own. That one
/// is made when it isn't there.
typedef NewFolder = ({String path, bool isUsual});

/// Where a new download goes with [folders]: into the one the person chose, else
/// into the usual one. On Android that is the current user's own: a device can
/// have several, and none of them may write into another's.
///
/// On iOS an app can only save into its own files. Whatever other folder v2 let
/// a person choose there gives way to these, and nobody has to do anything.
Future<NewFolder?> newDownloadFolder(
  DownloadFolders folders, {
  bool? isAndroid,
  Future<String> Function() ownFolder = androidOwnFolder,
}) async {
  final DownloadFolders(:chosen, :usual, :documents) = folders;
  if (documents != null) {
    return (
      path: chosen == null || folders.hasLostChosen ? documents : chosen,
      isUsual: true,
    );
  }
  if (chosen != null) return (path: chosen, isUsual: chosen == usual);
  if (isAndroid ?? Platform.isAndroid) {
    return (path: p.join(await ownFolder(), 'Download'), isUsual: true);
  }
  return usual == null ? null : (path: usual, isUsual: true);
}

/// The folders of this device that films lie in with [folders], each with whether
/// it is the app's own usual one, and not one that a person has chosen
/// (`sweepParts`).
Future<Map<String, bool>> filmFolders(
  DownloadFolders folders, {
  bool? isAndroid,
  Future<String> Function() ownFolder = androidOwnFolder,
}) async {
  final DownloadFolders(:chosen, :usual) = folders;
  final own = await newDownloadFolder(
    DownloadFolders(usual: usual),
    isAndroid: isAndroid,
    ownFolder: ownFolder,
  );
  String filmsIn(String folder) => p.join(folder, kDownloadsFolder);
  return {
    if (chosen != null) filmsIn(chosen): false,
    for (final folder in {?usual, ?own?.path}) filmsIn(folder): true,
  };
}

/// The system's one question for its leave, for all the folders that one order of
/// a person needs: the answer counts for each of them.
final class LeaveQuestion {
  Future<LeaveAnswer>? _answer;
}

/// Tries folders by writing into them, and asks for the system's leave where
/// that is what is missing.
class DownloadFolder {
  DownloadFolder({
    required this._leave,
    Duration? limit,
    this.heldUpPause = const Duration(milliseconds: 500),
    @visibleForTesting this._runInWorker = Isolate.run,
    @visibleForTesting this._attempt = tryFolder,
  }) : limit =
           limit ??
           // macOS shows its own question for Downloads and for a stick while
           // the first file is written, and the person has to read it.
           (Platform.isMacOS
               ? const Duration(minutes: 1)
               // A hard disk at a TV box that sleeps takes some seconds to turn.
               : const Duration(seconds: 15));

  final StorageLeave _leave;

  /// How long a drive may say nothing.
  final Duration limit;

  /// How long to wait before a folder is tried again in which somebody else
  /// holds the file.
  final Duration heldUpPause;

  final RunInWorker _runInWorker;

  /// Runs in the worker, so it is a top-level or static function.
  final DiskTrouble? Function(
    String folder, {
    required bool isUsual,
    required bool stays,
  })
  _attempt;

  /// The question that the person is being asked: whoever needs its answer
  /// meanwhile waits for the same one.
  Future<LeaveAnswer>? _asking;

  /// Makes [folder] ready for a download: with a `Skystream` in it that can be
  /// written.
  ///
  /// It is tried first, so nobody is asked for a leave that isn't needed. The
  /// usual folder ([isUsual]) is made when it isn't there. One that the person
  /// chose isn't: when it is missing, its drive is, and it must not become a
  /// folder on the system's own.
  ///
  /// Only for what a person has just asked for. An order that needs several
  /// folders gives the same [question] for each.
  Future<FolderAnswer> prepare(
    String folder, {
    required bool isUsual,
    LeaveQuestion? question,
  }) => _answer(folder, isUsual: isUsual, stays: true, question: question);

  /// Whether downloads could go into [folder], which the person is choosing.
  /// Nothing is left there.
  Future<FolderAnswer> tryOut(String folder) =>
      _answer(folder, isUsual: false, stays: false);

  Future<FolderAnswer> _answer(
    String folder, {
    required bool isUsual,
    required bool stays,
    LeaveQuestion? question,
  }) async {
    final trouble = await _tried(folder, isUsual: isUsual, stays: stays);
    if (trouble == null) return FolderAnswer.ready;
    if (trouble == DiskTrouble.noSpace) return FolderAnswer.full;
    // Without its leave Android says "not there" as often as "not allowed".
    if (!await _leave.canOpen(folder, isThere: trouble != DiskTrouble.gone)) {
      return _meaningOf(trouble);
    }
    // One that is given by now to this very question may be younger than the try.
    if (question?._answer == null && await _leave.isGiven()) {
      return _meaningOf(trouble);
    }
    final asking =
        question?._answer ??
        (_asking ??= _leave.ask().whenComplete(() => _asking = null));
    question?._answer = asking;
    switch (await asking) {
      case LeaveAnswer.refused:
        return FolderAnswer.notAllowed;
      case LeaveAnswer.cannotAsk:
        return _meaningOf(trouble);
      case LeaveAnswer.given:
        final still = await _tried(folder, isUsual: isUsual, stays: stays);
        return _meaningOf(still);
    }
  }

  FolderAnswer _meaningOf(DiskTrouble? trouble) => switch (trouble) {
    null => FolderAnswer.ready,
    DiskTrouble.noSpace => FolderAnswer.full,
    DiskTrouble.missing || DiskTrouble.gone => FolderAnswer.gone,
    DiskTrouble.refused when _leave.systemAsks => FolderAnswer.notAllowed,
    DiskTrouble.refused ||
    DiskTrouble.heldUp ||
    DiskTrouble.tooLarge ||
    DiskTrouble.other => FolderAnswer.unwritable,
  };

  /// Windows' virus scanner can hold a new file for a moment, which says nothing
  /// of the folder: then it is tried again.
  Future<DiskTrouble?> _tried(
    String folder, {
    required bool isUsual,
    required bool stays,
  }) async {
    final attempt = _attempt;
    for (var left = _heldUpMost; ; left--) {
      final trouble = await _runInWorker(
        () => attempt(folder, isUsual: isUsual, stays: stays),
      ).timeout(limit, onTimeout: () => DiskTrouble.gone);
      if (trouble != DiskTrouble.heldUp || left == 0) return trouble;
      await Future<void>.delayed(heldUpPause);
    }
  }

  static const int _heldUpMost = 6;
}

/// Writes a small file into the `Skystream` of [folder] and takes it away again,
/// and says what stood in the way, or null when nothing did. The folder itself is
/// made when it is the usual one, and the `Skystream` that this makes goes again
/// unless it [stays].
@visibleForTesting
DiskTrouble? tryFolder(
  String folder, {
  required bool isUsual,
  required bool stays,
}) {
  final films = Directory(p.join(folder, kDownloadsFolder));
  var isNew = false;
  try {
    if (!Directory(folder).existsSync()) {
      if (!isUsual) return DiskTrouble.gone;
      Directory(folder).createSync(recursive: true);
    }
    if (!films.existsSync()) {
      films.createSync();
      isNew = true;
    }
    if (!isNew) _dropTries(films);
    final file = File(
      p.join(films.path, '.try-$pid-${DateTime.now().microsecondsSinceEpoch}'),
    );
    try {
      // A full drive takes a new name, and only refuses what is in the file.
      file.writeAsBytesSync(const [1], flush: true);
    } finally {
      try {
        file.deleteSync();
      } on FileSystemException {
        // It was never made, or a virus scanner looks at it: one byte is left,
        // until the next time.
      }
    }
    return null;
  } on FileSystemException catch (error) {
    // Its text would show the path.
    return diskTroubleOf(
      error.osError?.errorCode,
      system: Platform.operatingSystem,
    );
  } finally {
    if (isNew && !stays) {
      try {
        films.deleteSync();
      } on FileSystemException {
        // Somebody has put something in it meanwhile.
      }
    }
  }
}

/// Takes away what a kill has left of earlier tries in [films].
void _dropTries(Directory films) {
  try {
    for (final entry in films.listSync(followLinks: false)) {
      if (entry is File && _tries.hasMatch(p.basename(entry.path))) {
        entry.deleteSync();
      }
    }
  } on FileSystemException {
    // They are in nobody's way, and the try itself says what is wrong here.
  }
}

final RegExp _tries = RegExp(r'^\.try-\d+-\d+$');

@Riverpod(keepAlive: true)
DownloadFolder downloadFolder(Ref ref) => DownloadFolder(
  leave: Platform.isAndroid
      ? AndroidStorageLeave()
      : NoStorageLeave(systemAsks: Platform.isMacOS),
);
