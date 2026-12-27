/// The compatibility suite's row drivers (plan 2K, Task 2K-7; Ruling 2K-2):
/// one per kind of row, each running the checks of spec §11 its system has
/// over a container of the app's providers, and giving the row. Both layers
/// run them: the offline layer's host tests (`test/compat/`) and the device
/// suite (`integration_test/compat/`).
///
/// **What each check observes** is Ruling 2K-2's table:
///
/// | Check | SkyStream, CloudStream | Nuvio | Stremio add-on | Cinemeta | OpenSubtitles v3 |
/// |---|---|---|---|---|---|
/// | install | the catalog's add and install; the row installed | the catalog's add; the join lists the scraper among `activeScrapers` | the catalog's add | n/a | n/a |
/// | load | SkyStream: the join registers it with its providers listed; CloudStream: registered from its row (Ruling 2K-27), its `load` naming a provider | the run's status reaches `running` | the join registers it, active | n/a | n/a |
/// | search | its first provider's `search` gives a title | n/a | `search(query, only: {its id})` gives a title | `search(query, only: {Cinemeta's id})`, a stream-only add-on installed, gives a title | n/a |
/// | open | `load` of the title it picks | n/a | `meta` of the title it picks, from the add-on that listed it | `meta` of the title it picks, answered by Cinemeta | n/a |
/// | sources | `loadStreams` of the title's first address gives a stream; a CloudStream screen is the row's to answer; with links not expected, any end but a failure | the run's last status: `links`, or, with links not expected, any end but a failure | `streams` of the title, asked with no title, gives a stream | n/a | `subtitles` for an IMDb id give one |
///
/// **The title a row opens** (Ruling 2K-40, [titleToOpen]): a search counts
/// its titles with a name and an address, and the row opens the first whose
/// name holds its pick, in any case, else the first. So an item with no name
/// or no address (Twitch's first) is never opened, and a row whose film
/// comes after an unrelated title (Internet Archive's) picks it.
///
/// Each check counts what it found (titles, providers, links), and a count
/// of zero fails it with its fixed phrase. One check counts nothing when it
/// passes with nothing found: a sources check with links not expected that
/// ends with none, a Nuvio run's (Ruling 2K-38) or a live channel's (Ruling
/// 2K-40), whose line then has no count ([linksCounted]). A row's reasons
/// are fixed phrases or errors' types (Ruling 2K-2): no address, no plugin's
/// text and no error's message reaches its line.
///
/// **The joins.** A container's catalogs write rows, and a join registers
/// them on its runtime (overview §4.11). So a container the drivers run on
/// has SkyStream's, Nuvio's and Stremio's joins attached, as start-up
/// attaches them ([attachJoins]). CloudStream's join needs a screen to show
/// a plugin's on, which a bare container hasn't, so its row registers its
/// install itself (Ruling 2K-27).
///
/// **Waiting.** A driver waits for a join by listening, never by polling a
/// read: its own wait subscribes to the runtime's `registryChanged`, looks at
/// once and at each change, and at nothing between, and ends on its bound, on
/// a throw, or when the runtime closes, as the CloudStream suite's
/// `untilServed` does (`integration_test/cloudstream/support.dart`), a legacy
/// path this file imports nothing of (Ruling 2K-30, M9). A fake-time test
/// pins that it looks on no clock ([untilRegistered]).
///
/// **Stremio's sources** are asked with no title (Ruling 2K-34): a streams
/// fan-out given a title and no IMDb id looks an opaque id's IMDb id up at
/// Cinemeta first, a host the offline layer must not reach.
///
/// **A `testWidgets` caller** runs [attachJoins] and every driver inside
/// `tester.runAsync`: a join reads its store as it attaches, and a store
/// first read in a case's fake time builds the extension stores' shared write
/// queue there, so every extension write after it would wait for ever.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, MultimediaItem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallError,
        CallScope,
        CallValue,
        CloudStreamPluginSource,
        CloudStreamProvider,
        CloudStreamRuntime,
        CloudStreamUiSession,
        ExtensionRuntime,
        NuvioRunOutcome,
        NuvioRuntime,
        NuvioScraperStatus,
        NuvioStreamRequest,
        NuvioStreamsProgress,
        RegistryChanges,
        SkyStreamRegistered,
        SkyStreamRuntime,
        SkyStreamServed,
        StremioBuiltIns,
        StremioMetaPreview,
        StremioQueryOutcome,
        StremioRuntime,
        StremioStreamRequest,
        StremioStreamsProgress;
