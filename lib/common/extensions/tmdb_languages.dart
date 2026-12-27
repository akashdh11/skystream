/// TMDB's texts in the app's language, with English where it has none (plan
/// 4D, 4D-R2).
library;

import 'package:sky_data/sky_data.dart'
    show
        TmdbEpisode,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbTitlePage;

/// [own], a title's page in the app's language, with [english], the same
/// title's details in English, where it says nothing.
///
/// - The title is always the English one, as on every card and as the providers
///   know it. So are its poster and its backdrop, which the card showed a moment
///   ago.
/// - The text, the tagline, the genres and a season's name are [own]'s, each
///   by itself, else English.
/// - It is for adults where either says so.
/// - All else is [own]'s.
TmdbTitlePage tmdbPageWithEnglish(TmdbTitlePage own, TmdbTitleDetails english) {
  final said = own.details;
  final names = {
    for (final season in english.seasons) season.number: season.name,
  };
  return TmdbTitlePage(
    details: TmdbTitleDetails(
      kind: said.kind,
      id: said.id,
      title: english.title,
      overview: said.overview ?? english.overview,
      tagline: said.tagline ?? english.tagline,
      posterUrl: english.posterUrl ?? said.posterUrl,
      backdropUrl: english.backdropUrl ?? said.backdropUrl,
      logoUrl: said.logoUrl ?? english.logoUrl,
      genres: said.genres.isEmpty ? english.genres : said.genres,
      releaseDate: said.releaseDate ?? english.releaseDate,
      voteAverage: said.voteAverage ?? english.voteAverage,
      imdbId: said.imdbId ?? english.imdbId,
      isAdult: said.isAdult || english.isAdult,
      seasons: said.seasons.isEmpty
          ? english.seasons
          : List.unmodifiable([
              for (final season in said.seasons)
                TmdbSeasonSummary(
                  number: season.number,
                  name: season.name ?? names[season.number],
                  episodeCount: season.episodeCount,
                  posterUrl: season.posterUrl,
                  airDate: season.airDate,
                ),
            ]),
    ),
    status: own.status,
    originalTitle: own.originalTitle,
    originalLanguage: own.originalLanguage,
    countries: own.countries,
    runtimeMinutes: own.runtimeMinutes,
    budget: own.budget,
    revenue: own.revenue,
    lastAirDate: own.lastAirDate,
    nextEpisode: own.nextEpisode,
    certificates: own.certificates,
    cast: own.cast,
    directors: own.directors,
    writers: own.writers,
    creators: own.creators,
    companies: own.companies,
    videos: own.videos,
    recommendations: own.recommendations,
  );
}

/// [own], a season in the app's language, whose episodes take their names and
/// their texts from [english], the same season in English, where they have none.
///
/// A name that TMDB has only made of the number ([_numberedOf]) counts as none,
/// but only where English has a real one: "Episodio 5" is still better than
/// "Episode 5".
TmdbSeasonDetails tmdbSeasonWithEnglish(
  TmdbSeasonDetails own,
  TmdbSeasonDetails english,
) {
  if (own.episodes.isEmpty) return english;
  final numbered = _numberedOf(own.episodes);
  final numberedInEnglish = _numberedOf(english.episodes);
  final inEnglish = {
    for (final episode in english.episodes)
      (episode.season, episode.number): episode,
  };
  return TmdbSeasonDetails(
    tvId: own.tvId,
    number: own.number,
    name: own.name ?? english.name,
    overview: own.overview ?? english.overview,
    posterUrl: own.posterUrl,
    airDate: own.airDate,
    episodes: List.unmodifiable([
      for (final episode in own.episodes)
        switch (inEnglish[(episode.season, episode.number)]) {
          final known? => TmdbEpisode(
            season: episode.season,
            number: episode.number,
            name:
                episode.name == null ||
                    known.name != null &&
                        numbered.contains(episode) &&
                        !numberedInEnglish.contains(known)
                ? known.name
                : episode.name,
            overview: episode.overview ?? known.overview,
            stillUrl: episode.stillUrl ?? known.stillUrl,
            airDate: episode.airDate ?? known.airDate,
            rating: episode.rating ?? known.rating,
            votes: episode.rating == null ? known.votes : episode.votes,
            runtimeMinutes: episode.runtimeMinutes ?? known.runtimeMinutes,
          ),
          null => episode,
        },
    ]),
  );
}

/// Those of a season's [episodes] whose name is only their number in words,
/// such as "Episodio 5" or "第5話", which is what TMDB gives a name it doesn't
/// have, and nothing in its answer says so.
///
/// They are known by each other: with its own number taken out, such a name is
/// the same as another one's. So nothing can be told of a season's only one.
Set<TmdbEpisode> _numberedOf(List<TmdbEpisode> episodes) {
  final alike = <String, List<TmdbEpisode>>{};
  for (final episode in episodes) {
    final rest = _withoutNumber(episode.name, episode.number);
    if (rest != null) alike.putIfAbsent(rest, () => []).add(episode);
  }
  return Set.identity()..addAll([
    for (final same in alike.values)
      if (same.length > 1) ...same,
  ]);
}

/// [name] without [number], in any script's digits, or null when it isn't in
/// there.
String? _withoutNumber(String? name, int number) {
  if (name == null) return null;
  var found = false;
  final rest = name.replaceAllMapped(_digits, (match) {
    if (_valueOf(match[0]!) != number) return match[0]!;
    found = true;
    return '';
  });
  return found ? rest.replaceAll(_space, ' ').trim().toLowerCase() : null;
}

final RegExp _digits = RegExp(r'\p{Nd}+', unicode: true);
final RegExp _space = RegExp(r'\s+');

/// The number that [digits] write, or null for a script that isn't known here
/// and for one no episode has.
int? _valueOf(String digits) {
  var value = 0;
  for (final rune in digits.runes) {
    final digit = rune - _zeros.lastWhere((zero) => zero <= rune);
    if (digit > 9) return null;
    value = value * 10 + digit;
    if (value > 99999) return null;
  }
  return value;
}

/// The zeros of the scripts an app language or TMDB writes numbers in,
/// ascending: Latin, Arabic, Persian and Urdu, Devanagari, Bengali, Gurmukhi,
/// Gujarati, Odia, Tamil, Telugu, Kannada, Malayalam, Thai, Lao, Burmese,
/// Khmer, and Latin's wide ones.
const List<int> _zeros = [
  0x0030, 0x0660, 0x06F0, 0x0966, 0x09E6, 0x0A66, 0x0AE6, 0x0B66, 0x0BE6, //
  0x0C66, 0x0CE6, 0x0D66, 0x0E50, 0x0ED0, 0x1040, 0x17E0, 0xFF10,
];
