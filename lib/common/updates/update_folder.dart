import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show Digest, sha256;
import 'package:path/path.dart' as p;
import 'package:version/version.dart';

import 'package:skystream/common/updates/release.dart' show versionOfTag;

/// Where the app keeps the file of a newer version until the system's installer
/// has it (plan 6F, ruling R16): a folder of its own in the app's cache folder,
/// which no backup takes along and the system may empty.
///
/// It holds one file at most, under a name of ours, with a note beside it that
/// says which release it is. A download on its way has a third name, and is
/// neither.
final class UpdateFolder {
  /// [leftByV2] is where v2 put its files and never deleted one, or null where
  /// it had none. On a desktop that folder is the person's own Documents.
  UpdateFolder(this._cacheFolder, {Future<Directory> Function()? leftByV2})
    : _leftByV2 = leftByV2;

  final Future<Directory> Function() _cacheFolder;
  final Future<Directory> Function()? _leftByV2;

  /// The folder's name in the app's cache folder.
  static const String name = 'update';
  static const String _file = 'update.apk';
  static const String _part = 'update.part';
  static const String _note = 'update.json';

  static final RegExp _v2File = RegExp(
    r'^skystream-android-.*\.apk$',
    caseSensitive: false,
  );

  /// Whether a download writes into it. Until that has ended nothing is deleted.
  bool isInUse = false;

  /// Called when [clear] has emptied it.
  void Function()? onCleared;

  Future<Directory> _folder() async =>
      Directory(p.join((await _cacheFolder()).path, name));

  /// What a download writes to, alone in the folder.
  Future<File> newPart() async {
    final folder = await _folder();
    await _delete(folder);
    await folder.create(recursive: true);
    return File(p.join(folder.path, _part));
  }

  /// Keeps [part], which has come whole, as the file of the release [tag].
  Future<File> keep(File part, String tag) async {
    final folder = part.parent.path;
    final size = await part.length();
    final file = await part.rename(p.join(folder, _file));
    // Last: a file without its note is none, so one that breaks off here is
    // only fetched again.
    await File(p.join(folder, _note))
        .writeAsString(jsonEncode({'tag': tag, 'size': size}), flush: true);
    return file;
  }

  /// The file an earlier run left, with its release's tag, if it is there as it
  /// was kept and newer than [own], the version that runs. Anything else goes: a
  /// part, a file that has been installed since, v2's.
  Future<({String tag, File file})?> find(Version own) async {
    await _deleteV2Files();
    final folder = await _folder();
    if (!await folder.exists()) return null;
    final file = File(p.join(folder.path, _file));
    try {
      final note = File(p.join(folder.path, _note));
      if (jsonDecode(await note.readAsString()) case {
        'tag': final String tag,
        'size': final int size,
      }) {
        final version = versionOfTag(tag);
        if (version != null && version > own && await file.length() == size) {
          return (tag: tag, file: file);
        }
      }
    } on FormatException {
      // The note is cut off.
    } on FileSystemException {
      // One of the two isn't there.
    }
    if (!isInUse) await _delete(folder);
    return null;
  }

  Future<void> _deleteV2Files() async {
    final folder = await _leftByV2?.call();
    if (folder == null || !await folder.exists()) return;
    await for (final entry in folder.list(followLinks: false)) {
      if (entry is File && _v2File.hasMatch(p.basename(entry.path))) {
        await entry.delete();
      }
    }
  }

  /// How many bytes it holds.
  Future<int> totalBytes() async {
    var bytes = 0;
    try {
      await for (final entry in (await _folder()).list(followLinks: false)) {
        if (entry is File) bytes += await entry.length();
      }
    } on PathNotFoundException {
      // Nothing was ever fetched, or it went while this counted.
    }
    return bytes;
  }

  /// Empties it, unless a download writes into it.
  Future<void> clear() async {
    if (isInUse) return;
    await _delete(await _folder());
    onCleared?.call();
  }

  static Future<void> _delete(Directory folder) async {
    try {
      await folder.delete(recursive: true);
    } on PathNotFoundException {
      // There was none.
    }
  }
}

/// Whether the file at [path] has [size] bytes and the SHA-256 [sum], each as
/// far as the release tells it. It is read on a worker: a weak device takes
/// seconds for a file of this size.
///
/// A function of its own, so that the worker's closure holds these three and
/// nothing of the caller's.
Future<bool> isWholeFile(String path, {int? size, String? sum}) =>
    Isolate.run(() {
      final file = File(path).openSync();
      try {
        if (size != null && file.lengthSync() != size) return false;
        if (sum == null) return true;
        final found = <Digest>[];
        final hash = sha256.startChunkedConversion(
          ChunkedConversionSink.withCallback(found.addAll),
        );
        final piece = Uint8List(1 << 16);
        while (true) {
          final read = file.readIntoSync(piece);
          if (read == 0) break;
          hash.addSlice(piece, 0, read, false);
        }
        hash.close();
        return '${found.single}' == sum;
      } finally {
        file.closeSync();
      }
    }, debugName: 'update-sum');
