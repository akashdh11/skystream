/// What a title's sources panel asks of the runtimes (plan 2J-9; Rulings
/// 2J-8 and 2J-16; Ruling 2J-23's M17): a provider's links, Stremio's and
/// Nuvio's fan-outs, whether those two know yet what is installed, how many
/// of each would be asked, and whether Nuvio can join.
library;

import 'dart:async' show StreamSubscription, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, StreamResult, TmdbKind;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CloudStreamRuntime,
        NuvioNotHere,
        NuvioRuntime,
        NuvioStreamRequest,
        NuvioStreamsProgress,
        RegistryStart,
        SkyStreamRuntime,
        StremioAddon,
        StremioRuntime,
        StremioStreamRequest,
        StremioStreamsProgress;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider, nuvioTmdbKeyOf;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin, ServedCloudStream, ServedSkyStream, servedProviderOf;

part 'sources_calls.g.dart';

/// What the sources panel asks of the runtimes (Ruling 2J-8), and what finds
/// another episode's links (`EpisodeLinks`).
///
/// Each call runs at `CallPriority.sources`, unless a fan-out is given another
/// priority. The panel gives none, so nothing it asks runs at `background`, a
/// Nuvio fan-out included, on any device class (2E's carry; Ruling 2J-23,
/// M17). At `background` no person waits for the links, and the runtimes then
/// let nothing come up over what is on the screen: no site's check, no captcha.
abstract interface class SourcesCalls {
  /// The links of [url], an episode's address or a film's, from [origin]'s
  /// provider (its `loadStreams`), under [scope], and whether a CloudStream
  /// plugin's own screen took Play instead (`CloudStreamLinks.screenTookPlay`;
  /// never for SkyStream). It fails with the runtime's `ExtensionFailure`; a
  /// provider its runtime no longer serves fails `ExtensionCancelled`.
  Future<({List<StreamResult> streams, bool screenTookPlay})> providerStreams(
    ProviderOrigin origin,
    String url, {
    required CallScope scope,
  });

  /// Stremio's links for [request], from every enabled add-on that serves
  /// streams, or the add-ons of [only] (`StremioRuntime.streams`), under
  /// [scope], at [priority]; with [forceRefresh], past the kept answers.
  Stream<StremioStreamsProgress> stremioStreams(
    StremioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool forceRefresh = false,
  });

  /// Nuvio's links for [request], from every active scraper that answers its
  /// type, or the scrapers of [only] (`NuvioRuntime.streams`), under [scope],
  /// at [priority]; with [fresh], past the result cache.
  Stream<NuvioStreamsProgress> nuvioStreams(
    NuvioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool fresh = false,
  });

  /// Done once [system]'s runtime knows what the person installed, or null
  /// when it does by now, as nearly always: just after the app has started, an
  /// ask would find nobody on. Null too for a runtime that nobody will tell,
  /// as it is closed or can't be built, and for the providers' systems, whose
  /// title is asked of the provider that loaded it. It never fails.
  ///
  /// A runtime that is built again ends the wait for the one before it, so
  /// whoever waited looks again.
  Future<void>? untilReady(ExtensionSystem system);

  /// Whether Nuvio has a scraper to run: its `activeScrapers` is not empty.
  bool get nuvioActive;

  /// How many of [system], of Stremio's add-ons or Nuvio's scrapers, say that
  /// they have links for a TMDB title of [kind], or of either kind for null:
  /// the ones switched on that an ask for such a title would go to. Nobody is
  /// asked. 0 for a system whose runtime can't be built, and for the providers'.
  int countFor(ExtensionSystem system, {TmdbKind? kind});

  /// What the ones of [system] that are on can be asked for, whatever the kind
  /// of a title. [FindersOn.none] where [countFor] says 0 for want of a runtime.
  FindersOn findersOn(ExtensionSystem system);

  /// Whom of [system] an ask for links goes to: those that are on and have links
  /// at all, whatever the title. Empty where [countFor] says 0 for want of a
  /// runtime.
  Set<ExtensionId> idsOn(ExtensionSystem system);

  /// Fires when [countFor] or [untilReady] may say something else: something was
  /// installed, removed or switched, a runtime knows now what is installed, or
  /// one was built again. It never fails.
  Stream<void> get registriesChanged;

  /// Whether a Nuvio run has a TMDB key (`nuvioTmdbKeyOf`): the person's, or
  /// the app's own, not blank. Only the answer leaves: the key is a secret.
  bool get hasTmdbKey;
}

