// The made-up add-ons of Explore's suites (plan 3S, Task 3S-13:
// integration_test/perf/support/explore_addons.dart) on the host: what a device
// run shows only by failing there.
// - install adds both as a person's address does, and installed holds once the
//   app's runtime serves them, not before.
// - The page they give Explore: a catalog a person can browse for each row the
//   suites name, in their order, and none for the one only a search asks.
// - remove leaves no row of either, so the next suite on the install starts
//   without them; twice, or after nothing was added, it does nothing.
// - A failure names the add-on and the error's type, never its address, which
//   holds a key.
//
// The store, the catalog, the runtime and what joins them are the app's own,
// over a database in memory, as test_undo_test.dart has them. The servers are
// real, on the loopback. No check prints an address.
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show AppDatabase;
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:skystream/app/extensions/stremio_join.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import '../../integration_test/perf/support/explore_addons.dart';
import '../app/support/test_preferences.dart';

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// Where the pictures would be: nothing here asks for one.
final _art = Uri.parse('http://127.0.0.1:1/art');

/// The app's Stremio store, catalog and runtime over a database in memory, the
/// installed add-ons registered on the runtime as start-up has it. Closed after
/// the test.
Future<ProviderContainer> _app() async {
  // The catalog logs through talker, which prints outside a release build.
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  final preferences = await testPreferences();
  final db = AppDatabase.memory();
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      appDatabaseProvider.overrideWith((ref) => db),
      preferencesProvider.overrideWithValue(preferences),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      skyDioProvider.overrideWith((ref) {
        final dio = createSkyDio(const SkyHttpConfig());
        ref.onDispose(() => dio.close(force: true));
        return dio;
      }),
    ],
  );
  final join = StremioJoin.attach(
    container.read(stremioRuntimeProvider),
    store: () => container.read(extensionRepositoryStoreProvider),
    preferences: () => preferences,
    log: (_, {bool warning = false}) {},
  );
  addTearDown(() async {
    await join.dispose();
    container.dispose();
    await db.close();
  });
  return container;
}

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done, String what) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > const Duration(seconds: 10)) {
      fail('Timed out waiting for $what.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// The catalogs a person can browse of the add-ons [container]'s runtime has,
/// each as its `type/id`.
List<String> _rows(ProviderContainer container) => [
  for (final entry in browsableCatalogsOf(
    container.read(stremioRuntimeProvider).enabledAddons,
  ).catalogs)
    entry.catalog.key,
];

void main() {
  for (final (name, serve, rows) in [
    (
      'serveStates',
      ExploreAddons.serveStates,
      [
        'movie/popular',
        'series/running',
        'movie/wide',
        'movie/empty',
        'movie/slow',
        'movie/failing',
      ],
    ),
    (
      'serveFull',
      ExploreAddons.serveFull,
      [
        'movie/popular',
        'series/running',
        'movie/wide',
        'movie/new',
        'series/new',
        'series/wide',
        'movie/older',
        'series/older',
      ],
    ),
  ]) {
    test('$name: installed, its rows in order, and taken off with no row '
        'left', () async {
      final app = await _app();
      final addons = await serve(art: _art);
      addTearDown(addons.close);
      expect(addons.installed(app), isFalse);

      await addons.install(app);
      await _until(() => addons.installed(app), 'both to be served');
      expect(_rows(app), rows);
      if (name == 'serveFull') {
        expect(rows, hasLength(ExploreAddons.fullRows), reason: 'the walk');
      }
      expect(addons.requests, greaterThan(0), reason: 'their manifests');

      await addons.remove(app);
      expect(
        await app
            .read(extensionRepositoryStoreProvider)
            .list(ExtensionSystem.stremio),
        isEmpty,
        reason: 'deleted, and not marked removed',
      );
      await _until(
        () => app.read(stremioRuntimeProvider).enabledAddons.isEmpty,
        'the runtime to let both go',
      );
      expect(addons.installed(app), isFalse);
      await addons.remove(app);
    });
  }

  test("an add-on that can't be added fails by its name and the error's type, "
      'with no address', () async {
    final app = await _app();
    final addons = await ExploreAddons.serveStates(art: _art);
    addTearDown(addons.close);
    addons.films.failNext(500, times: 5);
    final failure = await addons
        .install(app)
        .then<TestFailure?>(
          (_) => null,
          onError: (Object error) => error as TestFailure,
        );
    expect(
      failure?.message,
      matches(r'^The add-on Stand-in Films was not added \(\w+\)\.$'),
    );
    expect(addons.installed(app), isFalse);
    await addons.remove(app);
  });
}
