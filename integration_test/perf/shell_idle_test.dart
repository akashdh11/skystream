// Idle on a device: the real app, started through bootstrap(), asks for no
// frame while nothing changes on the shell (idle_shell.requests_5s). It starts
// on Home, which over a chosen provider shows the hero, whose slide changes
// spec §7 allows: each from its start to its settled, the frame after its
// fade's last (plan 3C, Rulings 3C-3 and 3C-30). So, as Home's own idle suite
// does, the count leaves them out (HeroChanges, PerfBinding.excluding; plan
// 3E, Ruling 3E-18). The driver, test_driver/perf_driver.dart, writes the
// reported metric to build/perf/ for tool/perf/compare.dart. The live
// binding's default timeout is Timeout.none, so the test passes its own.
//
// It counts the framework's own frame requests, since the test binding draws
// every vsync (support/perf_binding.dart). It counts only after first idle, so
// the deferred start-up work is over, and safe start counts the launch as
// complete: two launches in a row stopped before it would show safe start's
// toast here, and the count would measure the toast.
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
//   --target integration_test/perf/shell_idle_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running. Keep the pointer outside the
// window, since a pointer entering or leaving it is a frame request
// (tool/perf/README.md, "Desktop"):
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/shell_idle_test.dart -d macos
// ```

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;

import 'support/hero_changes.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the shell asks for no frame while nothing changes', (
    tester,
  ) async {
    final changes = HeroChanges.install();
    addTearDown(() {
      changes.uninstall();
      binding.excluding = null;
    });
    // What is asked for from a change's start to its settled is the change's,
    // from the app's first frame.
    binding.excluding = () => changes.changing;
    final app = await startApp(tester, binding);
    // Under Reduce Motion an animation that respects it would stop, and the
    // shell would read idle when it is not.
    expectAnimationsOn(
      tester,
      find.byType(AppShell),
      why: 'an animation it stops would read as idle',
    );
    expect(
      app.container.read(safeStartDecisionProvider).skipExtensions,
      isFalse,
      reason:
          'two earlier launches ended before first idle, so the safe-start '
          'toast would be measured',
    );
    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    final before = binding.requests.outside;
    await Future<void>.delayed(const Duration(seconds: 5));
    final requests = binding.requests.outside - before;
    reportPerf(binding, 'idle_shell', {'requests_5s': requests});
    expect(
      requests,
      0,
      reason:
          "the chrome and Home are static but for the hero's slide changes "
          '(spec §7, idle screen)',
    );
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
