/// Removing downloads (plan 5A, R2 and R12). Nothing else in the app deletes a
/// saved file.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase;
import 'package:sky_data/sky_data.dart'
    show DownloadRecordStore, DownloadRemoval;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/file_remover.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/side_files.dart' show partOfSideFile;
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'removal.g.dart';

/// What became of a removal, by task id: `gone` are those of which nothing is
/// left in the app, and `refused` those that had to stay, because their file
/// couldn't be deleted. They are listed again, as they were.
typedef Removal = ({Set<String> gone, Set<String> refused});

/// Removes downloads with their files. Whoever calls it has asked the person.
///
/// It goes in steps, and each can be cut off and done again, as by a kill:
///
/// 1. The rows are marked, and no list shows them from then on.
/// 2. What v2 had begun is ended ([V2Tasks]).
/// 3. The files go, one after another ([removeSavedFile]): the film, its side
///    files, and the folders that are empty then. **A film that is another row's
///    stays** ([_removeFiles]). The store is asked who else has it right before
///    each film, since a row can come while the others go.
/// 4. The rows go, and with them what v2 had written down of them. One whose
///    film couldn't be deleted, or whose task may still run, loses its mark
///    instead, and is listed again.
///
/// Removals wait for each other. What a kill has left of one is finished by
/// [finishLeftOvers].
class SavedRemoval {
  /// [folders] says where the downloads are now.
  SavedRemoval({
    required this._store,
    required this._folders,
    required this._v2Tasks,
    this._remover = FileRemover.new,
  });

  final DownloadRecordStore _store;
  final Future<DownloadFolders> Function() _folders;
  final V2Tasks _v2Tasks;
  final FileRemover Function() _remover;

  /// The task ids of every [remove] in this run.
  final _asked = <String>{};

  Future<void> _last = Future.value();

  /// Removes the downloads of [taskIds], and their files.
  ///
  /// When it throws, those that are left are listed again: whoever is told that
  /// it failed doesn't expect the next start to delete them.
  ///
  /// With [isLate] the yes to it was given in another run ([finishLeftOvers]).
  Future<Removal> remove(
    Iterable<String> taskIds, {
    bool isLate = false,
  }) async {
    final ids = taskIds.toSet();
    _asked.addAll(ids);
    await _store.markRemoving(ids);
    final Set<String> refused;
    try {
      refused = await _removeMarked(ids, isLate: isLate);
    } on Object {
      try {
        await _store.unmark(ids);
      } on Object catch (error) {
        talker.warning(
          "Downloads: a mark couldn't be taken off (${error.runtimeType})",
        );
      }
      rethrow;
    }
    return (gone: ids.difference(refused), refused: refused);
  }

  Future<Set<String>> _removeMarked(Set<String> ids, {required bool isLate}) =>
      _inTurn(() async {
        final rows = [
          for (final row in await _store.removing())
            if (ids.contains(row.taskId)) row,
        ];
        final refused = {...await _finish(rows, isLate: isLate)};
        // A removal before this one was refused it, and took the mark off.
        for (final id in ids.difference({for (final row in rows) row.taskId})) {
          if (await _store.record(id) != null) refused.add(id);
        }
        return refused;
      });

  /// Removes the downloads of [taskIds] and leaves their files where they are,
  /// if there are any: for one whose file is gone or whose card is out, and one
  /// that [remove] was refused.
  ///
  /// The rows get no mark: a mark means that the files go too, and after a kill
  /// they would. And one of v2's goes even when its downloader didn't answer:
  /// this is the way out where [remove] has none.
  ///
  /// **A film that is left without a row belongs to nobody here any more.** One
  /// that failed at the same place would take it along when it is removed, so
  /// that one loses the place.
  Future<Removal> removeRowsOnly(Iterable<String> taskIds) => _inTurn(() async {
    final ids = taskIds.toSet();
    final refused = await _v2Tasks.end({
      for (final row in await _store.waitingForV2())
        if (ids.contains(row.taskId)) row.taskId,
    }, evenUnsure: true);
    final gone = ids.difference(refused);
    if (gone.isNotEmpty) await _store.removeAll(gone, filesStay: true);
    unawaited(_v2Tasks.forgetRemoved(gone));
    return (gone: gone, refused: refused);
  });

  /// Finishes the removals that a kill has cut off, and answers which downloads
  /// had to stay and are listed again. Call it once in a run, when the first
  /// list shows, and don't let anything wait for it.
  ///
  /// The yes to it was given in another run. What was written at the place of a
  /// film since that one was finished isn't what it was about, and stays.
  ///
  /// It leaves [except] as they are: an engine still has to hear of them.
  Future<Set<String>> finishLeftOvers({Set<String> except = const {}}) =>
      _inTurn(
        () async => _finish([
          for (final row in await _store.removing())
            if (!_asked.contains(row.taskId) && !except.contains(row.taskId))
              row,
        ], isLate: true),
      );

