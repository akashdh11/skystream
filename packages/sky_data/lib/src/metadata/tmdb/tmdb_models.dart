import 'dart:math' as math;

import 'package:collection/collection.dart' show ListEquality, MapEquality;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig, TmdbKind;

/// The last page TMDB serves of a list, a discover or a search. It refuses a
/// page past it, with `status_code` 22, whatever `total_pages` says, so
/// [TmdbPage.hasMore] stops there (plan 3A, Ruling 3A-15; M17).
const int kTmdbMaxPage = 500;

/// Where TMDB's client asks, and where its art is (Ruling 3A-12): TMDB's own
/// by default, a stand-in's in a test or a device suite.
@immutable
final class TmdbEndpoints {
  const TmdbEndpoints({
    this.api = TmdbConfig.baseUrl,
    this.images = TmdbConfig.imageRoot,
  });

  /// The API's root, with no trailing slash: a request is `'$api<path>'`.
  final String api;

  /// The art's root, with no trailing slash: an art address is
  /// `'$images/<size><path>'`.
  final String images;

  @override
  bool operator ==(Object other) =>
      other is TmdbEndpoints && other.api == api && other.images == images;

  @override
  int get hashCode => Object.hash(api, images);
}

/// How long drift keeps each stored call's answer fresh (Ruling 3A-14). Past
/// it, a stale answer still stands in for a failed request for the store's 7
/// days. A search and a suggestion are never stored, so have none.
///
/// The defaults are the ruling's; a device suite shortens them.
@immutable
final class TmdbCacheTimes {
  const TmdbCacheTimes({
    this.list = const Duration(hours: 3),
    this.genres = const Duration(days: 7),
    this.details = const Duration(hours: 24),
    this.season = const Duration(hours: 12),
    this.find = const Duration(days: 7),
    this.related = const Duration(days: 7),
  });

  /// A list, discover included.
  final Duration list;

  /// A kind's genres.
  final Duration genres;

  /// A title's details, and each of its page and its videos (plan 4D).
  final Duration details;

  /// A season's episodes.
  final Duration season;

  /// A title found by its IMDb id.
  final Duration find;

  /// What TMDB recommends after a title.
  final Duration related;

  @override
  bool operator ==(Object other) =>
      other is TmdbCacheTimes &&
      other.list == list &&
      other.genres == genres &&
      other.details == details &&
      other.season == season &&
      other.find == find &&
      other.related == related;

  @override
  int get hashCode => Object.hash(list, genres, details, season, find, related);
}

/// One page of a list, a discover or a search, as TMDB counts its pages: the
/// items read from it, its number, and how many pages and results there are.
@immutable
final class TmdbPage<T> {
  /// A page. [items] is held as it is given: the client gives an unmodifiable
  /// list.
  const TmdbPage({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.totalResults,
  });

  final List<T> items;

  /// The page's number, from 1.
  final int page;

  final int totalPages;
  final int totalResults;

  /// Whether a next page can be asked: while [page] is before [totalPages],
  /// and never past page [kTmdbMaxPage], which TMDB refuses.
  bool get hasMore => page < math.min(totalPages, kTmdbMaxPage);

  @override
  bool operator ==(Object other) =>
      other is TmdbPage<T> &&
      other.page == page &&
      other.totalPages == totalPages &&
      other.totalResults == totalResults &&
      ListEquality<T>().equals(other.items, items);

  @override
  int get hashCode => Object.hash(
    page,
    totalPages,
    totalResults,
    ListEquality<T>().hash(items),
  );

  @override
  String toString() =>
      'TmdbPage(page $page of $totalPages, ${items.length} items)';
}

/// A film or a series as a list, a discover or a search gives it (Ruling
/// 3A-18).
///
/// Each art address is composed on the endpoints' images, at its kind's size,
/// and is null when TMDB gives no path. There is no overview: the hero's is
/// gone (R-SRCH-03).
@immutable
final class TmdbListItem {
  const TmdbListItem({
    required this.kind,
    required this.id,
    required this.title,
    this.posterUrl,
    this.backdropUrl,
    this.releaseDate,
    this.voteAverage,
    this.originalLanguage,
    this.originalTitle,
  });

  final TmdbKind kind;
  final int id;

