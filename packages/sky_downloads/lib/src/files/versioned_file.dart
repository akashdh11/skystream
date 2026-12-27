import 'dart:convert';
import 'dart:typed_data';

import '../plain.dart';

/// What is in one of the engine's two files.
sealed class FileRead<T extends Object> {
  const FileRead();
}

/// It could be read.
final class FileFound<T extends Object> extends FileRead<T> {
  const FileFound(this.value);

  final T value;
}

/// There is no such file.
final class FileMissing<T extends Object> extends FileRead<T> {
  const FileMissing();
}

/// It is there and says nothing: cut off, damaged, or not one of ours. That
/// proves nothing about the film, and no part is deleted for it.
final class FileBroken<T extends Object> extends FileRead<T> {
  const FileBroken();
}

/// A newer app wrote it. This one can't know what it means, so it neither goes
/// on with the download nor writes over the file.
final class FileNewer<T extends Object> extends FileRead<T> {
  const FileNewer();
}

/// The bytes of a file that holds [plain] in the form of [version].
Uint8List versionedBytes(int version, Map<String, Object?> plain) =>
    utf8.encode(jsonEncode({'version': version, ...plain}));

/// What stands in [bytes], or [FileMissing] when there are none. [read] makes
/// the value of a plain form of [version].
///
/// Nothing is thrown, whatever stands there, and nothing of it is shown.
FileRead<T> readVersioned<T extends Object>(
  Uint8List? bytes, {
  required int version,
  required T Function(Object? plain) read,
}) {
  if (bytes == null) return const FileMissing();
  final Object? plain;
  try {
    plain = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    // Its text would show a piece of the file, and with it a link.
    return const FileBroken();
  }
  if (plain is! Map) return const FileBroken();
  final written = plain['version'];
  if (written is! int || written < 1) return const FileBroken();
  if (written > version) return const FileNewer();
  try {
    return FileFound(read(plain));
  } on NotReadable {
    return const FileBroken();
  }
}
