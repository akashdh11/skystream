// The trim's proof (plan 3B, Ruling 3B-25): the tab switch's trim (Ruling
// 3B-20), proved on the real app. D7 asks for a tab with known decodes, a
// switch away, and a reading. Home, Explore and Library have no art of their
// own yet (F§5.5), so the app starts through startApp with one more root
// override: gridSourceProvider gives every grid PerfGridSource, the 40
// posters of the test's PosterServer on one page. They are the first posters
// a suite loads through the app's own artwork client, rather than
// perfCacheManager. Four steps:
// 1. `home`: Home chosen, then at rest;
// 2. `grid`: the grid page pushed on Home, openGrid of
//    ProviderSectionGrid('perf', 'posters', name: 'Posters'), Down held from
//    its first row through every row and Up back, at 200 ms a row, then idle;
// 3. `library`: Library chosen, then idle;
// 4. `home-again`: Home chosen again, its stack and its grid page built again,
//    the posters read from disk.
// It reports trim: grid_cache_mb and grid_live, the bytes the image cache
// holds and the images it tracks as live at `grid`, and after_cache_mb and
// after_live, the same at `library`. It expects the grid's two above 0, and
// all 40 of the server's posters loaded, which only the override gives the
// grid: with nothing decoded both after figures would read 0 anyway, so a run
// whose posters never loaded cannot pass (Ruling 3B-34, N3). It expects both
// after figures at 0: by the end of the switch the old tab's decodes have
// left the cache. The controller reads PSS at `grid` against `library` beside
// them.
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
// It samples with adb, so it runs on Android only, and only through
// memory_tour.sh --target, on the TV emulator, where the grid page's first
// focus lands on its first card, on a fresh boot with the run first, into a
// folder of its own, at 1080p under tool/perf/at_1080p.sh as Phase 3's TV
// checks run (tool/perf/README.md, "The memory suites"):
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_trim_test.dart \
//   --out build/perf-trim-1080/memory_trim.memory_tour.json
// cp build/perf/trim.perf.json build/perf-trim-1080/
// ```
//
// The out file keeps the suite's own name, so that its folder holds no
// memory_tour.json, which compare.dart reads as the tour's (Ruling 3B-64).
// The script's drive is the tour's: a profile build of the preview flavor,
// with --no-dds and --keep-app-running, and the app force-stopped at its end.
// The driver writes trim to build/perf/trim.perf.json, which the next run
// replaces: the copy above keeps it beside the run's samples (Ruling 3B-65). The live binding's default
// timeout is Timeout.none, so the test passes its own: 5 minutes, for bounded
// waits of about 190 s, 56 s of them the start-up's.

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart'
    show SliverGrid, SliverGridDelegateWithFixedCrossAxisCount;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfPosterGrid;
import 'package:sky_core/sky_core.dart'
    show AppDestination, ProviderSectionGrid;
import 'package:sky_test/sky_test.dart' show expectFocus, focusedStopId, hold;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;

