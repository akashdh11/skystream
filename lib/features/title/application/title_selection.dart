import 'dart:async' show Timer;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, TitleTarget;
import 'package:skystream/common/extensions/title_facts.dart' show SeasonFacts;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/domain/dub_kind.dart' show shownOf;

part 'title_selection.g.dart';

/// The episodes a person has ticked on one page, to do something with all of
/// them.
///
/// An episode is known by itself, not by `==`: a Sub and its Dub are two.
@immutable
final class TitleSelection {
  const TitleSelection._(this.episodes, {this.asking, this.isWaiting = false});

  /// Those that are ticked.
  final Set<Episode> episodes;

  /// The season that is being asked for so that it can be ticked, once that has
  /// taken a while, or null.
  final int? asking;

  /// Whether a season is asked for so that it can be ticked, from the press on:
  /// more is ticked as it comes.
  final bool isWaiting;

  int get count => episodes.length;

  bool has(Episode episode) => episodes.contains(episode);
}

/// What "Select all" ticks when it is pressed now (plan 4E, 4E-R4).
@immutable
sealed class SelectAll {
  const SelectAll();

  /// What it is on a page with [seasons], of which [shelf] shows one, while
  /// [selection] is ticked.
  factory SelectAll.of(
    TitleSelection selection, {
    required TitleSeasonsState seasons,
    required TitleShelfState shelf,
  }) {
    final open = _openOf(seasons, shelf);
    if (open.isEmpty) return const SelectNothing();
    if (!open.every(selection.has)) return const SelectSeason();
    final here = seasons.here;
    final isAllHere = seasons.numbers.every(here.containsKey);
    if (isAllHere && here.values.every((its) => its.every(selection.has))) {
      return const SelectNothing();
    }
    final facts = {
      for (final season
          in seasons.title.facts?.seasons ?? const <SeasonFacts>[])
        season.number: season.episodeCount,
    };
    var count = 0;
    for (final number in seasons.numbers) {
      final its = here[number]?.length ?? facts[number];
      if (its == null) return const SelectTitle(null);
      count += its;
    }
    return SelectTitle(count);
  }
}

/// The open season, all its ranges, in the open kind, Sub or Dub.
final class SelectSeason extends SelectAll {
  const SelectSeason();
}

/// Every season, the Specials too, and both kinds: [count] episodes, or null
/// when a season that isn't here doesn't say how many it has.
final class SelectTitle extends SelectAll {
  const SelectTitle(this.count);

  final int? count;

  @override
  bool operator ==(Object other) =>
      other is SelectTitle && other.count == count;

  @override
  int get hashCode => count.hashCode;
}

/// There is nothing left to tick, or nothing here yet.
final class SelectNothing extends SelectAll {
  const SelectNothing();
}

/// The open season in the open kind, without its range.
Iterable<Episode> _openOf(TitleSeasonsState seasons, TitleShelfState shelf) =>
    shownOf(seasons.here[shelf.season] ?? const [], shelf.shown.kind);

/// The episodes ticked on one page (plan 4E, 4E-R3 and 4E-R4). Null while
/// nobody selects.
///
/// - **It starts** from the button with nothing ticked, or from an episode's
///   menu with that one ticked. The second kind ends with its last tick.
/// - **Ticks stay** through another season, range, order or kind.
/// - **It ends** by [end], and with a title loaded anew, whose episodes are
///   others.
@riverpod
class TitleSelecting extends _$TitleSelecting {
  /// How long after the open season was ticked a press doesn't yet take the
  /// whole title: a double press means once.
  static const Duration _twice = Duration(milliseconds: 500);

  /// How long a season may take before it is said that it is asked for.
  static const Duration _quiet = Duration(milliseconds: 500);

  /// Whether it ends when nothing is ticked any more.
  bool _endsEmpty = false;

  /// The one that was pressed last: where [reach] begins.
  Episode? _from;

  /// When [all] ticked the open season.
  DateTime? _seasonAt;

  /// Counts what has been begun and ended, so that a season that comes later
  /// ticks nothing in another selection.
  var _turn = 0;
  bool _asks = false;
  Timer? _wait;

  @override
  TitleSelection? build(TitleTarget target, Object routeKey) {
    ref.watch(titleSeasonsProvider(target, routeKey).select((it) => it?.title));
    ref.onDispose(() => _wait?.cancel());
    _reset();
    return null;
  }

  void _reset() {
    _turn++;
    _asks = false;
    _wait?.cancel();
    _wait = null;
    _from = null;
    _seasonAt = null;
  }

  TitleSeasonsState? get _seasons =>
      ref.read(titleSeasonsProvider(target, routeKey));

