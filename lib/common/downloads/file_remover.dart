/// Deleting a saved file, and what may be deleted at all (plan 5A, R12).
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// What became of a file that was to be deleted.
enum FileRemoval {
  /// It isn't there any more, or wasn't before.
  gone,

  /// What is at its place isn't the file that was meant, and stays.
  notItsOwn,

  /// It couldn't be deleted, or nobody can tell: the system refused, its card is
  /// out, or its drive didn't answer.
  kept,
}

/// Deletes saved files one after another, on an isolate of its own: a call to a
/// drive that is gone can hold its thread for minutes. One that hangs is left
/// behind after [limit], and nothing more is asked of that drive.
///
/// A file whose turn took too long is [FileRemoval.kept] and stays so: when its
/// drive answers after all, the isolate that was left behind sees by its own
/// clock that nobody waits any more, and deletes nothing.
///
/// Make one for each removal, and [close] it.
class FileRemover {
  FileRemover({
    this.limit = const Duration(seconds: 10),
    @visibleForTesting this._remove = removeSavedFile,
  });

  /// How long one file may take.
  final Duration limit;

  /// Runs on the isolate, so it is a top-level or static function.
  final RemoveFile _remove;

  _Worker? _worker;

  /// The folders in which a call hangs.
  final _hanging = <String>{};

  /// Deletes the file at [path], as [removeSavedFile] says.
  Future<FileRemoval> remove(
    String path, {
    int? writtenSinceMs,
    int? writtenUntilMs,
    int? unlessBytes,
    List<String> unlessSameAs = const [],
  }) async {
    final folder = folderAboveSkystream(path);
    if (_hanging.contains(folder)) return FileRemoval.kept;
    try {
      final worker = _worker ??= await _Worker.start(_remove);
      return await worker
          .ask((
            path: path,
            writtenSinceMs: writtenSinceMs,
            writtenUntilMs: writtenUntilMs,
            unlessBytes: unlessBytes,
            unlessSameAs: unlessSameAs,
            // Some time before nobody waits any more.
            within: limit * 0.9,
          ))
          .timeout(limit);
    } on TimeoutException {
      _hanging.add(folder);
      close();
      return FileRemoval.kept;
    } on IsolateSpawnException {
      talker.warning('Downloads: no isolate to remove files with');
      return FileRemoval.kept;
    }
  }

  /// Ends the isolate, or leaves it behind when it hangs.
  void close() {
    _worker?.close();
    _worker = null;
  }
}

/// [removeSavedFile], or what a test has in its place.
typedef RemoveFile = Future<FileRemoval> Function(
  String path, {
  int? writtenSinceMs,
  int? writtenUntilMs,
  int? unlessBytes,
  List<String> unlessSameAs,
  bool Function()? isTooLate,
});

typedef _Question = ({
  String path,
  int? writtenSinceMs,
  int? writtenUntilMs,
  int? unlessBytes,
  List<String> unlessSameAs,
  Duration within,
});

/// The isolate, and the way to talk to it: one question at a time.
class _Worker {
  _Worker._(this._answers, this._heard, this._questions);

  static Future<_Worker> start(RemoveFile remove) async {
    final answers = ReceivePort('removed files');
    final heard = StreamIterator<Object?>(answers);
    await Isolate.spawn(_work, (
      answers: answers.sendPort,
      remove: remove,
    ), debugName: 'removed files');
    await heard.moveNext();
    return _Worker._(answers, heard, heard.current! as SendPort);
  }

  final ReceivePort _answers;
  final StreamIterator<Object?> _heard;
  final SendPort _questions;

  Future<FileRemoval> ask(_Question question) async {
    _questions.send(question);
    return await _heard.moveNext()
        ? _heard.current! as FileRemoval
        : FileRemoval.kept;
  }

  void close() {
    _questions.send(null);
    _answers.close();
  }
}

