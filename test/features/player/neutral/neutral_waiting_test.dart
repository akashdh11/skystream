/// While the engine tries a broken connection again by itself, the app waits:
/// for the engine's own minute, and no longer than that needs.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/net/offline_probe.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/ready_torrents.dart';
import '../vlc_screen_harness.dart';

const _one = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
];
const _two = <StreamResult>[
  ..._one,
  StreamResult(url: 'https://b.test/film.mp4', source: 'B 720p'),
];
const _a = 'open:https://a.test/film.mp4';
const _b = 'open:https://b.test/film.mp4';

/// Where the film stands when its connection breaks.
const _at = Duration(minutes: 2);

/// The first server says nothing any more, and every other one answers.
Future<CheckResult> _firstIsSilent(StreamResult stream) async =>
    stream.url.contains('a.test') ? noAnswer : await answeringCheck(stream);

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  /// The first of [sources] plays at [_at], and its connection breaks: the
  /// picture stands, and the engine says that it tries again. [check] is what
  /// the app finds when it asks a server.
  Future<void> breakOff(
    WidgetTester tester, {
    List<StreamResult> sources = _two,
    required Future<CheckResult> Function(StreamResult) check,
    FailureKind kind = FailureKind.network,
    List<Override> overrides = const [],
    bool isTv = true,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: isTv,
      preloadedStreams: sources,
      overrides: [sourceCheckProvider.overrideWithValue(check), ...overrides],
    );
    await settle(tester);
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
    await report(tester, engine, state: PlaybackState.buffering, position: _at);
    engine
      ..calls.clear()
      ..fail(kind, recoverable: true);
    await tester.pump();
  }

  /// [seconds] go by, and nothing is heard of the engine.
  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var s = 0; s < seconds; s++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// The connection is back: the picture moves again, for [seconds].
  Future<void> playOn(WidgetTester tester, {int seconds = 1}) async {
    for (var s = 1; s <= seconds; s++) {
      await report(tester, engine, position: _at + Duration(seconds: s));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// The source is still the engine's: nobody has stopped it or opened another.
  void expectLeftAlone() => expect(
    told(engine).where((call) => call == 'stop' || call.startsWith('open:')),
    isEmpty,
  );

  final reconnecting = find.byKey(PlayerKeys.statusNotice);

  testWidgets(
    'a server that is away for 40 s costs a line over the picture, and no '
    'more',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: _firstIsSilent);
      await wait(tester, 1);
      expect(reconnecting, findsNothing);
      await wait(tester, 2);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      await wait(tester, 37);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expectLeftAlone();

      await playOn(tester, seconds: 60);
      expect(reconnecting, findsNothing);
      expectLeftAlone();
    },
  );

  testWidgets(
    'the line says that the network is gone, and that it is back',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: _firstIsSilent);
      await wait(tester, 3);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      await sendConnectivity(tester, const ['none']);
      await wait(tester, 1);
      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);
      await sendConnectivity(tester, const ['wifi']);
      await wait(tester, 1);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);

      await playOn(tester, seconds: 5);
      expect(reconnecting, findsNothing);

      // Now it is gone before the picture stands.
      await sendConnectivity(tester, const ['none']);
      await playOn(tester, seconds: 5);
      expect(reconnecting, findsNothing);
      await report(tester, engine, state: PlaybackState.buffering);
      engine.fail(FailureKind.network, recoverable: true);
      await wait(tester, 4);
      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);
      await sendConnectivity(tester, const ['wifi']);
      await playOn(tester, seconds: 5);
      expect(reconnecting, findsNothing);
      expectLeftAlone();
    },
  );

  testWidgets(
    'a "none" is waited for only without an address, as Windows has one behind '
    'a VPN',
    variant: texturePlatform,
    (tester) async {
      var address = true;
      await breakOff(
        tester,
        check: _firstIsSilent,
        overrides: [
          offlineProbeProvider.overrideWithValue(
            OfflineProbe(hasAddress: () async => address),
          ),
        ],
      );
      await wait(tester, 3);
      await sendConnectivity(tester, const ['none']);
      await wait(tester, 5);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);

      // The connection goes too, of which Windows says nothing more, and nothing
      // either when it is back.
      address = false;
      await wait(tester, 2);
      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);
      address = true;
      await wait(tester, 2);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      address = false;
      await wait(tester, 2);
      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);

      await sendConnectivity(tester, const ['wifi']);
      await wait(tester, 1);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      await sendConnectivity(tester, const ['none']);
      await wait(tester, 1);
      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);
      expectLeftAlone();
    },
  );

  testWidgets(
    'what waits without a network goes on once the address is back, though '
    'Windows still says "none"',
    variant: texturePlatform,
    (tester) async {
      var address = false;
      await breakOff(
        tester,
        check: (stream) async =>
            address ? await answeringCheck(stream) : noAnswer,
        overrides: [
          offlineProbeProvider.overrideWithValue(
            OfflineProbe(hasAddress: () async => address),
          ),
        ],
      );
      await sendConnectivity(tester, const ['none']);
      await wait(tester, 1);
      engine.fail(FailureKind.network);
      await settle(tester);
      // Without a network the server is asked every ten seconds all the same: just
      // now, so what follows isn't that.
      await wait(tester, 31);
      expect(opens(engine), isEmpty);
      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);
      address = true;
      await wait(tester, 3);
      await settle(tester);
      expect(opens(engine), ['$_a@120000']);
    },
  );

  testWidgets(
    'a connection that is back before the address was told is the newer word',
    variant: texturePlatform,
    (tester) async {
      final address = Completer<bool>();
      await breakOff(
        tester,
        check: _firstIsSilent,
        overrides: [
          offlineProbeProvider.overrideWithValue(
            OfflineProbe(hasAddress: () => address.future),
          ),
        ],
      );
      await wait(tester, 3);
      await sendConnectivity(tester, const ['none']);
      await sendConnectivity(tester, const ['wifi']);
      address.complete(false);
      await tester.pump();
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expect(find.text(l10n.playerWaitingForNetwork), findsNothing);
      expectLeftAlone();
    },
  );

  testWidgets(
    "the answer to the player's first question is dropped after a change",
    variant: texturePlatform,
    (tester) async {
      final first = Completer<List<String>>();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        connectivityChannel,
        (_) => first.future,
      );
      await pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: _two,
        overrides: [sourceCheckProvider.overrideWithValue(_firstIsSilent)],
      );
      await sendConnectivity(tester, const ['wifi']);
      // The film opens with it: only then its picture counts.
      first.complete(const ['none']);
      await settle(tester);
      await firstFrame(tester, engine);
      await report(tester, engine, position: _at);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: _at,
      );
      engine.fail(FailureKind.network, recoverable: true);
      await wait(tester, 4);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expect(find.text(l10n.playerWaitingForNetwork), findsNothing);
    },
  );

  testWidgets(
    'the line goes as the picture moves, also after the app was away with it',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: _firstIsSilent);
      await wait(tester, 3);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);

      // Away and back before the player has looked at the film once more, as a
      // system's dialog over it and its end can be.
      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await playOn(tester, seconds: 5);
      expect(reconnecting, findsNothing);
      expectLeftAlone();
    },
  );

  testWidgets(
    'a server that stays away is left for one that answers, before the '
    "engine's minute is over",
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: _firstIsSilent);
      await wait(tester, 52);
      expectLeftAlone();
      await wait(tester, 6);
      await settle(tester);
      expect(opens(engine), ['$_b@120000']);
    },
  );

  testWidgets(
    'the only server is waited for: by the engine for its minute, then by '
    'the app',
    variant: texturePlatform,
    (tester) async {
      var answers = false;
      await breakOff(
        tester,
        sources: _one,
        check: (stream) async =>
            answers ? await answeringCheck(stream) : noAnswer,
      );
      await wait(tester, 60);
      expectLeftAlone();

      engine.fail(FailureKind.network);
      await settle(tester);
      // The bars stay over the last picture, which a stop would take away.
      expect(told(engine), isNot(contains('stop')));
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      await wait(tester, 60);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(opens(engine), isEmpty);
      answers = true;
      await wait(tester, 3);
      await settle(tester);
      expect(opens(engine), ['$_a@120000']);
    },
  );

  testWidgets(
    'a film in the small window is waited for without a stop, which would '
    'close the window',
    variant: texturePlatform,
    (tester) async {
      var answers = false;
      await breakOff(
        tester,
        sources: _one,
        check: (stream) async =>
            answers ? await answeringCheck(stream) : noAnswer,
        isTv: false,
      );
      engine.send(const PipChanged(true));
      await wait(tester, 60);
      engine.fail(FailureKind.network);
      await settle(tester);
      expect(opens(engine), isEmpty);
      expect(told(engine), isNot(contains('stop')));

      answers = true;
      await wait(tester, 3);
      await settle(tester);
      expect(opens(engine), ['$_a@120000']);
      expect(told(engine), isNot(contains('stop')));
    },
  );

  testWidgets(
    'a channel in the small window is opened again and again without a stop',
    variant: texturePlatform,
    (tester) async {
      const window = (Duration.zero, Duration(minutes: 10));
      await pumpPlayerOn(
        tester,
        engine,
        isTv: false,
        item: MultimediaItem(
          title: 'A Channel',
          url: 'https://a.test/channel',
          posterUrl: '',
          contentType: MultimediaContentType.livestream,
        ),
        preloadedStreams: _one,
        overrides: [sourceCheckProvider.overrideWithValue(answeringCheck)],
      );
      await settle(tester);
      await report(tester, engine, window: window, position: window.$2);
      await settle(tester);
      engine
        ..send(const PipChanged(true))
        ..calls.clear();
      for (var opened = 1; opened <= 3; opened++) {
        // The engine has given up. The next open fails before its picture.
        engine.fail(FailureKind.network);
        await wait(tester, 3);
        await settle(tester);
        expect(opens(engine), hasLength(opened));
        expect(told(engine), isNot(contains('stop')));
      }
    },
  );

  testWidgets(
    "the engine's last word on a server that answers opens the film again",
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: answeringCheck);
      await wait(tester, 60);
      expectLeftAlone();
      engine.fail(FailureKind.network);
      await wait(tester, 2);
      await settle(tester);
      expect(opens(engine), ['$_a@120000']);
    },
  );

  testWidgets(
    'a torrent is waited for three minutes, and asked nothing',
    variant: texturePlatform,
    (tester) async {
      final asked = <String>[];
      await breakOff(
        tester,
        sources: const [
          StreamResult(
            url: 'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10',
            source: 'Torrent 1080p',
          ),
          StreamResult(url: 'https://b.test/film.mp4', source: 'B 720p'),
        ],
        check: (stream) async {
          asked.add(stream.url);
          return noAnswer;
        },
        overrides: [torrentServiceProvider.overrideWithValue(ReadyTorrents())],
      );
      await wait(tester, 205);
      expectLeftAlone();
      expect(asked, isEmpty);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);

      await playOn(tester);
      expect(reconnecting, findsNothing);
      expectLeftAlone();
    },
  );

  testWidgets('a server that is busy is waited for', variant: texturePlatform, (
    tester,
  ) async {
    await breakOff(tester, sources: _one, check: busyCheck);
    await wait(tester, 58);
    expectLeftAlone();
    expect(find.text(l10n.playerStartupTryAgain), findsNothing);
    await playOn(tester);
    expect(reconnecting, findsNothing);
    expect(find.byKey(PlayerKeys.controls), findsOneWidget);
  });

  testWidgets(
    'when the last word never comes the app goes on by itself',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, sources: _one, check: answeringCheck);
      await wait(tester, 87);
      expectLeftAlone();
      await wait(tester, 7);
      await settle(tester);
      expect(opens(engine), ['$_a@120000']);
    },
  );

  testWidgets(
    'while the viewer has paused no server is asked, and the line goes once '
    'the engine is back',
    variant: texturePlatform,
    (tester) async {
      var checks = 0;
      await breakOff(
        tester,
        check: (stream) {
          checks++;
          return answeringCheck(stream);
        },
      );
      await wait(tester, 30);
      expect(checks, isPositive);
      await playerHooks(tester).debugPlayback.pause();
      await wait(tester, 2);
      checks = 0;
      await wait(tester, 600);
      expect(checks, 0);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);

      await playerHooks(tester).debugPlayback.play();
      await wait(tester, 2);
      expect(checks, isPositive, reason: 'it is waited for again');

      await playerHooks(tester).debugPlayback.pause();
      await report(tester, engine, paused: true, position: _at);
      expect(reconnecting, findsNothing);
      checks = 0;
      await wait(tester, 600);
      expect(checks, 0);
      expectLeftAlone();
    },
  );

  var offline = false;
  for (final (what, rest) in <(String, Future<void> Function(WidgetTester))>[
    (
      'a pause of ten minutes',
      (tester) async {
        await playerHooks(tester).debugPlayback.pause();
        for (var s = 0; s < 600; s++) {
          await tester.pump(const Duration(seconds: 1));
        }
        await playerHooks(tester).debugPlayback.play();
      },
    ),
    (
      'five minutes without a network',
      (tester) async {
        offline = true;
        await sendConnectivity(tester, ['none']);
        for (var s = 0; s < 300; s++) {
          await tester.pump(const Duration(seconds: 1));
        }
        offline = false;
        await sendConnectivity(tester, ['wifi']);
      },
    ),
  ]) {
    testWidgets("$what is not the engine's time", variant: texturePlatform, (
      tester,
    ) async {
      await breakOff(
        tester,
        sources: _one,
        check: (stream) async =>
            offline ? noAnswer : await answeringCheck(stream),
      );
      await wait(tester, 40);
      await rest(tester);
      await wait(tester, 85);
      expectLeftAlone();
      await wait(tester, 10);
      await settle(tester);
      expect(opens(engine), ['$_a@120000'], reason: 'nor is it for ever');
    });
  }

  testWidgets(
    'the next source plays when the viewer paused and played on meanwhile',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: _firstIsSilent);
      await wait(tester, 30);
      await playerHooks(tester).debugPlayback.pause();
      await wait(tester, 2);
      await playerHooks(tester).debugPlayback.play();
      await wait(tester, 30);
      await settle(tester);
      expect(opens(engine), ['$_b@120000']);
    },
  );

  testWidgets(
    'the next source stays paused when the viewer paused meanwhile',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: _firstIsSilent);
      await wait(tester, 30);
      await playerHooks(tester).debugPlayback.pause();
      await tester.pump();
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), ['$_b@120000:paused']);
    },
  );

  testWidgets(
    'a seek meanwhile is where the film goes on once the engine has given up',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, sources: _one, check: answeringCheck);
      await wait(tester, 10);
      await playerHooks(tester).debugPlayback
          .seekTo(const Duration(minutes: 10));
      await wait(tester, 10);
      expectLeftAlone();
      engine.fail(FailureKind.network);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine), ['$_a@600000']);
    },
  );

  testWidgets(
    'a locked phone stays locked meanwhile and after it',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, isTv: false, check: answeringCheck);
      await revealPlayerControls(tester);
      await tester.tap(playerButton(PlayerStop.lock));
      await settle(tester);
      final chip = find.byKey(PlayerKeys.unlockChip);
      expect(chip, findsOneWidget);
      await wait(tester, 5);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      await playOn(tester);
      expect(reconnecting, findsNothing);
      await revealPlayerControls(tester);
      expect(chip, findsOneWidget);
      expect(find.byKey(PlayerKeys.topBar), findsNothing);
    },
  );

  testWidgets(
    'another decoder is no lost connection, and shows no line',
    variant: texturePlatform,
    (tester) async {
      await breakOff(tester, check: answeringCheck, kind: FailureKind.decoder);
      await wait(tester, 10);
      expect(reconnecting, findsNothing);
      await playOn(tester);
      expectLeftAlone();
    },
  );
}
