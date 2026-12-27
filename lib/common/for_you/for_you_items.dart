/// A title of "For you" as Explore shows one of TMDB's (batch 2, part E).
library;

import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:skystream/common/browse/browse_item.dart';

BrowseItem forYouBrowseItemOf(ForYouTitle title) => BrowseItem(
  title: title.name,
  target: TmdbTitle(title.kind, title.id, name: title.name),
  posterUrl: title.posterUrl,
  type: switch (title.kind) {
    TmdbKind.movie => MultimediaContentType.movie,
    TmdbKind.tv => MultimediaContentType.series,
  },
  year: title.year,
);
