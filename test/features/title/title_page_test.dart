// Plan 4B (Task 4B-1): the title page on the screen, over its three pieces of
// state.
//
// - What its card knew of the title shows from the first frame, and stays
//   where it is as the title lands under it (4B-R3).
// - Two pages of one title have a season of their own each (4B-R1), and a page
//   keeps its season and its place under the player (4B-R8).
// - A season builds again what shows it and nothing else, and a page pushed over
//   it builds nothing of it (4B-R2).
//
// title_screen_test.dart has the page's layout, its messages, its focus and its
// semantics. The runtimes and the pictures are faked at the seams, and every
// address is synthetic.
import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, FileResponse, HttpExceptionWithStatus;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfArtwork,
        NfArtworkScope,
        NfFactsRow,
        NfIcons,
        NfSkeleton,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/title/presentation/episode_list.dart'
    show EpisodeList;
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;
import 'package:skystream/features/title/title.dart';

import '../../support/app_golden.dart';
import '../../support/player_probe.dart' show PlayerProbe;
import '../../support/pump_router_app.dart';
import '../developer/support/fakes.dart';
import 'support/page_support.dart' show tmdbSeries;
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

/// The picture on the card, and the title's own, with the headers each is
/// fetched with.
const _cardPoster = 'https://img.test/card.jpg';
const _cardHeaders = {'Referer': 'https://site.test/cards'};
const _ownPoster = 'https://img.test/own.jpg';
const _ownHeaders = {'Referer': 'https://site.test/title'};

/// A film, which its provider names, dates and pictures otherwise than the
/// card did.
LoadedTitle _film() => loadedTitle(
  title: 'Glass Harbor',
  year: 1984,
  description: 'A desert planet.',
  posterUrl: _ownPoster,
  headers: _ownHeaders,
  episodes: episodesOf(1),
);

/// A provider's series, whose Play is there from the first frame.
final _provided = skyLoaded(
  type: MultimediaContentType.series,
  episodes: episodesAt('https://site.test', 3),
);

/// A series of two seasons, two episodes and one, whose plays go through the
/// sources panel.
final _series = stremioLoaded(
  type: 'series',
  id: 'tt0944947',
  videos: const [
    StremioVideo(id: 'tt0944947:1:1', title: 'One', season: 1, episode: 1),
    StremioVideo(id: 'tt0944947:1:2', title: 'Two', season: 1, episode: 2),
    StremioVideo(id: 'tt0944947:2:1', title: 'Three', season: 2, episode: 1),
  ],
);

/// What the card of [loaded] knew of it.
TitleSeed _seedOf(
  LoadedTitle loaded, {
  String title = 'Glass Harbor: Part One',
  String? posterUrl = _cardPoster,
  int? year = 2021,
}) => TitleSeed(
  BrowseItem(
    title: title,
    target: targetOf(loaded).target,
    posterUrl: posterUrl,
    artHeaders: _cardHeaders,
    year: year,
  ),
);

/// Pictures that load until the test fails them.
final class _Pictures extends Fake implements BaseCacheManager {
  /// The address of every picture asked for, in order.
  final asked = <String>[];

  final _fetches = <String, StreamController<FileResponse>>{};

  /// Answers the ask for [url] that there is no such picture.
  void fail(String url) => _fetches[url]!.addError(
    HttpExceptionWithStatus(404, 'no picture', uri: Uri.parse(url)),
  );

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    asked.add(url);
    return (_fetches[url] = StreamController<FileResponse>()).stream;
  }

  @override
  Future<void> removeFile(String key) async {}
}

/// The app on the page a card is on, over which the title's pages are pushed.
/// The test answers their loads, their pictures and their debrid.
final class _App {
  _App._(this.tester);

  final WidgetTester tester;
  final titles = FakeTitleService();
  final pictures = _Pictures();
  final navigator = FakeNavigator();
  final debrid = FakeDebridService();
  final history = FakeHistory();

  static const _cards = ValueKey<String>('the page with the cards');

