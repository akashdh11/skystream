/// The Home-providers view (plan 3D, Rulings 3D-7 and 3D-9): the providers
/// Home can show, each with where its plugin stands and which registration of
/// it it is, made from the searchable-providers view once the data layer is
/// ready; how Home's choice resolves against it; and what Home reads off a
/// provider's id. Home's choice (`home_choice.dart`) names one by its id.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, listEquals, setEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamPluginSource,
        CloudStreamProviderId,
        CloudStreamRuntime,
        SkyStreamRegistered,
        SkyStreamRuntime;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        searchableProvidersProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;

part 'home_providers.g.dart';

/// One entry of the Home-providers view: a provider Home can show, or a
/// plugin whose providers are not known yet, by one plugin-wide entry. It is
/// an entry of the searchable-providers view, with its id, and what Home adds
/// to it.
///
/// A hand-written value (Ruling 2J-11): equal by every field. Its [toString]
/// holds its [id], [state] and [registration], any address in the id or the
/// registration cut to its host: the view lists no Stremio add-on, but a
/// CloudStream id carries its provider's own name, and a CloudStream
/// registration its plugin's version, both the plugin's text.
@immutable
final class HomeProvider {
  const HomeProvider({
    required this.id,
    required this.plugin,
    this.provider,
    required this.name,
    this.pluginName,
    this.repositoryName,
    this.registration,
    required this.state,
    this.kinds = kUndeclaredKinds,
  });

  /// The searchable-providers view's id, which Home's choice stores:
  /// `skystream:<pkg>` for a SkyStream plugin's base provider or plugin-wide
  /// entry, `skystream:<pkg>::<sub>` for a sub-provider,
  /// `cs3:<plugin id>/<name>` for a CloudStream provider, and
  /// `cloudstream:<plugin id>` for a CloudStream plugin-wide entry.
  final String id;

  /// The plugin: a SkyStream or a CloudStream plugin.
  final ExtensionId plugin;

  /// The provider within [plugin]: a SkyStream sub-provider's id, or a
  /// CloudStream provider's name. Null for a SkyStream plugin's base provider
  /// and for a plugin-wide entry.
  final String? provider;

  /// What it is called: the provider's name, else the plugin's.
  final String name;

  /// Its plugin's name where that says more than its own [name], for the
  /// picker's caption (R3-21): its searchable entry's
  /// ([SearchableProvider.pluginName]).
  final String? pluginName;

  /// The name of a SkyStream plugin's repository, for the same caption: its
  /// searchable entry's ([SearchableProvider.repositoryName]).
  final String? repositoryName;

  /// Which registration of [plugin] this is: an opaque token, compared for
  /// equality alone, so that the feed tells a plugin's new registration from
  /// the one it fetched (Ruling 3D-14).
  /// - A SkyStream entry whose plugin is registered: its
  ///   `SkyStreamRegistered.registration`, as text, one more at each
  ///   registration anew.
  /// - A ready CloudStream provider: the version of its plugin's source as the
  ///   CloudStream runtime has registered it (`CloudStreamPluginSource
  ///   .version`), which an update changes when the runtime takes its new
  ///   code, not when its row does (N9, as Ruling 3D-28 amends it), and, once
  ///   it was reloaded, how often (`CloudStreamRuntime.reloads`), as after a
  ///   change of its settings (6D-R9): "1.2.0", then "1.2.0, 1".
  /// - Null for any other entry.
  final String? registration;

  /// Where it stands: only a ready entry can be shown.
  final SearchableState state;

  /// What kinds of titles it has: its searchable entry's
  /// ([SearchableProvider.kinds]).
  final Set<ProviderKind> kinds;

  @override
  bool operator ==(Object other) =>
      other is HomeProvider &&
      other.id == id &&
      other.plugin == plugin &&
      other.provider == provider &&
      other.name == name &&
      other.pluginName == pluginName &&
      other.repositoryName == repositoryName &&
      other.registration == registration &&
      other.state == state &&
      setEquals(other.kinds, kinds);

