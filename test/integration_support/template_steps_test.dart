// The perf suites' steps over 2J's screens (integration_test/perf/support/
// template_steps.dart), on the host: what a device run shows only by failing
// there (Ruling 2J-57, M2 to M4).
// - The install waits for the template's provider with the view listened to:
//   Riverpod pauses a stream provider nothing listens to, so a view polled
//   with `read` alone never moves, as on Television_4K in Task 2J-11.
// - The clean-up never throws, since the suites call it in a `finally`, where
//   a throw would hide the suite's own failure. It leaves no row: it
//   uninstalls through the catalog, then deletes the template's rows, never
//   a removeRepository, which keeps the row marked removed (Ruling 2K-19).
// - The title wait walks the widget tree only until the page is there.
// - A failure of steps no budget judges is kept, and thrown after.
//
// The catalog is the extension page's fake, and the server and the template
// are real: a loopback TestHttpServer and the bundled assets/plugins/. The
// stores are the app's own, over a database in memory.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionFailureKinds, ExtensionRepository;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        searchableProvidersProvider;

import '../../integration_test/perf/support/template_steps.dart';
import '../features/extensions/support/extension_page_fakes.dart'
    show FakeCatalog;
import '../support/first_profile.dart';

/// Runs [body] and gives what it printed, its own result beside it.
Future<(T, List<String>)> _printing<T>(Future<T> Function() body) async {
  final lines = <String>[];
  final result = await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (_, _, _, line) => lines.add(line),
    ),
  );
  return (result, lines);
}

/// The view's one entry for [plugin], in [state].
SearchableProviders _viewOf(ExtensionId plugin, SearchableState state) =>
    SearchableProviders([
      SearchableProvider(
        id: plugin.key,
        system: ExtensionSystem.skystream,
        plugin: plugin,
        name: 'template',
        state: state,
      ),
    ]);

