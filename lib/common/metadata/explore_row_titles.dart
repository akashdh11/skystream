/// The titles of Explore's rows in the app's language (plan 3F, Rulings 3F-2,
/// 3F-17 and 3F-20): a row's own, and its View all page's when the grid's
/// target names none (Ruling 3F-4).
library;

import 'package:sky_data/sky_data.dart' show AniListSection, TmdbList;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The title of the TMDB row that shows [list], in [l10n]'s words (Ruling
/// 3F-17): v2's, with the one v2 wrote as a literal, "Trending TV Shows",
/// made a key, and "Airing Today" for v2's "Last videos TV Shows" (EF§1.1;
/// Ruling 3F-20).
///
/// The day's trending, [TmdbList.trendingAll], is the hero's list and no
/// row. A link can still name it as a grid, so it has a title too: the words
/// of Anime's trending row, "Trending right now", which say what it holds.
///
/// While a filter or a language narrows Movies & Shows ([narrowed], as
/// `exploreIsNarrowed` reads it), the list of the series airing today holds
/// the newest that match, and not today's episodes: so it is "New TV Shows"
/// then, the title of the row that is gone (plan 3S, decision 18).
String exploreTmdbRowTitleOf(
  TmdbList list,
  AppLocalizations l10n, {
  bool narrowed = false,
}) => switch (list) {
  TmdbList.popularMovies => l10n.popularMovies,
  TmdbList.trendingTv => l10n.exploreTrendingTvShows,
  TmdbList.popularTv => l10n.popularTVShows,
  TmdbList.nowPlayingMovies => l10n.newMovies,
  TmdbList.onTheAirTv => l10n.newTVShows,
  TmdbList.topRatedMovies => l10n.featuredMovies,
  TmdbList.topRatedTv => l10n.featuredTVShows,
  TmdbList.airingTodayTv when narrowed => l10n.newTVShows,
  TmdbList.airingTodayTv => l10n.exploreAiringToday,
  TmdbList.trendingAll => l10n.exploreAnimeTrending,
};

/// The title of the Anime row that shows [section], in [l10n]'s words
/// (Ruling 3F-17): the six v2 wrote as literals, four made keys and two
/// read from the keys that say them (EF§1.1; Ruling 3F-20).
String exploreAnimeRowTitleOf(AniListSection section, AppLocalizations l10n) =>
    switch (section) {
      AniListSection.trending => l10n.exploreAnimeTrending,
      AniListSection.airedRecently => l10n.exploreAnimeAiredRecently,
      AniListSection.topSeason => l10n.exploreAnimeTopSeason,
      AniListSection.bestLastSeason => l10n.exploreAnimeBestLastSeason,
      AniListSection.movies => l10n.movies,
      AniListSection.comingSoon => l10n.comingSoon,
    };
