// The D-pad held on the real Home, and a single press's time to show its
// focus, on a device (plan 3E, Ruling 3E-18). The app starts through
// bootstrap(), and HomeSteps' package is installed, chosen and loaded: a home
// of 12 sections of 20 titles, each with a poster, and 7 backdrops for the
// hero. Since plan 3H (Ruling 3H-15) Home is signed in to Trakt's stand-in
// (SyncedSteps, served from the suite's own process and put on the app by
// startApp's overrides), so the synced row, "Synced from Trakt", 20 of the
// kit's poster cards with a bar and a second caption line, is row 1, above
// the provider rows; the suite waits for it to show (untilShown) before its
// first focus (M5), since a focus before it would find no card. From the synced
// row's first card, home-synced.0, under one traced action, Right is held 19
// repeats along that row, to its last card, home-synced.19, on every device,
// since it has no end tile, then Down through the provider rows to the tenth,
// by the device's count, the rails built as they come in, as a person's hold on
// Home builds them. Each hold goes through holdReadingPresses, which reads
// every press's record from Home's focus engine, and once the trace is over
// expectRepeatsJumped judges the presses one by one: each repeat that revealed
// a stop jumped, and at least one revealed. The key-down starts no run, so it
// may glide, and a press that revealed nothing has nothing to judge, so each
// press is judged where it moved (Ruling 3F-23). On a TV, Down enters each
// provider row on its first card, 9 repeats, ten moves, and ends on the
// tenth's, home-row.9.0. Off a TV, where a provider row's heading opens its
// page and stands over its cards, Down goes through each row's heading and then
// its first card: 18 repeats, nineteen moves, end in the tenth row on one of
// two stops, and both are right. The first Down alone decides: it starts on the
// synced row's last card, at the window's right edge, and the first heading
// stands at its left. In a narrow window, up to about 400 dp, that is near
// enough: Down takes the heading, and the hold ends on the tenth row's heading,
// home-row.9.viewAll. In a wider one it lies too far to the side: Down enters
// the row on its first card, one stop further, and the hold ends on
// home-row.9.0. So the suite reads which of the two the first Down took, and
// the hold has to end on the same stop of the tenth row. Any other first stop,
// and any other end, is a fault. Off a TV each press also waits past its delay
// for its own frame while that is still due (realDelayAndFrame), since a Down
// that finds the next row not built yet moves nothing there; a TV keeps the
// key's own rate, at which its budget is judged. The suite prints how many
// presses waited, on a PERF_HOLD line: above 0, the hold ran slower than the
// key's own rate. Then ten single Right presses along the tenth row from its
// first card, each timed from its key to the raster end of the first frame
// built after it. Its budgets are unchanged.
//
// The driver, test_driver/perf_driver.dart, writes the hold's timeline summary
// (home_hold_timeline), which tool/perf/compare.dart reads into home_hold.*,
// and the reported metrics to build/perf/: home_hold_frames, the frame
// recorder's cross-check of the hold, and home_key_to_focus.p90_ms and max_ms.
// The hold records only the streams the timeline summary reads (Ruling F5), so
// that the whole hold fits in the trace (tool/perf/README.md, "The suites").
// Right after the start it checks that no earlier run left Continue watching
// rows on the install, which would move Home's first provider row down
// (expectContinueWatchingEmpty, Ruling 3E-64(b)), and fails naming them.
// HomeSteps' package comes off the app in a finally, whatever the test found,
// so the suites after it start unchosen (M12); in the same finally SyncedSteps
// notes Home's synced-row hint false, so the next suite's Home reserves no
// slot for the row, and stops its servers (M6). The live binding's default
// timeout is Timeout.none, so the test passes its own: 6 minutes.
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
//   --target integration_test/perf/home_dpad_hold_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --endless-trace-buffer --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/home_dpad_hold_test.dart -d macos
// ```

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusPressStats;
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/features/home/home.dart' show HomeScreen;

