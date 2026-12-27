import 'dart:io';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/host.dart';
import 'support/origin.dart';
import 'support/upright.dart';

const _second = Duration(seconds: 1);

/// How the picture lies in its area, whether the display follows its rate, and
/// whether it follows a drag along the seek bar.
void main() {
  useDevice();

  testWidgets('every fit, and a pinch', (tester) async {
    final player = await Harness.start(tester);
    await player.open(
      _source('fit', 'prog.mp4', withSubtitles: true),
      start: _second * 12,
      autoPlay: false,
    );
    await player.until('ready', (it) => it.state == PlaybackState.ready);
    final engine = player.engine;
    for (final fit in [VideoFit.fit, VideoFit.crop, VideoFit.stretch]) {
      await engine.setVideoFit(fit);
      await _shot('fit_${fit.name}');
    }
    await engine.setVideoFit(VideoFit.fit);

    // As fast as two fingers tell of it.
    await engine.play();
    for (var step = 0; step <= 60; step++) {
      await engine.setVideoTransform(
        scale: 1 + step / 60,
        panX: step / 240,
        panY: -step / 600,
      );
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    final from = engine.current.clock.now;
    await player.until(
      'playing on',
      (it) => it.clock.playing && it.clock.now > from + _second,
    );
    await engine.pause();
    await _shot('pinch_in');
    await engine.setVideoTransform(scale: 0.5);
    await _shot('pinch_out');

    // Both last beyond an open, and are gone only when they are set back.
    await engine.setVideoTransform(scale: 1.5, panX: 0.2);
    await player.open(
      _source('fit', 'prog.mp4', withSubtitles: true),
      start: _second * 12,
      autoPlay: false,
    );
    await player.until('ready', (it) => it.state == PlaybackState.ready);
    await _shot('next_open');
    await engine.setVideoTransform();
    await _shot('back');
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('a film that was recorded upright stands upright', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(uri: await serveUpright(), mediaType: MediaType.progressive),
      start: _second * 12,
    );
    final now = await player.until('playing', (it) => it.clock.playing);
    await _shot('upright');
    expect((now.videoWidth, now.videoHeight), (1080, 1920));
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('fills its area at another density of the display, too', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(_source('density', 'prog.mp4'), start: _second * 12);
    await player.until('playing', (it) => it.clock.playing);
    await _shot('density_before');
    expect((await _coloursAtTheEdge()).length, greaterThan(5));

    final said = await shell('wm density');
    final density = int.parse(RegExp(r'\d+').allMatches(said).last[0]!);
    addTearDown(() => shell('wm density reset'));
    final before = tester.view.devicePixelRatio;
    await shell('wm density ${density ~/ 2}');
    // Flutter asks for it when its area or the system's bars change. A TV has no
    // bars: there it draws on as before, and the picture must fill its area too.
    if (!await isTv()) {
      await waitUntil(
        () async => tester.view.devicePixelRatio < before,
        orSay: () => 'Flutter still draws at $before',
      );
    }
    final from = player.engine.current.clock.now;
    await player.until(
      'playing on',
      (it) => it.clock.playing && it.clock.now > from + _second * 2,
    );
    await _shot('density_after');
    expect((await _coloursAtTheEdge()).length, greaterThan(5));
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('is gone while a page of the app covers it', (tester) async {
    final player = await Harness.start(tester);
    const page = Color(0xFF204060);
    final covered = ValueNotifier(false);
    addTearDown(covered.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder(
          valueListenable: covered,
          child: Builder(builder: player.engine.buildSurface),
          builder: (_, covered, film) => Stack(
            fit: StackFit.expand,
            children: [
              Offstage(offstage: covered, child: film),
              if (covered) const ColoredBox(color: page),
            ],
          ),
        ),
      ),
    );
    // The film begins behind the page.
    await _shot('cover_empty');
    covered.value = true;
    await _shot('covered_empty');
    expect(await _coloursAtTheEdge(), {0x204060FF});
    await player.open(_source('covered', 'prog.mp4'), start: _second * 12);
    await player.until('playing', (it) => it.clock.playing);
    await _shot('covered_start');
    expect(await _coloursAtTheEdge(), {0x204060FF});

    covered.value = false;
    final begun = player.engine.current.clock.now;
    await player.until(
      'playing on',
      (it) => it.clock.now > begun + _second * 2,
    );
    await _shot('cover_before');
    expect((await _coloursAtTheEdge()).length, greaterThan(5));

    covered.value = true;
    await _shot('covered');
    expect(await _coloursAtTheEdge(), {0x204060FF});

    covered.value = false;
    final from = player.engine.current.clock.now;
    await player.until(
      'playing on',
      (it) => it.clock.playing && it.clock.now > from + _second * 2,
    );
    await _shot('cover_after');
    expect((await _coloursAtTheEdge()).length, greaterThan(5));
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  group('the display', () {
    // The modes 1001, 1002 and 1003. Android doesn't know them and stays where
    // it is, so each film that needs one waits as long as it may.
    setUp(() => pretendRates([23.976, 24, 50]));
    tearDown(() => pretendRates(null));

    testWidgets('gets the rate that a film names, and its own back', (
      tester,
    ) async {
      final tv = await isTv();
      final player = await _start(tester);
      expect(await askedMode(), 0);
      await player.open(_source('rate', 'accept/hevc_ac3.mkv'));
      await player.until('playing', (it) => it.clock.playing);
      final first = player.said.whereType<PlayerSnapshot>().toList();
      expect(first.where((it) => it.paused), isEmpty);
      expect(await askedMode(), tv ? 1002 : 0);
      await _shot('rate_24');

      // The next episode, and a pause that isn't one between two episodes.
      final opened = Stopwatch()..start();
      await player.open(_source('rate-2', 'accept/hevc_ac3.mkv'));
      await player.until('playing', (it) => it.clock.playing);
      debugPrint('The next episode plays after ${opened.elapsed}');
      expect(await askedMode(), tv ? 1002 : 0);

      await player.engine.stop();
      expect(await askedMode(), tv ? 1002 : 0);
      await waitUntil(
        () async => await askedMode() == 0,
        orSay: () => 'the window still asks for the mode',
      );

      await player.open(_source('rate-3', 'accept/hevc_ac3.mkv'));
      await player.until('playing', (it) => it.clock.playing);
      expect(await askedMode(), tv ? 1002 : 0);
      await player.dispose();
      expect(await askedMode(), 0);
    });

    // What names no rate is measured before it plays.
    for (final (name, path, mode) in [
      ('a playlist', 'hls/master.m3u8', 1002),
      ('a channel', 'accept/tv_1080i.ts', 1003),
    ]) {
      testWidgets('gets the rate of $name', (tester) async {
        final player = await _start(tester);
        final asked = <int>[];
        await player.open(_source('measured', path));
        await player.until('playing', (it) => it.clock.playing);
        asked.add(await askedMode());
        await player.until('3 s on', (it) => it.clock.now >= _second * 3);
        asked.add(await askedMode());
        final expected = await isTv() ? mode : 0;
        // Not first when it has played for a while: that would be in a scene.
        expect(asked, [expected, expected]);
      });
    }

    testWidgets('is left alone where nobody wants it changed', (tester) async {
      final player = await Harness.start(tester);
      for (final wish in [
        FrameRateMatching.off,
        FrameRateMatching.seamlessOnly,
      ]) {
        await player.engine.configure(EngineOptions(frameRateMatching: wish));
        await player.open(_source(wish.name, 'accept/hevc_ac3.mkv'));
        await player.until('playing', (it) => it.clock.playing);
        expect(await askedMode(), 0);
      }
    });
  });

  testWidgets('twenty seeks of a drag, and an exact one', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_source('drag', 'prog.mp4'), start: _second * 30);
    await player.until('playing', (it) => it.clock.playing);
    final tracks = player.said.whereType<TracksChanged>().length;
    await player.engine.setScrubbing(true);
    final took = <int>[];
    for (var step = 1; step <= 20; step++) {
      final target = _second * (30 + step * 7);
      final watch = Stopwatch()..start();
      await player.engine.seekTo(target, mode: SeekMode.keyframe);
      final landed = await player.until(
        'at $target',
        (it) => it.state == PlaybackState.ready,
      );
      took.add(watch.elapsedMilliseconds);
      expect(landed.paused, isFalse);
      expect(
        (landed.clock.anchor - target).abs(),
        // The film has a key picture every ten seconds.
        lessThanOrEqualTo(_second * 5),
        reason: '$target became ${landed.clock.anchor}',
      );
    }
    debugPrint('A drag: $took ms');
    await player.engine.setScrubbing(false);
    const target = Duration(seconds: 171, milliseconds: 300);
    final watch = Stopwatch()..start();
    await player.engine.seekTo(target);
    await player.until('playing on', (it) => it.clock.playing);
    debugPrint('The exact one: ${watch.elapsedMilliseconds} ms');
    // `playing` comes with the first step of the clock.
    expect((player.engine.current.clock.now - target).abs(), lessThan(_second));
    await player.until(
      '2 s on',
      (it) => it.clock.playing && it.clock.now > target + _second * 2,
    );
    // The sound was off for the drag. That is no news.
    expect(player.said.whereType<TracksChanged>().length, tracks);
    expect(player.said.whereType<Failed>(), isEmpty);
  });
}

/// An engine that is to change the display wherever it can.
Future<Harness> _start(WidgetTester tester) async {
  final player = await Harness.start(tester);
  await player.engine.configure(
    const EngineOptions(frameRateMatching: FrameRateMatching.always),
  );
  return player;
}

RemoteSource _source(String tag, String path, {bool withSubtitles = false}) =>
    RemoteSource(
      uri: mediaUri('picture-$tag', path),
      mediaType: path.endsWith('.m3u8') ? MediaType.hls : MediaType.progressive,
      subtitles: [
        if (withSubtitles)
          ExternalSubtitle(
            uri: mediaUri('picture-$tag', 'subs_eng.srt'),
            language: 'en',
          ),
      ],
    );

/// The colours (RGBA) that the screen shows close to its right edge, half-way
/// down. Many where the picture is, however it is framed, and one where it is
/// not.
Future<Set<int>> _coloursAtTheEdge() async {
  const path = '/data/local/tmp/sky-edge.png';
  await shell('screencap -p $path; chmod 644 $path');
  final codec = await instantiateImageCodec(await File(path).readAsBytes());
  final image = (await codec.getNextFrame()).image;
  final pixels = (await image.toByteData())!;
  final row = image.height ~/ 2 * image.width;
  return {
    for (var x = image.width * 8 ~/ 10; x < image.width * 98 ~/ 100; x++)
      pixels.getUint32((row + x) * 4),
  };
}

/// Takes a picture of the screen once the views have settled.
Future<void> _shot(String name) async {
  await Future<void>.delayed(_second);
  await takeShot(name);
}
