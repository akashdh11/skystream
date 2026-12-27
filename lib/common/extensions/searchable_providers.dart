/// The searchable-providers view (plan 2J-5; Rulings 2J-4, 2J-6 and 2J-19):
/// every provider a person can search, in section order, each ready, pending
/// or failed. It is made of the extension rows, CloudStream's switch and the
/// runtimes' lists, and lists Nuvio's one entry, TMDB's section, while a
/// Nuvio scraper is active (Ruling 3G-5). A provider the person switched off
/// inside a SkyStream extension is not in it (plan 6D, 6D-R1). The search
/// fan-out, Home's list and the title page read it.
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show immutable, listEquals, setEquals, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, SettingsPage;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureKinds,
        ExtensionFailureStore,
        ExtensionIds,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore,
        PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamPluginSource,
        CloudStreamProvider,
        CloudStreamProviderId,
        CloudStreamRuntime,
        ExtensionCancelled,
        NuvioRuntime,
        RegistryChanges,
        SkyStreamRegistered,
        SkyStreamRuntime,
        StremioAddon,
        StremioCatalog,
        StremioManifest,
        StremioRuntime,
        shelfText;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionDataStoreProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

part 'searchable_providers.g.dart';

/// The id of Nuvio's one entry, and of its section: TMDB's search, which
/// Nuvio's section is, since Nuvio's scrapers have no search (Ruling 3G-5).
const String kNuvioSectionId = 'nuvio:tmdb';

/// What Nuvio's one section is called: by what the person installed, though it
/// is TMDB's search that it runs (plan 3I, decision 7).
const String kNuvioSectionName = 'Nuvio'; // a brand, never translated

/// Where an entry of the view stands (Ruling 2J-4).
enum SearchableState {
  /// Registered and serving: it can be searched.
  ready,

  /// Installed and switched on, and still loading: not registered yet, or
  /// registered with its providers not known yet. That is not "nothing
  /// installed".
  pending,

  /// It could not load: a `load` row says so, or the ask of its providers
  /// failed. Nothing searches it.
  failed,
}

/// One entry of the view: a provider a person can search, or a plugin whose
/// providers are not known yet, by one plugin-wide entry.
///
/// A hand-written value (Ruling 2J-11): equal by every field (Ruling 2J-23,
/// M16). Its [toString] holds its [id] and [state] alone: [plugin] can be an
/// add-on's address, which can hold a key.
@immutable
final class SearchableProvider {
  const SearchableProvider({
    required this.id,
    required this.system,
    required this.plugin,
    this.provider,
    required this.name,
    this.pluginName,
    this.repositoryName,
    required this.state,
    this.kinds = kUndeclaredKinds,
  });

  /// The section's stable key (Ruling 2J-6), one entry's alone in a view:
  /// - SkyStream: `skystream:<pkg>` for a base provider or a plugin-wide
  ///   entry, `skystream:<pkg>::<subId>` for a sub-provider;
  /// - CloudStream: the provider's id, `cs3:<plugin id>/<name>`
  ///   ([CloudStreamProviderId.format]), or the plugin's key,
  ///   `cloudstream:<plugin id>`, for a plugin-wide entry;
  /// - Stremio: `stremio:<ref>` ([stremioAddonRef]), never the address;
  /// - Nuvio: its one entry's, [kNuvioSectionId].
  final String id;

  /// The system it belongs to.
  final ExtensionSystem system;

  /// The plugin, or the Stremio add-on; for Nuvio's one entry, Nuvio's
  /// `tmdb`.
  final ExtensionId plugin;

  /// The provider within [plugin]: a SkyStream sub-provider's id, or a
  /// CloudStream provider's name. Null for a plugin-wide entry: a SkyStream
  /// plugin's base provider, a Stremio add-on, a plugin whose providers are
  /// not known yet, or Nuvio's one entry.
  final String? provider;

  /// What its section is called: the provider's name, else the plugin's;
  /// Nuvio's one entry's is [kNuvioSectionName].
  final String name;

  /// The name its plugin is listed by, for a provider within the plugin whose
  /// own [name] is another, case and the spaces round it aside: what tells two
  /// providers of one name apart. Null where the two are the same, and for an
  /// entry named by its plugin.
  final String? pluginName;

  /// What the repository of a SkyStream plugin calls itself, on one line, for
  /// its row in the pickers (`providerCaption`). Null for a plugin of none, as
  /// one added from a file, for one whose repository is gone or has no name,
  /// and for every other system.
  final String? repositoryName;

  /// Where it stands.
  final SearchableState state;

  /// What kinds of titles it has, as its plugin declares them: never empty,
  /// films alone ([kUndeclaredKinds]) where nothing is declared, or known yet.
  /// A SkyStream sub-provider has its plugin's. A Stremio add-on and Nuvio's
  /// one entry have films.
  final Set<ProviderKind> kinds;

  /// Whether live channels are all it has.
  bool get liveOnly => kinds.length == 1 && kinds.contains(ProviderKind.live);

  @override
  bool operator ==(Object other) =>
      other is SearchableProvider &&
      other.id == id &&
      other.system == system &&
      other.plugin == plugin &&
      other.provider == provider &&
      other.name == name &&
      other.pluginName == pluginName &&
      other.repositoryName == repositoryName &&
      other.state == state &&
      setEquals(other.kinds, kinds);

  @override
  int get hashCode => Object.hash(
    id,
    system,
    plugin,
    provider,
    name,
    pluginName,
    repositoryName,
    state,
    Object.hashAllUnordered(kinds),
  );

  @override
  String toString() => 'SearchableProvider($id, ${state.name})';
}

