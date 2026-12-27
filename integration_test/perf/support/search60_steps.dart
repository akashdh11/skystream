/// search60's steps (plan 2K, Task 2K-12 and its fix round; Rulings 2K-9,
/// 2K-10, 2K-12, 2K-30 (M15) and 2K-48): D5's mix of 60 extensions
/// ([Search60Mix]) installed through their catalogs from a test server in the
/// suite's own process, then one query searched twice on the Search tab
/// ([Search60Steps]). `integration_test/perf/search60_test.dart` runs them,
/// and `tool/perf/search60.sh` (Task 2K-13) samples the app's memory between
/// the markers the run prints, in this order, with searches 1 and 2 in turn:
///
/// ```
/// PERF_SEARCH60 mix=<pinned|offline> skystream=30 cloudstream=20 nuvio=5 stremio=5 sections=<n>
/// PERF_SEARCH60 search=<n> start
/// PERF_SEARCH60 search=<n> engine {"usedMb":…,"totalMb":…,"maxMb":…}
/// PERF_SEARCH60 search=<n> end
/// SEARCH60_RESULT search=<n> sections=<total> failed=<f> cloudstreamFailed=<c> tmdb=<status> tmdbHits=<h> maxGapMs=<ms>
/// PERF_SEARCH60 done
/// ```
///
/// Since plan 3G (Ruling 3G-23) Nuvio's scrapers bring one section of their
/// own, TMDB's, searched over TMDB's stand-in, which the suite puts the app
/// on (`tmdbClientOverrideOf`): the view's readiness waits for its entry, and
/// a search's sections number at least 61, D5's 60 and TMDB's. The suite
/// starts the stand-in finding its catalogue for any search
/// ([Search60Mix.tmdbFindsAll]), so the section answers the query with a page
/// (Ruling 3G-110).
///
/// The suite prints the mix line ([Search60Mix.line]) and `done`. Each search
/// ([Search60Steps.search]) prints its three markers, its engine line
/// `engine none` when no engine answers ([search60EngineLine]), and then its
/// result line, right after its `end`: outside the window search60.sh samples,
/// and never under the `PERF_SEARCH60` prefix (Ruling 2K-48). It gives the
/// done view's sections, how many of them failed, of any system, and how many
/// of those are CloudStream's. A failure is counted, never put down to a copy,
/// and fails nothing (Ruling 2K-9): the pinned mix always fails Invidious's
/// section, since its default instance is down. Since plan 3G's final wave
/// (Ruling 3G-124) it gives TMDB's section too, its status (`results`,
/// `cutShort`, `none` or `failed`, or `absent` when the done view has none)
/// and its hits, so the round reads it answered before it counts the peak;
/// and the search window's largest UI-isolate gap, in milliseconds, from
/// sky_test's `MaxGapProbe`, started right after the `start` and stopped
/// right before the `end`, the window search60.sh samples, so the gap and the
/// samples see the same work. The gap has no budget. search60.sh keeps the
/// line in its results file.
///
/// It waits in real time (`perf_report.dart`), and nothing here pumps,
/// unlike `ExploreSteps.landRows` and Search's focus landing
/// (`SearchSteps._untilFocused`).
// The markers are the suite's protocol with search60.sh, and what could not be
// taken off the app is printed.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Memory;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, RamClass;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionCatalog;
import 'package:sky_test/sky_test.dart' show MaxGapProbe, TestHttpServer;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProviders,
        SearchableState,
        kNuvioSectionId,
        searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_addon_ref.dart'
    show stremioAddonRef;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/search/application/search_view_state.dart'
    show SearchViewState;

import '../../compat/compat_set.dart' show CompatSet, compatPinnedPlugins;
import '../../support/synthetic_set.dart';
import '../../support/test_undo.dart';
import 'perf_report.dart';

/// What every marker line starts with: search60.sh reads the lines that do.
const _marker = 'PERF_SEARCH60';

/// What each line about the clean-up starts with: never [_marker], so
/// search60.sh never reads one as a marker.
const _undo = 'SEARCH60_UNDO';

