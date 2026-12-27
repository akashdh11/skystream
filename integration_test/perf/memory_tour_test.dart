// The memory tour's drive (spec §7: PSS after every tab, five title pages and
// a search stays within 220 MB, and the low-memory killer never kills the
// app). The real app starts through bootstrap(), and the test opens each tab
// in turn. Once the app is idle on a tab it prints `PERF_TOUR step=<name>`,
// then dwells 6 s, and it ends with `PERF_TOUR done`. tool/perf/memory_tour.sh
// reads those lines from logcat and samples `dumpsys meminfo` 1.5 s after each
// step. Its poll takes up to about 1 s, so the dump starts 2–3 s after the
// line and can take seconds on a stick: 6 s keeps every sample inside its
// step. The lines go through `print`, as reportPerf's do, which isn't
// throttled and reaches logcat in every build mode, and the step names keep
// to [A-Za-z0-9._-].
//
// The tour is the five tabs, with Home twice, then three steps that carry 1F's
// memory checks (the carried checks D15 and D16, tool/perf/README.md), with
// four steps over 2J's plain screens between the first and the second. They
// are all outside spec §7's tour, so each prints `budget=no` on its line but
// the background's, whose samples the script keeps out by itself: the
// budget's peak is the tabs' (and, from Phases 3 and 4, five title pages' and
// a search's), and these are reported beside it.
// - `devpage`: the developer page, which covers the Settings tab's own on a
//   phone and stands beside the list on a TV;
// - 2J's plain screens over SkyStream's own template (plan 2J, Task 2J-11), a
//   rehearsal for a phase's perf-log entry. The template is installed through
//   its catalog from a test server in this process (TemplateSteps), as Task
//   2J-10's device test serves it, and the steps start once its provider is
//   ready:
//   - `extensions`: SkyStream's page in Settings, opened through
//     AppNavigator.openSettings;
//   - `search-template`: the Search tab, its search for "example" answered by
//     the template's section;
//   - `title-template`: the page of that section's first title, loaded;
//   - `play-template`: that title's first episode, played as its page plays
//     it (plan 2I, Task 2I-1; Ruling 2I-12), through
//     TitleLaunch.playProvider: the player asks the template for the
//     links itself (plan 4A, Task 4A-4). The step line comes 3 s after the
//     player has asked for the template's stream, the silent WAV, and carries
//     `v2js=gone` (v2_engine_probe.dart): v2's JS worker, which the field once
//     said whether the play built, went with v2's engine in plan 2I.
//     memory_tour.sh leaves the field alone. Back then closes the player, as
//     the `player` step's Backs do, and Back the page.
//   Their names keep clear of the spec's `search-results` and `title-1` to
//   `title-5` (memory_tour.sh). They come before the player, as spec §7's
//   tour visits a search and title pages before it, so the player's, the
//   background's and the trimmed samples hold a loaded JS plugin, a search's
//   state and what the play kept. No budget judges them, so they never gate
//   what a budget does (Ruling 2J-57): a step of them that fails is printed
//   as a `PERF_FAILED` line, the tour goes back to Home and carries on to the
//   player and the background, and it fails with that step after
//   `PERF_TOUR done`, so memory_tour.sh still keeps the peak. Once the tour is
//   done, the template is taken off the app again, so the next run starts
//   without it;
// - `player`: the player over browse, opened through AppNavigator.openPlayer
//   on the silent WAV that PosterServer serves over loopback. The step line
//   comes 3 s after the player has asked for the WAV, by when it plays
//   (2.4–3 s after the request on Television_4K), so its sample is the
//   baseline at player open with the media playing. The request is counted
//   from this open, since `play-template` asked for the WAV before it (Ruling
//   2I-12). Back then closes it: up to three presses, 2 s apart, while it
//   stays up, since on a TV the first one puts the player's bars away and an
//   overlay takes one too;
// - `background`: its line carries `action=background`, on which
//   memory_tour.sh presses Home, samples `background`, sends
//   `am send-trim-memory <package> COMPLETE` until the system takes it, waits
//   for this test's `PERF_TOUR pressure=critical`, samples `trimmed`, and
//   starts the app again. The test waits for the app to be paused, then
//   resumed.
//
// Once the tabs are done, the last of the steps the budget counts, the test
// prints `PERF_TOUR budget=done`, before the developer page. From then on
// memory_tour.sh keeps the peak whatever ends the tour, even an uncaught async
// error raised in a later step, which ends the test at once, before
// `PERF_TOUR done` (Ruling 2J-61). The tour still fails then.
//
// Every level the app's memory-pressure bus hears is printed as
// `PERF_TOUR pressure=<level>`: the script reads the one that shows its trim
// reached the app.
//
// The live binding's default timeout is Timeout.none, so the test passes its
// own: 12 minutes. Its bounded waits add up to 668 s: 70 s for the start-up
// (the shell, the quiet and first idle), 21 s for each of the six tabs and the
// developer page (the wait for idle and the dwell), 60 s for the template's
// install (15 s each for its repository's add and its plugin's install, and
// 30 s for its provider to be ready), 21 s for the extensions page, 66 s for
// the search (the tab, its results, idle and the dwell, 15, 30, 15 and 6 s),
// 76 s for the title page (it loaded, idle, the dwell, Back closing it and
// idle again, 30, 15, 6, 10 and 15 s), 90 s for its play (the player coming
// up, its request for the WAV once the template has given it the links, the
// 3 s, the dwell, the Backs, the player closing and idle, 10, 40, 3, 6, 6, 10
// and 15 s), 43 s for the player (it coming up, its request for the WAV, the
// 3 s, the dwell, up to three Backs 2 s apart and it closing), 75 s for the
// background (30 s to be paused, then 45 s for the script's two samples, its
// trim tries and the app's report, each given up after 10 to 11 s, and the
// app's return) and 20 s to take the template off the app. A step over 2J's
// screens that fails skips the waits after it and adds at most 15 s, for idle
// on Home: 683 s at worst. memory_tour.sh's default deadline, 1320 s, counts
// the drive's build and install too.
//
// The tour samples with adb, so it runs on Android only, and only through
// memory_tour.sh, which drives this file and writes build/perf/memory_tour.json
// for tool/perf/compare.dart:
//
// ```
// bash tool/perf/memory_tour.sh --serial SERIAL
// ```
//
// Its drive is `flutter drive` with the flags below. The 1J plan says why for
// each, in Global Constraints, "How the suites run"
// (docs/superpowers/redesign/phase-1/1j-performance-harness.md): no endless
// trace buffer, which would grow the app's memory where it takes effect (on
// Android the flag never reaches the engine anyway, tool/perf/README.md, "The
// suites"), and --keep-app-running, which keeps the drive from uninstalling,
// as it ends, an app id it worked out before the build. The script then
// force-stops the app:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/memory_tour_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