/// What those of a person that are on can be asked for: their add-ons, their
/// scrapers, or their providers.
enum FindersOn {
  /// Nothing is installed, or nothing that runs on this device.
  none,

  /// Something is installed, and a person could switch it on, but none of it is
  /// on.
  off,

  /// Some are on, but find nothing to watch for a title: an add-on that only
  /// lists titles, as Cinemeta does, one whose manifest couldn't be read, or a
  /// provider with live channels alone.
  lists,

  /// Links, though maybe for other kinds of title.
  links,
}

/// [SourcesCalls] over the app's runtimes, each read at each call, so a
/// runtime built again is the one asked, as `AppTitleService` reads them.
final class AppSourcesCalls implements SourcesCalls {
  /// Calls over the runtimes [skyStream], [cloudStream], [stremio] and
  /// [nuvio] give, and the TMDB key [tmdbKey] gives, each read at each call.
  AppSourcesCalls({
    required SkyStreamRuntime Function() skyStream,
    required CloudStreamRuntime Function() cloudStream,
    required StremioRuntime Function() stremio,
    required NuvioRuntime Function() nuvio,
    required String Function() tmdbKey,
    this.registriesChanged = const Stream.empty(),
  }) : _skyStream = skyStream,
       _cloudStream = cloudStream,
       _stremio = stremio,
       _nuvio = nuvio,
       _tmdbKey = tmdbKey;

  @override
  final Stream<void> registriesChanged;

  final SkyStreamRuntime Function() _skyStream;
  final CloudStreamRuntime Function() _cloudStream;
  final StremioRuntime Function() _stremio;
  final NuvioRuntime Function() _nuvio;
  final String Function() _tmdbKey;

  /// The provider [servedProviderOf] finds, the one the title page loaded
  /// from: its `loadStreams`, at its default priority.
  @override
  Future<({List<StreamResult> streams, bool screenTookPlay})> providerStreams(
    ProviderOrigin origin,
    String url, {
    required CallScope scope,
  }) async {
    switch (servedProviderOf(
      origin,
      skyStream: _skyStream,
      cloudStream: _cloudStream,
    )) {
      case ServedSkyStream(:final provider):
        final streams = await provider.loadStreams(url, scope: scope);
        return (streams: streams, screenTookPlay: false);
      case ServedCloudStream(:final provider):
        final links = await provider.loadStreams(url, scope: scope);
        return (streams: links.streams, screenTookPlay: links.screenTookPlay);
    }
  }

