import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/host.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// As much as a weak device has in the app. With the second of the other tests
/// a film stands whenever the Mac is slow with one segment.
const _twentySeconds = BufferBudget(
  maxBytes: 32 << 20,
  minBuffer: Duration(seconds: 20),
  maxBuffer: Duration(seconds: 20),
  startBuffer: _second,
  afterRebuffer: _second,
  backBuffer: Duration.zero,
  diskCacheBytes: 0,
);

/// Somebody leaves the app in the middle of a film and comes back, and a surface
/// comes and goes while the app stays.
void main() {
  useDevice();
  setUp(resetOrigin);

  for (final how in ['home', 'sleep']) {
    testWidgets('$how and back: the film is where it was, with a picture', (
      tester,
    ) async {
      if (how == 'sleep' && isRealPhone) return markTestSkipped('it locks');
      final player = await _playing(tester, 'trip-$how', 'prog.mp4');
      for (final seconds in [3, 15, 60]) {
        await _tripKeepsPlace(player, how, _second * seconds);
      }
      await player.engine.pause();
      final paused = await player.until('paused', (it) => it.paused);
      await leaveApp(how, _second * 5);
      await _settled();
      expect(player.engine.current.paused, isTrue);
      expect(
        player.engine.current.clock.anchor - paused.clock.anchor,
        lessThan(_second),
      );
      await takeShot('${how}_paused');
      _expectNoFailure(player);
    }, timeout: const Timeout(Duration(minutes: 6)));
  }

  testWidgets('the list of apps, and back out of it', (tester) async {
    if (await isTv()) return;
    final player = await _playing(tester, 'recents', 'prog.mp4');
    await _tripKeepsPlace(player, 'recents', _second * 3);
  });

  testWidgets('Android wants the memory, and the film goes on all the same', (
    tester,
  ) async {
    final player = await _playing(tester, 'trim', 'prog.mp4');
    await _tripKeepsPlace(player, 'trim', _second * 8);
  });

  testWidgets('a playlist goes on where it was, also when its server was '
      'away meanwhile', (tester) async {
    final player = await _playing(tester, 'cut', 'hls/master.m3u8');
    await _tripKeepsPlace(
      player,
      'home',
      _second * 15,
      whileAway: () => tellOrigin('drop', {'secs': '8'}),
    );
    await _tripKeepsPlace(player, 'home', _second * 45);
  });

  testWidgets('whoever leaves in a stall hears of no failure', (tester) async {
    final player = await _playing(tester, 'stall', 'hls/master.m3u8');
    await tellOrigin('stall', {'secs': '14'});
    await player.until(
      'standing',
      (it) => it.state == PlaybackState.buffering,
      limit: _second * 20,
    );
    final from = player.said.length;
    final stood = player.engine.current.clock.anchor;
    await leaveApp('home', _second * 15);
    await player.until(
      'on again',
      (it) => it.clock.playing && it.clock.now > stood + _second,
    );
    expect(player.said.skip(from).whereType<Failed>(), isEmpty);
  });

  testWidgets('what is opened just before the viewer leaves, or while they are '
      'away, plays at the return', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_source('open-1', 'prog.mp4'), start: _second * 60);
    await leaveApp('home', _second * 40);
    await _playsFrom(player, _second * 60);

    await leaveApp(
      'home',
      _second * 6,
      whileAway: () async {
        await player.open(_source('open-2', 'prog.mp4'), start: _second * 90);
        await Future<void>.delayed(_second * 2);
        debugPrint('AWAY open says ${player.engine.current.state}');
        expect(player.engine.current.state, PlaybackState.opening);
      },
    );
    await _playsFrom(player, _second * 90);

    await player.engine.pause();
    await player.until('paused', (it) => it.paused);
    await leaveApp('home', _second * 6, whileAway: player.engine.play);
    await player.until('playing', (it) => it.clock.playing);
    _expectNoFailure(player);
  });

  testWidgets(
    'a channel goes on, or at its edge when its window has moved on',
    (tester) async {
      await tellOrigin('live', {'kind': 'hls', 'secs': '400'});
      addTearDown(resetOrigin);
      final uri = mediaUri('presence-live', 'live/index.m3u8');
      await waitUntil(
        () async => await fetchText(uri) != null,
        orSay: () => 'no live feed',
      );
      final player = await Harness.start(tester);
      await player.open(
        RemoteSource(uri: uri, mediaType: MediaType.hls, isLiveHint: true),
      );
      await player.until('5 s in', (it) => it.clock.now >= _second * 5);
      for (final seconds in [3, 60]) {
        final before = player.engine.current;
        await leaveApp('home', _second * seconds);
        final after = await player.until('playing', (it) => it.clock.playing);
        debugPrint(
          'AWAY live $seconds s: from ${before.clock.anchor} to '
          '${after.clock.anchor}, ${after.liveOffset} behind the edge',
        );
        if (seconds > 30) expect(after.liveOffset, lessThan(_second * 25));
        await _settled();
      }
      await takeShot('live_back');
      _expectNoFailure(player);
    },
  );

  testWidgets('to be heard it plays on, and has a picture at the return', (
    tester,
  ) async {
    final player = await _playing(tester, 'heard', 'prog.mp4');
    await player.engine.setBackgroundPlayback(true);
    final from = player.said.length;
    final before = player.engine.current.clock.now;
    final watch = Stopwatch()..start();
    // No longer than Android leaves an app its network. The media service, with
    // which it lasts, is another task's.
    await leaveApp('home', _second * 4);
    await player.until('playing', (it) => it.clock.playing);
    final passed = player.engine.current.clock.now - before;
    debugPrint('AWAY heard: $passed in ${watch.elapsed}');
    expect((passed - watch.elapsed).abs(), lessThan(_second));
    final told = player.said.skip(from).whereType<PlayerSnapshot>();
    expect(told.where((it) => it.paused || !it.clock.playing), isEmpty);
    await _twoShots('heard_back');
    _expectNoFailure(player);
  });

  // The film's sound lies beside the picture in the file, and has segments of its
  // own in the others: there the picture's aren't even loaded.
  for (final (path, pictureParts) in [
    ('prog.mp4', null),
    ('dash/manifest.mpd', RegExp('chunk-stream[0-2]-')),
    ('hls/master.m3u8', RegExp(r'/v\d+/.*\.ts')),
  ]) {
    testWidgets('to be heard for long it needs no picture: $path', (
      tester,
    ) async {
      final player = await Harness.start(tester);
      final engine = player.engine;
      await engine.setBackgroundPlayback(true);
      await player.open(
        _source('rests', path),
        start: _second * 30,
        budget: _twentySeconds,
        metadata: const MediaMetadata(title: 'A concert'),
      );
      await _playsFrom(player, _second * 30);
      await _settled();
      final from = player.said.length;
      final before = engine.current.clock.now;
      final watch = Stopwatch()..start();
      await leaveApp(
        'home',
        _second * 60,
        whileAway: () async {
          await waitUntil(
            () async => (await serviceInForeground()) ?? false,
            orSay: () => 'the service is not in the foreground',
          );
          await Future<void>.delayed(_second * 40);
          final since = await resetOrigin();
          final taken = (await pictures()).taken;
          await Future<void>.delayed(_second * 10);
          expect((await pictures()).taken, taken);
          if (pictureParts == null) return;
          final asked = await requestsSince(since);
          expect(asked.where((it) => it.path.contains(pictureParts)), isEmpty);
        },
      );
      final back = Stopwatch()..start();
      final resting = await pictures();
      final dropped = (await engine.stats()).droppedFrames;
      await waitUntil(
        () async => (await pictures()).shown > resting.shown + 10,
        orSay: () => 'there is no picture',
      );
      debugPrint('AWAY rested $path: a picture after ${back.elapsed}');
      await _settled();
      final passed = engine.current.clock.now - before;
      final due = hasSlowSound ? watch.elapsed * (44.1 / 48) : watch.elapsed;
      expect((passed - due).abs(), lessThan(_second));
      final now = await pictures();
      debugPrint(
        'AWAY rested $path: since then ${now.shown - resting.shown} shown, '
        '${now.unseen - resting.unseen} on the way, '
        '${(await engine.stats()).droppedFrames - dropped} dropped',
      );
      final told = player.said.skip(from).whereType<PlayerSnapshot>();
      expect(told.where((it) => it.paused || !it.clock.playing), isEmpty);
      await _twoShots('rested_back');
      _expectNoFailure(player);
    });
  }

  testWidgets('in a small window it plays on, and says when its server falls '
      'silent', (tester) async {
    final player = await _playing(tester, 'small', 'hls/master.m3u8');
    if (!await goSmall()) return debugPrint('AWAY no small window here');
    await Future<void>.delayed(_second * 2);
    expect(player.engine.current.paused, isFalse);
    final from = player.said.length;
    final at = player.engine.current.clock.now;
    await player.until('playing on', (it) => it.clock.now > at + _second * 2);
    await takeShot('small');
    await tellOrigin('status', {'code': '503', 'secs': '8'});
    final failed = await player.event<Failed>(after: from);
    expect(failed.recoverable, isTrue);
    await player.until('on again', (it) => it.clock.playing);
    await goBig();
    await _twoShots('big_again');
    expect(player.engine.current.clock.playing, isTrue);
  });

  testWidgets('a page above the film, the view taken out and put back, and a '
      'turned screen: the sound goes on, and the picture comes back', (
    tester,
  ) async {
    final player = await _playing(tester, 'surfaces', 'prog.mp4');
    final surface = Builder(builder: player.engine.buildSurface);
    final page = ValueNotifier<String>('film');
    addTearDown(page.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder(
          valueListenable: page,
          builder: (_, now, _) => switch (now) {
            'film' => surface,
            'above' => Stack(
              fit: StackFit.expand,
              children: [
                Offstage(child: surface),
                const ColoredBox(color: Color(0xff204060)),
              ],
            ),
            'small' => Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 320, height: 180, child: surface),
            ),
            _ => const ColoredBox(color: Color(0xff604020)),
          },
        ),
      ),
    );
    final from = player.said.length;
    for (final other in ['above', 'gone', 'small']) {
      page.value = other;
      await Future<void>.delayed(_second * 2);
      if (other == 'small') await takeShot('surface_small');
      final at = player.engine.current.clock.now;
      page.value = 'film';
      await Future<void>.delayed(_second);
      expect(player.engine.current.clock.now, greaterThan(at));
      await _twoShots('after_$other');
    }
    if (!await isTv()) {
      for (final turn in [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.portraitUp,
      ]) {
        await SystemChrome.setPreferredOrientations([turn]);
        await Future<void>.delayed(_second * 2);
        await _twoShots('turned_${turn.name.toLowerCase()}');
      }
      await SystemChrome.setPreferredOrientations([]);
    }
    final told = player.said.skip(from).whereType<PlayerSnapshot>();
    expect(told.where((it) => it.paused || !it.clock.playing), isEmpty);
    _expectNoFailure(player);
  });

  testWidgets('two players each come back as they were', (tester) async {
    final film = await _playing(tester, 'film', 'prog.mp4');
    await film.engine.pause();
    final preview = Harness.of(SkyPlayerPlatform.create());
    addTearDown(preview.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            Expanded(child: Builder(builder: film.engine.buildSurface)),
            Expanded(child: Builder(builder: preview.engine.buildSurface)),
          ],
        ),
      ),
    );
    await preview.engine.setVolume(0);
    await preview.open(
      _source('preview', 'hls/master.m3u8'),
      start: _second * 20,
    );
    await preview.until('playing', (it) => it.clock.playing);
    for (final seconds in [3, 40]) {
      await leaveApp('home', _second * seconds);
      await preview.until('playing', (it) => it.clock.playing);
      await film.until('ready', (it) => it.state == PlaybackState.ready);
      expect(film.engine.current.paused, isTrue);
    }
    await _twoShots('two_players');
    _expectNoFailure(film);
    _expectNoFailure(preview);
  });
}

