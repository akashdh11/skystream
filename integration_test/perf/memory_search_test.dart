// Search's memory check (plan 3G, Ruling 3G-24, its steps as Ruling 3G-103
// amends them; rule 13): the real Search over SearchSteps' synthetic set, five
// SkyStream packages of one provider each and a Stremio add-on, each with a run
// of posters of its own on a poster server of 105, so that no two of their
// cards share a poster (Ruling 3G-109, as Ruling 3G-111 amends it), and two
// Nuvio scrapers, whose one entry is TMDB's section, searched over TMDB's
// stand-in with a made-up key, its posters on the poster server's TMDB route;
// all served from the suite's own process on the loopback, and put on the app
// by startApp's overrides (tmdbClientOverrideOf, Ruling 3G-23). It is sampled
// at five steps of the app's own life, each once it is idle on it:
// 1. `bare`: no sooner than 60 s after the start (I8), so the first Home's
//    start-up mapping is reclaimed from every step, which "Other mmap" is
//    within the tour's first minute (OV3 D7); the set installed and each
//    package's runtime warmed by one search from Search's sources, nothing of
//    Search built: the shell at rest on Home;
// 2. `search-rest`: the 10 made-up recents written through the store, Search
//    shown, then the text typed and its suggestions in, past
//    kSearchSuggestionDelay, with no submit. On a TV, "stand", lower-cased,
//    is typed through U3's letter grid with the D-pad, as a person types it
//    there (plan 3T, Ruling 3T-16): focus on the field, Down onto the grid's
//    a, then each key's presses and its OK (sky_test's letterGridPresses).
//    Off a TV, "Stand" is typed in place, the state Ruling 3G-103(1) chose.
//    The panel shows the 4 recents that match it, then the stand-in's
//    suggestions, on a TV in the results column beside the grid. The step
//    waits for the panel's text to be what it typed, with both in, their
//    rows mounted;
// 3. `search-results`: "Stand-in" submitted and settled, every section with
//    results, TMDB's among them, and the list built: about three sections in
//    view, 2K's search-template's shape;
// 4. `search-walked`: shaped as home-walked: from the first section's first
//    card, each section entered, Right 6 cards and back, then Down to the
//    next, a section of fewer than 7 cards, the add-on's 5, walked to its end
//    tile and back; then Up to the first section's first card; idle. On
//    TV-low, Down or Up into a section the list hasn't built jumps the list
//    there, and enters it once a frame has built it (Task 3G-15b). Each press
//    is sky_test's press, its frames pumped until focus lands, never a
//    wall-clock sleep (Ruling 3G-103(2));
// 5. `library`: Library chosen, idle.
// At each it reports memsearch: <step>_decoded_mb, <step>_cache_mb,
// <step>_kept_mb and <step>_live, as memory_home_test reports them
// (heldImagesOf, support/held_images.dart, tested on the host), and
// <step>_search_kept_kb, what Search's holder keeps, read without asking it
// anything (searchResultsBytesOf; Ruling 3G-7's return), 0 while nothing has
// built it. A step's name has underscores in its keys, as search_walked. It
// expects library's cache and live at 0, the trim, and search-walked's cache
// above 0, a walk that filled it.
//
// The controller judges it (rule 13; Ruling 3G-24) at 1080p on the TV-low
// emulator, two runs, each on a fresh boot with the run first and from a fresh
// install (M19), each step's TOTAL PSS from its meminfo-<step>.txt plus its
// decoded_mb, sampled 1.5 s after its line, against the same run's `bare`, on
// the two runs' mean, as Ruling 3E-72 did, with the absolute figure read beside
// it (3B's 1080p base: search 199.9 MB, search-template 186.1 MB):
// - `search-rest` within bare + 5 MB: D7's 2 resident and 3 for Search at
//   rest;
// - `search-results` within bare + 8 MB: 2, and 6 with results;
// - `search-walked` within bare + 24 MB: 2, 6 and TV-low's 16 MiB cap;
// - `library` within bare + 5 MB, read beside 3E's 9.4 to 15.0 MB and 3H's
//   13.77 to 18.16 MB above bare: a finding only if it goes past them.
// The walk overfills the cap (Ruling 3G-109, as Ruling 3G-111 amends it): one
// TV poster decodes to 224×336 px at DPR 2, 0.287 MiB, and 55 fill the 16 MiB
// cap; a Right-6 walk builds about 13 cards a rail; five packages give about 83
// distinct posters, about 23.8 MiB, some 1.5 times the cap: the five's 13 each,
// the add-on's 5 and TMDB's 13, no two sharing a poster. Shared posters
// couldn't fill the cap, and search-walked's line would pass by construction.
// A boot's own bare (184.0 to 189.3 MB in 3E's and 3H's runs) so shifts no
// line. A line still over is Ruling 3E-24's last rung: a finding for the
// owner, with the readings, beside D7's levers 3 and 4. Each search writes
// one history row (Task 3G-7, M9): search-results' submit writes "Stand-in"'s,
// which the store folds to its front, so nothing grows; a known change, not a
// regression.
//
// Once the app is idle on a step it prints `PERF_TOUR step=<name> budget=no`,
// then dwells 6 s, and it ends with `PERF_TOUR budget=done` and `PERF_TOUR
// done`: the memory tour's protocol (memory_tour_test.dart). SearchSteps'
// steps print the step lines, and the suite the last two.
// tool/perf/memory_tour.sh reads the lines from logcat, and saves `dumpsys
// meminfo` 1.5 s after each step as meminfo-<step>.txt. No budget judges the
// steps, so the run passes on its drive, its kills, its process and its
// samples, and fails on this test's own expects, which it checks once
// `PERF_TOUR done` is out, so that every sample is taken whatever they find.
// Right after the start it checks that the extension state is fresh
// (expectFreshExtensionState), so the set's seven entries are Search's alone,
// and fails naming what is not. SearchSteps takes the set and the history
// rows its steps wrote off the app in a finally, whatever the test found, so
// the runs after it start fresh (M12), and stops its servers in a tear-down
// registered as soon as they are up (M6).
//
// It samples with adb, so it runs on Android only, and only through
// memory_tour.sh --target, on the TV-low emulator, on a fresh boot with the
// run first, into a folder of its own, at 1080p under tool/perf/at_1080p.sh
// as Phase 3's TV checks run (tool/perf/README.md, "The memory suites"):
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_search_test.dart \
//   --out build/perf-search-1080/memory_search.memory_tour.json
// cp build/perf/memsearch.perf.json build/perf-search-1080/
// ```
//
// The out file keeps the suite's own name, so that its folder holds no
// memory_tour.json, which compare.dart reads as the tour's (Ruling 3B-64).
// The script's drive is the tour's: a profile build of the preview flavor,
// with --no-dds and --keep-app-running, and the app force-stopped at its end.
// The driver writes memsearch to build/perf/memsearch.perf.json, which the
// next run replaces: the copy above keeps it beside the run's samples (Ruling
// 3B-65). The live binding's default timeout is Timeout.none, so the test
// passes its own: 10 minutes, inside the script's deadline.

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkDecodeAudit;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;

