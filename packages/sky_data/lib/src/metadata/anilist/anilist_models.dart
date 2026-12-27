import 'dart:math' as math;

import 'package:collection/collection.dart' show ListEquality;
import 'package:meta/meta.dart';

import '../bounded_memo.dart' show listWeight, objectWeight, stringWeight;
import 'anilist_seasons.dart';
import 'plain_text.dart';

part 'anizip_episodes.dart';

/// How many titles a page of a section or a search asks for: `perPage` (plan
/// 3A, Ruling 3A-20).
const int kAniListPageSize = 20;

/// Explore's six Anime rows, by v2's keys (Ruling 3A-20; MF§1.2), which 3F's
/// `AniListSectionGrid.section` names. Each is one `Section` query, with the
/// variables `aniListSectionVariables` gives it.
enum AniListSection {
  /// Trending right now: by trend.
  trending,

  /// Aired recently: finished or releasing, by start date.
  airedRecently,

  /// Top of the season: this quarter's, by score.
  topSeason,

  /// Best of last season: the quarter before's, by score.
  bestLastSeason,

  /// Movies: by score.
  movies,

  /// Coming soon: not yet released, by popularity.
  comingSoon,
}

/// Where AniList's client asks (Ruling 3A-19): AniList's own GraphQL endpoint
/// and ani.zip's by default, a stand-in's in a test or a device suite.
@immutable
final class AniListEndpoints {
  const AniListEndpoints({
    this.graphQl = 'https://graphql.anilist.co',
    this.aniZip = 'https://api.ani.zip',
  });

  /// AniList's GraphQL endpoint: a query is a POST to it.
  final String graphQl;

  /// ani.zip's base, with no trailing slash: a title's mappings are at
  /// `'$aniZip/mappings'`.
  final String aniZip;

  @override
  bool operator ==(Object other) =>
      other is AniListEndpoints &&
      other.graphQl == graphQl &&
      other.aniZip == aniZip;

  @override
  int get hashCode => Object.hash(graphQl, aniZip);
}

/// What a section is filtered by, each filter off while null (Ruling 3A-20).
///
/// It has value equality over its three fields, since 3F keys its providers on
/// it.
@immutable
final class AniListFilters {
  const AniListFilters({this.genre, this.year, this.minScore});

  /// A genre by AniList's own name, such as `Action`: `genre`.
  final String? genre;

  /// A year of airing: `seasonYear`. A season section keeps its season, in
  /// this year.
  final int? year;

  /// The score, from 0 to 100, that a title's average must be above:
  /// `averageScore_greater`, sent as it is.
  final int? minScore;

  @override
  bool operator ==(Object other) =>
      other is AniListFilters &&
      other.genre == genre &&
      other.year == year &&
      other.minScore == minScore;

  @override
  int get hashCode => Object.hash(genre, year, minScore);
}

/// The language a title is shown in, each falling back as v2's did (Ruling
/// 3A-24; R3-40). 3F's `PrefKeys.exploreAnimeTitleLanguage` stores its `name`.
enum AniListTitleLanguage {
  /// English, else romaji, else native.
  english,

  /// Romaji, else English, else native.
  romaji,

  /// Native, else English, else romaji.
  native,
}

/// An anime as a section or a search lists it (Ruling 3A-24).
///
/// It has a title in at least one language: an item with none is skipped when
/// an answer is read. A field AniList gives of the wrong type is null.
@immutable
final class AniListMedia {
  /// A title. [genres] is held as it is given: a read gives an unmodifiable
  /// list.
  const AniListMedia({
    required this.id,
    this.titleEnglish,
    this.titleRomaji,
    this.titleNative,
    this.coverUrl,
    this.bannerUrl,
    this.format,
    this.status,
    this.season,
    this.seasonYear,
    this.startYear,
    this.averageScore,
    this.genres = const [],
  }) : assert(
         titleEnglish != null || titleRomaji != null || titleNative != null,
         'A title has a name in at least one language.',
       );

  /// AniList's id.
  final int id;

  final String? titleEnglish;
  final String? titleRomaji;

  /// The title in its own script, such as Japanese.
  final String? titleNative;

  /// The cover: its `extraLarge`, else its `large`.
  final String? coverUrl;

  /// The banner, `bannerImage`.
  final String? bannerUrl;

