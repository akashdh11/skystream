// Plan 3E (Task 3E-6; Rulings 3E-5, 3E-8 and 3E-15; R3-13 to R3-17, HOME-01
// to HOME-08, TVN-12; 3D's M13; 3C's carries, Rulings 3C-58, 3C-63 and
// 3C-69): Home's hero, HomeHeroView over the kit's NfHero.
//
// - Its slides, keyed by the title's identity, so a slide keeps its key from
//   the snapshot to live; their art and meta row; titles with no
//   backdrop over the kit's surface, never a poster.
// - Its actions: Play opens the title with auto-play, and says "Resume" where
//   that goes on where it was left; Bookmark, its state
//   from where the title was listed (bookmarkMadeFromProvider), its add held
//   while its load runs; More info, a tap on the art and OK on it open the
//   title.
// - The slide shown, kept in the page's storage and back when the hero is
//   built again (Ruling 3E-5); the desktop queue and pause toggle on a large
//   window alone; Reduce Motion; the TV's keys, on the hero's one stop, a card
//   under the header (plan 3S, Task 3S-1b), and the desktop's; right to left.
// - 3D's M13, recorded: a provider's art headers reach the slide at the step
//   to live, and its picture starts over from the kit's surface.
// - How large its backdrops decode, and the file they ask TMDB for (plan 3S,
//   decision 8).
//
// Home is pumped as the shell hosts it (pumpAppScreen), in the state
// homeScreenOverrides makes (Task 3E-2b), under an NfArtworkScope whose
// cache manager never answers (SilentCacheManager) unless a case gives
// another, and under a toast host, as the app's. The bookmarks are faked
// (_Bookmarks) so their state streams in fake time, and so is the toggle
// (_Toggle), whose own rules are its tests'. The TV's keys run over the real
// router (pumpRouterApp), whose rail Left enters; it has no artwork scope,
// so its titles carry no art. Right to left is Arabic (1E Ruling 30). The
// goldens skip off Linux (skipGoldens); the kit-goldens workflow and the
// Ubuntu round draw them, and none is committed.
//
// Every package, provider, title, address and header is made up.
import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, mapEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, FileResponse, HttpExceptionWithStatus;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        ArtworkUrlResolver,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfHero,
        NfHeroActionKind,
        NfHeroQueue,
        NfHeroSlide,
        NfHeroTransitionPhase,
        NfIconButton,
        NfIcons,
        NfInteractive,
        NfPagePill,
        NfPickerPill,
        NfToastHost,
        NfTopPill,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        DeviceFacts,
        MultimediaContentType,
        ProviderTitle,
        TitleTarget,
        kTvLowBackdropDecodeScale;
import 'package:sky_data/sky_data.dart'
    show Bookmark, BookmarkStore, listedMarkOf;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        hold,
        press,
        skipGoldens,
        stopNode;
import 'package:skystream/common/artwork/tmdb_artwork_url_resolver.dart';
import 'package:skystream/common/browse/hero_held.dart';
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart' show RowShape;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/listed_titles.dart';
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem, continueWatchingProvider;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/playback/external_players.dart'
    show kExternalPlayers;
import 'package:skystream/common/playback/other_player.dart' show OtherPlayer;
import 'package:skystream/features/home/application/home_view_state.dart'
    show ProviderPick;
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/home/presentation/home_hero.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../common/home/support/home_fakes.dart'
    show FakeHostChecks, alphaBase, checkWanted;
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';
import '../../support/title_seed_of.dart' show takeTitleSeed;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

final _l10n = AppLocalizationsEn();

/// `Alpha` chosen, and the view listing it, ready.
final _chosen = HomeChosen(alphaBase.id);
const _listed = AsyncData(HomeProviders([alphaBase]));

/// The headers Alpha's art is fetched with.
const _headers = {'Referer': 'https://home.test/'};

/// The [i]th title of Alpha's home: `Title <i>` unless [name] is given, at
/// `https://home.test/title/<i>`, with a poster when [poster], a backdrop
/// when [backdrop] (blank when [blank]), a logo when [logo], [headers] for
/// its art, and [type], [year] and [score] as its list gives them.
BrowseItem _title(
  int i, {
  String? name,
  bool backdrop = true,
  bool blank = false,
  bool logo = false,
  bool poster = true,
  Map<String, String>? headers,
  MultimediaContentType? type = MultimediaContentType.movie,
  int? year,
  double? score,
}) {
  final title = name ?? 'Title $i';
  return BrowseItem(
    title: title,
    target: ProviderTitle(
      alphaBase.plugin,
      'https://home.test/title/$i',
      provider: alphaBase.provider,
      name: title,
    ),
    posterUrl: poster ? 'https://img.home.test/poster/$i.jpg' : null,
    backdropUrl: blank
        ? '   '
        : backdrop
        ? 'https://img.home.test/backdrop/$i.jpg'
        : null,
    logoUrl: logo ? 'https://img.home.test/logo/$i.png' : null,
    artHeaders: headers,
    type: type,
    year: year,
    score: score,
  );
}

/// [count] titles, `Title 1` up, each with a backdrop unless [art] is false
/// and a poster unless [posters] is false, with [headers].
List<BrowseItem> _titles(
  int count, {
  bool art = true,
  bool posters = true,
  Map<String, String>? headers,
}) => [
  for (var i = 1; i <= count; i++)
    _title(i, backdrop: art, poster: posters, headers: headers),
];

/// Alpha's home, shown: a section `Popular` of one title, or of [popular],
/// posterless with no [posters], then [trending] (`Trending` unless given) of [items], live
/// unless [live] is false; loaded, or its last load failed for [failure], a
/// check at [checkHost] among them.
HomeFeedShown _home(
  List<BrowseItem> items, {
  List<BrowseItem>? popular,
  bool live = true,
  bool posters = true,
  String trending = 'Trending',
  RowShape? shape,
  FailureReason? failure,
  String? checkHost,
}) => HomeFeedShown(
  providerId: alphaBase.id,
  name: alphaBase.name,
  provider: alphaBase,
  sections: [
    HomeSection(
      'Popular',
      popular ?? [_title(90, poster: posters)],
      live: live,
    ),
    HomeSection(trending, items, live: live, shape: shape),
  ],
  phase: failure == null ? HomeFeedPhase.loaded : HomeFeedPhase.failed,
  failure: failure,
  check: checkWanted(checkHost),
);

/// A slide's key as Ruling 3E-8 has it: the title's identity, its target's
/// query without its name.
String _keyOf(TitleTarget target) =>
    Uri(queryParameters: target.toQuery()..remove('name')).query;

/// The bookmarks, faked, so that their state streams in fake time: each
/// address's newest bookmark made from it, which [watchMadeFrom] gives as it
/// is listened to and then as [give] changes it. Every address watched is
/// noted in [watched].
final class _Bookmarks extends Fake implements BookmarkStore {
  final _made = <String, Bookmark?>{};
  final _changes = StreamController<String>.broadcast(sync: true);

  /// Every address watched, in order.
  final watched = <String>[];

  /// Makes [bookmark] the newest made from [address], or none.
  void give(String address, Bookmark? bookmark) {
    _made[address] = bookmark;
    _changes.add(address);
  }

  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    watched.add(address);
    StreamSubscription<String>? changes;
    late final StreamController<Bookmark?> out;
    out = StreamController<Bookmark?>(
      onListen: () {
        out.add(_made[address]);
        changes = _changes.stream.listen((changed) {
          if (changed == address) out.add(_made[address]);
        });
      },
      onCancel: () => changes?.cancel(),
    );
    return out.stream;
  }
}

/// A bookmark of the title at [url], made from [madeFrom].
Bookmark _bookmark(String url, {required String madeFrom}) => Bookmark(
  url: url,
  title: url,
  posterUrl: '',
  contentType: 'movie',
  addedAtMs: 1,
  madeFrom: madeFrom,
);

