/// What is known of a title beyond its item (plan 4D, 4D-R4): [TitleFacts], and
/// how TMDB, AniList and a Stremio add-on each fill it.
library;

import 'package:collection/collection.dart' show DeepCollectionEquality;
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show AniListDetails, TmdbListItem, TmdbTitlePage, TmdbVideo;
import 'package:sky_extensions/sky_extensions.dart' show StremioMeta;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show tmdbSeasonsListed;

/// What a title's page can say beyond what its item has a field for.
///
/// Null, or an empty list, means that nobody said: the page then draws nothing,
/// and never a word for "unknown". A provider's title has no facts at all.
@immutable
final class TitleFacts {
  const TitleFacts({
    required this.source,
    this.tagline,
    this.status,
    this.releaseDate,
    this.lastAirDate,
    this.releaseText,
    this.originalTitle,
    this.originalLanguage,
    this.countries = const [],
    this.budget,
    this.revenue,
    this.directors = const [],
    this.writers = const [],
    this.creators = const [],
    this.companies = const [],
    this.awards,
    this.trailers = const [],
    this.seasons = const [],
    this.entry,
    this.opensAt,
    this.similar = const [],
  });

  /// Who described the title.
  final FactsSource source;

  /// Its one line, in the app's language, else in English.
  final String? tagline;

  /// TMDB's or AniList's own word for where it stands, such as `Returning
  /// Series` or `RELEASING`: a word to translate, never to show. The item's
  /// `status` is the same in CloudStream's four.
  final String? status;

  /// The day it came out, at UTC midnight.
  final DateTime? releaseDate;

  /// The day of a series' last episode, at UTC midnight.
  final DateTime? lastAirDate;

  /// When it ran, as an add-on writes it, such as `2024–2025`.
  final String? releaseText;

  /// Its title where it was made.
  final String? originalTitle;

  /// Its language's ISO 639-1 code.
  final String? originalLanguage;

  /// Where it was made: codes such as `US` from TMDB and AniList, names from an
  /// add-on.
  final List<String> countries;

  /// In US dollars.
  final int? budget;

  /// In US dollars.
  final int? revenue;

  final List<String> directors;
  final List<String> writers;

  /// Who created a series.
  final List<String> creators;

  /// Who produced it: AniList's are its studios.
  final List<CompanyFacts> companies;

  /// An add-on's line, such as `Won 2 Oscars`.
  final String? awards;

  /// Its videos on YouTube, in the order they are to be shown. TMDB's in
  /// another language than English may hold no trailer: `titleTrailersProvider`
  /// has them once the English ones have come.
  final List<TitleTrailer> trailers;

  /// The seasons of a TMDB series that its page lists, in that order: the
  /// Specials, season 0, last.
  final List<SeasonFacts> seasons;

  /// An anime's own names. A linked one's differ from its item's title, which
  /// is TMDB's name for the whole show.
  final AnimeNames? entry;

  /// The season an anime's entry stands for (4D-R12), or null when no rule
  /// says: its page then opens at the first.
  final int? opensAt;

  /// What people who liked it like too, as TMDB has it: never the title itself.
  final List<TmdbListItem> similar;

  List<Object?> get _fields => [
    source,
    tagline,
    status,
    releaseDate,
    lastAirDate,
    releaseText,
    originalTitle,
    originalLanguage,
    countries,
    budget,
    revenue,
    directors,
    writers,
    creators,
    companies,
    awards,
    trailers,
    seasons,
    entry,
    opensAt,
    similar,
  ];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TitleFacts &&
          const DeepCollectionEquality().equals(_fields, other._fields);

  @override
  int get hashCode => const DeepCollectionEquality().hash(_fields);

  @override
  String toString() => 'TitleFacts($source)';
}

/// Who described a title. The item's score is theirs, except for an add-on's,
/// which is IMDb's (DET-14).
@immutable
sealed class FactsSource {
  const FactsSource();
}

final class TmdbSource extends FactsSource {
  const TmdbSource();

