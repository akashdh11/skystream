// Idle on the real Explore, on a device (plan 3F, Ruling 3F-25), as Home's
// idle is (home_idle_test.dart). The app starts through bootstrap(), on
// ExploreSteps' overrides (Ruling 3F-26): TMDB's stand-in, of 60 films and 30
// series, a poster server of their art, 8 backdrops among it for the hero,
// and AniList's stand-in, all served from the suite's own process on the
// loopback and put on the app by startApp's overrides. Explore is shown by
// its tab, in TMDB mode, where every suite that shows it leaves it, and
// ExploreSteps.landRows lands its eight rows before anything it measures, so
// the rows' landing and their reveal are behind both windows, and the frames
// landRows pumps fall in neither. Nothing draws at rest but the hero. Then
// two windows:
// - Rotating: the hero rotates with focus off it. On a TV focus is put on row
//   1's first card, explore-tmdb.0.0, one Down from its first focus, the hero,
//   once the rows have landed, which brings that row in whole, the hero still
//   in view. Off a TV focus stays where the start left it, hidden, the page
//   at its top and the hero in full view. Once the first change has settled,
//   the suite waits for Explore at rest, no frame asked for over a settle
//   span, bounded and naming what it waits for, then for the next change's
//   settled, and opens its window there, as Home's does (Ruling 3E-69). A
//   slide change runs from its start to its settled, the frame after its
//   fade's last (plan 3C, Rulings 3C-3 and 3C-30), and Explore must ask for
//   no frame outside one (idle_explore.requests_5s), with one change per 5 s
//   at most (explore_hero.transitions_per_5s).
//   explore_hero.transition_max_ms is the window's longest change from its
//   start to its fadeEnd, which the suite times on the timeline's clock as it
//   hears each phase: the fade's 400 ms and up to one frame more (Ruling
//   3E-21). The window is kit_idle_test's own (support/rotating_window.dart),
//   which checks itself: at least one change in it, each settled in the frame
//   after its fade's last, and every change that started in it settled, in
//   it or, for one still open at its end, just after (Rulings 3C-65 and
//   3C-66). The suite checks too that each of the window's changes faded in
//   and was timed. It reports its metrics only once every check has passed.
// - Paused: focus on the hero's art, explore-hero.art, shown, holds the hero
//   still: Explore asks for no frame over 5 s
//   (idle_explore_paused.requests_5s), and no change starts. A key press
//   comes first, Up, since off a TV only a key press shows focus.
//
// On macOS it sets the window to 1,024 × 720 before it measures, as Home's
// idle does (I6), below the large class, which starts at 1,200 dp
// (WindowClass.forWidth), and waits for a frame at that width. The app opens
// at 1,280 × 720 (kInitialWindowSize), a large window, where the hero shows
// its queue and its pause toggle, and each change's thumbnails fade in after
// its settled (plan 3C's m2), which the count would take. macOS keeps its
// title bar inside the window's height, so the frame waited for is the
// content's 1,024 dp width, which alone sets the class. Elsewhere the window
// is the device's.
//
// ExploreSteps writes Explore's three preferences back and stops its servers
// in a finally, whatever the test found, so no suite after it on the same
// install starts in Anime mode and asks the real AniList (Ruling 3F-26), and
// stops its servers in a tear-down registered as soon as they are up too
// (M6). The driver, test_driver/perf_driver.dart, writes the reported metrics
// to build/perf/ for tool/perf/compare.dart. The live binding's default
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
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/explore_idle_test.dart -d SERIAL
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
//   --target integration_test/perf/explore_idle_test.dart -d macos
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
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show ExploreFeedLive, exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;
import 'package:window_manager/window_manager.dart' show windowManager;

import 'support/explore_steps.dart';
import 'support/hero_changes.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/rotating_window.dart';
import 'support/start_app.dart';

/// The window the suite measures in on macOS (I6), as Home's idle's: 1,024
/// wide, below the large class's 1,200 dp, at the app's own height.
const _macWindow = Size(1024, 720);