  @override
  int get hashCode => Object.hash(
    id,
    plugin,
    provider,
    name,
    pluginName,
    repositoryName,
    registration,
    state,
    Object.hashAllUnordered(kinds),
  );

  @override
  String toString() {
    final registration = this.registration;
    final registered = registration == null
        ? ''
        : ', registration ${redactAddresses(registration)}';
    return 'HomeProvider(${redactAddresses(id)}, ${state.name}$registered)';
  }
}

/// The systems whose providers can have a home page.
const Set<ExtensionSystem> kHomeSystems = {
  ExtensionSystem.skystream,
  ExtensionSystem.cloudstream,
};

/// The Home-providers view, as [homeProvidersProvider] gives it.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its entries one
/// by one.
@immutable
final class HomeProviders {
  const HomeProviders(
    this.providers, {
    this.safeStart = false,
    this.switchedOff = const {},
    this.allOff = false,
    this.hasOthers = false,
  });

  /// The entries, in the searchable-providers view's order (Ruling 2J-6).
  final List<HomeProvider> providers;

  /// Whether this launch leaves extensions out (safe start): nothing is
  /// listed, and every choice reads [HomeOff]. A first-run check reads this
  /// before [isEmpty].
  final bool safeStart;

  /// The providers the person switched off, by plugin, as the
  /// searchable-providers view has them ([SearchableProviders.switchedOff]).
  final Map<ExtensionId, Set<String>> switchedOff;

  /// Whether nothing is listed.
  bool get isEmpty => providers.isEmpty;

  /// Whether no provider is listed for Search either, and the person switched
  /// something off that Home could show: there is one to switch on, and nothing
  /// to add. False while a provider without a home page, or a Stremio add-on
  /// that a search asks, is on.
  final bool allOff;

  /// Whether nothing is listed though something is installed and on: Stremio
  /// add-ons, Nuvio's scrapers, or CloudStream providers without a main page.
  final bool hasOthers;

  /// Where the provider [providerId], Home's choice, stands in this view:
  /// - [HomeOff] under safe start;
  /// - [HomeReady] with its entry, when that is ready;
  /// - [HomeUnavailable] for one the person switched off, while its plugin
  ///   still loads too: there is nothing to wait for;
  /// - else [HomeWaiting] while its plugin
  ///   ([homeProviderOriginOf]`(providerId).plugin`) has a pending plugin-wide
  ///   entry: not registered yet, or registered with its providers not known
  ///   yet;
  /// - else [HomeUnavailable]: its plugin failed, or is removed or switched
  ///   off, a CloudStream provider's main page went, a SkyStream plugin no
  ///   longer serves the sub-provider, or [providerId] names no SkyStream or
  ///   CloudStream provider.
  HomeResolution resolve(String providerId) {
    if (safeStart) return const HomeOff();
    for (final entry in providers) {
      if (entry.id == providerId && entry.state == SearchableState.ready) {
        return HomeReady(entry);
      }
    }
    final origin = homeProviderOriginOf(providerId);
    if (origin != null && !_isOff(origin)) {
      for (final entry in providers) {
        if (entry.plugin == origin.plugin &&
            entry.provider == null &&
            entry.state == SearchableState.pending) {
          return const HomeWaiting();
        }
      }
    }
    return const HomeUnavailable();
  }

  bool _isOff(ProviderOrigin origin) =>
      switchedOff[origin.plugin]?.contains(origin.provider) ?? false;

  @override
  bool operator ==(Object other) =>
      other is HomeProviders &&
      listEquals(other.providers, providers) &&
      other.safeStart == safeStart &&
      other.switchedOff.length == switchedOff.length &&
      switchedOff.entries.every(
        (off) => setEquals(other.switchedOff[off.key], off.value),
      ) &&
      other.allOff == allOff &&
      other.hasOthers == hasOthers;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(providers),
    safeStart,
    Object.hashAllUnordered([
      for (final MapEntry(key: plugin, value: ids) in switchedOff.entries)
        Object.hash(plugin, Object.hashAllUnordered(ids)),
    ]),
    allOff,
    hasOthers,
  );

  @override
  String toString() =>
      'HomeProviders($providers${safeStart ? ', safe start' : ''}'
      '${switchedOff.isEmpty ? '' : ', switched off: $switchedOff'}'
      '${allOff ? ', all off' : ''}${hasOthers ? ', has others' : ''})';
}

