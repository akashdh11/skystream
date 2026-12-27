import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_cache.dart';

/// Pieces of films that v2.9.1 left behind: the folder `loader` in the app's
/// cache folder. In its `store` lie a folder for each run and a lock file beside
/// it.
/// Nothing writes there now, and nothing else deletes it.
///
/// - **The folder is the mark.** While it is there, each call tries again. When
///   it isn't, nothing is done, and no flag says so.
/// - **Only what has that name.** What lies beside it is others'. A link is
///   deleted as a link, and nothing is looked for behind it.
/// - **What can't go stays.** On Windows a program of v2.9.1 that still runs
///   holds its lock file. The rest goes, [clear] says so with an error that
///   names no path, and the next start tries again.
///
/// The files are read and deleted on a worker isolate, which is started only
/// when there are some.
final class EarlierLoaderFiles implements AppCache {
  /// The files in the cache folder that [cacheFolder] gives.
  const EarlierLoaderFiles({
    Future<Directory> Function() cacheFolder = getApplicationCacheDirectory,
  }) : _cacheFolder = cacheFolder;

  final Future<Directory> Function() _cacheFolder;

  @override
  String get id => 'earlier-loader-files';

  @override
  Future<int> bytes() async {
    final folder = await _folder();
    return folder == null ? 0 : _bytesOnWorker(folder);
  }

  @override
  Future<void> clear() async {
    final folder = await _folder();
    if (folder == null) return;
    final left = await _deleteOnWorker(folder);
    if (left > 0) {
      throw FileSystemException('$left could not be deleted');
    }
  }

  /// Where they lie, or null when nothing is there.
  Future<String?> _folder() async {
    final path = p.join((await _cacheFolder()).path, 'loader');
    final type = await FileSystemEntity.type(path, followLinks: false);
    return type == FileSystemEntityType.notFound ? null : path;
  }
}

// Both are top-level, so that the closure each sends to its worker holds the
// path and nothing else.

Future<int> _bytesOnWorker(String path) =>
    Isolate.run(() => _bytesOf(_entryAt(path)), debugName: 'loader-files-size');

/// Gives how many files and folders couldn't be deleted. One that is still
/// there only because of what is in it doesn't count.
Future<int> _deleteOnWorker(String path) =>
    Isolate.run(() => _delete(_entryAt(path)), debugName: 'loader-files-clear');

FileSystemEntity _entryAt(String path) =>
    switch (FileSystemEntity.typeSync(path, followLinks: false)) {
      FileSystemEntityType.directory => Directory(path),
      FileSystemEntityType.link => Link(path),
      _ => File(path),
    };

/// What is in [folder], or nothing when it can't be read.
List<FileSystemEntity> _entriesOf(Directory folder) {
  try {
    return folder.listSync(followLinks: false);
  } on FileSystemException {
    return const [];
  }
}

int _bytesOf(FileSystemEntity entry) {
  switch (entry) {
    case Directory():
      var bytes = 0;
      for (final inside in _entriesOf(entry)) {
        bytes += _bytesOf(inside);
      }
      return bytes;
    case File():
      final stat = entry.statSync();
      return stat.type == FileSystemEntityType.file ? stat.size : 0;
    default:
      return 0;
  }
}

/// Deletes one after the other, the files before the folder they are in:
/// `deleteSync(recursive: true)` would stop at the first that can't go.
int _delete(FileSystemEntity entry) {
  if (entry is Directory) {
    var left = 0;
    for (final inside in _entriesOf(entry)) {
      left += _delete(inside);
    }
    if (left > 0) return left;
  }
  try {
    entry.deleteSync();
  } on FileSystemException {
    final type = FileSystemEntity.typeSync(entry.path, followLinks: false);
    if (type != FileSystemEntityType.notFound) return 1;
  }
  return 0;
}
