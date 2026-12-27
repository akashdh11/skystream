// Idle on the real Home, on a device (plan 3E, Ruling 3E-18). The app starts
// through bootstrap(), and HomeSteps' package is installed, chosen and
// loaded: a home of 12 sections of 20 titles under a hero of 7 backdrops.
// Since plan 3H (Ruling 3H-15) Home is signed in to Trakt's stand-in
// (SyncedSteps, served from the suite's own process and put on the app by
// startApp's overrides), so it shows the synced row, "Synced from Trakt", as
// row 1, above the provider rows: the suite waits for the row to show
// (untilShown) once the feed has loaded, before anything it measures, so the
// row's landing and its reveal are behind both windows. Its budgets are
// unchanged: a signed-in Home at rest asks for no frame, its next sync a
// scheduler's timer 15 minutes off. Then two windows:
// - Rotating: the hero rotates with focus off it. On a TV, where Home's entry
//   puts focus on the hero's art, focus goes to row 1's first card, the
//   synced row's, home-synced.0, which brings that row in whole, the hero
//   still in view (M21); the first provider row is row 2 now, and a focus
//   there would scroll the hero half out of view and pause it. Off a TV,
//   focus stays where the start left it, hidden, the page at its top and the
//   hero in full view (Ruling 3E-57(a)). Once the first change has settled, the
//   suite waits for Home at rest, no frame asked for over a settle span,
//   bounded and naming what it waits for, then for the next change's settled,
//   and opens its window there (Ruling 3E-69): started from
//   Home's saved snapshot, as run_android.sh's order leaves one, the first
//   change it hears is Home's own first showing, whose rails' reveal ends
//   past the hero's settled. A slide change runs from its start to its
//   settled, the frame after its fade's last (plan 3C, Rulings 3C-3 and
//   3C-30), and Home must ask for no frame outside one
//   (idle_home.requests_5s), with one change per 5 s at most
//   (hero.transitions_per_5s). hero.transition_max_ms is the window's longest
//   change from its start to its fadeEnd, which the suite times on the
//   timeline's clock as it hears each phase: the fade's 400 ms and up to one
//   frame more (Ruling 3E-21). The window is kit_idle_test's own
//   (support/rotating_window.dart), which checks itself: at least one change
//   in it, each settled in the frame after its fade's last, and every change
//   that started in it settled, in it or, for one still open at its end, just
//   after (Rulings 3C-65 and 3C-66). The suite checks too that each of the
//   window's changes faded in and was timed. It reports its metrics only once
//   every check has passed.
// - Paused: focus on the hero's art, shown, holds the hero still: Home asks
//   for no frame over 5 s (idle_home_paused.requests_5s), and no change
//   starts. A key comes first, since off a TV only a key shows focus.
//
// On macOS it sets the window to 1,024 × 720 before it measures (I6),
// below the large class, which starts at 1,200 dp (WindowClass.forWidth), and
// waits for a frame at that width. The app opens at 1,280 × 720
// (kInitialWindowSize), a large window, where the hero shows its queue and its
// pause toggle, and each change's thumbnails fade in after its settled (plan
// 3C's m2), which the count would take. macOS keeps its title bar inside the
// window's height, so the frame waited for is the content's 1,024 dp width,
// which alone sets the class. At about 692 dp of content row 1, the synced
// row since plan 3H, as the first provider row was, is clipped, so focus there
// would scroll the hero under half, and the hero pauses: that is why focus
// stays where it was off a TV. Elsewhere the window is the device's.
//
// Right after the start it checks that no earlier run left Continue watching
// rows on the install, which would move Home's first provider row down
// (expectContinueWatchingEmpty, Ruling 3E-64(b)), and fails naming them.
// HomeSteps' package comes off the app in a finally, whatever the test found,
// so the suites after it start unchosen (M12); in the same finally SyncedSteps
// notes Home's synced-row hint false, so the next suite's Home reserves no
// slot for the row, and stops its servers (M6). The driver,
// test_driver/perf_driver.dart, writes the reported metrics to build/perf/
// for tool/perf/compare.dart. The live binding's default timeout is
// Timeout.none, so the test passes its own: 6 minutes.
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
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/home_idle_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running. Keep the pointer outside the
// window, since a pointer entering or leaving it is a frame request
// (tool/perf/README.md, "Desktop"):
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/home_idle_test.dart -d macos
// ```