  /// Pumps it for the pages of [loaded].
  static Future<_App> pump(
    WidgetTester tester,
    LoadedTitle loaded, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
  }) async {
    final app = _App._(tester);
    await pumpAppScreen(
      tester,
      const SizedBox.expand(key: _cards),
      preset: preset,
      overrides: [
        ...titleOverrides(
          service: app.titles,
          views: Stream.value(targetOf(loaded).view),
          history: app.history,
        ),
        ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
        ...debridOverrides(debridOn, app.debrid),
        appNavigatorProvider.overrideWithValue(app.navigator),
      ],
    );
    return app;
  }

  Element get _under => tester.element(find.byKey(_cards, skipOffstage: false));

  ProviderContainer get container =>
      ProviderScope.containerOf(_under, listen: false);

  /// Opens the page of [loaded], as its card does, which first puts what it
  /// knew, [seed]: the page's first frame, and no other.
  Future<void> open(LoadedTitle loaded, {TitleSeed? seed}) async {
    if (seed != null) container.read(titleSeedsProvider).put(seed);
    await push(
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: pictures,
        child: TitleScreen(target: targetOf(loaded).target),
      ),
    );
  }

  /// Pushes [page] over what is there, at once: one frame.
  Future<void> push(Widget page) async {
    unawaited(
      Navigator.of(_under).push(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => page,
        ),
      ),
    );
    await tester.pump();
  }

  /// Takes the page on top away, as Back does.
  Future<void> back() async {
    Navigator.of(_under).pop();
    await tester.pumpAndSettle();
  }

  /// Answers the last load asked with [loaded], and lets it show.
  Future<void> land(LoadedTitle loaded) {
    titles.loads.last.answer(loaded);
    return letLand(tester);
  }

  /// Opens the page of [loaded] with no card's seed, and lets the title land
  /// and fade in.
  Future<void> openLanded(LoadedTitle loaded) async {
    await open(loaded);
    await tester.pump();
    await land(loaded);
    await tester.pumpAndSettle();
  }

  /// Lets a change of the page's state show.
  Future<void> show() async {
    await tester.pump();
    await tester.pump();
  }
}

/// [name] in the page's header.
Finder _headed(String name) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is Semantics && (widget.properties.header ?? false),
  ),
  matching: find.text(name),
);

/// The year [year] among the title's facts.
Finder _dated(String year) =>
    find.descendant(of: find.byType(NfFactsRow), matching: find.text(year));

/// The page's picture, as the kit is asked for it.
NfArtwork _picture(WidgetTester tester) =>
    tester.widget<NfArtwork>(find.byType(NfArtwork));

/// The parts of the page over a series' episodes, by the names of their
/// widgets.
const _overTheEpisodes = [
  '_TitlePage',
  'TitlePageView',
  'TitleHero',
  'TitleFacts',
  'TitleActions',
];

/// How often each of the page's parts is built again while [act] runs, by the
/// name of its widget, as the framework notes each element it builds
/// (`debugOnRebuildDirtyWidget`).
Future<Map<String, int>> _builds(Future<void> Function() act) async {
  final counts = {
    for (final part in [
      'TitleScreen',
      ..._overTheEpisodes,
      'TitlePlayStatus',
      'TitleEpisodes',
      'EpisodeList',
    ])
      part: 0,
  };
  final kept = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    kept?.call(element, builtOnce);
    final part = '${element.widget.runtimeType}';
    if (counts[part] case final count?) counts[part] = count + 1;
  };
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = kept;
  }
  return counts;
}

