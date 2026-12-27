/// Explore's feed (plan 3F, Rulings 3F-8, 3F-12 and 3F-13): what Explore
/// shows of each of its modes, TMDB's lists and AniList's sections, in states
/// told apart by type. One keep-alive notifier holds both modes, so that each
/// keeps its rows, its hero and its filters while the other shows (OV3 §4.4
/// rule 4).
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListFailure,
        AniListMedia,
        AniListOffline,
        AniListTitleLanguage,
        MetadataCancelled,
        PrefKey,
        PrefKeys,
        Preferences,
        ProfilePreferences,
        TmdbClient,
        TmdbFailure,
        TmdbFilters,
        TmdbList,
        TmdbListItem,
        TmdbNoKey,
        TmdbOffline,
        TmdbRefused;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/list_ages.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/lifecycle/pressure_drop.dart';
import 'package:skystream/common/metadata/explore_feed_state.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, tmdbClientProvider;
import 'package:skystream/common/metadata/tmdb_key.dart' show onTmdbKeyChange;

export 'package:skystream/common/metadata/explore_feed_state.dart';

part 'explore_feed.g.dart';

/// Explore's feed (Ruling 3F-12): both modes' rows, heroes and filters, the
/// Explore language and the title language.
///
/// - **Its build:** the mode, the Explore language and the title language,
///   read from the preferences' cache, which is loaded before the shell, so
///   that Explore's first request asks the persisted mode (Ruling 3F-8). A
///   stored language [kExploreLanguages] doesn't list reads
///   [kExploreDefaultLanguage], as an unknown mode or title language reads
///   its default ([exploreLanguageOf]; Ruling 3F-46). Each mode's filters
///   come from the state the build replaces, so that they outlive a drop.
///   Every row and both heroes are idle, and nothing is asked. TMDB's key
///   reads missing while `TmdbClient.hasKey` is false; Anime needs none.
/// - **The asks:** a row asks once the page builds its slot, and the hero
///   once the page shows it; neither asks again while its answer is young, so
///   a slot's second ask costs nothing (Ruling 3F-36). One ask brings a list,
///   for its row and for the hero together. Every request runs under a scope
///   of its own, a child of its mode's, and its answer lands only while that
///   scope stands.
/// - **A generation:** new filters, and for TMDB another language, cancel
///   what the mode asks and set its rows and hero idle, under a new
///   generation, at which the page asks again.
/// - **How old a list may be** (plan 3S, decision 14; [ListAges]): one that is
///   30 minutes old, or older than the person's last [refresh], is asked
///   again by the return while it is on the page, else when its slot is next
///   built. What shows stays until its answer comes, and one that fails
///   changes nothing. drift may give the answer, but none from before the
///   last refresh.
/// - **The leave and the return** (Ruling 3F-13): the holder's, at
///   `ref.onCancel` and `ref.onResume`. A leave cuts both modes' requests,
///   so that none waits in AniList's queue while another screen shows, and
///   leaves what was loading loading; the return, a microtask on, while
///   Explore shows, asks again what the leave cut. The app's own return to
///   the foreground over Explore is one too.
/// - **The hold** (carry C-A; Ruling 3F-82, I1): while Explore isn't
///   watched, as under a covering page, a row or a hero the page asks for
///   is held, not asked, so nothing leaves while Explore is hidden; the
///   return asks each held one once, with what the leave cut.
/// - **The drop** ([PressureDrop]): at a critical warning, [droppedState],
///   each mode's filters alone; what the holder asks cancelled.
///
/// Each method does nothing on the dropped state: the feed then has no
/// holder until something builds it again.
@Riverpod(keepAlive: true)
class ExploreFeed extends _$ExploreFeed
    with PressureDrop<_ExploreHolder, ExploreFeedState, ExploreFeedState> {
  /// The last generation given out: one more for each mode's first at each
  /// build, and at each new one, so that no two are alike while the
  /// notifier lives, across builds.
  int _generations = 0;

  /// The slots on the page and the last pull, which outlive each build.
  final _kept = _Kept();

  @override
  ExploreFeedState build() {
    holdNone();
    final prefs = ref.read(preferencesProvider);
    final (tmdbFilters, animeFilters) = switch (stateOrNull) {
      ExploreFeedLive(:final tmdb, :final anime) => (
        tmdb.filters,
        anime.filters,
      ),
      ExploreFeedDropped(:final tmdbFilters, :final animeFilters) => (
        tmdbFilters,
        animeFilters,
      ),
      null => (const ExploreFilters(), const ExploreFilters()),
    };
    final start = ExploreFeedLive(
      mode: exploreModeOf(prefs.peek(PrefKeys.exploreMode)),
      language: exploreLanguageOf(prefs.peek(PrefKeys.exploreLanguage)),
      titleLanguage: aniListTitleLanguageOf(
        prefs.peek(PrefKeys.exploreAnimeTitleLanguage),
      ),
      tmdb: _idleFeed(
        ExploreMode.tmdb,
        filters: tmdbFilters,
        generation: ++_generations,
        key: ref.read(tmdbClientProvider).hasKey
            ? ExploreKeyState.usable
            : ExploreKeyState.missing,
      ),
      anime: _idleFeed(
        ExploreMode.anime,
        filters: animeFilters,
        generation: ++_generations,
        key: ExploreKeyState.usable,
      ),
    );
    // The container, not this build's ref: TMDB's and AniList's clients are
    // read at each request, and a client built again is the next request's.
    final container = ref.container;
    final built = ref;
    final holder = _ExploreHolder(
      start,
      kept: _kept,
      prefs: prefs,
      tmdb: () => container.read(tmdbClientProvider),
      aniList: () => container.read(aniListClientProvider),
      nextGeneration: () => ++_generations,
      // Explore shows while the feed has an active listener.
      watched: () => built.mounted && !built.isPaused,
      emit: (next) {
        if (built.mounted) state = next;
      },
    );
    // A key saved or cleared in Settings is as good as the page's Retry, once
    // Explore shows.
    onTmdbKeyChange(ref, holder.keyChanged);
    // The two languages that the sync or a restored backup brings.
    final languages = prefs
        .changesOf(const [
          PrefKeys.exploreLanguage,
          PrefKeys.exploreAnimeTitleLanguage,
        ])
        .listen((_) => holder.languagesStored());
    // The app's return to the foreground, over Explore, is one of Explore's
    // too (plan 3S, decision 14).
    final foreground = ref.read(appLifecycleControllerProvider).foreground;
    void onForeground() {
      if (foreground.value) holder.back();
    }

    foreground.addListener(onForeground);
    ref
      ..onDispose(holder.close)
      ..onDispose(languages.cancel)
      ..onDispose(() => foreground.removeListener(onForeground));
    // The low-memory drop: the holder held as this build's, registered on the
    // memory-pressure bus, and its leave at `ref.onCancel`; its return primed,
    // should this build be made unwatched.
    holdForDrop(
      holder,
      listenOnce: () => built.container
          .listen<ExploreFeedState>(exploreFeedProvider, (_, _) {})
          .close(),
    );
    ref.onResume(holder.back);
    return start;
  }

  /// Asks [mode]'s row [row] once the page builds it (Rulings 3F-12 and
  /// 3F-36): an idle row becomes loading and asks page 1 of its list; a row
  /// whose list is due (plan 3S, decision 14) asks it again and shows what it
  /// has meanwhile; any other is left as it is. While Explore isn't watched,
  /// as when a covered page is built again, an idle row is held instead: it
  /// stays idle, nothing is sent, and the return asks it once (carry C-A;
  /// Ruling 3F-82, I1).
  ///
  /// - **TMDB:** `list(kExploreTmdbRows[row])` with the mode's filters and
  ///   the Explore language's part (`tmdbFiltersOf`), its titles in en-US;
  ///   nothing while its key isn't usable, nor for a row that is gone while
  ///   the mode is narrowed ([exploreHasTmdbRow]). The answer is cut to
  ///   [kExploreRowItems], and lands as [ExploreRowShown], as
  ///   [ExploreRowEmpty], or as [ExploreRowFailed]: offline for a
  ///   [TmdbOffline], a 403 that is no bot check among them, else other. No
  ///   key, or a refused one, met by a list with nothing to show, is the key's
  ///   failure: the key reads missing or refused, what TMDB is asked is
  ///   cancelled, and its rows and hero go idle.
  /// - **Anime:** `section(kExploreAnimeRows[row])` with the mode's filters
  ///   as AniList's (`aniListFiltersOf`). The answer is cut to
  ///   [kExploreRowItems], and lands as TMDB's does, failed offline for an
  ///   outage, else other: a 429 among them, with no wait shown (Ruling
  ///   3F-13). AniList's client sends one request at a time,
  ///   `kAniListMinGap` apart, in the order the rows ask. It reads no key.
  void want(ExploreMode mode, int row) => holder?.want(mode, row);

  /// Asks [mode]'s hero once the page shows it (Rulings 3F-12 and 3F-36): an
  /// idle hero becomes loading, and its lists that are due are asked again;
  /// any other is left as it is. While Explore isn't watched, an idle hero is
  /// held as a row is ([want]).
  ///
  /// - **TMDB** (plan 3S, decision 16): the day's trending; while a filter or
  ///   a language narrows the mode, films and series in turn from the lists of
  ///   its rows, asked for them and the hero together. Its first
  ///   [kExploreHeroSlides] ask their details, all at once, in en-US with the
  ///   Explore language's images, for a logo and up to three genres. A details
  ///   call that fails leaves its slide on the list's art and title. No key,
  ///   or a refused one, met before the hero shows, is the key's failure, as a
  ///   row's is (Ruling 3F-53, M1).
  /// - **Anime:** it takes row 1's first [kExploreHeroSlides], each with its
  ///   ani.zip mapping asked at once, on ani.zip's own queue, for its logo and
  ///   its fanart. A mapping that fails leaves its slide on AniList's banner.
  ///
  /// Without a title it is [ExploreHeroNone], which says why (decision 15).
  void wantHero(ExploreMode mode) => holder?.wantHero(mode);

  /// Chooses [mode] (Ruling 3F-12): written to `PrefKeys.exploreMode`, and
  /// what the other mode asks cancelled, its loading rows and hero idle, what
  /// landed kept. It asks nothing itself: the page asks what it builds.
  void setMode(ExploreMode mode) => holder?.setMode(mode);

  /// [mode]'s filters, from the person's Filters (Ruling 3F-12): filters
  /// equal to the mode's do nothing. New ones are a new generation: what the
  /// mode asks cancelled, so that none of it lands, and its rows and hero
  /// idle.
  void applyFilters(ExploreMode mode, ExploreFilters filters) =>
      holder?.applyFilters(mode, filters);

  /// The Explore language [code], one of [kExploreLanguages] (Ruling 3F-12),
  /// read as the build reads a stored one, so that the session and its next
  /// build agree: a code the table doesn't list reads
  /// [kExploreDefaultLanguage] ([exploreLanguageOf]; Ruling 3F-53, M3). The
  /// language as read is written to `PrefKeys.exploreLanguage`, and another
  /// than the feed's is a new TMDB generation, whose rows ask with its part.
  void setLanguage(String code) => holder?.setLanguage(code);

  /// The language AniList's titles are shown in (Ruling 3F-12): written to
  /// `PrefKeys.exploreAnimeTitleLanguage`, and the state's. Nothing is
  /// asked: Anime's rows and hero stay as they are, and the page shows their
  /// titles in it.
  void setTitleLanguage(AniListTitleLanguage language) =>
      holder?.setTitleLanguage(language);

  /// Asks [mode]'s row [row] again when it failed (Ruling 3F-12), as [want]
  /// asks an idle one. A hero that has no slide for this failure loads with it
  /// (Ruling 3F-54).
  void retryRow(ExploreMode mode, int row) => holder?.retryRow(mode, row);

  /// The page's Retry for [mode] (Ruling 3F-12): for TMDB, its key read
  /// again, usable while `TmdbClient.hasKey` holds, else missing; then, while
  /// the mode can ask, every list that failed asked again, each with its row
  /// and the hero that waits for it. Anime reads no key.
  void retry(ExploreMode mode) => holder?.retry(mode);

  /// The Retry of [mode]'s hero that has no slide for a failure
  /// ([ExploreNoSlides.failed]; plan 3S, decision 15): those of its lists that
  /// failed are asked again, and their rows load with it. Any other hero is
  /// left as it is.
  void retryHero(ExploreMode mode) => holder?.retryHero(mode);

  /// The page has built a slot of [mode]'s row [row], one that is 0 high too
  /// (plan 3S, decision 14). The row is on the page until [slotGone], for a
  /// return and a [refresh] to ask, and is wanted ([want]) a microtask on, if
  /// its slot is still there: so a slot says it from `initState`, where no
  /// provider may change. At a new generation, or in another mode, a slot
  /// that stays says [slotGone] and this again.
  void slotBuilt(ExploreMode mode, int row) {
    final slot = (mode, row);
    _kept.slots.update(slot, (count) => count + 1, ifAbsent: () => 1);
    scheduleMicrotask(() {
      if (_kept.slots.containsKey(slot)) holder?.want(mode, row);
    });
  }

  /// A slot of [mode]'s row [row] is gone ([slotBuilt]). What the row asked
  /// goes on, and nothing changes: a slot says it from `dispose`.
  void slotGone(ExploreMode mode, int row) {
    final slot = (mode, row);
    final left = (_kept.slots[slot] ?? 0) - 1;
    if (left > 0) {
      _kept.slots[slot] = left;
    } else {
      _kept.slots.remove(slot);
    }
  }

  /// The person's pull in Movies & Shows (plan 3S, decision 14): what loads
  /// is cancelled, and each row on the page and each list of the hero is
  /// asked anew, past every answer TMDB gave before now. What shows stays
  /// until its answer comes, and a list that fails changes nothing, offline
  /// too. Any other row is asked in the same way when its slot is next built.
  ///
  /// It completes, never with an error, once nothing is on its way, or once
  /// it is cut: Explore left, another mode, other filters. A pull while one
  /// runs is that one. In Anime mode, where AniList takes a request every 2 s,
  /// while Explore doesn't show, and without a usable key there is none: it
  /// completes at once.
  Future<void> refresh() => holder?.refresh() ?? Future.value();

  /// The drop's own state (Ruling 3F-12), which [PressureDrop] sets at a
  /// critical warning: at once while Explore doesn't show the feed, else once
  /// Explore is left. It holds each mode's filters alone, which the next
  /// build keeps, with every row idle; the holder's drop cancels both scopes.
  @override
  ExploreFeedState get droppedState => switch (state) {
    ExploreFeedLive(:final tmdb, :final anime) => ExploreFeedDropped(
      tmdbFilters: tmdb.filters,
      animeFilters: anime.filters,
    ),
    final ExploreFeedDropped dropped => dropped,
  };
}

