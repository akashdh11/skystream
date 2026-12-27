/// The app's AniList client on AniList's stand-in (plan 3F, Ruling 3F-26):
/// the override that puts `aniListEndpointsProvider` on an `AniListStandIn`,
/// for `startApp(overrides:)`, beside `tmdbClientOverrideOf`'s for TMDB.
/// `ExploreSteps` puts the app on it, so no suite that shows Anime mode asks
/// the real AniList or the real ani.zip.
///
/// It overrides the endpoints alone, not the client: the app's own
/// `aniListClientProvider` builds its client on them, with the app's gate,
/// its gap between requests and its memos, so a suite measures the client the
/// app ships.
library;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_data/sky_data.dart' show AniListEndpoints;
import 'package:sky_test/sky_test.dart' show AniListStandIn;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListEndpointsProvider;

/// `aniListEndpointsProvider` overridden with [aniList]'s two routes: its
/// GraphQL endpoint, [AniListStandIn.graphQl], and its ani.zip base,
/// [AniListStandIn.aniZip], which has no slash at its end, as ani.zip's own
/// has none. Both are on the loopback.
Override aniListClientOverrideOf(AniListStandIn aniList) =>
    aniListEndpointsProvider.overrideWithValue(
      AniListEndpoints(
        graphQl: '${aniList.graphQl}',
        aniZip: '${aniList.aniZip}',
      ),
    );
