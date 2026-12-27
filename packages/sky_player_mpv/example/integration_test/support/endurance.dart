import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'trial.dart';

/// What only a long time shows: whether a film uses something up picture by
/// picture, or opening by opening. An app has 1024 files on most Linux systems,
/// and dies when it has no more.
final endurance = [
  Check(
    'a film from start to end gathers no open files',
    needsScreen: _none,
    minutes: 13,
    (it) async {
      await it.open(_film);
      await it.untilAt(0);
      await it.playsOn(5);
      final start = await countOpenFiles();
      var (middle, end) = (0, start);
      while (!it.events.any(isAnEnd)) {
        end = await countOpenFiles();
        // At once, for as long as there are files left to say it with.
        expect(
          end,
          lessThan(start + _some),
          reason: '$start at the start, and at ${it.position.round()} s $end',
        );
        if (middle == 0 && it.position >= _length / 2) middle = end;
        await waitFor(1000);
      }
      expect(it.events.where(isAnEnd), [const Ended()]);
      expect(it.position, closeTo(_length, 1));
      return {'start': start, 'middle': middle, 'end': end};
    },
  ),
  Check(
    'twenty films in one player gather no open files',
    needsScreen: _none,
    minutes: 4,
    (it) async {
      final counts = <int>[];
      for (var i = 0; i < 20; i++) {
        await it.open(_film, start: 20 * i);
        await it.untilAt(20 * i);
        await it.playsOn();
        counts.add(await countOpenFiles());
        // What the first ones open for the whole process stays.
        expect(counts.last, lessThan(counts.first + _some), reason: '$counts');
      }
      return {for (final (i, it) in counts.indexed) '${i + 1}': it};
    },
  ),
];

const _none = 'there is no window';
const _film = 'prog.mp4';

/// How long that is, in seconds.
const _length = 600;

/// How many more there may be at a time. Some come and go: the network's, and on
/// Windows those of its threads.
final _some = Platform.isWindows ? 100 : 20;

/// How many files this process has open. On Windows those are its handles, which
/// stand for more than files.
Future<int> countOpenFiles() async {
  if (Platform.isWindows) return _countHandles();
  // Dart can't list them itself: one that closes meanwhile is an error.
  final listed = await Process.run('ls', ['/proc/$pid/fd']);
  return (listed.stdout as String).trim().split('\n').length;
}

int _countHandles() {
  final count = Uint32List(1);
  // -1 stands for this process.
  expect(_getProcessHandleCount(-1, count.address), isNot(0));
  return count.single;
}

/// Windows' own, in kernel32.dll, which every process has.
@Native<Int32 Function(IntPtr, Pointer<Uint32>)>(
  symbol: 'GetProcessHandleCount',
  isLeaf: true,
)
external int _getProcessHandleCount(int process, Pointer<Uint32> count);
