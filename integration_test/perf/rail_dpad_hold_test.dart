// The D-pad held on the kit's 50-card rail, and a single press's time to show
// its focus, on a device. The driver, test_driver/perf_driver.dart, writes the
// hold's timeline summary (rail_hold.*) and the reported metrics to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout
// is Timeout.none, so each test passes its own, and a frame that never comes
// fails the test instead of stalling the run. Every press of the hold is read
// from the focus engine, and every repeat that revealed a card must have
// jumped (holdReadingPresses, expectRepeatsJumped; Ruling 3F-23; plan 3I, Task
// 3I-3). The hold records only the streams the timeline summary reads (Ruling
// F5), so that the whole hold fits in the trace. On Android that is all that
// keeps it whole: --endless-trace-buffer takes effect on macOS only, since
// MainActivity's FlutterFragment never applies the engine flags flutter_tools
// sends in the launch intent (tool/perf/README.md, "The suites").
//
// It runs only through `flutter drive`, with the flags below. The 1J plan says
// why for each, in Global Constraints, "How the suites run"
// (docs/superpowers/redesign/phase-1/1j-performance-harness.md). On Android,
// --keep-app-running keeps the drive from uninstalling, as it ends, an app id
// it worked out before the build: on a fresh tree, the production app's. The
// force-stop then stops the app it leaves running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/rail_dpad_hold_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/rail_dpad_hold_test.dart -d macos
// ```

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusPressStats, FocusStop, NfRail;

import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/kit_rail_screen.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();
  late PosterServer posters;
  setUpAll(() async {
    posters = await PosterServer.start();
    await perfCacheManager.emptyCache();
  });
  tearDownAll(() => posters.close());

  testWidgets('perf runs measure with animations on', (tester) async {
    await tester.pumpWidget(
      KitRailPerfScreen(
        posterBaseUrl: posters.baseUrl,
        cacheManager: perfCacheManager,
      ),
    );
    expectAnimationsOn(tester, find.byType(NfRail));
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('holding Right on a 50-card rail jumps on every repeat', (
    tester,
  ) async {
    await tester.pumpWidget(
      KitRailPerfScreen(
        posterBaseUrl: posters.baseUrl,
        cacheManager: perfCacheManager,
      ),
    );
    // The rail's focus engine, found before the trace, so that no read of a
    // press walks the tree inside it.
    final engine = FocusEngine.of(tester.element(find.byType(NfRail)));
    await waitForIdle(binding);
    final recorder = FrameRecorder()..start();
    late final List<FocusPressStats> presses;
    await binding.traceAction(
      () async => presses = await holdReadingPresses(
        tester,
        'R',
        repeats: 42,
        initialDelay: const Duration(milliseconds: 400),
        wait: realDelay,
        lastPress: () => engine.debugLastPress,
      ),
      streams: const ['Dart', 'Embedder', 'GC'],
      reportKey: 'rail_hold_timeline',
    );
    final frames = await recorder.stop();
    expect(
      FocusStop.idOf(FocusManager.instance.primaryFocus),
      'perf-rail.43',
      reason:
          'every repeat must move focus once; the scroll jumps while the '
          'key repeats (spec §6)',
    );
    // Each press judged where it moved: the row scrolls until its end is
    // reached, whatever the view's width, and a press past that has no jump to
    // make.
    expectRepeatsJumped(presses, reason: 'Right held along the rail');
    expect(
      presses.last.visited,
      lessThanOrEqualTo(find.byType(FocusStop).evaluate().length),
    );
    expect(frames, isNotEmpty);
    // A cross-check of the driver's timeline summary, which stays the source
    // of rail_hold.*.
    reportPerf(binding, 'rail_hold_frames', FrameStats.of(frames).toMetrics());
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('a single press shows its focus in the next frame', (
    tester,
  ) async {
    await tester.pumpWidget(
      KitRailPerfScreen(
        posterBaseUrl: posters.baseUrl,
        cacheManager: perfCacheManager,
      ),
    );
    await waitForIdle(binding);
    final recorder = FrameRecorder()..start();
    final latenciesMs = <double>[];
    for (var i = 0; i < 10; i++) {
      final sent = Timeline.now;
      // A profile build can't look up a physical key that is not given.
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowRight,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.arrowRight,
      );
      final frame = await recorder.firstFrameBuiltAfter(sent);
      expect(
        frame,
        isNotNull,
        reason:
            'press ${i + 1} of 10: no frame was built within the 3 s that '
            'FrameRecorder.firstFrameBuiltAfter waits after the key was sent',
      );
      latenciesMs.add(
        (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) / 1000,
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
    }
    await recorder.stop();
    latenciesMs.sort();
    reportPerf(binding, 'key_to_focus', {
      'p90_ms': latenciesMs[8],
      'max_ms': latenciesMs.last,
    });
  }, timeout: const Timeout(Duration(minutes: 2)));
}
