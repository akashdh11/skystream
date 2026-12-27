import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/live.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// What the app hears while something plays: how often, and whether its clock
/// is right between two snapshots.
void main() {
  useDevice();

  testWidgets('a film that plays is told of about once a second', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(_film('told'));
    await player.until('5 s in', (it) => it.clock.now > _second * 5);
    var before = player.said.length;
    await Future<void>.delayed(_second * 60);
    final said = player.said.skip(before).toList();
    debugPrint('SNAPSHOTS ${said.length} in a minute of a film');
    expect(said.length, inInclusiveRange(55, 90));
    expect(said, everyElement(isA<PlayerSnapshot>()));
    expectSteady(player, 'film');

    await player.engine.pause();
    await player.until('paused', (it) => it.paused && !it.clock.playing);
    // What has come is still told while it loads, once a second.
    before = player.said.length;
    await Future<void>.delayed(_second * 10);
    final paused = player.said.length - before;
    debugPrint('SNAPSHOTS $paused in ten seconds of a pause');
    expect(paused, lessThanOrEqualTo(11));
  });

  // Media3 tells its place over the main thread, and that may have been busy: an
  // old one would take the seek bar back for a moment.
  for (final (path, type) in [
    ('prog.mp4', MediaType.progressive),
    ('hls/master.m3u8', MediaType.hls),
  ]) {
    testWidgets('$path: each snapshot has the right place', (tester) async {
      final player = await Harness.start(tester);

      /// While it plays on through [work], all snapshots say the same.
      Future<void> agree(
        String when,
        int snapshots,
        Future<void> Function() work,
      ) async {
        await player.until('playing', (it) => it.clock.playing);
        await Future<void>.delayed(_second);
        final from = player.said.length;
        await work();
        // Where the film would have begun, by each of them.
        final begins = [
          for (final PlayerSnapshot(:clock)
              in player.said.skip(from).whereType<PlayerSnapshot>())
            if (clock.playing)
              clock.anchor.inMilliseconds - clock.anchorMicros ~/ 1000,
        ]..sort();
        final late = [for (final it in begins) begins.last - it];
        debugPrint('PLACES $path: $when, behind the best by $late ms');
        expect(begins.length, greaterThanOrEqualTo(snapshots));
        // The system may stop us for a moment between the place and its
        // snapshot: once, and not for as long as an old place would be behind.
        expect(late.first, lessThan(200), reason: '$when: $late');
        expect(late[1], lessThan(100), reason: '$when: $late');
      }

      await player.open(
        RemoteSource(uri: mediaUri('places', path), mediaType: type),
      );
      await agree('at the start', 3, () => Future.delayed(_second * 4));
      await player.engine.seekTo(_second * 90);
      await player.until('there', (it) => it.clock.now >= _second * 90);
      await agree('after a seek', 3, () => Future.delayed(_second * 4));
      await agree('after busy moments', 7, () async {
        for (var i = 0; i < 8; i++) {
          // A snapshot goes out each second. So some of them fall into these.
          await Future<void>.delayed(Duration(milliseconds: 1130 + 110 * i));
          sleep(const Duration(milliseconds: 700));
        }
        await Future<void>.delayed(_second * 2);
      });
    });
  }

  testWidgets('with sound only its clock never goes back, at any speed', (
    tester,
  ) async {
    // Media3 looks at its own clock a few times a second then, or once.
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(
        uri: mediaUri('sound', 'accept/sound.m4a'),
        mediaType: MediaType.progressive,
      ),
    );
    await player.until('playing', (it) => it.clock.playing);
    for (final rate in [1.0, 0.5, 2.0]) {
      await player.engine.setRate(rate);
      await player.until('at $rate', (it) => it.clock.rate == rate);
      // What was decoded before still has the old speed.
      await Future<void>.delayed(_second * 2);
      final from = player.said.length;
      await Future<void>.delayed(_second * 10);
      expectSteady(player, 'sound at $rate', from: from);
    }
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('what the statistics say while a film plays', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_film('stats'));
    await player.until('playing', (it) => it.clock.playing);
    final first = await player.engine.stats();
    await player.until('5 s in', (it) => it.clock.now > _second * 5);
    final later = await player.engine.stats();
    debugPrint(
      'STATS ${later.videoDecoder} and ${later.audioDecoder}, '
      '${later.renderedFrames} shown, ${later.droppedFrames} dropped, '
      'hardware ${later.hardwareVideo}, ${later.extra}',
    );
    expect(later.videoDecoder, isNotNull);
    expect(later.audioDecoder, isNotNull);
    expect(later.renderedFrames, greaterThan(first.renderedFrames ?? 0));
    expect(later.extra, contains('network'));

    // The count goes on over a seek and never falls.
    await player.engine.seekTo(_second * 300);
    await player.until('on again', (it) => it.clock.playing);
    final sought = await player.engine.stats();
    expect(sought.renderedFrames, greaterThanOrEqualTo(later.renderedFrames!));
  });

  testWidgets('A06: a live window slides, the origin breaks off for a while, '
      'and positions never jump', (tester) async {
    await resetOrigin();
    await tellOrigin('live', {'kind': 'hls', 'secs': '400'});
    addTearDown(resetOrigin);
    final player = await Harness.start(tester);
    final channel = RemoteSource(
      uri: mediaUri('live', 'live/index.m3u8'),
      mediaType: MediaType.hls,
    );
    await untilOnAir(channel.uri);
    await player.open(channel);
    // Nobody has said that it is live. Its playlist does when it comes again.
    final playing = await player.until(
      'playing, and known to be live',
      (it) => it.clock.playing && it.isLive,
    );
    expect(playing.isSeekable, isTrue);
    expect(playing.duration, Duration.zero);
    expect(playing.atLiveEdge, isTrue);
    expect(playing.liveOffset, lessThan(_second * 10));
    final start = playing.seekableStart!;

    final slid = await player.until(
      'its window has slid by 12 s',
      (it) => it.seekableStart! >= start + _second * 12,
      limit: const Duration(seconds: 60),
    );
    expect(slid.atLiveEdge, isTrue);
    expect(slid.clock.now, greaterThan(slid.seekableStart!));
    expect(slid.clock.now, lessThan(slid.seekableEnd! + _second));
    expectSteady(player, 'live', from: player.said.indexOf(playing));

    // The origin breaks off; what is loaded plays on, and it is asked again.
    var from = player.said.length;
    await tellOrigin('status', {'code': '503', 'secs': '5'});
    await player.until(
      'its window has slid on after that',
      (it) => it.seekableStart! >= slid.seekableStart! + _second * 16,
      limit: const Duration(seconds: 60),
    );
    expectSteady(player, 'live, broken off for a while', from: from);

    // A pause falls behind, and going live is a seek.
    await player.engine.pause();
    final behind = await player.until(
      'behind',
      (it) => it.paused && !it.atLiveEdge,
      limit: const Duration(seconds: 25),
    );
    expect(behind.liveOffset, greaterThan(_second * 10));
    from = player.said.length;
    await player.engine.play();
    await player.engine.seekToLiveEdge();
    final live = await player.until(
      'live again',
      (it) => it.clock.playing && it.atLiveEdge,
    );
    expect(live.clock.now, greaterThan(behind.clock.now));
    expect(
      player.said.skip(from).whereType<PlayerSnapshot>().map((it) => it.state),
      allOf(
        contains(PlaybackState.buffering),
        isNot(contains(PlaybackState.opening)),
        isNot(contains(PlaybackState.ended)),
      ),
    );
    // Where the picture stops for the outage it says so, and goes on by itself.
    expect(
      player.said.whereType<Failed>().where((it) => !it.recoverable),
      isEmpty,
    );
  });

  testWidgets('a channel without a window counts from where it began', (
    tester,
  ) async {
    await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(
        uri: mediaUri('ts', 'live.ts'),
        mediaType: MediaType.progressive,
        // Without that word it is in doubt for a minute: see endless_test.dart.
        isLiveHint: true,
      ),
    );
    await player.until(
      '10 s in',
      (it) => it.clock.playing && it.clock.now > _second * 10,
      limit: const Duration(seconds: 60),
    );
    final now = player.engine.current;
    expect(now.isLive, isTrue);
    expect(now.isSeekable, isFalse);
    expect(now.seekableStart, isNull);
    expect(now.duration, Duration.zero);
    debugPrint('LIVE TS ${now.liveOffset} behind after ${now.clock.now}');

    // It is asked for anew at the edge, and its positions go on.
    await player.engine.seekToLiveEdge();
    final live = await player.until('live again', (it) => it.clock.playing);
    expect(live.clock.now, greaterThanOrEqualTo(now.clock.anchor));
    expect(live.atLiveEdge, isTrue);
    expect(player.said.whereType<Failed>(), isEmpty);
  });
}

RemoteSource _film(String tag) => RemoteSource(
  uri: mediaUri(tag, 'prog.mp4'),
  mediaType: MediaType.progressive,
);
