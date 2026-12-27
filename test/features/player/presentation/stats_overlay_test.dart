// The numbers over the film: when the engine is asked for them, where they
// stand, and what doesn't fit.
import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, skipGoldens;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/presentation/screen/stats_overlay.dart';

import '../../../support/app_golden.dart';
import '../../../support/builds.dart';

class _Stage {
  _Stage([EngineCapabilities capabilities = FakePlayerEngine.everything])
    : engine = FakePlayerEngine(capabilities: capabilities) {
    debugMonotonicMicros = 0;
    addTearDown(() => debugMonotonicMicros = null);
    // It hears the engine from now on.
    addTearDown(playback.dispose);
    says(frames: 0);
  }

  final FakePlayerEngine engine;
  late final PlaybackNotifier playback = PlaybackNotifier(engine);

  /// Whether the overlay is there.
  final ValueNotifier<bool> shown = ValueNotifier(true);

  /// The picture under it was pressed.
  int pressed = 0;

  void says({
    required int frames,
    int dropped = 0,
    Map<String, String> extra = const {'current-vo': 'gpu-next'},
  }) => engine.statsNow = PlaybackStats(
    route: 'mpv',
    videoDecoder: 'hevc',
    audioDecoder: 'eac3',
    hardwareVideo: true,
    videoBitrate: 8400000,
    audioBitrate: 640000,
    renderedFrames: frames,
    droppedFrames: dropped,
    bufferedBytes: 38 << 20,
    extra: extra,
  );

  /// The film plays, is [at] seconds in, and is loaded up to [buffered].
  void plays({int at = 0, int buffered = 42}) => engine.emit(
    PlayerSnapshot(
      state: PlaybackState.ready,
      clock: PlaybackClock(
        anchor: Duration(seconds: at),
        anchorMicros: at * Duration.microsecondsPerSecond,
        playing: true,
      ),
      duration: const Duration(minutes: 90),
      buffered: Duration(seconds: buffered),
      videoWidth: 1920,
      videoHeight: 1080,
    ),
  );

  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phoneLandscape,
    Locale? locale,
    double text = 1,
  }) async {
    plays();
    await tester.pump();
    await pumpAppScreen(
      tester,
      Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onTap: () => pressed++,
            child: const ColoredBox(color: Color(0xFF335566)),
          ),
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(text)),
              child: ValueListenableBuilder(
                valueListenable: shown,
                builder: (_, shown, _) => shown
                    ? StatsOverlay(device: preset.device, playback: playback)
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
      preset: preset,
      locale: locale,
    );
    await tester.pump();
  }

  /// A second goes by.
  Future<void> second(WidgetTester tester) async {
    debugMonotonicMicros = debugMonotonicMicros! + 1000000;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }
}

final Finder _overlay = find.byType(StatsOverlay);