/// What a search's result line starts with, after its `end`: never [_marker]
/// either (Ruling 2K-48).
const _result = 'SEARCH60_RESULT';

/// D5's mix (Ruling 2K-9): the 60 installed extensions, plugins and add-ons,
/// which serve 89 search sections or more, TMDB's among them (Ruling 3G-23).
///
/// | System | Count | What |
/// |---|---|---|
/// | SkyStream | 30 | synthetic packages ([skyStream]), ten at each of three script sizes: seven with one provider, three with three sub-providers, so 48 sections |
/// | CloudStream | 20 | [copies] of the fixture, two sections each, and, when the fetched set holds them, the five real plugins `compatPinnedPlugins` names ([pinned]) |
/// | Nuvio | 5 | synthetic scrapers, installed and switched on: a search never runs them, and while one is on, Nuvio's one entry is TMDB's section, searched over TMDB's stand-in (Ruling 3G-23), which answers with a page ([tmdbFindsAll]) |
/// | Stremio | 5 | synthetic add-ons, each with a search catalog |
///
/// So the offline mix serves 94 sections, and the pinned one 84 and the
/// five's own, 89 or more. The synthetic answers are sized and held:
/// [searchItems] titles with posters, after [searchHold], so a search's peak
/// lasts several samples (Ruling 2K-10).
final class Search60Mix {
  const Search60Mix._(this.pinned);

  /// SkyStream's 30 packages, in six batches: ten at each size, the
  /// template's `plugin.js` (8,467 B), 64 KB and 256 KB, of which seven have
  /// one provider and three declare three sub-providers each.
  static const List<SkyStreamBatch> skyStream = [
    SkyStreamBatch(count: 7, scriptBytes: 8467),
    SkyStreamBatch(count: 3, scriptBytes: 8467, subProviders: 3),
    SkyStreamBatch(count: 7, scriptBytes: 65536),
    SkyStreamBatch(count: 3, scriptBytes: 65536, subProviders: 3),
    SkyStreamBatch(count: 7, scriptBytes: 262144),
    SkyStreamBatch(count: 3, scriptBytes: 262144, subProviders: 3),
  ];

  /// How many CloudStream plugins, Nuvio scrapers and Stremio add-ons, and how
  /// many titles each synthetic search answers.
  static const int cloudStream = 20, nuvio = 5, stremio = 5, searchItems = 40;

  /// What both searches ask: the fixture's query that opens no window, which
  /// the synthetic plugins answer as they answer any (Ruling 2K-10).
  static const String query = 'game';

  /// Whether TMDB's stand-in finds its whole catalogue for any search, as
  /// the suite starts it (`TmdbStandIn.start(searchFindsAll:)`): on, so
  /// TMDB's section answers [query] with its first page of 20, its posters
  /// on the poster server's TMDB route, as TMDB's search finds a page for
  /// "game" (Ruling 3G-110). The stand-in's titles all start "Stand-in", and
  /// none holds [query]: off, the section would be asked and answer none, not
  /// the 61st section D5's budget never saw (Ruling 3G-23).
  static const bool tmdbFindsAll = true;

  /// How long each synthetic search holds its answer.
  static const Duration searchHold = Duration(seconds: 1);

  /// The pinned mix when [set] holds all five pinned plugins, its problem
  /// null and its CloudStream listing naming each of `compatPinnedPlugins`,
  /// pinned or rebuilt; else the offline one, as CI's nightly run, which
  /// never fetches, runs it.
  static Search60Mix of(CompatSet? set) {
    if (set == null || set.problem != null) return const Search60Mix._([]);
    final listed = {
      for (final plugin in set.cloudStream) plugin.internalName: plugin,
    };
    final five = [
      for (final pinned in compatPinnedPlugins) ?listed[pinned.internalName],
    ];
    if (five.length < compatPinnedPlugins.length) {
      return const Search60Mix._([]);
    }
    return Search60Mix._(List.unmodifiable(five));
  }