Future<void> _work(({SendPort answers, RemoveFile remove}) order) async {
  final questions = ReceivePort('files to remove');
  order.answers.send(questions.sendPort);
  await for (final question in questions) {
    if (question is! _Question) break;
    final clock = Stopwatch()..start();
    var became = FileRemoval.kept;
    try {
      became = await order.remove(
        question.path,
        writtenSinceMs: question.writtenSinceMs,
        writtenUntilMs: question.writtenUntilMs,
        unlessBytes: question.unlessBytes,
        unlessSameAs: question.unlessSameAs,
        isTooLate: () => clock.elapsed >= question.within,
      );
    } on Object {
      // Not a path at all. Without an answer the removal would wait for one.
    }
    order.answers.send(became);
  }
  questions.close();
}

/// Deletes the file at [path] and the folders above it that are empty then.
///
/// **When in doubt it stays.** Not its own, and so left alone, is
///
/// - whatever a path leads to that isn't full, goes back up (`..`), or holds the
///   sign at which the system would cut it off;
/// - a folder or a link in the place of the file;
/// - a file last written to before [writtenSinceMs] or after [writtenUntilMs],
///   where these are given;
/// - a file of just [unlessBytes], where that is given;
/// - a file that one of the paths [unlessSameAs] leads to as well.
///
/// One that isn't there is only gone when the folder above `Skystream` can be
/// read: else its card may be out. Nothing is deleted once [isTooLate] says so.
///
/// It waits for the disk: only call it on an isolate that may.
Future<FileRemoval> removeSavedFile(
  String path, {
  int? writtenSinceMs,
  int? writtenUntilMs,
  int? unlessBytes,
  List<String> unlessSameAs = const [],
  bool Function()? isTooLate,
}) async {
  if (!p.isAbsolute(path) ||
      path.contains('\x00') ||
      p.split(path).contains('..')) {
    return FileRemoval.notItsOwn;
  }
  try {
    switch (FileSystemEntity.typeSync(path, followLinks: false)) {
      case FileSystemEntityType.file:
        final file = File(path);
        if (writtenSinceMs != null || writtenUntilMs != null) {
          final at = file.lastModifiedSync().millisecondsSinceEpoch;
          if (at < (writtenSinceMs ?? at) || at > (writtenUntilMs ?? at)) {
            return FileRemoval.notItsOwn;
          }
        }
        if (unlessBytes != null && file.lengthSync() == unlessBytes) {
          return FileRemoval.notItsOwn;
        }
        if (unlessSameAs.any((other) => _isSame(path, other))) {
          return FileRemoval.notItsOwn;
        }
        if (isTooLate?.call() ?? false) return FileRemoval.kept;
        file.deleteSync();
      case FileSystemEntityType.notFound:
        if (await lookAtSavedFile(path) is! FileGone) return FileRemoval.kept;
      default:
        return FileRemoval.notItsOwn;
    }
  } on FileSystemException {
    return FileRemoval.kept;
  }
  _removeEmptyFoldersAbove(path);
  return FileRemoval.gone;
}

/// Whether the file at [path], which is there, is the one at [other] too. Where
/// the disk can't say, it is.
bool _isSame(String path, String other) {
  try {
    return FileSystemEntity.typeSync(other, followLinks: false) !=
            FileSystemEntityType.notFound &&
        FileSystemEntity.identicalSync(path, other);
  } on FileSystemException {
    return true;
  }
}

/// Deletes the folders above the file at [path], from its own upwards, as long
/// as they are empty and lie below the app's own. That is the last one named
/// `Skystream`, however it is spelled, and it stays.
///
/// Whether a folder is empty is for the system to say, by refusing to delete one
/// that isn't: a list can leave out what the app may not see. A link to a folder
/// is left alone, since the system would delete that one, whatever it leads to.
void _removeEmptyFoldersAbove(String path) {
  final folders = p.split(p.dirname(path));
  final own = folders.lastIndexWhere(
    (name) => name.toLowerCase() == 'skystream',
  );
  if (own < 0) return;
  for (var depth = folders.length; depth > own + 1; depth--) {
    final folder = p.joinAll(folders.take(depth));
    try {
      switch (FileSystemEntity.typeSync(folder, followLinks: false)) {
        case FileSystemEntityType.directory:
          Directory(folder).deleteSync();
        case FileSystemEntityType.notFound:
          break;
        default:
          return;
      }
    } on FileSystemException {
      return;
    }
  }
}