/// [mode]'s feed with nothing asked: [filters], [generation] and [key], its
/// hero and each of its rows idle.
ExploreModeFeed _idleFeed(
  ExploreMode mode, {
  required ExploreFilters filters,
  required int generation,
  required ExploreKeyState key,
}) => ExploreModeFeed(
  filters: filters,
  generation: generation,
  key: key,
  hero: const ExploreHeroIdle(),
  rows: _idleRows(mode),
);

/// Each of [mode]'s rows idle: TMDB's eight, Anime's six, and none of
/// Stremio's, which are `ExploreCatalogs`'.
List<ExploreRowLoad> _idleRows(ExploreMode mode) => List.unmodifiable(
  List.filled(switch (mode) {
    ExploreMode.tmdb => kExploreTmdbRows.length,
    ExploreMode.anime => kExploreAnimeRows.length,
    ExploreMode.stremio => 0,
  }, const ExploreRowIdle()),
);

/// What [state] holds of the titles it was given, in bytes (Ruling 3F-12),
/// which the memory check reports: 2 bytes for each UTF-16 unit of every
/// string of every row's titles and of both heroes' slides. It is 0 while
/// nothing is held: on the dropped state, and while no row and no hero has
/// landed.
///
/// A TMDB title's strings are its title, its poster, its backdrop and its
/// language's code; an anime's, its three titles, its cover, its banner, its
/// format, its status and its genres; a slide's, its title's, its logo, and
/// its genres or its fanart. The Explore language and the filters, the
/// person's choices, count for nothing.
int exploreFeedBytesOf(ExploreFeedState state) {
  if (state is! ExploreFeedLive) return 0;
  var units = 0;
  for (final feed in [state.tmdb, state.anime]) {
    for (final row in feed.rows) {
      if (row is! ExploreRowShown) continue;
      for (final item in row.items) {
        units += switch (item) {
          ExploreTmdbItem(:final item) => _unitsOfTmdb(item),
          ExploreAniListItem(:final media) => _unitsOfAniList(media),
        };
      }
    }
    if (feed.hero case ExploreHeroShown(:final slides)) {
      for (final slide in slides) {
        units += switch (slide) {
          ExploreTmdbSlide(:final item, :final logoUrl, :final genres) =>
            _unitsOfTmdb(item) + _unitsOf(logoUrl) + _unitsOfAll(genres),
          ExploreAniListSlide(:final media, :final logoUrl, :final fanartUrl) =>
            _unitsOfAniList(media) + _unitsOf(logoUrl) + _unitsOf(fanartUrl),
        };
      }
    }
  }
  return 2 * units;
}

