/// Which of a season's episodes a title page shows (plan 4C, 4C-R1 to R4 and
/// R8). Pure: it is handed the season and what the person chose, and is worked
/// out when one of these changes, never in a build.
///
/// - **Ranges.** A season is shown [kEpisodesInRange] at a time, as in v2. A
///   range is called by its episodes' own numbers, so that a season which begins
///   at 62 has "62–81". Where one of them has no number of its own, all of them
///   are called by their places in the list.
/// - **Order.** Turning it turns the open range and nothing else, as in v2.
/// - **Sub or Dub** can be switched in a season that has both (`dub_kind.dart`).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:skystream/features/title/domain/dub_kind.dart';
import 'package:skystream/features/title/domain/play_plan.dart' show PlanSeason;

/// How many episodes a page shows at a time.
const int kEpisodesInRange = 20;

/// One range of a season's episodes, as the picker lists it.
@immutable
final class EpisodeRange {
  const EpisodeRange(this.index, {required this.from, required this.to});

  /// Its place among the season's ranges, from 0.
  final int index;

  /// What its first and its last episode are called by. They are the same in a
  /// range of one.
  final int from;
  final int to;

  @override
  bool operator ==(Object other) =>
      other is EpisodeRange &&
      other.index == index &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(index, from, to);

  @override
  String toString() => 'EpisodeRange($index: $from to $to)';
}

/// What a page shows of one season.
@immutable
final class EpisodeShelf {
  const EpisodeShelf._({
    required this.episodes,
    required this.count,
    required this.kind,
    required this.ranges,
    required this.open,
    required this.ascending,
  });

  /// The shelf of a season with [episodes], which are in their order.
  ///
  /// [range] is the index of the open one; one past the last opens the last, as
  /// when a list has become shorter. [kind] is the one the person wants, where
  /// there is a choice.
  factory EpisodeShelf.of(
    List<Episode> episodes, {
    int range = 0,
    bool ascending = true,
    DubStatus? kind,
  }) {
    final all = shownOf(episodes, kind).toList(growable: false);
    final ranges = _rangesOf(all);
    final open = math.max(0, math.min(range, ranges.length - 1));
    final shown = all.sublist(
      math.min(open * kEpisodesInRange, all.length),
      math.min((open + 1) * kEpisodesInRange, all.length),
    );
    return EpisodeShelf._(
      episodes: List.unmodifiable(ascending ? shown : shown.reversed),
      count: all.length,
      kind: kindIn(episodes, kind),
      ranges: ranges,
      open: open,
      ascending: ascending,
    );
  }

  /// The shelf of [entries] that are no season's: the sources of a film or of a
  /// live channel. All of them show, as they were sent.
  factory EpisodeShelf.all(List<Episode> entries) => EpisodeShelf._(
    episodes: List.unmodifiable(entries),
    count: entries.length,
    kind: null,
    ranges: const [],
    open: 0,
    ascending: true,
  );

  /// The shelf with nothing on it.
  static const EpisodeShelf none = EpisodeShelf._(
    episodes: [],
    count: 0,
    kind: null,
    ranges: [],
    open: 0,
    ascending: true,
  );

  /// The episodes shown, in the order they are shown in.
  final List<Episode> episodes;

  /// How many the season has, of the kind that is shown.
  final int count;

  /// The kind that is shown, when the season has both and it can be switched;
  /// else null.
  final DubStatus? kind;

  /// All ranges of the season, from its first episode on, whatever the order:
  /// one when all of it is shown at once, none when it is empty.
  final List<EpisodeRange> ranges;

  /// The index of the open one.
  final int open;

  final bool ascending;

  /// Whether there is a range to pick.
  bool get hasRanges => ranges.length > 1;

  /// The range that goes on from the last episode shown, or null when that is
  /// the end: the one after the open one, or before it when the order is turned.
  EpisodeRange? get next {
    final index = ascending ? open + 1 : open - 1;
    return index < 0 || index >= ranges.length ? null : ranges[index];
  }

  static List<EpisodeRange> _rangesOf(List<Episode> all) {
    var isNumbered = true;
    for (var i = 0; i < all.length && isNumbered; i++) {
      isNumbered =
          all[i].hasNumber && (i == 0 || all[i - 1].episode <= all[i].episode);
    }
    int callOf(int place) => isNumbered ? all[place].episode : place + 1;
    return List.unmodifiable([
      for (var first = 0; first < all.length; first += kEpisodesInRange)
        EpisodeRange(
          first ~/ kEpisodesInRange,
          from: callOf(first),
          to: callOf(math.min(first + kEpisodesInRange, all.length) - 1),
        ),
    ]);
  }

  /// Its episodes have to be the very same ones: two that are equal by their
  /// address and number can have different names and pictures.
  @override
  bool operator ==(Object other) =>
      other is EpisodeShelf &&
      other.count == count &&
      other.kind == kind &&
      other.open == open &&
      other.ascending == ascending &&
      listEquals(other.ranges, ranges) &&
      episodes.indexed.every(
        (entry) =>
            identical(other.episodes.elementAtOrNull(entry.$1), entry.$2),
      );

  @override
  int get hashCode => Object.hash(count, kind, open, ascending);
}

/// Where an episode is shown: the number of its season, the kind to show there,
/// or null when it doesn't say which it is, and the index of its range.
typedef ShelfPlace = ({int season, DubStatus? kind, int range});

/// Where [episode] is shown in [seasons], with [kind] shown when it doesn't say
/// which it is; null when it isn't there.
ShelfPlace? shelfPlaceOf(
  Episode episode,
  List<PlanSeason> seasons, {
  DubStatus? kind,
}) {
  final own = episode.dubStatus == DubStatus.none ? kind : episode.dubStatus;
  for (final season in seasons) {
    final place = shownOf(
      season.episodes ?? const [],
      own,
    ).toList(growable: false).indexWhere((other) => identical(other, episode));
    if (place < 0) continue;
    return (season: season.number, kind: own, range: place ~/ kEpisodesInRange);
  }
  return null;
}
