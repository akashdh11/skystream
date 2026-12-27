import 'dart:async';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/disk_contract.dart';

const _within = Duration(milliseconds: 50);

void main() {
  late LossyDisk disk;
  late WatchedDisk watched;

  /// What the next call of a step waits for.
  final holds = <DiskStep, Completer<void>>{};

  setUp(() {
    holds.clear();
    disk = LossyDisk(folders: ['/a'])
      ..onStep = (step, _) async => holds.remove(step)?.future;
    watched = WatchedDisk(disk, within: _within);
  });

  Completer<void> hold(DiskStep step) => holds[step] = Completer<void>();

  group('a disk that answers', () {
    diskContract(() async => (WatchedDisk(disk, within: _within), '/a'));
  });

  test('a write that never returns says that the drive is gone, and nobody '
      'gets at the file meanwhile', () async {
    final file = await watched.open('/a/one', create: true);
    final other = await watched.open('/a/two', create: true);
    final late = hold(DiskStep.write);
    await expectLater(
      file.write(0, bytesOf([1])),
      throwsTrouble(DiskTrouble.gone),
    );
    for (final call in <Future<void> Function()>[
      () => file.write(1, bytesOf([1])),
      () => watched.open('/a/one', create: true),
      () => watched.length('/a/one'),
      () => watched.delete('/a/one'),
      () => watched.rename('/a/two', '/a/one'),
    ]) {
      await expectLater(call(), throwsTrouble(DiskTrouble.gone));
    }
    // It is let go of all the same, and without waiting.
    await file.close();
    // Another file goes on.
    await other.write(0, bytesOf([2]));
    expect(await watched.length('/a/two'), 1);

    late.complete();
    await Future<void>.delayed(Duration.zero);
    expect(await watched.length('/a/one'), 1);
  });

  test('what comes too late is let go of', () async {
    // Windows moves no file that is still open.
    disk = LossyDisk(folders: ['/a'], movesNoOpenFile: true)
      ..onStep = (step, _) async => holds.remove(step)?.future;
    watched = WatchedDisk(disk, within: _within);
    final late = hold(DiskStep.make);
    await expectLater(
      watched.open('/a/one', create: true),
      throwsTrouble(DiskTrouble.gone),
    );
    late.complete();
    await Future<void>.delayed(Duration.zero);
    await watched.rename('/a/one', '/a/two');
    expect(disk.paths, ['/a/two']);
  });

  test('an error comes as it is', () async {
    disk.refuseNext(DiskStep.make, DiskTrouble.noSpace);
    await expectLater(
      watched.claim('/a/one'),
      throwsTrouble(DiskTrouble.noSpace),
    );
    expect(await watched.claim('/a/one'), isTrue);
  });
}
