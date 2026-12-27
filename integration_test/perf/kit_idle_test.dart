// Idle on a device: a control that shows the frame-request counter sees a
// spinner's requests and none on a static tree, and the kit's rail, which must
// ask for no frame while nothing changes (idle_kit.requests_5s). Then the
// kit's hero-and-rails screen (plan 3C, Ruling 3C-25), its hero of two
// backdrops over a rail of 20 posters, in two tests:
// - With the rail focused, the hero rotates. A slide change runs from its
//   start to its settled, the frame after its fade's last (Rulings 3C-3 and
//   3C-30), and the screen must ask for no frame outside one
//   (idle_kit_hero.requests_5s), with one change per 5 s at most
//   (idle_kit_hero.transitions_per_5s). The test checks itself: at least one
//   change in its window, each settled in the frame after its fade's last
//   (M5), and every change that started in it settled, in it or, for one
//   still open at its end, just after (Rulings 3C-65 and 3C-66). It reports
//   its metrics only once those checks have passed.
// - With the hero focused at launch, it is paused before anything is armed:
//   it asks for no frame (idle_kit_hero_paused.requests_5s) and fetches its
//   own backdrop alone (idle_kit_hero_paused.backdrop_fetches; Ruling 3C-31).
// The driver, test_driver/perf_driver.dart, writes the reported metrics to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout
// is Timeout.none, so each test passes its own. Phase 3's TV checks also run
// it at 1080p (tool/perf/README.md, "At 1080p").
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
//   --target integration_test/perf/kit_idle_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/kit_idle_test.dart -d macos
// ```

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfHero, NfRail;

