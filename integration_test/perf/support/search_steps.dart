/// Search's memory steps (plan 3G, Task 3G-16; Rulings 3G-24 and 3G-103):
/// the synthetic set, TMDB's stand-in and a poster server, served from the
/// suite's own process on the loopback, the overrides that put the app's TMDB
/// client on the stand-in, and the five steps `memory_search_test` samples
/// ([SearchSteps]): `bare`, `search-rest`, `search-results`, `search-walked`
/// and `library`.
///
/// Each step drives the app to its state, waits for it to be idle, reports
/// its figures under `memsearch` and prints the memory tour's line,
/// `PERF_TOUR step=<name> budget=no`, then dwells 6 s, inside which
/// `memory_tour.sh` samples it, 1.5 s after the line (Ruling 3B-65). The
/// suite calls the five in that order, and prints the tour's two last lines
/// itself. On a TV `search-rest` types through U3's letter grid, as a person
/// types there (plan 3T, Ruling 3T-16).
///
/// `search_dpad_hold_test` holds the D-pad over the same set (plan 3T, Rulings
/// 3T-17 and 3T-51): it confirms the query through [SearchSteps.confirmQuery],
/// which prints no line, and reads where its hold ends, and how long Down is
/// held to get there ([holdEnds], `search_hold_ends.dart`), on the sections
/// Search shows ([SearchSteps.sections]). On a TV it writes one made-up
/// recent before its OKs ([SearchSteps.plant]; Ruling 3T-53).
///
/// Every value comes by overrides, through `startApp(overrides:)`, so
/// `memory_tour.sh`'s drive, which passes no define, needs no change (HF§4).
/// TMDB's stand-in's key is made up and plainly named so: nothing here prints
/// it, and no step reads a real one.
///
/// It waits in real time (`perf_report.dart`), and pumps only to press and
/// to land focus, as `ExploreSteps.landRows` pumps to land Explore's rows:
/// the walk's presses and a TV's typing go through sky_test's `press`, and
/// its focus landing (`_untilFocused`) pumps a frame at a time until focus
/// lands, never a wall-clock sleep (Ruling 3G-103(2)); nothing else here
/// pumps.
// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh, and
// what could not be taken off the app is printed.
// ignore_for_file: avoid_print
library;

import 'dart:async' show TimeoutException;
import 'dart:developer' show Timeline;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show TextEditingValue, TextSelection;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkDecodeAudit, FocusEngine, FocusMemory, NfTextField;
import 'package:sky_core/sky_core.dart'
    show AppDestination, ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope, ExtensionCatalog;
import 'package:sky_test/sky_test.dart'
    show
        TestHttpServer,
        TmdbStandIn,
        findStop,
        focusedStopId,
        letterGridPresses,
        press;
import 'package:skystream/common/data/data_providers.dart'
    show searchHistoryStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableProviders,
        SearchableState,
        kNuvioSectionId,
        searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_addon_ref.dart'
    show stremioAddonRef;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/search/search_history.dart'
    show kSearchHistoryTypingLimit, searchHistoryProvider;
import 'package:skystream/common/search/search_results.dart'
    show searchResultsBytesOf, searchResultsProvider;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/search/application/search_view_state.dart'
    show SearchViewState;
import 'package:skystream/features/search/presentation/search_screen.dart'
    show SearchScreen;
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchSectionGroup;

import '../../support/synthetic_set.dart';
import '../../support/test_undo.dart';
import 'held_images.dart';
import 'packages_first.dart';
import 'perf_binding.dart';
import 'perf_report.dart';
import 'poster_server.dart';
import 'search_hold_ends.dart';
import 'tmdb_override.dart';

/// What each line about the clean-up starts with: clear of the memory tour's
/// `PERF_TOUR ` lines, which memory_tour.sh reads, and of the other steps'
/// `PERF_HOME` and `PERF_SYNCED` ones.
const _undo = 'PERF_SEARCH';

/// TMDB's stand-in's key: made up, never a real one, and never printed.
const _tmdbKey = 'fake-search-steps-tmdb-key';

/// What the steps report their figures under: `memsearch.<step>_<figure>`.
const _report = 'memsearch';

/// The search field's stop (`search_bar.dart`).
const _fieldStop = 'search-field';

/// The group of a TV's letter grid, U3's, under the field: each key's stop is
/// `search-grid.<key>` (`search_screen.dart`).
const _gridGroup = 'search-grid';

