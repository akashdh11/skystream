import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show DubStatus, Episode, TitleTarget, redactAddresses;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/settings/setting_value.dart' show PrefValue;
import 'package:skystream/common/sources/episode_links.dart'
    show episodeLinksProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_handover.dart';
import 'package:skystream/features/title/application/title_plan.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_watch.dart';
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

part 'title_shelf.g.dart';

/// What kind of title a page has loaded, and what it shows of the season it has
/// open.
///
/// A hand-written value (Ruling 2J-11), equal by every field. Its text cuts any
/// address in it to its host.
@immutable
final class TitleShelfState {
  const TitleShelfState(
    this.kind, {
    this.seasons = const [],
    this.season = 1,
    this.shown = EpisodeShelf.none,
    this.loading = false,
    this.failed,
    this.isPicked = false,
  }) : assert(
         !loading || failed == null,
         'a season loads or has failed, never both',
       );

  /// What the title is, by the one question everyone asks ([titleKindOf]).
  final TitleKind kind;

  /// Its seasons, ascending, and the Specials, 0, last
  /// ([TitleSeasonsState.numbers]): none for a series with none to list, for a
  /// film's copies and for a live channel (plan 4B, 4B-R2). The page shows them
  /// as chips when there are two or more.
  final List<int> seasons;

  /// The season shown: Play's own, until the person picks another.
  final int season;

  /// Whether the person has picked [season], and it isn't Play's own.
  final bool isPicked;

  /// What the page shows of [season]: at most twenty of its episodes, the range
  /// they are, their order, and whether they are Sub or Dub (plan 4C, 4C-R1).
  /// Nothing while the season loads ([loading]) or after it failed to
  /// ([failed]). A film's and a live channel's are all there is to choose from
  /// ([sourcesOf]), an HD and an SD copy say: Play opens the first, and the page
  /// offers them all.
  final EpisodeShelf shown;

  /// The episodes that [shown] shows, in the order it shows them in.
  List<Episode> get episodes => shown.episodes;

  /// Whether [season] is on its way: one of a TMDB series that the page did not
  /// have, or that was asked again (Ruling 3K-15). Never with [failed].
  final bool loading;

  /// Why a TMDB series' [season] failed to load, or null when it did not
  /// (Ruling 3K-15): [FailureReason.offline] when TMDB couldn't be reached,
  /// else [FailureReason.other].
  final FailureReason? failed;

  @override
  bool operator ==(Object other) =>
      other is TitleShelfState &&
      other.kind == kind &&
      listEquals(other.seasons, seasons) &&
      other.season == season &&
      other.shown == shown &&
      other.loading == loading &&
      other.failed == failed &&
      other.isPicked == isPicked;

  @override
  int get hashCode => Object.hash(
    kind,
    Object.hashAll(seasons),
    season,
    shown,
    loading,
    failed,
    isPicked,
  );

  @override
  String toString() => redactAddresses(
    'TitleShelfState(${kind.name}, season $season of $seasons, '
    '${episodes.length} of ${shown.count} episodes, range ${shown.open}'
    '${shown.kind == null ? '' : ', ${shown.kind!.name}'}'
    '${loading ? ', loading' : ''}'
    '${failed == null ? '' : ', failed: ${failed!.name}'})',
  );
}

/// Where the order of a season's episodes is kept: v2's key, one for all titles
/// (plan 4C, 4C-R3).
const _orderPref = PrefValue(PrefKeys.episodeSortAscending);

/// The seasons and episodes of one page's title, and which of them it shows
/// (plan 2J-8; plan 4B, 4B-R1, 4B-R2 and 4B-R8; plan 4C, 4C-R1 to R4). Null
/// until the title has loaded and it is known what Play plays.
///
/// It is one page's own, so two pages of one title can each have a season
/// open: `TitlePageKey` says why.
///
/// **It opens where Play goes on:** at the season, the range and the kind (Sub or
/// Dub) of the episode Play plays, or of the one the plan opens at instead
/// (`PlayThis.opensAt`). An episode that doesn't say its kind is shown among
/// those of the one that was played last. From then on the person alone changes
/// what is open: not another plan, as the next episode's is once this one has
/// been watched. A title loaded anew starts over.
///
/// **A title that comes in the place of a saved one** (`SavedOrigin`) shows what was
/// saved until it is known what Play plays of it, so that nothing goes and comes back.
/// The season that the person had opened stays open, and is asked for when it isn't
/// here.
///
/// - Another season ([selectSeason]) opens at the range that holds Play's
///   episode when it is there, else at its first.
/// - Another kind ([selectKind]) and another order ([turn]) keep the range. A
///   kind that has fewer shows its last, and the range is still there for the
///   way back.
///
/// **The order** is the same for every title and is remembered. A page whose
/// choice couldn't be written keeps it all the same.
///
/// **A season that isn't here,** one of a TMDB series, shows loading while it is
/// asked for (`TitleSeasons`), and why it failed when it did, until
/// [retrySeason] or another pick. The one that Play needs is asked for by
/// itself. Before the page has shown any, it is the one to open: at once when
/// Play is sure to stay in it, so that the title needn't wait for it, else once
/// it is here and says where Play goes on (`PlayNeedsSeason.mayGoOn`), or has
/// failed. Later it comes beside the one that is open.
@riverpod
class TitleShelf extends _$TitleShelf {
  /// The title that what follows is of.
  LoadedTitle? _title;

