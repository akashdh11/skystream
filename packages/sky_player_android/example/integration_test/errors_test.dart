import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/live.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// What a viewer notices of a bad host: as little as can be. The test budget
/// loads a second ahead, so a server that goes away is missed at once.
void main() {
  useDevice();

  testWidgets('A10: a 403 in the middle of a stream is reported as expired, '
      'and it plays on if the link is let in again', (tester) async {
    await resetOrigin();
    addTearDown(resetOrigin);
    final player = await Harness.start(tester);
    await player.open(_hls('a10'));
    await player.until('3 s in', (it) => it.clock.now >= _second * 3);
    await tellOrigin('status', {'code': '403', 'secs': '60'});
    final failed = await player.event<Failed>(limit: _second * 60);
    final stood = player.engine.current.clock.now;
    debugPrint('A10 $failed at $stood');
    expect(failed.kind, FailureKind.expired);
    expect(failed.httpStatus, 403);
    // Told at once, for the app may have a new link. The old one is asked for
    // a minute more: many a server refuses that long who came too often.
    expect(failed.recoverable, isTrue);
    expect(failed.message, isNot(contains('10.0.2.2')));
    expect(player.engine.current.state, isNot(PlaybackState.failed));
    expect(stood, greaterThan(_second * 2));
    await resetOrigin();
    await player.until(
      'on again',
      (it) => it.clock.playing && it.clock.now > stood + _second * 6,
      limit: _second * 60,
    );
    expect(player.said.whereType<Failed>(), hasLength(1));
  });

  testWidgets('a server that is busy for ten seconds, and one that is silent, '
      'cost no more than that', (tester) async {
    await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(_hls('busy'));
    await player.until('3 s in', (it) => it.clock.now >= _second * 3);
    var from = player.said.length;
    await tellOrigin('status', {'code': '503', 'secs': '10'});
    final failed = await player.event<Failed>(after: from);
    expect(failed.kind, FailureKind.network);
    expect(failed.recoverable, isTrue);
    expect(player.engine.current.state, PlaybackState.buffering);
    final stood = player.engine.current.clock.anchor;
    await player.until(
      'on again',
      (it) => it.clock.playing && it.clock.now > stood + _second * 6,
      limit: _second * 60,
    );
    expect(player.said.whereType<Failed>(), hasLength(1));
    _expectNoJump(player, 'busy', from: from);

    from = player.said.length;
    await tellOrigin('stall', {'secs': '8'});
    await player.until(
      'standing',
      (it) => it.state == PlaybackState.buffering,
      limit: _second * 20,
    );
    final silent = player.engine.current.clock.anchor;
    await player.until(
      'on after the silence',
      (it) => it.clock.playing && it.clock.now > silent + _second * 3,
      limit: _second * 60,
    );
    expect(player.said.skip(from).whereType<Failed>(), isEmpty);
    _expectNoJump(player, 'silent', from: from);
  });

  testWidgets('a playlist and a manifest declared as files play, and so does a '
      'file declared as a playlist', (tester) async {
    await resetOrigin();
    final player = await Harness.start(tester);
    for (final (path, type, start) in [
      ('hls/master.m3u8', MediaType.progressive, null),
      ('dash/manifest.mpd', MediaType.progressive, null),
      ('prog.mp4', MediaType.hls, _second * 100),
    ]) {
      final from = player.said.length;
      await player.open(
        RemoteSource(uri: mediaUri('wrong', path), mediaType: type),
        start: start,
      );
      final playing = await player.until('playing', (it) => it.clock.playing);
      expect(
        playing.clock.anchor,
        greaterThanOrEqualTo(start ?? Duration.zero),
      );
      expect(playing.duration, greaterThan(_second * 30));
      expect(player.said.skip(from).whereType<Failed>(), isEmpty, reason: path);
    }
  });

  testWidgets('a channel without a window goes on after three hang-ups, and '
      'its clock never falls', (tester) async {
    await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(
        uri: mediaUri('hangs-up', 'live.ts'),
        mediaType: MediaType.progressive,
      ),
    );
    await player.until(
      '4 s in',
      (it) => it.clock.playing && it.clock.now > _second * 4,
      limit: _second * 60,
    );
    for (var time = 1; time <= 3; time++) {
      final from = player.said.length;
      await tellOrigin('drop', {'secs': '1'});
      await player.until(
        'standing after hang-up $time',
        (it) => it.state == PlaybackState.buffering,
        limit: _second * 20,
      );
      final stood = player.engine.current.clock.anchor;
      await player.until(
        'on after hang-up $time',
        (it) => it.clock.playing && it.clock.now > stood + _second * 4,
        limit: _second * 40,
      );
      _expectNoJump(player, 'hang-up $time', from: from);
    }
    final now = player.engine.current;
    // Nobody has said that it is one, and after each hang-up its minute begins
    // anew. It goes on all the same.
    expect(now.isLive, isFalse);
    expect(now.duration, Duration.zero);
    expect(player.said.whereType<Ended>(), isEmpty);
    expect(
      player.said.whereType<PlayerSnapshot>().map((it) => it.state),
      isNot(contains(PlaybackState.ended)),
    );
    expect(player.said.whereType<Failed>().where(_isFinal), isEmpty);
  });

  testWidgets(
    'a seek while the origin answers 503 for five seconds gets there',
    (tester) async {
      final player = await Harness.start(tester);
      for (final (path, target) in [
        ('prog.mp4', _second * 300),
        ('accept/hevc_ac3.mkv', _second * 40),
      ]) {
        await resetOrigin();
        await player.open(
          RemoteSource(
            uri: mediaUri('seek', path),
            mediaType: MediaType.progressive,
          ),
        );
        await player.until('playing', (it) => it.clock.playing);
        final from = player.said.length;
        await tellOrigin('status', {'code': '503', 'secs': '5'});
        await player.engine.seekTo(target);
        final asked = Stopwatch()..start();
        final landed = await player.until(
          'at the target',
          (it) => it.clock.playing,
          limit: _second * 60,
        );
        debugPrint(
          'SEEK $path to $target: at ${landed.clock.anchor} '
          'after ${asked.elapsedMilliseconds} ms',
        );
        expect(landed.clock.anchor, greaterThan(target - _second * 2));
        expect(landed.clock.anchor, lessThan(target + _second * 3));
        expect(
          player.said.skip(from).whereType<Failed>().where(_isFinal),
          isEmpty,
          reason: path,
        );
      }
    },
  );

  testWidgets('a server that sends a film only from its start: that is said of '
      'a later one, and from there it plays', (tester) async {
    await resetOrigin();
    addTearDown(resetOrigin);
    await tellOrigin('host', {'norange': '1'});
    final player = await Harness.start(tester);
    await player.open(_film('whole'), start: _second * 200);
    final failed = await player.event<Failed>(limit: _second * 60);
    expect(failed.kind, FailureKind.wholeFileOnly);
    expect(failed.recoverable, isFalse);
    await player.open(_film('whole'));
    await player.until('playing', (it) => it.clock.playing);
  });

  testWidgets('an MKV whose index is out of reach is sought in all the same', (
    tester,
  ) async {
    await resetOrigin();
    addTearDown(resetOrigin);
    await tellOrigin('host', {'norange': '1'});
    final film = RemoteSource(
      uri: mediaUri('unindexed', 'prog.mkv'),
      mediaType: MediaType.progressive,
    );
    final player = await Harness.start(tester);
    await player.open(film);
    final first = await player.until('playing', (it) => it.clock.playing);
    expect(first.isSeekable, isTrue);
    expect(first.duration, greaterThan(_second * 590));
    // The first two lead through what nobody has read yet. The other two lead
    // back, which this server lets nobody do: there the film is read anew.
    for (final target in [60, 400, 30, 300].map((it) => _second * it)) {
      await player.engine.seekTo(target);
      final asked = Stopwatch()..start();
      final landed = await player.until(
        'at $target',
        (it) =>
            player.said.whereType<Failed>().isNotEmpty ||
            it.clock.playing && it.clock.anchor > target - _second * 2,
        limit: _second * 300,
      );
      debugPrint(
        'UNINDEXED to $target: at ${landed.clock.anchor} after '
        '${asked.elapsedMilliseconds} ms',
      );
      expect(player.said.whereType<Failed>(), isEmpty);
      expect(landed.clock.anchor, lessThan(target + _second * 3));
      await tester.pump(_second * 2);
    }

    // Nobody waits that long for a first picture: the app hears of it.
    final from = player.said.length;
    await player.open(film, start: _second * 200);
    final failed = await player.event<Failed>(after: from);
    expect(failed.kind, FailureKind.wholeFileOnly);
  });

  testWidgets('a film that was cut off fails where its data ends', (
    tester,
  ) async {
    await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(
        uri: mediaUri('cut', 'accept/cut.mp4'),
        mediaType: MediaType.progressive,
      ),
      start: _second * 28,
    );
    final failed = await player.event<Failed>(limit: _second * 60);
    final now = player.engine.current;
    debugPrint('CUT $failed at ${now.clock.anchor} of ${now.duration}');
    expect(failed.kind, FailureKind.source);
    expect(failed.recoverable, isFalse);
    expect(now.clock.anchor, greaterThan(_second * 32));
    expect(now.clock.anchor, lessThan(_second * 40));
    expect(player.said.whereType<Ended>(), isEmpty);
  });

  testWidgets('a server that stays away is given up after a minute, and not '
      'for somebody who has paused; who comes back sees it go on', (
    tester,
  ) async {
    await resetOrigin();
    final paused = await Harness.start(tester);
    await paused.open(_film('paused'), start: _second * 60);
    await paused.until('playing', (it) => it.clock.playing);
    await paused.engine.pause();
    final player = await Harness.start(tester);
    await player.open(_film('away'));
    await player.until('3 s in', (it) => it.clock.now >= _second * 3);
    final before = await paused.until('paused', (it) => it.paused);

    // Until the reset below: the minute counts from where the film stands, and
    // how much of it was loaded by now is different in each run.
    await tellOrigin('drop', {'secs': '300'});
    addTearDown(resetOrigin);
    final told = await player.event<Failed>(limit: _second * 40);
    final since = Stopwatch()..start();
    expect(told.recoverable, isTrue);
    expect(told.kind, FailureKind.network);
    final stood = player.engine.current;
    expect(stood.state, PlaybackState.buffering);
    final given = await player.event<Failed>(
      where: _isFinal,
      limit: _second * 90,
    );
    debugPrint('AWAY $given, ${since.elapsedMilliseconds} ms after $told');
    expect(given.kind, FailureKind.network);
    expect(since.elapsed, greaterThan(_second * 57));
    expect(since.elapsed, lessThan(_second * 64));
    expect(player.said.whereType<Failed>(), hasLength(2));
    final failed = player.engine.current;
    expect(failed.state, PlaybackState.failed);
    expect(failed.clock.anchor, stood.clock.anchor);
    expect(failed.duration, stood.duration);

    // It has been away for a minute, and still is for a while.
    expect(paused.said.whereType<Failed>(), isEmpty);
    await paused.engine.play();
    await Future<void>.delayed(_second * 5);
    await resetOrigin();
    await paused.until(
      'on by itself',
      (it) =>
          it.clock.playing && it.clock.now > before.clock.anchor + _second * 5,
      limit: _second * 60,
    );
    expect(paused.said.whereType<Failed>().where(_isFinal), isEmpty);
    _expectNoJump(paused, 'paused', from: paused.said.indexOf(before));
  });

  testWidgets('a link too slow for a channel loses its window, and it goes on '
      'at the live edge without a word', (tester) async {
    await resetOrigin();
    await tellOrigin('live', {'kind': 'hls', 'secs': '300'});
    addTearDown(resetOrigin);
    final channel = RemoteSource(
      uri: mediaUri('slow', 'live/index.m3u8'),
      mediaType: MediaType.hls,
    );
    await untilOnAir(channel.uri);
    final player = await Harness.start(tester);
    await player.open(channel);
    await player.until('live', (it) => it.clock.playing && it.isLive);
    // A segment of four seconds takes half a minute now, and the window has 24.
    await tellOrigin('rate', {'kbps': '400'});
    final stood = await player.until(
      'standing',
      (it) => it.state == PlaybackState.buffering,
      limit: _second * 60,
    );
    // The segment that is under way comes to its end. The one after it has to be gone.
    await player.until(
      'out of its window',
      (it) => it.seekableStart! > stood.clock.anchor + _second * 6,
      limit: _second * 90,
    );
    await tellOrigin('rate', {'kbps': '0'});
    final from = player.said.length;
    final live = await player.until(
      'live again',
      (it) => it.clock.playing && it.atLiveEdge,
      limit: _second * 60,
    );
    debugPrint(
      'SLOW stood at ${stood.clock.anchor}, on at ${live.clock.anchor}',
    );
    expect(live.clock.anchor, greaterThan(stood.clock.anchor + _second * 4));
    expect(player.said.whereType<Failed>(), isEmpty);
    expect(
      player.said.skip(from).whereType<PlayerSnapshot>().map((it) => it.state),
      isNot(contains(PlaybackState.opening)),
    );
    _expectNoJump(player, 'slow', from: from);
  });

  testWidgets('a server that speaks only TLS 1.3 is told apart from a dead one '
      'by an Android without it', (tester) async {
    // By its number: "protocol version", which OpenSSL says to a client that
    // has TLS 1.2 at most, and "handshake failure". Dart's own secure server
    // hangs up without a word.
    var alert = 0x46;
    var refused = 0;
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((client) {
      var isAnswered = false;
      client.listen(
        (_) {
          if (isAnswered) return;
          isAnswered = true;
          refused++;
          client.add([0x15, 3, 3, 0, 2, 2, alert]);
          unawaited(client.close());
        },
        onDone: client.destroy,
        onError: (_) => client.destroy(),
      );
    });
    final film = RemoteSource(
      uri: Uri.parse('https://127.0.0.1:${server.port}/film.mp4'),
      mediaType: MediaType.progressive,
    );
    final player = await Harness.start(tester);
    Future<Failed> open() async {
      final from = player.said.length;
      refused = 0;
      await player.open(film);
      return player.event<Failed>(after: from, limit: _second * 60);
    }

    final level = await androidLevel();
    for (alert in [0x46, 0x28]) {
      final failed = await open();
      debugPrint('TLS at API level $level: $failed, alert $alert, $refused x');
      if (level >= 29) {
        expect(failed.kind, isNot(FailureKind.tls));
        continue;
      }
      expect(failed.kind, FailureKind.tls);
      expect(failed.recoverable, isFalse);
      expect(refused, 1);
      expect(player.engine.current.state, PlaybackState.failed);
    }
    await server.close();

    // Nobody listens there now, and that is another thing.
    expect((await open()).kind, FailureKind.network);
  });
}

bool _isFinal(Failed it) => !it.recoverable;

/// Fails when a snapshot since [from] put the position back, or lost the
/// length: whatever breaks, the bar stands still.
void _expectNoJump(Harness player, String what, {required int from}) {
  final said = player.said.skip(from).whereType<PlayerSnapshot>().toList();
  for (final (index, it) in said.indexed.skip(1)) {
    final before = said[index - 1];
    final back = before.clock.anchor - it.clock.anchor;
    expect(
      back,
      lessThan(const Duration(milliseconds: 150)),
      reason: '$what: from ${before.clock.anchor} to ${it.clock.anchor}',
    );
    expect(it.duration, before.duration, reason: what);
  }
}

RemoteSource _film(String tag) => RemoteSource(
  uri: mediaUri(tag, 'prog.mp4'),
  mediaType: MediaType.progressive,
);

RemoteSource _hls(String tag) => RemoteSource(
  uri: mediaUri(tag, 'hls/master.m3u8'),
  mediaType: MediaType.hls,
);
