/// Opening, failing and recovering: what the screen tells the engine, and what
/// it does with what it hears.
library;

import 'dart:async';
import 'dart:convert' show ascii;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/player/application/engine_choices.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/side_car_fetch.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';
import 'package:skystream/features/player/domain/playback_recovery.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _one = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
];
const _two = <StreamResult>[
  ..._one,
  StreamResult(url: 'https://b.test/film.m3u8', source: 'B 720p'),
];
const _three = <StreamResult>[
  ..._two,
  StreamResult(url: 'https://c.test/film.mp4', source: 'C 480p'),
];

const _a = 'open:https://a.test/film.mp4';
const _b = 'open:https://b.test/film.m3u8';
const _c = 'open:https://c.test/film.mp4';

/// Where the film stands when something happens to it.
const _at = Duration(minutes: 2);

/// What a button of the player presses.
PlayerController _controllerOf(WidgetTester tester) =>
    PlayerController(playerHooks(tester).debugSession);

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  /// The screen with [sources], the first of them being opened. [check] is
  /// what recovery finds when it asks a server.
  Future<void> open(
    WidgetTester tester, {
    List<StreamResult> sources = _two,
    Future<CheckResult> Function(StreamResult) check = goneCheck,
    PlayerSettings settings = const PlayerSettings(),
    List<Override> overrides = const [],
  }) => pumpPlayerOn(
    tester,
    engine,
    preloadedStreams: sources,
    settings: settings,
    overrides: [sourceCheckProvider.overrideWithValue(check), ...overrides],
  );

  /// The first source, playing at [_at].
  Future<void> play(
    WidgetTester tester, {
    List<StreamResult> sources = _two,
    Future<CheckResult> Function(StreamResult) check = goneCheck,
  }) async {
    await open(tester, sources: sources, check: check);
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
  }

  /// For [seconds] the engine says that the film waits at [position], where
  /// the buffer grows if the server is still [sending].
  Future<void> stand(
    WidgetTester tester,
    int seconds, {
    Duration position = _at,
    bool sending = false,
  }) async {
    for (var s = 0; s < seconds; s++) {
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: position,
        buffered: sending ? position + Duration(seconds: s) : Duration.zero,
      );
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets(
    'the engine hears how to show it and is set up, then gets the first source',
    variant: texturePlatform,
    (tester) async {
      await open(tester);

      expect(engine.calls, [
        'style',
        'fit:fit',
        'encoding:auto',
        'metadata:Channel One',
        'configure:auto',
        '$_a@0',
      ]);
      expect(
        (engine.lastSource! as RemoteSource).mediaType,
        MediaType.progressive,
      );
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
      expect(
        find.byKey(FakePlayerEngine.surfaceKey, skipOffstage: false),
        findsOneWidget,
        reason: 'the surface is there before the picture',
      );

      await firstFrame(tester, engine);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
    },
  );

  testWidgets(
    'the log says how much the engine may hold',
    variant: texturePlatform,
    (tester) async {
      await open(tester);

      final given = engine.lastBudget!.maxBytes >> 20;
      expect(given, greaterThan(0));
      expect(
        QoeLog.latest!.events
            .singleWhere((e) => e.kind == QoeEventKind.engine)
            .fields,
        {'budgetMb': given},
      );
    },
  );

  testWidgets(
    'each open says how tall automatic quality may go, and whether a subtitle '
    'starts',
    variant: texturePlatform,
    (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        connectivityChannel,
        (call) async => <String>['mobile'],
      );
      await open(
        tester,
        settings: const PlayerSettings(
          mobileQuality: QualityPreference.q720,
          subtitleDefault: SubtitleDefault.off,
        ),
      );
      expect(engine.lastPreferences!.maxVideoHeight, 720);
      expect(engine.lastPreferences!.subtitles, SubtitleSelection.off);

      final settings = settingsOf(tester);
      await settings.setMobileQuality(QualityPreference.q480);
      await settings.setSubtitleDefault(SubtitleDefault.auto);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), hasLength(2));
      expect(engine.lastPreferences!.maxVideoHeight, 480);
      expect(engine.lastPreferences!.subtitles, SubtitleSelection.auto);
    },
  );

  // The engine knows the decoder, the screen and the qualities of the stream, and
  // the app knows none of them for sure.
  for (final (who, wifi, height) in [
    ('for whoever never chose one', kDefaultWifiQuality, null),
    ('for whoever wants any', QualityPreference.any, null),
    ('but by the viewer', QualityPreference.q1080, 1080),
    ('but by the viewer, who may want 4K', QualityPreference.q4k, 2160),
  ]) {
    testWidgets(
      'automatic quality is held to no height $who, on the weakest device, with '
      'the processor as its decoder, on any platform',
      variant: TargetPlatformVariant.all(excluding: {TargetPlatform.fuchsia}),
      (tester) async {
        final desktop = switch (defaultTargetPlatform) {
          TargetPlatform.android || TargetPlatform.iOS => false,
          _ => true,
        };
        await pumpPlayer(
          tester,
          preloadedStreams: _two,
          profile: DeviceProfile(
            isTv: defaultTargetPlatform == TargetPlatform.android,
            isDesktopOS: desktop,
            physicalRamMb: 1024,
            tier: DeviceTier.low,
          ),
          settings: PlayerSettings(wifiQuality: wifi),
          overrides: [
            playerEngineBuilderProvider.overrideWithValue(() => engine),
            engineChoicesProvider.overrideWithValue(
              const EngineChoices(decoderMode: DecoderMode.swPlusHw),
            ),
          ],
        );
        expect(engine.lastPreferences!.maxVideoHeight, height);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'the fit goes to the engine once, the encoding of subtitles again when it '
    'changes',
    variant: texturePlatform,
    (tester) async {
      List<String> told() => [
        for (final call in engine.calls)
          if (call.startsWith('fit:') || call.startsWith('encoding:')) call,
      ];
      await open(
        tester,
        settings: const PlayerSettings(
          defaultResizeMode: 'Zoom',
          subtitleEncoding: 'Windows-1256',
        ),
      );
      await firstFrame(tester, engine);
      await report(tester, engine, position: const Duration(seconds: 3));
      expect(told(), ['fit:crop', 'encoding:Windows-1256']);

      engine.calls.clear();
      await settingsOf(tester).setSubtitleBold(true);
      await tester.pump();
      expect(engine.calls, ['style'], reason: 'the encoding is the same');
      await settingsOf(tester).setSubtitleEncoding('');
      await tester.pump();
      expect(told(), ['encoding:auto']);
    },
  );

  testWidgets(
    'a subtitle file that the app reads for the engine is read again at once '
    'when the encoding changes',
    variant: texturePlatform,
    (tester) async {
      engine = FakePlayerEngine(
        capabilities: FakePlayerEngine.everything.copyWith(
          externalSubtitles: false,
        ),
      );
      await open(
        tester,
        sources: [
          StreamResult(
            url: 'https://a.test/film.mp4',
            source: 'A 1080p',
            subtitles: [
              SubtitleFile(url: 'https://a.test/ru.srt', label: 'Russian'),
            ],
          ),
        ],
        overrides: [
          sideCarFetchProvider.overrideWithValue(
            // Привет, in Windows-1251.
            (url, headers) async => [
              ...ascii.encode('1\n00:00:00,000 --> 10:00:00,000\n'),
              ...[0xCF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2],
              0x0A,
            ],
          ),
        ],
      );
      await firstFrame(tester, engine);
      await report(tester, engine, position: const Duration(seconds: 3));
      await settle(tester);
      expect(find.text('Ïðèâåò'), findsWidgets);

      await settingsOf(tester).setSubtitleEncoding('Windows-1251');
      await tester.pump();
      expect(find.text('Привет'), findsWidgets);
      expect(find.text('Ïðèâåò'), findsNothing);
    },
  );

  testWidgets(
    'an engine without a fit or an encoding is not asked for one',
    variant: texturePlatform,
    (tester) async {
      engine = FakePlayerEngine(
        capabilities: FakePlayerEngine.everything.copyWith(
          videoFits: const {VideoFit.crop},
          subtitleEncoding: false,
        ),
      );
      await open(tester);
      await settingsOf(tester).setSubtitleEncoding('Windows-1256');
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(engine.calls, isNot(contains(startsWith('fit:'))));
      expect(engine.calls, isNot(contains(startsWith('encoding:'))));
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'the first ready is the picture, also at zero and paused',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: Duration.zero,
      );
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
      await report(tester, engine, paused: true, position: Duration.zero);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'the place a seek goes to is no picture',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      // Seekable while it still opens, or the seek would do nothing.
      await report(
        tester,
        engine,
        state: PlaybackState.opening,
        position: Duration.zero,
      );
      final playback = playerHooks(tester).debugPlayback;
      await playback.seekTo(const Duration(minutes: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(playback.value.position, const Duration(minutes: 10));
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
    },
  );

  testWidgets(
    'a failure moves on to the next source, at the same place',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      engine.fail(FailureKind.network, httpStatus: 503);
      await settle(tester);
      expect(opens(engine), hasLength(1), reason: 'it is asked once more');
      await waitGone(tester);
      expect(opens(engine), ['$_a@0', '$_b@120000']);
      expect(
        (engine.lastSource! as RemoteSource).mediaType,
        MediaType.hls,
        reason: 'the second source is a playlist',
      );
    },
  );

  testWidgets(
    'a failure the engine is getting over by itself changes nothing',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      engine.fail(FailureKind.network, recoverable: true);
      await settle(tester);
      expect(opens(engine), hasLength(1));
      expect(engine.calls, isNot(contains('stop')));
    },
  );

  group('a file that breaks off', () {
    PlayerFailure? why(WidgetTester tester) =>
        playerHooks(tester).debugSession.viewState.value.startup.failures[0];

    testWidgets(
      'in the middle of the film is said to have ended too early',
      variant: texturePlatform,
      (tester) async {
        await play(tester, sources: _one, check: answeringCheck);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(why(tester), const EndedEarlyFailure('source'));
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(
          find.text(
            l10n.playerNoSourcesPlayableWithReason(
              1,
              l10n.playerReasonStreamEndedEarly,
            ),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'before its first picture is only a file that will not play',
      variant: texturePlatform,
      (tester) async {
        await open(tester, sources: _one, check: answeringCheck);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(why(tester), const EngineErrorFailure.ofThePort('source'));
      },
    );
  });

  testWidgets(
    'a link of a kind the engine does not play is said to be that, with no '
    'question to its server',
    variant: texturePlatform,
    (tester) async {
      var checks = 0;
      await open(
        tester,
        sources: const [StreamResult(url: 'rtmp://a.test/live', source: 'A')],
        check: (stream) {
          checks++;
          return goneCheck(stream);
        },
      );
      engine.fail(FailureKind.unsupported);
      await settle(tester);
      expect(checks, 0);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        find.text(
          l10n.playerNoSourcesPlayableWithReason(
            1,
            l10n.playerReasonUnsupported,
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a film too tall for the device brings its controls with its first picture, '
    'which a lighter one is',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        sources: const [
          StreamResult(url: 'https://a.test/film.m3u8', source: 'A'),
        ],
      );
      engine.setTracks([
        for (final height in const [2160, 1080])
          TrackInfo(
            ref: TrackRef(TrackType.video, 'v$height'),
            label: '${height}p',
            width: height * 16 ~/ 9,
            height: height,
          ),
      ]);
      await settle(tester);
      engine.fail(FailureKind.decoder);
      await settle(tester);
      expect(opens(engine), hasLength(2));
      playerHooks(tester).debugChrome.dismiss();
      await firstFrame(tester, engine);
      expect(chromeShown(tester), isTrue);
    },
  );

  testWidgets(
    'a film that nothing on the device can decode is said to be that',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        sources: const [
          StreamResult(url: 'https://a.test/old.avi', source: 'A'),
        ],
        check: answeringCheck,
      );
      engine.fail(FailureKind.decoder);
      await settle(tester);
      expect(
        opens(engine),
        hasLength(1),
        reason: 'the engine has tried its other decoders by itself',
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        find.text(
          l10n.playerNoSourcesPlayableWithReason(
            1,
            l10n.playerReasonUndecodable,
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a source that fails before the engine has answered the open is left at '
    'once',
    variant: texturePlatform,
    (tester) async {
      final answer = Completer<void>();
      engine.onOpen = () {
        engine
          ..onOpen = null
          ..fail(FailureKind.source);
        return answer.future;
      };
      await open(tester);
      expect(opens(engine), ['$_a@0', '$_b@0']);

      await firstFrame(tester, engine);
      answer.complete();
      await settle(tester);
      expect(opens(engine), hasLength(2));
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
    },
  );

  testWidgets(
    'the last source, failed before the engine has answered its open, leaves '
    'Retry on the screen when the answer comes',
    variant: texturePlatform,
    (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final answer = Completer<void>();
      engine.onOpen = () {
        engine
          ..onOpen = null
          ..fail(FailureKind.source);
        return answer.future;
      };
      await open(tester, sources: _one);
      await settle(tester);
      expect(find.text(l10n.playerStartupTryAgain), findsOneWidget);

      answer.complete();
      await settle(tester);
      expect(find.text(l10n.playerStartupTryAgain), findsOneWidget);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'of two sources picked in a row only the last is opened',
    variant: texturePlatform,
    (tester) async {
      final setUp = Completer<void>();
      engine.onConfigure = () {
        engine.onConfigure = null;
        return setUp.future;
      };
      await open(tester);
      expect(opens(engine), isEmpty);
      playerHooks(tester).debugPickSource(1);
      await settle(tester);
      setUp.complete();
      await settle(tester);
      expect(opens(engine), ['$_b@0']);
    },
  );

  testWidgets(
    'what happens to the last source while the next is made ready is not the '
    "next one's",
    variant: texturePlatform,
    (tester) async {
      for (final happens in [
        () => engine.fail(FailureKind.network),
        () => engine.end(),
      ]) {
        engine = FakePlayerEngine();
        await play(tester);
        final setUp = Completer<void>();
        engine.onConfigure = () => setUp.future;
        playerHooks(tester).debugPickSource(1);
        await settle(tester);
        happens();
        await settle(tester);
        setUp.complete();
        await settle(tester);
        expect(opens(engine), ['$_a@0', '$_b@120000']);
        expect(find.byKey(PlayerKeys.endedCard), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  group('a server that never answers', () {
    for (final (name, pause) in const [
      ('is given up on', false),
      ('is given up on, also when the viewer paused meanwhile', true),
    ]) {
      testWidgets(name, variant: texturePlatform, (tester) async {
        await open(tester);
        if (pause) await playerHooks(tester).debugPlayback.pause();
        await tester.pump(kFirstFrameDeadline - const Duration(seconds: 3));
        expect(opens(engine), ['$_a@0']);
        await tester.pump(const Duration(seconds: 4));
        await settle(tester);
        expect(opens(engine), ['$_a@0', '$_b@0${pause ? ':paused' : ''}']);
      });
    }

    testWidgets(
      'is given up on after a paused film has moved to it',
      variant: texturePlatform,
      (tester) async {
        await play(tester, sources: _three);
        await report(tester, engine, paused: true, position: _at);
        engine.fail(FailureKind.network);
        await settle(tester);
        await waitGone(tester);
        expect(opens(engine).last, '$_b@120000:paused');
        await tester.pump(kFirstFrameDeadline + const Duration(seconds: 1));
        await settle(tester);
        expect(opens(engine).last, '$_c@120000:paused');
      },
    );

    testWidgets(
      'is waited for while its buffer fills, for a minute',
      variant: texturePlatform,
      (tester) async {
        await open(tester);
        Future<void> fill({required int from, required int to}) async {
          for (var s = from; s < to; s += 5) {
            await report(
              tester,
              engine,
              state: PlaybackState.opening,
              position: Duration.zero,
              buffered: Duration(milliseconds: 100 * s),
            );
            await tester.pump(const Duration(seconds: 5));
          }
        }

        await fill(from: 0, to: 55);
        expect(opens(engine), hasLength(1));
        await fill(from: 55, to: 65);
        await settle(tester);
        expect(opens(engine), ['$_a@0', '$_b@0']);
      },
    );
  });

  testWidgets(
    'a film that stands still is given up on, and later while data arrives',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await stand(tester, kStallRecoverAfter.inSeconds + 10, sending: true);
      expect(opens(engine), hasLength(1), reason: 'data still arrives');
      await stand(tester, 8);
      await settle(tester);
      expect(opens(engine), ['$_a@0', '$_b@120000']);
      expect(
        engine.calls.where((call) => call == 'play' || call.contains('seek')),
        isEmpty,
        reason: 'an engine that tries again by itself needs no nudge',
      );
    },
  );

  testWidgets(
    'a seek has 40 s for its refill before the film counts as standing still',
    variant: texturePlatform,
    (tester) async {
      const there = Duration(minutes: 30);
      var checks = 0;
      await play(
        tester,
        check: (stream) {
          checks++;
          return goneCheck(stream);
        },
      );
      checks = 0;
      await playerHooks(tester).debugPlayback.seekTo(there);

      await stand(tester, 30, position: there);
      expect(checks, 0);
      expect(opens(engine), hasLength(1));

      await stand(tester, 15, position: there);
      await settle(tester);
      expect(checks, isPositive);
      expect(opens(engine), ['$_a@0', '$_b@${there.inMilliseconds}']);
    },
  );

  testWidgets(
    'a film that stands still and then fails has failed once',
    variant: texturePlatform,
    (tester) async {
      final answer = Completer<CheckResult>();
      var checks = 0;
      await play(
        tester,
        sources: _one,
        check: (_) {
          checks++;
          return answer.future;
        },
      );
      checks = 0;
      await stand(tester, kStallRecoverAfter.inSeconds + 3);
      expect(checks, 1, reason: 'the server is asked');

      engine.fail(FailureKind.network);
      await settle(tester);
      answer.complete(await answeringCheck(_one.single));
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(
        QoeLog.latest!.events.where(
          (e) => e.kind == QoeEventKind.error && e.fields['sign'] != null,
        ),
        hasLength(1),
      );
      expect(opens(engine), ['$_a@0', '$_a@120000']);
    },
  );

  testWidgets(
    'a failed source is not opened again while recovery waits: the bars stay, '
    'over its last picture where the engine keeps that',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: _one, check: busyCheck);
      engine.fail(FailureKind.network, httpStatus: 503);
      await settle(tester);
      expect(opens(engine), hasLength(1));
      expect(told(engine), isNot(contains('stop')));
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
    },
  );

  testWidgets(
    'an engine that keeps no picture lets a failed source go meanwhile',
    variant: texturePlatform,
    (tester) async {
      engine.changeCapabilities(
        engine.capabilities.copyWith(keepsPicture: false),
      );
      await play(tester, sources: _one, check: busyCheck);
      engine.fail(FailureKind.network, httpStatus: 503);
      await settle(tester);
      expect(opens(engine), hasLength(1));
      expect(told(engine).last, 'stop');
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
    },
  );

  testWidgets(
    'once every source has failed the engine is let go',
    variant: texturePlatform,
    (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await open(tester, sources: _one);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(find.text(l10n.playerStartupTryAgain), findsOneWidget);
      expect(told(engine).last, 'stop');
    },
  );

  group('the only source, refused before its first picture,', () {
    /// Its server refuses a part of it, and [seconds] go by.
    Future<void> refuse(WidgetTester tester, {required int seconds}) async {
      engine.fail(FailureKind.network, httpStatus: 503);
      await tester.pump(Duration(seconds: seconds));
      await settle(tester);
    }

    testWidgets(
      'is opened again behind the start-up view, and plays',
      variant: texturePlatform,
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        await open(tester, sources: _one, check: answeringCheck);
        await refuse(tester, seconds: 0);
        expect(opens(engine), hasLength(1));
        expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
        expect(find.text(l10n.playerStartupTryAgain), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        expect(opens(engine), ['$_a@0', '$_a@0']);

        await firstFrame(tester, engine);
        expect(find.byKey(PlayerKeys.startupView), findsNothing);
        await tester.pump(const Duration(seconds: 10));
        expect(opens(engine), hasLength(2));
      },
    );

    testWidgets(
      'is given up on after the second time, and Retry begins anew',
      variant: texturePlatform,
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        final retry = find.text(l10n.playerStartupTryAgain);
        await open(tester, sources: _one, check: answeringCheck);
        await refuse(tester, seconds: 1);
        expect(opens(engine), hasLength(2));
        await refuse(tester, seconds: 1);
        expect(opens(engine), hasLength(2), reason: 'it waits longer now');
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        expect(opens(engine), hasLength(3));
        await refuse(tester, seconds: 0);
        expect(retry, findsOneWidget);

        await tester.tap(retry);
        await settle(tester);
        expect(opens(engine), hasLength(4));
        await refuse(tester, seconds: 1);
        expect(opens(engine), hasLength(5));
        expect(retry, findsNothing);
      },
    );
  });

  for (final (how, happens) in [
    (
      'that is broken',
      (WidgetTester _) async => engine.fail(FailureKind.decoder),
    ),
    (
      'that stands still and is gone',
      (WidgetTester tester) async {
        for (var s = 0; s < 40; s++) {
          await report(
            tester,
            engine,
            state: PlaybackState.buffering,
            position: _at,
            buffered: _at,
          );
          await tester.pump(const Duration(seconds: 1));
        }
      },
    ),
  ]) {
    testWidgets(
      "Retry after a film $how brings the viewer's subtitle back",
      variant: texturePlatform,
      (tester) async {
        List<TrackInfo> tracks({required bool french}) => [
          TrackInfo(
            ref: const TrackRef(TrackType.text, 't7'),
            label: 'French',
            language: 'fr',
            selected: french,
          ),
          const TrackInfo(
            ref: TrackRef(TrackType.audio, 'a1'),
            label: 'English',
            language: 'en',
            selected: true,
          ),
        ];
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        await play(tester, sources: _one);
        engine.setTracks(tracks(french: true));
        await settle(tester);
        await happens(tester);
        await settle(tester);

        await tester.tap(find.text(l10n.playerStartupTryAgain));
        await settle(tester);
        expect(opens(engine), hasLength(2));
        engine.calls.clear();
        await firstFrame(tester, engine);
        engine.setTracks(tracks(french: false));
        await settle(tester);
        await report(tester, engine, position: _at);
        await settle(tester);
        expect(engine.calls, contains('track:text:t7'));
      },
    );
  }

  testWidgets(
    'a subtitle picked while the next source is got ready goes on there',
    variant: texturePlatform,
    (tester) async {
      TrackInfo text(String id, String name, String language) => TrackInfo(
        ref: TrackRef(TrackType.text, id),
        label: name,
        language: language,
      );
      await play(tester);
      final session = playerHooks(tester).debugSession;
      final spanish = text('t2', 'Spanish', 'es');
      engine.setTracks([text('t1', 'French', 'fr'), spanish]);
      await settle(tester);
      final ready = Completer<void>();
      engine
        ..onConfigure = (() => ready.future)
        ..fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), hasLength(1));
      // The panel still lists what was open.
      await session.trackActions.selectSubtitle(spanish);
      ready.complete();
      await settle(tester);
      expect(opens(engine), hasLength(2));
      engine.calls.clear();
      await firstFrame(tester, engine);
      engine.setTracks([
        const TrackInfo(
          ref: TrackRef(TrackType.audio, 'sound'),
          label: 'English',
          selected: true,
        ),
        text('u1', 'Spanish', 'es'),
        text('u2', 'French', 'fr'),
      ]);
      await settle(tester);
      expect(engine.calls.where((call) => call.startsWith('track:')), [
        'track:text:u1',
      ]);
    },
  );

  testWidgets(
    'a seek asked for before the picture is where the next source opens',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: Duration.zero,
      );
      await playerHooks(tester).debugPlayback
          .seekTo(const Duration(minutes: 10));
      await tester.pump(const Duration(seconds: 1));
      engine.fail(FailureKind.network);
      await settle(tester);
      expect(opens(engine), ['$_a@0', '$_b@600000']);
    },
  );

  testWidgets(
    'a stream only the engine knows to be live opens again at its edge',
    variant: texturePlatform,
    (tester) async {
      await open(tester, sources: _one, check: answeringCheck);
      for (var s = 0; s < 3; s++) {
        await report(
          tester,
          engine,
          position: Duration(seconds: 1100 + s),
          window: (const Duration(seconds: 1000), Duration(seconds: 1120 + s)),
        );
      }
      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine), ['$_a@0', '$_a@default']);
    },
  );

  testWidgets(
    'a film stays paused past a source that never reaches the engine',
    variant: texturePlatform,
    (tester) async {
      await play(
        tester,
        sources: const [
          ..._one,
          StreamResult(url: 'https://[x/film.mp4', source: 'B 720p'),
          StreamResult(url: 'https://c.test/film.mp4', source: 'C 480p'),
        ],
      );
      await report(tester, engine, paused: true, position: _at);
      engine.fail(FailureKind.network);
      await settle(tester);
      await waitGone(tester);
      expect(opens(engine), ['$_a@0', '$_c@120000:paused']);
    },
  );

  for (final (name, before, meanwhile) in const [
    ('nobody paused, and letting the source go is no pause', false, false),
    ('it was paused when it failed', true, false),
    ('the viewer paused while recovery waited', false, true),
  ]) {
    final paused = before || meanwhile;
    testWidgets(
      'recovery opens it again ${paused ? 'paused' : 'and plays'}: $name',
      variant: texturePlatform,
      (tester) async {
        CheckResult? answer = noAnswer;
        await play(
          tester,
          sources: _one,
          check: (stream) async => answer ?? await answeringCheck(stream),
        );
        if (before) await report(tester, engine, paused: true, position: _at);
        engine.fail(FailureKind.network);
        await settle(tester);
        if (meanwhile) await playerHooks(tester).debugPlayback.pause();
        answer = null;
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(opens(engine), [
          '$_a@0',
          '$_a@120000${paused ? ':paused' : ''}',
        ]);
      },
    );
  }

  for (final (how, press) in <(String, Future<void> Function(WidgetTester))>[
    ("the player's Play", (tester) async => _controllerOf(tester).play()),
    (
      'the one button for both, after a pause',
      (tester) async {
        await playerHooks(tester).debugPlayback.pause();
        _controllerOf(tester).togglePlay();
      },
    ),
    (
      "the small window's Play",
      (tester) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        pipChannel.name,
        pipChannel.codec.encodeMethodCall(const MethodCall('play')),
        null,
      ),
    ),
    (
      "Play in the system's controls, which the engine hands on",
      (tester) async => engine.send(const RemoteCommand(RemoteAction.play)),
    ),
  ]) {
    testWidgets(
      'Play while recovery waits opens the source again where it was, and '
      'ends the wait: $how',
      variant: texturePlatform,
      (tester) async {
        var checks = 0;
        await play(
          tester,
          sources: _one,
          check: (_) async {
            checks++;
            return noAnswer;
          },
        );
        engine.fail(FailureKind.network);
        await settle(tester);
        expect(opens(engine), hasLength(1));

        await press(tester);
        await settle(tester);
        expect(opens(engine), ['$_a@0', '$_a@120000']);
        final events = QoeLog.latest!.events;
        expect(
          events.lastWhere((e) => e.kind == QoeEventKind.open).fields['reason'],
          'play',
        );
        expect(
          events.where((e) => e.kind == QoeEventKind.waitEnd),
          hasLength(1),
        );

        // What the wait had planned doesn't happen any more.
        final asked = checks;
        await firstFrame(tester, engine);
        await report(tester, engine, position: _at);
        await playFor(tester, const Duration(minutes: 2));
        expect(opens(engine), hasLength(2));
        expect(checks, asked);
      },
    );
  }

  testWidgets(
    'Play tries again at once, too, after a reopen that has shown nothing',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: _one, check: (_) async => noAnswer);
      engine.fail(FailureKind.network);
      await settle(tester);
      _controllerOf(tester).play();
      await settle(tester);
      expect(opens(engine), ['$_a@0', '$_a@120000']);

      engine.fail(FailureKind.network);
      await settle(tester);
      expect(opens(engine), hasLength(2), reason: 'it waits');
      _controllerOf(tester).play();
      await settle(tester);
      expect(opens(engine), hasLength(3));
      expect(opens(engine).last, '$_a@120000');
    },
  );

  testWidgets(
    'the display stays on while a playing film waits for data, and sleeps '
    'once it is paused',
    variant: texturePlatform,
    (tester) async {
      final wakelock = FakeWakelock.install();
      await play(tester);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: _at,
      );
      await tester.pump(const Duration(seconds: 5));
      expect(wakelock.held, isTrue);
      await report(tester, engine, paused: true, position: _at);
      expect(wakelock.held, isFalse);
    },
  );

  testWidgets(
    'the display stays asleep when a paused film fails',
    variant: texturePlatform,
    (tester) async {
      final wakelock = FakeWakelock.install();
      await play(tester, sources: _one, check: (_) async => noAnswer);
      await report(tester, engine, paused: true, position: _at);
      expect(wakelock.held, isFalse);
      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(seconds: 30));
      expect(wakelock.held, isFalse);
    },
  );

  testWidgets(
    'an episode still on its way is not opened once the next one is asked for',
    variant: texturePlatform,
    (tester) async {
      final [first, second] = [
        for (final number in [1, 2])
          Episode(
            name: 'Episode $number',
            url: 'https://site.test/show/$number.mp4',
            season: 1,
            episode: number,
          ),
      ];
      final configured = Completer<void>();
      engine.onConfigure = () => configured.future;
      late GatedDownloads downloads;
      await pumpPlayerOn(
        tester,
        engine,
        item: MultimediaItem(
          title: 'Show',
          url: 'https://site.test/show',
          posterUrl: '',
          provider: 'Remote',
          contentType: MultimediaContentType.series,
          episodes: [first, second],
        ),
        episode: first,
        videoUrl: first.url,
        overrides: [
          downloadServiceProvider.overrideWith(
            (ref) => downloads = GatedDownloads(ref),
          ),
        ],
      );
      await settle(tester);
      expect(told(engine), contains('configure:auto'));

      playerHooks(tester).debugSession.next();
      await settle(tester);
      configured.complete();
      await settle(tester);
      expect(opens(engine), isEmpty, reason: 'its list is gone');
      downloads.gate.complete();
      await settle(tester);
      expect(opens(engine), hasLength(1));
      expect(opens(engine).single, startsWith('open:${second.url}'));
    },
  );

  testWidgets(
    'the remote pauses and seeks through the port',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      // The bars are up after the first picture; once they hide, Right seeks.
      await tester.pump(const Duration(seconds: 4));
      engine.calls.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(seconds: 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
      await tester.pump(const Duration(seconds: 1));
      expect(told(engine), ['seek:130000', 'pause']);
    },
  );
}
