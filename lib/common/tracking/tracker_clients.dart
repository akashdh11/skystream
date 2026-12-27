/// How the app reaches the clients of somebody's sign-ins beside Trakt's
/// (`trakt_providers.dart`): where each service answers, the ids the build was
/// given, and one client for the app, kept alive.
///
/// Every id comes from a define and is empty in a build without it. A client
/// without its id asks its service nothing. An id goes into requests alone,
/// never into a log line, a failure, a state or a stored row.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show
        AniListAccountClient,
        MalClient,
        MalEndpoints,
        SimklClient,
        SimklEndpoints,
        TmdbAccountClient;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListEndpointsProvider, logMetadata, tmdbEndpointsProvider;
import 'package:skystream/common/metadata/tmdb_key.dart'
    show tmdbKeyChangesProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

part 'tracker_clients.g.dart';

/// Where Simkl answers. A test overrides it with a stand-in's.
@Riverpod(keepAlive: true)
SimklEndpoints simklEndpoints(Ref ref) => const SimklEndpoints();

/// The id of SkyStream's app at Simkl, which people sign in with.
@Riverpod(keepAlive: true)
String simklClientId(Ref ref) =>
    const String.fromEnvironment('SIMKL_V2_CLIENT_ID');

/// The id of SkyStream's old app there. A sign-in from before the new one goes
/// on with it until Simkl refuses it, and lookups go out in its name.
@Riverpod(keepAlive: true)
String simklOldClientId(Ref ref) =>
    const String.fromEnvironment('SIMKL_CLIENT_ID');

/// Simkl's client, on [skyDioProvider]'s. Simkl wants the app's version with
/// each call, as `2.9.0`.
@Riverpod(keepAlive: true)
SimklClient simklClient(Ref ref) => SimklClient(
  dio: () => ref.read(skyDioProvider),
  clientId: () => ref.read(simklClientIdProvider),
  oldClientId: () => ref.read(simklOldClientIdProvider),
  appVersion: () async =>
      (await ref.read(keptAppVersionProvider.future)).split(' ').first,
  endpoints: ref.watch(simklEndpointsProvider),
  log: logMetadata,
);

/// Where MyAnimeList answers. A test overrides it with a stand-in's.
@Riverpod(keepAlive: true)
MalEndpoints malEndpoints(Ref ref) => const MalEndpoints();

/// The id of SkyStream's app at MyAnimeList.
@Riverpod(keepAlive: true)
String malClientId(Ref ref) => const String.fromEnvironment('MAL_CLIENT_ID');

/// The secret of SkyStream's app at MyAnimeList, which its sign-in and its
/// renewals need.
@Riverpod(keepAlive: true)
String malClientSecret(Ref ref) =>
    const String.fromEnvironment('MAL_CLIENT_SECRET');

/// Where MyAnimeList sends somebody back to after the sign-in: the address
/// SkyStream is registered with there. Nothing answers at it; the sign-in's
/// page stops before it goes there.
final Uri kMalRedirect = Uri.parse('http://localhost');

/// MyAnimeList's client, on [skyDioProvider]'s.
@Riverpod(keepAlive: true)
MalClient malClient(Ref ref) => MalClient(
  dio: () => ref.read(skyDioProvider),
  clientId: () => ref.read(malClientIdProvider),
  clientSecret: () => ref.read(malClientSecretProvider),
  endpoints: ref.watch(malEndpointsProvider),
  log: logMetadata,
);

/// The id of SkyStream's app at AniList, which has no secret there.
@Riverpod(keepAlive: true)
String aniListClientId(Ref ref) =>
    const String.fromEnvironment('ANILIST_CLIENT_ID');

/// AniList's client for somebody's own list, on [skyDioProvider]'s and at the
/// address its catalogue is asked at.
@Riverpod(keepAlive: true)
AniListAccountClient aniListAccountClient(Ref ref) => AniListAccountClient(
  dio: () => ref.read(skyDioProvider),
  clientId: () => ref.read(aniListClientIdProvider),
  endpoints: ref.watch(aniListEndpointsProvider),
  log: logMetadata,
);

/// The key that TMDB is asked with in somebody's name: this build's, whatever key of
/// their own somebody has entered. A sign-in there belongs to the app it was made with,
/// as far as anybody outside TMDB knows, so a key that comes or goes in Settings ends
/// none. A build without a key takes the one in force, and is empty without any.
@Riverpod(keepAlive: true)
String tmdbAccountKey(Ref ref) {
  if (TmdbConfig.buildTimeApiKey.isNotEmpty) return TmdbConfig.buildTimeApiKey;
  ref.watch(tmdbKeyChangesProvider);
  return TmdbConfig.apiKey;
}

/// TMDB's client for somebody's own account, on [skyDioProvider]'s and at the address
/// its catalogue is asked at.
@Riverpod(keepAlive: true)
TmdbAccountClient tmdbAccountClient(Ref ref) => TmdbAccountClient(
  dio: () => ref.read(skyDioProvider),
  apiKey: () => ref.read(tmdbAccountKeyProvider),
  endpoints: ref.watch(tmdbEndpointsProvider),
  log: logMetadata,
);
