/// The metadata titles (plan 3K; Rulings 3K-6 to 3K-9): the mappings from the
/// metadata clients' answers to the app's item, a TMDB title's, the seasons
/// its page lists and a season's episodes, and an AniList title's own with its
/// episodes; the first guess at an AniList title's TMDB title and the season it
/// stands for there; and the cancel token a
/// call's scope cancels, which the title service gives each metadata request.
library;

import 'dart:async' show unawaited;
import 'dart:math' show min;

import 'package:dio/dio.dart' show CancelToken;
import 'package:sky_core/sky_core.dart'
    show
        Actor,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        NextAiring,
        ShowStatus,
        TmdbKind,
        TmdbTitle,
        Trailer,
        kTmdbItemSource,
        titleKeyOf,
        tmdbEpisodeKey,
        tmdbTitleKey;
import 'package:sky_data/sky_data.dart'
    show
        AniListDetails,
        AniListTitleLanguage,
        AniZipEpisode,
        AniZipMapping,
        MetadataCancelled,
        TmdbEpisode,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbTitlePage,
        numberOfEpisodes;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/air_time.dart';

/// [details] as the app's item (Ruling 3K-6): what a title page shows, and
/// what the player is handed.
///
/// - Its address is the title's history key ([tmdbTitleKey]), which the
///   player writes the title's row under.
/// - Its art is TMDB's, composed on the client's images root, its poster `''`
///   when TMDB gives none: an item's poster is an address, never null.
/// - It is a film or a series by its kind, with its year, score, genres as
///   its tags, its TMDB id and its IMDb id, TMDB's own.
/// - Its `source` is [kTmdbItemSource]. It has no provider stamp, no headers
///   and no episodes: a series' seasons are its origin's, and its episodes
///   come one season at a time. The title page gives the player's copy the
///   seasons it has by then.
/// - What TMDB leaves out stays out: no genres are no tags, and a score of 0,
///   which TMDB gives a title nobody has rated, is none.
///
/// Throws a [RangeError] for an id outside 1 to 999,999,999, which no key
/// holds and no TMDB title has.
MultimediaItem tmdbItemOf(TmdbTitleDetails details) => MultimediaItem(
  title: details.title,
  url: tmdbTitleKey(details.kind, details.id),
  posterUrl: details.posterUrl ?? '',
  bannerUrl: details.backdropUrl,
  logoUrl: details.logoUrl,
  description: details.overview,
  contentType: switch (details.kind) {
    TmdbKind.movie => MultimediaContentType.movie,
    TmdbKind.tv => MultimediaContentType.series,
  },
  year: details.year,
  score: switch (details.voteAverage) {
    final score? when score > 0 => score,
    _ => null,
  },
  tags: details.genres.isEmpty ? null : details.genres,
  isAdult: details.isAdult,
  tmdbId: details.id,
  imdbId: details.imdbId,
  source: kTmdbItemSource,
);

/// [page] as the app's item (plan 4D): [tmdbItemOf]'s, with all of the page
/// that an item has a field for.
///
/// - The certificate is the one of [country], the person's, else the American
///   one.
/// - The next episode counts to the midnight its day begins with here, since
///   TMDB knows no time; or to [airsAt], the moment AniList gives a linked
///   anime, when that is at most a day from TMDB's date.
/// - It never says that the title is still to come (`comingSoon`), which would
///   take Play from its page and Find sources with it.
MultimediaItem tmdbPageItemOf(
  TmdbTitlePage page, {
  String? country,
  DateTime? airsAt,
}) => tmdbItemOf(page.details).copyWith(
  duration: page.runtimeMinutes,
  contentRating:
      _certificateOf(page.certificates, country) ??
      _certificateOf(page.certificates, 'US'),
  status: switch ((page.details.kind, page.status)) {
    (TmdbKind.movie, _) => ShowStatus.unknown,
    (_, 'Returning Series') => ShowStatus.ongoing,
    (_, 'Ended' || 'Canceled') => ShowStatus.completed,
    (_, 'Planned' || 'In Production' || 'Pilot') => ShowStatus.upcoming,
    _ => ShowStatus.unknown,
  },
  cast: page.cast.isEmpty
      ? null
      : [
          for (final person in page.cast)
            Actor(name: person.name, role: person.part, image: person.photoUrl),
        ],
  trailers: _trailersOf([for (final video in page.videos) video.key]),
  nextAiring: _nextAiringOf(page.nextEpisode, airsAt),
);

String? _certificateOf(Map<String, String> certificates, String? country) {
  final text = certificates[country?.toUpperCase()]?.trim();
  return text == null || text.isEmpty ? null : text;
}