  /// A film's `title`, or a series' `name`.
  final String title;

  /// The title in [originalLanguage], or null where it is [title].
  final String? originalTitle;

  /// The poster at `w500`.
  final String? posterUrl;

  /// The backdrop at `w1280`.
  final String? backdropUrl;

  /// A film's release, or a series' first air date, at UTC midnight.
  final DateTime? releaseDate;

  final double? voteAverage;

  /// The ISO 639-1 code of the title's own language, such as `kn`.
  final String? originalLanguage;

  /// The year of [releaseDate], or null without one.
  int? get year => releaseDate?.year;

  @override
  bool operator ==(Object other) =>
      other is TmdbListItem &&
      other.kind == kind &&
      other.id == id &&
      other.title == title &&
      other.posterUrl == posterUrl &&
      other.backdropUrl == backdropUrl &&
      other.releaseDate == releaseDate &&
      other.voteAverage == voteAverage &&
      other.originalLanguage == originalLanguage &&
      other.originalTitle == originalTitle;

  @override
  int get hashCode => Object.hash(
    kind,
    id,
    title,
    posterUrl,
    backdropUrl,
    releaseDate,
    voteAverage,
    originalLanguage,
    originalTitle,
  );

  @override
  String toString() => 'TmdbListItem(${kind.name} $id: $title)';
}

/// A genre of films or of series, as `/genre/<kind>/list` gives it. The name
/// is in the language asked.
@immutable
final class TmdbGenreItem {
  const TmdbGenreItem(this.id, this.name);

  final int id;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is TmdbGenreItem && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'TmdbGenreItem($id: $name)';
}

/// A film's or a series' details, as `/movie/<id>` or `/tv/<id>` gives them
/// with its IMDb id and images appended (Rulings 3A-17, 3A-18): one shape for
/// 3K's title page, 3H's posters and 3F's hero.
///
/// Each art address is composed on the endpoints' images, at its kind's size,
/// and is null when TMDB gives no path.
@immutable
final class TmdbTitleDetails {
  /// Details. [genres] and [seasons] are held as they are given: the client
  /// gives unmodifiable lists.
  const TmdbTitleDetails({
    required this.kind,
    required this.id,
    required this.title,
    this.overview,
    this.tagline,
    this.posterUrl,
    this.backdropUrl,
    this.logoUrl,
    this.genres = const [],
    this.releaseDate,
    this.voteAverage,
    this.imdbId,
    this.seasons = const [],
    this.isAdult = false,
  });

  final TmdbKind kind;

  /// Whether TMDB says that it is for adults. No list or search of ours brings such
  /// a title, but an address or another service's list can.
  final bool isAdult;

  /// The id asked for.
  final int id;

  /// A film's `title`, or a series' `name`.
  final String title;

  final String? overview;

  /// Its one line, in the language asked.
  final String? tagline;

  /// The poster at `w500`.
  final String? posterUrl;

  /// The backdrop at `w1280`.
  final String? backdropUrl;

  /// The logo `bestTmdbLogo` picks for the language the images were asked in,
  /// at `w500`.
  final String? logoUrl;

  /// The genres' names, in the language asked, in TMDB's order.
  final List<String> genres;

  /// A film's release, or a series' first air date, at UTC midnight.
  final DateTime? releaseDate;

  final double? voteAverage;

  /// The IMDb id, such as `tt0000001`.
  final String? imdbId;

  /// A series' seasons, as its details list them. A film has none.
  final List<TmdbSeasonSummary> seasons;

  /// The year of [releaseDate], or null without one.
  int? get year => releaseDate?.year;

  @override
  bool operator ==(Object other) =>
      other is TmdbTitleDetails &&
      other.kind == kind &&
      other.id == id &&
      other.title == title &&
      other.overview == overview &&
      other.tagline == tagline &&
      other.posterUrl == posterUrl &&
      other.backdropUrl == backdropUrl &&
      other.logoUrl == logoUrl &&
      const ListEquality<String>().equals(other.genres, genres) &&
      other.releaseDate == releaseDate &&
      other.voteAverage == voteAverage &&
      other.imdbId == imdbId &&
      const ListEquality<TmdbSeasonSummary>().equals(other.seasons, seasons) &&
      other.isAdult == isAdult;

