/// What Explore's search suggests as a person types (plan 3S, decision 27).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/stremio_suggestions.dart';
import 'package:skystream/common/metadata/explore_search_grid_source.dart'
    show exploreServiceSearchOf;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;

part 'explore_suggestions.g.dart';

/// Asks for the titles to suggest for [search], under [scope]: the list so
/// far, at each answer that adds to it. It closes once all have answered, and
/// may fail as a grid's page does.
typedef ExploreSuggester = Stream<List<BrowseItem>> Function(
  ExploreSearchGrid search,
  CallScope scope,
);

/// Explore's [ExploreSuggester]: page 1 of TMDB's or AniList's search, as a
/// submit asks it, or what the add-ons' first catalogs have
/// ([stremioSuggestionsOf]). A test replaces it.
///
/// It holds nothing and listens to nothing: each ask reads the client and the
/// languages then.
@riverpod
ExploreSuggester exploreSuggester(Ref ref) {
  final container = ref.container;
  // A generator, so what a read throws is the stream's to tell.
  return (search, scope) async* {
    yield* switch (exploreServiceSearchOf(container, search)) {
      final service? => Stream.fromFuture(service.suggestions(scope)),
      null when search.source == ExploreMode.stremio.name =>
        stremioSuggestionsOf(
          container.read(stremioRuntimeProvider),
          search.query,
          scope: scope,
        ),
      null => const Stream<List<BrowseItem>>.empty(),
    };
  };
}