import 'dart:developer' show Timeline;
import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfHeroTransitionPhase;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:window_manager/window_manager.dart' show windowManager;

import 'support/hero_changes.dart';
import 'support/home_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/rotating_window.dart';
import 'support/start_app.dart';
import 'support/synced_steps.dart';

/// The window the suite measures in on macOS (I6): 1,024 wide, below the
/// large class's 1,200 dp, at the app's own height.
const _macWindow = Size(1024, 720);

/// The settle span: how long Home asks for no frame, outside the hero's
/// changes and in them, before the rotating window is waited for (Ruling
/// 3E-69). A second: past a rail's 150 ms reveal and a focus ring's fade, and
/// well inside the 4.5 s a dwell leaves between one change's settled and the
/// next one's start.
const _settleSpan = Duration(seconds: 1);

/// The most the wait for Home at rest takes: more than two dwells, since a
/// change that starts meanwhile starts the span again.
const _restBound = Duration(seconds: 12);

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    "Home's hero rotating asks for no frame outside its slide changes and "
    'changes once every 5 s, and Home with the art focused asks for none',
    (tester) async {
      final home = await HomeSteps.serve();
      addTearDown(home.close);
      // Signed in to Trakt's stand-in: Home shows the synced row (Ruling
      // 3H-15).
      final synced = await SyncedSteps.serve();
      addTearDown(synced.close);
      // Each change that faded in, from its start to its fadeEnd, on the
      // timeline's clock, heard as each phase comes: HeroChanges keeps no
      // fade length (plan 3C's M4).
      final fades = <({int start, int fadeEnd})>[];
      int? startedAt;
      final changes = HeroChanges.install(
        onPhase: (phase) {
          switch (phase) {
            case NfHeroTransitionPhase.start:
              startedAt = Timeline.now;
            case NfHeroTransitionPhase.fadeEnd:
              if (startedAt case final start?) {
                fades.add((start: start, fadeEnd: Timeline.now));
              }
            case NfHeroTransitionPhase.settled:
              startedAt = null;
          }
        },
      );
      addTearDown(() {
        changes.uninstall();
        binding.excluding = null;
      });
      // What is asked for from a change's start to its settled is the
      // change's.
      binding.excluding = () => changes.changing;
      final app = await startApp(
        tester,
        binding,
        plainOrigins: home.plainOrigins,
        overrides: synced.overrides,
      );
      // No earlier run's history on the install: Home's rows start at row 1
      // (Ruling 3E-64(b)).
      await expectContinueWatchingEmpty(app.container);
      // Under Reduce Motion the hero does not rotate, and Home would read
      // idle with nothing left out.
      expectAnimationsOn(
        tester,
        find.byType(AppShell),
        why: 'a hero it holds still would read as idle',
      );
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        await windowManager.setSize(_macWindow);
        await pollUntil(
          () => tester.getSize(find.byType(AppShell)).width == _macWindow.width,
          within: const Duration(seconds: 10),
          what: 'a frame of the window at ${_macWindow.width} dp wide',
        );
      }
      try {
        await home.install(app.container);
        await home.choose();
        await home.untilLoaded();
        // The synced row shown, its sync at Home's first showing: its landing
        // and its reveal behind both windows (Ruling 3H-15).
        await synced.untilShown(app.container);

        // Rotating. On a TV, Home's entry put focus on the hero's art, which
        // holds it still, so focus goes off it onto row 1's first card, the
        // synced row's, which brings that row in whole, the hero still in view
        // (M21): the first provider row is row 2, whose focus would scroll the
        // hero half out of view. Off a TV, focus stays where the start left
        // it, hidden, the page at its top and the hero in full view: there a
        // move to a row would scroll the hero under half at this window, and
        // pause it (Ruling 3E-57(a)).
        if (app.container.read(deviceFactsProvider).isTv) {
          await focusOnHome(tester, 'home-synced.0');
        }
        // The first change: its dwell, and the next backdrop's precache. From
        // its end both slots hold their backdrops, so every later change shows
        // a decode the hero holds, and nothing is fetched outside one.
        await changes.untilSettled(within: const Duration(seconds: 20));
        // Home at rest (Ruling 3E-69): started from Home's saved snapshot,
        // the first change is Home's own first showing, and its rails' reveal
        // runs past the hero's settled. Then the next change's settled, just
        // after which the window opens, as the kit's opens after its first.
        await waitForIdle(
          binding,
          quiet: _settleSpan,
          timeout: _restBound,
          what: 'Home at rest before its rotating window',
        );
        await changes.untilSettled(within: const Duration(seconds: 10));
        // At once: the hero pauses after a minute with no key or pointer
        // event, counted from its mount, as the rows landed. The window, the
        // kit idle suite's own (support/rotating_window.dart), checks itself
        // before it gives its counts: a change in it, each settled in the
        // frame after its fade's last, and every change settled.
        final window = await rotatingWindow(binding, changes);
        // The fades of the changes that started in the window, each from its
        // start to its fadeEnd, the one open at its end's among them: each of
        // the window's changes faded in, and its fade was timed.
        final fadeMs = [
          for (final (:start, :fadeEnd) in fades)
            if (start >= window.start && start <= window.end)
              (fadeEnd - start) / 1000,
        ];
        expect(
          fadeMs,
          hasLength(window.transitions),
          reason:
              "each of the window's changes faded in, and its fade was timed",
        );
        // The metrics, once the window has passed every check (Ruling 3C-66,
        // n2): a window that fails one reports nothing for
        // tool/perf/compare.dart to judge.
        reportPerf(binding, 'idle_home', {
          'requests_5s': window.outside * window.per5s,
        });
        reportPerf(binding, 'hero', {
          'transitions_per_5s': window.transitions * window.per5s,
          'transition_max_ms': fadeMs.reduce(math.max),
        });
        expect(
          window.outside,
          0,
          reason:
              'idle_home.requests_5s: the rails, the posters and the hero '
              'between its slide changes are static',
        );
        expect(
          window.transitions * window.per5s,
          lessThanOrEqualTo(1),
          reason: 'hero.transitions_per_5s: one change every 5 s',
        );

        // Paused: a key first, Up, which shows focus: on a TV from row 1's
        // first card, the synced row's, towards the hero, and off a TV from
        // where the start left focus, onto the pill. Then focus on the hero's
        // art. Focus shown in the hero holds it still (Ruling 3C-5).
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowUp,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.arrowUp,
        );
        await focusOnHome(tester, 'home-hero.art');
        await waitForIdle(binding, quiet: const Duration(seconds: 2));
        final pausedBefore = binding.requests.outside;
        final startedBeforePause = changes.started;
        await Future<void>.delayed(const Duration(seconds: 5));
        final paused = binding.requests.outside - pausedBefore;
        final startedWhilePaused = changes.started - startedBeforePause;
        reportPerf(binding, 'idle_home_paused', {'requests_5s': paused});
        expect(
          paused,
          0,
          reason:
              'idle_home_paused.requests_5s: the paused hero, its focused art, '
              'the rails and the posters are static once drawn',
        );
        expect(
          startedWhilePaused,
          0,
          reason:
              'focus shown on the art holds the hero still, though the window '
              'is as long as a dwell',
        );
      } finally {
        await home.remove();
        await synced.remove(app.container);
      }
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
