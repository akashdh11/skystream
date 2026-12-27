import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionSystem,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle,
        titleKeyOf;
import 'package:sky_data/sky_data.dart'
    show
        AniListNotFound,
        AniListOffline,
        MetadataCancelled,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRefused;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/downloads/title_downloads.dart'
    show titleDownloadsProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/metadata/tmdb_key.dart' show onTmdbKeyChange;
import 'package:skystream/common/net/device_network.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/providers_unread.dart';
import 'package:skystream/features/title/application/title_season_ask.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

part 'title_load.g.dart';

/// How long a failure waits for the device to say whether it has a network.
const _networkWait = Duration(milliseconds: 300);

/// A title page's load: what its card knew of the title, then the title
/// itself, or why there is none (plan 2J-8, Ruling 2J-7; plan 4B, 4B-R2). One
/// load per open, from the title's own provider or add-on.
///
/// It is one page's own, as its season and its play are: `TitlePageKey` says
/// why.
///
/// ## The seed
///
/// What the card knew is taken once, as the page is built, and every state has
/// it. A page finds none when no card opened it, as after a restart.
///
/// ## The view
///
/// It hears `searchableProvidersProvider` through `ref.listen`, with
/// `fireImmediately`, and never watches it (Ruling 2J-23, I4): a watched
/// change would run [build] again, whose `ref.onDispose` cancels the load.
///
/// Until the page has asked for its title, each value of the view is resolved
/// (`TitleService.resolve`):
/// - ready, the load starts, once;
/// - waiting, the page waits, and a later value that is ready starts the load
///   then (Review Focus 3);
/// - unavailable, the page says its extension is missing, or couldn't load;
/// - under safe start, it says extensions are off for this launch.
///
/// Missing, failed to load and off ask nothing, and no other provider is ever
/// asked in place of the title's own. Once the page has asked, the view no
/// longer moves it: a value heard during the load cancels nothing, and one
/// heard after it loads nothing.
///
/// A view built again, as a runtime built again builds it, passes through
/// `AsyncLoading` with its last value, which is resolved as before: the page
/// shows what it showed. Before the view's first value the page shows the title
/// loading. A view that can't be read, and never came ([ProvidersUnread]), fails a
/// title that needs it ([_needsView]), whose Retry reads it again. Any other
/// loads without it.
///
/// ## The load
///
/// One `CallScope` per load, cancelled when the page goes (`ref.onDispose`)
/// and as the title loads anew. What a load gives lands only while its scope is the page's
/// own, and not cancelled:
/// - a title becomes [TitleLoaded]. One that came with a blank name takes the
///   target's. A TMDB series' episodes are no part of it (`TitleSeasons`);
/// - no meta, a Stremio title's, becomes [TitleNotDescribed];
/// - TMDB's and AniList's failures, caught first, by their kind (Ruling
///   3K-14): `TmdbNoKey` becomes
///   [TitleNeedsTmdbKey], and `TmdbRefused` the same, refused, until another
///   key is set: then the title loads by itself; `TmdbNotFound` and
///   `AniListNotFound` [TitleNotDescribed]. An AniList title's `TmdbNoKey`,
///   `TmdbRefused`, `TmdbBlocked` and `TmdbNotFound` are its fallbacks, inside
///   the load, so they never reach the page (Rulings 3K-9 and 3F-35);
/// - anything else becomes [TitleFailed], by its [ExtensionProblem]. While the
///   device has no network it says so ([TitleFailed.isOffline]): so does a
///   Stremio title that no add-on described, since none could be asked.
///
/// ## What is saved
///
/// Without a network a title of which something is downloaded shows as it was saved
/// (`TitleDownloads.savedTitle`): [TitleLoaded] with a [SavedOrigin], and
/// [TitleLoaded.instead] says why. It stands there as soon as the device says that it
/// has no network: a load can take its time to fail. From then on nothing takes it
/// away but the title itself: whatever a load gives else, behind the page, is only
/// what `instead` says ([_show]).
///
/// ## The first season
///
/// A TMDB series' page would wait for its title, and then again for a season. So
/// the season it will most likely open at is asked for at the same time (plan
/// 4D, 4D-R3): the one the history names, else that of the episode its card
/// stood for, else the first. Whether the title has it, and whether Play goes on
/// in it, is known once the title is here, and `TitleSeasons` then takes the ask
/// over ([takeSeason]). It ends with a load that ends without the title.
@riverpod
class TitleLoad extends _$TitleLoad {
  /// What the page's card knew, taken by the first [build] and kept.
  TitleSeed? _seed;

