/// Fetching intro/outro skip segments for the episode or the film being played.
///
/// Engine-agnostic: it returns a sanitized [SkipSegment] list and never touches
/// a player. Both sources are crowdsourced, and each is asked only where somebody has
/// switched it on. So the common answer is an empty list, and every caller must treat
/// that as normal rather than as a failure.
library;

import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;

import '../../../common/browse/item_for_all.dart' show isPlayedForAll;
import '../../../common/data/data_providers.dart' show preferencesProvider;
import '../../../common/extensions/title_kind.dart' show areCopiesOfOne;
import '../../../common/metadata/title_ids.dart' show TitleIds, sentImdbIdOf;
import '../../../common/search/title_closeness.dart' show seasonIn;
import '../../../common/tracking/watch_tracker.dart' show watchTrackerProvider;
import '../../skip/skip.dart'
    show SkipSegment, animeSkipServiceProvider, introDbServiceProvider;
import 'stream_resolver.dart' show ProviderReader;

/// Reads intro/outro segments for [episode] of [item], or for the film that [item]
/// is when that is null.
///
/// AnimeSkip *replaces* rather than appends to IntroDB's answer when it has
/// one: it is title-specific where IntroDB is crowd-averaged, so mixing the two
/// produces overlapping segments that fight each other.
///
/// IntroDB is told of an episode of a series with an IMDb id ([_atIntroDb]), and
/// about nothing else. A film has marks only at AnimeSkip, and nobody is asked about
/// one that brings no AniList id: its title's page looks that up for an anime's, and
/// any other film is none of theirs. Nobody is asked about a channel, nor told of a
/// title that may be for adults ([isPlayedForAll]).
///
/// Returns an empty list on any failure. A missing segment is a missing
/// convenience, never a reason to disturb playback.
Future<List<SkipSegment>> fetchSkipSegments({
  required ProviderReader read,
  required MultimediaItem item,
  required Episode? episode,
  double? durationSeconds,
}) async {
  if (episode == null) return _ofFilm(read, item, durationSeconds);
  if (item.contentType == MultimediaContentType.livestream) return const [];
  final preferences = read(preferencesProvider);
  final atIntroDb = preferences.peek(PrefKeys.introDbIntegrationEnabled)
      ? _atIntroDb(item, episode)
      : null;
  final wantsAnimeSkip = preferences.peek(PrefKeys.animeSkipIntegrationEnabled);
  if (atIntroDb == null && !wantsAnimeSkip) return const [];

  // All that is needed is read before the first wait: the player may be gone after it.
  final introDb = read(introDbServiceProvider);
  final animeSkip = read(animeSkipServiceProvider);
  final tracker = read(watchTrackerProvider);
  try {
    if (!await isPlayedForAll(read, item)) return const [];
  } catch (e) {
    // What it says of itself can't be read, which counts as a yes.
    if (kDebugMode) debugPrint('Skip lookup: not asked (${e.runtimeType})');
    return const [];
  }

  final segments = <SkipSegment>[];

  if (atIntroDb case (:final imdbId, :final season, :final number)) {
    try {
      segments.addAll(
        await introDb.getSkipSegments(
          imdbId: imdbId,
          season: season,
          episode: number,
          duration: durationSeconds?.round(),
        ),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('IntroDB skip lookup failed: $e');
    }
  }

  if (wantsAnimeSkip) {
    try {
      final anilistId =
          _anilistId(item) ??
          int.tryParse(await tracker.lookUpAniListId(item, episode) ?? '');
      final anime = anilistId == null
          ? const <SkipSegment>[]
          : await animeSkip.getSkipSegments(
              anilistId: anilistId,
              title: item.title,
              season: _seasonOf(episode),
              episode: episode.episode > 0 ? episode.episode : 1,
              duration: durationSeconds?.round(),
            );
      if (anime.isNotEmpty) {
        // Title-specific data beats the crowd average outright.
        segments
          ..clear()
          ..addAll(anime);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('AnimeSkip lookup failed: $e');
    }
  }

  return SkipSegment.sanitize(segments, durationSec: durationSeconds);
}

/// Which episode [episode] of [item] is at IntroDB, or null for none that is theirs.
///
/// They go by the IMDb id of a series, and count its seasons and episodes from 1 as the
/// whole show does. Under another number an episode would get the intro of another one,
/// so nobody is asked in doubt: about an entry that has only its place in the list, a
/// Special, or one of a title that is a season of a show ([_countsAsItsShow]).
({String imdbId, int season, int number})? _atIntroDb(
  MultimediaItem item,
  Episode episode,
) {
  final imdbId = sentImdbIdOf(item);
  if (imdbId == null ||
      !_imdbId.hasMatch(imdbId) ||
      !_isSeries(item) ||
      !episode.hasNumber ||
      TitleIds.isSpecial(item, episode) ||
      !_countsAsItsShow(item, episode)) {
    return null;
  }
  return (imdbId: imdbId, season: _seasonOf(episode), number: episode.episode);
}

/// An IMDb id as IntroDB takes one. Some extensions send a 0, or something else.
final _imdbId = RegExp(r'^tt\d{7,}$');

/// In a list without seasons all are of the first.
int _seasonOf(Episode episode) => episode.season > 0 ? episode.season : 1;

/// Whether [item] is a series, also one that its extension gave another kind. A film can
/// come with an episode too: as a show of one, or in several copies.
bool _isSeries(MultimediaItem item) => switch (item.contentType) {
  MultimediaContentType.series || MultimediaContentType.anime => true,
  MultimediaContentType.livestream => false,
  MultimediaContentType.movie ||
  MultimediaContentType.other => switch (item.episodes) {
    final entries? => entries.length > 1 && !areCopiesOfOne(entries),
    null => false,
  },
};

/// Whether the seasons of [item] are those of the whole show, as TMDB's are.
///
/// A title of an extension can be one season of it that counts from 1 again, and bring
/// the show's IMDb id all the same: its name says so, "Season 3 Part 2", or it is of a
/// site that keeps each season of an anime as a title of its own.
bool _countsAsItsShow(MultimediaItem item, Episode episode) {
  if (item.source == kTmdbItemSource) return true;
  if (_ofAnimeSite.hasMatch(item.url)) return false;
  return switch (seasonIn(item.title)) {
    null => true,
    (:final season, :final part) =>
      part == null && season == _seasonOf(episode),
  };
}

/// The id of a title that an add-on has from one of the anime sites.
final _ofAnimeSite = RegExp(
  '^(kitsu|mal|anidb|anilist):',
  caseSensitive: false,
);

Future<List<SkipSegment>> _ofFilm(
  ProviderReader read,
  MultimediaItem item,
  double? durationSeconds,
) async {
  final anilistId = _anilistId(item);
  // An unnamed video and a channel can come without an episode too.
  if (anilistId == null ||
      item.contentType != MultimediaContentType.movie ||
      !read(preferencesProvider).peek(PrefKeys.animeSkipIntegrationEnabled)) {
    return const [];
  }
  try {
    final service = read(animeSkipServiceProvider);
    if (!await isPlayedForAll(read, item)) return const [];
    // What its page says is in minutes.
    final seconds = durationSeconds?.round() ?? (item.duration ?? 0) * 60;
    final segments = await service.getFilmSkipSegments(
      anilistId: anilistId,
      title: item.title,
      duration: seconds > 0 ? seconds : null,
    );
    return SkipSegment.sanitize(segments, durationSec: durationSeconds);
  } catch (e) {
    if (kDebugMode) debugPrint('AnimeSkip lookup failed: $e');
    return const [];
  }
}

/// The AniList id, if this title has one recorded under any of the three key
/// spellings plugins use.
int? _anilistId(MultimediaItem item) {
  final sync = item.syncData;
  if (sync == null) return null;
  final raw = sync['anilist'] ?? sync['anilistId'] ?? sync['anilist_id'];
  return raw == null ? null : int.tryParse(raw.toString());
}

/// The segment covering [position], if any.
///
/// Segments are sorted and non-overlapping after [SkipSegment.sanitize], so the
/// first match is the only match.
SkipSegment? segmentAt(List<SkipSegment> segments, Duration position) {
  final seconds = position.inMilliseconds / 1000.0;
  for (final segment in segments) {
    if (seconds >= segment.startTime && seconds < segment.endTime) {
      return segment;
    }
  }
  return null;
}
