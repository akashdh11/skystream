import 'dart:io' show Directory, File, FileSystemException, Platform;
import 'dart:typed_data' show BytesBuilder, Uint8List;

import 'package:background_downloader/background_downloader.dart'
    show FileDownloader, PermissionStatus, PermissionType, SharedStorage;
import 'package:file_picker/file_picker.dart' show FilePicker;
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/downloads/download_folder.dart'
    show AndroidStorageLeave, LeaveAnswer, androidOwnFolder;
import 'package:skystream/common/downloads/download_places.dart'
    show kDownloadsFolder;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/storage/app_temp_directory.dart'
    show appTempDirectory;

part 'user_files.g.dart';

/// The person, or the device, doesn't let the app write files.
final class FilesNotAllowed implements Exception {
  /// Says so.
  const FilesNotAllowed();
}

/// The device has no window to choose a file in, as many a TV.
final class NoFileWindow implements Exception {
  /// Says so.
  const NoFileWindow();
}

/// The file that somebody chose is larger than what was asked for.
final class FileTooLarge implements Exception {
  /// Says so.
  const FileTooLarge();
}

/// A file that a TV has in the app's folder in Downloads.
typedef KeptFile = ({String name, String path, DateTime changedAt});

/// A person's own files: what the app writes where they say, and reads where
/// they point. Only a press of theirs leads here.
///
/// Each of these ends when it is done, and fails when it can't be.
abstract interface class UserFiles {
  /// Asks where to save [bytes], in a window called [title], with [name] to
  /// start from. It answers with the file's name, or with null when the person
  /// leaves it. A phone may have given it another name than it says here.
  Future<String?> save(
    String name,
    Uint8List bytes, {
    required String title,
    required String mimeType,
  });

  /// Writes [bytes] as [name] where a file manager finds them, and answers with
  /// that place. It is for a TV, which has no window to save from. It fails with
  /// [FilesNotAllowed] when it may not.
  Future<String> keep(String name, Uint8List bytes, {required String mimeType});

  /// Asks for a file, in a window called [title], and answers with what is in
  /// it, or with null when the person leaves it. It fails with [NoFileWindow]
  /// where there is none, and with [FileTooLarge] for one of more than [most]
  /// bytes.
  Future<Uint8List?> pick({required String title, required int most});

  /// The files whose names end in [ending] that stand where [keep] puts them,
  /// the newest first. Android may show the app only those that it has written
  /// itself since it was installed.
  Future<List<KeptFile>> kept(String ending);

  /// Asks the person whether the app may see every file, for [kept], and answers
  /// whether it may. Where the system has no such question, it may not.
  Future<bool> askToSeeAll();

  /// What is in [file]. It fails with [FileTooLarge] as [pick] does.
  Future<Uint8List> read(KeptFile file, {required int most});
}

/// The files of this device. A test gives its own.
@Riverpod(keepAlive: true)
UserFiles userFiles(Ref ref) => const SystemUserFiles();

/// The system's own ways.
final class SystemUserFiles implements UserFiles {
  /// Uses the app's plugins.
  const SystemUserFiles();

  @override
  Future<String?> save(
    String name,
    Uint8List bytes, {
    required String title,
    required String mimeType,
  }) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: title,
      fileName: name,
      bytes: bytes,
      mimeType: mimeType,
    );
    if (saved == null) return null;
    return saved.isScheme('file') ? p.basename(saved.toFilePath()) : name;
  }

  @override
  Future<String> keep(
    String name,
    Uint8List bytes, {
    required String mimeType,
  }) async {
    const shared = PermissionType.androidSharedStorage;
    final permissions = FileDownloader().permissions;
    // From Android 10 on it needs none, and says "granted".
    if (await permissions.status(shared) != PermissionStatus.granted &&
        await permissions.request(shared) != PermissionStatus.granted) {
      throw const FilesNotAllowed();
    }
    return _withFile(name, bytes, (file) async {
      final path = await FileDownloader().moveFileToSharedStorage(
        file.path,
        SharedStorage.downloads,
        directory: kDownloadsFolder,
        mimeType: mimeType,
      );
      if (path == null) {
        throw const FileSystemException('The file could not be moved');
      }
      // The system may have given it another name, when there is one like it.
      return 'Download/$kDownloadsFolder/${p.basename(path)}';
    });
  }

  @override
  Future<Uint8List?> pick({required String title, required int most}) async {
    try {
      final picked = await FilePicker.pickFile(dialogTitle: title);
      return picked == null
          ? null
          : await _atMost(most, picked.readAsByteStream());
    } on PlatformException catch (error) {
      // A second press, and the window of the first one still stands there.
      if (error.code == 'already_active') return null;
      throw const NoFileWindow();
    } on MissingPluginException {
      throw const NoFileWindow();
    } finally {
      await _dropCopies();
    }
  }

  /// A phone hands the app a copy of what was chosen, in the app's own
  /// temporary folder. Nobody needs it once it is read.
  static Future<void> _dropCopies() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await FilePicker.clearTemporaryFiles();
    } on Object catch (error) {
      talker.warning("A chosen file's copy stays (${error.runtimeType})");
    }
  }

  @override
  Future<List<KeptFile>> kept(String ending) async {
    final folder = Directory(
      p.join(await androidOwnFolder(), 'Download', kDownloadsFolder),
    );
    final files = <KeptFile>[];
    try {
      await for (final entry in folder.list(followLinks: false)) {
        if (entry is! File || !entry.path.endsWith(ending)) continue;
        files.add((
          name: p.basename(entry.path),
          path: entry.path,
          changedAt: await entry.lastModified(),
        ));
      }
    } on FileSystemException catch (error) {
      // There is no such folder, or the app may not look into it: what was found
      // until then is what there is.
      talker.info('No look into Downloads (${error.osError?.errorCode})');
    }
    return files..sort((a, b) => b.changedAt.compareTo(a.changedAt));
  }

  @override
  Future<bool> askToSeeAll() async =>
      Platform.isAndroid &&
      await AndroidStorageLeave().ask() == LeaveAnswer.given;

  @override
  Future<Uint8List> read(KeptFile file, {required int most}) =>
      _atMost(most, File(file.path).openRead());

  static Future<Uint8List> _atMost(int most, Stream<List<int>> chunks) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in chunks) {
      if (bytes.length + chunk.length > most) throw const FileTooLarge();
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  /// Gives [use] a file with [bytes] in it, called [name], which is gone
  /// afterwards.
  static Future<T> _withFile<T>(
    String name,
    Uint8List bytes,
    Future<T> Function(File file) use,
  ) async {
    final folder = await (await appTempDirectory()).createTemp('user-file-');
    try {
      final file = File(p.join(folder.path, name));
      await file.writeAsBytes(bytes, flush: true);
      return await use(file);
    } finally {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException catch (error) {
        talker.warning(
          "A file's copy couldn't be deleted (${error.runtimeType})",
        );
      }
    }
  }
}
