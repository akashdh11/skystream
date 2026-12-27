// Home's memory check (plan 3E, Ruling 3E-20; rule 13): the real Home over
// HomeSteps' package, its home 12 sections of 20 titles under a hero of 7
// backdrops. Since plan 3H (Ruling 3H-15) it has the synced row, "Synced from
// Trakt", too: SyncedSteps, Trakt's stand-in holding 23 paused titles, of
// which the row shows 20, their posters on a poster server of its own, served
// from the suite's own process and put on the app by startApp's overrides,
// signed out until `home` is sampled, so that neither the base nor 3E's step
// holds the row. It is sampled at six steps of the app's own life, each once
// it is idle on it:
// 1. `bare`: no sooner than 60 s after the start (I8), so the first Home's
//    start-up mapping is reclaimed from every step, which "Other mmap" is
//    within the tour's first minute (OV3 D7); the package installed and its
//    runtime warmed by one home, nothing chosen, signed out: Home's select
//    state, static, with no row;
// 2. `home`: the package chosen and the feed loaded, at rest, signed out: 3E's
//    step as it was; on a TV the hero's art focused, the hero paused, one
//    backdrop;
// 3. `home-synced`: signed in (signIn), and the synced row shown
//    (untilShown), at rest, a TV's focus on the hero's art as at `home`;
// 4. `home-rotating`: row 1's first card focused, the synced row's,
//    home-synced.0, so the hero rotates, once a change has settled, so the
//    next backdrop waits in the cache;
// 5. `home-walked`: the synced row walked first, Right 6 cards and back; then
//    each provider row entered, Right 6 cards and back, then Down to the next;
//    then Up to the synced row's first card; idle;
// 6. `library`: Library chosen, idle.
// At each it reports memhome: <step>_decoded_mb, the bytes decoded and held,
// shown or cached, each image once: the image cache's own bytes, and each
// image live but no longer held by the cache (statusForKey: live and not kept
// alive) at its latest decode's size in the decode audit, width × height × 4
// ÷ 2^20, the cache keeping each load's key with its label, which holds the
// URL (CountingImageCache.labelsByKey); beside it <step>_cache_mb, the cache's
// own bytes; <step>_kept_mb, the bytes of the images the cache keeps that are
// no longer live (statusForKey: kept alive and not live), each at its latest
// decode's size, which nothing on screen shows (plan 3H, Ruling 3H-43); and
// <step>_live, the images it tracks as live. heldImagesOf
// (support/held_images.dart, tested on the host) counts all four. A step's
// name has underscores in its keys, as home_walked. A sum of every decode the
// walk made would count those the cache let go. It expects library's cache
// and live at 0, the trim, and home-walked's cache above 0, a walk that
// filled it.
//
// The controller judges it (rule 13; Ruling 3H-16) at 1080p on the TV
// emulator, two runs, each on a fresh boot with the run first and from a
// fresh install (M19), each step's TOTAL PSS from its meminfo-<step>.txt plus
// its decoded_mb:
// - `home`, signed out, within bare + 2 + 13 MB: 3E's line, the resident row
//   and 3E's share of Home's 14, read again on 3H's tree;
// - `home-synced` within bare + 2 + 14 MB: the resident row and Home's share,
//   3E's 13 and 3H's 1; and 3H's share, `home-synced` less `home`, less the
//   growth of kept_mb between them (Ruling 3H-43), a difference inside one
//   run, free of the emulator's ±3 to 5 MB between boots, read against D7's
//   1 MB;
// - `home-rotating` within bare + 2 + 14 + 8.3;
// - `home-walked` within 220 MB, spec §7's tour budget, the binding line; and
//   within library + 2 + 14 + 16, the cache's cap when walked on TV-low since
//   lever 2 (`kTvLowImageCacheMb`), a loose line, since it counts the shown
//   images twice;
// - `library` read beside 3E's finding, 9.4 to 15.0 MB above bare (Ruling
//   3E-72): a reading past that range is a finding of 3H's, one within it
//   3I's still; and its PSS within 5 MB of bare's, the next step back at its
//   base.
// It is judged as Ruling 3E-72 judges: met when one run is within every line
// and the two runs' mean within each, the other run's excesses inside the
// emulator's spread; 3H's share on the two runs' mean. On TV-low the synced row
// is row 1, in view where the first provider row was, and no provider rail is
// built at rest (Ruling 3H-21): the row's landing lets the first provider rail
// go, but its posters stay in the image cache, kept for a scroll back (1F
// Ruling 18), and the row's posters are decoded beside them: `home-synced`'s
// decoded_mb holds both, the rail's posters still counted (about 2.3 MB, the
// final review's estimate, unmeasured until the round), and kept_mb grows by
// them. 3H's share is therefore read as `home-synced` less `home`, less the
// growth of kept_mb (Ruling 3H-43): PSS's rise by the row's data, the TMDB
// answers' parse and the sync's code, and the row's posters in the rail's
// place, 3H's 1 MB. A person signed in never holds the kept posters:
// their hint reserves the slot from Home's first showing, so the first
// provider rail is never built. `home-walked` is the cache at its 16 MiB cap
// and the images shown at the walk's end, the hero's backdrop and the synced
// row's posters: about 3E's 218.1 MB plus 3H's share, inside 220 by under a
// megabyte on the mean, the line the round is likeliest to find over. Over a
// line, D7's levers 1 and 2 being pulled already and lever 1 now holding with
// the row, Ruling 3E-24's last rung stands: a finding the exit records for the
// owner, with the readings, beside D7's levers 3 and 4, the owner's and spec
// §7's (N4). Since 3H's share is read inside one run, a share past 1 MB is
// 3H's own excess, named in that finding. A `home-synced` less `home` past
// 1 MB has these likeliest causes, in order (N4): the kept posters, which the
// growth of kept_mb reads and the share takes out; then the stand-ins
// answering inside the app's process, Trakt's, TMDB's and the poster server,
// which no person's app holds; then the TMDB answers' parse, whose fix, a
// poster read without details' appended images
// (`append_to_response: external_ids,images`, sky_data's tmdb_client.dart:266),
// costs sharing 3K's stored answer.
//
// Once the app is idle on a step it prints `PERF_TOUR step=<name> budget=no`,
// then dwells 6 s, and it ends with `PERF_TOUR budget=done` and `PERF_TOUR
// done`: the memory tour's protocol (memory_tour_test.dart).
// tool/perf/memory_tour.sh reads the lines from logcat, and saves `dumpsys
// meminfo` 1.5 s after each step as meminfo-<step>.txt. No budget judges the
// steps, so the run passes on its drive, its kills, its process and its
// samples, and fails on this test's own expects, which it checks once
// `PERF_TOUR done` is out, so that every sample is taken whatever they find.
// Right after the start it checks that no earlier run left Continue watching
// rows on the install, which would move Home's first provider row down
// (expectContinueWatchingEmpty, Ruling 3E-64(b)), and fails naming them.
// HomeSteps' package comes off the app in a finally, whatever the test found,
// so the runs after it start unchosen (M12); in the same finally SyncedSteps
// notes Home's synced-row hint false, so the next run's Home reserves no slot
// for the row, and stops its servers (M6).
//
// It samples with adb, so it runs on Android only, and only through
// memory_tour.sh --target, on the TV emulator, on a fresh boot with the run
// first, into a folder of its own, at 1080p under tool/perf/at_1080p.sh as
// Phase 3's TV checks run (tool/perf/README.md, "The memory suites"):
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_home_test.dart \
//   --out build/perf-home-1080/memory_home.memory_tour.json
// cp build/perf/memhome.perf.json build/perf-home-1080/
// ```
//
// The out file keeps the suite's own name, so that its folder holds no
// memory_tour.json, which compare.dart reads as the tour's (Ruling 3B-64).
// The script's drive is the tour's: a profile build of the preview flavor,
// with --no-dds and --keep-app-running, and the app force-stopped at its end.
// The driver writes memhome to build/perf/memhome.perf.json, which the next
// run replaces: the copy above keeps it beside the run's samples (Ruling
// 3B-65). The live binding's default timeout is Timeout.none, so the test
// passes its own: 10 minutes, inside the script's deadline.

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'dart:developer' show Timeline;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkDecodeAudit;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show expectFocus, hold;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;

