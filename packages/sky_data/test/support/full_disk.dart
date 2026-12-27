import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart' show Fake;

/// A device on which files can't be written, or not be put in another's place,
/// as [run] sees it. Everything else about its files is real.
class FullDisk {
  /// Whether there is no room left: a write takes half of its text, as a real
  /// one does, and fails with the system's word for it.
  bool isFull = false;

  /// The name of the one file there is no room for, if it is that one alone.
  String? isFullFor;

  /// Whether no file takes the place of another, as on Windows while somebody
  /// has that one open.
  bool isHeld = false;

  /// The names of the files that were written whole or in part, in order.
  final List<String> written = [];

  /// Runs [body] on it.
  Future<T> run<T>(Future<T> Function() body) => IOOverrides.runZoned(
    body,
    createFile: (path) => _DiskFile(this, _real(path)),
  );

  static File _real(String path) => Zone.root.run(() => File(path));
}

class _DiskFile extends Fake implements File {
  _DiskFile(this._disk, this._file);

  final FullDisk _disk;
  final File _file;

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    final name = _file.uri.pathSegments.last;
    _disk.written.add(name);
    if (!_disk.isFull && _disk.isFullFor != name) {
      return _file.writeAsString(contents, flush: flush);
    }
    await _file.writeAsString(contents.substring(0, contents.length ~/ 2));
    throw _noRoom;
  }

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    final name = _file.uri.pathSegments.last;
    _disk.written.add(name);
    if (!_disk.isFull && _disk.isFullFor != name) {
      return _file.writeAsBytes(bytes, flush: flush);
    }
    await _file.writeAsBytes(bytes.sublist(0, bytes.length ~/ 2));
    throw _noRoom;
  }

  FileSystemException get _noRoom => FileSystemException(
    'writeFrom failed',
    path,
    OSError('No space left on device', Platform.isWindows ? 112 : 28),
  );

  @override
  Future<File> rename(String newPath) async => _disk.isHeld
      ? throw FileSystemException('Cannot rename', path, const OSError('', 5))
      : _file.rename(newPath);

  @override
  File renameSync(String newPath) => _disk.isHeld
      ? throw FileSystemException('Cannot rename', path, const OSError('', 5))
      : _file.renameSync(newPath);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _file.delete(recursive: recursive);

  @override
  String get path => _file.path;

  @override
  Uri get uri => _file.uri;

  @override
  Directory get parent => _file.parent;

  @override
  bool existsSync() => _file.existsSync();

  @override
  Future<bool> exists() => _file.exists();

  @override
  int lengthSync() => _file.lengthSync();

  @override
  Future<int> length() => _file.length();

  @override
  Uint8List readAsBytesSync() => _file.readAsBytesSync();

  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();

  @override
  String readAsStringSync({Encoding encoding = utf8}) =>
      _file.readAsStringSync(encoding: encoding);

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _file.readAsString(encoding: encoding);

  @override
  void deleteSync({bool recursive = false}) =>
      _file.deleteSync(recursive: recursive);

  @override
  FileStat statSync() => _file.statSync();

  @override
  Future<FileStat> stat() => _file.stat();

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      _file.open(mode: mode);

  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) =>
      _file.openSync(mode: mode);
}