/// The searchable providers, as [searchableProvidersProvider] gives them.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its entries
/// one by one (Ruling 2J-23, M16).
@immutable
final class SearchableProviders {
  const SearchableProviders(
    this.providers, {
    this.safeStart = false,
    this.stremioPending = false,
    this.switchedOff = const {},
    this.offIn = const {},
  });

  /// The entries, in section order (Ruling 2J-6): by system (SkyStream,
  /// CloudStream, then Stremio), then by the person's repository position,
  /// then by plugin order, and a plugin's providers in its own order. A
  /// pending plugin's one entry stands where its providers will. Nuvio's one
  /// entry, when listed, stands last (Ruling 3G-5).
  final List<SearchableProvider> providers;

  /// Whether this launch leaves extensions out (safe start): nothing is
  /// listed, and nothing is followed.
  final bool safeStart;

  /// Whether Stremio's runtime doesn't have yet what it is to ask: some
  /// switched-on add-on row is not registered yet, or no add-ons have been handed
  /// to it since the start, so that nobody knows whether the built-in ones help
  /// (6G-R7). A Stremio title waits meanwhile (Ruling 2J-19): after a first
  /// read of the rows that failed, until the next change to a repository.
  final bool stremioPending;

  /// The providers the person switched off (6D-R1), by plugin: the ids of
  /// each installed, switched-on SkyStream plugin that has any. None of them
  /// has an entry.
  final Map<ExtensionId, Set<String>> switchedOff;

  /// The systems with something installed that the person switched off, and that
  /// would be listed: a provider its extension still serves, a whole extension,
  /// a Stremio add-on that a search could ask, or CloudStream itself. Nuvio is
  /// never one: what its runtime lists doesn't tell scrapers that are off from
  /// none.
  final Set<ExtensionSystem> offIn;

  /// Whether nothing is listed.
  bool get isEmpty => providers.isEmpty;

  /// Where a person switches on again what is off in [offIn], or in those of it
  /// that are among [systems]: that system's own page where it is the only one,
  /// else Settings' list of them.
  SettingsPage switchesPage([Set<ExtensionSystem>? systems]) {
    final off = systems == null ? offIn : offIn.intersection(systems);
    return off.length == 1
        ? SettingsPage.of(off.single)
        : SettingsPage.extensions;
  }

  /// Whether the person switched [provider] of [plugin] off, so that
  /// [entryFor] has none for it: true while [plugin] is still loading too, and
  /// false for a plugin that is gone, or is switched off as a whole. A base
  /// provider, null, has no switch of its own.
  bool isOff(ExtensionId plugin, String? provider) =>
      provider != null && (switchedOff[plugin]?.contains(provider) ?? false);

  /// [plugin]'s entry for [provider] (a SkyStream plugin's base provider,
  /// or a Stremio add-on, for none), the title page's lookup (Ruling 2J-7):
  /// - null for one the person switched off ([isOff]), whatever its plugin's
  ///   state: there is nothing to wait for;
  /// - the entry of that very provider, when [plugin] lists it;
  /// - else [plugin]'s one plugin-wide entry while it is pending or failed:
  ///   its providers are not known, and it stands for each of them;
  /// - else null. A ready plugin that does not serve [provider] has no entry
  ///   for it, so the title page shows it missing, and never asks another
  ///   provider in its place (Ruling 2J-40; Review Focus 3).
  SearchableProvider? entryFor(ExtensionId plugin, {String? provider}) {
    if (isOff(plugin, provider)) return null;
    SearchableProvider? standIn;
    for (final entry in providers) {
      if (entry.plugin != plugin) continue;
      if (entry.provider == provider) return entry;
      if (entry.provider == null && entry.state != SearchableState.ready) {
        standIn ??= entry;
      }
    }
    return standIn;
  }

  @override
  bool operator ==(Object other) =>
      other is SearchableProviders &&
      listEquals(other.providers, providers) &&
      other.safeStart == safeStart &&
      other.stremioPending == stremioPending &&
      other.switchedOff.length == switchedOff.length &&
      switchedOff.entries.every(
        (off) => setEquals(other.switchedOff[off.key], off.value),
      ) &&
      setEquals(other.offIn, offIn);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(providers),
    safeStart,
    stremioPending,
    Object.hashAllUnordered([
      for (final MapEntry(key: plugin, value: ids) in switchedOff.entries)
        Object.hash(plugin, Object.hashAllUnordered(ids)),
    ]),
    Object.hashAllUnordered(offIn),
  );

  @override
  String toString() =>
      'SearchableProviders($providers'
      '${safeStart ? ', safe start' : ''}'
      '${stremioPending ? ', Stremio pending' : ''}'
      '${switchedOff.isEmpty ? '' : ', switched off: $switchedOff'}'
      '${offIn.isEmpty ? '' : ', off in: ${offIn.map((s) => s.name).join(', ')}'})';
}

/// What [searchableProvidersOf] reads: the rows, CloudStream's switch, those
/// of the providers inside SkyStream's plugins, the `load` rows, and the
/// runtimes' lists, as they stand.
@immutable
final class SearchableInputs {
  const SearchableInputs({
    this.skyStreamPlugins = const [],
    this.cloudStreamPlugins = const [],
    this.skyStreamRepositories = const [],
    this.cloudStreamRepositories = const [],
    this.stremioRepositories = const [],
    this.cloudStreamOn = true,
    this.loadFailed = const {},
    this.skyStreamRegistered = const [],
    this.skyStreamManifests = const {},
    this.providersOff = const {},
    this.stremioRegistryReady = true,
    this.stremioAddons = const [],
    this.stremioSearchCatalogs = const [],
    this.cloudStreamProviders = const [],
    this.cloudStreamTypes = const {},
    this.cloudStreamSources = const [],
    this.providersFailed = const {},
    this.runtimesFailed = const {},
    this.nuvioActive = false,
    this.safeStart = false,
  });

