import 'package:sky_core/sky_core.dart'
    show
        DubStatus,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        TmdbKind,
        TmdbTitle;
import 'package:skystream/common/extensions/title_service.dart';

/// What a loaded title is to the person who opened it.
enum TitleKind {
  /// One thing to play. Copies of it that its provider lists, a sub and a dub,
  /// or one in 1080p and one in 720p, are its sources ([sourcesOf]).
  film,

  /// Seasons and episodes, each played by itself.
  series,

  /// A live channel: one thing to play, with no end and no episodes. What its
  /// provider lists under it, an HD and an SD copy say, are its sources
  /// ([sourcesOf]).
  live,
}

/// What [title] is: the one answer that its page, its play and its sources all
/// go by (plan 4B, 4B-R2).
///
/// - A TMDB title is what TMDB says, however many episodes it has: a series
///   with no season to list is no film (Ruling 3K-13).
/// - An AniList title shown from AniList's own details goes by its episodes too
///   (plan 4D, 4D-R12). They are there to read about: nothing plays from its
///   page, which says why (Ruling 3K-16).
/// - Any other title is a live channel when its provider says so, whatever
///   entries it sent with it. Else two or more episodes are a series, and one
///   or none a film (Ruling 2J-7): plugins name the type too loosely to go by.
///   With no entry at all the type is all there is, as in v2: a series or an
///   anime that comes so has nothing to play yet, and its page says so.
///   Copies of one film are a film too ([areCopiesOfOne]), unless the provider
///   says that it is a series or an anime: that one's first episode can be here
///   as a sub and as a dub, and the second is still to come.
TitleKind titleKindOf(LoadedTitle title) => switch (title.origin) {
  TmdbOrigin(kind: TmdbKind.movie) ||
  SavedOrigin(target: TmdbTitle(kind: TmdbKind.movie)) => TitleKind.film,
  TmdbOrigin(kind: TmdbKind.tv) ||
  SavedOrigin(target: TmdbTitle(kind: TmdbKind.tv)) => TitleKind.series,
  ProviderOrigin() ||
  StremioOrigin() ||
  AniListOrigin() ||
  SavedOrigin() => _byContent(title),
};

TitleKind _byContent(LoadedTitle title) {
  final item = title.item;
  if (item.contentType == MultimediaContentType.livestream) {
    return TitleKind.live;
  }
  final entries = item.episodes ?? const <Episode>[];
  if (entries.length == 1) return TitleKind.film;
  return switch (item.contentType) {
    MultimediaContentType.series ||
    MultimediaContentType.anime => TitleKind.series,
    _ =>
      entries.isEmpty || areCopiesOfOne(entries)
          ? TitleKind.film
          : TitleKind.series,
  };
}

/// What is played of [item], which its add-on published as [type]: [episode], or
/// with none named the only entry of a show that has one so far. Null for a film:
/// its only video has no place in a season, whatever it says.
Episode? playedEntryOf(
  MultimediaItem item,
  Episode? episode, {
  required String? type,
}) =>
    episode ??
    switch (item.episodes) {
      [final only]
          when item.contentType != MultimediaContentType.movie &&
              type?.trim().toLowerCase() != 'movie' =>
        only,
      _ => null,
    };

/// What TMDB calls [title], a Stremio title: the kind that its details and its
/// links are asked for as. A show with one episode so far is one thing to play
/// ([titleKindOf]) and still a show there, where a film with its number is
/// another title. Null for what is no film and no show of TMDB's, whatever its
/// item says: a live one, a channel's list of videos, and an event.
TmdbKind? stremioTmdbKindOf(LoadedTitle title) {
  final item = title.item;
  final type = item.addonType?.trim().toLowerCase();
  if (type == 'channel' || type == 'events') return null;
  return switch (titleKindOf(title)) {
    TitleKind.live => null,
    TitleKind.series => TmdbKind.tv,
    TitleKind.film =>
      playedEntryOf(item, null, type: type) == null
          ? TmdbKind.movie
          : TmdbKind.tv,
  };
}

