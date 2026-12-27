// The D-pad held on the real Explore, and a single press's time to show its
// focus, on a device (plan 3F, Ruling 3F-24). The app starts through
// bootstrap(), on ExploreSteps' overrides (Ruling 3F-26): TMDB's stand-in, of
// 60 films and 30 series, a poster server of their art, and AniList's
// stand-in, all served from the suite's own process on the loopback and put
// on the app by startApp's overrides. Explore is shown by its tab, in TMDB
// mode, where every suite that shows it leaves it, and ExploreSteps.landRows
// lands its eight rows, each of 20 cards, before anything is focused or
// traced, so where the hold ends never waits on an answer's timing, and the
// frames landRows pumps fall in no measured window (Ruling 3F-33, I4).
//
// From row 1's first card, explore-tmdb.0.0, one Down from a TV's first focus,
// and off a TV, where first focus is nothing, put there as code outside the
// engine asks (ExploreSteps.focusOn), under one traced action, Right is held 19
// repeats, twenty moves along a row of 20, then Down through the rows to the
// eighth, held by the device's count beside its end stops (exploreHoldEnds,
// support/explore_hold_ends.dart). Each hold goes through holdReadingPresses,
// which reads every press's record from Explore's focus engine, and once the
// trace is over expectRepeatsJumped judges the presses one by one: each
// repeat that revealed a stop jumped, and at least one revealed (Ruling
// 3F-23). On a TV Right ends on row 1's View all tile, explore-tmdb.0.end, and
// Down, 6 repeats, seven moves, enters each row on its first card, ending on
// row 8's, explore-tmdb.7.0. Off a TV the twentieth Right moves nothing, so
// Right ends on row 1's twentieth card, explore-tmdb.0.19, and Down, 13
// repeats, walks each row's heading and then its first card, as Home's does,
// ending on row 8's first card too. Off a TV each press also waits past its delay
// for its own frame while that is still due (realDelayAndFrame), since a Down
// that finds the next row not built yet moves nothing there; a TV keeps the
// key's own rate, at which its budget is judged. The suite prints how many
// presses waited, on a PERF_HOLD line: above 0, the hold ran slower than the
// key's own rate. Then ten single Right presses along row 8
// from its first card, explore-tmdb.7.0, focus put there first (Ruling 3F-33,
// M20), as Home's go along its tenth row, each timed from its key event to
// the raster end of the first frame built after it, the frame that shows its
// focus.
//
// The driver, test_driver/perf_driver.dart, writes the hold's timeline summary
// (explore_hold_timeline), which tool/perf/compare.dart reads into
// explore_hold.*, and the reported metrics to build/perf/:
// explore_hold_frames, the frame recorder's cross-check of the hold, and
// explore_key_to_focus, p90_ms and max_ms. The hold records only the streams
// the timeline summary reads (Ruling F5), so that the whole hold fits in the
// trace (tool/perf/README.md, "The suites"). ExploreSteps writes Explore's
// three preferences back and stops its servers in a finally, whatever the
// test found, so no suite after it on the same install starts in Anime mode
// and asks the real AniList (Ruling 3F-26), and stops its servers in a
// tear-down registered as soon as they are up too (M6). The live binding's
// default timeout is Timeout.none, so the test passes its own: 6 minutes.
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
//   --target integration_test/perf/explore_dpad_hold_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/explore_dpad_hold_test.dart -d macos
// ```

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusPressStats;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show ExploreFeedLive, exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;