import 'support/perf_binding.dart';
import 'support/perf_grid_source.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the trim: a grid of posters on Home, a switch to Library, and '
      'Home again', (tester) async {
    final posters = await PosterServer.start(count: 40);
    addTearDown(posters.close);
    // Every grid's source, whatever its target: the server's 40 posters.
    final source = PerfGridSource(posters.baseUrl);
    final app = await startApp(
      tester,
      binding,
      overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
    );
    expectAnimationsOn(tester, find.byType(AppShell));
    final navigator = app.container.read(appNavigatorProvider);
    final cache = binding.imageCache;

    // home: Home at rest, with no art of its own.
    navigator.goTab(AppDestination.home);
    await waitForIdle(binding);
    print('PERF_TOUR step=home budget=no');
    await realDelay(const Duration(seconds: 6));

    // grid: the grid page on Home, each of its rows shown.
    unawaited(
      navigator.openGrid(
        const ProviderSectionGrid('perf', 'posters', name: 'Posters'),
      ),
    );
    // On a TV the page's first focus lands on its first card once page 0
    // has landed.
    await pollUntil(
      () => focusedStopId() == 'grid.0',
      within: const Duration(seconds: 15),
      what: "the grid page, with its first card focused",
    );
    await waitForIdle(binding);
    // The rows as the grid lays them out: 6 columns on a TV, so 7 rows.
    final grid = tester.widget<SliverGrid>(
      find.descendant(
        of: find.byType(NfPosterGrid),
        matching: find.byType(SliverGrid),
      ),
    );
    final columns =
        (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount;
    final rows = (source.count + columns - 1) ~/ columns;
    // The key going down moves focus one row, and each repeat one more, so
    // with rows - 2 repeats the hold ends on the last row, and Up's on the
    // first. A repeat every 200 ms leaves each row on screen long enough to
    // show its posters.
    await hold(
      tester,
      'D',
      repeats: rows - 2,
      initialDelay: const Duration(milliseconds: 400),
      interval: const Duration(milliseconds: 200),
      wait: realDelay,
    );
    // The grid builds its rows as they scroll in, so a hold that moved
    // nothing would leave the rows under the first screenful unloaded.
    expectFocus('grid.${(rows - 1) * columns}');
    await hold(
      tester,
      'U',
      repeats: rows - 2,
      initialDelay: const Duration(milliseconds: 400),
      interval: const Duration(milliseconds: 200),
      wait: realDelay,
    );
    expectFocus('grid.0');
    await waitForIdle(binding);
    final gridCacheMb = cache.currentSizeBytes / (1 << 20);
    final gridLive = cache.liveImageCount;
    // The server's posters the app loaded, by URL: PerfGridSource's, which
    // only the override gives the grid. A load's label is its URL, then its
    // resize (CountingImageCache).
    final loaded = {
      for (final label in binding.imageLoads.loadsByLabel.keys)
        if (label.startsWith('${posters.baseUrl}/poster/'))
          label.split(' ').first,
    };
    reportPerf(binding, 'trim', {
      'grid_cache_mb': gridCacheMb,
      'grid_live': gridLive,
    });
    print('PERF_TOUR step=grid budget=no');
    await realDelay(const Duration(seconds: 6));

    // library: the switch, which trims what the cache keeps as it is built,
    // and whose old tab's images leave with it as it unmounts (Ruling 3B-20).
    navigator.goTab(AppDestination.library);
    await waitForIdle(binding);
    final afterCacheMb = cache.currentSizeBytes / (1 << 20);
    final afterLive = cache.liveImageCount;
    reportPerf(binding, 'trim', {
      'after_cache_mb': afterCacheMb,
      'after_live': afterLive,
    });
    print('PERF_TOUR step=library budget=no');
    await realDelay(const Duration(seconds: 6));

    // home-again: Home's stack comes back whole, its grid page built again
    // and its posters read from disk.
    navigator.goTab(AppDestination.home);
    await pollUntil(
      () => find.byType(NfPosterGrid).evaluate().isNotEmpty,
      within: const Duration(seconds: 15),
      what: "Home's grid page, built again",
    );
    await waitForIdle(binding);
    print('PERF_TOUR step=home-again budget=no');
    await realDelay(const Duration(seconds: 6));
    print('PERF_TOUR budget=done');
    print('PERF_TOUR done');
    app.restore();

    // Once every sample is taken, whatever these find.
    expect(
      loaded,
      hasLength(source.count),
      reason:
          'the app loaded ${loaded.length} of the server\'s ${source.count} '
          'posters for the grid: without the override the grid has no '
          'posters, and a hold that skipped rows leaves some unloaded',
    );
    expect(
      gridCacheMb,
      greaterThan(0),
      reason: 'trim.grid_cache_mb: the grid decoded nothing',
    );
    expect(
      gridLive,
      greaterThan(0),
      reason: 'trim.grid_live: the grid shows no picture',
    );
    expect(
      afterCacheMb,
      0,
      reason:
          'trim.after_cache_mb: the image cache kept $afterCacheMb MiB after '
          'the switch to Library, which shows no art',
    );
    expect(
      afterLive,
      0,
      reason:
          'trim.after_live: $afterLive images were still live after the '
          "switch, so the old tab's decodes outlived its unmount",
    );
  }, timeout: const Timeout(Duration(minutes: 5)));
}