/// Where a chosen provider stands in the Home-providers view
/// ([HomeProviders.resolve]).
@immutable
sealed class HomeResolution {
  const HomeResolution();
}

/// The chosen provider is listed and ready: Home can load it.
final class HomeReady extends HomeResolution {
  const HomeReady(this.provider);

  /// Its entry in the view.
  final HomeProvider provider;

  @override
  bool operator ==(Object other) =>
      other is HomeReady && other.provider == provider;

  @override
  int get hashCode => Object.hash(HomeReady, provider);

  @override
  String toString() => 'HomeReady($provider)';
}

/// The chosen provider's plugin is still loading: it may serve it soon.
final class HomeWaiting extends HomeResolution {
  const HomeWaiting();

  @override
  bool operator ==(Object other) => other is HomeWaiting;

  @override
  int get hashCode => (HomeWaiting).hashCode;

  @override
  String toString() => 'HomeWaiting()';
}

/// The chosen provider cannot be shown: failed, gone, or never one Home
/// could show.
final class HomeUnavailable extends HomeResolution {
  const HomeUnavailable();

  @override
  bool operator ==(Object other) => other is HomeUnavailable;

  @override
  int get hashCode => (HomeUnavailable).hashCode;

  @override
  String toString() => 'HomeUnavailable()';
}

/// This launch leaves extensions out (safe start): no provider is shown.
final class HomeOff extends HomeResolution {
  const HomeOff();

  @override
  bool operator ==(Object other) => other is HomeOff;

  @override
  int get hashCode => (HomeOff).hashCode;

  @override
  String toString() => 'HomeOff()';
}

/// The Home-providers view [view] makes (Ruling 3D-7): pure.
///
/// - **Its entries,** in [view]'s order and with its ids: every SkyStream
///   entry, ready, pending or failed; each ready CloudStream provider whose
///   [hasMainPage] is true; and each CloudStream plugin-wide entry, pending or
///   failed. No Stremio add-on (D4).
/// - **[HomeProvider.pluginName]** and **[HomeProvider.repositoryName]:** its
///   entry's in [view].
/// - **[HomeProvider.registration]:** a SkyStream entry's plugin's
///   registration in [skyStream], as text; a ready CloudStream provider's
///   plugin's version, and how often it was reloaded, in
///   [cloudStreamVersions], which the provider feeds from the sources the
///   CloudStream runtime has registered; else null.
/// - **What is switched off** is [view]'s. All of it is when [view] lists
///   nothing and SkyStream or CloudStream has something that is off.
/// - **It has others** when it lists nothing of what [view] lists.
/// - **Safe start** lists nothing, and says so.
HomeProviders homeProvidersOf(
  SearchableProviders view, {
  required List<SkyStreamRegistered> skyStream,
  required Map<ExtensionId, String> cloudStreamVersions,
  required bool Function(String cloudStreamProviderId) hasMainPage,
}) {
  if (view.safeStart) return const HomeProviders([], safeStart: true);
  final registered = {for (final plugin in skyStream) plugin.plugin: plugin};
  final listed = List<HomeProvider>.unmodifiable([
    for (final entry in view.providers)
      ?switch (entry.system) {
        ExtensionSystem.skystream => _skyStreamEntry(
          entry,
          registered[entry.plugin],
        ),
        ExtensionSystem.cloudstream => _cloudStreamEntry(
          entry,
          cloudStreamVersions,
          hasMainPage,
        ),
        ExtensionSystem.stremio || ExtensionSystem.nuvio => null,
      },
  ]);
  return HomeProviders(
    listed,
    hasOthers: listed.isEmpty && !view.isEmpty,
    switchedOff: view.switchedOff,
    allOff: view.isEmpty && view.offIn.any(kHomeSystems.contains),
  );
}