/// Search over its synthetic set, for Search's memory check (Rulings 3G-24
/// and 3G-103):
///
/// - [start] serves [skyStream] synthetic SkyStream packages, a Stremio
///   add-on and [nuvio] Nuvio scrapers on one [TestHttpServer] of its own,
///   with TMDB's stand-in, its key made up, and a [PosterServer] of [posters]
///   posters, each package's and the add-on's titles with posters of their
///   own, all on the loopback, in the suite's own process;
/// - [overrides] put the app's TMDB client on the stand-in, for
///   `startApp(overrides:)`, and [plainOrigins] are the origins its catalog
///   fetcher reaches over http;
/// - [install] installs the set through its catalogs, as the extension page
///   does, and waits for Search's view to list its seven entries ready:
///   SkyStream's five, the add-on's and Nuvio's, TMDB's section; [warm]
///   runs one search of each SkyStream package from Search's sources, so
///   their runtime is up before `bare`, as `HomeSteps.warm` runs a home;
/// - the five steps, in the suite's order: [bare], [rest], [results],
///   [walked] and [library], each reporting its figures and printing its
///   line once the app is idle on it, then dwelling 6 s, and giving the
///   images it read;
/// - for `search_dpad_hold_test` (plan 3T, Rulings 3T-17, 3T-51 and 3T-53):
///   [confirmQuery], [results]' confirm and settle, with no line; [sections],
///   those Search shows, in their order; [stopOf], which reads on [sections]
///   a stop of [holdEnds], where the hold ends, each stop by its section's
///   place and its kind, beside Down's repeats, by the device; [focusOn],
///   which puts focus on a stop as the walk's first card takes it; and
///   [plant], which writes [planted] before the suite's OKs on a TV;
/// - [remember] writes the 10 [recents] through the store, newest first:
///   [rest] calls it first;
/// - [remove] takes the set and the history rows the steps wrote off the
///   app, in the `finally` of the suite's steps, and [close] stops the
///   servers, a tear-down the suite registers as soon as it has started them.
///
/// Each wait is bounded and names what it waited for: one that runs out fails
/// with a [TestFailure] that says so, naming no address and no key.
final class SearchSteps {
  SearchSteps._(
    this._server,
    this._art,
    this._tmdb,
    this._sky,
    this._stremio,
    this._nuvio,
  ) : plainOrigins = Set.unmodifiable({_server.base.authority});

  /// How many SkyStream packages the set holds, each with one provider: a
  /// section each. Five, so the walk's posters overfill TV-low's 16 MiB cap
  /// (Ruling 3G-109, as Ruling 3G-111 amends it): one TV poster decodes to
  /// 224×336 px at DPR 2, 0.287 MiB, and 55 fill the cap; a Right-6 walk
  /// builds about 13 cards a rail; five packages give about 83 distinct
  /// posters, about 23.8 MiB, some 1.5 times the cap.
  static const int skyStream = 5;

  /// How many Nuvio scrapers the set holds, switched on as Nuvio's install
  /// leaves them: never searched, while one is on Nuvio's one entry is TMDB's
  /// section (Ruling 3G-5).
  static const int nuvio = 2;

  /// How many titles each SkyStream package answers: a section's row shows no
  /// more (`NfRail`'s `maxItems`), so its walk goes 6 cards along.
  static const int searchItems = 20;

  /// How many titles the add-on answers: fewer than 7, so its section is
  /// walked to its end tile and back (Ruling 3G-103(2)).
  static const int stremioItems = 5;

  /// How many posters [start]'s [PosterServer] draws: one for each title the
  /// packages and the add-on answer, 105, since each takes a poster of its
  /// own (Ruling 3G-109): the packages' runs from 0, [searchItems] each, then
  /// the add-on's. TMDB's section's art is on the server's TMDB route.
  static const int posters = skyStream * searchItems + stremioItems;

  /// What `search-rest` types: the recents that match it, at most 4, and the
  /// stand-in's suggestions for it show (Ruling 3G-103(1)).
  static const String typed = 'Stand';

  /// What `search-results` submits: every section answers it, TMDB's over
  /// its stand-in, whose titles all start "Stand-in", and the add-on, which
  /// answers this query alone.
  static const String query = 'Stand-in';

  /// The 10 made-up recents [remember] writes, newest first: the panel's ten
  /// with the field empty (`kSearchHistoryEmptyFieldLimit`). Four hold
  /// "stand", lower-cased, so the panel shows its full four for [typed]: two
  /// that start with it, then two that hold it (`matchingSearchHistory`,
  /// Ruling 3G-103(1)). None is [query], whose submit writes a row of its
  /// own.
  static const List<String> recents = [
    'Standby orchestra',
    'Paper lantern road',
    'Grandstand weather',
    'Quiet orbit',
    'Understand the tides',
    'Velvet atlas',
    'Standfast harbour',
    'Copper meadow',
    'Lone tide station',
    'Ninth harbour',
  ];

  /// The made-up recent [plant] writes for `search_dpad_hold_test`, before
  /// its OKs on a TV (Ruling 3T-53): [query] and five a's, `Stand-inaaaaa`.
  /// Recents match lower-cased, by starts-with or contains
  /// (`matchingSearchHistory`), so each text the suite's ten OKs make, [query]
  /// and one to five a's, holds it, and it alone of the rows the steps write:
  /// the panel holds a row from the first OK on. So the first OK starts the
  /// edit's panel over the held results, and the fifth Backspace, [query]
  /// again, ends it. None of [recents] is it.
  static const String planted = '${query}aaaaa';

  /// How long after the start `bare` is sampled at the soonest (I8): the
  /// first Home's start-up mapping is reclaimed within the tour's first
  /// minute, as `memory_home_test`'s `bare` waits.
  static const Duration reclaimed = Duration(seconds: 60);

  /// How long one catalog call of [install] may take, one write of
  /// [remember], or [plant]'s write and its wait for the history to hold it.
  static const Duration callBound = Duration(seconds: 30);

  /// How long Search's view may take to list the set ready, and [warm]'s
  /// searches to answer.
  static const Duration readyBound = Duration(seconds: 60);

  /// How long the panel may take to show the typed text's recents and
  /// suggestions, and the search to settle with its list built.
  static const Duration showBound = Duration(seconds: 60);

