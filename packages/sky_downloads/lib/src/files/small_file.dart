import 'dart:typed_data';

import 'engine_disk.dart';

/// Replaces the file [path] by one that holds [bytes], so that a kill or a
/// power cut at any moment leaves the old one or the new one, whole.
///
/// When this returns, the new one is there for good. When it throws, either of
/// the two may be there, now or after a power cut.
///
/// In this order: a file beside it is written and synced, then renamed over it,
/// and then synced once more. Only the last step makes the rename itself last:
/// without it a power cut can bring the old file back.
Future<void> replaceSmallFile(
  EngineDisk disk,
  String path,
  Uint8List bytes,
) async {
  final beside = besideSmallFile(path);
  try {
    final file = await disk.open(beside, create: true);
    try {
      await file.cutTo(0);
      await file.write(0, bytes);
      await file.sync();
    } finally {
      await file.close();
    }
    await _patiently(() => disk.rename(beside, path));
  } on Object {
    try {
      await disk.delete(beside);
    } on Object {
      // What counts is the first error. The next try writes over this file.
    }
    rethrow;
  }
  await makeSmallFileLast(disk, path);
}

/// Does [work], and tries it again for a moment when somebody has a file of it
/// open: on Windows a virus scanner looks at each new one, also right after it
/// got its name.
Future<T> _patiently<T>(Future<T> Function() work) async {
  for (var tries = 1; ; tries++) {
    try {
      return await work();
    } on DiskException catch (error) {
      if (error.trouble != DiskTrouble.heldUp &&
              error.trouble != DiskTrouble.refused ||
          tries >= _triesMost) {
        rethrow;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 20) * tries);
  }
}

/// With the waits between them that is a second.
const int _triesMost = 10;

/// The file that [replaceSmallFile] writes first. Nobody reads it.
String besideSmallFile(String path) => '$path.new';

/// Makes the file [path] and its name last. After a kill nobody knows whether
/// the last step of [replaceSmallFile] was still done.
Future<void> makeSmallFileLast(EngineDisk disk, String path) async {
  final file = await _patiently(() => disk.open(path, create: false));
  try {
    await file.sync();
  } finally {
    await file.close();
  }
}
