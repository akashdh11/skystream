/// Explore's controller (plan 3F, Ruling 3F-14): Explore's view state, made
/// of what Explore's feed and the add-ons' catalogs say, and what a person does
/// on Explore.
library;

import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListSectionGrid,
        GridTarget,
        SettingsPage,
        StremioCatalogGrid,
        TmdbListGrid;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_row_titles.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/network_wait.dart' show NetworkWait;
import 'package:skystream/common/net/offline_probe.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';

part 'explore_controller.g.dart';

/// How long a pull on Stremio's page keeps its spinner at the most: a dead
/// add-on takes 20 s and more to say so.
const Duration kCatalogsPullMost = Duration(seconds: 6);

/// Explore's state, and what a person does there (plan 3F, Ruling 3F-14).
///
/// ## What it hears
///
/// It listens to Explore's feed with `fireImmediately`, and never watches it
/// nor reads its own state: its state is [exploreViewStateOf] of the feed as
/// last heard. A drop, which holds each mode's filters alone, reads as the
/// last state heard with those filters and every row and hero idle, so as
/// loading, until the feed is built again. A value heard during [build] is
/// only kept, and [build] makes the view of it.
///
/// A value heard after [build] is shown once the microtasks queued then have
/// run, the values of one turn in one view, as Home's controller shows its
/// own: a listener may be told during a frame's build, where no provider may
/// change its state. A covered Explore coming back after its feed dropped
/// builds the feed again as its screen's watch resumes, and the feed tells
/// its listeners then. A microtask never runs inside a build.
///
/// Its listen is what keeps the feed watched while Explore shows: a tab
/// switch disposes it, and a covering page pauses it, both the feed's leave
/// (Ruling 3F-13).
///
/// The add-ons' catalogs (`ExploreCatalogs`) it hears in the same way, but in
/// Stremio mode alone: another mode's page is a leave to them too.
///
/// ## A page that failed
///
/// The device is asked then whether it has a connection (plan 3I, decision 22),
/// once until a row loads or shows again, and the page stays as it was until
/// the answer is here ([_onceAsked]). It is asked too once a row among others
/// couldn't connect. With no connection the page waits for one ([NetworkWait]),
/// and loads by itself what couldn't connect ([_reach]); so it does at a return
/// to Explore, when the network came back meanwhile.
///
/// ## Its actions
///
/// Each acts on the feed as last heard, which its listen keeps current
/// within a call, and reaches the feed at once, with nothing awaited between
/// (Task 3F-6's review, C1): a page's post-frame asks come in one frame, and
/// a second ask must find the first's row loading, and ask nothing (Ruling
/// 3F-36).
@riverpod
class ExploreController extends _$ExploreController {
  /// The feed as last heard, a drop read as every row and hero idle.
  ExploreFeedLive _live = _idleLiveOf(
    null,
    const ExploreFilters(),
    const ExploreFilters(),
  );

  /// The add-ons' catalogs as last heard, and the listen that hears them; both
  /// null but in Stremio mode.
  ExploreCatalogsState? _catalogs;
  ProviderSubscription<ExploreCatalogsState>? _hearing;

  /// Whether a showing of what was heard is due, in a microtask.
  bool _due = false;

  /// Whether the device is offline, asked once the page or a row failed.
  late OfflineAsk _offline;

  /// Loads the page again once the network is back, while there is none.
  late NetworkWait _network;

  /// Whether something had failed to connect already as this build began, and
  /// is still to be loaded for it: the network may be back since, and nobody
  /// would hear of it.
  bool _hadFailed = false;

  /// The view last made, or null before this build's first.
  ExploreViewState? _made;

  @override
  ExploreViewState build() {
    var building = true;
    _made = null;
    _offline = OfflineAsk(
      () => ref.read(offlineProbeProvider),
      onAnswer: _showSoon,
    );
    _network = NetworkWait(ref, onBack: _reach);
    // The last build's went with it.
    _hearing = null;
    // The device may have answered while a page covered Explore.
    ref.onResume(() {
      if (_hadFailed) _showSoon();
    });
    ref.listen<ExploreFeedState>(exploreFeedProvider, (_, next) {
      _live = switch (next) {
        final ExploreFeedLive live => live,
        ExploreFeedDropped(:final tmdbFilters, :final animeFilters) =>
          _idleLiveOf(_live, tmdbFilters, animeFilters),
      };
      if (!building) _showSoon();
    }, fireImmediately: true);
    building = false;
    final view = _viewNow();
    _hadFailed = _unreached(view.body) > 0;
    return view;
  }

