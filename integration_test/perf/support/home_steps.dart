/// Home's perf steps (plan 3E, Task 3E-10b; Ruling 3E-18): a synthetic
/// SkyStream package whose home is sized at will, each title with a poster
/// and a banner, served from the suite's own process, installed through
/// SkyStream's catalog, chosen for Home and loaded, then taken off the app
/// again ([HomeSteps]). `home_dpad_hold_test`, `home_idle_test`,
/// `memory_home_test` and `ui_isolate_test` run on it, and the suites of
/// Tasks 3E-11b and 3E-12 will. [focusOnHome] puts focus on a stop of Home's
/// for a suite's walk or window, and [expectContinueWatchingEmpty] checks
/// that no earlier run left Continue watching rows on the install.
///
/// It waits in real time and never pumps (`perf_report.dart`). Of the
/// suites' support only these pump: `ExploreSteps.landRows`, before any
/// window measures; Search's focus landing (`SearchSteps._untilFocused`);
/// and sky_test's `press`, in Search's walk and a TV's typing and in the
/// template's Backs (`TemplateSteps.leaveTitle` and `leavePlayer`).
// What could not be taken off the app, or stopped, is printed.
// ignore_for_file: avoid_print
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncValueExtensions, ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusMemory;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope, ExtensionCatalog;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem, continueWatchingProvider;
import 'package:skystream/common/home/home_choice.dart' show homeChoiceProvider;
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedPhase, HomeFeedShown, HomeFeedState, homeFeedProvider;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, homeProvidersProvider;
import 'package:skystream/common/home/home_sources.dart'
    show homeSourcesProvider;
import 'package:skystream/features/home/home.dart' show HomeScreen;

import '../../support/synthetic_set.dart';
import '../../support/test_undo.dart';
import 'perf_report.dart';
import 'poster_server.dart';

/// What each line about the clean-up starts with: clear of the memory tour's
/// `PERF_TOUR ` lines, which memory_tour.sh reads.
const _undo = 'PERF_HOME';

/// One synthetic SkyStream package on the app, for Home's suites (Ruling
/// 3E-18):
///
/// - [serve] puts it on servers of its own: its site and its repository on a
///   [TestHttpServer], its posters and backdrops on a [PosterServer]. Its home
///   is `sections` × `items` titles, each with a poster and a banner, and
///   [plainOrigins] holds its site, for `startApp`; [homeRequests] counts the
///   requests its site has received for its home;
/// - [install] installs it as the extension page does, through SkyStream's
///   catalog, and [warm] runs one home of it, so its runtime is up;
/// - [choose] chooses its provider for Home once Home's view lists it ready,
///   and [untilLoaded] waits for Home's feed to load its every section;
/// - [remove] takes it off the app and clears Home's choice, so the next
///   suite starts unchosen. Every suite that installs it calls [remove] in a
///   `finally` (M12), but `home_cached_test`, which leaves it installed and
///   chosen for the cold launches after its drive, its script clearing the
///   app's data at its end however it ends (N6);
/// - [close] stops both servers: a suite registers it as a tear-down as soon
///   as it has served them, before the app starts.
///
/// Each wait is bounded and names what it waited for: one that runs out
/// fails with a [TestFailure] that says so, with what it saw, by ids, names,
/// counts and states, never an address. A wait on a provider listens to it
/// while it waits: Riverpod pauses a provider nothing listens to, and a
/// `read` alone listens and stops in one go, so a polled provider would never
/// move (Ruling 2J-56).
final class HomeSteps {
  HomeSteps._(this._server, this._art, this._sky, this._sections)
    : plainOrigins = Set.unmodifiable({_server.base.authority});

  /// Serves a package whose home is [sections] sections of [items] titles,
  /// `Section 1` on and `Home <s>.<i>` in each, on a [TestHttpServer] of its
  /// own, and its art on a [PosterServer] of 40 posters and [backdrops]
  /// backdrops of 4,096 × 2,304 (`PosterServer.start`): each title's poster
  /// the next of the 40, and its banner the next of the backdrops, each
  /// wrapping (`SyntheticSkyStream.serve`, M14). With no backdrops, no title
  /// has a banner.
  ///
  /// A count below 0 throws, with both servers stopped.
  static Future<HomeSteps> serve({
    int sections = 12,
    int items = 20,
    int backdrops = 7,
  }) async {
    final server = await TestHttpServer.start();
    PosterServer? art;
    try {
      art = await PosterServer.start(count: 40, backdrops: backdrops);
      final sky = SyntheticSkyStream.serve(
        server,
        batches: const [SkyStreamBatch(count: 1)],
        posters: art.baseUrl,
        homeSections: sections,
        homeItems: items,
        backdrops: backdrops == 0 ? null : art.baseUrl,
        backdropCount: backdrops,
      );
      return HomeSteps._(server, art, sky, sections);
    } on Object {
      await art?.close();
      await server.close();
      rethrow;
    }
  }