/// The settle span: how long Explore asks for no frame, outside the hero's
/// changes and in them, before the rotating window is waited for (Ruling
/// 3E-69, as Home's). A second: past a row's reveal and a focus ring's fade,
/// and well inside the 4.5 s a dwell leaves between one change's settled and
/// the next one's start.
const _settleSpan = Duration(seconds: 1);

/// The most the wait for Explore at rest takes: more than two dwells, since
/// a change that starts meanwhile starts the span again.
const _restBound = Duration(seconds: 12);

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    "Explore's hero rotating asks for no frame outside its slide changes and "
    'changes once every 5 s, and Explore with the art focused asks for none',
    (tester) async {
      final explore = await ExploreSteps.serve();
      addTearDown(explore.close);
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
      final app = await startApp(tester, binding, overrides: explore.overrides);
      // Under Reduce Motion the hero does not rotate, and Explore would read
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
        // Explore by its tab, in TMDB mode, where the suites before it left
        // it (ExploreSteps.reset), its rows landed before anything it
        // measures.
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

        // Rotating. On a TV, focus on row 1's first card, one Down from a TV's
        // first focus, which brings that row in whole, the hero still in view
        // (Ruling 3F-25). Off a TV, focus stays where the start left it,
        // hidden, the page at its top and the hero in full view.
        if (app.container.read(deviceFactsProvider).isTv) {
          await ExploreSteps.focusOn(tester, 'explore-tmdb.0.0');
        }
        // The first change: its dwell, and the next backdrop's precache. From
        // its end both slots hold their backdrops, so every later change shows
        // a decode the hero holds, and nothing is fetched outside one.
        await changes.untilSettled(within: const Duration(seconds: 20));
        // Explore at rest (Ruling 3E-69, as Home's): no frame asked for over
        // the settle span, the rows' reveal behind it. Then the next change's
        // settled, just after which the window opens, as the kit's opens
        // after its first.
        await waitForIdle(
          binding,
          quiet: _settleSpan,
          timeout: _restBound,
          what: 'Explore at rest before its rotating window',
        );
        await changes.untilSettled(within: const Duration(seconds: 10));
        // At once: the hero pauses after a minute with no key event, counted
        // from its mount, as Explore showed. The window, the kit idle suite's
        // own (support/rotating_window.dart), checks itself before it gives
        // its counts: a change in it, each settled in the frame after its
        // fade's last, and every change settled.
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
        reportPerf(binding, 'idle_explore', {
          'requests_5s': window.outside * window.per5s,
        });
        reportPerf(binding, 'explore_hero', {
          'transitions_per_5s': window.transitions * window.per5s,
          'transition_max_ms': fadeMs.reduce(math.max),
        });
        expect(
          window.outside,
          0,
          reason:
              'idle_explore.requests_5s: the rows, the posters and the hero '
              'between its slide changes are static',
        );
        expect(
          window.transitions * window.per5s,
          lessThanOrEqualTo(1),
          reason: 'explore_hero.transitions_per_5s: one change every 5 s',
        );

        // Paused: a key press, Up, which shows focus, then focus on the
        // hero's art. Focus shown in the hero holds it still (Ruling 3C-5).
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowUp,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.arrowUp,
        );
        await ExploreSteps.focusOn(tester, 'explore-hero.art');
        await waitForIdle(binding, quiet: const Duration(seconds: 2));
        final pausedBefore = binding.requests.outside;
        final startedBeforePause = changes.started;
        await Future<void>.delayed(const Duration(seconds: 5));
        final paused = binding.requests.outside - pausedBefore;
        final startedWhilePaused = changes.started - startedBeforePause;
        reportPerf(binding, 'idle_explore_paused', {'requests_5s': paused});
        expect(
          paused,
          0,
          reason:
              'idle_explore_paused.requests_5s: the paused hero, its focused '
              'art, the rows and the posters are static once drawn',
        );
        expect(
          startedWhilePaused,
          0,
          reason:
              'focus shown on the art holds the hero still, though the window '
              'is as long as a dwell',
        );
      } finally {
        await explore.reset(app.container);
        await explore.close();
      }
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
