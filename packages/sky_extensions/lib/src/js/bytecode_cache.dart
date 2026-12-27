/// The bytecode cache (plan 2D-9, Ruling 2D-10): compiled plugin scripts, on
/// disk, so that a second open of the same plugin text parses nothing.
///
/// - **Where.** One file per key, `<dir>/<key>.qbc`. The pool is given [dir]
///   (`<support>/extensions/cache/js/`). Nothing is written into a plugin
///   folder, and nothing there is read. v2's `.qbc` files at the top of an
///   installed plugin's folder are SkyStream's catalog's to delete, at a
///   launch's first update pass (Ruling 2I-17).
/// - **The key** ([JsBytecodeCache.keyOf]) is the hex sha256 of five parts
///   joined by NULs: the wrapped script text (the manifest and the custom base
///   URL are in it), the wrapper version, the namespace, the engine's bytecode
///   version (`BC_VERSION`, the first byte of a compile) and the engine's own
///   version string (`JS_GetVersion`, Ruling 2D-37). So a changed base URL, a
///   changed namespace or another engine is a different key and a miss. The
///   string matters because an upgrade can change opcodes and keep
///   `BC_VERSION`, and old bytecode would then run in the new interpreter.
/// - **The file** opens with its key as 64 ASCII bytes, and holds the bytecode
///   after it. [JsBytecodeCache.read] gives the bytecode only when the header
///   is this key. A missing, short or mismatched file is a miss, so bytes of
///   another key or of no key never reach `evalBytes`: bytecode is trusted
///   input, and only a worker's own compile writes here.
/// - **Two guards.** The header guards the key. QuickJS-ng's own checksum
///   guards the body: it checks the whole body before it parses anything, so a
///   flipped bit or a cut body fails "checksum error", a clean fallback to
///   text. The last four bytes, the top-level line table while debug info is
///   kept, may fall outside the checksum, which they do when the body's length
///   is a multiple of four, so compiles must keep debug info.
/// - **Writes** go to `<key>.qbc.tmp`, then rename over `<key>.qbc`, so a
///   reader never sees half a file.
/// - **The sweep** ([JsBytecodeCache.sweep], Ruling 2D-38) removes what a cut
///   write or a changed plugin leaves: every `.tmp` file, and every `.qbc`
///   file not modified for 30 days. The pool runs it as an idle task, keeping
///   the keys it is writing.
/// - **The clear** ([JsBytecodeCache.clear], plan 6F) empties the cache for a
///   person who asks for the room.
///
/// Every call is async I/O: the UI isolate never blocks on the disk, and never
/// compiles (the worker does, Review Focus 5).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sky_core/sky_core.dart' show IdleContext;

/// The version of the wrapper text the pool is handed (v2's `_buildIife`
/// installer). The wrapped text is already in every key, so this works as a
/// manual cache version: raise it to retire every cached file at once, as when
/// the wrapper's meaning changes while its text does not.
const int kJsWrapperVersion = 1;

/// The cache directory of compiled plugin scripts.
final class JsBytecodeCache {
  JsBytecodeCache(this.dir);

  /// `<support>/extensions/cache/js/`. Created on the first write.
  final Directory dir;

  /// The key for a script: the hex sha256 of [source], [wrapperVersion],
  /// [namespace], [engineVersion] (`BC_VERSION`) and [engineBuild] (the
  /// engine's own version string), joined by NUL bytes (Rulings 2D-10 and
  /// 2D-37).
  static String keyOf({
    required String source,
    required int wrapperVersion,
    required String namespace,
    required int engineVersion,
    required String engineBuild,
  }) => sha256
      .convert(
        utf8.encode(
          '$source\u0000$wrapperVersion\u0000$namespace\u0000'
          '$engineVersion\u0000$engineBuild',
        ),
      )
      .toString();