  /// The view of what was heard, with the catalogs' listen begun or ended as
  /// the mode says.
  ExploreViewState _viewNow() {
    if (_live.mode != ExploreMode.stremio) {
      _hearing?.close();
      _hearing = null;
      _catalogs = null;
    } else {
      _hearing ??= ref.listen(exploreCatalogsProvider, (_, next) {
        _catalogs = next;
        // The first is heard as the listen begins, for the view being made.
        if (_hearing != null) _showSoon();
      }, fireImmediately: true);
    }
    return _made = _onceAsked(exploreViewStateOf(_live, _catalogs));
  }

  /// [view] once the device was asked: a page that failed says that the device
  /// is offline when it is. Until the answer is here the page is as it was,
  /// loading; one that failed before anything of it showed, as at a return to
  /// the tab, says its rows' reason until then.
  ExploreViewState _onceAsked(ExploreViewState view) {
    final body = view.body;
    final unreached = _unreached(body);
    final about = body is ExploreFailed || unreached > 0
        ? (
            view.mode,
            _generationOf(view.mode),
            body is ExploreFailed ? null : unreached,
          )
        : null;
    final offline = _offline.of(about);
    // While the device is asked again the wait stays as it was, or it would miss
    // a network that comes back meanwhile.
    if (offline != null || about == null) {
      _network.says(offline: offline ?? false);
    }
    if (_hadFailed) {
      if (unreached == 0 || (offline ?? false)) {
        _hadFailed = false;
      } else if (offline != null) {
        scheduleMicrotask(_reachOnce);
      }
    }
    if (body is! ExploreFailed) return view;
    if (offline == null) {
      return switch (_made) {
        final before?
            when before.mode == view.mode &&
                before.body is! ExploreFailed &&
                before.filters == view.filters =>
          before,
        _ => view,
      };
    }
    return offline
        ? view.withBody(ExploreFailed(body.reason, offline: true))
        : view;
  }

  /// [_reach] for what had failed before this build, once Explore is on show.
  void _reachOnce() {
    if (!ref.mounted || ref.isPaused || !_hadFailed) return;
    _hadFailed = false;
    _reach();
  }

  /// Loads again, by itself, what couldn't connect: as the page's Retry does,
  /// but on Stremio's page only the rows that failed for it. Its Retry asks the
  /// empty ones too, which would come and go in front of the person.
  void _reach() {
    final body = _made?.body;
    if (_stremio && body is ExplorePage) {
      [
        for (final row in body.rows)
          if (_isUnreached(row)) row.id,
      ].forEach(retryCatalog);
    } else {
      retry();
    }
  }

  /// How much of [body] couldn't connect: a page that failed for it, or each
  /// row that did among others.
  static int _unreached(ExploreBody body) => switch (body) {
    ExploreFailed(reason: FailureReason.offline) => 1,
    ExplorePage(:final rows) => rows.where(_isUnreached).length,
    _ => 0,
  };

  static bool _isUnreached(ExploreRowView row) =>
      row.status == ExploreRowStatus.failed &&
      row.reason == FailureReason.offline;

  /// The generation of [mode]'s rows: always 0 in Stremio mode, which has none.
  int _generationOf(ExploreMode mode) =>
      mode == ExploreMode.stremio ? 0 : _live.feedOf(mode).generation;

  /// Chooses [mode], when it isn't the mode shown: the feed's `setMode`,
  /// which writes it and stops the other mode's loads. The page asks what
  /// it builds of it.
  void setMode(ExploreMode mode) {
    if (mode == _live.mode) return;
    _feed.setMode(mode);
  }

  /// Applies the overlay's draft at its close (Rulings 3F-10 and 3F-11),
  /// each part once, and only what differs from what shows:
  /// - [filters] as the shown mode's: a new generation;
  /// - the Explore [language], read as the feed reads a stored one
  ///   ([exploreLanguageOf]): written, and a new TMDB generation;
  /// - the [titleLanguage]: written, and no request; the titles held show in
  ///   it.
  ///
  /// Filters and languages equal to those shown ask nothing.
  void applyDraft(
    ExploreFilters filters, {
    String? language,
    AniListTitleLanguage? titleLanguage,
  }) {
    // The feed tells its listeners at each change, so read what showed
    // before the first.
    final live = _live;
    final feed = _feed;
    if (filters != live.feedOf(live.mode).filters) {
      feed.applyFilters(live.mode, filters);
    }
    if (language != null) {
      final code = exploreLanguageOf(language);
      if (code != live.language) feed.setLanguage(code);
    }
    if (titleLanguage != null && titleLanguage != live.titleLanguage) {
      feed.setTitleLanguage(titleLanguage);
    }
  }