  /// How long one catalog call of [install] may take: the add, which fetches
  /// the repository's listing, or the install, which fetches the package's
  /// archive.
  static const Duration callBound = Duration(seconds: 30);

  /// How long Home's view may take to list the package's provider ready: its
  /// runtime registers it after the install, and the view follows.
  static const Duration readyBound = Duration(seconds: 60);

  /// How long Home's feed may take to load every section of the package's
  /// home, once it is chosen.
  static const Duration loadBound = Duration(seconds: 60);

  /// How long each step of [remove] may take.
  static const Duration _undoBound = Duration(seconds: 10);

  final TestHttpServer _server;
  final PosterServer _art;
  final SyntheticSkyStream _sky;

  /// How many sections its home has: Home's feed is loaded once it shows
  /// every one.
  final int _sections;

  /// The origins `startApp`'s plain catalog fetcher reaches over http, as
  /// `host:port`: the package's site, which holds its home and its
  /// repository. SkyStream's catalog reaches it over http itself; the fetcher
  /// reads the set at each request, so a suite hands it to `startApp` before
  /// the app starts.
  final Set<String> plainOrigins;

  /// How many requests for its home, `/api/home`, its site has received so
  /// far, by its server's own record of every request, a query being no part
  /// of the path: what a suite reads before and after a step that must ask
  /// for no home, as Home's device suite reads it round a tab return (Task
  /// 3E-12).
  int get homeRequests =>
      _server.requests.where((request) => request.path == '/api/home').length;

  /// The app [install] was given, from the call on: what [remove] takes the
  /// package off.
  ProviderContainer? _container;

  /// The repository's address as SkyStream's catalog stored it, once the add
  /// has answered.
  String? _repository;

  /// The package's one plugin.
  ExtensionId get _plugin => _sky.plugin(0);

  /// Its provider's id in the Home-providers view: its plugin's key, which
  /// its base provider's entry has.
  String get _providerId => _plugin.key;

  /// The app [install] was given, or a [StateError] before it.
  ProviderContainer get _installed =>
      _container ?? (throw StateError('HomeSteps.install was never called'));

  /// Installs the package on the app of [container] as the extension page
  /// does, through SkyStream's catalog (`extensionCatalogsProvider`), under a
  /// scope of its own: its repository added, then its package installed from
  /// it, each call within [within], 30 s unless a host test shortens it. Then
  /// the generator drops the archive it zipped, so no sample of the app's
  /// memory holds it (Ruling 2K-30, M15).
  ///
  /// It fails at once when this launch leaves extensions out (safe start),
  /// since the package would never be ready.
  Future<void> install(
    ProviderContainer container, {
    Duration within = callBound,
  }) async {
    _container = container;
    expect(
      container.read(safeStartDecisionProvider).skipExtensions,
      isFalse,
      reason:
          'two earlier launches ended before first idle, so this one leaves '
          'extensions out (safe start), and the package would never be ready',
    );
    final catalog = _catalogOf(container);
    final scope = CallScope();
    final added = await _bounded(
      catalog.addRepository(_sky.repositoryUrl, scope: scope),
      within,
      "HomeSteps' repository to be added",
      scope: scope,
    );
    final repository = _repository = added.url;
    await _bounded(
      catalog.install(_plugin, repositoryUrl: repository, scope: scope),
      within,
      '${_plugin.id} to install',
      scope: scope,
    );
    _sky.dropCaches();
  }