  /// AniList's format, such as `TV` or `MOVIE`.
  final String? format;

  /// AniList's status, such as `RELEASING` or `NOT_YET_RELEASED`. SRCH-27
  /// hides the year of a title not yet released.
  final String? status;

  /// The season AniList files it in, by its premiere.
  final AniListSeason? season;

  /// The year of [season].
  final int? seasonYear;

  /// The year it started: `startDate.year`.
  final int? startYear;

  /// The average score, from 0 to 100.
  final int? averageScore;

  /// Its genres, by AniList's own names, in AniList's order.
  final List<String> genres;

  /// Whether it is a film: its format is `MOVIE`. 3K takes TMDB's kind from it
  /// (Ruling 3A-23).
  bool get isMovie => format == 'MOVIE';

  /// Its title in [language], else in the next by v2's order
  /// (`lib/features/explore/data/anilist_repository.dart` at `a59437fb`):
  /// English, romaji, native for English; romaji, English, native for romaji;
  /// native, English, romaji for native.
  String title(AniListTitleLanguage language) =>
      _nameIn(
        language,
        english: titleEnglish,
        romaji: titleRomaji,
        native: titleNative,
      ) ??
      '';

  /// What it weighs in a memo (Ruling 3A-9): [objectWeight], each string's
  /// [stringWeight], and its genres' [listWeight] with their strings'.
  int get weight =>
      objectWeight +
      stringWeight(titleEnglish) +
      stringWeight(titleRomaji) +
      stringWeight(titleNative) +
      stringWeight(coverUrl) +
      stringWeight(bannerUrl) +
      stringWeight(format) +
      stringWeight(status) +
      listWeight(genres.length) +
      genres.fold(0, (sum, genre) => sum + stringWeight(genre));

  /// Equal to a title of the same type with the same fields: a list's title
  /// is never equal to details, whose type is another.
  @override
  bool operator ==(Object other) =>
      other is AniListMedia &&
      other.runtimeType == runtimeType &&
      other.id == id &&
      other.titleEnglish == titleEnglish &&
      other.titleRomaji == titleRomaji &&
      other.titleNative == titleNative &&
      other.coverUrl == coverUrl &&
      other.bannerUrl == bannerUrl &&
      other.format == format &&
      other.status == status &&
      other.season == season &&
      other.seasonYear == seasonYear &&
      other.startYear == startYear &&
      other.averageScore == averageScore &&
      const ListEquality<String>().equals(other.genres, genres);

  @override
  int get hashCode => Object.hash(
    id,
    titleEnglish,
    titleRomaji,
    titleNative,
    coverUrl,
    bannerUrl,
    format,
    status,
    season,
    seasonYear,
    startYear,
    averageScore,
    const ListEquality<String>().hash(genres),
  );

  @override
  String toString() =>
      'AniListMedia($id: ${title(AniListTitleLanguage.english)})';
}

/// One page of a section or a search (Ruling 3A-20): the titles read from it,
/// its number, and whether AniList has a page after it.
@immutable
final class AniListPage {
  /// A page. [items] is held as it is given: a read gives an unmodifiable
  /// list.
  const AniListPage({
    required this.items,
    required this.page,
    required this.hasNextPage,
  });

  final List<AniListMedia> items;

  /// The page's number, from 1: the one asked for.
  final int page;

  /// Whether a next page can be asked for: AniList's `pageInfo.hasNextPage`
  /// (R3-49).
  final bool hasNextPage;

  /// What it weighs in a memo (Ruling 3A-9): [objectWeight], its items'
  /// [listWeight], and each item's weight.
  int get weight =>
      objectWeight +
      listWeight(items.length) +
      items.fold(0, (sum, item) => sum + item.weight);

  @override
  bool operator ==(Object other) =>
      other is AniListPage &&
      other.page == page &&
      other.hasNextPage == hasNextPage &&
      const ListEquality<AniListMedia>().equals(other.items, items);

  @override
  int get hashCode => Object.hash(
    page,
    hasNextPage,
    const ListEquality<AniListMedia>().hash(items),
  );

  @override
  String toString() =>
      'AniListPage(page $page, ${items.length} items'
      '${hasNextPage ? ', more after it' : ''})';
}

