import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:clock/clock.dart';
import 'package:path/path.dart' as p;

import 'app_cache.dart';

/// What earlier runs of the app left in its temporary folder: the subtitles the
/// player downloaded, those it wrote itself when the app ended before the film,
/// v2's plugins on their way to being installed, the report that was shared last,
/// and a backup that the app ended over. Nothing else deletes them, so they pile
/// up, and they name titles.
///
/// - **By name.** Only files and folders called as the app calls them, at the top
///   of the folder: on a phone the folder is the app's whole cache folder, which
///   others keep their files in.
/// - **Of earlier runs.** The player may still read a subtitle of this one, so
///   what was changed since [startedAt] stays, and a folder with something in it
///   that was. A new object is made with each start and each restart of the app,
///   before anything can be downloaded.
///
/// The folder is read and the files are deleted on a worker isolate.
final class EarlierTempFiles implements AppCache {
  /// The files in the folder that [folder] gives. [startedAt] is now unless a
  /// test says otherwise.
  EarlierTempFiles({
    required Future<Directory> Function() folder,
    DateTime? startedAt,
  }) : _folder = folder,
       startedAt = startedAt ?? clock.now();

  final Future<Directory> Function() _folder;

  /// When this run began: what was changed since then is this run's.
  final DateTime startedAt;

  @override
  String get id => 'earlier-temp-files';

  @override
  Future<int> bytes() async =>
      _bytesOnWorker((await _folder()).path, startedAt);

  @override
  Future<void> clear() async {
    final folder = (await _folder()).path;
    final left = await _deleteOnWorker(folder, startedAt);
    if (left > 0) {
      throw FileSystemException('$left files could not be deleted', folder);
    }
  }
}

/// `temp_sub_<ms>`, with or without `.srt`, and `sub_<ms>_<name>`
/// (`subtitle_search_provider.dart`), and v2's `temp_<ms>.sky`.
final RegExp _ownNames = RegExp(r'^(?:temp_sub_\d+|sub_\d+_|temp_\d+\.sky$)');

/// The player's own subtitles (`subtitle_folder.dart`), the shared report
/// (`report_outlets.dart`), the copy of it that share_plus makes on Android, and
/// a person's file that was being saved as the app ended (`user_files.dart`).
final RegExp _ownFolders = RegExp(
  r'^(?:subtitles-.+|shared-report|share_plus|user-file-.+)$',
);

// Both are top-level, so that the closure each sends to its worker holds the
// path and the time and nothing else.

Future<int> _bytesOnWorker(String folder, DateTime before) => Isolate.run(() {
  var all = 0;
  for (final (_, bytes) in _entriesOf(folder, before)) {
    all += bytes;
  }
  return all;
}, debugName: 'temp-files-size');

/// Gives how many of them are still there.
Future<int> _deleteOnWorker(String folder, DateTime before) => Isolate.run(() {
  var left = 0;
  for (final (entry, _) in _entriesOf(folder, before)) {
    try {
      entry.deleteSync(recursive: entry is Directory);
    } on FileSystemException {
      if (entry.existsSync()) left++;
    }
  }
  return left;
}, debugName: 'temp-files-clear');

/// The app's own files and folders at the top of [folder] that were changed
/// before [before], with their sizes. A folder that is not there has none.
List<(FileSystemEntity, int)> _entriesOf(String folder, DateTime before) {
  final List<FileSystemEntity> entries;
  try {
    entries = Directory(folder).listSync(followLinks: false);
  } on PathNotFoundException {
    return const [];
  }
  return [
    for (final entry in entries)
      if (p.basename(entry.path) case final name)
        if (entry is File && _ownNames.hasMatch(name) ||
            entry is Directory && _ownFolders.hasMatch(name))
          if (_sizeOfEarlier(entry, before) case final bytes?) (entry, bytes),
  ];
}

/// How many bytes [entry] has, with all that is in it, or null when it, or
/// anything in it, was changed at [before] or later, or has gone.
int? _sizeOfEarlier(FileSystemEntity entry, DateTime before) {
  final stat = entry.statSync();
  if (stat.type == FileSystemEntityType.notFound) return null;
  if (!stat.modified.isBefore(before)) return null;
  if (entry is! Directory) return stat.size;
  var bytes = 0;
  try {
    for (final inside in entry.listSync(followLinks: false)) {
      final size = _sizeOfEarlier(inside, before);
      if (size == null) return null;
      bytes += size;
    }
  } on FileSystemException {
    return null;
  }
  return bytes;
}