import 'package:skystream/app/extensions/nuvio_join.dart' show NuvioJoin;
import 'package:skystream/app/extensions/runtime_join.dart' show RuntimeJoin;
import 'package:skystream/app/extensions/skystream_join.dart'
    show SkyStreamJoin;
import 'package:skystream/app/extensions/stremio_join.dart' show StremioJoin;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionDataStoreProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show
        cloudStreamCatalogProvider,
        nuvioCatalogProvider,
        skyStreamCatalogProvider,
        stremioAddonCatalogProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRootProvider, cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show
        extensionLogProvider,
        skyStreamPluginRootProvider,
        skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import 'compat_row.dart';

/// How long a driver waits for a join to register what a catalog wrote: a
/// read of the rows and a registration, well within it on any device.
const _registryBound = Duration(minutes: 1);

/// How long a Nuvio run may take to pass its gate, its code fetched first.
const _runStartBound = Duration(minutes: 2);

/// How long a Nuvio run may take to end: its budget, 60 s, and the most a
/// check may hold it, 2 minutes, with room to spare.
const _runEndBound = Duration(minutes: 4);

// The checks' fixed phrases.
const _notInstalled = 'the plugin is not installed';
const _noProvider = 'it serves no provider';
const _noTitle = 'the search found no title';
const _nothingToPlay = 'the title has nothing to play';
const _noStream = 'the title gave no stream';
const _openedScreen = 'the plugin opened a screen';

/// SkyStream's, Nuvio's and Stremio's joins attached to [container]'s
/// runtimes, as start-up attaches them; disposed by the returned call.
///
/// As start-up's (`AppStartup`'s `_joinSkyStream` and `_joinRuntime`), each
/// runtime's provider is listened to: a runtime built again gets a join of
/// its own, the old one's disposed, and Stremio's and Nuvio's start with what
/// the old one held. The call disposes the three joins, SkyStream's
/// unregistering what it registered, as start-up's teardown does, and stops
/// listening. The runtimes are the providers' to close.
Future<void> Function() attachJoins(ProviderContainer container) {
  final log = container.read(extensionLogProvider);

  SkyStreamJoin? sky;
  // The last join's detaching: the next join's load rows wait for it.
  Future<void>? skyDetached;
  void leaveSky({bool unregister = false}) {
    final current = sky;
    sky = null;
    if (current == null) return;
    final detached = skyDetached = current.dispose(unregister: unregister);
    unawaited(detached);
  }

  final skyHold = container.listen<SkyStreamRuntime>(
    skyStreamRuntimeProvider,
    (_, runtime) {
      if (identical(sky?.runtime, runtime)) return;
      leaveSky();
      sky = SkyStreamJoin.attach(
        runtime,
        plugins: () => container.read(extensionPluginStoreProvider),
        pluginRoot: () => container.read(skyStreamPluginRootProvider).path,
        failures: () => container.read(extensionFailureStoreProvider),
        settled: () => container.read(extensionDataStoreProvider).settled,
        log: log,
        after: skyDetached,
      );
    },
    onError: (_, _) => leaveSky(),
    fireImmediately: true,
  );
  final stremio = _joined<StremioRuntime, StremioJoin>(
    container,
    stremioRuntimeProvider,
    attach: (runtime) => StremioJoin.attach(
      runtime,
      store: () => container.read(extensionRepositoryStoreProvider),
      preferences: () => container.read(preferencesProvider),
      log: log,
    ),
    handOn: (previous, runtime) => runtime.takeOverFrom(previous),
  );
  final nuvio = _joined<NuvioRuntime, NuvioJoin>(
    container,
    nuvioRuntimeProvider,
    attach: (runtime) => NuvioJoin.attach(
      runtime,
      repositories: () => container.read(extensionRepositoryStoreProvider),
      plugins: () => container.read(extensionPluginStoreProvider),
      log: log,
    ),
    handOn: (previous, runtime) => runtime.takeOverFrom(previous),
  );
  return () async {
    skyHold.close();
    final current = sky;
    sky = null;
    await Future.wait<void>([
      ?current?.dispose(unregister: true),
      stremio(),
      nuvio(),
    ]);
  };
}

