/// What feeds Library's Downloads (plan 5A, task 5A-9): the store's list, the
/// look at the disk, which shows are open, and the list they make.
library;

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show DownloadRow;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/saved_files.dart' show FileLook;
import 'package:skystream/common/downloads/saved_rows.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/once_ready.dart';

part 'library_downloads.g.dart';

/// The downloads as their store lists them, each episode one of its own, the
/// newest first. Invalidating it asks the store again.
///
/// It is kept, so Library comes back with its rows in its first frame
/// ([onceReadyList]), and the store is asked nothing while nobody looks.
/// Everything of Library's that is about downloads reads this one, the number on
/// the tab too: each listener of the store's would read the whole list again
/// after every write.
@Riverpod(keepAlive: true, retry: neverRetry)
Stream<List<DownloadRow>> libraryDownloads(Ref ref) => onceReadyList(
  ref,
  () => ref.watch(downloadRecordStoreProvider).watchList(),
);

/// [libraryDownloadsProvider]'s rows by task id, for the one thing the list
/// leaves out: how much of an unfinished one has arrived. The bar of its row
/// watches that alone, with a `select`.
@riverpod
Map<String, DownloadRow> downloadRowsById(Ref ref) => {
  for (final row
      in ref.watch(libraryDownloadsProvider).value ?? const <DownloadRow>[])
    row.taskId: row,
};

/// What the disk said of the files of the finished downloads, by task id.
///
/// It is empty until the first look has answered, and then keeps what the last
/// one said, while the next one looks and while Library is left: a row doesn't
/// go back to what was stored in between. A download without an answer shows
/// what was stored, and so does one that was finished again since
/// ([ListedDownloads.lookedAt]).
@Riverpod(keepAlive: true)
class DownloadLooks extends _$DownloadLooks {
  /// The look under way, and whether another was asked for since it began.
  Future<void>? _looking;
  bool _again = false;

  /// What was noted while it is under way. That is newer than its answer.
  final Map<String, DownloadLook> _noted = {};

  @override
  Map<String, DownloadLook> build() => const {};

  /// Looks at every file of the list. It reads the list and never watches it: a
  /// look writes the sizes it finds, and would start the next one.
  ///
  /// One runs at a time. Asked for again meanwhile, as when the app comes back
  /// while a drive that is gone holds one up, it looks once more afterwards.
  Future<void> look() {
    if (_looking case final looking?) {
      _again = true;
      return looking;
    }
    return _looking = _look().whenComplete(() => _looking = null);
  }

  Future<void> _look() async {
    do {
      _again = false;
      _noted.clear();
      try {
        final rows = ref.read(libraryDownloadsProvider).value;
        if (rows == null || rows.isEmpty) continue;
        final finishes = _finishesOf(rows);
        final answer = await ref.read(savedRowsProvider).look(rows);
        if (!ref.mounted) return;
        state = {..._of(answer, finishes), ..._noted};
      } on Exception catch (error, stackTrace) {
        // The rows stay as they are, and the next look tries again.
        talker.handle(error, stackTrace, 'Downloads: the look at the files');
      }
    } while (_again && ref.mounted);
  }

  /// Notes that the disk has just said [look] of the download [taskId]: what
  /// Play found.
  void note(String taskId, FileLook look) => noteAll({taskId: look});

  /// Notes that the disk has just said [looks], by task id: what the look
  /// before a question found.
  void noteAll(Map<String, FileLook> looks) {
    final said = _of(
      looks,
      _finishesOf(
        ref.read(libraryDownloadsProvider).value ?? const <DownloadRow>[],
      ),
    );
    _noted.addAll(said);
    state = {...state, ...said};
  }

  /// When each of [rows] was finished, by task id. One that the look finds
  /// finished, as one of v2's, was so before now.
  static int Function(String taskId) _finishesOf(List<DownloadRow> rows) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final finishes = {for (final row in rows) row.taskId: ?row.finishedAtMs};
    return (taskId) => finishes[taskId] ?? now;
  }

  static Map<String, DownloadLook> _of(
    Map<String, FileLook> looks,
    int Function(String taskId) finishOf,
  ) => {
    for (final MapEntry(key: taskId, value: look) in looks.entries)
      taskId: (look: look, finishedAtMs: finishOf(taskId)),
  };

  @override
  bool updateShouldNotify(
    Map<String, DownloadLook> previous,
    Map<String, DownloadLook> next,
  ) => !mapEquals(previous, next);
}

/// Has the disk looked at for as long as somebody watches it: once there is a
/// list, and whenever the app comes back. Library's Downloads watch it.
@riverpod
void downloadLooksWhileShown(Ref ref) {
  final foreground = ref.watch(appLifecycleControllerProvider).foreground;
  void look() {
    if (foreground.value) {
      unawaited(ref.read(downloadLooksProvider.notifier).look());
    }
  }

  foreground.addListener(look);
  ref
    ..onDispose(() => foreground.removeListener(look))
    ..listen(libraryDownloadsProvider.select((rows) => rows.hasValue), (
      _,
      isThere,
    ) {
      if (isThere) look();
    }, fireImmediately: true);
}

/// The shows whose cards are open, by their keys ([ShowEntry.show]): none at
/// first, and then as the person leaves them, for as long as the app runs.
@Riverpod(keepAlive: true)
class OpenShows extends _$OpenShows {
  @override
  Set<String> build() => const {};

  /// Opens the card of [show], or closes it.
  void toggle(String show) => state = state.contains(show)
      ? ({...state}..remove(show))
      : {...state, show};
}

/// The downloads that the person has just removed, by task id, so that their
/// rows go with the answer and not once the store has written it.
///
/// Those that could be removed stay in it: the store may still list one for a
/// moment, and no later download has its id.
@Riverpod(keepAlive: true)
class LeavingDownloads extends _$LeavingDownloads {
  @override
  Set<String> build() => const {};

  /// Takes the rows of [taskIds] out of the list, in this very moment.
  void hide(Set<String> taskIds) => state = {...state, ...taskIds};

  /// Lists those of [taskIds] again that the store has.
  void show(Set<String> taskIds) => state = state.difference(taskIds);
}

/// The rows as far as the list goes by them, so that nothing else that changes
/// in the store makes it again, without those that are leaving.
@Riverpod(keepAlive: true)
AsyncValue<ListedDownloads> _listedDownloads(Ref ref) {
  final leaving = ref.watch(leavingDownloadsProvider);
  return ref
      .watch(libraryDownloadsProvider)
      .whenData(
        (rows) => ListedDownloads(
          leaving.isEmpty
              ? rows
              : rows.where((row) => !leaving.contains(row.taskId)),
        ),
      );
}

/// What stands where under Library's Downloads. It is made again when the
/// store's list changes in a way that shows, when the disk has answered, and
/// when a show opens or closes.
///
/// A screen watches what it needs of it: which rows there are, and each row its
/// own entry.
@Riverpod(keepAlive: true)
AsyncValue<DownloadsList> downloadsList(Ref ref) {
  final looks = ref.watch(downloadLooksProvider);
  final open = ref.watch(openShowsProvider);
  return ref
      .watch(_listedDownloadsProvider)
      .whenData(
        (rows) =>
            downloadsListOf(rows, looks: rows.lookedAt(looks), open: open),
      );
}
