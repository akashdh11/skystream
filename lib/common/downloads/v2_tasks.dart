/// Ending what v2 had begun to download (plan 5A, R12), and taking away what its
/// downloader has left (plan 5B, R20).
library;

import 'dart:async' show TimeoutException;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:background_downloader/background_downloader.dart'
    show FileDownloader;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider, v2ImporterProvider;
import 'package:skystream/common/downloads/downloads_at_work.dart'
    show DownloadsAtWork;
import 'package:skystream/common/downloads/package_downloader.dart'
    show endOnIos;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'v2_tasks.g.dart';

/// The Android runner's side of [V2Tasks.cleanUp]: `cleanUp` cancels the
/// package's jobs, deletes what the system keeps of them, and the package's
/// entries in the app's preferences. It answers whether all of it is gone.
const MethodChannel v2DownloaderChannel = MethodChannel(
  'skystream/v2_downloader',
);

/// v2's unfinished downloads, which its downloader, the package
/// `background_downloader`, still has, and its records of the finished ones.
///
/// **The records of films that are finished here stay until 3.1.** Somebody who
/// puts v2 over this app again finds the films by them: v2 lists what has a
/// record. They stay without a link, a header or a cookie ([cleanUp]), and
/// nothing here reads them.
///
/// This file asks one thing of the package: to end a task
/// (`test/architecture/v2_downloader_owner_test.dart`). It is never started
/// here. That would run again what the system had stopped, and clean up what
/// nobody has read yet. On iOS, where it downloads for us too, the one file that
/// makes it there ends the task ([endOnIos]).
class V2Tasks {
  /// [importIsDone] says whether the import has read what the package left, and
  /// [support] is the app's support folder. A test gives its own [end], the
  /// package's `cancelTasksWithIds` for one of them.
  V2Tasks({
    required this._importIsDone,
    required this._support,
    @visibleForTesting this._end = _endInPackage,
    @visibleForTesting String? system,
    @visibleForTesting DownloadsAtWork? atWork,
    this.limit = const Duration(seconds: 10),
  }) : _system = system ?? Platform.operatingSystem,
       _atWork = atWork ?? DownloadsAtWork.app;

  final bool Function() _importIsDone;
  final Directory Function() _support;
  final Future<bool> Function(String id) _end;
  final String _system;
  final DownloadsAtWork _atWork;

  /// Whether the package goes on working for the app here. What it keeps of
  /// parts and paused tasks is ours then, and only its records are v2's.
  bool get isOnIos => _system == 'ios';

  Future<void> _last = Future.value();