/// The join [attach] makes, attached to each runtime [provider] builds in
/// [container], as start-up's `_joinRuntime` attaches Stremio's and Nuvio's:
/// a runtime built again starts with what the old one was told ([handOn]),
/// and the old one's join is disposed. The call disposes the join and stops
/// listening.
Future<void> Function()
_joined<R extends ExtensionRuntime, J extends RuntimeJoin<R>>(
  ProviderContainer container,
  ProviderListenable<R> provider, {
  required J Function(R runtime) attach,
  required void Function(R previous, R runtime) handOn,
}) {
  J? joined;
  void leave() {
    final current = joined;
    joined = null;
    if (current != null) unawaited(current.dispose());
  }

  final hold = container.listen<R>(
    provider,
    (_, runtime) {
      final previous = joined?.runtime;
      if (identical(previous, runtime)) return;
      leave();
      if (previous != null) handOn(previous, runtime);
      joined = attach(runtime);
    },
    onError: (_, _) => leave(),
    fireImmediately: true,
  );
  return () async {
    hold.close();
    final current = joined;
    joined = null;
    await current?.dispose();
  };
}

/// SkyStream's row of [plugin], from the repository at [repositoryUrl],
/// searched for [query]: all five checks.
/// - **install:** SkyStream's catalog adds the repository and installs the
///   plugin, and its row reads installed;
/// - **load:** the join registers it with its providers listed (a dynamic
///   plugin's unread list is none);
/// - **search:** its first provider's search gives a title with a name and an
///   address;
/// - **open:** that provider loads the title [titleToOpen] picks: the first
///   whose name holds [pick], else the first;
/// - **sources:** its streams for the title's first address.
Future<CompatRow> skyStreamRow(
  ProviderContainer c, {
  required String name,
  required String repositoryUrl,
  required ExtensionId plugin,
  required String query,
  String? pick,
}) async {
  final row = CompatRow(
    ExtensionSystem.skystream,
    name,
    checks: CompatCheck.values.toSet(),
  );
  final scope = CallScope();
  try {
    final installed = await row.run(
      CompatCheck.install,
      () async {
        final catalog = c.read(skyStreamCatalogProvider);
        final view = await catalog.addRepository(repositoryUrl, scope: scope);
        await catalog.install(plugin, repositoryUrl: view.url, scope: scope);
        return _installedRows(c, plugin);
      },
      count: (rows) => rows,
      none: _notInstalled,
    );
    if (installed == null) return row;
    final served = await row.run(
      CompatCheck.load,
      () async {
        final runtime = c.read(skyStreamRuntimeProvider);
        return await _until(
              runtime,
              () => _servedOf(runtime.registered, plugin),
            ) ??
            const <SkyStreamServed>[];
      },
      count: (served) => served.length,
      none: _noProvider,
    );
    if (served == null) return row;
    final searched = await row.run(
      CompatCheck.search,
      () async {
        final provider = c
            .read(skyStreamRuntimeProvider)
            .provider(served.first.namespace);
        if (provider == null) throw const CompatCheckFailed(_noProvider);
        return (
          provider: provider,
          titles: _openable(
            await provider.search(query, scope: scope),
            name: _itemName,
            address: _itemAddress,
          ),
        );
      },
      count: (searched) => searched.titles.length,
      none: _noTitle,
    );
    if (searched == null) return row;
    final provider = searched.provider;
    final title = await row.run(
      CompatCheck.open,
      () => provider.load(
        _pickOf(searched.titles, pick, name: _itemName).url,
        scope: scope,
      ),
      count: (title) => _playable(title).length,
      none: _nothingToPlay,
    );
    if (title == null) return row;
    await row.run(
      CompatCheck.sources,
      () => provider.loadStreams(_playable(title).first, scope: scope),
      count: (streams) => streams.length,
      none: _noStream,
    );
    return row;
  } finally {
    scope.cancel();
  }
}

