// The one scan of a folder's files for a needle (plan 3A, Tasks 3A-9 and
// 3A-10; the final fix wave, item 23): a planted key looked for in a test's
// support folder, by test/, the packages' tests and integration_test/. Beside
// it, what tells an executable or a library by its first bytes, which the
// scan can leave out (plan 3H, Ruling 3H-47).
import 'dart:convert' show latin1;
import 'dart:io';

/// The files under [root], at any depth, whose bytes, read as latin1, hold
/// [needle]: each path relative to [root], in sorted order.
///
/// latin1 reads each byte as one character, so a binary file, a database's
/// pages among them, reads whole and never fails to decode, and an ASCII
/// needle matches its own bytes wherever they sit. Only bytes count, never a
/// file's name. A link is not followed, so nothing outside [root] is read.
///
/// Every file is read by default. With [skipExecutables], a file whose first
/// bytes are an executable's or a library's ([isExecutable]) is left out,
/// read no further than them: an app's own helpers hold generic strings, such
/// as `Bearer `, in their compiled code, as SkyStream's TorrServer helper in
/// its support folder does. [executablesUnder] names the files left out.
///
/// The paths are joined with the platform's separator, as `path`'s `join`
/// gives them, and taken from [root]'s listing by their text, so this package
/// needs no `path`.
List<String> filesHolding(
  Directory root,
  String needle, {
  bool skipExecutables = false,
}) => [
  for (final (:file, :path) in _filesUnder(root))
    if (!(skipExecutables && isExecutable(file)) &&
        latin1.decode(file.readAsBytesSync()).contains(needle))
      path,
]..sort();

/// The files under [root], at any depth, whose first bytes are an
/// executable's or a library's ([isExecutable]): those [filesHolding] leaves
/// out with `skipExecutables`, each path relative to [root] as it gives them,
/// in sorted order. A link is not followed.
List<String> executablesUnder(Directory root) => [
  for (final (:file, :path) in _filesUnder(root))
    if (isExecutable(file)) path,
]..sort();

/// Whether [file]'s first bytes are an executable's or a library's
/// (Ruling 3H-47): ELF's, `7F 45 4C 46`; Mach-O's, thin, 32- or 64-bit, in
/// either byte order, `FE ED FA CE`, `FE ED FA CF`, `CE FA ED FE` and
/// `CF FA ED FE`, or fat, in either byte order, `CA FE BA BE`, `CA FE BA BF`,
/// `BE BA FE CA` and `BF BA FE CA`; or PE's, `MZ`, `4D 5A`.
///
/// Only the first four bytes are read, and a file shorter than four bytes is
/// none, whatever they are. Neither a file's name nor its mode counts.
bool isExecutable(File file) {
  final head = _firstBytes(file, 4);
  return head.length == 4 &&
      _executableMagics.any((magic) => _startsWith(head, magic));
}

/// The first bytes of an executable or a library, by its format: what
/// [isExecutable] compares a file's start with.
const _executableMagics = <List<int>>[
  [0x7F, 0x45, 0x4C, 0x46], // ELF
  [0xFE, 0xED, 0xFA, 0xCE], // Mach-O, 32-bit, big-endian
  [0xFE, 0xED, 0xFA, 0xCF], // Mach-O, 64-bit, big-endian
  [0xCE, 0xFA, 0xED, 0xFE], // Mach-O, 32-bit, little-endian
  [0xCF, 0xFA, 0xED, 0xFE], // Mach-O, 64-bit, little-endian
  [0xCA, 0xFE, 0xBA, 0xBE], // Mach-O fat, big-endian
  [0xCA, 0xFE, 0xBA, 0xBF], // Mach-O fat, 64-bit, big-endian
  [0xBE, 0xBA, 0xFE, 0xCA], // Mach-O fat, little-endian
  [0xBF, 0xBA, 0xFE, 0xCA], // Mach-O fat, 64-bit, little-endian
  [0x4D, 0x5A], // PE: `MZ`, its DOS header's
];

/// Whether [bytes] start with [prefix].
bool _startsWith(List<int> bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

/// [file]'s first [count] bytes, or all of them when it is shorter: nothing
/// past them is read.
List<int> _firstBytes(File file, int count) {
  final reader = file.openSync();
  try {
    final bytes = <int>[];
    while (bytes.length < count) {
      final read = reader.readSync(count - bytes.length);
      if (read.isEmpty) break;
      bytes.addAll(read);
    }
    return bytes;
  } finally {
    reader.closeSync();
  }
}

/// Every file under [root], at any depth, a link not followed, with its path
/// relative to [root]: [root]'s path and a separator taken off the front of
/// the path its listing gives.
List<({File file, String path})> _filesUnder(Directory root) {
  final base = root.path.endsWith(Platform.pathSeparator)
      ? root.path
      : '${root.path}${Platform.pathSeparator}';
  return [
    for (final entity in root.listSync(recursive: true, followLinks: false))
      if (entity is File)
        (
          file: entity,
          path: entity.path.startsWith(base)
              ? entity.path.substring(base.length)
              : entity.path,
        ),
  ];
}
