// A small file is replaced as a whole: the old one or the new one, whatever
// happens at whatever moment.

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/src/files/small_file.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/disk_contract.dart';

const _path = '/app/journal.json';
final _old = const Journal().sized(700).toBytes();
final _new = const Journal()
    .sized(900)
    .having(ByteRanges.none.add(0, 80).add(100, 300))
    .toBytes();

/// A disk on which the old one is there for good.
Future<LossyDisk> _withOld({int block = 512}) async {
  final disk = LossyDisk(folders: ['/app'], block: block);
  await replaceSmallFile(disk, _path, _old);
  disk.powerCut();
  expect(disk.contentOf(_path), _old);
  return disk;
}

void main() {
  test('the new one is there for good when it returns', () async {
    final disk = await _withOld();
    await replaceSmallFile(disk, _path, _new);
    expect(disk.paths, [_path]);
    disk.powerCut();
    expect(disk.contentOf(_path), _new);
  });

  test(
    'cut off at every byte while it is replaced, it is the old one',
    () async {
      var cuts = 0;
      for (var bytes = 0; bytes <= _new.length; bytes++) {
        final disk = await _withOld(block: 1);
        // Up to the write, and not to the sync behind it.
        disk.powerFailsAfter = 2;
        await expectLater(
          replaceSmallFile(disk, _path, _new),
          throwsA(isA<PowerFailure>()),
        );
        disk.powerCut(Survivors.first(1 + bytes));
        expect(disk.contentOf(besideSmallFile(_path)), _new.sublist(0, bytes));
        expect(disk.contentOf(_path), _old);
        cuts++;
        // What the cut left beside it does no harm.
        await replaceSmallFile(disk, _path, _new);
        expect(disk.contentOf(_path), _new);
      }
      expect(cuts, _new.length + 1);
    },
  );

  test(
    'a power cut behind each step leaves the old one or the new one',
    () async {
      final counted = await _withOld();
      final before = counted.steps;
      await replaceSmallFile(counted, _path, _new);
      final steps = counted.steps - before;
      final left = <Object?>{};
      for (var after = 0; after <= steps; after++) {
        for (final survives in <Survives>[
          Survivors.nothing,
          Survivors.everything,
          Survivors.names,
          Survivors.contents,
          Survivors.lengths,
          for (var i = 0; i < 8; i++) ...[
            Survivors.only(i),
            Survivors.allBut(i),
          ],
          for (var seed = 0; seed < 8; seed++) Survivors.byChance(seed),
        ]) {
          final disk = await _withOld(block: 64);
          disk.powerFailsAfter = after;
          try {
            await replaceSmallFile(disk, _path, _new);
          } on PowerFailure {
            // As it should be.
          }
          disk.powerCut(survives);
          final content = disk.contentOf(_path);
          expect(
            content,
            after == steps ? equals(_new) : anyOf(equals(_old), equals(_new)),
            reason: 'after $after steps',
          );
          left.add(content!.length);
        }
      }
      expect(left, hasLength(2));
    },
  );

  test(
    'a disk that is full at any byte leaves the old one, and no rest',
    () async {
      for (var room = 0; room < _new.length; room++) {
        final disk = await _withOld();
        disk.room = room;
        await expectLater(
          replaceSmallFile(disk, _path, _new),
          throwsTrouble(DiskTrouble.noSpace),
        );
        expect(disk.paths, [_path]);
        expect(disk.contentOf(_path), _old);
      }
    },
  );

  test('held up by a virus scanner it tries for a second, then leaves the old '
      'one, and works later', () async {
    final disk = await _withOld();
    for (final trouble in [DiskTrouble.heldUp, DiskTrouble.refused]) {
      disk.refuseNext(DiskStep.rename, trouble, times: 2);
      await replaceSmallFile(disk, _path, _new);
      expect(disk.contentOf(_path), _new);
      await replaceSmallFile(disk, _path, _old);
    }
    // Also when it looks at the new one right after it got its name.
    disk.refuseNext(DiskStep.open, DiskTrouble.heldUp, ending: _path, times: 2);
    await replaceSmallFile(disk, _path, _new);
    expect(disk.contentOf(_path), _new);
    await replaceSmallFile(disk, _path, _old);

    disk.refuseNext(DiskStep.rename, DiskTrouble.heldUp, code: 32, times: 10);
    await expectLater(
      replaceSmallFile(disk, _path, _new),
      throwsTrouble(DiskTrouble.heldUp),
    );
    expect(disk.contentOf(_path), _old);
    await replaceSmallFile(disk, _path, _new);
    expect(disk.contentOf(_path), _new);
  });
}
