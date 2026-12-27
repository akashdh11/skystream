/// The real-world smoke's links (research B 1.5; plan 2I, Task 2I-7; Ruling
/// 2I-15): a link as it is, or a recipe resolved on the extension runtime the
/// way a viewer's play gets its links.
///
/// - **A recipe installs** through its system's catalog
///   (`lib/common/extensions/catalog_providers.dart`) what the device lacks,
///   then waits until the runtime serves it ([untilServed]). The wait
///   subscribes to the runtime's own `registryChanged` (Ruling 2J-23, B2). It
///   replaces v2's wait on its add-on repository's `isLoading`, which went
///   with Ruling 2I-22 (5). A plugin or add-on switched off, or CloudStream's
///   switch, fails at once and is named: the runtime never serves it then.
///   That includes one the device uninstalled or removed while it was off,
///   which the recipe's install or add brings back with its kept switch.
/// - **It searches and loads** through the runtime's own provider: a SkyStream
///   plugin's, sky_extensions' `SkyStreamProvider` under the `sky` prefix,
///   since the registry has a `SkyStreamProvider` of its own (v2's name), or a
///   CloudStream plugin's first ([servedCloudStream]).
/// - **It asks the links through the player's registry:** of the provider
///   `extensionManagerProvider` lists under the provider's stamp
///   ([registryEntryOf]), or a Stremio add-on's own links ([ownPlayableLinks]),
///   mapped as the player maps them.
/// - **It takes off again what it installed,** each step whatever came of the
///   rest: the suite runs on a test identity of its own, and what could not be
///   taken back stays on it, with a line that says so.
///
/// A [smokeLocal] source is served by the suite's own process, on a
/// `TestHttpServer` of its own: SkyStream's template (`TemplateRepository`) or
/// the synthetic Stremio add-on (`SyntheticExtensions`), each playing the
/// `media` [smokeLinks] is given. Neither is anyone else's extension (the
/// owner's rule).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, MultimediaItem, StreamResult;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart' as sky;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, extensionPluginStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show skyStreamCatalogProvider, stremioAddonCatalogProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/features/player/data/registry/addon_own_links.dart';
import 'package:skystream/features/player/data/registry/addon_playback_launcher.dart';
import 'package:skystream/features/player/data/registry/addon_stream_service.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';

import '../cloudstream/support.dart';
import '../support/synthetic_extensions.dart';
import '../support/template_repository.dart';
import '../support/test_undo.dart';
import 'smoke_sources.dart';

/// [source]'s links, in the order the player is to try them, and what undoes
/// the installs that got them. A local source plays [media]: the scenario
/// server's `hls/master.m3u8`, at the address of the source's own. A recipe
/// that fails throws its error, with its installs undone first.
Future<(List<StreamResult>, Future<void> Function())> smokeLinks(
  WidgetTester tester,
  ProviderContainer container,
  SmokeSource source, {
  required Uri media,
}) async {
  switch (source.kind) {
    case SmokeKind.public:
    case SmokeKind.link:
      return (<StreamResult>[source.stream], () async {});
    case SmokeKind.cloudstream:
      return _cloudStream(tester, container, source);
    case SmokeKind.skystream:
      return _skyStream(tester, container, source, media: media);
    case SmokeKind.stremio:
      return _stremio(tester, container, source, media: media);
  }
}

/// A CloudStream extension, installed from its repository through
/// CloudStream's catalog unless the device has it, and served
/// ([ensureInstalled]), then searched through its first provider.
Future<(List<StreamResult>, Future<void> Function())> _cloudStream(
  WidgetTester tester,
  ProviderContainer container,
  SmokeSource source,
) async {
  final changes = await ensureInstalled(
    tester,
    container,
    repository: source.repository,
    internalName: source.plugin,
  );
  Future<void> undo() => changes.undo(tester, container);
  try {
    final links = await runAsyncOrThrow(tester, () async {
      final (:provider, :entry) = await servedCloudStream(
        container,
        repository: source.repository,
        internalName: source.plugin,
      );
      return _searched(_cloudStreamAsked(provider, entry), source.query);
    });
    return (smokeOrder(links, preferHls: source.preferHls), undo);
  } on Object {
    await undo();
    rethrow;
  }
}

