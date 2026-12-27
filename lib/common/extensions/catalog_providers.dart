import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show EveryHistory, PrefKeys, Profile;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFetcher,
        CatalogShortcodes,
        CloudStreamCatalog,
        ExtensionCatalog,
        NuvioCatalog,
        SkyStreamCatalog,
        StremioAddonCatalog,
        StremioAddressPlaces;
import 'package:skystream/common/data/data_providers.dart'
    show
        downloadRecordStoreProvider,
        extensionCatalogStoreProvider,
        extensionDataStoreProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        profileFilesProvider,
        preferencesProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRootProvider, cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show
        extensionLogProvider,
        extensionSchedulerProvider,
        skyStreamPluginRootProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioCodeStoreProvider, nuvioPlatformName, nuvioSettingsVaultProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;

part 'catalog_providers.g.dart';

// The four extension systems' catalogs (plan 2H-9, Rulings 2H-1 and 2H-10):
// one API per system for what a person does with its extensions, and its step
// of the update pass.
//
// Each is kept alive and built once for the container, so each system has one
// `CatalogLock`, which the update pass, "Check for updates", a person's actions
// and CloudStream's join all share. A catalog reads its runtime, its stores,
// its folder and its switch through `ref.read` at each use, and keeps none of
// them: a runtime built again (a new RAM class) or a store built again (a
// storage Retry) is reached by the next call, and no catalog is built again.

/// The catalogs' fetcher (Ruling 2H-6): one call on [extensionSchedulerProvider]'s
/// `http` lane per fetch, over the app's HTTP ([AppExtensionHttp] over
/// `skyDioProvider`'s client, read at each request) and its bot-check
/// clearance ([AppClearanceAccess]).
@Riverpod(keepAlive: true)
CatalogFetcher catalogFetcher(Ref ref) => CatalogFetcher(
  http: AppExtensionHttp(() => ref.read(skyDioProvider)),
  scheduler: ref.watch(extensionSchedulerProvider),
  clearance: const AppClearanceAccess(),
);

/// The short codes SkyStream's and CloudStream's catalogs look up (Ruling
/// 2H-17), over the same HTTP and scheduler as [catalogFetcherProvider].
@Riverpod(keepAlive: true)
CatalogShortcodes catalogShortcodes(Ref ref) => CatalogShortcodes(
  http: AppExtensionHttp(() => ref.read(skyDioProvider)),
  scheduler: ref.watch(extensionSchedulerProvider),
);

/// SkyStream's catalog (plan 2H-6): its repositories and collections, the
/// plugins installed from them under `skyStreamPluginRootProvider`'s folder,
/// and its step of the update pass. The GitHub proxy
/// (`PrefKeys.githubProxyEnabled`) is read at each fetch. SkyStream's join
/// registers what its rows say.
@Riverpod(keepAlive: true)
SkyStreamCatalog skyStreamCatalog(Ref ref) => SkyStreamCatalog(
  fetcher: ref.watch(catalogFetcherProvider),
  shortcodes: ref.watch(catalogShortcodesProvider),
  pluginRoot: () => ref.read(skyStreamPluginRootProvider),
  repositories: () => ref.read(extensionRepositoryStoreProvider),
  plugins: () => ref.read(extensionPluginStoreProvider),
  failures: () => ref.read(extensionFailureStoreProvider),
  data: () => ref.read(extensionDataStoreProvider),
  writes: () => ref.read(extensionCatalogStoreProvider),
  githubProxy: () =>
      ref.read(preferencesProvider).peek(PrefKeys.githubProxyEnabled),
  log: ref.read(extensionLogProvider),
);

