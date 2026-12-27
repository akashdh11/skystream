// Plan 3F (Task 3F-14; Rulings 3F-19, 3F-24, 3F-34, 3F-39 to 3F-41, 3F-43,
// 3F-45, 3F-47, 3F-48, 3F-62 and 3F-80; carry C-F): Explore on a TV.
//
// - The bands: the header, the hero and each row's band,
//   `explore-<mode>.<k>.band`, on every device, and off a TV the chip row; the
//   page at its top while focus is above the rows, row 1 whole 27 dp over the
//   view's foot with the hero still in view, and a later row's slot on the
//   browse keyline. Row 1 is the first row that isn't empty (plan 3S, decisions
//   13 and 17).
// - First focus, by the view's entry stop, on a TV alone: the hero, by the
//   header while it loads, or its card that says why it has no slide, else the
//   first row that shows (plan 3S, decisions 13 and 15).
// - The entry rule, on every TV: Down or Up into the next row that holds a
//   stop, read from the view, jumping to a row the page hasn't built, and
//   Down from the header and the hero among its presses. A press while an
//   entry waits is taken from the row entered.
// - The loading row's handover to its first card, and the move after the
//   recovery when a focused loading row lands empty, guarded by focus. Rows
//   that go or come back above the one with focus move nothing.
// - A new generation forgets the rows' remembered cards; and Retry's return
//   from the page's failure, and Explore Anime's from the no-key state,
//   move focus to the entry stop.
// - The header: the source, Search and Filters by the arrows, entered on Search
//   from the hero, or on the source where TMDB needs a key; the source's picker
//   chooses the mode. A filter shows no chip: Clear is in the filters' panel
//   (plan 3S, decisions 10, 12 and 13).
// - Where the D-pad hold suite's TV hold ends (exploreHoldEnds).
// - The memory check's walk and its way to Anime mode, press by press, as
//   memory_explore_test makes them (exploreWalk and exploreToAnime; Task
//   3F-16b), under the shell's chrome (ShellInsets).
//
// Each case runs on TV-low and on a 4 GB TV, left to right and right to
// left (Arabic), but the memory check's two, on TV-low in English alone, as
// the suite runs; each over the fixed feed (FixedExploreFeed), whose next
// state a case gives with `emit`; one view per turn, so a case pumps between
// two states it reads apart. TV-low builds no row past its view, and a 4 GB
// TV builds 250 dp past each edge of its 540 dp view, rows 1 and 2 at the
// page's top. Nothing is fetched: the art's cache manager never answers
// (SilentCacheManager).
//
// Every title, id and address is made up.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FocusStop,
        NfArtworkScope,
        NfInteractive,
        NfPosterCard,
        NfSkeleton,
        NfToastHost,
        PassThroughArtworkUrlResolver,
        RevealPolicy,
        tvPx;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, hold, press, recordOffsets, stopNode;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/explore/presentation/explore_chip_row.dart'
    show ExploreChipRow, exploreChipsGroup;
import 'package:skystream/features/explore/presentation/explore_header.dart'
    show exploreHeaderGroup;
import 'package:skystream/features/explore/presentation/explore_header_layout.dart'
    show exploreFiltersStop;
import 'package:skystream/features/explore/presentation/explore_hero.dart'
    show ExploreHero, exploreHeroGroup;
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show ExploreRowSlot;
import 'package:skystream/features/explore/presentation/explore_screen.dart';

import '../../../integration_test/perf/support/explore_hold_ends.dart';
import '../../../integration_test/perf/support/explore_walk.dart';
import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import 'support/explore_fakes.dart';

// -- Made-up states -------------------------------------------------------------

/// A filter both modes take: a year.
const _year = ExploreFilters(year: 2020);

/// A desktop's facts: no TV, 8 GB.
const _desktopFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: true,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 8192,
);

/// TMDB mode's page at [generation], under [filters]: its hero [hero], none
/// unless given, so first focus is in the rows; the rows [rows] gives by their
/// index, and each other row [every], shown with six films unless given.
ExploreFeedLive _tmdb({
  ExploreHeroLoad hero = const ExploreHeroNone(),
  ExploreRowLoad? every,
  Map<int, ExploreRowLoad> rows = const {},
  ExploreFilters filters = const ExploreFilters(),
  int generation = 1,
}) => exploreLive(
  tmdb: exploreModeFeed(
    ExploreMode.tmdb,
    filters: filters,
    generation: generation,
    hero: hero,
    every: every ?? exploreTmdbRow(6),
    rows: rows,
  ),
);

/// Anime mode's page, under [filters]: its hero [hero], none unless given;
/// the rows [rows] gives by their index, and each other row shown with six
/// anime.
ExploreFeedLive _anime({
  ExploreHeroLoad hero = const ExploreHeroNone(),
  Map<int, ExploreRowLoad> rows = const {},
  ExploreFilters filters = const ExploreFilters(),
}) => exploreLive(
  mode: ExploreMode.anime,
  anime: exploreModeFeed(
    ExploreMode.anime,
    filters: filters,
    generation: 2,
    hero: hero,
    every: exploreAnimeRow(6),
    rows: rows,
  ),
);

// -- The harness ------------------------------------------------------------------

/// The shell's chrome round Explore on a TV, as in the app: the rail's room
/// at the page's start (ShellInsets).
const _chrome = EdgeInsetsDirectional.only(start: 40);

/// Pumps Explore's screen over [state] on a device of [facts], laid out like
/// [preset], a TV's unless given, in [locale], with the shell's chrome
/// [insets] round it when given, and lets the controller's state and first
/// focus land. Returns the fixed feed.
Future<FixedExploreFeed> _pump(
  WidgetTester tester, {
  required ExploreFeedState state,
  required DeviceFacts facts,
  Locale locale = const Locale('en'),
  FormFactorPreset preset = FormFactorPreset.tv,
  EdgeInsetsDirectional? insets,
  List<Override> more = const [],
}) async {
  Widget screen = const ExploreScreen();
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: screen,
    ),
    preset: preset,
    locale: locale,
    around: (navigator) => NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: navigator,
    ),
    overrides: [
      ...exploreScreenOverrides(state: state, facts: facts, locale: locale),
      ...more,
    ],
  );
  await _land(tester);
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(ExploreScreen)),
    listen: false,
  ).read(exploreFeedProvider.notifier) as FixedExploreFeed;
}

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Runs [body] on each TV class, TV-low then a 4 GB TV, each left to right
/// (English) and then right to left (Arabic), with words that say which.
Future<void> _onEachTv(
  Future<void> Function(DeviceFacts facts, Locale locale, String why) body,
) async {
  for (final facts in const [exploreTvLowFacts, exploreTvMidFacts]) {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final tv = facts == exploreTvLowFacts ? 'TV-low' : 'a 4 GB TV';
      await body(facts, locale, '$tv, ${locale.languageCode}');
    }
  }
}

/// The key of a row's end direction in [locale]: Right, or Left right to
/// left.
String _end(Locale locale) => locale.languageCode == 'ar' ? 'L' : 'R';

/// The key of a row's start direction in [locale].
String _start(Locale locale) => locale.languageCode == 'ar' ? 'R' : 'L';

/// Presses [keys] with no frame between them, as on a device that draws none in
/// time, and then draws what is due.
Future<void> _rush(WidgetTester tester, String keys) async {
  for (final key in keys.split('')) {
    await hold(tester, key, repeats: 0, wait: (_) async {});
  }
  await tester.pumpAndSettle();
}

/// Presses [keys], lets the page settle and expects focus on [stop].
Future<void> _step(
  WidgetTester tester,
  String keys,
  String stop,
  String why,
) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
  expect(focusedStopId(), stop, reason: '$why: after $keys');
}

/// The page: the scroll view keyed by the shown mode.
final Finder _pageView = find.byWidgetPredicate(
  (widget) =>
      widget is CustomScrollView &&
      (widget.key == const PageStorageKey<String>('explore.tmdb') ||
          widget.key == const PageStorageKey<String>('explore.anime')),
  description: "Explore's page",
);

