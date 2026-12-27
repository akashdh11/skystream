/// A test's undo (plan 2K, Task 2K-3; Ruling 2K-19): what a test added to
/// the app, taken off it again through the stores' hard deletes, so that no
/// row of it is left, removed or not. The perf suites' `TemplateSteps.remove`
/// and `Search60Steps.remove`, CloudStream's `CloudStreamChanges.undo` and the
/// real-world smoke's recipes take their installs back through it.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart' show ExtensionCatalog;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider;

/// Takes off the app what a test added, leaving no row (Ruling 2K-19):
/// each of [plugins] uninstalled through [catalog] when it is installed,
/// then its row and its failure rows deleted; then each of [repositories]'
/// rows deleted, its listing with it. Each step within [each], whatever came
/// of the others; the first failure is thrown once all have run. Never a
/// catalog's removeRepository, which keeps the row marked removed.
///
/// Each of [uninstallOnly], a plugin the test installed over a row the device
/// had, is only uninstalled through [catalog] when it is installed, its row
/// kept with the device's choices on it (Ruling 2K-33). The plugins of both
/// kinds come before the repositories.
///
/// A Nuvio repository's scrapers' code files stay in
/// `<support>/nuvio_plugins/` until a pass prunes them: the catalog's removal
/// deletes them (`NuvioCodeStore.deleteRepository`), and this delete doesn't.
/// Harmless for the preview app, which a run installs fresh.
Future<void> takeBack(
  ProviderContainer container,
  ExtensionCatalog catalog, {
  Iterable<ExtensionId> plugins = const [],
  Iterable<ExtensionId> uninstallOnly = const [],
  Iterable<String> repositories = const [],
  Duration each = const Duration(seconds: 10),
}) async {
  // The stores are read at each step, so a read that fails is that step's
  // failure alone.
  final steps = <Future<void> Function()>[
    for (final plugin in plugins) ...[
      () => _uninstallIfInstalled(container, catalog, plugin),
      () => container.read(extensionPluginStoreProvider).remove(plugin),
      () => container.read(extensionFailureStoreProvider).clear(plugin),
    ],
    for (final plugin in uninstallOnly)
      () => _uninstallIfInstalled(container, catalog, plugin),
    for (final url in repositories)
      () => container
          .read(extensionRepositoryStoreProvider)
          .remove(catalog.system, url),
  ];
  (Object, StackTrace)? failure;
  for (final step in steps) {
    try {
      await step().timeout(each);
    } on Object catch (error, stack) {
      failure ??= (error, stack);
    }
  }
  if (failure case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
}

/// Uninstalls [plugin] through [catalog] when its row is installed. One not
/// installed is never asked: Nuvio's uninstall writes a row, a switched-off
/// choice, and Stremio's refuses every one.
Future<void> _uninstallIfInstalled(
  ProviderContainer container,
  ExtensionCatalog catalog,
  ExtensionId plugin,
) async {
  final row = await container.read(extensionPluginStoreProvider).get(plugin);
  if (row?.installed ?? false) await catalog.uninstall(plugin);
}
