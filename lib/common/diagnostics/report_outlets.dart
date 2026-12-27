import 'dart:convert' show utf8;
import 'dart:io' show Directory, File, FileSystemException;
import 'dart:ui' show Rect;

import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart' show ShareParams, SharePlus, XFile;
import 'package:skystream/common/files/user_files.dart'
    show FilesNotAllowed, SystemUserFiles, UserFiles;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/storage/app_temp_directory.dart'
    show appTempDirectory;

part 'report_outlets.g.dart';

/// The ways a report leaves the app. Only a press of a person's leads here.
///
/// Each ends when it is done, and fails when it can't be.
abstract interface class ReportOutlets {
  /// Hands [text] to the system's sheet, as a file called [name]. A sheet that
  /// hangs on something, as an iPad's does, hangs on [from], in the window.
  Future<void> share(String name, String text, {required Rect? from});

  /// Asks where to save [text], in a window called [title], with [name] to start
  /// from. It answers with the file's name, or with null when the person leaves
  /// it.
  Future<String?> save(String name, String text, {required String title});

  /// Writes [text] as [name] where a file manager finds it, and answers with
  /// that place. It is for a TV, which has nothing to share with and no window
  /// to save from. It fails with [FilesNotAllowed] when it may not.
  Future<String> keep(String name, String text);
}

/// The ways out of this device. A test gives its own.
@Riverpod(keepAlive: true)
ReportOutlets reportOutlets(Ref ref) => const SystemReportOutlets();

/// The system's own ways.
final class SystemReportOutlets implements ReportOutlets {
  /// Uses the app's plugins.
  const SystemReportOutlets();

  static const UserFiles _files = SystemUserFiles();

  static const String _mimeType = 'text/plain';

  /// Where the file of the last share lies, in the temporary folder.
  static const String _shared = 'shared-report';

  /// The file stays until the next share, or "Clear cache" in a later run.
  /// An iPhone answers as soon as a person leaves the first app they chose, and
  /// the sheet is still open then, for a second one that needs the file. On
  /// Android the plugin keeps a copy of its own for just as long.
  @override
  Future<void> share(String name, String text, {required Rect? from}) async {
    final folder = Directory(p.join((await appTempDirectory()).path, _shared));
    if (await folder.exists()) await _delete(folder);
    try {
      await folder.create();
      final file = File(p.join(folder.path, name));
      await file.writeAsString(text, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: _mimeType)],
          sharePositionOrigin: from,
        ),
      );
    } on Object {
      if (await folder.exists()) await _delete(folder);
      rethrow;
    }
  }

  @override
  Future<String?> save(String name, String text, {required String title}) =>
      _files.save(name, utf8.encode(text), title: title, mimeType: _mimeType);

  @override
  Future<String> keep(String name, String text) =>
      _files.keep(name, utf8.encode(text), mimeType: _mimeType);

  static Future<void> _delete(Directory folder) async {
    try {
      await folder.delete(recursive: true);
    } on FileSystemException catch (error) {
      talker.warning(
        "A report's file couldn't be deleted (${error.runtimeType})",
      );
    }
  }
}
