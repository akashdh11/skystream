/// How the app reaches Trakt's client (plan 3H, Rulings 3H-2 and 3H-3): where
/// Trakt's API is, the client id the build was given, and the client, one for
/// the app, kept alive, as 3A's clients are (`metadata_providers.dart`).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show TraktClient, TraktEndpoints;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show logMetadata;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

part 'trakt_providers.g.dart';

/// Where Trakt's client asks: `https://api.trakt.tv`, and for a sign-in, its
/// renewals and its end `https://auth.trakt.tv`. A test or a device suite
/// overrides both with a stand-in's.
@Riverpod(keepAlive: true)
TraktEndpoints traktEndpoints(Ref ref) => const TraktEndpoints();

/// The client id the build was given, the `TRAKT_CLIENT_ID` define (Ruling
/// 3H-3).
///
/// Empty in a build without the define, the default test run's and the perf
/// drives' among them: the synced feed is signed out then, and asks Trakt
/// nothing. The client sends it in its headers and its sign-in's bodies alone,
/// never into a log line, a failure, a state or a stored row.
@Riverpod(keepAlive: true)
String traktClientId(Ref ref) =>
    const String.fromEnvironment('TRAKT_CLIENT_ID');

/// The secret of SkyStream's app at Trakt, the `TRAKT_CLIENT_SECRET` define,
/// which a sign-in and its renewals need. Kept as the client id is: it goes
/// into requests alone. Empty in a build without the define, which can't renew.
@Riverpod(keepAlive: true)
String traktClientSecret(Ref ref) =>
    const String.fromEnvironment('TRAKT_CLIENT_SECRET');

/// Trakt's client, on [skyDioProvider]'s client, with the client id of
/// [traktClientIdProvider] and its secret (Ruling 3H-2).
///
/// All three are read at each call, so the client holds none; its log is
/// [logMetadata], one line a failed call, by its kind alone. Read the client
/// at each use, as 3A's are read, and never keep it.
@Riverpod(keepAlive: true)
TraktClient traktClient(Ref ref) => TraktClient(
  dio: () => ref.read(skyDioProvider),
  clientId: () => ref.read(traktClientIdProvider),
  clientSecret: () => ref.read(traktClientSecretProvider),
  endpoints: ref.watch(traktEndpointsProvider),
  log: logMetadata,
);
