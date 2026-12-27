// Plan 3F (Task 3F-11; Rulings 3F-16, 3F-36, 3F-39 (N9), 3F-72 and 3F-73;
// R3-18, SRCH-24, SRCH-25, R-SRCH-01, TVN-12) and plan 3S (decisions 15 and
// 16): Explore's hero, ExploreHero over the kit's NfHero.
//
// - Its slides: TMDB's title in en-US, the list's backdrop, the details'
//   logo, and a meta row of the type word, up to three genres, the year and
//   the rating above 0 (plan 3S, H5); Anime's title in the title language, the
//   fanart else the banner, the clear logo, the type word, three genres and
//   the year, and no rating. From a tablet up the line above the title says
//   which list it is from, where the feed names one (plan 3S, decision 16).
//   Each slide is known by its title alone, so a title-language change keeps
//   the slide shown.
// - Its one action, More info, the primary button (SRCH-25), which a TV's
//   card, one stop, doesn't have (plan 3S, decision 6): it, a tap on
//   the art and OK on it open the slide's title; Up on the art is the
//   screen's onUp.
// - Its slot: NfHero.heightOf in every state, a static skeleton in the art's
//   frame (NfHero.artFrameOf; Ruling 3F-72) while it loads, heard as Loading
//   in a live region (Ruling 3F-73). With no slide a card there says why, with
//   Retry or Clear where either helps, which on a TV is the hero's one stop
//   (plan 3S, decision 15).
// - Its ask (Ruling 3F-36): wantHero after its first frame, and again after
//   the frame when feedGeneration or the mode changes (Ruling 3F-72),
//   never in a build; a hero gone before its frame asks nothing.
// - The slide shown, kept in the page's storage under
//   explore.<mode>.hero.slide, each mode its own.
// - How large its backdrops decode (heroBackdropScaleOf), and the file they
//   ask TMDB for: ¾ on TV-low (lever 2), whose card then takes the 1,280 one,
//   and on a phone and a tablet no wider than 1,280 and 1,920 pixels (plan 3S,
//   decision 8).
// - The kit's queue, "Up next", and its pause toggle on a large window
//   alone; right to left, which is Arabic (1E Ruling 30), beside a TV's rail;
//   Reduce Motion.
//
// The hero is pumped as Explore's page will hold it (pumpAppScreen), given
// the view Explore's controller shows over the fixed feed (FixedExploreFeed),
// whose calls a case reads and whose next state a case gives with `emit`,
// under an NfArtworkScope whose cache manager never answers
// (SilentCacheManager), so nothing is fetched. The screen and its goldens are
// Task 3F-13a's.
//
// Every title, genre, id and address is made up.
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkUrlResolver,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfFocusRing,
        NfHero,
        NfHeroActionKind,
        NfHeroQueue,
        NfHeroSlide,
        NfHeroTransitionPhase,
        NfIconButton,
        NfIcons,
        NfInteractive,
        NfLettersFeet,
        NfSkeleton,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show AniListTitle, DeviceFacts, MultimediaContentType, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show AniListMedia, AniListTitleLanguage, TmdbListItem;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press, stopNode;
import 'package:skystream/common/artwork/tmdb_artwork_url_resolver.dart';
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/hero_held.dart';
import 'package:skystream/common/metadata/explore_feed.dart'
    show
        ExploreAniListSlide,
        ExploreFeedLive,
        ExploreFeedState,
        ExploreHeroIdle,
        ExploreHeroLoad,
        ExploreHeroLoading,
        ExploreHeroNone,
        ExploreHeroShown,
        ExploreNoSlides,
        ExploreTmdbSlide,
        exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart'
    show ExploreFilters, ExploreMode, kExploreDefaultLanguage;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/band_sliver.dart' show heroFootOf;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExplorePage;
import 'package:skystream/features/explore/presentation/explore_hero.dart';
import 'package:skystream/features/explore/presentation/explore_hero_message.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations, lookupAppLocalizations;

import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import '../../support/title_seed_of.dart' show takeTitleSeed;
import '../developer/support/fakes.dart' show FakeNavigator;
import '../home/support/home_screen_fakes.dart' show phoneLowFacts;
import 'support/explore_fakes.dart';

// -- Made-up slides and states ------------------------------------------------

/// The made-up backdrop of TMDB's title [id], as a list gives it.
String _backdropOf(int id) => 'https://img.explore.test/backdrop/$id.jpg';

/// The made-up logo of TMDB's title [id], as its details give it.
String _logoOf(int id) => 'https://img.explore.test/logo/$id.png';

/// The made-up fanart of anime [id], as its mapping gives it.
String _fanartOf(int id) => 'https://img.explore.test/fanart/$id.jpg';

/// The made-up banner of anime [id], as AniList gives it.
String _bannerOf(int id) => 'https://img.explore.test/banner/$id.jpg';

/// The made-up clear logo of anime [id], as its mapping gives it.
String _clearLogoOf(int id) => 'https://img.explore.test/clearlogo/$id.png';

/// The made-up TMDB slide [id]: the film `Made-up film <id>`, or the series
/// `Made-up series <id>` when [series], with the list's backdrop unless
/// [backdrop] is false, its details' logo when [logo] and their [genres],
/// released in [year], and the vote average [vote].
ExploreTmdbSlide _tmdbSlide(
  int id, {
  bool series = false,
  bool backdrop = true,
  bool logo = false,
  List<String> genres = const [],
  int? year,
  double? vote = 7.5,
}) => ExploreTmdbSlide(
  item: TmdbListItem(
    kind: series ? TmdbKind.tv : TmdbKind.movie,
    id: id,
    title: series ? 'Made-up series $id' : 'Made-up film $id',
    backdropUrl: backdrop ? _backdropOf(id) : null,
    releaseDate: year == null ? null : DateTime.utc(year, 5),
    voteAverage: vote,
    originalLanguage: 'en',
  ),
  logoUrl: logo ? _logoOf(id) : null,
  genres: genres,
);

/// The made-up anime slide [id], a film when [movie]: titled in each
/// language, of 2024, scored 80, with four genres, its mapping's fanart and
/// clear logo unless [fanart] or [logo] is false, and AniList's banner unless
/// [banner] is false.
ExploreAniListSlide _animeSlide(
  int id, {
  bool movie = false,
  bool fanart = true,
  bool logo = true,
  bool banner = true,
}) => ExploreAniListSlide(
  media: AniListMedia(
    id: id,
    titleEnglish: 'Made-up anime $id',
    titleRomaji: 'Meido appu $id',
    titleNative: 'Tsukurimono $id',
    bannerUrl: banner ? _bannerOf(id) : null,
    format: movie ? 'MOVIE' : 'TV',
    status: 'FINISHED',
    seasonYear: 2024,
    startYear: 2024,
    averageScore: 80,
    genres: const ['Action', 'Drama', 'Comedy', 'Fantasy'],
  ),
  logoUrl: logo ? _clearLogoOf(id) : null,
  fanartUrl: fanart ? _fanartOf(id) : null,
);

/// Explore's feed in [mode], TMDB unless given: TMDB's hero [tmdb] at
/// [generation] in the Explore language [language], and Anime's hero [anime]
/// at [animeGeneration] in the title language [titleLanguage], each idle
/// unless given, with every row idle; TMDB's under [filters].
ExploreFeedLive _live({
  ExploreMode mode = ExploreMode.tmdb,
  ExploreHeroLoad tmdb = const ExploreHeroIdle(),
  ExploreHeroLoad anime = const ExploreHeroIdle(),
  int generation = 1,
  int animeGeneration = 2,
  String language = kExploreDefaultLanguage,
  AniListTitleLanguage titleLanguage = AniListTitleLanguage.english,
  ExploreFilters filters = const ExploreFilters(),
}) => exploreLive(
  mode: mode,
  language: language,
  titleLanguage: titleLanguage,
  tmdb: exploreModeFeed(
    ExploreMode.tmdb,
    filters: filters,
    generation: generation,
    hero: tmdb,
  ),
  anime: exploreModeFeed(
    ExploreMode.anime,
    generation: animeGeneration,
    hero: anime,
  ),
);

