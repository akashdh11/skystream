import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// Films in one file whose key pictures are twelve seconds apart, on a line half
// as fast again as the film. For another track our mpv reads from the film's
// place on, and not from the key picture before it
// (tool/patches/mpv-refresh-place.patch).
void main() {
  group('on a real mpv, another track of one file', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_refresh');
      // For each line of a subtitle its first second and its last one.
      void subtitle(String name, List<(int, int)> lines) {
        String at(int second) => '00:00:${'$second'.padLeft(2, '0')},000';
        File(p.join(films.path, '$name.srt')).writeAsStringSync(
          [
            for (final (n, (from, to)) in lines.indexed)
              '${n + 1}\n${at(from)} --> ${at(to)}\n$name $from\n',
          ].join('\n'),
        );
      }

      subtitle('short', [for (var at = 0; at < 30; at += 5) (at, at + 5)]);
      subtitle('long', const [(2, 11), (12, 30)]);
      await makeWithFfmpeg(films.path, const [
        ...['-f', 'lavfi', '-i', 'testsrc2=size=320x180,noise=alls=60:allf=t'],
        ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
        ...['-f', 'lavfi', '-i', 'sine=frequency=880:sample_rate=48000'],
        ...['-i', 'short.srt', '-i', 'long.srt', '-t', '32', '-r', '25'],
        ...['-map', '0', '-map', '1', '-map', '2', '-map', '3', '-map', '4'],
        ...['-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p'],
        ...['-bf', '2', '-g', '300', '-sc_threshold', '0', '-b:v', '2M'],
        ...['-maxrate', '2M', '-bufsize', '1M', '-c:a', 'aac', '-c:s', 'srt'],
        'film.mkv',
      ]);
      const packed = ['-i', 'film.mkv', '-c', 'copy', '-c:s', 'mov_text'];
      const front = ['-movflags', '+faststart'];
      await makeWithFfmpeg(films.path, const [
        ...[...packed, '-map', '0', ...front, 'film.mp4'],
      ]);
      await makeWithFfmpeg(films.path, const [
        ...[...packed, '-map', '0:v', '-map', '0:a', ...front, 'sounds.mp4'],
      ]);
      // A subtitle of pictures: from 2 s to 11 s, with other colours from 6 s on,
      // and from 12 s to 30 s.
      File(p.join(films.path, 'pictures.sup')).writeAsBytesSync([
        ...[..._shows(0, 2), ..._recolours(1, 6), ..._clears(2, 11)],
        ...[..._shows(3, 12), ..._clears(4, 30)],
      ]);
      await makeWithFfmpeg(films.path, const [
        // It takes the first time in there for zero.
        ...['-i', 'film.mkv', '-itsoffset', '2', '-i', 'pictures.sup'],
        ...['-map', '0', '-map', '1', '-c', 'copy', 'pictures.mkv'],
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// The film [name], shortly before its second key picture.
    Future<Evening> late(String name) async {
      final it = await evening(films);
      final size = File(p.join(films.path, name)).lengthSync();
      it.server.rate = size * 8 ~/ 32 * 3 ~/ 2;
      await it.open('/$name');
      await it.until('it is far in the first group', () => it.position > 9);
      return it;
    }

    // From the key picture on, it would have to stand for six seconds.
    Future<void> goesOnSoon(Evening it) async {
      final from = it.position;
      await it.until('the film goes on', () => it.position > from + 1.5);
      expect(it.stoodFor, lessThan(3), reason: '$it');
      expect(it.told, isEmpty, reason: '$it');
      expect(await it.offSync(), lessThan(.2), reason: '$it');
    }

    for (final name in const ['film.mkv', 'sounds.mp4']) {
      test('a sound of $name comes soon', timeout: inRealTime, () async {
        final it = await late(name);
        await it.engine.selectTrack(const TrackRef(TrackType.audio, 'a:2'));
        await goesOnSoon(it);
        expect(await it.client.getProperty('aid'), 2);
      });
    }

    for (final name in const ['film.mkv', 'film.mp4']) {
      test('the line of $name that is on shows', timeout: inRealTime, () async {
        final it = await late(name);
        Future<Object?> line() =>
            it.client.getProperty('sub-text').catchError((_) => null);

        final clock = Stopwatch()..start();
        await it.engine.selectTrack(const TrackRef(TrackType.text, 's:2'));
        while (await line() != 'long 2' && clock.elapsed.inSeconds < 10) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(await line(), 'long 2', reason: '$it');
        expect(clock.elapsed.inMilliseconds, lessThan(1000), reason: '$it');
        await goesOnSoon(it);
        // And the lines after it come, of this subtitle as of another one.
        await it.until('it is in the next line', () => it.position > 12.5);
        expect(await line(), 'long 12');
        await it.engine.selectTrack(const TrackRef(TrackType.text, 's:1'));
        await it.until('it is in the fourth line', () => it.position > 16);
        expect(await line(), 'short 15');
      });
    }

    test('a picture that is on shows', timeout: inRealTime, () async {
      final it = await late('pictures.mkv');
      Future<Object?> begin() =>
          it.client.getProperty('sub-start').catchError((_) => null);

      final clock = Stopwatch()..start();
      await it.engine.selectTrack(const TrackRef(TrackType.text, 's:3'));
      while (await begin() != 6 && clock.elapsed.inSeconds < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(await begin(), 6, reason: '$it');
      expect(clock.elapsed.inMilliseconds, lessThan(1000), reason: '$it');
      // FFmpeg says so of new colours for a picture that it doesn't have.
      expect(it.log, isNot(contains('Invalid object')), reason: '$it');
      await goesOnSoon(it);
      await it.until('it is in the next line', () => it.position > 12.5);
      expect(await begin(), 12);
    });

    test('a step back begins at a key picture', timeout: inRealTime, () async {
      final it = await late('film.mkv');
      await it.engine.selectTrack(const TrackRef(TrackType.audio, 'a:2'));
      await it.until('it is in the second group', () => it.position > 15);
      for (final second in const [13, 5]) {
        await it.engine.seekTo(Duration(seconds: second));
        bool isThere() => (it.position - second).abs() < 1;
        await it.until('it is at $second', isThere);
        await it.until('it plays there', () => it.position > second + 1.5);
      }
      // FFmpeg says so of a picture whose key picture is missing.
      expect(it.log, isNot(contains('reference')), reason: '$it');
      expect(it.log, isNot(contains('error while decoding')), reason: '$it');
      expect(it.told, isEmpty, reason: '$it');
    });
  });
}

/// The parts of a PGS subtitle, as they stand in a `.sup` file: picture number
/// [number] shows from [second] on, a box of one colour.
List<int> _shows(int number, int second) => [
  ..._segment(second, 0x16, [..._head(number), 0x80, 0, 0, 1, ..._place]),
  ..._segment(second, 0x17, _window),
  ..._segment(second, 0x14, [0, 0, 1, 235, 128, 128, 255]),
  ..._segment(second, 0x15, [
    ...[0, 0, 0, 0xC0, 0, 0, 4 + 16 * 5, 0, 32, 0, 16],
    for (var row = 0; row < 16; row++) ...[0, 0x80 | 32, 1, 0, 0],
  ]),
  ..._segment(second, 0x80, const []),
];

/// The picture that is there gets another colour.
List<int> _recolours(int number, int second) => [
  ..._segment(second, 0x16, [..._head(number), 0, 0x80, 0, 1, ..._place]),
  ..._segment(second, 0x14, [0, 1, 1, 80, 128, 128, 255]),
  ..._segment(second, 0x80, const []),
];

/// Nothing shows any more.
List<int> _clears(int number, int second) => [
  ..._segment(second, 0x16, [..._head(number), 0, 0, 0, 0]),
  ..._segment(second, 0x17, _window),
  ..._segment(second, 0x80, const []),
];

/// 320x180, and which picture it is.
List<int> _head(int number) => [1, 64, 0, 180, 0x10, 0, number];
const _place = [0, 0, 0, 0, 0, 144, 0, 150];
const _window = [1, 0, 0, 144, 0, 150, 0, 32, 0, 16];

List<int> _segment(int second, int kind, List<int> body) {
  final head = ByteData(13)
    ..setUint16(0, 0x5047)
    ..setUint32(2, second * 90000)
    ..setUint8(10, kind)
    ..setUint16(11, body.length);
  return [...head.buffer.asUint8List(), ...body];
}