// The PERF_TOUR lines are the tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, MultimediaItem, PlayerLaunch, SettingsPage;
import 'package:sky_test/sky_test.dart' show press;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/router/routes.dart' show SettingsPageRoute;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;

import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';
import 'support/start_app.dart';
import 'support/template_steps.dart';
import 'support/v2_engine_probe.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the tour opens every tab, Home again, the developer page, the '
      "extensions page, a search, a title page and its play over SkyStream's "
      'template, and the player, then goes to the background', (tester) async {
    // No posters: the tour shows none of its own. The server is there for the
    // player's silent WAV, which it makes in start().
    final posters = await PosterServer.start(count: 0);
    addTearDown(posters.close);
    final media = Uri.parse('${posters.baseUrl}/media/silence.wav');
    final app = await startApp(tester, binding);
    final container = app.container;
    expectAnimationsOn(tester, find.byType(AppShell));
    expect(
      container.read(safeStartDecisionProvider).skipExtensions,
      isFalse,
      reason:
          'two earlier launches ended before first idle, so the tour would '
          'run in safe-start mode, with its toast',
    );
    final stopHearing = container
        .read(memoryPressureBusProvider)
        .register((level) => print('PERF_TOUR pressure=${level.name}'));
    for (final destination in const [
      AppDestination.home,
      AppDestination.search,
      AppDestination.explore,
      AppDestination.library,
      AppDestination.settings,
      AppDestination.home,
    ]) {
      container.read(appNavigatorProvider).goTab(destination);
      await waitForIdle(binding);
      print('PERF_TOUR step=${destination.name}');
      await realDelay(const Duration(seconds: 6));
    }
    // Every step the budget counts has printed its line. Once memory_tour.sh
    // has read this one, it keeps the peak whatever ends the tour, even an
    // uncaught async error raised in a later step, which ends the test at
    // once, before PERF_TOUR done (Ruling 2J-61).
    print('PERF_TOUR budget=done');

    // A page one level down in a tab: the developer page.
    final shellContext = tester.element(find.byType(AppShell));
    const SettingsPageRoute(section: 'app', page: 'developer').go(shellContext);
    await waitForIdle(binding);
    print('PERF_TOUR step=devpage budget=no');
    await realDelay(const Duration(seconds: 6));

    // 2J's plain screens over SkyStream's template, which no budget judges, so
    // they never gate what a budget does (Ruling 2J-57): a step of them that
    // fails is printed, and the tour goes back to Home and carries on to the
    // player and the background, which still sample, and the peak with them.
    // It fails with that step once it is done. The template stays on the app
    // until then, and is taken off it after PERF_TOUR done, or as the tour
    // fails.
    final appNavigator = container.read(appNavigatorProvider);
    TemplateSteps? template;
    final failed = await carryOn(
      "the tour's steps over 2J's screens",
      () async {
        final steps = template = await TemplateSteps.serve(
          container,
          media: media,
        );
        await steps.install();
        appNavigator.openSettings(SettingsPage.skystream);
        await waitForIdle(binding);
        print('PERF_TOUR step=extensions budget=no');
        await realDelay(const Duration(seconds: 6));

        appNavigator.goTab(AppDestination.search);
        await waitForIdle(binding);
        await steps.search();
        await waitForIdle(binding);
        print('PERF_TOUR step=search-template budget=no');
        await realDelay(const Duration(seconds: 6));

        await steps.openFirstTitle();
        await waitForIdle(binding);
        print('PERF_TOUR step=title-template budget=no');
        await realDelay(const Duration(seconds: 6));

        // The title's first episode, played as its page plays it, sampled with
        // the player up and playing (Ruling 2I-12).
        // Its line says whether the play built v2's JS worker.
        await steps.play(mediaRequests: () => posters.silenceRequests);
        await realDelay(const Duration(seconds: 3));
        print(
          'PERF_TOUR step=play-template budget=no '
          'v2js=${v2EngineState(container)}',
        );
        await realDelay(const Duration(seconds: 6));
        await steps.leavePlayer(tester);
        await waitForIdle(binding);

        await steps.leaveTitle(tester);
        await waitForIdle(binding);
      },
    );
    try {
      if (failed != null) {
        // A known tab: switching drops a title page left open. The player
        // opens over a settled tab when it can.
        appNavigator.goTab(AppDestination.home);
        await carryOn('the wait for idle on Home', () => waitForIdle(binding));
      }

      // The player over browse, at the baseline of player open. The provider
      // is the one the developer page gives a link it plays: the player plays
      // such a link as it is (`_directStream` in its stream resolver). Without
      // one it asks the active extension, and with none it shows "No provider
      // selected." and never asks for the WAV, while the route is still up.
      // Its request is counted from this open: `play-template` asked for the
      // WAV before it (Ruling 2I-12).
      final playerUp = container.read(playerUpProvider);
      final asked = posters.silenceRequests;
      unawaited(
        appNavigator.openPlayer(
          PlayerLaunch(
            item: MultimediaItem(
              title: 'Perf',
              url: '',
              posterUrl: '',
              provider: 'Remote',
            ),
            videoUrl: '$media',
          ),
        ),
      );
      await pollUntil(
        () => playerUp.value,
        within: const Duration(seconds: 10),
        what: 'the player, opened on the silent WAV, to come up',
      );
      await pollUntil(
        () => posters.silenceRequests > asked,
        within: const Duration(seconds: 10),
        what:
            'the player to ask for the silent WAV (it plays a link it is '
            'given as it is only from a direct provider, such as the '
            "developer page's)",
      );
      // Playing by then: a sample taken as it opens would miss the playback.
      await realDelay(const Duration(seconds: 3));
      print('PERF_TOUR step=player budget=no');
      await realDelay(const Duration(seconds: 6));
      // On a TV the first Back puts the player's bars away while they are up,
      // and an overlay over the video takes one too, so up to three, 2 s
      // apart, which is past the player's 300 ms guard against a press
      // delivered twice. They are the player's while it is on top; it is up
      // until its exit has ended, when a Back would close the page under it.
      final onTop = container.read(playerOnTopProvider);
      await pressWhile(() => onTop.value, () => press(tester, 'B'));
      await pollUntil(
        () => !playerUp.value,
        within: const Duration(seconds: 10),
        what: 'the player to close on Back',
      );

      // memory_tour.sh presses Home on this line, takes the `background` and
      // `trimmed` samples, then starts the app again.
      print('PERF_TOUR step=background action=background');
      await pollUntil(
        () =>
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused,
        within: const Duration(seconds: 30),
        what:
            'the app to be paused in the background (memory_tour.sh presses '
            'Home on the background step)',
      );
      // The script's background step: two samples, at most 11 s of trim tries
      // and 11 s for the app's report, then the app is started again.
      await pollUntil(
        () =>
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
        within: const Duration(seconds: 45),
        what:
            'the app to be resumed (memory_tour.sh starts it again after the '
            'trimmed sample)',
      );
      print('PERF_TOUR done');
    } finally {
      await template?.remove();
    }
    stopHearing();
    app.restore();
    // After done, so memory_tour.sh keeps the peak: a drive that fails then
    // fails the tour, and its file keeps what was measured.
    failed?.throwAgain();
  }, timeout: const Timeout(Duration(minutes: 12)));
}
