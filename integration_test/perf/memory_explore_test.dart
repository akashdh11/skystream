// Explore's memory check (plan 3F, Ruling 3F-26, its waits as Ruling 3F-33's
// I4 has them; rule 13): the real Explore over ExploreSteps' stand-ins,
// TMDB's of 60 films and 30 series with a made-up key, a poster server of 105
// posters and 8 backdrops that draws their art, and AniList's of 120 titles,
// its art on that server, all served from the suite's own process on the
// loopback and put on the app by startApp's overrides (ExploreSteps.overrides,
// as Search's memory check is put on SearchSteps'). Lever 1 is on from the
// start (Rulings 3F-18 and 3F-19): on TV-low the page builds no row past its
// view. It is sampled at five steps of the app's own life, each once it is
// idle on it:
// 1. `bare`: no sooner than 60 s after the start (I8), so the first Home's
//    start-up mapping is reclaimed from every step, which "Other mmap" is
//    within the tour's first minute (OV3 D7); the shell at rest on Home,
//    nothing of Explore built;
// 2. `explore-rest`: Explore chosen by its tab, in TMDB mode, where every
//    suite that shows it leaves it (ExploreSteps.reset); row 1 shown, and
//    row 2 where the page builds it, with their posters; the hero on a slide
//    with its backdrop and logo; idle. Focus on row 1's first card,
//    explore-tmdb.0.0, one Down from a TV's first focus;
// 3. `explore-walked`: TMDB mode's rows landed by ExploreSteps.landRows first
//    (Ruling 3F-33, I4), so no press of the walk waits on an answer; then
//    from row 1's first card, each of the eight rows entered on its first
//    card, Right 6 cards and back, then Down to the next; then Up, row by
//    row, to row 1's first card; idle. On TV-low a Down into a row the page
//    hasn't built jumps the page there and enters the row once a frame has
//    built it (Ruling 3F-19). Each press is sky_test's press, its frames
//    pumped until focus lands on the stop the walk expects, never a
//    wall-clock sleep;
// 4. `explore-anime`: Anime mode chosen as a person chooses it on a TV: Up to
//    the hero's art, Up to the header's Search, Left to the source, OK, which
//    opens its picker, Down to Anime, OK; row 1 shown, and row 2 where the
//    page builds it, with their covers; the hero on a slide; idle;
// 5. `library`: Library chosen, idle.
// The walk's presses and the way to Anime mode, each press with its stop, are
// records of support/explore_walk.dart (exploreWalk, exploreToAnime and
// exploreChooseKey), which import nothing, so explore_tv_test.dart makes the
// same presses on TV-low and pins each stop. At explore-rest and at
// explore-anime the suite waits for the mode's page shown, by the feed's
// state and the slots the page has built, asking nothing: the page asks each
// row it builds and the hero itself (Ruling 3F-36).
// At each step it reports memexplore: <step>_decoded_mb, <step>_cache_mb,
// <step>_kept_mb and <step>_live, as memory_home_test reports them
// (heldImagesOf, support/held_images.dart, tested on the host), and
// <step>_explore_kept_kb, what Explore's feed keeps of its titles
// (exploreFeedBytesOf; Ruling 3F-12), read without asking anything: the state
// a weak listen of the feed last heard, a listen that neither builds the feed
// nor keeps it active, as SyncedSteps.untilShown's, made before Explore shows,
// so it hears the feed's first build. bare's is 0, nothing having built it. A
// read of the feed would build it at bare: the shell's own weak listen makes
// the feed's element from the start, so `exists` holds there. A step's name
// has underscores in its key, as explore_walked. It expects library's cache
// and live at 0, the trim.
//
// The controller judges it (rule 13; Ruling 3F-26) at 1080p on the TV-low
// emulator, two runs, each on a fresh boot with the run first and from a fresh
// install (M19), each step's TOTAL PSS from its meminfo-<step>.txt plus its
// decoded_mb, sampled 1.5 s after its line, against the same run's `bare`, on
// the two runs' mean, with the absolute figure read beside it (3B's 1080p
// base: Explore 180.8 MB, walked 219.8 MB with a 24 MB cap, OV3:247-252):
// - `explore-rest` within bare + 23.3 MB: D7's 2 resident, 13 for Explore and
//   8.3 of cache;
// - `explore-walked` and `explore-anime` within bare + 31 MB: 2, 13 and
//   TV-low's 16 MiB cap. At explore-anime the feed holds TMDB's walked rows
//   and Anime's too: the second mode's share fits inside exploreFeedBytesOf's
//   256 KiB, which bounds both modes full, and its covers inside the 16 MiB
//   cap, so the line is explore-walked's (Ruling 3F-33, M12);
// - `library` within bare + 5 MB, read beside 3E's 9.4 to 15.0, 3H's 13.77 to
//   18.16 and 3T's 19.60 MB above bare: a finding only past them.
//
// Once the app is idle on a step it prints `PERF_TOUR step=<name> budget=no`,
// then dwells 6 s, and it ends with `PERF_TOUR budget=done` and `PERF_TOUR
// done`: the memory tour's protocol (memory_tour_test.dart).
// tool/perf/memory_tour.sh reads the lines from logcat, and saves `dumpsys
// meminfo` 1.5 s after each step as meminfo-<step>.txt. No budget judges the
// steps, so the run passes on its drive, its kills, its process and its
// samples, and fails on this test's own expects, which it checks once
// `PERF_TOUR done` is out, so that every sample is taken whatever they find.
// Once Explore shows it checks that the feed is in TMDB mode, so an install an
// earlier run left in Anime mode fails, saying so. In a finally, whatever the
// test found, ExploreSteps writes Explore's mode, language and title language
// back (reset), so no later suite on the same install starts in Anime mode
// and asks the real AniList (EF§6), and stops its servers (close), which a
// tear-down registered as soon as they are up stops too (M6).
//
// It samples with adb, so it runs on Android only, and only through
// memory_tour.sh --target, on the TV-low emulator, in English, on a fresh
// boot with the run first, into a folder of its own, at 1080p under
// tool/perf/at_1080p.sh as Phase 3's TV checks run (tool/perf/README.md,
// "The memory suites"). It is a TV-low walk, left to right (Ruling 3F-26):
// its walk and its way to Anime mode are a TV's D-pad paths, walked press by
// press on TV-low alone by explore_tv_test.dart, and its lines are TV-low's.
// Off a TV, Down from a card enters the next row's heading, and right
// to left sky_test's arrows are still the screen's sides, so either would
// fail partway, after figures were taken. So once the app has started,
// before any step and any figure, it fails at once unless the device is
// TV-low and the app shows left to right, its reason naming the rule
// (Rulings 3F-89 and 3F-91).
// No drive passes a TMDB key: the stand-in's made-up one comes by the
// overrides.
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_explore_test.dart \
//   --out build/perf-explore-1080/memory_explore.memory_tour.json
// cp build/perf/memexplore.perf.json build/perf-explore-1080/
// ```
//
// The out file keeps the suite's own name, so that its folder holds no
// memory_tour.json, which compare.dart reads as the tour's (Ruling 3B-64).
// The script's drive is the tour's: a profile build of the preview flavor,
// with --no-dds and --keep-app-running, and the app force-stopped at its end.
// The driver writes memexplore to build/perf/memexplore.perf.json, which the
// next run replaces: the copy above keeps it beside the run's samples (Ruling
// 3B-65). The live binding's default timeout is Timeout.none, so the test
// passes its own: 10 minutes, inside the script's deadline.

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'dart:developer' show Timeline;

