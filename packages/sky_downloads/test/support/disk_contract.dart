import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

/// Matches a [DiskException] of this [trouble].
Matcher throwsTrouble(DiskTrouble trouble) => throwsA(
  isA<DiskException>().having((error) => error.trouble, 'trouble', trouble),
);

Uint8List bytesOf(List<int> bytes) => Uint8List.fromList(bytes);

/// What the engine counts on with any disk, the real one and the one that the
/// tests lose things with. [make] gives the disk and a folder that is there and
/// empty.
void diskContract(Future<(EngineDisk, String)> Function() make) {
  late EngineDisk disk;
  late String root;
  String at(String name) => p.join(root, name);
  Future<void> put(String name, List<int> bytes) async {
    final file = await disk.open(at(name), create: true);
    await file.write(0, bytesOf(bytes));
    await file.close();
  }

  setUp(() async => (disk, root) = await make());

  test('a write lands in its place, and empties nothing', () async {
    await put('film', [1, 2, 3, 4, 5, 6]);
    final file = await disk.open(at('film'), create: true);
    await file.write(2, bytesOf([9, 9]));
    expect(await file.read(0, 100), [1, 2, 9, 9, 5, 6]);
    expect(await file.read(4, 1), [5]);
    expect(await file.read(6, 5), isEmpty);
    expect(await file.read(60, 5), isEmpty);
    await file.sync();
    await file.close();
    expect(await disk.read(at('film')), [1, 2, 9, 9, 5, 6]);
    expect(await disk.length(at('film')), 6);
  });

  test('a write behind the end leaves zeros before it', () async {
    final file = await disk.open(at('film'), create: true);
    await file.write(3, bytesOf([7]));
    expect(await file.length(), 4);
    expect(await file.read(0, 9), [0, 0, 0, 7]);
    await file.close();
  });

  test('two that are open at once see each other', () async {
    final one = await disk.open(at('film'), create: true);
    final two = await disk.open(at('film'), create: false);
    // Without a wait: an open file does its calls one after the other.
    await Future.wait([
      for (var i = 0; i < 20; i++) one.write(i * 2, bytesOf([i, i])),
      for (var i = 20; i < 40; i++) two.write(i * 2, bytesOf([i, i])),
      one.sync(),
    ]);
    expect(await two.read(0, 80), [
      for (var i = 0; i < 40; i++) ...[i, i],
    ]);
    await one.close();
    await two.close();
  });

  test('a cut takes the end away, and makes nothing longer', () async {
    await put('film', [1, 2, 3, 4]);
    final file = await disk.open(at('film'), create: false);
    await file.cutTo(9);
    expect(await file.length(), 4);
    await file.cutTo(1);
    await file.write(3, bytesOf([7]));
    expect(await file.read(0, 9), [1, 0, 0, 7]);
    await file.close();
  });

  test('what is not there is missing, and is not made', () async {
    expect(await disk.read(at('no')), isNull);
    expect(await disk.length(at('no')), isNull);
    expect(await disk.hasFolder(at('no')), isFalse);
    expect(await disk.hasFolder(root), isTrue);
    await disk.delete(at('no'));
    await disk.deleteFolder(at('no'));
    for (final path in [at('no'), p.join(root, 'no', 'film')]) {
      for (final create in [if (path != at('no')) true, false]) {
        await expectLater(
          disk.open(path, create: create),
          throwsTrouble(DiskTrouble.missing),
        );
      }
    }
    await expectLater(
      disk.rename(at('no'), at('film')),
      throwsTrouble(DiskTrouble.missing),
    );
    await expectLater(disk.list(at('no')), throwsTrouble(DiskTrouble.missing));
    expect(await disk.list(root), isEmpty);
  });

  test('a name is claimed once', () async {
    final both = await Future.wait([
      disk.claim(at('film.mp4')),
      disk.claim(at('film.mp4')),
    ]);
    expect(both, unorderedEquals([true, false]));
    expect(await disk.length(at('film.mp4')), 0);
    await disk.makeFolder(at('folder'), below: root);
    expect(await disk.claim(at('folder')), isFalse);
  });

  test('a rename takes the place of what is there', () async {
    await put('film', [1, 2, 3]);
    await disk.claim(at('film.mp4'));
    await disk.rename(at('film'), at('film.mp4'));
    expect(await disk.read(at('film.mp4')), [1, 2, 3]);
    expect(await disk.read(at('film')), isNull);
    expect(await disk.list(root), [(name: 'film.mp4', isFolder: false)]);
  });

  test('a folder is made only below one that is there', () async {
    await disk.makeFolder(p.join(root, 'a', 'b', 'c'), below: root);
    await disk.makeFolder(p.join(root, 'a', 'b'), below: root);
    expect(await disk.hasFolder(p.join(root, 'a', 'b', 'c')), isTrue);
    await expectLater(
      disk.makeFolder(p.join(root, 'gone', 'a'), below: at('gone')),
      throwsTrouble(DiskTrouble.gone),
    );
    expect(await disk.hasFolder(at('gone')), isFalse);
    for (final path in [root, p.dirname(root), p.join(root, '..', 'x')]) {
      await expectLater(
        disk.makeFolder(path, below: root),
        throwsArgumentError,
      );
    }
  });

  test('a folder goes only when it is empty', () async {
    await disk.makeFolder(at('a'), below: root);
    await disk.claim(p.join(root, 'a', 'film'));
    await expectLater(
      disk.deleteFolder(at('a')),
      throwsA(isA<DiskException>()),
    );
    expect(await disk.length(p.join(root, 'a', 'film')), 0);
    await disk.delete(p.join(root, 'a', 'film'));
    await disk.deleteFolder(at('a'));
    expect(await disk.hasFolder(at('a')), isFalse);
  });
}