  /// How long a press may take for focus to land, frame by frame.
  static const Duration landBound = Duration(seconds: 5);

  /// How long each step of [remove] may take.
  static const Duration _undoBound = Duration(seconds: 10);

  /// How far along each section the walk goes before it comes back: 6
  /// cards, as Home's walk does (`memory_home_test`'s `home-walked`).
  static const int _walk = 6;

  /// Serves the set, TMDB's stand-in and a [PosterServer] of [posters]
  /// posters, each on the loopback. The set's own posters are on (Ruling
  /// 3G-109): each package answers from a site of its own with a run of
  /// posters of its own (`SyntheticSkyStream.serve(ownPosters:)`), and the
  /// add-on's run starts after theirs (`SyntheticStremio.serve(firstPoster:)`),
  /// so no two of their titles share a poster address and none wraps. TMDB's
  /// section's art is on the server's TMDB route.
  ///
  /// A server that fails to start fails it, with those already up stopped.
  static Future<SearchSteps> start() async {
    final server = await TestHttpServer.start();
    PosterServer? art;
    TmdbStandIn? tmdb;
    try {
      art = await PosterServer.start(count: posters);
      tmdb = await TmdbStandIn.start(key: _tmdbKey);
      final sky = SyntheticSkyStream.serve(
        server,
        batches: const [SkyStreamBatch(count: skyStream)],
        posters: art.baseUrl,
        ownPosters: true,
        searchItems: searchItems,
      );
      return SearchSteps._(
        server,
        art,
        tmdb,
        sky,
        SyntheticStremio.serve(
          server,
          count: 1,
          query: query,
          posters: art.baseUrl,
          firstPoster: sky.posterCount,
          searchItems: stremioItems,
        ),
        SyntheticNuvio.serve(server, count: nuvio),
      );
    } on Object {
      await tmdb?.close();
      await art?.close();
      await server.close();
      rethrow;
    }
  }

  final TestHttpServer _server;
  final PosterServer _art;
  final TmdbStandIn _tmdb;
  final SyntheticSkyStream _sky;
  final SyntheticStremio _stremio;
  final SyntheticNuvio _nuvio;

  /// The origins `startApp`'s plain catalog fetcher reaches over http, as
  /// `host:port`: the set's site, which holds its repository, its manifests
  /// and its answers. A suite hands it to `startApp` before the app starts.
  final Set<String> plainOrigins;

  /// [overrides], and the packages answering before TMDB and the add-on
  /// ([packagesFirst]), for a suite that walks or holds through the results:
  /// [sections]' first is a package's, of [searchItems], on every run.
  late final List<Override> orderedOverrides = List.unmodifiable([
    ...overrides,
    packagesFirst(skyStream),
  ]);

  /// The app's providers on the steps' servers, for `startApp(overrides:)`:
  /// `tmdbClientProvider`, [tmdbClientOverrideOf]'s, a TMDB client over
  /// `skyDioProvider`'s client, as the app's, with TMDB's stand-in's made-up
  /// key and API, and the poster server's [PosterServer.tmdbImages] for its
  /// art (Ruling 3G-23).
  late final List<Override> overrides = List.unmodifiable([
    tmdbClientOverrideOf(_tmdb, art: _art),
  ]);

  /// SkyStream's generator, for tests.
  @visibleForTesting
  SyntheticSkyStream get debugSkyStream => _sky;

  /// The add-on's generator, for tests.
  @visibleForTesting
  SyntheticStremio get debugStremio => _stremio;

  /// Nuvio's generator, for tests.
  @visibleForTesting
  SyntheticNuvio get debugNuvio => _nuvio;

  /// TMDB's stand-in, for tests.
  @visibleForTesting
  TmdbStandIn get debugTmdb => _tmdb;

  /// The poster server, for tests.
  @visibleForTesting
  PosterServer get debugArt => _art;

  /// The app [install] was given, from the call on: what the steps drive,
  /// and what [remove] takes the set off.
  ProviderContainer? _container;

  /// What [install] added, by system, for [remove]: each repository's
  /// address as its catalog stored it, and each plugin it began to install.
  final _repositories = <ExtensionSystem, List<String>>{};
  final _plugins = <ExtensionSystem, List<ExtensionId>>{};

  /// What the view must list, every entry ready, for the set to be in:
  /// SkyStream's packages and the add-on. Nuvio's scrapers are never
  /// searched: their one entry, TMDB's section, is waited for by its id.
  final _searchable = <ExtensionId>{};

  /// The view as [install] last saw it, its seven entries ready.
  SearchableProviders? _ready;

  /// Whether [rest] began [remember]'s writes, so that [remove] takes the
  /// recents back, however the writes ended.
  var _remembered = false;

  /// Whether [plant] began its write, so that [remove] takes [planted] back,
  /// however the write ended.
  var _planted = false;

  /// Whether [results] submitted [query], so that [remove] takes its row
  /// back.
  var _submitted = false;

  /// The app [install] was given, or a [StateError] before it.
  ProviderContainer get _installed =>
      _container ?? (throw StateError('SearchSteps.install was never called'));

  /// The sections Search shows, in their order, each by its rail's group
  /// ([_groupOf]) and its count of cards: once [confirmQuery] has settled,
  /// the set's seven, the first a package's of [searchItems] under
  /// [orderedOverrides].
  List<({String group, int cards})> get sections => [
    for (final section in _installed.read(searchScreenControllerProvider).shown)
      (group: _groupOf(section), cards: section.hits.length),
  ];