/// The page's scroll position.
ScrollPosition _page(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _pageView, matching: find.byType(Scrollable)).first,
    )
    .position;

/// The slot of row [k], built, in view or not.
Finder _slot(int k) => find.byWidgetPredicate(
  (widget) => widget is ExploreRowSlot && widget.index == k,
  description: 'the slot of row $k',
  skipOffstage: false,
);

/// The rows whose slots the page has built, in view or in its cache.
List<int> _built(WidgetTester tester) => [
  for (final slot in tester.widgetList<ExploreRowSlot>(
    find.byType(ExploreRowSlot, skipOffstage: false),
  ))
    slot.index,
];

/// How far the top of row [k]'s slot lies below the top of the page's view.
double _slotTop(WidgetTester tester, int k) =>
    tester.getRect(_slot(k)).top - tester.getRect(_pageView).top;

/// Fails unless row [k]'s slot, the row gap at its top, sits on the browse
/// keyline, tvPx(96) below the top of the page's view.
void _expectOnKeyline(WidgetTester tester, int k, String why) => expect(
  _slotTop(tester, k),
  moreOrLessEquals(tvPx(96)),
  reason: '$why: row ${k + 1} on the keyline',
);

/// Fails unless row [k], the page's row 1, is whole in the view, its foot
/// tvPx(54) over the view's: the least that shows it, so the hero stays in view
/// over it (plan 3S, decision 13).
void _expectRowOne(WidgetTester tester, int k, String why) => expect(
  tester.getRect(_pageView).bottom - tester.getRect(_slot(k)).bottom,
  moreOrLessEquals(tvPx(54)),
  reason: '$why: row ${k + 1} whole over the foot',
);

/// Fails unless the page is at its top.
void _expectAtTop(WidgetTester tester, String why) =>
    expect(_page(tester).pixels, 0.0, reason: '$why: the page at its top');

/// Each offset the page takes from [act] on, until it settles.
Future<List<double>> _moves(
  WidgetTester tester,
  Future<void> Function() act,
) async {
  final position = _page(tester);
  final offsets = <double>[];
  void moved() => offsets.add(position.pixels);
  position.addListener(moved);
  try {
    await act();
    await tester.pumpAndSettle();
  } finally {
    position.removeListener(moved);
  }
  return offsets;
}

/// The ids of the stops built in row [k]'s slot, in the tree's order.
List<String> _stopsIn(WidgetTester tester, int k) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: _slot(k),
      matching: find.byType(FocusStop, skipOffstage: false),
      skipOffstage: false,
    ),
  ))
    stop.id,
];

/// The skeletons built in row [k]'s slot.
Finder _skeletonsIn(int k) => find.descendant(
  of: _slot(k),
  matching: find.byType(NfSkeleton, skipOffstage: false),
  skipOffstage: false,
);

/// The poster card the primary focus lies in, or null.
NfPosterCard? _focusedCard() => FocusManager.instance.primaryFocus?.context
    ?.findAncestorWidgetOfExactType<NfPosterCard>();

/// The hero's art's name, as a screen reader hears it: its slide's title and
/// place.
String? _art(WidgetTester tester) => tester
    .widget<NfInteractive>(
      find.byWidgetPredicate(
        (w) => w is NfInteractive && w.stopId == 'explore-hero.art',
      ),
    )
    .semanticLabel;

/// The focus group [id], built, in view or not.
FocusGroup _group(WidgetTester tester, String id) => tester.widget<FocusGroup>(
  find.byWidgetPredicate(
    (widget) => widget is FocusGroup && widget.id == id,
    description: 'the focus group $id',
    skipOffstage: false,
  ),
);

/// Notes the page's offset [offset] for [run], and fails unless it is the
/// one the first class gave the same run: both classes land with the page in
/// the same place (lever 1).
void _sameOnBoth(
  Map<String, double> offsets,
  String run,
  double offset,
  String why,
) => expect(
  offset,
  moreOrLessEquals(offsets.putIfAbsent(run, () => offset)),
  reason: "$why: the other class's offset",
);

