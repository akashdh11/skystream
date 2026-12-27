import 'dart:async' show StreamConsumer;
import 'dart:convert' show Encoding, utf8;
import 'dart:io' as io show File, Directory, Link;

import 'package:file/file.dart' hide FileSystem;
import 'package:file/file.dart' as f show FileSystem;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show FileSystem;

/// The files of [_files], of which one that is being written is there whole or
/// not at all.
///
/// The cache library writes a download to a new file as it comes, and makes a
/// record of it once all of it is there. A download that breaks off, or that
/// `SkyImageFileService` stops for its size, leaves the library with a piece that
/// has no record. Nothing would ever find it: not the trim, and not Settings'
/// Clear cache. So the piece goes when the writing fails.
class WholeFileSystem implements FileSystem {
  WholeFileSystem(this._files);

  final FileSystem _files;

  @override
  Future<File> createFile(String name) async =>
      _WholeFile(await _files.createFile(name));
}

class _WholeFile extends ForwardingFileSystemEntity<File, io.File>
    with ForwardingFile {
  _WholeFile(this.delegate);

  @override
  final File delegate;

  @override
  f.FileSystem get fileSystem => delegate.fileSystem;

  @override
  File wrapFile(io.File delegate) => _WholeFile(fileSystem.file(delegate.path));

  @override
  Directory wrapDirectory(io.Directory delegate) =>
      fileSystem.directory(delegate.path);

  @override
  Link wrapLink(io.Link delegate) => fileSystem.link(delegate.path);

  @override
  IOSink openWrite({
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
  }) => IOSink(
    _WholeOrNothing(delegate, delegate.openWrite(mode: mode)),
    encoding: encoding,
  );
}

/// Writes to [_file] through [_sink], and deletes it when that fails.
class _WholeOrNothing implements StreamConsumer<List<int>> {
  _WholeOrNothing(this._file, this._sink);

  final File _file;
  final IOSink _sink;

  @override
  Future<void> addStream(Stream<List<int>> stream) =>
      _orNothing(() => _sink.addStream(stream));

  @override
  Future<void> close() => _orNothing(_sink.close);

  Future<void> _orNothing(Future<void> Function() write) async {
    try {
      await write();
    } catch (_) {
      // Whatever comes of either step, the failure to report is the writing's.
      try {
        await _sink.close();
      } catch (_) {}
      await _delete();
      rethrow;
    }
  }

  /// Windows deletes no file that is open. After a failure dart:io closes it by
  /// itself, and the sink's own `close` doesn't wait for that.
  Future<void> _delete() async {
    for (var tries = 0; tries < 3; tries++) {
      try {
        if (tries > 0) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (await _file.exists()) await _file.delete();
        return;
      } catch (_) {}
    }
  }
}
