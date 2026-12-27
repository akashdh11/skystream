// Films on the test origin, and how the tests of the engines wait for them.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'harness.dart';

/// It decodes no H.264 in hardware for an app, so there AetherEngine's software
/// route plays the files that `aether.loopback` plays everywhere else.
final isSimulator = Platform.resolvedExecutable.contains('/CoreSimulator/');

extension Films on Origin {
  RemoteSource film(String path) =>
      RemoteSource(uri: media(path), mediaType: MediaType.progressive);

  /// Has the origin encode a channel of its [kind], and waits until its
  /// [playlist] has more than two [parts].
  Future<Uri> broadcast(
    String kind, {
    required String playlist,
    required String parts,
    int secs = 90,
  }) async {
    await tell('live', {'kind': kind, 'secs': secs});
    addTearDown(() => tell('live-stop'));
    final uri = media('live/$playlist');
    await waitUntil('the channel is on the air', () async {
      final client = HttpClient();
      try {
        final answer = await (await client.getUrl(uri)).close();
        final text = await utf8.decodeStream(answer);
        return answer.statusCode == 200 && parts.allMatches(text).length > 2;
      } finally {
        client.close(force: true);
      }
    });
    return uri;
  }
}

extension FilmRig on Rig {
  bool get plays => now.state == PlaybackState.ready && now.clock.playing;

  bool get isReady => now.state == PlaybackState.ready;

  Duration get place => now.clock.now;

  Iterable<PlaybackState> get states => snapshots.map((it) => it.state);

  /// The states since the last [Rig.open], each as often as it began.
  List<PlaybackState> since(int heardBefore) {
    final all = heard.skip(heardBefore).whereType<PlayerSnapshot>();
    final states = <PlaybackState>[];
    for (final it in all) {
      if (states.lastOrNull != it.state) states.add(it.state);
    }
    return states;
  }

  /// It plays, and gets [seconds] further.
  Future<void> playsOn({
    int seconds = 1,
    Duration limit = const Duration(seconds: 30),
  }) async {
    await until('it plays', () => plays, limit: limit);
    final from = place;
    await until(
      'it has played $seconds s from $from on',
      () => plays && place >= from + Duration(seconds: seconds),
      limit: limit,
    );
  }

  /// Nothing moves for a second and a half.
  Future<void> staysPaused(Duration at) async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(now.state, PlaybackState.ready);
    expect(now.paused, isTrue);
    expect(now.clock.playing, isFalse);
    expect(place, closeToTime(at, const Duration(milliseconds: 300)));
  }
}

Matcher closeToTime(Duration to, Duration by) =>
    predicate<Duration>((it) => (it - to).abs() <= by, 'is within $by of $to');