/// The SkyStream [entry]'s, its plugin registered as [registered] or not.
HomeProvider _skyStreamEntry(
  SearchableProvider entry,
  SkyStreamRegistered? registered,
) => HomeProvider(
  id: entry.id,
  plugin: entry.plugin,
  provider: entry.provider,
  name: entry.name,
  pluginName: entry.pluginName,
  repositoryName: entry.repositoryName,
  registration: registered == null ? null : '${registered.registration}',
  state: entry.state,
  kinds: entry.kinds,
);

/// The CloudStream [entry]'s, or null for a provider with no main page: a
/// ready provider's, or a plugin-wide entry's while it is pending or failed.
HomeProvider? _cloudStreamEntry(
  SearchableProvider entry,
  Map<ExtensionId, String> versions,
  bool Function(String cloudStreamProviderId) hasMainPage,
) {
  final ready = entry.state == SearchableState.ready;
  final listed = entry.provider == null
      ? !ready
      : ready && hasMainPage(entry.id);
  if (!listed) return null;
  return HomeProvider(
    id: entry.id,
    plugin: entry.plugin,
    provider: entry.provider,
    name: entry.name,
    pluginName: entry.pluginName,
    registration: entry.provider == null ? null : versions[entry.plugin],
    state: entry.state,
    kinds: entry.kinds,
  );
}

/// What the Home-providers view's SkyStream ids start with: the plugin's
/// `ExtensionId.key`, `skystream:<pkg>`.
const String _skyStreamPrefix = 'skystream:';

/// The origin the Home-providers view's id [providerId] names, or null:
/// - `skystream:<pkg>` and `skystream:<pkg>::<sub>`, split at the first `::`,
///   with `<pkg>` not empty and holding no `:`, and `<sub>` not empty: the
///   plugin `skystream:<pkg>` and the sub-provider;
/// - `cs3:…`: [CloudStreamProviderId.parse]'s plugin and provider name;
/// - anything else, a plugin-wide entry's id among them: null.
ProviderOrigin? homeProviderOriginOf(String providerId) {
  if (providerId.startsWith(CloudStreamProviderId.prefix)) {
    if (CloudStreamProviderId.parse(providerId) case (
      final plugin,
      final name,
    )) {
      return ProviderOrigin(plugin: plugin, provider: name);
    }
    return null;
  }
  if (!providerId.startsWith(_skyStreamPrefix)) return null;
  final stamp = providerId.substring(_skyStreamPrefix.length);
  final split = stamp.indexOf('::');
  final packageName = split < 0 ? stamp : stamp.substring(0, split);
  final sub = split < 0 ? null : stamp.substring(split + 2);
  if (packageName.isEmpty || packageName.contains(':') || sub == '') {
    return null;
  }
  return ProviderOrigin(
    plugin: ExtensionId(ExtensionSystem.skystream, packageName),
    provider: sub,
  );
}

/// A name for the provider [providerId] from its id alone, for Home to name
/// a provider that has left its view when nothing better is known (Ruling
/// 3D-9): a CloudStream id's provider name, a SkyStream sub-provider's id, a
/// SkyStream base provider's package name; else [providerId] itself.
String homeProviderNameOf(String providerId) {
  final origin = homeProviderOriginOf(providerId);
  if (origin == null) return providerId;
  return origin.provider ?? origin.plugin.id;
}

