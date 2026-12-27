/// The app's TMDB client on TMDB's stand-in (plan 3G, Ruling 3G-23; moved out
/// of `SyncedSteps`, plan 3H's, Ruling 3H-15): the override that puts
/// `tmdbClientProvider` on a `TmdbStandIn` with its made-up key, for
/// `startApp(overrides:)`. `SyncedSteps`, `SearchSteps`, `ExploreSteps` and
/// search60 put the app on it, so no suite asks TMDB with a real key, and none
/// passes a TMDB key define (Ruling 3G-23).
///
/// The key is the stand-in's own, made up and plainly named so by the suite
/// that starts it: the client reads it at each call, as the app's reads
/// `TmdbConfig`'s, and nothing here prints it or reads any other.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_data/sky_data.dart' show TmdbClient, TmdbEndpoints;
import 'package:sky_test/sky_test.dart' show TmdbStandIn;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show logMetadata, tmdbClientProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import 'poster_server.dart';

/// `tmdbClientProvider` overridden with a [TmdbClient] built as the app
/// builds its own (`tmdbClient` in `metadata_providers.dart`), on [tmdb]:
///
/// - over `skyDioProvider`'s client, read at each call, as the app's;
/// - with [tmdb]'s made-up key, [TmdbStandIn.key], read at each call;
/// - asking [tmdb]'s API, [TmdbStandIn.api];
/// - its art on [art]'s TMDB route, [PosterServer.tmdbImages], which serves
///   each poster address the stand-in gives; with no [art], on the stand-in's
///   own image root, [TmdbStandIn.images], which serves nothing, so an art
///   address still never leaves the loopback;
/// - on the app's memory-pressure bus while the client lives.
Override tmdbClientOverrideOf(TmdbStandIn tmdb, {PosterServer? art}) =>
    tmdbClientProvider.overrideWith((Ref ref) {
      final client = TmdbClient(
        dio: () => ref.read(skyDioProvider),
        apiKey: () => tmdb.key,
        endpoints: TmdbEndpoints(
          api: '${tmdb.api}',
          images: art?.tmdbImages ?? '${tmdb.images}',
        ),
        log: logMetadata,
      );
      final bus = ref.watch(memoryPressureBusProvider);
      ref.onDispose(bus.register(client.onMemoryPressure));
      return client;
    });
