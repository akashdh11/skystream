import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A disk with a few files, for a clock that stands: the real one would answer on
/// the real clock. What runs in `IOOverrides.runWithIOOverrides(…, disk)` finds
/// it in place of the real one.
final class MadeUpDisk extends IOOverrides {
  /// What is on it, by path.
  final Map<String, List<int>> files = {};

  /// Until such a one ends, nothing comes of the file with this path.
  final Map<String, Completer<void>> gates = {};

  /// The files that were read, in order, and those that were written.
  final List<String> read = [];
  final List<String> written = [];

  /// Whether nothing more goes on it.
  bool isFull = false;

  /// The folders that were made, but for temporary ones.
  final Set<String> folders = {};

  int _folders = 0;

  /// The files that somebody has put into the folder for temporary ones.
  Iterable<String> get temporary =>
      files.keys.where((path) => path.startsWith('/tmp/'));

  @override
  File createFile(String path) => _File(this, path);

  @override
  Directory createDirectory(String path) => _Folder(this, path);

  @override
  Directory getSystemTempDirectory() => _Folder(this, '/tmp');
}

final class _File implements File {
  _File(this._disk, this.path);

  final MadeUpDisk _disk;

  @override
  final String path;

  @override
  Stream<List<int>> openRead([int? start, int? end]) async* {
    _disk.read.add(path);
    await _disk.gates[path]?.future;
    yield _disk.files[path] ?? (throw FileSystemException('Not there', path));
  }

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    if (_disk.isFull) throw FileSystemException('No room', path);
    _disk.written.add(path);
    _disk.files[path] = Uint8List.fromList(bytes);
    return this;
  }

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    final bytes = await openRead().expand((bytes) => bytes).toList();
    try {
      return encoding.decode(bytes);
    } on FormatException {
      throw FileSystemException('Not a text', path);
    }
  }

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => writeAsBytes(encoding.encode(contents));

  @override
  Future<File> rename(String newPath) async {
    _disk.files[newPath] =
        _disk.files.remove(path) ??
        (throw FileSystemException('Not there', path));
    return _File(_disk, newPath);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Folder implements Directory {
  _Folder(this._disk, this.path);

  final MadeUpDisk _disk;

  @override
  final String path;

  @override
  Future<Directory> create({bool recursive = false}) async {
    if (_disk.isFull) throw FileSystemException('No room', path);
    _disk.folders.add(path);
    return this;
  }

  @override
  Future<Directory> createTemp([String? prefix]) async {
    if (_disk.isFull) throw FileSystemException('No room', path);
    return _Folder(_disk, '$path/${prefix ?? ''}${++_disk._folders}');
  }

  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) => const Stream.empty();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    _disk.files.removeWhere((file, _) => file.startsWith('$path/'));
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