NextAiring? _nextAiringOf(TmdbEpisode? next, DateTime? moment) {
  final day = next?.airDate;
  if (next == null || day == null) return null;
  final isThatDay =
      moment != null && moment.difference(day).abs() <= const Duration(days: 1);
  return NextAiring(
    season: next.season,
    episode: next.number,
    unixTime: _secondsOf(isThatDay ? moment : airTimeHere(day)),
  );
}

int _secondsOf(DateTime at) =>
    at.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond;

/// The videos on YouTube with [keys] as an item has them, null for none.
List<Trailer>? _trailersOf(List<String> keys) => keys.isEmpty
    ? null
    : [
        for (final key in keys)
          Trailer(url: 'https://www.youtube.com/watch?v=$key'),
      ];

/// The numbers of [tmdbSeasonsListed].
List<int> tmdbSeasonsOf(TmdbTitleDetails details) => List.unmodifiable([
  for (final season in tmdbSeasonsListed(details)) season.number,
]);

/// The seasons of [details] that a title page lists (Ruling 3K-6; plan 4D,
/// 4D-R10), each once: those from 1 to 99,999, ascending, then the Specials,
/// season 0. A film has none.
///
/// Left out:
/// - an announced season, of no episodes (`episodeCount` 0), which answers
///   none. A season whose count TMDB leaves out is kept;
/// - a season past 99,999, whose episodes no history key holds
///   (`tmdbEpisodeKey`).
List<TmdbSeasonSummary> tmdbSeasonsListed(TmdbTitleDetails details) {
  if (details.kind != TmdbKind.tv) return const [];
  final listed = <int, TmdbSeasonSummary>{};
  for (final season in details.seasons) {
    if (season.number >= 0 &&
        season.number <= _maxSeason &&
        season.episodeCount != 0) {
      listed.putIfAbsent(season.number, () => season);
    }
  }
  final specials = listed.remove(0);
  return List.unmodifiable([
    ...listed.values.toList()..sort((a, b) => a.number.compareTo(b.number)),
    ?specials,
  ]);
}

/// The largest season an episode's history key holds (`tmdbEpisodeKey`).
const int _maxSeason = 99999;

/// [season]'s episodes as the app's (Ruling 3K-7): what a TMDB series' page
/// lists for that season, in TMDB's order.
///
/// - Its address is the episode's history key ([tmdbEpisodeKey]) of the
///   series, the episode's own season and its number, which the player
///   writes the episode's row under. Its season and number are those too:
///   TMDB's reader gives an episode its own season, else the season asked.
/// - Its `seasonStart` is the season's lowest number, 62 for One Piece's
///   season 2, by which a tracker tells seasons numbered straight through
///   from ones that each start at 1. An episode that names another season
///   than the one asked has none: the rest of that season isn't here.
/// - Its name is TMDB's, `''` when TMDB gives none, so the page names that
///   row by its number. Its still, overview, score, length and air date are
///   TMDB's too.
/// - It has no headers and no streams: its sources are asked by the title's
///   ids when it is picked.
///
/// An episode whose season or number is outside 0 to 99,999 is left out, and
/// the rest kept: no key holds it, so keyed it would throw, and fail its
/// season (M5). A series id outside 1 to 999,999,999, which no key holds and
/// no TMDB series has, throws a [RangeError] at its first episode's key.
List<Episode> tmdbEpisodesOf(TmdbSeasonDetails season) {
  final kept = [
    for (final episode in season.episodes)
      if (episode.season >= 0 &&
          episode.season <= _maxSeason &&
          episode.number >= 0 &&
          episode.number <= _maxEpisode)
        episode,
  ];
  final numbers = [
    for (final episode in kept)
      if (episode.season == season.number) episode.number,
  ];
  final start = numbers.isEmpty ? null : numbers.reduce(min);
  return List.unmodifiable([
    for (final episode in kept)
      Episode(
        name: episode.name ?? '',
        url: tmdbEpisodeKey(season.tvId, episode.season, episode.number),
        season: episode.season,
        episode: episode.number,
        seasonStart: episode.season == season.number ? start : null,
        description: episode.overview,
        posterUrl: episode.stillUrl,
        rating: episode.rating,
        runtime: episode.runtimeMinutes,
        airedAt: episode.airDate,
      ),
  ]);
}

/// The largest episode number a history key holds (`tmdbEpisodeKey`).
const int _maxEpisode = 99999;

