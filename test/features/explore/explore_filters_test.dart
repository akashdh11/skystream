// Plan 3F, Task 3F-10 (Rulings 3F-10, 3F-11, 3F-29 and 3F-61; R3-45, IX-15,
// SRCH-19, SRCH-20): Explore's filters overlay, showExploreFilters and
// ExploreFiltersForm.
//
// - It opens as the kit's form overlay, titled Filters: a sheet on a phone, a
//   560 dp dialog on a tablet and a desktop, a 360 dp side panel on a TV, with
//   no blur. Filters' press opens it (Ruling 3F-61).
// - Its tabs are Genre, Year and Rating, then Language in TMDB mode or Title
//   language in Anime mode. On a TV a tab is chosen once focus rests on it
//   150 ms, and OK or Down enters its list on the draft's row (IX-15, the
//   kit's); Up leaves the list for the tabs, and Down past a list's last row
//   reaches Clear and Done.
// - Each list marks the draft's value and starts at it: Genre is Any genre,
//   then the mode's genres (static skeleton rows while they load, one line
//   with a Retry row when they fail); Year is Any year, then the year and the
//   49 before it; Rating is Any rating, then 5+ to 9+ stars; Language is the
//   43, each its English name with its own as the caption, with no Any row;
//   Title language is English, Romaji and Native. Genres that land after
//   the open put the Genre list at the draft's row in the frame they land
//   in, unless the list has moved, is held or holds focus; a pick never
//   moves a list. The skeletons' bars and the failed line start where the
//   rows' labels do, at the kit's row inset (NfMenuRow.insetOf).
// - A pick changes the draft alone. Done, Back, Esc and the scrim each close
//   it and apply the draft once, through Explore's controller; a draft equal
//   to what is applied asks nothing. Clear empties the draft's genre, year
//   and rating, never a language.
// - On a TV focus comes back to Filters, `explore-filters`, at the close;
//   after a touch it goes nowhere.
// - Hindi, Kannada, right to left (Arabic; 1E Ruling 30) and Reduce Motion.
// - The goldens (Ruling 3F-29): the overlay on its Genre tab on a phone, a
//   tablet and a TV, each drawn both ways, captured at the MaterialApp, as
//   Home's picker is. They skip off Linux (skipGoldens); the case on right to
//   left runs their setup on every host.
//
// The overlay is opened from Explore's header, pumped as the screen stacks it
// with its chip row (pumpAppScreen), over the fixed feed (FixedExploreFeed),
// whose calls a case reads. The genres are fixed: exploreGenresProvider gives
// made-up TMDB genres, or a load or a failure a case holds, and AniList's 18
// (the provider itself is explore_genres_test.dart's). On a TV no arrow
// reaches Filters yet (Task 3F-14's), so a case puts focus on it by request
// before OK opens the overlay.
//
// Every genre is made up.
import 'dart:async' show Completer, FutureOr, unawaited;
import 'dart:math' as math;

import 'package:clock/clock.dart' show Clock, withClock;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        FocusStop,
        NfButton,
        NfDialogSurface,
        NfMenuRow,
        NfSheetSurface,
        NfSkeleton,
        NfTab,
        NfTabs,
        NfTabsStyle,
        NfTvPanelSurface;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        skipGoldens;
import 'package:skystream/common/metadata/explore_feed.dart'
    show ExploreFeedLive, ExploreFeedState, exploreFeedProvider;
import 'package:skystream/common/metadata/explore_genres.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/features/explore/presentation/explore_filters.dart';
import 'package:skystream/features/explore/presentation/explore_header.dart';
import 'package:skystream/features/explore/presentation/explore_header_layout.dart'
    show exploreFiltersStop;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import '../../support/drawn_order.dart';
import 'support/explore_fakes.dart';
import 'support/explore_header_stack.dart';

/// Made-up TMDB genres, by their ids, sorted by name as the provider gives
/// them.
const _genres = [
  ExploreGenre('28', 'Made-up action'),
  ExploreGenre('35', 'Made-up comedy'),
  ExploreGenre('80', 'Made-up crime'),
  ExploreGenre('18', 'Made-up drama'),
  ExploreGenre('10751', 'Made-up family'),
  ExploreGenre('9648', 'Made-up mystery'),
];

/// The drama, fourth of [_genres]: its row is the Genre list's fifth, after
/// Any genre.
const _drama = ExploreGenre('18', 'Made-up drama');

/// TMDB's filters, every one set: the drama, 2024 and 7 stars.
const _all = ExploreFilters(genre: _drama, year: 2024, rating: 7);

/// Anime's filters, every one set: AniList's Action, 2024 and 7 stars.
const _animeAll = ExploreFilters(
  genre: ExploreGenre('Action', 'Action'),
  year: 2024,
  rating: 7,
);

/// Where Kannada is among the languages: the row its draft marks.
final int _kannada = kExploreLanguages.indexWhere(
  (language) => language.code == 'kn-IN',
);

/// A failure of the genres' load, as TMDB's offline is one: an exception,
/// which Riverpod would run again by itself unless told not to.
final class _MadeUpFailure implements Exception {
  const _MadeUpFailure();
}

/// The genres a case's overlay gets: [tmdb]'s in TMDB mode, AniList's fixed 18
/// in Anime mode, and none in Stremio mode, as exploreGenresProvider gives
/// them.
Override _genresOf(FutureOr<List<ExploreGenre>> Function() tmdb) =>
    exploreGenresProvider.overrideWith(
      (ref, mode) => switch (mode) {
        ExploreMode.tmdb => tmdb(),
        ExploreMode.anime => kExploreAniListGenres,
        ExploreMode.stremio => const <ExploreGenre>[],
      },
    );

