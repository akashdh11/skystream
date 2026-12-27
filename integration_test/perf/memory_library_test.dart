// Library's memory check (plan 5A, task 5A-11; rule 13): 500 episodes of 40
// shows, 20 films, 60 bookmarks and 300 history titles (LibrarySteps), with
// pictures from the suite's own server on the loopback. It is sampled at five
// steps of the app's own life, each once it is idle on it:
// 1. `bare`: no sooner than 60 s after the start, as Explore's memory check has
//    it, so the first Home's start-up mapping is reclaimed from every step; the
//    library is in the stores, and nothing of Library is built;
// 2. `library-rest`: Downloads, as it opens, its shows closed;
// 3. `library-walked`: the card of every show open, Down held through 100 rows
//    and Up back to the first;
// 4. `library-bookmarks`: Bookmarks, Down held to its last row;
// 5. `home-again`: Home, with nothing of Library left on the screen.
// At each step it reports memlibrary: <step>_decoded_mb, <step>_cache_mb,
// <step>_kept_mb and <step>_live, as memory_home_test does (heldImagesOf). A
// step's name has underscores in its key, as library_walked.
//
// Whoever delivers judges it on the TV-low emulator, each step's TOTAL PSS from
// its meminfo-<step>.txt plus its decoded_mb: 220 MB at the most (the app's
// budget), and `home-again` read beside `bare`, for what Library leaves behind.
//
// Once the app is idle on a step it prints `PERF_TOUR step=<name> budget=no`,
// then dwells 6 s, and it ends with `PERF_TOUR budget=done` and `PERF_TOUR
// done`: the memory tour's protocol (memory_tour_test.dart).
// tool/perf/memory_tour.sh reads the lines from logcat, and saves `dumpsys
// meminfo` 1.5 s after each step. The library comes off the app in a finally,
// whatever the test found.
//
// It samples with adb, so it runs on Android only, and only through
// memory_tour.sh --target, on a fresh boot with the run first, into a folder of
// its own (tool/perf/README.md, "The memory suites"):
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_library_test.dart \
//   --out build/perf-library-1080/memory_library.memory_tour.json
// cp build/perf/memlibrary.perf.json build/perf-library-1080/
// ```
//
// The live binding's default timeout is Timeout.none, so the test passes its
// own: 10 minutes, inside the script's deadline.

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'dart:developer' show Timeline;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkDecodeAudit;
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:sky_test/sky_test.dart' show focusedStopId, hold;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;

import '../support/library_seed.dart';
import 'support/held_images.dart';
import 'support/library_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

/// How long after the start `bare` is sampled at the soonest (I8).
const _reclaimed = Duration(seconds: 60);

/// How many rows the walk goes down.
const _rows = 100;

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("Library's memory: bare, Downloads at rest and walked, Bookmarks "
      'walked, and Home again', (tester) async {
    final library = await LibrarySteps.serve();
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    final app = await startApp(tester, binding);
    // Under Reduce Motion the walk's reveals would jump rather than glide, a
    // walk no person's TV makes.
    expectAnimationsOn(
      tester,
      find.byType(AppShell),
      why: "library-walked's reveals would jump, not glide",
    );
    void report(String step) {
      final images = heldImagesOf(
        binding.imageLoads,
        ArtworkDecodeAudit.records,
      );
      reportPerf(binding, 'memlibrary', {
        '${step}_decoded_mb': images.decodedMb,
        '${step}_cache_mb': images.cacheMb,
        '${step}_kept_mb': images.keptMb,
        '${step}_live': images.live,
      });
    }

    Future<void> held(String key, int repeats) => hold(
      tester,
      key,
      repeats: repeats,
      initialDelay: const Duration(milliseconds: 400),
      wait: realDelay,
    );

    String? furthest, back;
    try {
      await library.plant(app.container, LibrarySize.usual);
      await realDelay(
        _reclaimed - Duration(microseconds: Timeline.now - app.startedAt),
      );
      await waitForIdle(binding);
      report('bare');
      print('PERF_TOUR step=bare budget=no');
      await realDelay(const Duration(seconds: 6));

      await LibrarySteps.open(app.container, LibraryTab.downloads);
      await waitForIdle(binding);
      report('library_rest');
      print('PERF_TOUR step=library-rest budget=no');
      await realDelay(const Duration(seconds: 6));

      await LibrarySteps.openShows(app.container);
      final first = LibrarySteps.firstStopOf(
        app.container,
        LibraryTab.downloads,
      );
      await LibrarySteps.focusOn(first);
      await held('D', _rows - 1);
      furthest = focusedStopId();
      await held('U', _rows - 1);
      back = focusedStopId();
      await waitForIdle(binding);
      report('library_walked');
      print('PERF_TOUR step=library-walked budget=no');
      await realDelay(const Duration(seconds: 6));

      await LibrarySteps.open(app.container, LibraryTab.bookmarks);
      await LibrarySteps.focusOn(
        LibrarySteps.firstStopOf(app.container, LibraryTab.bookmarks),
      );
      await held('D', 20);
      await waitForIdle(binding);
      report('library_bookmarks');
      print('PERF_TOUR step=library-bookmarks budget=no');
      await realDelay(const Duration(seconds: 6));

      app.container.read(appNavigatorProvider).goTab(AppDestination.home);
      await waitForIdle(binding);
      report('home_again');
      print('PERF_TOUR step=home-again budget=no');
      await realDelay(const Duration(seconds: 6));
      print('PERF_TOUR budget=done');
      print('PERF_TOUR done');
      // Once every sample is taken.
      expect(furthest, isNot(first), reason: 'Down went somewhere');
      expect(back, first, reason: 'and Up came back');
    } finally {
      await library.remove(app.container);
    }
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 10)));
}
