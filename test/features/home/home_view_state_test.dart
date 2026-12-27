// Plan 3E (Task 3E-2b; Rulings 3E-6 and 3E-8, with Ruling 3E-29's S1; M3, M5,
// M8, I2, N2 and N8): Home's view state, made by one pure function,
// homeViewStateOf, from Home's choice, the Home-providers view, the feed and
// Continue watching.
//
// - Each case is a row of Ruling 3E-6's table, first match winning: not known
//   yet, safe start, nothing chosen and None, a provider not available, a
//   shown feed with sections or with none; then the status over rows, a
//   rail's generation by position, the hero's section and titles
//   (homeHeroOf), and the values' equality and toString.
// - Continue watching not known yet is loading with no error: no value yet,
//   or its value carried across a rebuild after the drop (M5). An error with
//   no value (N8), and a failed read Riverpod is retrying, loading with its
//   error (S1), count as no rows: Home goes on without the rail.
// - The values are made by hand. Continue watching's shapes that only
//   Riverpod makes, loading with a value or with an error, are made by
//   Riverpod itself (home_screen_fakes.dart).
//
// Plan 3H (Task 3H-5; Rulings 3H-10 and 3H-12; M16): the synced row's state
// beside 3E's, its rows under every body but loading, less Continue
// watching's titles (syncedRowOf), and its slot reserved by Home's hint while
// the feed has yet to land a list; and where a TV's focus enters it
// (homeEntryStopOf, syncedPlaceOf, syncedCardOf). Its cases call
// homeViewStateOf through _withSynced; 3E's, through _of, give neither new
// input, so they read its defaults, a signed-out feed and no hint.
//
// Every package, provider, title and address is made up.
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show
        AsyncData,
        AsyncError,
        AsyncLoading,
        AsyncValue,
        AsyncValueExtensions,
        ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ProviderTitle, TmdbKind, kTmdbItemSource;
import 'package:sky_data/sky_data.dart' show ForYouTitle, HistoryEntry;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_check.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_starter.dart' show HomeStartState;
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
        kSyncedMaxItems;
import 'package:skystream/features/home/application/home_entry.dart'
    show homeEntryStopOf, syncedCardOf, syncedPlaceOf;
import 'package:skystream/features/home/application/home_view_state.dart';

import '../../common/for_you/support/for_you_fakes.dart' show suggestion;
import '../../common/home/support/home_fakes.dart'
    show alphaBase, checkWanted, homeCs, homeSection;
import 'support/home_screen_fakes.dart';

/// A view listing `Alpha`, ready.
const _view = AsyncData(HomeProviders([alphaBase]));

/// A view that lists nothing: nothing installed.
const _emptyView = AsyncData(HomeProviders([]));

/// A view that lists nothing, since the person switched it all off.
const _allOffView = AsyncData(HomeProviders([], allOff: true));

/// A view under safe start: nothing listed, and extensions off.
const _safeView = AsyncData(HomeProviders([], safeStart: true));

/// The view before it has a value, as before the data layer is ready.
const _noView = AsyncLoading<HomeProviders>();

/// `Alpha` chosen.
final _chosen = HomeChosen(alphaBase.id);

/// Two rows of Continue watching.
final _watched = [continueItem(at: 2), continueItem(at: 1)];

/// Continue watching holding [_watched].
final _rows = AsyncData(_watched);

/// Continue watching before it has a value.
const _notKnown = AsyncLoading<List<ContinueWatchingItem>>();

/// A failed history read, as the history store's stream gives one. Its
/// message holds an address, which no value's toString may carry.
final class _ReadFailed implements Exception {
  @override
  String toString() => 'read failed at https://db.home.test/history?key=k1';
}

/// Continue watching that failed to read, with no value before it (N8).
final _failed = AsyncError<List<ContinueWatchingItem>>(
  _ReadFailed(),
  StackTrace.empty,
);

/// homeViewStateOf of these, the choice `Alpha`, the view [_view] and
/// Continue watching [_rows] unless given, with [nextGeneration] and the
/// launch's [safeStart] as given.
HomeViewState _of({
  HomeChoiceState? choice,
  AsyncValue<HomeProviders> view = _view,
  required HomeFeedState feed,
  AsyncValue<List<ContinueWatchingItem>>? continueWatching,
  HomeViewState? previous,
  int nextGeneration = 0,
  bool safeStart = false,
}) => homeViewStateOf(
  choice: choice ?? _chosen,
  view: view,
  feed: feed,
  continueWatching: continueWatching ?? _rows,
  previous: previous,
  nextGeneration: nextGeneration,
  safeStart: safeStart,
);

/// [feed]'s rails as a first view makes them: one per section, in order, each
/// of generation 0.
List<HomeRail> _firstRails(HomeFeedShown feed) => [
  for (final section in feed.sections)
    HomeRail(
      key: section.key,
      items: section.items,
      live: section.live,
      generation: 0,
    ),
];

/// [feed]'s rows as a first view makes them, with [status].
HomeRowsBody _rowsOf(HomeFeedShown feed, {HomeStatus? status}) => HomeRowsBody(
  providerId: feed.providerId,
  name: feed.name,
  hero: homeHeroOf(feed.sections, fetchedAt: feed.fetchedAt)!,
  rails: _firstRails(feed),
  status: status,
);

/// `Alpha`'s home shown with no section, at [phase], with [failure],
/// and with [checkHost]'s check, which wants a person.
HomeFeedShown _noSection(
  HomeFeedPhase phase, {
  FailureReason? failure,
  String? checkHost,
}) => HomeFeedShown(
  providerId: alphaBase.id,
  name: 'Alpha',
  provider: phase == HomeFeedPhase.restoring ? null : alphaBase,
  phase: phase,
  failure: failure,
  check: checkWanted(checkHost),
);

/// `Alpha`'s home shown with [sections], at [phase].
HomeFeedShown _shown(
  List<HomeSection> sections, {
  HomeFeedPhase phase = HomeFeedPhase.loaded,
}) => HomeFeedShown(
  providerId: alphaBase.id,
  name: 'Alpha',
  provider: alphaBase,
  sections: sections,
  phase: phase,
);

/// A section [key] of `Alpha`'s titles `<key> 1` up: one for each entry of
/// [backdrops], with that backdrop, null for none.
HomeSection _section(String key, List<String?> backdrops) => HomeSection(key, [
  for (final (i, backdrop) in backdrops.indexed)
    BrowseItem(
      title: '$key ${i + 1}',
      target: ProviderTitle(
        alphaBase.plugin,
        'https://home.test/$key/${i + 1}',
        name: '$key ${i + 1}',
      ),
      posterUrl: 'https://img.home.test/$key/${i + 1}.jpg',
      backdropUrl: backdrop,
    ),
]);

/// The titles of [hero], in order.
List<String> _heroTitles(HomeHero? hero) => [
  for (final item in hero!.items) item.title,
];

/// The rails' generations of [state]'s rows, in order.
List<int> _generations(HomeViewState state) => [
  for (final rail in (state.body as HomeRowsBody).rails) rail.generation,
];

/// When the synced lists of plan 3H's cases landed.
final _fetched = DateTime.utc(2026, 11, 26, 10, 30);

/// homeViewStateOf as [_of] makes it, with the synced feed at [synced] and
/// Home's synced-row hint at [syncedExpected] (plan 3H, Ruling 3H-12).
HomeViewState _withSynced({
  HomeChoiceState? choice,
  AsyncValue<HomeProviders> view = _view,
  required HomeFeedState feed,
  AsyncValue<List<ContinueWatchingItem>>? continueWatching,
  bool safeStart = false,
  required SyncedProgressState synced,
  bool syncedExpected = false,
}) => homeViewStateOf(
  choice: choice ?? _chosen,
  view: view,
  feed: feed,
  continueWatching: continueWatching ?? _rows,
  safeStart: safeStart,
  synced: synced,
  syncedExpected: syncedExpected,
);

/// A list of [items] that landed.
SyncedShown _listed(List<SyncedItem> items) =>
    SyncedShown(items: items, fetchedAt: _fetched);

/// A row of Continue watching keyed [key], as the history holds it: a TMDB
/// title's when the key is one (`tmdb:<kind>:<id>`, the row the player
/// writes for it), else a row of `Alpha`'s at that address; of
/// [contentType], titled [title], with [tmdbId], [imdbId], [season] and
/// [episode], left at [positionMs] of an hour at [updatedAt]. Its target is
/// the one Continue watching gives it.
ContinueWatchingItem _watchedRow(
  String key, {
  String title = 'Watched',
  String contentType = 'movie',
  int? tmdbId,
  String? imdbId,
  int? season,
  int? episode,
  int positionMs = 600000,
  DateTime? updatedAt,
}) {
  final tmdb = key.startsWith('tmdb:');
  final row = HistoryEntry(
    titleUrl: key,
    title: title,
    posterUrl: 'https://img.home.test/watched.jpg',
    contentType: contentType,
    provider: tmdb ? 'Unknown' : alphaBase.plugin.id,
    source: tmdb ? kTmdbItemSource : null,
    tmdbId: tmdbId,
    imdbId: imdbId,
    season: season,
    episode: episode,
    positionMs: positionMs,
    durationMs: 3600000,
    updatedAtMs:
        (updatedAt ?? DateTime(2026, 11, 26, 10)).millisecondsSinceEpoch,
  );
  return ContinueWatchingItem(row, historyTargetOf(row)!);
}