/// The Home-providers view (Ruling 3D-7): [homeProvidersOf] over the
/// searchable-providers view, SkyStream's registered plugins, the versions of
/// the sources CloudStream has registered and its providers' main pages, made
/// again as any of them changes.
///
/// - **The app's, for the session** (keep-alive): Home's picker and its feed
///   read it.
/// - **After the data layer** (I5; carry 8, Ruling 3D-20): it watches
///   `dataReadyProvider`, and until that has completed, its value there and
///   not loading, it gives no value and reads nothing, neither the searchable
///   view, whose build starts its drift watches, nor a runtime. A data layer
///   that fails, or is readied again, is not completed.
/// - **Under safe start** it gives `HomeProviders(const [], safeStart: true)`
///   and follows nothing.
/// - **What it follows:** the searchable view, which it listens to and never
///   watches (N10), and each runtime's `registryChanged`: SkyStream's, since a
///   plugin registered anew with the same providers leaves the searchable view
///   as it was, and CloudStream's, since a load can turn a provider's main page
///   on or off, and a plugin's new code comes with its source's version (N9,
///   as Ruling 3D-28 amends it). At each making it reads SkyStream's
///   `registered`, and CloudStream's `sources` and `provider(id)`, from the
///   runtimes as they stand. It reads no store.
/// - **After a registry change** the view is made a turn later than after
///   any other change (Ruling 3D-28, I1): the searchable view hears the change
///   too, and makes its own view of it at the end of the turn, so by the next
///   its value has landed, whichever heard the change first. A new registry
///   never meets the searchable view's value from before it.
/// - **While nothing reads it** (Home hidden and Search closed, where plugin
///   updates happen), Riverpod pauses it, and the searchable view with it,
///   whose values then stop reaching it; each runtime's `registryChanged`
///   does not stop. So it makes nothing then, and when a reader comes back it
///   makes the view two turns later, as after a registry change, once the
///   searchable view's values held meanwhile have landed (N1, Ruling 3D-30).
/// - **A runtime built again** is followed from then on, but nothing is made
///   until the searchable view's next value, which a runtime built again
///   brings, since the searchable view watches the runtimes; nor while the
///   searchable view is being built again.
/// - **When it gives:** once the searchable view has given a value, then once
///   a turn after a change, two after a registry change or a reader's return;
///   a view equal to the last is not given again. An error of the searchable
///   view is given as the stream's, and the next value comes with the next
///   change.
@Riverpod(keepAlive: true)
Stream<HomeProviders> homeProviders(Ref ref) {
  final ready = ref.watch(dataReadyProvider);
  if (ready is! AsyncData<void> || ready.isLoading) {
    // The data layer is not ready: no value, and nothing read yet.
    final waiting = StreamController<HomeProviders>();
    ref.onDispose(waiting.close);
    return waiting.stream;
  }
  if (ref.read(safeStartDecisionProvider).skipExtensions) {
    // This launch leaves extensions out: nothing to show, nothing to follow.
    return Stream.value(const HomeProviders([], safeStart: true));
  }
  final view = _HomeView();
  ref
    ..onDispose(view.close)
    ..onCancel(view.pause)
    ..onResume(view.resume)
    ..listen(
      skyStreamRuntimeProvider,
      (_, runtime) => view.skyStream = runtime,
      onError: (_, _) => view.skyStream = null,
      fireImmediately: true,
    )
    ..listen(
      cloudStreamRuntimeProvider,
      (_, runtime) => view.cloudStream = runtime,
      onError: (_, _) => view.cloudStream = null,
      fireImmediately: true,
    )
    ..listen(searchableProvidersProvider, (_, next) {
      switch (next) {
        case AsyncValue(isLoading: true) || AsyncLoading():
          // Built again: nothing is made until its next value.
          view.awaitSearchable();
        case AsyncData(:final value):
          view.searchable = value;
        case AsyncError(:final error, :final stackTrace):
          view.failed(error, stackTrace);
      }
    }, fireImmediately: true);
  view.start();
  return view.values;
}

/// What [homeProvidersProvider] follows, from its build to its close: the
/// searchable view's last value, the runtimes as they stand, and the views it
/// gives. A runtime that could not be built is null, and lists nothing.
final class _HomeView {
  final _out = StreamController<HomeProviders>();

  /// The views, each different from the one before.
  Stream<HomeProviders> get values => _out.stream;

  /// The searchable view's last value: null until it has given one.
  SearchableProviders? _searchable;

  SkyStreamRuntime? _skyStream;
  CloudStreamRuntime? _cloudStream;
  StreamSubscription<void>? _skyStreamChanges;
  StreamSubscription<void>? _cloudStreamChanges;

  /// Whether the provider's build has set the view up: a runtime given after
  /// that is one built again.
  bool _started = false;