void main() {
  testWidgets('it asks at once and then once a second, for as long as it is '
      'shown', (tester) async {
    final stage = _Stage();
    await stage.pump(tester);
    expect(stage.engine.statsAsked, 1);
    expect(find.text('hevc · hardware · 8.4\u00A0Mbit/s'), findsOneWidget);

    stage.says(frames: 24, dropped: 2);
    await stage.second(tester);
    expect(stage.engine.statsAsked, 2);
    expect(find.text('1920\u00A0×\u00A01080 · 24\u00A0fps'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    stage.shown.value = false;
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await stage.second(tester);
    }
    expect(stage.engine.statsAsked, 2);
  });

  testWidgets('it asks nothing while the app is not on the screen', (
    tester,
  ) async {
    final stage = _Stage();
    await stage.pump(tester);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await stage.second(tester);
    await stage.second(tester);
    expect(stage.engine.statsAsked, 1);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(stage.engine.statsAsked, 2);
    await stage.second(tester);
    expect(stage.engine.statsAsked, 3);
  });

  testWidgets('it waits for an answer before it asks again', (tester) async {
    final stage = _Stage();
    final answer = Completer<void>();
    stage.engine.onStats = () => answer.future;
    await stage.pump(tester);
    await stage.second(tester);
    await stage.second(tester);
    expect(stage.engine.statsAsked, 1);
    expect(find.text('Engine'), findsNothing, reason: 'nothing is known yet');
    answer.complete();
    // Heard with the first, drawn with the second.
    await tester.pump();
    await tester.pump();
    expect(find.text('Engine'), findsOneWidget);
    await stage.second(tester);
    expect(stage.engine.statsAsked, 2);
  });

  testWidgets('what was said last stays when the engine has no answer, and '
      'another try follows', (tester) async {
    final stage = _Stage();
    await stage.pump(tester);
    stage.engine.onStats = () => throw StateError('closing');
    await stage.second(tester);
    expect(find.text('mpv'), findsOneWidget);
    stage.engine.onStats = null;
    stage.says(frames: 48, dropped: 7);
    await stage.second(tester);
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('an engine without numbers isn’t asked, and there is nothing in '
      'the tree', (tester) async {
    final stage = _Stage(FakePlayerEngine.everything.copyWith(stats: false));
    await stage.pump(tester);
    await stage.second(tester);
    expect(stage.engine.statsAsked, 0);
    expect(
      find.descendant(of: _overlay, matching: find.byType(Text)),
      findsNothing,
    );
  });

  testWidgets('the same numbers build nothing', (tester) async {
    final stage = _Stage();
    await stage.pump(tester);
    stage.says(frames: 24);
    await stage.second(tester);
    // A second more is played, and one more is loaded.
    stage
      ..says(frames: 48)
      ..plays(at: 1, buffered: 43);
    final built = await builtBy(tester, () => stage.second(tester));
    expect(built, isEmpty);
  });

  testWidgets('it takes no touch', (tester) async {
    final stage = _Stage();
    await stage.pump(tester);
    await tester.tapAt(tester.getCenter(find.text('mpv')));
    expect(stage.pressed, 1);
  });

  testWidgets('what doesn’t fit is cut off below, over the seek bar', (
    tester,
  ) async {
    final stage = _Stage()
      ..says(frames: 0, extra: {for (var i = 0; i < 40; i++) 'line-$i': '$i'});
    await stage.pump(tester);
    final panel = tester.getRect(
      find.descendant(of: _overlay, matching: find.byType(DecoratedBox)).first,
    );
    final window = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(panel.top, greaterThan(40));
    expect(panel.bottom, lessThan(window.height - 40));
  });

  testWidgets('the numbers read left to right in Arabic, on the other side', (
    tester,
  ) async {
    final stage = _Stage();
    await stage.pump(tester, locale: const Locale('ar'));
    final window = tester.view.physicalSize / tester.view.devicePixelRatio;
    final said = find.text('eac3 · 640\u00A0kbit/s');
    expect(tester.getRect(said).center.dx, greaterThan(window.width / 2));
    expect(tester.widget<Text>(said).textDirection, TextDirection.ltr);
  });

  group('Pictures:', () {
    setUpAll(loadAppTestFonts);

    for (final (name, preset, locale, text) in [
      ('phone', FormFactorPreset.phoneLandscape, null, 1.0),
      ('phone_upright', FormFactorPreset.phonePortrait, null, 1.3),
      ('tv', FormFactorPreset.tv, null, 1.0),
      ('desktop_kn', FormFactorPreset.desktop, const Locale('kn'), 1.0),
      ('phone_ar', FormFactorPreset.phoneLandscape, const Locale('ar'), 1.0),
    ]) {
      testWidgets('golden: $name', skip: skipGoldens, (tester) async {
        final stage = _Stage();
        await stage.pump(tester, preset: preset, locale: locale, text: text);
        stage.says(frames: 24, dropped: 2);
        await stage.second(tester);
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/player_stats_$name.png'),
        );
      });
    }
  });
}
