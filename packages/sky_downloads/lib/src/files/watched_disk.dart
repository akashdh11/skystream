import 'dart:async';
import 'dart:typed_data';

import 'engine_disk.dart';

/// A disk whose calls all come to an end: one that hasn't returned [within] a
/// time says that the drive is [DiskTrouble.gone].
///
/// The system's own call can't be ended. It may still return much later, and a
/// write do its work then. So while one hangs, nobody gets at its file: every
/// other call for it says at once that the drive is gone. Else that write could
/// land in a film which has begun anew meanwhile. Files that are elsewhere, or
/// have another name, go on.
final class WatchedDisk implements EngineDisk {
  WatchedDisk(this._disk, {required this.within});

  final EngineDisk _disk;
  final Duration within;

  /// How many calls hang, by their path.
  final Map<String, int> _hanging = {};

  @override
  Future<DiskFile> open(String path, {required bool create}) async =>
      _WatchedFile(
        this,
        path,
        await _watch(
          [path],
          () => _disk.open(path, create: create),
          late: (file) => file.close(),
        ),
      );

  @override
  Future<Uint8List?> read(String path) =>
      _watch([path], () => _disk.read(path));

  @override
  Future<int?> length(String path) => _watch([path], () => _disk.length(path));

  @override
  Future<bool> hasFolder(String path) =>
      _watch([path], () => _disk.hasFolder(path));

  @override
  Future<List<DiskEntry>> list(String folder) =>
      _watch([folder], () => _disk.list(folder));

  @override
  Future<bool> claim(String path) => _watch([path], () => _disk.claim(path));

  @override
  Future<void> rename(String from, String to) =>
      _watch([from, to], () => _disk.rename(from, to));

  @override
  Future<void> delete(String path) => _watch([path], () => _disk.delete(path));

  @override
  Future<void> deleteFolder(String path) =>
      _watch([path], () => _disk.deleteFolder(path));

  @override
  Future<void> makeFolder(String path, {required String below}) =>
      _watch([path, below], () => _disk.makeFolder(path, below: below));

  @override
  Future<bool> staysWithin(String folder, String path) =>
      _watch([folder, path], () => _disk.staysWithin(folder, path));

  @override
  Future<DiskLock?> lock(String path) => _watch(
    [path],
    () => _disk.lock(path),
    late: (lock) async => lock?.letGo(),
  );

  /// Does [call], which concerns [paths]. What it gives when nobody waits for
  /// it any more goes to [late].
  Future<T> _watch<T>(
    List<String> paths,
    Future<T> Function() call, {
    Future<void> Function(T it)? late,
  }) {
    if (paths.any(_hanging.containsKey)) {
      return Future.error(const DiskException(DiskTrouble.gone));
    }
    final result = Completer<T>();
    var isLate = false;
    final timer = Timer(within, () {
      isLate = true;
      for (final path in paths) {
        _hanging[path] = (_hanging[path] ?? 0) + 1;
      }
      result.completeError(const DiskException(DiskTrouble.gone));
    });
    void end(void Function() inTime) {
      timer.cancel();
      if (!isLate) return inTime();
      for (final path in paths) {
        final left = _hanging[path]! - 1;
        left == 0 ? _hanging.remove(path) : _hanging[path] = left;
      }
    }

    Future.sync(call).then(
      (it) {
        end(() => result.complete(it));
        if (isLate) late?.call(it).ignore();
      },
      onError: (Object error, StackTrace trace) =>
          end(() => result.completeError(error, trace)),
    );
    return result.future;
  }
}

final class _WatchedFile implements DiskFile {
  _WatchedFile(this._disk, this._path, this._file);

  final WatchedDisk _disk;
  final String _path;
  final DiskFile _file;

  Future<T> _watch<T>(Future<T> Function() call) => _disk._watch([_path], call);

  @override
  Future<void> write(int at, Uint8List bytes) =>
      _watch(() => _file.write(at, bytes));

  @override
  Future<Uint8List> read(int at, int count) =>
      _watch(() => _file.read(at, count));

  @override
  Future<int> length() => _watch(_file.length);

  @override
  Future<void> cutTo(int length) => _watch(() => _file.cutTo(length));

  @override
  Future<void> sync() => _watch(_file.sync);

  /// A file with a call that hangs is closed when that one has returned, and
  /// nobody waits for it.
  @override
  Future<void> close() async {
    if (_disk._hanging.containsKey(_path)) return _file.close().ignore();
    return _watch(_file.close);
  }
}
