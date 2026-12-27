// Plan 3F, Task 3F-8 (Ruling 3F-14; Rulings 3F-10, 3F-17 and 3F-36; Task
// 3F-6's review, C1): Explore's controller. It listens to Explore's feed,
// never watching it, and makes Explore's view state of each feed state; its
// actions reach the feed for the mode shown at once, a draft's parts each
// once and only when they differ, and View all opens the row's grid.
//
// - Most cases run over exploreScreenOverrides: the feed held at what the
//   case gives (FixedExploreFeed), which notes each call, a FakeNavigator,
//   and the app's language, English.
// - The asks, the draft's languages and the generations run over the real
//   feed, on the app's own clients over a scripted network
//   (exploreClientOverrides) and preferences in memory: what the clients
//   sent is the script's log.
// - The controller shows a state heard after its build once the microtasks
//   queued then have run, so a case lets them run before it reads a view.
// - Retry from the offline page (Ruling 3F-55) runs over the real feed: the
//   page is back in Retry's own turn.
//
// Every title, id, host and address is made up, and so is the one TMDB key,
// which no case prints.
@Timeout(Duration(seconds: 60))
library;

import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListSectionGrid,
        AniListTitle,
        MultimediaContentType,
        TmdbKind,
        TmdbListGrid,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AniListMedia,
        AniListSection,
        AniListTitleLanguage,
        PrefKeys,
        Preferences,
        TmdbList;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_items.dart';
import 'package:skystream/common/metadata/explore_row_titles.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/device_network.dart'
    show deviceNetworkProvider;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/fake_connection.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import '../title/support/network_fakes.dart';
import 'support/explore_fakes.dart';

final _l10n = AppLocalizationsEn();

/// Each build, change and dispose of Explore's feed and controller, as a
/// ProviderObserver sees them: a provider's first build (`build`), a change
/// of its value, a rebuild's included (`update`), and its disposers run, a
/// rebuild's first (`dispose`).
final class _Seen extends ProviderObserver {
  final events = <({String provider, String kind})>[];

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) =>
      _note(context, 'build');

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) => _note(context, 'update');

  @override
  void didDisposeProvider(ProviderObserverContext context) =>
      _note(context, 'dispose');

  void _note(ProviderObserverContext context, String kind) {
    final name = context.provider.name;
    if (name == 'exploreFeedProvider' || name == 'exploreControllerProvider') {
      events.add((provider: name!, kind: kind));
    }
  }

  /// The kinds of [provider]'s events, in order.
  List<String> kindsOf(String provider) => [
    for (final event in events)
      if (event.provider == provider) event.kind,
  ];
}

/// A container of [overrides], disposed at the case's end.
ProviderContainer _container(
  List<Override> overrides, {
  List<ProviderObserver> observers = const [],
}) {
  final container = ProviderContainer(
    overrides: overrides,
    observers: observers,
  );
  addTearDown(container.dispose);
  return container;
}

/// A container of the real feed on [script]'s network, over [preferences],
/// fresh ones unless a case gives them, with a FakeNavigator, [navigator]
/// when a case gives one, and the app in English.
Future<ProviderContainer> _realContainer(
  ExploreScript script, {
  Preferences? preferences,
  FakeNavigator? navigator,
}) async {
  final given = preferences ?? await testPreferences();
  return _container([
    ...exploreClientOverrides(script),
    preferencesProvider.overrideWithValue(given),
    appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
    appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
  ]);
}

/// Explore shows, in [container]: a listener on the controller, which keeps
/// it, as Explore's screen does. Its states, the first included, in order.
List<ExploreViewState> _shown(ProviderContainer container) {
  final states = <ExploreViewState>[];
  container.listen<ExploreViewState>(
    exploreControllerProvider,
    (_, next) => states.add(next),
    fireImmediately: true,
  );
  return states;
}

/// The controller in [container].
ExploreController _controller(ProviderContainer container) =>
    container.read(exploreControllerProvider.notifier);

/// The feed held for a case ([FixedExploreFeed]).
FixedExploreFeed _fixed(ProviderContainer container) =>
    container.read(exploreFeedProvider.notifier) as FixedExploreFeed;

/// The real feed's state in [container], as it stands.
ExploreFeedLive _live(ProviderContainer container) =>
    container.read(exploreFeedProvider) as ExploreFeedLive;

/// The body of the view the controller in [container] shows now.
ExploreBody _bodyOf(ProviderContainer container) =>
    container.read(exploreControllerProvider).body;

/// The page [view] shows.
ExplorePage _pageOf(ExploreViewState view) => view.body as ExplorePage;

/// Lets what is in flight land: the microtasks, and the zero-time timers,
/// a few turns.
Future<void> _settle(WidgetTester tester) async {
  for (var turn = 0; turn < 10; turn++) {
    await tester.pump(Duration.zero);
  }
}

/// Row [index] as a row not asked yet, or asked, reads: loading.
ExploreRowView _loading(int index) =>
    ExploreRowView(index: index, status: ExploreRowStatus.loading);

/// [count] rows, each loading but those [rows] gives by their index.
List<ExploreRowView> _rowsOf(
  int count, [
  Map<int, ExploreRowView> rows = const {},
]) => [
  for (var index = 0; index < count; index++) rows[index] ?? _loading(index),
];

/// TMDB's genre the cases filter by, made up.
const _action = ExploreGenre('28', 'Made-up Action');

/// The filters most TMDB cases start from.
const _filters = ExploreFilters(genre: _action, year: 2020, rating: 7);

/// The requests in [script]'s log sent to [service] at [path].
int _sent(ExploreScript script, ExploreService service, String path) => script
    .asked
    .where((ask) => ask.service == service && ask.path == path)
    .length;