import 'support/explore_hold_ends.dart';
import 'support/explore_steps.dart';
import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("holding the D-pad along Explore's first row and down through its rows "
      'jumps on every repeat, and a single press shows its focus in the next '
      'frame', (tester) async {
    final explore = await ExploreSteps.serve();
    addTearDown(explore.close);
    final app = await startApp(tester, binding, overrides: explore.overrides);
    expectAnimationsOn(tester, find.byType(AppShell));
    try {
      // Explore by its tab, in TMDB mode, where the suites before it left
      // it (ExploreSteps.reset), its rows landed before anything is
      // focused or traced (Ruling 3F-33, I4).
      app.container.read(appNavigatorProvider).goTab(AppDestination.explore);
      await pollUntil(
        () => find.byType(ExploreScreen).evaluate().isNotEmpty,
        within: const Duration(seconds: 10),
        what: "Explore's screen",
      );
      expect(
        app.container.read(exploreFeedProvider),
        isA<ExploreFeedLive>().having(
          (feed) => feed.mode,
          'mode',
          ExploreMode.tmdb,
        ),
        reason:
            'Explore shows TMDB mode, where every suite that shows it '
            'leaves it',
      );
      await ExploreSteps.landRows(tester, app.container, ExploreMode.tmdb);
      // Where the hold ends, and how many repeats Down is held to get
      // there, by the device (Ruling 3F-24).
      final tv = app.container.read(deviceFactsProvider).isTv;
      final ends = tv ? exploreHoldEnds.tv : exploreHoldEnds.offTv;
      // What each press waits. Off a TV a Down that finds the next row not
      // built yet moves nothing, so there a press waits past its delay for
      // its own frame while that is still due, and is counted. A TV keeps
      // the key's own rate: a wait would slow the presses just when frames
      // fall behind, which is what its budget judges.
      var waited = 0;
      final wait = tv
          ? realDelay
          : (Duration time) => realDelayAndFrame(time, onLate: () => waited++);
      // Row 1's first card, put there on any device: a TV's first focus is
      // the hero, and off a TV it is nothing.
      await ExploreSteps.focusOn(tester, 'explore-tmdb.0.0');
      // Explore's focus engine, found before the trace, so that no read of
      // a press walks the tree inside it: each hold reads every press's
      // record from it (Ruling 3F-23).
      final engine = FocusEngine.of(tester.element(find.byType(ExploreScreen)));
      await waitForIdle(binding);
      final recorder = FrameRecorder()..start();
      String? afterRight;
      late final List<FocusPressStats> rightPresses;
      late final List<FocusPressStats> downPresses;
      await binding.traceAction(
        () async {
          // The key-down's press and 19 repeats, twenty presses, from card
          // 0 along row 1's 20 cards: on a TV to its View all tile, and
          // off a TV to its last card, where the twentieth moves nothing.
          rightPresses = await holdReadingPresses(
            tester,
            'R',
            repeats: 19,
            initialDelay: const Duration(milliseconds: 400),
            wait: wait,
            lastPress: () => engine.debugLastPress,
          );
          afterRight = focusedStopId();
          // From row 1 to row 8, the last: on a TV seven moves, a row each,
          // off one two for each row, its heading and its first card.
          downPresses = await holdReadingPresses(
            tester,
            'D',
            repeats: ends.downRepeats,
            initialDelay: const Duration(milliseconds: 400),
            wait: wait,
            lastPress: () => engine.debugLastPress,
          );
        },
        streams: const ['Dart', 'Embedder', 'GC'],
        reportKey: 'explore_hold_timeline',
      );
      final frames = await recorder.stop();
      // Said before anything is expected of the hold, so one that ends short
      // says it too.
      printWaited(
        'explore_hold',
        waited: waited,
        presses: rightPresses.length + downPresses.length,
      );
      // Where the presses lead, by the device (Ruling 3F-24): on a TV row
      // 1's View all tile, then row 8's first card, Down entering each row
      // on its first card; off a TV row 1's twentieth card, then row 8's first
      // card, Down walking each row's heading and then its first card.
      expect(
        afterRight,
        'explore-tmdb.${ends.right.row}.${ends.right.kind}',
        reason:
            'the 20 presses moved focus along row 1 to the stop '
            'exploreHoldEnds gives for this device',
      );
      expect(
        focusedStopId(),
        'explore-tmdb.${ends.down.row}.${ends.down.kind}',
        reason:
            'Down moved focus through the rows, to row 8, onto the stop '
            'exploreHoldEnds gives for this device',
      );
      // Each hold judged press by press, once the trace is over (Ruling
      // 3F-23): every repeat that revealed a stop jumped, and at least one
      // revealed. A press that revealed nothing has nothing to judge.
      expectRepeatsJumped(rightPresses, reason: 'Right held along row 1');
      expectRepeatsJumped(downPresses, reason: 'Down held through the rows');
      expect(frames, isNotEmpty);
      // A cross-check of the driver's timeline summary, which stays the
      // source of explore_hold.*.
      reportPerf(
        binding,
        'explore_hold_frames',
        FrameStats.of(frames).toMetrics(),
      );

      // Ten single presses along row 8, from its first card, focus put
      // there first (Ruling 3F-33, M20), where the hold ended.
      await ExploreSteps.focusOn(tester, 'explore-tmdb.7.0');
      await waitForIdle(binding);
      final timed = FrameRecorder()..start();
      final latenciesMs = <double>[];
      for (var i = 0; i < 10; i++) {
        final sent = Timeline.now;
        // A profile build can't look up the physical key for a logical one
        // (the lookup compares debug names, null outside a debug build), so
        // both are given.
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowRight,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.arrowRight,
        );
        final frame = await timed.firstFrameBuiltAfter(sent);
        expect(
          frame,
          isNotNull,
          reason:
              'press ${i + 1} of 10: no frame was built within the 3 s that '
              'FrameRecorder.firstFrameBuiltAfter waits after the key was '
              'sent',
        );
        latenciesMs.add(
          (frame!.timestampInMicroseconds(FramePhase.rasterFinish) - sent) /
              1000,
        );
        await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
      }
      await timed.stop();
      latenciesMs.sort();
      reportPerf(binding, 'explore_key_to_focus', {
        'p90_ms': latenciesMs[8],
        'max_ms': latenciesMs.last,
      });
    } finally {
      await explore.reset(app.container);
      await explore.close();
    }
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 6)));
}