  @override
  int get hashCode => Object.hash(
    kind,
    id,
    title,
    overview,
    tagline,
    posterUrl,
    backdropUrl,
    logoUrl,
    const ListEquality<String>().hash(genres),
    releaseDate,
    voteAverage,
    imdbId,
    const ListEquality<TmdbSeasonSummary>().hash(seasons),
    isAdult,
  );

  @override
  String toString() => 'TmdbTitleDetails(${kind.name} $id: $title)';
}

/// All a title page shows of a film or a series: its [details], and what TMDB
/// says beside them in the one answer a page asks for (plan 4D, 4D-R2 to
/// 4D-R4).
///
/// A field is null, and a list or [certificates] empty, where TMDB says
/// nothing. It often says so by a value: an empty text, and a 0 for money, for
/// a length or for a score. [details] are read as `TmdbClient.details` reads
/// them, so they keep a score of 0; [rating] gives none for it.
@immutable
final class TmdbTitlePage {
  /// A page. The lists and [certificates] are held as they are given: the
  /// client gives unmodifiable ones.
  const TmdbTitlePage({
    required this.details,
    this.status,
    this.originalTitle,
    this.originalLanguage,
    this.countries = const [],
    this.runtimeMinutes,
    this.budget,
    this.revenue,
    this.lastAirDate,
    this.nextEpisode,
    this.certificates = const {},
    this.cast = const [],
    this.directors = const [],
    this.writers = const [],
    this.creators = const [],
    this.companies = const [],
    this.videos = const [],
    this.recommendations = const [],
  });

  /// The title's details, in the language the page was asked in. A text TMDB
  /// has no translation of is null there, and the title is then the original
  /// one, not the English.
  final TmdbTitleDetails details;

  /// TMDB's word for where the title stands, such as `Released` or `Returning
  /// Series`: in English, whatever language was asked.
  final String? status;

  /// The title in [originalLanguage]: often the same as [details]' title.
  final String? originalTitle;

  /// The ISO 639-1 code of the title's own language, such as `kn`.
  final String? originalLanguage;

  /// Where the title is from, by ISO 3166-1 codes such as `IN`, each once, in
  /// TMDB's order: its countries of origin, else those that produced it.
  final List<String> countries;

  /// A film's length, or an episode's: the first length TMDB gives a series,
  /// else its last aired episode's, since many series have none of their own.
  final int? runtimeMinutes;

  /// What a film cost and what it took, in US dollars. A series has neither.
  final int? budget;
  final int? revenue;

  /// The day a series' last episode so far aired, at UTC midnight.
  final DateTime? lastAirDate;

  /// A series' next episode to air. Null too when TMDB names one without its
  /// season's number or its own; any other field of it may be missing.
  final TmdbEpisode? nextEpisode;

  /// The certificate in each country that has one, such as `PG-13` under
  /// `US`, by ISO 3166-1 code. A film's is the one it had in cinemas, where it
  /// had one there.
  final Map<String, String> certificates;

  /// The first people of the cast, at most 30, in TMDB's order.
  final List<TmdbCastMember> cast;

  /// Who directed a film, by name, each once.
  final List<String> directors;

  /// Who wrote a film, by name, each once: its screenplay first, then the
  /// writers TMDB doesn't tell apart, then the story.
  final List<String> writers;

  /// Who created a series, by name.
  final List<String> creators;

  /// The companies that produced the title, in TMDB's order.
  final List<TmdbCompany> companies;

  /// The title's videos on YouTube, each once: official trailers first, then
  /// other trailers, then teasers, then the rest.
  final List<TmdbVideo> videos;

  /// What TMDB says people who liked the title like too, its first page, in its
  /// order: films and series, none of them for adults.
  final List<TmdbListItem> recommendations;