/// A SkyStream plugin: its repository added and the plugin installed through
/// SkyStream's catalog when the device has neither, served, then searched
/// through the first provider its runtime serves for it. A local source is
/// SkyStream's template, its streams at [media].
Future<(List<StreamResult>, Future<void> Function())> _skyStream(
  WidgetTester tester,
  ProviderContainer container,
  SmokeSource source, {
  required Uri media,
}) async {
  _expectExtensionsIn(container);
  final local = source.repository == smokeLocal;
  final where = local ? "the suite's own server" : smokeHost(source.repository);
  final undo = _Undo(tester, 'smoke-${source.id}');
  try {
    var repository = source.repository;
    var plugin = ExtensionIds.skyStream(source.plugin);
    if (local) {
      final server = await runAsyncOrThrow(tester, TestHttpServer.start);
      undo.add(server.close);
      final template = await runAsyncOrThrow(
        tester,
        () => TemplateRepository.start(server, media: media),
      );
      repository = template.repositoryUrl;
      plugin = template.plugin;
    }
    final links = await runAsyncOrThrow(tester, () async {
      final catalog = container.read(skyStreamCatalogProvider);
      // Noted once the device's own rows are in, its repositories and its
      // plugin rows, so that the undo never takes away one of them.
      await container.read(dataReadyProvider.future);
      final before = await catalog.repositories();
      final noted = {
        for (final row
            in await container
                .read(extensionPluginStoreProvider)
                .list(catalog.system))
          row.id: row.installed,
      };
      undo.add(() => _takeBackAddedSince(container, catalog, before, noted));
      final address = repository.trim();
      final view =
          before.where((r) => r.url == address).firstOrNull ??
          await catalog.addRepository(address, scope: sky.CallScope());
      final package = view.packages.where((p) => p.id == plugin).firstOrNull;
      if (package == null) throw StateError('no plugin ${plugin.id} at $where');
      // SkyStream's join registers the plugins switched on alone. The switch
      // is the plugin row's, installed or not: an uninstall keeps it, so a
      // plugin the device uninstalled while it was off would come back off
      // (Ruling 2I-37, n2).
      if (!package.enabled) {
        throw StateError(
          '${plugin.id} is switched off, so SkyStream never serves it',
        );
      }
      final had = before.any(
        (r) =>
            r.packages.any((p) => p.id == plugin && p.installedVersion != null),
      );
      // The note's take-back takes the install back: with the row it wrote,
      // or only uninstalled, over a row the device had.
      if (!had) {
        await catalog.install(
          plugin,
          repositoryUrl: view.url,
          scope: sky.CallScope(),
        );
      }
      final runtime = container.read(skyStreamRuntimeProvider);
      var registered = await untilServed(
        runtime,
        () => runtime.registered.where((r) => r.plugin == plugin).firstOrNull,
        what: '${plugin.id} to be served',
      );
      if (registered.providers == null) {
        // A dynamic plugin's own list is unread until asked for, as a search
        // asks for it.
        await runtime.providersOf(plugin.id);
        registered = runtime.registered.firstWhere((r) => r.plugin == plugin);
      }
      final served = registered.providers?.firstOrNull;
      final provider = served == null
          ? null
          : runtime.provider(served.namespace);
      if (served == null || provider == null) {
        throw StateError('${plugin.id} serves no provider');
      }
      // The stamp 2J puts on the provider's titles: its plugin's package, or
      // `<package>::<sub-provider id>`.
      final stamp = switch (served.subId) {
        null => plugin.id,
        final subId => '${plugin.id}::$subId',
      };
      return _searched(
        _skyStreamAsked(provider, registryEntryOf(container, stamp)),
        source.query,
      );
    });
    return (smokeOrder(links, preferHls: source.preferHls), undo.run);
  } on Object {
    await undo.run();
    rethrow;
  }
}

