import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';
import 'made_up_disk.dart';

const film = 'https://host.example/film.m3u8';
const speedFile = '/cache/line-speed';

void main() {
  late MadeUpDisk disk;
  setUp(() => disk = MadeUpDisk());

  /// A start of the app, with what the last one has left on the [disk].
  void onStart(
    void Function(EngineUnderTest it) body, {
    String? cacheDir = '/cache',
  }) => IOOverrides.runWithIOOverrides(
    () => EngineUnderTest.run(isQuick: false, cacheDir: cacheDir, body),
    disk,
  );

  String? kept() => switch (disk.files[speedFile]) {
    final bytes? => utf8.decode(bytes),
    null => null,
  };

  /// What the film that is opened now may need at the start, in bits a second.
  int limitOf(EngineUnderTest it) {
    it.open(film);
    final loads = it.fake.commands.where((it) => it.first == 'loadfile');
    final arguments = loads.last[1]! as Map<Object?, Object?>;
    final options = arguments['options']! as Map<Object?, Object?>;
    return int.parse(options['hls-bitrate']! as String);
  }

  /// Plays a film that shows the line to carry so many Mbit/s.
  void showSpeed(EngineUnderTest it, double mbit) {
    it.play(film);
    LineSpeed.shared.carried((mbit * 1e6).round());
  }

  test('the estimate of the last film is there after a restart', () {
    onStart((it) {
      expect(limitOf(it), 5600000);
      showSpeed(it, 20);
      expect(kept(), isNull, reason: 'It still plays.');
      it
        ..ask((engine) => engine.stop())
        ..leave(MpvEndFileReason.stop);
      expect(kept(), '20000000');
    });
    onStart((it) => expect(limitOf(it), 14000000));
    // Never half a number, whenever the app goes.
    expect(disk.written, ['$speedFile.new']);
    expect(disk.files.keys, [speedFile]);
  });

  test('it is kept when a film ends, fails, or the app goes', () {
    final ends = <String, void Function(EngineUnderTest it)>{
      'ends': (it) => it.playOut(),
      'fails': (it) => it.leave(MpvEndFileReason.error, error: -13),
      'the app goes': (it) => it.dispose(),
    };
    for (final MapEntry(key: name, value: end) in ends.entries) {
      disk = MadeUpDisk();
      onStart((it) {
        showSpeed(it, 30);
        end(it);
        expect(kept(), '30000000', reason: name);
      });
    }
  });

  test('a start without a film leaves it as it was', () {
    disk.files[speedFile] = utf8.encode('20000000\n');
    onStart((it) => it.pass(seconds(1)));
    expect(kept(), '20000000\n');
    disk.files.clear();
    onStart((it) => it.pass(seconds(1)));
    expect(disk.files, isEmpty, reason: 'A guess is nothing to keep.');
  });

  test('a file nobody can read counts as none', () {
    for (final (content, limit) in [
      (utf8.encode(''), 5600000),
      (utf8.encode('fast'), 5600000),
      (utf8.encode('0'), 5600000),
      (utf8.encode('-20000000'), 5600000),
      (utf8.encode('2e7'), 5600000),
      ([0xff, 0xfe, 0x80], 5600000),
      (utf8.encode('99999999999999999999999999'), 5600000),
      // Faster than anything is only fast.
      (utf8.encode('999999999999'), 700000000),
    ]) {
      disk.files[speedFile] = content;
      onStart((it) => expect(limitOf(it), limit, reason: '$content'));
    }
  });

  test('no film waits for a slow disk, and what comes from it late says less '
      'than a film', () {
    for (final (mbit, limit) in [(null, 14000000), (3.0, 2100000)]) {
      disk.files[speedFile] = utf8.encode('20000000');
      // Whoever waits for it goes on at once, on their own clock.
      final gate = disk.gates[speedFile] = Completer.sync();
      onStart((it) {
        expect(limitOf(it), 5600000);
        for (var second = 0; second < 16 && mbit != null; second++) {
          LineSpeed.shared.learn((mbit * 1e6).round());
        }
        disk.gates.clear();
        gate.complete();
        it.clock.settle();
        expect(limitOf(it), limit);
      });
    }
  });

  test('a full disk costs nothing but the estimate', () {
    disk.isFull = true;
    onStart((it) {
      showSpeed(it, 20);
      it
        ..seek(599)
        ..land(599)
        ..playOut();
      expect(it.state, PlaybackState.ended);
    });
    expect(disk.files, isEmpty);
  });

  test("the folder for mpv's shaders is there before mpv", () {
    onStart((it) {
      expect(disk.folders, {'/cache/shaders'});
      expect(it.fake.initialOptions['gpu-shader-cache-dir'], '/cache/shaders');
    });
  });

  test('without a folder nothing is kept', () {
    onStart(cacheDir: null, (it) {
      showSpeed(it, 20);
      it
        ..seek(599)
        ..land(599)
        ..playOut();
    });
    expect(disk.files, isEmpty);
    expect(disk.folders, isEmpty);
  });
}