import 'support/hero_changes.dart';
import 'support/hero_rails_screen.dart';
import 'support/kit_rail_screen.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';
import 'support/rotating_window.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    'the request counter sees a spinner, and nothing on a static tree',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Center(child: Text('static'))),
      );
      await waitForIdle(binding);
      final still = binding.requests.total;
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(
        binding.requests.total - still,
        0,
        reason: 'a static tree asks for no frame',
      );
      // A spinner asks for each frame it draws, so its requests follow the
      // frames the device manages to draw, however few: a software-rendered
      // 4K emulator draws about 14 a second.
      var drawn = 0;
      var counting = false;
      binding.addPersistentFrameCallback((_) {
        if (counting) drawn++;
      });
      await tester.pumpWidget(
        const MaterialApp(home: Center(child: CircularProgressIndicator())),
      );
      final spinning = binding.requests.total;
      counting = true;
      await Future<void>.delayed(const Duration(seconds: 1));
      counting = false;
      final requests = binding.requests.total - spinning;
      expect(
        requests,
        greaterThan(0),
        reason: 'a counter that sees no request would pass every idle test',
      );
      expect(
        requests,
        greaterThanOrEqualTo(drawn - 2),
        reason:
            'the spinner asked for each of the $drawn frames drawn in that '
            'second, and a counter that misses requests would pass idle tests '
            'it should fail',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('the kit rail asks for no frame while nothing changes', (
    tester,
  ) async {
    final posters = await PosterServer.start();
    addTearDown(posters.close);
    await perfCacheManager.emptyCache();
    await tester.pumpWidget(
      KitRailPerfScreen(
        posterBaseUrl: posters.baseUrl,
        cacheManager: perfCacheManager,
      ),
    );
    // Under Reduce Motion a kit animation that respects it would stop, and
    // the rail would read idle when it is not.
    expectAnimationsOn(
      tester,
      find.byType(NfRail),
      why: 'an animation it stops would read as idle',
    );
    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    final before = binding.requests.total;
    await Future<void>.delayed(const Duration(seconds: 5));
    final requests = binding.requests.total - before;
    reportPerf(binding, 'idle_kit', {'requests_5s': requests});
    expect(
      requests,
      0,
      reason:
          'the focused TV card, its ring and the posters are static once '
          'drawn',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets(
    'the kit hero rotating over a rail asks for no frame outside its slide '
    'changes, and changes once every 5 s',
    (tester) async {
      final posters = await PosterServer.start(count: 20, backdrops: 2);
      addTearDown(posters.close);
      await perfCacheManager.emptyCache();
      final changes = HeroChanges.install();
      addTearDown(() {
        changes.uninstall();
        binding.excluding = null;
      });
      // What is asked for from a change's start to its settled is the
      // change's.
      binding.excluding = () => changes.changing;
      await tester.pumpWidget(
        KitHeroRailsPerfScreen(
          posterBaseUrl: posters.baseUrl,
          cacheManager: perfCacheManager,
        ),
      );
      // Under Reduce Motion the hero does not rotate, and the screen would
      // read idle with nothing left out.
      expectAnimationsOn(
        tester,
        find.byType(NfHero),
        why: 'a hero it holds still would read as idle',
      );
      // The first change: its dwell, once first focus has landed, and the
      // next backdrop's precache. From its end both slots hold their
      // backdrops, so every later change shows a decode the hero holds, and
      // nothing is fetched, precached or evicted outside a change.
      await changes.untilSettled(within: const Duration(seconds: 20));
      // At once: the hero pauses after a minute with no key or pointer event,
      // and this window ends about 16 s after the pump. The window checks
      // itself before it gives its counts (support/rotating_window.dart,
      // which Home's idle suite shares): at least one change in it, each
      // settled in the frame after its fade's last (M5), and every change
      // that started in it settled, in it or, for one still open at its end,
      // just after (Rulings 3C-65 and 3C-66).
      final window = await rotatingWindow(binding, changes);
      final outside = window.outside;
      final transitions = window.transitions;
      final per5s = window.per5s;
      // The metrics, once the window has passed its own checks (Ruling
      // 3C-66, n2): a window that fails them reports nothing for
      // tool/perf/compare.dart to judge.
      reportPerf(binding, 'idle_kit_hero', {
        'requests_5s': outside * per5s,
        'transitions_per_5s': transitions * per5s,
      });
      expect(
        outside,
        0,
        reason:
            'idle_kit_hero.requests_5s: the focused card, the posters and the '
            'hero between its slide changes are static',
      );
      expect(
        transitions * per5s,
        lessThanOrEqualTo(1),
        reason: 'idle_kit_hero.transitions_per_5s: one change every 5 s',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'the kit hero focused at launch is paused: it asks for no frame, and '
    'fetches its own backdrop alone',
    (tester) async {
      final posters = await PosterServer.start(count: 20, backdrops: 2);
      addTearDown(posters.close);
      // Emptied, so each backdrop the hero shows or precaches is a fetch the
      // server counts.
      await perfCacheManager.emptyCache();
      final changes = HeroChanges.install();
      addTearDown(() {
        changes.uninstall();
        binding.excluding = null;
      });
      binding.excluding = () => changes.changing;
      await tester.pumpWidget(
        KitHeroRailsPerfScreen(
          posterBaseUrl: posters.baseUrl,
          cacheManager: perfCacheManager,
          focus: KitHeroRailsFocus.hero,
        ),
      );
      // Under Reduce Motion the hero is paused whatever its focus does.
      expectAnimationsOn(
        tester,
        find.byType(NfHero),
        why: 'it would hold the hero still in place of its focus',
      );
      await waitForIdle(binding, quiet: const Duration(seconds: 2));
      final before = binding.requests.outside;
      await Future<void>.delayed(const Duration(seconds: 5));
      final requests = binding.requests.outside - before;
      final fetches = posters.backdropRequests;
      reportPerf(binding, 'idle_kit_hero_paused', {
        'requests_5s': requests,
        'backdrop_fetches': fetches,
      });
      expect(
        requests,
        0,
        reason:
            'the paused hero, its focused art, the rail and the posters are '
            'static once drawn',
      );
      expect(
        changes.started,
        0,
        reason:
            'focus shown in the hero holds it still, though more than a 5 s '
            'dwell has passed since the pump',
      );
      expect(
        fetches,
        1,
        reason:
            'the hero fetched its own backdrop alone: first focus landed '
            'before anything was armed, so the next one was never precached '
            '(Ruling 3C-31)',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
