// The memory of five title pages lying on top of each other (plan 4B, §6; the
// overview's R10), each a series of 1,200 episodes with its own backdrop and
// poster, then of the app once they are all closed.
//
// It prints the step lines tool/perf/memory_tour.sh reads, and dwells 6 s on
// each: `titles-home` before any page, `title-1` to `title-5`, each opened
// over the one before, and `titles-closed` once Back has closed all five. None
// is of spec §7's tour, so each says budget=no. It runs on Android only, and at
// 1080p under tool/perf/at_1080p.sh (tool/perf/README.md, "The memory suites"):
//
// ```
// bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_titles_test.dart \
//   --out build/perf-titles/memory_titles.memory_tour.json
// ```

// The PERF_TOUR lines are the suite's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/shell/app_shell.dart' show AppShell;

import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';
import 'support/title_steps.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('five title pages open over each other, then close', (
    tester,
  ) async {
    final steps = await TitleSteps.serve();
    addTearDown(steps.close);
    final app = await startApp(tester, binding);
    expectAnimationsOn(tester, find.byType(AppShell));
    try {
      await steps.install(app.container);
      await waitForIdle(binding);
      print('PERF_TOUR step=titles-home budget=no');
      await realDelay(const Duration(seconds: 6));

      steps.open(1);
      await steps.untilLoaded(1);
      await waitForIdle(binding);
      print('PERF_TOUR step=title-1 budget=no');
      await realDelay(const Duration(seconds: 6));

      steps.open(2);
      await steps.untilLoaded(2);
      await waitForIdle(binding);
      print('PERF_TOUR step=title-2 budget=no');
      await realDelay(const Duration(seconds: 6));

      steps.open(3);
      await steps.untilLoaded(3);
      await waitForIdle(binding);
      print('PERF_TOUR step=title-3 budget=no');
      await realDelay(const Duration(seconds: 6));

      steps.open(4);
      await steps.untilLoaded(4);
      await waitForIdle(binding);
      print('PERF_TOUR step=title-4 budget=no');
      await realDelay(const Duration(seconds: 6));

      steps.open(5);
      await steps.untilLoaded(5);
      await waitForIdle(binding);
      print('PERF_TOUR step=title-5 budget=no');
      await realDelay(const Duration(seconds: 6));

      final open = steps.pages;
      for (var n = 0; n < 5; n++) {
        await steps.leave(tester);
        await waitForIdle(binding);
      }
      print('PERF_TOUR step=titles-closed budget=no');
      await realDelay(const Duration(seconds: 6));
      print('PERF_TOUR budget=done');
      print('PERF_TOUR done');
      // Once every sample is taken, whatever they find.
      expect(open, 5, reason: 'the pages lay on top of each other');
      expect(steps.pages, 0);
    } finally {
      await steps.remove();
    }
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 8)));
}
