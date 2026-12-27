import 'dart:math' show max, min;

import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, kTmdbItemSource;

/// How a title numbers an episode, as far as a tracker has to know. Only the
/// whole title says it, by its list and its source, and a report that waits has
/// neither.
///
/// - `lookedUpFit`: what [lookedUpIdsFit] says.
/// - `overall`: what [overallNumberOf] says.
/// - `byTmdb`: whether season and number are TMDB's.
typedef EpisodeNumbering = ({bool lookedUpFit, int? overall, bool byTmdb});

/// The [EpisodeNumbering] of [episode] in [item], null for a film. Judge it
/// while [item] is whole.
EpisodeNumbering numberingOf(MultimediaItem item, Episode? episode) => (
  lookedUpFit: lookedUpIdsFit(item, episode),
  overall: overallNumberOf(item, episode),
  byTmdb: item.source == kTmdbItemSource,
);

/// The sites that keep each season of a title as an entry of its own. Simkl
/// and Trakt are told the season with the episode.
const Set<String> _seasonSites = {'mal', 'anilist'};

/// A title's tracker ids with a lookup's added: the title's own win. A
/// source's MAL and AniList ids name the season it is, where a lookup by IMDb
/// or TMDB id (Simkl's) names the series, so its ids only fill the gaps, and
/// these two only when they name the episode: [lookedUpFit], as
/// [lookedUpIdsFit] judged it.
Map<String, String> withLookedUpIds(
  Map<String, String>? own,
  Map<String, String> lookedUp, {
  required bool lookedUpFit,
}) => {
  for (final MapEntry(:key, :value) in lookedUp.entries)
    if (lookedUpFit || !_seasonSites.contains(key)) key: value,
  ...?own,
};

/// Whether [item] brings an id of its own for [site], which
/// [withLookedUpIds] keeps before a looked-up one.
bool hasOwnId(MultimediaItem item, String site) => item.syncData?[site] != null;

/// Whether the MAL and AniList ids a lookup gives for [item] name [episode],
/// null for a film.
///
/// Both sites keep every season as an entry of its own, and a looked-up id is
/// the first season's. A write there replaces what was watched and can't be
/// undone from the app, so a doubt is a no. Judge it while [item] is whole:
/// its list says how it is numbered.
///
/// - **A film, and season 1:** they do.
/// - **Season 0:** they don't where the source numbers its seasons, as TMDB
///   does, and a list with a season above 0: it is a special there. Elsewhere
///   0 only says that no season was given, and they do.
/// - **A later season:** they do only when the seasons are numbered straight
///   through, as TMDB numbers One Piece's (season 2 is 62 to 77). Where each
///   starts over, season 2's episode 4 is not the first entry's. In the list,
///   the season's lowest number is then above those of every earlier season
///   (the specials are none) and above 1. A title without a list, as one of
///   TMDB's that no page handed over, goes by [Episode.seasonStart], which is
///   then above 1.
bool lookedUpIdsFit(MultimediaItem item, Episode? episode) {
  if (episode == null || episode.season == 1) return true;
  final list = item.episodes ?? const <Episode>[];
  if (episode.season < 1) {
    return item.source != kTmdbItemSource &&
        !list.any((listed) => listed.season > 0);
  }
  if (list.isEmpty) return (episode.seasonStart ?? 0) > 1;
  int? start;
  var earlier = 1;
  for (final listed in list) {
    if (listed.season == episode.season) {
      start = min(start ?? listed.episode, listed.episode);
    } else if (listed.season > 0 && listed.season < episode.season) {
      earlier = max(earlier, listed.episode);
    }
  }
  return start != null && start > earlier;
}

/// The number of [episode] when all seasons of [item] are counted as one, or null
/// where nobody can tell, and for an episode of the first season or a special.
///
/// Some services have as one season what a source has as several: 28 episodes and
/// 10 there are 38 here, and season 2's first is the 29th. A number that is wrong
/// would mark another episode, so a doubt is a null: every earlier season has to
/// be in the list, each numbered from 1 without a gap, and the episode's own from
/// 1 as well. Where the source numbers its seasons straight through, the number is
/// the episode's own.
int? overallNumberOf(MultimediaItem item, Episode? episode) {
  if (episode == null || episode.season < 2 || !episode.hasNumber) return null;
  if (lookedUpIdsFit(item, episode)) return episode.episode;
  final seasons = <int, Set<int>>{};
  for (final listed in item.episodes ?? const <Episode>[]) {
    if (listed.season < 1 || listed.season > episode.season) continue;
    if (!listed.hasNumber) return null;
    (seasons[listed.season] ??= {}).add(listed.episode);
  }
  if (!(seasons[episode.season]?.contains(1) ?? false)) return null;
  var before = 0;
  for (var season = 1; season < episode.season; season++) {
    final numbers = seasons[season];
    // None of them is below 1, so the highest is their count only without a gap.
    if (numbers == null || numbers.reduce(max) != numbers.length) return null;
    before += numbers.length;
  }
  return before + episode.episode;
}
