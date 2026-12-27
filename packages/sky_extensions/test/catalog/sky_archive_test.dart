// A SkyStream plugin's `.sky` archive, unpacked safely (plan 2H-6, Rulings
// 2H-7 and 2H-39, Review Focus 2): its central directory is read first, and
// more than 4,096 entries, a symbolic link, a name that leaves its folder or
// that some system cannot keep, two entries that are one place, a meta.json
// folder, and sizes past 32 MiB are refused before the decoder reads an
// entry; the decoder's own bounds are checked again before anything
// inflates; an archive without plugin.json and plugin.js, or whose
// plugin.json names another plugin, is refused before anything is written;
// each file then inflates straight to disk, bounded by its size; and the
// worker writes the meta.json the row's details copy.
//
// Every archive is zipped here, by the test, with `archive`'s ZipEncoder; a
// name ZipEncoder will not write (`a\b`) or a size it will not lie about is
// patched into its bytes, and what no patch can make is forged
// (forged_zip.dart). Ported from v2's
// test/core/extensions/plugin_storage_service_test.dart (containment: each
// escaping entry name is refused) and plugin_install_source_test.dart (a
// listed-name mismatch is refused before disk).
@Timeout(Duration(seconds: 180))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/sky_archive.dart'
    show
        debugSkyArchiveInflatedBytes,
        debugSkyArchiveUnpackedOn,
        isTooLongForFileSystem;

import 'forged_zip.dart';

const _pkg = 'com.example.alpha';
const _js = 'function init() { return 1; }';
const _repo = 'https://a.test/repo.json';
final _at = DateTime.utc(2026, 11, 18, 12);

/// A `.sky` holding a `plugin.json` of [manifest] (unless [manifest] is
/// null), a `plugin.js` of [js] (unless null), and [files], each by name.
Uint8List _sky({
  Map<String, Object?>? manifest = const {
    'packageName': _pkg,
    'name': 'Alpha',
    'version': 1,
  },
  String? js = _js,
  Map<String, List<int>> files = const {},
  List<ArchiveFile> extra = const [],
}) {
  final archive = Archive();
  if (manifest != null) {
    archive.add(ArchiveFile.string('plugin.json', jsonEncode(manifest)));
  }
  if (js != null) archive.add(ArchiveFile.string('plugin.js', js));
  for (final MapEntry(key: name, value: bytes) in files.entries) {
    archive.add(ArchiveFile.bytes(name, bytes));
  }
  extra.forEach(archive.add);
  return ZipEncoder().encodeBytes(archive);
}

/// [bytes] with every occurrence of [from] replaced by [to], each a run of
/// ASCII bytes of one length: a name ZipEncoder would not write.
Uint8List _patchName(Uint8List bytes, String from, String to) {
  final a = ascii.encode(from);
  final b = ascii.encode(to);
  expect(a.length, b.length);
  final out = Uint8List.fromList(bytes);
  var patched = 0;
  for (var i = 0; i + a.length <= out.length; i++) {
    var hit = true;
    for (var j = 0; j < a.length && hit; j++) {
      hit = out[i + j] == a[j];
    }
    if (!hit) continue;
    out.setRange(i, i + b.length, b);
    patched++;
  }
  expect(patched, 2, reason: 'the local and the central header');
  return out;
}

/// [bytes] with the uncompressed size of the entry [name] set to [size] in
/// its central header and its local one: a header that lies.
Uint8List _patchSize(Uint8List bytes, String name, int size) {
  final out = Uint8List.fromList(bytes);
  final data = ByteData.sublistView(out);
  final wanted = ascii.encode(name);
  var patched = false;
  for (var at = 0; at + 46 <= out.length; at++) {
    if (data.getUint32(at, Endian.little) != 0x02014b50) continue;
    final nameLength = data.getUint16(at + 28, Endian.little);
    final found = out.sublist(at + 46, at + 46 + nameLength);
    if (!_sameBytes(found, wanted)) continue;
    data.setUint32(at + 24, size, Endian.little);
    final local = data.getUint32(at + 42, Endian.little);
    data.setUint32(local + 22, size, Endian.little);
    patched = true;
  }
  expect(patched, isTrue);
  return out;
}

/// Whether [a] and [b] hold the same bytes.
bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A plugin.json and a plugin.js, forged.
List<ForgedEntry> _forgedPlugin() => [
  ForgedEntry(
    'plugin.json',
    data: utf8.encode(jsonEncode({'packageName': _pkg, 'version': 1})),
  ),
  ForgedEntry('plugin.js', data: utf8.encode(_js)),
];

const _outside = 'an entry names a place outside its folder';
const _unportable = 'an entry has a name some systems cannot keep';
const _onePlace = 'two entries are one place, ignoring case';
const _fileAndFolder = 'an entry is both a file and a folder';

