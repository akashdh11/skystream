import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// A film with a broken part looks to mpv much like one of which the server sends
// something else. But it is the film, and goes on behind that.
void main() {
  group('on a real mpv, a film that is broken', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_broken');
      await makeWithFfmpeg(films.path, [
        ...['-f', 'lavfi', '-i', 'testsrc2=size=160x90:rate=25'],
        ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
        ...['-t', '120', '-c:v', 'libx264', '-preset', 'ultrafast', '-g', '50'],
        ...['-pix_fmt', 'yuv420p', '-c:a', 'aac', '-ac', '2', 'film.mp4'],
      ]);
      Future<void> spoil(
        String name, {
        (num, num)? picture,
        (num, num)? sound,
        List<String> more = const [],
      }) {
        List<String> between(String track, (num, num)? part) => switch (part) {
          (final from, final to) => [
            '-bsf:$track',
            'noise=amount=if(between(pts*tb\\,$from\\,$to)\\,1\\,0)',
          ],
          null => const [],
        };
        return makeWithFfmpeg(films.path, [
          ...['-i', 'film.mp4', '-c', 'copy', ...more],
          ...between('v', picture),
          ...between('a', sound),
          ...['-movflags', '+faststart', '$name.mp4'],
        ]);
      }

      await Future.wait([
        spoil('hole', picture: (30, 55), sound: (30, 55)),
        spoil('scratch', picture: (30, 33), sound: (30, 33)),
        spoil('gap', picture: (30, 60), sound: (30, 60)),
        spoil('blind', picture: (30, 55)),
        spoil('tail', picture: (110, 120), sound: (110, 120)),
        spoil(
          'clip',
          more: ['-t', '40'],
          picture: (35.5, 40),
          sound: (35.5, 40),
        ),
        makeWithFfmpeg(films.path, [
          ...['-i', 'film.mp4', '-t', '10', '-c', 'copy', 'intro.mp4'],
          ...['-t', '80', '-c:v', 'copy', '-ac', '6', 'cinema.mp4'],
        ]),
        makeWithFfmpeg(films.path, [
          ...['-i', 'film.mp4', '-t', '100', '-an'],
          ...['-vf', r'select=lt(t\,40)+not(mod(n\,200))'],
          ...['-fps_mode', 'vfr', '-c:v', 'libx264', '-preset', 'ultrafast'],
          'slides.mp4',
        ]),
        // Twelve hundred pieces of sound in a second.
        spoil(
          'lossless',
          more: ['-c:a', 'truehd', '-strict', '-2'],
          sound: (30, 31),
        ),
      ]);
      // What many a film is made of: mpv can't decode the sound of its second
      // part, which has more channels.
      File('${films.path}/both.txt')
          .writeAsStringSync("file 'intro.mp4'\nfile 'cinema.mp4'\n");
      await makeWithFfmpeg(films.path, [
        ...['-f', 'concat', '-i', 'both.txt', '-c', 'copy', 'mute.mp4'],
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    for (final (name, start, behind) in [
      ('hole', 26, 56),
      ('blind', 26, 57),
      ('mute', 8, 13),
      ('mute', 60, 63),
      ('lossless', 27, 33),
    ]) {
      test('goes on: $name from $start', () async {
        final it = await evening(films);
        await it.open('/$name.mp4', start: Duration(seconds: start));
        await it.until('it is behind that', () => it.position > behind);
        expect(it.engine.current.state, PlaybackState.ready, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        final time = await it.client.getProperty('time-pos') as num?;
        expect(it.position, closeTo(time!, 0.5), reason: '$it');
        expect(it.states, isNot(contains(PlaybackState.failed)));
      }, timeout: inRealTime);
    }

    // More than a server may send for nothing, before it counts as one that sends
    // something else.
    for (final isOpenedThere in [true, false]) {
      final how = isOpenedThere ? 'opened' : 'sent';
      test('goes on behind a long part that is broken, $how there', () async {
        final it = await evening(films);
        const there = Duration(seconds: 32);
        await it.open('/gap.mp4', start: isOpenedThere ? there : null);
        if (!isOpenedThere) {
          await it.until('it plays', () => it.position > 1);
          await it.engine.seekTo(there);
        }
        await it.until('it plays behind that', () => it.position > 63);
        expect(it.engine.current.state, PlaybackState.ready, reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        final time = await it.client.getProperty('time-pos') as num?;
        expect(it.position, closeTo(time!, 0.5), reason: '$it');
        expect(it.position, lessThan(70), reason: '$it');
      }, timeout: inRealTime);
    }

    // The next episode comes, and no other source for the credits.
    for (final (name, start, length) in [
      ('tail', 105, 120),
      ('clip', 32, 40),
    ]) {
      test('has its end: $name', () async {
        final it = await evening(films);
        await it.open('/$name.mp4', start: Duration(seconds: start));
        await it.until('it is over', () => it.isOver);
        expect(it.engine.current.state, PlaybackState.ended, reason: it.log);
        expect(it.told, isEmpty, reason: '$it');
        expect(it.position, closeTo(length, 1), reason: '$it');
      });
    }

    test('may have pictures that stand for long, and no sound', () async {
      final it = await evening(films);
      await it.open('/slides.mp4', start: const Duration(seconds: 78));
      await it.until('it is over', () => it.isOver);
      expect(it.engine.current.state, PlaybackState.ended, reason: it.log);
      expect(it.position, closeTo(96, 1), reason: '$it');
    });

    test('goes back picture by picture once its line broke', () async {
      final it = await evening(films);
      it.server.rate = 800000;
      await it.open('/film.mp4', start: const Duration(seconds: 10));
      await it.until('it plays', () => it.position > 12);
      await it.server.goAway();
      await Future<void>.delayed(const Duration(seconds: 1));
      await it.server.comeBack();
      await it.until('it plays on', () => it.position > 20);
      await it.engine.pause();
      for (var i = 0; i < 160; i++) {
        await it.engine.frameStep(backward: true);
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      expect(it.position, inExclusiveRange(10, 15), reason: '$it');
      await it.engine.play();
      final since = it.position;
      await it.until('it goes on', () => it.position > since + 2);
      expect(it.engine.current.state, PlaybackState.ready, reason: '$it');
      expect(it.told.where((it) => !it.recoverable), isEmpty);
    });

    test('shows the picture behind that in a pause', () async {
      final it = await evening(films);
      await it.open('/scratch.mp4');
      await it.until('it plays', () => it.position > 1);
      await it.engine.pause();
      await it.engine.seekTo(const Duration(seconds: 31));
      await it.until('it has landed', () => it.position > 32, atMost: 10);
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(it.engine.current.state, PlaybackState.ready, reason: '$it');
      expect(it.position, closeTo(33, 2.1), reason: '$it');
      expect(it.told, isEmpty, reason: '$it');
    });
  });
}