/// A desktop of 16 GB.
const _desktopFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: true,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 16384,
);

// -- The harness --------------------------------------------------------------

/// The hero as Explore's page holds it: given the mode, the hero and the feed
/// generation of the view Explore's controller shows, [onUp], and how much of
/// its top the header and the chips cover, [topInset].
///
/// With [probe], a box built after the hero, in each build of the two, hands
/// [probe] its context: what [probe] reads there was so as the hero's
/// `initState`, `didUpdateWidget` and `build` ended, before the frame's own
/// callbacks ran.
class _Hero extends ConsumerWidget {
  const _Hero({required this.onUp, this.probe, this.topInset = 0});

  final bool Function() onUp;

  final double topInset;

  final void Function(BuildContext context)? probe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(exploreControllerProvider);
    final body = view.body;
    final probe = this.probe;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (body is ExplorePage)
              ExploreHero(
                mode: view.mode,
                hero: body.hero,
                feedGeneration: body.feedGeneration,
                topInset: topInset,
                onUp: onUp,
              ),
            if (probe != null)
              Builder(
                builder: (context) {
                  probe(context);
                  return const SizedBox.shrink();
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// The hero as a case pumped it, with its fakes.
final class _Explore {
  _Explore(this.tester);

  final WidgetTester tester;

  /// What notes each title the hero opens.
  final navigator = FakeNavigator();

  /// How many times Up on the art called the screen's onUp.
  int ups = 0;

  /// The feed, held at what the case gives.
  FixedExploreFeed get feed =>
      _feedOf(tester.element(find.byType(ShellInsets)));
}

/// The fixed feed of the app [context] lies in.
FixedExploreFeed _feedOf(BuildContext context) => ProviderScope.containerOf(
  context,
  listen: false,
).read(exploreFeedProvider.notifier) as FixedExploreFeed;

/// How many times [feed] was asked for a hero.
int _asks(FixedExploreFeed feed) =>
    feed.calls.where((call) => call.startsWith('wantHero')).length;

/// Pumps the hero over [state] laid out like [preset], on a device of
/// [facts] (a TV's of the middle class on a TV, else a phone's, unless
/// given), in [locale], under Reduce Motion when [reduceMotion], with the
/// shell's chrome [inset] at the start, its art's addresses rewritten by
/// [resolver] and fetched through [cache], and lets the controller's state
/// land. With [shown], the hero is there only while it says so, as a tab's
/// page is at a tab switch; with [probe], the harness's probe is built after
/// it ([_Hero]); [topInset] of its top lies under a header.
Future<_Explore> _pump(
  WidgetTester tester, {
  required ExploreFeedState state,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts? facts,
  Locale? locale,
  bool reduceMotion = false,
  double inset = 0,
  ArtworkUrlResolver resolver = const PassThroughArtworkUrlResolver(),
  SilentCacheManager? cache,
  ValueListenable<bool>? shown,
  void Function(BuildContext context)? probe,
  double topInset = 0,
}) async {
  final explore = _Explore(tester);
  Widget hero = _Hero(
    topInset: topInset,
    onUp: () {
      explore.ups++;
      return true;
    },
    probe: probe,
  );
  if (shown != null) {
    hero = ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, hero) => on ? hero! : const SizedBox.shrink(),
      child: hero,
    );
  }
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: resolver,
      cacheManager: cache ?? SilentCacheManager(),
      child: ShellInsets(
        insets: EdgeInsetsDirectional.only(start: inset),
        child: hero,
      ),
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: exploreScreenOverrides(
      state: state,
      facts: facts ?? (preset.isTv ? exploreTvMidFacts : explorePhoneFacts),
      navigator: explore.navigator,
      locale: locale ?? const Locale('en'),
    ),
  );
  await _land(tester);
  return explore;
}

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Builds what is dirty now and lets go of what left, with no frame: what a
/// frame's build does, without its layout, its paint, or the callbacks
/// queued for after it.
void _buildNow(WidgetTester tester) {
  tester.binding.buildOwner!
    ..buildScope(tester.binding.rootElement!)
    ..finalizeTree();
}

/// The kit's hero.
NfHero _nfHero(WidgetTester tester) =>
    tester.widget<NfHero>(find.byType(NfHero));

/// The meta row of each of [slides]: its type, its genres, its year and its
/// rating.
List<(String?, String?, String?, String?)> _metaOf(List<NfHeroSlide> slides) =>
    [
      for (final NfHeroSlide(:type, :genres, :year, :rating) in slides)
        (type, genres, year, rating),
    ];

/// [finder] inside Explore's hero.
Finder _inHero(Finder finder) =>
    find.descendant(of: find.byType(ExploreHero), matching: finder);

/// The skeleton in the hero's slot.
Finder get _skeleton => _inHero(find.byType(NfSkeleton));

/// The corners of the skeleton's box, as it paints them.
BorderRadiusGeometry? _corners(WidgetTester tester) =>
    (tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: _skeleton,
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration)
        .borderRadius;

/// The app's words, in the language the hero shows, for nothing to show.
String _nothingHere(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(ExploreHero)))!
        .exploreNothingHere;

/// The card in the hero's place that says why it has no slide.
Finder get _message => _inHero(find.byType(ExploreHeroMessage));

/// The card's own box: what it draws its ground on.
Finder get _messageBox =>
    find.descendant(of: _message, matching: find.byType(DecoratedBox)).first;

/// The card's one button.
Finder get _messageButton =>
    find.descendant(of: _message, matching: find.byType(NfButton));

/// What a screen reader hears Loading from, in the hero.
Finder get _loading => _inHero(find.bySemanticsLabel('Loading…'));

/// Expects a screen reader to hear Loading on the hero's slot, in a live
/// region, for [why] (Ruling 3F-73).
void _expectLoading(WidgetTester tester, String why) {
  expect(_loading, findsOneWidget, reason: why);
  expect(
    tester.getSemantics(_loading),
    isSemantics(label: 'Loading…', isLiveRegion: true),
    reason: why,
  );
  // On the slot: its node's box is the hero's.
  expect(
    tester.getRect(_loading),
    tester.getRect(find.byType(ExploreHero)),
    reason: why,
  );
}

/// More info, by its stop: its label is the locale's.
Finder get _info => _inHero(
  find.byWidgetPredicate(
    (w) => w is NfButton && w.stopId == 'explore-hero.info',
  ),
);

/// The hero's icon action whose stop is [stopId].
Finder _iconAction(String stopId) => _inHero(
  find.byWidgetPredicate((w) => w is NfIconButton && w.stopId == stopId),
);

/// The art's name, as a screen reader hears it: `<title>, <position>`.
String? _art(WidgetTester tester) => tester
    .widget<NfInteractive>(
      find.byWidgetPredicate(
        (w) => w is NfInteractive && w.stopId == 'explore-hero.art',
      ),
    )
    .semanticLabel;

/// The art's box.
Finder get _artBox => find.byKey(const ValueKey<String>('nf.hero.art'));

/// The art's control, the kit's `NfInteractive` round its box: what takes a
/// tap or a fling on the art.
Finder get _artControl =>
    find.ancestor(of: _artBox, matching: find.byType(NfInteractive)).first;

