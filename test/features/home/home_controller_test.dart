// Plan 3E (Task 3E-2b; Rulings 3E-5 and 3E-7, with Ruling 3E-29's S1; M2,
// M5, M6 and N8; 3D's rules for Home, OV3 §6 plan 3D "For 3E"): Home's
// controller. It listens to the choice, the view, the feed and Continue
// watching, never watching them, and makes Home's view state of what it
// heard; a page covering Home pauses it, and nothing reads the feed while
// Home is hidden; its actions read their providers at the call, each a
// person's press on a shown Home.
//
// - Most cases run over homeScreenOverrides: the feed, the choice and
//   Continue watching held at what the case gives, the view at a value, and
//   a FakeNavigator. A case of the view's changes gives it through a stream.
// - The hidden Home, the drop and the return run over 3D's homeContainer with
//   the real feed: FakeHomeSources, the real snapshot store over a database
//   in memory, a view the case gives, the app's own memory-pressure bus. Home
//   shows while a Consumer under UncontrolledProviderScope watches the
//   controller, under a TickerMode that is off while a page covers Home, as
//   Flutter builds a route an opaque one covers. A ProviderObserver sees the
//   feed's builds, and a weak listener the controller's states, neither
//   building nor reading anything.
// - The return after a drop, and a failed history read, run over the real
//   Continue watching too: the history store over that database, or one
//   whose read fails, and a searchable view the case gives.
// - The feed's return decides a microtask on, so a case lets microtasks run
//   after bringing Home back; the binding fails a case that leaves a timer.
//
// Plan 3H (Task 3H-5; Rulings 3H-10 and 3H-12; M17 and M24): the controller
// listens to the synced feed as to its other four, its listen the feed's only
// one, so a page covering Home, or Home gone, leaves the feed no active
// listener; it reads Home's synced-row hint as each view is made, and notes
// it as the row settles; removeSynced is the feed's remove. The feed and the
// hint are held at what a case gives (FixedSyncedProgress,
// FixedSyncedRowHint); the hint itself is real once, to show it never reads
// the feed. The first case's container, which gives no preferences, holds
// the hint as homeScreenOverrides does (M24).
//
// Every package, provider, title and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show SizedBox, TickerMode, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionSystem,
        AppDestination,
        ForYouGrid,
        MemoryPressureLevel,
        ProviderSectionGrid,
        SafeStartDecision,
        SettingsPage,
        StremioTitle,
        TmdbKind,
        TmdbTitle,
        kTmdbItemSource;
import 'package:sky_data/sky_data.dart' show HistoryEntry, HistoryStore;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/browse/provider_section_seeds.dart';
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, historyStoreProvider, preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, SearchableState, searchableProvidersProvider;
import 'package:skystream/common/for_you/for_you.dart' show forYouProvider;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart' show HomeAnswer;
import 'package:skystream/common/home/home_starter.dart' show homeStartProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/device_network.dart'
    show deviceNetworkProvider;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedDropped,
        SyncedFailed,
        SyncedNotKnown,
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        SyncedWaiting,
        syncedProgressFeedProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_synced_hint.dart'
    show homeSyncedRowHintProvider;
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:talker/talker.dart' as tk show LogLevel;

import '../../app/support/test_preferences.dart';
import '../../common/for_you/support/for_you_fakes.dart' show suggestion;
import '../../common/home/support/feed_helpers.dart';
import '../../common/home/support/home_fakes.dart';
import '../../support/test_logging.dart';
import '../developer/support/fakes.dart';
import '../title/support/network_fakes.dart';
import 'support/home_screen_fakes.dart';

/// A view listing `Alpha`, ready.
const _view = AsyncData(HomeProviders([alphaBase]));

/// `Alpha` chosen.
final _chosen = HomeChosen(alphaBase.id);

/// The name the pill gives `Alpha` while the feed holds no name for it.
final _idName = homeProviderNameOf(alphaBase.id);

/// Each build, change and dispose of Home's feed and controller, as a
/// ProviderObserver sees them: a provider's first build (`build`), a change
/// of its value, a rebuild's included (`update`), and its disposers run, a
/// rebuild's first (`dispose`).
final class _Seen extends ProviderObserver {
  final events = <({String provider, String kind, Object? value})>[];

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) =>
      _note(context, 'build', value);

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) => _note(context, 'update', newValue);

  @override
  void didDisposeProvider(ProviderObserverContext context) =>
      _note(context, 'dispose', null);

  void _note(ProviderObserverContext context, String kind, Object? value) {
    final name = context.provider.name;
    if (name == 'homeFeedProvider' || name == 'homeControllerProvider') {
      events.add((provider: name!, kind: kind, value: value));
    }
  }

  /// The kinds of [provider]'s events after the first [from] of them all.
  List<String> kindsOf(String provider, {int from = 0}) => [
    for (final event in events.skip(from))
      if (event.provider == provider) event.kind,
  ];
}

/// A container of [overrides], disposed at the case's end.
ProviderContainer _container(List<Override> overrides) {
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  return container;
}

/// Each state of the controller in [container], heard through a weak
/// listener, which neither builds it nor keeps it, nor reads anything.
List<HomeViewState> _statesOf(ProviderContainer container) {
  final states = <HomeViewState>[];
  container.listen<HomeViewState>(
    homeControllerProvider,
    (_, next) => states.add(next),
    weak: true,
  );
  return states;
}

/// Home's screen as 3E draws it, in [container]'s scope: a Consumer that
/// watches the controller, under a TickerMode that is off while a page has
/// [covered] it, as Flutter builds a route an opaque one covers.
Widget _home(ProviderContainer container, {bool covered = false}) =>
    UncontrolledProviderScope(
      container: container,
      child: TickerMode(
        enabled: !covered,
        child: Consumer(
          builder: (_, ref, _) {
            ref.watch(homeControllerProvider);
            return const SizedBox();
          },
        ),
      ),
    );

/// Tells the app's memory-pressure bus a critical warning, as the platform
/// does, with talker's line for it kept off the console.
void _warn(ProviderContainer container) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    container
        .read(memoryPressureBusProvider)
        .emit(MemoryPressureLevel.critical);
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

/// The feed held for a case ([FixedHomeFeed]).
FixedHomeFeed _feed(ProviderContainer container) =>
    container.read(homeFeedProvider.notifier) as FixedHomeFeed;

/// The choice held for a case ([FixedHomeChoice]).
FixedHomeChoice _choice(ProviderContainer container) =>
    container.read(homeChoiceProvider.notifier) as FixedHomeChoice;

/// Continue watching held for a case ([FixedContinueWatching]).
FixedContinueWatching _continueWatching(ProviderContainer container) =>
    container.read(continueWatchingProvider.notifier) as FixedContinueWatching;

/// The synced feed held for a case ([FixedSyncedProgress]). A case reads it
/// while Home's listen is active: a read while the feed has no active
/// listener is a listen of its own, which the feed's `life` would note.
FixedSyncedProgress _synced(ProviderContainer container) =>
    container.read(syncedProgressFeedProvider.notifier) as FixedSyncedProgress;

/// Home's synced-row hint held for a case ([FixedSyncedRowHint]).
FixedSyncedRowHint _hint(ProviderContainer container) =>
    container.read(homeSyncedRowHintProvider.notifier) as FixedSyncedRowHint;

