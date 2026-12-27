// Films on a server, played by AetherEngine: they open, pause, seek, end, give
// way to the next one, and outlive a server that goes away.
//
// Serve the media from the repository's root, with one more file in them: 20 s in
// one size, and 20 s in another behind them.
//   for i in 0 1; do ffmpeg -f lavfi -i testsrc2=size=$((1280 - 640 * i))x$((720 - 360 * i)):rate=30:duration=20 \
//     -f lavfi -i sine=duration=20 -c:v libx264 -pix_fmt yuv420p -g 60 -c:a aac \
//     -output_ts_offset $((20 * i)) -f mpegts -; done > tool/qoe/media/twosizes.ts
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/files_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();

/// 60 seconds after its header, and about 36 in truth.
const _cut = 'accept/cut.mp4';

/// Three minutes at 20 Mbit/s: more than any buffer here holds.
const _large = 'accept/prog_20m.mp4';
const _sound = 'accept/sound.m4a';

const _second = Duration(seconds: 1);

/// Ten seconds of silence, as the app's own tests have it.
final _wav = () {
  const rate = 8000;
  final wav = Uint8List(44 + rate * 2 * 10);
  final head = ByteData.sublistView(wav);
  for (final (at, tag) in [
    (0, 'RIFF'),
    (8, 'WAVE'),
    (12, 'fmt '),
    (36, 'data'),
  ]) {
    wav.setRange(at, at + 4, tag.codeUnits);
  }
  head
    ..setUint32(4, wav.length - 8, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(40, wav.length - 44, Endian.little);
  return wav;
}();

void main() {
  startDeviceTests();

  for (final (path, length) in [
    ('prog.mp4', 600.0),
    ('prog.mkv', 600.021),
    ('accept/seekhead.mkv', 120.005),
    ('accept/hevc_eac3.mkv', 120.005),
  ]) {
    testWidgets('$path plays, pauses, seeks and says its length', (
      tester,
    ) async {
      final origin = await Origin.start('plays');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film(path));
      await rig.playsOn();
      expect(rig.now.duration, closeToTime(_second * length, _second * 2));
      expect(rig.now.isSeekable, isTrue);
      expect(rig.now.route, startsWith('aether.'));

      await rig.engine.pause();
      await rig.until('it is paused', () => rig.now.paused && rig.isReady);
      await rig.staysPaused(rig.place);
      await rig.seekAndLand(const Duration(seconds: 90));
      expect(rig.now.paused, isTrue);
      await rig.engine.play();
      await rig.playsOn();
      await rig.seekAndLand(
        const Duration(seconds: 30),
        mode: SeekMode.keyframe,
      );
      await rig.playsOn();
      expect(rig.failures, isEmpty);
    });
  }

  testWidgets('a film ends once, and at its length', (tester) async {
    final origin = await Origin.start('ends');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(
      origin.film('prog.mp4'),
      start: const Duration(seconds: 596),
    );
    await rig.until(
      'it has ended',
      () => rig.now.state == PlaybackState.ended,
      limit: const Duration(seconds: 20),
    );
    expect(rig.place, closeToTime(rig.now.duration, _second));
    // The engine starts a film again from 0:00 when it is told to play there.
    await rig.engine.play();
    await Future<void>.delayed(_second);
    expect(rig.now.state, PlaybackState.ended);
    expect(rig.states.where((it) => it == PlaybackState.ended), hasLength(1));
  });

  testWidgets('a paused film that is dragged to its end has ended', (
    tester,
  ) async {
    final origin = await Origin.start('dragged');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('prog.mp4'), autoPlay: false);
    await rig.until('it is ready', () => rig.isReady);
    await rig.engine.seekTo(rig.now.duration);
    await rig.engine.play();
    await rig.until('it has ended', () => rig.now.state == PlaybackState.ended);
  });

  // A place that was kept from a longer copy.
  for (final start in [_second * 650, const Duration(milliseconds: 599800)]) {
    testWidgets('opened at its end (${start.inSeconds} s) it ends', (
      tester,
    ) async {
      final origin = await Origin.start('atend${start.inSeconds}');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film('prog.mp4'), start: start);
      await rig.until(
        'it has ended',
        () => rig.now.state == PlaybackState.ended,
      );
      expect(rig.states, contains(PlaybackState.ready));
      expect(rig.place, closeToTime(rig.now.duration, _second));
      expect(rig.failures, isEmpty);
    });
  }

  for (final onMpv in [false, true]) {
    testWidgets(
      'from a server without ranges it plays only from its beginning, '
      '${onMpv ? 'mpv' : 'AetherEngine'}',
      (tester) async {
        final origin = await Origin.start('noranges');
        await origin.tell('host', {'norange': 1});
        await _diagnostics.sendAllToMpv(onMpv);
        addTearDown(() => _diagnostics.sendAllToMpv(false));
        final rig = Rig();
        await rig.show(tester);
        await rig.open(origin.film('prog.mkv'), start: _second * 100);
        await rig.untilFailed();
        debugPrint(
          'FILES without ranges, mpv $onMpv: ${rig.failures.toList()}',
        );
        expect(rig.failures.single.kind, FailureKind.wholeFileOnly);
        expect(rig.snapshots.where((it) => it.clock.playing), isEmpty);

        // The same link, as the app opens it then.
        await rig.open(origin.film('prog.mkv'));
        await rig.playsOn(seconds: 2);
        expect(rig.failures, hasLength(1));
        expect(rig.place, lessThan(_second * 60));
        expect(rig.now.isSeekable, isFalse);
      },
    );
  }

  for (final knowsParts in [true, false]) {
    testWidgets(
      'a sound file from a server that knows ${knowsParts ? '' : 'no '}parts',
      (tester) async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final asked = <String>[];
        server.listen((request) {
          final range = request.headers.value(HttpHeaders.rangeHeader);
          asked.add('$range');
          final [from, to] = [
            for (final it in (range ?? 'bytes=0-').split('=').last.split('-'))
              int.tryParse(it),
          ];
          final film = _wav;
          final end = (to ?? film.length - 1).clamp(0, film.length - 1) + 1;
          final response = request.response;
          if (knowsParts && range != null) {
            response
              ..statusCode = HttpStatus.partialContent
              ..headers.set(
                HttpHeaders.contentRangeHeader,
                'bytes ${from ?? 0}-${end - 1}/${film.length}',
              );
          }
          final sent = knowsParts ? film.sublist(from ?? 0, end) : film;
          response
            ..contentLength = sent.length
            ..add(sent);
          unawaited(response.close().then((_) {}, onError: (_) {}));
        });
        final rig = Rig();
        await rig.show(tester);
        await rig.open(
          RemoteSource(
            uri: Uri.parse('http://127.0.0.1:${server.port}/silence.wav'),
            mediaType: MediaType.progressive,
          ),
          start: Duration.zero,
        );
        await rig.until('it plays, or it is lost', () {
          return rig.plays || rig.failures.any((it) => !it.recoverable);
        });
        debugPrint(
          'FILES sound, knows parts $knowsParts: ${rig.now.route}, '
          'asked $asked, ${rig.failures.toList()}',
        );
        await rig.playsOn(seconds: 3);
        // No other try before mpv: the server stays as it is.
        expect(rig.failures.map((it) => it.recoverable), [
          if (!knowsParts) true,
        ]);
      },
    );
  }

  // Its picture may stand from the second size on: the engine gives AVPlayer the
  // whole film under the description of the first.
  testWidgets('a film whose picture changes its size keeps its place', (
    tester,
  ) async {
    final origin = await Origin.start('twosizes');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('twosizes.ts'), start: _second * 12);
    await rig.playsOn();
    final before = rig.snapshots.length;
    await rig.until(
      'the second size plays',
      () => rig.plays && rig.place > _second * 24,
      limit: const Duration(seconds: 60),
    );
    final places = rig.snapshots.skip(before).map((it) => it.clock.anchor);
    debugPrint('FILES two sizes, ${rig.now.route}: ${rig.since(0)}');
    expect(places.every((it) => it >= _second * 11), isTrue);
    expect(rig.failures, isEmpty);
  }, skip: !Platform.isIOS);

  testWidgets('without autoPlay it stands at its start, with a picture', (
    tester,
  ) async {
    final origin = await Origin.start('stands');
    final rig = Rig();
    await rig.show(tester);
    // The second one replaces a film: the engine says 0:00 there until it plays.
    for (final (path, start) in [('prog.mp4', 0), ('prog.mkv', 300)]) {
      final at = Duration(seconds: start);
      await _diagnostics.watchPictures();
      await rig.open(origin.film(path), start: at, autoPlay: false);
      await rig.until('it is ready', () => rig.isReady);
      expect(rig.now.duration, greaterThan(const Duration(seconds: 598)));
      await rig.staysPaused(at);
      expect((await _diagnostics.pictures())!.picture, isTrue);
    }
    await rig.engine.play();
    await rig.playsOn();
    expect(rig.place, greaterThan(const Duration(seconds: 300)));
  });

  testWidgets('open and stop in one breath ends idle, and silent', (
    tester,
  ) async {
    final origin = await Origin.start('stopped');
    final rig = Rig();
    await rig.show(tester);
    await Future.wait([rig.open(origin.film('prog.mkv')), rig.engine.stop()]);
    await rig.until('it is idle', () => rig.now.state == PlaybackState.idle);
    await Future<void>.delayed(_second * 2);
    expect(rig.now.state, PlaybackState.idle);
    expect(rig.states, isNot(contains(PlaybackState.ready)));
    expect(rig.failures, isEmpty);
  });

  testWidgets('a pause while it opens is the last word', (tester) async {
    final origin = await Origin.start('paused');
    final rig = Rig();
    await rig.show(tester);
    // Before the engine has begun, in the midst of its work, and around the first
    // picture.
    for (final wait in [0, 60, 70, 80, 90, 100, 150]) {
      final before = rig.heard.length;
      final opened = rig.open(origin.film('prog.mkv'));
      if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
      await Future.wait([opened, rig.engine.pause()]);
      await rig.until('it is ready', () => rig.isReady && rig.now.paused);
      await rig.staysPaused(rig.place);
      expect(rig.place, lessThan(_second), reason: 'paused after $wait ms');
      expect(rig.since(before), contains(PlaybackState.opening));
    }
  });

  testWidgets('of five seeks in one breath the last one lands', (tester) async {
    final origin = await Origin.start('seeks');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('prog.mp4'));
    await rig.playsOn();
    for (final to in [100, 400, 200, 500]) {
      rig.engine.seekTo(Duration(seconds: to)).ignore();
    }
    await rig.seekAndLand(const Duration(seconds: 350));
    await rig.playsOn(seconds: 2);
    expect(rig.place, lessThan(const Duration(seconds: 360)));
  });

  testWidgets('sound alone is ready, with and without autoPlay', (
    tester,
  ) async {
    final origin = await Origin.start('sound');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film(_sound), autoPlay: false);
    await rig.until('it is ready', () => rig.isReady);
    expect(rig.now.route, 'aether.audio');
    await rig.staysPaused(Duration.zero);

    await rig.open(origin.film(_sound), start: const Duration(seconds: 40));
    await rig.playsOn();
    expect(rig.place, greaterThan(const Duration(seconds: 40)));
    expect(rig.now.duration, closeToTime(_second * 60, _second * 2));
  });

  testWidgets('the next episode comes in place of the last one', (
    tester,
  ) async {
    final origin = await Origin.start('next');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn();
    for (final path in [
      'prog.mp4',
      'accept/hevc_ac3.mkv',
      _sound,
      'prog.mkv',
    ]) {
      final before = rig.heard.length;
      if (path != _sound) await _diagnostics.watchPictures();
      await rig.open(origin.film(path));
      await rig.until(
        'the next one plays',
        () => rig.plays && rig.since(before).contains(PlaybackState.opening),
      );
      final states = rig.since(before);
      expect(states.first, PlaybackState.opening);
      expect(states.where((it) => it == PlaybackState.opening), hasLength(1));
      expect(states, isNot(contains(PlaybackState.idle)));
      if (path != _sound) {
        final seen = (await _diagnostics.pictures())!;
        debugPrint(
          'FILES $path, ${rig.now.route}: black for '
          '${seen.longestBlack.inMilliseconds} ms',
        );
        expect(seen.sampleLayer, rig.now.route == 'aether.software');
        expect(seen.picture, isTrue);
        expect(seen.longestBlack, lessThan(_second));
      }
      await rig.playsOn();
    }
    expect(rig.failures, isEmpty);
  });

  testWidgets('the last picture stays while a slow server has the next', (
    tester,
  ) async {
    final origin = await Origin.start('slownext');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn();
    await origin.tell('rate', {'kbps': 6000});
    await _diagnostics.watchPictures();
    final opening = Stopwatch()..start();
    await rig.open(origin.film(_large));
    await rig.until(
      'the next one is there',
      () => rig.isReady && rig.now.duration < _second * 300,
      limit: const Duration(seconds: 60),
    );
    final seen = (await _diagnostics.pictures())!;
    debugPrint(
      'FILES slow, ${rig.now.route}: ${opening.elapsedMilliseconds} ms, black '
      'for ${seen.longestBlack.inMilliseconds} ms',
    );
    // The engine's own decoders begin at once, and take their layer along.
    if (rig.now.route == 'aether.software') return;
    expect(opening.elapsed, greaterThan(_second * 2));
    // It goes once AVPlayer has the next film, which then loads its first
    // picture: some seconds on this line.
    expect(seen.longestBlack, lessThan(opening.elapsed ~/ 2));
  });

  group('a file that breaks off after 36 of its 60 seconds', () {
    Future<Rig> open(WidgetTester tester, int start) async {
      final origin = await Origin.start('cut');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film(_cut), start: Duration(seconds: start));
      return rig;
    }

    Future<void> fails(Rig rig) async {
      await rig.untilFailed();
      // Where nothing of it plays the other engine has its try first.
      expect(rig.failures.last.kind, FailureKind.source);
      expect(rig.failures.where((it) => !it.recoverable), hasLength(1));
      expect(rig.states, isNot(contains(PlaybackState.ended)));
    }

    testWidgets('plays what is there, and is broken', (tester) async {
      final rig = await open(tester, 30);
      await rig.playsOn(seconds: 4);
      await fails(rig);
    });

    testWidgets('is broken where a seek finds nothing', (tester) async {
      final rig = await open(tester, 0);
      await rig.playsOn();
      await rig.engine.seekTo(const Duration(seconds: 50));
      await fails(rig);
    });

    testWidgets('is broken where it should start', (tester) async {
      await fails(await open(tester, 50));
    });

    testWidgets('plays on after a seek back', (tester) async {
      final rig = await open(tester, 30);
      await rig.playsOn();
      await rig.seekAndLand(const Duration(seconds: 5));
      await rig.playsOn(seconds: 5);
      expect(rig.failures, isEmpty);
    });
  });

  group('a server', () {
    for (final command in ['drop', 'stall']) {
      testWidgets('that goes away for ten seconds ($command)', (tester) async {
        final origin = await Origin.start(command);
        final rig = Rig();
        await rig.show(tester);
        await rig.open(origin.film(_large));
        await rig.playsOn(seconds: 2);
        await origin.tell(command, {'secs': 10});
        await rig.engine.seekTo(const Duration(seconds: 120));
        await rig.playsOn(limit: const Duration(seconds: 50));
        expect(rig.place, greaterThan(const Duration(seconds: 120)));
        expect(rig.failures.where((it) => !it.recoverable), isEmpty);
      });
    }

    testWidgets('that goes away, and somebody pauses', (tester) async {
      final origin = await Origin.start('pausedaway');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film(_large));
      await rig.playsOn(seconds: 2);
      await origin.tell('drop', {'secs': 6});
      await rig.engine.seekTo(const Duration(seconds: 120));
      await Future<void>.delayed(_second);
      await rig.engine.pause();
      await rig.until(
        'it is there again',
        () => rig.isReady,
        limit: const Duration(seconds: 50),
      );
      await rig.staysPaused(const Duration(seconds: 120));
      await rig.engine.play();
      await rig.playsOn();
    });

    testWidgets('that never answers', (tester) async {
      final origin = await Origin.start('silent');
      final rig = Rig();
      await rig.show(tester);
      await origin.tell('stall', {'secs': 90});
      await rig.open(origin.film('prog.mkv'));
      await rig.untilFailed(limit: const Duration(seconds: 60));
      expect(rig.failures.last.kind, FailureKind.network);
      // And the next one plays.
      await origin.tell('reset');
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn();
    });

    testWidgets('that breaks off while a film opens', (tester) async {
      final origin = await Origin.start('breaks');
      final rig = Rig();
      await rig.show(tester);
      await origin.tell('rate', {'kbps': 400});
      await rig.open(origin.film('prog.mkv'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await origin.tell('drop', {'secs': 90});
      await rig.untilFailed(limit: const Duration(seconds: 60));
      expect(rig.failures.where((it) => !it.recoverable), hasLength(1));
      await origin.tell('reset');
      await rig.open(origin.film('prog.mkv'));
      await rig.playsOn();
    });

    testWidgets('that answers 404', (tester) async {
      final origin = await Origin.start('missing');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(origin.film('no_such_film.mkv'));
      await rig.untilFailed();
      expect(rig.failures.single.httpStatus, 404);
    });
  });

  testWidgets('no address is in the log', (tester) async {
    const inPath = 'Pfadwort4711';
    const inQuery = 'Fragewort4711';
    final origin = await Origin.start(inPath);
    final rig = Rig();
    await rig.show(tester);
    Future<void> open(String path, {bool autoPlay = true}) => rig.open(
      RemoteSource(
        uri: origin.media(path).replace(queryParameters: {'key': inQuery}),
        mediaType: MediaType.progressive,
      ),
      autoPlay: autoPlay,
    );

    await open('prog.mkv');
    await rig.playsOn();
    await origin.tell('drop', {'secs': 2});
    await rig.engine.seekTo(const Duration(seconds: 400));
    await rig.playsOn();
    await open(_sound);
    await rig.playsOn();
    // To an address that nobody but the server knows before.
    await origin.tell('host', {'redirect': 1});
    await open('prog.mp4');
    await rig.playsOn();
    await open('$inPath.mkv');
    await rig.untilFailed();
    final lines = (await _diagnostics.countInLog([
      inPath,
      inQuery,
      'sig=',
      // The engine's own line about each load is there, with the address out.
      'load url=<redacted>',
    ]))!;
    expect(lines['load url=<redacted>'], greaterThanOrEqualTo(2));
    expect(lines[inPath], 0);
    expect(lines[inQuery], 0);
    expect(lines['sig='], 0);
  });

  testWidgets('a phone call while a film opens pauses it', (tester) async {
    final origin = await Origin.start('call');
    final rig = Rig();
    await rig.show(tester);
    // Slow enough that the call finds it opening.
    await origin.tell('rate', {'kbps': 8000});
    await rig.open(origin.film('prog.mkv'));
    await rig.until('it opens', () => rig.now.state == PlaybackState.opening);
    await _diagnostics.phoneCall(isComing: true);
    addTearDown(() => _diagnostics.phoneCall(isComing: false));
    await rig.until('it is ready', () => rig.isReady);
    await rig.staysPaused(rig.place);
    await _diagnostics.phoneCall(isComing: false);
    await rig.engine.play();
    await rig.playsOn();
  }, skip: !Platform.isIOS);

  testWidgets('on a Mac AetherEngine shows nothing that AVPlayer cannot play', (
    tester,
  ) async {
    final origin = await Origin.start('handed');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(origin.film('prog.mp4'));
    await rig.playsOn();
    await _diagnostics.watchPictures();
    await rig.open(origin.film('accept/tv_1080i.ts'));
    await rig.until('mpv has it', () => rig.now.route == 'mpv');
    await rig.playsOn();
    expect(rig.failures.single.kind, FailureKind.decoder);
    expect(rig.failures.single.recoverable, isTrue);
    await rig.open(origin.film('prog.mkv'));
    await rig.playsOn();
    expect((await _diagnostics.pictures())!.sampleLayer, isFalse);
  }, skip: !Platform.isMacOS);
}
