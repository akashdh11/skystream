// The memory check of Explore's Stremio page (plan 3S, Task 3S-13; rule 13):
// the real Explore over two made-up add-ons with eight rows, as Movies & Shows
// has (ExploreAddons.serveFull), two of them of wide pictures, served from the
// suite's own process on the loopback, their pictures the poster server's. It
// is `memory_explore_test`'s companion, and samples as that does, at four steps
// of the app's own life, each once it is idle on it:
// 1. `bare`: no sooner than 60 s after the start, the two add-ons added and
//    served; the shell at rest on Home, nothing of Explore built. So what an
//    add-on itself costs is in it, and no part of the page's;
// 2. `stremio-rest`: Explore chosen by its tab, in Stremio mode, as for a
// person
//    who left it there; row 1 shown, and each other row the page has built,
//    with their pictures; the hero on a slide; focus on row 1's first card;
//    idle;
// 3. `stremio-walked`: from row 1's first card, each of the eight rows entered
// on
//    its first card and waited for, since a catalog's row asks only once the
//    page rests on it; Right 6 cards and back, then Down to the next; then Up,
//    row by row, to row 1's first card; idle;
// 4. `library`: Library chosen, idle. At each it reports memstremio:
// <step>_decoded_mb, <step>_cache_mb, <step>_kept_mb and <step>_live, as
// memory_explore_test reports them (heldImagesOf). It expects stremio-rest to
// hold pictures, since a page whose pictures never came would read as a light
// one; and library's cache and live at 0, the trim.
//
// The controller judges it as memory_explore_test is judged (Ruling 3F-26), at
// 1080p on the TV-low emulator, two runs, each on a fresh boot with the run
// first and from a fresh install, each step's TOTAL PSS from its
// meminfo-<step>.txt plus its decoded_mb, against the same run's `bare`, on the
// two runs' mean:
// - `stremio-rest` within bare + 23.3 MB, and `stremio-walked` within bare + 31
//   MB: D7's 2 resident, 13 for Explore, and the image cache, 8.3 at rest and
//   TV-low's 16 MiB cap walked;
// - each beside the same step of memory_explore_test in the same round: the
//   page is Explore's own, so more than a few MB over it is this page's to
//   explain;
// - `library` within bare + 5 MB, read beside that suite's.
//
// It prints the memory tour's lines, so it runs on Android only and only
// through memory_tour.sh --target, on the TV-low emulator, in English, as the
// memory suites do (tool/perf/README.md, "The memory suites"). Anywhere else it
// fails at once, before any figure. In a finally, whatever it found, it takes
// the add-ons off, writes Explore's preferences back and stops its servers.
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_explore_stremio_test.dart \
//   --out build/perf-stremio-1080/memory_explore_stremio.memory_tour.json
// cp build/perf/memstremio.perf.json build/perf-stremio-1080/
// ```

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'dart:developer' show Timeline;

import 'package:flutter/widgets.dart' show Directionality, TextDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkDecodeAudit;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart' show focusedStopId, press;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/explore/application/explore_controller.dart'
    show exploreControllerProvider;
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExplorePage, ExploreRowStatus, ExploreRowView;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show ExploreRowSlot;

import 'support/explore_addons.dart';
import 'support/explore_steps.dart';
import 'support/held_images.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

/// How long after the start `bare` is sampled at the soonest (I8).
const _reclaimed = Duration(seconds: 60);

/// How long the add-ons may take to be served, and a page or a row to show.
const _showBound = Duration(seconds: 60);

/// How long a press may take for focus to land, frame by frame.
const _landBound = Duration(seconds: 5);