  /// The five pinned real plugins, in `compatPinnedPlugins`' order, each at
  /// its file in the set; empty offline.
  final List<CloudStreamListed> pinned;

  /// How many copies of the fixture make up CloudStream's 20: 15 beside the
  /// five, or 20 offline.
  int get copies => cloudStream - pinned.length;

  /// What the result calls the mix.
  String get name => pinned.isEmpty ? 'offline' : 'pinned';

  /// The mix line, with the [sections] the ready view held.
  String line({required int sections}) {
    final packages = skyStream.fold(0, (sum, batch) => sum + batch.count);
    return '$_marker mix=$name skystream=$packages cloudstream=$cloudStream '
        'nuvio=$nuvio stremio=$stremio sections=$sections';
  }
}

/// Search [search]'s engine line (Ruling 2K-12): the CloudStream engine's
/// heap as [memory] gives it, `{"usedMb":…,"totalMb":…,"maxMb":…}`, its
/// committed heap null when the engine gave none; or `none` when no engine
/// answered.
String search60EngineLine(int search, Cs3Memory? memory) {
  final heap = memory == null
      ? 'none'
      : jsonEncode({
          'usedMb': memory.usedMb,
          'totalMb': memory.totalMb,
          'maxMb': memory.maxMb,
        });
  return '$_marker search=$search engine $heap';
}

/// search60's run over the app of a container (Ruling 2K-10), its 60 served
/// by one [TestHttpServer] of its own:
/// - [serve] puts [Search60Mix]'s generators on it;
/// - [expectLowClass] refuses a device off the low class (the copies' rule);
/// - [install] installs the 60 through their catalogs, as the extension page
///   does, then waits for every entry of the view to be ready, Nuvio's
///   entry, TMDB's section, among them, and [sections] counts its entries;
/// - [search] searches the mix's query once on the Search tab, between its
///   markers;
/// - [remove] takes the 60 off the app again, leaving no row, and stops the
///   server. The suite calls it in a `finally`.
final class Search60Steps {
  Search60Steps._(
    this._container,
    this._server,
    this._sky,
    this._cloudStream,
    this._nuvio,
    this._stremio,
    this._startProbe,
  );

  /// Serves [mix] on a new [TestHttpServer] for the app of [container]: the
  /// copies serve [fixture]'s bytes, and the synthetic answers name posters
  /// at [posters], `PosterServer`'s base. It adds to [plain] every origin
  /// CloudStream's listing names, its own and the pinned plugins', which the
  /// app's root reads at each request (`startApp`'s `plainOrigins`, the plain
  /// catalog fetcher through `withRootOverrides`): CloudStream's catalog
  /// fetches over https alone.
  ///
  /// [startProbe] starts each search's probe and gives its stop, which gives
  /// the window's largest gap: unless a host test gives its own, a
  /// [MaxGapProbe] on the calling isolate, the UI isolate on a device.
  static Future<Search60Steps> serve(
    ProviderContainer container, {
    required Search60Mix mix,
    required Uint8List fixture,
    required String posters,
    required Set<String> plain,
    Duration Function() Function()? startProbe,
  }) async {
    final server = await TestHttpServer.start();
    try {
      final steps = Search60Steps._(
        container,
        server,
        SyntheticSkyStream.serve(
          server,
          batches: Search60Mix.skyStream,
          posters: posters,
          searchItems: Search60Mix.searchItems,
          searchHold: Search60Mix.searchHold,
        ),
        CloudStreamCopies.serve(
          server,
          count: mix.copies,
          fixture: fixture,
          also: mix.pinned,
        ),
        SyntheticNuvio.serve(server, count: Search60Mix.nuvio),
        SyntheticStremio.serve(
          server,
          count: Search60Mix.stremio,
          query: Search60Mix.query,
          posters: posters,
          searchItems: Search60Mix.searchItems,
          searchHold: Search60Mix.searchHold,
        ),
        startProbe ?? _startGapProbe,
      );
      plain
        ..add(server.base.authority)
        ..addAll([
          for (final plugin in mix.pinned) Uri.parse(plugin.url).authority,
        ]);
      return steps;
    } on Object {
      await server.close();
      rethrow;
    }
  }