  /// SkyStream's plugin rows, in the store's order: name ignoring case, then
  /// id (`ExtensionPluginStore.watch`).
  final List<ExtensionPluginRecord> skyStreamPlugins;

  /// CloudStream's plugin rows, in the store's order.
  final List<ExtensionPluginRecord> cloudStreamPlugins;

  /// SkyStream's repository rows, in the store's order: position, then time
  /// added (`ExtensionRepositoryStore.watch`).
  final List<ExtensionRepository> skyStreamRepositories;

  /// CloudStream's repository rows, in the store's order.
  final List<ExtensionRepository> cloudStreamRepositories;

  /// Stremio's rows, its add-ons among them, in the store's order.
  final List<ExtensionRepository> stremioRepositories;

  /// CloudStream's switch, from its preference (`PrefKeys.cloudStreamEnabled`):
  /// its runtime's lists read the same either way.
  final bool cloudStreamOn;

  /// The plugins with a `load` failure row.
  final Set<ExtensionId> loadFailed;

  /// `SkyStreamRuntime.registered`.
  final List<SkyStreamRegistered> skyStreamRegistered;

  /// The manifest of each of [skyStreamRegistered], by plugin, as it stands:
  /// what its kinds are read from ([skyStreamKindsOf]). A plugin with none
  /// here declares nothing.
  final Map<ExtensionId, Map<String, Object?>> skyStreamManifests;

  /// The providers inside SkyStream's plugins that the person switched off:
  /// their ids, by package name (`ExtensionDataStore.providersOff`).
  final Map<String, Set<String>> providersOff;

  /// `StremioRuntime.isRegistryReady`: whether it has been handed its add-ons
  /// once, be it none. True for a runtime that couldn't be built: nothing comes.
  final bool stremioRegistryReady;

  /// `StremioRuntime.addons`.
  final List<StremioAddon> stremioAddons;

  /// `StremioRuntime.searchCatalogs`: the catalogs a search asks, each with
  /// its add-on, Cinemeta's when it is the fallback.
  final List<(StremioAddon, StremioCatalog)> stremioSearchCatalogs;

  /// CloudStream's providers, from `CloudStreamRuntime.providers()`, in its
  /// order (Ruling 2J-23, M4).
  final List<({ExtensionId plugin, String name})> cloudStreamProviders;

  /// The types each of [cloudStreamProviders] says it has
  /// (`CloudStreamProviderInfo.types`), by its id
  /// ([CloudStreamProviderId.format]). A provider with none here declares
  /// nothing.
  final Map<String, List<String>> cloudStreamTypes;

  /// `CloudStreamRuntime.sources`: what its plugins' details say a load
  /// told, which marks a plugin that serves no provider.
  final List<CloudStreamPluginSource> cloudStreamSources;

  /// The dynamic SkyStream plugins whose ask of their providers
  /// (`SkyStreamRuntime.providersOf`) failed (Ruling 2J-23, M4).
  final Set<ExtensionId> providersFailed;

  /// The systems whose runtime could not be built (its provider threw):
  /// their listed rows read failed, whatever else the inputs hold of them
  /// (Ruling 2J-39 (5)).
  final Set<ExtensionSystem> runtimesFailed;

  /// Whether Nuvio's runtime has an active scraper (`activeScrapers` not
  /// empty): Nuvio's one entry is listed while it has (Ruling 3G-5). False
  /// when its runtime could not be built.
  final bool nuvioActive;

  /// Whether this launch leaves extensions out.
  final bool safeStart;
}