  /// The season that is open, or null until there is one to open at.
  int? _open;

  /// The range that is open in it, or null until its episodes show. It can be
  /// past the last one of the kind that is shown.
  int? _range;

  bool _isPicked = false;

  /// The kind to show where a season has both, or null for Sub.
  DubStatus? _kind;

  /// What was shown last, and what a saved title showed that another has come in the
  /// place of, until that one can show.
  TitleShelfState? _last, _standIn;

  /// The order as it is stored, and as it was turned here since.
  bool _stored = PrefKeys.episodeSortAscending.defaultValue;
  bool? _turned;

  @override
  TitleShelfState? build(TitleTarget target, Object routeKey) {
    final stored = _storedOrder();
    if (stored != _stored) {
      _stored = stored;
      _turned = null;
    }
    final seasons = ref.watch(titleSeasonsProvider(target, routeKey));
    final plan = ref.watch(titlePlanProvider(target, routeKey));
    if (plan case PlayNeedsSeason(:final number)) {
      // Not in a build, which may move no other provider.
      scheduleMicrotask(() => _bring(number));
    } else if (plan case PlayThis(episode: _?)) {
      scheduleMicrotask(_bringNext);
    }
    if (seasons != null && _isPicked) {
      if (_open case final open? when !seasons.has(open)) {
        scheduleMicrotask(() => _bringPicked(open));
      }
    }
    return _last = _shown(seasons, plan);
  }

  /// Asks for the season [number] that the person had opened while the title stood in
  /// as it was saved, once the title itself has come.
  void _bringPicked(int number) {
    if (!ref.mounted || !_isPicked || _open != number) return;
    final seasons = ref.read(titleSeasonsProvider(target, routeKey));
    if (seasons == null || seasons.has(number)) return;
    ref.read(titleSeasonsProvider(target, routeKey).notifier).open(number);
  }

  bool _storedOrder() {
    try {
      return ref.watch(_orderPref.current);
    } on Object catch (error) {
      talker.warning(
        'Title page: the order of episodes is unknown (${error.runtimeType})',
      );
      return _orderPref.initial;
    }
  }

  /// Asks for the season that Play goes on in, unless it is here, or has
  /// failed: then the person asks for it again.
  void _bring(int number) {
    if (!ref.mounted) return;
    final seasons = ref.read(titleSeasonsProvider(target, routeKey));
    if (seasons == null ||
        seasons.here.containsKey(number) ||
        seasons.failed.containsKey(number)) {
      return;
    }
    if (ref.read(titlePlanProvider(target, routeKey))
        case PlayNeedsSeason(number: final wanted) when wanted == number) {
      ref.read(titleSeasonsProvider(target, routeKey).notifier).bring(number);
    }
  }

  /// Asks for the season after the one Play is in, and for that after the open
  /// one, where the player can go on into it ([seasonToHaveReady]).
  void _bringNext() {
    if (!ref.mounted || ref.read(episodeLinksProvider) == null) return;
    final seasons = ref.read(titleSeasonsProvider(target, routeKey));
    final plan = ref.read(titlePlanProvider(target, routeKey));
    if (seasons == null) return;
    if (plan case PlayThis(:final episode?)) {
      final next = seasonToHaveReady(seasons, episode, open: _open);
      if (next == null) return;
      ref.read(titleSeasonsProvider(target, routeKey).notifier).bringNext(next);
    }
  }

  static DubStatus? _lastKind(TitleWatchState? watched) =>
      _kindOf(watched?.lastPlayed);

  static DubStatus? _kindOf(Episode? episode) =>
      episode == null || episode.dubStatus == DubStatus.none
      ? null
      : episode.dubStatus;