/// When the synced lists of plan 3H's cases landed.
final _fetched = DateTime.utc(2026, 11, 26, 10, 30);

/// A synced list of [items] that landed.
SyncedShown _listed(List<SyncedItem> items) =>
    SyncedShown(items: items, fetchedAt: _fetched);

/// A row of Continue watching for the TMDB film [id], keyed
/// `tmdb:movie:<id>` as the player writes it: the synced item of that film
/// is left out of the synced row beside it.
ContinueWatchingItem _watchedFilm(int id) {
  final row = HistoryEntry(
    titleUrl: 'tmdb:movie:$id',
    title: 'Watched $id',
    posterUrl: 'https://img.home.test/watched/$id.jpg',
    contentType: 'movie',
    provider: 'Unknown',
    source: kTmdbItemSource,
    tmdbId: id,
    positionMs: 600000,
    durationMs: 3600000,
    updatedAtMs: DateTime(2026, 11, 26, 10).millisecondsSinceEpoch,
  );
  return ContinueWatchingItem(
    row,
    TmdbTitle(TmdbKind.movie, id, name: row.title),
  );
}

/// A failed history read, as the history store's stream gives one. Its
/// message holds an address, which no log line may carry.
final class _ReadFailed implements Exception {
  @override
  String toString() => 'read failed at https://db.home.test/history?key=k1';
}

/// A history store whose reads of the newest rows fail with [_ReadFailed].
final class _FailingHistory extends HistoryStore {
  _FailingHistory(super.db);

  @override
  Stream<List<HistoryEntry>> watchRecent({int limit = 20}) =>
      Stream.error(_ReadFailed());
}

/// The rows of [feed] as the controller's first view of them makes them.
HomeRowsBody _rowsOf(HomeFeedShown feed) => HomeRowsBody(
  providerId: feed.providerId,
  name: feed.name,
  hero: homeHeroOf(feed.sections, fetchedAt: feed.fetchedAt)!,
  rails: [
    for (final section in feed.sections)
      HomeRail(
        key: section.key,
        items: section.items,
        live: section.live,
        generation: 0,
      ),
  ],
);