import '../support/plain_app.dart' show expectFreshExtensionState;
import 'support/held_images.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/search_steps.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("Search's memory: bare, Search at rest with its recents and "
      'suggestions, with results and walked, and Library', (tester) async {
    final search = await SearchSteps.start();
    addTearDown(search.close);
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    final app = await startApp(
      tester,
      binding,
      plainOrigins: search.plainOrigins,
      overrides: search.orderedOverrides,
    );
    // Under Reduce Motion the walk's reveals would jump rather than glide, a
    // walk no person's TV makes.
    expectAnimationsOn(
      tester,
      find.byType(AppShell),
      why: "search-walked's reveals would jump, not glide",
    );
    // Nothing installed before the set: its seven entries are Search's alone,
    // and a search reaches no host but the loopback's.
    await expectFreshExtensionState(app.container);
    late final HeldImages walkedImages;
    late final HeldImages libraryImages;
    try {
      // bare: the set installed and warmed, nothing of Search built, no
      // sooner than 60 s after the start.
      await search.install(app.container);
      await search.warm();
      await search.bare(binding, startedAt: app.startedAt);
      // search-rest: the 10 recents in the store, then the text typed and its
      // suggestions in: on a TV "stand" through the letter grid with the
      // D-pad (Ruling 3T-16), off a TV "Stand" in place (Ruling 3G-103(1)).
      await search.rest(tester, binding);
      // search-results: "Stand-in" submitted and settled, the list built.
      await search.results(binding);
      // search-walked: every section walked, Right 6 and back, then Down;
      // then Up to the first section's first card (Ruling 3G-103(2)).
      walkedImages = await search.walked(tester, binding);
      // library: the switch, which trims what the cache keeps, and whose old
      // tab's images leave with it as it unmounts (plan 3B, Ruling 3B-20).
      libraryImages = await search.library(binding);
      print('PERF_TOUR budget=done');
      print('PERF_TOUR done');
    } finally {
      await search.remove();
    }
    app.restore();

    // Once every sample is taken, whatever these find.
    expect(
      walkedImages.cacheMb,
      greaterThan(0),
      reason: 'memsearch.search_walked_cache_mb: the walk decoded nothing',
    );
    expect(
      libraryImages.cacheMb,
      0,
      reason:
          'memsearch.library_cache_mb: the image cache kept '
          '${libraryImages.cacheMb} MiB after the switch to Library, which '
          'shows no art',
    );
    expect(
      libraryImages.live,
      0,
      reason:
          'memsearch.library_live: ${libraryImages.live} images were still '
          "live after the switch, so Search's decodes outlived its unmount",
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}