/// The view [inputs] make (Rulings 2J-4, 2J-6 and 2J-19): pure.
///
/// - **Listed** is an installed, switched-on plugin row of SkyStream, or of
///   CloudStream while its switch is on, and a switched-on, active Stremio
///   add-on row. The rows are the truth: a plugin registered with no such
///   row lists nothing, for its join has not caught up.
/// - **SkyStream:** a registered plugin's providers are ready, each in its
///   order, its base provider or each sub-provider. Registered with its
///   providers unread (a dynamic plugin's list not asked yet), it is one
///   pending entry, failed once their ask failed
///   ([SearchableInputs.providersFailed]); its `load` row is no answer, the
///   ask is. A list that came back empty serves nothing, and lists nothing.
///   Not registered, it is one pending entry, failed with a `load` row.
///   A sub-provider that is switched off ([SearchableInputs.providersOff]) is
///   left out, and with all of them off the plugin lists nothing: it is
///   neither pending nor failed (6D-R1). Its plugin's one entry never stands
///   for it either ([SearchableProviders.entryFor]).
/// - **CloudStream:** a plugin's providers, as its runtime lists them, are
///   ready, whatever an old `load` row says. With none listed, it is one
///   pending entry, failed with a `load` row, unless its details say a load
///   showed it serves none: link extractors alone, or a load that told its
///   settings screen and no provider. Such a plugin lists nothing.
/// - **Stremio:** an add-on row registered switched on is ready when it has
///   a catalog a search asks, and lists nothing otherwise. An add-on row not
///   registered so yet is pending, and makes [SearchableProviders]'
///   `stremioPending` true, as a runtime that has been handed nothing yet does
///   without any row. When the search asks Cinemeta's catalogs, the
///   runtime's fallback while no enabled add-on has one, Cinemeta is one
///   ready entry of its own, after the rows'.
/// - **The kinds** ([SearchableProvider.kinds]) are what a plugin declares: a
///   SkyStream plugin in its manifest, once it is registered, its providers
///   read or not; a CloudStream plugin with each provider, its plugin-wide
///   entry having those of every provider its details name. Nothing declared,
///   or known yet, is films.
/// - **The order** is [SearchableProviders.providers]': within a system, the
///   plugins of each active repository row in the rows' order, then those
///   with none (a plugin with no repository, or one whose repository row is
///   removed). Each keeps its id's first entry only.
/// - **Nuvio** searches nothing itself: its scrapers have no search. While
///   one is active ([SearchableInputs.nuvioActive]), its one entry stands
///   last, after every other system's, Cinemeta's included: TMDB's section,
///   [kNuvioSectionId], named [kNuvioSectionName], and ready (Ruling 3G-5;
///   R3-55).
/// - **A system whose runtime could not be built**
///   ([SearchableInputs.runtimesFailed], Ruling 2J-39 (5)) lists each of its
///   listed rows as one failed entry, and nothing else: no Cinemeta, and no
///   Stremio row pending. The other systems are as they stand.
/// - **Safe start** lists nothing, Nuvio's entry included.
SearchableProviders searchableProvidersOf(SearchableInputs inputs) {
  if (inputs.safeStart) {
    return const SearchableProviders([], safeStart: true);
  }
  final stremio = _stremioEntries(inputs);
  final entries = [
    ..._skyStreamEntries(inputs),
    if (inputs.cloudStreamOn) ..._cloudStreamEntries(inputs),
    ...stremio.entries,
    if (inputs.nuvioActive) _nuvioEntry,
  ];
  final ids = <String>{};
  return SearchableProviders(
    List.unmodifiable([
      for (final entry in entries)
        if (ids.add(entry.id)) entry,
    ]),
    stremioPending: stremio.pending || !inputs.stremioRegistryReady,
    switchedOff: Map.unmodifiable({
      for (final row in inputs.skyStreamPlugins)
        if (row.usable && row.enabled)
          if (inputs.providersOff[row.id.id] case final off?
              when off.isNotEmpty)
            row.id: off,
    }),
    offIn: Set.unmodifiable(_offIn(inputs)),
  );
}

/// The systems of [SearchableProviders.offIn].
Set<ExtensionSystem> _offIn(SearchableInputs inputs) {
  final registered = {
    for (final plugin in inputs.skyStreamRegistered) plugin.plugin: plugin,
  };
  final manifests = {
    for (final addon in inputs.stremioAddons) addon.id: addon.manifest,
  };
  bool hasOff(ExtensionPluginRecord row) {
    if (!row.enabled) return true;
    // A switch outlives its provider, when an update drops that.
    final off = inputs.providersOff[row.id.id];
    final served = registered[row.id]?.providers;
    return off != null &&
        served != null &&
        served.any((provider) => off.contains(provider.subId));
  }

  return {
    if (inputs.skyStreamPlugins.any((row) => row.usable && hasOff(row)))
      ExtensionSystem.skystream,
    if (inputs.cloudStreamPlugins.any(
      (row) => row.usable && !(row.enabled && inputs.cloudStreamOn),
    ))
      ExtensionSystem.cloudstream,
    if (inputs.stremioRepositories.any(
      (row) =>
          row.kind == ExtensionRepository.addonKind &&
          row.state == ExtensionRepository.activeState &&
          !row.enabled &&
          _mayBeSearched(manifests[ExtensionIds.stremio(row.url)]),
    ))
      ExtensionSystem.stremio,
  };
}

/// Whether an add-on with [manifest] brings an entry when it is on, as
/// `StremioRuntime.searchCatalogs` chooses: by a catalog that takes a search,
/// or by its streams, which bring Cinemeta. One not known yet may.
bool _mayBeSearched(StremioManifest? manifest) =>
    manifest == null ||
    manifest.hasResource('stream') ||
    (manifest.hasResource('catalog') &&
        manifest.catalogs.any(
          (catalog) => catalog.supportsSearch && !catalog.requiresOtherExtra,
        ));

/// As the extension pages cut a repository's name.
const int _repositoryNameLength = 80;

/// SkyStream's entries of [inputs], in order.
Iterable<SearchableProvider> _skyStreamEntries(SearchableInputs inputs) sync* {
  final broken = inputs.runtimesFailed.contains(ExtensionSystem.skystream);
  final registered = {
    if (!broken)
      for (final plugin in inputs.skyStreamRegistered) plugin.plugin: plugin,
  };
  final repositories = {
    for (final repository in inputs.skyStreamRepositories)
      if (repository.state == ExtensionRepository.activeState)
        repository.url: ?shelfText(repository.name, max: _repositoryNameLength),
  };
  for (final row in _listed(
    inputs.skyStreamPlugins,
    inputs.skyStreamRepositories,
  )) {
    final plugin = row.id;
    final known = registered[plugin];
    final repositoryName = repositories[row.repositoryUrl];
    final kinds = skyStreamKindsOf(
      inputs.skyStreamManifests[plugin] ?? const {},
    );
    final providers = known?.providers;
    if (providers != null) {
      final off = inputs.providersOff[plugin.id] ?? const <String>{};
      for (final served in providers) {
        final subId = served.subId;
        if (off.contains(subId)) continue;
        yield SearchableProvider(
          id: subId == null ? plugin.key : '${plugin.key}::$subId',
          system: ExtensionSystem.skystream,
          plugin: plugin,
          provider: subId,
          name: served.name,
          pluginName: _pluginNameOf(known!.name, served.name),
          repositoryName: repositoryName,
          state: SearchableState.ready,
          kinds: kinds,
        );
      }
      continue;
    }
    final failed =
        broken ||
        (known == null
            ? inputs.loadFailed.contains(plugin)
            : inputs.providersFailed.contains(plugin));
    yield SearchableProvider(
      id: plugin.key,
      system: ExtensionSystem.skystream,
      plugin: plugin,
      name: known?.name ?? _nameOf(row, plugin.id),
      repositoryName: repositoryName,
      state: failed ? SearchableState.failed : SearchableState.pending,
      kinds: kinds,
    );
  }
}

