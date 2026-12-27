/// What iOS says of downloads, heard from the start of the app on (plan 5B, R3
/// and R21).
///
/// iOS starts the app in the background when a film has come or was cut off, and
/// nobody opens Library then. The package waits for an answer to each thing that
/// it tells, so without this it moves no later film to its place, and writes no
/// part down.
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/free_space.dart' show storageChannel;
import 'package:skystream/common/downloads/package_downloader.dart'
    show KeptParts, hearDownloadsOnIos;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Has iOS leave the [folder] out of every backup. Its notes hold links and
/// cookies, and they say that something was downloaded on this very phone
/// (`ExecutorMaker.hasFolder`). It never throws.
Future<void> keepFromBackupOnIos(String folder) async {
  try {
    await storageChannel.invokeMethod<Object?>('keepFromBackup', folder);
  } on Object catch (error) {
    talker.warning(
      'Downloads: a backup can take the notes along (${error.runtimeType})',
    );
  }
}

/// Has no backup take the folder of notes at [path] along. iOS marks only what is
/// there, so this [makes] it, before anything is written into it.
Future<void> keepNotesFromBackup(
  String path, {
  required bool makes,
  required Future<void> Function(String folder) keep,
}) async {
  final folder = Directory(path);
  try {
    if (makes) await folder.create(recursive: true);
    if (await folder.exists()) await keep(path);
  } on FileSystemException catch (error) {
    talker.warning(
      'Downloads: a folder of notes is not there (${error.runtimeType})',
    );
  }
}

/// The same for the package's folders below [support]. Those that only v2 has
/// written into are never made.
Future<void> keepNotesOfPackageFromBackup(
  Directory support, {
  required bool makes,
  required Future<void> Function(String folder) keep,
}) async {
  for (final name in KeptParts.folders) {
    await keepNotesFromBackup(
      p.join(support.path, name),
      makes: makes,
      keep: keep,
    );
  }
  for (final name in KeptParts.foldersOfV2) {
    await keepNotesFromBackup(
      p.join(support.path, name),
      makes: false,
      keep: keep,
    );
  }
}

/// Hears iOS's downloads, and does nothing else: it opens no database, reads no
/// row, starts no download and asks for no permission. What it hears waits for
/// whoever downloads (`IosDownloads`), or for the next start of the app
/// (`PackageNews`).
final class IosEar {
  IosEar({
    required this._support,
    this._keepFromBackup = keepFromBackupOnIos,
    this._hear = hearDownloadsOnIos,
    this._marksWithin = const Duration(seconds: 2),
  });

  final Directory _support;
  final Future<void> Function(String folder) _keepFromBackup;
  final void Function(Directory support) _hear;

  /// How long the folders' marks are waited for. Flutter keeps the package's
  /// first message meanwhile, and the package sends no second one.
  final Duration _marksWithin;

  /// Begins. It never throws, and nobody has to wait for it. After the app's own
  /// Restart it changes nothing: the ear is the process's.
  Future<void> listen() async {
    try {
      await keepNotesOfPackageFromBackup(
        _support,
        makes: true,
        keep: _keepFromBackup,
      ).timeout(_marksWithin, onTimeout: () {});
      _hear(_support);
    } on Object catch (error) {
      // Its type alone: the text could hold a link.
      talker.warning(
        'Downloads: iOS is not heard at the start (${error.runtimeType})',
      );
    }
  }
}