/// An anime's details (Rulings 3A-22, 3A-24; plan 4D, 4D-R4 and 4D-R12): a
/// list's fields, and what the page of a title that isn't linked to TMDB
/// shows beyond them.
@immutable
final class AniListDetails extends AniListMedia {
  /// Details. [genres] and the other lists are held as they are given: a read
  /// gives unmodifiable ones.
  const AniListDetails({
    required super.id,
    super.titleEnglish,
    super.titleRomaji,
    super.titleNative,
    super.coverUrl,
    super.bannerUrl,
    super.format,
    super.status,
    super.season,
    super.seasonYear,
    super.startYear,
    super.averageScore,
    super.genres,
    this.description,
    this.episodes,
    this.durationMinutes,
    this.nextEpisode,
    this.nextAiringAt,
    this.startDate,
    this.endDate,
    this.country,
    this.studios = const [],
    this.trailerKey,
    this.characters = const [],
    this.streamingEpisodes = const [],
  });

  /// The description as plain text ([plainTextOf]); null when there is none.
  final String? description;

  /// How many episodes it has. AniList may not know yet for a title still
  /// airing.
  final int? episodes;

  /// An episode's length in minutes: `duration`.
  final int? durationMinutes;

  /// The number of the next episode to air: `nextAiringEpisode.episode`. Null
  /// once none is to air.
  final int? nextEpisode;

  /// The moment [nextEpisode] airs, in UTC. The other dates here are days.
  final DateTime? nextAiringAt;

  /// The day it started, at UTC midnight, when AniList gives its year, month
  /// and day.
  final DateTime? startDate;

  /// The day it ended, as [startDate] is. Null while it runs.
  final DateTime? endDate;

  /// The country it is from, by its ISO 3166-1 code, such as `JP`.
  final String? country;

  /// The studios that made it, by name: its main ones, not every company that
  /// had a part in it.
  final List<String> studios;

  /// The trailer's id on YouTube. A trailer on another site is none.
  final String? trailerKey;

  /// Its characters, as many as AniList sends of the 30 asked: the main ones
  /// first, and in each role the most relevant first.
  final List<AniListCharacter> characters;

  /// The episodes AniList knows a place to stream, in no promised order: a
  /// long title's list may run backwards, and hold hundreds.
  /// [aniListEpisodeOf] tells which each is.
  final List<AniListStreamingEpisode> streamingEpisodes;

  /// The ISO 639-1 code of its own language, told from [country], since
  /// AniList sends no language: null for a country not named here.
  String? get originalLanguage => switch (country) {
    'JP' => 'ja',
    'KR' => 'ko',
    'CN' || 'TW' => 'zh',
    _ => null,
  };

  /// What it weighs in a memo (Ruling 3A-9): a list's title's weight, each
  /// string's [stringWeight], and each list's weight with its items'. A list
  /// with nothing in it weighs nothing, since a read gives every title the one
  /// constant.
  @override
  int get weight =>
      super.weight +
      stringWeight(description) +
      stringWeight(country) +
      stringWeight(trailerKey) +
      _weightOf(studios, stringWeight) +
      _weightOf(characters, (character) => character.weight) +
      _weightOf(streamingEpisodes, (episode) => episode.weight);

  @override
  bool operator ==(Object other) =>
      other is AniListDetails &&
      super == other &&
      other.description == description &&
      other.episodes == episodes &&
      other.durationMinutes == durationMinutes &&
      other.nextEpisode == nextEpisode &&
      other.nextAiringAt == nextAiringAt &&
      other.startDate == startDate &&
      other.endDate == endDate &&
      other.country == country &&
      const ListEquality<String>().equals(other.studios, studios) &&
      other.trailerKey == trailerKey &&
      const ListEquality<AniListCharacter>().equals(
        other.characters,
        characters,
      ) &&
      const ListEquality<AniListStreamingEpisode>().equals(
        other.streamingEpisodes,
        streamingEpisodes,
      );

  @override
  int get hashCode => Object.hash(
    super.hashCode,
    description,
    episodes,
    durationMinutes,
    nextEpisode,
    nextAiringAt,
    startDate,
    endDate,
    country,
    const ListEquality<String>().hash(studios),
    trailerKey,
    const ListEquality<AniListCharacter>().hash(characters),
    const ListEquality<AniListStreamingEpisode>().hash(streamingEpisodes),
  );

