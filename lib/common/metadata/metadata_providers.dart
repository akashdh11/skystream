import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show LogLevel, MemoryPressureHandler, TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListEndpoints,
        FillerClient,
        FillerEndpoints,
        TmdbClient,
        TmdbEndpoints;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/net/net_providers.dart'
    show httpCacheStoreProvider, skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'metadata_providers.g.dart';

// How the app reaches TMDB's and AniList's clients (plan 3A, Ruling 3A-25):
// one of each for the app, kept alive, so that their memos last the session.
//
// - Their HTTP is skyDioProvider's client, read at each request and never
//   kept: when skyDioProvider builds a new one, say once the cache store
//   arrives, the new one carries the next request, and the memos stay.
// - Their log is logMetadata: talker, one line a failed call, by its kind
//   alone.
// - Each is on the app's memory-pressure bus while its provider lives: a
//   critical warning empties its memos, and a background one keeps them.
//   Reading either provider reads the bus, which needs a binding.
// - Pass every call a cancel token, and cancel it when its answer is no
//   longer wanted (plan 3A's final fix wave; the final review's M1): one per
//   request, or the consumer provider's `ref.cancelToken()`, fresh at each
//   build, or one per refresh in a keep-alive notifier's methods. Never one
//   token for a provider's or the session's life.
//   - A call its client can't answer from memory at once links the token to
//     one of its own, and the link stays on the token, about 192 B, until the
//     token is cancelled, though the answer came from drift. A token kept for
//     a life keeps one more each such call, without end.
//   - A cancel is what takes a request nobody waits for out of AniList's
//     queue, where every turn costs 2 s. One not cancelled waits its turn and
//     is sent, and the rows asked after it wait behind it.
//   - Neither client provider holds a token of its own for the calls.
// - Watch the provider, or read it at each use. Never keep a client: one kept
//   past a rebuild fails every call as unreadable.

/// Where TMDB's client asks: TMDB's API and its images. A test or a device
/// suite overrides it with a stand-in's.
@Riverpod(keepAlive: true)
TmdbEndpoints tmdbEndpoints(Ref ref) => const TmdbEndpoints();

/// Where AniList's client asks: AniList's GraphQL endpoint and ani.zip's. A
/// test or a device suite overrides it with a stand-in's.
@Riverpod(keepAlive: true)
AniListEndpoints aniListEndpoints(Ref ref) => const AniListEndpoints();

/// TMDB's client, on [skyDioProvider]'s client, with `TmdbConfig`'s key.
///
/// The key is read at each call, so it follows `TmdbConfig`'s order then: the
/// person's, then Nuvio's, then the build's. A key that start-up mirrors once
/// the import has run is the next call's.
@Riverpod(keepAlive: true)
TmdbClient tmdbClient(Ref ref) {
  final client = TmdbClient(
    dio: () => ref.read(skyDioProvider),
    apiKey: () => TmdbConfig.apiKey,
    endpoints: ref.watch(tmdbEndpointsProvider),
    log: logMetadata,
  );
  _hearMemoryPressure(ref, client.onMemoryPressure);
  return client;
}

/// AniList's client, and ani.zip's mappings, on [skyDioProvider]'s client.
@Riverpod(keepAlive: true)
AniListClient aniListClient(Ref ref) {
  final client = AniListClient(
    dio: () => ref.read(skyDioProvider),
    endpoints: ref.watch(aniListEndpointsProvider),
    log: logMetadata,
  );
  _hearMemoryPressure(ref, client.onMemoryPressure);
  return client;
}

/// Where the lists of an anime's filler episodes are asked for. A test or a device
/// suite overrides it with a stand-in's.
@Riverpod(keepAlive: true)
FillerEndpoints fillerEndpoints(Ref ref) => const FillerEndpoints();

/// The client of those lists, on [skyDioProvider]'s client. It holds nothing itself: an
/// answer is kept in the store of the app's web answers.
@Riverpod(keepAlive: true)
FillerClient fillerClient(Ref ref) => FillerClient(
  dio: () => ref.read(skyDioProvider),
  store: () => ref.read(httpCacheStoreProvider),
  endpoints: ref.watch(fillerEndpointsProvider),
  log: logMetadata,
);

/// Puts [onMemoryPressure] on the app's memory-pressure bus until [ref]'s
/// provider is disposed.
///
/// The bus is watched: a bus built again drops every handler it had, so the
/// client provider is built again with it, and its new client registers on
/// the new bus.
void _hearMemoryPressure(Ref ref, MemoryPressureHandler onMemoryPressure) {
  final bus = ref.watch(memoryPressureBusProvider);
  ref.onDispose(bus.register(onMemoryPressure));
}

/// Passes a metadata client's line to the app's log, talker, at the level the
/// client gave it, as start-up's import log does.
///
/// A client's line names its service, its call and the failure's kind, and
/// nothing else: no key, id, query or address (Ruling 3A-7). So it goes
/// through as it is.
void logMetadata(LogLevel level, String message) {
  switch (level) {
    case LogLevel.debug:
      talker.debug(message);
    case LogLevel.info:
      talker.info(message);
    case LogLevel.warning:
      talker.warning(message);
    case LogLevel.error:
      talker.error(message);
  }
}