  /// The id of the stop [end] names, as [holdEnds] (`search_hold_ends.dart`)
  /// names them: the stop of its kind in the section at its place among
  /// [sections].
  String stopOf(({int section, String kind}) end) =>
      '${sections[end.section].group}.${end.kind}';

  /// Installs the set on the app of [container] as the extension page does,
  /// through the catalogs of `extensionCatalogsProvider`, under one scope,
  /// each call within [within], 30 s unless a host test shortens it:
  /// SkyStream's repository, then its packages; Nuvio's manifest, then its
  /// scrapers, switched on; then the add-on. Then the generator drops the
  /// archives it zipped, so no sample holds them (Ruling 2K-30, M15).
  ///
  /// Then it waits up to [ready], 60 s unless a host test shortens it, with
  /// the view listened to (Ruling 2J-56), for Search's view to list exactly
  /// the set's seven entries, every one ready: each package's, the add-on's
  /// and Nuvio's, TMDB's section. No other is in it, Cinemeta among them,
  /// which the view lists while no add-on has a search catalog: a search
  /// then reaches no host but the loopback's.
  ///
  /// The suite checks first that the extension state is fresh
  /// (`expectFreshExtensionState`), so nothing else is installed.
  Future<void> install(
    ProviderContainer container, {
    Duration within = callBound,
    Duration ready = readyBound,
  }) async {
    _container = container;
    final scope = CallScope();
    final sky = await _add(
      ExtensionSystem.skystream,
      _sky.repositoryUrl,
      scope,
      "SkyStream's repository",
      within,
    );
    for (var i = 0; i < _sky.packages.length; i++) {
      await _install(
        _sky.plugin(i),
        sky,
        scope,
        'SkyStream package ${_sky.packages[i]}',
        within,
      );
      _searchable.add(_sky.plugin(i));
    }
    final manifest = await _add(
      ExtensionSystem.nuvio,
      _nuvio.manifestUrl,
      scope,
      "Nuvio's manifest",
      within,
    );
    for (final scraper in _nuvio.scrapers) {
      // Nuvio's install switches the scraper on, the person's choice.
      await _install(
        ExtensionIds.nuvio(manifest, scraper),
        manifest,
        scope,
        'Nuvio scraper $scraper',
        within,
      );
    }
    final addon = await _add(
      ExtensionSystem.stremio,
      _stremio.addons.single,
      scope,
      'the Stremio add-on',
      within,
    );
    _searchable.add(ExtensionIds.stremio(addon));
    _sky.dropCaches();
    await _untilReady(container, ready);
  }

  /// Runs one search of each SkyStream package's entry through Search's
  /// sources (`searchSourcesProvider`), at `onScreen`, as Search's own
  /// fan-out asks, so their runtime is up and each plugin has read its site
  /// before `bare`, and nothing of Search is built: no screen, holder or
  /// history (as `HomeSteps.warm` runs a home). It asks a query of its own,
  /// never [query], so no answer the steps read is one it asked.
  ///
  /// Each within [within], 60 s unless a host test shortens it; a search
  /// that fails fails it with the runtime's failure. Its scope is cancelled
  /// once the searches are done, or at the bound.
  Future<void> warm({Duration within = readyBound}) async {
    final container = _installed;
    final entries = [
      for (final entry in _ready?.providers ?? const <SearchableProvider>[])
        if (entry.system == ExtensionSystem.skystream) entry,
    ];
    if (entries.isEmpty) {
      throw StateError('SearchSteps.install has not seen the set ready');
    }
    final sources = container.read(searchSourcesProvider);
    final scope = CallScope();
    try {
      await _bounded(
        Future.wait([
          for (final entry in entries)
            sources.search(
              entry,
              'Warm-up',
              scope: scope,
              priority: CallPriority.onScreen,
            ),
        ]),
        within,
        "a search of each SkyStream package from Search's sources",
        scope: scope,
      );
    } finally {
      scope.cancel();
    }
  }

  /// Writes the 10 [recents] through the store, as Search's submits write
  /// them (`searchHistoryProvider`'s `add`), oldest first, so that the store
  /// gives them newest first, as [recents] lists them; each within [within],
  /// 30 s unless a host test shortens it. The history is listened to while
  /// they are written, so its notifier lives through the writes.
  static Future<void> remember(
    ProviderContainer container, {
    Duration within = callBound,
  }) async {
    final history = container.listen(searchHistoryProvider, (_, _) {});
    try {
      final notifier = container.read(searchHistoryProvider.notifier);
      for (final recent in recents.reversed) {
        await _bounded(
          notifier.add(recent),
          within,
          'the recent "$recent" to be written',
        );
      }
    } finally {
      history.close();
    }
  }

