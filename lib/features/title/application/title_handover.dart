/// What the player is handed of a TMDB series besides the episode it plays: the
/// season being played and the next one, so that Next, the end of an episode
/// and the player's own list work as in a provider's series (plan 4D, 4D-R15).
library;

import 'package:collection/collection.dart' show IterableExtension;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/extensions/title_service.dart' show TmdbOrigin;
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/domain/air_date.dart';

/// The episodes the player is handed, and whether the series goes on after the
/// last of them (`PlayerLaunch.moreEpisodes`).
typedef HandedEpisodes = ({List<Episode> episodes, bool moreEpisodes});

/// What the player is handed as [played] opens, of what the page has of the
/// series' [seasons] by then: nothing is waited for. Null for a title that
/// isn't TMDB's, and while the season of [played] isn't here.
///
/// - **The episodes** are those of the season being played and of the next one
///   that have aired by [now], each with the address the page has it by, the
///   history's key. [played] itself is always among them.
/// - **The series goes on** when a season after those has something aired. One
///   that isn't here may have, so the player is told that it goes on: the end of
///   the list is then not taken for the end of the series.
/// - **The Specials** are nobody's next season, and have none. A series that has
///   seasons beside them isn't over with the last Special.
HandedEpisodes? handedEpisodesOf(
  TitleSeasonsState seasons,
  Episode played, {
  required DateTime now,
}) {
  final TitleSeasonsState(:title, :numbers, :here) = seasons;
  if (title.origin is! TmdbOrigin) return null;
  final season = seasonNumberIn(numbers, played);
  final own = here[season];
  if (own == null) return null;
  final episodes = [
    for (final episode in own)
      if (episode == played || hasAired(episode, now)) episode,
  ];
  final next = _seasonAfter(numbers, season);
  if (next == null) {
    return (
      episodes: episodes,
      moreEpisodes: season == 0 && numbers.any((number) => number > 0),
    );
  }
  for (final number in numbers.where((number) => number >= next)) {
    final aired = here[number]?.where((episode) => hasAired(episode, now));
    if (aired == null) return (episodes: episodes, moreEpisodes: true);
    if (number == next) {
      episodes.addAll(aired);
    } else if (aired.isNotEmpty) {
      return (episodes: episodes, moreEpisodes: true);
    }
  }
  return (episodes: episodes, moreEpisodes: false);
}

/// The season to ask for ahead of a press, so that the player has it when what
/// was pressed ends: the one after the season of [episode], which Play plays,
/// then the one after [open], whose episodes can be pressed. The player's list is
/// made once, so whoever starts a season at its first episode goes on by this
/// too. Null when both are here, failed or were missed, while the season before
/// isn't here, and for a title that isn't TMDB's.
int? seasonToHaveReady(
  TitleSeasonsState seasons,
  Episode episode, {
  int? open,
}) {
  final TitleSeasonsState(:title, :numbers, :here, :failed, :missed) = seasons;
  if (title.origin is! TmdbOrigin) return null;
  for (final season in {seasonNumberIn(numbers, episode), ?open}) {
    if (!here.containsKey(season)) continue;
    final next = _seasonAfter(numbers, season);
    if (next != null &&
        !here.containsKey(next) &&
        !failed.containsKey(next) &&
        !missed.contains(next)) {
      return next;
    }
  }
  return null;
}

/// The season after [season] in [numbers], which are ascending with the
/// Specials last: null after the last one, and after the Specials.
int? _seasonAfter(List<int> numbers, int season) =>
    season == 0 ? null : numbers.firstWhereOrNull((number) => number > season);