/// CloudStream's row of [internalName], from the repository at
/// [repositoryUrl], searched for [query]: all five checks.
/// - **install:** CloudStream's catalog adds the repository and installs the
///   plugin, and its row reads installed;
/// - **load:** the installed rows registered as start-up's join registers
///   them (Ruling 2K-27): their details read in one query
///   (`installedWithDetails`), made sources off the UI isolate
///   (`CloudStreamPluginSource.readAll`), each registered; then the runtime
///   loads the plugin, naming its providers;
/// - **search:** its first provider's search gives a title with a name and an
///   address;
/// - **open:** that provider loads the title [titleToOpen] picks: the first
///   whose name holds [pick], else the first (Ruling 2K-40). So Twitch's
///   first item, with no name and no address, is never opened;
/// - **sources:** its links for the title's first address. With
///   [linksExpected] false, a call that ends without a failure passes,
///   counting its links, and none with no count ([linksCounted]): a live
///   channel may be offline (Ruling 2K-40).
///
/// While the title opens and its links come, the plugin's screens are heard
/// (`waitingScreens`): each is [onScreen]'s to answer, or, with none, closed
/// at once, failing its check "the plugin opened a screen", with nothing of
/// the screen's text. An [onScreen] that throws closes its screen, and fails
/// the check with its error's type.
Future<CompatRow> cloudStreamRow(
  ProviderContainer c, {
  required String name,
  required String repositoryUrl,
  required String internalName,
  required String query,
  String? pick,
  bool linksExpected = true,
  Future<void> Function(CloudStreamUiSession session)? onScreen,
}) async {
  final row = CompatRow(
    ExtensionSystem.cloudstream,
    name,
    checks: CompatCheck.values.toSet(),
  );
  final scope = CallScope();
  try {
    final installed = await row.run(
      CompatCheck.install,
      () async {
        final catalog = c.read(cloudStreamCatalogProvider);
        final view = await catalog.addRepository(repositoryUrl, scope: scope);
        final plugin = ExtensionIds.cloudStream(view.url, internalName);
        await catalog.install(plugin, repositoryUrl: view.url, scope: scope);
        return (plugin: plugin, rows: await _installedRows(c, plugin));
      },
      count: (installed) => installed.rows,
      none: _notInstalled,
    );
    if (installed == null) return row;
    final plugin = installed.plugin;
    final loaded = await row.run(
      CompatCheck.load,
      () async {
        final runtime = c.read(cloudStreamRuntimeProvider);
        final rows = await c
            .read(extensionPluginStoreProvider)
            .installedWithDetails(ExtensionSystem.cloudstream);
        final sources = await CloudStreamPluginSource.readAll(
          rows,
          cloudStreamRoot: c.read(cloudStreamRootProvider).path,
        );
        for (final source in sources) {
          runtime.register(source);
        }
        return (
          runtime: runtime,
          load: await runtime.load(plugin, scope: scope),
        );
      },
      count: (loaded) => loaded.load.providers.length,
      none: _noProvider,
    );
    if (loaded == null) return row;
    final runtime = loaded.runtime;
    final searched = await row.run(
      CompatCheck.search,
      () async {
        final provider = _firstProviderOf(runtime, plugin);
        if (provider == null) throw const CompatCheckFailed(_noProvider);
        return (
          provider: provider,
          titles: _openable(
            (await provider.search(query, scope: scope)).items,
            name: _itemName,
            address: _itemAddress,
          ),
        );
      },
      count: (searched) => searched.titles.length,
      none: _noTitle,
    );
    if (searched == null) return row;
    final provider = searched.provider;
    final title = await row.run(
      CompatCheck.open,
      () => _hearingScreens(
        runtime,
        plugin,
        onScreen,
        () => provider.load(
          _pickOf(searched.titles, pick, name: _itemName).url,
          scope: scope,
        ),
      ),
      count: (title) => _playable(title).length,
      none: _nothingToPlay,
    );
    if (title == null) return row;
    await row.run(
      CompatCheck.sources,
      () => _hearingScreens(
        runtime,
        plugin,
        onScreen,
        () async => (await provider.loadStreams(
          _playable(title).first,
          scope: scope,
        )).streams,
      ),
      count: (links) =>
          linksCounted(links.length, linksExpected: linksExpected),
      none: 'the title gave no link',
    );
    return row;
  } finally {
    scope.cancel();
  }
}