  /// Writes [planted] through the store, as [remember] writes the recents,
  /// within [callBound], then waits within it for the app's history to hold
  /// it, the list each text the OKs make is matched against, the history
  /// listened to meanwhile: on a TV `search_dpad_hold_test` calls it after
  /// its traced hold and before its timed presses, then waits for the app to
  /// be idle (Ruling 3T-53). It notes the write first, so [remove] takes
  /// [planted] back however the write ended.
  Future<void> plant() async {
    final container = _installed;
    _planted = true;
    final history = container.listen(searchHistoryProvider, (_, _) {});
    try {
      await _bounded(
        container.read(searchHistoryProvider.notifier).add(planted),
        callBound,
        'the recent "$planted" to be written',
      );
      await pollUntil(
        () => history.read().value?.contains(planted) ?? false,
        within: callBound,
        what: 'the history to hold the recent "$planted"',
      );
    } finally {
      history.close();
    }
  }

  /// `bare`: the shell at rest on Home, the set installed and warmed, nothing
  /// of Search built, no sooner than [reclaimed] after [startedAt], the
  /// start's `Timeline.now` (`StartedApp.startedAt`), so the first Home's
  /// start-up mapping is reclaimed from every step (I8).
  Future<HeldImages> bare(PerfBinding binding, {required int startedAt}) async {
    await realDelay(
      reclaimed - Duration(microseconds: Timeline.now - startedAt),
    );
    await waitForIdle(binding);
    final images = _sample(binding, 'bare');
    print('PERF_TOUR step=bare budget=no');
    await realDelay(const Duration(seconds: 6));
    return images;
  }

  /// `search-rest` (Rulings 3G-103(1) and 3T-16): the 10 [recents] in the
  /// store ([remember]), Search shown, then [typed] typed, with no submit,
  /// as a person types it on the device:
  ///
  /// - **on a TV** lower-cased, "stand", since U3's letter grid has no
  ///   capitals, through the grid with the D-pad: focus put on the field,
  ///   Down onto the grid's `a`, then each key's presses and its OK from
  ///   there (sky_test's `letterGridPresses`), each key appending to the
  ///   field's text;
  /// - **off a TV** in place ([_type]), the state Ruling 3G-103(1) chose.
  ///
  /// The panel then shows the recents that match it, its full four, then the
  /// stand-in's suggestions, past `kSearchSuggestionDelay`: on a TV in the
  /// results column beside the grid. It waits, with Search's controller
  /// listened to, for the panel's text to be the text it typed, with both in
  /// its panel and their rows mounted, within [showBound]: never a count of
  /// frames.
  Future<HeldImages> rest(WidgetTester tester, PerfBinding binding) async {
    final container = _installed;
    // Noted before the writes, as [plant] notes its own, so [remove] takes
    // back the rows a write that timed out partway left (Ruling 3T-56).
    _remembered = true;
    await remember(container);
    container.read(appNavigatorProvider).goTab(AppDestination.search);
    final field = await _untilField();
    final tv = container.read(deviceFactsProvider).isTv;
    final text = tv ? typed.toLowerCase() : typed;
    final tab = container.listen(searchScreenControllerProvider, (_, _) {});
    try {
      if (tv) {
        await focusOn(tester, _fieldStop);
        await _press(tester, 'D', '$_gridGroup.a');
        await press(tester, letterGridPresses(text));
      } else {
        _type(field, text);
      }
      await pollUntil(
        () {
          final panel = tab.read().panel;
          return panel.text == text &&
              panel.recents.length == kSearchHistoryTypingLimit &&
              panel.suggestions.isNotEmpty &&
              _mounted(
                'search-panel.recent.${kSearchHistoryTypingLimit - 1}',
              ) &&
              _mounted('search-panel.suggestion.0');
        },
        within: showBound,
        what:
            'the panel for "$text": its $kSearchHistoryTypingLimit recents '
            "that match and the stand-in's suggestions, their rows mounted",
      );
    } on TestFailure catch (failure) {
      throw TestFailure('${failure.message} Its panel: ${tab.read().panel}.');
    } finally {
      tab.close();
    }
    await waitForIdle(binding);
    final images = _sample(binding, 'search_rest');
    print('PERF_TOUR step=search-rest budget=no');
    await realDelay(const Duration(seconds: 6));
    return images;
  }

  /// [query] confirmed as a TV's entry confirms a text, written into the
  /// field, told to its `onChanged`, then submitted through its
  /// `onSubmitted`, the screen's own submit, which writes the query's
  /// history row (M9); then the search settled, every section of the set
  /// with results, TMDB's among them, and the list built, its first
  /// section's first card mounted: about three sections in view on a TV, as
  /// 2K's `search-template`. Within [showBound], with Search shown: it shows
  /// no tab of its own.
  ///
  /// It prints no line, samples nothing and doesn't dwell: [results] does
  /// each after it, and `search_dpad_hold_test` holds the D-pad on what it
  /// settles (Ruling 3T-17), where a step line would be a step of no memory
  /// suite's.
  Future<void> confirmQuery() async {
    final container = _installed;
    final field = await _untilField();
    final tab = container.listen(searchScreenControllerProvider, (_, _) {});
    try {
      final before = tab.read();
      _confirm(field, query);
      _submitted = true;
      await pollUntil(
        () {
          final now = tab.read();
          return !identical(now, before) &&
              now.query == query &&
              now.settled &&
              now.shown.isNotEmpty &&
              _mounted('${_groupOf(now.shown.first)}.0');
        },
        within: showBound,
        what: 'the search of "$query" to settle, its list built',
      );
      _expectEveryResult(tab.read());
    } on TestFailure catch (failure) {
      throw TestFailure('${failure.message} ${_sectionsOf(tab.read())}');
    } finally {
      tab.close();
    }
  }