  /// Runs [action], which changes the package's files, once every one before it
  /// has ended. A record that is being written anew must not come back after a
  /// person has removed it.
  Future<R> _inTurn<R>(Future<R> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// How long the package may take to answer for one.
  final Duration limit;

  /// Ends the tasks [ids] for good: one that runs stops, the part of a paused
  /// one is deleted, and nothing brings any of them back. It answers those of
  /// which that isn't so, and which still are as they were:
  ///
  /// - all of them, while the import hasn't read the package's files yet;
  /// - unless [evenUnsure], those that the package had an error or no answer
  ///   for: it may still be fetching them.
  ///
  /// The package's own answer doesn't count: it says no for one that only waited
  /// for its turn. **It is asked for one at a time,** since on Android it stops
  /// at the first no, and whatever comes after that one runs on. Once it hasn't
  /// answered within [limit] it isn't asked again.
  ///
  /// The package's files of what has ended go: they hold the link, and it would
  /// go on with what it finds there. With [keepsRecords] they stay until
  /// [forget]: somebody still has to write down elsewhere what they say.
  Future<Set<String>> end(
    Iterable<String> ids, {
    bool evenUnsure = false,
    bool keepsRecords = false,
  }) async {
    final tasks = ids.toSet();
    if (tasks.isEmpty) return {};
    if (!_importIsDone()) return tasks;
    final unsure = <String>{};
    var answers = true;
    for (final id in tasks) {
      if (!answers) {
        unsure.add(id);
        continue;
      }
      try {
        await _end(id).timeout(limit);
      } on Object catch (error) {
        answers = error is! TimeoutException;
        unsure.add(id);
        // Its type alone: the text could hold a part of a link.
        talker.warning(
          "Downloads: v2's downloader didn't end a task (${error.runtimeType})",
        );
      }
    }
    final ended = evenUnsure ? tasks : tasks.difference(unsure);
    if (!keepsRecords) await forget(ended);
    return tasks.difference(ended);
  }

  /// Deletes the package's files of the tasks [ids], which have ended.
  ///
  /// When they [haveArrived], their films are there, and the package may not
  /// know it. Their records stay, as those of finished ones ([cleanUp]).
  Future<void> forget(Iterable<String> ids, {bool haveArrived = false}) async {
    final (support, names) = (_support().path, ids.toList());
    if (names.isEmpty) return;
    await _inTurn(
      () => Isolate.run(() => _forget(support, names, haveArrived)),
    );
  }

  /// Deletes the records of the downloads [ids], which a person has removed.
  /// Nobody has to wait for it, and it never throws.
  Future<void> forgetRemoved(Iterable<String> ids) async {
    try {
      if (!_importIsDone()) return;
      final records = Directory(p.join(_support().path, _records));
      final names = ids.where(_isName).toList();
      await _inTurn(() async {
        if (!await records.exists()) return;
        for (final name in names) {
          try {
            await File(p.join(records.path, name)).delete();
          } on FileSystemException {
            // There was none.
          }
        }
      });
    } on Object catch (error) {
      talker.warning(
        "Downloads: v2's records of removed ones stay (${error.runtimeType})",
      );
    }
  }

  /// Whether the package has left anything on this device that [cleanUp] hasn't
  /// seen: v2 made its folders at every start.
  ///
  /// This is asked at every start of the app, so it opens no record. It goes by
  /// their names: the package gives each download a new one, and doesn't write
  /// to the record of a finished one again.
  Future<bool> hasLeftAnything() async {
    final support = _support().path;
    if (!isOnIos) {
      for (final folder in const [_resumes, _pausedTasks]) {
        if ((await _namesIn(support, folder)).isNotEmpty) return true;
      }
    }
    final records = await _namesIn(support, _records);
    if (records.isEmpty) return (await _namesIn(support, _database)).isNotEmpty;
    return !(await _keptIn(support)).containsAll(records);
  }

  /// Whether what the package has left still has to be taken over and cleaned up.
  /// On iOS the package goes on with it, and `cleanUpV2OnIos` does what is left
  /// to do once none waits for that.
  Future<bool> isCleanUpDue() async => !isOnIos && await hasLeftAnything();

  /// Takes away what the package has kept: on Android its jobs and its entries
  /// in the preferences, and its files everywhere. They hold links with their
  /// logins, and from then on nothing starts a task of v2's again. [_note] goes
  /// last, so that [hasLeftAnything] is true until all is done.
  ///
  /// **The records of [finished] stay, written anew** ([_finished]), and the
  /// version of the package's files beside them: the ids of all downloads that
  /// are finished here. What the package itself says doesn't count. It may not
  /// have heard that a film has come. And after two tries for one film it calls
  /// both complete: only one of them is in our list, and the other would still
  /// name the film when a person has long removed it.
  ///
  /// Only for when the import has read them, and no download waits for the
  /// package any more. It never throws, and can be called again. While a Factory
  /// Reset deletes all of it, it does nothing.
  Future<bool> cleanUp({required Set<String> finished}) {
    if (_atWork.isOver) return Future.value(false);
    final alone = isOnIos;
    final isDone = _takeAway(
      (support) => _cleanFolders(support, finished, recordsAlone: alone),
    );
    _atWork.leaves(isDone.then((_) {}));
    return isDone;
  }

  /// The same for a Factory Reset: nothing stays.
  Future<bool> eraseAll() => _takeAway(_deleteFolders);

  Future<bool> _takeAway(void Function(String support) inFolders) async {
    if (!_importIsDone()) return false;
    try {
      if (_system == 'android' &&
          await v2DownloaderChannel.invokeMethod<bool>('cleanUp') != true) {
        return false;
      }
      final support = _support().path;
      await _inTurn(() => Isolate.run(() => inFolders(support)));
      return !await hasLeftAnything();
    } on Object catch (error) {
      talker.warning(
        "Downloads: what v2's downloader left is still there "
        '(${error.runtimeType})',
      );
      return false;
    }
  }

  static Future<bool> _endInPackage(String id) =>
      Platform.isIOS ? endOnIos(id) : FileDownloader().cancelTasksWithIds([id]);
}

const _records = 'backgroundDownloaderTaskRecords';
const _resumes = 'backgroundDownloaderResumeData';
const _pausedTasks = 'backgroundDownloaderPausedTasks';

/// The folders in which the package has one file for each task, named by its id:
/// how it stands, where it can go on, and that it is paused.
const _packageFolders = [_records, _resumes, _pausedTasks];

/// The one in which it notes the version of its files, and reads nothing else.
const _database = 'backgroundDownloaderDatabase';

/// Our own note in [_database]: the names of the records that [V2Tasks.cleanUp]
/// has kept. It may name some that are gone. Without it all are looked at again.
const _note = 'takenOver';

Future<List<String>> _namesIn(String support, String folder) async {
  final all = Directory(p.join(support, folder));
  if (!await all.exists()) return const [];
  return [await for (final entry in all.list()) p.basename(entry.path)];
}

/// The names in [_note], or none when it can't be read.
Future<Set<String>> _keptIn(String support) async {
  try {
    final note = File(p.join(support, _database, _note));
    return switch (jsonDecode(await note.readAsString())) {
      final List<Object?> names => names.whereType<String>().toSet(),
      _ => const {},
    };
  } on Exception {
    return const {};
  }
}

void _deleteFolders(
  String support, [
  List<String> folders = const [..._packageFolders, _database],
]) {
  for (final name in folders) {
    final folder = Directory(p.join(support, name));
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }
}

/// Deletes all that the package has below [support] but the records of the
/// [finished] films, and with [recordsAlone] nothing but records. One that can't
/// be written or deleted holds no other up.
void _cleanFolders(
  String support,
  Set<String> finished, {
  required bool recordsAlone,
}) {
  if (!recordsAlone) _deleteFolders(support, const [_resumes, _pausedTasks]);
  final kept = <String>[];
  FileSystemException? trouble;
  final records = Directory(p.join(support, _records));
  final entries = records.existsSync()
      ? records.listSync()
      : const <FileSystemEntity>[];
  for (final entry in entries) {
    final name = p.basename(entry.path);
    try {
      if (finished.contains(name) && _keep(support, name)) {
        kept.add(name);
      } else {
        entry.deleteSync(recursive: true);
      }
    } on FileSystemException catch (error) {
      trouble = error;
    }
  }
  if (trouble != null) throw trouble;
  if (kept.isEmpty) return _deleteFolders(support, const [_records, _database]);
  _write(support, p.join(_database, _note), jsonEncode(kept));
}

/// Writes the record [name], whose film is there, anew, and answers whether it
/// stays. One that is as it should be isn't written again.
bool _keep(String support, String name) {
  final String before;
  try {
    before = File(p.join(support, _records, name)).readAsStringSync();
  } on FileSystemException {
    return false;
  }
  final after = _finished(name, before);
  if (after == null) return false;
  if (after != before) _write(support, p.join(_records, name), after);
  return true;
}

/// What stays of [record], the package's own of the task [name] whose film is
/// there, or null when v2 didn't make such a record.
///
/// **Only what is named here stays,** and only in the form in which the package
/// writes it: the task and its kind, the names and the folder of its film, and
/// that it is complete. Whatever another version of the package puts beside
/// them doesn't. The package can't read a task without an address, so this has
/// one that leads nowhere.
String? _finished(String name, String record) {
  final Object? json;
  try {
    json = jsonDecode(record);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, Object?>) return null;
  if (json['taskId'] != name) return null;
  if (!const {
    'DownloadTask',
    'ParallelDownloadTask',
  }.contains(json['taskType'])) {
    return null;
  }
  return jsonEncode({
    'url': 'https://gone.invalid/',
    for (final key in const [
      'taskId',
      'taskType',
      'filename',
      'displayName',
      'directory',
    ])
      if (json[key] case final String text) key: text,
    for (final key in const [
      'baseDirectory',
      'creationTime',
      'chunks',
      'expectedFileSize',
    ])
      if (json[key] case final int number) key: number,
    // The place of `complete` among the package's states.
    'status': 2,
    'progress': 1.0,
    // Ours: this app has been here. The package doesn't mind it.
    'takenOver': true,
  });
}

/// Puts [text] into the file at [path] below [support], in one step: a kill
/// leaves the old one or the new one. What it was writing lies in [_database],
/// since v2 takes every file beside the records for one.
void _write(String support, String path, String text) {
  File(p.join(support, _database, '$_note.new'))
    ..createSync(recursive: true)
    ..writeAsStringSync(text, flush: true)
    ..renameSync(p.join(support, path));
}

/// Only a name, never a way out of the folder.
bool _isName(String id) =>
    id.isNotEmpty && id != '.' && id != '..' && p.basename(id) == id;

/// Deletes what the package has written down of the tasks [ids], and nothing
/// else in its folders below [support]. The records of those that [haveArrived]
/// stay, as those of finished ones.
void _forget(String support, List<String> ids, bool haveArrived) {
  for (final id in ids.where(_isName)) {
    for (final folder in _packageFolders) {
      try {
        if (haveArrived && folder == _records && _keep(support, id)) {
          continue;
        }
        File(p.join(support, folder, id)).deleteSync();
      } on FileSystemException {
        // There was none.
      }
    }
  }
}

/// The app's one [V2Tasks].
@Riverpod(keepAlive: true)
V2Tasks v2Tasks(Ref ref) => V2Tasks(
  importIsDone: () => ref.read(v2ImporterProvider).peekDone(),
  support: () => ref.read(appSupportDirectoryProvider),
);