/// Flings the art toward the start, which pulls the next slide in, and lets
/// the change settle.
Future<void> _next(WidgetTester tester) async {
  await tester.fling(_artControl, const Offset(-300, 0), 1500);
  await tester.pumpAndSettle();
}

/// What the page's storage keeps under [identifier]: where the hero writes
/// the key of the slide it shows.
Object? _stored(WidgetTester tester, String identifier) {
  final at = tester.element(find.byType(ShellInsets));
  return PageStorage.of(at).readState(at, identifier: identifier);
}

/// The `NfArtwork` of the kit's backdrop slot [slot], shown or hidden.
NfArtwork _slot(WidgetTester tester, int slot) => tester.widget<NfArtwork>(
  find.descendant(
    of: find.byKey(ValueKey<String>('nf.hero.slot.$slot'), skipOffstage: false),
    matching: find.byType(NfArtwork, skipOffstage: false),
    skipOffstage: false,
  ),
);

/// Expects the hero's slot to hold a static skeleton [height] high, and no
/// kit hero, for [why]; gives the skeleton's box.
Rect _expectSkeleton(WidgetTester tester, double height, String why) {
  expect(find.byType(NfHero), findsNothing, reason: why);
  expect(_skeleton, findsOneWidget, reason: why);
  expect(tester.getSize(find.byType(ExploreHero)).height, height, reason: why);
  final box = tester.getRect(_skeleton);
  expect(box.height, height, reason: why);
  // Static: nothing moves, and no frame is asked for.
  expect(tester.hasRunningAnimations, isFalse, reason: why);
  expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
  return box;
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a TMDB slide shows its title in en-US, the backdrop, the '
      "details' logo, the year, the type word, up to three genres, and its "
      'rating behind a star above 0', (tester) async {
    final hero = ExploreHeroShown([
      _tmdbSlide(
        1,
        logo: true,
        genres: const [
          'Made-up drama',
          'Made-up comedy',
          'Made-up action',
          'Made-up crime',
        ],
        year: 2024,
      ),
      _tmdbSlide(2, series: true, genres: const ['Made-up crime'], vote: 8),
      _tmdbSlide(3, backdrop: false, vote: 0),
      _tmdbSlide(4, series: true, vote: null),
    ]);
    // The Explore language filters TMDB's titles by their own language and
    // never translates them: the lists ask them in en-US, and a slide shows
    // the list's title.
    await _pump(
      tester,
      state: _live(tmdb: hero, language: 'ko-KR'),
    );
    final nf = _nfHero(tester);
    expect(nf.id, 'explore-hero');
    expect(nf.positionLabel(2, 4), '2 of 4');
    final slides = nf.slides;
    expect(
      [for (final slide in slides) slide.title],
      [
        'Made-up film 1',
        'Made-up series 2',
        'Made-up film 3',
        'Made-up series 4',
      ],
    );
    expect(
      [for (final slide in slides) slide.backdropUrl],
      [_backdropOf(1), _backdropOf(2), null, _backdropOf(4)],
    );
    expect(
      [for (final slide in slides) slide.logoUrl],
      [_logoOf(1), null, null, null],
    );
    const genres = 'Made-up drama · Made-up comedy · Made-up action';
    expect(_metaOf(slides), [
      ('Movie', genres, '2024', '7.5'),
      ('Series', 'Made-up crime', null, '8.0'),
      ('Movie', null, null, null),
      ('Series', null, null, null),
    ]);
    // Each known by its title alone, its name left out; none with art headers or
    // a name of its own for a reader.
    expect(
      [for (final slide in slides) slide.key],
      [
        'kind=tmdb&type=movie&id=1',
        'kind=tmdb&type=tv&id=2',
        'kind=tmdb&type=movie&id=3',
        'kind=tmdb&type=tv&id=4',
      ],
    );
    for (final slide in slides) {
      // The page's header names the source, for every slide.
      expect(slide.provider, isNull, reason: slide.title);
      expect(slide.backdropHeaders, isNull, reason: slide.title);
      expect(slide.logoHeaders, isNull, reason: slide.title);
      expect(slide.semanticLabel, isNull, reason: slide.title);
    }

    // Drawn: the logo in the title's place, the year, the type and the genres as
    // they are written, and the rating behind its star, the one sign of the line.
    expect(
      _inHero(
        find.byWidgetPredicate((w) => w is NfArtwork && w.url == _logoOf(1)),
      ),
      findsOneWidget,
    );
    for (final text in ['Movie', genres, '2024', '7.5']) {
      expect(_inHero(find.text(text)), findsOneWidget, reason: text);
    }
    expect(_inHero(find.byIcon(NfIcons.calendar)), findsNothing);
    expect(_inHero(find.byIcon(NfIcons.starFilled)), findsOneWidget);
    expect(_art(tester), 'Made-up film 1, 1 of 4');
    // A series rated 8: "8.0".
    await _next(tester);
    expect(_art(tester), 'Made-up series 2, 2 of 4');
    expect(_inHero(find.text('Series')), findsOneWidget);
    expect(_inHero(find.byIcon(NfIcons.calendar)), findsNothing);
    expect(_inHero(find.byIcon(NfIcons.starFilled)), findsOneWidget);
    expect(_inHero(find.text('8.0')), findsOneWidget);
    // Rated 0, then unrated: no star, and no rating.
    for (final shown in [
      'Made-up film 3, 3 of 4',
      'Made-up series 4, 4 of 4',
    ]) {
      await _next(tester);
      expect(_art(tester), shown);
      expect(
        _inHero(find.byIcon(NfIcons.starFilled)),
        findsNothing,
        reason: shown,
      );
      expect(_inHero(find.text('0.0')), findsNothing, reason: shown);
    }

    // In Hindi the type word is the app's, and the title still TMDB's, in
    // en-US.
    final hindi = lookupAppLocalizations(const Locale('hi'));
    expect(hindi.movie, isNot('Movie'));
    await _pump(
      tester,
      state: _live(tmdb: hero),
      locale: const Locale('hi'),
    );
    final inHindi = _nfHero(tester).slides;
    expect(inHindi.first.title, 'Made-up film 1');
    expect(inHindi.first.type, hindi.movie);
    expect(inHindi[1].type, hindi.series);
    expect(inHindi.first.rating, '7.5');
  });

  testWidgets('an Anime slide shows its title in the title language, the '
      'fanart else the banner, the clear logo, the type word, three genres and '
      'the year, and no rating', (tester) async {
    final hero = ExploreHeroShown([
      _animeSlide(1),
      _animeSlide(2, movie: true, fanart: false, logo: false),
      _animeSlide(3, fanart: false, banner: false),
    ]);
    final explore = await _pump(
      tester,
      state: _live(
        mode: ExploreMode.anime,
        anime: hero,
        titleLanguage: AniListTitleLanguage.romaji,
      ),
    );
    final slides = _nfHero(tester).slides;
    expect(
      [for (final slide in slides) slide.title],
      ['Meido appu 1', 'Meido appu 2', 'Meido appu 3'],
    );
    expect(
      [for (final slide in slides) slide.backdropUrl],
      [_fanartOf(1), _bannerOf(2), null],
    );
    expect(
      [for (final slide in slides) slide.logoUrl],
      [_clearLogoOf(1), null, _clearLogoOf(3)],
    );
    // AniList's score is never shown (R-SRCH-01).
    const genres = 'Action · Drama · Comedy';
    expect(_metaOf(slides), const [
      ('Anime', genres, '2024', null),
      ('Movie', genres, '2024', null),
      ('Anime', genres, '2024', null),
    ]);
    final keys = [for (final slide in slides) slide.key];
    expect(keys, [
      'kind=anilist&id=1',
      'kind=anilist&id=2',
      'kind=anilist&id=3',
    ]);
    for (final slide in slides) {
      expect(slide.backdropHeaders, isNull, reason: slide.title);
      expect(slide.logoHeaders, isNull, reason: slide.title);
    }

    // Drawn: the clear logo, the type word, three genres and the year, and no
    // star.
    expect(
      _inHero(
        find.byWidgetPredicate(
          (w) => w is NfArtwork && w.url == _clearLogoOf(1),
        ),
      ),
      findsOneWidget,
    );
    for (final text in ['Anime', genres, '2024']) {
      expect(_inHero(find.text(text)), findsOneWidget, reason: text);
    }
    expect(_inHero(find.byIcon(NfIcons.starFilled)), findsNothing);
    expect(_inHero(find.text('8.0')), findsNothing);
    expect(_art(tester), 'Meido appu 1, 1 of 3');
    // A film: its type word, over AniList's banner, and still no star.
    await _next(tester);
    expect(_art(tester), 'Meido appu 2, 2 of 3');
    expect(_inHero(find.text('Movie')), findsOneWidget);
    expect(_inHero(find.byIcon(NfIcons.starFilled)), findsNothing);

    // Another title language words the slides in place: the slide shown
    // keeps its key, so it stays.
    final changes = <NfHeroTransitionPhase>[];
    NfHero.transitionHook = changes.add;
    addTearDown(() => NfHero.transitionHook = null);
    explore.feed.emit(
      _live(
        mode: ExploreMode.anime,
        anime: hero,
        titleLanguage: AniListTitleLanguage.native,
      ),
    );
    await _land(tester);
    final native = _nfHero(tester).slides;
    expect(
      [for (final slide in native) slide.title],
      ['Tsukurimono 1', 'Tsukurimono 2', 'Tsukurimono 3'],
    );
    expect([for (final slide in native) slide.key], keys);
    expect(_art(tester), 'Tsukurimono 2, 2 of 3');
    // Only the shade goes over to its longer title.
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.hasRunningAnimations, isFalse);
    expect(changes, isEmpty);
  });

  testWidgets("each slide has one action, More info, the primary button; it "
      "and onOpen open the slide's title; a TV's card has no button", (
    tester,
  ) async {
    final hero = ExploreHeroShown([
      _tmdbSlide(1, year: 2019),
      _tmdbSlide(2, series: true),
      _tmdbSlide(3),
    ]);
    var explore = await _pump(tester, state: _live(tmdb: hero));
    final nf = _nfHero(tester);
    for (var slide = 0; slide < 3; slide++) {
      final why = 'slide $slide';
      final actions = nf.actionsFor!(slide);
      expect(actions, hasLength(1), reason: why);
      final info = actions.single;
      expect(info.id, 'info', reason: why);
      expect(info.label, 'More info', reason: why);
      expect(info.kind, NfHeroActionKind.primary, reason: why);
      expect(info.icon, NfIcons.info, reason: why);
    }
    // Drawn as the one button, filled: no Play and no Bookmark (R3-18).
    expect(_inHero(find.byType(NfButton)), findsOneWidget);
    expect(tester.widget<NfButton>(_info).style, NfButtonStyle.filled);
    expect(tester.widget<NfButton>(_info).label, 'More info');
    // Beside it only the slideshow's own Pause (plan 7C, R7).
    expect(_inHero(find.byType(NfIconButton)), findsOneWidget);
    expect(_iconAction('explore-hero.pause'), findsOneWidget);

    // More info, then a tap on the art: the slide's title, never asked to
    // play.
    const film = TmdbTitle(TmdbKind.movie, 1, name: 'Made-up film 1');
    await tester.tap(_info);
    await tester.pump();
    await tester.tap(_artControl);
    await tester.pump();
    expect(explore.navigator.targets, [film, film]);
    expect(explore.navigator.autoPlays, [false, false]);
    // The page starts with what the slide showed (plan 4A, contract 4).
    expect(
      takeTitleSeed(tester, ExploreHero, film)?.item,
      BrowseItem(
        title: 'Made-up film 1',
        target: film,
        backdropUrl: _backdropOf(1),
        type: MultimediaContentType.movie,
        year: 2019,
        score: 7.5,
      ),
    );
    // Another slide's own title.
    await _next(tester);
    await tester.tap(_info);
    await tester.pump();
    expect(
      explore.navigator.targets.last,
      const TmdbTitle(TmdbKind.tv, 2, name: 'Made-up series 2'),
    );

    // An anime's: its AniList title, named in the title language.
    explore = await _pump(
      tester,
      state: _live(
        mode: ExploreMode.anime,
        anime: ExploreHeroShown([_animeSlide(7)]),
      ),
    );
    expect(_nfHero(tester).actionsFor!(0), hasLength(1));
    await tester.tap(_info);
    await tester.pump();
    expect(explore.navigator.targets, [
      const AniListTitle(7, name: 'Made-up anime 7'),
    ]);

    // On a TV the card is the one stop (plan 3S, decision 6): OK opens the
    // title, Down is the page's, and Up its onUp (Ruling 3F-19).
    explore = await _pump(
      tester,
      state: _live(tmdb: hero),
      preset: FormFactorPreset.tv,
    );
    expect(_inHero(find.byType(NfButton)), findsNothing);
    stopNode('explore-hero.art')!.requestFocus();
    await tester.pump();
    expectFocus('explore-hero.art');
    await press(tester, 'O');
    expect(explore.navigator.targets, [film]);
    await press(tester, 'D');
    expectFocus('explore-hero.art');
    expect(explore.ups, 0);
    await press(tester, 'U');
    expect(explore.ups, 1);
  });

  testWidgets("the slot is as high as the kit's hero in every state, with a "
      'static skeleton while it loads and a card when it has no slide', (
    tester,
  ) async {
    final shown = ExploreHeroShown([
      _tmdbSlide(1),
      _tmdbSlide(2),
      _tmdbSlide(3),
    ]);
    for (final (preset, window) in <(FormFactorPreset, Size?)>[
      (FormFactorPreset.phonePortrait, null),
      (FormFactorPreset.phoneLandscape, null),
      (FormFactorPreset.tabletLandscape, null),
      (FormFactorPreset.desktop, null),
      // A large window under 480 dp tall (Ruling 3F-72, M1).
      (FormFactorPreset.desktop, const Size(1440, 440)),
      (FormFactorPreset.tv, null),
    ]) {
      final why = window == null ? preset.name : '${preset.name} at $window';
      final explore = await _pump(tester, state: _live(), preset: preset);
      if (window != null) {
        tester.view.physicalSize = window * preset.devicePixelRatio;
        await tester.pump();
      }
      final context = tester.element(find.byType(ExploreHero));
      final height = NfHero.heightOf(context);
      expect(ExploreHero.heightOf(context), height, reason: why);
      // Not asked yet, then asked: the skeleton.
      final skeleton = _expectSkeleton(tester, height, '$why: not asked');
      // In the art's frame: from edge to edge, with square corners; and a TV's
      // card, a gutter in from each side.
      final slot = tester.getRect(find.byType(ExploreHero));
      final (inset, radius) = preset.isTv ? (48.0, 16.0) : (0.0, 0.0);
      expect(
        skeleton,
        Rect.fromLTRB(
          slot.left + inset,
          slot.top,
          slot.right - inset,
          slot.bottom,
        ),
        reason: why,
      );
      expect(_corners(tester), BorderRadius.circular(radius), reason: why);
      explore.feed.emit(_live(tmdb: const ExploreHeroLoading()));
      await _land(tester);
      _expectSkeleton(tester, height, '$why: asked');

      // Shown: the kit's hero, as high, its art where the skeleton was.
      explore.feed.emit(_live(tmdb: shown));
      await _land(tester);
      expect(_skeleton, findsNothing, reason: why);
      expect(
        tester.getSize(find.byType(ExploreHero)).height,
        height,
        reason: why,
      );
      expect(tester.getSize(find.byType(NfHero)).height, height, reason: why);
      expect(
        skeleton,
        rectMoreOrLessEquals(tester.getRect(_artBox)),
        reason: why,
      );
      // Here nothing lies over its top.
      expect(_nfHero(tester).contentTopInset, 0, reason: why);

      // No slide to show: the card that says why, whatever the reason, and
      // nothing moves.
      for (final none in ExploreNoSlides.values) {
        explore.feed.emit(_live(tmdb: ExploreHeroNone(none)));
        await _land(tester);
        final how = '$why: ${none.name}';
        expect(find.byType(NfHero), findsNothing, reason: how);
        expect(_skeleton, findsNothing, reason: how);
        expect(_message, findsOneWidget, reason: how);
        expect(
          tester.getSize(find.byType(ExploreHero)).height,
          height,
          reason: how,
        );
        expect(tester.hasRunningAnimations, isFalse, reason: how);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: how);
      }
    }
  });

  testWidgets("a screen reader hears Loading on the hero's slot while it "
      'loads, and why it has no slide once it has loaded without one', (
    tester,
  ) async {
    // On every device (Ruling 3F-73): the hero loads on its own, apart from
    // the rows, so its slot says so in a live region, as Home's hero's
    // skeleton does.
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      final semantics = tester.ensureSemantics();
      try {
        final explore = await _pump(tester, state: _live(), preset: preset);
        // Not asked yet, then asked: Loading.
        _expectLoading(tester, '$why: not asked');
        explore.feed.emit(_live(tmdb: const ExploreHeroLoading()));
        await _land(tester);
        _expectLoading(tester, '$why: asked');

        // Loaded with no slide: Loading is gone, and the card's words are
        // heard.
        explore.feed.emit(_live(tmdb: const ExploreHeroNone()));
        await _land(tester);
        expect(_loading, findsNothing, reason: '$why: none');
        expect(
          find.semantics.byPredicate((node) => node.label == 'Loading…'),
          findsNothing,
          reason: '$why: none',
        );
        expect(
          _inHero(find.bySemanticsLabel('Nothing here right now')),
          findsOneWidget,
          reason: '$why: none',
        );
        // With a button: heard apart from the words, as what it is; and on a
        // TV, where the whole card is the button, with them, once.
        explore.feed.emit(
          _live(tmdb: const ExploreHeroNone(ExploreNoSlides.failed)),
        );
        await _land(tester);
        final heard = [
          for (final label in [
            "Couldn't load these titles",
            'Retry',
            "Couldn't load these titles, Retry",
          ])
            _inHero(find.bySemanticsLabel(label)).evaluate().length,
        ];
        expect(heard, preset.isTv ? [0, 0, 1] : [1, 1, 0], reason: why);
        expect(
          tester.getSemantics(
            _inHero(
              find.bySemanticsLabel(
                preset.isTv ? "Couldn't load these titles, Retry" : 'Retry',
              ),
            ),
          ),
          isSemantics(isButton: true, hasTapAction: true),
          reason: why,
        );
      } finally {
        semantics.dispose();
      }
    }
  });

  testWidgets('with no slide a card says why: with Retry after a failure, '
      'with Clear where nothing matches the filters, and with no button when '
      'there is nothing here; it lies between the gutters, under the header, '
      "and over the hero's foot", (tester) async {
    // Plan 3S, decision 15; the board's FB-Hero-Error-Card.
    for (final (preset, topInset) in [
      (FormFactorPreset.phonePortrait, 128.0),
      (FormFactorPreset.phoneLandscape, 78.0),
      (FormFactorPreset.tabletPortrait, 78.0),
      (FormFactorPreset.desktop, 80.0),
    ]) {
      final explore = await _pump(
        tester,
        state: _live(),
        preset: preset,
        topInset: topInset,
      );
      for (final (none, text, icon, button, stop, asks) in [
        (
          ExploreNoSlides.failed,
          "Couldn't load these titles",
          NfIcons.cloudOff,
          'Retry',
          'explore-hero.retry',
          'retryHero tmdb',
        ),
        (
          ExploreNoSlides.nothingMatches,
          'Nothing matches these filters',
          NfIcons.filter,
          'Clear',
          'explore-hero.clear',
          'applyFilters tmdb ${const ExploreFilters()}',
        ),
        (
          ExploreNoSlides.nothingHere,
          'Nothing here right now',
          NfIcons.film,
          null,
          null,
          null,
        ),
      ]) {
        final why = '${preset.name}, ${none.name}';
        explore.feed.emit(
          _live(
            tmdb: ExploreHeroNone(none),
            filters: none == ExploreNoSlides.nothingMatches
                ? const ExploreFilters(year: 2021)
                : const ExploreFilters(),
          ),
        );
        await _land(tester);
        expect(_inHero(find.text(text)), findsOneWidget, reason: why);
        // The disc, but for a sideways phone, whose hero is too low for it over
        // a button.
        final disc =
            preset != FormFactorPreset.phoneLandscape || button == null;
        expect(
          _inHero(find.byIcon(icon)),
          disc ? findsOneWidget : findsNothing,
          reason: why,
        );

        // Its place: a gutter in from each side, clear of what lies over the
        // hero's top, and as far over the hero's foot as a slide's words.
        final context = tester.element(_message);
        final slot = tester.getRect(find.byType(ExploreHero));
        final spacing = context.nf.spacing;
        final card = tester.getRect(_messageBox);
        expect(
          card,
          rectMoreOrLessEquals(
            Rect.fromLTRB(
              slot.left + spacing.gutter,
              slot.top + topInset + spacing.s8,
              slot.right - spacing.gutter,
              slot.bottom - heroFootOf(context),
            ),
          ),
          reason: why,
        );
        // What it says lies whole inside it.
        for (final part in [
          _inHero(find.text(text)),
          if (disc) _inHero(find.byIcon(icon)),
          if (button != null) _messageButton,
        ]) {
          expect(
            card.intersect(tester.getRect(part)),
            tester.getRect(part),
            reason: '$why: $part',
          );
        }

        if (button == null) {
          expect(_messageButton, findsNothing, reason: why);
          continue;
        }
        final shown = tester.widget<NfButton>(_messageButton);
        expect((shown.label, shown.stopId), (button, stop), reason: why);
        // Tonal, as every button that isn't a page's main one.
        expect(shown.style, NfButtonStyle.tonal, reason: why);
        final before = explore.feed.calls.length;
        await tester.tap(_messageButton);
        await tester.pump();
        expect(explore.feed.calls.sublist(before), [asks], reason: why);
      }
    }
  });

  testWidgets("the card holds its words at any size of text: the disc gives "
      'way first, then what is over two lines, and its button stays whole', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (preset, topInset, scale) in [
      (FormFactorPreset.phoneLandscape, 124.0, 1.0),
      (FormFactorPreset.phonePortrait, 128.0, 2.0),
      (FormFactorPreset.phoneLandscape, 124.0, 2.0),
      (FormFactorPreset.tabletPortrait, 78.0, 2.0),
      (FormFactorPreset.desktop, 80.0, 2.0),
      (FormFactorPreset.tv, 0.0, 1.3),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final locale in [const Locale('en'), const Locale('kn')]) {
        final why = '${preset.name}, $topInset, $scale, ${locale.languageCode}';
        await _pump(
          tester,
          state: _live(tmdb: const ExploreHeroNone(ExploreNoSlides.failed)),
          preset: preset,
          topInset: topInset,
          locale: locale,
        );
        expect(tester.takeException(), isNull, reason: why);
        final card = tester.getRect(_messageBox);
        final text = _inHero(
          find.text(lookupAppLocalizations(locale).exploreHeroFailed),
        );
        // Its place is that of what holds it: the box of a cut text is higher.
        final words = tester.getRect(
          find.ancestor(of: text, matching: find.byType(NfLettersFeet)),
        );
        final button = tester.getRect(_messageButton);
        expect(card.intersect(words), words, reason: '$why: the words');
        expect(card.intersect(button), button, reason: '$why: the button');
        // The button is under the words, or on a sideways phone, whose card is
        // low, beside them where it has no room for that.
        final isBeside = words.right <= button.left;
        final isUnder = words.bottom <= button.top;
        expect(
          isUnder || preset == FormFactorPreset.phoneLandscape && isBeside,
          isTrue,
          reason: '$why: $words, $button',
        );
        // At least a line of it is there: titleM's 24 dp, a TV's 20.
        final line = preset == FormFactorPreset.tv ? 20.0 : 24.0;
        expect(words.height, greaterThanOrEqualTo(line * scale), reason: why);
        final disc = _inHero(find.byIcon(NfIcons.cloudOff));
        if (disc.evaluate().isNotEmpty) {
          expect(
            card.intersect(tester.getRect(disc)),
            tester.getRect(disc),
            reason: '$why: the disc',
          );
        }
      }
    }
  });

  testWidgets('on a TV the card is one stop, with the ring round it: OK does '
      'what it says, Up is the header, and with no button it is no stop', (
    tester,
  ) async {
    // Plan 3S, decision 15: the hero's one stop, as a slide's card is.
    for (final rtl in [false, true]) {
      final explore = await _pump(
        tester,
        state: _live(tmdb: const ExploreHeroNone(ExploreNoSlides.failed)),
        preset: FormFactorPreset.tv,
        locale: rtl ? const Locale('ar') : null,
        inset: 80,
      );
      final why = rtl ? 'rtl' : 'ltr';
      // In the frame a slide's card has: a gutter in from the rail's edge and
      // from the page's end.
      final slot = tester.getRect(find.byType(ExploreHero));
      final box = tester.getRect(_messageBox);
      expect(
        box,
        rectMoreOrLessEquals(
          rtl
              ? Rect.fromLTRB(
                  slot.left + 48,
                  slot.top,
                  slot.right - 80 - 48,
                  slot.bottom,
                )
              : Rect.fromLTRB(
                  slot.left + 80 + 48,
                  slot.top,
                  slot.right - 48,
                  slot.bottom,
                ),
        ),
        reason: why,
      );

      expect(stopNode('explore-hero.retry'), isNull, reason: why);
      NfFocusRing ring() => tester.widget<NfFocusRing>(
        find.descendant(of: _message, matching: find.byType(NfFocusRing)).first,
      );
      expect(ring().visible, isFalse, reason: why);
      stopNode('explore-hero.art')!.requestFocus();
      await tester.pumpAndSettle();
      expectFocus('explore-hero.art');
      expect(ring().visible, isTrue, reason: why);
      // The button drawn on it takes no focus, and stays as it was.
      expect(tester.widget<NfButton>(_messageButton).stopId, isNull);

      final before = explore.feed.calls.length;
      await press(tester, 'O');
      expect(explore.feed.calls.sublist(before), ['retryHero tmdb']);
      await press(tester, 'D');
      expectFocus('explore-hero.art');
      expect(explore.ups, 0, reason: why);
      await press(tester, 'U');
      expect(explore.ups, 1, reason: why);

      explore.feed.emit(_live(tmdb: const ExploreHeroNone()));
      await _land(tester);
      expect(_inHero(find.text(_nothingHere(tester))), findsOneWidget);
      expect(stopNode('explore-hero.art'), isNull, reason: why);
      expect(_messageButton, findsNothing, reason: why);
      // The same box, so nothing moved.
      expect(tester.getRect(_messageBox), box, reason: why);
    }
  });

  testWidgets('the hero asks wantHero once after its first frame, and again '
      'after the frame when feedGeneration changes, never in a build', (
    tester,
  ) async {
    // How many times the hero had asked as the probe built after it, in each
    // of their builds: an ask in a build, or in initState or
    // didUpdateWidget, which run in it, is seen there.
    final seen = <int>[];
    final explore = await _pump(
      tester,
      state: _live(),
      probe: (context) => seen.add(_asks(_feedOf(context))),
    );
    expect(explore.feed.calls, ['wantHero tmdb']);
    expect(seen, [0]);

    // More frames, and a build at the same generation as the hero lands,
    // ask nothing more.
    await tester.pump();
    explore.feed.emit(
      _live(tmdb: ExploreHeroShown([_tmdbSlide(1), _tmdbSlide(2)])),
    );
    await _land(tester);
    expect(explore.feed.calls, ['wantHero tmdb']);
    expect(seen, [0, 1]);

    // A new generation, as an apply makes: asked again, once, after the
    // frame that built it.
    explore.feed.emit(_live(generation: 3));
    await _land(tester);
    expect(explore.feed.calls, ['wantHero tmdb', 'wantHero tmdb']);
    expect(seen, [0, 1, 1]);

    // The other mode, at its own generation: its hero asked, the same way.
    explore.feed.emit(_live(mode: ExploreMode.anime, generation: 3));
    await _land(tester);
    expect(explore.feed.calls, [
      'wantHero tmdb',
      'wantHero tmdb',
      'wantHero anime',
    ]);
    expect(seen, [0, 1, 1, 2]);

    // A hero gone before its frame asks nothing, and nothing throws: its
    // ask returns at once when it is no longer mounted.
    final shown = ValueNotifier<bool>(false);
    addTearDown(shown.dispose);
    final gone = await _pump(tester, state: _live(), shown: shown);
    expect(find.byType(ExploreHero), findsNothing);
    shown.value = true;
    _buildNow(tester);
    expect(find.byType(ExploreHero), findsOneWidget);
    shown.value = false;
    _buildNow(tester);
    expect(find.byType(ExploreHero), findsNothing);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_asks(gone.feed), 0);

    // A hero built, then given a new generation before its first frame,
    // asks once, after that frame: the ask already due is the one (Ruling
    // 3F-75).
    final shownEarly = ValueNotifier<bool>(false);
    addTearDown(shownEarly.dispose);
    final moved = await _pump(tester, state: _live(), shown: shownEarly);
    shownEarly.value = true;
    _buildNow(tester);
    expect(find.byType(ExploreHero), findsOneWidget);
    moved.feed.emit(_live(generation: 5));
    await tester.idle();
    _buildNow(tester);
    expect(
      tester.widget<ExploreHero>(find.byType(ExploreHero)).feedGeneration,
      5,
    );
    expect(_asks(moved.feed), 0);
    await tester.pump();
    expect(moved.feed.calls, ['wantHero tmdb']);
  });

  testWidgets('the hero asks again after the frame when the mode changes, '
      "though the two modes' generations are equal", (tester) async {
    // Each mode's feed at generation 5: a switch leaves feedGeneration as it
    // is, and the mode's change alone asks the new mode's hero, so the ask
    // doesn't rest on the feed handing out every generation from one
    // counter (Ruling 3F-72, M4).
    final explore = await _pump(
      tester,
      state: _live(generation: 5, animeGeneration: 5),
    );
    ExploreHero hero() => tester.widget<ExploreHero>(find.byType(ExploreHero));
    expect([hero().mode, hero().feedGeneration], [ExploreMode.tmdb, 5]);
    expect(explore.feed.calls, ['wantHero tmdb']);

    explore.feed.emit(
      _live(mode: ExploreMode.anime, generation: 5, animeGeneration: 5),
    );
    await _land(tester);
    expect([hero().mode, hero().feedGeneration], [ExploreMode.anime, 5]);
    expect(explore.feed.calls, ['wantHero tmdb', 'wantHero anime']);

    // And back, at the same generation still.
    explore.feed.emit(_live(generation: 5, animeGeneration: 5));
    await _land(tester);
    expect([hero().mode, hero().feedGeneration], [ExploreMode.tmdb, 5]);
    expect(explore.feed.calls, [
      'wantHero tmdb',
      'wantHero anime',
      'wantHero tmdb',
    ]);
  });

  testWidgets("a person's pause holds over the other source and over a switch "
      'of tabs, until it is taken back', (tester) async {
    final tmdb = ExploreHeroShown([
      for (var id = 1; id <= 5; id++) _tmdbSlide(id),
    ]);
    final anime = ExploreHeroShown([
      for (var id = 1; id <= 4; id++) _animeSlide(id),
    ]);
    final shown = ValueNotifier<bool>(true);
    addTearDown(shown.dispose);
    final explore = await _pump(
      tester,
      state: _live(tmdb: tmdb, anime: anime),
      preset: FormFactorPreset.desktop,
      shown: shown,
    );
    bool paused() => _nfHero(tester).initiallyPaused;
    expect(paused(), isFalse);
    await tester.tap(_iconAction('explore-hero.pause'));
    await tester.pumpAndSettle();

    explore.feed.emit(_live(mode: ExploreMode.anime, tmdb: tmdb, anime: anime));
    await _land(tester);
    expect(_art(tester), 'Made-up anime 1, 1 of 4');
    expect(paused(), isTrue);
    shown.value = false;
    await tester.pump();
    shown.value = true;
    await _land(tester);
    expect(paused(), isTrue);

    // Taken back under Anime: Movies & Shows moves again too.
    await tester.tap(_iconAction('explore-hero.pause'));
    await tester.pumpAndSettle();
    explore.feed.emit(_live(tmdb: tmdb, anime: anime));
    await _land(tester);
    expect(paused(), isFalse);

    // Stopped on Home, it stands still here too.
    ProviderScope.containerOf(tester.element(find.byType(NfHero)))
        .read(heroHeldProvider.notifier)
        .remember(isHeld: true);
    shown.value = false;
    await tester.pump();
    shown.value = true;
    await _land(tester);
    expect(paused(), isTrue);
  });

  testWidgets('the slide shown is kept under explore.<mode>.hero.slide, each '
      'mode its own', (tester) async {
    final tmdb = ExploreHeroShown([
      for (var id = 1; id <= 5; id++) _tmdbSlide(id),
    ]);
    final anime = ExploreHeroShown([
      for (var id = 1; id <= 4; id++) _animeSlide(id),
    ]);
    final shown = ValueNotifier<bool>(true);
    addTearDown(shown.dispose);
    final explore = await _pump(
      tester,
      state: _live(tmdb: tmdb, anime: anime),
      preset: FormFactorPreset.desktop,
      shown: shown,
    );
    expect(_art(tester), 'Made-up film 1, 1 of 5');
    expect(_stored(tester, 'explore.tmdb.hero.slide'), isNull);
    expect(_stored(tester, 'explore.anime.hero.slide'), isNull);
    // Next, twice: the third slide, kept as TMDB's.
    await tester.tap(_iconAction('explore-hero.next'));
    await tester.pumpAndSettle();
    await tester.tap(_iconAction('explore-hero.next'));
    await tester.pumpAndSettle();
    expect(_art(tester), 'Made-up film 3, 3 of 5');
    final tmdbKept = _nfHero(tester).slides[2].key;
    expect(_stored(tester, 'explore.tmdb.hero.slide'), tmdbKept);
    expect(_stored(tester, 'explore.anime.hero.slide'), isNull);

    // Anime mode: its own slides from its first, its slide kept as its own.
    explore.feed.emit(_live(mode: ExploreMode.anime, tmdb: tmdb, anime: anime));
    await _land(tester);
    expect(_art(tester), 'Made-up anime 1, 1 of 4');
    expect(_stored(tester, 'explore.tmdb.hero.slide'), tmdbKept);
    await tester.tap(_iconAction('explore-hero.next'));
    await tester.pumpAndSettle();
    expect(_art(tester), 'Made-up anime 2, 2 of 4');
    final animeKept = _nfHero(tester).slides[1].key;
    expect(_stored(tester, 'explore.anime.hero.slide'), animeKept);
    expect(_stored(tester, 'explore.tmdb.hero.slide'), tmdbKept);

    // TMDB mode again: on its own slide.
    explore.feed.emit(_live(tmdb: tmdb, anime: anime));
    await _land(tester);
    expect(_art(tester), 'Made-up film 3, 3 of 5');
    expect(_nfHero(tester).initialSlide, 2);
    expect(_stored(tester, 'explore.anime.hero.slide'), animeKept);

    // The hero leaves, as at a tab switch, and is built again: on that
    // slide, and Anime's on its own.
    shown.value = false;
    await tester.pump();
    expect(find.byType(NfHero), findsNothing);
    shown.value = true;
    await _land(tester);
    expect(_art(tester), 'Made-up film 3, 3 of 5');
    explore.feed.emit(_live(mode: ExploreMode.anime, tmdb: tmdb, anime: anime));
    await _land(tester);
    expect(_art(tester), 'Made-up anime 2, 2 of 4');
    expect(_nfHero(tester).initialSlide, 1);
  });

  // Plan 3E's lever 2, written once (Ruling 3F-16): on TV-low, a TV of the
  // low RAM class by the device's facts, the hero decodes its backdrops at ¾
  // under its scrim. Every other TV, and a desktop, keeps them whole.
  testWidgets('on TV-low the backdrops decode at ¾, on another TV and on a '
      'desktop at 1', (tester) async {
    final hero = ExploreHeroShown([
      _tmdbSlide(1),
      _tmdbSlide(2),
      _tmdbSlide(3),
    ]);
    for (final (facts, preset, scale) in [
      (exploreTvLowFacts, FormFactorPreset.tv, 0.75),
      (exploreTvMidFacts, FormFactorPreset.tv, 1.0),
      (_desktopFacts, FormFactorPreset.desktop, 1.0),
    ]) {
      final why = '$facts on ${preset.name}';
      await _pump(
        tester,
        state: _live(tmdb: hero),
        preset: preset,
        facts: facts,
      );
      expect(_nfHero(tester).backdropDecodeScale, scale, reason: why);
      // Each backdrop's artwork takes it, in both of the kit's slots.
      for (final slot in [0, 1]) {
        expect(
          _slot(tester, slot).decodeScale,
          scale,
          reason: '$why: slot $slot',
        );
      }
    }
  });

  // Plan 3S, decision 8: a cover fit in a phone's hero draws 2,667 pixels of a
  // backdrop, 16 MB a slide, from TMDB's original file.
  testWidgets('on a phone, either way up, a backdrop decodes 1,280 px wide at '
      "most, from TMDB's w1280, and on a tablet 1,920; a TV-low's card, at ¾, "
      'takes the w1280 too', (tester) async {
    final hero = ExploreHeroShown([
      for (final id in [1, 2, 3])
        ExploreTmdbSlide(
          item: TmdbListItem(
            kind: TmdbKind.movie,
            id: id,
            title: 'Made-up film $id',
            backdropUrl: 'https://image.tmdb.org/t/p/original/made-up-$id.jpg',
          ),
        ),
    ]);
    for (final (preset, facts, width, size) in [
      (FormFactorPreset.phonePortrait, explorePhoneFacts, 1272, 'w1280'),
      (FormFactorPreset.phonePortrait, phoneLowFacts, 1272, 'w1280'),
      (FormFactorPreset.phoneLandscape, explorePhoneFacts, 1272, 'w1280'),
      // TMDB has nothing between 1,280 pixels and the original.
      (FormFactorPreset.tabletPortrait, explorePhoneFacts, 1879, 'original'),
      (FormFactorPreset.tabletLandscape, explorePhoneFacts, 1879, 'original'),
      // A TV's card, 824 dp wide beside the rail.
      (FormFactorPreset.tv, exploreTvLowFacts, 1272, 'w1280'),
      (FormFactorPreset.tv, exploreTvMidFacts, 1650, 'original'),
    ]) {
      final why = '$facts on ${preset.name}';
      final cache = SilentCacheManager();
      await _pump(
        tester,
        state: _live(tmdb: hero),
        preset: preset,
        facts: facts,
        resolver: const TmdbArtworkUrlResolver(),
        cache: cache,
        inset: preset.isTv ? 40 : 0,
      );
      final picture = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('nf.hero.slot.0')),
          matching: find.byType(Image),
        ),
      );
      expect((picture.image as ResizeImage).width, width, reason: why);
      // The slide that shows, and the one after it, which the hero precaches
      // as its rotation starts: one file each.
      await tester.pump(Duration.zero);
      expect(cache.askedUrls, [
        for (final id in [1, 2])
          'https://image.tmdb.org/t/p/$size/made-up-$id.jpg',
      ], reason: why);
    }
  });

  testWidgets('on a large window previous, next and the pause toggle show, in '
      "Home's words, and no queue, which is Home's", (tester) async {
    // Plan 3S, decision 7 and H10.
    final hero = ExploreHeroShown([
      for (var id = 1; id <= 5; id++) _tmdbSlide(id),
    ]);
    await _pump(
      tester,
      state: _live(tmdb: hero),
      preset: FormFactorPreset.desktop,
    );
    expect(_nfHero(tester).queueLabel, isNull);
    expect(find.byType(NfHeroQueue), findsNothing);
    for (final (part, name) in [
      ('previous', 'Previous slide'),
      ('next', 'Next slide'),
    ]) {
      expect(
        tester.widget<NfIconButton>(_iconAction('explore-hero.$part')).tooltip,
        name,
      );
    }
    // The kit's pause toggle, in Home's words.
    expect(
      tester.widget<NfIconButton>(_iconAction('explore-hero.pause')).tooltip,
      'Pause slideshow',
    );
    await tester.tap(_iconAction('explore-hero.pause'));
    await tester.pump();
    expect(
      tester.widget<NfIconButton>(_iconAction('explore-hero.pause')).tooltip,
      'Play slideshow',
    );

    // Below large, neither previous nor next.
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.tv,
    ]) {
      await _pump(
        tester,
        state: _live(tmdb: hero),
        preset: preset,
      );
      expect(find.byType(NfHero), findsOneWidget, reason: preset.name);
      expect(find.byType(NfHeroQueue), findsNothing, reason: preset.name);
      for (final part in ['previous', 'next']) {
        expect(
          _iconAction('explore-hero.$part'),
          findsNothing,
          reason: '$part, ${preset.name}',
        );
      }
      // A finger can stop it too (plan 7C, R7); on a TV focus in it does.
      expect(
        _iconAction('explore-hero.pause'),
        preset == FormFactorPreset.tv ? findsNothing : findsOneWidget,
        reason: preset.name,
      );
    }
  });

  testWidgets('right to left, and under Reduce Motion', (tester) async {
    // On a TV beside the shell's rail: the card, and the skeleton before it,
    // lie a gutter in from the rail's edge (Ruling 3C-37), at the start in
    // each direction, and from the page's end.
    const rail = 80.0;
    const gutter = 48.0;
    final hero = ExploreHeroShown([
      _tmdbSlide(1),
      _tmdbSlide(2),
      _tmdbSlide(3),
    ]);
    for (final rtl in [false, true]) {
      final why = rtl ? 'rtl' : 'ltr';
      final l10n = lookupAppLocalizations(Locale(rtl ? 'ar' : 'en'));
      final explore = await _pump(
        tester,
        state: _live(),
        preset: FormFactorPreset.tv,
        locale: rtl ? const Locale('ar') : null,
        inset: rail,
      );
      final slot = tester.getRect(find.byType(ExploreHero));
      final skeleton = tester.getRect(_skeleton);
      if (rtl) {
        expect(skeleton.right, slot.right - rail - gutter, reason: why);
        expect(skeleton.left, slot.left + gutter, reason: why);
      } else {
        expect(skeleton.left, slot.left + rail + gutter, reason: why);
        expect(skeleton.right, slot.right - gutter, reason: why);
      }
      explore.feed.emit(_live(tmdb: hero));
      await _land(tester);
      final art = tester.getRect(_artBox);
      expect(art, rectMoreOrLessEquals(skeleton), reason: why);
      // The content at the card's start, 32 dp in.
      final content = tester.getRect(
        find.byKey(const ValueKey<String>('nf.hero.content')),
      );
      if (rtl) {
        expect(content.right, moreOrLessEquals(art.right - 32), reason: why);
      } else {
        expect(content.left, moreOrLessEquals(art.left + 32), reason: why);
      }
      // The end direction pages forward, the start direction back.
      stopNode('explore-hero.art')!.requestFocus();
      await tester.pump();
      await press(tester, rtl ? 'L' : 'R');
      await tester.pumpAndSettle();
      expect(
        _art(tester),
        'Made-up film 2, ${l10n.homeSlidePosition(2, 3)}',
        reason: why,
      );
      await press(tester, rtl ? 'R' : 'L');
      await tester.pumpAndSettle();
      expect(
        _art(tester),
        'Made-up film 1, ${l10n.homeSlidePosition(1, 3)}',
        reason: why,
      );
      expectFocus('explore-hero.art');
      expect(tester.takeException(), isNull, reason: why);
    }

    // Under Reduce Motion the hero holds still, with no pause toggle.
    final still = ExploreHeroShown([
      _tmdbSlide(1, backdrop: false),
      _tmdbSlide(2, backdrop: false),
      _tmdbSlide(3, backdrop: false),
    ]);
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'reduced' : 'not reduced';
      // Slides with no art, whose turns wait for no picture.
      await _pump(
        tester,
        state: _live(tmdb: still),
        preset: FormFactorPreset.desktop,
        reduceMotion: reduceMotion,
      );
      expect(_art(tester), 'Made-up film 1, 1 of 3', reason: why);
      expect(
        _iconAction('explore-hero.pause'),
        reduceMotion ? findsNothing : findsOneWidget,
        reason: why,
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(
        _art(tester),
        reduceMotion ? 'Made-up film 1, 1 of 3' : 'Made-up film 2, 2 of 3',
        reason: why,
      );
      if (reduceMotion) {
        await tester.pump(const Duration(seconds: 12));
        expect(_art(tester), 'Made-up film 1, 1 of 3', reason: why);
        expect(tester.hasRunningAnimations, isFalse, reason: why);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
      }
    }
  });
}