  /// `search-results` (Ruling 3G-24): [query] confirmed and its search
  /// settled, its list built ([confirmQuery]); idle.
  Future<HeldImages> results(PerfBinding binding) async {
    await confirmQuery();
    await waitForIdle(binding);
    final images = _sample(binding, 'search_results');
    print('PERF_TOUR step=search-results budget=no');
    await realDelay(const Duration(seconds: 6));
    return images;
  }

  /// `search-walked` (Ruling 3G-103(2)), shaped as `home-walked`: from the
  /// first section's first card, each section entered, Right 6 cards and
  /// back, then Down to the next, a section of fewer than 7 cards walked to
  /// its end tile and back; then Up to the first section's first card, each
  /// entered on the card it remembers, its first; idle. On TV-low a Down or
  /// an Up into a section the list hasn't built jumps the list there, and
  /// enters it once a frame has built it (Task 3G-15b).
  ///
  /// Each press is sky_test's `press`, then frames pumped until focus lands
  /// on the stop the walk expects, within [landBound], never a wall-clock
  /// sleep. The first card takes focus as code outside the focus engine asks
  /// it to (`FocusEngineController.focusStop`), as Home's suites start their
  /// walks.
  Future<HeldImages> walked(WidgetTester tester, PerfBinding binding) async {
    final sections = this.sections;
    if (sections.isEmpty) {
      throw TestFailure('No section of "$query" stands to walk.');
    }
    await focusOn(tester, '${sections.first.group}.0');
    for (final (k, section) in sections.indexed) {
      final group = section.group;
      if (k > 0) await _press(tester, 'D', '$group.0');
      // Six cards along, or to the end tile of a section of fewer than 7.
      final along = section.cards > _walk ? _walk : section.cards;
      for (var j = 1; j <= along; j++) {
        await _press(
          tester,
          'R',
          j < section.cards ? '$group.$j' : '$group.end',
        );
      }
      for (var j = along - 1; j >= 0; j--) {
        await _press(tester, 'L', '$group.$j');
      }
    }
    for (var k = sections.length - 2; k >= 0; k--) {
      await _press(tester, 'U', '${sections[k].group}.0');
    }
    await waitForIdle(binding);
    final images = _sample(binding, 'search_walked');
    print('PERF_TOUR step=search-walked budget=no');
    await realDelay(const Duration(seconds: 6));
    return images;
  }

  /// `library`: Library chosen, the next tab, whose switch trims what the
  /// image cache keeps, and whose old tab's images leave with it as it
  /// unmounts (plan 3B, Ruling 3B-20); idle. The search's holder keeps its
  /// sections for Search's return (Ruling 3G-7), which `search_kept_kb`
  /// reads.
  Future<HeldImages> library(PerfBinding binding) async {
    _installed.read(appNavigatorProvider).goTab(AppDestination.library);
    await waitForIdle(binding);
    final images = _sample(binding, 'library');
    print('PERF_TOUR step=library budget=no');
    await realDelay(const Duration(seconds: 6));
    return images;
  }

  /// Takes off the app what the steps put on it, leaving no row: the history
  /// rows they wrote, the 10 [recents], [planted] and [query]'s, through the
  /// store, each in a try of its own, so a row that fails leaves none after
  /// it, and a row noted but never written goes quietly, as the store
  /// removes nothing for it. A row that times out ends the walk: the store
  /// writes one at a time, so its hung write holds every row after it, and
  /// those are left rather than each wait out its own 10 s (Ruling 3T-61).
  /// Then each system's plugins that [install] began, and its repositories,
  /// through [takeBack] (Ruling 2K-19), each step within 10 s and whatever
  /// came of the others. With no install begun, it does nothing.
  ///
  /// It never throws, since a suite calls it in a `finally`, where a throw
  /// would hide the suite's own failure: what could not be taken back is
  /// printed as a `PERF_SEARCH` line, a history row's failure by its type
  /// alone, never the row's text, a timeout with the count of rows it left,
  /// and a system's with the first failure.
  Future<void> remove() async {
    final container = _container;
    if (container == null) return;
    final written = [
      if (_remembered) ...recents,
      if (_planted) planted,
      if (_submitted) query,
    ];
    for (final (index, row) in written.indexed) {
      try {
        await container
            .read(searchHistoryStoreProvider)
            .remove(row)
            .timeout(_undoBound);
      } on TimeoutException catch (error) {
        // The store's hung write holds the rows after this one too.
        final left = written.length - index - 1;
        print(
          '$_undo could not take a history row back: ${error.runtimeType}, '
          'which left the $left after it',
        );
        break;
      } on Object catch (error) {
        print('$_undo could not take a history row back: ${error.runtimeType}');
      }
    }
    for (final system in ExtensionSystem.values) {
      final plugins = _plugins[system] ?? const <ExtensionId>[];
      final repositories = _repositories[system] ?? const <String>[];
      if (plugins.isEmpty && repositories.isEmpty) continue;
      try {
        await takeBack(
          container,
          _catalogOf(container, system),
          plugins: plugins,
          repositories: repositories,
          each: _undoBound,
        );
      } on Object catch (error) {
        print("$_undo could not take back ${system.name}'s rows: $error");
      }
    }
  }