void main() {
  testWidgets('the state follows the choice, the view, the feed and Continue '
      'watching, and the controller is built once', (tester) async {
    final views = StreamController<HomeProviders>();
    addTearDown(views.close);
    final seen = _Seen();
    final container = ProviderContainer(
      overrides: [
        homeChoiceProvider.overrideWith(
          () => FixedHomeChoice(const HomeUnchosen()),
        ),
        homeProvidersProvider.overrideWith((ref) => views.stream),
        homeFeedProvider.overrideWith(
          () => FixedHomeFeed(const HomeFeedIdle()),
        ),
        continueWatchingProvider.overrideWith(FixedContinueWatching.none),
        forYouProvider.overrideWith(() => FixedForYou(const [])),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
        // A launch as usual, as start-up settles it (Ruling 3E-36).
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        // Home's synced-row hint at false, as homeScreenOverrides holds it:
        // the real one reads the preferences, which this container doesn't
        // give (plan 3H, M24). The synced feed, left real, is signed out, the
        // test run having no client id.
        homeSyncedRowHintProvider.overrideWith(() => FixedSyncedRowHint(false)),
      ],
      observers: [seen],
    );
    addTearDown(container.dispose);
    final states = <HomeViewState>[];
    container.listen<HomeViewState>(
      homeControllerProvider,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
    expect(states, [const HomeViewState(body: HomeLoadingBody())]);

    // The view lists a provider: not first run, so the choose pill.
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(
      states.last,
      const HomeViewState(body: HomeLoadingBody(), pill: HomePillChoose()),
    );
    // Continue watching has its rows: select.
    _continueWatching(container).give(const []);
    await settle(tester);
    expect(
      states.last,
      const HomeViewState(body: HomeSelectBody(), pill: HomePillChoose()),
    );
    // The choice: the feed hasn't followed it yet, so loading, named.
    await _choice(container).choose(alphaBase);
    await settle(tester);
    expect(
      states.last,
      HomeViewState(
        body: const HomeLoadingBody(),
        pill: HomePillNamed(_idName),
      ),
    );
    // The feed: its rows.
    final rows = rowsFeed();
    _feed(container).emit(rows);
    await settle(tester);
    expect(
      states.last,
      HomeViewState(body: _rowsOf(rows), pill: const HomePillNamed('Alpha')),
    );
    // Continue watching's rows beside them.
    final watched = [continueItem(at: 2), continueItem(at: 1)];
    _continueWatching(container).give(watched);
    await settle(tester);
    expect(
      states.last,
      HomeViewState(
        body: _rowsOf(rows),
        pill: const HomePillNamed('Alpha'),
        continueWatching: watched,
      ),
    );
    // One build, its listeners keeping it current: a rebuild runs the
    // disposers first, and none ran.
    final kinds = seen.kindsOf('homeControllerProvider');
    expect(kinds.where((kind) => kind == 'build'), hasLength(1));
    expect(kinds, isNot(contains('dispose')));
    expect(
      kinds.where((kind) => kind == 'update'),
      hasLength(states.length - 1),
    );
  });

  testWidgets(
    'Home asks for a provider only once its starter has found none to '
    'choose (plan 7B, Task 1)',
    (tester) async {
      final container = _container(
        homeScreenOverrides(view: _view, continueWatching: const []),
      );
      container.listen(homeControllerProvider, (_, _) {});
      final starter = container.read(homeStartProvider.notifier);
      Future<HomeBody> body() async {
        await settle(tester);
        return container.read(homeControllerProvider).body;
      }

      starter.begin();
      expect(await body(), const HomeLoadingBody());
      starter.passOver(_view.requireValue);
      expect(await body(), const HomeSelectBody());
      starter.begin();
      expect(await body(), const HomeLoadingBody());
      starter.end();
      expect(await body(), const HomeSelectBody());
    },
  );

  feedTest('a page covering Home pauses the controller, and nothing reads the '
      'feed while it is hidden: a drop then reads as loading, and the feed is '
      'built again only once Home shows', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final seen = _Seen();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      sources: sources,
      providers: views.stream,
      overrides: [
        continueWatchingProvider.overrideWith(
          () => FixedContinueWatching(const []),
        ),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
      ],
      observers: [seen],
    );
    final states = _statesOf(container);
    try {
      await tester.pumpWidget(_home(container));
      views.add(const HomeProviders([alphaBase]));
      await settle(tester);
      // SkyStream's home lands whole, and its end saves the snapshot.
      final a = liveSection('A', alphaBase, 3);
      final b = liveSection('B', alphaBase, 3);
      sources.answer(HomeAnswer(0, [a, b]));
      sources.close();
      await settle(tester);
      expect(
        states.last,
        HomeViewState(
          body: _rowsOf(_shown([a, b], fetchedAt: _fetchedAt(container))),
          pill: const HomePillNamed('Alpha'),
        ),
      );

      // A page covers Home, its transition complete: the Consumer's watch is
      // paused, so the controller is, and its listen to the feed inactive.
      await tester.pumpWidget(_home(container, covered: true));
      await settle(tester);
      final before = seen.events.length;
      final heard = states.length;
      // The warning drops the feed: the controller hears it at once and reads
      // it as not known yet, never as no choice.
      _warn(container);
      await settle(tester);
      expect(states.sublist(heard), [
        HomeViewState(
          body: const HomeLoadingBody(),
          pill: HomePillNamed(_idName),
        ),
      ]);
      // The feed's drop, its state and its disposers, and no build: nothing
      // read it.
      expect(seen.kindsOf('homeFeedProvider', from: before), [
        'update',
        'dispose',
      ]);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settle(tester);
      expect(seen.kindsOf('homeFeedProvider', from: before), [
        'update',
        'dispose',
      ], reason: 'nothing builds the hidden feed');
      expect(seen.kindsOf('homeControllerProvider', from: before), [
        'update',
      ], reason: 'the controller is kept, and not built again');

      // The page popped: the frame turns Home's tickers on, and the feed is
      // built again, restoring.
      final shown = seen.events.length;
      final back = states.length;
      await tester.pumpWidget(_home(container));
      final built = [
        for (final event in seen.events.skip(shown))
          if (event.provider == 'homeFeedProvider' && event.kind == 'update')
            event.value,
      ];
      expect(built.first, isA<HomeFeedShown>());
      expect((built.first! as HomeFeedShown).phase, HomeFeedPhase.restoring);
      // Then the snapshot, its sections not live, while the load asks again.
      await settle(tester);
      expect(sources.calls, hasLength(2));
      final stored = [
        storedSection('A', alphaBase, 3),
        storedSection('B', alphaBase, 3),
      ];
      expect(
        states.last.body,
        isA<HomeRowsBody>()
            .having(
              (rows) => [for (final rail in rows.rails) rail.items],
              'items',
              [for (final section in stored) section.items],
            )
            .having(
              (rows) => [for (final rail in rows.rails) rail.live],
              'live',
              [false, false],
            )
            // Each index now holds its section from the snapshot, no longer
            // live: moved on from the rails shown before the drop.
            .having(
              (rows) => [for (final rail in rows.rails) rail.generation],
              'generations',
              [1, 1],
            ),
      );
      expect(states.sublist(back).first.body, const HomeLoadingBody());
      // Then live.
      sources.answer(HomeAnswer(0, [a, b]));
      sources.close();
      await settle(tester);
      expect(
        states.last,
        HomeViewState(
          body: HomeRowsBody(
            providerId: alphaBase.id,
            name: 'Alpha',
            hero: homeHeroOf([a, b], fetchedAt: _fetchedAt(container))!,
            rails: [
              HomeRail(key: 'A', items: a.items, live: true, generation: 2),
              HomeRail(key: 'B', items: b.items, live: true, generation: 2),
            ],
          ),
          pill: const HomePillNamed('Alpha'),
        ),
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  feedTest("a covered Home's controller reads a drop as loading, never as "
      'first run or select', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      sources: sources,
      providers: views.stream,
      overrides: [
        continueWatchingProvider.overrideWith(
          () => FixedContinueWatching([continueItem()]),
        ),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
      ],
    );
    final states = _statesOf(container);
    try {
      await tester.pumpWidget(_home(container));
      views.add(const HomeProviders([alphaBase]));
      await settle(tester);
      sources.answer(HomeAnswer(0, [liveSection('A', alphaBase)]));
      sources.close();
      await settle(tester);
      expect(states.last.body, isA<HomeRowsBody>());
      await tester.pumpWidget(_home(container, covered: true));
      await settle(tester);
      final heard = states.length;
      _warn(container);
      await settle(tester);
      // Loading, the pill naming the choice, Continue watching's rows waiting
      // with the rest; and the choice untouched.
      expect(states.sublist(heard), [
        HomeViewState(
          body: const HomeLoadingBody(),
          pill: HomePillNamed(_idName),
        ),
      ]);
      expect(container.read(homeChoiceProvider), _chosen);
      for (final state in states.sublist(heard)) {
        expect(
          state.body,
          isNot(
            anyOf(
              isA<HomeFirstRunBody>(),
              isA<HomeSelectBody>(),
              isA<HomeNothingBody>(),
            ),
          ),
        );
        expect(state.pill, isNot(isA<HomePillChoose>()));
      }
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  feedTest('the return after a drop shows loading until Continue watching has '
      'its rows again, so its rail never lands above shown rows', (
    tester,
  ) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final searchables = StreamController<SearchableProviders>();
    addTearDown(() => unawaited(searchables.close()));
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      sources: sources,
      providers: views.stream,
      overrides: [
        searchableProvidersProvider.overrideWith((ref) => searchables.stream),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
      ],
    );
    final history = container.read(historyStoreProvider);
    final older = continueItem(at: 1);
    final newer = continueItem(at: 2);
    await history.saveProgress(older.row);
    await history.saveProgress(newer.row);
    final states = _statesOf(container);
    try {
      await tester.pumpWidget(_home(container));
      views.add(const HomeProviders([alphaBase]));
      searchables.add(SearchableProviders([searchableEntryOf(alphaBase)]));
      await settle(tester);
      sources.answer(
        HomeAnswer(0, [
          liveSection('A', alphaBase),
          liveSection('B', alphaBase),
        ]),
      );
      sources.close();
      await settle(tester);
      expect(states.last.body, isA<HomeRowsBody>());
      expect(states.last.continueWatching, [newer, older]);

      // Covered, then the warning: the feed and Continue watching drop.
      await tester.pumpWidget(_home(container, covered: true));
      await settle(tester);
      _warn(container);
      await settle(tester);
      expect(states.last.body, const HomeLoadingBody());

      // Back: loading until Continue watching has its rows again, then the
      // snapshot's rows with them, never the rows without them first.
      final back = states.length;
      await tester.pumpWidget(_home(container));
      for (var turn = 0; turn < 5; turn++) {
        await settle(tester);
      }
      final after = states.sublist(back);
      final firstRows = after.indexWhere((state) => state.body is HomeRowsBody);
      expect(firstRows, isNonNegative, reason: '$after');
      expect([
        for (final state in after.take(firstRows)) state.body,
      ], everyElement(const HomeLoadingBody()));
      expect(after[firstRows].continueWatching, [newer, older]);
      for (final state in after.skip(firstRows)) {
        expect(state.continueWatching, [newer, older], reason: '$state');
      }
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  testLogging('a failed history read is logged once by its type, with no '
      'address, and Home goes on without Continue watching', (tester) async {
    final searchables = StreamController<SearchableProviders>();
    addTearDown(() => unawaited(searchables.close()));
    final rows = rowsFeed();
    final container = homeContainer(
      preferences: await testPreferences(),
      overrides: [
        homeChoiceProvider.overrideWith(() => FixedHomeChoice(_chosen)),
        homeProvidersProvider.overrideWithValue(_view),
        homeFeedProvider.overrideWith(() => FixedHomeFeed(rows)),
        searchableProvidersProvider.overrideWith((ref) => searchables.stream),
        historyStoreProvider.overrideWith(
          (ref) => _FailingHistory(ref.watch(appDatabaseProvider)),
        ),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
      ],
    );
    final states = <HomeViewState>[];
    container.listen<HomeViewState>(
      homeControllerProvider,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
    searchables.add(const SearchableProviders([]));
    final expected = HomeViewState(
      body: _rowsOf(rows),
      pill: const HomePillNamed('Alpha'),
    );
    await settle(tester);
    // Riverpod's default retry holds the failed read as loading, with its
    // error (S1): an error, then loading with that error. Home goes on
    // without the rail meanwhile, never holding its skeleton.
    final retrying = container.read(continueWatchingProvider);
    expect([retrying.isLoading, retrying.hasError], [true, true]);
    expect(states.last, expected);
    // Its ten tries take about 38 s, each failing; then the error alone.
    for (var second = 0; second < 40; second++) {
      await tester.pump(const Duration(seconds: 1));
      expect(states.last, expected, reason: '$second s');
    }
    await settle(tester);
    final failed = container.read(continueWatchingProvider);
    expect([failed.isLoading, failed.hasError], [false, true]);
    expect(states.last, expected);
    // After the first view, made before the history was read, none waited.
    expect([
      for (final state in states.skip(1)) state.body,
    ], everyElement(isA<HomeRowsBody>()));
    // Logged once in all those tries, by its type, with no address.
    final lines = [
      for (final line in loggedMessages(tk.LogLevel.warning))
        if (line.startsWith('Home')) line,
    ];
    expect(lines, hasLength(1));
    expect(lines.single, contains('_ReadFailed'));
    expectLogHoldsNone(['db.home.test', 'key=k1', '/history']);
  });

  testWidgets("retry calls the feed's retry", (tester) async {
    final container = _container(
      homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(phase: HomeFeedPhase.failed),
        continueWatching: const [],
      ),
    );
    container.listen(homeControllerProvider, (_, _) {});
    container.read(homeControllerProvider.notifier).retry();
    expect(_feed(container).calls, ['retry']);
  });

  testWidgets('pick chooses a ready provider, chooses None, or opens '
      "SkyStream's extension page for Manage extensions", (tester) async {
    final navigator = FakeNavigator();
    final pending = entryOf(alphaSub, state: SearchableState.pending);
    final container = _container(
      homeScreenOverrides(
        view: AsyncData(HomeProviders([alphaBase, pending])),
        continueWatching: const [],
        navigator: navigator,
      ),
    );
    final states = <HomeViewState>[];
    container.listen<HomeViewState>(
      homeControllerProvider,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
    final controller = container.read(homeControllerProvider.notifier);
    expect(states.last.body, const HomeSelectBody());

    await controller.pick(const PickedProvider(alphaBase));
    await settle(tester);
    expect(_choice(container).calls, ['choose ${alphaBase.id}']);
    expect(container.read(homeChoiceProvider), _chosen);
    expect(states.last.pill, HomePillNamed(_idName));
    // A pending entry: the picker offers none, and one passed chooses
    // nothing, never throwing at the person's press.
    await controller.pick(PickedProvider(pending));
    await settle(tester);
    expect(_choice(container).calls, ['choose ${alphaBase.id}']);
    expect(container.read(homeChoiceProvider), _chosen);
    // None.
    await controller.pick(const PickedNothing());
    await settle(tester);
    expect(_choice(container).calls, [
      'choose ${alphaBase.id}',
      'chooseNothing',
    ]);
    expect(container.read(homeChoiceProvider), const HomeShowsNothing());
    // Manage extensions: SkyStream's page.
    await controller.pick(const PickedManage());
    expect(navigator.pages, [SettingsPage.skystream]);
    expect(
      [navigator.targets, navigator.grids, navigator.tabs],
      [isEmpty, isEmpty, isEmpty],
    );
  });

  testWidgets('verify asks the host checks for the host, and answers what they '
      'answer', (tester) async {
    final checks = FakeHostChecks()
      ..verifyAnswer = (host) async => host == 'cleared.home.test';
    final container = _container([
      ...homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(
          phase: HomeFeedPhase.failed,
          failure: null,
          checkHost: 'cleared.home.test',
        ),
        continueWatching: const [],
      ),
      hostChecksProvider.overrideWithValue(checks),
    ]);
    container.listen(homeControllerProvider, (_, _) {});
    final controller = container.read(homeControllerProvider.notifier);
    expect(await controller.verify('cleared.home.test'), isTrue);
    expect(await controller.verify('blocked.home.test'), isFalse);
    expect(checks.verifyCalls, ['cleared.home.test', 'blocked.home.test']);
  });

  testWidgets("a check's page is shown only while the person is on Home", (
    tester,
  ) async {
    final checks = FakeHostChecks();
    final container = _container([
      ...homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(),
        continueWatching: const [],
      ),
      hostChecksProvider.overrideWithValue(checks),
    ]);
    final screen = container.listen(homeControllerProvider, (_, _) {});
    final controller = container.read(homeControllerProvider.notifier);
    unawaited(controller.verify('one.home.test'));
    final isWanted = checks.verifyWanted['one.home.test']!;
    expect(isWanted(), isTrue);
    screen.pause();
    expect(isWanted(), isFalse, reason: 'a page covers Home');
    screen.resume();
    expect(isWanted(), isTrue);
    screen.close();
    await tester.pump();
    expect(isWanted(), isFalse, reason: 'left');
  });

  testWidgets('open opens the title, with auto-play when asked', (
    tester,
  ) async {
    final navigator = FakeNavigator();
    final container = _container(
      homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(),
        continueWatching: const [],
        navigator: navigator,
      ),
    );
    container.listen(homeControllerProvider, (_, _) {});
    final controller = container.read(homeControllerProvider.notifier);
    const film = TmdbTitle(TmdbKind.movie, 603, name: 'A Film');
    const show = StremioTitle('series', 'tt0000001', name: 'A Show');
    const filmCard = TitleSeed(BrowseItem(title: 'A Film', target: film));
    const showCard = TitleSeed(BrowseItem(title: 'A Show', target: show));
    await controller.open(filmCard);
    await controller.open(showCard, autoPlay: true);
    expect(navigator.targets, [film, show]);
    expect(navigator.autoPlays, [false, true]);
    // What the last one's card showed waits for its page (contract 4).
    final seeds = container.read(titleSeedsProvider);
    expect([seeds.take(film), seeds.take(show)], [null, showCard]);
  });

  testWidgets('openSection seeds the rail\'s items under its target and opens '
      'ProviderSectionGrid(provider, section, name: section), a leading '
      'U+FEFF taken off both', (tester) async {
    final navigator = FakeNavigator();
    final marked = homeSection('﻿Popular', 40, of: alphaBase, live: true);
    final trending = homeSection('Trending', 12, of: alphaBase, live: true);
    final feed = _shown([trending, marked]);
    final container = _container(
      homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: feed,
        continueWatching: const [],
        navigator: navigator,
      ),
    );
    container.listen(homeControllerProvider, (_, _) {});
    final controller = container.read(homeControllerProvider.notifier);
    final rails =
        (container.read(homeControllerProvider).body as HomeRowsBody).rails;
    expect(rails[1].key, '﻿Popular');

    await controller.openSection(rails[1]);
    final target = ProviderSectionGrid(
      alphaBase.id,
      'Popular',
      name: 'Popular',
    );
    expect(navigator.grids, [target]);
    final seeds = container.read(providerSectionSeedsProvider);
    // The marked target holds none: the location drops the mark, so the
    // page's target and the seed's are both without it.
    expect(
      seeds.take(
        ProviderSectionGrid(alphaBase.id, '﻿Popular', name: '﻿Popular'),
      ),
      isNull,
    );
    // The rail's items, whole, taken once.
    expect(seeds.take(target), same(rails[1].items));
    expect(seeds.take(target), isNull, reason: 'taken once');

    // A key with no mark, as it is; and one seed at a time, the last.
    await controller.openSection(rails[1]);
    await controller.openSection(rails[0]);
    final plain = ProviderSectionGrid(
      alphaBase.id,
      'Trending',
      name: 'Trending',
    );
    expect(navigator.grids, [target, target, plain]);
    expect(seeds.take(target), isNull, reason: 'the last seed alone');
    expect(seeds.take(plain), same(rails[0].items));
    expect(seeds.shapeOf(plain), RowShape.posters);
  });

  // Plan 3I, decision 24.
  testWidgets(
    "openSection tells the grid its rail's shape and where its section "
    'goes on, which it has after the items were taken',
    (tester) async {
      final section = homeSection('Popular', 40, of: alphaBase, live: true);
      final container = _container(
        homeScreenOverrides(
          choice: _chosen,
          view: _view,
          feed: _shown([
            HomeSection(
              section.key,
              section.items,
              live: true,
              shape: RowShape.wide,
              paging: (request: 4, hasNext: true),
            ),
          ]),
          continueWatching: const [],
        ),
      );
      container.listen(homeControllerProvider, (_, _) {});
      final rail = (container.read(homeControllerProvider).body as HomeRowsBody)
          .rails
          .single;
      await container.read(homeControllerProvider.notifier).openSection(rail);
      final seeds = container.read(providerSectionSeedsProvider);
      final target = ProviderSectionGrid(
        alphaBase.id,
        'Popular',
        name: 'Popular',
      );
      expect(seeds.shapeOf(target), RowShape.wide);
      seeds.take(target);
      expect(seeds.shapeOf(target), RowShape.wide);
      expect(seeds.pagingOf(target), (request: 4, hasNext: true));
      expect(
        seeds.shapeOf(
          ProviderSectionGrid(alphaBase.id, 'Other', name: 'Other'),
        ),
        isNull,
      );
    },
  );

  testWidgets('removeFromHistory removes the row\'s title, and clearHistory '
      'clears the history', (tester) async {
    final first = continueItem(at: 1);
    final second = continueItem(at: 2);
    final container = homeContainer(
      preferences: await testPreferences(),
      overrides: homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(),
        continueWatching: [second, first],
      ),
    );
    final history = container.read(historyStoreProvider);
    await history.saveProgress(first.row);
    await history.saveProgress(second.row);
    container.listen(homeControllerProvider, (_, _) {});
    final controller = container.read(homeControllerProvider.notifier);

    await controller.removeFromHistory(first);
    expect(
      [for (final row in await history.recent()) row.titleUrl],
      [second.row.titleUrl],
    );
    await controller.clearHistory();
    expect(await history.recent(), isEmpty);
  });

  testWidgets('openSwitches goes to the page of the one system that Home could '
      "show and that has any off, else to Settings' list", (tester) async {
    for (final (offIn, page) in const [
      (
        {ExtensionSystem.cloudstream, ExtensionSystem.stremio},
        SettingsPage.cloudstream,
      ),
      ({ExtensionSystem.skystream}, SettingsPage.skystream),
      (
        {ExtensionSystem.skystream, ExtensionSystem.cloudstream},
        SettingsPage.extensions,
      ),
    ]) {
      final navigator = FakeNavigator();
      final container = _container([
        ...homeScreenOverrides(
          view: const AsyncData(HomeProviders([], allOff: true)),
          continueWatching: const [],
          navigator: navigator,
        ),
        searchableProvidersProvider.overrideWithValue(
          AsyncData(SearchableProviders(const [], offIn: offIn)),
        ),
      ]);
      container.listen(homeControllerProvider, (_, _) {});
      container.read(homeControllerProvider.notifier).openSwitches();
      expect(navigator.pages, [page], reason: '$offIn');
    }
  });

  testWidgets('openExtensions, addRepository and exploreTitles go to the '
      "extensions page, SkyStream's page and Explore", (tester) async {
    final navigator = FakeNavigator();
    final container = _container(
      homeScreenOverrides(
        view: const AsyncData(HomeProviders([])),
        continueWatching: const [],
        navigator: navigator,
      ),
    );
    container.listen(homeControllerProvider, (_, _) {});
    final controller = container.read(homeControllerProvider.notifier);
    controller.openExtensions();
    expect(navigator.pages, [SettingsPage.extensions]);
    controller.addRepository();
    expect(navigator.pages, [
      SettingsPage.extensions,
      SettingsPage.addRepository,
    ]);
    controller.exploreTitles();
    expect(navigator.tabs, [AppDestination.explore]);
    expect([navigator.targets, navigator.grids], [isEmpty, isEmpty]);
  });

  feedTest("Home brought back runs the feed's return a microtask on, and "
      'leaves no timer', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
      overrides: [
        continueWatchingProvider.overrideWith(
          () => FixedContinueWatching(const []),
        ),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
      ],
    );
    final states = _statesOf(container);
    try {
      await tester.pumpWidget(_home(container));
      views.add(const HomeProviders([homeCs]));
      await settle(tester);
      final load = sources.calls.single;
      final a = liveSection('A', homeCs);
      sources.answer(HomeAnswer(0, [a]));
      await settle(tester);
      expect(states.last.body, isA<HomeRowsBody>());

      // Covered: the controller is paused, and the feed's fetch cut.
      await tester.pumpWidget(_home(container, covered: true));
      expect(load.cancelled, isTrue);
      await settle(tester);
      expect(sources.calls, hasLength(1));

      // Back, with no time passing: the frame turns Home's tickers on and
      // asks nothing yet; the microtasks after it run the feed's return, and
      // the cut load resumes where it stopped.
      int? askedInFrame;
      tester.binding.addPostFrameCallback(
        (_) => askedInFrame = sources.calls.length,
      );
      await tester.pumpWidget(_home(container));
      expect(askedInFrame, 1, reason: 'nothing asked inside the frame');
      expect(sources.calls, hasLength(2));
      expect(sources.calls.last.from, 1);
      expect(sources.calls.last.taken, {'A'});
      await settle(tester);
      expect(
        states.last.body,
        isA<HomeRowsBody>().having(
          (rows) => rows.status,
          'status',
          const HomeStatus(HomeStatusKind.loading),
        ),
      );
      sources.answer(HomeAnswer(1, [liveSection('B', homeCs)]));
      sources.close();
      await settle(tester);
      expect(
        states.last.body,
        isA<HomeRowsBody>()
            .having((rows) => rows.rails, 'rails', hasLength(2))
            .having((rows) => rows.status, 'status', isNull),
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Task 3E-2b's review fixes (Ruling 3E-36).

  test('a change heard, then the controller disposed before the microtask '
      'that lands it, lands nothing and throws nothing (M1)', () async {
    final container = ProviderContainer(
      overrides: homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(phase: HomeFeedPhase.loading),
        continueWatching: const [],
      ),
    );
    final states = <HomeViewState>[];
    container.listen<HomeViewState>(
      homeControllerProvider,
      (_, next) => states.add(next),
    );
    _feed(container).emit(rowsFeed());
    // Gone in the same turn, before the microtask runs, as Riverpod's own
    // auto-dispose can be: an error there would reach no caller.
    container.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(states, isEmpty);
  });

  test("a rail's generation never repeats at its index: an index dropped and "
      'back within one frame takes one it never had, so its rail builds its '
      'cards again (M2)', () async {
    final first = [
      for (var i = 0; i < 5; i++)
        homeSection('A$i', 3, of: alphaBase, live: true),
    ];
    final fewer = [
      for (var i = 0; i < 3; i++)
        homeSection('B$i', 3, of: alphaBase, live: true),
    ];
    final container = _container(
      homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: _shown(first),
        continueWatching: const [],
      ),
    );
    container.listen(homeControllerProvider, (_, _) {});
    List<int> generations() => [
      for (final rail
          in (container.read(homeControllerProvider).body as HomeRowsBody)
              .rails)
        rail.generation,
    ];
    // The view a frame drew.
    final drawn = generations();
    expect(drawn, [0, 0, 0, 0, 0]);
    // Two landings in two turns, with no frame between them: fewer sections,
    // a view no frame draws, then one section more at the index that went.
    _feed(container).emit(_shown(fewer));
    await Future<void>.delayed(Duration.zero);
    expect(generations(), [1, 1, 1]);
    _feed(
      container,
    ).emit(_shown([...fewer, homeSection('B3', 3, of: alphaBase, live: true)]));
    await Future<void>.delayed(Duration.zero);
    final next = generations();
    // B3 sits where A3 sat in the drawn view: its number differs, so the
    // element there builds B3's cards, never keeping A3's.
    expect(next[3], isNot(drawn[3]));
    expect(next, [1, 1, 1, 2]);
  });

  test('the counter, not the last railed view, numbers a rail that moves: the '
      'rail that held the top number dropped and back within one frame takes '
      'a number it never had, so its rail builds its cards again (Ruling '
      '3E-38, M1; Ruling 3E-36, M2)', () async {
    HomeSection section(String key) =>
        homeSection(key, 3, of: alphaBase, live: true);
    final container = _container(
      homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: _shown([section('A0'), section('A1')]),
        continueWatching: const [],
      ),
    );
    container.listen(homeControllerProvider, (_, _) {});
    List<int> generations() => [
      for (final rail
          in (container.read(homeControllerProvider).body as HomeRowsBody)
              .rails)
        rail.generation,
    ];
    expect(generations(), [0, 0]);
    // B1 takes index 1, with the top number; a frame draws it.
    _feed(container).emit(_shown([section('A0'), section('B1')]));
    await Future<void>.delayed(Duration.zero);
    final drawn = generations();
    expect(drawn, [0, 1]);
    // Two landings in two turns, with no frame between them: B1 dropped, a
    // view no frame draws, whose rails hold 0 alone; then C1 at its index.
    _feed(container).emit(_shown([section('A0')]));
    await Future<void>.delayed(Duration.zero);
    expect(generations(), [0]);
    _feed(container).emit(_shown([section('A0'), section('C1')]));
    await Future<void>.delayed(Duration.zero);
    final next = generations();
    // The view before held nothing above 0, so only the counter knows that
    // 1 was given: C1 never takes B1's number over the element that holds
    // B1's cards.
    expect(next[1], isNot(drawn[1]));
    expect(next, [0, 2]);
  });

  test('safe start with a provider chosen shows no pill from the first '
      'state, before the view or Continue watching has a value: the launch '
      "decides it, as start-up's safe-start check did (M3)", () async {
    for (final choice in [
      _chosen,
      const HomeShowsNothing(),
      const HomeUnchosen(),
    ]) {
      final container = _container(
        homeScreenOverrides(choice: choice, safeStart: true),
      );
      final states = _statesOf(container);
      container.listen(homeControllerProvider, (_, _) {});
      expect(
        container.read(homeControllerProvider),
        const HomeViewState(body: HomeLoadingBody()),
        reason: '$choice: the first state, which the first frame draws',
      );
      // Once Continue watching is known, the off body, still with no pill.
      _continueWatching(container).give(const []);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(homeControllerProvider),
        const HomeViewState(body: HomeOffBody()),
        reason: '$choice',
      );
      expect(
        states.where((state) => state.pill != null),
        isEmpty,
        reason: '$choice: no pill in any state',
      );
    }
  });

  // Plan 3H (Task 3H-5; Rulings 3H-10 and 3H-12; M17): the synced row's
  // feed, its hint and its Remove.

  test(
    'it listens to the synced feed and shows a change a microtask on',
    () async {
      final film = syncedItem();
      final series = syncedItem(
        id: 1002,
        kind: TmdbKind.tv,
        title: 'Stand-in Series 1002',
        season: 2,
        episode: 5,
      );
      final feed = rowsFeed();
      final container = _container(
        homeScreenOverrides(
          choice: _chosen,
          view: _view,
          feed: feed,
          continueWatching: const [],
          synced: const SyncedWaiting(),
          syncedExpected: true,
        ),
      );
      final states = <HomeViewState>[];
      container.listen<HomeViewState>(
        homeControllerProvider,
        (_, next) => states.add(next),
        fireImmediately: true,
      );
      final rows = _rowsOf(feed);
      const pill = HomePillNamed('Alpha');
      // Heard from its build: the feed waiting, with the hint true, reserves
      // the slot in the first view.
      expect(states, [
        HomeViewState(body: rows, pill: pill, syncedReserved: true),
      ]);
      // A list lands: shown a microtask on, never inside the change.
      _synced(container).give(_listed([film, series]));
      expect(states, hasLength(1), reason: 'nothing shown inside the change');
      await Future<void>.delayed(Duration.zero);
      expect(states, [
        HomeViewState(body: rows, pill: pill, syncedReserved: true),
        HomeViewState(body: rows, pill: pill, synced: [film, series]),
      ]);
      // The changes of one turn: one view, of the last.
      _synced(container)
        ..give(const SyncedFailed())
        ..give(_listed([series]));
      await Future<void>.delayed(Duration.zero);
      expect(states.skip(2), [
        HomeViewState(body: rows, pill: pill, synced: [series]),
      ]);
      // Signed out: no row, and no slot.
      _synced(container).give(const SyncedSignedOut());
      await Future<void>.delayed(Duration.zero);
      expect(states.skip(3), [HomeViewState(body: rows, pill: pill)]);
      // Its listen built the feed once, and kept it.
      expect(_synced(container).builds, 1);
    },
  );

  test("removeSynced asks the feed's remove and answers its result", () async {
    final film = syncedItem();
    final series = syncedItem(
      id: 1002,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 1002',
    );
    final navigator = FakeNavigator();
    final container = _container(
      homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(),
        continueWatching: const [],
        navigator: navigator,
        synced: _listed([film, series]),
      ),
    );
    container.listen(homeControllerProvider, (_, _) {});
    final feed = _synced(container)..removeAnswers.addAll([false, true]);
    final controller = container.read(homeControllerProvider.notifier);
    // The feed answers false: false, the title left as it was.
    expect(await controller.removeSynced(series), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(homeControllerProvider).synced, [film, series]);
    // It answers true: true, and the list it gives without the title shows.
    expect(await controller.removeSynced(series), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(homeControllerProvider).synced, [film]);
    expect(feed.removeCalls, [series, series]);
    // A remove the feed holds open answers when the feed does, what it does.
    final held = Completer<bool>();
    feed.removeAnswers.add(held.future);
    final answers = <bool>[];
    unawaited(controller.removeSynced(film).then(answers.add));
    await Future<void>.delayed(Duration.zero);
    expect(
      [feed.removeCalls, answers],
      [
        [series, series, film],
        isEmpty,
      ],
    );
    held.complete(false);
    await Future<void>.delayed(Duration.zero);
    expect(answers, [false]);
    expect(container.read(homeControllerProvider).synced, [film]);
    // A remove opens nothing.
    expect(
      [navigator.targets, navigator.grids, navigator.pages, navigator.tabs],
      [isEmpty, isEmpty, isEmpty, isEmpty],
    );
  });

  test('the hint is noted true once rows show, false once signed out or once '
      "a list shows none after Continue watching's titles; a failure, a "
      'waiting or dropped feed and a loading Home note nothing', () async {
    final film = syncedItem();
    final series = syncedItem(
      id: 1002,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 1002',
    );
    // Home showing Alpha's rows unless [feed] says otherwise, Continue
    // watching showing film 1 once [watchedKnown], the synced feed at
    // [synced] and the hint at [expected].
    ProviderContainer home({
      required SyncedProgressState synced,
      required bool expected,
      HomeFeedState? feed,
      bool watchedKnown = true,
    }) {
      final container = _container(
        homeScreenOverrides(
          choice: _chosen,
          view: _view,
          feed: feed ?? rowsFeed(),
          continueWatching: watchedKnown ? [_watchedFilm(1)] : null,
          synced: synced,
          syncedExpected: expected,
        ),
      );
      container.listen(homeControllerProvider, (_, _) {});
      return container;
    }

    Future<void> turn() => Future<void>.delayed(Duration.zero);

    // Rows from the first view: true, noted a microtask on, never inside the
    // controller's build, which home() has run (Ruling 3H-34).
    var container = home(synced: _listed([series]), expected: false);
    expect(_hint(container).notes, isEmpty, reason: 'noted inside the build');
    await turn();
    expect(_hint(container).notes, [true]);
    // Rows that land later: true; a list then showing none after Continue
    // watching's titles, film 1 alone: false; rows again, then signed out:
    // true, then false.
    container = home(synced: const SyncedWaiting(), expected: false);
    await turn();
    expect(_hint(container).notes, isEmpty);
    final feed = _synced(container);
    for (final (synced, notes) in [
      (_listed([film, series]), [true]),
      (_listed([film]), [true, false]),
      (_listed([series]), [true, false, true]),
      (const SyncedSignedOut(), [true, false, true, false]),
    ]) {
      feed.give(synced);
      await turn();
      expect(_hint(container).notes, notes, reason: '$synced');
    }
    // From the first view, with the hint true: an empty list, a list of
    // Continue watching's titles alone, and signed out each note false.
    for (final synced in [
      _listed(const []),
      _listed([film]),
      const SyncedSignedOut(),
    ]) {
      container = home(synced: synced, expected: true);
      await turn();
      expect(_hint(container).notes, [false], reason: '$synced');
    }
    // What the hint holds already is noted no more.
    container = home(synced: _listed([series]), expected: true);
    await turn();
    _synced(container).give(_listed([film, series]));
    await turn();
    expect(_hint(container).notes, isEmpty);
    container = home(synced: const SyncedSignedOut(), expected: false);
    await turn();
    expect(_hint(container).notes, isEmpty);

    // A failure, a waiting or dropped feed, and one not known: nothing, the
    // hint true or false.
    for (final expected in [false, true]) {
      container = home(synced: const SyncedNotKnown(), expected: expected);
      await turn();
      final feed = _synced(container);
      for (final synced in [
        const SyncedWaiting(),
        const SyncedFailed(),
        const SyncedDropped(),
        const SyncedNotKnown(),
      ]) {
        feed.give(synced);
        await turn();
      }
      expect(_hint(container).notes, isEmpty, reason: 'expected: $expected');
    }

    // A loading Home: nothing, whatever the feed holds; noted once Home
    // shows.
    for (final (why, loading, watchedKnown) in [
      ('Continue watching not known', rowsFeed(), false),
      ('the feed dropped', const HomeFeedDropped(), true),
      ('the feed not following the choice yet', const HomeFeedIdle(), true),
    ]) {
      for (final (synced, expected) in [
        (_listed([series]), false),
        (_listed([film]), true),
        (const SyncedSignedOut(), true),
      ]) {
        container = home(
          synced: synced,
          expected: expected,
          feed: loading,
          watchedKnown: watchedKnown,
        );
        await turn();
        expect(
          container.read(homeControllerProvider).body,
          const HomeLoadingBody(),
          reason: '$why, $synced',
        );
        expect(_hint(container).notes, isEmpty, reason: '$why, $synced');
        _continueWatching(container).give([_watchedFilm(1)]);
        _feed(container).emit(rowsFeed());
        await turn();
        expect(_hint(container).notes, [
          !expected,
        ], reason: '$why, $synced: Home shows');
      }
    }
  });

  testWidgets('it reads the hint as each view is made: a note since its build '
      'reserves the slot after a drop', (tester) async {
    final series = syncedItem(
      id: 1002,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 1002',
    );
    final feed = rowsFeed();
    // A fresh install's hint, false, as the controller is built.
    final seen = _Seen();
    final container = ProviderContainer(
      overrides: homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: feed,
        continueWatching: const [],
        synced: const SyncedNotKnown(),
      ),
      observers: [seen],
    );
    addTearDown(container.dispose);
    final states = _statesOf(container);
    final rows = _rowsOf(feed);
    const pill = HomePillNamed('Alpha');
    try {
      await tester.pumpWidget(_home(container));
      final synced = _synced(container);
      final hint = _hint(container);
      expect(
        container.read(homeControllerProvider),
        HomeViewState(body: rows, pill: pill),
        reason: 'no slot while the feed is not known and the hint false',
      );
      expect(seen.kindsOf('homeControllerProvider'), ['build']);
      final built = seen.events.length;
      // The list lands with rows: they show, and the hint is noted true.
      synced.give(_listed([series]));
      await settle(tester);
      expect(
        states.last,
        HomeViewState(body: rows, pill: pill, synced: [series]),
      );
      expect(hint.notes, [true]);
      // Read, never watched (Ruling 3H-34): the note builds no controller
      // again, whose rebuild would run its disposers and listen to the synced
      // feed anew, a leave and a return of Home's while Home shows (Ruling
      // 3H-6).
      expect(
        seen.kindsOf('homeControllerProvider', from: built),
        isNot(contains('dispose')),
        reason: 'the note rebuilt the controller',
      );
      expect(synced.life, isEmpty, reason: 'the feed left and given back');
      // A page covers Home, and a critical warning drops the feed: the view
      // made then reads the hint as it stands, so the slot is reserved, the
      // row keeping its place for the list's return.
      await tester.pumpWidget(_home(container, covered: true));
      await settle(tester);
      synced.give(const SyncedDropped());
      await settle(tester);
      expect(
        states.last,
        HomeViewState(body: rows, pill: pill, syncedReserved: true),
      );
      // Home back, the feed waiting for its list: the slot held, and the
      // hint noted no more.
      await tester.pumpWidget(_home(container));
      synced.give(const SyncedWaiting());
      await settle(tester);
      expect(
        states.last,
        HomeViewState(body: rows, pill: pill, syncedReserved: true),
      );
      expect(hint.notes, [true]);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets("the controller's listen is the synced feed's only one: a page "
      'covering Home, or Home gone, leaves the feed no active listener, and '
      'nothing reads it while Home is hidden', (tester) async {
    final series = syncedItem(
      id: 1002,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 1002',
    );
    // The controller's states are seen by an observer: a weak listener
    // would keep its element once it is disposed.
    final seen = _Seen();
    final container = ProviderContainer(
      overrides: homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(),
        continueWatching: const [],
        synced: const SyncedWaiting(),
        syncedExpected: true,
      ),
      observers: [seen],
    );
    addTearDown(container.dispose);
    HomeViewState lastState() =>
        seen.events
                .lastWhere(
                  (event) =>
                      event.provider == 'homeControllerProvider' &&
                      event.kind != 'dispose',
                )
                .value!
            as HomeViewState;
    try {
      await tester.pumpWidget(_home(container));
      await settle(tester);
      final feed = _synced(container);
      expect(feed.builds, 1);
      expect(feed.life, isEmpty, reason: 'listened to from its build');

      // A page covers Home: the screen's watch paused, so the controller,
      // and its listen inactive. The feed has no active listener.
      await tester.pumpWidget(_home(container, covered: true));
      await settle(tester);
      expect(feed.life, ['cancel']);
      // It is still heard meanwhile, and nothing reads it: a read would be
      // a listen of its own, resumed and cancelled.
      feed.give(_listed([series]));
      await settle(tester);
      expect(lastState().synced, [series]);
      expect(feed.life, ['cancel'], reason: 'nothing read the hidden feed');

      // The page popped: the listen is active again.
      await tester.pumpWidget(_home(container));
      await settle(tester);
      expect(feed.life, ['cancel', 'resume']);

      // Home gone, the scope still there, as a tab's switch leaves it: the
      // controller is disposed, and no listener is left.
      final before = seen.events.length;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox(),
        ),
      );
      await settle(tester);
      expect(seen.kindsOf('homeControllerProvider', from: before), ['dispose']);
      expect(container.read(homeControllerProvider.exists), isFalse);
      expect(feed.life, ['cancel', 'resume', 'cancel']);
      expect(feed.builds, 1, reason: 'kept alive, never built again');
    } finally {
      await tester.pumpWidget(const SizedBox());
    }

    // The hint, real, over preferences, read and noted as Home reads and
    // notes it: it never builds, reads or listens to the feed.
    final alone = _container([
      preferencesProvider.overrideWithValue(await testPreferences()),
      syncedProgressFeedProvider.overrideWith(
        () => FixedSyncedProgress(const SyncedWaiting()),
      ),
    ]);
    expect(alone.read(homeSyncedRowHintProvider), isFalse);
    await alone.read(homeSyncedRowHintProvider.notifier).note(true);
    expect(alone.read(homeSyncedRowHintProvider), isTrue);
    expect(alone.read(syncedProgressFeedProvider.exists), isFalse);
  });

  testWidgets('while Home says that the device is offline, over its titles or '
      'with none, it loads again by itself once the network is back', (
    tester,
  ) async {
    final offline = {
      'nothing to show': rowsFeed(
        sections: 0,
        phase: HomeFeedPhase.failed,
        failure: FailureReason.offline,
      ),
      'titles': rowsFeed(
        phase: HomeFeedPhase.failed,
        failure: FailureReason.offline,
      ),
      'titles, as it loads': rowsFeed(
        phase: HomeFeedPhase.loading,
        load: HomeLoad.offline,
      ),
    };
    for (final MapEntry(key: why, value: feed) in offline.entries) {
      final network = FakeNetwork()..say(isUp: false);
      final container = _container([
        ...homeScreenOverrides(
          choice: _chosen,
          view: _view,
          feed: rowsFeed(),
          continueWatching: const [],
        ),
        deviceNetworkProvider.overrideWithValue(network),
      ]);
      container.listen(homeControllerProvider, (_, _) {});
      await settle(tester);
      expect(network.listening, 0, reason: why);

      _feed(container).emit(feed);
      await settle(tester);
      expect(network.listening, 1, reason: why);
      expect(_feed(container).calls, isEmpty, reason: why);
      network.say(isUp: true);
      await settle(tester);
      expect(_feed(container).calls, ['retry'], reason: why);

      _feed(container).emit(rowsFeed());
      await settle(tester);
      expect(network.listening, 0, reason: why);
    }

    // Any other failure has its Retry, and hears of no network.
    final network = FakeNetwork();
    final container = _container([
      ...homeScreenOverrides(
        choice: _chosen,
        view: _view,
        feed: rowsFeed(
          phase: HomeFeedPhase.failed,
          failure: FailureReason.other,
        ),
        continueWatching: const [],
      ),
      deviceNetworkProvider.overrideWithValue(network),
    ]);
    container.listen(homeControllerProvider, (_, _) {});
    await settle(tester);
    expect(network.listening, 0);
    expect(_feed(container).calls, isEmpty);
  });
  testWidgets(
    'it opens the page of "For you", and says when Home has gone, not '
    'when a page covers it',
    (tester) async {
      final navigator = FakeNavigator();
      final container = _container(
        homeScreenOverrides(
          choice: _chosen,
          view: _view,
          feed: _shown([homeSection('A', 3, of: alphaBase)]),
          continueWatching: const [],
          navigator: navigator,
          forYou: [suggestion(1)],
        ),
      );
      await tester.pumpWidget(_home(container));
      await tester.pump();
      final forYou = container.read(forYouProvider.notifier) as FixedForYou;
      expect(container.read(homeControllerProvider).forYou, [suggestion(1)]);

      await container.read(homeControllerProvider.notifier).openForYou();
      expect(navigator.grids, [const ForYouGrid()]);

      await tester.pumpWidget(_home(container, covered: true));
      await tester.pumpAndSettle();
      expect(forYou.calls, isEmpty);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox(),
        ),
      );
      await tester.pumpAndSettle();
      expect(forYou.calls, ['gone']);
    },
  );
}

/// `Alpha`'s home shown with [sections], loaded.
HomeFeedShown _shown(List<HomeSection> sections, {DateTime? fetchedAt}) =>
    HomeFeedShown(
      providerId: alphaBase.id,
      name: 'Alpha',
      provider: alphaBase,
      sections: sections,
      phase: HomeFeedPhase.loaded,
      fetchedAt: fetchedAt,
    );

/// When the real feed of [container] last loaded its home whole.
DateTime? _fetchedAt(ProviderContainer container) =>
    (container.read(homeFeedProvider) as HomeFeedShown).fetchedAt;
