/// Removing downloads from Library (plan 5A, 5A-R12 and 5A-R13): the look at the
/// files before the question, what the question is about, and the removal once
/// the person has said yes.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase;
import 'package:sky_data/sky_data.dart' show DownloadFile, DownloadRow;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/delete_question.dart'
    show RemovalForm;
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/common/downloads/removal.dart' show Removal;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/library/application/downloads_list.dart'
    show DownloadsEntry;
import 'package:skystream/features/library/application/library_downloads.dart';

export 'package:skystream/common/downloads/delete_question.dart'
    show RemovalForm;

part 'downloads_removal.g.dart';

/// A download as far as a question about it goes. [file] is that of a finished
/// one, null when nobody knows of any.
typedef RemovableDownload = ({
  String taskId,
  bool isFinished,
  DownloadFile? file,
});

/// The question before downloads are removed: exactly what goes with a yes, and
/// what the person has to know of it.
///
/// Nothing that comes or changes while it is asked is in it, and nothing but
/// this is removed.
@immutable
final class RemovalQuestion {
  const RemovalQuestion._({
    required this.form,
    required this.taskIds,
    this.staying = 0,
    this.bytes,
    this.isUnfinished = false,
  });

  /// The question that takes [taskIds] out of the list alone, whose files
  /// couldn't be deleted.
  const RemovalQuestion.removeOnly(this.taskIds)
    : form = RemovalForm.removeOutOfReach,
      staying = 0,
      bytes = null,
      isUnfinished = false;

  /// What stops the download [taskId], which isn't finished, and removes what has
  /// arrived of it.
  RemovalQuestion.stop(String taskId)
    : form = RemovalForm.delete,
      taskIds = {taskId},
      staying = 0,
      bytes = null,
      isUnfinished = true;

  final RemovalForm form;

  /// The downloads that go.
  final Set<String> taskIds;

  /// How many of those chosen stay, file and row, since nobody can reach their
  /// files now.
  final int staying;

  /// How much room the deleting makes, or null when that is nothing, or
  /// nobody knows.
  final int? bytes;

  /// Whether none of [taskIds] is finished, so that only what has arrived of
  /// them goes.
  final bool isUnfinished;
}

/// The question about the [chosen] of [all], by [looks], what the disk has just
/// said of the finished ones by task id. A finished one that nothing is said of
/// is out of reach. Null when none of [chosen] is left.
///
/// A file is counted once, however many of the downloads have it, and not at all
/// when a finished download that stays names it too: that one keeps it. One that
/// failed doesn't.
RemovalQuestion? removalQuestionOf(
  Iterable<RemovableDownload> all, {
  required Set<String> chosen,
  required Map<String, FileLook> looks,
}) {
  final going = <RemovableDownload>[], outOfReach = <RemovableDownload>[];
  var gone = 0;
  for (final download in all) {
    if (!chosen.contains(download.taskId)) continue;
    if (!download.isFinished) {
      going.add(download);
      continue;
    }
    switch (looks[download.taskId]) {
      case FileThere():
        going.add(download);
      case FileGone():
        going.add(download);
        gone++;
      case FileOutOfReach() || null:
        outOfReach.add(download);
    }
  }
  Set<String> idsOf(List<RemovableDownload> downloads) => {
    for (final download in downloads) download.taskId,
  };
  if (going.length == gone) {
    if (going.isEmpty && outOfReach.isEmpty) return null;
    return RemovalQuestion._(
      form: outOfReach.isEmpty
          ? RemovalForm.removeGone
          : RemovalForm.removeOutOfReach,
      taskIds: {...idsOf(going), ...idsOf(outOfReach)},
    );
  }
  final ids = idsOf(going);
  final kept = {
    for (final download in all)
      if (download.isFinished && !ids.contains(download.taskId))
        if (download.file case final file?) _placeOf(file),
  };
  final counted = <Object>{};
  var bytes = 0;
  for (final download in going) {
    final file = download.file;
    if (looks[download.taskId] case FileThere(bytes: final size)
        when download.isFinished &&
            file != null &&
            !kept.contains(_placeOf(file)) &&
            counted.add(_placeOf(file))) {
      bytes += size;
    }
  }
  return RemovalQuestion._(
    form: RemovalForm.delete,
    taskIds: ids,
    staying: outOfReach.length,
    bytes: bytes > 0 ? bytes : null,
    isUnfinished: going.every((download) => !download.isFinished),
  );
}

