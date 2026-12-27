import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// Some servers answer each range as if they knew them, and send the file's
// beginning. mpv can't decode that, or finds nothing in it, and runs to the end:
// for it the film is over then.
void main() {
  group(
    'on a real mpv, a server that makes up its ranges',
    skip: skipWithoutFilms,
    () {
      late Directory films;

      setUpAll(() async {
        films = await Directory.systemTemp.createTemp('sky_made_up');
        await makeFilms(films.path);
        await makeWithFfmpeg(films.path, [
          ...['-i', 'film.mp4', '-c', 'copy', 'film.mkv'],
          ...['-c', 'copy', 'film.ts'],
          ...['-t', '60', '-vf', 'scale=160:90', '-c:v', 'mpeg2video'],
          ...['-c:a', 'mp2', 'recording.ts'],
          ...['-vf', 'scale=160:90', '-c:v', 'libx264', '-preset', 'ultrafast'],
          ...['-b:v', '1M', '-maxrate', '1M', '-bufsize', '1M', '-g', '50'],
          ...['-c:a', 'copy', '-movflags', '+faststart', 'small.mp4'],
        ]);
      });
      tearDownAll(() => films.delete(recursive: true));

      /// The film fails for good at [place], and nobody hears of an end.
      Future<void> failsAt(double place, Evening it, FailureKind kind) async {
        await it.until('it is over', () => it.isOver, atMost: 20);
        expect(it.engine.current.state, PlaybackState.failed, reason: it.log);
        expect(it.states, isNot(contains(PlaybackState.ended)));
        expect(it.told, hasLength(1), reason: '$it');
        expect(it.told.single.kind, kind, reason: '$it');
        expect(it.told.single.recoverable, isFalse, reason: '$it');
        expect(it.position, closeTo(place, 1), reason: '$it');
      }

      for (final name in ['film.mp4', 'film.mkv', 'film.ts']) {
        // Also where no more than a tenth is left.
        for (final place in [90, 113]) {
          test('has no end of $name behind a seek to $place', () async {
            final it = await evening(films);
            await it.open('/$name');
            await it.until('it plays', () => it.position > 1);
            it.server.makesUpRanges = true;
            await it.engine.seekTo(Duration(seconds: place));
            await failsAt(place.toDouble(), it, FailureKind.source);
          });
        }

        test('sends $name only from its start', () async {
          final it = await evening(films);
          it.server.makesUpRanges = true;
          await it.open('/$name', start: const Duration(seconds: 90));
          await failsAt(90, it, FailureKind.wholeFileOnly);
        });
      }

      test('has no end of a recording that says no length', () async {
        final it = await evening(films);
        it.server.makesUpRanges = true;
        await it.open('/recording.ts', start: const Duration(seconds: 40));
        await failsAt(40, it, FailureKind.wholeFileOnly);
      });

      test('is found out on a slow line, long before the end', () async {
        final it = await evening(films);
        await it.open('/small.mp4');
        await it.until('it plays', () => it.position > 1);
        it.server
          ..makesUpRanges = true
          ..rate = 4000000;
        await it.engine.seekTo(const Duration(seconds: 20));
        final since = it.clock.elapsed;
        await failsAt(20, it, FailureKind.source);
        // The rest of the film takes half a minute on that line.
        expect((it.clock.elapsed - since).inSeconds, lessThan(15));
      });

      for (final name in ['film.mkv', 'film.ts']) {
        test(
          'loses $name where it fell silent once',
          timeout: inRealTime,
          () async {
            final it = await evening(films);
            it.server
              ..makesUpRanges = true
              ..silentAfter = (_) => 30 << 20;
            await it.open('/$name', budget: farAhead);
            // All that comes is here by now, and nobody has asked again yet.
            await it.until('it plays', () => it.position > 2);
            it.server.silentAfter = (_) => null;
            await it.until('it is over', () => it.isOver, atMost: 60);
            expect(
              it.engine.current.state,
              PlaybackState.failed,
              reason: it.log,
            );
            expect(it.told.single.kind, FailureKind.source, reason: '$it');
            expect(it.told.single.recoverable, isFalse, reason: '$it');
            expect(it.position, greaterThan(20), reason: '$it');
          },
        );
      }

      for (final name in ['film.mp4', 'film.mkv', 'film.ts']) {
        test('loses $name where its line broke', () async {
          final it = await evening(films);
          it.server.rate = 14000000;
          // Far enough in that its beginning isn't here.
          await it.open('/$name', start: const Duration(seconds: 40));
          await it.until('it plays', () => it.position > 41);
          it.server.makesUpRanges = true;
          await it.server.goAway();
          it.server.rate = null;
          await it.server.comeBack();
          // Where that is depends on what mpv had by then. It never goes back.
          var last = 40.0;
          it.engine.snapshots.listen((now) {
            final at = now.clock.anchor.inMilliseconds / 1000;
            expect(at, greaterThan(last - 0.3), reason: '$it');
            last = at;
          });
          await it.until('it is over', () => it.isOver, atMost: 30);
          expect(it.engine.current.state, PlaybackState.failed, reason: it.log);
          expect(it.told.last.kind, FailureKind.source, reason: '$it');
          expect(it.told.last.recoverable, isFalse, reason: '$it');
          expect(it.position, inExclusiveRange(41, 70), reason: '$it');
        });
      }
    },
  );
}