  @override
  String toString() =>
      'AniListDetails($id: ${title(AniListTitleLanguage.english)})';
}

/// A character of an anime, and who speaks them in Japanese.
@immutable
final class AniListCharacter {
  const AniListCharacter({
    required this.name,
    this.imageUrl,
    this.role,
    this.voiceName,
    this.voiceImageUrl,
  });

  final String name;
  final String? imageUrl;

  /// AniList's role: `MAIN`, `SUPPORTING` or `BACKGROUND`.
  final String? role;

  /// The Japanese voice, the first AniList lists, and their picture.
  final String? voiceName;
  final String? voiceImageUrl;

  /// What it weighs in a memo (Ruling 3A-9): [objectWeight] and each string's
  /// [stringWeight].
  int get weight =>
      objectWeight +
      stringWeight(name) +
      stringWeight(imageUrl) +
      stringWeight(role) +
      stringWeight(voiceName) +
      stringWeight(voiceImageUrl);

  @override
  bool operator ==(Object other) =>
      other is AniListCharacter &&
      other.name == name &&
      other.imageUrl == imageUrl &&
      other.role == role &&
      other.voiceName == voiceName &&
      other.voiceImageUrl == voiceImageUrl;

  @override
  int get hashCode =>
      Object.hash(name, imageUrl, role, voiceName, voiceImageUrl);

  @override
  String toString() =>
      'AniListCharacter($name${role == null ? '' : ', $role'})';
}

/// An episode AniList knows a place to stream: what that place calls it, with
/// its number in the text, and a picture of it.
@immutable
final class AniListStreamingEpisode {
  const AniListStreamingEpisode({required this.title, this.thumbnailUrl});

  /// Such as `Episode 5 - The Harbor`, which [aniListEpisodeOf] reads.
  final String title;

  final String? thumbnailUrl;

  /// What it weighs in a memo (Ruling 3A-9): [objectWeight] and each string's
  /// [stringWeight].
  int get weight =>
      objectWeight + stringWeight(title) + stringWeight(thumbnailUrl);

  @override
  bool operator ==(Object other) =>
      other is AniListStreamingEpisode &&
      other.title == title &&
      other.thumbnailUrl == thumbnailUrl;

  @override
  int get hashCode => Object.hash(title, thumbnailUrl);

  @override
  String toString() => 'AniListStreamingEpisode($title)';
}

/// The episode a streaming [title] names, such as 5 and "The Harbor" for
/// `Episode 5 - The Harbor`, or null when it names none.
///
/// It reads that one form, whatever the case and the dash, a colon among
/// them, and the name may be missing. Any other, such as `Episode 13.5 - …` or
/// a name alone, is null: a wrong number would give an episode another's name
/// and picture.
({int number, String? name})? aniListEpisodeOf(String title) {
  final match = _streamingTitle.firstMatch(title);
  final number = match == null ? null : int.tryParse(match[1]!);
  if (number == null) return null;
  final name = match![2]?.trim() ?? '';
  return (number: number, name: name.isEmpty ? null : name);
}

final RegExp _streamingTitle = RegExp(
  r'^\s*Episode\s+(\d+)\s*(?:[-–—:](.*))?$',
  caseSensitive: false,
);

/// What ani.zip maps an AniList title to (Ruling 3A-23; D2): its TMDB and IMDb
/// ids, and the clear logo and fanart of Explore's Anime hero.
///
/// A title ani.zip has no mapping for, a 404, is an empty mapping, every field
/// but [anilistId] null: an answer, kept like any other.
@immutable
final class AniZipMapping {
  const AniZipMapping({
    required this.anilistId,
    this.malId,
    this.tmdbId,
    this.imdbId,
    this.logoUrl,
    this.fanartUrl,
  });

  /// The AniList id asked for.
  final int anilistId;

  /// MyAnimeList's id of the same entry.
  final int? malId;

  /// TMDB's id. 3K takes its kind from AniList's format: `MOVIE` a film, any
  /// other a series.
  final int? tmdbId;

  /// The IMDb id, such as `tt0000001`.
  final String? imdbId;

  /// The first `Clearlogo` image.
  final String? logoUrl;

  /// The first `Fanart` image.
  final String? fanartUrl;