/// Pumps the header and the chip row over [state] (TMDB mode in en-US with no
/// filter unless given) on [preset], a TV's facts on a TV, in [locale], with
/// [genres] ([_genres] at once unless given), and returns the fixed feed, no
/// call noted yet.
Future<FixedExploreFeed> _pump(
  WidgetTester tester, {
  ExploreFeedState? state,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  double textScale = 1,
  bool reduceMotion = false,
  Override? genres,
}) async {
  await pumpAppScreen(
    tester,
    const ExploreHeaderStack(),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    around: (navigator) => Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: navigator,
      ),
    ),
    overrides: [
      ...exploreScreenOverrides(
        state: state,
        facts: preset.isTv ? exploreTvMidFacts : explorePhoneFacts,
        locale: locale ?? const Locale('en'),
      ),
      genres ?? _genresOf(() => _genres),
    ],
  );
  final feed = ProviderScope.containerOf(
    tester.element(find.byType(ExploreHeaderStack)),
  ).read(exploreFeedProvider.notifier) as FixedExploreFeed;
  return feed..calls.clear();
}

/// TMDB mode with [filters] in [language].
ExploreFeedLive _tmdb({
  ExploreFilters filters = const ExploreFilters(),
  String language = kExploreDefaultLanguage,
}) => exploreLive(
  language: language,
  tmdb: exploreModeFeed(ExploreMode.tmdb, filters: filters),
);

/// Anime mode with [filters], its titles in [titleLanguage].
ExploreFeedLive _anime({
  ExploreFilters filters = const ExploreFilters(),
  AniListTitleLanguage titleLanguage = AniListTitleLanguage.english,
}) => exploreLive(
  mode: ExploreMode.anime,
  titleLanguage: titleLanguage,
  anime: exploreModeFeed(ExploreMode.anime, filters: filters, generation: 2),
);

/// Puts focus on the header's stop [stop] by request.
Future<void> _focus(WidgetTester tester, String stop) async {
  final at = tester.element(findStop(stop));
  expect(
    FocusEngine.of(at).focusStop(FocusMemory.routeKeyOf(at), stop),
    isTrue,
    reason: stop,
  );
  await tester.pump();
}

/// Puts focus on Filters on a TV as a person does: on Search, by request, as no
/// screen gives first focus here, then the end direction (Ruling 3F-62).
Future<void> _toFilters(WidgetTester tester) async {
  await _focus(tester, 'explore-search');
  final header = tester.element(find.byType(ExploreHeader));
  await press(
    tester,
    Directionality.of(header) == TextDirection.rtl ? 'L' : 'R',
  );
  expectFocus(exploreFiltersStop);
}

/// Opens the overlay as a person does, and lets it settle: a tap on Filters
/// off a TV, and on a TV OK on Filters, focus put there first.
Future<void> _open(WidgetTester tester, {bool tv = false}) async {
  if (tv) {
    await _toFilters(tester);
    await press(tester, 'O');
  } else {
    await tester.tap(_filters);
  }
  await tester.pumpAndSettle();
}

/// The overlay's surface on [preset].
Type _surfaceOf(FormFactorPreset preset) => switch (preset) {
  FormFactorPreset.tv => NfTvPanelSurface,
  FormFactorPreset.phonePortrait => NfSheetSurface,
  _ => NfDialogSurface,
};

/// Filters, by its stop.
final Finder _filters = exploreControlAt(exploreFiltersStop);

/// The overlay's content.
final Finder _form = find.byType(ExploreFiltersForm);

/// The overlay's tabs.
final Finder _tabs = find.descendant(of: _form, matching: find.byType(NfTabs));

/// The shown list: it scrolls down, and the tabs over it to the side.
final Finder _list = find.descendant(
  of: _form,
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable &&
        axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
    description: 'the shown list',
  ),
);

/// The overlay's button whose stop is [stop].
Finder _button(String stop) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == stop,
  description: 'the button "$stop"',
);

/// Clear and Done.
final Finder _clear = _button('explore-filters.clear');
final Finder _done = _button('explore-filters.done');

/// The overlay's row whose stop is [stop].
Finder _row(String stop) => find.byWidgetPredicate(
  (widget) => widget is NfMenuRow && widget.stopId == stop,
  description: 'the row "$stop"',
);

/// The overlay's row whose stop is [stop], as built.
NfMenuRow _rowOf(WidgetTester tester, String stop) =>
    tester.widget<NfMenuRow>(_row(stop));

/// The tab the overlay shows.
String _shownTab(WidgetTester tester) => tester.widget<NfTabs>(_tabs).selected;

/// Shows the tab [tab], by a tap.
Future<void> _tab(WidgetTester tester, String tab) async {
  await tester.tap(findStop('explore-filters-tabs.$tab'));
  await tester.pumpAndSettle();
}

/// The shown list's scroll position.
ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(_list).position;

/// Every row of the shown list, by its index, as the list builds them while
/// it is scrolled from its top to its end; then it is put back where it was.
Future<List<NfMenuRow>> _rowsOf(WidgetTester tester) async {
  final position = _position(tester);
  final was = position.pixels;
  final rows = <int, NfMenuRow>{};
  position.jumpTo(0);
  await tester.pump();
  while (true) {
    for (final row in tester.widgetList<NfMenuRow>(
      find.descendant(
        of: _form,
        matching: find.byType(NfMenuRow),
        skipOffstage: false,
      ),
    )) {
      final index = int.tryParse(row.stopId!.split('.').last);
      if (index != null) rows[index] = row;
    }
    if (position.pixels >= position.maxScrollExtent) break;
    position.jumpTo(
      math.min(
        position.pixels + position.viewportDimension,
        position.maxScrollExtent,
      ),
    );
    await tester.pump();
  }
  position.jumpTo(was);
  await tester.pump();
  expect(rows.keys.toList()..sort(), [
    for (var index = 0; index < rows.length; index++) index,
  ], reason: 'the rows are numbered from 0, with no gap');
  return [for (var index = 0; index < rows.length; index++) rows[index]!];
}