  /// Stops the three servers, each whatever came of the others, which drops
  /// their connections and so cannot hang. A server stopped already stops
  /// again with nothing to do. It never throws: what could not be stopped is
  /// printed as a `PERF_SEARCH` line, by its type alone.
  Future<void> close() async {
    for (final (what, stop) in [
      ('its site', _server.close),
      ("TMDB's stand-in", _tmdb.close),
      ('its art', _art.close),
    ]) {
      try {
        await stop();
      } on Object catch (error) {
        print('$_undo could not stop $what (${error.runtimeType})');
      }
    }
  }

  /// The step's figures, reported under `memsearch` with [step]'s name, its
  /// underscores in the keys, and the images they read (Ruling 3G-24):
  /// `heldImagesOf`'s decoded, cached and kept MiB and live images, and
  /// `search_kept_kb`, what the search's holder keeps, read without asking
  /// it anything (`searchResultsBytesOf`; Ruling 3G-7's return), or 0 while
  /// nothing has built it.
  HeldImages _sample(PerfBinding binding, String step) {
    final images = heldImagesOf(binding.imageLoads, ArtworkDecodeAudit.records);
    final container = _installed;
    reportPerf(binding, _report, {
      '${step}_decoded_mb': images.decodedMb,
      '${step}_cache_mb': images.cacheMb,
      '${step}_kept_mb': images.keptMb,
      '${step}_live': images.live,
      '${step}_search_kept_kb': container.read(searchResultsProvider.exists)
          ? searchResultsBytesOf(container.read(searchResultsProvider)) / 1024
          : 0,
    });
    return images;
  }

  /// Search's field, once Search shows it: it asks every 16 ms, within
  /// [showBound].
  static Future<NfTextField> _untilField() async {
    NfTextField? field() {
      final fields = find
          .descendant(
            of: find.byType(SearchScreen),
            matching: find.byWidgetPredicate(
              (widget) => widget is NfTextField && widget.stopId == _fieldStop,
            ),
          )
          .evaluate();
      return fields.isEmpty ? null : fields.first.widget as NfTextField;
    }

    await pollUntil(
      () => field() != null,
      within: showBound,
      what: "Search's field to show",
    );
    return field()!;
  }

  /// Writes [text] into [field] and tells its `onChanged`, with no submit:
  /// the state typing [text] in place ends in. It is not a TV's path, which
  /// submits what its entry confirms (`NfTextField._edit`, then `_act`):
  /// [_confirm] is.
  static void _type(NfTextField field, String text) {
    field.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    field.onChanged?.call(text);
  }

  /// Confirms [text] in [field] as a TV's entry does: written and told to
  /// its `onChanged` ([_type]), then submitted through its `onSubmitted`,
  /// the screen's own submit.
  static void _confirm(NfTextField field, String text) {
    _type(field, text);
    field.onSubmitted?.call(text);
  }

  /// Whether the focus stop [id] is mounted, onstage.
  static bool _mounted(String id) => findStop(id).evaluate().isNotEmpty;

  /// [section]'s rail's group, as Search names it (`searchSectionGroup`):
  /// `search-<provider id>`, whose cards are `<group>.<j>` and whose TV end
  /// tile is `<group>.end`.
  static String _groupOf(SearchSection section) =>
      searchSectionGroup(section.provider.id);

  /// Puts focus on Search's stop [stopId] as code outside the focus engine
  /// asks it to (`FocusEngineController.focusStop`, which reveals the stop
  /// with a jump), once it is mounted on Search's route and can take focus,
  /// then pumps frames until it has it, within [landBound]: the walk's first
  /// card, a TV's field before its typing, and `search_dpad_hold_test`'s
  /// first card and grid key.
  static Future<void> focusOn(WidgetTester tester, String stopId) async {
    await pollUntil(
      () {
        final screens = find.byType(SearchScreen).evaluate();
        if (screens.isEmpty) return false;
        final screen = screens.first;
        return FocusEngine.of(screen)
            .focusStop(FocusMemory.routeKeyOf(screen), stopId);
      },
      within: landBound,
      what: '$stopId to be mounted on Search and take focus',
    );
    await _untilFocused(tester, stopId);
  }

  /// Presses [key] with sky_test's `press`, then pumps frames until focus
  /// lands on [stopId].
  static Future<void> _press(
    WidgetTester tester,
    String key,
    String stopId,
  ) async {
    await press(tester, key);
    await _untilFocused(tester, stopId);
  }

  /// Pumps a frame at a time until focus is on [stopId], within [landBound]:
  /// on TV-low a press into a section the list hasn't built lands once a
  /// frame has built it. At the bound it fails, naming where focus is.
  static Future<void> _untilFocused(WidgetTester tester, String stopId) async {
    final clock = Stopwatch()..start();
    while (focusedStopId() != stopId) {
      if (clock.elapsed > landBound) {
        throw TestFailure(
          'Timed out after ${landBound.inSeconds} s waiting for focus to '
          'land on $stopId: it is on ${focusedStopId() ?? 'no stop'}.',
        );
      }
      await tester.pump();
    }
  }

  /// Fails unless every section of the set stands in [state] with results,
  /// TMDB's among them: one for each entry of the ready view.
  void _expectEveryResult(SearchViewState state) {
    final expected = {
      for (final entry in _ready?.providers ?? const <SearchableProvider>[])
        entry.id,
    };
    final standing = {
      for (final section in state.shown)
        if (section.status == SearchSectionStatus.results) section.provider.id,
    };
    if (expected.isNotEmpty &&
        standing.length == expected.length &&
        standing.containsAll(expected)) {
      return;
    }
    throw TestFailure(
      'The search of "$query" settled without every section of the set '
      "standing with results, TMDB's among them.",
    );
  }