/// Names a file whatever its letters' case: most disks don't tell "On" from
/// "on". Where one does, less is promised than comes.
Object _placeOf(DownloadFile file) => (file.root, file.path.toLowerCase());

/// Which button waits for the look at the files that comes before a question.
@Riverpod(keepAlive: true)
class RemovalLook extends _$RemovalLook {
  /// The name of the selection bar's Delete.
  static const String bar = 'bar';

  /// The key of the row it is on ([DownloadsEntry.key]), [bar], or null while
  /// none waits.
  @override
  String? build() => null;

  void begin(String button) => state = button;
  void end() => state = null;
}

/// Removes what the person picks under Library's Downloads. It lives as long as
/// the app, so what they have said yes to is done wherever they go.
class DownloadsRemover {
  DownloadsRemover(this._ref);

  final Ref _ref;

  /// Looks at the files of [taskIds] and says what to ask, or null when none of
  /// them is left. A folder that says nothing for three seconds is out of reach.
  Future<RemovalQuestion?> look(Iterable<String> taskIds) async {
    final chosen = taskIds.toSet();
    final known = await _oldOnes(chosen);
    final leaving = _ref.read(leavingDownloadsProvider);
    final all = [
      for (final row
          in _ref.read(libraryDownloadsProvider).value ?? const <DownloadRow>[])
        if (!leaving.contains(row.taskId)) known[row.taskId] ?? _of(row),
    ];
    final files = {
      for (final (:taskId, :isFinished, :file) in all)
        if (isFinished && chosen.contains(taskId)) taskId: file,
    };
    final found = await _ref
        .read(savedFilesProvider)
        .look(files.values.nonNulls);
    final looks = {
      for (final MapEntry(key: taskId, value: file) in files.entries)
        taskId: file != null
            ? found[file] ?? const FileOutOfReach()
            : known.containsKey(taskId)
            // Nobody could look everywhere it may be.
            ? const FileOutOfReach()
            : const FileGone(),
    };
    // Their rows say it from now on too.
    if (looks.isNotEmpty) {
      _ref.read(downloadLooksProvider.notifier).noteAll(looks);
    }
    return removalQuestionOf(all, chosen: chosen, looks: looks);
  }

  /// Those that are from before schema 4. Nobody knows where their files are
  /// until the whole list was looked at. One that went before would leave its
  /// file behind, unsaid, and one that stays couldn't keep the film that it has
  /// together with one of [chosen].
  Future<Map<String, RemovableDownload>> _oldOnes(Set<String> chosen) async {
    final ids = [
      for (final row
          in _ref.read(libraryDownloadsProvider).value ?? const <DownloadRow>[])
        if (row.phase == null) row.taskId,
    ];
    if (ids.isEmpty) return const {};
    await _ref.read(downloadLooksProvider.notifier).look();
    final store = _ref.read(downloadRecordStoreProvider);
    return {
      for (final id in ids)
        id: (
          taskId: id,
          isFinished: true,
          file: (await store.record(id))?.file,
        ),
    };
  }

  static RemovableDownload _of(DownloadRow row) => (
    taskId: row.taskId,
    isFinished: row.phase == null || row.phase == DownloadPhase.done,
    file: row.file,
  );

  /// Removes what [question] is about, now that the person has said yes. Their
  /// rows leave the list before this returns, and those that had to stay are
  /// back when it has ended.
  ///
  /// The answer is null when the app's own list couldn't be written.
  Future<Removal?> remove(RemovalQuestion question) async {
    final ids = question.taskIds;
    final leaving = _ref.read(leavingDownloadsProvider.notifier)..hide(ids);
    try {
      // Whatever they are doing, it is stopped first.
      final result = await _ref
          .read(downloadManagerProvider)
          .remove(ids, entryOnly: question.form != RemovalForm.delete);
      leaving.show(result.refused);
      return result;
    } on Object catch (error, stackTrace) {
      talker.handle(error, stackTrace, 'Downloads: a removal failed');
      leaving.show(ids);
      return null;
    }
  }
}

/// The app's one [DownloadsRemover].
@Riverpod(keepAlive: true)
DownloadsRemover downloadsRemover(Ref ref) => DownloadsRemover(ref);