  /// The scope of the load in flight, or of the last one.
  CallScope? _scope;

  /// Whether the page has asked for its title, since it opened or since it last
  /// started over: from then on, the view no longer moves it.
  bool _asked = false;

  DateTime? _askedAt;

  /// The add-ons the last load asked.
  List<AskedAddon> _addons = const [];

  /// Whether the network's return has loaded the title already.
  bool _isNetworkSpent = false;

  /// The season asked for with the title, until [takeSeason].
  SeasonAsk? _season;

  /// The view as last heard, or null before its first value.
  SearchableProviders? _view;

  /// Whether the view can't be read, and never came ([ProvidersUnread]).
  bool _isUnread = false;

  @override
  TitleViewState build(TitleTarget target, Object routeKey) {
    if (ref.isFirstBuild) _seed = ref.read(titleSeedsProvider).take(target);
    _asked = false;
    ref.onDispose(_end);
    var building = true;
    TitleViewState? heard;
    void show(TitleViewState? shown) {
      if (shown == null) return;
      if (building) {
        heard = shown;
      } else {
        _show(shown);
      }
    }

    ref
      ..listen(searchableProvidersProvider, (_, next) {
        _view = next.value ?? _view;
        show(_shownBeforeAsking());
      }, fireImmediately: true)
      ..listen(providersUnreadProvider, (_, isUnread) {
        _isUnread = isUnread;
        show(_shownBeforeAsking());
      }, fireImmediately: true);
    building = false;
    onTmdbKeyChange(ref, _keyChanged);
    unawaited(_lookAhead());
    return heard ?? TitleLoading(name: target.name, seed: _seed);
  }

  /// When the last load began, or null when none has.
  DateTime? whenAsked() => _askedAt;

  /// The add-ons that the last load asked for a Stremio title's details, one
  /// after the other until one has them. Empty for any other title.
  List<AskedAddon> askedAddons() => _addons;

  /// Shows [next], or, while a saved title stands in, that this is why it does.
  void _show(TitleViewState next) => state = switch (state) {
    TitleLoaded(:final title, instead: _?) when next is! TitleLoaded =>
      TitleLoaded(title, instead: next, seed: _seed),
    _ => next,
  };

  /// The title as it was saved, for a device without a network, unless it stands
  /// there or has loaded by then. False when nothing is saved.
  Future<bool> _standIn() async {
    final downloads = ref.read(titleDownloadsProvider);
    if (downloads == null) return false;
    final saved = await downloads.savedTitle(target);
    if (saved == null || !ref.mounted) return false;
    if (state is TitleLoaded) return true;
    final (:item, :episodes) = saved;
    state = TitleLoaded(
      _named(
        LoadedTitle(item, SavedOrigin(target, episodes: episodes)),
        target.name,
      ),
      instead: TitleFailed(
        ExtensionProblem.noNetwork,
        isOffline: true,
        name: target.name,
        seed: _seed,
      ),
      seed: _seed,
    );
    return true;
  }

  /// Has what is saved stand in while the title still loads, if the device says at
  /// once that it has no network.
  Future<void> _lookAhead() async {
    // Not in a build.
    await null;
    if (!ref.mounted) return;
    if (await ref.read(deviceNetworkProvider).isUp() || !ref.mounted) return;
    final isComing = switch (state) {
      TitleLoading() || TitleWaiting() => true,
      _ => false,
    };
    if (isComing) await _standIn();
  }

  /// Loads the title again, after a failure or when no details came. The view as
  /// last heard is resolved anew, so a title whose extension went meanwhile
  /// shows that, and one whose extension is loading again waits for it.
  /// It does nothing in any other state: the key's among them, which has
  /// nothing to retry until the key changes (Ruling 3K-13).
  void retry() {
    if (state.ofLoad case TitleFailed() || TitleNotDescribed()) _again();
  }

  /// Loads a title again that has loaded without what its page is for: a series
  /// that came with no episode.
  void reload() {
    if (state is TitleLoaded) _again();
  }

  /// The page says that the device has no network, and hears whether there
  /// [isUp] one now. When it is back the title loads by itself, once: a load
  /// that then fails isn't tried again until the network has gone and come
  /// back.
  void networkIs({required bool isUp}) {
    if (!isUp) {
      _isNetworkSpent = false;
    } else if (state.ofLoad case TitleFailed(isOffline: true)
        when !_isNetworkSpent) {
      _isNetworkSpent = true;
      _again();
    }
  }

