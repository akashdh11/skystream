import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_downloads/sky_downloads.dart'
    show DriveRoom, kLargestOnFat32, unknownRoom;
import 'package:skystream/common/downloads/free_space.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final asked = <MethodCall>[];

  void answer(FutureOr<Object?> Function() reply) {
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      asked.add(call);
      return await reply();
    });
  }

  setUp(asked.clear);
  tearDown(() => messenger.setMockMethodCallHandler(storageChannel, null));

  group('the room on a drive', () {
    for (final system in ['android', 'ios', 'macos']) {
      test('comes from the runner on $system', () async {
        answer(() => {'free': 5000000000, 'largestFile': kLargestOnFat32});

        expect(await FreeSpace(system: system).at('/films'), (
          free: 5000000000,
          largestFile: kLargestOnFat32,
        ));
        expect(asked.single.method, 'room');
        expect(asked.single.arguments, '/films');
      });
    }

    test('is asked of the system itself on Windows and Linux', () async {
      Future<DriveRoom> windows(String folder) async =>
          (free: 1, largestFile: null);
      Future<DriveRoom> linux(String folder) async =>
          (free: 2, largestFile: null);
      FreeSpace on(String system) =>
          FreeSpace(system: system, onWindows: windows, onLinux: linux);

      expect((await on('windows').at('/films')).free, 1);
      expect((await on('linux').at('/films')).free, 2);
      expect(asked, isEmpty);
    });

    test('is unknown where the runner leaves something out', () async {
      answer(() => {'free': null});
      expect(await FreeSpace(system: 'android').at('/films'), unknownRoom);

      answer(() => {'free': -1, 'largestFile': 'much'});
      expect(await FreeSpace(system: 'ios').at('/films'), unknownRoom);

      answer(() => null);
      expect(await FreeSpace(system: 'macos').at('/films'), unknownRoom);
    });

    test('is unknown when the question fails', () async {
      answer(() => throw PlatformException(code: 'error'));
      expect(await FreeSpace(system: 'android').at('/films'), unknownRoom);

      messenger.setMockMethodCallHandler(storageChannel, null);
      expect(await FreeSpace(system: 'android').at('/films'), unknownRoom);

      final broken = FreeSpace(
        system: 'windows',
        onWindows: (_) => throw ArgumentError('no such library'),
      );
      expect(await broken.at('/films'), unknownRoom);
    });

    test('is unknown when a drive never answers', () async {
      final never = FreeSpace(
        system: 'linux',
        limit: const Duration(milliseconds: 20),
        onLinux: (_) => Completer<DriveRoom>().future,
      );
      expect(await never.at('/films'), unknownRoom);
      expect(FreeSpace(system: 'linux').limit, const Duration(seconds: 3));
    });
  });

  group('whether a film has room', () {
    const spare = kRoomToSpare;

    test('counts 200 MB that stay free', () {
      expect(spare, 209715200);
      expect(
        hasRoomFor(1000, room: (free: 1000 + spare, largestFile: null)),
        isTrue,
      );
      expect(
        hasRoomFor(1001, room: (free: 1000 + spare, largestFile: null)),
        isFalse,
      );
    });

    test('counts what the others still need', () {
      const DriveRoom room = (free: 5000 + spare, largestFile: null);
      expect(hasRoomFor(3000, room: room, promised: 2000), isTrue);
      expect(hasRoomFor(3000, room: room, promised: 2001), isFalse);
    });

    test('is yes when nobody knows', () {
      expect(hasRoomFor(1 << 50, room: unknownRoom), isTrue);
      expect(canHold(1 << 50, room: unknownRoom), isTrue);
    });

    test('asks how large one file may be: FAT32 ends a byte under 4 GB', () {
      const DriveRoom stick = (free: 1 << 40, largestFile: kLargestOnFat32);
      expect(canHold(4294967295, room: stick), isTrue);
      expect(canHold(4294967296, room: stick), isFalse);
    });
  });
}