/// A Stremio add-on, added from its manifest through Stremio's catalog unless
/// the device has it, served, and asked for the title as the player's retry
/// asks its add-on ([ownPlayableLinks]), its links mapped as the player maps
/// them. A local source is the synthetic add-on's film, its stream at [media].
Future<(List<StreamResult>, Future<void> Function())> _stremio(
  WidgetTester tester,
  ProviderContainer container,
  SmokeSource source, {
  required Uri media,
}) async {
  _expectExtensionsIn(container);
  final local = source.manifest == smokeLocal;
  final where = local ? "the suite's own server" : smokeHost(source.manifest);
  final undo = _Undo(tester, 'smoke-${source.id}');
  try {
    var manifest = source.manifest;
    if (local) {
      final server = await runAsyncOrThrow(tester, TestHttpServer.start);
      undo.add(server.close);
      manifest = SyntheticExtensions.start(
        server,
        media: media,
        // The smoke never adds its CloudStream repository, so nothing asks
        // for this plugin, a path of the server's own.
        cloudStreamPlugin: '${server.base.resolve('cs/none.cs3')}',
      ).stremioAddon;
    }
    final links = await runAsyncOrThrow(tester, () async {
      final catalog = container.read(stremioAddonCatalogProvider);
      await container.read(dataReadyProvider.future);
      // The address the catalog stores, and the runtime names the add-on by.
      final address = ExtensionIds.normalizeStremioAddress(manifest);
      var view = (await catalog.repositories())
          .where((r) => r.url == address)
          .firstOrNull;
      if (view == null) {
        view = await catalog.addRepository(manifest, scope: sky.CallScope());
        final added = view.url;
        undo.add(() => takeBack(container, catalog, repositories: [added]));
      }
      // An add-on switched off is never an active one: one the device has, or
      // one it removed while it was off, which the add has just brought back
      // in place, keeping its switch (Ruling 2I-37, n2).
      if (!view.enabled) {
        throw StateError(
          'the add-on at $where is switched off, so Stremio never serves it',
        );
      }
      final runtime = container.read(stremioRuntimeProvider);
      final id = ExtensionIds.stremio(address);
      final addon = await untilServed(
        runtime,
        () => switch (runtime.addon(id)) {
          final addon? when addon.isActive => addon,
          _ => null,
        },
        what: 'the add-on at $where to be served',
      );
      final found = await ownPlayableLinks(
        container.read(addonStreamServiceProvider),
        addon,
        AddonStreamRequest(
          type: source.type,
          contentId: source.imdb,
          videoId: source.type == 'series'
              ? '${source.imdb}:${source.season}:${source.episode}'
              : null,
          season: source.season,
          episode: source.episode,
          imdbId: source.imdb,
        ),
        scope: sky.CallScope(),
      );
      return container
          .read(addonStreamConverterProvider)
          .toStreamResults(found);
    });
    return (links, undo.run);
  } on Object {
    await undo.run();
    rethrow;
  }
}

/// Fails at once, naming safe start, when this launch leaves extensions out
/// (`safeStartDecisionProvider`), as the core loop and the memory tour check
/// it (Ruling 2I-50). Nothing registers on such a launch, and every call on
/// its runtimes ends cancelled, so a recipe that went on would fail on a
/// timeout or a cancel that names neither. What smoke_links_test pins: under
/// safe start the recipe fails at once, naming safe start, asks nothing and
/// writes no row (Ruling 2K-29 (4)).
void _expectExtensionsIn(ProviderContainer container) {
  final decision = container.read(safeStartDecisionProvider);
  if (!decision.skipExtensions) return;
  throw StateError(
    'earlier launches ended before first idle, so this one leaves extensions '
    'out (safe start, after ${decision.failedStarts} failed starts): nothing '
    'would serve the source',
  );
}

/// A served provider as a recipe asks it: the runtime's search and load, each
/// under the scope given, and the links of the registry's entry for it, as
/// the player asks for them.
typedef _Asked = ({
  Future<List<MultimediaItem>> Function(String query, sky.CallScope scope)
  search,
  Future<MultimediaItem> Function(String url, sky.CallScope scope) load,
  Future<List<StreamResult>> Function(String url, sky.CallScope scope) links,
});