  /// Runs one home of the package through Home's sources
  /// (`homeSourcesProvider`), at `onScreen`, as Home's own load asks, so its
  /// runtime is up and its plugin has read its site, and nothing is chosen.
  ///
  /// It waits for the package's ready entry in Home's view first, as
  /// [choose] does, then for the home to end, each within [within], 60 s
  /// unless a host test shortens it. A home that fails fails it with the
  /// runtime's failure. At its bound it stops listening to the home, then
  /// cancels its scope.
  Future<void> warm({Duration within = readyBound}) async {
    final container = _installed;
    final provider = await _untilReady(container, within);
    final scope = CallScope();
    final ended = Completer<void>();
    final home = container
        .read(homeSourcesProvider)
        .sections(provider, scope: scope, priority: CallPriority.onScreen)
        .listen(
          null,
          onError: (Object error, StackTrace stack) {
            if (!ended.isCompleted) ended.completeError(error, stack);
          },
          onDone: () {
            if (!ended.isCompleted) ended.complete();
          },
          cancelOnError: true,
        );
    try {
      await _bounded(
        ended.future,
        within,
        "a home of $_providerId from Home's sources",
      );
    } finally {
      // The home first, then its scope: never a scope cancelled while its
      // home is listened to (Ruling 3D-29(c)).
      await home.cancel();
      scope.cancel();
    }
  }

  /// Chooses the package's provider for Home, as the picker does
  /// (`HomeChoice.choose`), once Home's view lists its entry ready, and gives
  /// that entry. The wait, with Home's view listened to, and the choice's
  /// writes are each within [within], 60 s unless a host test shortens it.
  Future<HomeProvider> choose({Duration within = readyBound}) async {
    final container = _installed;
    final provider = await _untilReady(container, within);
    await _bounded(
      container.read(homeChoiceProvider.notifier).choose(provider),
      within,
      "Home's choice of $_providerId to be written",
    );
    return provider;
  }

  /// Waits, with Home's feed listened to, until it shows the package's home
  /// loaded, with every section of it landed live, and gives that state:
  /// within [within], 60 s unless a host test shortens it.
  ///
  /// A suite calls it while Home shows: the feed takes a listener for Home
  /// showing, and this one goes once the wait has ended.
  Future<HomeFeedShown> untilLoaded({Duration within = loadBound}) async {
    final feed = _installed.listen(homeFeedProvider, (_, _) {});
    try {
      await pollUntil(
        () => _loaded(feed.read()) != null,
        within: within,
        what: "Home's feed loaded with its $_sections sections",
      );
      return _loaded(feed.read())!;
    } on TestFailure catch (failure) {
      throw TestFailure('${failure.message} Its feed: ${feed.read()}.');
    } finally {
      feed.close();
    }
  }

  /// Takes the package off the app [install] was given, leaving no row
  /// ([takeBack], Ruling 2K-19): uninstalled through SkyStream's catalog when
  /// it is installed, its plugin's row and failure rows deleted, then its
  /// repository's row, each step within 10 s and whatever came of the others.
  /// Then it clears Home's stored choice, `activeProviderId` and
  /// `activeProviderName`, so the next suite starts unchosen. With no install
  /// begun, it does nothing.
  ///
  /// It never throws, since a suite calls it in a `finally`, where a throw
  /// would hide the suite's own failure: what could not be taken back is
  /// printed as a `PERF_HOME` line, with the first failure.
  Future<void> remove() async {
    final container = _container;
    if (container == null) return;
    try {
      await takeBack(
        container,
        _catalogOf(container),
        plugins: [_plugin],
        repositories: {_sky.repositoryUrl, ?_repository},
        each: _undoBound,
      );
    } on Object catch (error) {
      print('$_undo could not take its package back: $error');
    }
    try {
      final prefs = container.read(preferencesProvider);
      await Future.wait<void>([
        prefs.set(PrefKeys.activeProviderId, null),
        prefs.set(PrefKeys.activeProviderName, null),
      ]).timeout(_undoBound);
    } on Object catch (error) {
      print("$_undo could not clear Home's choice: $error");
    }
  }

  /// Stops both servers, each whatever came of the other, which drops their
  /// connections and so cannot hang. It never throws: what could not be
  /// stopped is printed as a `PERF_HOME` line.
  Future<void> close() async {
    for (final (what, stop) in [
      ('its site', _server.close),
      ('its art', _art.close),
    ]) {
      try {
        await stop();
      } on Object catch (error) {
        print('$_undo could not stop $what: $error');
      }
    }
  }

