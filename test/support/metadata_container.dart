// The app's metadata providers over the stand-ins (plan 3K, Task 3K-2;
// Ruling 3K-8): what the root's tests of a TMDB or an AniList title share, as
// test/common/metadata/metadata_providers_test.dart builds its container. The
// clients are the app's own, so each request goes through skyDioProvider's
// client to a stand-in on the loopback.
//
// A test that uses it runs under test(), after
// TestWidgetsFlutterBinding.ensureInitialized(): reading a client provider
// reads the memory-pressure bus, which needs a binding. It holds its sockets
// to the loopback (holdSocketsToLoopback), and sets the person's TMDB key to
// the stand-in's made-up one.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:sky_data/sky_data.dart'
    show AniListEndpoints, Preferences, TmdbEndpoints;
import 'package:sky_net/sky_net.dart' show DohResolver, MemoryHttpCacheStore;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListEndpointsProvider, tmdbEndpointsProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider, dohResolverProvider, httpCacheStoreProvider;

import 'recording_clearance_hook.dart';

/// The app's providers over [tmdb]'s and [aniList]'s endpoints, with a cache
/// in memory, [hook] as the clearance and DoH off, then [overrides], disposed
/// when the test ends.
///
/// A stand-in left out (null) leaves its endpoints provider as the app has
/// it, overriding nothing, so that [overrides] may override it, and so do no
/// [preferences], which the title service reads its languages from: a second
/// override of one provider is refused in a debug build. A test that builds a
/// client again on another stand-in overrides the endpoints so.
ProviderContainer metadataContainer({
  TmdbStandIn? tmdb,
  AniListStandIn? aniList,
  required RecordingClearanceHook hook,
  Preferences? preferences,
  List<Override> overrides = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      if (preferences != null)
        preferencesProvider.overrideWithValue(preferences),
      if (tmdb != null)
        tmdbEndpointsProvider.overrideWithValue(
          TmdbEndpoints(api: '${tmdb.api}', images: '${tmdb.images}'),
        ),
      if (aniList != null)
        aniListEndpointsProvider.overrideWithValue(
          AniListEndpoints(
            graphQl: '${aniList.graphQl}',
            aniZip: '${aniList.aniZip}',
          ),
        ),
      // skyDioProvider builds the client itself: with a cache in memory, a
      // clearance that only notes each request, and a resolver with DoH off,
      // which an address that is an IP never asks.
      httpCacheStoreProvider.overrideWithValue(MemoryHttpCacheStore()),
      clearanceHookProvider.overrideWithValue(hook),
      dohResolverProvider.overrideWith((ref) {
        final resolver = DohResolver();
        ref.onDispose(resolver.close);
        return resolver;
      }),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  return container;
}
