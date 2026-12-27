import 'dart:async' show unawaited;

import 'package:collection/collection.dart' show IterableExtension, groupBy;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, StremioTitle, TitleTarget, TmdbTitle, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_season_ask.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_seasons.g.dart';

/// The season [episode] counts in, in a title of [seasons]
/// ([TitleSeasonsState.numbers]): its own. One of 0 or less is a Special where
/// the title has those, and counts in season 1 where it hasn't (Ruling 2J-7).
int seasonNumberIn(Iterable<int> seasons, Episode episode) =>
    switch (episode.season) {
      final own when own > 0 => own,
      _ => seasons.contains(0) ? 0 : 1,
    };

/// The season [episode] of [title] counts in, for whoever has no list of the
/// title's seasons at hand: [seasonNumberIn].
int seasonNumberOf(LoadedTitle title, Episode episode) =>
    seasonNumberIn([if (_hasSpecials(title)) 0], episode);

/// Whether [title] has Specials beside its seasons. A Stremio title's season 0
/// is that, when it has another season too, and so is that of an anime which is
/// linked to no TMDB title. A plugin's is a season it gave no number.
bool _hasSpecials(LoadedTitle title) => switch (title.origin) {
  TmdbOrigin(:final seasons) => seasons.contains(0),
  StremioOrigin() || AniListOrigin() || SavedOrigin(target: StremioTitle()) =>
    title.item.episodes?.any((episode) => episode.season > 0) ?? false,
  SavedOrigin(target: TmdbTitle()) => true,
  _ => false,
};

/// All the episodes that [title] had when it was saved ([SavedOrigin]), of which its
/// page lists only the saved ones; those alone where it was saved without a list.
Iterable<Episode> savedListOf(LoadedTitle title) =>
    title.item.episodes ??
    switch (title.origin) {
      SavedOrigin(:final episodes) => episodes,
      _ => const [],
    };

/// What a page has of its title's seasons.
///
/// Every change makes a new one, which is never equal to the last. A season's
/// list stays the same list for as long as the page has it.
@immutable
final class TitleSeasonsState {
  const TitleSeasonsState(
    this.title,
    this.kind, {
    this.numbers = const [],
    this.here = const {},
    this.asked = const {},
    this.failed = const {},
    this.missed = const {},
  });

  final LoadedTitle title;

  /// What the title is, by the one question everyone asks ([titleKindOf]).
  final TitleKind kind;

  /// Its seasons, ascending, and the Specials, 0, last: a TMDB series' those its
  /// origin lists (`TmdbOrigin.seasons`), none for a series with none to list;
  /// none for a film's copies and for a live channel (plan 4B, 4B-R2); any other
  /// title's one per season its episodes name ([seasonNumberIn]). A title that
  /// stands in as it was saved has those with a saved episode.
  final List<int> numbers;

  /// The episodes of the seasons that are here, by number, in the title's
  /// order. A TMDB series has none at first, any other title all of them.
  final Map<int, List<Episode>> here;

  /// The seasons that are asked for now.
  final Set<int> asked;

  /// Why a season isn't here, of those whose last ask failed:
  /// [FailureReason.offline] when TMDB couldn't be reached, else
  /// [FailureReason.other].
  final Map<int, FailureReason> failed;

  /// The seasons that were asked for ahead, for the player alone, and didn't
  /// come ([TitleSeasons.bringNext]). Nobody asked to see them, so they aren't
  /// among those that [failed]: whoever wants one later asks as if for the
  /// first time.
  final Set<int> missed;

  /// Whether season [number] is here, is on its way, or has failed to come; true too
  /// for one that the title hasn't, which nobody can ask for.
  bool has(int number) =>
      here.containsKey(number) ||
      asked.contains(number) ||
      failed.containsKey(number) ||
      !numbers.contains(number);

  @override
  String toString() => redactAddresses(
    'TitleSeasonsState($title, ${kind.name}, seasons $numbers, '
    'here ${here.keys}, asked $asked, failed $failed, missed $missed)',
  );
}

/// The seasons of one page's title, and their episodes (plan 4B, Task 4B-2).
/// Null until the title has loaded, and anew with a title loaded anew.
///
/// Every title but a TMDB series has all of them from the start. A TMDB
/// series' come one at a time (Ruling 3K-15), for three who ask, each for one at
/// a time:
/// - the person, who opens a season ([open]). What they opened before is then
///   no longer asked for;
/// - what Play goes on in ([bring]), which the person's next pick leaves alone;
/// - the player, which is handed the season after that one too ([bringNext]).
///
/// Several may want the same one: it is asked for once, and ends when none of
/// them does. A season that lands is kept for the page's life. One that fails says
/// so until it is asked for again, and nobody but those two asks again.
///
/// The page itself has asked for one together with the title
/// (`TitleLoad.takeSeason`). Where the title has that season it is one of these,
/// and may be here from the start; it runs on when Play and the person want
/// others, since a series that was seen to its end needs its first season too.
/// Where the title hasn't, it ends.
///
/// Each ask has a scope of its own, which ends with the page. What a cancelled
/// one still gives lands nowhere.
@riverpod
class TitleSeasons extends _$TitleSeasons {
  /// The asks that run, by season.
  final _asks = <int, _Ask>{};

