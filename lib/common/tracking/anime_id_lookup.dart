/// The ids of an anime whose source sent none: AniList's and MyAnimeList's.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show SimklIds, TrackerFailure, TrackerTitle;
import 'package:skystream/common/tracking/tracker_clients.dart'
    show simklClientProvider;

part 'anime_id_lookup.g.dart';

/// Gives the AniList id of the anime with this IMDb id, a film or a series as
/// [isFilm] says, or null for one it doesn't know, for one of the other kind, for a
/// title that is no anime, and when it can't ask.
///
/// By the IMDb id alone: TMDB counts films and shows apart, so its number can be
/// two titles'. A series of several seasons is several entries at AniList, and
/// the id is the first one's.
typedef AnimeIdLookup = Future<int?> Function(
  String imdbId, {
  required bool isFilm,
});

/// Gives MyAnimeList's id of the anime series with this IMDb id, and null as
/// [AnimeIdLookup] does.
typedef MalIdLookup = Future<int?> Function(String imdbId);

/// Looks an anime's AniList id up at Simkl, which knows a title by the ids of
/// every service, for the service that skips intros (plan 4D, 4D-R13). Nobody has
/// to be signed in there: it is asked in the name of the app's own older version,
/// and once Simkl refuses that for good, this knows no anime any more. The trackers
/// look ids up for themselves as they need them (`TrackerTeller`).
@Riverpod(keepAlive: true)
AnimeIdLookup animeIdLookup(Ref ref) =>
    (imdbId, {required isFilm}) async => int.tryParse(
      (await _idsOf(
            ref,
            isFilm
                ? TrackerTitle.film(imdbId: imdbId)
                : TrackerTitle.series(imdbId: imdbId),
          ))?.anilist ??
          '',
    );

/// The same for MyAnimeList's id, by which the filler episodes are known (batch 2,
/// part D).
@Riverpod(keepAlive: true)
MalIdLookup malIdLookup(Ref ref) =>
    (imdbId) async => int.tryParse(
      (await _idsOf(ref, TrackerTitle.series(imdbId: imdbId)))?.mal ?? '',
    );

Future<SimklIds?> _idsOf(Ref ref, TrackerTitle title) async {
  try {
    return await ref.read(simklClientProvider).lookUp(title);
  } on TrackerFailure {
    // The client has said why in the log.
    return null;
  }
}
