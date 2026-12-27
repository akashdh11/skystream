/// Which of a title's episodes a list from the web means (batch 2, part D): one that
/// marks those that aren't part of the story, or one that names them.
///
/// **Another episode's mark is worse than none.** A list numbers its episodes from 1
/// straight through, and is one of the whole show or of a single season; a title comes
/// in seasons, in one, or numbered through, and a site may cut them as it likes. So a
/// list counts for a season only where something says that they are the same: the days
/// the episodes aired on, and where nobody gave any, how many there are.
library;

import 'package:collection/collection.dart'
    show IterableExtension, IterableIntegerExtension;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show EpisodeKind, FillerList;
import 'package:skystream/common/search/search_words.dart' show searchWords;
import 'package:skystream/common/search/title_closeness.dart' show bareNameOf;
import 'package:skystream/features/title/domain/air_date.dart' show airsAt;

/// The name of a show called [title] as animefillerlist.com has it in an address: its
/// words with a hyphen between each two, without a season or a year that a site wrote
/// behind it. Null where it isn't all in Latin letters.
String? showNameInAddress(String title) {
  final words = searchWords(
    // First of all: taking a season off cuts a name into its words.
    bareNameOf(title.replaceAll(_apostrophe, ''), isFilm: false),
  );
  return words.isNotEmpty && words.every(_latin.hasMatch)
      ? words.join('-')
      : null;
}

final _apostrophe = RegExp("['\u2019\u02BC`]");
final _latin = RegExp(r'^[a-z0-9]+$');

/// The marks of a season's episodes, by the season and the number that its source
/// gives them.
typedef SeasonFillers = Map<(int, int), EpisodeKind>;

/// The least episodes whose days are compared before they say anything.
const int _leastDays = 3;

/// How many days two may name one episode's day apart: Japan is ahead of most, and
/// late at night belongs to the day before for some.
const int _daysApart = 3;

/// How many episodes of a show that still runs a site may not have yet.
const int _mostMissing = 3;

/// What [list] says of the seasons it fits, by their number: nothing of one that it
/// has no mark in, and no season that it doesn't surely mean.
///
/// [here] are the seasons whose episodes are here, 0 for the Specials, which no list
/// has. [counts] is how many episodes a season has, for those that aren't here.
///
/// - **By their days,** where three or more of a season's episodes have one in both:
///   four of five have to be the same. An episode whose own day is another has no
///   mark all the same.
/// - **By their number,** where none of the seasons has days: the title's seasons
///   together have as many episodes as the list, or at most [_mostMissing] fewer
///   while the show still [runs][FillerList.runsAt].
///
/// An episode that came without its number may be any, and ends it.
Map<int, SeasonFillers> fillersIn(
  FillerList list, {
  required Map<int, List<Episode>> here,
  required DateTime now,
  Map<int, int> counts = const {},
}) => {
  for (final MapEntry(key: number, value: (season, offset)) in _fitOf(
    list,
    here: here,
    now: now,
    counts: counts,
  ).seasons.entries)
    number: season.marksOf(list, offset),
};

/// What number each of a title's episodes has in [list], for the seasons that it
/// fits as in [fillersIn]. The episodes are known as themselves, since two can be
/// equal.
///
/// Where nothing else says it, no days and no count, a list that surely
/// [beginsHere], where the title does, has the first season's episodes under their
/// own numbers, also when a site lacks some of them. Unless it [trustsCount], days
/// alone say it.
Map<Episode, int> numbersIn(
  FillerList list, {
  required Map<int, List<Episode>> here,
  required DateTime now,
  required bool beginsHere,
  required bool trustsCount,
}) {
  final (:seasons, :hasDays) = _fitOf(list, here: here, now: now);
  final numbers = Map<Episode, int>.identity();
  if (!hasDays && !trustsCount) return numbers;
  for (final (season, offset) in seasons.values) {
    numbers.addAll(season.numbersIn(list, offset));
  }
  if (numbers.isNotEmpty || hasDays || !beginsHere) return numbers;
  final shown = here.keys.where((number) => number > 0);
  final first = _Season.of(
    here[1] ?? (shown.length == 1 ? here[shown.single]! : const []),
    isWhole: false,
  );
  if (first == null || first.first != 1 || !first.mayBe(list, 0)) {
    return numbers;
  }
  return numbers..addAll(first.numbersIn(list, 0));
}