  /// The title's score, or null for TMDB's 0, which is no vote yet and not a
  /// bad score.
  double? get rating => switch (details.voteAverage) {
    final double score when score > 0 => score,
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is TmdbTitlePage &&
      other.details == details &&
      other.status == status &&
      other.originalTitle == originalTitle &&
      other.originalLanguage == originalLanguage &&
      const ListEquality<String>().equals(other.countries, countries) &&
      other.runtimeMinutes == runtimeMinutes &&
      other.budget == budget &&
      other.revenue == revenue &&
      other.lastAirDate == lastAirDate &&
      other.nextEpisode == nextEpisode &&
      const MapEquality<String, String>().equals(
        other.certificates,
        certificates,
      ) &&
      const ListEquality<TmdbCastMember>().equals(other.cast, cast) &&
      const ListEquality<String>().equals(other.directors, directors) &&
      const ListEquality<String>().equals(other.writers, writers) &&
      const ListEquality<String>().equals(other.creators, creators) &&
      const ListEquality<TmdbCompany>().equals(other.companies, companies) &&
      const ListEquality<TmdbVideo>().equals(other.videos, videos) &&
      const ListEquality<TmdbListItem>().equals(
        other.recommendations,
        recommendations,
      );

  @override
  int get hashCode => Object.hash(
    details,
    status,
    originalTitle,
    originalLanguage,
    const ListEquality<String>().hash(countries),
    runtimeMinutes,
    budget,
    revenue,
    lastAirDate,
    nextEpisode,
    const MapEquality<String, String>().hash(certificates),
    const ListEquality<TmdbCastMember>().hash(cast),
    const ListEquality<String>().hash(directors),
    const ListEquality<String>().hash(writers),
    const ListEquality<String>().hash(creators),
    const ListEquality<TmdbCompany>().hash(companies),
    const ListEquality<TmdbVideo>().hash(videos),
    const ListEquality<TmdbListItem>().hash(recommendations),
  );

  @override
  String toString() =>
      'TmdbTitlePage(${details.kind.name} ${details.id}: ${details.title})';
}

/// Someone in a title's cast, as a page gives them.
@immutable
final class TmdbCastMember {
  const TmdbCastMember({required this.name, this.part, this.photoUrl});

  final String name;

  /// Who they play. In a series, where a person can have several roles, the
  /// one with the most episodes.
  final String? part;

  /// The photo at `w185`.
  final String? photoUrl;

  @override
  bool operator ==(Object other) =>
      other is TmdbCastMember &&
      other.name == name &&
      other.part == part &&
      other.photoUrl == photoUrl;

  @override
  int get hashCode => Object.hash(name, part, photoUrl);

  @override
  String toString() =>
      'TmdbCastMember($name${part == null ? '' : ' as $part'})';
}

/// A company that produced a title, as a page gives it.
@immutable
final class TmdbCompany {
  const TmdbCompany({required this.name, this.logoUrl});

  final String name;

  /// The logo at `w185`.
  final String? logoUrl;

  @override
  bool operator ==(Object other) =>
      other is TmdbCompany && other.name == name && other.logoUrl == logoUrl;

  @override
  int get hashCode => Object.hash(name, logoUrl);

  @override
  String toString() => 'TmdbCompany($name)';
}

/// A video of a title on YouTube: a trailer, a teaser or a clip.
@immutable
final class TmdbVideo {
  const TmdbVideo({
    required this.key,
    this.name,
    this.type,
    this.official = false,
    this.language,
  });

  /// YouTube's id of the video.
  final String key;

  /// The video's own title, as whoever added it wrote it.
  final String? name;

  /// TMDB's word for what it is, in English, such as `Trailer` or `Teaser`.
  final String? type;

  /// Whether TMDB marks it as an official one.
  final bool official;

  /// The ISO 639-1 code of the video's language.
  final String? language;

  @override
  bool operator ==(Object other) =>
      other is TmdbVideo &&
      other.key == key &&
      other.name == name &&
      other.type == type &&
      other.official == official &&
      other.language == language;

  @override
  int get hashCode => Object.hash(key, name, type, official, language);

  @override
  String toString() => 'TmdbVideo($key${type == null ? '' : ': $type'})';
}

/// A season as a series' details list it (Ruling 3A-18).
@immutable
final class TmdbSeasonSummary {
  const TmdbSeasonSummary({
    required this.number,
    this.name,
    this.episodeCount,
    this.posterUrl,
    this.airDate,
  });

  /// The season's number: 0 for the specials, then 1 on.
  final int number;

  final String? name;

  /// How many episodes it has.
  final int? episodeCount;

  /// The season's poster at `w500`.
  final String? posterUrl;

