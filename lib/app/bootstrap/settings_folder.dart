import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'settings_folder.g.dart';

/// Completes once nobody but its owner can read the folder that holds the
/// app's settings, or once that turned out not to work. It never fails.
///
/// The settings hold a plain copy of each secret that the secure store refused
/// (`AppSecrets`), so no other user of the computer may read them.
///
/// - **Linux:** they are `skystream_preferences.json` in the app's support
///   folder, where the settings' plugin puts it (shared_preferences_linux asks
///   path_provider_linux for the same folder as start-up does), and v2's
///   `shared_preferences.json` lies beside it. The plugin makes the folder with
///   the system's default mode, which often lets everybody read it. So this
///   looks at the mode, and sets it when it has to: once in an install's life.
/// - **macOS:** they are the user's defaults, a file in `~/Library/Preferences`.
///   That folder is the system's and every program's. The system makes it
///   readable by its owner only (0700), and writes the file 0600, so there is
///   nothing to set.
/// - **Windows, Android and iOS** keep them in the user's profile or the app's
///   own sandbox, which others can't read.
///
/// `AppStartup` starts it after the first frame. Only an import of v2's data
/// waits for it, since it writes plain copies.
@Riverpod(keepAlive: true)
Future<void> settingsFolderPrivate(Ref ref) async {
  if (defaultTargetPlatform != TargetPlatform.linux) return;
  await keepFolderPrivate(ref.watch(appSupportDirectoryProvider));
}

/// The mode of a folder that only its owner can enter, list and change: 0700.
const int _ownerOnly = 7 << 6;

/// Makes [folder] its owner's alone (0700), unless it is already, which starts
/// no process.
///
/// A folder that isn't there or can't be changed is a warning, by the kind of
/// the failure: the app works all the same. A file system without modes can
/// also say yes and change nothing, so the mode is looked at again.
///
/// [run] starts `chmod`; a test gives its own.
Future<void> keepFolderPrivate(
  Directory folder, {
  Future<ProcessResult> Function(String executable, List<String> arguments)
      run =
      Process.run,
}) async {
  try {
    if (await _isPrivate(folder)) return;
    final changed = await run('chmod', ['700', folder.path]);
    if (changed.exitCode != 0) {
      throw ProcessException('chmod', const [], '', changed.exitCode);
    }
    if (!await _isPrivate(folder)) {
      throw const FileSystemException('The mode is as it was');
    }
  } on Object catch (error) {
    talker.warning(
      'Start-up: the settings folder is not private '
      '(${error.runtimeType})',
    );
  }
}

/// Whether only the owner of [folder] can use it. It fails when there is no
/// such folder.
Future<bool> _isPrivate(Directory folder) async {
  final stat = await folder.stat();
  if (stat.type == FileSystemEntityType.notFound) {
    throw const FileSystemException('No such folder');
  }
  return stat.mode & 0x1FF == _ownerOnly;
}