  /// Runs [action] once every removal before it has ended.
  Future<R> _inTurn<R>(Future<R> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Takes [rows], which are marked, to their end, and answers which of them
  /// had to stay. [isLate] says that the app was started anew since they were
  /// marked.
  Future<Set<String>> _finish(
    List<DownloadRemoval> rows, {
    bool isLate = false,
  }) async {
    if (rows.isEmpty) return const {};
    final refused = await _v2Tasks.end({
      for (final row in rows)
        if (row.holdsV2Task && _isUnfinished(row.phase)) row.taskId,
    });
    final folders = await _folders();
    final remover = _remover();
    try {
      for (final row in rows) {
        if (refused.contains(row.taskId)) continue;
        if (!await _removeFiles(row, folders, remover, isLate: isLate)) {
          refused.add(row.taskId);
        }
      }
    } finally {
      remover.close();
    }
    final gone = {for (final row in rows) row.taskId}.difference(refused);
    // Not waited for: a kill just now can leave a record, which has no link.
    unawaited(_v2Tasks.forgetRemoved(gone));
    if (gone.isNotEmpty) await _store.removeAll(gone, onlyMarked: true);
    if (refused.isNotEmpty) await _store.unmark(refused);
    return refused;
  }

  /// Deletes the film of [row] and then its side files, and answers whether the
  /// row can go: not while its film is there and couldn't be deleted. Only the
  /// film decides, a subtitle that stays is no reason to keep a row without one.
  ///
  /// Rows can share a place: v2 let a dub and a sub have one name, and titles
  /// without a Latin letter, and one that failed at the first provider still has
  /// the place of the one that came from the second. Whose film is there?
  ///
  /// - **A finished row beside this one has it too,** and it stays.
  /// - A row that isn't finished has it only when it was written after this
  ///   one was finished. Beside another such row it stays: either could have
  ///   brought it.
  /// - One that isn't finished itself has at most what came since it was begun:
  ///   the beginning of its film, or by now all of it. The import has noted a
  ///   film that was there and isn't its own: by its time, and by its size, since
  ///   a memory card's times shift with the clock's.
  /// - **An unfinished one that v3 has begun never has it.** Our downloader
  ///   gives a film its name with its ending, and until then writes elsewhere.
  ///   What lies there without one is somebody else's, however new it is.
  ///
  /// What isn't its own keeps no row that has none: one that isn't finished, or
  /// whose place is another's now.
  Future<bool> _removeFiles(
    DownloadRemoval row,
    DownloadFolders folders,
    FileRemover remover, {
    required bool isLate,
  }) async {
    final film = row.file;
    if (film == null) return true;
    final others = await _store.othersWith(film);
    final finished = [
      for (final other in others)
        if (!_isUnfinished(other.phase)) other.file,
    ];
    if (finished.contains(film)) return true;
    final isUnfinished = _isUnfinished(row.phase);
    final besideUnfinished = others.length > finished.length;
    final finishedAtMs = row.finishedAtMs;
    if (besideUnfinished && (isUnfinished || finishedAtMs == null)) return true;
    final path = folders.pathOf(film);
    if (path == null) return false;
    if (!isUnfinished || !row.taskId.startsWith(ownDownloadIds)) {
      final became = await remover.remove(
        path,
        writtenSinceMs: isUnfinished
            ? math.max(row.createdAtMs, (row.foreignUntilMs ?? -1) + 1)
            : null,
        writtenUntilMs:
            !isUnfinished &&
                finishedAtMs != null &&
                (besideUnfinished || isLate)
            ? finishedAtMs + _clockStepMs
            : null,
        unlessBytes: isUnfinished ? row.foreignBytes : null,
        // Their names differ in case alone: one file on most disks, two on some.
        unlessSameAs: [for (final file in finished) ?folders.pathOf(file)],
      );
      switch (became) {
        case FileRemoval.kept:
          return false;
        case FileRemoval.notItsOwn:
          return isUnfinished || others.isNotEmpty;
        case FileRemoval.gone:
      }
    }
    for (final side in row.sideFiles) {
      if (folders.pathOf(side.file) case final path?) {
        await remover.remove(partOfSideFile(path));
        await remover.remove(path);
      }
    }
    return true;
  }
}

/// What the ids of the downloads begin with that v3 has begun. Those that come
/// from v2 keep the ids they had.
const String ownDownloadIds = 'v3-';

/// By how much a file can be younger than the moment its download was finished:
/// a memory card counts in steps of two seconds.
const int _clockStepMs = 2000;

/// A row without a phase counts as finished: v2 listed nothing else.
bool _isUnfinished(DownloadPhase? phase) => switch (phase) {
  null || DownloadPhase.done => false,
  _ => true,
};

/// The app's one [SavedRemoval]: removals wait for each other.
@Riverpod(keepAlive: true)
SavedRemoval savedRemoval(Ref ref) => SavedRemoval(
  store: ref.watch(downloadRecordStoreProvider),
  folders: ref.watch(savedFilesProvider).folders,
  v2Tasks: ref.watch(v2TasksProvider),
);