/// Nuvio's row of [scraper], from the manifest at [manifestUrl], run for
/// [request]: install, load and sources. A Nuvio scraper is never searched,
/// and has no title of its own to open (R§1.1).
/// - **install:** Nuvio's catalog adds the manifest, and the join lists the
///   scraper among the runtime's active scrapers;
/// - **load:** one run of it for [request], past the result cache, reaches
///   `running`, its code fetched and its gate passed. A run that fails first
///   fails it with its failure's type;
/// - **sources:** that run's last status. With [linksExpected], it gives
///   links, counted. Without (Ruling 2K-6's wording, for the Nuvio
///   template), any end but a failure passes: `links`, counted, or `empty`,
///   which counts nothing, so its line has no count (Ruling 2K-38). A failed
///   run fails it with its failure's type, and one that never ends fails it
///   "the run did not end".
Future<CompatRow> nuvioRow(
  ProviderContainer c, {
  required String name,
  required String manifestUrl,
  required String scraper,
  required NuvioStreamRequest request,
  required bool linksExpected,
}) async {
  final row = CompatRow(
    ExtensionSystem.nuvio,
    name,
    checks: const {CompatCheck.install, CompatCheck.load, CompatCheck.sources},
  );
  final scope = CallScope();
  StreamSubscription<NuvioStreamsProgress>? run;
  try {
    final active = await row.run(
      CompatCheck.install,
      () async {
        final view = await c
            .read(nuvioCatalogProvider)
            .addRepository(manifestUrl, scope: scope);
        final id = ExtensionIds.nuvio(view.url, scraper);
        final runtime = c.read(nuvioRuntimeProvider);
        final listed = await _until(
          runtime,
          () =>
              runtime.activeScrapers.any((entry) => entry.id == id) ? id : null,
        );
        return [?listed];
      },
      count: (ids) => ids.length,
      none: 'the join never listed the scraper as active',
    );
    if (active == null) return row;
    final id = active.single;

    // One run: its first status past pending is the load, its last the
    // sources.
    final started = Completer<NuvioScraperStatus?>();
    final ended = Completer<NuvioScraperStatus?>();
    NuvioScraperStatus? last;
    final load = await row.run(
      CompatCheck.load,
      () async {
        run = c
            .read(nuvioRuntimeProvider)
            .streams(request, scope: scope, only: {id}, fresh: true)
            .listen(
              (progress) {
                for (final status in progress.statuses) {
                  if (status.scraper != id) continue;
                  last = status;
                  if (status.outcome != NuvioRunOutcome.pending &&
                      !started.isCompleted) {
                    started.complete(status);
                  }
                }
              },
              onDone: () {
                if (!started.isCompleted) started.complete(null);
                ended.complete(last);
              },
            );
        final status = await started.future.timeout(
          _runStartBound,
          onTimeout: () => null,
        );
        if (status?.outcome == NuvioRunOutcome.failed) {
          throw status?.failure ?? const CompatCheckFailed('the run failed');
        }
        return [?status];
      },
      count: (started) => started.length,
      none: 'the run never started',
    );
    if (load == null) return row;
    await row.run(
      CompatCheck.sources,
      () async {
        final status = await ended.future.timeout(
          _runEndBound,
          onTimeout: () => null,
        );
        return switch (status?.outcome) {
          NuvioRunOutcome.failed =>
            throw status?.failure ?? const CompatCheckFailed('the run failed'),
          NuvioRunOutcome.links || NuvioRunOutcome.empty => status!,
          // No end: still under way as the run's stream ended, or at the
          // bound.
          _ => throw const CompatCheckFailed('the run did not end'),
        };
      },
      // Its links, counted. A run with links not expected that found none
      // counts nothing (Ruling 2K-38).
      count: (status) => linksCounted(
        status.outcome == NuvioRunOutcome.links ? status.count : 0,
        linksExpected: linksExpected,
      ),
      none: 'the run gave no link',
    );
    return row;
  } finally {
    await run?.cancel();
    scope.cancel();
  }
}

