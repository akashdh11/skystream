// Idle on the real Library, on a device (plan 5A, task 5A-11). The app starts
// through bootstrap(), a usual library is written into its stores (LibrarySteps:
// 500 episodes of 40 shows, 20 films, 60 bookmarks, 300 history titles, some of
// the downloads under way), and each of Library's three tabs is left alone for
// 5 s: none may ask for a frame (idle_library.requests_5s, the most of the
// three). A download that nothing is heard of is still.
//
// Then three of the rows that show load for 20 s, and each is told how far it is
// twice a second, as the engine does it (library_progress). That may draw one
// frame each time, and builds the numbers of three rows, not the list.
//
// The library comes off the app in a finally, whatever the test found. The
// driver, test_driver/perf_driver.dart, writes the reported metrics to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout is
// Timeout.none, so the test passes its own.
//
// It runs only through `flutter drive`, with these flags; Global Constraints of
// docs/superpowers/redesign/phase-1/1j-performance-harness.md say why. On macOS
// leave out --keep-app-running, and keep the pointer outside the window:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/library_idle_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase, LibraryTab;
import 'package:sky_downloads/sky_downloads.dart' show EngineLimits;
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/download_ticks.dart';
import 'package:skystream/features/library/application/downloads_list.dart'
    show DownloadEntry;
import 'package:skystream/features/library/application/library_downloads.dart'
    show downloadsListProvider;
import 'package:skystream/features/library/presentation/downloads_host.dart'
    show downloadStopOf;

import '../support/library_seed.dart';
import 'support/frame_recorder.dart';
import 'support/frame_stats.dart';
import 'support/library_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

/// How long each tab is left alone.
const _window = Duration(seconds: 5);

/// How often the three that load are told of, for 20 s.
const _ticks = 40;

/// The first three rows of Downloads that are on the screen, which load from now
/// on, as their downloads would say.
Future<List<String>> _threeThatLoad(ProviderContainer container) async {
  await LibrarySteps.open(container, LibraryTab.downloads);
  final list = container.read(downloadsListProvider).requireValue;
  final shown = [
    for (final row in list.entries.whereType<DownloadEntry>())
      if (findStop(downloadStopOf(row.key)).evaluate().isNotEmpty) row.taskId,
  ].take(3).toList();
  expect(shown, hasLength(3), reason: 'three rows are on the screen');
  final store = container.read(downloadRecordStoreProvider);
  for (final id in shown) {
    await store.setState(id, DownloadPhase.running);
  }
  return shown;
}

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    'none of the three tabs of a usual library asks for a frame while nobody '
    'does anything',
    (tester) async {
      final library = await LibrarySteps.serve();
      final app = await startApp(tester, binding);
      expectAnimationsOn(tester, find.byType(AppShell));
      try {
        await library.plant(app.container, LibrarySize.usual);
        final asked = <LibraryTab, int>{};
        for (final tab in LibraryTab.values) {
          await LibrarySteps.open(app.container, tab);
          await waitForIdle(
            binding,
            quiet: const Duration(seconds: 2),
            timeout: const Duration(seconds: 30),
            what: 'the ${tab.name} at rest, their pictures drawn',
          );
          final before = binding.requests.total;
          await realDelay(_window);
          asked[tab] = binding.requests.total - before;
        }
        reportPerf(binding, 'idle_library', {
          'requests_5s': asked.values.reduce(math.max),
          for (final MapEntry(key: tab, value: count) in asked.entries)
            '${tab.name}_requests_5s': count,
        });
        expect(asked.values, everyElement(0), reason: '$asked');

        final loading = await _threeThatLoad(app.container);
        await waitForIdle(binding, what: 'three rows that load');
        final ticks = app.container.read(downloadTicksProvider);
        final every = const EngineLimits().tickEvery;
        final before = binding.requests.total;
        final recorder = FrameRecorder()..start();
        const total = 4 << 30;
        for (var n = 1; n <= _ticks; n++) {
          for (final id in loading) {
            ticks.put(
              id,
              DownloadTick(
                bytes: total * n ~/ _ticks,
                total: total,
                speed: (3 << 20) + n * 1000,
                timeLeft: Duration(minutes: _ticks - n),
              ),
            );
          }
          await realDelay(every);
        }
        final frames = await recorder.stop();
        reportPerf(binding, 'library_progress', {
          'requests': binding.requests.total - before,
          ...FrameStats.of(frames).toMetrics(),
        });
        expect(frames, isNotEmpty, reason: 'the rows show it');
      } finally {
        await library.remove(app.container);
      }
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