  /// What it weighs in a memo (Ruling 3A-9): [objectWeight] and each string's
  /// [stringWeight].
  int get weight =>
      objectWeight +
      stringWeight(imdbId) +
      stringWeight(logoUrl) +
      stringWeight(fanartUrl);

  @override
  bool operator ==(Object other) =>
      other is AniZipMapping &&
      other.anilistId == anilistId &&
      other.malId == malId &&
      other.tmdbId == tmdbId &&
      other.imdbId == imdbId &&
      other.logoUrl == logoUrl &&
      other.fanartUrl == fanartUrl;

  @override
  int get hashCode =>
      Object.hash(anilistId, malId, tmdbId, imdbId, logoUrl, fanartUrl);

  @override
  String toString() =>
      'AniZipMapping($anilistId${tmdbId == null ? '' : ': TMDB $tmdbId'})';
}

// The reads of an answer, inside the package (Ruling 3A-5). Forgiving (Ruling
// 3A-22; Review Focus 1): an item keeps what it can, a field of the wrong type
// is null, an item with no int `id` or no title is skipped, and only an answer
// of the wrong shape throws, as a FormatException, which the client makes
// `AniListUnreadable`. No message holds anything of the answer.

/// Page [page] of a section or a search, read from [body], AniList's answer
/// as JSON.
///
/// `data.Page.media` must be a list, with or without `errors` beside the data.
/// Any other answer throws a [FormatException], `errors` with no data among
/// them. In the list, an item that is no object, has no int `id` or has no
/// title at all is skipped. [AniListPage.hasNextPage] is true only when
/// `pageInfo.hasNextPage` is.
AniListPage readAniListPage(Object? body, {required int page}) {
  final found = switch (_dataOf(body)['Page']) {
    final Map<String, Object?> object => object,
    _ => throw const FormatException('The answer holds no page.'),
  };
  final media = switch (found['media']) {
    final List<Object?> list => list,
    _ => throw const FormatException('The page holds no list of media.'),
  };
  return AniListPage(
    items: List.unmodifiable([for (final item in media) ?_mediaOf(item)]),
    page: page,
    hasNextPage: switch (found['pageInfo']) {
      {'hasNextPage': true} => true,
      _ => false,
    },
  );
}

/// A title's details, read from [body], AniList's answer as JSON: null when
/// `data.Media` is null, AniList's answer for an id it doesn't hold, which the
/// client makes `AniListNotFound`.
///
/// `data.Media` must be an object or null, with or without `errors` beside the
/// data. Any other answer throws a [FormatException], and so does a `Media`
/// with no int `id` or no title, since there is nothing to show. A field of
/// the wrong type is null; so is a start or an end date in part, and a
/// description with no text once read as plain text ([plainTextOf]). A studio
/// or a character with no name, and a streaming episode with no title, are
/// skipped, and those lists are none when they are no lists.
AniListDetails? readAniListDetails(Object? body) {
  final data = _dataOf(body);
  if (!data.containsKey('Media')) {
    throw const FormatException('The answer holds no media.');
  }
  final item = data['Media'];
  if (item == null) return null;
  final media = _mediaOf(item);
  if (item is! Map<String, Object?> || media == null) {
    throw const FormatException('The media is no title.');
  }
  final description = switch (item['description']) {
    final String html => plainTextOf(html),
    _ => '',
  };
  return AniListDetails(
    id: media.id,
    titleEnglish: media.titleEnglish,
    titleRomaji: media.titleRomaji,
    titleNative: media.titleNative,
    coverUrl: media.coverUrl,
    bannerUrl: media.bannerUrl,
    format: media.format,
    status: media.status,
    season: media.season,
    seasonYear: media.seasonYear,
    startYear: media.startYear,
    averageScore: media.averageScore,
    genres: media.genres,
    description: description.isEmpty ? null : description,
    episodes: _intOf(item['episodes']),
    durationMinutes: _intOf(item['duration']),
    nextEpisode: _intOf(_under(item['nextAiringEpisode'], 'episode')),
    nextAiringAt: _momentOf(_under(item['nextAiringEpisode'], 'airingAt')),
    startDate: _dateOf(item['startDate']),
    endDate: _dateOf(item['endDate']),
    country: _textOf(item['countryOfOrigin']),
    studios: _each(
      _under(item['studios'], 'nodes'),
      (studio) => _textOf(studio['name']),
    ),
    trailerKey: switch (item['trailer']) {
      {'id': final Object? id, 'site': final String site}
          when site.toLowerCase() == 'youtube' =>
        _textOf(id),
      _ => null,
    },
    characters: _each(_under(item['characters'], 'edges'), _characterOf),
    streamingEpisodes: _each(
      item['streamingEpisodes'],
      (episode) => switch (_textOf(episode['title'])) {
        final title? => AniListStreamingEpisode(
          title: title,
          thumbnailUrl: _textOf(episode['thumbnail']),
        ),
        _ => null,
      },
    ),
  );
}