/// A Stremio add-on's row, the one at [addonUrl], searched for [query] and
/// asked by [type]: all five checks.
/// - **install:** Stremio's catalog adds the add-on, which reads its
///   manifest;
/// - **load:** the join registers it, active;
/// - **search:** the runtime's search of it alone gives a title with a name
///   and an id (a catalog drops any other);
/// - **open:** the meta of the title [titleToOpen] picks, the first whose
///   name holds [pick], else the first, which the add-on that listed it must
///   give itself: one another add-on or Cinemeta answers fails it;
/// - **sources:** that title's streams, from it alone, asked with no title
///   (Ruling 2K-34), so its id's IMDb id is never looked up at Cinemeta.
Future<CompatRow> stremioRow(
  ProviderContainer c, {
  required String name,
  required String addonUrl,
  required String query,
  required String type,
  String? pick,
}) async {
  final row = CompatRow(
    ExtensionSystem.stremio,
    name,
    checks: CompatCheck.values.toSet(),
  );
  final scope = CallScope();
  try {
    final added = await row.run(
      CompatCheck.install,
      () async {
        final view = await c
            .read(stremioAddonCatalogProvider)
            .addRepository(addonUrl, scope: scope);
        return [ExtensionIds.stremio(view.url)];
      },
      count: (ids) => ids.length,
      none: 'the add-on was not added',
    );
    if (added == null) return row;
    final id = added.single;
    final registered = await row.run(
      CompatCheck.load,
      () async {
        final runtime = c.read(stremioRuntimeProvider);
        final addon = await _until(
          runtime,
          () => runtime.enabledAddons.where((a) => a.id == id).firstOrNull,
        );
        return (runtime: runtime, addons: [?addon]);
      },
      count: (registered) => registered.addons.length,
      none: 'the join registered no active add-on',
    );
    if (registered == null) return row;
    final runtime = registered.runtime;
    final addon = registered.addons.single;
    final titles = await row.run(
      CompatCheck.search,
      () async => _openable(
        await _searched(runtime, query, {id}, scope),
        name: _previewName,
        address: _previewAddress,
      ),
      count: (titles) => titles.length,
      none: _noTitle,
    );
    if (titles == null) return row;
    final titleId = _pickOf(titles, pick, name: _previewName).id;
    final meta = await row.run(
      CompatCheck.open,
      () async {
        final found = await runtime.meta(
          type,
          titleId,
          addonUrl: addon.manifestUrl,
          scope: scope,
        );
        // The add-on's own: the runtime asks every other add-on that takes
        // the id, then Cinemeta, when it has none.
        return [if (found != null && found.addon.id == id) found.meta];
      },
      count: (metas) => metas.length,
      none: 'the add-on gave no meta',
    );
    if (meta == null) return row;
    await row.run(
      CompatCheck.sources,
      () async {
        // No title: given one and no IMDb id, the fan-out would look the
        // opaque id's IMDb id up at Cinemeta first (Ruling 2K-34).
        final progress = await _lastOf(
          runtime.streams(
            StremioStreamRequest(type: type, contentId: titleId),
            scope: scope,
            only: {id},
          ),
        );
        if (progress == null) return const <Object>[];
        for (final status in progress.statuses) {
          if (status.addon == id &&
              status.outcome == StremioQueryOutcome.failed) {
            throw status.failure ??
                const CompatCheckFailed('the add-on failed');
          }
        }
        return progress.streams;
      },
      count: (streams) => streams.length,
      none: _noStream,
    );
    return row;
  } finally {
    scope.cancel();
  }
}

/// Cinemeta's row, a built-in's: search and open. Cinemeta serves no
/// streams.
/// - **search:** Cinemeta's catalogs searched for [query] alone. They are
///   searched only as `searchCatalogs`' fallback: while no add-on installed
///   has a search catalog of its own, and one serves streams. So the
///   stream-only add-on at [streamOnlyAddon] is added through Stremio's
///   catalog first, and the search waits for its join to register it.
/// - **open:** the meta of the title [titleToOpen] picks, the first whose
///   name holds [pick], else the first, which Cinemeta answers.
Future<CompatRow> cinemetaRow(
  ProviderContainer c, {
  required String streamOnlyAddon,
  required String query,
  String? pick,
}) async {
  final cinemeta = StremioBuiltIns.cinemeta;
  final row = CompatRow(
    ExtensionSystem.stremio,
    cinemeta.manifest!.name,
    checks: const {CompatCheck.search, CompatCheck.open},
  );
  final scope = CallScope();
  try {
    final searched = await row.run(
      CompatCheck.search,
      () async {
        final runtime = c.read(stremioRuntimeProvider);
        final view = await c
            .read(stremioAddonCatalogProvider)
            .addRepository(streamOnlyAddon, scope: scope);
        final id = ExtensionIds.stremio(view.url);
        final registered = await _until(
          runtime,
          () => runtime.enabledAddons.any((a) => a.id == id) ? id : null,
        );
        if (registered == null) {
          throw const CompatCheckFailed(
            'the stream-only add-on was not registered',
          );
        }
        return (
          runtime: runtime,
          titles: _openable(
            await _searched(runtime, query, {cinemeta.id}, scope),
            name: _previewName,
            address: _previewAddress,
          ),
        );
      },
      count: (searched) => searched.titles.length,
      none: _noTitle,
    );
    if (searched == null) return row;
    final runtime = searched.runtime;
    await row.run(
      CompatCheck.open,
      () async {
        final title = _pickOf(searched.titles, pick, name: _previewName);
        final found = await runtime.meta(
          title.type,
          title.id,
          addonUrl: cinemeta.manifestUrl,
          scope: scope,
        );
        return [if (found != null && found.addon.id == cinemeta.id) found.meta];
      },
      count: (metas) => metas.length,
      none: 'Cinemeta gave no meta',
    );
    return row;
  } finally {
    scope.cancel();
  }
}