/// The UTF-16 units of [item]'s strings.
int _unitsOfTmdb(TmdbListItem item) =>
    item.title.length +
    _unitsOf(item.posterUrl) +
    _unitsOf(item.backdropUrl) +
    _unitsOf(item.originalLanguage);

/// The UTF-16 units of [media]'s strings.
int _unitsOfAniList(AniListMedia media) =>
    _unitsOf(media.titleEnglish) +
    _unitsOf(media.titleRomaji) +
    _unitsOf(media.titleNative) +
    _unitsOf(media.coverUrl) +
    _unitsOf(media.bannerUrl) +
    _unitsOf(media.format) +
    _unitsOf(media.status) +
    _unitsOfAll(media.genres);

/// The UTF-16 units of [text], none for none.
int _unitsOf(String? text) => text?.length ?? 0;

/// The UTF-16 units of [texts], together.
int _unitsOfAll(List<String> texts) =>
    texts.fold(0, (units, text) => units + text.length);

/// The language Explore asks TMDB's titles in, whatever the Explore language,
/// as v2 asked them: the Explore language filters titles by their own
/// language, and never translates them (Ruling 3F-12; EF§1.2).
const String _titlesIn = 'en-US';

/// The most genres a TMDB slide takes from its details: the hero's badges
/// show up to three (Ruling 3F-16; EF§3.4).
const int _slideGenres = 3;

/// The day's trending by its key, among a mode's lists ([_ExploreHolder]): no
/// row's, and TMDB's hero's own.
const int _trendingList = -1;

/// The rows whose films and series TMDB's hero takes in turn while the mode is
/// narrowed (plan 3S, decision 16): the popular ones, and when both came back
/// empty the newest, which ask for no least number of votes.
final List<int> _popularRows = _rowsOf(const [
  TmdbList.popularMovies,
  TmdbList.popularTv,
]);
final List<int> _newestRows = _rowsOf(const [
  TmdbList.nowPlayingMovies,
  TmdbList.airingTodayTv,
]);

/// Each list [mode]'s hero may come to read ([_ExploreHolder._pickOf]).
List<int> _heroListsOf(ExploreMode mode) => switch (mode) {
  ExploreMode.tmdb => [..._popularRows, ..._newestRows, _trendingList],
  ExploreMode.anime => const [0],
  ExploreMode.stremio => const [],
};

/// The places of [lists] among TMDB mode's rows.
List<int> _rowsOf(List<TmdbList> lists) =>
    List.unmodifiable(lists.map(kExploreTmdbRows.indexOf));

/// What outlives a build of [ExploreFeed] and its drop at a memory warning
/// (plan 3S, decision 14): what the page and the person told the feed.
final class _Kept {
  /// How many slots of a row the page has built, by its mode and the row: a
  /// row with none isn't on the page.
  final slots = <(ExploreMode, int), int>{};

  /// When the person last refreshed Movies & Shows: an answer stored before
  /// it is no answer to any of TMDB's lists since.
  DateTime? pulledAt;
}

/// What one mode asks now, cut all together ([_ExploreHolder._renew]).
final class _Calls {
  /// The parent of each request's scope: an answer lands only while it
  /// stands.
  final scope = CallScope();

  /// The lists on their way, by their keys.
  final lists = <int>{};

  /// The lists of the hero's that were found old and not asked since: it asks
  /// each as it comes to read it, and so once, also when that ask fails and
  /// leaves the list old.
  final owed = <int>{};

  /// The slides on their way: the titles they are for, and their own scope.
  ({List<ExploreItem> titles, CallScope scope})? slides;

  /// The end of the refresh that runs, once nothing is on its way.
  Completer<void>? refresh;

  /// Ends the refresh when nothing is on its way.
  void settle() {
    if (lists.isEmpty && slides == null) _endRefresh();
  }

  /// Cancels every request, and ends the refresh.
  void cut() {
    scope.cancel();
    _endRefresh();
  }