  /// Waits, with Home's view listened to, for the package's entry in it to be
  /// ready, and gives it: within [within].
  Future<HomeProvider> _untilReady(
    ProviderContainer container,
    Duration within,
  ) async {
    final view = container.listen(homeProvidersProvider, (_, _) {});
    HomeProvider? ready() {
      for (final entry
          in view.read().value?.providers ?? const <HomeProvider>[]) {
        if (entry.id == _providerId && entry.state == SearchableState.ready) {
          return entry;
        }
      }
      return null;
    }

    try {
      await pollUntil(
        () => ready() != null,
        within: within,
        what: "$_providerId's ready entry in the Home-providers view",
      );
      return ready()!;
    } on TestFailure catch (failure) {
      throw TestFailure(
        '${failure.message} Its view: ${view.read().value ?? 'none'}.',
      );
    } finally {
      view.close();
    }
  }

  /// [state] when it is Home's feed of the package, loaded, with every
  /// section of its home landed live; else null.
  HomeFeedShown? _loaded(HomeFeedState state) => switch (state) {
    HomeFeedShown(
      :final providerId,
      phase: HomeFeedPhase.loaded,
      :final sections,
    )
        when providerId == _providerId &&
            sections.length == _sections &&
            sections.every((section) => section.live) =>
      state,
    _ => null,
  };

  /// SkyStream's catalog, read as the extension page reads it, at each use.
  static ExtensionCatalog _catalogOf(ProviderContainer container) => container
      .read(extensionCatalogsProvider)
      .firstWhere((catalog) => catalog.system == ExtensionSystem.skystream);
}

/// Puts focus on Home's stop [stopId] as code outside the focus engine asks
/// it to (`FocusEngineController.focusStop`, which reveals the stop with a
/// jump), once the stop is mounted on Home's route and can take focus: it
/// asks every 16 ms until the stop takes focus, within [within], 5 s unless a
/// host test shortens it, and fails then, naming the stop. Home's suites start
/// their walks and windows from a stop this way, whatever first focus did as
/// the feed landed.
///
/// It waits since a SkyStream home lands whole, in one task, before any
/// frame, so [HomeSteps.untilLoaded] can end before the frame that mounts
/// Home's rows and its hero (Ruling 3E-57(c)). It never pumps.
Future<void> focusOnHome(
  WidgetTester tester,
  String stopId, {
  Duration within = const Duration(seconds: 5),
}) => pollUntil(
  () {
    final homes = find.byType(HomeScreen).evaluate();
    if (homes.isEmpty) return false;
    final home = homes.first;
    return FocusEngine.of(home).focusStop(FocusMemory.routeKeyOf(home), stopId);
  },
  within: within,
  what: '$stopId to be mounted on Home and take focus',
);

/// Fails, naming the rows it finds, unless Continue watching has none on the
/// app of [container] (Ruling 3E-64(b), the final review's I2). Home's suites
/// measure the plan's Home, whose first provider row is row 1: a history row
/// left on the install by an earlier run, as Home's device suite writes two,
/// puts Continue watching's rail above it, and on a TV a focus on that row
/// then scrolls the hero out of view, which pauses it. So a suite calls this
/// right after `startApp`, before its first step, and such a leak fails as
/// itself, never as a wait that times out further on.
///
/// It waits, with Continue watching listened to, until it has a value or an
/// error, within [within], 30 s unless a host test shortens it: Riverpod
/// pauses a provider nothing listens to (Ruling 2J-56). A history read that
/// failed shows Home no rail, as no rows do (N8), and passes. The failure
/// names the rows by their titles and counts them, never an address.
Future<void> expectContinueWatchingEmpty(
  ProviderContainer container, {
  Duration within = const Duration(seconds: 30),
}) async {
  final rows = container.listen(continueWatchingProvider, (_, _) {});
  try {
    await pollUntil(
      () => rows.read().hasValue || rows.read().hasError,
      within: within,
      what: "Continue watching's rows",
    );
    final found = rows.read().value ?? const <ContinueWatchingItem>[];
    if (found.isEmpty) return;
    throw TestFailure(
      'Continue watching holds ${found.length} '
      '${found.length == 1 ? 'row' : 'rows'} on this install, left by an '
      'earlier run: ${[for (final item in found) '"${item.row.title}"'].join(', ')}. '
      "Its rail would show above Home's first provider row, which this suite "
      "measures as row 1: clear the preview app's data, or uninstall it, "
      'before the suite (Ruling 3E-64(b)).',
    );
  } finally {
    rows.close();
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