  /// How long the view may take to show the 60 ready (Ruling 2K-10).
  static const Duration readyBound = Duration(minutes: 5);

  /// How long a search may take to be done (Ruling 2K-10).
  static const Duration searchBound = Duration(minutes: 5);

  /// How long one catalog call of the install may take: an add, which
  /// fetches its listing, or an install, which fetches its file.
  static const Duration _callBound = Duration(seconds: 30);

  /// The fewest sections search60 measures with: D5's 60 (Ruling 2K-9) and
  /// TMDB's section (Ruling 3G-23).
  static const int _leastSections = 61;

  final ProviderContainer _container;
  final TestHttpServer _server;
  final SyntheticSkyStream _sky;
  final CloudStreamCopies _cloudStream;
  final SyntheticNuvio _nuvio;
  final SyntheticStremio _stremio;

  /// Starts a search's probe, and gives its stop ([serve]).
  final Duration Function() Function() _startProbe;

  /// What [install] added, by system, for [remove]: each repository's
  /// address as its catalog stored it, and each plugin it began to install.
  final _repositories = <ExtensionSystem, List<String>>{};
  final _plugins = <ExtensionSystem, List<ExtensionId>>{};

  /// What the view must list, every entry ready, for the 60 to be in:
  /// SkyStream's packages, CloudStream's plugins and Stremio's add-ons.
  /// Nuvio's scrapers are never searched: their one entry, TMDB's section,
  /// is waited for by its id ([_isReady]).
  final _searchable = <ExtensionId>{};

  /// The view as [install] last saw it, every entry ready.
  SearchableProviders? _ready;

  /// SkyStream's generator, for tests.
  @visibleForTesting
  SyntheticSkyStream get debugSkyStream => _sky;

  /// Fails at once off the low class, naming the copies' rule (Ruling 2K-9;
  /// Review Focus 3).
  ///
  /// The fixture's copies share class names, and the engine tells a stack's
  /// plugin by its classes, so no two copies' code may run at once. On the
  /// low class alone the CloudStream lane admits one call at a time
  /// (`cs3Concurrency` 1), so search60 runs nowhere else.
  void expectLowClass() {
    final facts = _container.read(deviceFactsProvider);
    if (facts.ramClass == RamClass.low) return;
    fail(
      "search60 runs on the low class alone, by the copies' rule (Ruling "
      "2K-9): the fixture's copies share class names, so no two may run at "
      'once, and only the low class admits one CloudStream call at a time. '
      'This device is ${facts.ramClass.name} ($facts).',
    );
  }

  /// Installs the 60 as the extension page does, through the catalogs of
  /// `extensionCatalogsProvider`, under one scope, each call within 30 s:
  /// SkyStream's repository, then its 30 packages; CloudStream's repository,
  /// then its 20 plugins; Nuvio's manifest, then its 5 scrapers, switched on;
  /// then Stremio's 5 add-ons. Once the 60 are in, the generator drops the
  /// scripts and archives it keeps, so neither search counts them (Ruling
  /// 2K-30, M15).
  ///
  /// Then it waits up to [within], 5 minutes unless a host test shortens it,
  /// for every entry of the searchable-providers view to be ready, every
  /// package, plugin and add-on listed, and Nuvio's entry, TMDB's section
  /// (Ruling 3G-23), with the view listened to: Riverpod pauses a provider
  /// nothing listens to, and a `read` alone listens and stops in one go, so a
  /// polled view would never move (Ruling 2J-56).
  ///
  /// Off the low class it refuses to start, adding nothing
  /// ([expectLowClass]).
  Future<void> install({Duration within = readyBound}) async {
    expectLowClass();
    final scope = CallScope();
    final sky = await _add(
      ExtensionSystem.skystream,
      _sky.repositoryUrl,
      scope,
      "SkyStream's repository",
    );
    for (var i = 0; i < _sky.packages.length; i++) {
      await _install(
        _sky.plugin(i),
        sky,
        scope,
        'SkyStream package ${_sky.packages[i]}',
      );
    }
    final cloudStream = await _add(
      ExtensionSystem.cloudstream,
      _cloudStream.repositoryUrl,
      scope,
      "CloudStream's repository",
    );
    for (final name in _cloudStream.internalNames) {
      await _install(
        ExtensionIds.cloudStream(cloudStream, name),
        cloudStream,
        scope,
        'CloudStream plugin $name',
      );
    }
    final nuvio = await _add(
      ExtensionSystem.nuvio,
      _nuvio.manifestUrl,
      scope,
      "Nuvio's manifest",
    );
    for (final scraper in _nuvio.scrapers) {
      // Nuvio's install switches the scraper on, the person's choice.
      await _install(
        ExtensionIds.nuvio(nuvio, scraper),
        nuvio,
        scope,
        'Nuvio scraper $scraper',
        searchable: false,
      );
    }
    for (final (n, addon) in _stremio.addons.indexed) {
      final added = await _add(
        ExtensionSystem.stremio,
        addon,
        scope,
        'Stremio add-on $n',
      );
      _searchable.add(ExtensionIds.stremio(added));
    }
    _sky.dropCaches();
    await _untilReady(within);
  }

