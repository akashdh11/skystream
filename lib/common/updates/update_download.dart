import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:open_file/open_file.dart' show OpenFile, ResultType;
import 'package:path_provider/path_provider.dart'
    show getApplicationCacheDirectory, getApplicationDocumentsDirectory;
import 'package:permission_handler/permission_handler.dart'
    show FuturePermissionStatusGetters, Permission, PermissionActions;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/updates/app_update.dart' show ownVersion;
import 'package:skystream/common/riverpod/never_retry.dart' show neverRetry;
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/update_file.dart' show UpdateTarget;
import 'package:skystream/common/updates/update_folder.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'update_download.g.dart';

/// How far the file of a newer version is, on a device where the app fetches it
/// itself (plan 6F, ruling R16).
@immutable
sealed class UpdateFile {
  const UpdateFile();
}

/// There is none, and none is on its way.
final class NoUpdateFile extends UpdateFile {
  const NoUpdateFile();

  @override
  bool operator ==(Object other) => other is NoUpdateFile;

  @override
  int get hashCode => 0;
}

/// It is on its way.
final class UpdateFileComing extends UpdateFile {
  const UpdateFileComing(this.tag, this.percent);

  final String tag;

  /// 0 to 100, or null while nobody knows how large it is.
  final int? percent;

  @override
  bool operator ==(Object other) =>
      other is UpdateFileComing && other.tag == tag && other.percent == percent;

  @override
  int get hashCode => Object.hash(tag, percent);
}

/// It is there, whole, and can be installed.
final class UpdateFileReady extends UpdateFile {
  const UpdateFileReady(this.tag, this.file);

  final String tag;
  final File file;
}

/// It didn't come.
final class UpdateFileFailed extends UpdateFile {
  const UpdateFileFailed(this.tag, this.why, {this.size});

  final String tag;
  final UpdateFileProblem why;

  /// How many bytes the release's file has, when it is known.
  final int? size;
}

/// Why a file didn't come. Each has its sentence.
enum UpdateFileProblem {
  /// GitHub couldn't be reached.
  noNetwork,

  /// It broke off on its way, or GitHub had no such file.
  stopped,

  /// It came, and isn't what the release says it is.
  damaged,

  /// The device has no room for it.
  noRoom,
}

/// What came of handing the file to the system.
enum InstallAnswer {
  /// The system's installer is open.
  begun,

  /// The person doesn't let the app install others, which Android asks once.
  notAllowed,

  /// The system has cleared the file away since.
  gone,

  /// The system has nothing to install it with.
  refused,
}

/// Whether the app fetches and installs a newer version itself: on Android.
/// Elsewhere the browser gets the file.
@Riverpod(keepAlive: true)
bool appFetchesUpdates(Ref ref) => Platform.isAndroid;

/// What this copy of the app runs on, for the choice of a release's file.
@Riverpod(keepAlive: true, retry: neverRetry)
Future<UpdateTarget> updateTarget(Ref ref) => UpdateTarget.ofThisDevice();

/// Where the file of a newer version is kept.
@Riverpod(keepAlive: true)
UpdateFolder updateFolder(Ref ref) => UpdateFolder(
  getApplicationCacheDirectory,
  leftByV2: Platform.isAndroid ? getApplicationDocumentsDirectory : null,
);

/// Hands a file to the system's installer.
@Riverpod(keepAlive: true)
Future<InstallAnswer> Function(File file) updateInstaller(Ref ref) =>
    _installOnAndroid;

Future<InstallAnswer> _installOnAndroid(File file) async {
  // A page of the system's settings, the first time. From Android 11 on the
  // system may end the app as the person says yes there: the file is known again
  // at the next start.
  if (!await Permission.requestInstallPackages.request().isGranted) {
    return InstallAnswer.notAllowed;
  }
  final opened = await OpenFile.open(
    file.path,
    type: 'application/vnd.android.package-archive',
  );
  return opened.type == ResultType.done
      ? InstallAnswer.begun
      : InstallAnswer.refused;
}

/// The file of the newer version: fetched when a person asks for it, checked
/// before anything is installed, and known again after a start.
///
/// Nobody has to look for it to go on: a dialog that is closed doesn't end it.
@Riverpod(keepAlive: true)
class UpdateDownload extends _$UpdateDownload {
  Future<void>? _running;

  /// The look for what an earlier run left. A download waits for it, or that
  /// would take its part for an old one.
  late Future<void> _looked;

  /// The end of that look.
  @visibleForTesting
  Future<void> whenLooked() => _looked;

  @override
  UpdateFile build() {
    final folder = ref.watch(updateFolderProvider);
    folder.onCleared = () {
      if (state is UpdateFileReady) state = const NoUpdateFile();
    };
    final gone = CancelToken();
    ref.onDispose(() {
      folder.onCleared = null;
      gone.cancel();
    });
    _gone = gone;
    _running = null;
    _looked = _find(folder);
    return const NoUpdateFile();
  }

  late CancelToken _gone;

  /// How long it waits after a break before it asks for the rest. It gives up
  /// when so many tries in a row brought nothing more: after half a minute, as
  /// long as a walk from one Wi-Fi to the next takes.
  @visibleForTesting
  List<Duration> pauses = const [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
  ];

  Future<void> _find(UpdateFolder folder) async {
    try {
      final own = await ownVersion(ref);
      if (own == null) return;
      final found = await folder.find(own);
      if (found == null || !ref.mounted) return;
      state = UpdateFileReady(found.tag, found.file);
    } on Object catch (error) {
      talker.warning('Update file: not looked for (${error.runtimeType})');
    }
  }