void main() {
  setUpAll(loadAppTestFonts);

  // -- First focus ----------------------------------------------------------------

  // Plan 3S, decision 13: a TV enters the page on its hero, as Home.
  testWidgets("first focus is the hero's art, the page at its top: the hero "
      'rests under it, and rows that land below it move nothing; from card 1 '
      'of row 1, one Down away, the hero rotates above it', (tester) async {
    await _onEachTv((facts, locale, why) async {
      final feed = await _pump(
        tester,
        state: _tmdb(
          hero: exploreTmdbHero(3),
          rows: {0: const ExploreRowLoading()},
        ),
        facts: facts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-hero.art', reason: why);
      _expectAtTop(tester, why);
      final slide = _art(tester);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(_art(tester), slide, reason: '$why: the hero rests');
      feed.emit(_tmdb(hero: exploreTmdbHero(3)));
      await _land(tester);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-hero.art', reason: why);
      _expectAtTop(tester, why);

      await _step(tester, 'D', 'explore-tmdb.0.0', why);
      _expectRowOne(tester, 0, why);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(_art(tester), isNot(slide), reason: '$why: the hero rotates');
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      _expectRowOne(tester, 0, why);
    });
  });

  // The hero has no stop until it lands. Focus waits in the header, which
  // the page has in every state, as Home's waits on its provider pill.
  testWidgets('while the hero loads, focus waits on Search, in the header, and '
      'goes to the hero as it lands, or to the first row that shows when it '
      'lands with no slide; a key pressed meanwhile keeps focus where it '
      'went', (tester) async {
    await _onEachTv((facts, locale, why) async {
      late FixedExploreFeed feed;
      Future<void> opens(ExploreFeedState state) async {
        feed = await _pump(tester, state: state, facts: facts, locale: locale);
        expect(focusedStopId(), 'explore-search', reason: why);
        _expectAtTop(tester, why);
      }

      Future<void> lands(ExploreFeedState state, String stop) async {
        feed.emit(state);
        await _land(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), stop, reason: why);
      }

      // The rows land first, under the wait, and move nothing.
      await opens(
        _tmdb(hero: const ExploreHeroIdle(), every: const ExploreRowLoading()),
      );
      await lands(_tmdb(hero: const ExploreHeroLoading()), 'explore-search');
      await lands(_tmdb(hero: exploreTmdbHero(3)), 'explore-hero.art');
      _expectAtTop(tester, why);

      // With no slide, the first row that shows, rows 1 and 2 gone.
      const empty = {0: ExploreRowEmpty(), 1: ExploreRowEmpty()};
      await opens(_tmdb(hero: const ExploreHeroLoading(), rows: empty));
      await lands(_tmdb(rows: empty), 'explore-tmdb.2.0');
      _expectRowOne(tester, 2, why);

      // The person goes to Filters first, and stays there.
      await opens(_tmdb(hero: const ExploreHeroLoading()));
      await _step(tester, _end(locale), exploreFiltersStop, why);
      await lands(_tmdb(hero: exploreTmdbHero(3)), exploreFiltersStop);
    });
  });

  testWidgets('with no slide, first focus is the first row that shows, on its '
      "card 1, or on its Retry when it failed; with no such row, the header's "
      "Search; and in a state, the state's own button", (tester) async {
    await _onEachTv((facts, locale, why) async {
      const empty = ExploreRowEmpty();
      const failed = ExploreRowFailed(FailureReason.other);
      // [row] is the page's row 1; else the page is at its top.
      Future<void> expectFirst(
        ExploreFeedState state,
        String stop, {
        int? row,
      }) async {
        await _pump(tester, state: state, facts: facts, locale: locale);
        expect(focusedStopId(), stop, reason: why);
        if (row == null) {
          _expectAtTop(tester, '$why, on $stop');
        } else {
          _expectRowOne(tester, row, '$why, on $stop');
        }
      }

      await expectFirst(_tmdb(), 'explore-tmdb.0.0', row: 0);
      await expectFirst(
        _tmdb(rows: {0: failed}),
        'explore-tmdb.0.retry',
        row: 0,
      );
      await expectFirst(_tmdb(rows: {0: empty}), 'explore-tmdb.1.0', row: 1);
      await expectFirst(
        _tmdb(rows: {0: empty, 1: failed}),
        'explore-tmdb.1.retry',
        row: 1,
      );
      await expectFirst(
        _tmdb(rows: {0: empty, 1: empty}),
        'explore-tmdb.2.0',
        row: 2,
      );
      await expectFirst(
        _anime(rows: {0: empty, 1: empty}),
        'explore-anime.2.0',
        row: 2,
      );
      await expectFirst(_tmdb(every: empty), 'explore-search');

      // Row 1 loads: its first skeleton, until its first card takes its place.
      final feed = await _pump(
        tester,
        state: _tmdb(rows: {0: const ExploreRowLoading()}),
        facts: facts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      expect(_focusedCard(), isNull, reason: why);
      expect(_skeletonsIn(0), findsWidgets, reason: why);
      _expectRowOne(tester, 0, why);
      feed.emit(_tmdb());
      await _land(tester);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      expect(_focusedCard(), isNotNull, reason: why);
      expect(_skeletonsIn(0), findsNothing, reason: why);
      _expectRowOne(tester, 0, why);

      await expectFirst(
        exploreLive(
          tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.missing),
        ),
        'explore-state.anime',
      );
      await expectFirst(
        exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            every: const ExploreRowFailed(FailureReason.other),
          ),
        ),
        'explore-state.retry',
      );
    });
  });

  // Plan 3S, Task 3S-7, decision 15: the hero says why it has no slide on its
  // own card, which is its one stop there too.
  testWidgets(
    "the hero's card with a Retry or a Clear takes first focus, and OK "
    'does what it says; focus then waits in the header while the hero loads '
    'again, and goes back to it; with no button it is no stop',
    (tester) async {
      await _onEachTv((facts, locale, why) async {
        for (final (none, filters, asks) in const [
          (ExploreNoSlides.failed, ExploreFilters(), 'retryHero tmdb'),
          (ExploreNoSlides.nothingMatches, _year, 'applyFilters tmdb'),
        ]) {
          final how = '$why, ${none.name}';
          final feed = await _pump(
            tester,
            state: _tmdb(hero: ExploreHeroNone(none), filters: filters),
            facts: facts,
            locale: locale,
          );
          expect(focusedStopId(), 'explore-hero.art', reason: how);
          _expectAtTop(tester, how);
          await _step(tester, 'D', 'explore-tmdb.0.0', how);
          _expectRowOne(tester, 0, how);
          await _step(tester, 'U', 'explore-hero.art', how);
          await _step(tester, 'U', 'explore-search', how);
          await _step(tester, 'D', 'explore-hero.art', how);
          _expectAtTop(tester, how);
          final before = feed.calls.length;
          await press(tester, 'O');
          expect(feed.calls.sublist(before).single, startsWith(asks));

          // It loads: no stop, so focus waits in the header.
          for (final (hero, stop) in [
            (const ExploreHeroLoading(), 'explore-search'),
            (exploreTmdbHero(3), 'explore-hero.art'),
          ]) {
            feed.emit(_tmdb(hero: hero));
            await _land(tester);
            await tester.pumpAndSettle();
            expect(focusedStopId(), stop, reason: '$how: ${hero.runtimeType}');
            _expectAtTop(tester, how);
          }
        }

        await _pump(tester, state: _tmdb(), facts: facts, locale: locale);
        expect(stopNode('explore-hero.art'), isNull, reason: why);
        expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
        await _step(tester, 'U', 'explore-search', why);
      });
    },
  );

  // Carry C-F; plan 3S, Task 3S-1b: Retry brings the page back from its
  // failure in its own turn, the failed rows and the hero loading, and the
  // page is entered as at first. Focus asked for at once would find no hero.
  testWidgets("Retry on the page's failure brings focus to the hero, at once "
      'when it shows and else as it lands, from the header; with no slide, to '
      'the first row that shows; to the next Retry when it fails again; and a '
      'key pressed meanwhile keeps focus where it went', (tester) async {
    await _onEachTv((facts, locale, why) async {
      const failed = ExploreRowFailed(FailureReason.other);
      ExploreFeedLive page(
        ExploreHeroLoad hero, {
        ExploreRowLoad every = const ExploreRowLoading(),
      }) => exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, hero: hero, every: every),
      );

      late FixedExploreFeed feed;
      Future<void> lands(ExploreFeedState state, String stop) async {
        feed.emit(state);
        await _land(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), stop, reason: why);
        if (stop == 'explore-tmdb.0.0') {
          _expectRowOne(tester, 0, why);
        } else {
          _expectAtTop(tester, '$why, on $stop');
        }
      }

      // The page failed, and OK on its Retry.
      Future<void> retry() async {
        feed = await _pump(
          tester,
          state: page(const ExploreHeroNone(), every: failed),
          facts: facts,
          locale: locale,
        );
        expect(focusedStopId(), 'explore-state.retry', reason: why);
        await press(tester, 'O');
        expect(feed.calls, contains('retry tmdb'), reason: why);
      }

      await retry();
      await lands(page(exploreTmdbHero(3)), 'explore-hero.art');

      await retry();
      await lands(page(const ExploreHeroLoading()), 'explore-search');
      await lands(page(exploreTmdbHero(3)), 'explore-hero.art');

      await retry();
      await lands(page(const ExploreHeroLoading()), 'explore-search');
      await lands(page(const ExploreHeroNone()), 'explore-tmdb.0.0');

      await retry();
      await lands(page(const ExploreHeroLoading()), 'explore-search');
      await lands(
        page(const ExploreHeroNone(), every: failed),
        'explore-state.retry',
      );

      await retry();
      await lands(page(const ExploreHeroLoading()), 'explore-search');
      await _step(tester, _end(locale), exploreFiltersStop, why);
      await lands(page(exploreTmdbHero(3)), exploreFiltersStop);
    });
  });

  // Ruling 3F-80, M2: OK on Explore Anime in the no-key state brings Anime's
  // page in its own turn, as Retry brings the page back (carry C-F), and the
  // page is entered as at first.
  testWidgets('OK on Explore Anime with no TMDB key brings Anime with focus '
      'moved from explore-state.anime to its hero, at once when it shows and '
      'else as it lands, from the header', (tester) async {
    await _onEachTv((facts, locale, why) async {
      final noKey = exploreModeFeed(
        ExploreMode.tmdb,
        key: ExploreKeyState.missing,
      );
      for (final shown in [true, false]) {
        final how = '$why, the hero ${shown ? 'shown' : 'loading'}';
        final feed = await _pump(
          tester,
          state: exploreLive(tmdb: noKey),
          facts: facts,
          locale: locale,
        );
        expect(focusedStopId(), 'explore-state.anime', reason: how);
        await press(tester, 'O');
        expect(feed.calls, contains('setMode anime'), reason: how);
        for (final hero in [
          if (!shown) const ExploreHeroIdle(),
          exploreAnimeHero(3),
        ]) {
          feed.emit(
            exploreLive(
              mode: ExploreMode.anime,
              tmdb: noKey,
              anime: exploreModeFeed(
                ExploreMode.anime,
                generation: 2,
                hero: hero,
                every: exploreAnimeRow(6),
              ),
            ),
          );
          await _land(tester);
          await tester.pumpAndSettle();
          expect(
            focusedStopId(),
            hero is ExploreHeroIdle ? 'explore-search' : 'explore-hero.art',
            reason: how,
          );
          _expectAtTop(tester, how);
        }
      }
    });
  });

  // Plan 6E, Ruling 6E-R11: the key is typed in a form over Explore, and the
  // page comes behind it, so the button that opened the form is gone when the
  // form gives focus back.
  testWidgets('a TMDB key given in its form brings the page behind it, and the '
      'page is entered on its hero as the form closes', (tester) async {
    await _onEachTv((facts, locale, why) async {
      final noKey = exploreModeFeed(
        ExploreMode.tmdb,
        key: ExploreKeyState.missing,
      );
      // Whole, or with its hero still to come; under the form, as it closes,
      // which is when a key that was typed is stored, or once it is closed.
      for (final (whole, landing) in [
        for (final landing in const ['before', 'as', 'after']) ...[
          (true, landing),
          (false, landing),
        ],
      ]) {
        final how =
            '$why, the page ${whole ? 'whole' : 'without its hero yet'}, '
            '$landing the form closes';
        final feed = await _pump(
          tester,
          state: exploreLive(tmdb: noKey),
          facts: facts,
          locale: locale,
          more: [
            preferencesProvider.overrideWithValue(await testPreferences()),
          ],
        );
        Future<void> lands(ExploreHeroLoad hero) async {
          feed.emit(_tmdb(hero: hero));
          await _land(tester);
          await tester.pumpAndSettle();
        }

        await _step(tester, _end(locale), 'explore-state.stremio', how);
        await _step(tester, _end(locale), 'explore-state.key', how);
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(focusedStopId(), isNot(startsWith('explore-')), reason: how);
        final first = whole ? exploreTmdbHero(3) : const ExploreHeroIdle();
        if (landing == 'before') {
          await lands(first);
          expect(focusedStopId(), isNot(startsWith('explore-')), reason: how);
        }
        await press(tester, 'B');
        if (landing == 'as') await lands(first);
        await tester.pumpAndSettle();
        if (landing == 'after') {
          expect(focusedStopId(), 'explore-state.key', reason: how);
          await lands(first);
        }
        if (!whole) {
          expect(focusedStopId(), 'explore-search', reason: how);
          await lands(exploreTmdbHero(3));
        }
        expect(focusedStopId(), 'explore-hero.art', reason: how);
        _expectAtTop(tester, how);
      }
    });
  });

  testWidgets('a key that is refused while the form is open leaves its button '
      'there, and focus comes back to it', (tester) async {
    await _onEachTv((facts, locale, why) async {
      ExploreFeedLive state(ExploreKeyState key) =>
          exploreLive(tmdb: exploreModeFeed(ExploreMode.tmdb, key: key));
      final feed = await _pump(
        tester,
        state: state(ExploreKeyState.missing),
        facts: facts,
        locale: locale,
        more: [preferencesProvider.overrideWithValue(await testPreferences())],
      );
      await _step(tester, _end(locale), 'explore-state.stremio', why);
      await _step(tester, _end(locale), 'explore-state.key', why);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      feed.emit(state(ExploreKeyState.refused));
      await _land(tester);
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNot(startsWith('explore-')), reason: why);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-state.key', reason: why);
    });
  });

  // -- The header and the hero -------------------------------------------------

  testWidgets('Up from row 1 enters the hero, and Up from the hero enters the '
      'header on Search, in both modes; Down goes back the same way, and a '
      'filter that is set changes nothing of it (TVN-12)', (tester) async {
    await _onEachTv((facts, locale, why) async {
      for (final mode in kExploreFeedModes) {
        for (final filters in const [ExploreFilters(), _year]) {
          final state = mode == ExploreMode.tmdb
              ? _tmdb(hero: exploreTmdbHero(3), filters: filters)
              : _anime(hero: exploreAnimeHero(3), filters: filters);
          await _pump(tester, state: state, facts: facts, locale: locale);
          final how = '$why, ${mode.name}, $filters';
          expect(find.byType(ExploreChipRow), findsNothing, reason: how);
          for (final (key, stop) in [
            ('D', 'explore-${mode.name}.0.0'),
            ('U', 'explore-hero.art'),
            ('U', 'explore-search'),
            ('D', 'explore-hero.art'),
            ('D', 'explore-${mode.name}.0.0'),
          ]) {
            await _step(tester, key, stop, how);
            if (stop.endsWith('.0.0')) {
              _expectRowOne(tester, 0, how);
            } else {
              _expectAtTop(tester, how);
            }
          }
        }
      }
    });
  });

  // Ruling 3F-47, R1, with Ruling 3F-48: down from the header, and a second
  // time with a filter set, which narrows the page.
  testWidgets(
    'with rows 1 and 2 empty row 3 is the first of the page: Down from '
    'the hero enters its first card, the hero still in view',
    (tester) async {
      final offsets = <String, double>{};
      await _onEachTv((facts, locale, why) async {
        for (final filters in const [ExploreFilters(), _year]) {
          final how = '$why, $filters';
          await _pump(
            tester,
            state: _tmdb(
              hero: exploreTmdbHero(3),
              rows: {0: const ExploreRowEmpty(), 1: const ExploreRowEmpty()},
              filters: filters,
            ),
            facts: facts,
            locale: locale,
          );
          expect(focusedStopId(), 'explore-hero.art', reason: how);
          await _step(tester, 'U', 'explore-search', how);
          await _step(tester, 'D', 'explore-hero.art', how);
          _expectAtTop(tester, how);
          await _step(tester, 'D', 'explore-tmdb.2.0', how);
          _expectRowOne(tester, 2, how);
          _sameOnBoth(
            offsets,
            '${locale.languageCode} $filters',
            _page(tester).pixels,
            how,
          );
        }
      });
    },
  );

  testWidgets(
    'in Anime mode with rows 1 and 2 empty, so no hero, Down from the header '
    "enters row 3's first card, the first of the page",
    (tester) async {
      final offsets = <String, double>{};
      await _onEachTv((facts, locale, why) async {
        for (final filters in const [ExploreFilters(), _year]) {
          final how = '$why, $filters';
          await _pump(
            tester,
            state: _anime(
              hero: const ExploreHeroNone(),
              rows: {0: const ExploreRowEmpty(), 1: const ExploreRowEmpty()},
              filters: filters,
            ),
            facts: facts,
            locale: locale,
          );
          // Up from first focus, that card.
          expect(focusedStopId(), 'explore-anime.2.0', reason: how);
          await _step(tester, 'U', 'explore-search', how);
          _expectAtTop(tester, how);
          await _step(tester, 'D', 'explore-anime.2.0', how);
          _expectRowOne(tester, 2, how);
          _sameOnBoth(
            offsets,
            '${locale.languageCode} $filters',
            _page(tester).pixels,
            how,
          );
        }
      });
    },
  );

  // The mode by the source's picker, here with the remote alone; the picker
  // itself is explore_source_picker_test's, and the filters' panel
  // explore_filters_test's.
  testWidgets("the header holds the source, Search and Filters; the source's "
      'picker chooses the mode and gives focus back to it; with no TMDB key '
      'there is the source alone', (tester) async {
    await _onEachTv((facts, locale, why) async {
      final feed = await _pump(
        tester,
        state: _tmdb(rows: {0: const ExploreRowEmpty()}),
        facts: facts,
        locale: locale,
      );
      final end = _end(locale);
      final start = _start(locale);
      for (final (key, stop) in [
        ('U', 'explore-search'),
        (end, exploreFiltersStop),
        (end, exploreFiltersStop),
        (start, 'explore-search'),
        (start, 'explore-source'),
        ('O', 'explore-sources.tmdb'),
        ('D', 'explore-sources.anime'),
      ]) {
        await _step(tester, key, stop, why);
      }
      // Focus resting on a row chooses nothing; OK does.
      expect(
        feed.calls.where((call) => call.startsWith('setMode')),
        isEmpty,
        reason: why,
      );
      await press(tester, 'O');
      expect(feed.calls, contains('setMode anime'), reason: why);
      feed.emit(_anime(rows: {0: const ExploreRowEmpty()}));
      await _land(tester);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-source', reason: why);
      expect(
        find.byKey(const PageStorageKey<String>('explore.anime')),
        findsOneWidget,
      );

      // With no TMDB key (Ruling 3F-80, M4): Up from Explore Anime enters the
      // header on the source, the only one there.
      await _pump(
        tester,
        state: exploreLive(
          tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.missing),
        ),
        facts: facts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-state.anime', reason: why);
      await _step(tester, 'U', 'explore-source', '$why, no key');
      await _step(tester, end, 'explore-source', '$why, no key');
      await _step(tester, 'D', 'explore-state.anime', '$why, no key');
    });
  });

  testWidgets(
    'the page is at its top while focus is in the header or on the hero, row 1 '
    "comes in whole under the hero, and a later row's slot sits on the "
    'keyline, tvPx(96)',
    (tester) async {
      await _onEachTv((facts, locale, why) async {
        await _pump(
          tester,
          state: _tmdb(hero: exploreTmdbHero(3), filters: _year),
          facts: facts,
          locale: locale,
        );
        expect(focusedStopId(), 'explore-hero.art', reason: why);
        _expectAtTop(tester, why);
        for (final (keys, stop) in const [
          ('U', 'explore-search'),
          ('R', exploreFiltersStop),
          ('D', 'explore-hero.art'),
          ('D', 'explore-tmdb.0.0'),
          ('U', 'explore-hero.art'),
          ('D', 'explore-tmdb.0.0'),
        ]) {
          final key = keys == 'R' ? _end(locale) : keys;
          await _step(tester, key, stop, why);
          if (stop == 'explore-tmdb.0.0') {
            _expectRowOne(tester, 0, why);
            expect(
              tester.getRect(find.byType(ExploreHero)).bottom,
              greaterThan(tvPx(96)),
              reason: '$why: the hero is in view',
            );
          } else {
            _expectAtTop(tester, '$why, on $stop');
          }
        }
        // Rows 2 and 5 are gone while the year narrows the page (plan 3S,
        // decision 18).
        for (final k in const [2, 3, 5, 6]) {
          await _step(tester, 'D', 'explore-tmdb.$k.0', why);
          _expectOnKeyline(tester, k, why);
        }
      });
    },
  );

  // -- The rows ------------------------------------------------------------------

  testWidgets('each row ends in its end tile (TVN-10); an empty row has no '
      "stop, a failed row's Retry is its one, and a loading row's first "
      'skeleton its one', (tester) async {
    await _onEachTv((facts, locale, why) async {
      await _pump(
        tester,
        state: _tmdb(
          rows: {
            1: const ExploreRowEmpty(),
            2: const ExploreRowFailed(FailureReason.other),
            3: const ExploreRowLoading(),
          },
        ),
        facts: facts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      final end = _end(locale);
      for (var i = 1; i < 6; i++) {
        await _step(tester, end, 'explore-tmdb.0.$i', why);
      }
      await _step(tester, end, 'explore-tmdb.0.end', why);
      await _step(tester, end, 'explore-tmdb.0.end', why);
      // Past the empty row 2, onto row 3's Retry.
      await _step(tester, 'D', 'explore-tmdb.2.retry', why);
      expect(_built(tester), containsAll([1, 2]), reason: why);
      expect(_stopsIn(tester, 1), isEmpty, reason: why);
      expect(_stopsIn(tester, 2), ['explore-tmdb.2.retry'], reason: why);
      await _step(tester, 'D', 'explore-tmdb.3.0', why);
      expect(_stopsIn(tester, 3), ['explore-tmdb.3.0'], reason: why);
      expect(_skeletonsIn(3), findsWidgets, reason: why);
    });
  });

  testWidgets('Down from the last row stays', (tester) async {
    await _onEachTv((facts, locale, why) async {
      await _pump(tester, state: _tmdb(), facts: facts, locale: locale);
      for (var k = 1; k < 8; k++) {
        await _step(tester, 'D', 'explore-tmdb.$k.0', why);
      }
      final offset = _page(tester).pixels;
      await _step(tester, 'D', 'explore-tmdb.7.0', why);
      expect(_page(tester).pixels, offset, reason: why);
    });
  });

  testWidgets('presses with no frame between them reach rows the page has not '
      'built, over an empty one, each on its remembered card, else its first', (
    tester,
  ) async {
    final offsets = <String, double>{};
    await _onEachTv((facts, locale, why) async {
      await _pump(
        tester,
        state: _tmdb(rows: {1: const ExploreRowEmpty()}),
        facts: facts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      expect(_built(tester), isNot(contains(4)), reason: why);
      await _rush(tester, 'DDD');
      expect(focusedStopId(), 'explore-tmdb.4.0', reason: '$why: its first');
      _expectOnKeyline(tester, 4, why);
      _sameOnBoth(offsets, locale.languageCode, _page(tester).pixels, why);
      final end = _end(locale);
      await _step(tester, '$end $end', 'explore-tmdb.4.2', why);
      expect(_built(tester), isNot(contains(0)), reason: why);
      await _rush(tester, 'UUU');
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      _expectRowOne(tester, 0, why);
      await _rush(tester, 'DDD');
      expect(focusedStopId(), 'explore-tmdb.4.2', reason: '$why: remembered');
      _expectOnKeyline(tester, 4, why);
    });
  });

  testWidgets('on TV-low a held Down enters each row on its first card, each '
      'repeat that revealed a jump', (tester) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final why = 'TV-low, ${locale.languageCode}';
      await _pump(
        tester,
        state: _tmdb(),
        facts: exploreTvLowFacts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      final position = _page(tester);
      final offsets = recordOffsets(position);
      var seen = 0;
      final landed = <String?>[];
      final moves = <List<double>>[];
      final keyline = <bool>[];
      Future<void> drawn(Duration time) async {
        await tester.pump();
        await tester.pump(time);
        final stop = focusedStopId();
        landed.add(stop);
        moves.add(offsets.sublist(seen));
        seen = offsets.length;
        // Its slot on the keyline, unless the page is at its end.
        final row = int.parse(stop!.split('.')[1]);
        keyline.add(
          (_slotTop(tester, row) - tvPx(96)).abs() < 1e-6 ||
              position.pixels == position.maxScrollExtent,
        );
      }

      await hold(
        tester,
        'D',
        repeats: 6,
        initialDelay: const Duration(milliseconds: 400),
        wait: drawn,
      );
      expect(landed, [
        for (var k = 1; k < 8; k++) 'explore-tmdb.$k.0',
      ], reason: why);
      for (final (i, moved) in moves.indexed) {
        expect(
          moved.length,
          lessThanOrEqualTo(1),
          reason: '$why: press ${i + 1} jumps, $moved',
        );
      }
      expect(keyline, everyElement(isTrue), reason: why);
    }
  });

  // Ruling 3F-47, R4(b): with row 1 whole over the view's foot, the row below it
  // begins in the view, so it is built on both classes, and the engine enters
  // it, gliding.
  testWidgets('Down from row 1 into a shown row 2 glides', (tester) async {
    await _onEachTv((facts, locale, why) async {
      await _pump(tester, state: _tmdb(), facts: facts, locale: locale);
      expect(_built(tester), contains(1), reason: why);
      final offsets = recordOffsets(_page(tester));
      await _step(tester, 'D', 'explore-tmdb.1.0', why);
      expect(offsets.length, greaterThan(1), reason: '$why: $offsets');
      _expectOnKeyline(tester, 1, why);
    });
  });

  // `PagePlace.refocus`: a glide writes its own old offsets on after the page
  // was moved under it.
  testWidgets('a row above the one that a glide is on its way to goes, and the '
      'page ends with the focused row on the keyline', (tester) async {
    await _onEachTv((facts, locale, why) async {
      final feed = await _pump(
        tester,
        state: _tmdb(),
        facts: facts,
        locale: locale,
      );
      await _step(tester, 'D', 'explore-tmdb.1.0', why);
      await _step(tester, 'D', 'explore-tmdb.2.0', why);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_page(tester).isScrollingNotifier.value, isTrue, reason: why);
      feed.emit(_tmdb(rows: {1: const ExploreRowEmpty()}));
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.3.0', reason: why);
      _expectOnKeyline(tester, 3, why);
    });
  });

  testWidgets('Down past an empty row enters the next row with a stop, on '
      'both classes', (tester) async {
    final offsets = <String, double>{};
    await _onEachTv((facts, locale, why) async {
      await _pump(
        tester,
        state: _tmdb(rows: {3: const ExploreRowEmpty()}),
        facts: facts,
        locale: locale,
      );
      await _step(tester, 'D', 'explore-tmdb.1.0', why);
      await _step(tester, 'D', 'explore-tmdb.2.0', why);
      await _step(tester, 'D', 'explore-tmdb.4.0', why);
      _expectOnKeyline(tester, 4, why);
      _sameOnBoth(offsets, locale.languageCode, _page(tester).pixels, why);
    });
  });

  // Ruling 3F-45, Q1, 1; plan 3S, decision 17.
  testWidgets(
    'with row 2 empty, row 3 lies right under row 1, and Down from row 1 '
    'enters its first card, its slot on the keyline',
    (tester) async {
      final offsets = <String, double>{};
      await _onEachTv((facts, locale, why) async {
        await _pump(
          tester,
          state: _tmdb(rows: {1: const ExploreRowEmpty()}),
          facts: facts,
          locale: locale,
        );
        expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
        _expectRowOne(tester, 0, why);
        expect(
          tester.getRect(_slot(2)).top,
          tester.getRect(_slot(0)).bottom,
          reason: why,
        );
        await _step(tester, 'D', 'explore-tmdb.2.0', why);
        _expectOnKeyline(tester, 2, why);
        _sameOnBoth(offsets, locale.languageCode, _page(tester).pixels, why);
      });
    },
  );

  // Ruling 3F-34; Ruling 3F-39, N7; Ruling 3F-40.
  testWidgets('Down into a loading row lands on its first skeleton, and focus '
      'stays on the card that replaces it', (tester) async {
    await _onEachTv((facts, locale, why) async {
      final feed = await _pump(
        tester,
        state: _tmdb(rows: {1: const ExploreRowLoading()}),
        facts: facts,
        locale: locale,
      );
      await _step(tester, 'D', 'explore-tmdb.1.0', why);
      expect(_skeletonsIn(1), findsWidgets, reason: why);
      expect(_focusedCard(), isNull, reason: why);
      final offset = _page(tester).pixels;
      feed.emit(_tmdb());
      await _land(tester);
      expect(_skeletonsIn(1), findsNothing, reason: why);
      expect(focusedStopId(), 'explore-tmdb.1.0', reason: why);
      final primary = FocusManager.instance.primaryFocus;
      expect(primary, same(stopNode('explore-tmdb.1.0')), reason: why);
      expect(_focusedCard()?.stopId, 'explore-tmdb.1.0', reason: why);
      expect(_page(tester).pixels, offset, reason: why);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.1.0', reason: why);
      expect(_page(tester).pixels, offset, reason: why);
    });
  });

  // I2: a key going down drops the entry still waiting, so the rule takes
  // the press from the row it was entering.
  testWidgets('a second press during an entry is handled from the row '
      'entered, not lost', (tester) async {
    await _onEachTv((facts, locale, why) async {
      await _pump(
        tester,
        state: _tmdb(rows: {1: const ExploreRowEmpty()}),
        facts: facts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      // Downs with no frame between them, until one has gone to a row that
      // isn't built: its entry still waits as the next goes down.
      Future<void> down() => tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      final rows = [0, 2, 3, 4, 5, 6, 7];
      var at = 0;
      do {
        await down();
        at++;
      } while (focusedStopId() == 'explore-tmdb.${rows[at]}.0');
      expect(
        focusedStopId(),
        'explore-tmdb.${rows[at - 1]}.0',
        reason: '$why: it waits',
      );
      await down();
      await tester.pumpAndSettle();
      // One row further than the row that waited, which a 4 GB TV has one
      // press later.
      expect(focusedStopId(), 'explore-tmdb.${rows[at + 1]}.0', reason: why);
      _expectOnKeyline(tester, rows[at + 1], why);
    });
  });

  // Ruling 3F-39, N8.
  testWidgets('Up past an empty row enters the row above with a stop', (
    tester,
  ) async {
    await _onEachTv((facts, locale, why) async {
      await _pump(
        tester,
        state: _tmdb(rows: {1: const ExploreRowEmpty()}),
        facts: facts,
        locale: locale,
      );
      await _step(tester, 'D', 'explore-tmdb.2.0', why);
      await _step(tester, 'U', 'explore-tmdb.0.0', why);
      _expectRowOne(tester, 0, why);
      // And a row mid-page: past the empty row 4 into row 3.
      await _pump(
        tester,
        state: _tmdb(rows: {3: const ExploreRowEmpty()}),
        facts: facts,
        locale: locale,
      );
      for (final stop in ['explore-tmdb.1.0', 'explore-tmdb.2.0']) {
        await _step(tester, 'D', stop, why);
      }
      await _step(tester, 'D', 'explore-tmdb.4.0', why);
      await _step(tester, 'D', 'explore-tmdb.5.0', why);
      await _step(tester, 'U', 'explore-tmdb.4.0', why);
      await _step(tester, 'U', 'explore-tmdb.2.0', why);
      _expectOnKeyline(tester, 2, why);
    });
  });

  // Ruling 3F-45, Q1, 3; Ruling 3F-39, N8.
  testWidgets('Ups with no frame between them enter row 1 again when it is not '
      "built, on its first card, or its first skeleton while it loads, as a "
      'glide up would', (tester) async {
    await _onEachTv((facts, locale, why) async {
      for (final loading in [false, true]) {
        final how = '$why, ${loading ? 'loading' : 'shown'}';
        await _pump(
          tester,
          state: _tmdb(
            rows: {
              if (loading) 0: const ExploreRowLoading(),
              1: const ExploreRowEmpty(),
              2: const ExploreRowEmpty(),
            },
          ),
          facts: facts,
          locale: locale,
        );
        expect(focusedStopId(), 'explore-tmdb.0.0', reason: how);
        for (final k in [3, 4, 5]) {
          await _step(tester, 'D', 'explore-tmdb.$k.0', how);
        }
        expect(_built(tester), isNot(contains(0)), reason: how);
        await _rush(tester, 'UUU');
        expect(focusedStopId(), 'explore-tmdb.0.0', reason: how);
        expect(
          _skeletonsIn(0),
          loading ? findsWidgets : findsNothing,
          reason: how,
        );
        _expectRowOne(tester, 0, how);
        await _step(tester, 'D', 'explore-tmdb.3.0', how);
        await _step(tester, 'U', 'explore-tmdb.0.0', how);
        _expectRowOne(tester, 0, how);
      }
    });
  });

  // Ruling 3F-39, N8; Ruling 3F-41; Ruling 3F-43, P2.
  testWidgets('a focused loading row that lands empty hands focus to the next '
      'row with a stop, and one that fails to its Retry', (tester) async {
    final offsets = <String, double>{};
    await _onEachTv((facts, locale, why) async {
      // Row 3 loading on the keyline, row 4 shown.
      for (final landing in const [
        ExploreRowEmpty(),
        ExploreRowFailed(FailureReason.other),
      ]) {
        final how = '$why, ${landing.runtimeType}';
        final feed = await _pump(
          tester,
          state: _tmdb(rows: {2: const ExploreRowLoading()}),
          facts: facts,
          locale: locale,
        );
        await _step(tester, 'D', 'explore-tmdb.1.0', how);
        await _step(tester, 'D', 'explore-tmdb.2.0', how);
        _expectOnKeyline(tester, 2, how);
        feed.emit(_tmdb(rows: {2: landing}));
        await _land(tester);
        await tester.pumpAndSettle();
        if (landing is ExploreRowEmpty) {
          expect(focusedStopId(), 'explore-tmdb.3.0', reason: how);
          _expectOnKeyline(tester, 3, how);
        } else {
          expect(focusedStopId(), 'explore-tmdb.2.retry', reason: how);
          _expectOnKeyline(tester, 2, how);
        }
      }

      // Row 1 under the hero, emptied under focus: row 2 takes its place and its
      // focus, and the page stays where it is.
      final feed = await _pump(
        tester,
        state: _tmdb(
          hero: exploreTmdbHero(3),
          rows: {0: const ExploreRowLoading()},
        ),
        facts: facts,
        locale: locale,
      );
      await _step(tester, 'D', 'explore-tmdb.0.0', why);
      _expectRowOne(tester, 0, why);
      feed.emit(
        _tmdb(hero: exploreTmdbHero(3), rows: {0: const ExploreRowEmpty()}),
      );
      final moves = await _moves(tester, () => _land(tester));
      expect(focusedStopId(), 'explore-tmdb.1.0', reason: why);
      _expectRowOne(tester, 1, why);
      expect(moves, isEmpty, reason: why);
      _sameOnBoth(offsets, locale.languageCode, _page(tester).pixels, why);
    });
  });

  // Task 3S-1b's review: on TV-low the Down into row 2 is the key rule's jump,
  // and the next press must not count from the row that went.
  testWidgets('once a row entered as it loads has landed empty, the next Down '
      'goes on from where focus is', (tester) async {
    await _onEachTv((facts, locale, why) async {
      final feed = await _pump(
        tester,
        state: _tmdb(
          hero: exploreTmdbHero(3),
          rows: {1: const ExploreRowLoading()},
        ),
        facts: facts,
        locale: locale,
      );
      await _step(tester, 'D', 'explore-tmdb.0.0', why);
      await _step(tester, 'D', 'explore-tmdb.1.0', why);
      feed.emit(
        _tmdb(hero: exploreTmdbHero(3), rows: {1: const ExploreRowEmpty()}),
      );
      await _land(tester);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.2.0', reason: why);
      await _step(tester, 'D', 'explore-tmdb.3.0', why);
    });
  });

  // Ruling 3F-45, Q1, 2: the move after the recovery.
  testWidgets(
    'with row 2 empty, row 1 loading under focus lands empty and hands '
    "focus to row 3's first card, in its place",
    (tester) async {
      final offsets = <String, double>{};
      await _onEachTv((facts, locale, why) async {
        final feed = await _pump(
          tester,
          state: _tmdb(
            hero: exploreTmdbHero(3),
            rows: {0: const ExploreRowLoading(), 1: const ExploreRowEmpty()},
          ),
          facts: facts,
          locale: locale,
        );
        await _step(tester, 'D', 'explore-tmdb.0.0', why);
        feed.emit(
          _tmdb(
            hero: exploreTmdbHero(3),
            rows: {0: const ExploreRowEmpty(), 1: const ExploreRowEmpty()},
          ),
        );
        final moves = await _moves(tester, () => _land(tester));
        expect(focusedStopId(), 'explore-tmdb.2.0', reason: why);
        _expectRowOne(tester, 2, why);
        expect(moves, isEmpty, reason: why);
        _sameOnBoth(offsets, locale.languageCode, _page(tester).pixels, why);
      });
    },
  );

  // Plan 3S, Task 3S-7, decision 17.
  testWidgets(
    'rows that go or come back above the one with focus move nothing, '
    'in the very frame; and the first that is left is row 1 once it is '
    'entered again',
    (tester) async {
      await _onEachTv((facts, locale, why) async {
        ExploreFeedLive page(Set<int> gone) => _tmdb(
          hero: exploreTmdbHero(3),
          rows: {for (final k in gone) k: const ExploreRowEmpty()},
        );
        final feed = await _pump(
          tester,
          state: page({}),
          facts: facts,
          locale: locale,
        );
        await _rush(tester, 'DDDDD');
        await _step(tester, _end(locale), 'explore-tmdb.4.1', why);
        _expectOnKeyline(tester, 4, why);
        Future<void> show(Set<int> gone, String how) async {
          feed.emit(page(gone));
          await tester.idle();
          await tester.pump();
          expect(focusedStopId(), 'explore-tmdb.4.1', reason: '$why: $how');
          _expectOnKeyline(tester, 4, '$why: $how, at once');
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'explore-tmdb.4.1', reason: '$why: $how');
          _expectOnKeyline(tester, 4, '$why: $how');
        }

        await show({1}, 'one went');
        await show({0, 1, 3}, 'two more went');
        await show({3}, 'two came back');
        await show({}, 'all came back');
        await show({5, 6}, 'rows below went');

        // Every row above it goes: it is row 1 now, and still nothing moves.
        // Entered again, it is where row 1 goes, under the hero.
        await show({0, 1, 2, 3}, 'every one above it went');
        await _step(tester, 'U', 'explore-hero.art', why);
        _expectAtTop(tester, why);
        await _step(tester, 'D', 'explore-tmdb.4.1', why);
        _expectRowOne(tester, 4, why);
      });
    },
  );

  testWidgets(
    'focus on the last row that comes back empty goes to the row above '
    'it',
    (tester) async {
      await _onEachTv((facts, locale, why) async {
        final feed = await _pump(
          tester,
          state: _tmdb(rows: {7: const ExploreRowLoading()}),
          facts: facts,
          locale: locale,
        );
        await _rush(tester, 'DDDDDDD');
        expect(focusedStopId(), 'explore-tmdb.7.0', reason: why);
        feed.emit(_tmdb(rows: {7: const ExploreRowEmpty()}));
        await _land(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-tmdb.6.0', reason: why);
        final page = _page(tester);
        expect(
          page.pixels,
          lessThanOrEqualTo(page.maxScrollExtent),
          reason: why,
        );
        await _step(tester, 'U', 'explore-tmdb.5.0', why);
        _expectOnKeyline(tester, 5, why);
      });
    },
  );

  // Ruling 3F-45, Q2, with Ruling 3F-47, R4(a): row 2 empty too.
  testWidgets(
    'a row that lands empty while focus is outside it moves nothing',
    (tester) async {
      await _onEachTv((facts, locale, why) async {
        final feed = await _pump(
          tester,
          state: _tmdb(
            hero: exploreTmdbHero(3),
            rows: {0: const ExploreRowLoading(), 1: const ExploreRowEmpty()},
          ),
          facts: facts,
          locale: locale,
        );
        expect(focusedStopId(), 'explore-hero.art', reason: why);
        final offset = _page(tester).pixels;
        feed.emit(
          _tmdb(
            hero: exploreTmdbHero(3),
            rows: {0: const ExploreRowEmpty(), 1: const ExploreRowEmpty()},
          ),
        );
        await _land(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-hero.art', reason: why);
        expect(_page(tester).pixels, offset, reason: why);
      });
    },
  );

  testWidgets("a new generation forgets the rows' remembered cards", (
    tester,
  ) async {
    await _onEachTv((facts, locale, why) async {
      final feed = await _pump(
        tester,
        state: _tmdb(),
        facts: facts,
        locale: locale,
      );
      final end = _end(locale);
      // Row 1 remembers its third card, and row 2 its fourth.
      await _step(tester, '$end $end', 'explore-tmdb.0.2', why);
      await _step(tester, 'D', 'explore-tmdb.1.0', why);
      await _step(tester, '$end $end $end', 'explore-tmdb.1.3', why);
      await _step(tester, 'U', 'explore-tmdb.0.2', why);
      await _step(tester, 'D', 'explore-tmdb.1.3', why);
      await _step(tester, 'U', 'explore-tmdb.0.2', why);
      // Up to the header, where an apply or the language leaves focus outside
      // the rows.
      await _step(tester, 'U', 'explore-search', why);
      feed.emit(_tmdb(every: exploreTmdbRow(6, from: 100), generation: 2));
      await _land(tester);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-search', reason: why);
      await _step(tester, 'D', 'explore-tmdb.0.0', why);
      await _step(tester, 'D', 'explore-tmdb.1.0', why);
    });
  });

  // Ruling 3F-24: the hold suite's on a TV, where every row is shown and row
  // 1 holds the 20 cards a row shows at most. Right is the end direction,
  // Left right to left. Each key goes down two frames apart, and where focus
  // landed is read after it.
  testWidgets('Right held 19 repeats from explore-tmdb.0.0 ends where '
      'exploreHoldEnds says, and Down held by its count ends where it says', (
    tester,
  ) async {
    await _onEachTv((facts, locale, why) async {
      await _pump(
        tester,
        state: _tmdb(every: exploreTmdbRow(20)),
        facts: facts,
        locale: locale,
      );
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      final landed = <String?>[];
      Future<void> drawn(Duration time) async {
        await tester.pump();
        await tester.pump(time);
        landed.add(focusedStopId());
      }

      await hold(
        tester,
        _end(locale),
        repeats: 19,
        initialDelay: const Duration(milliseconds: 400),
        wait: drawn,
      );
      final ends = exploreHoldEnds.tv;
      final right = 'explore-tmdb.${ends.right.row}.${ends.right.kind}';
      expect(landed, [
        for (var i = 1; i < 20; i++) 'explore-tmdb.0.$i',
        right,
      ], reason: '$why: Right, press by press');
      landed.clear();
      await hold(
        tester,
        'D',
        repeats: ends.downRepeats,
        initialDelay: const Duration(milliseconds: 400),
        wait: drawn,
      );
      final down = 'explore-tmdb.${ends.down.row}.${ends.down.kind}';
      expect(landed, [
        for (var k = 1; k <= ends.downRepeats; k++) 'explore-tmdb.$k.0',
        down,
      ], reason: '$why: Down, press by press');
      await tester.pumpAndSettle();
      expect(focusedStopId(), down, reason: why);
    });
  });

  // Ruling 3F-26 (Task 3F-16b): memory_explore_test's walk on a TV,
  // explore-walked's, press by press, on TV-low, the class the check is
  // judged on, with every row shown, as landRows leaves them, the hero on a
  // slide and the shell's chrome round the page, as in the app. The presses
  // and their stops are the suite's own (exploreWalk), each stop read once
  // its press has settled, so a stop changed there fails here. Left to right
  // alone: the suite runs in English.
  testWidgets('the walk enters each of the eight rows on its first card, '
      'goes Right 6 and back, and Up from row 8 lands on explore-tmdb.0.0, '
      'every press where the suite expects', (tester) async {
    await _pump(
      tester,
      state: _tmdb(hero: exploreTmdbHero(5), every: exploreTmdbRow(20)),
      facts: exploreTvLowFacts,
      insets: _chrome,
    );
    await _step(
      tester,
      'D',
      'explore-tmdb.0.0',
      "where the walk starts, one Down from a TV's first focus",
    );
    final landed = <String?>[];
    for (final move in exploreWalk) {
      await press(tester, move.key);
      await tester.pumpAndSettle();
      landed.add(focusedStopId());
    }
    expect(landed, [
      for (final move in exploreWalk) move.stop,
    ], reason: 'every press where the suite expects');
    // The walk the title names, from row 1's first card: each later row
    // entered by Down on its first card, Right 6 cards along each row and
    // Left 6 back, then Up from row 8, row by row, to row 1's first card.
    final rows = kExploreTmdbRows.length;
    expect(rows, 8, reason: "TMDB mode's eight rows");
    expect(exploreWalk, [
      for (var k = 0; k < rows; k++) ...[
        if (k > 0) (key: 'D', stop: 'explore-tmdb.$k.0'),
        for (var j = 1; j <= 6; j++) (key: 'R', stop: 'explore-tmdb.$k.$j'),
        for (var j = 5; j >= 0; j--) (key: 'L', stop: 'explore-tmdb.$k.$j'),
      ],
      for (var k = rows - 2; k >= 0; k--) (key: 'U', stop: 'explore-tmdb.$k.0'),
    ], reason: 'each row entered on its first card, Right 6 and back, then Up');
  });

  // Ruling 3F-26 (Task 3F-16b): memory_explore_test's way to Anime mode on a
  // TV, explore-anime's, from row 1's first card, where its walk ends, on
  // TV-low, every row shown and the hero on a slide, under the shell's
  // chrome: the suite's presses (exploreToAnime), each stop read once its
  // press has settled, then its OK (exploreChooseKey), which chooses Anime
  // mode through the feed's setMode.
  testWidgets('from explore-tmdb.0.0, Up twice reaches Search, Left the '
      "source, whose picker's Anime chooses Anime mode by OK", (tester) async {
    final feed = await _pump(
      tester,
      state: _tmdb(hero: exploreTmdbHero(5), every: exploreTmdbRow(20)),
      facts: exploreTvLowFacts,
      insets: _chrome,
    );
    await _step(
      tester,
      'D',
      'explore-tmdb.0.0',
      "row 1's first card, where the walk ends",
    );
    final landed = <String?>[];
    for (final move in exploreToAnime) {
      await press(tester, move.key);
      await tester.pumpAndSettle();
      landed.add(focusedStopId());
    }
    expect(landed, [
      for (final move in exploreToAnime) move.stop,
    ], reason: 'every press where the suite expects');
    expect(exploreToAnime, const [
      (key: 'U', stop: 'explore-hero.art'),
      (key: 'U', stop: 'explore-search'),
      (key: 'L', stop: 'explore-source'),
      (key: 'O', stop: 'explore-sources.tmdb'),
      (key: 'D', stop: 'explore-sources.anime'),
    ], reason: "Up twice, by the hero's art, Left, OK, then Down");
    expect(
      feed.calls.where((call) => call.startsWith('setMode')),
      isEmpty,
      reason: 'focus resting on a row of the picker chooses nothing',
    );
    expect(exploreChooseKey, 'O', reason: 'OK');
    await press(tester, exploreChooseKey);
    await tester.pumpAndSettle();
    expect(feed.calls.where((call) => call.startsWith('setMode')), [
      'setMode anime',
    ], reason: 'OK chooses Anime mode');
  });

  // -- Off a TV ------------------------------------------------------------------

  // Ruling 3F-33, M15.
  testWidgets("off a TV the bands are built too, each a FocusGroup, a row's "
      "entered at what lies nearest, as Home's", (tester) async {
    await _pump(
      tester,
      state: _tmdb(hero: exploreTmdbHero(3), filters: _year),
      facts: _desktopFacts,
      preset: FormFactorPreset.desktop,
    );
    // High enough for row 3 to be built under the hero, row 1 and the empty
    // room of row 2.
    tester.view.physicalSize = const Size(1280, 1500);
    await tester.pumpAndSettle();
    // First focus is a TV's: no stop has it here.
    expect(focusedStopId(), isNull);
    final header = _group(tester, exploreHeaderGroup);
    expect(header.kind, FocusGroupKind.band);
    expect(header.entry, FocusEntry.first);
    expect(header.bandReveal, const RevealPolicy.pageStart());
    // While a filter is set, as the year here, the chips have a line of their
    // own under the header's, and a band of their own with it.
    final chips = _group(tester, exploreChipsGroup);
    expect(chips.kind, FocusGroupKind.chips);
    expect(chips.entry, FocusEntry.first);
    expect(find.byType(ExploreChipRow), findsOneWidget);
    // The hero's band is the kit's own (NfHero), with the page's start as
    // its reveal; its entry is the kit's remembered one, the art or the
    // button that focus left last, not the first (Ruling 3F-80, M3).
    final hero = _group(tester, exploreHeroGroup);
    expect(hero.kind, FocusGroupKind.band);
    expect(hero.entry, FocusEntry.remembered);
    expect(hero.bandReveal, const RevealPolicy.pageStart());
    final built = _built(tester);
    expect(built, containsAll([0, 1]));
    for (final k in built) {
      final band = _group(tester, 'explore-tmdb.$k.band');
      expect(band.kind, FocusGroupKind.list, reason: 'row ${k + 1}');
      expect(band.entry, FocusEntry.nearest, reason: 'row ${k + 1}');
      expect(
        band.bandReveal,
        k == 0
            ? RevealPolicy.nearPageStart(tvPx(54))
            : RevealPolicy.browseKeyline(tvPx(96)),
        reason: 'row ${k + 1}',
      );
      expect(
        find.descendant(
          of: find.byWidget(band, skipOffstage: false),
          matching: _slot(k),
          skipOffstage: false,
        ),
        findsOneWidget,
        reason: 'row ${k + 1} in its band',
      );
    }
    // Down from row 1's first card meets the next heading, which lies over that
    // column. It is row 3's: row 2 is gone while the year narrows the page
    // (plan 3S, decision 18).
    final context = tester.element(find.byType(ExploreScreen));
    expect(
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), 'explore-tmdb.0.0'),
      isTrue,
    );
    await tester.pumpAndSettle();
    await _step(tester, 'D', 'explore-tmdb.2.viewAll', 'a desktop');
  });
}