  /// The entries of the view as [install] last saw it, every entry ready:
  /// the search's sections. It fails under 61, D5's 60 and TMDB's, naming
  /// the count, and without TMDB's.
  int get sections {
    final ready = _ready;
    if (ready == null) {
      throw StateError('install has not seen every entry of the view ready');
    }
    final count = ready.providers.length;
    final tmdb = ready.providers.any((entry) => entry.id == kNuvioSectionId);
    if (count < _leastSections || !tmdb) {
      final among = tmdb
          ? "TMDB's section among them"
          : "none of them TMDB's section";
      fail(
        'The view held $count entries, every one ready, $among: search60 '
        "measures with $_leastSections or more, D5's 60 and TMDB's section "
        '(Rulings 2K-9 and 3G-23).',
      );
    }
    return count;
  }

  /// Search [n] (Ruling 2K-10; Review Focus 4): prints its `start`, submits
  /// the mix's query through the Search tab's controller, and waits, the
  /// controller listened to, until its phase has settled (plan 3G, Task
  /// 3G-7: done, none, failed or offline): no section still searches. Then it
  /// reads the CloudStream engine's heap (`CloudStreamRuntime.memory`, at
  /// most 5 s), prints its engine line ([search60EngineLine]), and prints its
  /// `end`. Right after the `end`, outside the window, it prints its result
  /// line from the settled view: its sections, how many failed, and how many
  /// of those are CloudStream's (Ruling 2K-48); TMDB's section's status and
  /// hits; and the window's largest UI-isolate gap (Ruling 3G-124), from its
  /// probe ([serve]), started right after the `start` and stopped right
  /// before the `end`.
  ///
  /// [within] bounds the wait: 5 minutes, which only a host test shortens. A
  /// section still searching then fails the search, naming the section's
  /// provider, and no engine line, no `end` and no result are printed: a
  /// late answer must never land in the next search's window. Its probe is
  /// stopped all the same, once.
  ///
  /// The Search tab must show, its screen holding the controller: a covered
  /// screen pauses its fan-out, and a controller read without it would go as
  /// soon as it was made, and its search with it.
  Future<void> search(int n, {Duration within = searchBound}) async {
    expect(
      _container.read(searchScreenControllerProvider.exists),
      isTrue,
      reason: 'the Search tab shows, and its screen holds its controller',
    );
    final tab = _container.listen(searchScreenControllerProvider, (_, _) {});
    try {
      final before = tab.read();
      print('$_marker search=$n start');
      // The window's largest UI-isolate gap, from the start to the end: the
      // window search60.sh samples (Ruling 3G-124).
      final stopProbe = _startProbe();
      Duration? gap;
      try {
        _container
            .read(searchScreenControllerProvider.notifier)
            .submit(Search60Mix.query);
        late final SearchViewState done;
        try {
          // A state the submit made: the last search's settled view is never
          // this one's.
          await pollUntil(
            () {
              final now = tab.read();
              if (identical(now, before) || !now.settled) {
                return false;
              }
              done = now;
              return true;
            },
            within: within,
            what: 'search $n of "${Search60Mix.query}" to settle',
          );
        } on TestFailure catch (failure) {
          throw TestFailure(
            '${failure.message} ${_stillSearching(tab.read())}',
          );
        }
        final memory = await _container
            .read(cloudStreamRuntimeProvider)
            .memory();
        print(search60EngineLine(n, memory));
        final measured = gap = stopProbe();
        print('$_marker search=$n end');
        print(_resultLine(n, done, measured));
      } finally {
        // A search that fails stops its probe too, and no timer outlives it.
        if (gap == null) stopProbe();
      }
    } finally {
      tab.close();
    }
  }

