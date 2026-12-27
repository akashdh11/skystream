import '../models/download_file.dart';
import '../models/download_row.dart';
import 'v2_download_files.dart';

/// Which of [waiting] have come whole since v3 took them over (5A-R4).
///
/// v2's downloader goes on without the app: Android runs again what an update
/// or a kill had stopped, and iOS ends what it had begun. It tells nobody, so
/// the disk is asked. [finished] are the downloads that are done: the film at
/// the place of one is its own, unless another was written over it since.
///
/// What [files] reads is read once, however many wait. It waits for the disk:
/// only ever use it in a worker.
List<V2Arrival> v2ArrivalsAmong(
  List<V2Waiting> waiting, {
  required V2DownloadFiles files,
  required Iterable<V2Finished> finished,
}) {
  final folders = files.folders;
  final downloads = [
    for (final (:taskId, :link, :hasFailed) in waiting)
      if (link.data['v2'] case final Map<String, Object?> v2)
        if (V2Task.of(v2['task'], folders) case final task?
            when task.id == taskId)
          V2Unfinished(
            task,
            download: taskId,
            hasFailed: hasFailed || v2['failed'] == true,
            size: _int(v2['size']),
            otherAtMs: _int(v2['other']),
          ),
  ];
  if (downloads.isEmpty) return const [];
  final look = files.look(
    partsOf: {
      for (final (:taskId, :link, hasFailed: _) in waiting)
        if (link.data case {'v2': {'part': final String part}})
          v2PartName(part): taskId,
    },
  );
  final done = [
    for (final (:taskId, :file, :atMs) in finished)
      if (file.fullPath(documents: folders.documents, context: folders.paths)
          case final path?)
        (taskId: taskId, path: path, atMs: atMs),
  ];
  final arrived = look.arrivedAmong(
    downloads,
    finished: [
      for (final (taskId: _, :path, :atMs) in done) (path: path, atMs: atMs),
    ],
  );
  return [
    for (final V2Unfinished(:task) in downloads)
      if (arrived[task.id] case final file?)
        (
          taskId: task.id,
          file: DownloadFile.at(
            task.path,
            documents: folders.documents,
            context: folders.paths,
          ),
          path: task.path,
          bytes: file.length,
          writtenAtMs: file.modifiedMs,
          writtenOver: [
            for (final (:taskId, :path, atMs: _) in done)
              if (look.keyOf(path) == look.keyOf(task.path)) taskId,
          ],
        ),
  ];
}

int? _int(Object? value) => value is int ? value : null;
