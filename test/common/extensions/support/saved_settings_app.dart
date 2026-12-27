import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' hide LogLevel;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/app/extensions/skystream_join.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_form.dart';
import 'package:skystream/common/extensions/extension_providers.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import '../../../app/support/test_cloudstream.dart';
import '../../../app/support/test_js_pool.dart';
import '../../../app/support/test_preferences.dart';

/// What of the app a save of a SkyStream extension's settings goes through
/// (plan 6D, Task 6D-2), for its tests: the app's own providers of the stores,
/// the pool and the runtime, over a database in memory and a support folder of
/// the test's own, and start-up's join from the installed rows to the runtime.
/// The scripts run in real workers.
final class SavedSettingsApp {
  SavedSettingsApp._(this.container, this.db);

  final ProviderContainer container;
  final AppDatabase db;

  ExtensionPluginStore get plugins =>
      container.read(extensionPluginStoreProvider);
  ExtensionDataStore get data => container.read(extensionDataStoreProvider);
  ExtensionFailureStore get failures =>
      container.read(extensionFailureStoreProvider);
  SkyStreamRuntime get runtime => container.read(skyStreamRuntimeProvider);

  static ExtensionId idOf(String package) =>
      ExtensionId(ExtensionSystem.skystream, package);

  /// The app, its join attached unless [decision] leaves extensions out, as
  /// start-up does it.
  static Future<SavedSettingsApp> start({
    SafeStartDecision decision = SafeStartDecision.normal,
  }) async {
    final preferences = await testPreferences();
    final support = await Directory.systemTemp.createTemp('saved_settings_');
    final db = AppDatabase.memory();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        appSupportDirectoryProvider.overrideWithValue(support),
        preferencesProvider.overrideWithValue(preferences),
        safeStartDecisionProvider.overrideWithValue(decision),
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: false,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 4096,
          ),
        ),
        dataReadyProvider.overrideWith((ref) => Future<void>.value()),
        workerErrorReporterProvider.overrideWithValue(
          (worker, error, stack) {},
        ),
        cloudStreamRuntimeProvider.overrideWith(testCloudStreamRuntime),
        stremioRuntimeProvider.overrideWith(
          (ref) => throw StateError('no Stremio runtime in these tests'),
        ),
        nuvioRuntimeProvider.overrideWith(testNuvioRuntime),
      ],
    );
    final app = SavedSettingsApp._(container, db);
    SkyStreamJoin? join;
    addTearDown(() async {
      await join?.dispose();
      if (container.read(skyStreamRuntimeProvider.exists)) {
        await app.runtime.close();
      }
      if (container.read(jsPoolProvider.exists)) {
        await container.read(jsPoolProvider).close();
      }
      container.dispose();
      await db.close();
      await support.delete(recursive: true);
    });
    if (!decision.skipExtensions) {
      join = SkyStreamJoin.attach(
        app.runtime,
        plugins: () => app.plugins,
        pluginRoot: () => container.read(skyStreamPluginRootProvider).path,
        failures: () => app.failures,
        settled: () => app.data.settled,
        log: container.read(extensionLogProvider),
      );
    }
    return app;
  }

  /// Installs [package] with its [script] and the keys of [manifest], and
  /// waits until it is registered, unless it is not [enabled].
  Future<void> install(
    String package, {
    String script = '',
    Map<String, Object?> manifest = const {},
    bool enabled = true,
    int version = 1,
  }) async {
    final folder = Directory(
      '${container.read(skyStreamPluginRootProvider).path}/$package',
    );
    await folder.create(recursive: true);
    await File('${folder.path}/plugin.js').writeAsString('''
function item(title) {
  return { title: title, url: 'https://site.test/' + title, posterUrl: '' };
}
$script
''');
    final id = idOf(package);
    if (!enabled) await plugins.setEnabled(id, false);
    await plugins.setInstalled(
      id,
      version: '$version',
      repositoryUrl: 'https://repo.invalid/listing',
      name: package,
      detailsJson: jsonEncode({
        'packageName': package,
        'name': package,
        'version': version,
        'baseUrl': 'https://site.test',
        ...manifest,
      }),
    );
    if (enabled && !container.read(safeStartDecisionProvider).skipExtensions) {
      await until(() => registrationOf(package) != null);
    }
  }

  /// The registration of [package], or null while it is not registered.
  int? registrationOf(String package) => runtime.registered
      .where((plugin) => plugin.plugin == idOf(package))
      .firstOrNull
      ?.registration;

  /// The titles a search of [package]'s base provider finds.
  Future<List<String>> search(String package) async => [
    for (final found
        in await runtime
            .provider(SkyStreamRuntime.baseNamespaceOf(package))!
            .search('q', scope: CallScope()))
      found.title,
  ];

  /// What the settings form of [package] gives from its opening on, up to its
  /// last. It is closed then.
  Future<List<ExtensionForm>> formsOf(String package) async {
    final given = <ExtensionForm>[];
    final done = Completer<void>();
    final open = container.listen(extensionFormProvider(idOf(package)), (
      _,
      next,
    ) {
      switch (next) {
        case AsyncData(:final value):
          given.add(value);
          if (!value.asksScript ||
              value.form.complete ||
              value.form.fault != null) {
            done.complete();
          }
        case AsyncError(:final error, :final stackTrace):
          done.completeError(error, stackTrace);
        case _:
      }
    }, fireImmediately: true);
    try {
      await done.future.timeout(const Duration(seconds: 30));
    } finally {
      open.close();
    }
    return given;
  }

  /// Opens the form of [package] and saves [edits] in it.
  Future<bool> save(String package, SkyStreamFormEdits edits) async => container
      .read(saveExtensionFormProvider)((await formsOf(package)).last, edits);

  /// Waits, in real time, until [test] holds.
  Future<void> until(FutureOr<bool> Function() test) async {
    for (var i = 0; i < 2000 && !await test(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await test(), isTrue, reason: 'it did not come to hold');
  }

  /// Gives what a write has set off the time to finish: a read of the rows
  /// after it, and what follows of that.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await pumpEventQueue();
      await plugins.list(ExtensionSystem.skystream);
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
}