/// CloudStream's catalog (plan 2H-8): its repositories, the plugins installed
/// from them under `cloudStreamRootProvider`'s folder, the repositories its
/// plugins add and the files its runtime lets go of (which CloudStream's join
/// hands it), and its step of the update pass, which loads utility plugins on
/// `cloudStreamRuntimeProvider`'s runtime. CloudStream's switch
/// (`PrefKeys.cloudStreamEnabled`) is read at each use.
@Riverpod(keepAlive: true)
CloudStreamCatalog cloudStreamCatalog(Ref ref) => CloudStreamCatalog(
  fetcher: ref.watch(catalogFetcherProvider),
  shortcodes: ref.watch(catalogShortcodesProvider),
  runtime: () => ref.read(cloudStreamRuntimeProvider),
  root: () => ref.read(cloudStreamRootProvider),
  repositories: () => ref.read(extensionRepositoryStoreProvider),
  plugins: () => ref.read(extensionPluginStoreProvider),
  failures: () => ref.read(extensionFailureStoreProvider),
  writes: () => ref.read(extensionCatalogStoreProvider),
  enabled: () =>
      ref.read(preferencesProvider).peek(PrefKeys.cloudStreamEnabled),
  log: ref.read(extensionLogProvider),
);

/// Nuvio's catalog (plan 2H-4): its repositories, the person's choices, and
/// its step of the update pass. It prunes `nuvioCodeStoreProvider`'s store,
/// the runtime's own one, so a run's hold on its file is seen (Ruling 2H-16).
/// Nuvio's switch (`PrefKeys.nuvioEnabled`) is read at each pass.
@Riverpod(keepAlive: true)
NuvioCatalog nuvioCatalog(Ref ref) => NuvioCatalog(
  fetcher: ref.watch(catalogFetcherProvider),
  code: () => ref.read(nuvioCodeStoreProvider),
  repositories: () => ref.read(extensionRepositoryStoreProvider),
  plugins: () => ref.read(extensionPluginStoreProvider),
  vault: () => ref.read(nuvioSettingsVaultProvider),
  writes: () => ref.read(extensionCatalogStoreProvider),
  enabled: () => ref.read(preferencesProvider).peek(PrefKeys.nuvioEnabled),
  platform: nuvioPlatformName(),
  log: ref.read(extensionLogProvider),
);

/// How long an address that goes waits for the saved clearances.
const Duration _clearancesWithin = Duration(seconds: 10);

/// Takes [address], an add-on's, out of what the clearance keeps of the sites'
/// checks, and ends once that is saved (6G-R8).
///
/// When that can't be done, or not in time, it throws: the add-on stays then, or
/// its removed row, and nothing is left that nobody clears.
Future<void> _forgetSiteCheck(String address) =>
    Clearance.instance.forgetAddress(address).timeout(_clearancesWithin);

/// Stremio's catalog (plan 2H-3): the add-ons, each a repository row, and its
/// step of the update pass, which fetches their manifests through
/// `stremioRuntimeProvider`'s runtime. An address that it forgets goes from the
/// history's and the downloads' one store, and from the site checks.
@Riverpod(keepAlive: true)
StremioAddonCatalog stremioAddonCatalog(Ref ref) => StremioAddonCatalog(
  runtime: () => ref.read(stremioRuntimeProvider),
  repositories: () => ref.read(extensionRepositoryStoreProvider),
  writes: () => ref.read(extensionCatalogStoreProvider),
  places: StremioAddressPlaces(
    history: () => EveryHistory(
      ref.read(profileFilesProvider),
      ids: () async => [
        for (final Profile(:id) in await ref.read(profileStoreProvider).list())
          id,
      ],
    ),
    downloads: () => ref.read(downloadRecordStoreProvider),
    siteCheck: _forgetSiteCheck,
    dropReplaced: () => ref.read(extensionDataStoreProvider).dropReplaced(),
  ),
  log: ref.read(extensionLogProvider),
);

/// The four catalogs, in the update pass's order (Ruling 2H-8): SkyStream,
/// CloudStream, Nuvio, then Stremio.
@Riverpod(keepAlive: true)
List<ExtensionCatalog> extensionCatalogs(Ref ref) =>
    List<ExtensionCatalog>.unmodifiable([
      ref.watch(skyStreamCatalogProvider),
      ref.watch(cloudStreamCatalogProvider),
      ref.watch(nuvioCatalogProvider),
      ref.watch(stremioAddonCatalogProvider),
    ]);
