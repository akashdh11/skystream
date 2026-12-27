// The scan of a folder's files for a needle (plan 3A, Task 3A-10; the final
// fix wave, item 23): what the device suite and the host tests look for a
// planted key with, in a test's support folder. And what tells an executable
// or a library by its first bytes, which the scan can leave out (plan 3H,
// Ruling 3H-47).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// What the scan looks for: a made-up token, as a planted key is, though none
/// of the tests' keys, since a file below is named after it.
const _needle = 'made-up-needle-3a10';

/// What Ruling 3H-47's cases look for: a generic string, as `Bearer ` is,
/// which an executable's compiled code may hold. No secret, and no file is
/// named after it.
const _generic = 'generic-needle-3h47';

/// Each magic Ruling 3H-47 reads as an executable's or a library's, by its
/// format: ELF's; Mach-O's, thin, 32- or 64-bit, in either byte order, and
/// fat, in either byte order; and PE's `MZ`.
const _magics = <(String, List<int>)>[
  ('ELF', [0x7F, 0x45, 0x4C, 0x46]),
  ('Mach-O, 32-bit, big-endian', [0xFE, 0xED, 0xFA, 0xCE]),
  ('Mach-O, 64-bit, big-endian', [0xFE, 0xED, 0xFA, 0xCF]),
  ('Mach-O, 32-bit, little-endian', [0xCE, 0xFA, 0xED, 0xFE]),
  ('Mach-O, 64-bit, little-endian', [0xCF, 0xFA, 0xED, 0xFE]),
  ('Mach-O fat, big-endian', [0xCA, 0xFE, 0xBA, 0xBE]),
  ('Mach-O fat, 64-bit, big-endian', [0xCA, 0xFE, 0xBA, 0xBF]),
  ('Mach-O fat, little-endian', [0xBE, 0xBA, 0xFE, 0xCA]),
  ('Mach-O fat, 64-bit, little-endian', [0xBF, 0xBA, 0xFE, 0xCA]),
  ('PE', [0x4D, 0x5A]),
];

/// [parts] joined as the platform joins a path.
String _join(List<String> parts) => parts.join(Platform.pathSeparator);

/// [bytes] as hex pairs, `7F 45 4C 46`: how a reason names a file's start.
String _hex(List<int> bytes) => [
  for (final byte in bytes)
    byte.toRadixString(16).padLeft(2, '0').toUpperCase(),
].join(' ');

/// A new folder in the system's temp, deleted when the test ends.
Directory _tempRoot(String prefix) {
  final root = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() => root.deleteSync(recursive: true));
  return root;
}

/// [bytes] written to [path] under [root], its folders made first.
File _write(Directory root, List<String> path, List<int> bytes) =>
    File(_join([root.path, ...path]))
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);

/// A support folder as the device suite's end may find one (Ruling 3H-47):
/// three executables or libraries, a thin Mach-O as the app's TorrServer
/// helper is, an ELF library and a PE, each holding [_generic] in its body as
/// the helper holds `Bearer ` in its compiled code; and two data files holding
/// it, a log and a SQLite database.
Directory _supportFolder() {
  final root = _tempRoot('files_holding_executables_');
  final body = ascii.encode(' compiled code, $_generic, more code ');
  _write(
    root,
    ['TorrServer-darwin-arm64'],
    [
      0xCF, 0xFA, 0xED, 0xFE, 0x0C, 0x00, 0x00, 0x01, //
      ...body,
    ],
  );
  _write(
    root,
    ['lib', 'libhelper.so'],
    [
      0x7F, 0x45, 0x4C, 0x46, 0x02, 0x01, 0x01, 0x00, //
      ...body,
    ],
  );
  _write(
    root,
    ['bin', 'helper.exe'],
    [
      0x4D, 0x5A, 0x90, 0x00, 0x03, 0x00, 0x00, 0x00, //
      ...body,
    ],
  );
  _write(root, ['logs', 'run.log'], utf8.encode('one line\n$_generic\n'));
  _write(
    root,
    ['app.db'],
    [
      ...ascii.encode('SQLite format 3\u0000'),
      0x10, 0x00, //
      ...body,
    ],
  );
  return root;
}

