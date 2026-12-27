import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'disk_trouble.dart';
import 'engine_disk.dart';

/// The system's own files.
///
/// Every call is an async one: a drive that is gone can hold a call up for
/// minutes, and must not hold up the other downloads.
final class RealDisk implements EngineDisk {
  const RealDisk();

  @override
  Future<DiskFile> open(String path, {required bool create}) async {
    if (!create && await length(path) == null) {
      throw const DiskException(DiskTrouble.missing);
    }
    // `write` would empty the file, and `append` doesn't, despite its name: it
    // opens for reading and writing, and only begins at the end.
    return _saying(
      () async => _RealFile(await File(path).open(mode: FileMode.append)),
    );
  }

  @override
  Future<Uint8List?> read(String path) =>
      _orNull(() => File(path).readAsBytes());

  @override
  Future<int?> length(String path) => _orNull(() => File(path).length());

  @override
  Future<bool> hasFolder(String path) => _saying(Directory(path).exists);

  @override
  Future<List<DiskEntry>> list(String folder) => _saying(
    () async => [
      await for (final entry in Directory(folder).list(followLinks: false))
        (name: p.basename(entry.path), isFolder: entry is Directory),
    ],
  );

  @override
  Future<bool> claim(String path) => _saying(() async {
    try {
      await File(path).create(exclusive: true);
      return true;
    } on PathExistsException {
      return false;
    }
  });

  @override
  Future<void> rename(String from, String to) async {
    try {
      await _saying(() => File(from).rename(to));
    } on DiskException catch (error) {
      if (error.trouble == DiskTrouble.missing) await length(from);
      rethrow;
    }
  }

  @override
  Future<void> delete(String path) async {
    final deleted = await _orNull(() => File(path).delete());
    // Dart also calls a file missing when the system doesn't let it look, and
    // then nothing was deleted. Asked for the length, it says which it was.
    if (deleted == null) await length(path);
  }

  @override
  Future<void> deleteFolder(String path) =>
      _orNull(() => Directory(path).delete());

  @override
  Future<void> makeFolder(String path, {required String below}) =>
      _saying(() async {
        if (!p.isWithin(below, path)) {
          throw ArgumentError('The folder is not below the other one.');
        }
        if (!await Directory(below).exists()) {
          throw const DiskException(DiskTrouble.gone);
        }
        var folder = below;
        for (final name in p.split(p.relative(path, from: below))) {
          folder = p.join(folder, name);
          // One at a time: made in one go, a folder [below] that goes away at
          // this moment would be made again.
          await Directory(folder).create();
        }
      });

  @override
  Future<bool> staysWithin(String folder, String path) => _saying(() async {
    var here = folder;
    for (final name in p.split(p.relative(path, from: folder))) {
      if (name == '.') continue;
      here = p.join(here, name);
      // Only a link is followed: some drives on Windows can't say the real path
      // of anything.
      if (!await FileSystemEntity.isLink(here)) continue;
      final real = await Directory(folder).resolveSymbolicLinks();
      final leads = await Directory(here).resolveSymbolicLinks();
      if (leads != real && !p.isWithin(real, leads)) return false;
    }
    return true;
  });

  @override
  Future<DiskLock?> lock(String path) => _saying(() async {
    final file = await File(path).open(mode: FileMode.append);
    try {
      await file.lock();
    } on FileSystemException catch (error) {
      final code = error.osError?.errorCode;
      final system = Platform.operatingSystem;
      if (knowsNoLocks(code, system: system)) return _RealLock(file);
      await file.close();
      if (isLockedByAnother(code, system: system)) return null;
      rethrow;
    }
    return _RealLock(file);
  });
}

final class _RealLock implements DiskLock {
  _RealLock(this._file);

  final RandomAccessFile _file;

  /// Closing the file ends the lock.
  @override
  Future<void> letGo() => _saying(_file.close);
}

final class _RealFile implements DiskFile {
  _RealFile(this._file);

  final RandomAccessFile _file;
  Future<void> _last = Future.value();

  /// Does [work] when the call before it has ended: an open file has one place
  /// where it reads and writes, and Dart refuses a second call at a time.
  Future<T> _inTurn<T>(Future<T> Function() work) {
    final before = _last;
    final ended = Completer<void>();
    _last = ended.future;
    return _saying(() async {
      await before;
      try {
        return await work();
      } finally {
        ended.complete();
      }
    });
  }

  @override
  Future<void> write(int at, Uint8List bytes) => _inTurn(() async {
    await _file.setPosition(at);
    await _file.writeFrom(bytes);
  });

  @override
  Future<Uint8List> read(int at, int count) => _inTurn(() async {
    final there = math.max(0, await _file.length() - at);
    await _file.setPosition(at);
    return _file.read(math.min(count, there));
  });

  @override
  Future<int> length() => _inTurn(_file.length);

  @override
  Future<void> cutTo(int length) => _inTurn(() async {
    if (await _file.length() > length) await _file.truncate(length);
  });

  @override
  Future<void> sync() => _inTurn(_file.flush);

  @override
  Future<void> close() => _inTurn(_file.close);
}

/// [work], with an error of the system's as a [DiskException]: the system's own
/// one shows the path.
Future<T> _saying<T>(Future<T> Function() work) async {
  try {
    return await work();
  } on FileSystemException catch (error) {
    final code = error.osError?.errorCode;
    throw DiskException(
      diskTroubleOf(code, system: Platform.operatingSystem),
      code: code,
    );
  }
}

/// [work], or null when the file or the folder isn't there.
Future<T?> _orNull<T extends Object>(Future<T> Function() work) async {
  try {
    return await _saying<T>(work);
  } on DiskException catch (error) {
    if (error.trouble == DiskTrouble.missing) return null;
    rethrow;
  }
}
