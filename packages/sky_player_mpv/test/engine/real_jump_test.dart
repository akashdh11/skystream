import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// A film in one file on a server that has to be waited for with each new
// connection. A jump a little beyond what is loaded reads on over the connection
// there is, if the film comes that far sooner than a new one would
// (tool/patches/mpv-read-on.patch).
void main() {
  group('on a real mpv, a jump', skip: skipWithoutFilms, () {
    late Directory films;
    const length = 90;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_jump');
      await makeWithFfmpeg(films.path, const [
        ...['-f', 'lavfi', '-i', 'testsrc2=size=320x180,noise=alls=60:allf=t'],
        ...['-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
        ...['-t', '$length', '-r', '25', '-c:v', 'libx264'],
        ...['-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-bf', '2'],
        ...['-g', '200', '-sc_threshold', '0', '-b:v', '1M', '-maxrate', '1M'],
        ...['-bufsize', '1M', '-c:a', 'aac', 'film.mkv'],
      ]);
      await makeWithFfmpeg(films.path, const [
        ...['-i', 'film.mkv', '-c', 'copy', '-movflags', '+faststart'],
        'film.mp4',
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    /// Opens the film [name] over a line [times] as fast as the film.
    Future<Evening> open(
      String name, {
      required double times,
      required Duration delay,
    }) async {
      final it = await evening(films);
      final size = File(p.join(films.path, name)).lengthSync();
      it.server
        ..delay = delay
        ..rate = size * 8 * times ~/ length;
      await it.open('/$name', budget: farAhead);
      await it.until('it plays', () => it.position > .5);
      return it;
    }

    /// Jumps to [second], and answers how long it took until the film played.
    Future<double> jump(Evening it, double second) async {
      final clock = Stopwatch()..start();
      await it.engine.seekTo(Duration(milliseconds: (second * 1000).round()));
      await it.until('it plays at $second', () => it.position > second + .04);
      expect(it.position, lessThan(second + 1), reason: '$it');
      return clock.elapsedMilliseconds / 1000;
    }

    int asked(Evening it, String name) =>
        it.server.asked.where((path) => path == '/$name').length;

    for (final name in const ['film.mkv', 'film.mp4']) {
      test('three jumps in $name read on', timeout: inRealTime, () async {
        const delay = Duration(seconds: 5);
        final it = await open(name, times: 15, delay: delay);
        // One more was sent beside the first, which was long without an answer.
        final before = asked(it, name);
        final took = [
          for (final second in const [10.5, 20.5, 30.5]) await jump(it, second),
        ];
        printOnFailure('took $took\n${it.log}');
        // ignore: avoid_print
        print(
          'MEASURED $name: $took s, ${asked(it, name) - before} connections',
        );
        expect(took, everyElement(lessThan(1.5)));
        expect(asked(it, name), before);
        // Nothing is wrong with what is shown and heard behind them.
        await it.until('it plays on', () => it.position > 33);
        expect(it.log, isNot(contains('reference')), reason: '$it');
        expect(await it.offSync(), lessThan(.2), reason: '$it');
        expect(it.told, isEmpty, reason: '$it');
        // And back into what is held.
        expect(await jump(it, 12), lessThan(1));
        expect(asked(it, name), before);
      });
    }

    test('two jumps at once read on', timeout: inRealTime, () async {
      const delay = Duration(seconds: 5);
      final it = await open('film.mkv', times: 15, delay: delay);
      final before = asked(it, 'film.mkv');
      await it.engine.seekTo(const Duration(seconds: 12));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await jump(it, 22), lessThan(2.5), reason: it.log);
      expect(asked(it, 'film.mkv'), before);
    });

    test('one far beyond asks anew', timeout: inRealTime, () async {
      const delay = Duration(milliseconds: 500);
      final it = await open('film.mkv', times: 1.2, delay: delay);
      final took = await jump(it, 70);
      // ignore: avoid_print
      print('MEASURED far beyond on a slow line: $took s');
      expect(took, lessThan(12), reason: it.log);
      expect(asked(it, 'film.mkv'), greaterThan(1));
    });

    // Soon after the jump the target is far on. Later it is so near that mpv would
    // read up to it over the same connection, however silent that is. The first
    // seek in an MKV also asks for its index, over a connection of its own.
    for (final (name, after, connections) in const [
      ('film.mp4', 150, 1),
      ('film.mp4', 850, 1),
      ('film.mkv', 850, 2),
    ]) {
      test(
        'one in $name asks anew when no more comes after $after ms',
        timeout: inRealTime,
        () async {
          const delay = Duration(seconds: 3);
          final it = await open(name, times: 10, delay: delay);
          final clock = Stopwatch()..start();
          await it.engine.seekTo(const Duration(seconds: 16));
          await Future<void>.delayed(Duration(milliseconds: after));
          // The connection dies without a word.
          it.server.hush();
          await it.until('it plays at 16', () => it.position > 16.04);
          final took = clock.elapsedMilliseconds / 1000;
          // ignore: avoid_print
          print('MEASURED a jump in $name, no more after $after ms: $took s');
          final most = 4 + connections * delay.inSeconds;
          expect(took, lessThan(most), reason: it.log);
          await it.until('it plays on', () => it.position > 18);
          expect(it.told, isEmpty, reason: '$it');
          // A read that is broken off isn't a broken film.
          expect(it.log, isNot(contains('corrupt')), reason: it.log);
          expect(it.log, isNot(contains('partial file')), reason: it.log);
        },
      );
    }

    test('one goes on when the line is back', timeout: inRealTime, () async {
      const delay = Duration(seconds: 3);
      final it = await open('film.mkv', times: 10, delay: delay);
      await it.engine.seekTo(const Duration(seconds: 16));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await it.server.goAway();
      await Future<void>.delayed(const Duration(seconds: 4));
      await it.server.comeBack();
      await it.until('it plays at 16', () => it.position > 17, atMost: 25);
      expect(it.position, lessThan(18));
      expect(
        it.told,
        everyElement(isA<Failed>().having((it) => it.recoverable, '', isTrue)),
        reason: '$it',
      );
    });
  });
}