  @override
  Stream<StremioStreamsProgress> stremioStreams(
    StremioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool forceRefresh = false,
  }) => _stremio().streams(
    request,
    scope: scope,
    only: only,
    priority: priority,
    forceRefresh: forceRefresh,
  );

  @override
  Stream<NuvioStreamsProgress> nuvioStreams(
    NuvioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool fresh = false,
  }) => _nuvio().streams(
    request,
    scope: scope,
    only: only,
    priority: priority,
    fresh: fresh,
  );

  @override
  Future<void>? untilReady(ExtensionSystem system) {
    try {
      final RegistryStart? runtime = switch (system) {
        ExtensionSystem.stremio => _stremio(),
        ExtensionSystem.nuvio => _nuvio(),
        ExtensionSystem.skystream || ExtensionSystem.cloudstream => null,
      };
      return runtime == null || runtime.isRegistryReady
          ? null
          : runtime.whenRegistryReady;
    } on Object {
      // It can't be built: nobody will tell it.
      return null;
    }
  }

  /// False too when Nuvio's runtime can't be built: there is nothing to run.
  @override
  bool get nuvioActive {
    try {
      return _nuvio().activeScrapers.isNotEmpty;
    } on Object {
      return false;
    }
  }

  @override
  int countFor(ExtensionSystem system, {TmdbKind? kind}) {
    final kinds = kind == null ? TmdbKind.values : [kind];
    try {
      return switch (system) {
        ExtensionSystem.stremio =>
          _stremio().enabledAddons
              .where((addon) => kinds.any((kind) => _serves(addon, kind)))
              .length,
        ExtensionSystem.nuvio =>
          _nuvio().activeScrapers
              .where((it) => kinds.any((kind) => it.supportsType(kind.name)))
              .length,
        ExtensionSystem.skystream || ExtensionSystem.cloudstream => 0,
      };
    } on Object {
      return 0;
    }
  }

  @override
  FindersOn findersOn(ExtensionSystem system) {
    try {
      switch (system) {
        case ExtensionSystem.stremio:
          final on = _stremio().enabledAddons;
          return on.any((it) => it.manifest?.hasResource('stream') ?? false)
              ? FindersOn.links
              : on.isNotEmpty
              ? FindersOn.lists
              : _stremio().addons.any((it) => it.enabled)
              ? FindersOn.lists
              : _stremio().addons.isNotEmpty
              ? FindersOn.off
              : FindersOn.none;
        case ExtensionSystem.nuvio:
          final nuvio = _nuvio();
          return nuvioActive
              ? FindersOn.links
              // One that isn't for this device can't be switched on.
              : nuvio.scrapers.any(
                  (it) => nuvio.standingOf(it.id) is! NuvioNotHere,
                )
              ? FindersOn.off
              : FindersOn.none;
        case ExtensionSystem.skystream || ExtensionSystem.cloudstream:
          return FindersOn.none;
      }
    } on Object {
      return FindersOn.none;
    }
  }

  @override
  Set<ExtensionId> idsOn(ExtensionSystem system) {
    try {
      return switch (system) {
        ExtensionSystem.stremio => {
          for (final addon in _stremio().enabledAddons)
            if (addon.manifest?.hasResource('stream') ?? false) addon.id,
        },
        ExtensionSystem.nuvio => {
          for (final scraper in _nuvio().activeScrapers) scraper.id,
        },
        ExtensionSystem.skystream || ExtensionSystem.cloudstream => const {},
      };
    } on Object {
      return const {};
    }
  }

  /// Whether [addon] has links for the titles of [kind], by what its manifest
  /// says: the types and the ids that a TMDB title is asked for by
  /// (`tmdbStremioRequestOf`).
  static bool _serves(StremioAddon addon, TmdbKind kind) {
    final manifest = addon.manifest;
    if (manifest == null || !manifest.hasResource('stream')) return false;
    final type = switch (kind) {
      TmdbKind.movie => 'movie',
      TmdbKind.tv => 'series',
    };
    return manifest.requestTypesFor('stream', type).isNotEmpty &&
        (manifest.supportsId('stream', 'tt0000001') ||
            manifest.supportsId('stream', 'tmdb:1'));
  }

  /// False too when the key can't be read: a run would have none.
  @override
  bool get hasTmdbKey {
    try {
      return _tmdbKey().trim().isNotEmpty;
    } on Object {
      return false;
    }
  }
}

/// The sources panels' calls (plan 2J-9): [AppSourcesCalls] over the
/// runtimes' providers and the preferences, read at each call. A test replaces
/// it.
@Riverpod(keepAlive: true)
SourcesCalls sourcesCalls(Ref ref) => AppSourcesCalls(
  skyStream: () => ref.read(skyStreamRuntimeProvider),
  cloudStream: () => ref.read(cloudStreamRuntimeProvider),
  stremio: () => ref.read(stremioRuntimeProvider),
  nuvio: () => ref.read(nuvioRuntimeProvider),
  tmdbKey: () => nuvioTmdbKeyOf(ref.read(preferencesProvider)),
  registriesChanged: _registriesOf(ref),
);

/// Every change of Stremio's and Nuvio's registries, of whichever runtime is
/// there: one that is built again has another.
Stream<void> _registriesOf(Ref ref) => Stream.multi((heard) {
  final changes = <ExtensionSystem, StreamSubscription<void>>{};
  void follow(ExtensionSystem system, Stream<void>? registry) {
    unawaited(changes.remove(system)?.cancel());
    if (registry != null) {
      changes[system] = registry.listen((_) => heard.add(null));
    }
    heard.add(null);
  }

  final runtimes = [
    ref.listen(
      stremioRuntimeProvider,
      (_, runtime) => follow(ExtensionSystem.stremio, runtime.registryChanged),
      onError: (_, _) => follow(ExtensionSystem.stremio, null),
      fireImmediately: true,
    ),
    ref.listen(
      nuvioRuntimeProvider,
      (_, runtime) => follow(ExtensionSystem.nuvio, runtime.registryChanged),
      onError: (_, _) => follow(ExtensionSystem.nuvio, null),
      fireImmediately: true,
    ),
  ];
  heard.onCancel = () {
    for (final runtime in runtimes) {
      runtime.close();
    }
    for (final change in changes.values) {
      unawaited(change.cancel());
    }
  };
});