import 'package:flutter/widgets.dart' show Directionality, TextDirection;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkDecodeAudit;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show focusedStopId, press;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show
        ExploreFeedLive,
        ExploreFeedState,
        ExploreHeroShown,
        ExploreRowShown,
        exploreFeedBytesOf,
        exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show ExploreRowSlot;

import 'support/explore_steps.dart';
import 'support/explore_walk.dart';
import 'support/held_images.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

/// How long after the start `bare` is sampled at the soonest (I8): the first
/// Home's start-up mapping is reclaimed within the tour's first minute.
const _reclaimed = Duration(seconds: 60);

/// How long Explore's page may take to show a mode at rest: its rows' and its
/// hero's answers from the stand-ins, all on the loopback.
const _showBound = Duration(seconds: 60);

/// How long a press may take for focus to land, frame by frame: Search's
/// walk's bound (`SearchSteps.landBound`).
const _landBound = Duration(seconds: 5);

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("Explore's memory: bare, Explore at rest in TMDB mode, walked, "
      'in Anime mode, and Library', (tester) async {
    final explore = await ExploreSteps.serve();
    addTearDown(explore.close);
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    final app = await startApp(tester, binding, overrides: explore.overrides);
    // A TV-low walk, left to right (Ruling 3F-26; Rulings 3F-89 and 3F-91):
    // anywhere else the walk would fail partway, after figures were taken,
    // so it fails here, before any step and any figure. Nothing is written
    // yet, and the tear-down above stops the servers.
    expect(
      app.container.read(deviceFactsProvider).isTvLow &&
          Directionality.of(tester.element(find.byType(AppShell))) ==
              TextDirection.ltr,
      isTrue,
      reason:
          'memory_explore_test is a TV-low walk, left to right (Ruling 3F-26): '
          'run it on the TV-low emulator, in English, through memory_tour.sh '
          '--target',
    );
    // Under Reduce Motion the walk's reveals would jump rather than glide, a
    // walk no person's TV makes.
    expectAnimationsOn(
      tester,
      find.byType(AppShell),
      why: "explore-walked's reveals would jump, not glide",
    );
    // What the feed holds, as a weak listen last heard it: the listen neither
    // builds the feed nor keeps it active (Ruling 3F-26), so bare's reading is
    // of nothing built. Made before Explore shows, it hears the feed's first
    // build, and every state after.
    ExploreFeedState? heard;
    final hearing = app.container.listen<ExploreFeedState>(
      exploreFeedProvider,
      (_, next) => heard = next,
      weak: true,
    );
    final navigator = app.container.read(appNavigatorProvider);
    final cache = binding.imageLoads;
    late final HeldImages libraryImages;
    try {
      // bare: the shell at rest on Home, nothing of Explore built, no sooner
      // than 60 s after the start.
      await realDelay(
        _reclaimed - Duration(microseconds: Timeline.now - app.startedAt),
      );
      await waitForIdle(binding);
      final bareImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memexplore', {
        'bare_decoded_mb': bareImages.decodedMb,
        'bare_cache_mb': bareImages.cacheMb,
        'bare_kept_mb': bareImages.keptMb,
        'bare_live': bareImages.live,
        'bare_explore_kept_kb': _keptKb(heard),
      });
      print('PERF_TOUR step=bare budget=no');
      await realDelay(const Duration(seconds: 6));

      // explore-rest: Explore by its tab, in TMDB mode, row 1 shown, and row
      // 2 where the page builds it, the hero on a slide; focus on row 1's
      // first card, one Down from a TV's first focus; idle. Nothing is landed
      // before it: it reads Explore as a person first sees it.
      navigator.goTab(AppDestination.explore);
      await pollUntil(
        () => find.byType(ExploreScreen).evaluate().isNotEmpty,
        within: const Duration(seconds: 10),
        what: "Explore's screen",
      );
      expect(
        heard,
        isA<ExploreFeedLive>().having(
          (feed) => feed.mode,
          'mode',
          ExploreMode.tmdb,
        ),
        reason:
            'Explore shows TMDB mode, where every suite that shows it '
            'leaves it',
      );
      await _untilShown(() => heard, ExploreMode.tmdb);
      await ExploreSteps.focusOn(tester, 'explore-tmdb.0.0');
      await waitForIdle(binding);
      final restImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memexplore', {
        'explore_rest_decoded_mb': restImages.decodedMb,
        'explore_rest_cache_mb': restImages.cacheMb,
        'explore_rest_kept_mb': restImages.keptMb,
        'explore_rest_live': restImages.live,
        'explore_rest_explore_kept_kb': _keptKb(heard),
      });
      print('PERF_TOUR step=explore-rest budget=no');
      await realDelay(const Duration(seconds: 6));

      // explore-walked: TMDB mode's rows landed first (Ruling 3F-33, I4),
      // then from row 1's first card each row entered on its first card,
      // Right 6 cards and back, then Down; then Up to row 1's first card.
      await ExploreSteps.landRows(tester, app.container, ExploreMode.tmdb);
      await ExploreSteps.focusOn(tester, 'explore-tmdb.0.0');
      for (final move in exploreWalk) {
        await _press(tester, move.key, move.stop);
      }
      await waitForIdle(binding);
      final walkedImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memexplore', {
        'explore_walked_decoded_mb': walkedImages.decodedMb,
        'explore_walked_cache_mb': walkedImages.cacheMb,
        'explore_walked_kept_mb': walkedImages.keptMb,
        'explore_walked_live': walkedImages.live,
        'explore_walked_explore_kept_kb': _keptKb(heard),
      });
      print('PERF_TOUR step=explore-walked budget=no');
      await realDelay(const Duration(seconds: 6));

      // explore-anime: Up to the hero's art, Up to the header's Search, Left
      // to the source, OK, Down to Anime in its picker, OK; then Anime mode's
      // row 1 shown, and row 2 where the page builds it, the hero on a slide;
      // idle.
      for (final move in exploreToAnime) {
        await _press(tester, move.key, move.stop);
      }
      await press(tester, exploreChooseKey);
      await _untilShown(() => heard, ExploreMode.anime);
      await waitForIdle(binding);
      final animeImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memexplore', {
        'explore_anime_decoded_mb': animeImages.decodedMb,
        'explore_anime_cache_mb': animeImages.cacheMb,
        'explore_anime_kept_mb': animeImages.keptMb,
        'explore_anime_live': animeImages.live,
        'explore_anime_explore_kept_kb': _keptKb(heard),
      });
      print('PERF_TOUR step=explore-anime budget=no');
      await realDelay(const Duration(seconds: 6));

      // library: the switch, which trims what the cache keeps, and whose old
      // tab's images leave with it as it unmounts (plan 3B, Ruling 3B-20).
      // The feed keeps both modes' rows for Explore's return, which
      // explore_kept_kb reads.
      navigator.goTab(AppDestination.library);
      await waitForIdle(binding);
      libraryImages = heldImagesOf(cache, ArtworkDecodeAudit.records);
      reportPerf(binding, 'memexplore', {
        'library_decoded_mb': libraryImages.decodedMb,
        'library_cache_mb': libraryImages.cacheMb,
        'library_kept_mb': libraryImages.keptMb,
        'library_live': libraryImages.live,
        'library_explore_kept_kb': _keptKb(heard),
      });
      print('PERF_TOUR step=library budget=no');
      await realDelay(const Duration(seconds: 6));
      print('PERF_TOUR budget=done');
      print('PERF_TOUR done');
    } finally {
      hearing.close();
      await explore.reset(app.container);
      await explore.close();
    }
    app.restore();

    // Once every sample is taken, whatever these find.
    expect(
      libraryImages.cacheMb,
      0,
      reason:
          'memexplore.library_cache_mb: the image cache kept '
          '${libraryImages.cacheMb} MiB after the switch to Library, which '
          'shows no art',
    );
    expect(
      libraryImages.live,
      0,
      reason:
          'memexplore.library_live: ${libraryImages.live} images were still '
          "live after the switch, so Explore's decodes outlived its unmount",
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}