  void _endRefresh() {
    refresh?.complete();
    refresh = null;
  }
}

/// What a hero takes its slides from, as the mode's lists stand
/// ([_ExploreHolder._pickOf]).
final class _HeroPick {
  const _HeroPick(this.lists, this.titles, {required this.none});

  /// The lists it reads, by their keys.
  final List<int> lists;

  /// Its titles, at most [kExploreHeroSlides]: null while one of [lists] has
  /// no answer yet, or is on its way.
  final List<ExploreItem>? titles;

  /// Why there is no slide, when there is no title.
  final ExploreNoSlides none;

  /// Whether each of [lists] answered or failed, and none gave a title.
  bool get isEmpty => titles?.isEmpty ?? false;

  /// This pick, for a hero that reads [lists] to come to it.
  _HeroPick of(List<int> lists) => _HeroPick(lists, titles, none: none);
}

/// What one build of [ExploreFeed] holds (Ruling 3F-12): both modes' state as
/// it shows, what each mode asks now, how old its lists are, and what the
/// page asked for while Explore was hidden.
///
/// **One ask brings a list** ([_ask]), for its row and for the hero alike, so
/// that a list both show is asked once and held once (plan 3S, decision 16).
/// A list is known by its key within its mode: its row's place, or
/// [_trendingList].
///
/// Everything it reads it was given at the build, so it reads no `ref`:
/// TMDB's and AniList's clients through its `tmdb` and `aniList`, at each
/// call; whether Explore shows through its `watched`; and each state it makes
/// goes out through its `emit`. It sets nothing once closed: its build
/// disposed, or the feed dropped.
final class _ExploreHolder extends PressureDropHolder {
  _ExploreHolder(
    this._live, {
    required _Kept kept,
    required Preferences prefs,
    required TmdbClient Function() tmdb,
    required AniListClient Function() aniList,
    required int Function() nextGeneration,
    required bool Function() watched,
    required void Function(ExploreFeedState next) emit,
  }) : _kept = kept,
       _prefs = prefs,
       _tmdb = tmdb,
       _aniList = aniList,
       _nextGeneration = nextGeneration,
       _isWatched = watched,
       _emit = emit;

  final _Kept _kept;
  final Preferences _prefs;
  final TmdbClient Function() _tmdb;
  final AniListClient Function() _aniList;
  final int Function() _nextGeneration;
  final bool Function() _isWatched;
  final void Function(ExploreFeedState next) _emit;

  /// Both modes as they show: the notifier's state.
  ExploreFeedLive _live;

  /// The day's trending ([_trendingList]) as a row's state: its first
  /// [kExploreHeroSlides], for the hero alone, so the notifier's state holds
  /// none of it.
  ExploreRowLoad _trending = const ExploreRowIdle();

  /// What each mode asks now.
  final Map<ExploreMode, _Calls> _calls = {
    for (final mode in ExploreMode.values) mode: _Calls(),
  };

  /// How old each mode's lists are, by their keys (plan 3S, decision 14).
  final Map<ExploreMode, ListAges<int>> _ages = {
    for (final mode in ExploreMode.values) mode: ListAges(),
  };

  /// The idle rows the page asked for while a want may not ask ([_asking]),
  /// by their mode, and the idle heroes, with no row: the return asks them.
  final _held = <(ExploreMode, int?)>{};

  /// How many returns have begun: a return asks only while it is the last
  /// ([back]).
  int _returns = 0;

  /// Whether a return has begun and not yet decided, a microtask on
  /// ([back]).
  bool _returning = false;

  bool _closed = false;

  /// Whether it is closed: its build disposed, or the feed dropped.
  @override
  bool get closed => _closed;

  /// Whether Explore shows the feed: it has an active listener.
  ///
  /// Read as a want decides ([_asking]), after the read that found the
  /// notifier has ended: `ref.read` listens and closes its listen within
  /// the one call, so under a covering page, where Explore's own listen is
  /// paused, the feed is unwatched again by the time a want runs, however
  /// the page reads the notifier.
  @override
  bool get watched => !_closed && _isWatched();

  /// Whether a want may ask now (carry C-A; Ruling 3F-82, I1): Explore shows
  /// the feed, and no return is pending, as Home's feed decides
  /// (`home_feed.dart`). A listen that resumes the feed begins a return; a
  /// want made while one is pending, inside a read's momentary listen among
  /// them, is held, and the return asks it a microtask on, only if Explore
  /// shows then.
  bool get _asking => watched && !_returning;

  /// Explore was left (`ref.onCancel`; Ruling 3F-13): Explore's controller
  /// disposed by a tab switch, or its listen paused under a covering page.
  /// Both modes' requests are cut, so that none of Explore's waits in
  /// AniList's queue while another screen shows, and a refresh ends. What was
  /// loading stays loading, since a leave sets no state
  /// (`pressure_drop.dart`), and the return asks it again ([_comeBack]). A
  /// read's momentary listen under a covering page leaves too, and keeps what
  /// is held. It touches neither `ref` nor `state`.
  @override
  void leave() {
    if (_closed) return;
    for (final mode in ExploreMode.values) {
      _renew(mode);
    }
  }

  /// Explore came back: its listener's return (`ref.onResume`; Ruling 3F-13),
  /// at a pop's start or the tab's, or the app's to the foreground (plan 3S,
  /// decision 14). A microtask on, while Explore shows, it asks what the
  /// return owes ([_comeBack]), as Home's return decides (`home_feed.dart`):
  /// a read, whose momentary listen resumes and leaves the feed within one
  /// call, asks nothing, and of two returns in one turn only the last asks.
  /// Until then a want is held ([_asking]). It touches neither `ref` nor
  /// `state`.
  void back() {
    if (_closed) return;
    final at = ++_returns;
    _returning = true;
    scheduleMicrotask(() {
      if (at != _returns) return;
      _returning = false;
      if (watched) _comeBack();
    });
  }

  /// The return's asks, for each mode that can ask, its rows from the top and
  /// then its hero:
  /// - what a leave cut: a row or a hero that loads while nothing brings it
  ///   (Ruling 3F-13; 3F-6's review, C3);
  /// - what was held, while it is still idle (Ruling 3F-82, I1);
  /// - each list that is due of a row on the page, and of the hero of the mode
  ///   that shows, which the page always builds (plan 3S, decision 14). A row
  ///   that failed waits for its Retry.
  void _comeBack() {
    final held = {..._held};
    _held.clear();
    for (final mode in ExploreMode.values) {
      final feed = _live.feedOf(mode);
      if (feed.key != ExploreKeyState.usable) continue;
      for (final (row, load) in feed.rows.indexed) {
        final owed = switch (load) {
          ExploreRowIdle() => held.contains((mode, row)),
          ExploreRowLoading() => true,
          _ => _isBuilt(mode, row) && _ages[mode]!.isDue(row),
        };
        if (owed) _ask(mode, row);
      }
      final owed = switch (feed.hero) {
        ExploreHeroIdle() => held.contains((mode, null)),
        ExploreHeroLoading() => true,
        _ => mode == _live.mode,
      };
      if (owed) _askHero(mode);
    }
  }

  /// The drop's second step: closed, every request cancelled.
  @override
  void drop() => close();