  /// What a step's failure says of the search: its phase, and each section in
  /// scope by its provider's name and id with its status, never an address.
  static String _sectionsOf(SearchViewState state) {
    final sections = [
      for (final section in state.sections)
        '${section.provider.name} (${section.provider.id}): '
            '${section.status.name}, ${section.hits.length} hits',
    ];
    return 'Its phase: ${state.phase.name}. Its sections: '
        '${sections.isEmpty ? 'none' : sections.join('; ')}.';
  }

  /// Waits up to [within] for the view of [container] to list the set's
  /// seven entries, every one ready, and nothing else, with the view listened
  /// to, and keeps it.
  Future<void> _untilReady(ProviderContainer container, Duration within) async {
    final view = container.listen(searchableProvidersProvider, (_, _) {});
    try {
      await pollUntil(
        () => _isReady(view.read().value),
        within: within,
        what:
            "the set's packages, its add-on and TMDB's section to be ready, "
            'and alone, in the searchable-providers view',
      );
      _ready = view.read().value;
    } on TestFailure catch (failure) {
      throw TestFailure('${failure.message} ${_notReady(view.read().value)}');
    } finally {
      view.close();
    }
  }

  /// Whether [view] lists each of [_searchable] and Nuvio's entry, every
  /// entry ready, and no other entry.
  bool _isReady(SearchableProviders? view) {
    if (view == null) return false;
    final listed = <ExtensionId>{};
    var tmdb = false;
    for (final entry in view.providers) {
      if (entry.state != SearchableState.ready) return false;
      listed.add(entry.plugin);
      if (entry.id == kNuvioSectionId) tmdb = true;
    }
    return tmdb &&
        view.providers.length == _searchable.length + 1 &&
        _searchable.every(listed.contains);
  }

  /// What a wait for the view says at its bound: the entries not ready, what
  /// is not listed and what is listed besides, by their ids, never an
  /// address.
  String _notReady(SearchableProviders? view) {
    if (view == null) return 'No view came.';
    final listed = {for (final entry in view.providers) entry.plugin};
    final waiting = [
      for (final entry in view.providers)
        if (entry.state != SearchableState.ready) '$entry',
    ];
    final missing = [
      for (final plugin in _searchable)
        if (!listed.contains(plugin)) _labelOf(plugin),
      if (!view.providers.any((entry) => entry.id == kNuvioSectionId))
        "TMDB's section (Nuvio's entry)",
    ];
    final besides = [
      for (final entry in view.providers)
        if (!_searchable.contains(entry.plugin) && entry.id != kNuvioSectionId)
          entry.id,
    ];
    return 'Not ready: ${waiting.isEmpty ? 'none' : waiting.join(', ')}. '
        'Not listed: ${missing.isEmpty ? 'none' : missing.join(', ')}. '
        'Listed besides: ${besides.isEmpty ? 'none' : besides.join(', ')}.';
  }

  /// [plugin] by its key, or an add-on by its ref: an add-on's key holds its
  /// address, which can hold a key.
  static String _labelOf(ExtensionId plugin) =>
      plugin.system == ExtensionSystem.stremio
      ? 'stremio:${stremioAddonRef(plugin)}'
      : plugin.key;

  /// [system]'s catalog of [container], read as the extension page reads it,
  /// at each use.
  static ExtensionCatalog _catalogOf(
    ProviderContainer container,
    ExtensionSystem system,
  ) => container
      .read(extensionCatalogsProvider)
      .firstWhere((catalog) => catalog.system == system);

  /// Adds the repository or add-on at [address] through [system]'s catalog
  /// ([what] names it), within [within], keeps its address as the catalog
  /// stored it, and gives that.
  Future<String> _add(
    ExtensionSystem system,
    String address,
    CallScope scope,
    String what,
    Duration within,
  ) async {
    final view = await _bounded(
      _catalogOf(_installed, system).addRepository(address, scope: scope),
      within,
      '$what to be added',
      scope: scope,
    );
    (_repositories[system] ??= []).add(view.url);
    return view.url;
  }

  /// Installs [plugin] from the repository at [repository] through its
  /// system's catalog ([what] names it), within [within], kept for [remove]
  /// before it starts.
  Future<void> _install(
    ExtensionId plugin,
    String repository,
    CallScope scope,
    String what,
    Duration within,
  ) async {
    (_plugins[plugin.system] ??= []).add(plugin);
    await _bounded(
      _catalogOf(
        _installed,
        plugin.system,
      ).install(plugin, repositoryUrl: repository, scope: scope),
      within,
      '$what to install',
      scope: scope,
    );
  }
}

/// [call], or a [TestFailure] that names [what] once [within] has passed,
/// with [scope], when given, cancelled, so nothing it started runs on.
Future<T> _bounded<T>(
  Future<T> call,
  Duration within,
  String what, {
  CallScope? scope,
}) => call.timeout(
  within,
  onTimeout: () {
    scope?.cancel();
    throw TestFailure(
      'Timed out after ${within.inMilliseconds / 1000} s waiting for $what.',
    );
  },
);