/// CloudStream's entries of [inputs], in order, its switch on.
Iterable<SearchableProvider> _cloudStreamEntries(
  SearchableInputs inputs,
) sync* {
  final broken = inputs.runtimesFailed.contains(ExtensionSystem.cloudstream);
  final providers = <ExtensionId, List<String>>{};
  for (final (:plugin, :name) in inputs.cloudStreamProviders) {
    if (!broken) (providers[plugin] ??= []).add(name);
  }
  final sources = {
    for (final source in inputs.cloudStreamSources)
      if (!broken) source.id: source,
  };
  for (final row in _listed(
    inputs.cloudStreamPlugins,
    inputs.cloudStreamRepositories,
  )) {
    final plugin = row.id;
    final slash = plugin.id.indexOf('/');
    final listed = _nameOf(row, plugin.id.substring(slash + 1));
    final names = providers[plugin] ?? const <String>[];
    for (final name in names) {
      final id = CloudStreamProviderId.format(plugin, name);
      yield SearchableProvider(
        id: id,
        system: ExtensionSystem.cloudstream,
        plugin: plugin,
        provider: name,
        name: name,
        pluginName: _pluginNameOf(listed, name),
        state: SearchableState.ready,
        kinds: cloudStreamKindsOf(inputs.cloudStreamTypes[id] ?? const []),
      );
    }
    if (names.isNotEmpty) continue;
    final source = sources[plugin];
    if (source != null && _servesNoProvider(source)) continue;
    final kinds = {
      if (source != null)
        for (final info in source.providers) ...cloudStreamKindsOf(info.types),
    };
    yield SearchableProvider(
      id: plugin.key,
      system: ExtensionSystem.cloudstream,
      plugin: plugin,
      name: listed,
      state: broken || inputs.loadFailed.contains(plugin)
          ? SearchableState.failed
          : SearchableState.pending,
      kinds: kinds.isEmpty ? kUndeclaredKinds : Set.unmodifiable(kinds),
    );
  }
}

/// Whether [source]'s details say a load showed it serves no provider: it
/// names none, and names link extractors, or the settings screen a load
/// tells (`CloudStreamPluginSource.hasSettings`, null until a load says). A
/// fresh install's details name none of these until its first load.
bool _servesNoProvider(CloudStreamPluginSource source) =>
    source.providers.isEmpty &&
    (source.extractors > 0 || source.hasSettings != null);

/// Stremio's entries of [inputs], in order, and whether an add-on row is
/// pending.
({List<SearchableProvider> entries, bool pending}) _stremioEntries(
  SearchableInputs inputs,
) {
  final broken = inputs.runtimesFailed.contains(ExtensionSystem.stremio);
  final registered = {
    if (!broken)
      for (final addon in inputs.stremioAddons) addon.id: addon,
  };
  final searchable = <ExtensionId>{};
  StremioAddon? fallback;
  for (final (addon, _) in inputs.stremioSearchCatalogs) {
    if (broken) break;
    if (addon.builtIn) {
      fallback ??= addon;
    } else {
      searchable.add(addon.id);
    }
  }
  final entries = <SearchableProvider>[];
  var pending = false;
  for (final row in inputs.stremioRepositories) {
    if (row.kind != ExtensionRepository.addonKind ||
        row.state != ExtensionRepository.activeState ||
        !row.enabled) {
      continue;
    }
    final id = ExtensionIds.stremio(row.url);
    final addon = registered[id];
    if (broken) {
      // Nothing will register it: no Stremio title waits for it.
      entries.add(
        _stremioEntry(id, _addonNameOf(row, id), SearchableState.failed),
      );
    } else if (addon == null || !addon.enabled) {
      // Not handed over switched on yet: its join has not caught up.
      pending = true;
      entries.add(
        _stremioEntry(id, _addonNameOf(row, id), SearchableState.pending),
      );
    } else if (searchable.contains(id)) {
      entries.add(_stremioEntry(id, addon.name, SearchableState.ready));
    }
  }
  if (fallback != null) {
    entries.add(
      _stremioEntry(fallback.id, fallback.name, SearchableState.ready),
    );
  }
  return (entries: entries, pending: pending);
}

SearchableProvider _stremioEntry(
  ExtensionId addon,
  String name,
  SearchableState state,
) => SearchableProvider(
  id: 'stremio:${stremioAddonRef(addon)}',
  system: ExtensionSystem.stremio,
  plugin: addon,
  name: name,
  state: state,
);

/// Nuvio's one entry: TMDB's section, ready (Ruling 3G-5).
const _nuvioEntry = SearchableProvider(
  id: kNuvioSectionId,
  system: ExtensionSystem.nuvio,
  plugin: ExtensionId(ExtensionSystem.nuvio, 'tmdb'),
  name: kNuvioSectionName,
  state: SearchableState.ready,
);

