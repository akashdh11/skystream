/// AniList's seasons, as the client asks them: the calendar's quarters (plan
/// 3A, Ruling 3A-21, upheld by Ruling 3A-34; E6).
///
/// Anime seasons start in January, April, July and October, so in each
/// quarter's last month its season is the one airing and being scored. That
/// is why winter is January to March here, though AniList's schema describes
/// winter as December to February.
enum AniListSeason {
  /// January to March.
  winter('WINTER'),

  /// April to June.
  spring('SPRING'),

  /// July to September.
  summer('SUMMER'),

  /// October to December.
  fall('FALL');

  const AniListSeason(this.graphQl);

  /// The season as AniList's `MediaSeason` names it: its name in upper case.
  final String graphQl;
}

/// The season [date] falls in, and its year: January to March is winter, April
/// to June spring, July to September summer and October to December fall, of
/// the date's own year.
///
/// The date is read by its own fields, as it is given: the client gives
/// `clock.now()`, in local time, at each call, so a session that crosses a
/// quarter asks the new one.
(AniListSeason, int) aniListSeasonOf(DateTime date) =>
    (AniListSeason.values[(date.month - 1) ~/ 3], date.year);

/// The quarter before [season] of [year]: winter's is fall of the year before,
/// and every other's the season before it in the same year.
(AniListSeason, int) aniListSeasonBefore(AniListSeason season, int year) =>
    season == AniListSeason.winter
    ? (AniListSeason.fall, year - 1)
    : (AniListSeason.values[season.index - 1], year);
