// The stand-ins that the tests of the extension systems' pages share: a catalog
// whose adds, installs, removals and passes are the test's, and the overrides
// that put four of them under the app's own Settings.
//
// Every address is synthetic (`*.test`).
import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/features/extensions/application/extension_settings.dart';
import 'package:skystream/features/extensions/application/new_sources.dart';

/// A catalog of [system] that sends nothing anywhere: each action is kept for the
/// test to read, and does what the test says when it says.
final class FakeCatalog extends Fake
    implements CatalogAddons, CatalogData, CatalogCollections {
  FakeCatalog(this.system);

  @override
  final ExtensionSystem system;

  /// The adds, in order: the address given and the scope.
  final added = <({String address, CallScope scope})>[];

  /// What the last add was given to tell its steps to.
  void Function(CatalogStep step)? tellStep;

  /// What an add does in place of answering a view of [address], when set.
  Future<CatalogRepositoryView> Function(String address, CallScope scope)?
  onAdd;

  /// The addresses removed, in order.
  final removed = <String>[];

  /// What a removal does after it is kept, when set.
  Future<void> Function(String url)? onRemove;

  /// The addresses whose new ones were marked as seen, in order.
  final seen = <String>[];

  @override
  Future<void> markSeen(String repositoryUrl) async => seen.add(repositoryUrl);

  /// Those whose turn has come, in order.
  final begun = <ExtensionId>[];

  /// The installs that were asked for, in order.
  final installs =
      <({ExtensionId plugin, String repositoryUrl, CallScope scope})>[];

  /// What an install does in place of ending at once, when set.
  Future<void> Function(ExtensionId plugin, CallScope scope)? onInstall;

  /// The plugins uninstalled, in order.
  final uninstalled = <ExtensionId>[];

  /// What an uninstall does after it is kept, when set.
  Future<void> Function(ExtensionId plugin)? onUninstall;

  /// Each switch, in order.
  final switched = <({ExtensionId plugin, bool enabled})>[];

  /// What a switch does after it is kept, when set.
  Future<void> Function(ExtensionId plugin, bool enabled)? onSetEnabled;

  /// What becomes of an add-on of Stremio's: a test that has one says it.
  Future<ForgottenAddon?> Function(String url)? onForgetAddon;
  Future<CatalogRepositoryView> Function(String address, CallScope scope)?
  onAddListed;
  Future<CatalogRepositoryView> Function(ForgottenAddon addon, CallScope scope)?
  onAddAgain;
  Future<({int place, int of})?> Function(String url, int by)? onMove;

  @override
  Future<ForgottenAddon?> forget(String url) => onForgetAddon!(url);

  @override
  Future<CatalogRepositoryView> addListed(
    String address, {
    required CallScope scope,
  }) {
    added.add((address: address, scope: scope));
    return onAddListed!(address, scope);
  }

  @override
  Future<CatalogRepositoryView> addAgain(
    ForgottenAddon addon, {
    required CallScope scope,
  }) => onAddAgain!(addon, scope);

  @override
  Future<({int place, int of})?> move(String url, {required int by}) =>
      onMove!(url, by);

  /// How many passes were given to [update].
  int passes = 0;

  /// What [update] does in place of reporting nothing, when set.
  Future<CatalogSystemReport> Function(CatalogPass pass)? onUpdate;

  @override
  Future<CatalogRepositoryView> addRepository(
    String address, {
    required CallScope scope,
    void Function(CatalogStep step)? onStep,
  }) async {
    added.add((address: address, scope: scope));
    tellStep = onStep;
    final onAdd = this.onAdd;
    if (onAdd != null) return onAdd(address, scope);
    return CatalogRepositoryView(
      url: address,
      kind: 'repository',
      position: 0,
      enabled: true,
    );
  }

  /// What [planRemoval] answers; null for a repository that isn't there.
  Future<CatalogRemoval?> Function(String url) onPlan = (_) async =>
      CatalogRemoval();

  /// What each removal was told that it would do.
  final planned = <CatalogRemoval?>[];

  @override
  Future<CatalogRemoval?> planRemoval(String url) => onPlan(url);

  /// Those that left settings behind.
  final keeping = <ExtensionId>{};

  /// Each extension whose settings were deleted, in order.
  final forgotten = <ExtensionId>[];

  @override
  Future<bool> keepsData(ExtensionId plugin) async => keeping.contains(plugin);

  /// How often [leavingData] was asked, and what it does in place of answering
  /// at once, when set.
  int looks = 0;
  Future<void> Function()? onLook;

  /// Those that aren't installed and kept something for the repository that
  /// goes: [leavingData] names them too, by itself.
  final keptFor = <ExtensionId>{};

  /// Those that came back, as [removeLeftData] finds them under its lock.
  final cameBack = <ExtensionId>{};

  @override
  Future<Set<ExtensionId>> leavingData(
    Iterable<ExtensionId> plugins, {
    String? goesWith,
  }) async {
    looks++;
    await onLook?.call();
    return {
      for (final id in {...plugins, if (goesWith != null) ...keptFor})
        if (keeping.contains(id) &&
            (goesWith != null || !cameBack.contains(id)))
          id,
    };
  }

  /// What [removeLeftData] does before it deletes, when set.
  Future<void> Function(ExtensionId plugin)? onForget;

  @override
  Future<bool> removeLeftData(ExtensionId plugin) async {
    await onForget?.call(plugin);
    if (cameBack.contains(plugin)) return false;
    await removeData(plugin);
    return true;
  }

  /// The addresses that settings are kept for, of an extension.
  final kept = <ExtensionId, List<String>>{};

  /// The address that the code of each extension is from.
  final codes = <ExtensionId, String>{};

  /// Where the settings of an extension would go, and come back from: the address
  /// its code is from, but where a test says another, or that nobody knows it.
  final homes = <ExtensionId, String?>{};

  /// Each "Use them here" that was done, in order.
  final taken = <(ExtensionId, String)>[];

  @override
  Future<({String? code, String? home, List<String> of})> keptFrom(
    ExtensionId plugin,
  ) async {
    await keptHold?.future;
    return (
      code: codes[plugin],
      home: homes.containsKey(plugin) ? homes[plugin] : codes[plugin],
      of: [...?kept[plugin]],
    );
  }

  /// Holds what [keptFrom] answers until the test lets it go.
  Completer<void>? keptHold;

  @override
  Future<bool> useKept(
    ExtensionId plugin,
    String address, {
    required String? code,
  }) async {
    if (code != codes[plugin]) return false;
    if (!(kept[plugin]?.remove(address) ?? false)) return false;
    taken.add((plugin, address));
    return true;
  }

  @override
  Future<void> removeData(ExtensionId plugin) async {
    forgotten.add(plugin);
    keeping.remove(plugin);
  }

  @override
  Future<void> removeRepository(String url, {CatalogRemoval? planned}) async {
    removed.add(url);
    this.planned.add(planned);
    await onRemove?.call(url);
  }

  @override
  Future<void> install(
    ExtensionId plugin, {
    required String repositoryUrl,
    required CallScope scope,
    Future<void>? turn,
  }) async {
    installs.add((plugin: plugin, repositoryUrl: repositoryUrl, scope: scope));
    await turn;
    if (scope.isCancelled) throw ExtensionCancelled(plugin);
    begun.add(plugin);
    await onInstall?.call(plugin, scope);
  }

  @override
  Future<void> uninstall(ExtensionId plugin) async {
    uninstalled.add(plugin);
    await onUninstall?.call(plugin);
  }

  @override
  Future<void> setEnabled(ExtensionId plugin, bool enabled) async {
    switched.add((plugin: plugin, enabled: enabled));
    await onSetEnabled?.call(plugin, enabled);
  }

  @override
  Future<CatalogSystemReport> update(CatalogPass pass) async {
    passes++;
    final onUpdate = this.onUpdate;
    if (onUpdate != null) return onUpdate(pass);
    return CatalogSystemReport(system: system);
  }
}