  /// The bytes after the header of [key]'s file, or null when the file is
  /// missing, shorter than its header, or opens with another key.
  Future<Uint8List?> read(String key) async {
    final file = _file(key);
    final Uint8List all;
    try {
      all = await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
    final header = _header(key);
    if (all.length <= header.length) return null;
    for (var i = 0; i < header.length; i++) {
      if (all[i] != header[i]) return null;
    }
    return Uint8List.sublistView(all, header.length);
  }

  /// Writes [bytecode] as [key]'s file: to `<key>.qbc.tmp`, then renamed.
  Future<void> write(String key, Uint8List bytecode) async {
    await dir.create(recursive: true);
    final target = _file(key);
    final temporary = File('${target.path}.tmp');
    final header = _header(key);
    final out = Uint8List(header.length + bytecode.length)
      ..setAll(0, header)
      ..setAll(header.length, bytecode);
    await temporary.writeAsBytes(out, flush: true);
    await temporary.rename(target.path);
  }

  /// How long a compiled script may go unmodified before [sweep] removes it
  /// (Ruling 2D-38). A file is written once and never touched by a read, so a
  /// plugin used every day that never changes is compiled again once a month.
  static const staleAfter = Duration(days: 30);

  /// Removes what the cache holds for nothing (Ruling 2D-38):
  /// - every `.tmp` file, which a write that was cut off leaves;
  /// - every `.qbc` file modified more than [staleAfter] before [now], which
  ///   a plugin update or a changed base URL leaves.
  ///
  /// A removed file costs one compile. A file of a key that [keep] holds
  /// stays, and so does every other file in [dir], and every folder in it. A
  /// missing [dir] removes nothing.
  ///
  /// Before each file it yields to [context] when the app needs it, and it
  /// stops once the run is cancelled. It gives how many files it removed.
  Future<int> sweep({
    required DateTime now,
    bool Function(String key)? keep,
    IdleContext? context,
  }) async {
    final List<FileSystemEntity> entries;
    try {
      entries = await dir.list(followLinks: false).toList();
    } on FileSystemException {
      return 0;
    }
    var removed = 0;
    for (final entry in entries) {
      if (context != null) {
        if (context.isCancelled) break;
        if (context.shouldYield) {
          await context.yieldNow();
          if (context.isCancelled) break;
        }
      }
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (name.endsWith(_tmp)) {
        final stem = name.substring(0, name.length - _tmp.length);
        final key = stem.endsWith(_qbc)
            ? stem.substring(0, stem.length - _qbc.length)
            : stem;
        if (keep != null && keep(key)) continue;
        if (await _delete(entry)) removed++;
      } else if (name.endsWith(_qbc)) {
        final key = name.substring(0, name.length - _qbc.length);
        final stat = await entry.stat();
        if (stat.type == FileSystemEntityType.notFound) continue;
        if (now.difference(stat.modified) <= staleAfter) continue;
        // Asked after the look at its time, not before: a write of the key
        // may have begun meanwhile.
        if (keep != null && keep(key)) continue;
        if (await _delete(entry)) removed++;
      }
    }
    return removed;
  }

  /// How many bytes the cache's files take. A missing [dir] takes none.
  Future<int> totalBytes() async {
    var bytes = 0;
    for (final file in await _files()) {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.notFound) bytes += stat.size;
    }
    return bytes;
  }

  /// Deletes every compiled script, and what cut writes left. The cache goes on
  /// working: a script that is asked for next is compiled once more, and one
  /// being written in this moment is either whole afterwards or missing.
  ///
  /// A file that cannot be deleted does not keep the others: the first such
  /// error is thrown once all have been tried.
  Future<void> clear() async {
    (Object, StackTrace)? failure;
    for (final file in await _files()) {
      try {
        await file.delete();
      } on PathNotFoundException {
        // Gone already.
      } on FileSystemException catch (error, stack) {
        failure ??= (error, stack);
      }
    }
    if (failure case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// The cache's own files in [dir]: compiled scripts, and writes on their way
  /// or cut off. Any other file there is not the cache's.
  Future<List<File>> _files() async {
    try {
      return [
        await for (final entry in dir.list(followLinks: false))
          if (entry is File)
            if (entry.uri.pathSegments.last case final name
                when name.endsWith(_qbc) || name.endsWith(_tmp))
              entry,
      ];
    } on PathNotFoundException {
      return const [];
    }
  }

  /// Deletes [file], and says whether it did: one already gone is no error.
  static Future<bool> _delete(File file) async {
    try {
      await file.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static const _qbc = '.qbc';
  static const _tmp = '.tmp';

  /// Deletes [key]'s file. A file that is not there is no error.
  Future<void> remove(String key) async {
    try {
      await _file(key).delete();
    } on FileSystemException {
      // Gone already.
    }
  }

  File _file(String key) => File('${dir.path}/${_safe(key)}.qbc');

  Uint8List _header(String key) => Uint8List.fromList(ascii.encode(_safe(key)));

  /// [key], once it is known to be a hex digest: a key is a file name, and
  /// must never name another path.
  static String _safe(String key) {
    if (!_hex.hasMatch(key)) throw ArgumentError.value(key, 'key', 'not hex');
    return key;
  }

  static final _hex = RegExp(r'^[0-9a-f]{64}$');
}