  /// Whether nothing is made until the searchable view's next value: after a
  /// runtime was built again, or while the searchable view is.
  bool _awaitingSearchable = false;

  /// The view's next making, once due.
  Timer? _due;
  HomeProviders? _last;
  bool _closed = false;

  /// Whether nothing reads the view: nothing is made until a reader comes
  /// back.
  bool _paused = false;

  /// Ends the provider's build: from now on, a runtime given is one built
  /// again.
  void start() => _started = true;

  /// Nothing reads the view any more: Riverpod has paused it, and the
  /// searchable view's values no longer reach it, though the registries'
  /// changes do. Nothing is made, and what was due is dropped.
  void pause() {
    _paused = true;
    _due?.cancel();
    _due = null;
  }

  /// A reader came back: the view is made two turns later, as after a
  /// registry change, once the searchable view's values held meanwhile have
  /// landed.
  void resume() {
    _paused = false;
    _registryChanged();
  }

  /// The searchable view's newest value.
  set searchable(SearchableProviders view) {
    _searchable = view;
    _awaitingSearchable = false;
    _changed();
  }

  /// The searchable view is being built again: nothing is made until its
  /// next value.
  void awaitSearchable() => _awaitingSearchable = true;

  /// SkyStream's runtime as it stands: its registry is followed from now on.
  set skyStream(SkyStreamRuntime? runtime) {
    if (_closed || identical(runtime, _skyStream)) return;
    _skyStream = runtime;
    if (_started) _awaitingSearchable = true;
    unawaited(_skyStreamChanges?.cancel());
    _skyStreamChanges = runtime?.registryChanged.listen(
      (_) => _registryChanged(),
    );
  }

  /// CloudStream's runtime as it stands: its registry is followed from now
  /// on.
  set cloudStream(CloudStreamRuntime? runtime) {
    if (_closed || identical(runtime, _cloudStream)) return;
    _cloudStream = runtime;
    if (_started) _awaitingSearchable = true;
    unawaited(_cloudStreamChanges?.cancel());
    _cloudStreamChanges = runtime?.registryChanged.listen(
      (_) => _registryChanged(),
    );
  }

  /// Gives [error] as the view's.
  void failed(Object error, StackTrace stack) {
    if (!_closed) _out.addError(error, stack);
  }

  /// Makes the view again at the end of this turn: once, however many inputs
  /// change in it.
  void _changed() {
    if (_closed || _due != null) return;
    _due = Timer(Duration.zero, _make);
  }

  /// Makes the view again a turn after this one, whatever was due before: the
  /// searchable view makes its own view of the same change at the end of this
  /// turn, and gives it before the next.
  void _registryChanged() {
    if (_closed) return;
    _due?.cancel();
    _due = Timer(Duration.zero, () {
      if (!_closed) _due = Timer(Duration.zero, _make);
    });
  }

  /// Makes the view of the inputs as they stand, and gives it when it differs
  /// from the last: once the searchable view has given its value, and while
  /// something reads the view.
  void _make() {
    _due = null;
    final searchable = _searchable;
    if (_closed || _paused || _awaitingSearchable || searchable == null) {
      return;
    }
    final cloudStream = _cloudStream;
    final view = homeProvidersOf(
      searchable,
      skyStream: _skyStream?.registered ?? const [],
      cloudStreamVersions: {
        for (final source
            in cloudStream?.sources ?? const <CloudStreamPluginSource>[])
          source.id: switch (cloudStream!.reloads(source.id)) {
            0 => source.version,
            final reloads => '${source.version}, $reloads',
          },
      },
      hasMainPage: (id) => cloudStream?.provider(id)?.info.hasMainPage ?? false,
    );
    if (view == _last) return;
    _last = view;
    _out.add(view);
  }

  /// Stops following: nothing is given after.
  void close() {
    if (_closed) return;
    _closed = true;
    _due?.cancel();
    unawaited(_skyStreamChanges?.cancel());
    unawaited(_cloudStreamChanges?.cancel());
    unawaited(_out.close());
  }
}
