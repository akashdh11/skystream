// Home's perf steps (integration_test/perf/support/home_steps.dart; plan 3E,
// Task 3E-10b; Ruling 3E-18), on the host: what a device run shows only by
// failing there, or by measuring the wrong home.
// - serve gives a home of sections × items, each title's poster and banner
//   from its own poster server, and plain origins holding its site, which
//   startApp's plain catalog fetcher reads at each request.
// - homeRequests counts the requests its site received for its home, by
//   path, which Home's device suite reads around a tab return (Task 3E-12).
// - expectContinueWatchingEmpty, which Home's suites call right after the
//   start, passes with no rows or a failed history read, and fails naming
//   each row left on the install by its title, never its address (Ruling
//   3E-64(b)).
// - Each wait is bounded, and one that times out names what it waited for,
//   with what it saw: the install's two catalog calls; the package's ready
//   entry in the Home-providers view, which warm and choose wait for, listened
//   to, since Riverpod pauses a provider nothing listens to (Ruling 2J-56);
//   warm's home from Home's sources, whose call it then cancels; and the feed
//   loaded with every section. Each wait met ends with what it waited for.
// - remove takes the package back, both repository addresses among it, and
//   clears Home's stored choice, and never throws (Ruling 3E-57, M3).
// - focusOnHome waits, bounded, for its stop to mount on Home and take focus:
//   Home's rows mount in the frame after the feed lands, which the suites'
//   first focus would otherwise race (Ruling 3E-57(c)).
//
// The servers and the generator are real: a loopback TestHttpServer and
// PosterServer. The catalog is the extension page's fake; the Home-providers
// view a stream the test feeds; Home's sources the feed tests' fake; the
// choice and the feed the screen tests' fixed ones; the stores and the
// preferences the app's own, over a database and a store in memory. Home's
// screen is the real one, over the screen tests' overrides. Every address is a
// loopback server's, or a synthetic host.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes;
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtworkScope, PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionFailureKinds, ExtensionRepository, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show CatalogRepositoryView;
import 'package:sky_test/sky_test.dart' show expectFocus, stopNode;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/continue_watching.dart'
    show continueWatchingProvider;
import 'package:skystream/common/home/home_choice.dart'
    show HomeChosen, HomeUnchosen, homeChoiceProvider;
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedIdle, HomeFeedPhase, HomeFeedShown, homeFeedProvider;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeProviders, homeProvidersProvider;
import 'package:skystream/common/home/home_sources.dart'
    show HomeAnswer, homeSourcesProvider;
import 'package:skystream/features/home/home.dart' show HomeScreen;

import '../../integration_test/perf/support/home_steps.dart';
import '../app/support/test_preferences.dart' show testPreferences;
import '../common/home/support/home_fakes.dart'
    show FakeHomeSources, alphaBase, homeSection;
import '../features/extensions/support/extension_page_fakes.dart'
    show FakeCatalog;
import '../features/home/support/home_screen_fakes.dart'
    show
        FixedContinueWatching,
        FixedHomeChoice,
        FixedHomeFeed,
        continueItem,
        homeScreenOverrides,
        rowsFeed;
import '../support/app_golden.dart' show pumpAppScreen;
import '../support/silent_cache_manager.dart' show SilentCacheManager;

/// What a GET of [url] answers: its status and content type, its body read
/// and dropped.
Future<({int status, ContentType? type})> _get(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    await response.drain<void>();
    return (status: response.statusCode, type: response.headers.contentType);
  } finally {
    client.close(force: true);
  }
}

/// The JSON a GET of [url] answers, which answers 200.
Future<Object?> _json(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    expect(response.statusCode, HttpStatus.ok, reason: url);
    return jsonDecode(
      utf8.decode(await consolidateHttpClientResponseBytes(response)),
    );
  } finally {
    client.close(force: true);
  }
}