/// [rows]' installed, switched-on rows, in section order: those of each
/// active row of [repositories], in its order, then those of none, each
/// group in the rows' own order.
List<ExtensionPluginRecord> _listed(
  List<ExtensionPluginRecord> rows,
  List<ExtensionRepository> repositories,
) {
  final positions = <String, int>{};
  for (final repository in repositories) {
    if (repository.state != ExtensionRepository.activeState) continue;
    positions.putIfAbsent(repository.url, () => positions.length);
  }
  final none = positions.length;
  int positionOf(ExtensionPluginRecord row) =>
      positions[row.repositoryUrl] ?? none;
  final listed = [
    for (final (index, row) in rows.indexed)
      if (row.usable && row.enabled) (index, row),
  ];
  // Sorted by position, then by the rows' order: List.sort is not stable.
  listed.sort((a, b) {
    final byPosition = positionOf(a.$2).compareTo(positionOf(b.$2));
    return byPosition != 0 ? byPosition : a.$1.compareTo(b.$1);
  });
  return [for (final (_, row) in listed) row];
}

/// [row]'s name, unless it is blank, else [fallback].
String _nameOf(ExtensionPluginRecord row, String fallback) {
  final name = row.name;
  return name != null && name.trim().isNotEmpty ? name : fallback;
}

/// [plugin], a plugin's name, where it says more than [provider], the name of
/// one of its providers ([SearchableProvider.pluginName]); else null.
String? _pluginNameOf(String plugin, String provider) =>
    plugin.trim().toLowerCase() == provider.trim().toLowerCase()
    ? null
    : plugin;

/// What a pending add-on [row], [id], is called: the row's name, unless it
/// is blank, else what the runtime would call it with no manifest yet, its
/// address's host, never the whole address.
String _addonNameOf(ExtensionRepository row, ExtensionId id) {
  final name = row.name;
  if (name != null && name.trim().isNotEmpty) return name;
  return StremioAddon(id: id, manifestUrl: id.id).name;
}

/// The searchable providers (plan 2J-5, Ruling 2J-4): [searchableProvidersOf]
/// over the rows, CloudStream's switch, the `load` rows and the runtimes'
/// lists, made again once a turn after any of them changes.
///
/// - **The app's, for the session** (keep-alive, Ruling 2J-40): an app-wide
///   service by spec §5.3, read by the search and title pages, so what it
///   asked, and what failed, lasts across their visits.
/// - **It follows a runtime built again:** it watches the runtimes'
///   providers, so a runtime built while the app runs (a late RAM class, a
///   new pool) builds the view again over the new one. The old one's
///   `registryChanged` has ended by then.
/// - **A runtime that cannot be built** (its provider throws) fails its own
///   system alone (Ruling 2J-39 (5)): that system's listed rows read failed
///   ([SearchableInputs.runtimesFailed]), and the other systems stand; Nuvio's
///   lists no entry. The view is watching it still, so it is built again once
///   the runtime is.
/// - **What is switched off** inside SkyStream's plugins (6D-R1) comes from
///   their data (`ExtensionDataStore.providersOff`), which tells nothing for
///   any other key. Nothing is unloaded or loaded for it: a provider switched
///   on again is back with the next view.
/// - **Each input is followed:** SkyStream's, CloudStream's, Stremio's and
///   Nuvio's `registryChanged`, which a reader hears directly (Ruling 2J-23,
///   B2; Ruling 3G-5);
///   the plugin and repository rows (`watch`); the `load` rows, read again
///   at each change of the failure rows (`watchCount`); and CloudStream's
///   switch, from its preference (`PrefKeys.cloudStreamEnabled`), as the
///   extension pages read it. The view is made once every row and the
///   switches have given their first values, then again once a turn, after any
///   of them changes ([debugSearchableViewsMade]). A view equal to the last is
///   not given again.
/// - **A dynamic SkyStream plugin's list** is asked of its runtime
///   (`SkyStreamRuntime.providersOf`) once per registration, as the runtime
///   numbers them (`SkyStreamRegistered.registration`, Ruling 2J-39 (3)),
///   while it is listed with its providers unread. The answer comes as a
///   change of the registry. A failed ask marks the plugin failed until it
///   registers anew; a cancelled one is asked again at the next change. A
///   runtime built again asks afresh: its registrations are new.
/// - **Under safe start** it gives `SearchableProviders(const [], safeStart:
///   true)`, and follows nothing: no runtime is built for it.
///
/// An error of a row's watch, or of a read of the `load` rows, is given as
/// the stream's, and the next value comes with the next change.
@Riverpod(keepAlive: true)
Stream<SearchableProviders> searchableProviders(Ref ref) {
  if (ref.read(safeStartDecisionProvider).skipExtensions) {
    // This launch leaves extensions out: nothing to search, nothing to follow.
    return Stream.value(const SearchableProviders([], safeStart: true));
  }
  // Each runtime watched on its own: one that throws as it builds fails its
  // system alone. The watch is kept through the throw, so the view is built
  // again when the runtime is.
  SkyStreamRuntime? skyStream;
  CloudStreamRuntime? cloudStream;
  StremioRuntime? stremio;
  NuvioRuntime? nuvio;
  try {
    skyStream = ref.watch(skyStreamRuntimeProvider);
  } on Object {
    skyStream = null;
  }
  try {
    cloudStream = ref.watch(cloudStreamRuntimeProvider);
  } on Object {
    cloudStream = null;
  }
  try {
    stremio = ref.watch(stremioRuntimeProvider);
  } on Object {
    stremio = null;
  }
  try {
    nuvio = ref.watch(nuvioRuntimeProvider);
  } on Object {
    nuvio = null;
  }
  final view = _SearchableView(
    skyStream: skyStream,
    cloudStream: cloudStream,
    stremio: stremio,
    nuvio: nuvio,
    plugins: ref.watch(extensionPluginStoreProvider),
    repositories: ref.watch(extensionRepositoryStoreProvider),
    failures: ref.watch(extensionFailureStoreProvider),
    providersOff: ref.watch(extensionDataStoreProvider).providersOff,
    // CloudStream's switch, its preference: its value as it stands, then each
    // change.
    cloudStreamOn: ref
        .watch(preferencesProvider)
        .watch(PrefKeys.cloudStreamEnabled),
  );
  ref.onDispose(view.close);
  return view.values;
}

