import 'dart:async';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/disk_contract.dart';

void main() {
  late LossyDisk disk;
  const film = '/d/film';

  setUp(() => disk = LossyDisk(folders: ['/d'], block: 4));

  Future<DiskFile> synced(String path, List<int> bytes) async {
    final file = await disk.open(path, create: true);
    await file.write(0, bytesOf(bytes));
    await file.sync();
    return file;
  }

  group('a disk that loses', () => diskContract(() async => (disk, '/d')));

  test('a power cut takes away what was not synced', () async {
    final file = await synced(film, [1, 2, 3, 4]);
    await file.write(2, bytesOf([9, 9, 9, 9]));
    expect(disk.contentOf(film), [1, 2, 9, 9, 9, 9]);
    disk.powerCut();
    expect(disk.contentOf(film), [1, 2, 3, 4]);
    await expectLater(file.length(), throwsA(isA<PowerFailure>()));
  });

  test('a kill takes nothing away, but a power cut after it does', () async {
    final file = await synced(film, [1]);
    await file.write(1, bytesOf([2]));
    disk.kill();
    await expectLater(file.length(), throwsA(isA<PowerFailure>()));
    expect(disk.contentOf(film), [1, 2]);
    disk.powerCut();
    expect(disk.contentOf(film), [1]);
  });

  test('of what was not synced any part can stay', () async {
    Future<void> unsynced() async {
      disk = LossyDisk(folders: ['/d'], block: 4);
      final file = await synced(film, [0, 0, 0, 0, 0, 0]);
      // Three pieces, at the borders of the blocks.
      await file.write(2, bytesOf([1, 1, 1, 1, 1, 1, 1, 1]));
      await file.cutTo(9);
    }

    for (final (Survives survives, List<int> left) in [
      (Survivors.nothing, [0, 0, 0, 0, 0, 0]),
      (Survivors.everything, [0, 0, 1, 1, 1, 1, 1, 1, 1]),
      (Survivors.first(1), [0, 0, 1, 1, 0, 0]),
      (Survivors.only(1), [0, 0, 0, 0, 1, 1, 1, 1]),
      (Survivors.only(2), [0, 0, 0, 0, 0, 0, 0, 0, 1, 1]),
      (Survivors.everyOther(), [0, 0, 1, 1, 0, 0, 0, 0, 1, 1]),
      (Survivors.lengths, [0, 0, 0, 0, 0, 0, 0, 0, 0]),
    ]) {
      await unsynced();
      disk.powerCut(survives);
      expect(disk.contentOf(film), left);
    }
  });

  test('a name lasts only when its file was synced', () async {
    await synced('/d/old', [1]);
    await synced('/d/new', [2]);
    await disk.rename('/d/new', '/d/old');
    expect(disk.contentOf('/d/old'), [2]);
    disk.powerCut();
    expect(disk.contentOf('/d/old'), [1]);
    expect(disk.contentOf('/d/new'), [2]);

    await disk.rename('/d/new', '/d/old');
    final file = await disk.open('/d/old', create: false);
    await file.sync();
    disk.powerCut();
    expect(disk.paths, ['/d/old']);
    expect(disk.contentOf('/d/old'), [2]);

    // Nor does a deletion last, or a file that nobody synced.
    await disk.delete('/d/old');
    await disk.claim('/d/other');
    expect(disk.paths, ['/d/other']);
    disk.powerCut();
    expect(disk.paths, ['/d/old']);
  });

  test('a name can last without what is in the file', () async {
    final file = await disk.open(film, create: true);
    await file.write(0, bytesOf([1, 2]));
    disk.powerCut(Survivors.names);
    expect(disk.contentOf(film), isEmpty);
  });

  test('a sync keeps only what was done when it began', () async {
    final file = await disk.open(film, create: true);
    await file.write(0, bytesOf([1]));
    final valve = Valve();
    disk.onStep = (step, _) async {
      if (step == DiskStep.sync) await valve.next();
    };
    final sync = file.sync();
    final other = await disk.open(film, create: false);
    await other.write(1, bytesOf([2]));
    valve.let();
    await sync;
    expect(disk.contentOf(film), [1, 2]);
    disk.powerCut();
    expect(disk.contentOf(film), [1]);
  });

  test(
    'a sync that fails has lost it, also when the next one succeeds',
    () async {
      final file = await synced(film, [1]);
      await file.write(1, bytesOf([2]));
      disk.refuseNext(DiskStep.sync, DiskTrouble.gone, code: 5);
      await expectLater(file.sync(), throwsTrouble(DiskTrouble.gone));
      await file.write(2, bytesOf([3]));
      await file.sync();
      expect(disk.contentOf(film), [1, 2, 3]);
      disk.powerCut(Survivors.everything);
      expect(disk.contentOf(film), [1, 0, 3]);
    },
  );

  test('the power fails behind each step that changes something', () async {
    Future<void> run() async {
      final file = await disk.open(film, create: true);
      await file.write(0, bytesOf([1]));
      await file.sync();
      await file.cutTo(0);
      await disk.rename(film, '/d/other');
      await disk.delete('/d/other');
      await disk.makeFolder('/d/a', below: '/d');
    }

    await run();
    expect(disk.steps, 7);
    for (var steps = 0; steps < 7; steps++) {
      disk = LossyDisk(folders: ['/d'])..powerFailsAfter = steps;
      await expectLater(run(), throwsA(isA<PowerFailure>()));
      expect(disk.steps, steps);
      // Nothing works until somebody says what is left.
      await expectLater(disk.read(film), throwsA(isA<PowerFailure>()));
      disk.powerCut(Survivors.everything);
      expect(disk.contentOf(film), switch (steps) {
        0 || 5 || 6 => isNull,
        1 || 4 => isEmpty,
        _ => [1],
      });
    }
  });

  test(
    'a full disk takes what fits, and has room again after a deletion',
    () async {
      await synced('/d/other', [0, 0, 0]);
      final file = await synced(film, [1]);
      disk.room = 2;
      await expectLater(
        file.write(1, bytesOf([2, 3, 4])),
        throwsTrouble(DiskTrouble.noSpace),
      );
      expect(disk.contentOf(film), [1, 2, 3]);
      await file.write(0, bytesOf([9, 9, 9]));
      await disk.delete('/d/other');
      await file.write(1, bytesOf([2, 3, 4]));
      expect(disk.contentOf(film), [9, 2, 3, 4]);
    },
  );

  test('a file can be too large for its drive', () async {
    disk = LossyDisk(folders: ['/d'], largestFile: 3);
    final file = await synced(film, [1, 2]);
    await expectLater(
      file.write(2, bytesOf([3, 4])),
      throwsTrouble(DiskTrouble.tooLarge),
    );
    expect(await file.length(), 3);
  });

  test('a write that is still on its way is not there after a sync', () async {
    final file = await synced(film, [1]);
    final hangs = Completer<void>();
    disk.onStep = (step, _) =>
        step == DiskStep.write ? hangs.future : Future.value();
    final written = file.write(1, bytesOf([2]));
    await file.sync();
    hangs.complete();
    await written;
    disk.powerCut();
    expect(disk.contentOf(film), [1]);
  });

  test('a drive that is taken away comes back with what was synced', () async {
    disk = LossyDisk(folders: ['/d', '/stick/films']);
    const path = '/stick/films/film';
    final file = await synced(path, [1]);
    await file.write(1, bytesOf([2]));
    final newer = await disk.open('$path 2', create: true);
    final here = await disk.open(film, create: true);
    await here.write(0, bytesOf([3]));
    disk.takeAway('/stick');
    await expectLater(
      file.write(1, bytesOf([2])),
      throwsTrouble(DiskTrouble.gone),
    );
    await expectLater(file.sync(), throwsTrouble(DiskTrouble.gone));
    expect(await disk.length(path), isNull);
    expect(await disk.hasFolder('/stick/films'), isFalse);
    await expectLater(
      disk.open(path, create: true),
      throwsTrouble(DiskTrouble.missing),
    );
    await expectLater(
      disk.makeFolder('/stick/films/a', below: '/stick/films'),
      throwsTrouble(DiskTrouble.gone),
    );
    disk.bringBack('/stick');
    expect(await disk.read(path), [1]);
    expect(disk.paths, [film, path]);
    expect(await disk.read(film), [3]);
    // What was open is of no use any more, and closing it does no harm.
    for (final lost in [file, newer]) {
      await expectLater(lost.length(), throwsTrouble(DiskTrouble.gone));
      await lost.close();
    }
    await here.write(1, bytesOf([4]));
    expect(await disk.read(film), [3, 4]);
  });

  test('a refused folder makes nothing', () async {
    disk.refuseFolder('/d');
    await expectLater(
      disk.open(film, create: true),
      throwsTrouble(DiskTrouble.refused),
    );
    await expectLater(disk.claim(film), throwsTrouble(DiskTrouble.refused));
    await expectLater(
      disk.makeFolder('/d/a', below: '/d'),
      throwsTrouble(DiskTrouble.refused),
    );
  });

  test('Windows moves no open file, and none over one', () async {
    disk = LossyDisk(folders: ['/d'], movesNoOpenFile: true);
    final part = await synced('/d/part', [1]);
    final name = await synced(film, [2]);
    await expectLater(
      disk.rename('/d/part', film),
      throwsTrouble(DiskTrouble.heldUp),
    );
    await part.close();
    await expectLater(
      disk.rename('/d/part', film),
      throwsTrouble(DiskTrouble.heldUp),
    );
    await expectLater(disk.delete(film), throwsTrouble(DiskTrouble.heldUp));
    await name.close();
    await disk.rename('/d/part', film);
    expect(disk.contentOf(film), [1]);
  });
}
