/// The player asks for the line while what it plays runs low, so that the
/// downloads rest, and looks for the fault at the film's server only once they
/// have rested in vain.
library;

import 'dart:async' show Completer;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart' show AppLifecycleState, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/player_line.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart'
    show PlayerStage;
import 'package:skystream/features/player/application/slow_hosts.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../support/slow_host_findings.dart';
import '../vlc_screen_harness.dart';

const _film = StreamResult(url: 'https://a.test/x.mp4', source: 'A');
const _list = StreamResult(url: 'https://a.test/x.m3u8', source: 'A list');
const _channel = StreamResult(url: 'https://a.test/live/2.ts', source: 'TV');
const _saved = StreamResult(url: '/films/saved.mkv', source: 'Saved');

Duration _seconds(double seconds) =>
    Duration(milliseconds: (seconds * 1000).round());

void main() {
  late FakePlayerEngine engine;
  late PlayerLine line;

  /// The places at which the film's server was measured, in seconds.
  late List<int> measured;

  /// Whether several connections bring more, as it is found out.
  late Future<bool> Function() finds;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    line = PlayerLine();
    measured = [];
    finds = () async => false;
  });
  tearDown(() {
    line.dispose();
    removeEngineMocks();
  });

  /// Opens [source], which others may stand behind; its first picture isn't
  /// there yet.
  Future<void> open(
    WidgetTester tester,
    StreamResult source, {
    MultimediaContentType type = MultimediaContentType.movie,
    bool isTv = true,
    List<StreamResult> others = const [],
  }) => pumpPlayerOn(
    tester,
    engine,
    isTv: isTv,
    item: MultimediaItem(
      title: 'Test Title',
      url: source.url,
      posterUrl: '',
      provider: 'Test',
      contentType: type,
    ),
    preloadedStreams: [source, ...others],
    overrides: [
      sourceCheckProvider.overrideWithValue(goneCheck),
      proxyGatewayProvider.overrideWithValue(RecordingGateway()),
      playerLineProvider.overrideWithValue(line),
      slowHostsProvider.overrideWithValue(
        SlowHosts((
          source, {
          required at,
          required lasts,
          required within,
        }) async {
          measured.add((at * filmLength.inSeconds).round());
          return await finds() ? kSlowsEach : null;
        }, reads: toldNobody),
      ),
    ],
  );

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  /// It plays [seconds] from [from] on, with [ahead] in hand at first, while
  /// [rate] of what is played comes.
  Future<void> play(
    WidgetTester tester,
    double seconds, {
    double from = 600,
    double ahead = 7,
    double rate = 0.4,
    Duration duration = filmLength,
  }) async {
    for (var played = 0.0; played <= seconds; played += 0.25) {
      await report(
        tester,
        engine,
        position: _seconds(from + played),
        buffered: _seconds(from + played + ahead + played * (rate - 1)),
        duration: duration,
      );
      await playFor(tester, const Duration(milliseconds: 250));
    }
  }

  /// It waits at [at] for [seconds].
  Future<void> wait(
    WidgetTester tester,
    double at,
    double seconds, {
    Duration duration = filmLength,
  }) async {
    await report(
      tester,
      engine,
      state: PlaybackState.buffering,
      position: _seconds(at),
      buffered: _seconds(at),
      duration: duration,
    );
    await playFor(tester, _seconds(seconds));
  }

  for (final (what, source, duration) in [
    ('a film in one file', _film, filmLength),
    ('a playlist', _list, filmLength),
    ('a film whose length nobody knows', _film, Duration.zero),
  ]) {
    testWidgets(
      '$what that runs low asks for the line, until it has 30 s ahead',
      variant: texturePlatform,
      (tester) async {
        await open(tester, source);
        await firstFrame(tester, engine);
        await play(tester, 2, ahead: 20, duration: duration);
        expect(line.needed.value, isFalse);
        await play(tester, 6, from: 602, duration: duration);
        expect(line.needed.value, isTrue);

        await play(
          tester,
          10,
          from: 608,
          ahead: 10,
          rate: 2.5,
          duration: duration,
        );
        expect(line.needed.value, isTrue, reason: '25 s are ahead');
        await play(
          tester,
          5,
          from: 618,
          ahead: 28,
          rate: 2,
          duration: duration,
        );
        expect(line.needed.value, isFalse);
        await leave(tester);
      },
    );
  }

  testWidgets(
    'it is given back once the rest of the film is here',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film);
      await firstFrame(tester, engine);
      final from = filmLength.inSeconds - 25.0;
      await play(tester, 6, from: from);
      expect(line.needed.value, isTrue);
      await report(
        tester,
        engine,
        position: _seconds(from + 6),
        buffered: filmLength,
      );
      await playFor(tester, const Duration(seconds: 1));
      expect(line.needed.value, isFalse);
      await leave(tester);
    },
  );

  testWidgets(
    'a film that never has 30 s ahead keeps it for a minute',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film);
      await firstFrame(tester, engine);
      await play(tester, 6);
      expect(line.needed.value, isTrue);
      await play(tester, 50, from: 606, ahead: 12, rate: 1);
      expect(line.needed.value, isTrue);
      await play(tester, 12, from: 656, ahead: 12, rate: 1);
      expect(line.needed.value, isFalse);
      await leave(tester);
    },
  );

  testWidgets(
    'a start that has waited five seconds asks for it, and so does a jump',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film);
      await playFor(tester, const Duration(seconds: 4));
      expect(line.needed.value, isFalse);
      await playFor(tester, const Duration(seconds: 2));
      expect(line.needed.value, isTrue);
      await firstFrame(tester, engine);
      await play(tester, 1, ahead: 40);
      expect(line.needed.value, isFalse);

      await playerHooks(tester).debugSession.playback.seekTo(_seconds(1200));
      await wait(tester, 1200, 4);
      expect(line.needed.value, isFalse);
      await wait(tester, 1200, 3);
      expect(line.needed.value, isTrue);
      expect(measured, isEmpty, reason: 'that says nothing of its server');
      await leave(tester);
    },
  );

  testWidgets(
    'played again from its end, a film may ask for it as before',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film);
      await firstFrame(tester, engine);
      final end = filmLength.inSeconds.toDouble();
      await play(tester, 2, from: end - 3, ahead: 3, rate: 1);
      await report(
        tester,
        engine,
        state: PlaybackState.ended,
        position: filmLength,
        buffered: filmLength,
      );
      await playFor(tester, const Duration(seconds: 2));
      expect(line.needed.value, isFalse);
      await play(tester, 6, from: 10);
      expect(line.needed.value, isTrue);
      await leave(tester);
    },
  );

  testWidgets(
    'a channel asks for it as it waits, and not because little is ahead',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _channel, type: MultimediaContentType.livestream);
      await firstFrame(tester, engine);
      await play(tester, 12, ahead: 5, rate: 0.7, duration: Duration.zero);
      expect(line.needed.value, isFalse);
      await wait(tester, 612, 2, duration: Duration.zero);
      expect(line.needed.value, isTrue);
      expect(measured, isEmpty);
      await leave(tester);
    },
  );

  testWidgets('a saved film never asks for it', variant: texturePlatform, (
    tester,
  ) async {
    await open(tester, _saved);
    await playFor(tester, const Duration(seconds: 6));
    await firstFrame(tester, engine);
    await play(tester, 8);
    await wait(tester, 608, 6);
    expect(line.needed.value, isFalse);
    await leave(tester);
  });

  testWidgets(
    'and picked after a film that ran low, it gives it back at once',
    variant: texturePlatform,
    (tester) async {
      // What is saved comes first by itself.
      await open(tester, _saved, others: [_film]);
      await firstFrame(tester, engine);
      playerHooks(tester).debugPickSource(1);
      await settle(tester);
      await firstFrame(tester, engine);
      await play(tester, 6);
      expect(engine.lastSource, isA<RemoteSource>());
      expect(line.needed.value, isTrue);
      playerHooks(tester).debugPickSource(0);
      await settle(tester);
      expect(engine.lastSource, isA<LocalSource>());
      expect(line.needed.value, isFalse);
      await leave(tester);
    },
  );

  testWidgets(
    'nor does a film that the viewer has paused',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film);
      await firstFrame(tester, engine);
      await play(tester, 1, ahead: 3);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        paused: true,
        position: _seconds(601),
        buffered: _seconds(601),
      );
      await playFor(tester, const Duration(seconds: 10));
      expect(line.needed.value, isFalse);
      await leave(tester);
    },
  );

  testWidgets(
    'nor does a start that nobody waits for any more, until they are back',
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
    (tester) async {
      void appIs(List<AppLifecycleState> states) =>
          states.forEach(tester.binding.handleAppLifecycleStateChanged);
      await open(tester, _film, isTv: false);
      await playFor(tester, const Duration(seconds: 6));
      expect(line.needed.value, isTrue);
      appIs(const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      await playFor(tester, const Duration(seconds: 70));
      expect(line.needed.value, isFalse);
      appIs(const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await playFor(tester, const Duration(seconds: 6));
      expect(line.needed.value, isTrue);
      await leave(tester);
    },
  );

  testWidgets(
    'the line is given back at once as the player goes',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film);
      await firstFrame(tester, engine);
      await play(tester, 6);
      expect(line.needed.value, isTrue);
      await leave(tester);
      expect(line.needed.value, isFalse);
    },
  );

  testWidgets('and as nothing plays any more', variant: texturePlatform, (
    tester,
  ) async {
    await open(tester, _film);
    await playFor(tester, const Duration(seconds: 6));
    expect(line.needed.value, isTrue);
    engine.fail(FailureKind.unsupported);
    await settle(tester);
    expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
    expect(line.needed.value, isFalse);
    await leave(tester);
  });

  testWidgets(
    'the film\'s server is measured only once a download has rested in vain',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film);
      await firstFrame(tester, engine);
      line.needed.addListener(
        () => line.downloadRests.value = line.needed.value,
      );
      await play(tester, 6);
      expect(line.downloadRests.value, isTrue);
      await play(tester, 4, from: 606.25, ahead: 3.4);
      expect(measured, isEmpty, reason: 'what is on its way still comes');
      await play(tester, 8, from: 610.25, ahead: 4.9, rate: 0.88);
      expect(measured, hasLength(1));
      await leave(tester);
    },
  );

  testWidgets(
    'where it comes to rest only then, what was found counts for nothing',
    variant: texturePlatform,
    (tester) async {
      final answer = Completer<bool>();
      finds = () => answer.future;
      await open(tester, _film);
      await firstFrame(tester, engine);
      await play(tester, 9, rate: 0.7);
      expect(measured, hasLength(1));
      line.downloadRests.value = true;
      answer.complete(true);
      await play(tester, 4, from: 609.25, ahead: 4.2);
      expect(opens(engine), hasLength(1));

      finds = () async => true;
      await play(tester, 8, from: 613.5, ahead: 4.9, rate: 0.88);
      expect(measured, hasLength(2));
      expect(opens(engine), hasLength(2));
      await leave(tester);
    },
  );

  testWidgets('and never where that has helped', variant: texturePlatform, (
    tester,
  ) async {
    await open(tester, _film);
    await firstFrame(tester, engine);
    line.needed.addListener(() => line.downloadRests.value = line.needed.value);
    await play(tester, 6);
    await play(tester, 30, from: 606, ahead: 3.4, rate: 2);
    expect(line.needed.value, isFalse);
    expect(measured, isEmpty);
    await leave(tester);
  });
}