/// How many views [searchableProvidersProvider] has made, for tests: a burst
/// of changes in one turn makes one (Ruling 2J-40, the review's M6).
@visibleForTesting
int debugSearchableViewsMade = 0;

/// What [searchableProvidersProvider] follows, from its build to its close:
/// the inputs' last values, the asks of the dynamic plugins' lists, and the
/// views it gives. A runtime that could not be built is null: its system's
/// rows read failed, and Nuvio's entry is not listed.
final class _SearchableView {
  _SearchableView({
    required this.skyStream,
    required this.cloudStream,
    required this.stremio,
    required this.nuvio,
    required ExtensionPluginStore plugins,
    required ExtensionRepositoryStore repositories,
    required ExtensionFailureStore failures,
    required Stream<Map<String, Set<String>>> providersOff,
    required Stream<bool> cloudStreamOn,
  }) : _failures = failures {
    _subscriptions.addAll([
      for (final RegistryChanges? runtime in [
        skyStream,
        cloudStream,
        stremio,
        nuvio,
      ])
        if (runtime != null) runtime.registryChanged.listen((_) => _changed()),
      cloudStreamOn.listen((on) {
        _cloudStreamOn = on;
        _changed();
      }, onError: _failed),
      providersOff.listen((off) {
        _providersOff = off;
        _changed();
      }, onError: _failed),
      _follow(plugins.watch(ExtensionSystem.skystream), (rows) {
        _skyStreamPlugins = rows;
      }),
      _follow(plugins.watch(ExtensionSystem.cloudstream), (rows) {
        _cloudStreamPlugins = rows;
      }),
      _follow(repositories.watch(ExtensionSystem.skystream), (rows) {
        _skyStreamRepositories = rows;
      }),
      _follow(repositories.watch(ExtensionSystem.cloudstream), (rows) {
        _cloudStreamRepositories = rows;
      }),
      _follow(repositories.watch(ExtensionSystem.stremio), (rows) {
        _stremioRepositories = rows;
      }),
      failures.watchCount().listen(
        (_) => unawaited(_readLoadRows()),
        onError: _failed,
      ),
    ]);
  }

  final SkyStreamRuntime? skyStream;
  final CloudStreamRuntime? cloudStream;
  final StremioRuntime? stremio;

  /// Nuvio's runtime: whether a scraper is active is all the view reads of
  /// it.
  final NuvioRuntime? nuvio;
  final ExtensionFailureStore _failures;

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _out = StreamController<SearchableProviders>();

  /// The views, each different from the one before.
  Stream<SearchableProviders> get values => _out.stream;

  // The inputs' last values: null until each has given one.
  List<ExtensionPluginRecord>? _skyStreamPlugins;
  List<ExtensionPluginRecord>? _cloudStreamPlugins;
  List<ExtensionRepository>? _skyStreamRepositories;
  List<ExtensionRepository>? _cloudStreamRepositories;
  List<ExtensionRepository>? _stremioRepositories;
  Set<ExtensionId>? _loadFailed;
  bool? _cloudStreamOn;
  Map<String, Set<String>>? _providersOff;

  /// The asks of the dynamic plugins' lists, by plugin: one for each
  /// registration of a listed plugin whose providers are unread.
  final _asks = <ExtensionId, _ListAsk>{};

  /// The read of the `load` rows that is the newest.
  int _loadReads = 0;

  /// The view's next making, once due.
  Timer? _due;
  SearchableProviders? _last;
  bool _closed = false;

  StreamSubscription<List<T>> _follow<T>(
    Stream<List<T>> rows,
    void Function(List<T> rows) keep,
  ) => rows.listen((rows) {
    keep(rows);
    _changed();
  }, onError: _failed);

  /// Makes the view again at the end of this turn: once, however many
  /// inputs change in it.
  void _changed() {
    if (_closed || _due != null) return;
    _due = Timer(Duration.zero, _make);
  }

  /// Reads which plugins have a `load` row, after a change of the failure
  /// rows. Only the newest read counts.
  Future<void> _readLoadRows() async {
    final read = ++_loadReads;
    try {
      final rows = await _failures.list();
      if (_closed || read != _loadReads) return;
      _loadFailed = {
        for (final row in rows)
          if (row.kind == ExtensionFailureKinds.load) row.id,
      };
      _changed();
    } on Object catch (error, stack) {
      if (_closed || read != _loadReads) return;
      _failed(error, stack);
    }
  }

  void _failed(Object error, StackTrace stack) {
    if (!_closed) _out.addError(error, stack);
  }