/// The entries of [title] to choose from where it is one thing to play, a film
/// or a live channel: none when there is no choice, and none for a series.
/// Play opens the first; whoever finds that one dead takes another. Those of an
/// AniList title are the episodes that ani.zip names, and nothing plays them. Of a
/// title that stands in as it was saved it is the saved ones.
List<Episode> sourcesOf(LoadedTitle title) {
  if (title.origin is AniListOrigin) return const [];
  final entries = switch (title.origin) {
    SavedOrigin(:final episodes) => episodes,
    _ => title.item.episodes ?? const <Episode>[],
  };
  return entries.length < 2 || titleKindOf(title) == TitleKind.series
      ? const []
      : entries;
}

/// Whether [entries], two or more a provider lists under one title, are copies
/// of one thing to watch, and not parts or episodes of it (plan 4B, 4B-R2): a
/// film's sub and its dub, or the same film in 1080p and in 720p.
///
/// - Entries with numbers of their own ([Episode.hasNumber]) are copies when
///   all have the same one, in the same season.
/// - Entries without are copies when there is one sub and one dub and no more,
///   as an anime film comes from CloudStream's plugins, which mostly number
///   nothing; and when only a quality, a language or a server's name tells
///   their names apart. Names that say nothing, such as "Part" for every entry,
///   are parts: whoever plays one is not to lose the place in another. So are
///   "Hindi Medium" and "English Medium": a language tells copies apart only
///   where it is added to a name, in brackets or at its end.
bool areCopiesOfOne(List<Episode> entries) {
  if (entries.length < 2) return false;
  final first = entries.first;
  if (entries.every((entry) => entry.hasNumber)) {
    return entries.every(
      (entry) =>
          entry.episode == first.episode &&
          (entry.season == first.season ||
              // No season counts as the first.
              (entry.season <= 1 && first.season <= 1)),
    );
  }
  if (entries.any((entry) => entry.hasNumber)) return false;
  final kinds = {for (final entry in entries) entry.dubStatus};
  if (!kinds.contains(DubStatus.none) && kinds.length == entries.length) {
    return true;
  }
  // Most lists end here at their second name.
  final name = _withoutCopyWords(first.name);
  return entries.every((entry) => _withoutCopyWords(entry.name) == name) &&
      entries.any((entry) => _plain(entry.name) != name);
}

/// What a name says of a copy, and not of what is in it: its quality, how it
/// was made, its size, its server, and whether it is dubbed.
final RegExp _copyWords = RegExp(
  r'\b(?:\d{3,4}\s*[pi]|[248]\s*k|(?:(?:full|ultra|low|mid)[\s.-]*)?hd|fhd|uhd|'
  r'qhd|sd|hq|hdr(?:10)?|hevc|[xh][\s.]?26[45]|\d+\s*bit|web(?:[\s.-]?(?:dl|'
  r'rip))?|blu[\s.-]?ray|b[dr]rip|hd(?:rip|tv|ts|cam)|dvd(?:rip|scr)?|'
  r'cam(?:rip)?|\d+(?:\.\d+)?\s*[gm]i?b|(?:server|mirror)\s*\d*|'
  r'sub(?:bed|s)?|dub(?:bed|s)?|(?:dual|multi)[\s-]*audio)\b',
  caseSensitive: false,
);

/// The languages by which the plugins for Indian films mostly list a film's
/// copies.
const String _language =
    '(?:hindi|tamil|telugu|malayalam|kannada|bengali|bangla|marathi|gujarati|'
    'punjabi|bhojpuri|urdu|english|japanese|korean|chinese|spanish|french|'
    'german|italian|portuguese|russian|arabic|turkish)';

/// Brackets that hold languages and nothing else.
final RegExp _languagesInBrackets = RegExp(
  '[(\\[{][^\\p{L}\\p{N}]*(?:$_language[^\\p{L}\\p{N}]+)*'
  '$_language[^\\p{L}\\p{N}]*[)\\]}]',
  caseSensitive: false,
  unicode: true,
);

/// The languages a plain name ends with, or is.
final RegExp _languagesAtEnd = RegExp('(?:(?:^| )$_language)+\$');

/// All that is neither a letter nor a digit, in any script.
final RegExp _notWords = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

String _plain(String name) =>
    name.replaceAll(_notWords, ' ').trim().toLowerCase();

String _withoutCopyWords(String name) => _plain(
  name.replaceAll(_copyWords, ' ').replaceAll(_languagesInBrackets, ' '),
).replaceFirst(_languagesAtEnd, '');