  /// When it first aired, at UTC midnight.
  final DateTime? airDate;

  @override
  bool operator ==(Object other) =>
      other is TmdbSeasonSummary &&
      other.number == number &&
      other.name == name &&
      other.episodeCount == episodeCount &&
      other.posterUrl == posterUrl &&
      other.airDate == airDate;

  @override
  int get hashCode =>
      Object.hash(number, name, episodeCount, posterUrl, airDate);

  @override
  String toString() =>
      'TmdbSeasonSummary(season $number${name == null ? '' : ': $name'})';
}

/// A season of a series, with its episodes, as `/tv/<id>/season/<n>` gives
/// it (Rulings 3A-17, 3A-18).
@immutable
final class TmdbSeasonDetails {
  /// A season. [episodes] is held as it is given: the client gives an
  /// unmodifiable list.
  const TmdbSeasonDetails({
    required this.tvId,
    required this.number,
    this.name,
    this.overview,
    this.posterUrl,
    this.airDate,
    this.episodes = const [],
  });

  /// The series' id, as asked.
  final int tvId;

  /// The season's number, as asked.
  final int number;

  final String? name;
  final String? overview;

  /// The season's poster at `w500`.
  final String? posterUrl;

  /// When it first aired, at UTC midnight.
  final DateTime? airDate;

  /// Its episodes, in TMDB's order. One without a number is left out.
  final List<TmdbEpisode> episodes;

  @override
  bool operator ==(Object other) =>
      other is TmdbSeasonDetails &&
      other.tvId == tvId &&
      other.number == number &&
      other.name == name &&
      other.overview == overview &&
      other.posterUrl == posterUrl &&
      other.airDate == airDate &&
      const ListEquality<TmdbEpisode>().equals(other.episodes, episodes);

  @override
  int get hashCode => Object.hash(
    tvId,
    number,
    name,
    overview,
    posterUrl,
    airDate,
    const ListEquality<TmdbEpisode>().hash(episodes),
  );

  @override
  String toString() =>
      'TmdbSeasonDetails(tv $tvId season $number'
      '${name == null ? '' : ': $name'})';
}

/// An episode, as a season gives it (Ruling 3A-18), or as a series' page gives
/// the next one to air.
@immutable
final class TmdbEpisode {
  const TmdbEpisode({
    required this.season,
    required this.number,
    this.name,
    this.overview,
    this.stillUrl,
    this.airDate,
    this.rating,
    this.votes = 0,
    this.runtimeMinutes,
  });

  /// Its season's number: its own `season_number`, else the season asked.
  final int season;

  /// Its number in its season.
  final int number;

  /// Its name. In a language TMDB has none in, TMDB numbers it instead, such
  /// as `Episodio 5`, and nothing in the answer says so.
  final String? name;
  final String? overview;

  /// The still at `w300`.
  final String? stillUrl;

  /// When it first aired, or will, at UTC midnight.
  final DateTime? airDate;

  /// Its score, or null for TMDB's 0, which is no vote yet.
  final double? rating;

  /// How many people [rating] is of. A score of two or three says nothing yet.
  final int votes;

  /// Its length, or null for TMDB's 0.
  final int? runtimeMinutes;

  @override
  bool operator ==(Object other) =>
      other is TmdbEpisode &&
      other.season == season &&
      other.number == number &&
      other.name == name &&
      other.overview == overview &&
      other.stillUrl == stillUrl &&
      other.airDate == airDate &&
      other.rating == rating &&
      other.votes == votes &&
      other.runtimeMinutes == runtimeMinutes;

  @override
  int get hashCode => Object.hash(
    season,
    number,
    name,
    overview,
    stillUrl,
    airDate,
    rating,
    votes,
    runtimeMinutes,
  );

  @override
  String toString() =>
      'TmdbEpisode(s${season}e$number${name == null ? '' : ': $name'})';
}

/// A title by its kind and id, as `/find` gives one for an IMDb id (Ruling
/// 3A-17).
@immutable
final class TmdbRef {
  const TmdbRef(this.kind, this.id);

  final TmdbKind kind;
  final int id;

  @override
  bool operator ==(Object other) =>
      other is TmdbRef && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => 'TmdbRef(${kind.name} $id)';
}
