// The UI isolate on a device (spec §7: no task over 16 ms after the first
// frame, except a page's first build, up to 50 ms). The real app starts
// through bootstrap(), and sky_test's MaxGapProbe, a 1 ms timer, notes the
// longest stretch the isolate went without running it:
// - ui.to_shell_max_gap_ms, from before bootstrap() until the shell is up. It
//   is reported only, since it holds the first build;
// - ui.after_start_max_gap_ms, from then until 10 s after first idle. That
//   window spans the deferred start-up work and the first idle tasks: the
//   disk-cache trim, the image-cache manager's open and SiteKeys' load. It
//   also holds the engine's first idle notification after the first app
//   frames (Dart_NotifyIdle). In each of 1J-7's four macOS timelines (M1
//   Pro), its NotifyIdle [GC] span ended 27–33 ms past its deadline, with no
//   GC phase recorded, while the drift worker isolate, in the main isolate's
//   group, was mid-message and recorded nothing. The likely cause is the
//   idle GC waiting for the group's safepoint while the data layer's first
//   request is in a long step that reaches none. So the gap is a lead into
//   the app's data layer, not VM housekeeping. It starts a few milliseconds
//   after the shell is seen, so it can fall on either side of the boundary;
// - ui.after_start_worst_gap_at_ms, reported only: when that window's largest
//   gap began, in milliseconds from first idle (below 0, before it), which is
//   where to look in a timeline of the window for the task that held the
//   isolate;
// - ui.tab_switch_max_gap_ms, the largest of five probes, each from a tab
//   switch (goTab) until the app is idle again, over the real Home (plan 3E,
//   Ruling 3E-18): after the after-start window, HomeSteps' package is
//   installed, chosen and loaded, a home of 12 sections of 20 titles under a
//   hero of 7 backdrops, so the switch to Home, the last, builds Home from its
//   kept feed. The switch to Explore builds the real Explore (plan 3F, Ruling
//   3F-26) over ExploreSteps' stand-ins, TMDB's and AniList's with a poster
//   server of their art, served beside HomeSteps and put on the app by
//   startApp's overrides: the hero and the rows the page builds ask, each by
//   its own ask once built (Ruling 3F-36). No row is landed before it, so the
//   switch measures Explore's own first build and its first answers. The
//   package is taken off the app once the five are measured, in a finally
//   (M12), before 2J's screens, whose readings it would change: it would
//   answer the Search tab's search too. In the same finally ExploreSteps
//   writes Explore's mode, language and title language back and stops its
//   servers, so no later suite on the install starts in Anime mode and asks
//   the real AniList (EF§6);
// - four gaps over 2J's plain screens (plan 2J, Task 2J-11), once SkyStream's
//   own template is installed through its catalog from a test server in this
//   process (TemplateSteps), as Task 2J-10's device test serves it, and its
//   provider is ready. No budget names them, so tool/perf/compare.dart reports
//   them and judges none: they are a rehearsal for a phase's perf-log entry.
//   - ui.extensions_max_gap_ms, from openSettings(SettingsPage.skystream)
//     until the app is idle on SkyStream's page;
//   - ui.search_results_max_gap_ms, on the Search tab, from the submit of a
//     search for "example" until the template's section has answered with
//     results and the app is idle;
//   - ui.search_return_max_gap_ms (plan 3G, Ruling 3G-25), the return to
//     Search: once that search has settled, no section still searching, Home
//     chosen and the app idle on it, then Search again, from the tab's press
//     until Search's list is built from the sections its holder kept, the
//     template's section's first card mounted, with no request (the
//     keep-state return, Task 3G-15a). Its budget is a tab switch's, 50 ms
//     (plan 3I, decision 26), so it alone of the four is judged;
//   - ui.title_max_gap_ms, from openTitle on that section's first title until
//     its page has loaded and the app is idle.
//   The gaps above are reported first: the start's before HomeSteps' package
//   is installed, and the switches' once the five are measured, both before
//   the template is installed (Ruling 3E-57, M5); and these four apart, once
//   all four are measured, so a step that fails loses none of what the
//   budget judges (Ruling 2J-57). The template is taken off the app once they
//   are measured, so the suites and runs after this one start without it.
// The driver, test_driver/perf_driver.dart, writes them to build/perf/ for
// tool/perf/compare.dart. Nothing else runs on a timer here, and no frame
// timings are collected, so the probe measures the app. The live binding's
// default timeout is Timeout.none, so the test passes its own, 14 minutes:
// its waits come to 790 s at most (the shell's 30 s, 15 s of quiet, first
// idle's 25 s, 10 s after it; HomeSteps' install, 60 s, its choice, 120 s, its
// feed loaded, 60 s, and 15 s for idle after it; five tab switches of 15 s
// each; 60 s to take HomeSteps' package off the app, and 30 s to write
// Explore's three preferences back, 10 s each; 60 s for the template's
// install and 15 s for idle after it, the extensions page's 15 s, the Search
// tab's idle, its results and idle again, 15, 30 and 15 s, the search settled,
// 30 s, Home's idle, 15 s, the return's list and idle after it, 15 and 15 s,
// the title page loaded and idle, 30 and 15 s, and 20 s to take the template
// off the app). It ends after first idle, so safe start counts the launch as
// complete.
//
// With --dart-define=PERF_TRACE_UI=true the after-start window is traced, its
// Dart, Embedder and GC streams only (Ruling F5), and the driver writes the
// timeline to build/perf/ui_after_start.timeline.json, where the task at the
// worst gap's start can be found (tool/perf/README.md, "The UI isolate's
// after-start gap"). It is off by default, since tracing costs the isolate
// time, which the measured gap would carry. A traced run's numbers are for
// that attribution only, never for judging, so it reports them under
// ui_traced, in build/perf/ui_traced.perf.json, and leaves ui.perf.json as the
// untraced run wrote it. It also reports the window's start and its worst
// gap's on the trace's own clock, Timeline.now's (after_start_window_at_trace_us
// and after_start_worst_gap_at_trace_us), since on Android the trace's buffer
// is a ring that may have dropped them.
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
//   --target integration_test/perf/ui_isolate_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/ui_isolate_test.dart -d macos
// ```

