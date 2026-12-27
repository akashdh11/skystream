/// The app leaves the screen and comes back. An engine of the port pauses and
/// plays on by itself then, so the app leaves what plays alone. What is the
/// app's: a film the viewer paused, and a source that fails meanwhile.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/engine_choices.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _sources = <StreamResult>[
  StreamResult(url: 'https://a.test/show/master.m3u8', source: 'A'),
];
const _two = <StreamResult>[
  ..._sources,
  StreamResult(url: 'https://b.test/show/master.m3u8', source: 'B'),
];
const _a = 'open:https://a.test/show/master.m3u8';
const _b = 'open:https://b.test/show/master.m3u8';
const _at = Duration(minutes: 2);

void main() {
  late FakePlayerEngine engine;
  late FakeWakelock wakelock;
  late int checks;

  /// Whether the servers answer recovery's checks.
  late bool serverIsUp;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    wakelock = FakeWakelock.install();
    checks = 0;
  });
  tearDown(removeEngineMocks);

  /// The film plays at [_at], and [behindApps] too if the viewer wants it.
  Future<void> play(
    WidgetTester tester, {
    bool behindApps = false,
    List<StreamResult> sources = _sources,
    bool isUp = true,
  }) async {
    serverIsUp = isUp;
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      preloadedStreams: sources,
      overrides: [
        sourceCheckProvider.overrideWithValue((stream) {
          checks++;
          return serverIsUp ? answeringCheck(stream) : Future.value(noAnswer);
        }),
        if (behindApps)
          engineChoicesProvider.overrideWithValue(
            const EngineChoices(backgroundAudio: true),
          ),
      ],
    );
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
    engine.calls.clear();
  }

  void appIs(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);

  /// The app goes, and it is paused: by the engine itself, on a phone or a TV.
  Future<void> leave(WidgetTester tester) async {
    appIs(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await tester.pump();
    await report(tester, engine, paused: true, position: _at);
  }

  Future<void> comeBack(WidgetTester tester) async {
    appIs(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await settle(tester);
  }

  /// What the engine was told of the film itself.
  Iterable<String> orders() => told(engine).where(
    (call) =>
        call == 'play' ||
        call == 'pause' ||
        call == 'stop' ||
        call.startsWith('open:') ||
        call.startsWith('seek:'),
  );

  testWidgets(
    "what played is the engine's to play on, however long the app was away",
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.iOS,
    }),
    (tester) async {
      await play(tester);
      await leave(tester);
      expect(wakelock.held, isFalse);
      await tester.pump(const Duration(minutes: 5));
      await comeBack(tester);
      await report(tester, engine, position: _at);
      await settle(tester);

      expect(orders(), isEmpty);
      expect(checks, 0);
      expect(wakelock.held, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a film that came back paused and never starts after Play is given up on',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await report(tester, engine, paused: true, position: _at);
      await leave(tester);
      await tester.pump(const Duration(minutes: 2));
      await comeBack(tester);
      expect(opens(engine), isEmpty);

      await playerHooks(tester).debugPlayback.play();
      // It says that it loads, and no data ever comes.
      for (var s = 0; s < 40 && opens(engine).isEmpty; s++) {
        await report(
          tester,
          engine,
          state: PlaybackState.buffering,
          position: _at,
          buffered: _at,
        );
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      expect(opens(engine), ['$_a@120000']);
    },
  );

  testWidgets(
    'a film the viewer paused stays paused, and the display may sleep',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await playerHooks(tester).debugPlayback.pause();
      await settle(tester);
      expect(wakelock.held, isFalse);
      engine.calls.clear();

      await leave(tester);
      await tester.pump(const Duration(minutes: 5));
      await comeBack(tester);
      await tester.pump(const Duration(minutes: 1));

      expect(orders(), isEmpty);
      expect(checks, 0);
      expect(playerHooks(tester).debugPlayback.value.paused, isTrue);
      expect(wakelock.held, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  /// The source fails while the app is away, and the app comes back to it.
  Future<void> failAwayAndComeBack(WidgetTester tester) async {
    engine.fail(FailureKind.network);
    await settle(tester);
    await tester.pump(const Duration(minutes: 5));
    expect(opens(engine), isEmpty);
    expect(checks, 0);

    await comeBack(tester);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(checks, 1);
  }

  /// The source fails with the app on the screen, and its server answers.
  Future<void> failOnScreen(WidgetTester tester) async {
    engine.fail(FailureKind.network);
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(checks, 1);
  }

  for (final (what, paused) in const [
    ('it played, and plays on', false),
    ('the viewer had paused it, and it stays paused', true),
  ]) {
    testWidgets(
      'a source that fails meanwhile is left alone until the app is back: $what',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await play(tester);
        if (paused) await playerHooks(tester).debugPlayback.pause();
        await settle(tester);
        await leave(tester);
        await failAwayAndComeBack(tester);
        expect(opens(engine), ['$_a@120000${paused ? ':paused' : ''}']);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final paused in [false, true]) {
    testWidgets(
      'under the notification shade the film ${paused ? 'was paused' : 'ran on'}'
      ', and does so again when its source fails once the app is gone',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await play(tester);
        appIs(tester, const [AppLifecycleState.inactive]);
        await tester.pump(const Duration(seconds: 3));
        await report(tester, engine, paused: paused, position: _at);
        await tester.pump(const Duration(seconds: 5));

        appIs(tester, const [
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        await tester.pump();
        await report(tester, engine, paused: true, position: _at);
        await failAwayAndComeBack(tester);
        expect(opens(engine), ['$_a@120000${paused ? ':paused' : ''}']);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  group('playing behind other apps, a film', () {
    final phone = TargetPlatformVariant.only(TargetPlatform.android);

    /// The film goes on behind another app, for 5 s so far.
    Future<void> hear(
      WidgetTester tester, {
      List<StreamResult> sources = _sources,
      bool isUp = true,
    }) async {
      await play(tester, behindApps: true, sources: sources, isUp: isUp);
      appIs(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      await tester.pump(const Duration(seconds: 5));
      await report(tester, engine, position: _at);
    }

    testWidgets('whose source fails is opened again at once', variant: phone, (
      tester,
    ) async {
      await hear(tester);
      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(checks, 1);
      // A stop in between would end what plays behind other apps.
      expect(orders(), ['$_a@120000']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'paused and played on from the notification while its source is away '
      'opens again, and is looked after like before',
      variant: phone,
      (tester) async {
        await hear(tester, isUp: false);
        engine.fail(FailureKind.network);
        await settle(tester);
        await tester.pump(const Duration(seconds: 3));
        expect(opens(engine), isEmpty);

        await report(
          tester,
          engine,
          state: PlaybackState.failed,
          paused: true,
          position: _at,
        );
        await tester.pump(const Duration(seconds: 3));
        final before = checks;
        await tester.pump(const Duration(minutes: 1));
        expect(checks, before, reason: 'nobody waits for a paused film');

        await report(
          tester,
          engine,
          state: PlaybackState.failed,
          position: _at,
        );
        engine.send(const RemoteCommand(RemoteAction.play, handled: true));
        await settle(tester);
        expect(orders(), ['$_a@120000']);

        engine.fail(FailureKind.network);
        await settle(tester);
        serverIsUp = true;
        await tester.pump(const Duration(seconds: 12));
        await settle(tester);
        expect(orders(), ['$_a@120000', '$_a@120000']);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'goes on with its next source, and gives up on one that never starts',
      variant: phone,
      (tester) async {
        await hear(
          tester,
          sources: const [
            ..._two,
            StreamResult(url: 'https://c.test/show/master.m3u8', source: 'C'),
          ],
        );
        engine.fail(FailureKind.unsupported);
        await settle(tester);
        expect(opens(engine), ['$_b@120000']);
        await tester.pump(const Duration(seconds: 70));
        await settle(tester);
        expect(opens(engine), hasLength(greaterThan(1)));
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'that was paused from the notification is left alone until the return, '
      'and stays paused',
      variant: phone,
      (tester) async {
        await hear(tester);
        await report(tester, engine, paused: true, position: _at);
        await failAwayAndComeBack(tester);
        expect(opens(engine), ['$_a@120000:paused']);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'played again from the notification is looked after again',
      variant: phone,
      (tester) async {
        await hear(tester, sources: _two);
        await report(tester, engine, paused: true, position: _at);
        await report(tester, engine, position: _at);
        engine.fail(FailureKind.unsupported);
        await settle(tester);
        expect(opens(engine), ['$_b@120000']);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  group('while the engine has put the film down for want of a viewer', () {
    final phone = TargetPlatformVariant.only(TargetPlatform.android);

    /// Heard behind another app until its server went away, and the engine has
    /// given up on the film and on its listener since.
    Future<void> loseBoth(WidgetTester tester) async {
      await play(tester, behindApps: true, isUp: false);
      appIs(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      await tester.pump(const Duration(seconds: 5));
      await report(tester, engine, position: _at);
      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(seconds: 30));
      expect(checks, greaterThan(1), reason: 'somebody listens');
      engine.putDown();
      await settle(tester);
      engine.calls.clear();
      checks = 0;
    }

    testWidgets(
      'nobody asks for its source, and it plays on once the engine is back',
      variant: phone,
      (tester) async {
        await loseBoth(tester);
        await tester.pump(const Duration(minutes: 5));
        serverIsUp = true;
        // The app is on the screen a moment before the engine has seen it.
        await comeBack(tester);
        await tester.pump(const Duration(seconds: 5));
        expect(checks, 0);
        expect(orders(), isEmpty);

        engine.takeUp();
        await settle(tester);
        expect(checks, 1);
        expect(orders(), ['$_a@120000'], reason: 'nobody has paused it');
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      "Play in the system's controls is enough: the app is still away",
      variant: phone,
      (tester) async {
        await loseBoth(tester);
        serverIsUp = true;
        await tester.pump(const Duration(minutes: 5));
        expect(checks, 0);
        engine.takeUp();
        await settle(tester);
        expect(checks, 1);
        expect(orders(), ['$_a@120000']);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'what the viewer paused before stays paused after it',
      variant: phone,
      (tester) async {
        await play(tester, behindApps: true);
        await playerHooks(tester).debugPlayback.pause();
        await settle(tester);
        await leave(tester);
        await tester.pump(const Duration(seconds: 30));
        engine.putDown();
        await tester.pump(const Duration(minutes: 5));
        await comeBack(tester);
        engine.takeUp();
        await settle(tester);
        await failOnScreen(tester);
        expect(opens(engine), ['$_a@120000:paused']);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'a source that fails right after the return is looked after as any',
      variant: phone,
      (tester) async {
        await play(tester);
        appIs(tester, const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        await tester.pump(const Duration(seconds: 30));
        engine.putDown();
        await tester.pump(const Duration(minutes: 5));
        expect(checks, 0);
        await comeBack(tester);
        engine.takeUp();
        await failOnScreen(tester);
        expect(opens(engine), ['$_a@120000']);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  testWidgets(
    "in the engine's small window a film goes on with its next source, and "
    'once that window is closed nothing more is opened',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      await play(tester, sources: _two);
      appIs(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]);
      // It opens as the app goes, or a moment later.
      engine.send(const PipChanged(true));
      await tester.pump();
      appIs(tester, const [AppLifecycleState.paused]);
      await report(tester, engine, position: _at);
      engine.fail(FailureKind.unsupported);
      await settle(tester);
      expect(opens(engine), ['$_b@120000']);

      await report(tester, engine, position: _at);
      engine.send(const PipChanged(false));
      await tester.pump();
      await report(tester, engine, paused: true, position: _at);
      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(minutes: 1));
      expect(opens(engine), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    "in the engine's small window a source that never starts is given up, and "
    'the window outlives the wait',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      await play(tester, sources: _two);
      appIs(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]);
      engine.send(const PipChanged(true));
      await tester.pump();
      appIs(tester, const [AppLifecycleState.paused]);
      await report(tester, engine, position: _at);
      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(orders(), ['$_a@120000']);
      await tester.pump(const Duration(seconds: 70));
      await settle(tester);
      expect(opens(engine), hasLength(greaterThan(1)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'on a computer a film is heard in a minimised window too: its next source '
    'opens there',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: _two);
      appIs(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]);
      await report(tester, engine, position: _at);
      engine.fail(FailureKind.unsupported);
      await settle(tester);
      expect(opens(engine), ['$_b@120000']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'back in the app, a film that the viewer pauses there stays paused when its '
    'source fails',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      await play(tester);
      await leave(tester);
      await tester.pump(const Duration(seconds: 10));
      await comeBack(tester);
      await report(tester, engine, position: _at);
      await playerHooks(tester).debugPlayback.pause();
      await report(tester, engine, paused: true, position: _at);
      await settle(tester);

      engine.fail(FailureKind.network);
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine), ['$_a@120000:paused']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'on a computer no engine pauses by itself: what the media keys paused in a '
    'minimised window stays paused when its source fails',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await leave(tester);
      await failAwayAndComeBack(tester);
      expect(opens(engine), ['$_a@120000:paused']);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