  /// Takes the 60 off the app, leaving no row ([takeBack], Ruling 2K-19):
  /// each system's plugins that [install] began, uninstalled through its
  /// catalog when installed, then their rows and failure rows deleted, then
  /// its repositories' rows, each step within 10 s and whatever came of the
  /// others. Then it stops the server, which drops its connections and so
  /// cannot hang.
  ///
  /// It never throws, since the suite calls it in a `finally`, where a throw
  /// would hide the suite's own failure: what could not be taken back is
  /// printed as a `SEARCH60_UNDO` line, with the first failure.
  Future<void> remove() async {
    for (final system in ExtensionSystem.values) {
      final plugins = _plugins[system] ?? const <ExtensionId>[];
      final repositories = _repositories[system] ?? const <String>[];
      if (plugins.isEmpty && repositories.isEmpty) continue;
      try {
        await takeBack(
          _container,
          _catalogOf(system),
          plugins: plugins,
          repositories: repositories,
        );
      } on Object catch (error) {
        print("$_undo could not take back ${system.name}'s rows: $error");
      }
    }
    try {
      await _server.close();
    } on Object catch (error) {
      print('$_undo could not stop its server: $error');
    }
  }

  /// [system]'s catalog, read as the extension page reads it, at each use.
  ExtensionCatalog _catalogOf(ExtensionSystem system) => _container
      .read(extensionCatalogsProvider)
      .firstWhere((catalog) => catalog.system == system);

  /// Adds the repository or add-on at [address] through [system]'s catalog
  /// ([what] names it), keeps its address as the catalog stored it, and
  /// gives that.
  Future<String> _add(
    ExtensionSystem system,
    String address,
    CallScope scope,
    String what,
  ) async {
    final view = await _within(
      _catalogOf(system).addRepository(address, scope: scope),
      scope,
      '$what to be added',
    );
    (_repositories[system] ??= []).add(view.url);
    return view.url;
  }

  /// Installs [plugin] from the repository at [repository] through its
  /// system's catalog ([what] names it), kept for [remove] before it starts,
  /// and, when [searchable], for the view to list.
  Future<void> _install(
    ExtensionId plugin,
    String repository,
    CallScope scope,
    String what, {
    bool searchable = true,
  }) async {
    (_plugins[plugin.system] ??= []).add(plugin);
    if (searchable) _searchable.add(plugin);
    await _within(
      _catalogOf(plugin.system)
          .install(plugin, repositoryUrl: repository, scope: scope),
      scope,
      '$what to install',
    );
  }

  /// Waits up to [within] for every entry of the view to be ready, each of
  /// [_searchable] listed and Nuvio's entry among them, with the view
  /// listened to, and keeps it.
  Future<void> _untilReady(Duration within) async {
    final view = _container.listen(searchableProvidersProvider, (_, _) {});
    try {
      await pollUntil(
        () => _isReady(view.read().value),
        within: within,
        what:
            "every entry of the 60 and TMDB's section to be ready in the "
            'searchable-providers view',
      );
      _ready = view.read().value;
    } on TestFailure catch (failure) {
      throw TestFailure('${failure.message} ${_notReady(view.read().value)}');
    } finally {
      view.close();
    }
  }

