// Start-up on a device: the real app, through bootstrap(), from its first
// statement to the first idle moment. The driver,
// test_driver/perf_driver.dart, writes the reported metrics (startup.*) to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout
// is Timeout.none, so the test passes its own.
//
// - first_frame_ms is the first frame built at or after the runApp mark: the
//   harness draws frames of its own before bootstrap() gets there, so the
//   first frame rasterized is not the app's (pre-flight probe L3). For the
//   same reason the marks leave out firstFrame, which those frames complete.
// - shell_interactive_ms is the start of the first 200 ms in which the built
//   shell asks for no frame.
// - The timeline is read after firstIdle, which can come seconds after the
//   shell, and after the database mark, which the data layer can make after
//   first idle (app_startup.dart), so every mark the launch makes is in it.
// - The test ends after first idle, so safe start counts the launch as
//   complete: two launches in a row stopped before it would show its toast on
//   the next.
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
//   --target integration_test/perf/startup_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/startup_test.dart -d macos
// ```

import 'dart:ui' show FramePhase;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/app_providers.dart'
    show systemLongPressTimeoutProvider;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks;

import 'support/frame_recorder.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the shell is up, and start-up completes', (tester) async {
    final recorder = FrameRecorder()..start();
    final app = await startApp(tester, binding);
    final t0 = app.startedAt;
    final timeline = app.timeline;
    // Under Reduce Motion the app's fades would be what start-up measures.
    expectAnimationsOn(tester, find.byType(AppShell));
    await pollUntil(
      () => timeline[StartupMarks.database] != null,
      within: const Duration(seconds: 10),
      what: 'the database mark',
    );
    final first = await recorder.firstFrameBuiltAfter(
      t0 + timeline[StartupMarks.runApp]!.inMicroseconds,
    );
    await recorder.stop();
    expect(
      first,
      isNotNull,
      reason:
          'no frame was built at or after the runApp mark within the 3 s that '
          'FrameRecorder.firstFrameBuiltAfter waits',
    );
    reportPerf(binding, 'startup', {
      'first_frame_ms':
          (first!.timestampInMicroseconds(FramePhase.rasterFinish) - t0) / 1000,
      'shell_interactive_ms': (app.quietAt - 200000 - t0) / 1000,
      'long_press_timeout_ms':
          app.container.read(systemLongPressTimeoutProvider)?.inMilliseconds ??
          -1,
      for (final name in timeline.order)
        if (name != StartupMarks.firstFrame)
          'mark.${name.split('.').last}_ms':
              timeline[name]!.inMicroseconds / 1000,
    });
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