RemoteSource _source(String tag, String path) => RemoteSource(
  uri: mediaUri('presence-$tag', path),
  mediaType: switch (path.split('.').last) {
    'm3u8' => MediaType.hls,
    'mpd' => MediaType.dash,
    _ => MediaType.progressive,
  },
);

Future<Harness> _playing(WidgetTester tester, String tag, String path) async {
  final player = await Harness.start(tester);
  await player.open(_source(tag, path), start: _second * 30);
  await _playsFrom(player, _second * 30);
  await _settled();
  return player;
}

Future<void> _playsFrom(Harness player, Duration start) async {
  final now = await player.until(
    'playing from $start',
    (it) => it.clock.playing && it.clock.now >= start - _second,
  );
  expect(now.clock.now, lessThan(start + _second * 5));
}

Future<void> _settled() => Future<void>.delayed(_second * 2);

void _expectNoFailure(Harness player) =>
    expect(player.said.whereType<Failed>(), isEmpty);

/// Leaves, comes back, and finds it all as it was.
Future<void> _tripKeepsPlace(
  Harness player,
  String how,
  Duration away, {
  FutureOr<void> Function()? whileAway,
}) async {
  final from = player.said.length;
  PlayerSnapshot? left;
  var isGone = false;
  await leaveApp(
    how,
    away,
    whileAway: () async {
      left = player.engine.current;
      isGone = hasLeft;
      await whileAway?.call();
    },
  );
  final back = Stopwatch()..start();
  final now = await player.until(
    'playing after $away by $how',
    (it) => it.clock.playing,
  );
  final told = player.said.skip(from).whereType<PlayerSnapshot>().toList();
  final states = [
    for (final (index, it) in told.indexed)
      if (index == 0 || it.state != told[index - 1].state) it.state.name,
  ];
  debugPrint(
    'AWAY $how ${away.inSeconds} s: left at ${left!.clock.anchor}, '
    'paused ${left!.paused}, plays from ${now.clock.anchor} '
    '${back.elapsedMilliseconds} ms after Dart is back, $states',
  );
  expect(left!.paused, isGone);
  // It is put down after half a minute, or before that when Android wants the memory.
  final rests = told.map((it) => it.isDormant);
  if (isGone && away >= _second * 40) expect(rests, contains(true));
  expect(told.where((it) => it.isDormant && !it.paused), isEmpty);
  expect(now.isDormant, isFalse);
  final jump = now.clock.anchor - left!.clock.anchor;
  expect(jump, greaterThan(-_second));
  expect(jump, lessThan(_second * 2 + (isGone ? Duration.zero : away)));
  await _twoShots('${how}_${away.inSeconds}');
  await player.until(
    'playing on after $away by $how',
    (it) => it.clock.playing,
    limit: Duration.zero,
  );
  _expectNoFailure(player);
}

/// Two pictures of the screen, more than a second apart: they have to differ.
Future<void> _twoShots(String name) async {
  await takeShot('${name}_a');
  await Future<void>.delayed(_second);
  await takeShot('${name}_b');
}