/// [edge], one of `characters.edges`, as a character, or null when they have
/// no name. Their voice is the first of `voiceActors` with a name: the query
/// asks for the Japanese ones alone.
AniListCharacter? _characterOf(Map<String, Object?> edge) {
  final name = _fullNameOf(edge['node']);
  if (name == null) return null;
  final voice = _each(
    edge['voiceActors'],
    (person) => _fullNameOf(person) == null ? null : person,
  ).firstOrNull;
  return AniListCharacter(
    name: name,
    imageUrl: _pictureOf(edge['node']),
    role: _textOf(edge['role']),
    voiceName: _fullNameOf(voice),
    voiceImageUrl: _pictureOf(voice),
  );
}

/// The full name of [person], a character or a voice.
String? _fullNameOf(Object? person) =>
    _textOf(_under(_under(person, 'name'), 'full'));

/// The picture of [person], a character or a voice.
String? _pictureOf(Object? person) =>
    _textOf(_under(_under(person, 'image'), 'large'));

/// ani.zip's mapping of the AniList title [anilistId], read from [body], its
/// answer as JSON (Ruling 3A-23). The id is the one asked for.
///
/// An answer that is no object throws a [FormatException]. In it, each field
/// keeps what it can: `mappings.themoviedb_id` as an int or a string of
/// digits, above zero, since none at or below it is an id (Ruling 3A-46);
/// `mappings.imdb_id` when it starts `tt`; and the address of the
/// first of `images` whose `coverType` is `Clearlogo`, and of the first
/// `Fanart`, an image with no address skipped. Mappings or images of the wrong
/// shape are none.
AniZipMapping readAniZipMapping(int anilistId, Object? body) {
  if (body is! Map<String, Object?>) {
    throw const FormatException('The mapping is no object.');
  }
  final ids = switch (body['mappings']) {
    final Map<String, Object?> mappings => mappings,
    _ => const <String, Object?>{},
  };
  final images = switch (body['images']) {
    final List<Object?> list => list,
    _ => const <Object?>[],
  };
  return AniZipMapping(
    anilistId: anilistId,
    malId: _idIn(ids['mal_id']),
    tmdbId: _idIn(ids['themoviedb_id']),
    imdbId: switch (ids['imdb_id']) {
      final String id when id.startsWith('tt') => id,
      _ => null,
    },
    logoUrl: _imageOf(images, 'Clearlogo'),
    fanartUrl: _imageOf(images, 'Fanart'),
  );
}

/// The id that [said] is, a number or its digits, or null.
int? _idIn(Object? said) => switch (said) {
  final int id when id > 0 => id,
  final String digits when _digits.hasMatch(digits) => int.tryParse(digits),
  _ => null,
};

/// The one of a name's three forms that [language] shows, each falling back
/// as [AniListTitleLanguage] says; null when there is none.
String? _nameIn(
  AniListTitleLanguage language, {
  required String? english,
  required String? romaji,
  required String? native,
}) => switch (language) {
  AniListTitleLanguage.english => english ?? romaji ?? native,
  AniListTitleLanguage.romaji => romaji ?? english ?? native,
  AniListTitleLanguage.native => native ?? english ?? romaji,
};

/// What [items] weigh in a memo, by [weigh]'s reading of each: nothing when
/// there are none, else the list's [listWeight] and theirs.
int _weightOf<T>(List<T> items, int Function(T item) weigh) => items.isEmpty
    ? 0
    : items.fold(listWeight(items.length), (sum, item) => sum + weigh(item));

/// The `data` of [body], an AniList answer, whether or not `errors` come
/// beside it. An answer that is no object, or that has no data, is of the
/// wrong shape.
Map<String, Object?> _dataOf(Object? body) => switch (body) {
  {'data': final Map<String, Object?> data} => data,
  _ => throw const FormatException('The answer holds no data.'),
};