/// [details] as the app's item, for an AniList title shown from AniList's
/// own details (Ruling 3K-9): when ani.zip links it to no TMDB title that
/// TMDB confirms, or there is no TMDB key to check one with, or TMDB refused
/// the key, or TMDB answered a 403 that is no bot check, a network or a
/// region refusing it (`TmdbBlocked`; plan 3F, Ruling 3F-35).
///
/// - Its title is AniList's in [language], the one Explore's setting names,
///   else in the next it has one in (plan 4D, 4D-R12).
/// - Its address is `anilist:<id>`: an address, never a history key, since
///   nothing plays it.
/// - Its art is AniList's cover, `''` when AniList gives none, since an
///   item's poster is an address, never null, and its banner.
/// - It is a film when AniList's format is `MOVIE`, else an anime, with its
///   description, the year it started, its score out of 10 (AniList's
///   average, out of 100, over 10), and its genres as its tags.
/// - Its cast are its characters, each with their part, one of CloudStream's
///   three (`Actor.roleIsEnum`), and their Japanese voice.
/// - It has no TMDB id and no IMDb id, so no source is asked by it; and no
///   provider stamp and no headers. Its episodes are [episodes]
///   ([aniListEpisodesOf]), null for none.
/// - What AniList leaves out stays out: no score is none, no genres no tags.
MultimediaItem aniListItemOf(
  AniListDetails details,
  AniListTitleLanguage language, {
  List<Episode> episodes = const [],
}) => MultimediaItem(
  title: details.title(language),
  url: 'anilist:${details.id}',
  posterUrl: details.coverUrl ?? '',
  bannerUrl: details.bannerUrl,
  description: details.description,
  contentType: details.isMovie
      ? MultimediaContentType.movie
      : MultimediaContentType.anime,
  year: details.startYear,
  score: switch (details.averageScore) {
    final score? => score / 10,
    null => null,
  },
  tags: details.genres.isEmpty ? null : details.genres,
  duration: details.durationMinutes,
  status: switch (details.status) {
    'RELEASING' || 'HIATUS' => ShowStatus.ongoing,
    'FINISHED' || 'CANCELLED' => ShowStatus.completed,
    'NOT_YET_RELEASED' => ShowStatus.upcoming,
    _ => ShowStatus.unknown,
  },
  cast: details.characters.isEmpty
      ? null
      : [
          for (final character in details.characters)
            Actor(
              name: character.name,
              image: character.imageUrl,
              role: _roles[character.role],
              roleIsEnum: _roles.containsKey(character.role),
              voiceActor: switch (character.voiceName) {
                final name? => Actor(
                  name: name,
                  image: character.voiceImageUrl,
                ),
                null => null,
              },
            ),
        ],
  trailers: _trailersOf([?details.trailerKey]),
  nextAiring: switch ((details.nextEpisode, details.nextAiringAt)) {
    (final episode?, final at?) => NextAiring(
      episode: episode,
      unixTime: _secondsOf(at),
    ),
    _ => null,
  },
  episodes: episodes.isEmpty ? null : episodes,
);

/// AniList's parts in a cast, as CloudStream names them (`Actor.roleIsEnum`).
const Map<String, String> _roles = {
  'MAIN': 'Main',
  'SUPPORTING': 'Supporting',
  'BACKGROUND': 'Background',
};

/// The episodes of [details]' title, which isn't linked to TMDB (plan 4D,
/// 4D-R12): season 1, as many as [numberOfEpisodes] says, then its Specials,
/// season 0. [named], ani.zip's, gives what it knows of each: its name, in
/// English where it has one, its picture, its text and its date. One it doesn't
/// know has only its number. A film has none.
///
/// They have no address, since nothing plays from here, and so no address tells
/// them apart: their season and number do. An item has its episodes by season,
/// so there the Specials come first.
List<Episode> aniListEpisodesOf(
  AniListDetails details,
  List<AniZipEpisode> named,
) {
  if (details.isMovie) return const [];
  Episode made(int season, int number, AniZipEpisode? known) => Episode(
    name: known?.name(AniListTitleLanguage.english) ?? '',
    url: '',
    season: season,
    episode: number,
    description: known?.overview,
    posterUrl: known?.imageUrl,
    rating: known?.rating,
    runtime: known?.runtimeMinutes,
    airedAt: known?.airDate,
  );
  final byNumber = {
    for (final episode in named)
      if (!episode.special) episode.number: episode,
  };
  final count = min(numberOfEpisodes(details, named) ?? 0, _maxAniListEpisodes);
  return List.unmodifiable([
    for (var number = 1; number <= count; number++)
      made(1, number, byNumber[number]),
    for (final episode in named)
      if (episode.special) made(0, episode.number, episode),
  ]);
}

/// More than any anime has: a wrong count must not fill the memory.
const int _maxAniListEpisodes = 9999;