  /// Closed: both modes' requests cancelled, so that nothing they asked
  /// lands, and nothing set after.
  void close() {
    if (_closed) return;
    _closed = true;
    for (final calls in _calls.values) {
      calls.cut();
    }
  }

  // -- What the page asks for --------------------------------------------------

  /// [ExploreFeed.want]'s.
  void want(ExploreMode mode, int row) {
    final feed = _live.feedOf(mode);
    if (_closed || feed.key != ExploreKeyState.usable || !_hasRow(mode, row)) {
      return;
    }
    final idle = feed.rows[row] is ExploreRowIdle;
    if (!_asking) {
      if (idle) _held.add((mode, row));
    } else if (idle || _ages[mode]!.isDue(row)) {
      _ask(mode, row);
    }
  }

  /// [ExploreFeed.wantHero]'s.
  void wantHero(ExploreMode mode) {
    final feed = _live.feedOf(mode);
    if (_closed || feed.key != ExploreKeyState.usable) return;
    if (_asking) {
      _askHero(mode);
    } else if (feed.hero is ExploreHeroIdle) {
      _held.add((mode, null));
    }
  }

  /// [ExploreFeed.refresh]'s.
  Future<void> refresh() {
    const mode = ExploreMode.tmdb;
    if (!_asking ||
        _live.mode != mode ||
        _live.tmdb.key != ExploreKeyState.usable) {
      return Future.value();
    }
    if (_calls[mode]!.refresh case final running?) return running.future;
    _kept.pulledAt = clock.now();
    _ages[mode]!.refreshed();
    _renew(mode);
    final calls = _calls[mode]!..owed.addAll(_heroListsOf(mode));
    final refresh = calls.refresh = Completer();
    final rows = _live.tmdb.rows;
    // A row off the page that loaded or had failed is asked when its slot is
    // next built, as one that shows is, being due.
    _showFeed(
      mode,
      _live.tmdb._with(
        rows: List.unmodifiable([
          for (final (row, load) in rows.indexed)
            !_isBuilt(mode, row) &&
                    (load is ExploreRowLoading || load is ExploreRowFailed)
                ? const ExploreRowIdle()
                : load,
        ]),
      ),
    );
    for (var row = 0; row < rows.length; row++) {
      if (_isBuilt(mode, row) && _hasRow(mode, row)) _ask(mode, row);
    }
    _look(mode);
    calls.settle();
    return refresh.future;
  }

  /// [ExploreFeed.retryRow]'s.
  void retryRow(ExploreMode mode, int row) {
    if (_closed ||
        _live.feedOf(mode).key != ExploreKeyState.usable ||
        !_hasRow(mode, row)) {
      return;
    }
    _askAgain(mode, [row]);
  }

  /// [ExploreFeed.retryHero]'s.
  void retryHero(ExploreMode mode) {
    final feed = _live.feedOf(mode);
    if (_closed ||
        feed.key != ExploreKeyState.usable ||
        feed.hero != const ExploreHeroNone(ExploreNoSlides.failed)) {
      return;
    }
    _showHero(mode, const ExploreHeroLoading());
    _askAgain(mode, _pickOf(mode).lists);
  }

  /// [ExploreFeed.retry]'s.
  void retry(ExploreMode mode) => _retry(mode);

  /// Another TMDB key is in force, or none is: Movies & Shows' Retry, which
  /// sends nothing where nobody sees it, since the key comes from Settings.
  /// Under a covering page or another tab, and while a return is pending, what
  /// had failed loads, and the return asks what loads ([_comeBack]). While
  /// Anime mode shows it goes idle, and the page asks it as it builds it.
  void keyChanged() => _retry(
    ExploreMode.tmdb,
    held: !_asking || _live.mode != ExploreMode.tmdb,
  );

  void _retry(ExploreMode mode, {bool held = false}) {
    if (_closed) return;
    if (mode == ExploreMode.tmdb) {
      final key = _tmdb().hasKey
          ? ExploreKeyState.usable
          : ExploreKeyState.missing;
      var feed = _live.tmdb._with(key: key);
      final isUsable = key == ExploreKeyState.usable;
      if (!isUsable) {
        // Nothing brings what loads any more. The page asks for it anew once
        // there is one.
        _renew(mode);
        feed = feed._stopped();
      }
      _showFeed(mode, feed);
      if (!isUsable) return;
    }
    _askAgain(mode, [
      for (var row = 0; row < _live.feedOf(mode).rows.length; row++) row,
      if (mode == ExploreMode.tmdb) _trendingList,
    ], held: held);
  }

  /// Asks again those of [lists] that failed, in order. Each loads at once,
  /// and so does a hero that has no slide for one of them. With [held] none is
  /// asked, as [keyChanged] says.
  void _askAgain(ExploreMode mode, List<int> lists, {bool held = false}) {
    final failed = [
      for (final list in lists)
        if (_loadOf(mode, list) is ExploreRowFailed) list,
    ];
    final isIdle = held && _live.mode != mode;
    final hero = _live.feedOf(mode).hero;
    if (hero == const ExploreHeroNone(ExploreNoSlides.failed) &&
        _pickOf(mode).lists.any(failed.contains)) {
      _showHero(
        mode,
        isIdle ? const ExploreHeroIdle() : const ExploreHeroLoading(),
      );
    }
    for (final list in failed) {
      _put(
        mode,
        list,
        isIdle ? const ExploreRowIdle() : const ExploreRowLoading(),
      );
      if (!held) _ask(mode, list);
    }
  }

  // -- A list ------------------------------------------------------------------

  /// Asks [mode]'s list [list], an idle one loading from now on: nothing
  /// while it is on its way, so that no list is asked twice at once.
  void _ask(ExploreMode mode, int list) {
    final calls = _calls[mode]!;
    calls.owed.remove(list);
    if (!calls.lists.add(list)) return;
    if (_loadOf(mode, list) is ExploreRowIdle) {
      _put(mode, list, const ExploreRowLoading());
    }
    unawaited(_bring(mode, list, calls));
  }

  /// [mode]'s list [list], asked under [calls], and what comes of it, as
  /// [ExploreFeed.want] says:
  /// - an answer shows, and one equal to what shows tells nobody ([_show]);
  /// - a failure shows only while the list has nothing to show: titles, an
  ///   empty list and an earlier failure stay (plan 3S, decision 14).
  ///
  /// Then the hero looks again, when it reads this list.
  Future<void> _bring(ExploreMode mode, int list, _Calls calls) async {
    ExploreRowLoad landed;
    try {
      final titles = await _titlesOf(mode, list, calls.scope);
      landed = titles.isEmpty
          ? const ExploreRowEmpty()
          : ExploreRowShown(titles);
    } on MetadataCancelled {
      return;
    } on TmdbFailure catch (failure) {
      if (calls.scope.isCancelled) return;
      if (_loadOf(mode, list) is ExploreRowLoading && _keyFailed(failure)) {
        return;
      }
      landed = _failedOf(failure);
    } on AniListFailure catch (failure) {
      landed = _failedOf(failure);
    }
    if (calls.scope.isCancelled) return;
    calls.lists.remove(list);
    final answered = landed is! ExploreRowFailed;
    if (answered) _ages[mode]!.answered(list);
    if (answered || _loadOf(mode, list) is ExploreRowLoading) {
      _put(mode, list, landed);
    }
    if (_pickOf(mode).lists.contains(list)) _look(mode, answered: answered);
    calls.settle();
  }