/// One add a [_Toggle] was asked: the item, the address it is made from, and
/// the scope its load runs under.
typedef _Add = ({BrowseItem item, String madeFrom, CallScope scope});

/// [BookmarkToggle], faked: it notes each add and remove, and answers each
/// add with [answer], or, while [pending] is set, when the case completes
/// it.
final class _Toggle implements BookmarkToggle {
  final adds = <_Add>[];
  final removes = <Bookmark>[];
  bool answer = true;
  Completer<bool>? pending;

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) async {
    adds.add((item: item, madeFrom: madeFrom, scope: scope));
    return pending?.future ?? answer;
  }

  @override
  Future<void> remove(Bookmark bookmark) async => removes.add(bookmark);
}

/// A cache manager that fails a fetch with no headers, as a site that wants
/// its `Referer` does, and never answers one with headers. It notes every
/// fetch it is asked for.
final class _HeaderGate extends Fake implements BaseCacheManager {
  final asked = <({String url, Map<String, String>? headers})>[];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    asked.add((url: url, headers: headers));
    if (headers == null || headers.isEmpty) {
      return Stream<FileResponse>.error(
        HttpExceptionWithStatus(
          403,
          'Invalid statusCode: 403',
          uri: Uri.parse(url),
        ),
      );
    }
    return StreamController<FileResponse>().stream;
  }

  @override
  Future<void> removeFile(String key) async {}
}

/// A cache manager every fetch of which fails: dead art.
final class _DeadArt extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream<FileResponse>.error(
    HttpExceptionWithStatus(
      404,
      'Invalid statusCode: 404',
      uri: Uri.parse(url),
    ),
  );

  @override
  Future<void> removeFile(String key) async {}
}

/// Home as a case pumped it, with its fakes.
final class _Home {
  _Home(this.tester, this.navigator, this.bookmarks, this.toggle);

  final WidgetTester tester;
  final FakeNavigator navigator;
  final _Bookmarks bookmarks;
  final _Toggle toggle;

  ProviderContainer get _container => ProviderScope.containerOf(
    tester.element(find.byType(NfToastHost)),
    listen: false,
  );

  /// Continue watching, held at what the case gives.
  FixedContinueWatching get watched =>
      _container.read(continueWatchingProvider.notifier)
          as FixedContinueWatching;

  /// The feed, held at what the case gives.
  FixedHomeFeed get feed =>
      _container.read(homeFeedProvider.notifier) as FixedHomeFeed;
}

/// Pumps Home showing [feed], `Alpha` chosen, as the shell hosts it, laid out
/// like [preset], in [locale], under Reduce Motion when [reduceMotion], its
/// art's addresses rewritten by [resolver] and fetched through [cache] (a
/// SilentCacheManager unless given), its bookmarks [bookmarks] and its toggle
/// [toggle], under a toast host and the chrome's [insets] when given, on a
/// device of [facts]; then lets the controller's state land. With [shown],
/// Home is there only while it says so, as a tab's page is at a tab switch.
Future<_Home> _pump(
  WidgetTester tester, {
  required HomeFeedState feed,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  ArtworkUrlResolver resolver = const PassThroughArtworkUrlResolver(),
  BaseCacheManager? cache,
  _Bookmarks? bookmarks,
  _Toggle? toggle,
  ValueListenable<bool>? shown,
  DeviceFacts facts = homePhoneFacts,
  EdgeInsetsDirectional? insets,
  List<ContinueWatchingItem> watched = const [],
  OtherPlayer? otherPlayer,
  Map<String, String> listed = const {},
}) async {
  final navigator = FakeNavigator();
  final store = bookmarks ?? _Bookmarks();
  final adds = toggle ?? _Toggle();
  Widget screen = const HomeScreen(openPicker: _dismissed);
  if (shown != null) {
    screen = ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, home) => on ? home! : const SizedBox.shrink(),
      child: screen,
    );
  }
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: resolver,
      cacheManager: cache ?? SilentCacheManager(),
      child: NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: screen,
      ),
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ..._overrides(
        feed,
        store,
        adds,
        facts: facts,
        watched: watched,
        otherPlayer: otherPlayer,
      ),
      appNavigatorProvider.overrideWithValue(navigator),
      listedTitlesProvider.overrideWithBuild((ref, notifier) => listed),
    ],
  );
  await _land(tester);
  return _Home(tester, navigator, store, adds);
}

/// What puts Home on [feed], `Alpha` chosen, with the bookmarks [store] and
/// the toggle [toggle], on a device of [facts]: without the app's navigator,
/// which a case gives itself, or the router harness does.
List<Override> _overrides(
  HomeFeedState feed,
  _Bookmarks store,
  _Toggle toggle, {
  DeviceFacts facts = homePhoneFacts,
  List<ContinueWatchingItem> watched = const [],
  OtherPlayer? otherPlayer,
}) => [
  for (final override in homeScreenOverrides(
    choice: _chosen,
    view: _listed,
    feed: feed,
    continueWatching: watched,
    bookmarks: store,
    facts: facts,
    otherPlayer: otherPlayer,
  ))
    if (override.origin != appNavigatorProvider) override,
  bookmarkToggleProvider.overrideWithValue(toggle),
  hostChecksProvider.overrideWithValue(FakeHostChecks()),
];

/// A picker opener whose picker the person dismisses.
Future<ProviderPick?> _dismissed(
  BuildContext context, {
  required HomeChoiceState choice,
}) async => null;

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// The hero on Home.
NfHero _hero(WidgetTester tester) => tester.widget<NfHero>(find.byType(NfHero));

/// [finder] inside the hero.
Finder _inHero(Finder finder) =>
    find.descendant(of: find.byType(NfHero), matching: finder);

/// The hero's Play, by its stop: its label is the locale's.
Finder get _play => _inHero(
  find.byWidgetPredicate((w) => w is NfButton && w.stopId == 'home-hero.play'),
);

/// The hero's icon action whose stop is [stopId].
Finder _iconAction(String stopId) => _inHero(
  find.byWidgetPredicate((w) => w is NfIconButton && w.stopId == stopId),
);

/// The art's name, as a screen reader hears it: `<title>, <position>`.
String? _art(WidgetTester tester) => tester
    .widget<NfInteractive>(
      find.byWidgetPredicate(
        (w) => w is NfInteractive && w.stopId == 'home-hero.art',
      ),
    )
    .semanticLabel;

/// The part of the hero that the kit keys [name].
Finder _part(String name) => find.byKey(ValueKey<String>('nf.hero.$name'));

/// Which of the hero's lines show, from the top down, with its buttons.
List<String> _parts() => [
  for (final name in const ['title', 'meta', 'actions'])
    if (_part(name).evaluate().isNotEmpty) name,
];

/// The art's box.
Finder get _artBox => _part('art');

/// The art's control, the kit's `NfInteractive` round its box: what takes a
/// tap or a fling on the art, where the box itself takes no hit, as the
/// kit's own hero tests reach it.
Finder get _artControl =>
    find.ancestor(of: _artBox, matching: find.byType(NfInteractive)).first;

/// Flings the art toward the start, which pulls the next slide in, and lets
/// the change settle.
Future<void> _next(WidgetTester tester) async {
  await tester.fling(_artControl, const Offset(-300, 0), 1500);
  await tester.pumpAndSettle();
}

/// The slide key Home's page storage holds, read from where the hero writes
/// it: the page's own storage.
Object? _stored(WidgetTester tester) {
  final at = tester.element(find.byType(NfToastHost));
  return PageStorage.of(at).readState(at, identifier: 'home.hero.slide');
}