/// The indices of [rows] that are selected; every other row says it is not.
List<int> _selected(List<NfMenuRow> rows) {
  for (final row in rows) {
    expect(row.selected, isNotNull, reason: '${row.label} is a choice');
  }
  return [
    for (final (index, row) in rows.indexed)
      if (row.selected!) index,
  ];
}

/// The ids of the focus stops in the overlay's list, in the tree's order.
List<String> _listStops(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(of: _list, matching: find.byType(FocusStop)),
  ))
    stop.id,
];

/// The overlay as its goldens draw it (Ruling 3F-29): TMDB mode with every
/// filter set and Kannada as the language, open on its Genre tab with the
/// genres landed, on [preset] in [locale]; on a TV opened by OK on Filters, so
/// its Genre tab has focus.
Future<void> _drawn(
  WidgetTester tester,
  FormFactorPreset preset, {
  Locale? locale,
}) async {
  await _pump(
    tester,
    state: _tmdb(filters: _all, language: 'kn-IN'),
    preset: preset,
    locale: locale,
  );
  await _open(tester, tv: preset.isTv);
  expect(find.byType(_surfaceOf(preset)), findsOneWidget);
  expect(_shownTab(tester), 'genre');
  expect(_rowOf(tester, 'explore-filters.genre.4').selected, isTrue);
  if (preset.isTv) expectFocus('explore-filters-tabs.genre');
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('it opens as a sheet on a phone, a 560 dp dialog on a tablet '
      'and a desktop, and a 360 dp side panel on a TV, with no blur', (
    tester,
  ) async {
    for (final (preset, width) in <(FormFactorPreset, double)>[
      (FormFactorPreset.phonePortrait, 390),
      (FormFactorPreset.tabletPortrait, 560),
      (FormFactorPreset.desktop, 560),
      (FormFactorPreset.tv, 360),
    ]) {
      await _pump(tester, preset: preset);
      await _open(tester, tv: preset.isTv);
      final reason = preset.name;
      final overlay = find.byType(_surfaceOf(preset));
      expect(overlay, findsOneWidget, reason: reason);
      expect(tester.getSize(overlay).width, width, reason: reason);
      // Titled Filters, its content the form: the tabs, the list, Clear and
      // Done.
      expect(
        find.descendant(of: overlay, matching: find.text('Filters')),
        findsOneWidget,
        reason: reason,
      );
      expect(
        find.descendant(of: overlay, matching: _form),
        findsOneWidget,
        reason: reason,
      );
      for (final stop in [
        'explore-filters-tabs.genre',
        'explore-filters.genre.0',
        'explore-filters.clear',
        'explore-filters.done',
      ]) {
        expect(
          find.descendant(of: overlay, matching: findStop(stop)),
          findsOneWidget,
          reason: '$reason: $stop',
        );
      }
      // No blur, behind it or on it.
      expect(find.byType(BackdropFilter), findsNothing, reason: reason);
      expect(find.byType(ImageFiltered), findsNothing, reason: reason);
      expect(tester.takeException(), isNull, reason: reason);
    }
  });

  testWidgets('pressing Filters opens the overlay (Ruling 3F-61)', (
    tester,
  ) async {
    // A phone's tap.
    await _pump(tester);
    expect(find.byType(NfSheetSurface), findsNothing);
    await tester.tap(_filters);
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsOneWidget);
    expect(_form, findsOneWidget);
    // A TV's OK on Filters.
    await _pump(tester, preset: FormFactorPreset.tv);
    await _toFilters(tester);
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    expect(_form, findsOneWidget);
    // A desktop's Enter on Filters.
    await _pump(tester, preset: FormFactorPreset.desktop);
    await _focus(tester, exploreFiltersStop);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsOneWidget);
    expect(_form, findsOneWidget);
  });

  testWidgets('its tabs are Genre, Year and Rating, then Language in TMDB '
      'mode or Title language in Anime mode', (tester) async {
    await _pump(tester);
    await _open(tester);
    var tabs = tester.widget<NfTabs>(_tabs);
    expect(tabs.id, 'explore-filters-tabs');
    expect(tabs.style, NfTabsStyle.tabs);
    expect(tabs.onEnter, isNotNull);
    expect(
      [for (final tab in tabs.tabs) tab.id],
      ['genre', 'year', 'rating', 'language'],
    );
    expect(
      [for (final tab in tabs.tabs) tab.label],
      ['Genre', 'Year', 'Rating', 'Language'],
    );
    // It opens on Genre; each tab shows its own list.
    expect(tabs.selected, 'genre');
    expect(_rowOf(tester, 'explore-filters.genre.0').label, 'Any genre');
    for (final (tab, first) in [
      ('year', 'Any year'),
      ('rating', 'Any rating'),
      ('language', 'English'),
      ('genre', 'Any genre'),
    ]) {
      await _tab(tester, tab);
      expect(_shownTab(tester), tab);
      expect(_rowOf(tester, 'explore-filters.$tab.0').label, first);
      expect(
        find.descendant(of: _form, matching: find.byType(NfMenuRow)),
        findsWidgets,
      );
    }

    // Anime mode: Title language, whose rows are English, Romaji and
    // Native; its Genre list is Any genre, then AniList's 18.
    await _pump(tester, state: _anime());
    await _open(tester);
    tabs = tester.widget<NfTabs>(_tabs);
    expect(
      [for (final tab in tabs.tabs) tab.id],
      ['genre', 'year', 'rating', 'language'],
    );
    expect(
      [for (final tab in tabs.tabs) tab.label],
      ['Genre', 'Year', 'Rating', 'Title language'],
    );
    expect(
      [for (final row in await _rowsOf(tester)) row.label],
      ['Any genre', for (final genre in kExploreAniListGenres) genre.name],
    );
    await _tab(tester, 'language');
    expect(
      [for (final row in await _rowsOf(tester)) row.label],
      ['English', 'Romaji', 'Native'],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a TV a tab is chosen after focus rests 150 ms, and OK or '
      'Down enters its list (IX-15)', (tester) async {
    await _pump(
      tester,
      state: _tmdb(filters: const ExploreFilters(rating: 7)),
      preset: FormFactorPreset.tv,
    );
    await _open(tester, tv: true);
    // The panel opens on its selected tab.
    expectFocus('explore-filters-tabs.genre');
    expect(_shownTab(tester), 'genre');

    // Right: Year has focus at once, and is chosen once focus has rested on
    // it 150 ms, not before.
    await press(tester, 'R');
    expectFocus('explore-filters-tabs.year');
    expect(_shownTab(tester), 'genre', reason: '50 ms on, Year is not chosen');
    expect(_row('explore-filters.genre.0'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_shownTab(tester), 'genre', reason: '110 ms on, nor yet');
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(_shownTab(tester), 'year');
    expect(_rowOf(tester, 'explore-filters.year.0').label, 'Any year');

    // Focus that moves on within 150 ms chooses nothing: Rating is passed.
    await press(tester, 'R R');
    expectFocus('explore-filters-tabs.language');
    expect(_shownTab(tester), 'year');

    // Down on Language, within its 150 ms: chosen, and its list entered on
    // the draft's row, English.
    await press(tester, 'D');
    await tester.pump();
    expect(_shownTab(tester), 'language');
    expectFocus('explore-filters.language.0');
    expect(_rowOf(tester, 'explore-filters.language.0').selected, isTrue);

    // Up from the list's first row leaves it for the tabs, on the shown one;
    // OK on the shown tab enters its list again.
    await press(tester, 'U');
    expectFocus('explore-filters-tabs.language');
    await press(tester, 'O');
    await tester.pump();
    expectFocus('explore-filters.language.0');
    await press(tester, 'U');
    expectFocus('explore-filters-tabs.language');

    // Left to Rating, which rests and is chosen; OK enters its list on the
    // draft's row, 7+ stars.
    await press(tester, 'L');
    expectFocus('explore-filters-tabs.rating');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(_shownTab(tester), 'rating');
    await press(tester, 'O');
    await tester.pump();
    expectFocus('explore-filters.rating.3');
    expect(_rowOf(tester, 'explore-filters.rating.3').label, '7+ stars');

    // Down past the list's last row reaches Clear and Done.
    await press(tester, 'D D');
    expectFocus('explore-filters.rating.5');
    await press(tester, 'D');
    expect(
      focusedStopId(),
      anyOf('explore-filters.clear', 'explore-filters.done'),
    );
    await press(tester, 'R');
    expectFocus('explore-filters.done');
    await press(tester, 'L');
    expectFocus('explore-filters.clear');
    expect(tester.takeException(), isNull);
  });

  testWidgets("each list marks the draft's value: Year is Any year, then the "
      'year and the 49 before it; Rating is Any rating, then 5+ to 9+ stars; '
      'Language the 43 with their own names', (tester) async {
    // A year the clock gives the overlay, so that the years are known.
    await withClock(Clock.fixed(DateTime(2031, 3, 14)), () async {
      await _pump(
        tester,
        state: _tmdb(
          filters: const ExploreFilters(genre: _drama, year: 2010, rating: 7),
          language: 'kn-IN',
        ),
      );
      await _open(tester);

      // Genre: Any genre, then the genres, the draft's marked by its id.
      var rows = await _rowsOf(tester);
      expect(
        [for (final row in rows) row.label],
        ['Any genre', for (final genre in _genres) genre.name],
      );
      expect(_selected(rows), [4]);

      // Year: Any year, then 2031 and the 49 before it, down to 1982; the
      // draft's, 2010, marked, and at the list's top as it opens.
      await _tab(tester, 'year');
      final top = tester.getTopLeft(_list);
      expect(tester.getTopLeft(_row('explore-filters.year.22')).dy, top.dy);
      rows = await _rowsOf(tester);
      expect(
        [for (final row in rows) row.label],
        ['Any year', for (var year = 2031; year > 1981; year--) '$year'],
      );
      expect(_selected(rows), [22]);

      // Rating: Any rating, then 5+ to 9+ stars; the draft's, 7, marked.
      await _tab(tester, 'rating');
      rows = await _rowsOf(tester);
      expect(
        [for (final row in rows) row.label],
        [
          'Any rating',
          '5+ stars',
          '6+ stars',
          '7+ stars',
          '8+ stars',
          '9+ stars',
        ],
      );
      expect(_selected(rows), [3]);

      // Language: the 43, each its English name over its own, with no Any
      // row; the draft's, Kannada, marked, and at the list's top.
      await _tab(tester, 'language');
      expect(
        tester.getTopLeft(_row('explore-filters.language.$_kannada')).dy,
        top.dy,
      );
      rows = await _rowsOf(tester);
      expect(
        [for (final row in rows) row.label],
        [for (final language in kExploreLanguages) language.name],
      );
      expect(
        [for (final row in rows) row.caption],
        [for (final language in kExploreLanguages) language.nativeName],
      );
      expect(rows, hasLength(43));
      expect(_selected(rows), [_kannada]);

      // With nothing set, each list marks its Any row, and the Language
      // English.
      await _pump(tester);
      await _open(tester);
      for (final tab in ['genre', 'year', 'rating', 'language']) {
        await _tab(tester, tab);
        expect(_selected(await _rowsOf(tester)), [0], reason: tab);
      }
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets("Genre's list is static skeleton rows while the genres load, "
      'and one line with a Retry row when they fail', (tester) async {
    final semantics = tester.ensureSemantics();
    // While they load: Any genre, then skeleton rows that draw nothing at
    // rest, take no focus and are heard once, as loading.
    final load = Completer<List<ExploreGenre>>();
    await _pump(tester, genres: _genresOf(() => load.future));
    await _open(tester);
    expect(_rowOf(tester, 'explore-filters.genre.0').label, 'Any genre');
    expect(
      find.descendant(of: _form, matching: find.byType(NfMenuRow)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _form, matching: find.byType(NfSkeleton)),
      findsWidgets,
    );
    // The bars start where the rows' labels do, at the kit's row inset
    // (NfMenuRow.insetOf).
    final labelStart = tester
        .getTopLeft(
          find.descendant(
            of: _row('explore-filters.genre.0'),
            matching: find.text('Any genre'),
          ),
        )
        .dx;
    expect(
      tester
          .getTopLeft(
            find.descendant(of: _form, matching: find.byType(NfSkeleton)).first,
          )
          .dx,
      labelStart,
    );
    expect(tester.binding.transientCallbackCount, 0, reason: 'static');
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'static');
    expect(_listStops(tester), ['explore-filters.genre.0']);
    expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
    // Any genre can be picked meanwhile.
    expect(_rowOf(tester, 'explore-filters.genre.0').onPressed, isNotNull);

    // They land: the genres take the skeletons' place.
    load.complete(_genres);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: _form, matching: find.byType(NfSkeleton)),
      findsNothing,
    );
    expect(
      [for (final row in await _rowsOf(tester)) row.label],
      ['Any genre', for (final genre in _genres) genre.name],
    );

    // They fail: Any genre, then one line, heard, and a Retry row, which is
    // an action, not a choice.
    var asked = 0;
    final feed = await _pump(
      tester,
      genres: _genresOf(() {
        asked++;
        if (asked == 1) throw const _MadeUpFailure();
        return _genres;
      }),
    );
    await _open(tester);
    expect(asked, 1);
    expect(
      find.descendant(of: _form, matching: find.byType(NfSkeleton)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: _form,
        matching: find.text("Couldn't load this list"),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel("Couldn't load this list"), findsOneWidget);
    // The line starts where the rows' labels do, as the bars do.
    expect(
      tester.getTopLeft(find.text("Couldn't load this list")).dx,
      tester
          .getTopLeft(
            find.descendant(
              of: _row('explore-filters.genre.0'),
              matching: find.text('Any genre'),
            ),
          )
          .dx,
    );
    final retry = _rowOf(tester, 'explore-filters.genre.retry');
    expect(retry.label, 'Retry');
    expect(retry.selected, isNull);
    expect(_listStops(tester), [
      'explore-filters.genre.0',
      'explore-filters.genre.retry',
    ]);
    // Riverpod doesn't ask again by itself.
    await tester.pump(const Duration(seconds: 2));
    expect(asked, 1);
    // Retry asks again, and the genres land; it asks nothing of the feed.
    await tester.tap(_row('explore-filters.genre.retry'));
    await tester.pumpAndSettle();
    expect(asked, 2);
    expect(find.text("Couldn't load this list"), findsNothing);
    expect(_rowOf(tester, 'explore-filters.genre.1').label, 'Made-up action');
    expect(feed.calls, isEmpty);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets("genres that land after the open put the Genre list at the "
      "draft's genre in the frame they land in, unless the list has moved, is "
      'held or holds focus; a pick never moves it', (tester) async {
    // Thirty made-up genres, the draft's the twentieth: its row, after Any
    // genre, is far past the rows a list shows from its top.
    final many = [
      for (var index = 0; index < 30; index++)
        ExploreGenre('${1000 + index}', 'Made-up genre ${10 + index}'),
    ];
    const row = 'explore-filters.genre.20';
    final state = _tmdb(filters: ExploreFilters(genre: many[19]));
    late Completer<List<ExploreGenre>> load;

    // Opens the overlay on [preset] while the genres load, and returns a
    // row's extent: the list starts at its top, the draft's row not there.
    Future<double> openLoading(FormFactorPreset preset) async {
      load = Completer<List<ExploreGenre>>();
      await _pump(
        tester,
        state: state,
        preset: preset,
        genres: _genresOf(() => load.future),
      );
      await _open(tester, tv: preset.isTv);
      expect(_position(tester).pixels, 0, reason: 'from its top');
      return tester.getSize(_row('explore-filters.genre.0')).height;
    }

    // On a phone the list waits at its top, then is at the draft's row, at
    // its top, in the very frame they land in, as it would have started at
    // it: no frame shows its top first (Ruling 3F-67).
    var extent = await openLoading(FormFactorPreset.phonePortrait);
    load.complete(many);
    await tester.idle();
    await tester.pump();
    var position = _position(tester);
    expect(20 * extent, lessThanOrEqualTo(position.maxScrollExtent));
    expect(position.pixels, 20 * extent);
    expect(_row(row), findsOneWidget, reason: 'laid out in that frame');
    expect(tester.getTopLeft(_row(row)).dy, tester.getTopLeft(_list).dy);
    expect(_rowOf(tester, row).selected, isTrue);
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, 20 * extent);

    // A pick never moves it: back at its top, a row picked there leaves the
    // list where it is.
    _position(tester).jumpTo(0);
    await tester.pump();
    await tester.tap(_row('explore-filters.genre.3'));
    await tester.pumpAndSettle();
    expect(_rowOf(tester, 'explore-filters.genre.3').selected, isTrue);
    expect(_position(tester).pixels, 0);

    // Closed by a touch, on Done, focus goes nowhere, and never to Filters,
    // which it goes back to only while it shows.
    await tester.tap(_done);
    await tester.pumpAndSettle();
    expect(_form, findsNothing);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(focusedStopId(), isNot(exploreFiltersStop));

    // Held by a hand at its top as they land, pulled down against it, it
    // stays there: the hand has it. A phone on its side's short sheet lets
    // its list be held while they load; a phone upright's fits its sheet.
    await openLoading(FormFactorPreset.phoneLandscape);
    expect(
      _position(tester).maxScrollExtent,
      greaterThan(0),
      reason: 'it scrolls',
    );
    final hand = await tester.startGesture(tester.getCenter(_list));
    await hand.moveBy(const Offset(0, 40));
    await tester.pump();
    await hand.moveBy(const Offset(0, 20));
    await tester.pump();
    position = _position(tester);
    expect(position.pixels, 0, reason: 'pulled against its top');
    expect(position.isScrollingNotifier.value, isTrue, reason: 'held');
    load.complete(many);
    await tester.idle();
    await tester.pump();
    expect(_position(tester).pixels, 0);
    await hand.up();
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, 0);

    // Moved by a hand while they load, as a phone on its side lets its short
    // sheet's list be, it stays where it was put.
    await openLoading(FormFactorPreset.phoneLandscape);
    position = _position(tester);
    expect(position.maxScrollExtent, greaterThan(0), reason: 'it scrolls');
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    final moved = position.pixels;
    load.complete(many);
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, moved);

    // On a TV, entered while they load, on Any genre: the list keeps its top
    // when they land, and focus its row.
    await openLoading(FormFactorPreset.tv);
    expectFocus('explore-filters-tabs.genre');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('explore-filters.genre.0');
    load.complete(many);
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, 0);
    expectFocus('explore-filters.genre.0');

    // Focus on the tabs, the list goes to the draft's row, and Down enters
    // it there.
    extent = await openLoading(FormFactorPreset.tv);
    load.complete(many);
    await tester.pumpAndSettle();
    position = _position(tester);
    expect(position.pixels, math.min(20 * extent, position.maxScrollExtent));
    expect(position.pixels, greaterThan(0));
    expectFocus('explore-filters-tabs.genre');
    await press(tester, 'D');
    await tester.pump();
    expectFocus(row);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pick changes the draft alone: nothing is asked while the '
      'overlay is open', (tester) async {
    final feed = await _pump(tester);
    await _open(tester);
    // A genre, a year, a rating and a language, each marked as it is picked.
    await tester.tap(_row('explore-filters.genre.4'));
    await tester.pump();
    expect(_rowOf(tester, 'explore-filters.genre.4').selected, isTrue);
    expect(_rowOf(tester, 'explore-filters.genre.0').selected, isFalse);
    await _tab(tester, 'year');
    await tester.tap(_row('explore-filters.year.3'));
    await tester.pump();
    expect(_rowOf(tester, 'explore-filters.year.3').selected, isTrue);
    final year = int.parse(_rowOf(tester, 'explore-filters.year.3').label);
    await _tab(tester, 'rating');
    await tester.tap(_row('explore-filters.rating.4'));
    await tester.pump();
    expect(_rowOf(tester, 'explore-filters.rating.4').selected, isTrue);
    await _tab(tester, 'language');
    await tester.tap(_row('explore-filters.language.2'));
    await tester.pump();
    expect(_rowOf(tester, 'explore-filters.language.2').selected, isTrue);
    expect(_rowOf(tester, 'explore-filters.language.0').selected, isFalse);
    // Back on Genre, the pick is still the draft's.
    await _tab(tester, 'genre');
    expect(_rowOf(tester, 'explore-filters.genre.4').selected, isTrue);
    // Nothing asked, and the overlay still open: a pick never closes it.
    expect(feed.calls, isEmpty);
    expect(find.byType(NfSheetSurface), findsOneWidget);

    await tester.tap(_done);
    await tester.pumpAndSettle();
    expect(feed.calls, [
      'applyFilters tmdb '
          '${ExploreFilters(genre: _drama, year: year, rating: 8)}',
      'setLanguage ar-AE',
    ]);

    // Anime mode: an AniList genre and the title language, asked at the
    // close alone.
    final anime = await _pump(tester, state: _anime());
    await _open(tester);
    await tester.tap(_row('explore-filters.genre.2'));
    await tester.pump();
    await _tab(tester, 'language');
    await tester.tap(_row('explore-filters.language.1'));
    await tester.pump();
    expect(_rowOf(tester, 'explore-filters.language.1').selected, isTrue);
    expect(anime.calls, isEmpty);
    await tester.tap(_done);
    await tester.pumpAndSettle();
    expect(anime.calls, [
      'applyFilters anime '
          '${const ExploreFilters(genre: ExploreGenre('Adventure', 'Adventure'))}',
      'setTitleLanguage romaji',
    ]);
  });

  testWidgets('Done, Back, Esc and the scrim each apply the draft once', (
    tester,
  ) async {
    final feed = await _pump(tester);
    final applied = 'applyFilters tmdb ${const ExploreFilters(rating: 6)}';
    for (final close in ['Done', 'Back', 'Esc', 'the scrim']) {
      await _open(tester);
      await _tab(tester, 'rating');
      await tester.tap(_row('explore-filters.rating.2'));
      await tester.pump();
      switch (close) {
        case 'Done':
          await tester.tap(_done);
        case 'Back':
          await tester.binding.handlePopRoute();
        case 'Esc':
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        case 'the scrim':
          await tester.tapAt(const Offset(195, 40));
      }
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsNothing, reason: close);
      expect(feed.calls, [applied], reason: close);
      feed.calls.clear();
    }

    // Done twice in one frame closes once, and applies once: the page under
    // the overlay stays.
    await _open(tester);
    await _tab(tester, 'rating');
    await tester.tap(_row('explore-filters.rating.2'));
    await tester.pump();
    final done = tester.widget<NfButton>(_done);
    done.onPressed!();
    done.onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(find.byType(ExploreHeader), findsOneWidget);
    expect(feed.calls, [applied]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a draft equal to what is applied asks nothing', (tester) async {
    final feed = await _pump(
      tester,
      state: _tmdb(filters: _all, language: 'kn-IN'),
    );
    // Opened and closed with no pick.
    await _open(tester);
    await tester.tap(_done);
    await tester.pumpAndSettle();
    expect(feed.calls, isEmpty);

    // Each pick taken back: the rating, the genre picked again, and the
    // language away and back.
    await _open(tester);
    await tester.tap(_row('explore-filters.genre.1'));
    await tester.pump();
    await tester.tap(_row('explore-filters.genre.4'));
    await tester.pump();
    await _tab(tester, 'rating');
    await tester.tap(_row('explore-filters.rating.5'));
    await tester.pump();
    await tester.tap(_row('explore-filters.rating.3'));
    await tester.pump();
    await _tab(tester, 'language');
    await tester.tap(_row('explore-filters.language.${_kannada + 1}'));
    await tester.pump();
    await tester.tap(_row('explore-filters.language.$_kannada'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(feed.calls, isEmpty);

    // Anime mode: the title language away and back.
    final anime = await _pump(
      tester,
      state: _anime(
        filters: _animeAll,
        titleLanguage: AniListTitleLanguage.native,
      ),
    );
    await _open(tester);
    await _tab(tester, 'language');
    await tester.tap(_row('explore-filters.language.0'));
    await tester.pump();
    await tester.tap(_row('explore-filters.language.2'));
    await tester.pump();
    await tester.tap(_done);
    await tester.pumpAndSettle();
    expect(anime.calls, isEmpty);
  });

  testWidgets("Clear empties the draft's genre, year and rating, never a "
      'language', (tester) async {
    final feed = await _pump(
      tester,
      state: _tmdb(filters: _all, language: 'kn-IN'),
    );
    await _open(tester);
    await tester.tap(_clear);
    await tester.pump();
    // Each list marks its Any row; the Language keeps Kannada. Clear is a
    // change to the draft: nothing is asked, and the overlay stays open.
    expect(_selected(await _rowsOf(tester)), [0]);
    await _tab(tester, 'year');
    expect(_selected(await _rowsOf(tester)), [0]);
    await _tab(tester, 'rating');
    expect(_selected(await _rowsOf(tester)), [0]);
    await _tab(tester, 'language');
    expect(_selected(await _rowsOf(tester)), [_kannada]);
    expect(feed.calls, isEmpty);
    expect(find.byType(NfSheetSurface), findsOneWidget);
    await tester.tap(_done);
    await tester.pumpAndSettle();
    expect(feed.calls, ['applyFilters tmdb ${const ExploreFilters()}']);

    // Anime mode: the title language stays.
    final anime = await _pump(
      tester,
      state: _anime(
        filters: _animeAll,
        titleLanguage: AniListTitleLanguage.romaji,
      ),
    );
    await _open(tester);
    await tester.tap(_clear);
    await tester.pump();
    await _tab(tester, 'language');
    expect(_selected(await _rowsOf(tester)), [1]);
    await tester.tap(_done);
    await tester.pumpAndSettle();
    expect(anime.calls, ['applyFilters anime ${const ExploreFilters()}']);
  });

  testWidgets('on a TV, focus comes back to explore-filters', (tester) async {
    final feed = await _pump(tester, preset: FormFactorPreset.tv);
    // Opened by OK on Filters, closed by Back.
    await _open(tester, tv: true);
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    expectFocus('explore-filters-tabs.genre');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus(exploreFiltersStop);
    expect(feed.calls, isEmpty);

    // Opened again, a genre picked, and closed by OK on Done: focus on
    // Filters, and there still once the feed gives the applied filters.
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('explore-filters-tabs.genre');
    await press(tester, 'D');
    await tester.pump();
    expectFocus('explore-filters.genre.0');
    await press(tester, 'D O');
    expect(_rowOf(tester, 'explore-filters.genre.1').selected, isTrue);
    await press(tester, 'D D D D D D');
    expect(
      focusedStopId(),
      anyOf('explore-filters.clear', 'explore-filters.done'),
    );
    if (focusedStopId() == 'explore-filters.clear') await press(tester, 'R');
    expectFocus('explore-filters.done');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus(exploreFiltersStop);
    const picked = ExploreFilters(genre: ExploreGenre('28', 'Made-up action'));
    expect(feed.calls, ['applyFilters tmdb $picked']);
    feed.emit(_tmdb(filters: picked));
    await tester.pump();
    await tester.pump();
    expect(exploreFiltersShow(tester).$1, 1);
    expectFocus(exploreFiltersStop);

    // Opened while focus rests elsewhere, as a call from the screen may:
    // the close still brings focus to Filters, not to where it was.
    await _focus(tester, 'explore-source');
    final header = tester.element(find.byType(ExploreHeader));
    unawaited(showExploreFilters(header, header as WidgetRef));
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus(exploreFiltersStop);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'on a page from right to left a rating keeps its figure before its word, '
    'as the word is read',
    (tester) async {
      await _pump(tester, state: _tmdb(), locale: const Locale('ar'));
      await _open(tester);
      await _tab(tester, 'rating');
      final line = lookupAppLocalizations(const Locale('ar'))
          .exploreRatingAtLeast(7);
      final (figure, word) = countParts(line);
      final rating = find.textContaining(line, findRichText: true).first;
      expect(
        fromTheRight(tester.renderObject<RenderParagraph>(rating), [
          figure,
          word,
        ]),
        figureAndWord((figure, word)),
      );
    },
  );

  testWidgets('its tabs are whole at every text size, and those past the edge '
      'come into sight as they are chosen', (tester) async {
    for (final (locale, textScale) in const [
      (Locale('en'), 2.0),
      (Locale('kn'), 2.0),
      (Locale('en'), 1.3),
      (Locale('hi'), 1.0),
      (Locale('kn'), 1.0),
    ]) {
      await _pump(tester, state: _tmdb(), locale: locale, textScale: textScale);
      await _open(tester);
      final sheet = tester.getRect(find.byType(NfSheetSurface));
      for (final NfTab(:id, :label) in tester.widget<NfTabs>(_tabs).tabs) {
        final text = find.descendant(of: _tabs, matching: find.text(label));
        final drawn = tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)),
        );
        expect(drawn.didExceedMaxLines, isFalse, reason: label);
        await _tab(tester, id);
        await tester.pumpAndSettle();
        final box = tester.getRect(text);
        expect(box.left, greaterThanOrEqualTo(sheet.left), reason: label);
        expect(box.right, lessThanOrEqualTo(sheet.right), reason: label);
      }
      await tester.tap(_done);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('in hi and kn, right to left, and under Reduce Motion', (
    tester,
  ) async {
    // Hindi and Kannada: the title, the tabs, the rows and the buttons in
    // the app's language; a language keeps its English name, its own under
    // it.
    for (final locale in const [Locale('hi'), Locale('kn')]) {
      final l10n = lookupAppLocalizations(locale);
      final reason = locale.languageCode;
      await _pump(
        tester,
        state: _tmdb(filters: _all),
        locale: locale,
      );
      await _open(tester);
      final sheet = find.byType(NfSheetSurface);
      expect(
        find.descendant(of: sheet, matching: find.text(l10n.exploreFilters)),
        findsOneWidget,
        reason: reason,
      );
      expect(
        [for (final tab in tester.widget<NfTabs>(_tabs).tabs) tab.label],
        [
          l10n.exploreGenre,
          l10n.exploreYear,
          l10n.exploreRating,
          l10n.language,
        ],
        reason: reason,
      );
      expect(tester.widget<NfButton>(_clear).label, l10n.exploreClear);
      expect(tester.widget<NfButton>(_done).label, l10n.exploreDone);
      expect(
        _rowOf(tester, 'explore-filters.genre.0').label,
        l10n.exploreAnyGenre,
        reason: reason,
      );
      // The year list starts at the draft's 2024, past Any year.
      await _tab(tester, 'year');
      expect(
        (await _rowsOf(tester)).first.label,
        l10n.exploreAnyYear,
        reason: reason,
      );
      await _tab(tester, 'rating');
      expect(
        [for (final row in await _rowsOf(tester)) row.label],
        [
          l10n.exploreAnyRating,
          for (final rating in kExploreRatings)
            l10n.exploreRatingAtLeast(rating),
        ],
        reason: reason,
      );
      await _tab(tester, 'language');
      expect(_rowOf(tester, 'explore-filters.language.0').label, 'English');
      expect(_rowOf(tester, 'explore-filters.language.0').caption, 'English');
      expect(tester.takeException(), isNull, reason: reason);

      // Anime mode's Title language.
      await _pump(tester, state: _anime(), locale: locale);
      await _open(tester);
      expect(
        tester.widget<NfTabs>(_tabs).tabs.last.label,
        l10n.exploreTitleLanguage,
        reason: reason,
      );
      await _tab(tester, 'language');
      expect(
        [for (final row in await _rowsOf(tester)) row.label],
        [l10n.english, l10n.exploreTitleRomaji, l10n.exploreTitleNative],
        reason: reason,
      );
      expect(tester.takeException(), isNull, reason: reason);
    }

    // Right to left, as the goldens draw it on each device: a phone's rows
    // keep their labels 16 dp from the right edge, the tabs run from the
    // right, Clear and Done sit at the left, and a TV's panel is at the left
    // edge.
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.tv,
    ]) {
      await _drawn(tester, preset, locale: const Locale('ar'));
      final reason = preset.name;
      expect(
        tester.getCenter(findStop('explore-filters-tabs.genre')).dx,
        greaterThan(tester.getCenter(findStop('explore-filters-tabs.year')).dx),
        reason: reason,
      );
      if (preset == FormFactorPreset.tv) {
        expect(tester.getRect(find.byType(NfTvPanelSurface)).left, 0);
      } else {
        final surface = tester.getRect(find.byType(_surfaceOf(preset)));
        final clear = tester.getRect(_clear);
        final done = tester.getRect(_done);
        expect(clear.center.dx, greaterThan(done.center.dx), reason: reason);
        expect(
          done.left - surface.left,
          lessThan(surface.right - clear.right),
          reason: '$reason: the buttons sit at the end, the left',
        );
      }
      if (preset == FormFactorPreset.phonePortrait) {
        final row = tester.getRect(_row('explore-filters.genre.4'));
        final label = tester.getRect(
          find.descendant(
            of: _row('explore-filters.genre.4'),
            matching: find.text('Made-up drama'),
          ),
        );
        expect(row.right - label.right, 16);
      }
    }
    // Left to right, a TV's panel is at the right edge.
    await _drawn(tester, FormFactorPreset.tv);
    expect(tester.getRect(find.byType(NfTvPanelSurface)).right, 960);

    // Under Reduce Motion it opens at once: the surface stands where it ends
    // from its first frame; without it, it moves in.
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final reduceMotion in [true, false]) {
        await _pump(tester, preset: preset, reduceMotion: reduceMotion);
        if (preset.isTv) {
          await _toFilters(tester);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        } else {
          await tester.tap(_filters);
        }
        await tester.pump();
        final surface = find.byType(_surfaceOf(preset));
        final first = tester.getRect(surface);
        await tester.pumpAndSettle();
        final reason = '${preset.name}, Reduce Motion $reduceMotion';
        if (reduceMotion) {
          expect(tester.getRect(surface), first, reason: reason);
        } else {
          expect(tester.getRect(surface), isNot(first), reason: reason);
        }
        expect(tester.takeException(), isNull, reason: reason);
      }
    }
  });

  for (final (title, preset, name) in const [
    ('golden: the filters on a phone', FormFactorPreset.phonePortrait, 'phone'),
    (
      'golden: the filters on a tablet',
      FormFactorPreset.tabletPortrait,
      'tablet',
    ),
    ('golden: the filters on a TV', FormFactorPreset.tv, 'tv'),
  ]) {
    // Both ways in one case: left to right, then right to left (Arabic).
    testWidgets(title, (tester) async {
      for (final (dir, locale) in const [
        ('ltr', null),
        ('rtl', Locale('ar')),
      ]) {
        await _drawn(tester, preset, locale: locale);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/explore_filters_${name}_$dir.png'),
        );
      }
    }, skip: skipGoldens);
  }
}