  /// Removes [chip] by its × (Ruling 3F-10): a filter's chip clears it from
  /// the shown mode's filters, and the Language chip resets en-US. The Title
  /// Lang chip and the add-ons' have no ×, and remove nothing.
  void removeChip(ExploreChip chip) {
    final live = _live;
    final mode = live.mode;
    final filters = live.feedOf(mode).filters;
    switch (chip) {
      case ExploreGenreChip():
        _feed.applyFilters(mode, filters.withGenre(null));
      case ExploreYearChip():
        _feed.applyFilters(mode, filters.withYear(null));
      case ExploreRatingChip():
        _feed.applyFilters(mode, filters.withRating(null));
      case ExploreLanguageChip():
        if (live.language != kExploreDefaultLanguage) {
          _feed.setLanguage(kExploreDefaultLanguage);
        }
      case ExploreTitleLanguageChip() || ExploreAddonsChip():
        break;
    }
  }

  /// Clear (SRCH-20): the shown mode's genre, year and rating cleared, while
  /// any is set. The Explore language and the title language are no filters,
  /// and stay.
  void clearFilters() {
    final live = _live;
    if (live.feedOf(live.mode).filters.isEmpty) return;
    _feed.applyFilters(live.mode, const ExploreFilters());
  }

  /// Asks the shown mode's hero, once the page shows it (Ruling 3F-36): the
  /// feed's `wantHero`, at once, which leaves a hero whose lists are young as
  /// it is.
  void wantHero() => _stremio ? _addons.wantHero() : _feed.wantHero(_live.mode);

  /// The page has built a slot of the shown mode's row [row], one that is 0
  /// high too (plan 3S, decision 14): the feed's `slotBuilt`, which asks the
  /// row by itself, so that a slot calls this from `initState`. Stremio's rows
  /// have [catalogSlotBuilt].
  ///
  /// It returns what the slot calls once it is gone, from `dispose`: the
  /// feed's `slotGone` for the mode the slot was built in. At a new
  /// generation or another mode, a slot that stays calls that, and this again.
  void Function() slotBuilt(int row) {
    final mode = _live.mode;
    final feed = _feed..slotBuilt(mode, row);
    return () => feed.slotGone(mode, row);
  }

  /// [slotBuilt] for the row of the catalog [id] on Stremio's page: the
  /// catalogs' own, which asks it, and what the slot calls once it is gone.
  void Function() catalogSlotBuilt(String id) {
    final addons = _addons..slotBuilt(id);
    return () => addons.slotGone(id);
  }

  /// The person's pull (plan 3S, decision 14), which completes once what it
  /// asked is over, and never with an error: the feed's `refresh`, or the
  /// catalogs', which it waits for [kCatalogsPullMost] at the most; what still
  /// runs lands by itself. Over a state of Stremio's page, which has no row
  /// that could be asked again, it is the page's Retry. Anime has none.
  Future<void> refresh() {
    if (!_stremio) return _feed.refresh();
    if (state.body is! ExplorePage) {
      retry();
      return Future<void>.value();
    }
    return _addons.refresh().timeout(kCatalogsPullMost, onTimeout: () {});
  }

  /// The Retry of a hero that has no slide for a failure
  /// ([ExploreNoSlides.failed]): the feed's `retryHero` for the shown mode, or
  /// every catalog that failed or was empty again, since the hero is of one.
  /// Where nothing matches, [clearFilters] is the hero's Clear.
  void retryHero() => _stremio ? _addons.retry() : _feed.retryHero(_live.mode);

  /// A failed row's Retry: the feed's `retryRow` for the shown mode.
  void retryRow(int row) => _feed.retryRow(_live.mode, row);

  /// The Retry of the row of the catalog [id].
  void retryCatalog(String id) => _addons.retryRow(id);

  /// Lets the person clear the check of the site [host], which a catalog's row
  /// waits for (`HostChecks.verify`): cleared, the row asks again by itself. It
  /// isn't shown once they have left Explore, or a page covers it.
  Future<bool> verify(String host) => ref
      .read(hostChecksProvider)
      .verify(host, stillWanted: () => ref.mounted && !ref.isPaused);

  /// The page's Retry: the feed's `retry` for the shown mode, which reads
  /// TMDB's key again, or the catalogs'.
  void retry() => _stremio ? _addons.retry() : _feed.retry(_live.mode);

  /// Opens the settings of the person's Stremio add-ons; [toPick] at those there
  /// are to add, for whoever has none that Explore could show (plan 6G, EXR-04).
  void openAddons({bool toPick = false}) => ref
      .read(appNavigatorProvider)
      .openSettings(
        toPick ? SettingsPage.stremioDiscover : SettingsPage.stremio,
      );

  /// Opens Explore's own search over the source it shows: the header's Search
  /// (plan 3S, decision 26).
  void openSearch() =>
      unawaited(ref.read(appNavigatorProvider).openExploreSearch());

  /// Opens [seed]'s title page, which starts with what its card or its slide
  /// showed (plan 4A, contract 4): a card's tap, or a slide's More info.
  Future<void> open(TitleSeed seed) {
    ref.read(titleSeedsProvider).put(seed);
    return ref.read(appNavigatorProvider).openTitle(seed.item.target);
  }