/// OpenSubtitles v3's row, a built-in's: its subtitles for the film
/// [imdbId] stand for its sources.
Future<CompatRow> openSubtitlesRow(
  ProviderContainer c, {
  required String imdbId,
}) async {
  final openSubtitles = StremioBuiltIns.openSubtitles;
  final row = CompatRow(
    ExtensionSystem.stremio,
    openSubtitles.manifest!.name,
    checks: const {CompatCheck.sources},
  );
  final scope = CallScope();
  try {
    await row.run(
      CompatCheck.sources,
      () => c
          .read(stremioRuntimeProvider)
          .subtitles(openSubtitles, 'movie', imdbId, scope: scope),
      count: (subtitles) => subtitles.length,
      none: 'no subtitle',
    );
    return row;
  } finally {
    scope.cancel();
  }
}

/// The title a row opens of a search's [titles] (Ruling 2K-40): of those
/// with a [name] and an [address], the first whose name holds [pick], in any
/// case, else the first. Null when none has both: an item with no name or no
/// address, as Twitch's search puts first, is no title to open. The drivers
/// count a search's titles so ([_openable]) and open its pick so
/// ([_pickOf]); offline_rows_test.dart drives a SkyStream row through it.
@visibleForTesting
T? titleToOpen<T>(
  Iterable<T> titles, {
  String? pick,
  required String Function(T title) name,
  required String Function(T title) address,
}) {
  final openable = _openable(titles, name: name, address: address);
  return openable.isEmpty ? null : _pickOf<T>(openable, pick, name: name);
}

/// [titles] a row can open, in their order: those with a [name] and an
/// [address], neither blank.
List<T> _openable<T>(
  Iterable<T> titles, {
  required String Function(T title) name,
  required String Function(T title) address,
}) => [
  for (final title in titles)
    if (name(title).trim().isNotEmpty && address(title).trim().isNotEmpty)
      title,
];

/// Of [openable], which is not empty, the first whose [name] holds [pick],
/// in any case; else the first.
T _pickOf<T>(
  List<T> openable,
  String? pick, {
  required String Function(T title) name,
}) {
  final wanted = pick?.toLowerCase() ?? '';
  if (wanted.isNotEmpty) {
    for (final title in openable) {
      if (name(title).toLowerCase().contains(wanted)) return title;
    }
  }
  return openable.first;
}

/// What a sources check counts of a call that ended without a failure, with
/// [links] links (Rulings 2K-38 and 2K-40): the links when there are any;
/// with none, 0 when links are expected, which fails the check, and null
/// when they are not, which passes it with no count. A live channel may be
/// offline (Twitch), and the Nuvio template answers no link.
@visibleForTesting
int? linksCounted(int links, {required bool linksExpected}) =>
    links > 0 ? links : (linksExpected ? 0 : null);

/// The drivers' own wait ([_until]), as it is, for its test alone
/// (`test/compat/compat_wait_test.dart`), which tells listening from polling
/// in fake time (Ruling 2K-38, m3).
@visibleForTesting
Future<T?> untilRegistered<T extends Object>(
  RegistryChanges runtime,
  T? Function() look, {
  Duration within = _registryBound,
}) => _until(runtime, look, within: within);

/// What [look] finds on [runtime]: asked at once, then at each change of
/// its registry, until it gives a value, or [within] passes, which gives
/// null. A [look] that throws fails the wait with its error, and the
/// runtime's close fails it "the runtime closed".
///
/// It subscribes to the runtime's own `registryChanged`, as `RegistryChanges`
/// asks of a reader (Ruling 2J-23, B2): every event is the same, so a
/// provider of it would tell once, and a wait that polled a read would never
/// move while nothing listens (Ruling 2J-56). It looks at nothing between
/// events, on no clock: a change no event tells is found at the next event,
/// or never. Its test pins that in fake time ([untilRegistered]).
Future<T?> _until<T extends Object>(
  RegistryChanges runtime,
  T? Function() look, {
  Duration within = _registryBound,
}) async {
  final found = Completer<T?>();
  void check() {
    if (found.isCompleted) return;
    try {
      if (look() case final T value) found.complete(value);
    } on Object catch (error, stack) {
      found.completeError(error, stack);
    }
  }

  final changes = runtime.registryChanged.listen(
    (_) => check(),
    onDone: () {
      if (!found.isCompleted) {
        found.completeError(const CompatCheckFailed('the runtime closed'));
      }
    },
  );
  final bound = Timer(within, () {
    if (!found.isCompleted) found.complete(null);
  });
  try {
    check();
    return await found.future;
  } finally {
    bound.cancel();
    await changes.cancel();
  }
}

