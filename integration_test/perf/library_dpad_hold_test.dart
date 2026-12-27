// The D-pad on the real Library, on a device (plan 5A, task 5A-11). The app
// starts through bootstrap(), a usual library is written into its stores
// (LibrarySteps), and every show's card is opened, so that Downloads have more
// than 500 rows of different heights. Then:
// - Down is held through 100 rows, and Up all the way back: library_hold.*,
//   from the driver's timeline summary, held to the rail's lines. Every repeat
//   that reveals a row jumps.
// - Down is held through the bookmarks' grid, with its pictures:
//   library_grid_hold.*, reported and not judged.
// - Ten single presses of Down, each to the frame that shows its focus:
//   library_key_to_focus.max_ms.
//
// The library comes off the app in a finally, whatever the test found. The
// driver, test_driver/perf_driver.dart, writes the reported metrics to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout is
// Timeout.none, so the test passes its own.
//
// It runs only through `flutter drive`, with the flags of the other suites that
// trace; Global Constraints of
// docs/superpowers/redesign/phase-1/1j-performance-harness.md say why:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/library_dpad_hold_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusPressStats;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/features/library/library.dart' show LibraryScreen;

import '../support/library_seed.dart';
import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/library_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

/// How many rows Down goes through, and Up back.
const _rows = 100;

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("holding the D-pad down Library's 500 rows and back jumps on every repeat, "
      'and a single press shows its focus in the next frame', (tester) async {
    final library = await LibrarySteps.serve();
    final app = await startApp(tester, binding);
    expectAnimationsOn(tester, find.byType(AppShell));
    try {
      await library.plant(app.container, LibrarySize.usual);
      await LibrarySteps.open(app.container, LibraryTab.downloads);
      final shows = await LibrarySteps.openShows(app.container);
      expect(shows, LibrarySize.usual.shows, reason: 'each has a card');
      final first = LibrarySteps.firstStopOf(
        app.container,
        LibraryTab.downloads,
      );
      await LibrarySteps.focusOn(first);
      await waitForIdle(binding);
      // Found before the trace, so that no read of a press walks the tree
      // inside it.
      final engine = FocusEngine.of(tester.element(find.byType(LibraryScreen)));
      Future<List<FocusPressStats>> held(String key, int repeats) =>
          holdReadingPresses(
            tester,
            key,
            repeats: repeats,
            initialDelay: const Duration(milliseconds: 400),
            wait: realDelay,
            lastPress: () => engine.debugLastPress,
          );

      final recorder = FrameRecorder()..start();
      late final List<FocusPressStats> down, up;
      String? furthest;
      await binding.traceAction(
        () async {
          down = await held('D', _rows - 1);
          furthest = focusedStopId();
          up = await held('U', _rows - 1);
        },
        streams: const ['Dart', 'Embedder', 'GC'],
        reportKey: 'library_hold_timeline',
      );
      final frames = await recorder.stop();
      expect(furthest, isNot(first), reason: 'Down went somewhere');
      expect(
        focusedStopId(),
        first,
        reason: 'as many presses back lead to where it began',
      );
      expectRepeatsJumped(down, reason: 'Down held through the downloads');
      expectRepeatsJumped(up, reason: 'Up held back to the first');
      expect(frames, isNotEmpty);
      // A cross-check of the driver's timeline summary, which stays the source
      // of library_hold.*.
      reportPerf(
        binding,
        'library_hold_frames',
        FrameStats.of(frames).toMetrics(),
      );

      await waitForIdle(binding);
      final timed = FrameRecorder()..start();
      final latenciesMs = <double>[];
      for (var i = 0; i < 10; i++) {
        final sent = Timeline.now;
        // A profile build can't look up the physical key for a logical one, so
        // both are given.
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowDown,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.arrowDown,
        );
        final frame = await timed.firstFrameBuiltAfter(sent);
        expect(frame, isNotNull, reason: 'press ${i + 1} of 10 drew a frame');
        latenciesMs.add(
          (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) /
              1000,
        );
        await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
      }
      await timed.stop();
      latenciesMs.sort();
      reportPerf(binding, 'library_key_to_focus', {
        'p90_ms': latenciesMs[8],
        'max_ms': latenciesMs.last,
      });

      await LibrarySteps.open(app.container, LibraryTab.bookmarks);
      await LibrarySteps.focusOn(
        LibrarySteps.firstStopOf(app.container, LibraryTab.bookmarks),
      );
      await waitForIdle(binding);
      final grid = FrameRecorder()..start();
      final rows = await held('D', 7);
      final drawn = await grid.stop();
      expect(rows, isNotEmpty);
      expect(drawn, isNotEmpty);
      reportPerf(
        binding,
        'library_grid_hold',
        FrameStats.of(drawn).toMetrics(),
      );
    } finally {
      await library.remove(app.container);
    }
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 6)));
}