/// The season of [title], a TMDB series, that the AniList [entry] linked to it
/// stands for (plan 4D, 4D-R12): the last of the seasons its page lists that
/// began no later than a month after the entry did. So the second half of a
/// season, an entry of its own on AniList, is that season.
///
/// Null, for no season, when the entry has no full start date, when it is from
/// before the first season, when no season has a date, and for a film. The
/// Specials are never it.
int? seasonOfEntry(AniListDetails entry, TmdbTitleDetails title) {
  final start = entry.startDate;
  if (start == null) return null;
  final latest = start.add(const Duration(days: 31));
  int? found;
  for (final season in tmdbSeasonsListed(title)) {
    final began = season.airDate;
    if (season.number >= 1 && began != null && !began.isAfter(latest)) {
      found = season.number;
    }
  }
  return found;
}

/// The TMDB title an AniList title is first guessed to be (Ruling 3K-9; M8):
/// ani.zip's TMDB id in [mapping], a film when AniList's [format] is
/// `MOVIE`, else a series, a format of null among them.
///
/// Null, a guess of nothing, when [mapping] is not [anilistId]'s, when it
/// gives no TMDB id, or when that id is outside 1 to 999,999,999, which no
/// history key holds (`titleKeyOf` gives none for it), so that no guess
/// reaches a key writer that would throw.
///
/// It is only a guess: TMDB numbers its films and its series apart, so a
/// wrong kind names some other real title. The title service checks it
/// against TMDB's own IMDb id before it opens it, and a key for an AniList
/// title, a bookmark's or a history row's, comes from that checked load. A
/// card may show the guess; a plan that keys by it alone records the risk.
TmdbTitle? tmdbTitleOfAniList(
  int anilistId,
  String? format,
  AniZipMapping mapping,
) {
  final tmdbId = mapping.tmdbId;
  if (mapping.anilistId != anilistId || tmdbId == null) return null;
  final guess = TmdbTitle(
    format == 'MOVIE' ? TmdbKind.movie : TmdbKind.tv,
    tmdbId,
  );
  return titleKeyOf(guess) == null ? null : guess;
}

/// Whether the AniList id of [details] fits [title], the TMDB title the entry
/// opens as (plan 3F, 3K's gate; Ruling 3F-5): whether the player may be
/// handed that id with every episode [title] plays, for the AniList tracker's
/// write and AnimeSkip's lookup. It fails closed: an unknown count is no fit,
/// and nor is a count of 0, which is no evidence of a match (Ruling 3F-52).
///
/// - **A film** fits only when AniList's own format is a film (`isMovie`), or
///   AniList knows the entry's episodes and they are exactly 1: an AniList
///   series mapped to a compilation film would otherwise have episode 1
///   written to it.
/// - **A series** fits only when exactly one of its seasons is numbered 1 or
///   more, the specials, season 0, not counted; that season's episodes are
///   known and more than 0, and AniList's are known; and TMDB's are no more
///   than AniList's. A season entry linked to the whole series would
///   otherwise put its id on every season's episodes, and an airing later
///   part, which TMDB keeps inside one long season while AniList gives it no
///   count, would take it.
bool aniListIdFits(AniListDetails details, TmdbTitleDetails title) {
  final episodes = details.episodes;
  return switch (title.kind) {
    TmdbKind.movie => details.isMovie || episodes == 1,
    TmdbKind.tv => switch ([
      for (final season in title.seasons)
        if (season.number >= 1) season.episodeCount,
    ]) {
      // One regular season, its count known and more than 0.
      [final count?] when count > 0 => episodes != null && count <= episodes,
      _ => false,
    },
  };
}

/// Runs [call] with a cancel token of its own, which [scope] cancels (Ruling
/// 3K-8; OV3 §4.7): how each metadata request a title service makes gets its
/// token.
///
/// A [scope] already cancelled throws [MetadataCancelled], and [call] is
/// never made. Otherwise a child scope of [scope] cancels a fresh token when
/// it is cancelled, so a page's pop, its Retry or a season's switch reaches
/// the request in flight; and the child is detached when [call] ends, however
/// it ends, so [scope] keeps nothing of a request that is over. So
/// `AppExtensionHttp.send` ties a request to its call's scope.
///
/// The token is the request's alone, and goes with it: the link a client
/// hangs on it (`linkCancel`) is never kept for a page's life.
Future<T> withScopeToken<T>(
  CallScope scope,
  Future<T> Function(CancelToken token) call,
) async {
  if (scope.isCancelled) throw const MetadataCancelled();
  final token = CancelToken();
  final watch = CallScope(parent: scope);
  unawaited(
    watch.whenCancelled.then((_) {
      if (!token.isCancelled) token.cancel();
    }),
  );
  try {
    return await call(token);
  } finally {
    watch.detach();
  }
}
