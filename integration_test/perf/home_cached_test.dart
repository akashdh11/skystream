// The install that startup.home_cached_ms's cold launches start from, on an
// Android device (plan 3E, Ruling 3E-22). The app starts through bootstrap(),
// and HomeSteps' package is installed, chosen for Home and loaded: a home of
// 12 sections of 20 titles, each with a poster, and 7 backdrops for the hero.
// Then it waits for the snapshot Home's feed saves of that home once it has
// landed, and checks it holds the home's sections: the rows a cold launch
// shows first.
//
// It leaves the package installed and chosen, and the snapshot saved: the one
// suite the finally rule lets off (Ruling 3E-18, N6), since the launches after
// its drive start from them. tool/perf/home_cached.sh clears the app's data
// before the drive and again at its end, however it ends, so no later step
// starts with the package chosen. It reports nothing, and its servers stop as
// the test ends: the launches read the snapshot, and the live load they start
// finds no server.
//
// It runs only through tool/perf/home_cached.sh, a step of its own, which
// drives it once, then installs the app's own profile build over it with
// `adb install -r` and makes the launches. run_android.sh's suites' loop leaves
// it out (I7). The drive passes --keep-app-running: without it flutter drive
// uninstalls the app as the drive ends, and the second of two such drives
// emptied the install (Ruling 3D-45). The live binding's default timeout is
// Timeout.none, so the test passes its own: 4 minutes.
//
// The script's drive:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/home_cached_test.dart -d SERIAL
// ```

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show HomeSnapshot;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show homeSnapshotStoreProvider;

import 'support/home_steps.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets(
    "HomeSteps' package is installed, chosen and loaded on Home, and its "
    'snapshot saved, and all of it left in place for the cold launches',
    (tester) async {
      final home = await HomeSteps.serve();
      addTearDown(home.close);
      final app = await startApp(
        tester,
        binding,
        plainOrigins: home.plainOrigins,
      );
      expectAnimationsOn(tester, find.byType(AppShell));
      // No finally takes the package back (N6): the launches after the drive
      // start from it, installed and chosen, and the script clears the app's
      // data at its end.
      await home.install(app.container);
      final provider = await home.choose();
      final loaded = await home.untilLoaded();
      final snapshot = await _savedSnapshot(app.container, provider.id);
      expect(
        [for (final section in snapshot.sections) section.key],
        [for (final section in loaded.sections) section.key],
        reason:
            "the snapshot holds the loaded home's sections, in its order: "
            'the rows a cold launch shows first',
      );
      app.restore();
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

/// The snapshot Home's feed saved of [providerId]'s home, read from Home's
/// snapshot store. The feed saves it once the home has landed, without
/// waiting, so this looks every 100 ms, in real time, and fails at 10 s,
/// naming what it waited for. It never pumps.
Future<HomeSnapshot> _savedSnapshot(
  ProviderContainer container,
  String providerId,
) async {
  final store = container.read(homeSnapshotStoreProvider);
  final clock = Stopwatch()..start();
  while (true) {
    final saved = await store.read(providerId);
    if (saved != null) return saved;
    if (clock.elapsed >= const Duration(seconds: 10)) {
      throw TestFailure(
        "Timed out waiting for the snapshot Home's feed saves of "
        '$providerId once its home has landed.',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}