/// [item] as a title, or null when it is no object, has no int `id` or has no
/// title in any language. Every other field of the wrong type is null.
AniListMedia? _mediaOf(Object? item) {
  if (item is! Map<String, Object?>) return null;
  final id = item['id'];
  if (id is! int) return null;
  final names = switch (item['title']) {
    final Map<String, Object?> title => title,
    _ => const <String, Object?>{},
  };
  final english = _textOf(names['english']);
  final romaji = _textOf(names['romaji']);
  final native = _textOf(names['native']);
  if (english == null && romaji == null && native == null) return null;
  return AniListMedia(
    id: id,
    titleEnglish: english,
    titleRomaji: romaji,
    titleNative: native,
    coverUrl: switch (item['coverImage']) {
      final Map<String, Object?> cover =>
        _textOf(cover['extraLarge']) ?? _textOf(cover['large']),
      _ => null,
    },
    bannerUrl: _textOf(item['bannerImage']),
    format: _textOf(item['format']),
    status: _textOf(item['status']),
    season: _seasonNamed(item['season']),
    seasonYear: _intOf(item['seasonYear']),
    startYear: switch (item['startDate']) {
      {'year': final int year} => year,
      _ => null,
    },
    averageScore: switch (item['averageScore']) {
      final int score when score >= 0 && score <= 100 => score,
      _ => null,
    },
    genres: List.unmodifiable([
      if (item['genres'] case final List<Object?> genres)
        for (final genre in genres) ?_textOf(genre),
    ]),
  );
}

/// The season AniList names [value], or null for any other.
AniListSeason? _seasonNamed(Object? value) {
  for (final season in AniListSeason.values) {
    if (season.graphQl == value) return season;
  }
  return null;
}

/// [value], AniList's `FuzzyDate`, as a day at UTC midnight when its year,
/// month and day make one, and null otherwise: a date in part, as a title not
/// yet released has, or a day its month lacks.
DateTime? _dateOf(Object? value) {
  if (value case {
    'year': final int year,
    'month': final int month,
    'day': final int day,
  }) {
    // A year of four digits, as TMDB's dates have, and a calendar's month and
    // day: past them, DateTime throws or wraps.
    if (year < 0 || year > 9999) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime.utc(year, month, day);
    // A day past its month's end, as 2027-02-29, rolls into the next month.
    if (date.month == month && date.day == day) return date;
  }
  return null;
}

/// [value], AniList's seconds since 1970, as a moment in UTC; null for one
/// that is no int, or that lies outside the years 1970 to 9999.
DateTime? _momentOf(Object? value) =>
    value is int && value > 0 && value <= _lastSecond
    ? DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true)
    : null;

/// The last second of the year 9999. DateTime throws for one far past it.
const int _lastSecond = 253402300799;

/// The address of the first of [images] whose `coverType` is [coverType] and
/// that has one.
String? _imageOf(List<Object?> images, String coverType) {
  for (final image in images) {
    if (image is! Map<String, Object?> || image['coverType'] != coverType) {
      continue;
    }
    if (_textOf(image['url']) case final url?) return url;
  }
  return null;
}

/// A TMDB id ani.zip writes as text: digits alone, naming a number above zero,
/// as an int id must (Ruling 3A-46).
final RegExp _digits = RegExp(r'^0*[1-9][0-9]*$');

/// What [read] reads of each object in [list], in order, one it gives null for
/// left out: none when [list] is no list. When there are none it is the one
/// constant, which weighs nothing in a memo.
List<T> _each<T extends Object>(
  Object? list,
  T? Function(Map<String, Object?> item) read,
) {
  final items = [
    if (list is List<Object?>)
      for (final item in list)
        if (item is Map<String, Object?>) ?read(item),
  ];
  return items.isEmpty ? const [] : List.unmodifiable(items);
}

/// What [holder] holds under [name], or null when it is no object.
Object? _under(Object? holder, String name) =>
    holder is Map<String, Object?> ? holder[name] : null;

/// [value] when it is an int.
int? _intOf(Object? value) => value is int ? value : null;

/// [value] as it is when it is text with more than white space in it.
String? _textOf(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;