  /// Another key for TMDB is in force (plan 6E, Ruling 6E-R11): a title that
  /// waits for one is loaded again, and so is an AniList title that is shown
  /// without anything to play for want of one.
  void _keyChanged() {
    final wants = switch (state.ofLoad) {
      TitleNeedsTmdbKey() => true,
      TitleLoaded(title: LoadedTitle(origin: AniListOrigin(:final why))) =>
        why == AniListNoSources.needsTmdbKey ||
            why == AniListNoSources.tmdbKeyRefused,
      _ => false,
    };
    if (wants) _again();
  }

  /// Starts over: the last load is cancelled.
  void _again() {
    if (_isUnread && !_asked) {
      // What it waits for is the view, and is heard once that is read.
      return ref.invalidate(searchableProvidersProvider);
    }
    _end();
    _asked = false;
    _show(
      _view == null && !_isUnread
          ? TitleLoading(name: target.name, seed: _seed)
          : _shownFor(_view),
    );
  }

  /// The season that was asked for together with the title, for whoever has the
  /// title now: it is theirs to end. Null when none was, or it was taken.
  SeasonAsk? takeSeason() {
    final season = _season;
    _season = null;
    return season;
  }

  /// Ends the load in flight, and the season asked for with it.
  void _end() {
    _scope?.cancel();
    _scope = null;
    takeSeason()?.scope.cancel();
  }

  /// What the page shows for the view as last heard, while it has not asked.
  /// Null when that changes nothing: no value has come yet, or the page has
  /// asked.
  TitleViewState? _shownBeforeAsking() =>
      _asked || _view == null && !_isUnread ? null : _shownFor(_view);

  /// Whether the title can't be asked for without the view: a provider's, and
  /// an add-on's until Stremio knows its add-ons, since it would ask none and
  /// find that none has it.
  bool get _needsView => switch (target) {
    ProviderTitle() => true,
    StremioTitle() =>
      ref.read(sourcesCallsProvider).untilReady(ExtensionSystem.stremio) !=
          null,
    _ => false,
  };

  /// What the page shows for [view], before it has asked: where the title
  /// stands in it, with the load started when it is ready. It is null when it
  /// can't be read.
  TitleViewState _shownFor(SearchableProviders? view) {
    final name = target.name;
    final seed = _seed;
    if (view == null && _needsView) {
      return TitleFailed(ExtensionProblem.other, name: name, seed: seed);
    }
    return switch (ref
        .read(titleServiceProvider)
        .resolve(target, view ?? const SearchableProviders([]))) {
      final ResolutionReady ready => _load(ready),
      ResolutionWaiting() => TitleWaiting(name: name, seed: seed),
      ResolutionUnavailable(failedToLoad: true) => TitleExtensionFailed(
        name: name,
        seed: seed,
      ),
      ResolutionUnavailable() => TitleMissing(name: name, seed: seed),
      ResolutionOff() => TitleOffThisLaunch(name: name, seed: seed),
    };
  }

  /// Starts the one load of [ready], under a scope of its own, and gives the
  /// state that shows it loading.
  TitleViewState _load(ResolutionReady ready) {
    _asked = true;
    _askedAt = clock.now();
    if (target case final StremioTitle title) {
      _addons = ref.read(titleServiceProvider).askedAddons(title, ready);
    }
    final scope = _scope = CallScope();
    unawaited(_run(ready, scope));
    if (target case final TmdbTitle series when series.kind == TmdbKind.tv) {
      unawaited(_askSeason(series, scope));
    }
    return TitleLoading(name: target.name, seed: _seed);
  }

  /// Asks for the season that [series] will most likely open at, unless its load,
  /// under [scope], is over by the time the history has said which.
  Future<void> _askSeason(TmdbTitle series, CallScope scope) async {
    final key = titleKeyOf(series);
    if (key == null) return;
    final service = ref.read(titleServiceProvider);
    int? named;
    try {
      named = (await ref.read(historyStoreProvider).title(key))?.season;
    } on Object catch (error) {
      talker.warning(
        'Title page: the history did not come (${error.runtimeType})',
      );
    }
    if (!_owns(scope) || state.ofLoad is! TitleLoading) return;
    final season = named ?? _seed?.episode?.season ?? 1;
    _season = SeasonAsk(
      season,
      (scope) => service.seasonOf(series, season, scope: scope),
    );
  }

