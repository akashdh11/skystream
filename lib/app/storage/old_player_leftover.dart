import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory, getLibraryDirectory;

/// What the player of v2 left in the app's own data, where nothing reads it any
/// more (plan 7A, Task 8): its home on Android, and its settings on iOS and
/// macOS.
///
/// **On a Mac it lies among the person's own files,** in a folder named for this
/// app. The real VLC app keeps its settings two folders away. So the path is
/// built from this app's id and never looked for, and nothing goes but what bears
/// exactly this name and is of the kind the player made: a link stays, and so
/// does what lies behind a folder that is one.
///
/// v2 makes it again when somebody goes back to it.
final class OldPlayerLeftover {
  const OldPlayerLeftover._(this.entry);

  /// The leftover of an app on [platform]: [support] is its support folder,
  /// [library] the person's or the app's `Library`, and [id] the app's. Null
  /// where the player left nothing, and without an id to find it by.
  static OldPlayerLeftover? on(
    TargetPlatform platform, {
    String? support,
    String? library,
    String id = '',
  }) => switch (platform) {
    TargetPlatform.android when support != null => OldPlayerLeftover._(
      Directory(p.join(p.dirname(support), 'app_vlc')),
    ),
    TargetPlatform.iOS || TargetPlatform.macOS
        when library != null && RegExp(r'^[\w-]+(\.[\w-]+)+$').hasMatch(id) =>
      OldPlayerLeftover._(File(p.join(library, 'Preferences', id, 'vlcrc'))),
    _ => null,
  };

  /// That of this device.
  static Future<OldPlayerLeftover?> ofThisDevice(
    TargetPlatform platform,
  ) async => switch (platform) {
    TargetPlatform.android => on(
      platform,
      support: (await getApplicationSupportDirectory()).path,
    ),
    TargetPlatform.iOS || TargetPlatform.macOS => on(
      platform,
      library: (await getLibraryDirectory()).path,
      id: (await PackageInfo.fromPlatform()).packageName,
    ),
    _ => null,
  };

  /// The folder or the file.
  final FileSystemEntity entry;

  /// Deletes it, off this isolate as `dart:io` does. One look is all it takes
  /// where it isn't there. It fails when it can't be deleted.
  Future<void> delete() async {
    final kind = switch (entry) {
      Directory() => FileSystemEntityType.directory,
      _ => FileSystemEntityType.file,
    };
    if (await FileSystemEntity.type(entry.path, followLinks: false) != kind) {
      return;
    }
    // On a Mac the file's folder bears this app's id. Made a link by hand, it
    // may lead to another app's settings.
    if (kind == FileSystemEntityType.file &&
        await FileSystemEntity.isLink(p.dirname(entry.path))) {
      return;
    }
    await entry.delete(recursive: entry is Directory);
  }
}
