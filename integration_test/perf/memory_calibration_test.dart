// The calibration (plan 3B, Ruling 3B-24): whether the emulator's PSS counts
// the images the app decodes, which rule 13's checks read (OV3 D7, "The
// calibration"). It samples the app's memory at three steps of the kit's
// hero-and-rails screen (plan 3C, Ruling 3C-25), with the image cache set to
// 96 MiB first, so that nothing the screen decodes is evicted:
// - `bare`: kitPerfApp, the kit's TV shell, over an empty home;
// - `art`: KitHeroRailsPerfScreen, a hero of two slides over a rail of 20
//   posters, the rail focused, once the hero's first change has settled and
//   Right has been held to the last card, then 2 s at rest, so that the
//   backdrops' 4,096 px sources, which Skia decodes whole before it resizes
//   them, are gone (Ruling 3C-39). A two-slide hero precaches nothing (Ruling
//   3C-29), so no evicted precache's decode, untracked until it lands, can
//   skew the reading;
// - `freed`: the empty home again, then ArtworkMemoryPolicy.trimUnshown() and
//   2 s at rest.
// At `art` it reports memcal: decoded_mb, the bytes of the latest decode of
// each of the screen's URLs, width × height × 4 ÷ 2^20 summed, as
// decode_hero_rails.decoded_mb is made; cache_mb, the bytes the image cache
// holds; and live_images, the images it tracks as live. It fails unless the
// decode audit saw all 22 pictures, so that decoded_mb is the whole screen's.
//
// Once the app is idle on a step it prints `PERF_TOUR step=<name> budget=no`,
// then dwells 6 s, and it ends with `PERF_TOUR budget=done` and `PERF_TOUR
// done`: the memory tour's protocol (memory_tour_test.dart).
// tool/perf/memory_tour.sh reads the lines from logcat, and saves `dumpsys
// meminfo` 1.5 s after each step as meminfo-<step>.txt. No budget judges the
// steps, so the run passes on its drive, its kills, its process and its
// samples, and fails on this test's own expects, which it checks once
// `PERF_TOUR done` is out, so that every sample is taken whatever they find.
//
// The controller's rule: PSS counts the decodes when art − bare and art −
// freed, each a TOTAL PSS, are both at least 80 % of decoded_mb, and misses
// them when both are under 20 %. Between, it runs again; still between, it
// reads as missing, and rule 13 adds the suites' decoded bytes to the PSS each
// check reads. It runs at 1080p, then at 4K for a delta four times larger,
// unjudged.
//
// It samples with adb, so it runs on Android only, and only through
// memory_tour.sh --target, each run on a fresh boot with the run first, into a
// folder of its own (tool/perf/README.md, "The memory suites"). At 1080p,
// under tool/perf/at_1080p.sh:
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_calibration_test.dart \
//   --out build/perf-calibration-1080/memory_calibration.memory_tour.json
// ```
//
// At 4K, the TV emulator's own display, with no wrapper:
//
// ```
// bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_calibration_test.dart \
//   --out build/perf-calibration-4k/memory_calibration.memory_tour.json
// ```
//
// Each out file keeps the suite's own name, so that no folder of the suite's
// holds a memory_tour.json, which compare.dart reads as the tour's (Ruling
// 3B-64).
//
// The script's drive is the tour's: a profile build of the preview flavor,
// with --no-dds and --keep-app-running, and the app force-stopped at its end.
// The driver writes memcal to build/perf/memcal.perf.json, which the next run
// replaces: move it beside the run's samples. The live binding's default
// timeout is Timeout.none, so the test passes its own: 3 minutes, for bounded
// waits of about 90 s.

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:nightfall/nightfall.dart'
    show ArtworkDecodeAudit, ArtworkDecodeRecord, ArtworkMemoryPolicy, NfHero;
import 'package:sky_test/sky_test.dart' show expectFocus, hold;