  /// The titles of [mode]'s list [list], asked under [scope], at most
  /// [kExploreRowItems] of a row's:
  /// - **TMDB's:** page 1 with the mode's filters and the Explore language's
  ///   part, the day's trending with none, titled in en-US, and past what the
  ///   person's last refresh made old. A list that shows its answer takes no
  ///   old copy for a failure: it would pass for a new one.
  /// - **AniList's:** page 1 of its section with the mode's filters.
  Future<List<ExploreItem>> _titlesOf(
    ExploreMode mode,
    int list,
    CallScope scope,
  ) async {
    final filters = _live.feedOf(mode).filters;
    switch (mode) {
      case ExploreMode.tmdb:
        final trending = list == _trendingList;
        final asked = trending
            ? const TmdbFilters()
            : tmdbFiltersOf(filters, language: _live.language);
        final load = _loadOf(mode, list);
        final page = await _under(
          scope,
          (token) => _tmdb().list(
            trending ? TmdbList.trendingAll : kExploreTmdbRows[list],
            filters: asked,
            language: _titlesIn,
            notBefore: _kept.pulledAt,
            staleIfError: load is! ExploreRowShown && load is! ExploreRowEmpty,
            cancelToken: token,
          ),
        );
        return List.unmodifiable(
          page.items
              .take(trending ? kExploreHeroSlides : kExploreRowItems)
              .map(ExploreTmdbItem.new),
        );
      case ExploreMode.anime:
        final page = await _under(
          scope,
          (token) => _aniList().section(
            kExploreAnimeRows[list],
            filters: aniListFiltersOf(filters),
            cancelToken: token,
          ),
        );
        return List.unmodifiable(
          page.items.take(kExploreRowItems).map(ExploreAniListItem.new),
        );
      case ExploreMode.stremio:
        return const [];
    }
  }

  /// Whether [failure] is the key's (Ruling 3F-12): no key reads missing, a
  /// refused one refused; either cancels what TMDB is asked and sets its rows
  /// and hero idle, nothing held for the return.
  bool _keyFailed(TmdbFailure failure) {
    final key = _keyOf(failure);
    if (key == null) return false;
    _startAnew(ExploreMode.tmdb);
    _showFeed(
      ExploreMode.tmdb,
      _live.tmdb._with(
        key: key,
        hero: const ExploreHeroIdle(),
        rows: _idleRows(ExploreMode.tmdb),
      ),
    );
    return true;
  }

  // -- The hero ----------------------------------------------------------------

  /// Asks [mode]'s hero, an idle one loading from now on: each list it reads,
  /// or comes to read as they land, that is due now, and what else it needs
  /// ([_look]). Stremio's isn't the feed's.
  void _askHero(ExploreMode mode) {
    if (mode == ExploreMode.stremio) return;
    if (_live.feedOf(mode).hero is ExploreHeroIdle) {
      _showHero(mode, const ExploreHeroLoading());
    }
    final calls = _calls[mode]!;
    calls.owed.addAll([
      for (final list in _heroListsOf(mode))
        if (_ages[mode]!.isDue(list) && !calls.lists.contains(list)) list,
    ]);
    _look(mode);
  }

  /// What [mode]'s hero takes its slides from now (plan 3S, decisions 15 and
  /// 16):
  /// - **Anime:** row 1's titles (Ruling 3F-12), with no line.
  /// - **Movies & Shows, not narrowed:** the day's trending.
  /// - **Narrowed by a genre, a year or a rating:** films and series in turn
  ///   from the popular rows, and when both came back empty, from the newest,
  ///   with no line. What matches shows, one title too.
  /// - **Narrowed by a language alone:** the popular rows' while they give
  ///   [kExploreHeroLeast] titles, else the day's trending of every language,
  ///   and if that gives none, what the popular rows have.
  ///
  /// A list that failed leaves the titles of the other; without one, the
  /// failure is why there is no slide.
  _HeroPick _pickOf(ExploreMode mode) {
    final filters = _live.feedOf(mode).filters;
    final none = filters.isEmpty
        ? ExploreNoSlides.nothingHere
        : ExploreNoSlides.nothingMatches;
    if (mode == ExploreMode.anime) return _read(mode, const [0], none: none);
    _HeroPick trending() => _read(mode, const [_trendingList], none: none);
    if (!_isNarrowed) return trending();
    final popular = _read(mode, _popularRows, none: none);
    if (popular.titles == null) return popular;
    // Whether the popular rows have something to say where the next lists have
    // no title: titles, or a failure.
    final speaks = !popular.isEmpty || popular.none == ExploreNoSlides.failed;
    if (!filters.isEmpty) {
      if (speaks) return popular;
      return _read(
        mode,
        _newestRows,
        none: none,
      ).of([..._popularRows, ..._newestRows]);
    }
    if (popular.titles!.length >= kExploreHeroLeast) return popular;
    final every = trending();
    return (every.isEmpty && speaks ? popular : every).of([
      ..._popularRows,
      _trendingList,
    ]);
  }

  /// What [mode]'s [lists] give a hero together: their titles in turn, and [none]
  /// as why there is no slide, unless one of them failed.
  _HeroPick _read(
    ExploreMode mode,
    List<int> lists, {
    required ExploreNoSlides none,
  }) {
    final loads = [for (final list in lists) _loadOf(mode, list)];
    final waits =
        lists.any(_calls[mode]!.lists.contains) ||
        loads.any(
          (load) => load is ExploreRowIdle || load is ExploreRowLoading,
        );
    return _HeroPick(
      lists,
      waits
          ? null
          : _inTurn([
              for (final load in loads)
                if (load is ExploreRowShown) load.items,
            ]),
      none: loads.any((load) => load is ExploreRowFailed)
          ? ExploreNoSlides.failed
          : none,
    );
  }

  /// Brings [mode]'s hero to what its lists hold now ([_pickOf]): asks those
  /// that have no answer or are owed ([_Calls.owed]), and once none is on its
  /// way, shows why there is no slide, or the slides. What it shows stays
  /// until then. An idle hero, which the page hasn't asked for, stays idle.
  ///
  /// A title that the hero shows keeps its art, and each other title's is
  /// asked, all at once, in place of what is on its way for other titles; and
  /// when one of its lists was [answered], that of a title it shows with none,
  /// as its ask may have failed.
  void _look(ExploreMode mode, {bool answered = false}) {
    final hero = _live.feedOf(mode).hero;
    if (hero is ExploreHeroIdle) return;
    final calls = _calls[mode]!;
    final pick = _pickOf(mode);
    final asks = [
      for (final list in pick.lists)
        if (_loadOf(mode, list) is ExploreRowIdle ||
            _loadOf(mode, list) is ExploreRowLoading ||
            calls.owed.contains(list))
          list,
    ];
    for (final list in asks) {
      _ask(mode, list);
    }
    // It looks again as each of them lands.
    final titles = pick.titles;
    if (titles == null || asks.isNotEmpty) return;
    if (calls.slides case final asked?) {
      if (listEquals(asked.titles, titles)) return;
      asked.scope.cancel();
      calls.slides = null;
    }
    final slides = [
      for (final title in titles)
        hero is ExploreHeroShown
            ? _slideAmong(hero.slides, title, again: answered)
            : null,
    ];
    if (slides.contains(null)) {
      final scope = CallScope(parent: calls.scope);
      calls.slides = (titles: titles, scope: scope);
      unawaited(_bringSlides(mode, titles, slides, calls, scope));
      return;
    }
    _showHero(
      mode,
      titles.isEmpty
          ? ExploreHeroNone(pick.none)
          : ExploreHeroShown(List.unmodifiable(slides)),
    );
  }

