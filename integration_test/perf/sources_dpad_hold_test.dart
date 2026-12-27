// The sources list on a device (plan 4A), in both looks a film can lie under:
// the cards of the sources panel and the rows of the player's tab.
// SourcesPerfScreen (support/sources_screen.dart) holds the list alone, as wide
// as each of the two is on a TV, over a stand-in for a film, on the TV shell
// the kit's rail runs in: no add-on, no network and no route.
//
// - From link 1, the entry, Down is held 58 repeats, 59 moves, to link 60, in
//   each look. The hold goes through holdReadingPresses, which reads every
//   press, and once the trace is over expectRepeatsJumped judges them one by
//   one. The picture stands still, so the frames are the list's own.
// - Ten single Down presses through the cards, each timed from its key event to
//   the raster end of the first frame built after it, the frame that shows its
//   focus.
// - Links arrive in tens, half a second apart, over a picture that moves 24
//   times a second, while nobody presses a key: the first ten take the place
//   of the still cards, and the focus is on link 1 at the end. In the player's
//   tab the links are there and their checks land, ten at a time.
// - With all 60 there and the picture still, neither look asks for a frame.
//
// The driver, test_driver/perf_driver.dart, writes each hold's timeline summary
// (sources_hold_timeline and source_rows_hold_timeline), which
// tool/perf/compare.dart reads into sources_hold.* and source_rows_hold.*, and
// the reported metrics to build/perf/: each hold's _frames, the recorder's
// cross-check of it, sources_key_to_focus, sources_arriving,
// source_rows_checking, idle_sources and idle_source_rows. The holds record
// only the streams the timeline summary reads (Ruling F5), so that a whole hold
// fits in the trace
// (tool/perf/README.md, "The suites"). The live binding's default timeout is
// Timeout.none, so each test passes its own.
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
//   --target integration_test/perf/sources_dpad_hold_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/sources_dpad_hold_test.dart -d macos
// ```

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusPressStats;
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/common/sources/source_row.dart';

import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/sources_screen.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  /// Shows [sections] in [look] over a still picture, and waits until the
  /// screen is idle.
  Future<
    ({ValueNotifier<List<SourceSection>> sections, ValueNotifier<bool> playing})
  >
  show(
    WidgetTester tester,
    List<SourceSection> sections, {
    SourceLook look = SourceLook.cards,
  }) async {
    final shown = ValueNotifier(sections);
    final playing = ValueNotifier(false);
    addTearDown(shown.dispose);
    addTearDown(playing.dispose);
    await tester.pumpWidget(
      SourcesPerfScreen(sections: shown, playing: playing, look: look),
    );
    expectAnimationsOn(tester, find.byType(SourceList));
    await waitForIdle(binding);
    return (sections: shown, playing: playing);
  }

  for (final (look, sections, hold) in [
    (SourceLook.cards, perfSourceSections(60), 'sources_hold'),
    (SourceLook.rows, perfSourceRows(checked: 60), 'source_rows_hold'),
  ]) {
    testWidgets('holding Down through 60 ${look.name} jumps on every repeat', (
      tester,
    ) async {
      await show(tester, sections, look: look);
      expect(focusedStopId(), '$perfSourcesId.0', reason: 'the first link');
      final engine = FocusEngine.of(tester.element(find.byType(SourceList)));
      final recorder = FrameRecorder()..start();
      late final List<FocusPressStats> presses;
      await binding.traceAction(
        () async => presses = await holdReadingPresses(
          tester,
          'D',
          repeats: 58,
          initialDelay: const Duration(milliseconds: 400),
          wait: realDelay,
          lastPress: () => engine.debugLastPress,
        ),
        streams: const ['Dart', 'Embedder', 'GC'],
        reportKey: '${hold}_timeline',
      );
      final frames = await recorder.stop();
      expect(
        focusedStopId(),
        '$perfSourcesId.59',
        reason: 'every repeat must move focus once, link to link',
      );
      expectRepeatsJumped(presses, reason: 'Down held through 60 links');
      expect(frames, isNotEmpty);
      // A cross-check of the driver's timeline summary, which stays the source
      // of the hold's own metrics.
      reportPerf(binding, '${hold}_frames', FrameStats.of(frames).toMetrics());
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  testWidgets('a single press shows its focus in the next frame', (
    tester,
  ) async {
    await show(tester, perfSourceSections(60));
    final recorder = FrameRecorder()..start();
    final latenciesMs = <double>[];
    for (var i = 0; i < 10; i++) {
      final sent = Timeline.now;
      // A profile build can't look up a physical key that is not given.
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.arrowDown,
      );
      final frame = await recorder.firstFrameBuiltAfter(sent);
      expect(frame, isNotNull, reason: 'press ${i + 1} of 10 drew no frame');
      latenciesMs.add(
        (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) / 1000,
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
    }
    await recorder.stop();
    expect(focusedStopId(), '$perfSourcesId.10');
    latenciesMs.sort();
    reportPerf(binding, 'sources_key_to_focus', {
      'p90_ms': latenciesMs[8],
      'max_ms': latenciesMs.last,
    });
  }, timeout: const Timeout(Duration(minutes: 2)));

  for (final (look, stage, report, landing) in [
    (
      SourceLook.cards,
      perfSourceSections,
      'sources_arriving',
      'sources_landing',
    ),
    (
      SourceLook.rows,
      (int count) => perfSourceRows(checked: count),
      'source_rows_checking',
      'source_rows_landing',
    ),
  ]) {
    testWidgets('what arrives among the ${look.name} over a moving picture '
        'holds no frame up', (tester) async {
      final (:sections, :playing) = await show(tester, stage(0), look: look);
      playing.value = true;
      await realDelay(const Duration(seconds: 1));
      final recorder = FrameRecorder()..start();
      final landings = <FrameTiming>[];
      for (var count = 10; count <= 60; count += 10) {
        final landed = Timeline.now;
        sections.value = stage(count);
        final frame = await recorder.firstFrameBuiltAfter(landed);
        expect(frame, isNotNull, reason: 'the $count links were never drawn');
        landings.add(frame!);
        await realDelay(const Duration(milliseconds: 500));
      }
      final frames = await recorder.stop();
      playing.value = false;
      expect(focusedStopId(), '$perfSourcesId.0', reason: 'the first link');
      expect(
        frames.length,
        greaterThan(24),
        reason: 'the picture moved for three seconds, or this measured nothing',
      );
      reportPerf(binding, report, FrameStats.of(frames).toMetrics());
      reportPerf(binding, landing, {
        'build_worst_ms': FrameStats.of(landings).buildWorstMs,
      });
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  for (final (look, sections, report) in [
    (SourceLook.cards, perfSourceSections(60), 'idle_sources'),
    (SourceLook.rows, perfSourceRows(checked: 60), 'idle_source_rows'),
  ]) {
    testWidgets('60 ${look.name} at rest ask for no frame', (tester) async {
      await show(tester, sections, look: look);
      await waitForIdle(binding, quiet: const Duration(seconds: 2));
      final before = binding.requests.total;
      await realDelay(const Duration(seconds: 5));
      final requests = binding.requests.total - before;
      reportPerf(binding, report, {'requests_5s': requests});
      expect(requests, 0, reason: 'a list with nothing arriving stands still');
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