/// What Explore's feed keeps of its titles, in KiB (exploreFeedBytesOf;
/// Ruling 3F-12), by [state], the feed's state as the suite's weak listen
/// last heard it: 0 while nothing has built the feed.
num _keptKb(ExploreFeedState? state) =>
    state == null ? 0 : exploreFeedBytesOf(state) / 1024;

/// Waits until Explore shows [mode] at rest, as [heard] gives the feed's
/// state (Ruling 3F-26; Ruling 3F-33, I4): the mode chosen, its row 1 shown,
/// each other row whose slot the page has built shown too, row 2 where the
/// page builds it (on TV-low no row past the view is built), and its hero on
/// a slide. The page asks each row it builds and the hero itself (Ruling
/// 3F-36), so nothing here asks: it reads the state the suite's weak listen
/// heard, and the page's slots, every 16 ms in real time, and never pumps.
/// At [_showBound] it fails, naming the mode, the rows the page built and the
/// feed's state, which names states and counts, never an address or a key.
Future<void> _untilShown(
  ExploreFeedState? Function() heard,
  ExploreMode mode,
) async {
  final clock = Stopwatch()..start();
  while (!_shows(heard(), mode)) {
    if (clock.elapsed >= _showBound) {
      throw TestFailure(
        "Explore's ${mode.name} mode did not show within "
        '${_showBound.inSeconds} s: row 1 shown, each row the page built '
        '(${_builtRows(mode).map((row) => row + 1).join(', ')}) shown, and '
        'the hero on a slide. The feed: ${heard() ?? 'never built'}.',
      );
    }
    await realDelay(const Duration(milliseconds: 16));
  }
}

/// Whether [state] shows [mode] at rest, as [_untilShown] waits for it.
bool _shows(ExploreFeedState? state, ExploreMode mode) {
  if (state is! ExploreFeedLive || state.mode != mode) return false;
  final feed = state.feedOf(mode);
  return feed.rows.first is ExploreRowShown &&
      _builtRows(mode).every((row) => feed.rows[row] is ExploreRowShown) &&
      feed.hero is ExploreHeroShown;
}

/// The rows of [mode] whose slots Explore's page has built, in view or in
/// its cache, each by its place from 0.
List<int> _builtRows(ExploreMode mode) => [
  for (final element
      in find.byType(ExploreRowSlot, skipOffstage: false).evaluate())
    if (element.widget case ExploreRowSlot(mode: final shown, :final index)
        when shown == mode)
      index,
];

/// Presses [key] with sky_test's `press`, then pumps a frame at a time until
/// focus is on [stopId], within [_landBound]: on TV-low a Down into a row the
/// page hasn't built lands once a frame has built it (Ruling 3F-19). At the
/// bound it fails, naming the press and where focus is.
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