  /// What the page shows of [seasons] by [plan]. What is open is taken from the
  /// first plan that names it, and the range once the season's episodes are
  /// here.
  TitleShelfState? _shown(TitleSeasonsState? seasons, PlayPlan? plan) {
    if (!identical(seasons?.title, _title)) {
      final wasSaved = _title?.origin is SavedOrigin;
      final stays =
          _isPicked && wasSaved && (seasons?.numbers.contains(_open) ?? false);
      _standIn = wasSaved ? _last : null;
      _title = seasons?.title;
      _range = null;
      if (!stays) {
        _open = null;
        _isPicked = false;
        _kind = null;
      }
    }
    if (seasons == null) return null;
    if (plan == null && _standIn != null) return _standIn;
    _standIn = null;
    final TitleSeasonsState(:title, :kind, :numbers, :here, :failed) = seasons;
    final goesOnAt = switch (plan) {
      PlayThis(:final episode, :final opensAt) => opensAt ?? episode,
      PlayNeedsSeason(:final opensAt) => opensAt,
      _ => null,
    };
    final goesOnIn = goesOnAt == null
        ? null
        : seasonNumberIn(numbers, goesOnAt);
    final season = _open ??= switch (plan) {
      null => null,
      // One that is here has its marks still to come, a moment later: they show
      // together.
      PlayNeedsSeason(:final number, opensAt: null, :final mayGoOn) =>
        failed.containsKey(number) || !mayGoOn && !here.containsKey(number)
            ? number
            : null,
      _ => numbers.contains(goesOnIn) ? goesOnIn : numbers.firstOrNull ?? 1,
    };
    if (season == null) return null;
    if (!numbers.contains(season)) {
      // One of several copies is a source of the title, and in no season.
      return TitleShelfState(kind, shown: EpisodeShelf.all(sourcesOf(title)));
    }
    // One that Play goes on in is here a moment before its marks are, and only
    // they say which of its episodes that is. The first season of a title has
    // no plan until then.
    final isKnown = switch (plan) {
      null => false,
      PlayNeedsSeason(:final number) => number != season,
      _ => true,
    };
    final episodes = isKnown ? here[season] : null;
    if (episodes != null && _range == null) {
      final last = _lastKind(ref.read(titleWatchProvider(target, routeKey)));
      final place = goesOnAt == null || goesOnIn != season
          ? null
          : shelfPlaceOf(goesOnAt, [
              (number: season, episodes: episodes),
            ], kind: _kind ?? last);
      _range = place?.range ?? 0;
      _kind ??= place?.kind ?? last;
    }
    return TitleShelfState(
      kind,
      seasons: numbers,
      season: season,
      shown: EpisodeShelf.of(
        episodes ?? const [],
        range: _range ?? 0,
        ascending: _turned ?? _stored,
        kind: _kind,
      ),
      loading: episodes == null && !failed.containsKey(season),
      failed: episodes == null ? failed[season] : null,
      isPicked: _isPicked,
    );
  }

  /// Shows what is open now.
  void _show() => state = _last = _shown(
    ref.read(titleSeasonsProvider(target, routeKey)),
    ref.read(titlePlanProvider(target, routeKey)),
  );

  /// Shows [season]'s episodes: one of the loaded title's seasons. The season
  /// shown, and anything else, does nothing.
  ///
  /// A season the page has shows at once; any other shows loading, with no
  /// episodes, while it is asked for. Either way the one the person opened
  /// before is asked for no more.
  void selectSeason(int season) {
    final shown = state;
    if (shown == null ||
        shown.season == season ||
        !shown.seasons.contains(season)) {
      return;
    }
    _isPicked = true;
    _ask(season);
  }

  /// Asks for the season shown again, after it failed to load (Ruling 3K-15):
  /// it shows loading, and what it gives lands as a season picked does. It does
  /// nothing in any other state.
  void retrySeason() {
    final shown = state;
    if (shown == null || shown.failed == null) return;
    _ask(shown.season);
  }

  /// Shows [season] as it stands, without asking for it: the one a press on Play
  /// couldn't have, which says why it isn't here, and has the Retry.
  void show(int season) {
    if (season != _open) _range = null;
    _open = season;
    _show();
  }

  void _ask(int season) {
    ref.read(titleSeasonsProvider(target, routeKey).notifier).open(season);
    show(season);
    // One that is here already changes no season, so nothing else would.
    _bringNext();
  }

  /// Opens the range at [index] of the season shown. The one that is open, and
  /// one it hasn't, do nothing.
  void openRange(int index) {
    final shown = state?.shown;
    if (shown == null ||
        index == shown.open ||
        index < 0 ||
        index >= shown.ranges.length) {
      return;
    }
    _range = index;
    _show();
  }

  /// Opens the range that goes on from the last episode shown, if there is one
  /// (4C-R8).
  void openNext() {
    if (state?.shown.next case final next?) openRange(next.index);
  }

  /// Shows the season's [kind], Sub or Dub, where it has both, and has Play
  /// follow it where the history doesn't say otherwise.
  void selectKind(DubStatus kind) {
    final shown = state?.shown.kind;
    if (shown == null || shown == kind || kind == DubStatus.none) return;
    _kind = kind;
    ref.read(titleKindPickProvider(target, routeKey).notifier).pick(kind);
    _show();
  }

  /// Turns the order of the episodes shown, here and on every page.
  void turn() {
    final ascending = !(_turned ?? _stored);
    _turned = ascending;
    if (state != null) _show();
    unawaited(_keepOrder(ascending));
  }

  Future<void> _keepOrder(bool ascending) async {
    try {
      await _orderPref.save(ref.read, ascending);
    } on Object catch (error) {
      talker.warning(
        'Title page: the order of episodes was not kept (${error.runtimeType})',
      );
    }
  }
}