/// SkyStream's [provider], with [entry], the registry's provider for it.
_Asked _skyStreamAsked(
  sky.SkyStreamProvider provider,
  SkyStreamProvider entry,
) => (
  search: (query, scope) => provider.search(query, scope: scope),
  load: (url, scope) => provider.load(url, scope: scope),
  links: (url, scope) => entry.loadStreams(url, scope: scope),
);

/// CloudStream's [provider], with [entry], the registry's provider for it.
_Asked _cloudStreamAsked(
  sky.CloudStreamProvider provider,
  SkyStreamProvider entry,
) => (
  search: (query, scope) async =>
      (await provider.search(query, scope: scope)).items,
  load: (url, scope) => provider.load(url, scope: scope),
  links: (url, scope) => entry.loadStreams(url, scope: scope),
);

/// The links of [provider]'s first titles for [query]: each title loaded, and
/// the links of its first episode, or of the title itself, asked until one
/// gives some. A search that fails throws its error.
Future<List<StreamResult>> _searched(_Asked provider, String query) async {
  final scope = sky.CallScope();
  final links = <StreamResult>[];
  for (final item in (await provider.search(query, scope)).take(4)) {
    try {
      final details = await provider.load(item.url, scope);
      final episode = details.episodes?.firstOrNull;
      links.addAll(await provider.links(episode?.url ?? details.url, scope));
    } on Object {
      continue;
    }
    if (links.isNotEmpty) break;
  }
  return links;
}

/// Takes back what [catalog]'s system gained since [before] and [noted] (each
/// plugin row then, by id, and whether it was installed) were taken, through
/// [takeBack] (Rulings 2K-19 and 2K-33), leaving what the device had:
/// - each plugin row written since, the recipe's install's, or the seen row
///   an add's first look writes for every package a repository lists: its
///   plugin uninstalled when installed, then its row deleted;
/// - each plugin installed since over a row the device had: only
///   uninstalled, its row kept;
/// - then each repository active now that [before] did not hold: its row
///   deleted, its listing with it.
///
/// Each step runs whatever came of the others, and the first that failed is
/// thrown once each has been tried.
Future<void> _takeBackAddedSince(
  ProviderContainer container,
  sky.ExtensionCatalog catalog,
  List<sky.CatalogRepositoryView> before,
  Map<ExtensionId, bool> noted,
) async {
  final had = {for (final repository in before) repository.url};
  final rows = await container
      .read(extensionPluginStoreProvider)
      .list(catalog.system);
  await takeBack(
    container,
    catalog,
    plugins: [
      for (final row in rows)
        if (!noted.containsKey(row.id)) row.id,
    ],
    uninstallOnly: [
      for (final row in rows)
        if (row.installed && noted[row.id] == false) row.id,
    ],
    repositories: [
      for (final repository in await catalog.repositories())
        if (!had.contains(repository.url)) repository.url,
    ],
  );
}

/// What a recipe did that it takes back: last first, each step whatever came
/// of those before it. What could not be taken back stays on the test
/// identity, and one line names the source's smoke line, [_name], and the
/// first failure's type.
final class _Undo {
  _Undo(this._tester, this._name);

  final WidgetTester _tester;

  /// The smoke line the steps belong to: `smoke-<id>`.
  final String _name;
  final List<Future<void> Function()> _steps = [];

  void add(Future<void> Function() step) => _steps.add(step);

  /// Takes each step back, once.
  Future<void> run() async {
    final steps = _steps.reversed.toList();
    _steps.clear();
    Object? failure;
    await _tester.runAsync(() async {
      for (final step in steps) {
        try {
          await step();
        } on Object catch (error) {
          failure ??= error;
        }
      }
    });
    if (failure case final Object error) {
      // The smoke line tells how the source played; this one, what it left on
      // the test identity: by the error's type alone, since its message can
      // hold an address. Nothing reads it but a person.
      // ignore: avoid_print
      print(
        'QOE-UNDO $_name: not all it installed was taken back '
        '(${error.runtimeType})',
      );
    }
  }
}
