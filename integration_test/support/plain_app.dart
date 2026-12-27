/// The app as the device suites start it (plan 2K, Task 2K-4; Ruling 2K-26):
/// CloudStream's catalog reaching a test's own servers over http
/// ([plainCatalogFetcher]), bootstrap()'s root mounted with it
/// ([withPlainOrigins]) through [withRootOverrides], which mounts it with a
/// suite's own overrides too (plan 3B, Ruling 3B-27), and the check that the
/// extension state is fresh ([expectFreshExtensionState]). The core loop
/// starts the app through them, and the JS pool suite's keep case puts the
/// fetcher in a container of its own. Before the app starts, the title kinds
/// suite checks that the build runs as the preview app ([expectPreviewApp]).
library;

import 'dart:io' show Platform;

import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart'
    show expect, isEmpty, isFalse, isTrue, startsWith;
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:sky_core/sky_core.dart' show AppChannel, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show CatalogFetcher;
import 'package:skystream/common/data/data_providers.dart'
    show
        dataReadyProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/app_extension_http.dart'
    show AppExtensionHttp;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show catalogFetcherProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import 'local_http.dart' show PlainOrigins;

/// catalogFetcherProvider as the app builds it, but over PlainOrigins for
/// [plain], which is read at each request: CloudStream's catalog fetches
/// over https alone, and a test's servers speak http.
Override plainCatalogFetcher(Set<String> plain) =>
    catalogFetcherProvider.overrideWith(
      (ref) => CatalogFetcher(
        http: PlainOrigins(
          AppExtensionHttp(() => ref.read(skyDioProvider)),
          plain,
        ),
        scheduler: ref.watch(extensionSchedulerProvider),
        clearance: const AppClearanceAccess(),
      ),
    );

/// bootstrap()'s root mounted again with [more] added after its own
/// overrides, when it is the app's scope, with its key, observers and retry:
/// a suite's own overrides, such as the trim's proof's grid source (plan 3B,
/// Ruling 3B-27). A failure screen with no scope is mounted as it is.
///
/// [more] must not name a provider the root already overrides, as
/// `deviceFactsProvider`: a debug build throws "Tried to override a provider
/// twice" as the scope mounts, and a profile build, which `flutter drive`
/// runs the suites in, checks nothing and keeps the later override, so the
/// one suite would behave by its build mode (Ruling 3B-63).
Widget withRootOverrides(Widget root, List<Override> more) {
  if (root is! ProviderScope) return root;
  return ProviderScope(
    key: root.key,
    overrides: [
      ...root.overrides,
      // The root scope, mounted again, not a scope under it: the app's
      // providers live in the root's container, and read overrides there.
      ...more,
    ],
    observers: root.observers,
    retry: root.retry,
    child: root.child,
  );
}

/// bootstrap()'s root with plainCatalogFetcher(plain) added, through
/// [withRootOverrides]; a failure screen with no scope is mounted as it is.
Widget withPlainOrigins(Widget root, Set<String> plain) =>
    withRootOverrides(root, [plainCatalogFetcher(plain)]);

/// Fails at once, writing nothing, unless the build runs as the preview app,
/// `dev.akash.skystream.preview`: a suite that starts the real app writes the
/// app's own data, and the production app's, `dev.akash.skystream`, is never
/// touched. The build's flavor alone would stand between a suite and that
/// data, so the app's own id is checked, as the JS pool suite's keep case
/// checks it (plan 3K, Ruling 3K-37). Call it before the app starts.
///
/// For Android, iOS and macOS, where the flavor names the app, and
/// package_info_plus's `packageName` is its application or bundle ID. On
/// Windows and Linux `packageName` is `skystream` whatever the channel (the
/// exe's internal name, and the pubspec's), so there it fails every build:
/// those place an app's data by the native name CMake sets, which
/// `integration_test/app_channel_test.dart` checks by the support folder.
Future<void> expectPreviewApp() async {
  expect(
    (await PackageInfo.fromPlatform()).packageName,
    AppChannel.preview.applicationId,
    reason:
        "the suite writes the app's own data: preview app only, on Android, "
        'iOS or macOS',
  );
}

/// Fails at once unless the build runs as the preview app or as a test's own,
/// on every system: its id is the production app's, `dev.akash.skystream`, with
/// a word more. Windows and Linux are asked for the name of the app's data
/// folder, since the package's name says nothing there; on Windows only the
/// preview app has one of its own. Call it before the app starts.
Future<void> expectTestApp() async {
  final own = Platform.isWindows || Platform.isLinux
      ? p.basename((await getApplicationSupportDirectory()).path)
      : (await PackageInfo.fromPlatform()).packageName;
  expect(
    own,
    Platform.isWindows
        ? AppChannel.preview.supportDirectoryName('windows')
        : startsWith('${AppChannel.production.applicationId}.'),
    reason: "the suite writes the app's own data: never the production app's",
  );
}

/// Fails at once, writing nothing, unless the extension state is fresh:
/// safe start leaves extensions in, CloudStream's and Nuvio's switches are
/// on, and no system has a repository or plugin row.
///
/// That is what a suite's cases need (Ruling 2J-23, M6 and M7), not proof of
/// a fresh install, which the suite's runs make (the core loop's "Running
/// it").
Future<void> expectFreshExtensionState(ProviderContainer container) async {
  expect(
    container.read(safeStartDecisionProvider).skipExtensions,
    isFalse,
    reason:
        'earlier launches ended before first idle, so this one leaves '
        'extensions out (safe start): run on a fresh install',
  );
  await container.read(dataReadyProvider.future);
  final prefs = container.read(preferencesProvider);
  for (final (name, key) in [
    ('CloudStream', PrefKeys.cloudStreamEnabled),
    ('Nuvio', PrefKeys.nuvioEnabled),
  ]) {
    expect(
      prefs.peek(key),
      isTrue,
      reason:
          "$name's switch is off: the preview's preferences are not a fresh "
          "install's (on macOS they live in its user defaults)",
    );
  }
  final repositories = container.read(extensionRepositoryStoreProvider);
  final plugins = container.read(extensionPluginStoreProvider);
  for (final system in ExtensionSystem.values) {
    expect(
      await repositories.list(system),
      isEmpty,
      reason: '${system.name} has repository rows: run on a fresh install',
    );
    expect(
      await plugins.list(system),
      isEmpty,
      reason: '${system.name} has plugin rows: run on a fresh install',
    );
  }
}
