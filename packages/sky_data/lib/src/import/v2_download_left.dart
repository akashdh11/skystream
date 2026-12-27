import '../models/download_row.dart';
import 'v2_begun.dart';
import 'v2_download_files.dart';

/// What lies on the disk of one of v2's downloads that isn't done.
typedef V2Left = ({
  V2Begun begun,

  /// The film's length, when the site has said it.
  int? size,

  /// The full path of its part, by what v2's downloader says, and its length.
  String? own,
  int ownBytes,

  /// The file at the place it was to go to, when that is longer. It can be the
  /// beginning of its film, for the downloader copied it there at the end and a
  /// full disk or a kill cuts that short. It can be another one's just as well.
  String? maybe,
});

/// What is there of each of [waiting], once nothing writes into it any more and
/// those that have come are finished (`v2ArrivalsAmong`). [finished] are the
/// downloads that are done: the film at the place of one is its own.
///
/// It reads what [files] reads, once, and waits for the disk: only ever use it
/// in a worker.
List<V2Left> v2LeftOf(
  List<V2Waiting> waiting, {
  required V2DownloadFiles files,
  required Iterable<V2Finished> finished,
}) {
  final folders = files.folders;
  final downloads = [
    for (final (:taskId, :link, hasFailed: _) in waiting)
      ?V2Begun.of(taskId, link, folders),
  ];
  if (downloads.isEmpty) return const [];
  final look = files.look();
  final done = {
    for (final (taskId: _, :file, atMs: _) in finished)
      if (file.fullPath(documents: folders.documents, context: folders.paths)
          case final path?)
        look.keyOf(path),
  };
  return [for (final begun in downloads) _leftOf(begun, folders, look, done)];
}

V2Left _leftOf(
  V2Begun begun,
  V2DownloadFolders folders,
  V2Look look,
  Set<String> done,
) {
  String? own, maybe;
  var ownBytes = 0;
  // Its pieces are no beginning of the film, nor is what they were joined to.
  if (!begun.isInParts) {
    for (final part in {
      ?begun.part,
      // Android may have run it again since the import, and have stopped it.
      ?look.resumes[begun.taskId]?.part,
    }) {
      final path = switch (folders.moved) {
        final moved? => folders.paths.join(moved, v2PartName(part)),
        null => part,
      };
      final length = look.fileAt(path)?.length ?? 0;
      if (length > ownBytes) (own, ownBytes) = (path, length);
    }
    final target = look.fileAt(begun.path);
    if (target != null &&
        target.length > ownBytes &&
        target.modifiedMs >= begun.startedAtMs - v2ClockGraceMs &&
        !done.contains(look.keyOf(begun.path))) {
      maybe = begun.path;
    }
  }
  return (
    begun: begun,
    size: look.entries[begun.taskId]?.size ?? begun.size,
    own: own,
    ownBytes: ownBytes,
    maybe: maybe,
  );
}
