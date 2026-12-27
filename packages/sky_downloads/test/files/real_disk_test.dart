import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

import '../support/disk_contract.dart';

void main() {
  const disk = RealDisk();
  late Directory folder;

  setUp(() async => folder = await Directory.systemTemp.createTemp('disk_'));
  tearDown(() async {
    if (!Platform.isWindows) {
      await Process.run('chmod', ['-R', '700', folder.path]);
    }
    await folder.delete(recursive: true);
  });

  group('a real disk', () => diskContract(() async => (disk, folder.path)));

  test('a folder that may not be written is refused', () async {
    final closed = Directory(p.join(folder.path, 'closed'))..createSync();
    await Process.run('chmod', ['500', closed.path]);
    final path = p.join(closed.path, 'film');
    for (final attempt in <Future<void> Function()>[
      () => disk.open(path, create: true),
      () => disk.claim(path),
      () => disk.makeFolder(path, below: closed.path),
    ]) {
      await expectLater(attempt(), throwsTrouble(DiskTrouble.refused));
    }
  }, testOn: '!windows');

  test('a folder that shows nothing is refused, and not empty', () async {
    // Dart answers a deletion there as if the file were gone already.
    final closed = Directory(p.join(folder.path, 'closed'))..createSync();
    final path = p.join(closed.path, 'film');
    await disk.claim(path);
    await Process.run('chmod', ['000', closed.path]);
    for (final attempt in <Future<void> Function()>[
      () => disk.delete(path),
      () => disk.rename(path, p.join(folder.path, 'other')),
      () => disk.open(path, create: false),
      () => disk.read(path),
      () => disk.length(path),
    ]) {
      await expectLater(attempt(), throwsTrouble(DiskTrouble.refused));
    }
  }, testOn: '!windows');

  test('a folder stays within another one, unless a link leads out', () async {
    String at(String name) => p.join(folder.path, 'films', name);
    Directory(at('own')).createSync(recursive: true);
    Directory(p.join(folder.path, 'elsewhere', 'deep'))
        .createSync(recursive: true);
    Link(at('inside')).createSync(at('own'));
    Link(at('outside')).createSync(p.join(folder.path, 'elsewhere'));
    Link(at('dangling')).createSync(p.join(folder.path, 'nowhere'));
    File(p.join(folder.path, 'elsewhere', 'file')).createSync();
    Link(at('film')).createSync(p.join(folder.path, 'elsewhere', 'file'));
    // The films' folder itself may be reached by a link.
    final linked = p.join(folder.path, 'linked');
    Link(linked).createSync(at('.'));
    for (final films in [p.dirname(at('own')), linked]) {
      Future<bool> stays(String path) =>
          disk.staysWithin(films, p.join(films, path));
      expect(await stays('own'), isTrue);
      expect(await stays('not there'), isTrue);
      expect(await stays('inside'), isTrue);
      expect(await stays('outside'), isFalse);
      expect(await stays('film'), isFalse);
      expect(await stays(p.join('outside', 'deep')), isFalse);
      await expectLater(stays('dangling'), throwsA(isA<DiskException>()));
    }
  }, testOn: '!windows');

  test('a closed file ends as an error of ours', () async {
    final file = await disk.open(p.join(folder.path, 'film'), create: true);
    await file.close();
    await expectLater(file.length(), throwsTrouble(DiskTrouble.other));
  });

  group('an error number says what the trouble is', () {
    // The numbers are the systems' own, from their headers.
    const cases = <(String, DiskTrouble, List<int>)>[
      ('linux', DiskTrouble.noSpace, [28, 122]),
      ('android', DiskTrouble.noSpace, [28, 122]),
      ('macos', DiskTrouble.noSpace, [28, 69]),
      ('ios', DiskTrouble.noSpace, [28, 69]),
      ('windows', DiskTrouble.noSpace, [112, 39]),
      ('android', DiskTrouble.tooLarge, [27]),
      ('macos', DiskTrouble.tooLarge, [27]),
      ('windows', DiskTrouble.tooLarge, [223]),
      ('android', DiskTrouble.refused, [1, 13, 30]),
      ('macos', DiskTrouble.refused, [1, 13, 30]),
      ('windows', DiskTrouble.refused, [5, 19]),
      ('android', DiskTrouble.missing, [2, 20]),
      ('windows', DiskTrouble.missing, [2, 3]),
      // A stick that was pulled out, Android's drive without its program, a
      // network folder without its server.
      ('android', DiskTrouble.gone, [5, 19, 107, 103]),
      ('linux', DiskTrouble.gone, [5, 116, 112, 110]),
      ('macos', DiskTrouble.gone, [5, 6, 57, 60, 70]),
      ('windows', DiskTrouble.gone, [21, 53, 64, 67, 1117, 1167]),
      ('windows', DiskTrouble.heldUp, [32, 33]),
      ('android', DiskTrouble.other, [22, 36]),
      ('windows', DiskTrouble.other, [123]),
    ];
    for (final (system, trouble, codes) in cases) {
      test('$system: ${trouble.name}', () {
        for (final code in codes) {
          expect(diskTroubleOf(code, system: system), trouble, reason: '$code');
        }
        expect(diskTroubleOf(null, system: system), DiskTrouble.other);
      });
    }
  });
}