import 'dart:developer' show Timeline;

import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination, SettingsPage;
import 'package:sky_test/sky_test.dart' show MaxGapProbe, findStop;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchSectionGroup;

import 'support/explore_steps.dart';
import 'support/home_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';
import 'support/template_steps.dart';

/// Whether the after-start window is traced: only when the drive passes
/// --dart-define=PERF_TRACE_UI=true, so that a measured gap carries no cost of
/// tracing.
const _traceAfterStart = bool.fromEnvironment('PERF_TRACE_UI');

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the UI isolate through start-up, five tab switches, and the '
      "extensions page, a search, its return and a title page over "
      "SkyStream's template", (tester) async {
    // Served before the probe starts, so their art's drawing, Home's 40
    // posters and Explore's 105 with 8 backdrops, is never in a gap.
    final home = await HomeSteps.serve();
    addTearDown(home.close);
    final explore = await ExploreSteps.serve();
    addTearDown(explore.close);
    final toShell = MaxGapProbe.start();
    var toShellGap = Duration.zero;
    var afterStartGap = Duration.zero;
    // When the after-start window began, as a Timeline.now reading, and how
    // long after that its largest gap began.
    var afterStartAt = 0;
    var worstGapStart = Duration.zero;
    final app = await startApp(
      tester,
      binding,
      plainOrigins: home.plainOrigins,
      // ExploreSteps' alone: no other list here overrides tmdbClientProvider.
      overrides: explore.overrides,
      afterShell: (rest) async {
        toShellGap = toShell.stop();
        Future<void> afterStart() async {
          afterStartAt = Timeline.now;
          final probe = MaxGapProbe.start();
          await rest();
          await realDelay(const Duration(seconds: 10));
          afterStartGap = probe.stop();
          worstGapStart = probe.largestGapStart;
        }

        if (_traceAfterStart) {
          await binding.traceAction(
            afterStart,
            streams: const ['Dart', 'Embedder', 'GC'],
            reportKey: 'ui_after_start',
          );
        } else {
          await afterStart();
        }
      },
    );
    // Under Reduce Motion the tab switches would measure the app's fades.
    expectAnimationsOn(tester, find.byType(AppShell));
    // startApp waited for the first idle mark. A timeline holds it as the
    // instant event skystream.startup.firstIdle.
    final firstIdleAt =
        app.startedAt + app.timeline[StartupMarks.firstIdle]!.inMicroseconds;
    // A traced run's numbers carry the tracing's cost, so they go under a name
    // of their own, and the judged ui.perf.json stays the untraced run's. The
    // start's gaps are reported now, before HomeSteps' package is installed,
    // and the switches' once the five are measured, both before the steps
    // over 2J's screens, so a step that fails loses none of what the budget
    // judges (Ruling 2J-57; Ruling 3E-57, M5). reportPerf merges each report
    // into the one name.
    reportPerf(binding, _traceAfterStart ? 'ui_traced' : 'ui', {
      'to_shell_max_gap_ms': toShellGap.inMicroseconds / 1000,
      'after_start_max_gap_ms': afterStartGap.inMicroseconds / 1000,
      'after_start_worst_gap_at_ms':
          (afterStartAt + worstGapStart.inMicroseconds - firstIdleAt) / 1000,
      // On the trace's own clock, which Timeline.now reads: a trace whose
      // first event comes after the gap's start lost the gap to its ring.
      if (_traceAfterStart) ...{
        'after_start_window_at_trace_us': afterStartAt,
        'after_start_worst_gap_at_trace_us':
            afterStartAt + worstGapStart.inMicroseconds,
      },
    });
    var tabSwitchGap = Duration.zero;
    try {
      // The real Home under the switches: HomeSteps' provider chosen and its
      // feed loaded while Home shows, then the app idle again.
      await home.install(app.container);
      await home.choose();
      await home.untilLoaded();
      await waitForIdle(binding);
      for (final destination in const [
        AppDestination.search,
        AppDestination.explore,
        AppDestination.library,
        AppDestination.settings,
        AppDestination.home,
      ]) {
        final probe = MaxGapProbe.start();
        app.container.read(appNavigatorProvider).goTab(destination);
        await waitForIdle(binding);
        final gap = probe.stop();
        if (gap > tabSwitchGap) tabSwitchGap = gap;
      }
    } finally {
      await home.remove();
      await explore.reset(app.container);
      await explore.close();
    }
    reportPerf(binding, _traceAfterStart ? 'ui_traced' : 'ui', {
      'tab_switch_max_gap_ms': tabSwitchGap.inMicroseconds / 1000,
    });
    // 2J's plain screens over SkyStream's template, each from what opens it
    // until the app is idle again, and the return to Search (Ruling 3G-25),
    // reported under the same name once all four are measured. The template
    // is taken off the app then, or as a step fails, and the suite fails with
    // that step.
    final navigator = app.container.read(appNavigatorProvider);
    final Duration extensionsGap;
    final Duration searchResultsGap;
    final Duration searchReturnGap;
    final Duration titleGap;
    final template = await TemplateSteps.serve(app.container);
    try {
      await template.install();
      await waitForIdle(binding);
      var probe = MaxGapProbe.start();
      navigator.openSettings(SettingsPage.skystream);
      await waitForIdle(binding);
      extensionsGap = probe.stop();
      navigator.goTab(AppDestination.search);
      await waitForIdle(binding);
      probe = MaxGapProbe.start();
      await template.search();
      await waitForIdle(binding);
      searchResultsGap = probe.stop();
      // The return (Ruling 3G-25): the search settled, Home chosen and idle,
      // then Search again, from the tab's press to its list built from the
      // sections its holder kept, with no request (Task 3G-15a).
      await _untilSettled(app.container);
      navigator.goTab(AppDestination.home);
      await waitForIdle(binding);
      probe = MaxGapProbe.start();
      navigator.goTab(AppDestination.search);
      await _untilKeptListBuilt(template.template.plugin.key);
      searchReturnGap = probe.stop();
      await waitForIdle(binding);
      probe = MaxGapProbe.start();
      await template.openFirstTitle();
      await waitForIdle(binding);
      titleGap = probe.stop();
    } finally {
      await template.remove();
    }
    reportPerf(binding, _traceAfterStart ? 'ui_traced' : 'ui', {
      'extensions_max_gap_ms': extensionsGap.inMicroseconds / 1000,
      'search_results_max_gap_ms': searchResultsGap.inMicroseconds / 1000,
      'search_return_max_gap_ms': searchReturnGap.inMicroseconds / 1000,
      'title_max_gap_ms': titleGap.inMicroseconds / 1000,
    });
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 14)));
}