  /// Begins, with [from] ticked when it came from that one's menu. Nothing on a
  /// page without a series, or while one goes on.
  void start({Episode? from}) {
    if (state != null || _seasons?.kind != TitleKind.series) return;
    _reset();
    _endsEmpty = from != null;
    _from = from;
    _show({?from});
  }

  /// Ends, and forgets every tick.
  void end() {
    if (state == null) return;
    _reset();
    state = null;
  }

  /// Ticks [episode], or takes its tick away.
  void toggle(Episode episode) {
    final now = state;
    if (now == null) return;
    _from = episode;
    final ticked = _copyOf(now);
    if (!ticked.remove(episode)) ticked.add(episode);
    ticked.isEmpty && _endsEmpty ? end() : _show(ticked);
  }

  /// Ticks everything from the episode that was pressed last to [episode], as
  /// Shift and a click do: over ranges and seasons, of the kind that shows. It
  /// takes no tick away.
  ///
  /// Gives the season that was needed for it and didn't come, or null.
  Future<int?> reach(Episode episode) async {
    final seasons = _seasons;
    final from = _from;
    if (state == null || seasons == null) return null;
    if (from == null) {
      toggle(episode);
      return null;
    }
    final numbers = seasons.numbers;
    var first = numbers.indexOf(seasonNumberIn(numbers, from));
    var last = numbers.indexOf(seasonNumberIn(numbers, episode));
    if (first > last) (first, last) = (last, first);
    if (first < 0) return null;
    final wanted = numbers.sublist(first, last + 1);
    final (:here, :missing) = await _bring(wanted);
    if (here == null) return missing;
    final kind = ref.read(titleShelfProvider(target, routeKey))?.shown.kind;
    final row = [for (final number in wanted) ...shownOf(here[number]!, kind)];
    var start = row.indexWhere((it) => identical(it, from));
    var stop = row.indexWhere((it) => identical(it, episode));
    if (start > stop) (start, stop) = (stop, start);
    _from = episode;
    // The one before is of the other kind, and isn't in this row.
    _add(start < 0 ? [episode] : row.sublist(start, stop + 1));
    return null;
  }

  /// Ticks what [SelectAll] says: the open season first, and when all of that is
  /// ticked, the title.
  ///
  /// Gives the season that was needed for it and didn't come, or null.
  Future<int?> all() async {
    final now = state, seasons = _seasons;
    final shelf = ref.read(titleShelfProvider(target, routeKey));
    if (now == null || seasons == null || shelf == null) return null;
    switch (SelectAll.of(now, seasons: seasons, shelf: shelf)) {
      case SelectNothing():
        return null;
      case SelectSeason():
        _seasonAt = clock.now();
        _add(_openOf(seasons, shelf));
        return null;
      case SelectTitle():
        final at = _seasonAt;
        if (at != null && clock.now().difference(at) < _twice) return null;
        final (:here, :missing) = await _bring(seasons.numbers);
        if (here == null) return missing;
        _add(here.values.expand((its) => its));
        return null;
    }
  }

  /// The seasons [wanted], those that aren't here asked for one after the other.
  /// Without `here` it goes no further: the season `missing` didn't come, or this
  /// selection has ended, or it asks already.
  Future<({Map<int, List<Episode>>? here, int? missing})> _bring(
    List<int> wanted,
  ) async {
    const nothing = (here: null, missing: null);
    if (_asks) return nothing;
    final turn = _turn;
    bool isOver() => !ref.mounted || turn != _turn;
    _asks = true;
    try {
      for (final number in wanted) {
        if (_seasons!.here.containsKey(number)) continue;
        _wait?.cancel();
        _wait = Timer(state?.asking == null ? _quiet : Duration.zero, () {
          if (state case final now?) {
            state = TitleSelection._(
              now.episodes,
              asking: number,
              isWaiting: true,
            );
          }
        });
        if (state case final now? when !now.isWaiting) _show(now.episodes);
        final its = await ref
            .read(titleSeasonsProvider(target, routeKey).notifier)
            .fetch(number, forTicks: true);
        if (isOver()) return nothing;
        if (its == null) return (here: null, missing: number);
      }
      return (here: _seasons!.here, missing: null);
    } finally {
      if (!isOver()) {
        _asks = false;
        _wait?.cancel();
        _wait = null;
        if (state case final now? when now.isWaiting) _show(now.episodes);
      }
    }
  }

  void _add(Iterable<Episode> episodes) {
    final now = state;
    if (now != null) _show(_copyOf(now)..addAll(episodes));
  }

  static Set<Episode> _copyOf(TitleSelection now) =>
      Set<Episode>.identity()..addAll(now.episodes);

  /// Shows what is [ticked], and what is waited for as long as it is.
  void _show(Set<Episode> ticked) => state = TitleSelection._(
    ticked,
    asking: _wait == null ? null : state?.asking,
    isWaiting: _wait != null,
  );
}