import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/held_presses.dart';
import 'support/home_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';
import 'support/synced_steps.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    "holding the D-pad along Home's first row and down through its rows jumps "
    'on every repeat, and a single press shows its focus in the next frame',
    (tester) async {
      final home = await HomeSteps.serve();
      addTearDown(home.close);
      // Signed in to Trakt's stand-in: Home shows the synced row (Ruling
      // 3H-15).
      final synced = await SyncedSteps.serve();
      addTearDown(synced.close);
      final app = await startApp(
        tester,
        binding,
        plainOrigins: home.plainOrigins,
        overrides: synced.overrides,
      );
      // No earlier run's history on the install: Home's rows start at row 1
      // (Ruling 3E-64(b)).
      await expectContinueWatchingEmpty(app.container);
      expectAnimationsOn(tester, find.byType(AppShell));
      try {
        await home.install(app.container);
        await home.choose();
        await home.untilLoaded();
        final tv = app.container.read(deviceFactsProvider).isTv;
        // What each press waits. Off a TV a Down that finds the next row not
        // built yet moves nothing, so there a press waits past its delay for
        // its own frame while that is still due, and is counted. A TV keeps
        // the key's own rate: a wait would slow the presses just when frames
        // fall behind, which is what its budget judges.
        var waited = 0;
        final wait = tv
            ? realDelay
            : (Duration time) =>
                  realDelayAndFrame(time, onLate: () => waited++);
        // Down's count to the tenth provider row, by the device:
        // home_keys_test has each stop off a TV.
        final downRepeats = tv ? 9 : 18;
        // The synced row shown (M5), then its first card, whatever first
        // focus took as the rows landed, and the app idle.
        await synced.untilShown(app.container);
        await focusOnHome(tester, 'home-synced.0');
        // Home's focus engine, found before the trace, so that no read of a
        // press walks the tree inside it: each hold reads every press's
        // record from it (Ruling 3F-23).
        final engine = FocusEngine.of(tester.element(find.byType(HomeScreen)));
        await waitForIdle(binding);
        final recorder = FrameRecorder()..start();
        String? afterRight;
        // The stop that the first Down took, read once, after it.
        String? firstDown;
        FocusPressStats? lastDown() {
          firstDown ??= focusedStopId();
          return engine.debugLastPress;
        }

        late final List<FocusPressStats> rightPresses;
        late final List<FocusPressStats> downPresses;
        await binding.traceAction(
          () async {
            // The key's own press and 19 repeats: 20 presses and 19 moves,
            // from card 0 along the synced row's 20 cards to its last,
            // home-synced.19, the row's end, where the twentieth press moves
            // nothing (Ruling 3H-41).
            rightPresses = await holdReadingPresses(
              tester,
              'R',
              repeats: 19,
              initialDelay: const Duration(milliseconds: 400),
              wait: wait,
              lastPress: () => engine.debugLastPress,
            );
            afterRight = focusedStopId();
            // From the synced row through the provider rows to the tenth, two
            // short of the last, so the page still scrolls for the last press:
            // 10 moves on a TV, 19 off one.
            downPresses = await holdReadingPresses(
              tester,
              'D',
              repeats: downRepeats,
              initialDelay: const Duration(milliseconds: 400),
              wait: wait,
              lastPress: lastDown,
            );
          },
          streams: const ['Dart', 'Embedder', 'GC'],
          reportKey: 'home_hold_timeline',
        );
        final frames = await recorder.stop();
        // Said before anything is expected of the hold, so one that ends short
        // says it too.
        printWaited(
          'home_hold',
          waited: waited,
          presses: rightPresses.length + downPresses.length,
        );
        // Where the presses lead (Rulings 3E-18, 3E-57(b) and 3H-15). The
        // synced row has no end tile, nor a View all, so its last card is its
        // last stop on every device. Down's count then brings it to the tenth
        // provider row, to the stop of it that the first Down took in the
        // first one: on a TV its first card, off one its heading or its first
        // card, by the window's width.
        expect(
          afterRight,
          'home-synced.19',
          reason:
              'the first 19 of the 20 presses moved focus once each along the '
              'row, to its end, where the twentieth moved nothing',
        );
        expect(
          firstDown,
          isIn([if (!tv) 'home-row.0.viewAll', 'home-row.0.0']),
          reason: 'the first Down entered the first provider row',
        );
        expect(
          focusedStopId(),
          firstDown?.replaceFirst('home-row.0.', 'home-row.9.'),
          reason:
              'every repeat of Down moved focus, on a TV a row each, off one onto '
              "each row's heading and then its first card, to the tenth row",
        );
        // Each hold judged press by press, once the trace is over (Ruling
        // 3F-23): every repeat that revealed a stop jumped, and at least one
        // revealed. The key-down starts no run, so it may glide, and a press
        // that revealed nothing has nothing to judge.
        expectRepeatsJumped(
          rightPresses,
          reason: 'Right held along the synced row',
        );
        expectRepeatsJumped(
          downPresses,
          reason: 'Down held through the provider rows',
        );
        expect(frames, isNotEmpty);
        // A cross-check of the driver's timeline summary, which stays the
        // source of home_hold.*.
        reportPerf(
          binding,
          'home_hold_frames',
          FrameStats.of(frames).toMetrics(),
        );

        // Ten single presses along the tenth row, from its first card, where
        // a TV's hold ended and where focus is put off a TV, in case the hold
        // ended on the heading, so each Right moves a card.
        await focusOnHome(tester, 'home-row.9.0');
        await waitForIdle(binding);
        final timed = FrameRecorder()..start();
        final latenciesMs = <double>[];
        for (var i = 0; i < 10; i++) {
          final sent = Timeline.now;
          // A profile build can't look up a physical key that is not given.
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
        reportPerf(binding, 'home_key_to_focus', {
          'p90_ms': latenciesMs[8],
          'max_ms': latenciesMs.last,
        });
      } finally {
        await home.remove();
        await synced.remove(app.container);
      }
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