  /// Makes the view of the inputs as they stand, and gives it when it
  /// differs from the last: once every row and the switches have given theirs.
  void _make() {
    _due = null;
    if (_closed) return;
    final skyStreamPlugins = _skyStreamPlugins;
    final cloudStreamPlugins = _cloudStreamPlugins;
    final skyStreamRepositories = _skyStreamRepositories;
    final cloudStreamRepositories = _cloudStreamRepositories;
    final stremioRepositories = _stremioRepositories;
    final loadFailed = _loadFailed;
    final cloudStreamOn = _cloudStreamOn;
    final providersOff = _providersOff;
    if (skyStreamPlugins == null ||
        cloudStreamPlugins == null ||
        skyStreamRepositories == null ||
        cloudStreamRepositories == null ||
        stremioRepositories == null ||
        loadFailed == null ||
        cloudStreamOn == null ||
        providersOff == null) {
      return;
    }
    debugSearchableViewsMade++;
    final skyStream = this.skyStream;
    final cloudStream = this.cloudStream;
    final stremio = this.stremio;
    final registered = skyStream?.registered ?? const <SkyStreamRegistered>[];
    if (skyStream != null) _askLists(skyStream, registered, skyStreamPlugins);
    final cloudStreamProviders =
        cloudStream?.providers() ?? const <CloudStreamProvider>[];
    final view = searchableProvidersOf(
      SearchableInputs(
        skyStreamPlugins: skyStreamPlugins,
        cloudStreamPlugins: cloudStreamPlugins,
        skyStreamRepositories: skyStreamRepositories,
        cloudStreamRepositories: cloudStreamRepositories,
        stremioRepositories: stremioRepositories,
        cloudStreamOn: cloudStreamOn,
        loadFailed: loadFailed,
        skyStreamRegistered: registered,
        skyStreamManifests: {
          for (final SkyStreamRegistered(:plugin) in registered)
            plugin: ?_manifestOf(skyStream, plugin),
        },
        providersOff: providersOff,
        stremioRegistryReady: stremio?.isRegistryReady ?? true,
        stremioAddons: stremio?.addons ?? const [],
        stremioSearchCatalogs: stremio?.searchCatalogs ?? const [],
        cloudStreamProviders: [
          for (final provider in cloudStreamProviders)
            (plugin: provider.plugin, name: provider.info.name),
        ],
        cloudStreamTypes: {
          // Of two of one name, the first's: the view lists that one.
          for (final provider in cloudStreamProviders.reversed)
            provider.id: provider.info.types,
        },
        cloudStreamSources: cloudStream?.sources ?? const [],
        providersFailed: {
          for (final MapEntry(key: plugin, value: ask) in _asks.entries)
            if (ask.failed) plugin,
        },
        runtimesFailed: {
          if (skyStream == null) ExtensionSystem.skystream,
          if (cloudStream == null) ExtensionSystem.cloudstream,
          if (stremio == null) ExtensionSystem.stremio,
        },
        nuvioActive: nuvio?.activeScrapers.isNotEmpty ?? false,
      ),
    );
    if (view == _last) return;
    _last = view;
    _out.add(view);
  }

  /// The manifest of [plugin], registered on [skyStream], by its settings
  /// namespace: the one every registered plugin has, its providers read or
  /// not. Null where another plugin has taken that namespace: one whose name
  /// differs from its own only where a namespace writes `_`.
  static Map<String, Object?>? _manifestOf(
    SkyStreamRuntime? skyStream,
    ExtensionId plugin,
  ) {
    final provider = skyStream?.provider(
      SkyStreamRuntime.settingsNamespaceOf(plugin.id),
    );
    return provider?.owner == plugin ? provider?.source.manifest : null;
  }

  /// Asks [skyStream] for the list of each listed dynamic plugin of
  /// [registered] whose providers are unread, once per registration
  /// (`SkyStreamRegistered.registration`), and forgets the asks of the rest.
  void _askLists(
    SkyStreamRuntime skyStream,
    List<SkyStreamRegistered> registered,
    List<ExtensionPluginRecord> rows,
  ) {
    final listed = {
      for (final row in rows)
        if (row.usable && row.enabled) row.id,
    };
    final unread = <ExtensionId>{};
    for (final plugin in registered) {
      final id = plugin.plugin;
      if (plugin.providers != null || !listed.contains(id)) continue;
      unread.add(id);
      if (_asks[id]?.registration == plugin.registration) continue;
      final ask = _asks[id] = _ListAsk(plugin.registration);
      unawaited(_ask(skyStream, id, ask));
    }
    for (final id in [..._asks.keys]) {
      if (!unread.contains(id)) _asks.remove(id);
    }
  }

  /// Asks [skyStream] for [plugin]'s list, for [ask]. Its arrival is a
  /// change of the registry. A failure marks it failed; a cancel (the
  /// registration gone, or its slot made anew) forgets it, to be asked again
  /// at the next change, while it stays unread.
  Future<void> _ask(
    SkyStreamRuntime skyStream,
    ExtensionId plugin,
    _ListAsk ask,
  ) async {
    try {
      await skyStream.providersOf(plugin.id);
    } on ExtensionCancelled {
      if (identical(_asks[plugin], ask)) _asks.remove(plugin);
    } on Object {
      if (_closed || !identical(_asks[plugin], ask)) return;
      ask.failed = true;
      _changed();
    }
  }

  /// Stops following: nothing is given after.
  void close() {
    if (_closed) return;
    _closed = true;
    _due?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_out.close());
  }
}

/// One ask of a dynamic plugin's list, for one registration of it.
final class _ListAsk {
  _ListAsk(this.registration);

  /// The registration asked for (`SkyStreamRegistered.registration`).
  final int registration;

  /// Whether the ask failed: the plugin reads failed until it registers
  /// anew.
  bool failed = false;
}

/// The providers of [view] that are asked who has a title: those of SkyStream and
/// CloudStream that have more than live channels.
Iterable<SearchableProvider> titleProvidersIn(SearchableProviders view) =>
    view.providers.where(
      (entry) =>
          (entry.system == ExtensionSystem.skystream ||
              entry.system == ExtensionSystem.cloudstream) &&
          !entry.liveOnly,
    );