void main() {
  // The template's bundle is read through rootBundle. A wait that runs out
  // names the texts on screen (pollUntil), so there is a tree to read.
  TestWidgetsFlutterBinding.ensureInitialized().attachRootWidget(
    const SizedBox.shrink(),
  );

  group('install', () {
    test(
      'listens to the searchable-providers view while it waits, so a '
      'view that moves only while it is listened to still reaches ready',
      () async {
        final catalog = FakeCatalog(ExtensionSystem.skystream);
        final view = StreamController<SearchableProviders>();
        addTearDown(view.close);
        // For the tear-down's remove, which deletes the template's rows.
        final db = AppDatabase.memory();
        addTearDown(db.close);
        final container = ProviderContainer(
          overrides: [
            extensionCatalogsProvider.overrideWithValue([catalog]),
            safeStartDecisionProvider.overrideWithValue(
              SafeStartDecision.normal,
            ),
            searchableProvidersProvider.overrideWith((ref) => view.stream),
            appDatabaseProvider.overrideWith((ref) => db),
            firstProfileOpen,
          ],
        );
        addTearDown(container.dispose);
        final steps = await TemplateSteps.serve(container);
        addTearDown(steps.remove);
        final plugin = steps.template.plugin;
        // Pending at once, then ready a moment later, as the join registers the
        // plugin on a device.
        view.add(_viewOf(plugin, SearchableState.pending));
        final ready = Timer(
          const Duration(milliseconds: 200),
          () => view.add(_viewOf(plugin, SearchableState.ready)),
        );
        addTearDown(ready.cancel);

        await steps.install();

        expect(catalog.added.single.address, steps.template.repositoryUrl);
        final install = catalog.installs.single;
        expect(install.plugin, plugin);
        expect(install.repositoryUrl, steps.template.repositoryUrl);
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );
  });

  group('remove', () {
    // In the remove group, so its full name is the brief's: "remove
    // uninstalls through the catalog and ...".
    test("uninstalls through the catalog and deletes the plugin's and the "
        "repository's rows, calling no removeRepository; a failure is a "
        'PERF_TEMPLATE line, and the server stops', () async {
      final catalog = FakeCatalog(ExtensionSystem.skystream)
        ..onUninstall = ((_) async => throw StateError('the store is gone'));
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          extensionCatalogsProvider.overrideWithValue([catalog]),
          appDatabaseProvider.overrideWith((ref) => db),
          firstProfileOpen,
        ],
      );
      addTearDown(container.dispose);
      final steps = await TemplateSteps.serve(container);
      final served = Uri.parse(steps.template.repositoryUrl);
      final plugin = steps.template.plugin;
      // The rows the template's install leaves, the fake catalog writing
      // none: its repository's, its plugin's, installed, and a failure's.
      final repositories = container.read(extensionRepositoryStoreProvider);
      final plugins = container.read(extensionPluginStoreProvider);
      final failures = container.read(extensionFailureStoreProvider);
      await repositories.upsert(
        ExtensionRepository(
          system: ExtensionSystem.skystream,
          url: steps.template.repositoryUrl,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.utc(2026, 11, 21),
        ),
      );
      await plugins.setInstalled(
        plugin,
        version: '1',
        repositoryUrl: steps.template.repositoryUrl,
      );
      await failures.record(
        plugin,
        ExtensionFailureKinds.load,
        'it would not load',
      );

      final (_, printed) = await _printing(steps.remove);

      expect(catalog.uninstalled, [plugin]);
      expect(
        catalog.removed,
        isEmpty,
        reason: 'a removeRepository keeps the row, marked removed',
      );
      expect(
        [
          ...await repositories.list(ExtensionSystem.skystream),
          ...await plugins.list(ExtensionSystem.skystream),
          ...await failures.list(),
        ],
        isEmpty,
        reason: 'every row deleted, though the uninstall failed',
      );
      expect(printed, [
        'PERF_TEMPLATE could not take the template back: '
            'Bad state: the store is gone',
      ]);
      await expectLater(
        Socket.connect(served.host, served.port),
        throwsA(isA<SocketException>()),
        reason: 'the server stopped',
      );
    });
  });

  group('carryOn', () {
    test('keeps what the steps threw, with its stack trace, prints it as a '
        'PERF_FAILED line, and throws nothing; throwAgain throws it with that '
        'stack trace', () async {
      final error = StateError('the title never loaded');
      StackTrace? thrownAt;
      final (kept, printed) = await _printing(
        () => carryOn("the tour's steps", () async {
          try {
            throw error;
          } on StateError catch (_, stackTrace) {
            thrownAt = stackTrace;
            rethrow;
          }
        }),
      );
      expect(printed, [
        "PERF_FAILED the tour's steps, carried on past: "
            'Bad state: the title never loaded',
      ]);
      expect(kept?.error, same(error));
      expect('${kept?.stackTrace}', '$thrownAt');
      Object? again;
      StackTrace? againAt;
      try {
        kept!.throwAgain();
      } on Object catch (thrown, stackTrace) {
        again = thrown;
        againAt = stackTrace;
      }
      expect(again, same(error));
      expect('$againAt', '$thrownAt');
    });

    test('gives null, and prints nothing, when the steps pass', () async {
      var ran = false;
      final (kept, printed) = await _printing(
        () => carryOn("the tour's steps", () async => ran = true),
      );
      expect(ran, isTrue);
      expect(kept, isNull);
      expect(printed, isEmpty);
    });
  });

  test('the title wait looks for the page until it is there, then asks only '
      'for its state, so the widget tree is walked only until then', () async {
    var finds = 0;
    var asks = 0;
    await untilFoundAndLoaded<String>(
      find: () => ++finds < 3 ? null : 'the page',
      loaded: (key) {
        expect(key, 'the page');
        return ++asks == 4;
      },
      within: const Duration(seconds: 10),
      what: 'the page to load',
    );
    expect(finds, 3, reason: 'once the page is there it is not looked for');
    expect(asks, 4);
  });
}
