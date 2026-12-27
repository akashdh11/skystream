/// Where the player keeps the subtitle files that it writes itself.
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/storage/app_temp_directory.dart';

/// One player's folder, gone with the player.
abstract interface class SubtitleFolder {
  /// Writes [text] into a new file, or [over] one it has written before, and
  /// gives its address.
  Future<Uri> write(String text, {Uri? over});

  Future<void> delete();
}

/// Makes a player's folder. A provider so a test needs no disk.
final subtitleFolderProvider = Provider<SubtitleFolder Function()>(
  (ref) => _TempSubtitleFolder.new,
);

class _TempSubtitleFolder implements SubtitleFolder {
  Future<Directory>? _folder;
  int _files = 0;

  @override
  Future<Uri> write(String text, {Uri? over}) async {
    final folder = await (_folder ??= _make());
    final file = over == null
        ? File(p.join(folder.path, '${++_files}.vtt'))
        : File.fromUri(over);
    await file.writeAsString(text);
    return file.uri;
  }

  static Future<Directory> _make() async =>
      (await appTempDirectory()).createTemp('subtitles-');

  @override
  Future<void> delete() async {
    final folder = _folder;
    _folder = null;
    if (folder == null) return;
    try {
      await (await folder).delete(recursive: true);
    } on FileSystemException {
      // It lies in the app's temporary files, which Clear cache empties.
    }
  }
}
