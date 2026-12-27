import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// Where there is no picture, or only the one on the cover, the sound alone says
// whether what comes is the file.
void main() {
  group('on a real mpv, sound alone', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_sound');
      await makeWithFfmpeg(films.path, [
        ...['-f', 'lavfi', '-i', 'testsrc2=size=160x90:rate=25'],
        // Noise, so that no buffer below the player holds much of it.
        ...['-f', 'lavfi', '-i', 'anoisesrc=sample_rate=48000:amplitude=0.1'],
        ...['-t', '120', '-map', '1:a', '-c:a', 'flac', 'song.flac'],
        ...['-t', '120', '-map', '1:a', '-c:a', 'flac', 'song.mka'],
        ...['-t', '120', '-map', '1:a', '-c:a', 'aac', '-b:a', '320k'],
        ...['-movflags', '+faststart', 'song.m4a'],
        ...['-map', '0:v', '-frames:v', '1', 'cover.png'],
      ]);
      await makeWithFfmpeg(films.path, [
        ...['-i', 'song.m4a', '-i', 'cover.png', '-map', '0', '-map', '1'],
        ...['-c', 'copy', '-disposition:v', 'attached_pic', 'cover.m4a'],
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    for (final name in ['song.flac', 'song.mka', 'song.m4a', 'cover.m4a']) {
      test('plays behind a seek and ends: $name', () async {
        final it = await evening(films);
        await it.open('/$name');
        await it.until('it plays', () => it.position > 1, atMost: 15);
        await it.engine.seekTo(const Duration(seconds: 90));
        await it.until('it plays there', () => it.position > 92, atMost: 15);
        await it.engine.seekTo(const Duration(seconds: 116));
        await it.until('it is over', () => it.isOver, atMost: 15);
        expect(it.engine.current.state, PlaybackState.ended, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
      }, timeout: inRealTime);

      test('fails where the server makes it up: $name', () async {
        final it = await evening(films);
        await it.open('/$name');
        await it.until('it plays', () => it.position > 1, atMost: 15);
        it.server.makesUpRanges = true;
        await it.engine.seekTo(const Duration(seconds: 90));
        await it.until('it is over', () => it.isOver, atMost: 40);
        expect(it.engine.current.state, PlaybackState.failed, reason: '$it');
        expect(it.position, closeTo(90, 2), reason: '$it');
      }, timeout: inRealTime);
    }
  });
}