  /// [mode]'s hero with the slides of [titles], once the art of each that
  /// [slides] has none for has come, asked under [scope], one of [calls]
  /// (Ruling 3F-12).
  Future<void> _bringSlides(
    ExploreMode mode,
    List<ExploreItem> titles,
    List<ExploreSlide?> slides,
    _Calls calls,
    CallScope scope,
  ) async {
    final List<ExploreSlide> landed;
    try {
      landed = await Future.wait([
        for (final (index, title) in titles.indexed)
          if (slides[index] case final slide?)
            Future.value(slide)
          else
            switch (title) {
              ExploreTmdbItem(:final item) => _tmdbSlideOf(scope, item),
              ExploreAniListItem(:final media) => _animeSlideOf(scope, media),
            },
      ]);
    } on MetadataCancelled {
      return;
    } on TmdbFailure catch (failure) {
      if (!scope.isCancelled) _keyFailed(failure);
      return;
    }
    if (scope.isCancelled) return;
    scope.detach();
    calls.slides = null;
    _showHero(mode, ExploreHeroShown(List.unmodifiable(landed)));
    calls.settle();
  }

  /// [item]'s slide under [scope]: its details in en-US, with the Explore
  /// language's images, give its logo and up to three genres. A details call
  /// that fails leaves the slide on the list's art and title, but for the
  /// key's failure while the hero has nothing to show, which is the mode's
  /// ([_keyFailed]; Ruling 3F-53, M1); a cancel goes on as it is.
  Future<ExploreSlide> _tmdbSlideOf(CallScope scope, TmdbListItem item) async {
    final language = _live.language;
    try {
      final details = await _under(
        scope,
        (token) => _tmdb().details(
          item.kind,
          item.id,
          language: _titlesIn,
          imageLanguage: language,
          cancelToken: token,
        ),
      );
      return ExploreTmdbSlide(
        item: item,
        logoUrl: details.logoUrl,
        genres: List.unmodifiable(details.genres.take(_slideGenres)),
      );
    } on TmdbFailure catch (failure) {
      if (_keyOf(failure) != null && _live.tmdb.hero is ExploreHeroLoading) {
        rethrow;
      }
      return ExploreTmdbSlide(item: item);
    }
  }

  /// [media]'s slide under [scope]: its ani.zip mapping, on ani.zip's own
  /// queue, gives its logo and its fanart. A mapping that fails, whatever its
  /// failure, leaves the slide on AniList's banner; a cancel goes on as it is.
  Future<ExploreSlide> _animeSlideOf(
    CallScope scope,
    AniListMedia media,
  ) async {
    try {
      final mapping = await _under(
        scope,
        (token) => _aniList().mapping(media.id, cancelToken: token),
      );
      return ExploreAniListSlide(
        media: media,
        logoUrl: mapping.logoUrl,
        fanartUrl: mapping.fanartUrl,
      );
    } on AniListFailure {
      return ExploreAniListSlide(media: media);
    }
  }

  // -- The generations ---------------------------------------------------------

  /// [ExploreFeed.setMode]'s. What was held of the other mode is forgotten
  /// with what loaded: the page asks again for what it builds.
  void setMode(ExploreMode mode) {
    if (_closed) return;
    _write(PrefKeys.exploreMode, mode.name);
    var next = _live._with(mode: mode);
    for (final other in ExploreMode.values) {
      if (other == mode) continue;
      _renew(other);
      _held.removeWhere((want) => want.$1 == other);
      next = next._withFeed(other, next.feedOf(other)._stopped());
    }
    _show(next);
  }

  /// [ExploreFeed.applyFilters]'s.
  void applyFilters(ExploreMode mode, ExploreFilters filters) {
    if (_closed || filters == _live.feedOf(mode).filters) return;
    _show(_nextGenerationOf(_live, mode, filters: filters));
  }

  /// [ExploreFeed.setLanguage]'s: [code] read as the build reads it.
  void setLanguage(String code) {
    if (_closed) return;
    final language = exploreLanguageOf(code);
    _write(PrefKeys.exploreLanguage, language);
    _speak(language);
  }

  /// Takes the languages as they are stored now, and writes nothing: whoever has
  /// changed them did.
  void languagesStored() {
    if (_closed) return;
    _speak(exploreLanguageOf(_prefs.peek(PrefKeys.exploreLanguage)));
    _nameIn(
      aniListTitleLanguageOf(_prefs.peek(PrefKeys.exploreAnimeTitleLanguage)),
    );
  }

  /// Another language than the feed's is a new generation of Movies & Shows.
  void _speak(String language) {
    if (language == _live.language) return;
    _show(_nextGenerationOf(_live._with(language: language), ExploreMode.tmdb));
  }

  /// [ExploreFeed.setTitleLanguage]'s: nothing asked, no generation.
  void setTitleLanguage(AniListTitleLanguage language) {
    if (_closed) return;
    _write(PrefKeys.exploreAnimeTitleLanguage, language.name);
    _nameIn(language);
  }

  /// Anime's titles in [language], as they are.
  void _nameIn(AniListTitleLanguage language) {
    if (language == _live.titleLanguage) return;
    _show(_live._with(titleLanguage: language));
  }

  /// [live] at a new generation of [mode]'s (Ruling 3F-12): what the mode asks
  /// cancelled, so that none of it lands; its rows and hero idle; with
  /// [filters] when given.
  ExploreFeedLive _nextGenerationOf(
    ExploreFeedLive live,
    ExploreMode mode, {
    ExploreFilters? filters,
  }) {
    _startAnew(mode);
    final feed = live.feedOf(mode);
    return live._withFeed(
      mode,
      _idleFeed(
        mode,
        filters: filters ?? feed.filters,
        generation: _nextGeneration(),
        key: feed.key,
      ),
    );
  }

  // -- Its parts ---------------------------------------------------------------

  /// What [mode] asks cancelled, so that none of it lands, and a refresh
  /// ended with it: what it asks next is new.
  void _renew(ExploreMode mode) {
    _calls[mode]!.cut();
    _calls[mode] = _Calls();
  }

  /// [mode] with nothing asked, held or answered, for rows and a hero that go
  /// idle.
  void _startAnew(ExploreMode mode) {
    _renew(mode);
    _held.removeWhere((want) => want.$1 == mode);
    _ages[mode] = ListAges();
    if (mode == ExploreMode.tmdb) _trending = const ExploreRowIdle();
  }