void main() {
  test('filesHolding finds a needle in a nested file, a binary one included, '
      'and nothing elsewhere', () {
    final root = Directory.systemTemp.createTempSync('files_holding_');
    addTearDown(() => root.deleteSync(recursive: true));
    void write(List<String> path, List<int> bytes) => (File(
      _join([root.path, ...path]),
    )..createSync(recursive: true)).writeAsBytesSync(bytes);

    // Two files hold it: a text file two folders down, and a binary one whose
    // other bytes are no UTF-8, as a database's pages are not.
    write(['a', 'b', 'nested.log'], utf8.encode('one line\n$_needle\n'));
    write(
      ['a', 'blob.db'],
      [
        0x00, 0xFF, 0xFE, 0xC3, //
        ...ascii.encode(_needle),
        0x80, 0xFC, 0x00,
      ],
    );
    // None of these does: a near miss, a binary file without it, an empty
    // file, and a file named after it whose bytes don't hold it.
    write(['top.txt'], ascii.encode(_needle.substring(1)));
    write(['a', 'b', 'other.db'], [0xFF, 0x00, 0xFE, 0x10]);
    write(['empty'], const []);
    write(['c', _needle], ascii.encode('a name is no content'));

    expect(filesHolding(root, _needle), [
      _join(['a', 'b', 'nested.log']),
      _join(['a', 'blob.db']),
    ]);
    expect(filesHolding(root, 'absent from every file'), isEmpty);
    // Each byte is one character, latin1's: 0xFC is ü, which no UTF-8 reading
    // of a lone 0xFC gives.
    expect(filesHolding(root, '\u00FC'), [
      _join(['a', 'blob.db']),
    ]);
    // A root given with its separator at the end reads the same.
    expect(
      filesHolding(Directory('${root.path}${Platform.pathSeparator}'), _needle),
      hasLength(2),
    );
  });

  test(
    'filesHolding follows no link, so nothing outside its root is '
    'read',
    skip: Platform.isWindows ? 'a link needs a privilege' : false,
    () {
      final root = Directory.systemTemp.createTempSync('files_holding_root_');
      final outside = Directory.systemTemp.createTempSync('files_holding_out_');
      addTearDown(() {
        root.deleteSync(recursive: true);
        outside.deleteSync(recursive: true);
      });
      File(_join([outside.path, 'held.txt'])).writeAsStringSync(_needle);
      Link(_join([root.path, 'away'])).createSync(outside.path);
      Link(_join([root.path, 'file-away']))
          .createSync(_join([outside.path, 'held.txt']));

      expect(filesHolding(root, _needle), isEmpty);
    },
  );

  test("isExecutable reads each magic, as a file's first bytes, as an "
      "executable's or a library's, at four bytes in all and longer", () {
    final root = _tempRoot('is_executable_');
    for (final (index, (name, magic)) in _magics.indexed) {
      // Four bytes in all, the most it reads: the magic, and after PE's two
      // the DOS header's next two, as a real one has. Then the same with a
      // body after them.
      final four = [...magic, 0x90, 0x00].sublist(0, 4);
      final atFour = _write(root, ['magic-$index'], four);
      final longer = _write(
        root,
        ['magic-$index-long'],
        [...four, 0x00, 0x00, 0x00, 0x00, ...ascii.encode(_generic)],
      );

      expect(
        isExecutable(atFour),
        isTrue,
        reason: '$name, ${_hex(four)}: four bytes in all',
      );
      expect(
        isExecutable(longer),
        isTrue,
        reason: '$name, ${_hex(four)}: a body after them',
      );
    }
  });

  test('isExecutable reads none of these as one: a text file, an empty file, '
      'files shorter than four bytes, a SQLite database, a PNG, a JSON, a '
      'Hive box, and a magic past the first bytes', () {
    final root = _tempRoot('not_executable_');
    final others = <(String, List<int>)>[
      ('a text file', utf8.encode('one line\nanother line\n')),
      ('an empty file', const []),
      // A magic's start, cut short: PE's magic needs no more than two bytes,
      // but no file under four bytes is one.
      ("PE's magic alone, two bytes", const [0x4D, 0x5A]),
      ("PE's magic and one byte more, three bytes", const [0x4D, 0x5A, 0x90]),
      ("ELF's magic but its last byte, three bytes", const [0x7F, 0x45, 0x4C]),
      ("a Mach-O magic's first byte alone", const [0xCF]),
      (
        'a SQLite database',
        [
          ...ascii.encode('SQLite format 3\u0000'),
          0x10, 0x00, 0x01, 0x01, //
        ],
      ),
      (
        'a PNG',
        const [
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        ],
      ),
      ('a JSON', utf8.encode('{"cards":6,"left_out":1}')),
      // The app keeps its Hive boxes in its support folder: a box starts with
      // its first frame's length, a little-endian uint32.
      (
        'a Hive box, its first frame 29 bytes long',
        [
          0x1D, 0x00, 0x00, 0x00, 0x01, 0x05, //
          ...ascii.encode('theme'),
        ],
      ),
      (
        "a data file holding ELF's magic past its first bytes",
        const [
          0x00, 0x00, 0x00, 0x00, 0x7F, 0x45, 0x4C, 0x46, //
        ],
      ),
    ];
    for (final (index, (name, bytes)) in others.indexed) {
      final start = bytes.isEmpty ? 'nothing' : _hex(bytes.take(4).toList());
      expect(
        isExecutable(_write(root, ['other-$index'], bytes)),
        isFalse,
        reason:
            '$name, starting $start, is neither an executable nor a library',
      );
    }
  });

  test('filesHolding, executables left out, skips a needle in an executable '
      'or a library and finds it in any other file; executablesUnder names '
      'the files it skips', () {
    final root = _supportFolder();

    expect(filesHolding(root, _generic, skipExecutables: true), [
      _join(['app.db']),
      _join(['logs', 'run.log']),
    ]);
    expect(executablesUnder(root), [
      _join(['TorrServer-darwin-arm64']),
      _join(['bin', 'helper.exe']),
      _join(['lib', 'libhelper.so']),
    ]);
  });

  test('filesHolding by default reads every file, executables and libraries '
      'among them', () {
    final root = _supportFolder();
    final every = [
      _join(['TorrServer-darwin-arm64']),
      _join(['app.db']),
      _join(['bin', 'helper.exe']),
      _join(['lib', 'libhelper.so']),
      _join(['logs', 'run.log']),
    ];

    expect(filesHolding(root, _generic), every);
    expect(filesHolding(root, _generic, skipExecutables: false), every);
  });
}