import 'support/held_images.dart';
import 'support/hero_changes.dart';
import 'support/home_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';
import 'support/synced_steps.dart';

/// How long after the start `bare` is sampled at the soonest (I8): the first
/// Home's start-up mapping is reclaimed within the tour's first minute.
const _reclaimed = Duration(seconds: 60);

/// How far along each row the walk goes before it comes back: 6 cards.
const _walk = 6;

/// The walk's pace: each card on screen long enough to show its poster.
const _pace = Duration(milliseconds: 200);

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("Home's memory: bare, Home at rest signed out and with the "
      'synced row, rotating and walked, and Library', (tester) async {
    final home = await HomeSteps.serve();
    addTearDown(home.close);
    // Signed out until home is sampled: bare and home hold no row (Ruling
    // 3H-15).
    final synced = await SyncedSteps.serve(signedIn: false);
    addTearDown(synced.close);
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    final changes = HeroChanges.install();
    addTearDown(changes.uninstall);
    final app = await startApp(
      tester,
      binding,
      plainOrigins: home.plainOrigins,
      overrides: synced.overrides,
    );
    // No earlier run's history on the install: Home's rows start at row 1
    // (Ruling 3E-64(b)).
    await expectContinueWatchingEmpty(app.container);
    // Under Reduce Motion the hero would hold still, and home-rotating's next
    // backdrop never come.
    expectAnimationsOn(
      tester,
      find.byType(AppShell),
      why: "the hero would never change, nor precache home-rotating's backdrop",
    );
    final navigator = app.container.read(appNavigatorProvider);
    final cache = binding.imageLoads;
    late final HeldImages walkedImages;
    late final HeldImages libraryImages;
    try {
      // bare: the package installed and warmed, nothing chosen, no sooner
      // than 60 s after the start.
      await home.install(app.container);
      await home.warm();
      await realDelay(
        _reclaimed - Duration(microseconds: Timeline.now - app.startedAt),
      );
      await waitForIdle(binding);
      final bareImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memhome', {
        'bare_decoded_mb': bareImages.decodedMb,
        'bare_cache_mb': bareImages.cacheMb,
        'bare_kept_mb': bareImages.keptMb,
        'bare_live': bareImages.live,
      });
      print('PERF_TOUR step=bare budget=no');
      await realDelay(const Duration(seconds: 6));

      // home: chosen and loaded, at rest, the hero's art focused: a TV's
      // Home enters it as its rows land, so the hero is paused before it
      // arms anything, with one backdrop.
      await home.choose();
      final loaded = await home.untilLoaded();
      await focusOnHome(tester, 'home-hero.art');
      await waitForIdle(binding);
      final homeImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memhome', {
        'home_decoded_mb': homeImages.decodedMb,
        'home_cache_mb': homeImages.cacheMb,
        'home_kept_mb': homeImages.keptMb,
        'home_live': homeImages.live,
      });
      print('PERF_TOUR step=home budget=no');
      await realDelay(const Duration(seconds: 6));

      // home-synced: signed in, and the synced row shown, at rest, a TV's
      // focus on the hero's art as at home: row 1, above the provider rows.
      // home-synced less home is 3H's share (Ruling 3H-16).
      await synced.signIn(app.container);
      await synced.untilShown(app.container);
      await focusOnHome(tester, 'home-hero.art');
      await waitForIdle(binding);
      final syncedImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memhome', {
        'home_synced_decoded_mb': syncedImages.decodedMb,
        'home_synced_cache_mb': syncedImages.cacheMb,
        'home_synced_kept_mb': syncedImages.keptMb,
        'home_synced_live': syncedImages.live,
      });
      print('PERF_TOUR step=home-synced budget=no');
      await realDelay(const Duration(seconds: 6));

      // home-rotating: focus off the hero onto row 1's first card, the synced
      // row's, which keeps the hero in view (M21), so it rotates; sampled once
      // a change has settled, the next backdrop precached beside the one
      // shown.
      await focusOnHome(tester, 'home-synced.0');
      await changes.untilSettled(within: const Duration(seconds: 20));
      await waitForIdle(binding);
      final rotatingImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memhome', {
        'home_rotating_decoded_mb': rotatingImages.decodedMb,
        'home_rotating_cache_mb': rotatingImages.cacheMb,
        'home_rotating_kept_mb': rotatingImages.keptMb,
        'home_rotating_live': rotatingImages.live,
      });
      print('PERF_TOUR step=home-rotating budget=no');
      await realDelay(const Duration(seconds: 6));

      // home-walked: the synced row first, from its first card, where
      // home-rotating left focus, Right 6 cards and back; then each provider
      // row entered on its first card, which none was focused in before,
      // Right 6 cards and back, then Down to the next; then Up to the synced
      // row, each row entered on the card it remembers, the synced row on the
      // title it focused last, its first (Ruling 3H-15).
      expectFocus('home-synced.0');
      await hold(
        tester,
        'R',
        repeats: _walk - 1,
        initialDelay: _pace,
        interval: _pace,
        wait: realDelay,
      );
      expectFocus('home-synced.$_walk');
      await hold(
        tester,
        'L',
        repeats: _walk - 1,
        initialDelay: _pace,
        interval: _pace,
        wait: realDelay,
      );
      expectFocus('home-synced.0');
      final rows = loaded.sections.length;
      for (var row = 0; row < rows; row++) {
        await hold(
          tester,
          'D',
          repeats: 0,
          initialDelay: _pace,
          wait: realDelay,
        );
        expectFocus('home-row.$row.0');
        await hold(
          tester,
          'R',
          repeats: _walk - 1,
          initialDelay: _pace,
          interval: _pace,
          wait: realDelay,
        );
        expectFocus('home-row.$row.$_walk');
        await hold(
          tester,
          'L',
          repeats: _walk - 1,
          initialDelay: _pace,
          interval: _pace,
          wait: realDelay,
        );
        expectFocus('home-row.$row.0');
      }
      // From the last provider row up past the first, to the synced row.
      await hold(
        tester,
        'U',
        repeats: rows - 1,
        initialDelay: _pace,
        interval: _pace,
        wait: realDelay,
      );
      expectFocus('home-synced.0');
      await waitForIdle(binding);
      walkedImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memhome', {
        'home_walked_decoded_mb': walkedImages.decodedMb,
        'home_walked_cache_mb': walkedImages.cacheMb,
        'home_walked_kept_mb': walkedImages.keptMb,
        'home_walked_live': walkedImages.live,
      });
      print('PERF_TOUR step=home-walked budget=no');
      await realDelay(const Duration(seconds: 6));

      // library: the switch, which trims what the cache keeps, and whose old
      // tab's images leave with it as it unmounts (plan 3B, Ruling 3B-20).
      navigator.goTab(AppDestination.library);
      await waitForIdle(binding);
      libraryImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memhome', {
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
      await home.remove();
      await synced.remove(app.container);
    }
    app.restore();

    // Once every sample is taken, whatever these find.
    expect(
      walkedImages.cacheMb,
      greaterThan(0),
      reason: 'memhome.home_walked_cache_mb: the walk decoded nothing',
    );
    expect(
      libraryImages.cacheMb,
      0,
      reason:
          'memhome.library_cache_mb: the image cache kept '
          '${libraryImages.cacheMb} MiB after the switch to Library, which '
          'shows no art',
    );
    expect(
      libraryImages.live,
      0,
      reason:
          'memhome.library_live: ${libraryImages.live} images were still '
          "live after the switch, so Home's decodes outlived its unmount",
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}