void main() {
  late Directory root;
  late Directory into;

  setUp(() {
    root = Directory.systemTemp.createTempSync('sky_archive_');
    into = Directory('${root.path}/.tmp-install-$_pkg-1');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// Every path under [root], with a file's text: what the test compares.
  Map<String, String> tree() => {
    for (final entity in root.listSync(recursive: true))
      entity.path.substring(root.path.length + 1).replaceAll(r'\', '/'):
          entity is File ? entity.readAsStringSync() : '(folder)',
  };

  Future<SkyArchive> unpack(
    Uint8List bytes, {
    String listedName = _pkg,
    bool installed = false,
  }) => unpackSkyArchive(
    bytes,
    into: into,
    listedName: listedName,
    repositoryId: 'repo.a.test',
    repositoryUrl: _repo,
    at: _at,
    installed: installed,
  );

  Future<Object> refused(
    Uint8List bytes, {
    String listedName = _pkg,
    bool installed = false,
  }) async {
    try {
      await unpack(bytes, listedName: listedName, installed: installed);
    } on Object catch (error) {
      return error;
    }
    fail('it unpacked');
  }

  /// Expects [bytes] refused as a bad archive for [cause], before anything
  /// inflated or was written.
  Future<void> refusedFirst(
    Uint8List bytes,
    String cause, {
    String? reason,
  }) async {
    final error = await refused(bytes);
    expect(error, isA<CatalogBadArchive>(), reason: reason);
    expect((error as CatalogBadArchive).cause, cause, reason: reason);
    expect(error.fault.code, CatalogFaultCode.badDownload, reason: reason);
    expect(error.subject, 'skystream:$_pkg', reason: reason);
    expect(debugSkyArchiveInflatedBytes, 0, reason: reason);
    expect(tree(), isEmpty, reason: reason);
  }

  group('a good archive', () {
    test('unpacks into its folder, writes its meta.json, and says what it '
        'is', () async {
      final archive = await unpack(
        _sky(
          files: {
            'assets/icon.png': [1, 2, 3],
          },
        ),
      );

      final sha = sha256.convert(utf8.encode(_js)).toString();
      expect(archive.packageName, _pkg);
      expect(archive.name, 'Alpha');
      expect(archive.scriptSha256, sha);
      expect(File('${into.path}/plugin.js').readAsStringSync(), _js);
      expect(File('${into.path}/assets/icon.png').readAsBytesSync(), [1, 2, 3]);
      expect(File('${into.path}/plugin.json').existsSync(), isTrue);
      expect(
        File('${into.path}/meta.json').readAsStringSync(),
        archive.metaJson,
      );
      expect(jsonDecode(archive.metaJson), {
        'packageName': _pkg,
        'name': 'Alpha',
        'version': 1,
        'repositoryId': 'repo.a.test',
        'repositoryUrl': _repo,
        'installSha256': sha,
        'installSha256At': '2026-11-18T12:00:00.000Z',
      });
      expect(debugSkyArchiveUnpackedOn, 'sky-archive');
      final plugin = jsonEncode({
        'packageName': _pkg,
        'name': 'Alpha',
        'version': 1,
      });
      expect(debugSkyArchiveInflatedBytes, plugin.length + _js.length + 3);
    });

    test(
      "meta.json's own fields never stand in for the repository's",
      () async {
        final archive = await unpack(
          _sky(
            manifest: {
              'packageName': _pkg,
              'name': 7,
              'repositoryId': 'evil',
              'repositoryUrl': 'https://evil.test/repo.json',
              'installSha256': 'feed',
              'extra': [1, 2],
            },
          ),
        );
        final meta = jsonDecode(archive.metaJson) as Map<String, Object?>;
        expect(meta['repositoryId'], 'repo.a.test');
        expect(meta['repositoryUrl'], _repo);
        expect(meta['installSha256'], archive.scriptSha256);
        expect(meta['extra'], [1, 2]);
        expect(archive.name, isNull, reason: 'a name that is no text');
      },
    );

    test('an id-only plugin.json is the plugin its id names', () async {
      final archive = await unpack(
        _sky(manifest: {'id': _pkg, 'name': 'Alpha'}),
      );
      expect(archive.packageName, _pkg);
      expect(jsonDecode(archive.metaJson), containsPair('packageName', _pkg));
    });

    test('a packageName wins over an id', () async {
      final archive = await unpack(
        _sky(manifest: {'packageName': _pkg, 'id': 'com.example.other'}),
      );
      expect(archive.packageName, _pkg);
    });

    test('a version that is absent is read', () async {
      await unpack(_sky(manifest: {'packageName': _pkg}));
      expect(File('${into.path}/plugin.js').existsSync(), isTrue);
    });

    test('declared sizes of exactly 32 MiB unpack', () async {
      final json = jsonEncode({'packageName': _pkg});
      final rest = kSkyArchiveMaxUnpackedBytes - json.length - _js.length;
      final archive = await unpack(
        _sky(
          manifest: {'packageName': _pkg},
          files: {'zeros.bin': Uint8List(rest)},
        ),
      );
      expect(archive.packageName, _pkg);
      expect(File('${into.path}/zeros.bin').lengthSync(), rest);
      expect(debugSkyArchiveInflatedBytes, kSkyArchiveMaxUnpackedBytes);
    });

    test('its own meta.json, in any case, is not written; the catalog '
        "writes its own", () async {
      for (final name in ['meta.json', 'META.JSON']) {
        final archive = await unpack(
          _sky(
            files: {name: utf8.encode('{"repositoryUrl":"https://evil.test"}')},
          ),
        );
        final names = [
          for (final entity in into.listSync()) entity.uri.pathSegments.last,
        ]..sort();
        expect(names, ['meta.json', 'plugin.js', 'plugin.json'], reason: name);
        expect(
          File('${into.path}/meta.json').readAsStringSync(),
          archive.metaJson,
          reason: name,
        );
        into.deleteSync(recursive: true);
      }
    });

    test('4,096 entries unpack', () async {
      await unpack(
        _sky(
          files: {
            for (var i = 0; i < kSkyArchiveMaxEntries - 2; i++)
              'f/$i.txt': [0x78],
          },
        ),
      );
      expect(Directory('${into.path}/f').listSync(), hasLength(4094));
    });

    test('a folder its attributes alone make one, as the decoder reads it, '
        'holds files', () async {
      await unpack(
        forgeZip([
          ..._forgedPlugin(),
          // DOS's folder attribute, and Unix's folder mode, no slash.
          const ForgedEntry('dos', madeBy: 0x0014, attributes: 0x10),
          const ForgedEntry('unix', attributes: 0x41ED << 16),
          ForgedEntry('dos/a.js', data: utf8.encode('a')),
          ForgedEntry('unix/b.js', data: utf8.encode('b')),
        ]),
      );
      expect(File('${into.path}/dos/a.js').readAsStringSync(), 'a');
      expect(File('${into.path}/unix/b.js').readAsStringSync(), 'b');
    });

    test('a local name that differs from the central one is not the name '
        'written', () async {
      await unpack(
        forgeZip([
          ..._forgedPlugin(),
          ForgedEntry(
            'ok/evil.js',
            data: utf8.encode('x'),
            localName: '../evil.js',
          ),
        ]),
      );
      expect(File('${into.path}/ok/evil.js').readAsStringSync(), 'x');
      expect(File('${root.path}/evil.js').existsSync(), isFalse);
    });
  });

  // Review Focus 2: each refused typed, the directory's refusals before
  // anything inflates, nothing outside the staging folder.
  group('a hostile archive', () {
    final cases = <(String, Uint8List Function(), String)>[
      (
        'an entry ../x.js',
        () => _sky(files: {'../x.js': utf8.encode('x')}),
        _outside,
      ),
      (
        'an entry /abs.js',
        () => _sky(files: {'/abs.js': utf8.encode('x')}),
        _outside,
      ),
      (
        r'an entry a\b.js',
        () => _patchName(
          _sky(files: {'a|b.js': utf8.encode('x')}),
          'a|b.js',
          r'a\b.js',
        ),
        _outside,
      ),
      (
        'a symbolic link',
        () => _sky(extra: [ArchiveFile.symlink('link.js', '/etc/passwd')]),
        'it holds a symbolic link',
      ),
      (
        'an entry holding a control character',
        () => _sky(files: {'a\u0001b.js': utf8.encode('x')}),
        "an entry's name holds a control character",
      ),
    ];
    for (final (kind, bytes, cause) in cases) {
      test(
        '$kind is a bad archive, refused before anything is written',
        () async {
          await refusedFirst(bytes(), cause, reason: kind);
        },
      );
    }

    test('a header that says 1 KiB over an entry of 2 KiB is a bad '
        'archive', () async {
      final bytes = _patchSize(
        _sky(files: {'big.txt': utf8.encode('x' * 2048)}),
        'big.txt',
        1024,
      );
      final error = await refused(bytes);
      expect(error, isA<CatalogBadArchive>());
      // What it wrote before the lie showed went with its own folder.
      expect(tree(), isEmpty);
    });

    test('a stored entry whose header lies about its size is a bad '
        'archive', () async {
      final archive = Archive()
        ..add(
          ArchiveFile.string('plugin.json', jsonEncode({'packageName': _pkg})),
        )
        ..add(ArchiveFile.string('plugin.js', _js))
        ..add(
          ArchiveFile.bytes('stored.bin', Uint8List(4096))
            ..compression = CompressionType.none,
        );
      final bytes = _patchSize(
        ZipEncoder().encodeBytes(archive),
        'stored.bin',
        1,
      );
      expect(await refused(bytes), isA<CatalogBadArchive>());
    });

    test('true sizes adding up to 32 MiB + 1 are too large, refused before '
        'anything inflates', () async {
      final json = jsonEncode({'packageName': _pkg});
      final rest = kSkyArchiveMaxUnpackedBytes + 1 - json.length - _js.length;
      final error = await refused(
        _sky(
          manifest: {'packageName': _pkg},
          files: {'zeros.bin': Uint8List(rest)},
        ),
      );
      expect(error, isA<CatalogTooLarge>());
      expect((error as CatalogTooLarge).limitBytes, 33554432);
      expect(debugSkyArchiveInflatedBytes, 0);
      expect(tree(), isEmpty);
    });

    test('an archive whose plugin.json names another plugin is a bad '
        'archive, refused before anything is written', () async {
      final error = await refused(
        _sky(manifest: {'packageName': 'other.pkg', 'version': 2}),
      );
      expect(error, isA<CatalogBadArchive>());
      expect(
        (error as CatalogBadArchive).cause,
        'it is another plugin than the one listed',
      );
      expect(error.fault.code, CatalogFaultCode.wrongPlugin);
      expect(tree(), isEmpty);
    });

    test('a plugin that takes a name the player uses itself is not '
        'compatible, refused before anything is written', () async {
      for (final name in ['Remote', 'local', 'Add-on']) {
        final error = await refused(
          _sky(manifest: {'packageName': name, 'version': 2}),
          listedName: name,
        );
        expect(error, isA<CatalogIncompatible>(), reason: name);
        expect(
          (error as CatalogIncompatible).cause,
          'it has a name the app uses itself',
          reason: name,
        );
        expect(error.fault.code, CatalogFaultCode.reservedName, reason: name);
        expect(tree(), isEmpty, reason: name);
      }
    });

    test('of a plugin that is installed already only the very name is '
        "refused: one spelled otherwise was never taken for the player's, and "
        'goes on being updated', () async {
      Uint8List update(String name) =>
          _sky(manifest: {'packageName': name, 'version': 2});
      final error = await refused(
        update('Remote'),
        listedName: 'Remote',
        installed: true,
      );
      expect(error, isA<CatalogIncompatible>());
      final archive = await unpack(
        update('remote'),
        listedName: 'remote',
        installed: true,
      );
      expect(jsonDecode(archive.metaJson), containsPair('version', 2));
    });

    test('an archive with no plugin.js is a bad archive, refused before '
        'anything inflates', () async {
      await refusedFirst(_sky(js: null), 'it has no plugin.js');
    });

    test('bytes that are no archive are a bad archive', () async {
      await refusedFirst(
        Uint8List.fromList(utf8.encode('<html>not a zip')),
        'it cannot be read as a zip archive',
      );
    });

    test('more than 4,096 entries is a bad archive, refused at its central '
        'directory before the decoder reads an entry', () async {
      await refusedFirst(
        forgeZip([
          ..._forgedPlugin(),
          for (var i = 0; i < kSkyArchiveMaxEntries - 1; i++)
            ForgedEntry('f/$i', brokenLocal: i == 0),
        ]),
        'it holds more than 4096 entries',
      );
    });

    test('a meta.json folder, or anything under one, in any case, is a bad '
        'archive', () async {
      for (final extra in [
        ArchiveFile.string('meta.json/x', 'x'),
        ArchiveFile.string('META.JSON/x', 'x'),
        ArchiveFile.string('Meta.Json/sub/y', 'y'),
        ArchiveFile.directory('meta.json/'),
      ]) {
        await refusedFirst(
          _sky(extra: [extra]),
          'it holds a folder named meta.json',
          reason: extra.name,
        );
      }
    });
  });

  // Ruling 2H-39 M2: one portable-name rule, so every platform keeps each
  // entry as its own file, where the write would otherwise go elsewhere,
  // to a device, or over another entry.
  group('a portable name', () {
    final refusedNames = <(List<String>, String)>[
      (['ab:c.js'], _unportable),
      (['x/C:/y.js'], _unportable),
      (['plugin.json::\$DATA'], _unportable),
      (['C:x.js'], _outside),
      (['..'], _outside),
      (['a.'], _unportable),
      (['dir./x.js'], _unportable),
      (['plugin.json.'], _unportable),
      (['a '], _unportable),
      (['dir /x.js'], _unportable),
      for (final name in [
        'CON',
        'con.txt',
        'Nul.tar.gz',
        'aux',
        'PRN.json',
        'com0',
        'COM9.js',
        'lpt1',
        'LPT5.txt',
        'COM\u00B9.txt',
        'lpt\u00B2',
        'Lpt\u00B3.js',
        'CON .txt',
        'dir/con/x.js',
      ])
        ([name], _unportable),
      for (final unit in ['<', '>', '"', '|', '?', '*'])
        (['a${unit}b.js'], _unportable),
      (['plugin.json', 'PLUGIN.JSON'], _onePlace),
      (['c.js', './c.js'], _onePlace),
      (['a/b.js', 'a//b.js'], _onePlace),
      (['Dir/x.js', 'dir/X.js'], _onePlace),
      (['a/', 'A/'], _onePlace),
      (['\u017F.js', 'S.js'], _onePlace),
      (['\u212A.js', 'k.js'], _onePlace),
      (['a', 'a/b.js'], _fileAndFolder),
      (['a/b.js', 'A'], _fileAndFolder),
      (['x', 'x/'], _fileAndFolder),
      (['.'], 'an entry names its folder as a file'),
      (['./.'], 'an entry names its folder as a file'),
    ];
    for (final (names, cause) in refusedNames) {
      test('${names.join(' and ')}: $cause', () async {
        await refusedFirst(
          _sky(
            extra: [
              for (final name in names)
                name.endsWith('/')
                    ? ArchiveFile.directory(name)
                    : ArchiveFile.string(name, name),
            ],
          ),
          cause,
        );
      });
    }

    test('names every system keeps alike unpack', () async {
      const kept = [
        '.hidden',
        'a b.js',
        'x.tar.gz',
        'CONSOLE.js',
        'com10.js',
        'lpt.js',
        'COMA.js',
        'nul_x.js',
        'auxiliary/x.js',
      ];
      await unpack(
        _sky(files: {for (final name in kept) name: utf8.encode(name)}),
      );
      for (final name in kept) {
        expect(File('${into.path}/$name').readAsStringSync(), name);
      }
    });
  });

  group("the plugin.json", () {
    for (final (kind, manifest) in <(String, Map<String, Object?>)>[
      ('with no name', {'name': 'Alpha', 'version': 1}),
      ('with a name that is no text', {'packageName': 5}),
      ('with an unsafe name', {'packageName': '../alpha'}),
    ]) {
      test('$kind is a bad archive', () async {
        expect(
          await refused(_sky(manifest: manifest)),
          isA<CatalogBadArchive>(),
        );
      });
    }

    test('that is missing, or no JSON object, is a bad archive', () async {
      expect(await refused(_sky(manifest: null)), isA<CatalogBadArchive>());
      final archive = Archive()
        ..add(ArchiveFile.string('plugin.json', '[1, 2]'))
        ..add(ArchiveFile.string('plugin.js', _js));
      expect(
        await refused(ZipEncoder().encodeBytes(archive)),
        isA<CatalogBadArchive>(),
      );
      final broken = Archive()
        ..add(ArchiveFile.string('plugin.json', '{'))
        ..add(ArchiveFile.string('plugin.js', _js));
      expect(
        await refused(ZipEncoder().encodeBytes(broken)),
        isA<CatalogBadArchive>(),
      );
    });

    test('with a version that is no integer is incompatible', () async {
      for (final version in <Object>['2', 2.5]) {
        final error = await refused(
          _sky(manifest: {'packageName': _pkg, 'version': version}),
        );
        expect(error, isA<CatalogIncompatible>(), reason: '$version');
        expect(
          (error as CatalogIncompatible).fault.code,
          CatalogFaultCode.incompatible,
          reason: '$version',
        );
      }
    });

    test('nested too deep to write again is a typed failure', () async {
      final archive = Archive()
        ..add(
          ArchiveFile.string(
            'plugin.json',
            '{"packageName":"$_pkg","x":${'[' * 100000}${']' * 100000}}',
          ),
        )
        ..add(ArchiveFile.string('plugin.js', _js));
      final error = await refused(ZipEncoder().encodeBytes(archive));
      expect(error, isA<CatalogUnexpected>());
      expect((error as CatalogUnexpected).subject, 'skystream:$_pkg');
      expect(tree(), isEmpty);
    });
  });

  // v2's plugin_storage_service_test.dart, resolvePluginPathWithin, as
  // archive entries: each name that escapes is refused before anything is
  // written. "A traversal that lands back inside the root" is refused now
  // too (Ruling 2H-7): an entry has no reason to name `..`.
  group('resolvePluginPathWithin', () {
    Future<void> refusedAll(List<String> names) async {
      for (final name in names) {
        final error = await refused(_sky(files: {name: utf8.encode('x')}));
        expect(error, isA<CatalogBadArchive>(), reason: name);
        expect(tree(), isEmpty, reason: name);
      }
    }

    Future<void> refusedPatched(List<(String, String)> names) async {
      for (final (patched, placeholder) in names) {
        final bytes = _patchName(
          _sky(files: {placeholder: utf8.encode('x')}),
          placeholder,
          patched,
        );
        expect(await refused(bytes), isA<CatalogBadArchive>(), reason: patched);
        expect(tree(), isEmpty, reason: patched);
      }
    }

    test('resolves an ordinary name under the root', () async {
      await unpack(_sky(files: {'com.author.plugin': utf8.encode('x')}));
      expect(File('${into.path}/com.author.plugin').existsSync(), isTrue);
    });

    test('resolves a nested archive entry under the root', () async {
      await unpack(
        _sky(
          files: {
            'assets/icon.png': [1, 2, 3],
            'lib/a..b.js': utf8.encode('x'),
            './c.js': [1],
          },
        ),
      );
      expect(File('${into.path}/assets/icon.png').readAsBytesSync(), [1, 2, 3]);
      expect(File('${into.path}/lib/a..b.js').existsSync(), isTrue);
      expect(File('${into.path}/c.js').existsSync(), isTrue);
    });

    test(
      'rejects an absolute segment — the escape the old guard missed',
      () async {
        await refusedAll([
          '/Users/x/.zshrc',
          '/etc/passwd',
          '/Users/x/Library/LaunchAgents/a.plist',
          'C:/evil.js',
        ]);
      },
    );

    test('rejects dot-dot traversal', () async {
      await refusedAll(['../../evil.sh', 'a/../../../evil', '..']);
    });

    test(
      'rejects backslash separators from Windows-authored archives',
      () async {
        await refusedPatched([
          (r'..\..\evil.sh', '..|..|evil.sh'),
          (r'..\evil', '..|evil'),
        ]);
      },
    );

    test('rejects a segment resolving to the root itself', () async {
      await refusedAll(['.', 'a/..']);
    });

    test(
      'a traversal that lands back inside the root is refused too',
      () async {
        await refusedAll(['a/../b']);
      },
    );

    test('a sibling directory sharing a name prefix is not "within"', () async {
      await refusedAll(['../plugin-evil']);
    });
  });

  // Ruling 2H-39 C1, the review's two forged shapes and the checks behind
  // them: whatever the headers say, nothing past 32 MiB inflates, in memory
  // or on disk. The size checks at the central directory run before the
  // decoder reads an entry, so an archive whose entries the decoder would
  // refuse (a broken local header) shows which check refused it.
  group('a forged size', () {
    late Uint8List zeros30;
    late Uint8List zeros40;
    late Uint8List zeros128;
    late Uint8List zeros256;

    setUpAll(() {
      zeros30 = deflatedZeros(30);
      zeros40 = deflatedZeros(40);
      zeros128 = deflatedZeros(128);
      zeros256 = deflatedZeros(256);
    });

    List<ForgedEntry> plugin() => [
      ForgedEntry(
        'plugin.json',
        data: utf8.encode(jsonEncode({'packageName': _pkg, 'version': 1})),
      ),
      ForgedEntry('plugin.js', data: utf8.encode(_js)),
    ];

    Future<void> tooLarge(Uint8List bytes) async {
      final error = await refused(bytes);
      expect(error, isA<CatalogTooLarge>());
      expect((error as CatalogTooLarge).limitBytes, 33554432);
      expect(error.subject, 'skystream:$_pkg');
      expect(tree(), isEmpty);
      expect(debugSkyArchiveInflatedBytes, 0, reason: 'nothing inflated');
    }

    test('two zip64 sizes of 2^62, whose sum wraps, are too large', () async {
      await tooLarge(
        forgeZip([
          ...plugin(),
          ForgedEntry('a.bin', body: zeros128, zip64Size: 1 << 62),
          ForgedEntry('b.bin', body: zeros128, zip64Size: 1 << 62),
        ]),
      );
    });

    test(
      'a data descriptor of 256 MiB behind a size of 0 is too large',
      () async {
        await tooLarge(
          forgeZip([
            ...plugin(),
            ForgedEntry('big.bin', body: zeros256, descriptor: 256 << 20),
          ]),
        );
      },
    );

    test('four data descriptors of 30 MiB behind sizes of 0 are too large '
        'together', () async {
      await tooLarge(
        forgeZip([
          ...plugin(),
          for (var i = 0; i < 4; i++)
            ForgedEntry('part$i.bin', body: zeros30, descriptor: 30 << 20),
        ]),
      );
    });

    test('a zip64 size of 2^64 - 1, which reads as -1, is too large before '
        'the decoder reads an entry', () async {
      await tooLarge(
        forgeZip([
          ...plugin(),
          const ForgedEntry(
            'a.bin',
            data: [1],
            zip64Size: -1,
            brokenLocal: true,
          ),
        ]),
      );
    });

    test('a zip64 size that overflows the sum is too large before the '
        'decoder reads an entry', () async {
      await tooLarge(
        forgeZip([
          ...plugin(),
          const ForgedEntry('one.bin', data: [1]),
          const ForgedEntry(
            'a.bin',
            data: [1],
            zip64Size: 0x7FFFFFFFFFFFFFFF,
            brokenLocal: true,
          ),
        ]),
      );
    });

    test('sizes each under 32 MiB that add up past it are too large before '
        'the decoder reads an entry', () async {
      await tooLarge(
        forgeZip([
          ...plugin(),
          for (final name in ['a.bin', 'b.bin'])
            ForgedEntry(name, data: [1], size: 20 << 20, brokenLocal: true),
        ]),
      );
    });

    test('a wide data descriptor of 2^64 - 1, which would leave the inflate '
        'unbounded, is too large', () async {
      await tooLarge(
        forgeZip([
          ...plugin(),
          ForgedEntry(
            'big.bin',
            body: zeros40,
            descriptor: -1,
            wideDescriptor: true,
          ),
        ]),
      );
    });

    test(
      'a wide data descriptor that overflows the sum is too large',
      () async {
        await tooLarge(
          forgeZip([
            ...plugin(),
            const ForgedEntry('one.bin', data: [1]),
            ForgedEntry(
              'big.bin',
              body: zeros40,
              descriptor: 0x7FFFFFFFFFFFFFFF,
              wideDescriptor: true,
            ),
          ]),
        );
      },
    );
  });

  // Ruling 2H-43: plugin.json has a bound of its own, 1 MiB, by the size its
  // directory declares and by the decoder's own bound, so the details row a
  // plugin leaves stays small.
  group("plugin.json's own bound", () {
    /// A plugin.json of exactly [length] bytes, naming [_pkg].
    String pluginJsonOf(int length) {
      const head = '{"packageName":"$_pkg","version":1,"pad":"';
      const tail = '"}';
      return '$head${'x' * (length - head.length - tail.length)}$tail';
    }

    Future<void> tooLarge(Uint8List bytes) async {
      final error = await refused(bytes);
      expect(error, isA<CatalogTooLarge>());
      expect((error as CatalogTooLarge).limitBytes, 1048576);
      expect(error.subject, 'skystream:$_pkg');
      expect(debugSkyArchiveInflatedBytes, 0, reason: 'nothing inflated');
      expect(tree(), isEmpty);
    }

    Uint8List skyWith(String pluginJson) => ZipEncoder().encodeBytes(
      Archive()
        ..add(ArchiveFile.string('plugin.json', pluginJson))
        ..add(ArchiveFile.string('plugin.js', _js)),
    );

    test('of exactly 1 MiB unpacks', () async {
      final json = pluginJsonOf(kSkyPluginJsonMaxBytes);
      expect(json.length, 1048576);
      final archive = await unpack(skyWith(json));
      expect(archive.packageName, _pkg);
      expect(File('${into.path}/plugin.json').lengthSync(), 1048576);
    });

    test(
      'of 1 MiB + 1 is too large, refused before anything inflates',
      () async {
        await tooLarge(skyWith(pluginJsonOf(kSkyPluginJsonMaxBytes + 1)));
      },
    );

    test('declaring 1 MiB + 1 is too large at its directory, before the '
        'decoder reads an entry', () async {
      await tooLarge(
        forgeZip([
          const ForgedEntry(
            'plugin.json',
            data: [0x7B],
            size: kSkyPluginJsonMaxBytes + 1,
            brokenLocal: true,
          ),
          ForgedEntry('plugin.js', data: utf8.encode(_js)),
        ]),
      );
    });

    test("of 30 MiB in a 30 KiB archive, part A's shape, is refused at its "
        'directory', () async {
      final list = StringBuffer('{"packageName":"$_pkg","pad":[0');
      while (list.length < (30 << 20)) {
        list.write(',0');
      }
      list.write(']}');
      final bytes = ZipEncoder().encodeBytes(
        Archive()
          ..add(ArchiveFile.string('plugin.json', list.toString()))
          ..add(ArchiveFile.string('plugin.js', _js)),
        level: 9,
      );
      expect(bytes.length, lessThan(64 * 1024));
      await tooLarge(bytes);
    });

    test('behind a data descriptor of 30 MiB is too large by the '
        "decoder's bound, before it inflates", () async {
      await tooLarge(
        forgeZip([
          ForgedEntry(
            'plugin.json',
            body: deflatedZeros(30),
            descriptor: 30 << 20,
          ),
          ForgedEntry('plugin.js', data: utf8.encode(_js)),
        ]),
      );
    });

    test('behind a data descriptor of 1 MiB + 1 is too large', () async {
      await tooLarge(
        forgeZip([
          ForgedEntry(
            'plugin.json',
            body: Uint8List.fromList(
              ZLibCodec(
                raw: true,
              ).encode(utf8.encode(pluginJsonOf(kSkyPluginJsonMaxBytes + 1))),
            ),
            descriptor: kSkyPluginJsonMaxBytes + 1,
          ),
          ForgedEntry('plugin.js', data: utf8.encode(_js)),
        ]),
      );
    });

    test('whose header says 1 KiB over 30 MiB stays bounded by it', () async {
      final error = await refused(
        forgeZip([
          ForgedEntry('plugin.json', body: deflatedZeros(30), size: 1024),
          ForgedEntry('plugin.js', data: utf8.encode(_js)),
        ]),
      );
      expect(error, isA<CatalogBadArchive>());
      expect(
        (error as CatalogBadArchive).cause,
        'an entry is larger than its header says',
      );
      expect(tree(), isEmpty);
    });
  });

  // Ruling 2H-43: a name some filesystem cannot keep, by its length.
  group('a name too long', () {
    test('a name part of 256 UTF-8 bytes is a bad archive, refused before '
        'anything is written', () async {
      for (final name in ['${'a' * 252}.txt', 'dir/${'é' * 128}']) {
        await refusedFirst(
          _sky(files: {name: utf8.encode('x')}),
          'an entry has a name part longer than 255 bytes',
          reason: name,
        );
      }
    });

    test('a name part of 255 UTF-8 bytes unpacks', () async {
      final name = '${'a' * 251}.txt';
      await unpack(_sky(files: {name: utf8.encode('x')}));
      expect(File('${into.path}/$name').readAsStringSync(), 'x');
    });

    // Ruling 2H-47: a four-byte character counts as four, a surrogate pair
    // in Dart's string.
    test('a name part of 63 emoji and abc, 255 UTF-8 bytes, unpacks, and 64 '
        'emoji, 256, is refused', () async {
      final fits = '${'\u{1F600}' * 63}abc';
      expect(utf8.encode(fits).length, 255);
      await unpack(_sky(files: {fits: utf8.encode('x')}));
      expect(File('${into.path}/$fits').readAsStringSync(), 'x');
      into.deleteSync(recursive: true);

      final over = '\u{1F600}' * 64;
      expect(utf8.encode(over).length, 256);
      await refusedFirst(
        _sky(files: {over: utf8.encode('x')}),
        'an entry has a name part longer than 255 bytes',
      );
    });

    // Ruling 2H-47: only a name the filesystem finds too long is the
    // archive's fault. A folder made where a file stands fails typed by its
    // system: FileSystemException on Apple's and Linux (ENOTDIR), and
    // PathExistsException on Windows (ERROR_ALREADY_EXISTS; Ruling 2H-84).
    test('a filesystem failure of another kind stays unexpected', () async {
      // A file stands where the staging folder goes.
      File(into.path).writeAsStringSync('in the way');

      final error = await refused(_sky());

      expect(error, isA<CatalogUnexpected>());
      expect(
        (error as CatalogUnexpected).message,
        anyOf('FileSystemException', 'PathExistsException'),
      );
      expect(tree(), {'.tmp-install-$_pkg-1': 'in the way'});
    });

    // Ruling 2H-84: each system's codes, pinned on every system. Windows
    // answers a path too long to make with ERROR_PATH_NOT_FOUND, 3, as well
    // as ERROR_FILENAME_EXCED_RANGE, 206; a 3 for a path under MAX_PATH, 260
    // characters, is a folder missing.
    test("each system's codes for a name or a path too long, and no "
        'other', () {
      FileSystemException failed(int? code, [String? path = '/a/x']) =>
          FileSystemException(
            'Creation failed',
            path,
            code == null ? null : OSError('', code),
          );
      bool on(String system, FileSystemException error) =>
          isTooLongForFileSystem(error, operatingSystem: system);
      final at260 = 'C:/${'d' * 257}';
      final at259 = 'C:/${'d' * 256}';
      expect(at260, hasLength(260));
      expect(at259, hasLength(259));

      // ENAMETOOLONG: 63 on Apple's systems, 36 on Linux and Android.
      for (final system in ['macos', 'ios']) {
        expect(on(system, failed(63)), isTrue, reason: system);
        expect(on(system, failed(36)), isFalse, reason: system);
        expect(on(system, failed(3, at260)), isFalse, reason: system);
      }
      for (final system in ['linux', 'android']) {
        expect(on(system, failed(36)), isTrue, reason: system);
        expect(on(system, failed(63)), isFalse, reason: system);
        expect(on(system, failed(3, at260)), isFalse, reason: system);
      }
      // Windows: 206, and 3 for a path of 260 characters or more.
      expect(on('windows', failed(206)), isTrue);
      expect(on('windows', failed(3, at260)), isTrue);
      expect(on('windows', failed(3, '${at260}d')), isTrue);
      expect(on('windows', failed(3, at259)), isFalse);
      expect(on('windows', failed(3, null)), isFalse);
      expect(on('windows', failed(2, at260)), isFalse);
      expect(on('windows', failed(63)), isFalse);
      expect(on('windows', failed(36)), isFalse);
      // No OS error is no name too long, on any system.
      for (final system in ['macos', 'linux', 'windows']) {
        expect(on(system, failed(null, at260)), isFalse, reason: system);
      }
      // Unnamed, the system is this one.
      final here = Platform.isWindows
          ? 206
          : (Platform.isMacOS || Platform.isIOS ? 63 : 36);
      expect(isTooLongForFileSystem(failed(here)), isTrue);
    });

    test('a path too long for the filesystem is a bad archive, and leaves '
        'nothing', () async {
      final deep = [for (var i = 0; i < 140; i++) 'd' * 250].join('/');
      final error = await refused(
        _sky(files: {'$deep/x.js': utf8.encode('x')}),
      );
      expect(error, isA<CatalogBadArchive>());
      expect(
        (error as CatalogBadArchive).cause,
        "an entry's path is too long for this system",
      );
      expect(tree(), isEmpty);
    });
  });
}