/// How far along each row the walk goes before it comes back, as
/// memory_explore_test's does (`exploreWalkAlong`).
const _along = 6;

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("The memory of Explore's Stremio page: bare, at rest, walked, and "
      'Library', (tester) async {
    final explore = await ExploreSteps.serve();
    addTearDown(explore.close);
    final addons = await ExploreAddons.serveFull(art: explore.addonArt);
    addTearDown(addons.close);
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    final app = await startApp(tester, binding, overrides: explore.overrides);
    expect(
      app.container.read(deviceFactsProvider).isTvLow &&
          Directionality.of(tester.element(find.byType(AppShell))) ==
              TextDirection.ltr,
      isTrue,
      reason:
          'memory_explore_stremio_test is a TV-low walk, left to right (Ruling '
          '3F-26): run it on the TV-low emulator, in English, through '
          'memory_tour.sh --target',
    );
    expectAnimationsOn(
      tester,
      find.byType(AppShell),
      why: "stremio-walked's reveals would jump, not glide",
    );
    final navigator = app.container.read(appNavigatorProvider);
    final cache = binding.imageLoads;
    late final HeldImages restImages;
    late final HeldImages libraryImages;
    try {
      // bare: the add-ons served, and Explore, which nothing has built yet, to
      // open on them; the shell at rest on Home, no sooner than 60 s after the
      // start.
      await addons.install(app.container);
      await pollUntil(
        () => addons.installed(app.container),
        within: _showBound,
        what: 'both add-ons to be served by the app',
      );
      await app.container
          .read(preferencesProvider)
          .set(PrefKeys.exploreMode, ExploreMode.stremio.name);
      await realDelay(
        _reclaimed - Duration(microseconds: Timeline.now - app.startedAt),
      );
      await waitForIdle(binding);
      final bareImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memstremio', {
        'bare_decoded_mb': bareImages.decodedMb,
        'bare_cache_mb': bareImages.cacheMb,
        'bare_kept_mb': bareImages.keptMb,
        'bare_live': bareImages.live,
      });
      print('PERF_TOUR step=bare budget=no');
      await realDelay(const Duration(seconds: 6));

      // stremio-rest: Explore by its tab, as a person first sees it.
      navigator.goTab(AppDestination.explore);
      await pollUntil(
        () => find.byType(ExploreScreen).evaluate().isNotEmpty,
        within: const Duration(seconds: 10),
        what: "Explore's screen",
      );
      await pollUntil(
        () => _shows(app.container),
        within: _showBound,
        what:
            "Explore's Stremio page: row 1 and each row it has built shown, and "
            'its hero on a slide',
      );
      final ids = [for (final row in _rowsOf(app.container)) row.id];
      expect(
        ids,
        hasLength(ExploreAddons.fullRows),
        reason:
            'a row for each catalog of the two add-ons, as many as TMDB '
            "mode has, so the walk is as long as memory_explore_test's",
      );
      await ExploreSteps.focusOn(tester, _card(ids.first, 0));
      await waitForIdle(binding);
      restImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memstremio', {
        'stremio_rest_decoded_mb': restImages.decodedMb,
        'stremio_rest_cache_mb': restImages.cacheMb,
        'stremio_rest_kept_mb': restImages.keptMb,
        'stremio_rest_live': restImages.live,
      });
      print('PERF_TOUR step=stremio-rest budget=no');
      await realDelay(const Duration(seconds: 6));

      // stremio-walked: each row entered on its first card and waited for,
      // Right 6 cards and back, then Down; then Up to row 1's first card.
      for (final id in ids) {
        if (id != ids.first) await _press(tester, 'D', _card(id, 0));
        await pollUntil(
          () => _rowsOf(
            app.container,
          ).any((row) => row.id == id && row.status == ExploreRowStatus.shown),
          within: _showBound,
          what: 'the row under focus to show its titles',
        );
        await tester.pump();
        for (var card = 1; card <= _along; card++) {
          await _press(tester, 'R', _card(id, card));
        }
        for (var card = _along - 1; card >= 0; card--) {
          await _press(tester, 'L', _card(id, card));
        }
      }
      for (final id in ids.reversed.skip(1)) {
        await _press(tester, 'U', _card(id, 0));
      }
      await waitForIdle(binding);
      final walkedImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memstremio', {
        'stremio_walked_decoded_mb': walkedImages.decodedMb,
        'stremio_walked_cache_mb': walkedImages.cacheMb,
        'stremio_walked_kept_mb': walkedImages.keptMb,
        'stremio_walked_live': walkedImages.live,
      });
      print('PERF_TOUR step=stremio-walked budget=no');
      await realDelay(const Duration(seconds: 6));

      // library: the switch, which trims what the cache keeps, and whose old
      // tab's images leave with it as it unmounts.
      navigator.goTab(AppDestination.library);
      await waitForIdle(binding);
      libraryImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memstremio', {
        'library_decoded_mb': libraryImages.decodedMb,
        'library_cache_mb': libraryImages.cacheMb,
        'library_kept_mb': libraryImages.keptMb,
        'library_live': libraryImages.live,
      });
      print('PERF_TOUR step=library budget=no');
      await realDelay(const Duration(seconds: 6));
      print('PERF_TOUR budget=done');
      print('PERF_TOUR done');
    } finally {
      await addons.remove(app.container);
      await explore.reset(app.container);
      await addons.close();
      await explore.close();
    }
    app.restore();

    // Once every sample is taken, whatever these find.
    expect(
      restImages.decodedMb,
      greaterThan(0),
      reason:
          'memstremio.stremio_rest_decoded_mb: the page showed none of its '
          'pictures, so what was measured is no page a person sees',
    );
    expect(
      libraryImages.cacheMb,
      0,
      reason:
          'memstremio.library_cache_mb: the image cache kept '
          '${libraryImages.cacheMb} MiB after the switch to Library, which '
          'shows no art',
    );
    expect(
      libraryImages.live,
      0,
      reason:
          'memstremio.library_live: ${libraryImages.live} images were still '
          "live after the switch, so Explore's decodes outlived its unmount",
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}

/// The stop of the card [index] of the row [id] on Stremio's page.
String _card(String id, int index) => 'explore-stremio.$id.$index';

/// The page's rows, read while Explore shows; none in a state of the page's.
List<ExploreRowView> _rowsOf(ProviderContainer container) =>
    switch (container.read(exploreControllerProvider).body) {
      ExplorePage(:final rows) => rows,
      _ => const [],
    };

/// Whether Explore shows Stremio's page at rest: row 1 and each row the page
/// has built shown, and its hero on a slide. The page asks both itself.
bool _shows(ProviderContainer container) {
  final view = container.read(exploreControllerProvider);
  final body = view.body;
  if (view.mode != ExploreMode.stremio || body is! ExplorePage) return false;
  final built = {
    for (final slot
        in find.byType(ExploreRowSlot, skipOffstage: false).evaluate())
      (slot.widget as ExploreRowSlot).row.id,
  };
  return body.rows.isNotEmpty &&
      body.hero.slides.isNotEmpty &&
      body.rows.first.status == ExploreRowStatus.shown &&
      body.rows.every(
        (row) =>
            !built.contains(row.id) || row.status == ExploreRowStatus.shown,
      );
}

/// Presses [key], then pumps a frame at a time until focus is on [stopId],
/// within [_landBound].
Future<void> _press(WidgetTester tester, String key, String stopId) async {
  await press(tester, key);
  final clock = Stopwatch()..start();
  while (focusedStopId() != stopId) {
    if (clock.elapsed > _landBound) {
      throw TestFailure(
        'Timed out after ${_landBound.inSeconds} s waiting for focus to land '
        'on $stopId after $key: it is on ${focusedStopId() ?? 'no stop'}.',
      );
    }
    await tester.pump();
  }
}
