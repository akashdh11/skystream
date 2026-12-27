// A big library on a device (plan 5A, task 5A-11): 2,000 downloads and 3,000
// bookmarks (LibrarySteps). Opening Library and each of its tabs, there and
// back, may hold the UI isolate for 50 ms at most until the first row is there
// (library_open.max_gap_ms), and for 16 ms from then on
// (library_after_open.max_gap_ms), while the disk is looked at and the pictures
// come.
//
// The library comes off the app in a finally, whatever the test found. The
// driver, test_driver/perf_driver.dart, writes the reported metrics to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout is
// Timeout.none, so the test passes its own.
//
// It runs only through `flutter drive`, with the flags of library_idle_test:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/library_open_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:sky_test/sky_test.dart' show MaxGapProbe;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;

import '../support/library_seed.dart';
import 'support/library_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('a library of 2,000 downloads and 3,000 bookmarks opens, and goes from tab '
      'to tab, without holding up the app', (tester) async {
    final library = await LibrarySteps.serve();
    final app = await startApp(tester, binding);
    expectAnimationsOn(tester, find.byType(AppShell));
    try {
      await library.plant(app.container, LibrarySize.big);
      await waitForIdle(
        binding,
        timeout: const Duration(minutes: 1),
        what: 'the app at rest after the library was written',
      );
      final opening = <String, double>{}, after = <String, double>{};
      // Library for the first time, its tabs, and back to the first; then
      // away and in again, as from the rail.
      for (final (at, tab) in [
        ...LibraryTab.values,
        LibraryTab.downloads,
      ].indexed) {
        final step = '${at + 1} ${tab.name}';
        final probe = MaxGapProbe.start();
        await LibrarySteps.open(app.container, tab);
        opening[step] = probe.stop().inMicroseconds / 1000;
        final rest = MaxGapProbe.start();
        await waitForIdle(
          binding,
          timeout: const Duration(minutes: 1),
          what: '$step at rest',
        );
        after[step] = rest.stop().inMicroseconds / 1000;
      }
      // The frame that brings Library back also puts away the tab it comes
      // from. Home is a heavy one, Search is not: what lies between the two is
      // Home's. And Home once more, since a way may be faster the second time.
      for (final (step, from) in [
        ('5 again', AppDestination.home),
        ('6 from search', AppDestination.search),
        ('7 once more', AppDestination.home),
      ]) {
        app.container.read(appNavigatorProvider).goTab(from);
        await waitForIdle(binding);
        final probe = MaxGapProbe.start();
        app.container.read(appNavigatorProvider).goTab(AppDestination.library);
        await LibrarySteps.untilThere(
          LibrarySteps.firstStopOf(app.container, LibraryTab.downloads),
        );
        opening[step] = probe.stop().inMicroseconds / 1000;
        final rest = MaxGapProbe.start();
        await waitForIdle(binding);
        after[step] = rest.stop().inMicroseconds / 1000;
      }

      double most(Map<String, double> gaps) =>
          gaps.values.reduce((a, b) => a > b ? a : b);
      reportPerf(binding, 'library_open', {
        'max_gap_ms': most(opening),
        for (final MapEntry(key: step, value: gap) in opening.entries)
          '${step.replaceAll(' ', '_')}_gap_ms': gap,
      });
      reportPerf(binding, 'library_after_open', {
        'max_gap_ms': most(after),
        for (final MapEntry(key: step, value: gap) in after.entries)
          '${step.replaceAll(' ', '_')}_gap_ms': gap,
      });
    } finally {
      await library.remove(app.container);
    }
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 10)));
}