/// The `NfArtwork` of the backdrop slot [slot].
NfArtwork _slot(WidgetTester tester, int slot) => tester.widget<NfArtwork>(
  find.descendant(
    of: find.byKey(ValueKey<String>('nf.hero.slot.$slot')),
    matching: find.byType(NfArtwork),
  ),
);

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("slides are the hero's titles, keyed by identity, with their "
      'backdrops, logos and headers, and a meta row of the provider, the type, the year '
      "and the rating, those that the provider's list sends", (tester) async {
    final items = [
      _title(1, headers: _headers, year: 2024, score: 7.94),
      _title(
        2,
        logo: true,
        headers: _headers,
        type: MultimediaContentType.series,
        year: 2019,
      ),
      // No backdrop, where others have one: left out (R3-13).
      _title(3, backdrop: false),
      _title(4, type: MultimediaContentType.anime, score: 8),
      _title(5, type: MultimediaContentType.livestream),
      // A list that knows neither may send 0 for both.
      _title(6, type: MultimediaContentType.other, year: 0, score: 0),
      _title(7, type: null),
      _title(8),
      // The eighth with a backdrop: past the hero's seven.
      _title(9),
    ];
    // `Trending` is the hero's section whatever its case and its spaces, and
    // wherever it comes.
    await _pump(tester, feed: _home(items, trending: ' trending '));
    expect(find.byType(HomeHeroView), findsOneWidget);
    final hero = _hero(tester);
    expect(hero.id, 'home-hero');
    final shown = [
      for (final i in [0, 1, 3, 4, 5, 6, 7]) items[i],
    ];
    expect(hero.slides, hasLength(7));
    for (final (i, slide) in hero.slides.indexed) {
      final item = shown[i];
      final why = item.title;
      expect(slide.key, _keyOf(item.target), reason: why);
      expect(slide.key, isNot(contains('name=')), reason: why);
      expect(slide.title, item.title, reason: why);
      expect(slide.backdropUrl, item.backdropUrl, reason: why);
      expect(slide.backdropHeaders, item.artHeaders, reason: why);
      expect(slide.logoUrl, item.logoUrl, reason: why);
      expect(slide.logoHeaders, item.artHeaders, reason: why);
      // A provider's list sends none, as a rule: its slides ask for no page.
      expect(slide.genres, isNull, reason: why);
    }
    expect(
      [
        for (final NfHeroSlide(:provider, :type, :year, :rating) in hero.slides)
          (provider, type, year, rating),
      ],
      [
        ('Alpha', 'Movie', '2024', '7.9'),
        ('Alpha', 'Series', '2019', null),
        ('Alpha', 'Anime', null, '8.0'),
        ('Alpha', 'Live', null, null),
        ('Alpha', null, null, null),
        ('Alpha', null, null, null),
        ('Alpha', 'Movie', null, null),
      ],
    );
    expect(hero.positionLabel(2, 7), '2 of 7');
    // Drawn: the type and the provider as they write themselves, and no word
    // of the section.
    for (final text in ['Alpha', 'Movie', '2024', '7.9']) {
      expect(_inHero(find.text(text)), findsOneWidget, reason: text);
    }
    expect(
      _inHero(find.textContaining(RegExp('trending', caseSensitive: false))),
      findsNothing,
    );
    expect(_art(tester), 'Title 1, 1 of 7');
  });

  testWidgets('the title page is told that the picture of a wide section is no '
      'poster, by Play, More info and the art', (tester) async {
    final items = _titles(1);
    await _pump(tester, feed: _home(items, shape: RowShape.wide));
    for (final way in [_play, _iconAction('home-hero.info'), _artControl]) {
      await tester.tap(way);
      await tester.pump();
      expect(
        takeTitleSeed(tester, HomeScreen, items[0].target),
        TitleSeed(items[0].inLandscape()),
        reason: '$way',
      );
    }
  });

  testWidgets('Play opens the title with auto-play; More info, a tap on the '
      'art and OK on it open it without', (tester) async {
    final items = _titles(3);
    var home = await _pump(tester, feed: _home(items));
    final actions = _hero(tester).actionsFor!(0);
    expect(
      [for (final action in actions) action.id],
      ['play', 'bookmark', 'info'],
    );
    expect(actions.first.kind, NfHeroActionKind.primary);
    expect(actions.first.icon, NfIcons.play);
    expect(actions.last.kind, NfHeroActionKind.icon);
    expect(actions.last.icon, NfIcons.info);
    expect(actions.last.label, 'More info');

    // Each opens it with the slide's own item for the page's first frame.
    void seeded() => expect(
      takeTitleSeed(tester, HomeScreen, items[0].target),
      TitleSeed(items[0]),
    );
    await tester.tap(_play);
    await tester.pump();
    expect(home.navigator.targets, [items[0].target]);
    expect(home.navigator.autoPlays, [true]);
    seeded();
    await tester.tap(_iconAction('home-hero.info'));
    await tester.pump();
    seeded();
    await tester.tap(_artControl);
    await tester.pump();
    seeded();
    expect(home.navigator.targets, [
      items[0].target,
      items[0].target,
      items[0].target,
    ]);
    expect(home.navigator.autoPlays, [true, false, false]);
    // Another slide's own title.
    await _next(tester);
    await tester.tap(_play);
    await tester.pump();
    expect(home.navigator.targets.last, items[1].target);
    expect(home.navigator.autoPlays.last, isTrue);

    // OK on the art, on a TV, where Home's first focus is.
    home = await _pump(tester, feed: _home(items), preset: FormFactorPreset.tv);
    expectFocus('home-hero.art');
    await press(tester, 'O');
    expect(home.navigator.targets, [items[0].target]);
    expect(home.navigator.autoPlays, [false]);
  });

  testWidgets('Play says Resume for a title of Continue watching that goes on '
      'where it was left, as long as it does, and not for a player that takes '
      'no place', (tester) async {
    final items = _titles(3);
    ContinueWatchingItem left(int index, {double? elsewhere}) =>
        ContinueWatchingItem(
          continueItem(at: index + 1).row,
          items[index].target,
          elsewhere: elsewhere,
        );
    String said() => tester.widget<NfButton>(_play).label;
    final home = await _pump(
      tester,
      feed: _home(items),
      // The third one is finished.
      watched: [left(1), left(2, elsewhere: 0.95)],
    );
    expect(said(), 'Play');
    await _next(tester);
    expect(said(), 'Resume');
    await tester.tap(_play);
    await tester.pump();
    expect(home.navigator.targets, [items[1].target]);
    expect(home.navigator.autoPlays, [true]);
    // It is taken out of the history.
    home.watched.give(const []);
    await _land(tester);
    expect(said(), 'Play');
    home.watched.give([left(1)]);
    await _land(tester);
    expect(said(), 'Resume');
    await _next(tester);
    expect(said(), 'Play');

    final placeless = [
      for (final player in kExternalPlayers)
        for (final start in player.starts.values)
          if (!start.takesPlace) OtherPlayer(player, start),
    ].first;
    await _pump(
      tester,
      feed: _home(items),
      watched: [left(0)],
      otherPlayer: placeless,
    );
    expect(said(), 'Play');

    // One that takes a place is told this device's, and of no other: midway
    // here and finished elsewhere, then the other way round.
    final placing = [
      for (final player in kExternalPlayers)
        for (final start in player.starts.values)
          if (start.takesPlace) OtherPlayer(player, start),
    ].first;
    final begun = ContinueWatchingItem(
      continueItem(positionMs: 0).row,
      items[0].target,
      elsewhere: 0.4,
    );
    for (final (item, word) in [
      (left(0, elsewhere: 0.95), 'Resume'),
      (begun, 'Play'),
    ]) {
      await _pump(
        tester,
        feed: _home(items),
        watched: [item],
        otherPlayer: placing,
      );
      expect(said(), word, reason: '$item');
    }
    await _pump(tester, feed: _home(items), watched: [begun]);
    expect(said(), 'Resume');
  });

  testWidgets('Play says Resume too where the details of a title have another '
      'address than its listing', (tester) async {
    final items = _titles(2);
    final listed = items[0].target as ProviderTitle;
    final played = ProviderTitle(
      listed.plugin,
      'https://details.test/of/the/first',
      provider: listed.provider,
    );
    final watched = [ContinueWatchingItem(continueItem(at: 1).row, played)];
    Future<void> show(Map<String, String> titles) =>
        _pump(tester, feed: _home(items), watched: watched, listed: titles);
    await show(const {});
    expect(tester.widget<NfButton>(_play).label, 'Play');
    await show({titleMarkOf(listed): listedMarkOf(played.address)});
    expect(tester.widget<NfButton>(_play).label, 'Resume');
  });

  // Plan 3I, decision 17 (Task 3I-10b): the 48 dp round row 1's heading reach
  // up over the hero's foot.
  testWidgets("a tap a little above row 1's heading opens the row, and one "
      "over it the hero's title", (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
    ]) {
      // More than are in sight, for the row to have its page.
      final popular = [for (var i = 101; i <= 112; i++) _title(i)];
      final items = _titles(3);
      final home = await _pump(
        tester,
        feed: _home(items, popular: popular),
        preset: preset,
      );
      final heading = tester.getCenter(
        find.descendant(
          of: findStop('home-row.0.viewAll'),
          matching: find.byType(Text),
        ),
      );
      final hero = tester.getRect(find.byType(NfHero));
      await tester.tapAt(heading - const Offset(0, 23));
      await tester.pump();
      expect(heading.dy - 23, lessThan(hero.bottom), reason: 'over the foot');
      expect(home.navigator.grids, hasLength(1), reason: preset.name);
      expect(home.navigator.targets, isEmpty, reason: preset.name);
      await tester.tapAt(heading - const Offset(0, 26));
      await tester.pump();
      expect(home.navigator.grids, hasLength(1), reason: preset.name);
      expect(home.navigator.targets, [items[0].target], reason: preset.name);
    }
  });

  testWidgets('Bookmark shows the state from where the title was listed, '
      'adds it, its press held while its load runs, and removes it', (
    tester,
  ) async {
    final items = [..._titles(3), _title(4, backdrop: true)];
    const anime = BrowseItem(
      title: 'An Anime',
      target: AniListTitle(404, name: 'An Anime'),
      backdropUrl: 'https://img.home.test/backdrop/anime.jpg',
      type: MultimediaContentType.anime,
    );
    final bookmarks = _Bookmarks();
    // Title 2's bookmark, keyed by its details address, made from the
    // address its card lists it by.
    final second = _bookmark(
      'https://home.test/details/2',
      madeFrom: 'https://home.test/title/2',
    );
    bookmarks.give('https://home.test/title/2', second);
    final toggle = _Toggle();
    final home = await _pump(
      tester,
      feed: _home([...items, anime]),
      bookmarks: bookmarks,
      toggle: toggle,
    );
    NfIconButton bookmark() =>
        tester.widget<NfIconButton>(_iconAction('home-hero.bookmark'));
    // One name for both states: "Remove from bookmarks, on" would say the wrong
    // thing.
    void expectRead({required bool on}) => expect(
      tester.getSemantics(_iconAction('home-hero.bookmark')),
      isSemantics(label: 'Bookmark', hasToggledState: true, isToggled: on),
    );
    expect(bookmarks.watched, contains('https://home.test/title/1'));
    expect(bookmark().selected, isFalse);
    expect(bookmark().tooltip, 'Add to bookmarks');
    expectRead(on: false);
    expect(bookmark().icon, NfIcons.bookmark);
    expect(bookmark().selectedIcon, NfIcons.bookmarked);

    // Title 2, bookmarked from where it was listed: Remove from bookmarks,
    // which removes that bookmark.
    await _next(tester);
    expect(_art(tester), 'Title 2, 2 of 5');
    expect(bookmark().selected, isTrue);
    expect(bookmark().tooltip, 'Remove from bookmarks');
    expectRead(on: true);
    await tester.tap(_iconAction('home-hero.bookmark'));
    await tester.pump();
    expect(toggle.removes, [second]);
    expect(toggle.adds, isEmpty);

    // Title 3: an add, made from its address, held while its load runs.
    await _next(tester);
    final running = toggle.pending = Completer<bool>();
    await tester.tap(_iconAction('home-hero.bookmark'));
    await tester.pump();
    final add = toggle.adds.single;
    expect(add.item, items[2]);
    expect(add.madeFrom, 'https://home.test/title/3');
    expect(add.scope.isCancelled, isFalse);
    // Busy: a second press adds nothing, and the action stays, enabled, so
    // focus stays on it.
    await tester.tap(_iconAction('home-hero.bookmark'));
    await tester.pump();
    expect(toggle.adds, hasLength(1));
    expect(bookmark().onPressed, isNotNull);
    expect(bookmark().selected, isFalse);
    // It lands: the bookmark made from its address shows it.
    running.complete(true);
    toggle.pending = null;
    final third = _bookmark(
      'https://home.test/details/3',
      madeFrom: 'https://home.test/title/3',
    );
    home.bookmarks.give('https://home.test/title/3', third);
    await tester.pump();
    await tester.pump();
    expect(bookmark().selected, isTrue);
    expect(bookmark().tooltip, 'Remove from bookmarks');
    await tester.tap(_iconAction('home-hero.bookmark'));
    await tester.pump();
    expect(toggle.removes, [second, third]);

    // Title 4: an add that fails says so.
    await _next(tester);
    toggle.answer = false;
    await tester.tap(_iconAction('home-hero.bookmark'));
    await tester.pump();
    await tester.pump();
    expect(toggle.adds, hasLength(2));
    expect(find.text("Couldn't add to bookmarks"), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    // An AniList title is listed by anilist:<id> (plan 3F, Ruling 3F-6):
    // Play, the bookmark, its state read from that address, and More info.
    expect(
      [for (final a in _hero(tester).actionsFor!(4)) a.id],
      ['play', 'bookmark', 'info'],
    );
    expect(bookmarks.watched, contains('anilist:404'));

    // An add still running when Home goes is no longer wanted: its scope is
    // cancelled.
    final late = toggle.pending = Completer<bool>();
    toggle.answer = true;
    await tester.tap(_iconAction('home-hero.bookmark'));
    await tester.pump();
    final scope = toggle.adds.last.scope;
    expect(scope.isCancelled, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(scope.isCancelled, isTrue);
    late.complete(false);
  });

  testWidgets('on a desktop Bookmark and More info carry their words, heard as '
      "on a phone, and are glyphs where the words' room can't hold them whole; "
      'on a phone and a tablet they are glyphs (plan 3S, H6)', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    final bookmarks = _Bookmarks()
      ..give(
        'https://home.test/title/2',
        _bookmark(
          'https://home.test/details/2',
          madeFrom: 'https://home.test/title/2',
        ),
      );
    final toggle = _Toggle();
    final home = await _pump(
      tester,
      feed: _home(_titles(3)),
      preset: FormFactorPreset.desktop,
      bookmarks: bookmarks,
      toggle: toggle,
    );
    NfButton button(String stop) => tester.widget<NfButton>(
      find.byWidgetPredicate((w) => w is NfButton && w.stopId == stop),
    );
    const mark = 'home-hero.bookmark';
    const info = 'home-hero.info';
    expect(button(mark).label, 'Bookmark');
    expect(button(mark).icon, NfIcons.bookmark);
    expect(button(info).label, 'More info');
    void expectHeard({required bool on}) => expect(
      tester.getSemantics(findStop(mark)),
      isSemantics(label: 'Bookmark', hasToggledState: true, isToggled: on),
    );
    expectHeard(on: false);
    final place = tester.getRect(findStop(info));
    // A title that has one: the same words, so nothing beside them moves, and
    // a screen reader says that it is on.
    await _next(tester);
    expect(button(mark).label, 'Bookmark');
    expect(button(mark).icon, NfIcons.bookmarked);
    expectHeard(on: true);
    expect(tester.getRect(findStop(info)), place);
    await tester.tap(findStop(info));
    await tester.pump();
    expect(home.navigator.targets, hasLength(1));
    semantics.dispose();

    // No room for them whole: glyphs, as on a phone.
    for (final (preset, size, scale) in const [
      (FormFactorPreset.desktop, Size(420, 800), 1.0),
      (FormFactorPreset.desktop, Size(1280, 800), 3.0),
      (FormFactorPreset.tabletLandscape, Size(1194, 834), 1.0),
      (FormFactorPreset.phonePortrait, Size(390, 844), 1.0),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await _pump(tester, feed: _home(_titles(3)), preset: preset);
      tester.view.physicalSize = size * preset.devicePixelRatio;
      await tester.pump();
      final why = '${preset.name} $size $scale×';
      for (final stop in [mark, info]) {
        expect(_iconAction(stop), findsOneWidget, reason: '$why: $stop');
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  // The owner, 26 December: "home carousel image is not showing most of the
  // time". Most providers give a title a poster alone.
  testWidgets('titles with no backdrop show their poster, with their headers, '
      'and one with neither the surface with its title', (tester) async {
    final cache = SilentCacheManager();
    final items = [
      _title(1, backdrop: false, headers: _headers),
      _title(2, backdrop: false, logo: true),
      _title(3, blank: true),
    ];
    await _pump(tester, feed: _home(items), cache: cache);
    final hero = _hero(tester);
    expect(
      [
        for (final slide in hero.slides)
          (slide.backdropUrl, slide.posterUrl, slide.posterHeaders),
      ],
      [
        (null, 'https://img.home.test/poster/1.jpg', _headers),
        (null, 'https://img.home.test/poster/2.jpg', null),
        (null, 'https://img.home.test/poster/3.jpg', null),
      ],
    );
    expect(hero.slides[1].logoUrl, 'https://img.home.test/logo/2.png');
    // A phone's art stands upright, and the poster covers it.
    expect(
      (_slot(tester, 0).url, _slot(tester, 0).kind),
      ('https://img.home.test/poster/1.jpg', ArtworkKind.poster),
    );
    expect(cache.askedUrls, contains('https://img.home.test/poster/1.jpg'));

    // With neither the title stands on the surface, and nothing is fetched.
    await _pump(
      tester,
      feed: _home([_title(1, backdrop: false, poster: false)]),
      cache: cache,
    );
    expect(_slot(tester, 0).url, isNull);
    expect(_slot(tester, 1).url, isNull);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('nf.hero.title')),
        matching: find.text('Title 1'),
      ),
      findsOneWidget,
    );
  });

  // Seen on a phone, 25 December: a provider whose rows have wide pictures and
  // whose titles have no backdrop left the hero empty.
  testWidgets("titles with no backdrop in a wide section show the row's own "
      'pictures, which are no posters, with their headers', (tester) async {
    final items = [
      _title(1, backdrop: false, headers: _headers),
      _title(2, blank: true),
      _title(3, backdrop: false, poster: false),
    ];
    await _pump(tester, feed: _home(items, shape: RowShape.wide));
    final slides = _hero(tester).slides;
    expect(
      [for (final slide in slides) slide.backdropUrl],
      [
        'https://img.home.test/poster/1.jpg',
        'https://img.home.test/poster/2.jpg',
      ],
      reason: 'the third has no picture at all',
    );
    expect(slides.first.backdropHeaders, _headers);
    expect(slides.map((slide) => slide.posterUrl), everyElement(isNull));
    expect(_slot(tester, 0).url, 'https://img.home.test/poster/1.jpg');
  });

  testWidgets("a wide section's backdrops go before its row's pictures", (
    tester,
  ) async {
    final items = [_title(1, backdrop: false), _title(2), _title(3)];
    await _pump(tester, feed: _home(items, shape: RowShape.wide));
    expect(
      [for (final slide in _hero(tester).slides) slide.backdropUrl],
      [
        'https://img.home.test/backdrop/2.jpg',
        'https://img.home.test/backdrop/3.jpg',
      ],
    );
  });

  testWidgets('a slide keeps its key from the snapshot to live, so the shown '
      'slide stays', (tester) async {
    // The snapshot: four titles, then the third shown.
    final snapshot = _titles(4);
    final home = await _pump(tester, feed: _home(snapshot, live: false));
    await _next(tester);
    await _next(tester);
    expect(_art(tester), 'Title 3, 3 of 4');
    final storedKey = _stored(tester);
    expect(storedKey, _keyOf(snapshot[2].target));

    // Live: a title above it, and the shown one renamed by its listing.
    final live = [
      _title(0),
      snapshot[0],
      snapshot[1],
      _title(3, name: 'Title 3 Again'),
      snapshot[3],
    ];
    final changes = <NfHeroTransitionPhase>[];
    NfHero.transitionHook = changes.add;
    addTearDown(() => NfHero.transitionHook = null);
    home.feed.emit(_home(live));
    await _land(tester);
    expect(_hero(tester).slides[3].key, _keyOf(snapshot[2].target));
    expect(_art(tester), 'Title 3 Again, 4 of 5');
    // No change ran: the slide is the one it was, and only the shade goes over to
    // its longer title.
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.hasRunningAnimations, isFalse);
    expect(changes, isEmpty);
    expect(_stored(tester), storedKey);
  });

  testWidgets("a provider's art headers reach the slide at the step to live, "
      'and its picture fades in again, as recorded', (tester) async {
    // The snapshot keeps no art header (3D's M13), so its pictures, which
    // Alpha's site wants headers for, fail to the kit's glyph.
    final gate = _HeaderGate();
    final snapshot = _titles(3);
    final home = await _pump(
      tester,
      feed: _home(snapshot, live: false),
      cache: gate,
    );
    await tester.pump();
    await tester.pump();
    expect(_slot(tester, 0).headers, isNull);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('nf.hero.slot.0')),
        matching: find.byIcon(NfIcons.imageOff),
      ),
      findsOneWidget,
    );

    // Live, with the headers: each slide takes them, and the picture shown
    // is fetched again with them, the failure giving way to the kit's
    // surface, from which the picture fades in as it lands (Ruling 3E-8:
    // recorded, not suppressed).
    home.feed.emit(_home(_titles(3, headers: _headers)));
    await _land(tester);
    for (final slide in _hero(tester).slides) {
      expect(slide.backdropHeaders, _headers, reason: slide.title);
    }
    expect(_slot(tester, 0).headers, _headers);
    expect(
      gate.asked.where(
        (fetch) =>
            fetch.url == 'https://img.home.test/backdrop/1.jpg' &&
            mapEquals(fetch.headers, _headers),
      ),
      hasLength(1),
    );
    final slot = find.byKey(const ValueKey<String>('nf.hero.slot.0'));
    expect(
      find.descendant(of: slot, matching: find.byIcon(NfIcons.imageOff)),
      findsNothing,
    );
    final picture = tester.widget<Image>(
      find.descendant(of: slot, matching: find.byType(Image)),
    );
    expect(picture.opacity!.value, 0, reason: 'its fade is yet to run');
    // The slide is the one it was.
    expect(_art(tester), 'Title 1, 1 of 3');
  });

  testWidgets('on a large window the queue reads Up Next, and '
      'the pause toggle shows; below large only the toggle does, on a TV '
      'neither', (tester) async {
    await _pump(
      tester,
      feed: _home(_titles(5)),
      preset: FormFactorPreset.desktop,
    );
    final queue = tester.widget<NfHeroQueue>(find.byType(NfHeroQueue));
    expect(queue.label, _l10n.upNext);
    for (final (part, name) in [
      ('previous', 'Previous slide'),
      ('next', 'Next slide'),
    ]) {
      expect(
        tester.widget<NfIconButton>(_iconAction('home-hero.$part')).tooltip,
        name,
      );
    }
    expect(_inHero(find.text('UP NEXT')), findsOneWidget);
    expect(
      tester.widget<NfIconButton>(_iconAction('home-hero.pause')).tooltip,
      'Pause slideshow',
    );
    await tester.tap(_iconAction('home-hero.pause'));
    await tester.pump();
    expect(
      tester.widget<NfIconButton>(_iconAction('home-hero.pause')).tooltip,
      'Play slideshow',
    );

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.tv,
    ]) {
      await _pump(tester, feed: _home(_titles(5)), preset: preset);
      expect(find.byType(NfHero), findsOneWidget, reason: preset.name);
      expect(find.byType(NfHeroQueue), findsNothing, reason: preset.name);
      for (final part in ['previous', 'next']) {
        expect(
          _iconAction('home-hero.$part'),
          findsNothing,
          reason: '$part, ${preset.name}',
        );
      }
      // A finger can stop it too (plan 7C, R7); on a TV focus in it does.
      expect(
        _iconAction('home-hero.pause'),
        preset == FormFactorPreset.tv ? findsNothing : findsOneWidget,
        reason: preset.name,
      );
    }
  });

  // Plan 3E's lever 2 (Task 3E-13; Rulings 3E-24 and 3E-28, N9): on TV-low,
  // a TV of the low RAM class by the device's facts, the hero decodes its
  // backdrops at ¾ under its scrim. Every other TV, and a desktop, keeps them
  // whole.
  testWidgets('on TV-low the hero decodes its backdrops at ¾; on another TV '
      'and on a desktop, at 1', (tester) async {
    const desktop = DeviceFacts(
      isTv: false,
      isDesktopOs: true,
      osLowRamFlag: false,
      is32BitUserland: false,
      totalRamMb: 16384,
    );
    for (final (facts, preset, scale) in [
      (tvLowFacts, FormFactorPreset.tv, kTvLowBackdropDecodeScale),
      (tvMidFacts, FormFactorPreset.tv, 1.0),
      (desktop, FormFactorPreset.desktop, 1.0),
    ]) {
      final why = '$facts on ${preset.name}';
      await _pump(
        tester,
        feed: _home(_titles(3)),
        preset: preset,
        facts: facts,
      );
      expect(
        tester.widget<NfHero>(find.byType(NfHero)).backdropDecodeScale,
        scale,
        reason: why,
      );
      // Each backdrop's artwork takes it, in both of the kit's slots.
      for (final slot in [0, 1]) {
        final backdrop = tester.widget<NfArtwork>(
          find.descendant(
            of: find.byKey(
              ValueKey<String>('nf.hero.slot.$slot'),
              skipOffstage: false,
            ),
            matching: find.byType(NfArtwork, skipOffstage: false),
            skipOffstage: false,
          ),
        );
        expect(backdrop.decodeScale, scale, reason: '$why: slot $slot');
      }
    }
  });

  // Plan 3S, decision 8: a cover fit in a phone's hero draws 2,667 pixels of a
  // backdrop, 16 MB a slide, from TMDB's original file.
  testWidgets('on a phone, either way up, the hero decodes a backdrop 1,280 px '
      "wide at most, from TMDB's w1280, and on a tablet 1,920; a TV-low's "
      'card, at ¾, takes the w1280 too', (tester) async {
    final films = [
      for (final i in [1, 2, 3])
        BrowseItem(
          title: 'Title $i',
          target: _title(i).target,
          backdropUrl: 'https://image.tmdb.org/t/p/original/backdrop-$i.jpg',
        ),
    ];
    for (final (preset, facts, width, size) in [
      (FormFactorPreset.phonePortrait, homePhoneFacts, 1272, 'w1280'),
      (FormFactorPreset.phonePortrait, phoneLowFacts, 1272, 'w1280'),
      (FormFactorPreset.phoneLandscape, homePhoneFacts, 1272, 'w1280'),
      // TMDB has nothing between 1,280 pixels and the original.
      (FormFactorPreset.tabletPortrait, homePhoneFacts, 1879, 'original'),
      (FormFactorPreset.tabletLandscape, homePhoneFacts, 1879, 'original'),
      // A TV's card, 824 dp wide beside the rail.
      (FormFactorPreset.tv, tvLowFacts, 1272, 'w1280'),
      (FormFactorPreset.tv, tvMidFacts, 1650, 'original'),
    ]) {
      final why = '$facts on ${preset.name}';
      final cache = SilentCacheManager();
      await _pump(
        tester,
        feed: _home(films, posters: false),
        preset: preset,
        facts: facts,
        resolver: const TmdbArtworkUrlResolver(),
        cache: cache,
        insets: preset.isTv
            ? const EdgeInsetsDirectional.only(start: 40)
            : null,
      );
      final picture = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('nf.hero.slot.0')),
          matching: find.byType(Image),
        ),
      );
      expect((picture.image as ResizeImage).width, width, reason: why);
      // The slide that shows, and the one after it, which the hero precaches
      // as its rotation starts: one file each. A TV's rests under first focus,
      // and rotates from the row below.
      if (preset.isTv) await press(tester, 'D');
      await tester.pump(Duration.zero);
      expect(cache.askedUrls, [
        for (final i in [1, 2])
          'https://image.tmdb.org/t/p/$size/backdrop-$i.jpg',
      ], reason: why);
    }
  });

  testWidgets('TV: the hero is one stop, a card under the header: Up focuses '
      'the pill; Down reaches the first row; Left on slide 1 enters the rail; '
      'Right pages and stops on the last; a held arrow pages once', (
    tester,
  ) async {
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      overrides: _overrides(
        // No poster: the router has no NfArtworkScope (Ruling 3B-33, M3),
        // and Home's rails draw their cards' (Task 3E-7).
        _home(_titles(3, art: false, posters: false), posters: false),
        _Bookmarks(),
        _Toggle(),
      ),
    );
    await _land(tester);
    // The page starts at the rail's edge (Ruling 3C-37), and the card on its
    // gutter, 76 dp down (plan 3S, decision 9).
    final edge = ShellInsets.of(tester.element(find.byType(HomeHeroView)));
    expect(edge.start, 40);
    expect(
      tester.getRect(_artBox),
      rectMoreOrLessEquals(const Rect.fromLTWH(88, 76, 824, 280)),
    );
    expectFocus('home-hero.art');
    expect(find.byType(NfButton), findsNothing);
    await press(tester, 'D');
    expectFocus('home-row.0.0');
    await press(tester, 'U');
    expectFocus('home-hero.art');
    await press(tester, 'L');
    expectFocus('rail.home');
    await press(tester, 'R');
    expectFocus('home-hero.art');
    expect(_art(tester), 'Title 1, 1 of 3');
    for (final shown in [
      'Title 2, 2 of 3',
      'Title 3, 3 of 3',
      'Title 3, 3 of 3',
    ]) {
      await hold(tester, 'R', repeats: 5);
      await tester.pumpAndSettle();
      expect(_art(tester), shown);
      expectFocus('home-hero.art');
    }
    // Left pages back while a slide comes before, and held it stops at slide
    // 1: only a press there enters the rail.
    for (final shown in ['Title 2, 2 of 3', 'Title 1, 1 of 3']) {
      await hold(tester, 'L', repeats: 5);
      await tester.pumpAndSettle();
      expect(_art(tester), shown);
      expectFocus('home-hero.art');
    }
    await hold(tester, 'L', repeats: 5);
    expectFocus('rail.home');
    await press(tester, 'R');
    expectFocus('home-hero.art');
    // Up on the art: the header's pill (TVN-12), and held no further.
    await hold(tester, 'U', repeats: 5);
    expectFocus('home-pill');
    await press(tester, 'D');
    expectFocus('home-hero.art');
  });

  testWidgets("a TV's hero, which draws no Bookmark, watches no title's", (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.tv,
      FormFactorPreset.phonePortrait,
    ]) {
      final bookmarks = _Bookmarks();
      await _pump(
        tester,
        feed: _home(_titles(3)),
        preset: preset,
        bookmarks: bookmarks,
      );
      expect(
        bookmarks.watched,
        preset.isTv ? isEmpty : hasLength(3),
        reason: preset.name,
      );
    }
  });

  testWidgets("desktop: Up from the queue's first thumbnail reaches the pill, "
      'by the pause toggle over it and the art', (tester) async {
    await _pump(
      tester,
      feed: _home(_titles(5)),
      preset: FormFactorPreset.desktop,
    );
    stopNode('home-hero.queue.0')!.requestFocus();
    await tester.pump();
    expectFocus('home-hero.queue.0');
    await press(tester, 'U');
    expectFocus('home-hero.pause');
    await press(tester, 'U');
    expectFocus('home-hero.art');
    await press(tester, 'U');
    expectFocus('home-pill');
  });

  testWidgets("the slide shown is kept in the page's storage and comes back "
      'when the hero is built again', (tester) async {
    final shown = ValueNotifier<bool>(true);
    addTearDown(shown.dispose);
    final items = _titles(5);
    final home = await _pump(
      tester,
      feed: _home(items),
      preset: FormFactorPreset.desktop,
      shown: shown,
    );
    expect(_art(tester), 'Title 1, 1 of 5');
    expect(_stored(tester), isNull);
    // The queue's second thumbnail: the third slide.
    await tester.tap(findStop('home-hero.queue.1'));
    await tester.pumpAndSettle();
    expect(_art(tester), 'Title 3, 3 of 5');
    expect(_stored(tester), _keyOf(items[2].target));

    // Home leaves, as at a tab switch, and is built again: on that slide.
    shown.value = false;
    await tester.pump();
    expect(find.byType(NfHero), findsNothing);
    shown.value = true;
    await _land(tester);
    expect(_art(tester), 'Title 3, 3 of 5');
    expect(_hero(tester).initialSlide, 2);

    // Gone from the slides by the next return: the first.
    shown.value = false;
    await tester.pump();
    home.feed.emit(_home([items[0], items[1], items[3]]));
    shown.value = true;
    await _land(tester);
    expect(_art(tester), 'Title 1, 1 of 3');
  });

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets("on a ${preset.name} a person's pause holds when the hero is "
        'built again, until it is taken back', (tester) async {
      final shown = ValueNotifier<bool>(true);
      addTearDown(shown.dispose);
      await _pump(
        tester,
        feed: _home(_titles(3, art: false)),
        preset: preset,
        shown: shown,
      );
      final toggle = _iconAction('home-hero.pause');
      String? tooltip() => tester.widget<NfIconButton>(toggle).tooltip;
      // Home leaves, as at a tab switch, and is built again.
      Future<void> leaveAndReturn() async {
        shown.value = false;
        await tester.pump();
        expect(find.byType(NfHero), findsNothing);
        shown.value = true;
        await _land(tester);
      }

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await leaveAndReturn();
      expect(_hero(tester).initiallyPaused, isTrue);
      expect(tooltip(), 'Play slideshow');
      await tester.pump(const Duration(seconds: 12));
      expect(_art(tester), 'Title 1, 1 of 3');

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await leaveAndReturn();
      expect(_hero(tester).initiallyPaused, isFalse);
      expect(tooltip(), 'Pause slideshow');

      // Stopped on Explore, it stands still here too, with nothing of it in the
      // page's storage, which goes when memory runs short.
      ProviderScope.containerOf(tester.element(find.byType(NfHero)))
          .read(heroHeldProvider.notifier)
          .remember(isHeld: true);
      await leaveAndReturn();
      expect(_hero(tester).initiallyPaused, isTrue);
    });
  }

  testWidgets('under Reduce Motion the hero holds still, with no pause '
      'toggle', (tester) async {
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'reduced' : 'not reduced';
      // Titles with no art, whose turns wait for no picture.
      await _pump(
        tester,
        feed: _home(_titles(3, art: false, posters: false)),
        preset: FormFactorPreset.desktop,
        reduceMotion: reduceMotion,
      );
      expect(_art(tester), 'Title 1, 1 of 3', reason: why);
      expect(
        _iconAction('home-hero.pause'),
        reduceMotion ? findsNothing : findsOneWidget,
        reason: why,
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(
        _art(tester),
        reduceMotion ? 'Title 1, 1 of 3' : 'Title 2, 2 of 3',
        reason: why,
      );
      if (reduceMotion) {
        await tester.pump(const Duration(seconds: 12));
        expect(_art(tester), 'Title 1, 1 of 3', reason: why);
        expect(tester.hasRunningAnimations, isFalse, reason: why);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
      }
    }
  });

  testWidgets("on a phone, either way up, the hero's words stay clear of the "
      'provider pill, at a 24 dp and a 47 dp status bar (Ruling 3E-47(a))', (
    tester,
  ) async {
    // The pill lies over the hero, under the status bar: upright its 48 dp box
    // from the bar's foot and 8 dp (Ruling 3E-14), sideways the page's own on the
    // shell's pill's line, which there is none of here, so right under the bar.
    // The hero's content keeps clear of that band, and upright of the status's row
    // under it: sideways its title takes one line for that.
    for (final (preset, bar) in [
      (FormFactorPreset.phonePortrait, 24.0),
      (FormFactorPreset.phonePortrait, 47.0),
      (FormFactorPreset.phoneLandscape, 24.0),
      (FormFactorPreset.phoneLandscape, 47.0),
    ]) {
      final why = '${preset.name}, ${bar.toInt()} dp';
      tester.view.viewPadding = FakeViewPadding(
        top: bar * preset.devicePixelRatio,
      );
      tester.view.padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      await _pump(tester, feed: _home(_titles(3)), preset: preset);
      final upright = preset == FormFactorPreset.phonePortrait;
      final pill = tester.getRect(
        find.byType(upright ? NfPickerPill : NfPagePill),
      );
      expect(pill.top, upright ? bar + 4 : bar, reason: why);
      expect(
        _hero(tester).contentTopInset,
        // The bar's foot, and the status's line.
        upright ? bar + 56 + pill.height : pill.bottom,
        reason: "$why: the hero's band is the header's",
      );
      expect(_parts(), ['title', 'meta', 'actions'], reason: why);
      for (final name in _parts()) {
        expect(
          tester.getRect(_part(name)).overlaps(pill),
          isFalse,
          reason: '$why: $name',
        );
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("held sideways, over the real shell, the hero's words start "
      "under both pills, the shell's and the provider's, with a status bar "
      'and without, at 1×, 1.3× and 2× text; the title and the buttons always '
      'show', (tester) async {
    // Plan 3S, Task 3S-1a: the two share a line, and the shell's pill, in the
    // middle of the window, reaches 20 dp lower: to 78 dp under the bar.
    const preset = FormFactorPreset.phoneLandscape;
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpRouterApp(
      tester,
      preset: preset,
      overrides: _overrides(
        // No art: the router has no NfArtworkScope (Ruling 3B-33, M3).
        _home(_titles(3, art: false, posters: false), posters: false),
        _Bookmarks(),
        _Toggle(),
      ),
    );
    for (final (window, bar) in const [
      (Size(640, 360), 0.0),
      (Size(640, 360), 24.0),
      (Size(780, 360), 0.0),
      (Size(780, 360), 24.0),
      (Size(844, 390), 0.0),
      (Size(844, 390), 24.0),
    ]) {
      final padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
      tester.view.viewPadding = padding;
      tester.view.padding = padding;
      tester.view.physicalSize = window * preset.devicePixelRatio;
      for (final scale in [1.0, 1.3, 2.0]) {
        final why = '$window, a ${bar.toInt()} dp bar, $scale×';
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await _land(tester);
        expect(tester.takeException(), isNull, reason: why);
        final words = tester.getRect(_part('content'));
        for (final pill in [NfTopPill, NfPagePill]) {
          expect(
            words.top,
            greaterThanOrEqualTo(tester.getRect(find.byType(pill)).bottom),
            reason: '$why: $pill',
          );
        }
        expect(
          _parts(),
          scale == 1
              ? ['title', 'meta', 'actions']
              : containsAll(['title', 'actions']),
          reason: why,
        );
      }
    }
  });

  testWidgets("on a phone held upright, however short, the header's status "
      "lies on none of the hero's words at any text size, and they stay where "
      'they are as it comes and goes', (tester) async {
    // Plan 3S, Task 3S-1a: the status's row is the one under the pill's, and
    // the hero keeps it free whether or not a status shows (rule 5).
    const bar = FakeViewPadding(top: 24 * 3);
    tester.view.viewPadding = bar;
    tester.view.padding = bar;
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Two lines of title, the most a slide has.
    final items = [_title(1, name: 'The Long Night Over Harbor City')];
    final home = await _pump(tester, feed: _home(items));
    for (final (window, parts) in const [
      (Size(320, 568), ['title', 'actions']),
      (Size(360, 640), ['title', 'meta', 'actions']),
      (Size(375, 667), ['title', 'meta', 'actions']),
      (Size(390, 844), ['title', 'meta', 'actions']),
    ]) {
      tester.view.physicalSize = window * 3;
      for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
        final at = '$window, $scale×';
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        home.feed.emit(_home(items));
        await _land(tester);
        expect(findStop('home-status-retry'), findsNothing, reason: at);
        expect(
          _parts(),
          scale == 1 ? parts : containsAll(['title', 'actions']),
          reason: at,
        );
        List<Rect> hero() => [
          for (final name in ['art', 'content', ..._parts()])
            tester.getRect(_part(name)),
        ];
        final still = hero();
        for (final (failure, host) in const [
          (FailureReason.offline, null),
          (FailureReason.needsCheck, 'check.home.test'),
        ]) {
          final why = '$at, ${failure.name}';
          home.feed.emit(_home(items, failure: failure, checkHost: host));
          await _land(tester);
          for (final part in [
            find.byKey(const ValueKey<String>('home.header.status.line')),
            findStop('home-status-retry'),
            if (host != null) findStop('home-status-verify'),
          ]) {
            expect(
              tester.getRect(part).bottom,
              lessThanOrEqualTo(tester.getRect(_part('content')).top),
              reason: '$why: $part',
            );
          }
          expect(hero(), still, reason: why);
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    }
  });

  testWidgets('held sideways, one logo among the slides costs no slide a line: '
      'under both pills the logo is one title line high, under a 24 dp status '
      'bar and in a smaller window too; at 200 % text the title has two lines '
      'and the logo is as high (plan 7C)', (tester) async {
    // Plan 3S, decision 3. Under the shell's pill, 78 dp down, a hero of 273
    // dp has 159 left for its words and its buttons, and at one title line
    // they are 126 high. In a smaller window, or under a status bar, the hero
    // grows until the meta row fits (Task 3S-6).
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (window, bar, scale, box, line) in const [
      (Size(844, 390), 0.0, 1.0, 38.0, 38.0),
      (Size(844, 390), 24.0, 1.0, 38.0, 38.0),
      (Size(640, 360), 24.0, 1.0, 38.0, 38.0),
      (Size(844, 390), 24.0, 2.0, 98.0, 49.0),
    ]) {
      final foot = bar + 78;
      tester.view.viewPadding = FakeViewPadding(top: bar * 3);
      tester.view.padding = FakeViewPadding(top: bar * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await _pump(
        tester,
        feed: _home([_title(1, logo: true), _title(2)]),
        preset: FormFactorPreset.phoneLandscape,
        insets: EdgeInsetsDirectional.only(top: foot),
      );
      tester.view.physicalSize = window * 3;
      await _land(tester);
      for (final logo in [true, false]) {
        final why =
            '$window, a ${bar.toInt()} dp bar, at $scale, '
            '${logo ? 'the logo' : 'the title'}';
        expect(_parts(), ['title', 'meta', 'actions'], reason: why);
        // The logo in its box, or this title of one line in its place, and
        // every button.
        final shown = find.descendant(
          of: _part('title'),
          matching: logo ? find.byType(NfArtwork) : find.text('Title 2'),
        );
        expect(shown, findsOneWidget, reason: why);
        expect(
          tester.getSize(_part('title')).height,
          logo ? box : inInclusiveRange(line - 1, line),
          reason: why,
        );
        expect(_play, findsOneWidget, reason: why);
        expect(_iconAction('home-hero.info'), findsOneWidget, reason: why);
        expect(_iconAction('home-hero.bookmark'), findsOneWidget, reason: why);
        expect(
          tester.getRect(_part('content')).top,
          greaterThanOrEqualTo(foot),
          reason: why,
        );
        expect(tester.takeException(), isNull, reason: why);
        if (logo) await _next(tester);
      }
    }
  });

  testWidgets("right to left, the hero's content and keys mirror", (
    tester,
  ) async {
    // How far the words lie in from the art: a gutter on a desktop, and the
    // board's 64 px in a TV's card.
    for (final (preset, inset) in [
      (FormFactorPreset.desktop, 48.0),
      (FormFactorPreset.tv, 32.0),
    ]) {
      for (final rtl in [false, true]) {
        final why = '${preset.name} ${rtl ? 'rtl' : 'ltr'}';
        final l10n = lookupAppLocalizations(Locale(rtl ? 'ar' : 'en'));
        await _pump(
          tester,
          feed: _home(_titles(3)),
          preset: preset,
          locale: rtl ? const Locale('ar') : null,
        );
        final art = tester.getRect(_artBox);
        final content = tester.getRect(_part('content'));
        if (rtl) {
          expect(
            content.right,
            moreOrLessEquals(art.right - inset),
            reason: why,
          );
        } else {
          expect(content.left, moreOrLessEquals(art.left + inset), reason: why);
        }
        if (!preset.isTv) {
          // Play leads the row from the start edge.
          final play = tester.getRect(_play);
          final info = tester.getRect(findStop('home-hero.info'));
          expect(
            rtl ? play.left > info.right : play.right < info.left,
            isTrue,
            reason: why,
          );
          continue;
        }
        // The end direction pages forward, the start direction back.
        expectFocus('home-hero.art');
        await press(tester, rtl ? 'L' : 'R');
        await tester.pumpAndSettle();
        expect(
          _art(tester),
          'Title 2, ${l10n.homeSlidePosition(2, 3)}',
          reason: why,
        );
        await press(tester, rtl ? 'R' : 'L');
        await tester.pumpAndSettle();
        expect(
          _art(tester),
          'Title 1, ${l10n.homeSlidePosition(1, 3)}',
          reason: why,
        );
        expectFocus('home-hero.art');
      }
    }
  });

  // -- Goldens -----------------------------------------------------------------

  // Two slides: the first with a backdrop, loading as the cache never
  // answers, and its words, the second with a logo. The third title, with no
  // backdrop, isn't a slide, as the hero keeps the titles that have one
  // (Ruling 3E-8): Trending's rail shows it (Task 3E-7). Right to left is
  // Arabic, as the app gets its direction from its locale (1E Ruling 30).
  final golden = [
    _title(1, name: 'The Long Night Over Harbor City'),
    _title(2, logo: true, type: MultimediaContentType.series),
    _title(3, backdrop: false, type: MultimediaContentType.anime),
  ];
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('golden: home hero, ${preset.name}, $dir', (tester) async {
        await _pump(
          tester,
          feed: _home(golden),
          preset: preset,
          locale: locale,
        );
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(HomeScreen),
          matchesGoldenFile('goldens/home_hero_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }
  testWidgets('golden: home hero, desktop, reduce-motion, ltr', (tester) async {
    await _pump(
      tester,
      feed: _home(golden),
      preset: FormFactorPreset.desktop,
      reduceMotion: true,
    );
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_hero_desktop_reduce-motion_ltr.png'),
    );
  }, skip: skipGoldens);
  // Dead art (Rulings 3C-58 and 3C-69): the title in the place of a dead logo
  // (plan 3S), over two dead backdrops, of which the first shows the kit's
  // failed glyph.
  testWidgets('golden: home hero, dead art, tv, ltr', (tester) async {
    await _pump(
      tester,
      feed: _home([_title(1, logo: true), _title(2)]),
      preset: FormFactorPreset.tv,
      cache: _DeadArt(),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_hero_dead-art_tv_ltr.png'),
    );
  }, skip: skipGoldens);
}