import 'support/hero_changes.dart';
import 'support/hero_rails_screen.dart';
import 'support/kit_rail_screen.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the calibration samples the kit screen bare, with its art, and '
      'with its art freed', (tester) async {
    // The rail's cards, and the hero's slides, each with a picture of its own.
    const cards = 20;
    // Two slides hold both backdrops in their slots, live, and precache
    // nothing (Ruling 3C-29).
    const slides = 2;
    final served = await PosterServer.start(count: cards, backdrops: slides);
    addTearDown(served.close);
    await perfCacheManager.emptyCache();
    final cache = binding.imageCache;
    final (bytesBefore, entriesBefore) = (
      cache.maximumSizeBytes,
      cache.maximumSize,
    );
    addTearDown(
      () => ArtworkMemoryPolicy.configure(
        maxBytes: bytesBefore,
        maxEntries: entriesBefore,
      ),
    );
    // 96 MiB, so that nothing the screen decodes is evicted: at `art` the
    // cache holds every decode the audit saw.
    ArtworkMemoryPolicy.configure(maxBytes: 96 << 20);
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    final changes = HeroChanges.install();
    addTearDown(changes.uninstall);

    // bare: the kit's TV shell over an empty home.
    await tester.pumpWidget(
      kitPerfApp(cacheManager: perfCacheManager, home: const Scaffold()),
    );
    await waitForIdle(binding);
    print('PERF_TOUR step=bare budget=no');
    await realDelay(const Duration(seconds: 6));

    // art: the screen, once both backdrops and every poster have shown.
    await tester.pumpWidget(
      KitHeroRailsPerfScreen(
        posterBaseUrl: served.baseUrl,
        cacheManager: perfCacheManager,
        slides: slides,
        posters: cards,
      ),
    );
    // Under Reduce Motion the hero would not change slide, and its second
    // backdrop would never show.
    expectAnimationsOn(
      tester,
      find.byType(NfHero),
      why: "the hero's second backdrop would never show",
    );
    // The first change shows the second backdrop, from its slot.
    await changes.untilSettled(within: const Duration(seconds: 20));
    // As in the decode suite: the hold ends on the last card, each card on
    // screen long enough to show its picture.
    await hold(
      tester,
      'R',
      repeats: cards - 2,
      initialDelay: const Duration(milliseconds: 400),
      interval: const Duration(milliseconds: 200),
      wait: realDelay,
    );
    expectFocus('perf-rail.${cards - 1}');
    // 2 s at rest: Skia decodes each backdrop whole, at 4,096 px, before it
    // resizes it, and that source is gone by then (Ruling 3C-39).
    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    // The latest record of each of the screen's URLs: the decode that shows
    // it now.
    final latest = <String, ArtworkDecodeRecord>{
      for (final r in ArtworkDecodeAudit.records)
        if (r.url.startsWith(served.baseUrl)) r.url: r,
    };
    reportPerf(binding, 'memcal', {
      'decoded_mb': latest.values.fold<double>(
        0,
        (mb, r) => mb + r.decoded.width * r.decoded.height * 4 / (1 << 20),
      ),
      'cache_mb': cache.currentSizeBytes / (1 << 20),
      'live_images': cache.liveImageCount,
    });
    print('PERF_TOUR step=art budget=no');
    await realDelay(const Duration(seconds: 6));

    // freed: the empty home again, and what the cache kept let go.
    await tester.pumpWidget(
      kitPerfApp(cacheManager: perfCacheManager, home: const Scaffold()),
    );
    ArtworkMemoryPolicy.trimUnshown();
    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    print('PERF_TOUR step=freed budget=no');
    await realDelay(const Duration(seconds: 6));
    print('PERF_TOUR budget=done');
    print('PERF_TOUR done');

    // Once every sample is taken: a reading over a screen whose pictures did
    // not all show would set PSS against a decoded_mb short of the screen's.
    expect(
      latest.length,
      cards + slides,
      reason:
          'the audit saw ${latest.length} of $cards posters and $slides '
          'backdrops: a card scrolled out before its picture showed, the '
          'second backdrop never showed, or a fetch failed',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