  @override
  TitleSeasonsState? build(TitleTarget target, Object routeKey) {
    ref.onDispose(() {
      for (final ask in _asks.values) {
        ask.scope.cancel();
      }
      _asks.clear();
    });
    // `LoadedTitle` is equal whatever episodes it has. A title loaded again is
    // seen as new all the same: the load leaves its loaded state in between, and one
    // that comes in the place of a saved one has another origin.
    final title = ref.watch(
      titleLoadProvider(
        target,
        routeKey,
      ).select((load) => load is TitleLoaded ? load.title : null),
    );
    if (title == null) return null;
    final kind = titleKindOf(title);
    if (title.origin case TmdbOrigin(:final seasons)) {
      final first = ref
          .read(titleLoadProvider(target, routeKey).notifier)
          .takeSeason();
      if (first == null || !seasons.contains(first.season)) {
        first?.scope.cancel();
        return TitleSeasonsState(title, kind, numbers: seasons);
      }
      final SeasonAsk(:season, :episodes, :failed) = first;
      final isUnderWay = episodes == null && failed == null;
      if (isUnderWay) {
        _asks[season] = _Ask(first, _Asker.page);
        unawaited(_land(first));
      }
      return TitleSeasonsState(
        title,
        kind,
        numbers: seasons,
        here: Map.unmodifiable({season: ?episodes}),
        asked: Set.unmodifiable({if (isUnderWay) season}),
        failed: Map.unmodifiable({season: ?failed}),
      );
    }
    if (kind == TitleKind.live || sourcesOf(title).isNotEmpty) {
      return TitleSeasonsState(title, kind);
    }
    final all = switch (title.origin) {
      SavedOrigin(:final episodes) => episodes,
      _ => title.item.episodes ?? const <Episode>[],
    };
    final specials = [if (_hasSpecials(title)) 0];
    final here = {
      for (final MapEntry(key: season, value: episodes) in groupBy(
        all,
        (episode) => seasonNumberIn(specials, episode),
      ).entries)
        season: List<Episode>.unmodifiable(episodes),
    };
    return TitleSeasonsState(
      title,
      kind,
      numbers: List.unmodifiable([
        ...here.keys.where((season) => season > 0).sorted((a, b) => a - b),
        if (here.containsKey(0)) 0,
      ]),
      here: Map.unmodifiable(here),
    );
  }

  /// The person opened [season]: it is asked for when it isn't here, again
  /// when it failed.
  void open(int season) => _ask(season, _Asker.person);

  /// Play goes on in [season]: it is asked for when it isn't here, again when
  /// it failed.
  void bring(int season) => _ask(season, _Asker.play);

  /// [season] comes after the one Play goes on in, which is nearly over: it is
  /// asked for when it isn't here, for the player to go on into. One that failed
  /// isn't asked for again: the player does without.
  void bringNext(int season) {
    final now = state;
    if (now == null ||
        now.failed.containsKey(season) ||
        now.missed.contains(season)) {
      return;
    }
    _ask(season, _Asker.next);
  }

  /// The episodes of [season], asked for when they aren't here, again when that
  /// failed; null when they don't come. For whoever does something with a whole
  /// season, as marking it or ticking it ([forTicks]), and wants one at a time.
  Future<List<Episode>?> fetch(int season, {bool forTicks = false}) async {
    _ask(season, forTicks ? _Asker.ticks : _Asker.marks);
    await _asks[season]?.ask.landed;
    return ref.mounted ? state?.here[season] : null;
  }

  void _ask(int season, _Asker asker) {
    final now = state;
    if (now == null || !now.numbers.contains(season)) return;
    _asks.removeWhere((other, ask) {
      final isOver =
          other != season && ask.askers.remove(asker) && ask.askers.isEmpty;
      if (isOver) ask.scope.cancel();
      return isOver;
    });
    var failed = now.failed;
    var missed = now.missed;
    if (!now.here.containsKey(season)) {
      failed = {...failed}..remove(season);
      missed = {...missed}..remove(season);
      if (_asks[season] case final running?) {
        running.askers.add(asker);
      } else {
        final service = ref.read(titleServiceProvider);
        final ask = SeasonAsk(
          season,
          (scope) => service.episodes(now.title, season, scope: scope),
        );
        _asks[season] = _Ask(ask, asker);
        unawaited(_land(ask));
      }
    }
    _show(now.here, failed, missed);
  }

  /// Shows what [ask] gives, while it is wanted.
  Future<void> _land(SeasonAsk ask) async {
    await ask.landed;
    if (!ref.mounted || ask.scope.isCancelled) return;
    final SeasonAsk(:season, :episodes, :failed) = ask;
    final askers = _asks.remove(season)?.askers ?? const <_Asker>{};
    final isAhead =
        askers.isNotEmpty && askers.every((it) => it == _Asker.next);
    final now = state!;
    _show(
      episodes == null ? now.here : {...now.here, season: episodes},
      failed == null || isAhead ? now.failed : {...now.failed, season: failed},
      failed != null && isAhead ? {...now.missed, season} : now.missed,
    );
  }

  /// Shows what is here, what [failed] and what was [missed], when that or what
  /// is asked for has changed.
  void _show(
    Map<int, List<Episode>> here,
    Map<int, FailureReason> failed,
    Set<int> missed,
  ) {
    final now = state!;
    final asked = _asks.keys.toSet();
    if (identical(here, now.here) &&
        failed.length == now.failed.length &&
        missed.length == now.missed.length &&
        asked.length == now.asked.length &&
        asked.containsAll(now.asked)) {
      return;
    }
    state = TitleSeasonsState(
      now.title,
      now.kind,
      numbers: now.numbers,
      here: identical(here, now.here) ? here : Map.unmodifiable(here),
      asked: Set.unmodifiable(asked),
      failed: Map.unmodifiable(failed),
      missed: Set.unmodifiable(missed),
    );
  }
}

/// Who asks for a season.
enum _Asker { page, person, play, next, marks, ticks }

/// One season's ask, and who still wants it.
final class _Ask {
  _Ask(this.ask, _Asker asker) : askers = {asker};

  final SeasonAsk ask;
  final Set<_Asker> askers;

  CallScope get scope => ask.scope;
}