  @override
  bool operator ==(Object other) => other is TmdbSource;

  @override
  int get hashCode => (TmdbSource).hashCode;

  @override
  String toString() => 'TMDB';
}

final class AniListSource extends FactsSource {
  const AniListSource();

  @override
  bool operator ==(Object other) => other is AniListSource;

  @override
  int get hashCode => (AniListSource).hashCode;

  @override
  String toString() => 'AniList';
}

/// A Stremio add-on, by the [name] it gives itself.
final class AddonSource extends FactsSource {
  const AddonSource(this.name);

  final String name;

  @override
  bool operator ==(Object other) => other is AddonSource && other.name == name;

  @override
  int get hashCode => Object.hash(AddonSource, name);

  /// Without the name, which an add-on is free to make an address.
  @override
  String toString() => 'an add-on';
}

/// A company that produced a title.
@immutable
final class CompanyFacts {
  const CompanyFacts(this.name, {this.logoUrl});

  final String name;
  final String? logoUrl;

  @override
  bool operator ==(Object other) =>
      other is CompanyFacts && other.name == name && other.logoUrl == logoUrl;

  @override
  int get hashCode => Object.hash(name, logoUrl);

  @override
  String toString() => 'CompanyFacts($name)';
}

enum TrailerKind {
  trailer,
  teaser,

  /// A clip, a featurette or anything else.
  other,
}

/// A title's video on YouTube.
@immutable
final class TitleTrailer {
  const TitleTrailer(
    this.key, {
    this.name,
    this.kind = TrailerKind.trailer,
    this.official = false,
  });

  /// YouTube's id of it.
  final String key;
  final String? name;
  final TrailerKind kind;

  /// Whether TMDB says that whoever made the title published it.
  final bool official;

  @override
  bool operator ==(Object other) =>
      other is TitleTrailer &&
      other.key == key &&
      other.name == name &&
      other.kind == kind &&
      other.official == official;

  @override
  int get hashCode => Object.hash(key, name, kind, official);

  @override
  String toString() => 'TitleTrailer($key, ${kind.name})';
}

/// A season as a series' details list it, before its episodes are asked for.
@immutable
final class SeasonFacts {
  const SeasonFacts(
    this.number, {
    this.name,
    this.posterUrl,
    this.episodeCount,
    this.airDate,
  });

  /// 0 for the Specials.
  final int number;

  /// In the app's language, else in English.
  final String? name;
  final String? posterUrl;
  final int? episodeCount;

  /// The day it began, at UTC midnight.
  final DateTime? airDate;

  @override
  bool operator ==(Object other) =>
      other is SeasonFacts &&
      other.number == number &&
      other.name == name &&
      other.posterUrl == posterUrl &&
      other.episodeCount == episodeCount &&
      other.airDate == airDate;

  @override
  int get hashCode =>
      Object.hash(number, name, posterUrl, episodeCount, airDate);

  @override
  String toString() => 'SeasonFacts($number)';
}

/// An anime's names as AniList has them.
@immutable
final class AnimeNames {
  const AnimeNames({this.english, this.romaji, this.native});

  final String? english;
  final String? romaji;

  /// In its own script.
  final String? native;

  @override
  bool operator ==(Object other) =>
      other is AnimeNames &&
      other.english == english &&
      other.romaji == romaji &&
      other.native == native;

  @override
  int get hashCode => Object.hash(english, romaji, native);

  @override
  String toString() => 'AnimeNames(${english ?? romaji ?? native})';
}

