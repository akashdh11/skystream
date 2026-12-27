/// A viewer who leaves the app while a film plays takes it along in the small
/// window. The system opens that by itself and has to know beforehand, so it is
/// told with every change whether there is such a film.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _sources = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
];
const _at = Duration(minutes: 2);

final _android = TargetPlatformVariant.only(TargetPlatform.android);

void main() {
  late FakePlayerEngine engine;

  /// What Android was told, each time: whether the film goes on when left.
  late List<Object?> told;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    told = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pipChannel, (call) async {
          if (call.method == 'setPipState') {
            told.add((call.arguments as Map<Object?, Object?>)['whenLeft']);
          }
          return null;
        });
  });
  tearDown(removeEngineMocks);

  Future<void> open(
    WidgetTester tester, {
    bool isTv = false,
    DeviceProfile? profile,
    PlayerSettings settings = const PlayerSettings(),
  }) => pumpPlayerOn(
    tester,
    engine,
    isTv: isTv,
    profile: profile,
    preloadedStreams: _sources,
    settings: settings,
  );

  /// The film plays, on an engine that leaves the small window to the app.
  Future<void> play(
    WidgetTester tester, {
    bool isTv = false,
    PlayerSettings settings = const PlayerSettings(),
  }) async {
    engine.changeCapabilities(engine.capabilities.copyWith(pip: false));
    await open(tester, isTv: isTv, settings: settings);
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
  }

  testWidgets(
    'a film that plays goes on in the small window, from its first picture to '
    'its end',
    variant: _android,
    (tester) async {
      engine.changeCapabilities(engine.capabilities.copyWith(pip: false));
      await open(tester);
      await settle(tester);
      expect(told, isNot(contains(true)), reason: 'it still opens');

      await firstFrame(tester, engine);
      expect(told.last, isTrue);
      // It waits for data, and still plays as far as the viewer is concerned.
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: _at,
      );
      expect(told.last, isTrue);

      await report(tester, engine, paused: true, position: _at);
      expect(told.last, isFalse);
      await report(tester, engine, position: _at);
      expect(told.last, isTrue);

      engine.end();
      await settle(tester);
      expect(told.last, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'not under a page that stands over it, nor once the viewer has left it',
    variant: _android,
    (tester) async {
      await play(tester);
      final session = playerHooks(tester).debugSession;
      session.onCovered(covered: true);
      await settle(tester);
      expect(told.last, isFalse);
      session.onCovered(covered: false);
      await settle(tester);
      expect(told.last, isTrue);

      // From Back on, while the page still leaves.
      session.handBack();
      await tester.pump();
      expect(told.last, isFalse);
      await report(tester, engine, position: _at * 2);
      expect(told.last, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'not where the viewer has switched the small window off',
    variant: _android,
    (tester) async {
      await play(tester, settings: const PlayerSettings(showPip: false));
      expect(told, isNot(contains(true)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('not on a television', variant: _android, (tester) async {
    await play(tester, isTv: true);
    expect(told, isNot(contains(true)));
    await tester.pumpWidget(const SizedBox());
  });

  group('an engine with a small window of its own is told itself', () {
    List<String> auto() => [
      for (final call in engine.calls)
        if (call.startsWith('auto-pip:')) call,
    ];

    testWidgets(
      'on a phone',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        await open(tester);
        await firstFrame(tester, engine);
        await report(tester, engine, position: _at);
        expect(auto(), ['auto-pip:true']);
        await report(tester, engine, paused: true, position: _at);
        expect(auto(), ['auto-pip:true', 'auto-pip:false']);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'once it has one: its next film can play on another route',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        final all = engine.capabilities;
        engine.changeCapabilities(all.copyWith(pip: false));
        await open(tester);
        await firstFrame(tester, engine);
        await report(tester, engine, position: _at);
        expect(auto(), isEmpty);
        engine.changeCapabilities(all);
        await settle(tester);
        expect(auto(), ['auto-pip:true']);

        // Paused while it has none, and told so when it has one again.
        engine.changeCapabilities(all.copyWith(pip: false));
        await report(tester, engine, paused: true, position: _at);
        expect(auto(), ['auto-pip:true']);
        engine.changeCapabilities(all);
        await settle(tester);
        expect(auto(), ['auto-pip:true', 'auto-pip:false']);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'and not on a computer, where another app in front changes nothing',
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      (tester) async {
        await open(tester, profile: const DeviceProfile(isDesktopOS: true));
        await firstFrame(tester, engine);
        await report(tester, engine, position: _at);
        expect(auto(), isEmpty);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