  /// Opens row [row]'s View all (Ruling 3F-17): the grid of the shown mode's
  /// list or section with the mode's filters, named by the row's title in
  /// the app's language:
  /// - `TmdbListGrid`, with the Explore language, none for en-US;
  /// - `AniListSectionGrid`, with AniList's filters and the title language.
  ///
  /// Nothing opens for a row the mode doesn't have. A catalog's is
  /// [openCatalog].
  Future<void> openViewAll(int row) {
    final live = _live;
    final filters = live.feedOf(live.mode).filters;
    final l10n = textsIn(ref.read(appLocaleProvider));
    final GridTarget target;
    switch (live.mode) {
      case ExploreMode.tmdb:
        if (row < 0 || row >= kExploreTmdbRows.length) {
          return Future<void>.value();
        }
        final list = kExploreTmdbRows[row];
        target = TmdbListGrid(
          list.name,
          genre: filters.genre?.id,
          year: filters.year,
          minRating: filters.rating?.toDouble(),
          language: live.language == kExploreDefaultLanguage
              ? null
              : live.language,
          name: exploreTmdbRowTitleOf(
            list,
            l10n,
            narrowed: exploreIsNarrowed(filters, language: live.language),
          ),
        );
      case ExploreMode.anime:
        if (row < 0 || row >= kExploreAnimeRows.length) {
          return Future<void>.value();
        }
        final section = kExploreAnimeRows[row];
        final aniList = aniListFiltersOf(filters);
        target = AniListSectionGrid(
          section.name,
          genre: aniList.genre,
          year: aniList.year,
          minScore: aniList.minScore,
          titleLanguage: live.titleLanguage.name,
          name: exploreAnimeRowTitleOf(section, l10n),
        );
      case ExploreMode.stremio:
        return Future<void>.value();
    }
    return ref.read(appNavigatorProvider).openGrid(target);
  }

  /// Opens the page of [entry]'s catalog, named by its title alone: the page
  /// names the add-on itself.
  Future<void> openCatalog(BrowsableCatalog entry) {
    final BrowsableCatalog(:addonRef, :catalog) = entry;
    return ref
        .read(appNavigatorProvider)
        .openGrid(
          StremioCatalogGrid(
            addonRef,
            catalog.type,
            catalog.id,
            name: stremioCatalogTitleOf(
              catalog,
              textsIn(ref.read(appLocaleProvider)),
            ),
          ),
        );
  }

  /// Whether the add-ons' catalogs show.
  bool get _stremio => _live.mode == ExploreMode.stremio;

  /// Explore's feed, read at the call.
  ExploreFeed get _feed => ref.read(exploreFeedProvider.notifier);

  /// The add-ons' catalogs, read at the call.
  ExploreCatalogs get _addons => ref.read(exploreCatalogsProvider.notifier);

  /// Shows what was heard once the microtasks queued now have run: one view
  /// of the values of this turn, never inside a frame's build.
  void _showSoon() {
    if (_due) return;
    _due = true;
    scheduleMicrotask(() {
      _due = false;
      if (ref.mounted) state = _viewNow();
    });
  }
}

/// The feed as a drop leaves it to Explore (Ruling 3F-12): [previous]'s
/// mode, languages, generations and keys, with [tmdbFilters] and
/// [animeFilters], and each row and hero idle. Before anything is heard,
/// TMDB mode in en-US, its titles in English, at generation 0.
ExploreFeedLive _idleLiveOf(
  ExploreFeedLive? previous,
  ExploreFilters tmdbFilters,
  ExploreFilters animeFilters,
) => ExploreFeedLive(
  mode: previous?.mode ?? ExploreMode.tmdb,
  language: previous?.language ?? kExploreDefaultLanguage,
  titleLanguage: previous?.titleLanguage ?? AniListTitleLanguage.english,
  tmdb: _idleFeedOf(ExploreMode.tmdb, previous?.tmdb, tmdbFilters),
  anime: _idleFeedOf(ExploreMode.anime, previous?.anime, animeFilters),
);

/// [mode]'s feed with [filters], [previous]'s generation and key, and its
/// hero and each of its rows idle.
ExploreModeFeed _idleFeedOf(
  ExploreMode mode,
  ExploreModeFeed? previous,
  ExploreFilters filters,
) => ExploreModeFeed(
  filters: filters,
  generation: previous?.generation ?? 0,
  key: previous?.key ?? ExploreKeyState.usable,
  hero: const ExploreHeroIdle(),
  rows: List.unmodifiable(
    List<ExploreRowLoad>.filled(switch (mode) {
      ExploreMode.tmdb => kExploreTmdbRows.length,
      ExploreMode.anime => kExploreAnimeRows.length,
      ExploreMode.stremio => 0,
    }, const ExploreRowIdle()),
  ),
);