/// What TMDB's [page] says beyond its item. [entry] and [opensAt] are those of
/// the anime it was opened as.
TitleFacts tmdbFactsOf(TmdbTitlePage page, {AnimeNames? entry, int? opensAt}) =>
    TitleFacts(
      source: const TmdbSource(),
      tagline: page.details.tagline,
      status: page.status,
      releaseDate: page.details.releaseDate,
      lastAirDate: page.lastAirDate,
      originalTitle: page.originalTitle,
      originalLanguage: page.originalLanguage,
      countries: page.countries,
      budget: page.budget,
      revenue: page.revenue,
      directors: page.directors,
      writers: page.writers,
      creators: page.creators,
      companies: List.unmodifiable([
        for (final company in page.companies)
          CompanyFacts(company.name, logoUrl: company.logoUrl),
      ]),
      trailers: tmdbTrailersOf(page.videos),
      seasons: List.unmodifiable([
        for (final season in tmdbSeasonsListed(page.details))
          SeasonFacts(
            season.number,
            name: season.name,
            posterUrl: season.posterUrl,
            episodeCount: season.episodeCount,
            airDate: season.airDate,
          ),
      ]),
      entry: entry,
      opensAt: opensAt,
      similar: List.unmodifiable([
        for (final other in page.recommendations)
          if (other.kind != page.details.kind || other.id != page.details.id)
            other,
      ]),
    );

/// TMDB's [videos], in its reader's order: official trailers, the other
/// trailers, teasers, the rest.
List<TitleTrailer> tmdbTrailersOf(List<TmdbVideo> videos) => List.unmodifiable([
  for (final video in videos)
    TitleTrailer(
      video.key,
      name: video.name,
      kind: _trailerKindOf(video.type),
      official: video.official,
    ),
]);

TrailerKind _trailerKindOf(String? type) => switch (type?.toLowerCase()) {
  'trailer' => TrailerKind.trailer,
  'teaser' => TrailerKind.teaser,
  _ => TrailerKind.other,
};

/// The names of AniList's [details].
AnimeNames animeNamesOf(AniListDetails details) => AnimeNames(
  english: details.titleEnglish,
  romaji: details.titleRomaji,
  native: details.titleNative,
);

/// What AniList's [details] say of an anime that isn't linked to TMDB.
TitleFacts aniListFactsOf(AniListDetails details) => TitleFacts(
  source: const AniListSource(),
  status: details.status,
  releaseDate: details.startDate,
  lastAirDate: details.isMovie ? null : details.endDate,
  originalTitle: details.titleNative,
  originalLanguage: details.originalLanguage,
  countries: List.unmodifiable([?details.country]),
  companies: List.unmodifiable([
    for (final studio in details.studios) CompanyFacts(studio),
  ]),
  trailers: List.unmodifiable([
    if (details.trailerKey case final key?) TitleTrailer(key),
  ]),
  entry: animeNamesOf(details),
);

/// What a Stremio [meta] says beyond its item, of the add-on named
/// [addonName].
TitleFacts stremioFactsOf(StremioMeta meta, {required String addonName}) =>
    TitleFacts(
      source: AddonSource(addonName),
      releaseText: _textOf(meta.releaseInfo),
      countries: List.unmodifiable([
        for (final country in (meta.country ?? '').split(','))
          ?_textOf(country),
      ]),
      directors: List.unmodifiable(meta.directors),
      writers: List.unmodifiable(meta.writers),
      companies: List.unmodifiable([
        for (final company in meta.productionCompanies)
          CompanyFacts(company.name, logoUrl: _logoOf(company.logoPath)),
      ]),
      awards: _textOf(meta.awards),
      trailers: List.unmodifiable([
        for (final trailer in meta.trailers)
          TitleTrailer(
            trailer.key,
            // The meta's reader names one without a name after its kind.
            name: trailer.name == 'Trailer' ? null : _textOf(trailer.name),
            kind: _trailerKindOf(trailer.type),
          ),
      ]),
    );

/// An add-on's [logo] as an address: its own, or TMDB's for a path there.
String? _logoOf(String? logo) => switch (_textOf(logo)) {
  final text? when text.startsWith('http') => text,
  final text? when text.startsWith('/') => '${TmdbConfig.imageRoot}/w185$text',
  _ => null,
};

/// [value] without the space around it, or null when nothing is left.
String? _textOf(String? value) {
  final text = value?.trim();
  return text == null || text.isEmpty ? null : text;
}
