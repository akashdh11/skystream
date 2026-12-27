/// TMDB's scores for the episodes that an extension sent without one (batch 2,
/// part C).
///
/// **Another episode's score is worse than none.** That the title is TMDB's is known
/// by now (`TitleAddition`); here it is about its seasons, which a site may cut
/// otherwise: the second half of a season as a season of its own, or a later season
/// as a title of its own. So the numbers have to say that it is the same season, and
/// in doubt there is no score.
library;

import 'package:collection/collection.dart' show IterableExtension;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show TmdbEpisode, TmdbSeasonDetails;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/search/title_closeness.dart' show seasonIn;

/// The scores of a season's episodes, by their number.
typedef EpisodeScores = Map<int, double>;

/// The least people a score is of that is shown.
const int kLeastVotes = 5;

/// How long after an episode aired a site may still not have it.
const Duration _late = Duration(days: 14);

/// Whether [episode] came with a score of its own.
bool hasScore(Episode episode) => (episode.rating ?? 0) >= 0.1;

/// Which of TMDB's seasons [season] of [title] is, by what is known without asking,
/// or null when it isn't sure, or when none of its episodes needs a score. [own] are
/// the title's seasons, 0 for its Specials, and [known] is what TMDB has of it.
///
/// - The Specials never are: everybody numbers those in a way of their own.
/// - A title that is an anime's own entry has one season, the one [known] says that
///   it stands for.
/// - Any other that has one season, called the first, has to have begun when the show
///   did: a site can send the whole show's number with a later season. Where its
///   name says a season, that is the one its episodes have to be in.
/// - Every season before it has to have as many episodes as TMDB's: else the two
///   don't count their seasons alike.
int? scoredSeasonOf(
  LoadedTitle title,
  int season,
  Map<int, List<Episode>> own,
  TmdbAddition known,
) {
  final episodes = own[season] ?? const <Episode>[];
  if (season < 1 || episodes.every(hasScore)) return null;
  final theirs = {for (final facts in known.facts.seasons) facts.number: facts};
  bool mayBe(int number) =>
      (theirs[number]?.episodeCount ?? 0) >= _numbersOf(episodes).length;

  final isOnly = !own.keys.any((number) => number > 0 && number != season);
  if (known.entry case (season: final stands)) {
    return isOnly && stands != null && mayBe(stands) ? stands : null;
  }
  final said = seasonIn(title.item.title);
  if (said != null && (said.season != 1 || said.part != null)) {
    return isOnly && said.season == season && said.part == null && mayBe(season)
        ? season
        : null;
  }
  if (isOnly && season == 1) {
    final its = title.item.year, began = theirs[1]?.airDate?.year;
    if (its == null || began == null || (its - began).abs() > 1) return null;
  }
  for (final MapEntry(key: number, value: before) in own.entries) {
    if (number < 1 || number >= season) continue;
    final numbers = _numbersOf(before);
    if (numbers.isEmpty ||
        numbers.last - numbers.first + 1 != theirs[number]?.episodeCount) {
      return null;
    }
  }
  return mayBe(season) ? season : null;
}

/// The scores of [own], an extension's season, that [theirs] has at [now], or none
/// where the numbers don't say that the two are one season:
///
/// - **by their numbers,** where both begin at the same one, TMDB has each of [own],
///   and [own] ends where TMDB's do. It may lack the last ones where those have aired
///   in the last [_late] or are still to come;
/// - **by their order,** where they are numbered otherwise, one straight through all
///   seasons, and are as many, with none left out.
///
/// An episode that came with its number unknown may be any, and ends it.
EpisodeScores scoresIn(
  Iterable<Episode> own,
  TmdbSeasonDetails theirs, {
  required DateTime now,
}) {
  final numbers = _numbersOf(own);
  if (numbers.isEmpty || own.any((episode) => !episode.hasNumber)) {
    return const {};
  }
  final byNumber = {
    for (final episode in theirs.episodes) episode.number: episode,
  };
  final known = byNumber.keys.sorted((a, b) => a - b);
  if (known.isEmpty) return const {};
  bool isMissed(TmdbEpisode episode) =>
      episode.number > numbers.last &&
      (episode.airDate?.isBefore(now.subtract(_late)) ?? false);
  bool isWhole(List<int> numbers) =>
      numbers.last - numbers.first + 1 == numbers.length;

  final int apart;
  if (numbers.first == known.first && numbers.every(byNumber.containsKey)) {
    if (theirs.episodes.any(isMissed)) return const {};
    apart = 0;
  } else if (numbers.length == known.length &&
      isWhole(numbers) &&
      isWhole(known)) {
    apart = known.first - numbers.first;
  } else {
    return const {};
  }
  return Map.unmodifiable({
    for (final number in numbers)
      if (byNumber[number + apart]
          case TmdbEpisode(:final rating?, :final votes)
          when votes >= kLeastVotes)
        number: rating,
  });
}

/// The numbers of [episodes], each once, ascending. A Sub and a Dub have the same.
List<int> _numbersOf(Iterable<Episode> episodes) => {
  for (final episode in episodes)
    if (episode.hasNumber) episode.episode,
}.sorted((a, b) => a - b);
