import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/test_server.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'trial.dart';

/// A01 to A16 of the master plan (NP-00, section 7.1), which every engine of the
/// player has to pass. These also ask mpv, so they are for this one.
/// `tool/qoe/README.md` says what the films are.
final acceptance = [
  Check('A01 a film in one file, to its end', minutes: 2, (it) async {
    await it.open(_mp4);
    final picture = await it.untilAt(0);
    await it.playsOn(30);
    final seeks = [
      // Not where a picture stands by itself, which is every ten seconds.
      for (final target in [203, 107, 588]) await it.lands(target),
    ];
    await it.until('it ends', () => it.now.state == PlaybackState.ended);
    expect(it.position, closeTo(600, 0.5));
    expect(it.events.where(isAnEnd), [const Ended()]);
    return {'picture': picture, ...spread(seeks)};
  }),
  for (final film in ['hevc_ac3.mkv', 'hevc_eac3.mkv', 'seekhead.mkv'])
    Check('A02 HEVC with its index at the end, $film', (it) async {
      await it.open('accept/$film');
      final picture = await it.untilAt(0);
      await it.playsOn();
      final landed = await it.lands(96);
      final codec = film.contains('eac3') ? 'eac3' : 'ac3';
      expect(await it.sounds(), codec);
      expect(await it.ask('audio-params/channel-count'), 6);
      expect(await it.ask('current-tracks/video/codec'), 'hevc');
      expect(it.failures, isEmpty);
      return {'picture': picture, 'landed': landed};
    }),
  Check('A03 the quality follows the line and the viewer', minutes: 2, (
    it,
  ) async {
    // The first film shows how fast the line is, and the next one starts so.
    await it.open(_hls, start: 60);
    await it.untilAt(60);
    await it.playsOn(2);
    // Enough for 480 lines, too little for 720.
    await askTestServer('/_control/rate?kbps=2500');
    await it.open(_hls, start: 100);
    final picture = await it.untilAt(100);
    final first = _quality(it)!;
    // It goes down before that picture, or this would take half as long again.
    expect(first, 480);
    final down = await it.until(
      'it goes down',
      () => _quality(it) == 480,
      atMost: 60,
    );
    await it.playsOn(10);

    await askTestServer('/_control/rate?kbps=0');
    await it.player.selectTrack(
      it.player.tracks.firstWhere((it) => it.height == 720).ref,
    );
    await it.until('the pick plays', () => _quality(it) == 720);
    await it.isInStep();
    await it.playsOn(5);
    // Now the line is known to carry more, and a seek is the moment for it.
    await it.lands(400);
    await it.playsOn(5);
    expect(_quality(it), 720);

    await it.player.selectTrack(const TrackRef.auto(TrackType.video));
    final up = await it.until('it goes up again', () => _quality(it) == 1080);
    await it.isInStep();

    // Early in a part, the other quality is loaded from behind the picture. In a
    // pause nothing of the old one is read before that is there. Whoever plays on
    // doesn't see that much again.
    for (final (height, second) in const [(720, 420), (1080, 438)]) {
      await it.lands(second);
      await it.pausesAt(second + 1);
      it.forget();
      await it.player.selectTrack(
        it.track(TrackType.video, (it) => it.height == height).ref,
      );
      await waitFor(1500);
      await it.player.play();
      await it.playsOn(8);
      expect(it.leaps, isEmpty);
      expect(_quality(it), height);
      await it.isInStep();
    }

    // A subtitle of the stream itself holds up neither the picture nor the sound:
    // both come at once, not where the loaded part ends.
    await it.player.selectTrack(
      it.track(TrackType.text, (it) => it.language == 'es').ref,
    );
    await it.playsOn(5);
    await it.player.selectTrack(
      it.track(TrackType.video, (it) => it.height == 480).ref,
    );
    await it.until('the next pick plays', () => _quality(it) == 480);
    await it.isInStep();
    await it.player.selectTrack(
      it.track(TrackType.audio, (it) => !it.selected).ref,
    );
    await it.sounds();
    await it.isInStep();
    expect(it.events.where(isAnEnd), isEmpty);
    return {'picture': picture, 'first': first, 'down': down, 'up': up};
  }),
  Check('A04 a channel that wants a cookie and a referer', minutes: 2, (
    it,
  ) async {
    final channel = await it.channel('hls');
    await _requireHeaders();
    await expectLater(
      askTestServer('/$channel'),
      throwsA(isA<HttpException>()),
    );
    final before = (await it.asked()).length;
    await it.open(channel, isLive: true, headers: _headers);
    final picture = await it.until('it plays', () => it.now.clock.playing);
    expect(it.now.isLive, isTrue);
    it.forget();
    // Its parts are four seconds long.
    await it.playsOn(16);
    expect(it.states.toSet(), {PlaybackState.ready});
    expect(it.leaps, isEmpty);
    final asked = (await it.asked()).skip(before);
    expect(
      asked.map((it) => it.status).toSet().difference({200, 206}),
      isEmpty,
    );
    int count(String ending) =>
        asked.where((it) => it.path.endsWith(ending)).length;
    expect(count('.m3u8'), greaterThan(3));
    expect(count('.ts'), greaterThan(3));
    return {
      'picture': picture,
      'playlists': count('.m3u8'),
      'parts': count('.ts'),
    };
  }),
  Check('A05 HLS with AES-128', (it) async {
    await _requireHeaders();
    await it.open('accept/hls_aes/index.m3u8', headers: _headers);
    final picture = await it.untilAt(0);
    await it.playsOn(5);
    final landed = await it.lands(90);
    expect(await it.sounds(), 'aac');
    final asked = await it.asked();
    expect(asked.map((it) => it.path), contains(endsWith('/key.bin')));
    expect(
      asked.map((it) => it.status).toSet().difference({200, 206}),
      isEmpty,
    );
    return {'picture': picture, 'landed': landed};
  }),
  Check('A06 seeks in DASH', (it) async {
    await it.open(_dash);
    final picture = await it.untilAt(0);
    final seeks = <double>[];
    for (final target in [300, 100, 500]) {
      seeks.add(await it.lands(target));
      await it.playsOn(3);
    }
    expect(it.events.where(isAnEnd), isEmpty);
    return {'picture': picture, ...spread(seeks)};
  }),
  Check('A07 a DASH channel for a minute', minutes: 2, (it) async {
    await it.open(await it.channel('dash-ladder'));
    final picture = await it.until('it plays', () => it.now.clock.playing);
    // Its manifest says so.
    await it.until('it counts as live', () => it.now.isLive, atMost: 5);
    it.forget();
    await it.playsOn(60);
    expect(it.states.toSet(), {PlaybackState.ready});
    expect(it.leaps, isEmpty);
    return {
      'picture': picture,
      'behind': (it.now.liveOffset ?? Duration.zero).inMilliseconds / 1000,
    };
  }),
  for (final (name, folder) in [('A08', 'dash_ck1'), ('A09', 'dash_ck2')])
    Check('$name ClearKey, $folder', (it) async {
      final film = acceptanceFilms.firstWhere((it) => it.keys == folder);
      await it.open(
        film.path,
        clearKeys: {
          for (final key in (await keysOf(film)).split(' '))
            key.split(':').first: key.split(':').last,
        },
      );
      final picture = await it.untilAt(0);
      await it.playsOn(5);
      final landed = await it.lands(90);
      expect(await it.sounds(), 'aac');
      expect(await it.ask('current-tracks/video/codec'), 'h264');
      expect(it.events.where(isAnEnd), isEmpty);
      return {'picture': picture, 'landed': landed};
    }),
  Check('A10 a link that runs out', (it) async {
    await it.open(_hls, budget: shortBudget);
    await it.untilAt(0);
    // Six seconds each, so from second 24 on.
    await setHost({
      'errrate': '1',
      'errstatus': '403',
      'errpaths': r'/seg(00[4-9]|0[1-9]|1)',
    });
    await it.until('it fails', () => it.failures.isNotEmpty, atMost: 40);
    final at = it.position;
    expect(it.failures.single.kind, FailureKind.expired);
    expect(it.failures.single.httpStatus, 403);
    expect(it.failures.single.recoverable, isFalse);
    expect(at, closeTo(24, 1));
    it.forget();
    await waitFor(3000);
    expect(it.events, isEmpty);
    expect(it.states, everyElement(PlaybackState.failed));
    expect(it.position, at);
    return {'at': at};
  }),
  for (final film in [_mp4, _hls, _dash])
    Check('A11 half a minute back asks the server for nothing, $film', (
      it,
    ) async {
      await it.open(film, start: 60);
      await it.untilAt(60);
      await it.player.setRate(4);
      await it.playsOn(35);
      await it.player.setRate(1);
      // The sound that is on its way out by then is still four times as fast.
      await waitFor(1000);
      await it.playsOn(2);
      // In all three films a picture stands by itself every ten seconds. From
      // farther back a slow processor has too many to work through.
      await it.until('one is near', () => it.position % 10 < 1);
      final before = await it.asked();
      final took = await it.lands(it.position.floor() - 30);
      await it.playsOn(2);
      expect(took, lessThan(0.5));
      // It may go on with what comes next, but fetches nothing again.
      final had = {for (final asked in before) asked.path};
      expect(
        (await it.asked()).skip(before.length).map((it) => it.path),
        everyElement(isNot(isIn(had))),
      );
      return {'landed': took};
    }),
  for (final film in ['accept/prog_20m.mp4', 'accept/dash_20m/manifest.mpd'])
    Check('A12 20 Mbit/s stay in the budget, $film', minutes: 3, (it) async {
      await it.open(film);
      await it.untilAt(0);
      var most = 0;
      Future<void> watch(bool Function() isOver) async {
        while (!isOver()) {
          final bytes = (await it.player.stats()).bufferedBytes ?? 0;
          most = max(most, bytes);
          expect(it.failures, isEmpty);
          await waitFor(200);
        }
      }

      // Not until a second of the film: a slow processor plays slowly.
      final clock = Stopwatch()..start();
      await watch(() => clock.elapsed.inSeconds >= 60);
      await it.lands(170);
      await watch(() => it.now.state == PlaybackState.ended);
      expect(it.position, closeTo(180, 1));
      expect(most, lessThan(longBudget.maxBytes + (16 << 20)));
      // Or the budget had nothing to do.
      expect(most, greaterThan(longBudget.maxBytes ~/ 2));
      return {
        'buffered': most >> 20,
        'budget': longBudget.maxBytes >> 20,
        'megabytes': ProcessInfo.currentRss >> 20,
      };
    }),
  Check('A13 subtitles come in time, and the other sound', (it) async {
    await it.open('prog.mkv', start: 100);
    await it.untilAt(100);
    // The film's own one is in Spanish here, the file in English.
    await it.player.selectTrack(
      it.track(TrackType.text, (it) => it.label == 'Spanish').ref,
    );
    final own = await _nextCue(it, 'SPA');
    final isThere = await it.player.addSubtitle(
      ExternalSubtitle(uri: testServer.resolve('subs_eng.srt'), language: 'en'),
    );
    expect(isThere, isTrue);
    final added = await _nextCue(it, 'ENG');
    expect(
      it.track(TrackType.text, (it) => it.selected).flags,
      contains(TrackFlag.external),
    );

    final other = it.track(TrackType.audio, (it) => !it.selected).ref;
    it.forget();
    await it.player.selectTrack(other);
    await it.until(
      'the other sound is chosen',
      () => it.track(TrackType.audio, (it) => it.selected).ref == other,
    );
    expect(it.events.whereType<TracksChanged>(), isNotEmpty);
    await it.sounds();
    expect(await it.ask('current-tracks/audio/id'), 2);
    return {'own': own, 'added': added};
  }),
  Check('A14 speed, volume and pause', (it) async {
    await it.open(_mp4, start: 60);
    await it.untilAt(60);
    // The clock is read at each answer: on a busy machine one takes a tenth of a
    // second and more, and the film goes on meanwhile.
    Future<double> speed() async {
      final from = await it.ask('time-pos') as double;
      final clock = Stopwatch()..start();
      final shown = it.position;
      await waitFor(4000);
      final to = await it.ask('time-pos') as double;
      final passed = clock.elapsedMicroseconds / 1e6;
      expect(it.position - shown, closeTo(to - from, 0.2));
      return (to - from) / passed;
    }

    it.forget();
    await it.player.setRate(1.5);
    await it.playsOn();
    final fast = await speed();
    expect(fast, closeTo(1.5, 0.1));
    expect(it.now.clock.rate, 1.5);

    await it.player.setVolume(0.4);
    await it.until('the volume is told', () => it.now.volume == 0.4);
    expect(await it.ask('mute'), isFalse);

    await it.player.pause();
    await it.until('it pauses', () => it.now.paused && !it.now.clock.playing);
    expect(await speed(), 0);
    await it.player.play();
    await it.playsOn(2);
    await it.player.setRate(1);
    await it.playsOn();
    expect(await speed(), closeTo(1, 0.1));
    expect(it.leaps, isEmpty);
    return {'rate': fast};
  }),
  Check('A15 opened and stopped ten times', minutes: 2, (it) async {
    final memory = <int>[];
    for (var i = 0; i < 10; i++) {
      await it.open(_mp4, start: 50 * i);
      await it.untilAt(50 * i);
      await it.playsOn(2);
      await it.player.stop();
      expect(it.now.state, PlaybackState.idle);
      memory.add(ProcessInfo.currentRss >> 20);
    }
    // ignore: avoid_print
    print('Megabytes after each: $memory');
    // What ran before in this process counts as well, and a fifth of that can
    // hide what each film leaves behind. So the later ones are compared with the
    // earlier ones too.
    int middle(List<int> five) => ([...five]..sort())[2];
    final more = middle(memory.sublist(5)) - middle(memory.sublist(0, 5));
    // A Mac's process keeps what was freed, now more and now less.
    if (!Platform.isMacOS) {
      expect(memory.last, lessThan(memory.first * 1.2), reason: '$memory');
      expect(more, lessThan(40), reason: '$memory');
    }
    return {'first': memory.first, 'last': memory.last, 'more': more};
  }),
  for (final film in [_mp4, _hls, _dash])
    Check('A16 ten seconds without a network, $film', (it) async {
      // A slow line, or the buffer would last longer than that.
      await askTestServer('/_control/rate?kbps=7000');
      await it.open(film, start: 60, budget: shortBudget);
      await it.untilAt(60);
      await it.playsOn(2);
      it.forget();
      await askTestServer('/_control/drop?secs=10');
      await it.until(
        'it stands',
        () => it.now.state == PlaybackState.buffering,
        atMost: 9,
      );
      final at = it.position;
      final stood = await it.until(
        'it plays again',
        () => it.now.state == PlaybackState.ready && it.position > at,
      );
      await it.playsOn(3);
      expect(it.failures.where((it) => !it.recoverable), isEmpty);
      expect(it.events.whereType<Ended>(), isEmpty);
      expect(it.leaps, isEmpty);
      return {'stood': stood, 'apart': await it.isInStep()};
    }),
];

