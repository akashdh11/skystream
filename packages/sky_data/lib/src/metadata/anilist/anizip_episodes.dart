part of 'anilist_models.dart';

/// An episode of an anime as ani.zip gives it (plan 4D, 4D-R12): the names,
/// texts and pictures of a title that isn't linked to TMDB.
@immutable
final class AniZipEpisode {
  const AniZipEpisode({
    required this.number,
    this.special = false,
    this.nameEnglish,
    this.nameRomaji,
    this.nameNative,
    this.imageUrl,
    this.overview,
    this.rating,
    this.airDate,
    this.runtimeMinutes,
  });

  /// Its number among the episodes, or among the specials when [special]:
  /// the first special is 1 too.
  final int number;

  final bool special;

  final String? nameEnglish;
  final String? nameRomaji;

  /// The name in its own script, such as Japanese.
  final String? nameNative;

  final String? imageUrl;
  final String? overview;

  /// Its score, from 0 to 10, or null for 0.
  final double? rating;

  /// The day it first aired, or will, at UTC midnight.
  final DateTime? airDate;

  final int? runtimeMinutes;

  /// Its name in [language], else in the next by [AniListMedia.title]'s order.
  /// Null when it has none.
  String? name(AniListTitleLanguage language) => _nameIn(
    language,
    english: nameEnglish,
    romaji: nameRomaji,
    native: nameNative,
  );

  @override
  bool operator ==(Object other) =>
      other is AniZipEpisode &&
      other.number == number &&
      other.special == special &&
      other.nameEnglish == nameEnglish &&
      other.nameRomaji == nameRomaji &&
      other.nameNative == nameNative &&
      other.imageUrl == imageUrl &&
      other.overview == overview &&
      other.rating == rating &&
      other.airDate == airDate &&
      other.runtimeMinutes == runtimeMinutes;

  @override
  int get hashCode => Object.hash(
    number,
    special,
    nameEnglish,
    nameRomaji,
    nameNative,
    imageUrl,
    overview,
    rating,
    airDate,
    runtimeMinutes,
  );

  @override
  String toString() {
    final shown = name(AniListTitleLanguage.english);
    return 'AniZipEpisode(${special ? 'S' : ''}$number'
        '${shown == null ? '' : ': $shown'})';
  }
}

/// How many episodes to show of [details]' title, whose [episodes] ani.zip
/// names, or null when nobody knows.
///
/// Those that have aired, all before the next one AniList names, else
/// AniList's own count; but never fewer than the highest number ani.zip
/// names, its specials apart, since AniList can be behind it.
int? numberOfEpisodes(AniListDetails details, List<AniZipEpisode> episodes) {
  final known = switch ((details.nextEpisode, details.episodes)) {
    (final int next, _) when next > 0 => next - 1,
    (_, final int count) when count > 0 => count,
    _ => null,
  };
  var highest = 0;
  for (final episode in episodes) {
    if (!episode.special && episode.number > highest) highest = episode.number;
  }
  return known == null && highest == 0 ? null : math.max(known ?? 0, highest);
}

/// A title's episodes, read from [body], ani.zip's answer as JSON: the
/// episodes by number, then the specials.
///
/// `episodes` is a map, each entry under its number, `1`, or, of a special,
/// `S1`; one under any other key is skipped. An answer that is no object
/// throws a [FormatException]; one with no such map has no episodes. In an
/// entry each field keeps what it can: its names under `title`, by language
/// (`en`, `x-jat` and `ja`); `overview`, else `summary`; `rating`, which
/// ani.zip writes as text; the first day of `airDateUtc`, `airDate` and
/// `airdate`; and `runtime`, else `length`.
List<AniZipEpisode> readAniZipEpisodes(Object? body) {
  if (body is! Map<String, Object?>) {
    throw const FormatException('The episodes are in no object.');
  }
  return List.unmodifiable(
    <AniZipEpisode>[
      if (body['episodes'] case final Map<String, Object?> episodes)
        for (final MapEntry(:key, :value) in episodes.entries)
          ?_aniZipEpisodeOf(key, value),
    ]..sort(
      (a, b) => a.special == b.special
          ? a.number.compareTo(b.number)
          : a.special
          ? 1
          : -1,
    ),
  );
}

/// [entry], which `episodes` gives under [key], or null when the key is no
/// episode's or the entry no object.
AniZipEpisode? _aniZipEpisodeOf(String key, Object? entry) {
  if (entry is! Map<String, Object?>) return null;
  final match = _episodeKey.firstMatch(key);
  final number = match == null ? null : int.tryParse(match[2]!);
  if (number == null) return null;
  final names = switch (entry['title']) {
    final Map<String, Object?> title => title,
    _ => const <String, Object?>{},
  };
  return AniZipEpisode(
    number: number,
    special: match![1]!.isNotEmpty,
    nameEnglish: _textOf(names['en']),
    nameRomaji: _textOf(names['x-jat']),
    nameNative: _textOf(names['ja']),
    imageUrl: _textOf(entry['image']),
    overview: _textOf(entry['overview']) ?? _textOf(entry['summary']),
    rating: _ratingOf(entry['rating']),
    airDate:
        _dayOf(entry['airDateUtc']) ??
        _dayOf(entry['airDate']) ??
        _dayOf(entry['airdate']),
    runtimeMinutes: _aboveZero(entry['runtime']) ?? _aboveZero(entry['length']),
  );
}

/// A key of `episodes`: a number, after an `S` for a special.
final RegExp _episodeKey = RegExp(r'^(S?)([0-9]+)$');

/// [value], text such as `7.54` or a number, as a score from 0 to 10; null for
/// 0, and for any other.
double? _ratingOf(Object? value) {
  final rating = switch (value) {
    final String text => double.tryParse(text),
    final num number => number.toDouble(),
    _ => null,
  };
  return rating != null && rating > 0 && rating <= 10 ? rating : null;
}

/// The day [value] starts with, `YYYY-MM-DD`, alone or before a time, at UTC
/// midnight; null when it starts with none.
DateTime? _dayOf(Object? value) {
  if (value is! String) return null;
  final match = _day.firstMatch(value);
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final date = DateTime.utc(year, month, day);
  // A day past its month's end, as 2027-02-29, rolls into the next month.
  return date.year == year && date.month == month && date.day == day
      ? date
      : null;
}

final RegExp _day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:T|$)');

/// [value] when it is an int above zero.
int? _aboveZero(Object? value) => value is int && value > 0 ? value : null;