  /// Fetches [file] of the release [tag], unless it is there or on its way. It
  /// never fails: how it ended is in the state.
  Future<void> fetch(String tag, ReleaseFile file) =>
      _running ??= _fetch(tag, file).whenComplete(() => _running = null);

  Future<void> _fetch(String tag, ReleaseFile file) async {
    await _looked;
    if (!ref.mounted) return;
    if (state case UpdateFileReady(tag: final have) when have == tag) return;
    final folder = ref.read(updateFolderProvider);
    final gone = _gone;
    folder.isInUse = true;
    state = UpdateFileComing(tag, 0);
    UpdateFileProblem? problem;
    try {
      final part = await folder.newPart();
      await _load(file, part, gone, (percent) {
        final next = UpdateFileComing(tag, percent);
        if (state != next) state = next;
      });
      if (gone.isCancelled) return;
      if (await isWholeFile(part.path, size: file.size, sum: file.sha256)) {
        final kept = await folder.keep(part, tag);
        if (!gone.isCancelled) state = UpdateFileReady(tag, kept);
        return;
      }
      problem = UpdateFileProblem.damaged;
    } on Object catch (error) {
      if (gone.isCancelled) return;
      problem = _problemOf(error);
      talker.info('Update file: ${problem.name} (${_nameOf(error)})');
    } finally {
      folder.isInUse = false;
    }
    // Its part is of no use, and may be what filled the device. It goes before
    // the fault is told, so that a press on Retry finds this run over.
    await folder.clear().then((_) {}, onError: (Object _) {});
    if (gone.isCancelled) return;
    state = UpdateFileFailed(tag, problem, size: file.size);
  }

  /// Loads [file] into [part]. After a break it asks for the rest, so that a
  /// weak network doesn't have to bring the whole file in one go.
  Future<void> _load(
    ReleaseFile file,
    File part,
    CancelToken gone,
    void Function(int? percent) onPercent,
  ) async {
    var have = 0;
    var most = 0;
    var tries = 0;
    while (true) {
      try {
        await ref
            .read(skyDioProvider)
            .downloadUri(
              file.address,
              (Headers headers) {
                // A server that knows no parts sends all of it again.
                final range = headers.value(HttpHeaders.contentRangeHeader);
                if (have > 0 && !(range?.startsWith('bytes $have-') ?? false)) {
                  part.writeAsBytesSync(const []);
                  have = 0;
                }
                return part.path;
              },
              cancelToken: gone,
              deleteOnError: false,
              fileAccessMode: FileAccessMode.append,
              options: Options(
                // It lasts for minutes; only a silence ends it.
                receiveTimeout: const Duration(seconds: 30),
                headers: {
                  if (have > 0) HttpHeaders.rangeHeader: 'bytes=$have-',
                },
              ),
              onReceiveProgress: (received, total) {
                if (gone.isCancelled) return;
                final size = file.size ?? (total > 0 ? have + total : null);
                onPercent(
                  size == null
                      ? null
                      : ((have + received) * 100 ~/ size).clamp(0, 100),
                );
              },
            );
        return;
      } on DioException catch (error) {
        if (gone.isCancelled || !_isBreak(error)) rethrow;
        final now = await part.exists() ? await part.length() : 0;
        if (now == 0) rethrow;
        // A server that begins again each time may never get further.
        if (now > most) {
          most = now;
          tries = 0;
        }
        have = now;
        // Everything is there, and only the end of the answer wasn't.
        if (have == file.size) return;
        if (tries == pauses.length) rethrow;
        talker.info('Update file: goes on at $have (${_nameOf(error)})');
        await Future<void>.delayed(pauses[tries++]);
        if (gone.isCancelled) rethrow;
      }
    }
  }

  /// Whether the way to GitHub broke off, and not the device or GitHub itself
  /// said no.
  static bool _isBreak(DioException error) => switch (error.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => true,
    DioExceptionType.badResponse => (error.response?.statusCode ?? 0) >= 500,
    DioExceptionType.unknown =>
      error.error is IOException && error.error is! FileSystemException,
    _ => false,
  };

  /// Hands the file of the release [tag] to the system's installer. When the
  /// system has cleared it away since, it can be fetched again.
  Future<InstallAnswer> install(String tag) async {
    final ready = state;
    if (ready is! UpdateFileReady || ready.tag != tag) {
      return InstallAnswer.gone;
    }
    if (!await ready.file.exists()) {
      if (ref.mounted && identical(state, ready)) state = const NoUpdateFile();
      return InstallAnswer.gone;
    }
    try {
      return await ref.read(updateInstallerProvider)(ready.file);
    } on Object catch (error) {
      talker.warning('Update file: not installed (${error.runtimeType})');
      return InstallAnswer.refused;
    }
  }

  static UpdateFileProblem _problemOf(Object error) => switch (error) {
    DioException(:final FileSystemException error) => _problemOf(error),
    // ENOSPC, and EDQUOT when the app has used up its own share.
    FileSystemException(osError: OSError(errorCode: 28 || 122)) =>
      UpdateFileProblem.noRoom,
    DioException(
      type: DioExceptionType.connectionError ||
          DioExceptionType.connectionTimeout,
    ) =>
      UpdateFileProblem.noNetwork,
    _ => UpdateFileProblem.stopped,
  };

  static Object _nameOf(Object error) =>
      error is DioException ? error.type.name : error.runtimeType;
}