void main() {
  testWidgets('the controller listens to the feed and never watches it, and '
      'its state follows each feed state', (tester) async {
    final seen = _Seen();
    final container = _container(exploreScreenOverrides(), observers: [seen]);
    final states = _shown(container);
    final feed = _fixed(container);

    // Every row and the hero not asked yet: each reads as loading.
    expect(states, [
      ExploreViewState(
        mode: ExploreMode.tmdb,
        filters: const ExploreFilters(),
        language: 'en-US',
        titleLanguage: AniListTitleLanguage.english,
        chips: const [],
        body: ExplorePage(
          hero: const ExploreHeroView(loading: true),
          rows: _rowsOf(8),
          feedGeneration: 1,
        ),
      ),
    ]);

    // Row 1 lands, and the hero: a TMDB slide is its title in en-US, the
    // list's backdrop, the details' logo and genres, its year and its rating.
    final film = exploreFilm(5);
    const logo = 'https://image.tmdb.explore.test/t/p/w500/logo-5.png';
    feed.emit(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          hero: ExploreHeroShown([
            ExploreTmdbSlide(
              item: film,
              logoUrl: logo,
              genres: const ['Made-up drama', 'Made-up comedy'],
            ),
          ]),
          rows: {
            0: ExploreRowShown([ExploreTmdbItem(film)]),
          },
        ),
      ),
    );
    await _settle(tester);
    expect(
      states.last,
      ExploreViewState(
        mode: ExploreMode.tmdb,
        filters: const ExploreFilters(),
        language: 'en-US',
        titleLanguage: AniListTitleLanguage.english,
        chips: const [],
        body: ExplorePage(
          hero: const ExploreHeroView(
            loading: false,
            slides: [
              ExploreSlideView(
                target: TmdbTitle(TmdbKind.movie, 5, name: 'Made-up film 5'),
                title: 'Made-up film 5',
                type: MultimediaContentType.movie,
                logoUrl: logo,
                genres: ['Made-up drama', 'Made-up comedy'],
                year: 2024,
                rating: 7.5,
              ),
            ],
          ),
          rows: _rowsOf(8, {
            0: ExploreRowView(
              index: 0,
              status: ExploreRowStatus.shown,
              items: [tmdbBrowseItemOf(film)],
            ),
          }),
          feedGeneration: 1,
        ),
      ),
    );

    // Anime mode, its titles in romaji: its filters and chips, its rows, and
    // its slides, each on its fanart, else its banner, with up to three
    // genres and no rating.
    const fanart = 'https://art.anizip.explore.test/fanart/7.jpg';
    const banner = 'https://img.anilist.explore.test/banner/9.jpg';
    const bannered = AniListMedia(
      id: 9,
      titleEnglish: 'Made-up anime 9',
      titleRomaji: 'Meido appu 9',
      bannerUrl: banner,
      format: 'MOVIE',
      genres: ['Drama'],
    );
    feed.emit(
      exploreLive(
        mode: ExploreMode.anime,
        titleLanguage: AniListTitleLanguage.romaji,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          filters: const ExploreFilters(year: 2021),
          hero: ExploreHeroShown([
            ExploreAniListSlide(media: exploreAnime(7), fanartUrl: fanart),
            const ExploreAniListSlide(media: bannered),
          ]),
          rows: {
            0: exploreAnimeRow(2, from: 7),
            1: const ExploreRowFailed(FailureReason.offline),
            2: const ExploreRowEmpty(),
          },
        ),
      ),
    );
    await _settle(tester);
    expect(
      states.last,
      ExploreViewState(
        mode: ExploreMode.anime,
        filters: const ExploreFilters(year: 2021),
        language: 'en-US',
        titleLanguage: AniListTitleLanguage.romaji,
        chips: const [
          ExploreYearChip(2021),
          ExploreTitleLanguageChip(AniListTitleLanguage.romaji),
        ],
        body: ExplorePage(
          hero: const ExploreHeroView(
            loading: false,
            slides: [
              ExploreSlideView(
                target: AniListTitle(7, name: 'Meido appu 7'),
                title: 'Meido appu 7',
                type: MultimediaContentType.anime,
                backdropUrl: fanart,
                genres: ['Action', 'Drama', 'Comedy'],
                year: 2024,
              ),
              ExploreSlideView(
                target: AniListTitle(9, name: 'Meido appu 9'),
                title: 'Meido appu 9',
                type: MultimediaContentType.movie,
                backdropUrl: banner,
                genres: ['Drama'],
              ),
            ],
          ),
          rows: _rowsOf(6, {
            0: ExploreRowView(
              index: 0,
              status: ExploreRowStatus.shown,
              items: [
                aniListBrowseItemOf(
                  exploreAnime(7),
                  AniListTitleLanguage.romaji,
                ),
                aniListBrowseItemOf(
                  exploreAnime(8),
                  AniListTitleLanguage.romaji,
                ),
              ],
            ),
            1: const ExploreRowView(
              index: 1,
              status: ExploreRowStatus.failed,
              reason: FailureReason.offline,
            ),
            2: const ExploreRowView(index: 2, status: ExploreRowStatus.empty),
          }),
          feedGeneration: 2,
        ),
      ),
    );

    // A drop holds each mode's filters alone: the page as it was, every row
    // and the hero loading again, until the feed is built again.
    feed.emit(
      const ExploreFeedDropped(
        tmdbFilters: ExploreFilters(),
        animeFilters: ExploreFilters(year: 2021),
      ),
    );
    await _settle(tester);
    expect(
      states.last,
      ExploreViewState(
        mode: ExploreMode.anime,
        filters: const ExploreFilters(year: 2021),
        language: 'en-US',
        titleLanguage: AniListTitleLanguage.romaji,
        chips: const [
          ExploreYearChip(2021),
          ExploreTitleLanguageChip(AniListTitleLanguage.romaji),
        ],
        body: ExplorePage(
          hero: const ExploreHeroView(loading: true),
          rows: _rowsOf(6),
          feedGeneration: 2,
        ),
      ),
    );

    // Built again: its new generation.
    feed.emit(
      exploreLive(
        mode: ExploreMode.anime,
        titleLanguage: AniListTitleLanguage.romaji,
        tmdb: exploreModeFeed(ExploreMode.tmdb, generation: 3),
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 4,
          filters: const ExploreFilters(year: 2021),
        ),
      ),
    );
    await _settle(tester);
    expect(_pageOf(states.last).feedGeneration, 4);

    // The values of one turn make one view, of the last.
    final heard = states.length;
    feed
      ..emit(
        exploreLive(tmdb: exploreModeFeed(ExploreMode.tmdb, generation: 5)),
      )
      ..emit(exploreLive());
    await _settle(tester);
    expect(states, hasLength(heard + 1));
    expect(states.last, states.first);

    // One build, its listen keeping it current: a rebuild runs the disposers
    // first, and none ran; and the feed was built once, never again.
    final kinds = seen.kindsOf('exploreControllerProvider');
    expect(kinds.where((kind) => kind == 'build'), hasLength(1));
    expect(kinds, isNot(contains('dispose')));
    expect(
      kinds.where((kind) => kind == 'update'),
      hasLength(states.length - 1),
    );
    expect(
      seen.kindsOf('exploreFeedProvider').where((kind) => kind == 'build'),
      hasLength(1),
    );
  });

  testWidgets('TMDB with a usable key is ExplorePage, a missing key '
      'ExploreNeedsKey, and a refused one ExploreNeedsKey(refused)', (
    tester,
  ) async {
    final container = _container(exploreScreenOverrides());
    _shown(container);
    final feed = _fixed(container);
    expect(_bodyOf(container), isA<ExplorePage>());

    feed.emit(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.missing),
      ),
    );
    await _settle(tester);
    expect(_bodyOf(container), const ExploreNeedsKey(refused: false));

    feed.emit(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.refused),
      ),
    );
    await _settle(tester);
    expect(_bodyOf(container), const ExploreNeedsKey(refused: true));

    // A key given again, and Retry's rows.
    feed.emit(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, rows: {0: exploreTmdbRow(3)}),
      ),
    );
    await _settle(tester);
    expect(
      _bodyOf(container),
      isA<ExplorePage>().having(
        (page) => page.rows.first.status,
        'row 1',
        ExploreRowStatus.shown,
      ),
    );
  });

  testWidgets('Anime mode never needs a key', (tester) async {
    final container = _container(
      exploreScreenOverrides(
        state: exploreLive(
          mode: ExploreMode.anime,
          tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.missing),
        ),
      ),
    );
    _shown(container);
    final feed = _fixed(container);
    // TMDB's key missing, or refused, is TMDB's alone.
    expect(_bodyOf(container), isA<ExplorePage>());
    feed.emit(
      exploreLive(
        mode: ExploreMode.anime,
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.refused),
      ),
    );
    await _settle(tester);
    expect(_bodyOf(container), isA<ExplorePage>());
    // Nor does Anime's own feed read as needing one, whatever its key says.
    for (final key in [ExploreKeyState.missing, ExploreKeyState.refused]) {
      feed.emit(
        exploreLive(
          mode: ExploreMode.anime,
          anime: exploreModeFeed(ExploreMode.anime, generation: 2, key: key),
        ),
      );
      await _settle(tester);
      expect(_bodyOf(container), isA<ExplorePage>(), reason: key.name);
      expect(
        exploreEntryStopOf(container.read(exploreControllerProvider)),
        'explore-hero.art',
      );
    }
  });

  testWidgets('every row failed is ExploreFailed, offline when any was '
      'offline', (tester) async {
    final container = _container(exploreScreenOverrides());
    _shown(container);
    final feed = _fixed(container);
    const other = ExploreRowFailed(FailureReason.other);
    const offline = ExploreRowFailed(FailureReason.offline);

    Future<ExploreBody> bodyOf(ExploreFeedLive state) async {
      feed.emit(state);
      await _settle(tester);
      return _bodyOf(container);
    }

    ExploreFeedLive tmdb(Map<int, ExploreRowLoad> rows) => exploreLive(
      tmdb: exploreModeFeed(ExploreMode.tmdb, every: other, rows: rows),
    );

    // Every TMDB row failed.
    expect(await bodyOf(tmdb({})), const ExploreFailed(FailureReason.other));
    // One of them offline.
    expect(
      await bodyOf(tmdb({3: offline})),
      const ExploreFailed(FailureReason.offline),
    );
    // One row not failed is the page: loading, or not asked yet. An empty one
    // goes, and doesn't count (plan 3S, decision 17).
    for (final load in const [ExploreRowLoading(), ExploreRowIdle()]) {
      expect(
        await bodyOf(tmdb({7: load})),
        isA<ExplorePage>(),
        reason: '$load',
      );
    }
    expect(
      await bodyOf(tmdb({7: const ExploreRowEmpty()})),
      const ExploreFailed(FailureReason.other),
    );
    expect(await bodyOf(tmdb({0: exploreTmdbRow(1)})), isA<ExplorePage>());

    // Anime's rows likewise.
    expect(
      await bodyOf(
        exploreLive(
          mode: ExploreMode.anime,
          anime: exploreModeFeed(
            ExploreMode.anime,
            generation: 2,
            every: other,
            rows: {5: offline},
          ),
        ),
      ),
      const ExploreFailed(FailureReason.offline),
    );
    expect(
      await bodyOf(
        exploreLive(
          mode: ExploreMode.anime,
          anime: exploreModeFeed(
            ExploreMode.anime,
            generation: 2,
            every: other,
          ),
        ),
      ),
      const ExploreFailed(FailureReason.other),
    );
  });

  testWidgets('a page that failed says that the device is offline when it is '
      '(plan 3I, decision 22): it stays as it was until the answer is here, '
      'asks once while more rows fail, and once more after a Retry', (
    tester,
  ) async {
    final device = FakeConnection()
      ..holds = true
      ..use();
    final container = _container(exploreScreenOverrides());
    _shown(container);
    final feed = _fixed(container);
    const offline = ExploreRowFailed(FailureReason.offline);
    ExploreFeedLive failing(int rows) => exploreLive(
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        rows: {for (var index = 0; index < rows; index++) index: offline},
      ),
    );
    Future<ExploreBody> show(ExploreFeedLive state) async {
      feed.emit(state);
      await _settle(tester);
      return _bodyOf(container);
    }

    final before = await show(exploreLive());
    expect(before, isA<ExplorePage>());
    expect(await show(failing(1)), before);
    expect(await show(failing(3)), before);
    expect(device.asks, 1);
    device.land(offline: true);
    await _settle(tester);
    expect(
      _bodyOf(container),
      const ExploreFailed(FailureReason.offline, offline: true),
    );
    // More rows fail: said already.
    expect(
      await show(failing(4)),
      const ExploreFailed(FailureReason.offline, offline: true),
    );
    expect(device.asks, 1);

    // A Retry: its rows load, then fail again, and the device is asked anew.
    expect(
      await show(
        exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            rows: {0: const ExploreRowLoading()},
          ),
        ),
      ),
      isA<ExplorePage>(),
    );
    await show(failing(1));
    expect(device.asks, 2);
    // The other source, before the answer: the answer is nobody's there.
    expect(
      await show(exploreLive(mode: ExploreMode.anime)),
      isA<ExplorePage>(),
    );
    device.land(offline: true);
    await _settle(tester);
    expect(_bodyOf(container), isA<ExplorePage>());
    await show(failing(1));
    device.land(offline: false);
    await _settle(tester);
    expect(_bodyOf(container), const ExploreFailed(FailureReason.offline));
  });

  testWidgets(
    'a page that had failed before Explore came back says so at once',
    (tester) async {
      final device = FakeConnection()
        ..holds = true
        ..use();
      final container = _container(
        exploreScreenOverrides(
          state: exploreLive(
            tmdb: exploreModeFeed(
              ExploreMode.tmdb,
              every: const ExploreRowFailed(FailureReason.offline),
            ),
          ),
        ),
      );
      _shown(container);
      expect(_bodyOf(container), const ExploreFailed(FailureReason.offline));
      device.land(offline: true);
      await _settle(tester);
      expect(
        _bodyOf(container),
        const ExploreFailed(FailureReason.offline, offline: true),
      );
    },
  );

  /// Explore over the feed at [state], on a device whose network is [network].
  (ProviderContainer, FakeNetwork) offlineRig(
    ExploreFeedLive state,
    FakeNetwork network,
  ) {
    final container = _container([
      ...exploreScreenOverrides(state: state),
      deviceNetworkProvider.overrideWithValue(network),
    ]);
    _shown(container);
    return (container, network);
  }

  const unreached = ExploreRowFailed(FailureReason.offline);
  ExploreFeedLive failed() =>
      exploreLive(tmdb: exploreModeFeed(ExploreMode.tmdb, every: unreached));
  ExploreFeedLive someFailed(int rows) => exploreLive(
    tmdb: exploreModeFeed(
      ExploreMode.tmdb,
      every: ExploreRowShown([ExploreTmdbItem(exploreFilm(3))]),
      rows: {for (var index = 1; index <= rows; index++) index: unreached},
    ),
  );

  testWidgets('with no connection the page that failed, or whose rows did, '
      'loads again by itself once the network is back', (tester) async {
    for (final state in [failed(), someFailed(2)]) {
      final device = FakeConnection()
        ..offline = true
        ..use();
      final (container, network) = offlineRig(
        exploreLive(),
        FakeNetwork()..say(isUp: false),
      );
      await _settle(tester);
      expect(network.listening, 0);

      final feed = _fixed(container)..emit(state);
      await _settle(tester);
      expect(network.listening, 1, reason: '$state');
      expect(feed.calls, isEmpty);
      device.offline = false;
      network.say(isUp: true);
      await _settle(tester);
      expect(feed.calls, ['retry tmdb']);

      feed.emit(exploreLive());
      await _settle(tester);
      expect(network.listening, 0);
    }
  });

  testWidgets('while the device is asked again, as another row fails, the page '
      'still waits for the network', (tester) async {
    final device = FakeConnection()
      ..offline = true
      ..use();
    final (container, network) = offlineRig(
      someFailed(1),
      FakeNetwork()..say(isUp: false),
    );
    await _settle(tester);
    expect(network.listening, 1);

    device.holds = true;
    final feed = _fixed(container)..emit(someFailed(2));
    await _settle(tester);
    network.say(isUp: true);
    await _settle(tester);
    expect(feed.calls, ['retry tmdb']);
    device.land(offline: false);
    await _settle(tester);
    expect(feed.calls, ['retry tmdb']);
    expect(network.listening, 0);
  });

  testWidgets('one server out of reach waits for no network', (tester) async {
    FakeConnection().use();
    for (final state in [failed(), someFailed(1)]) {
      final (container, network) = offlineRig(exploreLive(), FakeNetwork());
      final feed = _fixed(container)..emit(state);
      await _settle(tester);
      expect(network.listening, 0);
      expect(feed.calls, isEmpty, reason: 'Retry is the person\'s');
    }
  });

  testWidgets('what had failed to connect before Explore came back loads by '
      'itself, once, when there is a connection', (tester) async {
    FakeConnection().use();
    for (final state in [failed(), someFailed(1)]) {
      final (container, _) = offlineRig(state, FakeNetwork());
      await _settle(tester);
      final feed = _fixed(container);
      expect(feed.calls, ['retry tmdb']);
      // It fails again: Retry from here on.
      feed.emit(exploreLive());
      await _settle(tester);
      feed.emit(state);
      await _settle(tester);
      expect(feed.calls, ['retry tmdb']);
    }

    // Another failure stays as it was left.
    final (container, _) = offlineRig(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          every: const ExploreRowFailed(FailureReason.other),
        ),
      ),
      FakeNetwork(),
    );
    await _settle(tester);
    expect(_fixed(container).calls, isEmpty);
  });

  testWidgets('an idle row reads loading', (tester) async {
    final film = exploreFilm(3);
    final container = _container(
      exploreScreenOverrides(
        state: exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            rows: {
              0: const ExploreRowIdle(),
              1: const ExploreRowLoading(),
              2: ExploreRowShown([ExploreTmdbItem(film)]),
              3: const ExploreRowEmpty(),
              4: const ExploreRowFailed(FailureReason.offline),
            },
          ),
        ),
      ),
    );
    final states = _shown(container);
    expect(
      states.single.body,
      ExplorePage(
        hero: const ExploreHeroView(loading: true),
        rows: [
          const ExploreRowView(index: 0, status: ExploreRowStatus.loading),
          const ExploreRowView(index: 1, status: ExploreRowStatus.loading),
          ExploreRowView(
            index: 2,
            status: ExploreRowStatus.shown,
            items: [tmdbBrowseItemOf(film)],
          ),
          const ExploreRowView(index: 3, status: ExploreRowStatus.empty),
          const ExploreRowView(
            index: 4,
            status: ExploreRowStatus.failed,
            reason: FailureReason.offline,
          ),
          _loading(5),
          _loading(6),
          _loading(7),
        ],
        feedGeneration: 1,
      ),
    );
    // A hero asked reads as one not asked; one with nothing to show doesn't
    // load, and says why.
    _fixed(container).emit(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          hero: const ExploreHeroLoading(),
        ),
      ),
    );
    await _settle(tester);
    expect(_pageOf(states.last).hero, const ExploreHeroView(loading: true));
    _fixed(container).emit(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, hero: const ExploreHeroNone()),
      ),
    );
    await _settle(tester);
    expect(
      _pageOf(states.last).hero,
      const ExploreHeroView(
        loading: false,
        noSlides: ExploreNoSlides.nothingHere,
      ),
    );
  });

  testWidgets("setMode switches the feed's mode, and the mode shown asks "
      'nothing', (tester) async {
    final container = _container(exploreScreenOverrides());
    _shown(container);
    final controller = _controller(container);
    final feed = _fixed(container);
    // TMDB shows: Anime is chosen.
    controller.setMode(ExploreMode.anime);
    expect(feed.calls, ['setMode anime']);
    // The feed shows Anime, as its setMode makes it (3F-8's review, M1):
    // Anime chosen again asks nothing, and TMDB is chosen back.
    feed.emit(exploreLive(mode: ExploreMode.anime));
    await _settle(tester);
    controller.setMode(ExploreMode.anime);
    expect(feed.calls, ['setMode anime']);
    controller.setMode(ExploreMode.tmdb);
    expect(feed.calls, ['setMode anime', 'setMode tmdb']);
  });

  testWidgets('applyDraft applies once: equal filters and languages ask '
      'nothing; a new language writes it; a new title language changes the '
      'titles with no request', (tester) async {
    // Over the fixed feed, which notes each call: each part once, and only
    // what differs.
    final fixed = _container(
      exploreScreenOverrides(
        state: exploreLive(
          tmdb: exploreModeFeed(ExploreMode.tmdb, filters: _filters),
        ),
      ),
    );
    _shown(fixed);
    final draft = _controller(fixed);
    final calls = _fixed(fixed).calls;
    // Equal filters made afresh, at run time: equal to those shown, and not
    // the very instance the feed holds (3F-8's review, M3).
    final afresh = _filters.withYear(2020);
    expect(afresh, _live(fixed).tmdb.filters);
    expect(identical(afresh, _live(fixed).tmdb.filters), isFalse);
    draft
      ..applyDraft(
        _filters,
        language: kExploreDefaultLanguage,
        titleLanguage: AniListTitleLanguage.english,
      )
      ..applyDraft(afresh);
    expect(calls, isEmpty);
    draft.applyDraft(const ExploreFilters(year: 2021));
    expect(calls, ['applyFilters tmdb ${const ExploreFilters(year: 2021)}']);
    calls.clear();
    draft.applyDraft(_filters, language: 'kn-IN');
    expect(calls, ['setLanguage kn-IN']);
    calls.clear();
    draft.applyDraft(_filters, titleLanguage: AniListTitleLanguage.romaji);
    expect(calls, ['setTitleLanguage romaji']);
    calls.clear();
    draft.applyDraft(
      const ExploreFilters(rating: 8),
      language: 'hi-IN',
      titleLanguage: AniListTitleLanguage.native,
    );
    expect(calls, [
      'applyFilters tmdb ${const ExploreFilters(rating: 8)}',
      'setLanguage hi-IN',
      'setTitleLanguage native',
    ]);

    // Over the real feed: what is written, shown and asked. Anime's second
    // section fails, so that anything asked again would be sent.
    final script = ExploreScript(
      fail: (ask) => ask.section == AniListSection.airedRecently,
    );
    final preferences = await testPreferences();
    final container = await _realContainer(script, preferences: preferences);
    final states = _shown(container);
    final controller = _controller(container);
    controller.slotBuilt(0);
    await _settle(tester);
    expect(_pageOf(states.last).rows.first.status, ExploreRowStatus.shown);

    // Equal filters, made afresh at run time (M3), and equal languages:
    // nothing shown, written or asked.
    final heard = states.length;
    final sent = script.asked.length;
    final none = const ExploreFilters().withYear(null);
    expect(none, _live(container).tmdb.filters);
    expect(identical(none, _live(container).tmdb.filters), isFalse);
    controller.applyDraft(
      none,
      language: kExploreDefaultLanguage,
      titleLanguage: AniListTitleLanguage.english,
    );
    await _settle(tester);
    expect(states, hasLength(heard));
    expect(script.asked, hasLength(sent));
    expect(preferences.peekRaw(PrefKeys.exploreLanguage.name), isNull);

    // A new language: written, and shown, with its chip.
    controller.applyDraft(const ExploreFilters(), language: 'kn-IN');
    await _settle(tester);
    expect(preferences.peek(PrefKeys.exploreLanguage), 'kn-IN');
    expect(states.last.language, 'kn-IN');
    expect(states.last.chips, [
      isA<ExploreLanguageChip>().having(
        (chip) => chip.language.code,
        'code',
        'kn-IN',
      ),
    ]);

    // Anime: its first section lands, its second fails.
    controller.setMode(ExploreMode.anime);
    await _settle(tester);
    controller
      ..slotBuilt(0)
      ..slotBuilt(1);
    await _settle(tester);
    final english = _pageOf(states.last);
    expect(english.rows[0].items.first.title, 'Made-up anime 100000');
    expect(english.rows[1].status, ExploreRowStatus.failed);

    // A new title language: written, the titles held shown in it, and
    // nothing asked, not even the failed row.
    final asked = script.asked.length;
    controller.applyDraft(
      const ExploreFilters(),
      titleLanguage: AniListTitleLanguage.romaji,
    );
    await _settle(tester);
    expect(script.asked, hasLength(asked));
    expect(preferences.peek(PrefKeys.exploreAnimeTitleLanguage), 'romaji');
    final romaji = _pageOf(states.last);
    expect(romaji.rows[0].items.first.title, 'Meido appu 100000');
    expect(romaji.rows[1].status, ExploreRowStatus.failed);
    expect(romaji.feedGeneration, english.feedGeneration);
    expect(states.last.titleLanguage, AniListTitleLanguage.romaji);
  });

  testWidgets("removeChip clears its filter, and the Language chip's resets "
      'en-US', (tester) async {
    final container = _container(
      exploreScreenOverrides(
        state: exploreLive(
          language: 'kn-IN',
          tmdb: exploreModeFeed(ExploreMode.tmdb, filters: _filters),
        ),
      ),
    );
    final states = _shown(container);
    final controller = _controller(container);
    final calls = _fixed(container).calls;
    final chips = states.single.chips;
    expect(chips, hasLength(4));

    controller.removeChip(chips[0]);
    expect(calls, ['applyFilters tmdb ${_filters.withGenre(null)}']);
    controller.removeChip(chips[1]);
    expect(calls.last, 'applyFilters tmdb ${_filters.withYear(null)}');
    controller.removeChip(chips[2]);
    expect(calls.last, 'applyFilters tmdb ${_filters.withRating(null)}');
    controller.removeChip(chips[3]);
    expect(calls.last, 'setLanguage en-US');
    expect(calls, hasLength(4));

    // Anime's filters are Anime's, and the Title Lang chip removes nothing.
    const animeFilters = ExploreFilters(
      genre: ExploreGenre('Action', 'Action'),
      year: 2021,
    );
    _fixed(container).emit(
      exploreLive(
        mode: ExploreMode.anime,
        language: 'kn-IN',
        titleLanguage: AniListTitleLanguage.romaji,
        tmdb: exploreModeFeed(ExploreMode.tmdb, filters: _filters),
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          filters: animeFilters,
        ),
      ),
    );
    await _settle(tester);
    calls.clear();
    final anime = states.last.chips;
    expect(
      anime.last,
      const ExploreTitleLanguageChip(AniListTitleLanguage.romaji),
    );
    controller.removeChip(anime.last);
    expect(calls, isEmpty);
    controller.removeChip(anime.first);
    expect(calls, ['applyFilters anime ${animeFilters.withGenre(null)}']);
  });

  testWidgets('clearFilters empties genre, year and rating and leaves both '
      'languages', (tester) async {
    final container = _container(
      exploreScreenOverrides(
        state: exploreLive(
          language: 'kn-IN',
          titleLanguage: AniListTitleLanguage.romaji,
          tmdb: exploreModeFeed(ExploreMode.tmdb, filters: _filters),
          anime: exploreModeFeed(
            ExploreMode.anime,
            generation: 2,
            filters: const ExploreFilters(rating: 8),
          ),
        ),
      ),
    );
    _shown(container);
    final controller = _controller(container);
    final feed = _fixed(container);
    controller.clearFilters();
    expect(feed.calls, ['applyFilters tmdb ${const ExploreFilters()}']);

    // Anime's own.
    feed
      ..calls.clear()
      ..emit(
        exploreLive(
          mode: ExploreMode.anime,
          language: 'kn-IN',
          titleLanguage: AniListTitleLanguage.romaji,
          tmdb: exploreModeFeed(ExploreMode.tmdb, filters: _filters),
          anime: exploreModeFeed(
            ExploreMode.anime,
            generation: 2,
            filters: const ExploreFilters(rating: 8),
          ),
        ),
      );
    await _settle(tester);
    controller.clearFilters();
    expect(feed.calls, ['applyFilters anime ${const ExploreFilters()}']);

    // No filter set: nothing to clear.
    feed
      ..calls.clear()
      ..emit(exploreLive(language: 'kn-IN'));
    await _settle(tester);
    controller.clearFilters();
    expect(feed.calls, isEmpty);

    // Over the real feed: the filters cleared, both languages as they were.
    final preferences = await testPreferences({
      'explore_language': 'kn-IN',
      'explore_anime_title_language': 'romaji',
    });
    final real = await _realContainer(
      ExploreScript(),
      preferences: preferences,
    );
    final states = _shown(real);
    _controller(real).applyDraft(_filters);
    await _settle(tester);
    expect(states.last.filters, _filters);
    _controller(real).clearFilters();
    await _settle(tester);
    expect(states.last.filters, const ExploreFilters());
    expect(states.last.language, 'kn-IN');
    expect(states.last.titleLanguage, AniListTitleLanguage.romaji);
    expect(preferences.peek(PrefKeys.exploreLanguage), 'kn-IN');
    expect(preferences.peek(PrefKeys.exploreAnimeTitleLanguage), 'romaji');
  });

  testWidgets("open opens the item's title, and openViewAll the row's grid "
      'with its filters, its language or title language, and its title', (
    tester,
  ) async {
    final navigator = FakeNavigator();
    final container = _container(
      exploreScreenOverrides(
        navigator: navigator,
        state: exploreLive(
          language: 'kn-IN',
          tmdb: exploreModeFeed(ExploreMode.tmdb, filters: _filters),
        ),
      ),
    );
    _shown(container);
    final controller = _controller(container);
    final l10n = lookupAppLocalizations(const Locale('en'));

    // A card's title.
    const film = TmdbTitle(TmdbKind.movie, 5, name: 'Made-up film 5');
    await controller.open(
      const TitleSeed(BrowseItem(title: 'Made-up film 5', target: film)),
    );
    expect(navigator.targets, [film]);
    expect(navigator.autoPlays, [false]);

    // TMDB's row 1, with the filters and the Explore language.
    await controller.openViewAll(0);
    expect(navigator.grids, [
      TmdbListGrid(
        'popularMovies',
        genre: '28',
        year: 2020,
        minRating: 7,
        language: 'kn-IN',
        name: exploreTmdbRowTitleOf(TmdbList.popularMovies, l10n),
      ),
    ]);
    // In en-US, with no filter: no language either.
    _fixed(container).emit(exploreLive());
    await _settle(tester);
    await controller.openViewAll(7);
    expect(
      navigator.grids.last,
      TmdbListGrid(
        'airingTodayTv',
        name: exploreTmdbRowTitleOf(TmdbList.airingTodayTv, l10n),
      ),
    );
    // Row 8 holds the newest series while a filter or a language narrows the
    // mode, and is named so (plan 3S, decision 18).
    for (final narrowed in [
      exploreLive(language: 'kn-IN'),
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          filters: const ExploreFilters(year: 2020),
        ),
      ),
    ]) {
      _fixed(container).emit(narrowed);
      await _settle(tester);
      await controller.openViewAll(7);
      final grid = navigator.grids.removeLast() as TmdbListGrid;
      expect((grid.list, grid.name), ('airingTodayTv', _l10n.newTVShows));
    }

    // Anime's row 3, with AniList's filters and the title language.
    _fixed(container).emit(
      exploreLive(
        mode: ExploreMode.anime,
        language: 'kn-IN',
        titleLanguage: AniListTitleLanguage.romaji,
        anime: exploreModeFeed(
          ExploreMode.anime,
          generation: 2,
          filters: const ExploreFilters(
            genre: ExploreGenre('Action', 'Action'),
            year: 2021,
            rating: 8,
          ),
        ),
      ),
    );
    await _settle(tester);
    await controller.openViewAll(2);
    expect(
      navigator.grids.last,
      AniListSectionGrid(
        'topSeason',
        genre: 'Action',
        year: 2021,
        minScore: 80,
        titleLanguage: 'romaji',
        name: exploreAnimeRowTitleOf(AniListSection.topSeason, l10n),
      ),
    );
    // An anime's title.
    const anime = AniListTitle(100000, name: 'Meido appu 100000');
    await controller.open(
      const TitleSeed(BrowseItem(title: 'Meido appu 100000', target: anime)),
    );
    expect(navigator.targets.last, anime);
    expect(navigator.grids, hasLength(3));

    // A row the mode doesn't have opens nothing, and throws nothing (3F-8's
    // review, M2): Anime's seventh, and one before its first; then TMDB's
    // ninth, and one before its first.
    final opened = List.of(navigator.grids);
    for (final row in const [6, -1]) {
      await expectLater(controller.openViewAll(row), completes);
    }
    expect(navigator.grids, opened);
    _fixed(container).emit(exploreLive());
    await _settle(tester);
    for (final row in const [8, -1]) {
      await expectLater(controller.openViewAll(row), completes);
    }
    expect(navigator.grids, opened);
  });

  testWidgets("a slot, a pull and the hero's Retry reach the feed for the mode "
      'shown, and a slot that goes goes from the mode it was built in', (
    tester,
  ) async {
    final container = _container(exploreScreenOverrides());
    _shown(container);
    final controller = _controller(container);
    final calls = _fixed(container).calls;
    final gone = controller.slotBuilt(3);
    controller.retryHero();
    await controller.refresh();
    expect(calls, ['slotBuilt tmdb 3', 'retryHero tmdb', 'refresh']);

    calls.clear();
    _fixed(container).emit(exploreLive(mode: ExploreMode.anime));
    await _settle(tester);
    final other = controller.slotBuilt(3);
    gone();
    other();
    controller.retryHero();
    expect(calls, [
      'slotBuilt anime 3',
      'slotGone tmdb 3',
      'slotGone anime 3',
      'retryHero anime',
    ]);
  });

  testWidgets('retry and retryRow reach the feed for the mode shown', (
    tester,
  ) async {
    final container = _container(exploreScreenOverrides());
    _shown(container);
    final controller = _controller(container);
    final feed = _fixed(container);
    controller
      ..retry()
      ..retryRow(3);
    expect(feed.calls, ['retry tmdb', 'retryRow tmdb 3']);
    feed.emit(exploreLive(mode: ExploreMode.anime));
    await _settle(tester);
    controller
      ..retryRow(1)
      ..retry();
    expect(feed.calls, [
      'retry tmdb',
      'retryRow tmdb 3',
      'retryRow anime 1',
      'retry anime',
    ]);
  });

  testWidgets('Retry from the offline page asks the failed rows again and '
      'shows the page', (tester) async {
    // An outage: every ask fails. TMDB's rows 1 and 2 and its hero are asked,
    // and fail: the offline page, rows 3 to 8 not asked yet (Ruling 3F-55).
    final script = ExploreScript(fail: (_) => true);
    final container = await _realContainer(script);
    final states = _shown(container);
    final controller = _controller(container);
    // The rows a microtask on, as their slots ask, then the hero, which asks
    // after its frame.
    controller
      ..slotBuilt(0)
      ..slotBuilt(1);
    await Future<void>.value();
    controller.wantHero();
    await _settle(tester);
    expect(_bodyOf(container), const ExploreFailed(FailureReason.offline));
    final failed = [for (final ask in script.asked) '$ask'];
    expect(failed, hasLength(3));

    // The outage over, Retry, with no pump: in Retry's own turn the two
    // failed rows and the hero load, no other row is asked, and the page is
    // back.
    script.fail = null;
    final heard = states.length;
    final sent = script.asked.length;
    controller.retry();
    final retried = _live(container).tmdb;
    expect(retried.rows.take(2), everyElement(const ExploreRowLoading()));
    expect(retried.rows.skip(2), everyElement(const ExploreRowIdle()));
    expect(retried.hero, const ExploreHeroLoading());
    final back = exploreViewStateOf(_live(container)).body;
    expect(back, isA<ExplorePage>());
    expect(
      [for (final row in (back as ExplorePage).rows.take(2)) row.status],
      [ExploreRowStatus.loading, ExploreRowStatus.loading],
    );

    // Pumped: the controller showed the page, loading, then both rows
    // shown. Asked again: the two rows' lists and the day's trending, as
    // the outage asked them, then the trending's five titles' details; no
    // other row's list. The log is read here, not in Retry's turn: Dio
    // starts each request on a zero-time timer, which only a pump runs.
    await _settle(tester);
    expect(
      [for (final row in _pageOf(states[heard]).rows.take(2)) row.status],
      [ExploreRowStatus.loading, ExploreRowStatus.loading],
    );
    final page = _pageOf(states.last);
    expect(page.rows[0].status, ExploreRowStatus.shown);
    expect(page.rows[1].status, ExploreRowStatus.shown);
    final again = script.asked.skip(sent).toList();
    expect([for (final ask in again.take(3)) '$ask'], failed);
    expect(
      again.skip(3).map((ask) => ask.path),
      everyElement(matches(RegExp(r'^/(movie|tv)/\d+$'))),
    );
    expect(again, hasLength(8));
  });

  testWidgets(
    "a slot's ask and wantHero reach the feed for the mode shown, and "
    "a second ask of a row or hero that isn't idle asks nothing",
    (tester) async {
      // Over the fixed feed: each ask reaches it at once, for the mode shown.
      final fixed = _container(exploreScreenOverrides());
      _shown(fixed);
      final asks = _controller(fixed);
      final feed = _fixed(fixed);
      asks.slotBuilt(2);
      expect(feed.calls, ['slotBuilt tmdb 2']);
      asks.wantHero();
      expect(feed.calls, ['slotBuilt tmdb 2', 'wantHero tmdb']);
      feed.emit(exploreLive(mode: ExploreMode.anime));
      asks
        ..slotBuilt(1)
        ..wantHero();
      expect(feed.calls, [
        'slotBuilt tmdb 2',
        'wantHero tmdb',
        'slotBuilt anime 1',
        'wantHero anime',
      ]);

      // Over the real feed: the first ask of the hero sets it loading at once,
      // that of a slot its row a microtask on, since a slot asks while the tree
      // builds, and the second asks nothing.
      final script = ExploreScript();
      final container = await _realContainer(script);
      _shown(container);
      final controller = _controller(container);
      controller.slotBuilt(0);
      await Future<void>.value();
      expect(_live(container).tmdb.rows.first, const ExploreRowLoading());
      controller
        ..slotBuilt(0)
        ..wantHero();
      expect(_live(container).tmdb.hero, const ExploreHeroLoading());
      controller.wantHero();
      await _settle(tester);
      // Row 1's list once; the day's trending once, then its five titles'
      // details.
      expect(_sent(script, ExploreService.tmdb, '/discover/movie'), 1);
      expect(_sent(script, ExploreService.tmdb, '/trending/all/day'), 1);
      expect(script.asked, hasLength(7));
      expect(_live(container).tmdb.rows.first, isA<ExploreRowShown>());
      expect(_live(container).tmdb.hero, isA<ExploreHeroShown>());
      // A row and a hero that landed ask nothing more.
      controller
        ..slotBuilt(0)
        ..wantHero();
      await _settle(tester);
      expect(script.asked, hasLength(7));

      // Anime mode: its first section once, the hero riding on it, then the
      // five slides' mappings.
      controller.setMode(ExploreMode.anime);
      controller.slotBuilt(0);
      await Future<void>.value();
      expect(_live(container).anime.rows.first, const ExploreRowLoading());
      controller
        ..slotBuilt(0)
        ..wantHero()
        ..wantHero();
      await _settle(tester);
      expect(_sent(script, ExploreService.aniList, 'Section'), 1);
      expect(script.asked[7].section, AniListSection.trending);
      expect(_sent(script, ExploreService.aniZip, '/mappings'), 5);
      expect(script.asked, hasLength(13));
      expect(_live(container).anime.hero, isA<ExploreHeroShown>());
    },
  );

  testWidgets("ExplorePage carries the mode's feed generation, which moves at "
      'an apply and a language change and at no landing', (tester) async {
    final script = ExploreScript();
    final container = await _realContainer(script);
    final states = _shown(container);
    final controller = _controller(container);
    int generationOf(ExploreViewState view) => _pageOf(view).feedGeneration;

    final first = generationOf(states.last);
    expect(first, _live(container).tmdb.generation);

    // Row 1 and the hero load and land: no move.
    var heard = states.length;
    controller
      ..slotBuilt(0)
      ..wantHero();
    await _settle(tester);
    expect(_pageOf(states.last).rows.first.status, ExploreRowStatus.shown);
    expect(_pageOf(states.last).hero.slides, hasLength(5));
    expect(states.length, greaterThan(heard));
    expect(
      [for (final view in states.skip(heard)) generationOf(view)],
      [for (final _ in states.skip(heard)) first],
    );

    // An apply: a move, to the mode's new generation.
    controller.applyDraft(const ExploreFilters(year: 2020));
    await _settle(tester);
    final applied = generationOf(states.last);
    expect(applied, isNot(first));
    expect(applied, _live(container).tmdb.generation);
    expect(_pageOf(states.last).rows.first, _loading(0));

    // Its landing: no move.
    heard = states.length;
    controller.slotBuilt(0);
    await _settle(tester);
    expect(_pageOf(states.last).rows.first.status, ExploreRowStatus.shown);
    expect(
      [for (final view in states.skip(heard)) generationOf(view)],
      [for (final _ in states.skip(heard)) applied],
    );

    // A language change: a move.
    controller.applyDraft(const ExploreFilters(year: 2020), language: 'kn-IN');
    await _settle(tester);
    final language = generationOf(states.last);
    expect(language, isNot(applied));
    expect(language, _live(container).tmdb.generation);

    // Anime mode carries its own; its landing and a title language move
    // nothing.
    controller.setMode(ExploreMode.anime);
    await _settle(tester);
    final anime = generationOf(states.last);
    expect(anime, _live(container).anime.generation);
    expect(anime, isNot(language));
    heard = states.length;
    controller.slotBuilt(0);
    await _settle(tester);
    controller.applyDraft(
      const ExploreFilters(),
      titleLanguage: AniListTitleLanguage.native,
    );
    await _settle(tester);
    expect(_pageOf(states.last).rows.first.status, ExploreRowStatus.shown);
    expect(states.last.titleLanguage, AniListTitleLanguage.native);
    expect(
      [for (final view in states.skip(heard)) generationOf(view)],
      [for (final _ in states.skip(heard)) anime],
    );
  });
}
