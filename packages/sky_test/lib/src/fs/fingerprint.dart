import 'dart:io';

import 'package:crypto/crypto.dart';

/// What [dir] holds, as a map that a test takes before and after the code under
/// test has run and compares: every file under [dir], recursively, by its path
/// relative to [dir], mapped to a line with the file's length, modified time
/// and SHA-256.
///
/// The paths use `/` on every platform, and the map lists them in order. Two
/// fingerprints of an untouched tree are equal. Each of these makes them
/// differ: a file's bytes changed, even to the same length and with its
/// modified time put back; a file's length; a file's modified time; a file
/// added, removed or renamed.
///
/// Only files are entries. A directory that is added or removed leaves no
/// trace of its own, and a link is not followed or listed.
///
/// Throws an [ArgumentError] when [dir] does not exist, so that a wrong path
/// cannot pass for an empty tree.
Future<Map<String, String>> fingerprint(Directory dir) async {
  if (!await dir.exists()) {
    throw ArgumentError.value(dir.path, 'dir', 'is not an existing directory');
  }
  final files = <String, File>{};
  await for (final entity in dir.list(recursive: true, followLinks: false)) {
    if (entity is File) files[_relativePath(dir, entity)] = entity;
  }
  final fingerprints = <String, String>{};
  for (final path in files.keys.toList()..sort()) {
    final file = files[path]!;
    final length = await file.length();
    final modified = await file.lastModified();
    final digest = await sha256.bind(file.openRead()).first;
    fingerprints[path] =
        '$length bytes, modified ${modified.toUtc().toIso8601String()}, '
        'sha256 $digest';
  }
  return fingerprints;
}

/// [file]'s path below [dir], separated by `/`. The listing of a directory
/// builds its entries' paths from the path it was given, so [dir]'s path is
/// the start of every one of them, with or without a trailing separator.
String _relativePath(Directory dir, File file) {
  var relative = file.path.substring(dir.path.length);
  while (relative.startsWith(Platform.pathSeparator)) {
    relative = relative.substring(1);
  }
  return Platform.isWindows ? relative.replaceAll(r'\', '/') : relative;
}