const _mp4 = 'prog.mp4';
const _hls = 'hls/master.m3u8';
const _dash = 'dash/manifest.mpd';

/// Made up, for this server only.
const _headers = {'Cookie': 'pass=let-me-in', 'Referer': 'http://a.film/'};

/// From now on the test server refuses what comes without [_headers].
Future<void> _requireHeaders() async {
  for (final MapEntry(key: header, :value) in _headers.entries) {
    await askTestServer(
      '${Uri(path: '/_control/require', queryParameters: {'header': header, 'value': value})}',
    );
  }
}

/// The height of the quality that plays.
int? _quality(Trial it) =>
    it.track(TrackType.video, (it) => it.selected).height;

/// Waits for the next subtitle to begin, and answers how late it is. There is
/// one every four seconds.
Future<double> _nextCue(Trial it, String language) async {
  Future<void> shows(bool Function(String text) isIt) async {
    final clock = Stopwatch()..start();
    while (!isIt(await it.ask('sub-text') as String? ?? '')) {
      if (clock.elapsed.inSeconds > 15) fail('No subtitle of $language.');
      await waitFor(10);
    }
  }

  await shows((text) => text.contains(language));
  await shows((text) => text.isEmpty);
  await shows((text) => text.isNotEmpty);
  final at = await it.ask('time-pos') as double;
  final number = at ~/ 4;
  expect(await it.ask('sub-text'), startsWith('$language cue ${number + 1} '));
  final late = at - 4 * number;
  expect(late, lessThan(0.3));
  return late;
}