/// Waits in real time, looking every 10 ms, until [done] holds: within 10 s.
Future<void> _until(bool Function() done, String what) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > const Duration(seconds: 10)) fail('never came: $what');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  // A wait that runs out names the texts on screen (pollUntil), so there is a
  // tree to read.
  TestWidgetsFlutterBinding.ensureInitialized().attachRootWidget(
    const SizedBox.shrink(),
  );

  setUp(() {
    // flutter_test answers every HttpClient's request with a 400 and opens no
    // connection, once its binding is up: the reads here reach the loopback
    // servers.
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
  });

  test('serve gives a home of sections × items with posters and banners from '
      'its servers, and plain origins holding its site', () async {
    final steps = await HomeSteps.serve(sections: 3, items: 2, backdrops: 4);
    var closed = false;
    addTearDown(() async {
      if (!closed) await steps.close();
    });

    // Its site, the origin of its home and its repository, and the only one
    // a catalog may reach over http.
    expect(steps.plainOrigins, hasLength(1));
    final site = 'http://${steps.plainOrigins.single}';
    final home = await _json('$site/api/home') as Map;
    final sections = home['sections'] as Map;
    expect(sections.keys, ['Section 1', 'Section 2', 'Section 3']);
    final entries = [
      for (final section in sections.values)
        ...(section as List).cast<Map<String, Object?>>(),
    ];
    expect(
      [for (final entry in entries) entry['title']],
      ['Home 1.1', 'Home 1.2', 'Home 2.1', 'Home 2.2', 'Home 3.1', 'Home 3.2'],
    );
    final repository = await _json('$site/synthetic/sky/plugins.json');
    expect(repository, hasLength(1), reason: 'its repository offers one');

    // Each title's poster and banner, from the poster server's base: the k-th
    // poster, and the k-th of its four backdrops, wrapping.
    final firstPoster = entries.first['poster']! as String;
    final art = firstPoster.substring(0, firstPoster.indexOf('/poster/'));
    expect(
      Uri.parse(art).authority,
      isNot(steps.plainOrigins.single),
      reason: 'the art has a server of its own',
    );
    final posters = [for (final entry in entries) entry['poster']! as String];
    final banners = [for (final entry in entries) entry['banner']! as String];
    expect(posters, [for (var k = 0; k < 6; k++) '$art/poster/$k.png']);
    expect(banners, [for (var k = 0; k < 6; k++) '$art/backdrop/${k % 4}.png']);

    // Each is that server's PNG. It serves 40 posters, which the home's
    // posters wrap at, and the backdrops serve gave it, and none past them.
    for (final url in {...posters, ...banners, '$art/poster/39.png'}) {
      final answer = await _get(url);
      expect(answer.status, HttpStatus.ok, reason: url);
      expect(answer.type?.mimeType, 'image/png', reason: url);
    }
    for (final url in ['$art/poster/40.png', '$art/backdrop/4.png']) {
      expect((await _get(url)).status, HttpStatus.notFound, reason: url);
    }

    // close stops both servers.
    await steps.close();
    closed = true;
    for (final origin in [site, art]) {
      final address = Uri.parse(origin);
      await expectLater(
        Socket.connect(address.host, address.port),
        throwsA(isA<SocketException>()),
        reason: '$origin stopped',
      );
    }
  });

  test('homeRequests counts the requests its site received for its home, by '
      'path, and no other', () async {
    final steps = await HomeSteps.serve(sections: 1, items: 1, backdrops: 1);
    addTearDown(steps.close);
    final site = 'http://${steps.plainOrigins.single}';
    expect(steps.homeRequests, 0, reason: 'none before its first');

    await _json('$site/api/home');
    await _json('$site/synthetic/sky/plugins.json');
    expect(steps.homeRequests, 1, reason: 'its repository is not its home');

    // The path alone counts: a query is no part of it.
    await _json('$site/api/home?again=1');
    expect(steps.homeRequests, 2);
  });

  // Ruling 3E-64(b) (the final review's I2): a history row an earlier run
  // left on the install would put Continue watching above Home's first
  // provider row, which Home's suites measure as row 1; each checks first.
  test('expectContinueWatchingEmpty passes with no rows and with a history '
      'read that failed, and otherwise fails naming each row by its title, '
      'and their count, never an address; with no answer, it fails at its '
      'bound naming what it waited for', () async {
    const within = Duration(milliseconds: 300);
    ProviderContainer holding(FixedContinueWatching rows) {
      final container = ProviderContainer(
        overrides: [continueWatchingProvider.overrideWith(() => rows)],
      );
      addTearDown(container.dispose);
      return container;
    }

    await expectContinueWatchingEmpty(
      holding(FixedContinueWatching(const [])),
      within: within,
    );
    await expectContinueWatchingEmpty(
      holding(FixedContinueWatching.failing(StateError('unreadable'))),
      within: within,
    );
    Future<String?> failureOf(FixedContinueWatching rows) async {
      try {
        await expectContinueWatchingEmpty(holding(rows), within: within);
      } on TestFailure catch (failure) {
        return failure.message;
      }
      return null;
    }

    expect(
      await failureOf(
        FixedContinueWatching([
          continueItem(at: 2, title: 'Home 1.1'),
          continueItem(title: 'Synthetic TMDB Film'),
        ]),
      ),
      allOf(
        contains('2 rows'),
        contains('"Home 1.1", "Synthetic TMDB Film"'),
        contains('Ruling 3E-64(b)'),
        isNot(contains('home.test')),
      ),
      reason: 'the rows, named by their titles, never their addresses',
    );
    expect(
      await failureOf(FixedContinueWatching([continueItem()])),
      contains('1 row on this install'),
    );
    expect(
      await failureOf(FixedContinueWatching.none()),
      allOf(startsWith('Timed out'), contains("Continue watching's rows")),
      reason: 'a history that never answers is waited for within the bound',
    );
  });

  test('each wait is bounded and names what it waited for', () async {
    final steps = await HomeSteps.serve(sections: 2, items: 2, backdrops: 1);
    addTearDown(steps.close);
    final catalog = FakeCatalog(ExtensionSystem.skystream);
    // A view nothing listened to never ends, so its close isn't waited for.
    final views = StreamController<HomeProviders>();
    addTearDown(() => unawaited(views.close()));
    final sources = FakeHomeSources();
    final choice = FixedHomeChoice(const HomeUnchosen());
    final feed = FixedHomeFeed(const HomeFeedIdle());
    final container = ProviderContainer(
      overrides: [
        extensionCatalogsProvider.overrideWithValue([catalog]),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        homeProvidersProvider.overrideWith((ref) => views.stream),
        homeSourcesProvider.overrideWithValue(sources),
        homeChoiceProvider.overrideWith(() => choice),
        homeFeedProvider.overrideWith(() => feed),
      ],
    );
    addTearDown(container.dispose);
    const within = Duration(milliseconds: 300);

    // Expects [wait] to fail at its bound, well inside 5 s, with a message
    // that says it timed out and matches each of [named].
    Future<void> timesOut(
      Future<Object?> Function() wait,
      List<Matcher> named,
    ) async {
      Object? failure;
      try {
        await wait().timeout(const Duration(seconds: 5));
      } on TestFailure catch (error) {
        failure = error;
      } on TimeoutException {
        fail('it waited on past 5 s: no bound held it');
      }
      expect(
        failure,
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          allOf([startsWith('Timed out'), ...named]),
        ),
        reason: 'it gave up at its bound, saying what it waited for',
      );
    }

    // The install: the repository's add, then the package's install, each a
    // catalog call bounded on its own.
    catalog.onAdd = (_, _) => Completer<CatalogRepositoryView>().future;
    await timesOut(() => steps.install(container, within: within), [
      contains("HomeSteps' repository to be added"),
    ]);
    expect(catalog.added.single.scope.isCancelled, isTrue);
    catalog.onAdd = null;
    catalog.onInstall = (_, _) => Completer<void>().future;
    await timesOut(() => steps.install(container, within: within), [
      contains('dev.skystream.test.synthetic00 to install'),
    ]);
    expect(catalog.installs.last.scope.isCancelled, isTrue);
    catalog.onInstall = null;
    await steps.install(container, within: within);
    final plugin = catalog.installs.last.plugin;
    expect(plugin.key, 'skystream:dev.skystream.test.synthetic00');
    expect(
      catalog.installs.last.repositoryUrl,
      catalog.added.last.address,
      reason: 'from the repository it added',
    );

    // The package's ready entry in the Home-providers view, which warm and
    // choose wait for: listed, but pending.
    HomeProvider entry(SearchableState state) => HomeProvider(
      id: plugin.key,
      plugin: plugin,
      name: 'Synthetic',
      registration: '1',
      state: state,
    );
    views.add(HomeProviders([entry(SearchableState.pending)]));
    final notReady = [
      contains("${plugin.key}'s ready entry in the Home-providers view"),
      contains('Its view: HomeProviders([HomeProvider(${plugin.key}, pending'),
    ];
    await timesOut(() => steps.warm(within: within), notReady);
    await timesOut(() => steps.choose(within: within), notReady);
    expect(choice.calls, isEmpty, reason: 'nothing chosen');
    expect(sources.calls, isEmpty, reason: 'nothing asked');

    // Then ready, a moment into the wait: warm asks Home's sources for the
    // package's home, which never comes, and cancels its call at the bound.
    Timer(
      const Duration(milliseconds: 100),
      () => views.add(HomeProviders([entry(SearchableState.ready)])),
    );
    await timesOut(() => steps.warm(within: within), [
      contains("a home of ${plugin.key} from Home's sources"),
    ]);
    expect(sources.calls.single.provider, entry(SearchableState.ready));
    expect(
      (sources.calls.single.cancelled, sources.calls.single.scope.isCancelled),
      (true, true),
      reason: 'the call is let go at the bound, and its scope cancelled',
    );

    // A home that comes and ends ends warm.
    final warmed = steps.warm(within: within);
    await _until(() => sources.calls.length == 2, "warm's second call");
    sources
      ..answer(
        HomeAnswer(0, [
          homeSection(
            'Section 1',
            2,
            of: entry(SearchableState.ready),
            live: true,
          ),
        ]),
      )
      ..close();
    await warmed;

    // choose, met: the ready entry, chosen.
    expect(await steps.choose(within: within), entry(SearchableState.ready));
    expect(choice.calls, ['choose ${plugin.key}']);

    // The feed loaded with every section: loading, then loaded with one of
    // the two, never enough; then both, live.
    HomeFeedShown shown(HomeFeedPhase phase, int count) => HomeFeedShown(
      providerId: plugin.key,
      name: 'Synthetic',
      provider: entry(SearchableState.ready),
      sections: [
        for (var s = 1; s <= count; s++)
          homeSection(
            'Section $s',
            2,
            of: entry(SearchableState.ready),
            live: true,
          ),
      ],
      phase: phase,
    );
    // Built first, as the app's Home builds it, so the test can set it.
    expect(container.read(homeFeedProvider), const HomeFeedIdle());
    feed.emit(shown(HomeFeedPhase.loading, 2));
    final notLoaded = [
      contains("Home's feed loaded with its 2 sections"),
      contains('Its feed: HomeFeedShown('),
    ];
    await timesOut(() => steps.untilLoaded(within: within), notLoaded);
    feed.emit(shown(HomeFeedPhase.loaded, 1));
    await timesOut(() => steps.untilLoaded(within: within), notLoaded);
    Timer(
      const Duration(milliseconds: 100),
      () => feed.emit(shown(HomeFeedPhase.loaded, 2)),
    );
    expect(
      await steps.untilLoaded(within: within),
      shown(HomeFeedPhase.loaded, 2),
    );
  });

  // Ruling 3E-57 (M3): remove never throws, by design, so a fault in it would
  // leave the next suite chosen unseen on a device. Here it runs over the
  // app's own stores and preferences, after an install whose catalog stored
  // the repository under an address of its own, with an uninstall that fails.
  test('remove takes back the plugin and both repository addresses, clears '
      "Home's stored choice, and never throws", () async {
    final steps = await HomeSteps.serve(sections: 1, items: 1, backdrops: 1);
    addTearDown(steps.close);
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final prefs = await testPreferences();
    final catalog = FakeCatalog(ExtensionSystem.skystream)
      ..onAdd = (address, scope) async => CatalogRepositoryView(
        url: '$address#stored',
        kind: ExtensionRepository.repositoryKind,
        position: 0,
        enabled: true,
      );
    final container = ProviderContainer(
      overrides: [
        extensionCatalogsProvider.overrideWithValue([catalog]),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        appDatabaseProvider.overrideWith((ref) => db),
        preferencesProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(container.dispose);
    await steps.install(container);
    final plugin = catalog.installs.single.plugin;
    final served = catalog.added.single.address;
    final stored = '$served#stored';
    expect(catalog.installs.single.repositoryUrl, stored);
    // What an install and a choice leave on a device, which the fake catalog
    // writes none of: the repository's rows, the plugin's installed row and
    // a failure row, and the stored choice.
    final repositories = container.read(extensionRepositoryStoreProvider);
    final plugins = container.read(extensionPluginStoreProvider);
    final failures = container.read(extensionFailureStoreProvider);
    for (final url in [served, stored]) {
      await repositories.upsert(
        ExtensionRepository(
          system: ExtensionSystem.skystream,
          url: url,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.utc(2026, 12, 1),
        ),
      );
    }
    await plugins.setInstalled(plugin, version: '1', repositoryUrl: stored);
    await failures.record(plugin, ExtensionFailureKinds.load, 'no load');
    await prefs.set(PrefKeys.activeProviderId, plugin.key);
    await prefs.set(PrefKeys.activeProviderName, 'Synthetic');
    catalog.onUninstall = (_) async => throw StateError('the store is gone');
    final lines = <String>[];

    await runZoned(
      steps.remove,
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => lines.add(line),
      ),
    );

    expect(catalog.uninstalled, [plugin], reason: 'uninstalled first');
    expect(
      await repositories.list(ExtensionSystem.skystream),
      isEmpty,
      reason: 'both repository addresses taken back',
    );
    expect(await plugins.list(ExtensionSystem.skystream), isEmpty);
    expect(await failures.list(), isEmpty);
    expect(catalog.removed, isEmpty, reason: 'no removeRepository');
    expect(prefs.peek(PrefKeys.activeProviderId), isNull);
    expect(prefs.peek(PrefKeys.activeProviderName), isNull);
    expect(lines, [
      'PERF_HOME could not take its package back: Bad state: the store is '
          'gone',
    ], reason: 'the failure is a line, never a throw');
  });

  // Ruling 3E-57(c): the suites' first focus comes right after the wait for
  // the feed's landing, and Home's rows mount in the frame after it, so
  // focusOnHome waits, bounded, for its stop. Home's screen is the real one.
  testWidgets('focusOnHome waits for a stop that mounts a frame later and '
      'focuses it, and fails naming a stop that never mounts', (tester) async {
    await pumpAppScreen(
      tester,
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: const HomeScreen(),
      ),
      overrides: homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: rowsFeed(sections: 0, phase: HomeFeedPhase.loading),
        continueWatching: const [],
      ),
    );
    await tester.pump();
    final feed = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    ).read(homeFeedProvider.notifier) as FixedHomeFeed;
    expect(stopNode('home-row.0.0'), isNull, reason: 'Home is loading');
    var focused = false;
    final focusing = focusOnHome(
      tester,
      'home-row.0.0',
    ).then((_) => focused = true);
    // It looks while the rows aren't there, and takes nothing.
    await tester.pump(const Duration(milliseconds: 100));
    expect(focused, isFalse, reason: 'no row yet');
    // The rows land, and mount in the frame after: its next look takes.
    feed.emit(rowsFeed());
    for (var i = 0; i < 10 && !focused; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await focusing;
    expectFocus('home-row.0.0');

    // A stop that never mounts fails at the bound, naming it. The bound is
    // the wall clock's, so real time passes between the looks.
    Object? failure;
    final never = focusOnHome(
      tester,
      'home-row.7.0',
      within: const Duration(milliseconds: 200),
    ).then<void>((_) {}, onError: (Object error) => failure = error);
    final clock = Stopwatch()..start();
    while (failure == null && clock.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await never;
    expect(
      failure,
      isA<TestFailure>().having(
        (failure) => failure.message,
        'message',
        startsWith(
          'Timed out waiting for home-row.7.0 to be mounted on Home and take '
          'focus',
        ),
      ),
    );
  });
}