void main() {
  setUpAll(loadAppTestFonts);
  // A picture asked for in one test is none of the next one's.
  tearDown(
    () => PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages(),
  );

  // -- What the card knew ------------------------------------------------------

  testWidgets('the first frame shows what the card knew, its name, its poster '
      'and its year, and still grey bars for the description', (tester) async {
    final film = _film();
    final app = await _App.pump(tester, film);
    await app.open(film, seed: _seedOf(film));
    expect(_headed('Glass Harbor: Part One'), findsOneWidget);
    expect(_picture(tester).url, _cardPoster);
    expect(_picture(tester).headers, _cardHeaders);
    expect(find.byType(NfSkeleton), findsWidgets);
    expect(findStop('title-play'), findsOneWidget);
    // The name of its provider stands before the year. No page here has asked
    // for it yet, and until it is there the year would only move.
    await tester.pump();
    expect(_dated('2021'), findsOneWidget);

    // Nothing moves, or asks for a frame, while the title loads.
    await app.show();
    expect(app.titles.loads, hasLength(1));
    expect(_headed('Glass Harbor: Part One'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets("a film that lands leaves its card's name, poster and year where "
      'they are, and the rest comes at once', (tester) async {
    final film = _film();
    final app = await _App.pump(tester, film);
    await app.open(film, seed: _seedOf(film));
    await tester.pump();
    final parts = [
      _headed('Glass Harbor: Part One'),
      find.byType(Image),
      _dated('2021'),
      findStop('title-play'),
      find.byType(CustomScrollView),
    ];
    final elements = [for (final part in parts) tester.element(part)];
    final places = [for (final part in parts) tester.getRect(part)];

    await app.land(film);
    expect(find.text('A desert planet.'), findsOneWidget);
    expect(findStop('title-play'), findsOneWidget);
    expect(find.byType(NfSkeleton), findsNothing);
    expect(tester.hasRunningAnimations, isFalse, reason: 'nothing fades in');
    for (final (index, part) in parts.indexed) {
      expect(tester.element(part), same(elements[index]), reason: '$part');
      expect(tester.getRect(part), places[index], reason: '$part');
    }
    expect(_dated('1984'), findsNothing);
    expect(_picture(tester).url, _cardPoster);
    expect(app.pictures.asked, [_cardPoster]);

    // The player, and so the history, gets the title by its own name.
    await tester.tap(findStop('title-play'));
    await tester.pump();
    expect(app.navigator.launches.single.item, same(film.item));
  });

  testWidgets("what the card didn't know comes with the title: its name, its "
      'poster and its year', (tester) async {
    final film = _film();
    final app = await _App.pump(tester, film);
    await app.open(
      film,
      seed: _seedOf(film, title: ' ', posterUrl: null, year: null),
    );
    // The target has a name of its own.
    expect(_headed('Glass Harbor'), findsOneWidget);
    expect(_picture(tester).url, isNull);
    expect(
      _picture(tester).fallbackTitle,
      isNull,
      reason: "whether the title has a picture isn't known yet",
    );
    expect(find.byType(NfFactsRow), findsNothing);
    expect(find.byType(NfSkeleton), findsWidgets);

    await tester.pump();
    await app.land(film);
    expect(_headed('Glass Harbor'), findsOneWidget);
    expect(_picture(tester).url, _ownPoster);
    expect(_picture(tester).headers, _ownHeaders);
    expect(_dated('1984'), findsOneWidget);
    expect(find.byType(NfSkeleton), findsNothing);
  });

  testWidgets("a card's poster that fails while the title loads is a grey "
      "surface, and then the title's own", (tester) async {
    final film = _film();
    final app = await _App.pump(tester, film);
    await app.open(film, seed: _seedOf(film));
    await tester.pump();
    app.pictures.fail(_cardPoster);
    await tester.pumpAndSettle();
    expect(_picture(tester).url, isNull);
    expect(find.byIcon(NfIcons.imageOff), findsNothing);
    expect(app.pictures.asked, [_cardPoster]);

    await app.land(film);
    expect(_picture(tester).url, _ownPoster);
    expect(_picture(tester).headers, _ownHeaders);
    expect(app.pictures.asked, [_cardPoster, _ownPoster]);
  });

  testWidgets("a card's poster that fails once the title is there gives way to "
      "the title's own, and that to a place without a picture", (tester) async {
    final film = _film();
    final app = await _App.pump(tester, film);
    await app.open(film, seed: _seedOf(film));
    await tester.pump();
    await app.land(film);
    app.pictures.fail(_cardPoster);
    await tester.pumpAndSettle();
    expect(_picture(tester).url, _ownPoster);
    expect(_picture(tester).headers, _ownHeaders);

    app.pictures.fail(_ownPoster);
    await tester.pumpAndSettle();
    expect(_picture(tester).url, isNull);
    expect(_picture(tester).fallbackTitle, isNotNull);
    expect(app.pictures.asked, [
      _cardPoster,
      _ownPoster,
    ], reason: "the card's isn't asked again");
  });

  testWidgets("a title that can't load keeps what its card knew, and so does "
      'Retry', (tester) async {
    final film = _film();
    final app = await _App.pump(tester, film);
    await app.open(film, seed: _seedOf(film));
    await tester.pump();
    app.titles.loads.single.fail(StateError('no title'));
    await app.show();
    expect(_headed('Glass Harbor: Part One'), findsOneWidget);
    expect(_picture(tester).url, _cardPoster);
    expect(_dated('2021'), findsOneWidget);
    // The page holds its season and its plays, whatever it shows.
    final page = titlePageOf(tester.element(find.byType(TitleScreen)));
    expect(app.container.read(page.shelf.exists), isTrue);
    expect(app.container.read(page.launch.exists), isTrue);

    await tester.tap(findStop('title-retry'));
    await app.show();
    expect(app.titles.loads, hasLength(2));
    expect(_picture(tester).url, _cardPoster);
    expect(_dated('2021'), findsOneWidget);
    expect(app.pictures.asked, [_cardPoster], reason: 'it never went');
  });

  // Play has the focus from the first frame, and keeps it (4B-R7).
  for (final (what, loaded) in [('film', _film()), ('series', _provided)]) {
    testWidgets("TV: a $what that lands leaves the focus on Play, though a key "
        'was pressed while it loaded', (tester) async {
      final app = await _App.pump(tester, loaded, preset: FormFactorPreset.tv);
      await app.open(loaded, seed: _seedOf(loaded));
      await tester.pump();
      expectFocus('title-play');
      await press(tester, 'D');
      expectFocus('title-play');
      await app.land(loaded);
      await tester.pumpAndSettle();
      expectFocus('title-play');
    });
  }

  // The target travels in the page's location, which leaves out what is blank,
  // so the page's target is not the card's.
  testWidgets("on the app's router a card's seed reaches its page, whose "
      "location gives the target back without the card's blank name", (
    tester,
  ) async {
    final (:target, :view) = targetOf(skyLoaded(title: ' '));
    final app = await pumpRouterApp(
      tester,
      overrides: titleOverrides(
        service: FakeTitleService(),
        views: Stream.value(view),
      ),
    );
    app.container
        .read(titleSeedsProvider)
        .put(
          TitleSeed(
            BrowseItem(
              title: 'Glass Harbor: Part One',
              target: target,
              year: 2021,
            ),
          ),
        );
    unawaited(app.container.read(appNavigatorProvider).openTitle(target));
    await tester.pumpAndSettle();
    final page = titlePageOf(tester.element(find.byType(TitleScreen)));
    expect(page.target, isNot(target));
    expect(_headed('Glass Harbor: Part One'), findsOneWidget);
    expect(find.text('2021'), findsOneWidget);
  });

  // After a press of the mouse nothing has the focus.
  testWidgets("a desktop's Esc ends selecting before it leaves the page, with "
      'nothing focused', (tester) async {
    final (:target, :view) = targetOf(_series);
    final service = FakeTitleService();
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      overrides: titleOverrides(service: service, views: Stream.value(view)),
    );
    unawaited(app.container.read(appNavigatorProvider).openTitle(target));
    await tester.pumpAndSettle();
    service.loads.single.answer(_series);
    await tester.pumpAndSettle();
    await tester.tap(findStop('title-select'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('0 selected'), findsOneWidget);
    expect(focusedStopId(), isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('0 selected'), findsNothing);
    expect(find.byType(TitleScreen), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen), findsNothing);
  });

  // -- Two pages of one title --------------------------------------------------

  testWidgets('two pages of one title, one over the other, have a season of '
      'their own each', (tester) async {
    final app = await _App.pump(tester, _series);
    await app.openLanded(_series);
    await tester.tap(findStop(seasonStop(2)));
    await tester.pumpAndSettle();
    expect(findStop('title-episode-2-1'), findsOneWidget);
    final under = titlePageOf(tester.element(find.byType(TitleScreen)));

    // Its second page starts at the first season.
    await app.openLanded(_series);
    expect(find.byType(TitleScreen, skipOffstage: false), findsNWidgets(2));
    final over = titlePageOf(tester.element(find.byType(TitleScreen)));
    expect(over.target, under.target);
    expect(over, isNot(under));
    expect(findStop('title-episode-1-1'), findsOneWidget);
    expect(findStop('title-episode-2-1'), findsNothing);

    // Back: the first page has its second season open. The other's plays go with
    // it.
    await app.back();
    expect(findStop('title-episode-2-1'), findsOneWidget);
    expect(app.container.read(over.launch.exists), isFalse);
    expect(app.container.read(under.launch.exists), isTrue);
  });

  // 4B-R8.
  testWidgets('TV: once the player has closed, the season and the scroll are '
      'as they were, and focus is on the episode it began from', (
    tester,
  ) async {
    const host = 'https://site.test';
    final series = skyLoaded(
      episodes: [...episodesAt(host, 3), ...episodesAt(host, 20, season: 2)],
    );
    final (:target, :view) = targetOf(series);
    final service = FakeTitleService();
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      overrides: titleOverrides(service: service, views: Stream.value(view)),
    );
    unawaited(app.container.read(appNavigatorProvider).openTitle(target));
    await tester.pumpAndSettle();
    service.loads.single.answer(series);
    await tester.pumpAndSettle();
    expectFocus('title-play');
    await press(tester, 'DRO');
    await tester.pumpAndSettle();
    // The order's button, then the third card of the fourth row.
    await press(tester, 'DDDDDRR');
    await tester.pumpAndSettle();
    expectFocus('title-episode-2-12');
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(TitleScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));

    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(PlayerProbe), findsOneWidget);
    app.router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(PlayerProbe), findsNothing);
    expectFocus('title-episode-2-12');
    expect(position.pixels, offset);
    expect(findStop('title-episode-1-1'), findsNothing);
  });

  // -- What is built again -----------------------------------------------------

  testWidgets('a page pushed over it, and its going, build nothing of the '
      "title's page", (tester) async {
    final app = await _App.pump(tester, _series);
    await app.openLanded(_series);
    final builds = await _builds(() async {
      await app.push(const SizedBox.expand());
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsNothing);
      await app.back();
    });
    expect(findStop('title-episode-1-1'), findsOneWidget);
    expect(
      builds.remove('TitleScreen'),
      greaterThan(0),
      reason: 'it reads the route, and hears both',
    );
    expect(builds.values, everyElement(0), reason: '$builds');
  });

  testWidgets("a season that loads and lands builds the page's episodes again, "
      'its marks do not, and nothing over them is built', (tester) async {
    final series = tmdbSeries();
    final app = await _App.pump(tester, series);
    await app.open(series);
    await tester.pump();
    await app.land(series);
    app.titles.episodeLoads.single.answer(tmdbEpisodesAt(1001, 1, 3));
    // Available Sources stands over them too.
    await makeTall(tester);
    expect(findStop('title-episode-1-3'), findsOneWidget);

    final builds = await _builds(() async {
      await tester.tap(findStop(seasonStop(2)));
      await app.show();
      expect(
        find.byKey(const ValueKey<String>('title-season-loading')),
        findsOneWidget,
      );
      app.titles.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
      await app.show();
    });
    expect(findStop('title-episode-2-3'), findsOneWidget);
    expect(builds['EpisodeList'], 2, reason: 'as it loads, and as it lands');
    for (final part in _overTheEpisodes) {
      expect(builds[part], 0, reason: part);
    }
  });

  // Plan 4B, 4B-R10: the player saves where it is every few seconds, for hours.
  testWidgets('under the player the saves build nothing and ask for no frame, '
      'and are read once, as it goes', (tester) async {
    final app = await _App.pump(tester, _provided);
    await app.openLanded(_provided);
    final url = _provided.item.url;
    final first = _provided.item.episodes!.first;
    expect(app.history.row.awake, greaterThan(0));
    await app.push(const SizedBox.expand());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.history.row.awake, 0);
    expect(app.history.places.awake, 0);
    final asked = app.history.row.asked;

    final under = await _builds(() async {
      for (var save = 1; save <= 10; save++) {
        app.history.row.say(rowOf(url, first, at: save / 20, time: save));
        await tester.pump(const Duration(seconds: 5));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: '$save');
      }
    });
    expect(under.values, everyElement(0), reason: '$under');
    expect(app.history.row.asked, asked);

    final after = await _builds(app.back);
    expect(app.history.row.asked, asked + 1);
    expect(find.text('Resume E1'), findsOneWidget);
    expect(after['TitleEpisodes'], lessThanOrEqualTo(2));
    expect(after['TitleHero'], 0);
  });

  // A page that is covered hears nothing until it is on top again.
  testWidgets('a series that lands while another page covers its own shows as '
      'that page goes', (tester) async {
    final app = await _App.pump(tester, _series);
    await app.open(_series, seed: _seedOf(_series, title: 'Hollow Peak'));
    await tester.pump();
    await app.push(const SizedBox.expand());
    await tester.pumpAndSettle();
    await app.land(_series);
    expect(find.byType(EpisodeList, skipOffstage: false), findsNothing);

    await app.back();
    expect(_headed('Hollow Peak'), findsOneWidget);
    expect(findStop('title-episode-1-1'), findsOneWidget);
    expect(findStop(seasonStop(2)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
