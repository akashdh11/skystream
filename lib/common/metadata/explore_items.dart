/// Explore's titles as [BrowseItem]s (plan 3F, Rulings 3F-2, 3F-9 and
/// 3F-20): a TMDB list's items and AniList's media as Explore's rows and the
/// two grid kinds' sources both show them, and the words of a TMDB card's
/// hover line.
library;

import 'package:sky_core/sky_core.dart'
    show AniListTitle, MultimediaContentType, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show AniListMedia, AniListTitleLanguage, TmdbListItem;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// [item], a film or a series a TMDB list gives, as a browse item (Ruling
/// 3F-9): its title, a [TmdbTitle] of its kind and id named by it, its
/// poster and backdrop, a film's or a series' type, the year of its release
/// or first airing, and its vote average while it is above 0, since TMDB
/// gives 0 to a title nobody rated.
///
/// Its art is TMDB's, fetched with no headers.
BrowseItem tmdbBrowseItemOf(TmdbListItem item) => BrowseItem(
  title: item.title,
  target: TmdbTitle(item.kind, item.id, name: item.title),
  posterUrl: item.posterUrl,
  backdropUrl: item.backdropUrl,
  type: switch (item.kind) {
    TmdbKind.movie => MultimediaContentType.movie,
    TmdbKind.tv => MultimediaContentType.series,
  },
  year: item.year,
  score: switch (item.voteAverage) {
    final score? when score > 0 => score,
    _ => null,
  },
);

/// [media], an anime AniList gives, as a browse item in the title language
/// [language] (Ruling 3F-9): its title in that language, else in the next by
/// v2's order ([AniListMedia.title]), an [AniListTitle] of its id named by
/// that title, its cover and banner, a film's type when its format is a
/// film's and anime's otherwise, the year of its season, else of its start,
/// and its average score ÷ 10, out of 10 as TMDB's is.
///
/// A title not yet released has no year (SRCH-27): AniList's is a plan, not
/// a date. Its art is AniList's, fetched with no headers.
BrowseItem aniListBrowseItemOf(
  AniListMedia media,
  AniListTitleLanguage language,
) {
  final title = media.title(language);
  final score = media.averageScore;
  return BrowseItem(
    title: title,
    target: AniListTitle(media.id, name: title),
    posterUrl: media.coverUrl,
    backdropUrl: media.bannerUrl,
    type: media.isMovie
        ? MultimediaContentType.movie
        : MultimediaContentType.anime,
    year: media.status == _notYetReleased
        ? null
        : media.seasonYear ?? media.startYear,
    score: score == null ? null : score / 10,
  );
}

/// AniList's status for a title not yet released.
const String _notYetReleased = 'NOT_YET_RELEASED';

/// The word for [type] in [l10n]'s language (Ruling 3F-20): `movie`,
/// `series` or `anime`, and none for any other, a livestream's among them.
String? exploreTypeWordOf(MultimediaContentType? type, AppLocalizations l10n) =>
    switch (type) {
      MultimediaContentType.movie => l10n.movie,
      MultimediaContentType.series => l10n.series,
      MultimediaContentType.anime => l10n.anime,
      MultimediaContentType.livestream ||
      MultimediaContentType.other ||
      null => null,
    };

/// The hover line of [item]'s card in a TMDB row on a desktop (Ruling
/// 3F-20; SRCH-28): its type's word ([exploreTypeWordOf]), its year, and its
/// score with one decimal as `exploreRated`, joined by " · ", as "Series ·
/// 2025 · ★ 7.4". A part that is null or 0 is left out, and with no part
/// there is no line.
///
/// The year is written as it is, never grouped, as Search's caption writes
/// it.
String? exploreHoverLineOf(BrowseItem item, AppLocalizations l10n) {
  final year = item.year;
  final score = item.score;
  final parts = [
    ?exploreTypeWordOf(item.type, l10n),
    if (year != null && year != 0) '$year',
    if (score != null && score != 0)
      l10n.exploreRated(score.toStringAsFixed(1)),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