  /// Runs the load of [ready] under [scope], and shows what it gives, while
  /// [scope] is still the page's own and not cancelled ([_owns]).
  Future<void> _run(ResolutionReady ready, CallScope scope) async {
    final target = this.target;
    final name = target.name;
    final seed = _seed;
    final service = ref.read(titleServiceProvider);
    TitleViewState shown;
    try {
      // A load that throws at once lands after this turn, as one that fails
      // later does: never within the build that may have started it.
      final loaded = await Future.sync(
        () => service.load(target, ready, scope: scope),
      );
      shown = loaded == null
          ? TitleNotDescribed(name: name, seed: seed)
          : TitleLoaded(_named(loaded, name), seed: seed);
    } on TmdbNoKey {
      // TMDB's and AniList's failures first, by their kind (Ruling 3K-14).
      shown = TitleNeedsTmdbKey(name: name, seed: seed);
    } on TmdbRefused {
      shown = TitleNeedsTmdbKey(refused: true, name: name, seed: seed);
    } on TmdbNotFound {
      shown = TitleNotDescribed(name: name, seed: seed);
    } on AniListNotFound {
      shown = TitleNotDescribed(name: name, seed: seed);
    } on Object catch (error) {
      shown = TitleFailed(_problemOf(error), name: name, seed: seed);
    }
    if (!_owns(scope)) return;
    if (shown is! TitleLoaded) takeSeason()?.scope.cancel();
    // What no network may be the reason for. A site that wants a check has
    // answered, and so has TMDB when it says that a title isn't there.
    final problem = switch (shown) {
      TitleFailed(:final problem)
          when problem.kind != ExtensionProblemKind.siteCheck =>
        problem,
      TitleNotDescribed() when target is StremioTitle =>
        ExtensionProblem.noNetwork,
      _ => null,
    };
    if (problem != null) return _askNetwork(shown, problem, scope);
    _show(shown);
  }

  /// What [error], which ended the load, says kept the title from loading. A
  /// cancel here isn't the page's own, whose outcome never lands.
  static ExtensionProblem _problemOf(Object error) => switch (error) {
    TmdbOffline() || AniListOffline() => ExtensionProblem.noNetwork,
    MetadataCancelled() => ExtensionProblem.cutShort,
    _ => extensionProblemOf(error),
  };

  /// Shows that the load of [scope] ended [without] the title, or, when the
  /// device has no network, that, and what is saved of it. The runtimes can't tell
  /// "no network" from "this site is gone", so the device is asked first, for a
  /// moment; an answer that comes later still changes what is said.
  Future<void> _askNetwork(
    TitleViewState without,
    ExtensionProblem problem,
    CallScope scope,
  ) async {
    final offline = TitleFailed(
      problem,
      isOffline: true,
      name: target.name,
      seed: _seed,
    );
    final answer = ref.read(deviceNetworkProvider).isUp();
    final isUp = await answer.timeout(_networkWait, onTimeout: () => true);
    if (!_owns(scope)) return;
    if (isUp) {
      _show(without);
      if (await answer || !_owns(scope)) return;
    }
    if (state is! TitleLoaded) await _standIn();
    if (_owns(scope)) _show(offline);
  }

  /// Whether [scope], a load's, is still the page's own, and not cancelled:
  /// what the load gives may land.
  bool _owns(CallScope scope) =>
      ref.mounted && !scope.isCancelled && identical(scope, _scope);

  /// [title], with [name], the target's, when it came with a blank name and
  /// [name] is not blank, so the page, its poster and its player always name
  /// it (Ruling 2J-51 (3)).
  static LoadedTitle _named(LoadedTitle title, String? name) {
    final item = title.item;
    if (item.title.trim().isNotEmpty || name == null || name.trim().isEmpty) {
      return title;
    }
    return LoadedTitle(
      item.copyWith(title: name),
      title.origin,
      facts: title.facts,
    );
  }
}

/// Loads a page's title again once the network is back, for as long as the page
/// says that there is none and is watched, a saved title in its place or not: one that
/// is covered loads as it shows again.
@riverpod
void titleWaitsForNetwork(Ref ref, TitleTarget target, Object routeKey) {
  final load = titleLoadProvider(target, routeKey).notifier;
  ref.listen(networkChangesProvider, (_, next) {
    if (next.value case final isUp?) ref.read(load).networkIs(isUp: isUp);
  });
}