  /// Whether a filter or the Explore language narrows Movies & Shows.
  bool get _isNarrowed =>
      exploreIsNarrowed(_live.tmdb.filters, language: _live.language);

  /// Whether [mode] has a row [row] now: Movies & Shows has six while it is
  /// narrowed (plan 3S, decision 18).
  bool _hasRow(ExploreMode mode, int row) => switch (mode) {
    ExploreMode.tmdb => exploreHasTmdbRow(row, narrowed: _isNarrowed),
    ExploreMode.anime => row >= 0 && row < kExploreAnimeRows.length,
    ExploreMode.stremio => false,
  };

  /// Whether the page has a slot of [mode]'s row [row]
  /// ([ExploreFeed.slotBuilt]).
  bool _isBuilt(ExploreMode mode, int row) =>
      _kept.slots.containsKey((mode, row));

  /// [mode]'s list [list] as it stands.
  ExploreRowLoad _loadOf(ExploreMode mode, int list) =>
      list == _trendingList ? _trending : _live.feedOf(mode).rows[list];

  /// [load] as [mode]'s list [list].
  void _put(ExploreMode mode, int list, ExploreRowLoad load) {
    if (list == _trendingList) {
      _trending = load;
    } else {
      _showFeed(mode, _live.feedOf(mode)._withRow(list, load));
    }
  }

  /// [hero] as [mode]'s.
  void _showHero(ExploreMode mode, ExploreHeroLoad hero) =>
      _showFeed(mode, _live.feedOf(mode)._with(hero: hero));

  /// [next] as what shows, told to the notifier, which tells nobody of one
  /// equal to the last: nothing once closed.
  void _show(ExploreFeedLive next) {
    if (_closed) return;
    _live = next;
    _emit(next);
  }

  /// [feed] as [mode]'s.
  void _showFeed(ExploreMode mode, ExploreModeFeed feed) =>
      _show(_live._withFeed(mode, feed));

  /// [value] written under [key], quietly: the preferences' cache takes it at
  /// once, and a write the platform refuses changes nothing on screen.
  void _write(PrefKey<String> key, String value) =>
      unawaited(_quietly(() => _prefs.set(key, value)));
}

/// The titles of [lists] in turn, the first of each, then the second, and so
/// on, a longer list alone at the end: at most [kExploreHeroSlides].
List<ExploreItem> _inTurn(List<List<ExploreItem>> lists) => [
  for (var place = 0; place < kExploreHeroSlides; place++)
    for (final list in lists)
      if (place < list.length) list[place],
].take(kExploreHeroSlides).toList();

/// The slide of [title] among [slides], with the title as it is now: none when
/// it isn't there, or when its art never came and is to be asked [again].
ExploreSlide? _slideAmong(
  List<ExploreSlide> slides,
  ExploreItem title, {
  required bool again,
}) {
  for (final slide in slides) {
    switch ((slide, title)) {
      case (
            ExploreTmdbSlide(:final item, :final logoUrl, :final genres),
            ExploreTmdbItem(item: final now),
          )
          when item.kind == now.kind && item.id == now.id:
        return !again || logoUrl != null || genres.isNotEmpty
            ? ExploreTmdbSlide(item: now, logoUrl: logoUrl, genres: genres)
            : null;
      case (
            ExploreAniListSlide(:final media, :final logoUrl, :final fanartUrl),
            ExploreAniListItem(media: final now),
          )
          when media.id == now.id:
        return !again || logoUrl != null || fanartUrl != null
            ? ExploreAniListSlide(
                media: now,
                logoUrl: logoUrl,
                fanartUrl: fanartUrl,
              )
            : null;
      case _:
    }
  }
  return null;
}

/// What [failure] says of TMDB's key (Ruling 3F-12): missing, refused, or
/// nothing.
ExploreKeyState? _keyOf(TmdbFailure failure) => switch (failure) {
  TmdbNoKey() => ExploreKeyState.missing,
  TmdbRefused() => ExploreKeyState.refused,
  _ => null,
};

/// [failure]'s row (Ruling 3F-12), a TMDB or an AniList failure: offline for
/// a [TmdbOffline], a 403 that is no bot check among them, and for an
/// [AniListOffline]; else other, AniList's 429 among them, with no wait
/// shown (Ruling 3F-13).
ExploreRowFailed _failedOf(Exception failure) => ExploreRowFailed(
  failure is TmdbOffline || failure is AniListOffline
      ? FailureReason.offline
      : FailureReason.other,
);

/// [call] under a scope of its own, a child of [parent], through
/// [withScopeToken], so that [parent]'s cancel reaches it in flight: detached
/// once it settles, however it settles (Ruling 3F-12).
Future<T> _under<T>(
  CallScope parent,
  Future<T> Function(CancelToken token) call,
) async {
  final scope = CallScope(parent: parent);
  try {
    return await withScopeToken(scope, call);
  } finally {
    scope.detach();
  }
}

/// Runs [write] and lets it fail: its error, thrown at once or its future's,
/// reaches no zone, and the write changes nothing.
Future<void> _quietly(Future<Object?> Function() write) async {
  try {
    await write();
  } on Object {
    // The cache already holds the value: the next write writes again.
  }
}

/// The feed's own copies of its states.
extension on ExploreFeedLive {
  /// This state with [mode], [language] or [titleLanguage].
  ExploreFeedLive _with({
    ExploreMode? mode,
    String? language,
    AniListTitleLanguage? titleLanguage,
  }) => ExploreFeedLive(
    mode: mode ?? this.mode,
    language: language ?? this.language,
    titleLanguage: titleLanguage ?? this.titleLanguage,
    tmdb: tmdb,
    anime: anime,
  );

  /// This state with [feed] as [mode]'s.
  ExploreFeedLive _withFeed(ExploreMode mode, ExploreModeFeed feed) =>
      ExploreFeedLive(
        mode: this.mode,
        language: language,
        titleLanguage: titleLanguage,
        tmdb: mode == ExploreMode.tmdb ? feed : tmdb,
        anime: mode == ExploreMode.anime ? feed : anime,
      );
}

/// The feed's own copies of a mode's feed.
extension on ExploreModeFeed {
  /// This feed with [key], [hero] or [rows].
  ExploreModeFeed _with({
    ExploreKeyState? key,
    ExploreHeroLoad? hero,
    List<ExploreRowLoad>? rows,
  }) => ExploreModeFeed(
    filters: filters,
    generation: generation,
    key: key ?? this.key,
    hero: hero ?? this.hero,
    rows: rows ?? this.rows,
  );

  /// This feed with row [row] as [load].
  ExploreModeFeed _withRow(int row, ExploreRowLoad load) => _with(
    rows: List.unmodifiable([
      for (final (index, old) in rows.indexed) index == row ? load : old,
    ]),
  );

  /// This feed with what loads stopped: its loading rows and hero idle, what
  /// landed kept.
  ExploreModeFeed _stopped() => _with(
    hero: hero is ExploreHeroLoading ? const ExploreHeroIdle() : hero,
    rows: List.unmodifiable([
      for (final row in rows)
        row is ExploreRowLoading ? const ExploreRowIdle() : row,
    ]),
  );
}