/// Waits up to 30 s, every 16 ms, with Search's controller listened to, for
/// the search to have settled: no section in scope still searching (plan 3G,
/// Task 3G-7), so the return rebuilds Search from the kept sections alone.
///
/// The Search tab must show, its screen holding the controller.
Future<void> _untilSettled(ProviderContainer container) async {
  final tab = container.listen(searchScreenControllerProvider, (_, _) {});
  try {
    await pollUntil(
      () => tab.read().settled,
      within: const Duration(seconds: 30),
      what: 'the search to settle, no section still searching',
    );
  } finally {
    tab.close();
  }
}

/// Waits up to 15 s, every 16 ms, never pumping, for Search's list built from
/// the sections its holder kept, after a return to its tab: the results' list
/// (`search-sections`) and the first card of the section [sectionId] mounted,
/// as a frame after the return draws them (Task 3G-15a's keep-state return;
/// `test/features/search/search_return_test.dart`).
Future<void> _untilKeptListBuilt(String sectionId) => pollUntil(
  () =>
      find
          .byKey(const ValueKey<String>('search-sections'))
          .evaluate()
          .isNotEmpty &&
      findStop('${searchSectionGroup(sectionId)}.0').evaluate().isNotEmpty,
  within: const Duration(seconds: 15),
  what: "Search's list built from the kept sections",
);