/// The seasons that [list] fits, each with how far its numbers are ahead of the
/// season's, and whether days were there to compare: then they alone say it.
({Map<int, (_Season, int)> seasons, bool hasDays}) _fitOf(
  FillerList list, {
  required Map<int, List<Episode>> here,
  required DateTime now,
  Map<int, int> counts = const {},
}) {
  const none = (seasons: <int, (_Season, int)>{}, hasDays: false);
  final seasons = {
    for (final MapEntry(key: number, value: episodes) in here.entries)
      if (number > 0) number: ?_Season.of(episodes),
  };
  if (seasons.isEmpty) return none;
  final numbers = {
    ...here.keys,
    ...counts.keys,
  }.where((number) => number > 0).sorted((a, b) => a - b);

  // How many episodes come before each season, until one that nobody can count.
  final before = <int, int>{};
  int? sum = 0;
  for (final number in numbers) {
    if (sum == null) break;
    before[number] = sum;
    // What isn't out yet is in no list, and only the last season can have such.
    final count = seasons[number]?.length ?? counts[number];
    sum = count == null ? null : sum + count;
  }

  final byDay = <int, (_Season, int)>{};
  var hasDays = false;
  for (final MapEntry(key: number, value: season) in seasons.entries) {
    final offsets = {
      if (before[number] case final passed?) passed - season.first + 1,
      // The list is of this season alone, or it is numbered through.
      1 - season.first,
      0,
      ?season.offsetByDay(list),
    };
    for (final offset in offsets) {
      if (!season.hasDaysIn(list, offset)) continue;
      hasDays = true;
      if (!season.mayBe(list, offset)) continue;
      byDay[number] = (season, offset);
      break;
    }
  }
  if (hasDays) return (seasons: byDay, hasDays: true);

  final isWhole =
      numbers.every(seasons.containsKey) &&
      numbers.length == here.keys.where((number) => number > 0).length;
  if (!isWhole || sum == null) return none;
  final missing = list.count - sum;
  if (missing != 0 &&
      !(missing > 0 && missing <= _mostMissing && list.runsAt(now))) {
    return none;
  }
  final found = <int, (_Season, int)>{};
  for (final MapEntry(key: number, value: season) in seasons.entries) {
    final passed = before[number]!;
    // Each season starts at 1 again, or goes on where the last one ended.
    if (season.first != 1 && season.first != passed + 1) return none;
    found[number] = (season, passed - season.first + 1);
  }
  return (seasons: found, hasDays: false);
}

/// A season's episodes, all of which have a number.
final class _Season {
  _Season._(this._episodes, this.first, this.length);

  /// Null where one has no number, or, in one that has to be [isWhole], where some
  /// are left out.
  static _Season? of(List<Episode> episodes, {bool isWhole = true}) {
    if (episodes.isEmpty || episodes.any((episode) => !episode.hasNumber)) {
      return null;
    }
    // A Sub and a Dub have the same.
    final numbers = {for (final episode in episodes) episode.episode};
    final first = numbers.min, last = numbers.max;
    if (first < 1 || isWhole && last - first + 1 != numbers.length) return null;
    return _Season._(episodes, first, numbers.length);
  }

  final List<Episode> _episodes;
  final int first;
  final int length;

  /// The days they aired on, by number, as far as somebody gave them.
  late final Map<int, int> _days = {
    for (final episode in _episodes)
      if (airsAt(episode) case final at?) episode.episode: FillerList.dayOf(at),
  };

  static bool _isSameDay(int one, int other) =>
      (one - other).abs() <= _daysApart;

  /// How far the list's numbers are ahead of these, by the first episode whose day it
  /// has, or null.
  int? offsetByDay(FillerList list) {
    for (final MapEntry(key: number, value: day) in _days.entries) {
      final its = list.airDays.entries
          .where((entry) => _isSameDay(entry.value, day))
          .sorted(
            (a, b) => (a.value - day).abs().compareTo((b.value - day).abs()),
          )
          .firstOrNull;
      if (its != null) return its.key - number;
    }
    return null;
  }

  /// Whether enough of its days are in the list too to say anything.
  bool hasDaysIn(FillerList list, int offset) =>
      _compare(list, offset).compared >= _leastDays;

  /// Whether the days say that these are the list's, or say nothing.
  bool mayBe(FillerList list, int offset) {
    final (:compared, :same) = _compare(list, offset);
    return compared < _leastDays || same * 5 >= compared * 4;
  }

  ({int compared, int same}) _compare(FillerList list, int offset) {
    var compared = 0, same = 0;
    for (final MapEntry(key: number, value: day) in _days.entries) {
      if (list.airDays[number + offset] case final its?) {
        compared++;
        if (_isSameDay(its, day)) same++;
      }
    }
    return (compared: compared, same: same);
  }

  SeasonFillers marksOf(FillerList list, int offset) => Map.unmodifiable({
    for (final MapEntry(key: episode, value: number) in numbersIn(
      list,
      offset,
    ).entries)
      (episode.season, episode.episode): ?list.kinds[number],
  });

  /// The number of each of its episodes in the list, as far as it goes: of none whose
  /// own day is another one.
  Map<Episode, int> numbersIn(FillerList list, int offset) =>
      Map<Episode, int>.identity()..addEntries([
        for (final episode in _episodes)
          if (episode.episode + offset case final number
              when number >= 1 &&
                  number <= list.count &&
                  _isItsDay(list, episode.episode, offset))
            MapEntry(episode, number),
      ]);

  bool _isItsDay(FillerList list, int number, int offset) =>
      switch ((_days[number], list.airDays[number + offset])) {
        (final own?, final its?) => _isSameDay(own, its),
        _ => true,
      };
}
