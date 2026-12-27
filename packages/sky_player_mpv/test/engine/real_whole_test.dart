import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// Some servers send a film only as a whole, whatever part they are asked for.
// mpv calls such a film one that can't be seeked, and still goes anywhere in what
// it holds.
void main() {
  group(
    'on a real mpv, a film that comes only as a whole',
    skip: skipWithoutFilms,
    () {
      late Directory films;

      setUpAll(() async {
        films = await Directory.systemTemp.createTemp('sky_whole');
        await makeFilms(films.path);
      });
      tearDownAll(() => films.delete(recursive: true));

      test('goes back and forth in what mpv holds, and nowhere else', () async {
        final it = await evening(films);
        it.server.sendsWhole = true;
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 6);
        expect(it.engine.current.isSeekable, isTrue, reason: '$it');
        final asked = it.server.asked.length;

        await it.engine.seekTo(const Duration(seconds: 1));
        await it.until('it is back', () => it.position < 4);
        await it.until('it plays there', () => it.position > 2);
        final loaded = it.engine.current.buffered;
        expect(loaded, greaterThan(const Duration(seconds: 7)));
        await it.engine.seekTo(loaded - const Duration(seconds: 2));
        await it.until('it is ahead', () {
          return it.position > loaded.inSeconds - 3 &&
              it.engine.current.state == PlaybackState.ready;
        });

        // Nothing has come from there, and nothing ever does before the rest has.
        final before = it.position;
        await it.engine.seekTo(const Duration(seconds: 110));
        await Future<void>.delayed(const Duration(seconds: 1));
        expect(
          it.position,
          inInclusiveRange(before, before + 5),
          reason: '$it',
        );
        // The server was asked for a part, once.
        await it.engine.seekTo(const Duration(seconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(it.server.asked, hasLength(asked + 1));
        expect(it.told, isEmpty, reason: '$it');
      });

      test('goes anywhere if its server sends parts after all', () async {
        final it = await evening(films);
        it.server
          ..hidesParts = true
          // Too slow to have it all here before the jump.
          ..rate = File('${films.path}/film.mp4').lengthSync() * 8 ~/ 40;
        await it.open('/film.mp4');
        await it.until('it plays', () => it.position > 3);
        final jumped = Stopwatch()..start();
        await it.engine.seekTo(const Duration(seconds: 90));
        await it.until('it is there', () => it.position > 91);
        expect(jumped.elapsed, lessThan(const Duration(seconds: 6)));
        await it.engine.seekTo(const Duration(seconds: 20));
        await it.until('it is back', () {
          return it.position > 21 && it.position < 30;
        });
        expect(it.told, isEmpty, reason: '$it');
      });

      test('begins at a place if its server sends parts after all', () async {
        final it = await evening(films);
        it.server.hidesParts = true;
        await it.open('/film.mp4', start: const Duration(seconds: 60));
        await it.until('it is there', () => it.position > 61);
        expect(it.position, lessThan(66));
        expect(it.told, isEmpty, reason: '$it');
      });

      test('steps back a little without beginning anew', () async {
        // Twelve seconds from one key picture to the next, on a line that is
        // hardly faster than the film: mpv's range ends at the last one.
        await makeWithFfmpeg(films.path, [
          ...[
            '-f',
            'lavfi',
            '-i',
            'testsrc2=size=160x90:rate=25,noise=alls=60:allf=t',
          ],
          ...['-t', '40', '-c:v', 'libx264', '-preset', 'ultrafast'],
          ...['-pix_fmt', 'yuv420p', '-g', '300', '-keyint_min', '300'],
          ...['-sc_threshold', '0', '-b:v', '2M', '-maxrate', '2M'],
          ...['-bufsize', '1M', '-movflags', '+faststart', 'rare.mp4'],
        ]);
        final it = await evening(films);
        final film = File('${films.path}/rare.mp4');
        it.server
          ..sendsWhole = true
          ..rate = film.lengthSync() * 8 ~/ 40 * 23 ~/ 20;
        await it.open('/rare.mp4');
        await it.until('it plays', () => it.position > 17.5);
        expect(
          it.engine.current.buffered,
          lessThan(const Duration(seconds: 24)),
        );
        final asked = it.server.asked.length;

        final from = it.position;
        await it.engine.seekTo(
          Duration(milliseconds: ((from - 5) * 1000).round()),
        );
        await it.until('it is back', () => it.position < from - 2);
        expect(it.position, greaterThan(11), reason: '$it');
        await it.until('it plays there', () => it.position > 14);
        expect(it.engine.current.isSeekable, isTrue);
        expect(it.server.asked, hasLength(asked));
        expect(it.told, isEmpty, reason: '$it');
      });
    },
  );
}