/// The four catalogs, in the update pass's order.
List<FakeCatalog> fourCatalogs() => [
  for (final system in ExtensionSystem.values) FakeCatalog(system),
];

/// The overrides that put four catalogs with nothing in them under the app's own
/// Settings, with [shelf] as what each system's page shows, and the launch's
/// safe-start [decision].
List<Override> pageOverrides({
  SafeStartDecision decision = SafeStartDecision.normal,
  ShelfView shelf = const ShelfView(installed: [], repositories: []),
}) => [
  extensionShelfProvider.overrideWith((ref, system) => Stream.value(shelf)),
  extensionCatalogsProvider.overrideWithValue(
    List<ExtensionCatalog>.unmodifiable(fourCatalogs()),
  ),
  extensionSettingsProvider.overrideWithBuild((_, _) => const {}),
  newSourcesProvider.overrideWith((_) => const Stream.empty()),
  safeStartDecisionProvider.overrideWithValue(decision),
  extensionLogProvider.overrideWithValue((line, {warning = false}) {}),
];

/// A repository's view, as a catalog gives it.
CatalogRepositoryView repoView(
  String url, {
  String? name,
  String kind = 'repository',
  bool enabled = true,
  List<CatalogPackageView> packages = const [],
}) => CatalogRepositoryView(
  url: url,
  kind: kind,
  position: 0,
  enabled: enabled,
  name: name,
  packages: packages,
);

/// A package's view, as a catalog gives it.
CatalogPackageView packageView(ExtensionId id, {String? name}) =>
    CatalogPackageView(
      id: id,
      name: name ?? id.id,
      version: '1',
      enabled: true,
      isNew: false,
      updateAvailable: false,
    );
