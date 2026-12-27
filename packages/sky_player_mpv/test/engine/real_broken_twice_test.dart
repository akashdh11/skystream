import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// What a judge of made-up ranges could take for them, one after another.
void main() {
  group('on a real mpv', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_twice');
      await makeFilms(films.path);
      await makeWithFfmpeg(films.path, [
        ...['-i', 'film.mp4', '-c', 'copy', 'film.mkv'],
        ...['-c', 'copy', 'film.ts'],
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    for (final name in ['film.mp4', 'film.mkv', 'film.ts']) {
      test(
        '$name plays on after a line that broke twice',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          it.server.rate = 14000000;
          await it.open('/$name', start: const Duration(seconds: 40));
          await it.until('it plays', () => it.position > 41);
          for (final upTo in [44, 52]) {
            await it.server.goAway();
            await Future<void>.delayed(const Duration(milliseconds: 700));
            await it.server.comeBack();
            await it.until('it goes on to $upTo', () => it.position > upTo);
          }
          it.server.rate = null;
          await it.until('and on', () => it.position > 58, atMost: 30);
          expect(
            it.states,
            isNot(contains(PlaybackState.failed)),
            reason: '$it',
          );
          expect(it.told.where((f) => !f.recoverable), isEmpty, reason: '$it');
        },
      );

      test('$name plays at the last of several seeks', () async {
        final it = await evening(films);
        await it.open('/$name');
        await it.until('it plays', () => it.position > 1);
        for (final to in [90, 30, 100, 50]) {
          await it.engine.seekTo(Duration(seconds: to));
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        await it.until('it plays there', () => it.position > 53, atMost: 20);
        expect(it.position, lessThan(60), reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
      });

      test('a seek right after another finds out what is made up', () async {
        final it = await evening(films);
        await it.open('/$name');
        await it.until('it plays', () => it.position > 1);
        it.server.makesUpRanges = true;
        unawaited(it.engine.seekTo(const Duration(seconds: 90)));
        await it.engine.seekTo(const Duration(seconds: 70));
        await it.until('it is over', () => it.isOver, atMost: 20);
        expect(it.engine.current.state, PlaybackState.failed, reason: it.log);
        expect(it.told.last.kind, FailureKind.source, reason: '$it');
        expect(it.position, closeTo(70, 1), reason: '$it');
      });
    }
  });
}