/// How many of [plugin]'s rows read installed: 1 or 0.
Future<int> _installedRows(ProviderContainer c, ExtensionId plugin) async {
  final record = await c.read(extensionPluginStoreProvider).get(plugin);
  return (record?.installed ?? false) ? 1 : 0;
}

/// The providers [registered] lists [plugin] serving, or null while it is
/// not registered, or a dynamic plugin whose list is unread.
List<SkyStreamServed>? _servedOf(
  Iterable<SkyStreamRegistered> registered,
  ExtensionId plugin,
) {
  for (final entry in registered) {
    if (entry.plugin == plugin) return entry.providers;
  }
  return null;
}

/// [plugin]'s first provider on [runtime], from its last load: null when it
/// lists none.
CloudStreamProvider? _firstProviderOf(
  CloudStreamRuntime runtime,
  ExtensionId plugin,
) => runtime.providers().where((p) => p.plugin == plugin).firstOrNull;

/// A SkyStream or CloudStream title's name and address, which the title
/// rule reads ([titleToOpen]).
String _itemName(MultimediaItem item) => item.title;
String _itemAddress(MultimediaItem item) => item.url;

/// A Stremio title's name and address, its id, which the title rule reads.
String _previewName(StremioMetaPreview preview) => preview.name;
String _previewAddress(StremioMetaPreview preview) => preview.id;

/// The addresses a title's Play asks links for, the first first: its
/// episodes', else its own (`SourcesRequest.videoUrl`).
List<String> _playable(MultimediaItem title) {
  final episodes = title.episodes;
  if (episodes != null && episodes.isNotEmpty) {
    return [for (final episode in episodes) episode.url];
  }
  return [if (title.url.isNotEmpty) title.url];
}

/// The titles [runtime]'s search of [query] gives from the add-ons of
/// [only], each once, as Search shows it, also when two of their catalogs have
/// it. A catalog's failure fails it, by its failure.
Future<List<StremioMetaPreview>> _searched(
  StremioRuntime runtime,
  String query,
  Set<ExtensionId> only,
  CallScope scope,
) async {
  final titles = <StremioMetaPreview>[];
  final given = <(ExtensionId, String, String)>{};
  await for (final result in runtime.search(query, scope: scope, only: only)) {
    switch (result) {
      case CallValue(:final value):
        titles.addAll([
          for (final title in value.items)
            if (given.add((result.extension, title.type, title.id))) title,
        ]);
      case CallError(:final failure):
        throw failure;
    }
  }
  return titles;
}

/// [progress]'s last snapshot, or null when it closed with none.
Future<StremioStreamsProgress?> _lastOf(
  Stream<StremioStreamsProgress> progress,
) => progress.fold<StremioStreamsProgress?>(null, (_, snapshot) => snapshot);

/// [body], with [plugin]'s screens heard on [runtime] while it runs: each
/// given to [onScreen], or, with none, closed at once, and the check failed
/// "the plugin opened a screen" whatever [body] gave. An [onScreen] that
/// throws closes its screen, and fails the check with its error.
Future<T> _hearingScreens<T extends Object>(
  CloudStreamRuntime runtime,
  ExtensionId plugin,
  Future<void> Function(CloudStreamUiSession session)? onScreen,
  Future<T> Function() body,
) async {
  var closed = false;
  Object? answerFailed;
  final screens = runtime.waitingScreens.listen((session) {
    if (session.plugin != plugin) return;
    final answer = onScreen;
    if (answer == null) {
      closed = true;
      unawaited(session.close(force: true));
      return;
    }
    unawaited(() async {
      try {
        await answer(session);
      } on Object catch (error) {
        answerFailed ??= error;
        await session.close(force: true);
      }
    }());
  });
  T? value;
  (Object, StackTrace)? failure;
  try {
    value = await body();
  } on Object catch (error, stack) {
    failure = (error, stack);
  } finally {
    await screens.cancel();
  }
  if (closed) throw const CompatCheckFailed(_openedScreen);
  if (answerFailed case final error?) throw error;
  if (failure case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
  return value!;
}