  /// Whether every entry of [view] is ready, each of [_searchable] listed,
  /// and Nuvio's entry, TMDB's section, among them (Ruling 3G-23).
  bool _isReady(SearchableProviders? view) {
    if (view == null) return false;
    final listed = <ExtensionId>{};
    var tmdb = false;
    for (final entry in view.providers) {
      if (entry.state != SearchableState.ready) return false;
      listed.add(entry.plugin);
      if (entry.id == kNuvioSectionId) tmdb = true;
    }
    return tmdb && _searchable.every(listed.contains);
  }

  /// What a wait for the view says at its bound: the entries not ready, by
  /// their ids and states, and what is not listed, TMDB's section among
  /// them, never an address.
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
    return 'Not ready: ${waiting.isEmpty ? 'none' : waiting.join(', ')}. '
        'Not listed: ${missing.isEmpty ? 'none' : missing.join(', ')}.';
  }

  /// [plugin] by its key, or an add-on by its ref: an add-on's key holds its
  /// address, which can hold a key.
  static String _labelOf(ExtensionId plugin) =>
      plugin.system == ExtensionSystem.stremio
      ? 'stremio:${stremioAddonRef(plugin)}'
      : plugin.key;

  /// Starts a [MaxGapProbe] on the calling isolate and gives its stop: a
  /// search's probe unless [serve] is given another.
  static Duration Function() _startGapProbe() => MaxGapProbe.start().stop;

  /// Search [n]'s result line (Ruling 2K-48), from [done], the view its
  /// search ended on, and [gap], its window's largest UI-isolate gap:
  /// `SEARCH60_RESULT search=<n>`, then its sections (`sections=<total>`),
  /// those that failed, of any system (`failed=<f>`), and those of them whose
  /// provider is a CloudStream plugin (`cloudstreamFailed=<c>`); then TMDB's
  /// section, Nuvio's entry (Ruling 3G-124): its status (`tmdb=<status>`,
  /// `absent` when [done] has none) and its hits (`tmdbHits=<h>`, 0 when
  /// absent); then the gap in milliseconds (`maxGapMs=<ms>`), as
  /// `ui_isolate_test` reports its gaps.
  static String _resultLine(int n, SearchViewState done, Duration gap) {
    final failed = [
      for (final section in done.sections)
        if (section.status == SearchSectionStatus.failed) section,
    ];
    final cloudStream = failed.where(
      (section) => section.provider.system == ExtensionSystem.cloudstream,
    );
    final tmdb = done.sectionOf(kNuvioSectionId);
    return '$_result search=$n sections=${done.sections.length} '
        'failed=${failed.length} cloudstreamFailed=${cloudStream.length} '
        'tmdb=${tmdb?.status.name ?? 'absent'} '
        'tmdbHits=${tmdb?.hits.length ?? 0} '
        'maxGapMs=${gap.inMicroseconds / 1000}';
  }

  /// What a search says at its bound: its phase, and each section still
  /// searching, by its provider's name and id, never an address.
  static String _stillSearching(SearchViewState state) {
    final searching = [
      for (final section in state.sections)
        if (section.status == SearchSectionStatus.searching)
          '${section.provider.name} (${section.provider.id})',
    ];
    return 'Its phase: ${state.phase.name}. Still searching: '
        '${searching.isEmpty ? 'none' : searching.join(', ')}.';
  }
}

/// [call], or a [TestFailure] that names [what] once [Search60Steps]' call
/// bound has passed, with [scope] cancelled, so nothing it started runs on.
Future<T> _within<T>(Future<T> call, CallScope scope, String what) =>
    call.timeout(
      Search60Steps._callBound,
      onTimeout: () {
        scope.cancel();
        throw TestFailure(
          'Timed out after ${Search60Steps._callBound.inSeconds} s waiting '
          'for $what.',
        );
      },
    );