void main() {
  test('Continue watching with no value or loading, its [] carried across a '
      'rebuild after a drop, or a dropped feed, is loading, the pill from '
      'the choice', () {
    final rows = rowsFeed();
    // Riverpod's own shape after the drop: loading, its [] carried.
    final carried = continueWatchingReloaded(const []);
    expect(
      [carried.isLoading, carried.hasValue, carried.value, carried.hasError],
      [true, true, isEmpty, false],
      reason: "the drop's [] carried across its rebuild",
    );
    for (final (why, continueWatching, feed) in [
      ('no value yet', _notKnown, rows),
      ('its [] carried', carried, rows),
      ('a list carried', continueWatchingReloaded(_watched), rows),
    ]) {
      expect(
        _of(feed: feed, continueWatching: continueWatching),
        const HomeViewState(
          body: HomeLoadingBody(),
          pill: HomePillNamed('Alpha'),
        ),
        reason: why,
      );
    }
    // A dropped feed reads as not known yet, never as no choice: its rows,
    // Continue watching's among them, wait with it. The feed has no name
    // then, so the pill's is the id's.
    expect(
      _of(feed: const HomeFeedDropped()),
      HomeViewState(
        body: const HomeLoadingBody(),
        pill: HomePillNamed(homeProviderNameOf(alphaBase.id)),
      ),
    );
    // The pill from the choice: a chosen provider by the feed's name for it,
    // a feed of another provider giving none; None's choose once the view
    // has a value; nothing chosen's none until the view says whether it is
    // first run, then choose but at first run.
    expect(
      _of(
        feed: rowsFeed(provider: homeCs),
        continueWatching: _notKnown,
      ).pill,
      HomePillNamed(homeProviderNameOf(alphaBase.id)),
    );
    for (final (why, choice, view, feed, pill) in [
      (
        'None, no view',
        const HomeShowsNothing(),
        _noView,
        const HomeFeedIdle(nothing: true),
        null,
      ),
      (
        'None, a view',
        const HomeShowsNothing(),
        _view,
        const HomeFeedIdle(nothing: true),
        const HomePillChoose(),
      ),
      (
        'nothing chosen, no view',
        const HomeUnchosen(),
        _noView,
        const HomeFeedIdle(),
        null,
      ),
      (
        'nothing chosen, an empty view',
        const HomeUnchosen(),
        _emptyView,
        const HomeFeedIdle(),
        null,
      ),
      (
        'nothing chosen, a view',
        const HomeUnchosen(),
        _view,
        const HomeFeedIdle(),
        const HomePillChoose(),
      ),
    ]) {
      expect(
        _of(
          choice: choice,
          view: view,
          feed: feed,
          continueWatching: _notKnown,
        ),
        HomeViewState(body: const HomeLoadingBody(), pill: pill),
        reason: why,
      );
    }
  });

  test('a Continue watching error with no value counts as no rows: the rows '
      'show, with no Continue watching', () {
    final rows = rowsFeed();
    expect(
      [_failed.isLoading, _failed.hasValue, _failed.hasError],
      [false, false, true],
    );
    expect(
      _of(feed: rows, continueWatching: _failed),
      HomeViewState(body: _rowsOf(rows), pill: const HomePillNamed('Alpha')),
    );
    // So does every body beside it: none waits for the rail.
    expect(
      _of(
        choice: const HomeShowsNothing(),
        feed: const HomeFeedIdle(nothing: true),
        continueWatching: _failed,
      ),
      const HomeViewState(body: HomeNothingBody(), pill: HomePillChoose()),
    );
    expect(
      _of(
        choice: const HomeUnchosen(),
        feed: const HomeFeedIdle(),
        continueWatching: _failed,
      ),
      const HomeViewState(body: HomeSelectBody(), pill: HomePillChoose()),
    );
  });

  test('a Continue watching that Riverpod retries after a failed read, '
      'loading with its error, counts as no rows too: an error, then loading '
      'with that error, shows the rows, never the skeleton (Ruling 3E-29, '
      'S1)', () {
    final rows = rowsFeed();
    // Riverpod's default retry holds a failed read as loading, with its
    // error, for about 38 s; and a reload after an error carries it so.
    final retrying = continueWatchingRetrying(_ReadFailed());
    final container = ProviderContainer(
      overrides: [
        continueWatchingProvider.overrideWith(
          () => FixedContinueWatching.failing(_ReadFailed()),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(continueWatchingProvider, (_, _) {});
    final error = container.read(continueWatchingProvider);
    (container.read(continueWatchingProvider.notifier) as FixedContinueWatching)
        .reload();
    final thenLoading = container.read(continueWatchingProvider);
    for (final (why, shape) in [
      ('retrying', retrying),
      ('an error', error),
      ('then loading with that error', thenLoading),
    ]) {
      expect(
        [shape.hasError, shape.hasValue],
        [true, false],
        reason: '$why: its shape',
      );
      expect(
        _of(feed: rows, continueWatching: shape),
        HomeViewState(body: _rowsOf(rows), pill: const HomePillNamed('Alpha')),
        reason: why,
      );
    }
    expect(
      [retrying.isLoading, thenLoading.isLoading],
      [true, true],
      reason: 'both loading',
    );
  });

  test('safe start is off with no pill for every choice: the feed off, '
      'nothing chosen, or None, under a view in safe start', () {
    for (final choice in [
      const HomeUnchosen(),
      const HomeShowsNothing(),
      _chosen,
    ]) {
      for (final feed in [
        const HomeFeedOff(),
        const HomeFeedIdle(),
        const HomeFeedIdle(nothing: true),
        rowsFeed(),
      ]) {
        expect(
          _of(choice: choice, view: _safeView, feed: feed),
          HomeViewState(body: const HomeOffBody(), continueWatching: _watched),
          reason: '$choice, $feed',
        );
      }
    }
    // The feed off, whatever the view says.
    expect(
      _of(view: _noView, feed: const HomeFeedOff()),
      HomeViewState(body: const HomeOffBody(), continueWatching: _watched),
    );
    // No row shows a pill under safe start: not the skeleton's either.
    expect(
      _of(view: _safeView, feed: rowsFeed(), continueWatching: _notKnown),
      const HomeViewState(body: HomeLoadingBody()),
    );
    // The launch's own decision says safe start before the view has a value
    // (Ruling 3E-36, M3): the first skeleton has no pill, whatever the choice
    // and whatever the feed restores, and once Continue watching is known the
    // body is off.
    for (final choice in [
      const HomeUnchosen(),
      const HomeShowsNothing(),
      _chosen,
    ]) {
      for (final feed in [
        const HomeFeedIdle(),
        const HomeFeedIdle(nothing: true),
        _noSection(HomeFeedPhase.restoring),
      ]) {
        expect(
          _of(
            choice: choice,
            view: _noView,
            feed: feed,
            continueWatching: _notKnown,
            safeStart: true,
          ),
          const HomeViewState(body: HomeLoadingBody()),
          reason: '$choice, $feed, the first frame',
        );
        expect(
          _of(choice: choice, view: _noView, feed: feed, safeStart: true),
          HomeViewState(body: const HomeOffBody(), continueWatching: _watched),
          reason: '$choice, $feed, Continue watching known',
        );
      }
    }
  });

  test('nothing chosen, and None, are loading with no pill while the view '
      'has no value; nothing chosen is first run when the view is empty, '
      'else select', () {
    expect(
      _of(
        choice: const HomeUnchosen(),
        view: _noView,
        feed: const HomeFeedIdle(),
      ),
      const HomeViewState(body: HomeLoadingBody()),
    );
    expect(
      _of(
        choice: const HomeShowsNothing(),
        view: _noView,
        feed: const HomeFeedIdle(nothing: true),
      ),
      const HomeViewState(body: HomeLoadingBody()),
    );
    expect(
      _of(
        choice: const HomeUnchosen(),
        view: _emptyView,
        feed: const HomeFeedIdle(),
      ),
      HomeViewState(body: const HomeFirstRunBody(), continueWatching: _watched),
    );
    expect(
      _of(choice: const HomeUnchosen(), feed: const HomeFeedIdle()),
      HomeViewState(
        body: const HomeSelectBody(),
        pill: const HomePillChoose(),
        continueWatching: _watched,
      ),
    );
  });

  test('nothing chosen is loading, with the pill, while the starter may still '
      'choose; over a view it passed over it asks (plan 7B)', () {
    HomeViewState under(HomeStartState start, {HomeChoiceState? choice}) =>
        homeViewStateOf(
          choice: choice ?? const HomeUnchosen(),
          view: _view,
          feed: choice == null
              ? const HomeFeedIdle()
              : const HomeFeedIdle(nothing: true),
          continueWatching: _rows,
          start: start,
        );
    for (final start in [
      const HomeStartState(isOn: true),
      const HomeStartState(isOn: true, passedOver: HomeProviders([])),
    ]) {
      expect(
        under(start),
        const HomeViewState(body: HomeLoadingBody(), pill: HomePillChoose()),
      );
      // A choice is never waited over.
      expect(
        under(start, choice: const HomeShowsNothing()).body,
        const HomeNothingBody(),
      );
    }
    for (final start in [
      const HomeStartState(),
      HomeStartState(isOn: true, passedOver: _view.value),
    ]) {
      expect(under(start).body, const HomeSelectBody());
    }
  });

  test('nothing chosen, with extensions of which none has a page for Home, '
      'says so, with no pill; None stays None (plan 7B)', () {
    const view = AsyncData(HomeProviders([], hasOthers: true));
    expect(
      _of(choice: const HomeUnchosen(), view: view, feed: const HomeFeedIdle()),
      HomeViewState(body: const HomeNoPageBody(), continueWatching: _watched),
    );
    expect(
      _of(
        choice: const HomeShowsNothing(),
        view: view,
        feed: const HomeFeedIdle(nothing: true),
      ).body,
      const HomeNothingBody(),
    );
  });

  test('with every provider switched off, nothing chosen is no first run, and '
      'a chosen one is not only gone: both say so; None stays None', () {
    expect(
      _of(
        choice: const HomeUnchosen(),
        view: _allOffView,
        feed: const HomeFeedIdle(),
      ),
      HomeViewState(body: const HomeAllOffBody(), continueWatching: _watched),
    );
    expect(
      _of(
        view: _allOffView,
        feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
      ),
      HomeViewState(
        body: const HomeAllOffBody(),
        pill: const HomePillNamed('Alpha'),
        continueWatching: _watched,
      ),
    );
    expect(
      _of(
        choice: const HomeShowsNothing(),
        view: _allOffView,
        feed: const HomeFeedIdle(nothing: true),
      ).body,
      const HomeNothingBody(),
    );
  });

  test('None is the nothing body with the choose pill, Continue watching\'s '
      'rows beside it', () {
    for (final view in [_view, _emptyView]) {
      expect(
        _of(
          choice: const HomeShowsNothing(),
          view: view,
          feed: const HomeFeedIdle(nothing: true),
        ),
        HomeViewState(
          body: const HomeNothingBody(),
          pill: const HomePillChoose(),
          continueWatching: _watched,
        ),
        reason: '$view',
      );
    }
  });

  test("a provider that isn't available is named in the body and the pill", () {
    expect(
      _of(
        feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
      ),
      HomeViewState(
        body: const HomeUnavailableBody('Alpha'),
        pill: const HomePillNamed('Alpha'),
        continueWatching: _watched,
      ),
    );
  });

  test('a shown feed with sections is rows: the hero, and a rail per section '
      "in order, the hero's included", () {
    final popular = homeSection('Popular', 12, of: alphaBase, live: true);
    final trending = homeSection('Trending', 9, of: alphaBase);
    final latest = homeSection('New', 4, of: alphaBase, live: true);
    final feed = _shown([popular, trending, latest]);
    final state = _of(feed: feed);
    expect(
      state,
      HomeViewState(
        body: HomeRowsBody(
          providerId: alphaBase.id,
          name: 'Alpha',
          hero: HomeHero(
            sectionKey: 'Trending',
            items: trending.items.take(kHomeHeroSlides).toList(),
          ),
          rails: [
            HomeRail(
              key: 'Popular',
              items: popular.items,
              live: true,
              generation: 0,
            ),
            HomeRail(
              key: 'Trending',
              items: trending.items,
              live: false,
              generation: 0,
            ),
            HomeRail(
              key: 'New',
              items: latest.items,
              live: true,
              generation: 0,
            ),
          ],
        ),
        pill: const HomePillNamed('Alpha'),
        continueWatching: _watched,
      ),
    );
    // A rail holds its section whole: the kit shows its first 20 of 40.
    expect(kHomeRailMaxItems, 20);
    final long = _shown([homeSection('Popular', 40, of: alphaBase)]);
    expect(
      (_of(feed: long).body as HomeRowsBody).rails.single.items,
      hasLength(40),
    );
  });

  test(
    'a shown feed with no section is loading while it restores, waits or '
    'loads, empty once loaded, failed by its reason once failed, or a check',
    () {
      for (final phase in [
        HomeFeedPhase.restoring,
        HomeFeedPhase.waiting,
        HomeFeedPhase.loading,
      ]) {
        expect(
          _of(feed: _noSection(phase)),
          const HomeViewState(
            body: HomeLoadingBody(),
            pill: HomePillNamed('Alpha'),
          ),
          reason: phase.name,
        );
      }
      // One that nothing goes on with says so: no skeleton for good.
      expect(
        _of(
          feed: rowsFeed(
            sections: 0,
            phase: HomeFeedPhase.loading,
            load: HomeLoad.stopped,
          ),
        ),
        HomeViewState(
          body: const HomeFailedBody('Alpha', FailureReason.other),
          pill: const HomePillNamed('Alpha'),
          continueWatching: _watched,
        ),
      );
      expect(
        _of(feed: _noSection(HomeFeedPhase.loaded)),
        HomeViewState(
          body: const HomeEmptyBody('Alpha'),
          pill: const HomePillNamed('Alpha'),
          continueWatching: _watched,
        ),
      );
      for (final (failure, host, body) in [
        (
          FailureReason.offline,
          null,
          const HomeFailedBody('Alpha', FailureReason.offline),
        ),
        (
          FailureReason.timeout,
          null,
          const HomeFailedBody('Alpha', FailureReason.timeout),
        ),
        (
          FailureReason.needsCheck,
          'check.home.test',
          HomeCheckBody('Alpha', checkWanted('check.home.test')!),
        ),
        (
          FailureReason.other,
          null,
          const HomeFailedBody('Alpha', FailureReason.other),
        ),
        (null, null, const HomeFailedBody('Alpha', FailureReason.other)),
      ]) {
        expect(
          _of(
            feed: _noSection(
              HomeFeedPhase.failed,
              failure: failure,
              checkHost: host,
            ),
          ),
          HomeViewState(
            body: body,
            pill: const HomePillNamed('Alpha'),
            continueWatching: _watched,
          ),
          reason: '$failure',
        );
      }
    },
  );

  test('the status over rows: at loading as the load shows; offline, a check '
      'with its host, or update failed at failed; none at waiting and '
      'loaded', () {
    for (final (why, feed, status) in [
      (
        'loading',
        rowsFeed(phase: HomeFeedPhase.loading),
        const HomeStatus(HomeStatusKind.loading),
      ),
      (
        'a quiet load',
        rowsFeed(phase: HomeFeedPhase.loading, load: HomeLoad.quiet),
        null,
      ),
      (
        'a load with no connection',
        rowsFeed(phase: HomeFeedPhase.loading, load: HomeLoad.offline),
        const HomeStatus(HomeStatusKind.offline),
      ),
      (
        'a load that stopped',
        rowsFeed(phase: HomeFeedPhase.loading, load: HomeLoad.stopped),
        const HomeStatus(HomeStatusKind.updateFailed),
      ),
      (
        'offline',
        rowsFeed(phase: HomeFeedPhase.failed, failure: FailureReason.offline),
        const HomeStatus(HomeStatusKind.offline),
      ),
      (
        'a check',
        rowsFeed(
          phase: HomeFeedPhase.failed,
          failure: FailureReason.needsCheck,
          checkHost: 'check.home.test',
        ),
        const HomeStatus(HomeStatusKind.check, host: 'check.home.test'),
      ),
      (
        'a timeout',
        rowsFeed(phase: HomeFeedPhase.failed, failure: FailureReason.timeout),
        const HomeStatus(HomeStatusKind.updateFailed),
      ),
      (
        'another failure',
        rowsFeed(phase: HomeFeedPhase.failed, failure: FailureReason.other),
        const HomeStatus(HomeStatusKind.updateFailed),
      ),
      (
        'no reason',
        rowsFeed(phase: HomeFeedPhase.failed),
        const HomeStatus(HomeStatusKind.updateFailed),
      ),
      ('waiting', rowsFeed(phase: HomeFeedPhase.waiting), null),
      ('loaded', rowsFeed(), null),
    ]) {
      expect(
        _of(feed: feed),
        HomeViewState(
          body: _rowsOf(feed, status: status),
          pill: const HomePillNamed('Alpha'),
          continueWatching: _watched,
        ),
        reason: why,
      );
    }
  });

  // Plan 3I, decision 24.
  test("a rail has its section's shape, posters while nobody judged it; one "
      'that changes makes its cards anew, and no other rail', () {
    HomeFeedShown feed(RowShape? shape, {String? judgedBy}) => _shown([
      homeSection('A', 3, of: alphaBase),
      HomeSection(
        'B',
        homeSection('B', 3, of: alphaBase).items,
        shape: shape,
        judgedBy: judgedBy,
      ),
    ]);
    List<HomeRail> rails(HomeViewState view) =>
        (view.body as HomeRowsBody).rails;

    final unknown = _of(feed: feed(null));
    expect(
      [for (final rail in rails(unknown)) rail.shape],
      [RowShape.posters, RowShape.posters],
    );
    // Told what the page shows already: nothing changes.
    final posters = _of(
      feed: feed(RowShape.posters, judgedBy: 'https://img.home.test/b.jpg'),
      previous: unknown,
      nextGeneration: 1,
    );
    expect(posters, unknown);
    final wide = _of(
      feed: feed(RowShape.wide),
      previous: posters,
      nextGeneration: 1,
    );
    expect(wide, isNot(posters));
    expect(
      [for (final rail in rails(wide)) rail.shape],
      [RowShape.posters, RowShape.wide],
    );
    expect(_generations(wide), [0, 1]);
    expect(rails(wide)[1], isNot(rails(posters)[1]));
  });

  test("a rail's generation follows its position: it stays while the same "
      'section sits there unchanged, and moves when another section takes the '
      'position, as an inserted section does to every rail below it, or when '
      'the same section lands with a change, snapshot to live or a '
      "refresh's new items or headers; a move takes the next number of one "
      'counter that only grows (Ruling 3E-36, M2)', () {
    final a = homeSection('A', 3, of: alphaBase);
    final b = homeSection('B', 3, of: alphaBase);
    final c = homeSection('C', 3, of: alphaBase, live: true);
    // The counter, as the controller keeps it: one past the highest
    // generation given so far.
    var next = 0;
    HomeViewState view(List<HomeSection> sections, HomeViewState? previous) {
      final made = _of(
        feed: _shown(sections, phase: HomeFeedPhase.loading),
        previous: previous,
        nextGeneration: next,
      );
      for (final generation in _generations(made)) {
        if (generation >= next) next = generation + 1;
      }
      return made;
    }

    // The snapshot's two: each new.
    final first = view([a, b], null);
    expect(_generations(first), [0, 0]);
    // The same, from the view made last: kept.
    final same = view([a, b], first);
    expect(_generations(same), [0, 0]);
    // A live section the snapshot lacked lands above them (3D's feed puts it
    // in its place): every rail below moves, and the new last index takes the
    // same new number, one no rail has had.
    final inserted = view([c, a, b], same);
    expect(_generations(inserted), [1, 1, 1]);
    // A landing elsewhere keeps the others: A lands live at index 1, snapshot
    // to live.
    final liveA = homeSection('A', 3, of: alphaBase, live: true);
    final landed = view([c, liveA, b], inserted);
    expect(_generations(landed), [1, 2, 1]);
    // A refresh's new items for B.
    final moreB = homeSection('B', 4, of: alphaBase, live: true);
    final refreshed = view([c, liveA, moreB], landed);
    expect(_generations(refreshed), [1, 2, 3]);
    // A picture's headers alone, as the step to live brings them (3D's M13,
    // the re-fade recorded by Ruling 3E-8).
    final headed = HomeSection('C', [
      for (final item in c.items)
        BrowseItem(
          title: item.title,
          target: item.target,
          posterUrl: item.posterUrl,
          artHeaders: const {'Referer': 'https://home.test/'},
          type: item.type,
          year: item.year,
        ),
    ], live: true);
    final reheaded = view([headed, liveA, moreB], refreshed);
    expect(_generations(reheaded), [4, 2, 3]);
    // Two sections trading places move both.
    final swapped = view([headed, moreB, liveA], reheaded);
    expect(_generations(swapped), [4, 5, 5]);
    // A view without rails between keeps nothing for an index it lacked: the
    // index takes the counter's next number, never 0 again.
    final none = _of(feed: _noSection(HomeFeedPhase.loaded));
    expect(_generations(view([a], none)), [6]);
    // A first view with no counter given starts at 0.
    expect(_generations(_of(feed: _shown([a, b]))), [0, 0]);
  });

  test('the hero takes the section named Trending ignoring case and space, '
      'else the first', () {
    final popular = _section('Popular', ['https://img.home.test/p.jpg']);
    final trending = _section(' TRENDING ', ['https://img.home.test/t.jpg']);
    final later = _section('trending', ['https://img.home.test/l.jpg']);
    final hero = homeHeroOf([popular, trending, later]);
    // Its key as the provider wrote it.
    expect(hero!.sectionKey, ' TRENDING ');
    expect(_heroTitles(hero), [' TRENDING  1']);
    expect(homeHeroOf([popular, later])!.sectionKey, 'trending');
    expect(
      homeHeroOf([
        popular,
        _section('Trendy', [null]),
      ])!.sectionKey,
      'Popular',
    );
    expect(homeHeroOf(const []), isNull);
  });

  test('the hero takes the first 7 titles with a backdrop, the first 7 with a '
      'poster when none has one, and the first 7 when none has either', () {
    const art = 'https://img.home.test/backdrop.jpg';
    // Ten titles: the 2nd, 3rd, 5th and 7th to 11th hold a backdrop; the
    // 4th's is blank, which counts as none.
    final mixed = _section('Trending', [
      null,
      art,
      art,
      '  ',
      art,
      null,
      art,
      art,
      art,
      art,
      art,
    ]);
    expect(kHomeHeroSlides, 7);
    expect(_heroTitles(homeHeroOf([mixed])), [
      'Trending 2',
      'Trending 3',
      'Trending 5',
      'Trending 7',
      'Trending 8',
      'Trending 9',
      'Trending 10',
    ]);
    // Two with a backdrop: those two, never padded with titles without one.
    final few = _section('Trending', [null, art, null, art, null]);
    expect(_heroTitles(homeHeroOf([few])), ['Trending 2', 'Trending 4']);
    // None with one: the first 7 with a poster, which stands in for it.
    final bare = _section('Trending', List<String?>.filled(9, null));
    expect(_heroTitles(homeHeroOf([bare])), [
      for (var i = 1; i <= 7; i++) 'Trending $i',
    ]);
    BrowseItem posterless(BrowseItem item, String? poster) =>
        BrowseItem(title: item.title, target: item.target, posterUrl: poster);
    final some = HomeSection('Trending', [
      for (final (i, item) in bare.items.indexed)
        i.isEven ? posterless(item, i == 0 ? null : ' ') : item,
    ]);
    expect(_heroTitles(homeHeroOf([some])), [
      for (final i in [2, 4, 6, 8]) 'Trending $i',
    ]);
    // Neither: the first 7, which the hero shows over its surface.
    final none = HomeSection('Trending', [
      for (final item in bare.items) posterless(item, null),
    ]);
    expect(_heroTitles(homeHeroOf([none])), [
      for (var i = 1; i <= 7; i++) 'Trending $i',
    ]);
    final short = _section('Trending', [null, null, null]);
    expect(_heroTitles(homeHeroOf([short])), [
      'Trending 1',
      'Trending 2',
      'Trending 3',
    ]);
  });

  test('values are equal by every field, and toString names no title or '
      'address', () {
    final section = _section('Trending', [
      'https://img.home.test/t.jpg?key=a1',
    ]);
    final items = section.items;
    final other = _section('Trending', [null]).items;
    // Each value against copies, and against one field changed at a time.
    void pins(Object value, Object copy, List<Object> changed) {
      expect(value, copy);
      expect(value.hashCode, copy.hashCode);
      for (final unlike in changed) {
        expect(value, isNot(unlike), reason: '$unlike');
      }
    }

    final hero = HomeHero(sectionKey: 'Trending', items: items);
    pins(hero, HomeHero(sectionKey: 'Trending', items: [...items]), [
      HomeHero(sectionKey: 'Popular', items: items),
      HomeHero(sectionKey: 'Trending', items: other),
      HomeHero(sectionKey: 'Trending', items: items, wide: true),
      HomeHero(
        sectionKey: 'Trending',
        items: items,
        fetchedAt: DateTime.utc(2026),
      ),
    ]);
    final rail = HomeRail(key: 'A', items: items, live: true, generation: 1);
    pins(
      rail,
      HomeRail(key: 'A', items: [...items], live: true, generation: 1),
      [
        HomeRail(key: 'B', items: items, live: true, generation: 1),
        HomeRail(key: 'A', items: other, live: true, generation: 1),
        HomeRail(key: 'A', items: items, live: false, generation: 1),
        HomeRail(key: 'A', items: items, live: true, generation: 2),
      ],
    );
    const status = HomeStatus(HomeStatusKind.check, host: 'a.test');
    pins(status, const HomeStatus(HomeStatusKind.check, host: 'a.test'), [
      const HomeStatus(HomeStatusKind.check, host: 'b.test'),
      const HomeStatus(HomeStatusKind.offline),
    ]);
    final rows = HomeRowsBody(
      providerId: alphaBase.id,
      name: 'Alpha',
      hero: hero,
      rails: [rail],
      status: status,
    );
    pins(
      rows,
      HomeRowsBody(
        providerId: alphaBase.id,
        name: 'Alpha',
        hero: hero,
        rails: [rail],
        status: status,
      ),
      [
        HomeRowsBody(
          providerId: homeCs.id,
          name: 'Alpha',
          hero: hero,
          rails: [rail],
          status: status,
        ),
        HomeRowsBody(
          providerId: alphaBase.id,
          name: 'Beta',
          hero: hero,
          rails: [rail],
          status: status,
        ),
        HomeRowsBody(
          providerId: alphaBase.id,
          name: 'Alpha',
          hero: HomeHero(sectionKey: 'Trending', items: other),
          rails: [rail],
          status: status,
        ),
        HomeRowsBody(
          providerId: alphaBase.id,
          name: 'Alpha',
          hero: hero,
          rails: const [],
          status: status,
        ),
        HomeRowsBody(
          providerId: alphaBase.id,
          name: 'Alpha',
          hero: hero,
          rails: [rail],
        ),
      ],
    );
    pins(
      const HomeFailedBody('A', FailureReason.timeout),
      const HomeFailedBody('A', FailureReason.timeout),
      [
        const HomeFailedBody('B', FailureReason.timeout),
        const HomeFailedBody('A', FailureReason.offline),
      ],
    );
    pins(
      const HomeCheckBody('A', HomeCheck('h', HostCheckState.checking)),
      const HomeCheckBody('A', HomeCheck('h', HostCheckState.checking)),
      [
        const HomeCheckBody('B', HomeCheck('h', HostCheckState.checking)),
        const HomeCheckBody('A', HomeCheck('i', HostCheckState.checking)),
        const HomeCheckBody('A', HomeCheck('h', HostCheckState.opening)),
        const HomeCheckBody(
          'A',
          HomeCheck('h', HostCheckState.checking, elsewhere: 'j'),
        ),
      ],
    );
    pins(const HomeUnavailableBody('A'), const HomeUnavailableBody('A'), [
      const HomeUnavailableBody('B'),
      const HomeEmptyBody('A'),
    ]);
    pins(const HomeEmptyBody('A'), const HomeEmptyBody('A'), [
      const HomeEmptyBody('B'),
    ]);
    pins(const HomeLoadingBody(), const HomeLoadingBody(), [
      const HomeFirstRunBody(),
      const HomeAllOffBody(),
      const HomeSelectBody(),
      const HomeNothingBody(),
      const HomeNoPageBody(),
      const HomeOffBody(),
    ]);
    pins(const HomePillNamed('A'), const HomePillNamed('A'), [
      const HomePillNamed('B'),
      const HomePillChoose(),
    ]);
    final state = HomeViewState(
      body: rows,
      pill: const HomePillNamed('Alpha'),
      continueWatching: _watched,
    );
    pins(
      state,
      HomeViewState(
        body: rows,
        pill: const HomePillNamed('Alpha'),
        continueWatching: [..._watched],
      ),
      [
        HomeViewState(
          body: const HomeLoadingBody(),
          pill: const HomePillNamed('Alpha'),
          continueWatching: _watched,
        ),
        HomeViewState(body: rows, continueWatching: _watched),
        HomeViewState(body: rows, pill: const HomePillNamed('Alpha')),
      ],
    );
    final pending = HomeProvider(
      id: alphaBase.id,
      plugin: alphaBase.plugin,
      name: 'Alpha',
      state: SearchableState.pending,
    );
    pins(const PickedProvider(alphaBase), const PickedProvider(alphaBase), [
      PickedProvider(pending),
      const PickedNothing(),
      const PickedManage(),
    ]);
    pins(const PickedNothing(), const PickedNothing(), [const PickedManage()]);

    // toString: kinds, ids, names, keys, counts, generations and a host, each
    // address cut to its host; never a title, nor an address's path or query.
    final secret = HomeSection('https://keys.home.test/s?key=k2', [
      BrowseItem(
        title: 'Secret Title',
        target: ProviderTitle(
          alphaBase.plugin,
          'https://home.test/secret/1?key=k3',
          name: 'Secret Title',
        ),
        posterUrl: 'https://img.home.test/secret.jpg?key=k4',
        backdropUrl: 'https://img.home.test/backdrop.jpg?key=k5',
        artHeaders: const {'Authorization': 'Bearer k6'},
      ),
    ]);
    final secretRows = HomeRowsBody(
      providerId: 'skystream:https://ids.home.test/p?key=k7',
      name: 'Alpha https://names.home.test/n?key=k8',
      hero: homeHeroOf([secret])!,
      rails: [
        HomeRail(
          key: secret.key,
          items: secret.items,
          live: true,
          generation: 3,
        ),
      ],
      status: const HomeStatus(HomeStatusKind.check, host: 'check.home.test'),
    );
    final texts = [
      HomeViewState(
        body: secretRows,
        pill: const HomePillNamed('Alpha https://pill.home.test/p?key=k9'),
        continueWatching: [continueItem(title: 'Secret Watched')],
      ).toString(),
      const HomeFailedBody(
        'Alpha https://failed.home.test/f?key=k10',
        FailureReason.timeout,
      ).toString(),
      const HomeCheckBody(
        'Alpha https://failed.home.test/f?key=k10',
        HomeCheck(
          'https://check.home.test/s?key=k13',
          HostCheckState.sentElsewhere,
          elsewhere: 'https://away.home.test/s?key=k14',
        ),
      ).toString(),
      const HomeUnavailableBody('https://gone.home.test/g?key=k11').toString(),
      const HomeEmptyBody('https://empty.home.test/e?key=k12').toString(),
      const PickedProvider(alphaBase).toString(),
    ];
    for (final text in texts) {
      for (final needle in [
        'Secret',
        'key=',
        'Bearer',
        '/s?',
        '/secret',
        '/p?',
        '/n?',
        '/f?',
        '/g?',
        '/e?',
      ]) {
        expect(text, isNot(contains(needle)), reason: text);
      }
    }
    expect(texts.first, allOf(contains('1'), contains('3')));
    expect(texts.first, contains('check.home.test'));
  });

  // Plan 3H (Task 3H-5; Rulings 3H-10 and 3H-12): the synced row's state.

  test('synced rows show under every body but loading, and none while '
      'loading', () {
    final film = syncedItem();
    final series = syncedItem(
      id: 1002,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 1002',
      season: 2,
      episode: 5,
    );
    final listed = _listed([film, series]);
    // Every body but loading has the rows, beside Continue watching's, as
    // its rows show (R3-69 as 3E amended it), and no slot beside a list.
    for (final (why, made) in [
      (
        'first run',
        _withSynced(
          choice: const HomeUnchosen(),
          view: _emptyView,
          feed: const HomeFeedIdle(),
          synced: listed,
          syncedExpected: true,
        ),
      ),
      (
        'select',
        _withSynced(
          choice: const HomeUnchosen(),
          feed: const HomeFeedIdle(),
          synced: listed,
          syncedExpected: true,
        ),
      ),
      (
        'None',
        _withSynced(
          choice: const HomeShowsNothing(),
          feed: const HomeFeedIdle(nothing: true),
          synced: listed,
          syncedExpected: true,
        ),
      ),
      (
        'off, the view in safe start',
        _withSynced(
          view: _safeView,
          feed: rowsFeed(),
          synced: listed,
          syncedExpected: true,
        ),
      ),
      (
        "off, the launch's safe start",
        _withSynced(
          view: _noView,
          feed: const HomeFeedIdle(),
          safeStart: true,
          synced: listed,
          syncedExpected: true,
        ),
      ),
      (
        'not available',
        _withSynced(
          feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
          synced: listed,
          syncedExpected: true,
        ),
      ),
      (
        'rows',
        _withSynced(feed: rowsFeed(), synced: listed, syncedExpected: true),
      ),
      (
        'empty',
        _withSynced(
          feed: _noSection(HomeFeedPhase.loaded),
          synced: listed,
          syncedExpected: true,
        ),
      ),
      (
        'failed',
        _withSynced(
          feed: _noSection(HomeFeedPhase.failed, failure: FailureReason.other),
          synced: listed,
          syncedExpected: true,
        ),
      ),
    ]) {
      expect(made.body, isNot(const HomeLoadingBody()), reason: why);
      expect(made.synced, [film, series], reason: why);
      expect(made.syncedReserved, isFalse, reason: why);
      expect(made.continueWatching, _watched, reason: why);
    }
    // Every loading body has none, and reserves no slot, whatever the feed
    // holds and whatever the hint says.
    for (final synced in [
      listed,
      const SyncedNotKnown(),
      const SyncedWaiting(),
      const SyncedDropped(),
    ]) {
      for (final (why, made) in [
        (
          'Continue watching not known',
          _withSynced(
            feed: rowsFeed(),
            continueWatching: _notKnown,
            synced: synced,
            syncedExpected: true,
          ),
        ),
        (
          'the feed dropped',
          _withSynced(
            feed: const HomeFeedDropped(),
            synced: synced,
            syncedExpected: true,
          ),
        ),
        (
          'nothing chosen, no view',
          _withSynced(
            choice: const HomeUnchosen(),
            view: _noView,
            feed: const HomeFeedIdle(),
            synced: synced,
            syncedExpected: true,
          ),
        ),
        (
          'None, no view',
          _withSynced(
            choice: const HomeShowsNothing(),
            view: _noView,
            feed: const HomeFeedIdle(nothing: true),
            synced: synced,
            syncedExpected: true,
          ),
        ),
        for (final phase in [
          HomeFeedPhase.restoring,
          HomeFeedPhase.waiting,
          HomeFeedPhase.loading,
        ])
          (
            'a shown feed with no section, ${phase.name}',
            _withSynced(
              feed: _noSection(phase),
              synced: synced,
              syncedExpected: true,
            ),
          ),
        (
          'the feed not following the choice yet',
          _withSynced(
            feed: const HomeFeedIdle(),
            synced: synced,
            syncedExpected: true,
          ),
        ),
      ]) {
        expect(made.body, const HomeLoadingBody(), reason: '$why, $synced');
        expect(made.synced, isEmpty, reason: '$why, $synced');
        expect(made.syncedReserved, isFalse, reason: '$why, $synced');
      }
    }
    // The defaults keep 3E's meaning: a feed signed out, and no hint.
    for (final feed in [rowsFeed(), _noSection(HomeFeedPhase.loaded)]) {
      expect(
        _of(feed: feed),
        _withSynced(feed: feed, synced: const SyncedSignedOut()),
      );
    }
  });

  test('a title Continue watching shows is left out by its history key, by '
      'its TMDB id with its kind, or by its IMDb id; a film and a series of '
      'one id are told apart; a title of the same name stays', () {
    // Left out: by its history key, the row the player wrote for it; by its
    // TMDB id with its kind, a film's `movie`, a series' `series` or
    // `anime`; by its IMDb id.
    final byKey = syncedItem(id: 11, title: 'Stand-in Film 11');
    final byFilmId = syncedItem(id: 12, title: 'Stand-in Film 12');
    final bySeriesId = syncedItem(
      id: 1013,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 1013',
    );
    final byAnimeId = syncedItem(
      id: 1014,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 1014',
    );
    final byImdb = syncedItem(
      id: 15,
      title: 'Stand-in Film 15',
      imdbId: 'tt900000015',
    );
    // Kept: a series of a film row's id, a film of a series row's key and of
    // a series row's id, a title of a row's name, IMDb ids blank on both
    // sides or none, and an id whose row is no film and no series.
    final seriesOfFilmId = syncedItem(
      id: 16,
      kind: TmdbKind.tv,
      title: 'Stand-in Series 16',
    );
    final filmOfSeriesKey = syncedItem(id: 1017, title: 'Stand-in Film 1017');
    final filmOfSeriesId = syncedItem(id: 1018, title: 'Stand-in Film 1018');
    final sameName = syncedItem(id: 19, title: 'Watched 19');
    final blankImdb = syncedItem(id: 20, title: 'Stand-in Film 20', imdbId: '');
    final spaceImdb = syncedItem(
      id: 21,
      title: 'Stand-in Film 21',
      imdbId: ' ',
    );
    final noImdb = syncedItem(id: 22, title: 'Stand-in Film 22');
    final liveId = syncedItem(id: 23, title: 'Stand-in Film 23');
    final items = [
      byKey,
      seriesOfFilmId,
      byFilmId,
      bySeriesId,
      filmOfSeriesKey,
      byAnimeId,
      filmOfSeriesId,
      byImdb,
      sameName,
      blankImdb,
      spaceImdb,
      noImdb,
      liveId,
    ];
    final watched = [
      _watchedRow('tmdb:movie:11'),
      _watchedRow('https://home.test/watched/12', tmdbId: 12),
      _watchedRow(
        'https://home.test/watched/13',
        contentType: 'series',
        tmdbId: 1013,
      ),
      _watchedRow(
        'https://home.test/watched/14',
        contentType: 'anime',
        tmdbId: 1014,
      ),
      _watchedRow('https://home.test/watched/15', imdbId: 'tt900000015'),
      _watchedRow('https://home.test/watched/16', tmdbId: 16),
      _watchedRow('tmdb:tv:1017', contentType: 'series'),
      _watchedRow(
        'https://home.test/watched/18',
        contentType: 'series',
        tmdbId: 1018,
      ),
      _watchedRow('https://home.test/watched/19', title: 'Watched 19'),
      _watchedRow('https://home.test/watched/20', imdbId: ''),
      _watchedRow('https://home.test/watched/21', imdbId: ' '),
      _watchedRow('https://home.test/watched/22'),
      _watchedRow(
        'https://home.test/watched/23',
        contentType: 'livestream',
        tmdbId: 23,
      ),
    ];
    final kept = [
      seriesOfFilmId,
      filmOfSeriesKey,
      filmOfSeriesId,
      sameName,
      blankImdb,
      spaceImdb,
      noImdb,
      liveId,
    ];
    expect(syncedRowOf(items, watched), kept);
    // Each match alone leaves its title out.
    for (final (row, gone) in [
      (watched[0], byKey),
      (watched[1], byFilmId),
      (watched[2], bySeriesId),
      (watched[3], byAnimeId),
      (watched[4], byImdb),
    ]) {
      expect(syncedRowOf(items, [row]), [
        for (final item in items)
          if (item != gone) item,
      ], reason: row.row.titleUrl);
    }
    // With no row of Continue watching, every title stays, in order.
    expect(syncedRowOf(items, const []), items);
    // The view shows the row so, beside Continue watching's rows.
    final made = _withSynced(
      feed: rowsFeed(),
      continueWatching: AsyncData(watched),
      synced: _listed(items),
    );
    expect(made.synced, kept);
    // The film of the newest pause has its place, the others are as they were.
    expect(
      [for (final each in made.continueWatching) each.row],
      [for (final each in watched) each.row],
    );
  });

  test(
    'what another device only looked into, or finished, is not in the synced '
    'row',
    () {
      expect(
        [
          for (final item in syncedRowOf([
            for (final (id, part) in [
              0.019,
              0.02,
              0.5,
              0.8499,
              0.85,
              1.0,
            ].indexed)
              syncedItem(id: id + 1, progress: part),
          ], const []))
            item.progress,
        ],
        [0.02, 0.5, 0.8499],
      );
    },
  );

  // Plan 6E, Ruling 6E-R19: the place a press goes on from, by the player's
  // rule.
  test('a card has the place of another device where that is newer, for the '
      'same film or the same episode', () {
    final here = DateTime.utc(2026, 11, 26, 10);
    final later = here.add(const Duration(hours: 1));
    final earlier = here.subtract(const Duration(hours: 1));
    ContinueWatchingItem film({int positionMs = 600000}) =>
        _watchedRow('tmdb:movie:11', positionMs: positionMs, updatedAt: here);
    ContinueWatchingItem show({int? season = 1, int? episode = 3}) =>
        _watchedRow(
          'tmdb:tv:12',
          contentType: 'series',
          season: season,
          episode: episode,
          updatedAt: here,
        );
    SyncedItem film11({DateTime? at, double progress = 0.5}) =>
        syncedItem(id: 11, progress: progress, pausedAt: at ?? later);
    SyncedItem show12({int season = 1, int episode = 3}) => syncedItem(
      id: 12,
      kind: TmdbKind.tv,
      season: season,
      episode: episode,
      pausedAt: later,
    );
    for (final (why, watched, item, elsewhere) in [
      ('a film paused later there', film(), film11(), 0.5),
      ('later here', film(), film11(at: earlier), null),
      ('at the same moment', film(), film11(at: here), null),
      // Finishing an episode stamps the next one's row, which has no place.
      (
        'a row without a place, stamped later',
        film(positionMs: 0),
        film11(at: earlier),
        0.5,
      ),
      ('barely begun there', film(), film11(progress: 0.019), null),
      ('begun there', film(), film11(progress: 0.02), 0.02),
      ('the same episode', show(), show12(), 0.5),
      ('another episode', show(), show12(episode: 4), null),
      ('another season', show(), show12(season: 2), null),
      (
        'a series whose episode nobody stored',
        show(season: null, episode: null),
        show12(),
        null,
      ),
      ('another film', film(), syncedItem(id: 13, pausedAt: later), null),
      (
        'a live channel',
        _watchedRow(
          'tmdb:movie:11',
          contentType: 'livestream',
          updatedAt: here,
        ),
        film11(),
        null,
      ),
    ]) {
      final placed = withPlacesElsewhere([watched], [item]).single;
      expect(placed.elsewhere, elsewhere, reason: why);
      expect(placed.row, watched.row, reason: why);
      if (elsewhere == null) expect(placed, watched, reason: why);
    }
    // Two pauses of one film: the list has the newest first.
    expect(
      withPlacesElsewhere(
        [film()],
        [
          film11(progress: 0.7),
          film11(at: here.add(const Duration(minutes: 1)), progress: 0.2),
        ],
      ).single.elsewhere,
      0.7,
    );
    // The view shows it, and only while the list is there.
    for (final (synced, elsewhere) in [
      (_listed([film11()]), 0.5),
      (const SyncedWaiting(), null),
      (const SyncedSignedOut(), null),
    ]) {
      final made = _withSynced(
        feed: rowsFeed(),
        continueWatching: AsyncData([film(), show()]),
        synced: synced,
      );
      expect(
        [for (final watched in made.continueWatching) watched.elsewhere],
        [elsewhere, null],
      );
    }
  });

  test('the slot is reserved when expected and the feed is not known, '
      'waiting or dropped; never while Home loads, never with rows, never '
      'when failed or signed out, never unexpected', () {
    final film = syncedItem();
    for (final (why, synced, reserved) in [
      ('not known', const SyncedNotKnown(), true),
      ('waiting', const SyncedWaiting(), true),
      ('dropped', const SyncedDropped(), true),
      ('a list with rows', _listed([film]), false),
      ('an empty list', _listed(const []), false),
      ('failed', const SyncedFailed(), false),
      ('signed out', const SyncedSignedOut(), false),
    ]) {
      // Over shown rows and over a state, as Continue watching's rows show.
      for (final feed in [rowsFeed(), _noSection(HomeFeedPhase.loaded)]) {
        expect(
          _withSynced(
            feed: feed,
            synced: synced,
            syncedExpected: true,
          ).syncedReserved,
          reserved,
          reason: '$why, expected, $feed',
        );
        expect(
          _withSynced(feed: feed, synced: synced).syncedReserved,
          isFalse,
          reason: '$why, unexpected, $feed',
        );
      }
      // Never while Home loads.
      for (final (loading, feed, continueWatching) in [
        ('Continue watching not known', rowsFeed(), _notKnown),
        ('the feed restoring', _noSection(HomeFeedPhase.restoring), _rows),
        ('the feed dropped', const HomeFeedDropped(), _rows),
      ]) {
        expect(
          _withSynced(
            feed: feed,
            continueWatching: continueWatching,
            synced: synced,
            syncedExpected: true,
          ).syncedReserved,
          isFalse,
          reason: '$why, $loading',
        );
      }
    }
    // A list that lands with none left after Continue watching's titles: no
    // row, and no slot.
    final none = _withSynced(
      feed: rowsFeed(),
      continueWatching: AsyncData([_watchedRow('tmdb:movie:1')]),
      synced: _listed([film]),
      syncedExpected: true,
    );
    expect([none.synced, none.syncedReserved], [isEmpty, false]);
  });

  test('the synced feed never holds the skeleton: Home shows its rows while '
      'the feed is not known', () {
    final rows = rowsFeed();
    for (final synced in [
      const SyncedNotKnown(),
      const SyncedWaiting(),
      const SyncedDropped(),
      const SyncedFailed(),
      const SyncedSignedOut(),
    ]) {
      final waits = synced is! SyncedFailed && synced is! SyncedSignedOut;
      for (final expected in [false, true]) {
        expect(
          _withSynced(feed: rows, synced: synced, syncedExpected: expected),
          HomeViewState(
            body: _rowsOf(rows),
            pill: const HomePillNamed('Alpha'),
            continueWatching: _watched,
            syncedReserved: expected && waits,
          ),
          reason: '$synced, expected: $expected',
        );
        // A state too: None, with Continue watching's rows.
        expect(
          _withSynced(
            choice: const HomeShowsNothing(),
            feed: const HomeFeedIdle(nothing: true),
            synced: synced,
            syncedExpected: expected,
          ).body,
          const HomeNothingBody(),
          reason: '$synced, expected: $expected, None',
        );
      }
    }
  });

  test("None with synced rows and no Continue watching row keeps None's "
      'body, the rows beside it', () {
    final film = syncedItem();
    HomeViewState none(SyncedProgressState synced, {bool expected = false}) =>
        _withSynced(
          choice: const HomeShowsNothing(),
          feed: const HomeFeedIdle(nothing: true),
          continueWatching: const AsyncData([]),
          synced: synced,
          syncedExpected: expected,
        );
    expect(
      none(_listed([film])),
      HomeViewState(
        body: const HomeNothingBody(),
        pill: const HomePillChoose(),
        synced: [film],
      ),
    );
    // Beside a reserved slot too: None's body, its state the screen's to
    // hold back while the slot waits (M16).
    expect(
      none(const SyncedNotKnown(), expected: true),
      const HomeViewState(
        body: HomeNothingBody(),
        pill: HomePillChoose(),
        syncedReserved: true,
      ),
    );
    // With Continue watching's rows, both rows beside it.
    expect(
      _withSynced(
        choice: const HomeShowsNothing(),
        feed: const HomeFeedIdle(nothing: true),
        synced: _listed([film]),
      ),
      HomeViewState(
        body: const HomeNothingBody(),
        pill: const HomePillChoose(),
        continueWatching: _watched,
        synced: [film],
      ),
    );
  });

  test('equal by both new fields; the toString names the synced count and '
      'the reservation and no title', () {
    final film = syncedItem(
      title: 'Secret Film',
      posterUrl: 'https://img.home.test/secret.jpg?key=k20',
    );
    final series = syncedItem(
      id: 1002,
      kind: TmdbKind.tv,
      title: 'Secret Series',
      season: 1,
      episode: 2,
    );
    const body = HomeEmptyBody('Alpha');
    final state = HomeViewState(body: body, synced: [film, series]);
    expect(state, HomeViewState(body: body, synced: [film, series]));
    expect(
      state.hashCode,
      HomeViewState(body: body, synced: [film, series]).hashCode,
    );
    for (final unlike in [
      HomeViewState(body: body, synced: [film]),
      HomeViewState(body: body, synced: [series, film]),
      HomeViewState(body: body, synced: [film, series], syncedReserved: true),
      const HomeViewState(body: body),
    ]) {
      expect(state, isNot(unlike), reason: '$unlike');
    }
    const reserved = HomeViewState(body: body, syncedReserved: true);
    expect(reserved, const HomeViewState(body: body, syncedReserved: true));
    expect(
      reserved.hashCode,
      const HomeViewState(body: body, syncedReserved: true).hashCode,
    );
    expect(reserved, isNot(const HomeViewState(body: body)));
    // The defaults, 3E's view: no synced row and no slot.
    expect(
      [
        const HomeViewState(body: body).synced,
        const HomeViewState(body: body).syncedReserved,
      ],
      [isEmpty, false],
    );
    // toString: the count and the reservation; never a title, nor an
    // address's path or query.
    final text = HomeViewState(
      body: body,
      continueWatching: [continueItem(title: 'Secret Watched')],
      synced: [film, series],
      syncedReserved: true,
    ).toString();
    expect(text, allOf(contains('synced: 2'), contains('reserved: true')));
    expect(
      HomeViewState(body: body, synced: [film]).toString(),
      allOf(contains('synced: 1'), contains('reserved: false')),
    );
    for (final needle in ['Secret', 'key=', '/secret']) {
      expect(text, isNot(contains(needle)), reason: text);
    }
  });

  // Plan 3H (Task 3H-5; Ruling 3H-12; M16): where a TV's focus enters the
  // synced row.

  test('None with synced rows alone, or a reserved slot alone, enters '
      'home-synced.0; with Continue watching, home-continue.0; with neither, '
      'home-explore-titles', () {
    final film = syncedItem();
    const none = HomeNothingBody();
    for (final (why, view, stop) in [
      (
        'synced rows alone',
        HomeViewState(body: none, pill: const HomePillChoose(), synced: [film]),
        'home-synced.0',
      ),
      (
        'a reserved slot alone',
        const HomeViewState(
          body: none,
          pill: HomePillChoose(),
          syncedReserved: true,
        ),
        'home-synced.0',
      ),
      (
        'Continue watching and synced rows',
        HomeViewState(
          body: none,
          continueWatching: [continueItem()],
          synced: [film],
        ),
        'home-continue.0',
      ),
      (
        'Continue watching and a reserved slot',
        HomeViewState(
          body: none,
          continueWatching: [continueItem()],
          syncedReserved: true,
        ),
        'home-continue.0',
      ),
      (
        'neither',
        const HomeViewState(body: none, pill: HomePillChoose()),
        'home-explore-titles',
      ),
    ]) {
      expect(homeEntryStopOf(view), stop, reason: why);
    }
    // None's views as homeViewStateOf makes them: a list landing with rows
    // shows them alone, entered on home-synced.0, as a reserved slot is; one
    // landing empty, or a feed that signs out or fails, brings None's own
    // first stop, Explore titles (M16).
    for (final (why, synced, expected, stop) in [
      ('a list with rows', _listed([film]), false, 'home-synced.0'),
      ('reserved, not known', const SyncedNotKnown(), true, 'home-synced.0'),
      ('reserved, waiting', const SyncedWaiting(), true, 'home-synced.0'),
      ('reserved, dropped', const SyncedDropped(), true, 'home-synced.0'),
      (
        'not known, unexpected',
        const SyncedNotKnown(),
        false,
        'home-explore-titles',
      ),
      ('an empty list', _listed(const []), true, 'home-explore-titles'),
      ('signed out', const SyncedSignedOut(), true, 'home-explore-titles'),
      ('failed', const SyncedFailed(), true, 'home-explore-titles'),
    ]) {
      final view = _withSynced(
        choice: const HomeShowsNothing(),
        feed: const HomeFeedIdle(nothing: true),
        continueWatching: const AsyncData([]),
        synced: synced,
        syncedExpected: expected,
      );
      expect(homeEntryStopOf(view), stop, reason: why);
    }
    // Every other body keeps its own first stop beside synced rows or a
    // reserved slot.
    for (final (why, body, stop) in [
      ('rows', _rowsOf(rowsFeed()), 'home-hero.art'),
      ('loading', const HomeLoadingBody(), 'home-hero.art'),
      ('first run', const HomeFirstRunBody(), 'home-add-repository'),
      ('all off', const HomeAllOffBody(), 'home-go-extensions'),
      ('select', const HomeSelectBody(), 'home-select-provider'),
      (
        'unavailable',
        const HomeUnavailableBody('Alpha'),
        'home-choose-provider',
      ),
      ('empty', const HomeEmptyBody('Alpha'), 'home-choose-provider'),
      (
        'a check',
        HomeCheckBody('Alpha', checkWanted('check.home.test')!),
        'home-verify',
      ),
      (
        'offline',
        const HomeFailedBody('Alpha', FailureReason.offline),
        'home-retry',
      ),
      ('off', const HomeOffBody(), null),
    ]) {
      expect(
        homeEntryStopOf(HomeViewState(body: body, synced: [film])),
        stop,
        reason: '$why, synced rows',
      );
      expect(
        homeEntryStopOf(HomeViewState(body: body, syncedReserved: true)),
        stop,
        reason: '$why, a reserved slot',
      );
    }
  });

  test("a remembered home-synced.<i> past the row's end gives "
      'home-synced.0', () {
    final three = [
      for (var id = 1; id <= 3; id++)
        syncedItem(id: id, title: 'Stand-in Film $id'),
    ];
    final rows = HomeViewState(
      body: _rowsOf(rowsFeed()),
      pill: const HomePillNamed('Alpha'),
      synced: three,
    );
    for (final remembered in ['home-synced.3', 'home-synced.9']) {
      expect(
        homeEntryStopOf(rows, remembered: remembered),
        'home-synced.0',
        reason: remembered,
      );
    }
    // A card still there is InitialFocus's own to bring back, and anything
    // else leaves the body's own first stop.
    for (final remembered in [
      'home-synced.0',
      'home-synced.2',
      'home-synced',
      'home-synced.band',
      'home-continue.0',
    ]) {
      expect(
        homeEntryStopOf(rows, remembered: remembered),
        'home-hero.art',
        reason: remembered,
      );
    }
    // A row with no card, none listed or its slot reserved, brings none
    // back.
    for (final view in [
      HomeViewState(body: _rowsOf(rowsFeed())),
      HomeViewState(body: _rowsOf(rowsFeed()), syncedReserved: true),
    ]) {
      expect(
        homeEntryStopOf(view, remembered: 'home-synced.4'),
        'home-hero.art',
        reason: '$view',
      );
    }
    // Above a state the same: None with the row alone, and off.
    for (final body in [const HomeNothingBody(), const HomeOffBody()]) {
      expect(
        homeEntryStopOf(
          HomeViewState(body: body, synced: three),
          remembered: 'home-synced.5',
        ),
        'home-synced.0',
        reason: '$body',
      );
    }
    // The row shows its first kSyncedMaxItems cards: a card past them is
    // past its end.
    final many = HomeViewState(
      body: _rowsOf(rowsFeed()),
      synced: [
        for (var id = 1; id <= kSyncedMaxItems + 5; id++) syncedItem(id: id),
      ],
    );
    expect(
      homeEntryStopOf(many, remembered: 'home-synced.${kSyncedMaxItems - 1}'),
      'home-hero.art',
    );
    expect(
      homeEntryStopOf(many, remembered: 'home-synced.$kSyncedMaxItems'),
      'home-synced.0',
    );
  });

  test("syncedPlaceOf: the title's index among the rows shown, else the card "
      'at that place, else 0', () {
    final rows = [
      syncedItem(id: 4, title: 'Stand-in Film 4'),
      syncedItem(id: 1),
      syncedItem(id: 3, kind: TmdbKind.tv, title: 'Stand-in Series 3'),
    ];
    // By the title's history key, wherever it is now, whatever its old place.
    expect(syncedPlaceOf(rows, title: 'tmdb:movie:1', index: 2), 1);
    expect(syncedPlaceOf(rows, title: 'tmdb:tv:3', index: 0), 2);
    expect(syncedPlaceOf(rows, title: 'tmdb:movie:4', index: 9), 0);
    // A film and a series of one id are two titles: the film 3 isn't here.
    expect(syncedPlaceOf(rows, title: 'tmdb:movie:3', index: 1), 1);
    // The title gone, or not known: the card now at its place, else the first.
    expect(syncedPlaceOf(rows, title: 'tmdb:movie:2', index: 2), 2);
    expect(syncedPlaceOf(rows, title: null, index: 1), 1);
    expect(syncedPlaceOf(rows, title: 'tmdb:movie:2', index: 3), 0);
    // Only the rows shown count: a title past them is gone.
    final many = [
      for (var id = kSyncedMaxItems + 5; id >= 1; id--) syncedItem(id: id),
    ];
    expect(syncedPlaceOf(many, title: 'tmdb:movie:1', index: 4), 4);
    expect(
      syncedPlaceOf(many, title: 'tmdb:movie:6', index: 4),
      kSyncedMaxItems - 1,
    );
    expect(syncedPlaceOf(many, title: 'tmdb:movie:2', index: 20), 0);
    // By the key, never by name: two titles of one name are two cards.
    final named = [
      syncedItem(id: 7, title: 'One Name'),
      syncedItem(id: 8, title: 'One Name'),
    ];
    expect(syncedPlaceOf(named, title: 'tmdb:movie:8', index: 0), 1);
  });

  test('syncedCardOf reads home-synced.<i> alone', () {
    expect(syncedCardOf('home-synced.0'), 0);
    expect(syncedCardOf('home-synced.12'), 12);
    for (final other in [
      'home-synced',
      'home-synced.band',
      'home-synced.end',
      'home-synced.',
      'home-synced.1.2',
      'home-synced.x',
      'home-continue.1',
      'home-row.0.1',
      null,
    ]) {
      expect(syncedCardOf(other), isNull, reason: '$other');
    }
  });

  group('"For you"', () {
    final two = [suggestion(1), suggestion(2)];
    HomeViewState withForYou(
      List<ForYouTitle>? forYou, {
      HomeChoiceState? choice,
      HomeFeedState? feed,
    }) => homeViewStateOf(
      choice: choice ?? _chosen,
      view: _view,
      feed: feed ?? rowsFeed(),
      continueWatching: _rows,
      forYou: forYou,
    );

    test('Home waits for it as for Continue watching, and shows it over every '
        'body but loading', () {
      expect(withForYou(null).body, isA<HomeLoadingBody>());
      expect(withForYou(two).forYou, two);
      expect(withForYou(two, choice: const HomeShowsNothing()).forYou, two);
      final restoring = withForYou(
        two,
        feed: HomeFeedShown(
          providerId: alphaBase.id,
          name: alphaBase.name,
          provider: alphaBase,
          phase: HomeFeedPhase.restoring,
        ),
      );
      expect(restoring.body, isA<HomeLoadingBody>());
      expect(restoring.forYou, isEmpty);
    });

    test('two states with other titles are not equal', () {
      expect(withForYou(two), withForYou([...two]));
      expect(withForYou(two).hashCode, withForYou([...two]).hashCode);
      expect(withForYou(two), isNot(withForYou([two.first])));
    });

    test(
      "a TV's focus enters it where it is the first row there is, and on its "
      'first card when the one it was on is gone',
      () {
        expect(
          homeEntryStopOf(
            HomeViewState(body: const HomeNothingBody(), forYou: two),
          ),
          'home-for-you.0',
        );
        final film = syncedItem();
        expect(
          homeEntryStopOf(
            HomeViewState(
              body: const HomeNothingBody(),
              synced: [film],
              forYou: two,
            ),
          ),
          'home-synced.0',
        );
        final rows = HomeViewState(body: _rowsOf(rowsFeed()), forYou: two);
        expect(
          homeEntryStopOf(rows, remembered: 'home-for-you.2'),
          'home-for-you.0',
        );
        // One that is there is brought back by itself.
        expect(
          homeEntryStopOf(rows, remembered: 'home-for-you.1'),
          'home-hero.art',
        );
        expect(
          homeEntryStopOf(
            HomeViewState(body: _rowsOf(rowsFeed())),
            remembered: 'home-for-you.1',
          ),
          'home-hero.art',
        );
      },
    );
  });
}
