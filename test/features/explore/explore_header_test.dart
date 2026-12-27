// Plan 3F (Task 3F-9; Rulings 3F-10, 3F-15, 3F-19 and 3F-20; R3-41, R3-46,
// SRCH-16 to SRCH-20) and plan 3S (Task 3S-6; decisions 10 to 13): Explore's
// header and its chips.
//
// - The header, ExploreHeader, and in a window with the shell's pill at its top
//   the page's own pill, ExplorePillBand: the source, Search and Filters, where
//   ExploreHeaderLayout puts them for the window. The source names what Explore
//   shows, Movies & Shows or Anime, and opens its picker, whose own suite is
//   explore_source_picker_test; Search opens the Search tab; Filters opens the
//   filters, with the count of those that are set, heard as its active filters.
//   While TMDB needs a key there is the source alone. No state changes where the
//   header ends, and no window or text size makes its controls overlap. On a
//   tablet and a desktop they stand at the end of the shell's pill's line, where
//   Home has Refresh and its provider (the owner, 26 December 2026), or on the
//   line under it where they have no room there.
// - The chips, ExploreChipRow, there only while a chip is: the genre, year,
//   rating and Language chips, each with its × (`explore-chips.<kind>`), the
//   Title Lang chip, text with no stop, then Clear while a filter is set,
//   which leaves both languages. One line of one height, which scrolls
//   sideways: its own under the header's, but on a phone held sideways the
//   header's beside Search, and none on a TV (decision 12). On a tablet and a
//   desktop it is there while a filter is set alone. A chip's × removes its
//   filter, and moves focus to the next chip, else the one before, else Filters.
//   No row while TMDB needs a key (Ruling 3F-64). Under Reduce Motion focus
//   scrolls the row in one frame.
// - Focus: the header is the group `explore-header`, entered on Search, and the
//   chips the group `explore-chips` (Ruling 3F-19; decision 13).
// - Hindi, Kannada, and right to left, which is Arabic (1E Ruling 30).
//
// Both are pumped as the screen stacks them (pumpAppScreen), inside the room the
// shell's chrome takes (ShellInsets), each watching its own parts of the view
// Explore's controller shows over the fixed feed (FixedExploreFeed), whose calls
// a case reads, and whose next state a case gives with `emit`. The page over
// them, their colour as it scrolls, and the goldens are explore_screen_test's.
//
// Every title, genre and id is made up.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusStop,
        NfCountBadge,
        NfPagePill,
        NfIcons,
        NfInputChip,
        NfPickerPill,
        NfPickerTitle,
        RevealPolicy,
        kRepeatWindow;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_feed.dart'
    show
        ExploreFeedLive,
        ExploreFeedState,
        ExploreKeyState,
        ExploreRowFailed,
        exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/landscape_pill.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExploreFailed, exploreViewStateOf;
import 'package:skystream/features/explore/presentation/explore_chip_row.dart';
import 'package:skystream/features/explore/presentation/explore_filters.dart'
    show ExploreFiltersForm;
import 'package:skystream/features/explore/presentation/explore_header_layout.dart';
import 'package:skystream/features/home/presentation/home_header_layout.dart'
    show HomeHeaderLayout;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/explore_fakes.dart';
import 'support/explore_header_stack.dart';

final _l10n = AppLocalizationsEn();

/// Made-up genres: TMDB's by its id, AniList's by its name.
const _drama = ExploreGenre('18', 'Made-up drama');
const _action = ExploreGenre('Made-up action', 'Made-up action');

/// Every filter set: the genre, 2024 and 7 stars.
const _all = ExploreFilters(genre: _drama, year: 2024, rating: 7);

/// A genre whose name alone is wider than a phone, or a desktop's line.
const _long = ExploreGenre(
  '878',
  'Made-up science fiction, fantasy, adventure and mystery, of the far '
      'future and the long past, in a genre name far longer than any page, '
      'and longer than the line of the widest window a case here is drawn in',
);

/// Pumps the header and the chips over [state] (TMDB mode in en-US with no
/// filter unless given) on [preset], a TV's facts on a TV, in [locale], in a
/// window of [size] when given, under a status bar [bar] high, with a [cutout]
/// as wide at each side, at [textScale], under Reduce Motion when [reduceMotion], and returns the fixed feed, no call
/// noted yet.
Future<FixedExploreFeed> _pump(
  WidgetTester tester, {
  ExploreFeedState? state,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double bar = 0,
  double textScale = 1,
  Locale? locale,
  bool reduceMotion = false,
  FakeNavigator? navigator,
  double cutout = 0,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final inset = FakeViewPadding(
    top: bar * preset.devicePixelRatio,
    left: cutout * preset.devicePixelRatio,
    right: cutout * preset.devicePixelRatio,
  );
  tester.view
    ..viewPadding = inset
    ..padding = inset;
  addTearDown(tester.view.reset);
  await pumpAppScreen(
    tester,
    const ExploreHeaderStack(),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: exploreScreenOverrides(
      state: state,
      facts: preset.isTv ? exploreTvMidFacts : explorePhoneFacts,
      locale: locale ?? const Locale('en'),
      navigator: navigator,
    ),
  );
  if (size != null) {
    tester.view.physicalSize = size * preset.devicePixelRatio;
    await tester.pump();
  }
  final feed = ProviderScope.containerOf(
    tester.element(find.byType(ExploreHeaderStack)),
  ).read(exploreFeedProvider.notifier) as FixedExploreFeed;
  return feed..calls.clear();
}

/// TMDB mode with [filters] in [language], its key in [keyState].
ExploreFeedLive _tmdb({
  ExploreFilters filters = const ExploreFilters(),
  String language = kExploreDefaultLanguage,
  ExploreKeyState keyState = ExploreKeyState.usable,
}) => exploreLive(
  language: language,
  tmdb: exploreModeFeed(ExploreMode.tmdb, filters: filters, key: keyState),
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

/// TMDB mode with [filters], its every row failed: the page's failure
/// (Ruling 3F-55).
ExploreFeedLive _failed({ExploreFilters filters = const ExploreFilters()}) =>
    exploreLive(
      tmdb: exploreModeFeed(
        ExploreMode.tmdb,
        filters: filters,
        every: const ExploreRowFailed(FailureReason.other),
      ),
    );

/// Asks the focus engine to enter the group [id], and says whether a stop
/// took focus at once.
bool _enter(WidgetTester tester, String id) =>
    FocusEngine.of(tester.element(find.byType(ExploreHeaderStack)))
        .requestEntry(id);

/// Brings focus to the first chip with a ×, as a person does: Down from Search.
Future<void> _toChips(WidgetTester tester) async {
  expect(_enter(tester, 'explore-header'), isTrue);
  await tester.pump();
  expectFocus('explore-search');
  await press(tester, 'D');
}

/// A control's surface, inside the box that takes its tap: the first, since a
/// count on it has one of its own.
Rect _surface(WidgetTester tester, Finder control) => tester.getRect(
  find
      .descendant(
        of: control,
        matching: find.byKey(const ValueKey<String>('nf.surface')),
      )
      .first,
);

/// The source's control, a title on an upright phone and a pill on a TV; Search and
/// Filters, discs on that phone, on a TV a field and a button; all three parts of the
/// page's own pill elsewhere: each by its stop, as the box that takes a tap.
final Finder _source = exploreControlAt('explore-source');
final Finder _search = exploreControlAt('explore-search');
final Finder _filters = exploreControlAt('explore-filters');

/// Clear, by its stop.
final Finder _clear = exploreControlAt('explore-chips.clear');

/// What the source's control shows: its small line, its name and its glyph.
(String?, String, IconData?) _sourceShows(WidgetTester tester) =>
    switch (tester.widget(_source)) {
      NfPickerTitle(:final eyebrow, :final title, :final icon) => (
        eyebrow,
        title,
        icon,
      ),
      NfPickerPill(:final label, :final icon) => (null, label, icon),
      FocusStop() => switch (tester.widget<NfPagePill>(explorePill).picker!) {
        final picker => (null, picker.label, picker.icon),
      },
      final other => throw StateError('the source is a ${other.runtimeType}'),
    };

/// The chips' labels, in the row's order.
List<String> _chips(WidgetTester tester) => [
  for (final chip in tester.widgetList<NfInputChip>(find.byType(NfInputChip)))
    chip.label,
];

/// The ids of the chip row's stops, in the row's order.
List<String> _rowStops(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: find.byType(ExploreChipRow),
      matching: find.byType(FocusStop),
    ),
  ))
    stop.id,
];

/// The scroll of the chip row.
ScrollPosition _rowScroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(ExploreChipRow),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

/// What a screen reader hears, in its order.
List<String> _heard(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

/// The layout of the header that is pumped.
ExploreHeaderLayout _layoutOf(WidgetTester tester) =>
    ExploreHeaderLayout.of(_header(tester));

/// The page's context where the header lies.
BuildContext _header(WidgetTester tester) =>
    tester.element(find.byKey(ExploreHeaderStack.header));

/// Whether the text [text] is cut with an ellipsis.
bool _cut(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines;

/// The windows the header's forms are drawn in, each with its preset: phones
/// from the narrowest, tablets and desktops up to the widest, with those that
/// have the least room beside the shell's pill, and a TV.
const _windows = [
  (FormFactorPreset.phonePortrait, Size(320, 568)),
  (FormFactorPreset.phonePortrait, Size(360, 800)),
  (FormFactorPreset.phonePortrait, Size(390, 844)),
  // Half of an upright phone's split screen.
  (FormFactorPreset.phoneLandscape, Size(320, 300)),
  (FormFactorPreset.phoneLandscape, Size(390, 400)),
  (FormFactorPreset.phoneLandscape, Size(568, 320)),
  (FormFactorPreset.phoneLandscape, Size(640, 360)),
  (FormFactorPreset.phoneLandscape, Size(844, 390)),
  (FormFactorPreset.desktopNarrow, Size(500, 700)),
  ..._wide,
  (FormFactorPreset.tv, Size(960, 540)),
];

/// The windows of a tablet and of a desktop, whose header is one form.
const _wide = [
  (FormFactorPreset.tabletPortrait, Size(600, 960)),
  (FormFactorPreset.tabletPortrait, Size(744, 1133)),
  (FormFactorPreset.tabletPortrait, Size(768, 1024)),
  (FormFactorPreset.tabletPortrait, Size(834, 1194)),
  (FormFactorPreset.tabletLandscape, Size(1024, 768)),
  (FormFactorPreset.tabletLandscape, Size(1194, 834)),
  (FormFactorPreset.desktop, Size(800, 600)),
  (FormFactorPreset.desktop, Size(1200, 800)),
  (FormFactorPreset.desktop, Size(1280, 720)),
  (FormFactorPreset.desktop, Size(1440, 900)),
  (FormFactorPreset.desktop, Size(1920, 1080)),
  (FormFactorPreset.desktop, Size(2560, 1440)),
];

void main() {
  setUpAll(loadAppTestFonts);
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets(
    'the source names what Explore shows, with its glyph: the title of the page on an upright phone, a pill on a TV and the end of the page\'s own pill elsewhere, heard as Explore source',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final upright = preset == FormFactorPreset.phonePortrait;
        for (final (state, name, glyph) in [
          (_tmdb(), _l10n.exploreSourceMovies, NfIcons.film),
          (_anime(), 'Anime', NfIcons.anime),
        ]) {
          final why = '${preset.name}, $name';
          await _pump(tester, state: state, preset: preset);
          expect(tester.widget(_source), switch (preset) {
            FormFactorPreset.phonePortrait => isA<NfPickerTitle>(),
            FormFactorPreset.tv => isA<NfPickerPill>(),
            _ => isA<FocusStop>(),
          }, reason: why);
          // The page's own name stands over the title.
          expect(_sourceShows(tester), (
            upright ? 'Explore' : null,
            name,
            glyph,
          ), reason: why);
          expect(
            tester.getSemantics(_source),
            isSemantics(isButton: true, label: 'Explore source: $name'),
            reason: why,
          );
          // Once: what is drawn isn't heard beside it.
          expect(
            _heard(tester).where((label) => label.contains(name)),
            hasLength(1),
            reason: why,
          );
        }
      }
      handle.dispose();
    },
  );

  testWidgets("Search opens Explore's own search, and Filters the filters", (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      final navigator = FakeNavigator();
      await _pump(tester, preset: preset, navigator: navigator);
      await tester.tap(_search);
      await tester.pumpAndSettle();
      expect(navigator.exploreSearches, 1, reason: preset.name);
      expect(navigator.tabs, isEmpty, reason: preset.name);
      await tester.tap(_filters);
      await tester.pumpAndSettle();
      expect(
        find.byType(ExploreFiltersForm),
        findsOneWidget,
        reason: preset.name,
      );
    }

    // With the remote: each by OK, and focus alone opens nothing.
    final navigator = FakeNavigator();
    await _pump(tester, preset: FormFactorPreset.tv, navigator: navigator);
    expect(_enter(tester, 'explore-header'), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expectFocus('explore-search');
    expect(navigator.exploreSearches, 0);
    await press(tester, 'O');
    expect(navigator.exploreSearches, 1);
    expect(navigator.tabs, isEmpty);
    await press(tester, 'R');
    expectFocus('explore-filters');
    expect(find.byType(ExploreFiltersForm), findsNothing);
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(ExploreFiltersForm), findsOneWidget);
  });

  testWidgets('Filters shows its count above 0, heard as its active filters', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
    ]) {
      // No filter: no count, and it is heard by its name. The Language chip
      // counts for nothing (Ruling 3F-10).
      await _pump(
        tester,
        state: _tmdb(language: 'fr-FR'),
        preset: preset,
      );
      expect(exploreFiltersShow(tester), (null, null), reason: preset.name);
      expect(
        find.descendant(of: _filters, matching: find.byType(NfCountBadge)),
        findsNothing,
        reason: preset.name,
      );
      expect(
        tester.getSemantics(_filters),
        isSemantics(isButton: true, label: 'Filters'),
        reason: preset.name,
      );
      // The genre, the year and the rating count, each once.
      for (final (filters, count) in [
        (const ExploreFilters(genre: _drama), 1),
        (const ExploreFilters(year: 2024, rating: 7), 2),
        (_all, 3),
      ]) {
        final why = '${preset.name}, $filters';
        await _pump(
          tester,
          state: _tmdb(filters: filters, language: 'fr-FR'),
          preset: preset,
        );
        expect(exploreFiltersShow(tester), (
          count,
          'Filters, $count active',
        ), reason: why);
        expect(
          find.descendant(
            of: find.descendant(
              of: _filters,
              matching: find.byType(NfCountBadge),
            ),
            matching: find.text('$count'),
          ),
          findsOneWidget,
          reason: why,
        );
        expect(
          tester.getSemantics(_filters),
          isSemantics(isButton: true, label: 'Filters, $count active'),
          reason: why,
        );
      }
    }
    // Anime mode counts its own filters; its title language never counts.
    await _pump(
      tester,
      state: _anime(
        filters: const ExploreFilters(year: 2024),
        titleLanguage: AniListTitleLanguage.romaji,
      ),
    );
    expect(exploreFiltersShow(tester).$1, 1);
    // On a TV the label reads on, " · " and the count, heard the same.
    await _pump(
      tester,
      state: _tmdb(filters: const ExploreFilters(genre: _drama, year: 2024)),
      preset: FormFactorPreset.tv,
    );
    expect(
      find.descendant(of: _filters, matching: find.text('Filters · 2')),
      findsOneWidget,
    );
    expect(find.byType(NfCountBadge), findsNothing);
    expect(
      tester.getSemantics(_filters),
      isSemantics(isButton: true, label: 'Filters, 2 active'),
    );
    handle.dispose();
  });

  testWidgets('while TMDB needs a key there is the source alone', (
    tester,
  ) async {
    for (final key in [ExploreKeyState.missing, ExploreKeyState.refused]) {
      for (final (preset, _) in _windows) {
        final why = '${key.name}, ${preset.name}';
        await _pump(
          tester,
          state: _tmdb(filters: _all, language: 'fr-FR', keyState: key),
          preset: preset,
        );
        expect(_source, findsOneWidget, reason: why);
        for (final gone in [_search, _filters, _clear]) {
          expect(gone, findsNothing, reason: why);
        }
        // No chip either, though the filters and the language are held: with
        // no key there is nothing to filter (Ruling 3F-64).
        expect(find.byType(NfInputChip), findsNothing, reason: why);
        expect(_enter(tester, 'explore-chips'), isFalse, reason: why);
        // So the source is what the header is entered on.
        expect(_enter(tester, 'explore-header'), isTrue, reason: why);
        await tester.pump();
        expect(focusedStopId(), 'explore-source', reason: why);
      }
    }
    // Anime needs none, though TMDB's is missing.
    await _pump(
      tester,
      state: exploreLive(
        mode: ExploreMode.anime,
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.missing),
      ),
    );
    expect([_search, _filters], everyElement(findsOneWidget));
    // And where the page failed, every row with it, all of it shows, its chips
    // too (Ruling 3F-68).
    expect(exploreViewStateOf(_failed()).body, isA<ExploreFailed>());
    await _pump(tester, state: _failed(filters: _all));
    expect([_search, _filters], everyElement(findsOneWidget));
    expect(_chips(tester), ['Made-up drama', '2024', '7+ stars']);
  });

  testWidgets('each form has its controls in their places', (tester) async {
    Rect surface(Finder control) => _surface(tester, control);
    final chips = _tmdb(filters: const ExploreFilters(year: 2024));

    // An upright phone with a bar of 47: the title's words on the page's line,
    // 20 in, and two discs, the last one's edge on the line at the other side;
    // the chips on a line of their own under the bar, from the same line.
    await _pump(tester, state: chips, bar: 47);
    expect(tester.getRect(_source).top, 51);
    expect(
      tester.getRect(find.text(_l10n.exploreSourceMovies)).left,
      greaterThan(20),
    );
    expect(
      tester.getRect(find.byType(NfPickerTitle)).left + NfPickerTitle.reach,
      20,
    );
    expect(surface(_filters), const Rect.fromLTWH(282, 55, 40, 40));
    expect(surface(_search), const Rect.fromLTWH(330, 55, 40, 40));
    expect(surface(find.byType(NfInputChip)).topLeft, const Offset(20, 111));

    // Everywhere else but on a TV one pill at the end of the line of the shell's
    // pill, as high as it and clear of it: Search, Filters, and the source to its
    // end.
    void inPill(Offset topRight, double height, String why) {
      final pill = tester.getRect(explorePill);
      expect(pill.topRight, topRight, reason: why);
      expect(pill.height, height, reason: why);
      expect(
        pill.left,
        greaterThanOrEqualTo(
          MediaQuery.sizeOf(_header(tester)).width -
              afterTopPill(_header(tester)),
        ),
        reason: why,
      );
      final parts = [
        for (final control in [_search, _filters, _source])
          tester.getRect(control),
      ];
      expect(parts.first.left, pill.left, reason: why);
      expect(parts[1].left, parts[0].right, reason: why);
      expect(parts[2].left, parts[1].right, reason: why);
      expect(parts.last.right, pill.right, reason: why);
      for (final part in parts) {
        expect([part.top, part.bottom], [pill.top, pill.bottom], reason: why);
      }
    }

    // Sideways; and the chips on a line of their own right under both pills.
    await _pump(tester, state: chips, preset: FormFactorPreset.phoneLandscape);
    inPill(const Offset(844 - 20, 26), 52, 'sideways');
    expect(surface(find.byType(NfInputChip)).topLeft, const Offset(20, 86));

    // A tablet held sideways with a bar of 24: the chips on a line of their own
    // from the page's start, 12 under the pills.
    await _pump(
      tester,
      state: chips,
      preset: FormFactorPreset.tabletLandscape,
      bar: 24,
    );
    inPill(const Offset(1194 - 32, 50), 52, 'a tablet sideways');
    expect(_cut(tester, _l10n.exploreSourceMovies), isFalse);
    expect(surface(find.byType(NfInputChip)).topLeft, const Offset(32, 114));

    // An upright tablet: the same.
    for (final size in const [Size(744, 1133), Size(834, 1194)]) {
      final why = '${size.width.round()}';
      await _pump(
        tester,
        state: chips,
        preset: FormFactorPreset.tabletPortrait,
        size: size,
      );
      inPill(Offset(size.width - 32, 26), 52, why);
      expect(
        surface(find.byType(NfInputChip)).topLeft,
        const Offset(32, 90),
        reason: why,
      );
    }

    // A desktop: as a tablet, the name whole.
    await _pump(tester, state: chips, preset: FormFactorPreset.desktop);
    inPill(const Offset(1440 - 48, 24), 56, 'a desktop');
    expect(_cut(tester, _l10n.exploreSourceMovies), isFalse);
    expect(surface(find.byType(NfInputChip)).topLeft, const Offset(48, 92));

    // A TV: its own band over the hero's card, 28 down, and no chips.
    await _pump(tester, state: chips, preset: FormFactorPreset.tv);
    expect(surface(_source).topLeft, const Offset(88, 28));
    expect(surface(_search).left, greaterThan(surface(_source).right));
    expect(surface(_search).width, 375);
    expect(surface(_filters).left, greaterThan(surface(_search).right));
    expect(surface(_filters).topRight, const Offset(960 - 48, 28));
    expect(surface(_filters).height, 30);
    expect(tester.getSize(find.byKey(ExploreHeaderStack.header)).height, 76);
    expect(find.byType(ExploreChipRow), findsNothing);
  });

  testWidgets(
    'from the narrowest window to the widest, at 100 and 200 % text, in every state, nothing overlaps or runs over, and the header ends in one place',
    (tester) async {
      for (final (preset, size) in _windows) {
        for (final scale in [1.0, 2.0]) {
          for (final code in ['en', 'kn', 'ar']) {
            final ends = <double>{};
            for (final (state, what) in [
              (_tmdb(), 'no chip'),
              (_tmdb(filters: _all, language: 'fr-FR'), 'four chips'),
              (_tmdb(filters: const ExploreFilters(genre: _long)), 'long'),
              (_anime(filters: const ExploreFilters(year: 2024)), 'Anime'),
              (_tmdb(keyState: ExploreKeyState.missing), 'no key'),
            ]) {
              final why =
                  '${size.width.round()}x${size.height.round()}, '
                  '${(scale * 100).round()} %, $code, $what';
              await _pump(
                tester,
                state: state,
                preset: preset,
                size: size,
                textScale: scale,
                locale: Locale(code),
              );
              expect(tester.takeException(), isNull, reason: why);
              final layout = _layoutOf(tester);
              ends.add(
                tester.getSize(find.byKey(ExploreHeaderStack.header)).height,
              );
              expect(ends, {layout.extent}, reason: why);

              final row = find.byType(ExploreChipRow);
              final boxes = {
                for (final (name, control) in [
                  ('the source', _source),
                  ('Search', _search),
                  ('Filters', _filters),
                  if (find.byType(NfInputChip).evaluate().isNotEmpty)
                    ('the chips', row),
                ])
                  if (control.evaluate().isNotEmpty)
                    name: tester.getRect(control),
              };
              // Clear of the shell's pill, which lies over the page there, beside
              // it or under it.
              if (layout.place != null) {
                final context = _header(tester);
                final chrome = ShellInsets.of(context).top;
                for (final MapEntry(key: name, value: box) in boxes.entries) {
                  if (box.top >= chrome) continue;
                  expect(
                    code == 'ar' ? box.right : size.width - box.left,
                    lessThanOrEqualTo(afterTopPill(context) + .01),
                    reason: "$why: $name stays clear of the shell's pill",
                  );
                }
              }
              final window = Offset.zero & size;
              for (final MapEntry(key: name, value: box) in boxes.entries) {
                expect(
                  window.expandToInclude(box),
                  window,
                  reason: '$why: $name lies in the window',
                );
                // What a finger needs, in a window that is touched.
                if (preset.device == DeviceClass.phone ||
                    preset.device == DeviceClass.tablet) {
                  expect(
                    box.shortestSide,
                    greaterThanOrEqualTo(48),
                    reason: '$why: $name can be hit',
                  );
                }
                for (final MapEntry(key: other, value: at) in boxes.entries) {
                  if (other == name) continue;
                  expect(
                    box.deflate(0.01).overlaps(at),
                    isFalse,
                    reason: '$why: $name on $other',
                  );
                }
              }
            }
          }
        }
      }
    },
  );

  testWidgets("on a phone held sideways Search, Filters and Manage add-ons are "
      "signs in the page's pill, beside the shell's or under it, that a finger can "
      'hit and a screen reader hears by their names', (tester) async {
    final handle = tester.ensureSemantics();
    final under = <String>{};
    for (final size in const [
      Size(568, 320),
      Size(640, 360),
      Size(667, 375),
      Size(844, 390),
    ]) {
      for (final cutout in [0.0, 48.0]) {
        for (final scale in [1.0, 2.0]) {
          for (final code in ['en', 'hi', 'kn', 'ar']) {
            final locale = Locale(code);
            final l10n = await AppLocalizations.delegate.load(locale);
            for (final (what, state, stops) in [
              (
                'three filters',
                _tmdb(filters: _all),
                {
                  'explore-search': l10n.search,
                  'explore-filters': l10n.exploreFiltersActive(3),
                },
              ),
              (
                'add-ons',
                exploreLive(mode: ExploreMode.stremio),
                {'explore-addons': l10n.gridManageAddons},
              ),
            ]) {
              final window =
                  '${size.width.round()}, cutout ${cutout.round()}, '
                  '${(scale * 100).round()} %';
              final why = '$what, $window, $code';
              await _pump(
                tester,
                state: state,
                preset: FormFactorPreset.phoneLandscape,
                size: size,
                cutout: cutout,
                textScale: scale,
                locale: locale,
              );
              expect(tester.takeException(), isNull, reason: why);
              final pill = tester.getRect(explorePill);
              if (_layoutOf(tester).place!.beside) {
                expect(
                  code == 'ar' ? pill.right : size.width - pill.left,
                  lessThanOrEqualTo(afterTopPill(_header(tester)) + .01),
                  reason: "$why: clear of the shell's pill",
                );
              } else {
                under.add(window);
                expect(pill.top, greaterThanOrEqualTo(78), reason: why);
              }
              expect(
                (Offset.zero & size).expandToInclude(pill),
                Offset.zero & size,
                reason: why,
              );
              for (final MapEntry(key: stop, value: name) in stops.entries) {
                expect(_heard(tester), contains(name), reason: why);
                expect(
                  tester.getSize(exploreControlAt(stop)).shortestSide,
                  greaterThanOrEqualTo(48),
                  reason: '$why: $stop',
                );
              }
            }
          }
        }
      }
    }
    // Only the narrowest leave no room for its signs beside the shell's.
    expect(under, isNot(contains('844, cutout 0, 100 %')));
    expect(under, isNot(contains('844, cutout 48, 100 %')));
    expect(under, contains('568, cutout 0, 100 %'));
    handle.dispose();
  });

  testWidgets(
    "on a tablet and a desktop the pill ends where Home's does, on the "
    "same line and as high, so nothing jumps from one page to the other",
    (tester) async {
      final apart = <String>{};
      for (final (preset, size) in _wide) {
        for (final scale in [1.0, 2.0]) {
          for (final code in ['en', 'ar']) {
            for (final (state, what) in [
              (_tmdb(filters: _all), _l10n.exploreSourceMovies),
              (exploreLive(mode: ExploreMode.stremio), 'Stremio'),
              (_tmdb(keyState: ExploreKeyState.missing), 'no key'),
            ]) {
              final window =
                  '${preset.device.name} ${size.width.round()}, '
                  '${(scale * 100).round()} %';
              final why = '$window, $code, $what';
              await _pump(
                tester,
                state: state,
                preset: preset,
                size: size,
                textScale: scale,
                locale: Locale(code),
              );
              final home = HomeHeaderLayout.of(_header(tester)).place!;
              final pill = tester.getRect(explorePill);
              expect(
                code == 'ar' ? pill.left : size.width - pill.right,
                moreOrLessEquals(home.end),
                reason: why,
              );
              expect(pill.height, home.height, reason: why);
              if ((pill.top - home.top).abs() > .01) {
                // Lower, on the line under the shell's pill.
                expect(pill.top, greaterThan(home.top), reason: why);
                expect(home.beside, isTrue, reason: why);
                apart.add(window);
              }
            }
          }
        }
      }
      // Only where two signs more leave no room beside the shell's pill does it stand
      // under it, and Home's, with one, beside it.
      expect(apart, {
        'tablet 600, 100 %',
        'tablet 600, 200 %',
        'desktop 1200, 200 %',
      });
    },
  );

  // The owner, 26 December 2026: "both can move to top right like provider in
  // and reload in home".
  testWidgets(
    "in English every window of a desktop from 1240 up has them on the "
    "line of the shell's pill, at its end",
    (tester) async {
      for (final width in const [
        1240.0,
        1280.0,
        1281.0,
        1366.0,
        1440.0,
        1536.0,
        1728.0,
        1920.0,
        2560.0,
        3840.0,
      ]) {
        final why = '${width.round()}';
        await _pump(
          tester,
          state: _tmdb(filters: _all),
          preset: FormFactorPreset.desktop,
          size: Size(width, 720),
        );
        final place = _layoutOf(tester).place!;
        expect(place.beside, isTrue, reason: why);
        final pill = tester.getRect(explorePill);
        expect(pill.top, 24, reason: why);
        expect(pill.right, moreOrLessEquals(width - 48), reason: why);
        // The whole name, and there is room for the sign before it.
        expect(_cut(tester, _l10n.exploreSourceMovies), isFalse, reason: why);
        expect(
          find.descendant(of: _source, matching: find.byIcon(NfIcons.film)),
          findsOneWidget,
          reason: why,
        );
      }
    },
  );

  testWidgets(
    "on a tablet and a desktop the source's name stands whole or cut to "
    'a few letters, or its signs alone, by the room beside the shell\'s pill; '
    'Search, Filters and Manage add-ons are heard by their names',
    (tester) async {
      final handle = tester.ensureSemantics();
      final looks = <String, String>{};
      for (final (preset, size) in _wide) {
        for (final scale in [1.0, 2.0]) {
          final window =
              '${preset.device.name} ${size.width.round()}, '
              '${(scale * 100).round()} %';
          for (final (state, name, signs) in [
            (
              _tmdb(filters: _all),
              l10n.exploreSourceMovies,
              [l10n.search, l10n.exploreFiltersActive(3)],
            ),
            (
              exploreLive(mode: ExploreMode.stremio),
              l10n.stremioAddons,
              [l10n.gridManageAddons],
            ),
          ]) {
            final why = '$name, $window';
            await _pump(
              tester,
              state: state,
              preset: preset,
              size: size,
              textScale: scale,
            );
            expect(tester.takeException(), isNull, reason: why);
            for (final heard in [...signs, l10n.exploreSourceNamed(name)]) {
              expect(_heard(tester), contains(heard), reason: why);
            }
            final label = find.descendant(
              of: explorePill,
              matching: find.text(name),
            );
            final look = label.evaluate().isEmpty
                ? 'signs'
                : _cut(tester, name)
                ? 'cut'
                : 'whole';
            looks.update(
              window,
              (before) => '$before, $look',
              ifAbsent: () => look,
            );
            if (look == 'cut') {
              // Four of its widest letters at the least.
              expect(
                tester.getSize(label).width,
                greaterThanOrEqualTo(4 * 14 - .01),
                reason: why,
              );
            }
          }
        }
      }
      expect(looks, {
        // Under the shell's pill. From 744 dp on that one stands nearer to the
        // app's name where the source needs the room (topPillShift).
        'tablet 600, 100 %': 'whole, whole',
        'tablet 600, 200 %': 'whole, whole',
        'tablet 744, 100 %': 'whole, whole',
        'tablet 744, 200 %': 'whole, whole',
        'tablet 768, 100 %': 'whole, whole',
        'tablet 768, 200 %': 'whole, whole',
        'tablet 834, 100 %': 'whole, whole',
        'tablet 834, 200 %': 'whole, whole',
        'tablet 1024, 100 %': 'whole, whole',
        'tablet 1024, 200 %': 'whole, whole',
        'tablet 1194, 100 %': 'whole, whole',
        'tablet 1194, 200 %': 'whole, whole',
        'desktop 800, 100 %': 'whole, whole',
        'desktop 800, 200 %': 'whole, whole',
        // The shell's pill has its names from here on.
        'desktop 1200, 100 %': 'whole, whole',
        // Under it again.
        'desktop 1200, 200 %': 'whole, whole',
        'desktop 1280, 100 %': 'whole, whole',
        'desktop 1280, 200 %': 'signs, signs',
        'desktop 1440, 100 %': 'whole, whole',
        'desktop 1440, 200 %': 'whole, whole',
        'desktop 1920, 100 %': 'whole, whole',
        'desktop 1920, 200 %': 'whole, whole',
        'desktop 2560, 100 %': 'whole, whole',
        'desktop 2560, 200 %': 'whole, whole',
      });
      handle.dispose();
    },
  );

  testWidgets(
    'a narrow phone at 200 % text gives the source a second line in place of '
    'the small EXPLORE, and keeps the discs and the count whole',
    (tester) async {
      await _pump(
        tester,
        state: _tmdb(filters: const ExploreFilters(year: 2024)),
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(_cut(tester, _l10n.exploreSourceMovies), isFalse);
      expect(
        find.descendant(of: _filters, matching: find.text('1')),
        findsOneWidget,
      );
      expect(tester.getSize(_search), const Size(48, 48));
      expect(_sourceShows(tester).$1, isNull);
      // At 100 % its name is whole from 320 up, on one line.
      await _pump(tester, size: const Size(320, 568));
      expect(_cut(tester, _l10n.exploreSourceMovies), isFalse);
      expect(tester.widget<NfPickerTitle>(_source).lines, 1);
      expect(_sourceShows(tester).$1, 'Explore');
    },
  );

  testWidgets('at 200 % text no source is cut on an upright phone, in any '
      'language the app is written in', (tester) async {
    for (final width in [360.0, 402.0]) {
      for (final code in ['en', 'hi', 'kn']) {
        for (final state in [_tmdb(), _anime()]) {
          await _pump(
            tester,
            state: state,
            size: Size(width, 800),
            textScale: 2,
            locale: Locale(code),
          );
          final (_, name, _) = _sourceShows(tester);
          expect(_cut(tester, name), isFalse, reason: '$name, $code, $width');
        }
      }
    }
  });

  testWidgets(
    'the chip row shows only when a chip does: genre, year, rating, Language, Title Lang, then Clear',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        // TMDB in en-US with no filter: no chip, and nothing to enter.
        await _pump(tester, state: _tmdb(), preset: preset);
        expect(find.byType(NfInputChip), findsNothing, reason: why);
        expect(_clear, findsNothing, reason: why);
        expect(_enter(tester, 'explore-chips'), isFalse, reason: why);
        // TMDB: the genre, the year and the rating, the Language chip while the
        // language isn't en-US, by its English name, then Clear.
        await _pump(
          tester,
          state: _tmdb(filters: _all, language: 'fr-FR'),
          preset: preset,
        );
        expect(_chips(tester), [
          'Made-up drama',
          '2024',
          '7+ stars',
          'Language: French',
        ], reason: why);
        expect(_rowStops(tester), [
          'explore-chips.genre',
          'explore-chips.year',
          'explore-chips.rating',
          'explore-chips.language',
          'explore-chips.clear',
        ], reason: why);
        // In that order along the line, Clear last.
        final starts = [
          for (final text in [
            'Made-up drama',
            '2024',
            '7+ stars',
            'Language: French',
            'Clear',
          ])
            tester.getRect(find.text(text)).left,
        ];
        expect(starts, [...starts]..sort(), reason: why);
      }
      // Anime: its own filters, then the Title Lang chip, always, then Clear.
      await _pump(
        tester,
        state: _anime(
          filters: const ExploreFilters(genre: _action),
          titleLanguage: AniListTitleLanguage.romaji,
        ),
      );
      expect(_chips(tester), [
        'Made-up action',
        _l10n.exploreTitleLanguageChip('Romaji'),
      ]);
      expect(_rowStops(tester), ['explore-chips.genre', 'explore-chips.clear']);
      // A language alone: its chip, and no Clear.
      await _pump(tester, state: _tmdb(language: 'de-DE'));
      expect(_chips(tester), ['Language: German']);
      expect(_clear, findsNothing);
      // Anime with no filter: the Title Lang chip alone, and no Clear.
      await _pump(tester, state: _anime());
      expect(_chips(tester), [_l10n.exploreTitleLanguageChip('English')]);
      expect(_clear, findsNothing);
    },
  );

  testWidgets('on a tablet and a desktop the chips have a line only while a '
      'filter is set: none for a language, Title Lang or the add-ons alone', (
    tester,
  ) async {
    for (final (preset, size) in _wide) {
      for (final (state, chips) in [
        (_tmdb(language: 'fr-FR'), const <String>[]),
        (_anime(titleLanguage: AniListTitleLanguage.romaji), const <String>[]),
        (exploreLive(mode: ExploreMode.stremio), const <String>[]),
        (
          _tmdb(filters: const ExploreFilters(rating: 7), language: 'fr-FR'),
          ['7+ stars', 'Language: French'],
        ),
        (
          _anime(
            filters: const ExploreFilters(year: 2024),
            titleLanguage: AniListTitleLanguage.romaji,
          ),
          ['2024', _l10n.exploreTitleLanguageChip('Romaji')],
        ),
      ]) {
        final why = '${preset.device.name} ${size.width.round()}, $chips';
        await _pump(tester, state: state, preset: preset, size: size);
        expect(_chips(tester), chips, reason: why);
        expect(
          _clear,
          chips.isEmpty ? findsNothing : findsOneWidget,
          reason: why,
        );
        if (chips.isEmpty) {
          expect(_enter(tester, 'explore-chips'), isFalse, reason: why);
        }
      }
    }
  });

  testWidgets(
    "a chip's × removes its filter and moves focus to the next chip, else the one before, else Filters",
    (tester) async {
      // Off a TV a tap removes each chip's own: a filter from the shown
      // mode's, and the language back to en-US.
      for (final (chip, call) in [
        ('Made-up drama', 'applyFilters tmdb ${_all.withGenre(null)}'),
        ('2024', 'applyFilters tmdb ${_all.withYear(null)}'),
        ('7+ stars', 'applyFilters tmdb ${_all.withRating(null)}'),
        ('Language: French', 'setLanguage en-US'),
      ]) {
        final feed = await _pump(
          tester,
          state: _tmdb(filters: _all, language: 'fr-FR'),
        );
        // The row is wider than a phone: the chip is scrolled into view.
        final control = find.widgetWithText(NfInputChip, chip);
        await tester.ensureVisible(control);
        await tester.pumpAndSettle();
        await tester.tap(control);
        await tester.pump();
        expect(feed.calls, [call], reason: chip);
      }

      // By keys, on a desktop, from the genre, the first: the next chip is the
      // year's.
      final first = await _pump(
        tester,
        state: _tmdb(filters: _all, language: 'fr-FR'),
        preset: FormFactorPreset.desktop,
      );
      await _toChips(tester);
      expectFocus('explore-chips.genre');
      await press(tester, 'O');
      expect(first.calls, ['applyFilters tmdb ${_all.withGenre(null)}']);
      expectFocus('explore-chips.year');
      first.emit(_tmdb(filters: _all.withGenre(null), language: 'fr-FR'));
      await tester.pump();
      expect(_chips(tester), ['2024', '7+ stars', 'Language: French']);
      expectFocus('explore-chips.year');

      // From the year: the next chip is the rating's.
      final feed = await _pump(
        tester,
        state: _tmdb(filters: _all, language: 'fr-FR'),
        preset: FormFactorPreset.desktop,
      );
      await _toChips(tester);
      expectFocus('explore-chips.genre');
      await press(tester, 'R');
      expectFocus('explore-chips.year');
      await press(tester, 'O');
      expect(feed.calls, ['applyFilters tmdb ${_all.withYear(null)}']);
      expectFocus('explore-chips.rating');
      const twoSet = ExploreFilters(genre: _drama, rating: 7);
      feed.emit(_tmdb(filters: twoSet, language: 'fr-FR'));
      await tester.pump();
      expect(_chips(tester), ['Made-up drama', '7+ stars', 'Language: French']);
      expectFocus('explore-chips.rating');
      // From the Language chip, the last: the one before. Clear is no chip.
      await press(tester, 'R');
      expectFocus('explore-chips.language');
      feed.calls.clear();
      await press(tester, 'O');
      expect(feed.calls, ['setLanguage en-US']);
      expectFocus('explore-chips.rating');
      feed.emit(_tmdb(filters: twoSet));
      await tester.pump();
      expect(_chips(tester), ['Made-up drama', '7+ stars']);
      expectFocus('explore-chips.rating');
      feed.calls.clear();
      await press(tester, 'O');
      expect(feed.calls, ['applyFilters tmdb ${twoSet.withRating(null)}']);
      expectFocus('explore-chips.genre');
      feed.emit(_tmdb(filters: const ExploreFilters(genre: _drama)));
      await tester.pump();
      // From the one chip left: Filters.
      feed.calls.clear();
      await press(tester, 'O');
      expect(feed.calls, ['applyFilters tmdb ${const ExploreFilters()}']);
      expectFocus('explore-filters');
      feed.emit(_tmdb());
      await tester.pump();
      expect(find.byType(NfInputChip), findsNothing);
      expectFocus('explore-filters');

      // With the last filter goes a desktop's line, the Language chip on it:
      // Filters. On a phone that chip stays, and takes focus.
      for (final (preset, next) in [
        (FormFactorPreset.desktop, 'explore-filters'),
        (FormFactorPreset.tabletPortrait, 'explore-filters'),
        (FormFactorPreset.phonePortrait, 'explore-chips.language'),
        (FormFactorPreset.phoneLandscape, 'explore-chips.language'),
      ]) {
        final why = preset.name;
        const year = ExploreFilters(year: 2024);
        final feed = await _pump(
          tester,
          state: _tmdb(filters: year, language: 'fr-FR'),
          preset: preset,
        );
        await _toChips(tester);
        expect(focusedStopId(), 'explore-chips.year', reason: why);
        await press(tester, 'O');
        expect(feed.calls, [
          'applyFilters tmdb ${const ExploreFilters()}',
        ], reason: why);
        expect(focusedStopId(), next, reason: why);
        feed.emit(_tmdb(language: 'fr-FR'));
        await tester.pump();
        expect(focusedStopId(), next, reason: why);
        expect(
          _chips(tester),
          next == 'explore-filters' ? isEmpty : ['Language: French'],
          reason: why,
        );
      }
    },
  );

  testWidgets('the Title Lang chip is text, with no stop and no ×', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final (language, label) in [
      (AniListTitleLanguage.english, _l10n.exploreTitleLanguageChip('English')),
      (AniListTitleLanguage.romaji, _l10n.exploreTitleLanguageChip('Romaji')),
      (AniListTitleLanguage.native, _l10n.exploreTitleLanguageChip('Native')),
    ]) {
      await _pump(
        tester,
        state: _anime(
          filters: const ExploreFilters(genre: _action),
          titleLanguage: language,
        ),
      );
      final chip = find.widgetWithText(NfInputChip, label);
      final widget = tester.widget<NfInputChip>(chip);
      expect([widget.onRemove, widget.stopId], [null, null], reason: label);
      expect(
        find.descendant(of: chip, matching: find.byIcon(NfIcons.close)),
        findsNothing,
        reason: label,
      );
      expect(
        find.descendant(of: chip, matching: find.byType(FocusStop)),
        findsNothing,
        reason: label,
      );
      expect(
        tester.getSemantics(chip),
        isSemantics(label: label, isButton: false),
        reason: label,
      );
      // Heard as it reads, after the genre's chip, which says its ×.
      expect(
        _heard(tester),
        containsAllInOrder(['Made-up action, Remove filter', label]),
        reason: label,
      );
    }
    // A row of it alone has nothing to enter, and Right passes it by.
    await _pump(tester, state: _anime());
    expect(_rowStops(tester), isEmpty);
    expect(_enter(tester, 'explore-chips'), isFalse);
    await tester.pump();
    expect(focusedStopId(), isNull);
    await _pump(
      tester,
      state: _anime(),
      preset: FormFactorPreset.phoneLandscape,
    );
    expect(_rowStops(tester), isEmpty);
    await _toChips(tester);
    expectFocus('explore-search');
    handle.dispose();
  });

  testWidgets('Clear shows while a filter is set, and leaves both languages', (
    tester,
  ) async {
    // TMDB: Clear empties the filters, and leaves the language as it is.
    var feed = await _pump(
      tester,
      state: _tmdb(filters: _all, language: 'fr-FR'),
    );
    expect(_clear, findsOneWidget);
    expect(
      find.descendant(of: _clear, matching: find.text('Clear')),
      findsOneWidget,
    );
    // The row is wider than a phone: Clear is scrolled into view.
    await tester.ensureVisible(_clear);
    await tester.pumpAndSettle();
    await tester.tap(_clear);
    await tester.pump();
    expect(feed.calls, ['applyFilters tmdb ${const ExploreFilters()}']);
    // Once they are cleared, the Language chip stays, and Clear goes.
    feed.emit(_tmdb(language: 'fr-FR'));
    await tester.pump();
    expect(_chips(tester), ['Language: French']);
    expect(_clear, findsNothing);
    // Anime: the same, and the title language as it is.
    feed = await _pump(
      tester,
      state: _anime(
        filters: const ExploreFilters(year: 2024),
        titleLanguage: AniListTitleLanguage.native,
      ),
    );
    await tester.tap(_clear);
    await tester.pump();
    expect(feed.calls, ['applyFilters anime ${const ExploreFilters()}']);
    feed.emit(_anime(titleLanguage: AniListTitleLanguage.native));
    await tester.pump();
    expect(_chips(tester), [_l10n.exploreTitleLanguageChip('Native')]);
    expect(_clear, findsNothing);

    // By keys Clear, which takes every filter's chip, sends focus to the
    // Language chip it leaves, else to Filters: on a desktop, whose line goes
    // with them, always.
    for (final (preset, next) in [
      (FormFactorPreset.phoneLandscape, 'explore-chips.language'),
      (FormFactorPreset.desktop, 'explore-filters'),
    ]) {
      final why = preset.name;
      feed = await _pump(
        tester,
        state: _tmdb(filters: _all, language: 'fr-FR'),
        preset: preset,
      );
      await _toChips(tester);
      for (var i = 0; i < 4; i++) {
        await press(tester, 'R');
      }
      expect(focusedStopId(), 'explore-chips.clear', reason: why);
      await press(tester, 'O');
      expect(feed.calls, [
        'applyFilters tmdb ${const ExploreFilters()}',
      ], reason: why);
      expect(focusedStopId(), next, reason: why);
      feed.emit(_tmdb(language: 'fr-FR'));
      await tester.pump();
      expect(_clear, findsNothing, reason: why);
      expect(focusedStopId(), next, reason: why);
    }
    feed = await _pump(
      tester,
      state: _anime(filters: const ExploreFilters(year: 2024)),
      preset: FormFactorPreset.desktop,
    );
    await _toChips(tester);
    expectFocus('explore-chips.year');
    // Past the Title Lang chip, which has no stop.
    await press(tester, 'R');
    expectFocus('explore-chips.clear');
    await press(tester, 'O');
    expect(feed.calls, ['applyFilters anime ${const ExploreFilters()}']);
    expectFocus('explore-filters');
    feed.emit(_anime());
    await tester.pump();
    expect(_clear, findsNothing);
    expectFocus('explore-filters');
  });

  testWidgets(
    'chips wider than their room scroll sideways, on a line of their own',
    (tester) async {
      const wide = ExploreFilters(genre: _long, year: 2024, rating: 7);
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        await _pump(
          tester,
          state: _tmdb(filters: wide, language: 'de-DE'),
          preset: preset,
        );
        expect(tester.takeException(), isNull, reason: why);
        final position = _rowScroll(tester);
        expect(position.axis, Axis.horizontal, reason: why);
        expect(position.maxScrollExtent, greaterThan(0), reason: why);
        final row = tester.getRect(find.byType(ExploreChipRow));
        expect(row.width, greaterThanOrEqualTo(120), reason: why);
        // From one side of the window to the other, under every control.
        expect(row.left, 0, reason: why);
        expect(row.right, preset.logicalSize.width, reason: why);
        for (final control in [_source, _search, _filters]) {
          expect(
            row.top,
            greaterThanOrEqualTo(tester.getRect(control).bottom - .01),
            reason: why,
          );
        }
        expect(
          tester.getRect(_clear).left,
          greaterThan(row.right),
          reason: why,
        );
        if (preset == FormFactorPreset.desktop) {
          // By keys focus brings Clear in, along the row.
          await _toChips(tester);
          await press(tester, 'R R R R');
          expectFocus('explore-chips.clear');
        } else {
          await tester.dragFrom(row.center, const Offset(-5000, 0));
        }
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(0), reason: why);
        final clear = tester.getRect(_clear);
        expect(clear.right, lessThanOrEqualTo(row.right), reason: why);
        expect(clear.left, greaterThanOrEqualTo(row.left), reason: why);
      }
    },
  );

  testWidgets(
    'under Reduce Motion, focus brought to Clear scrolls the chip row in one frame',
    (tester) async {
      // On a desktop, in larger text and in Anime mode: a long genre, the year,
      // the rating, the Title Lang chip, which has no stop, then Clear, past the
      // row's end.
      await _pump(
        tester,
        state: _anime(
          filters: const ExploreFilters(genre: _long, year: 2024, rating: 7),
        ),
        preset: FormFactorPreset.desktop,
        size: const Size(640, 800),
        textScale: 1.5,
        reduceMotion: true,
      );
      final position = _rowScroll(tester);
      final row = tester.getRect(find.byType(ExploreChipRow));
      await _toChips(tester);
      expectFocus('explore-chips.genre');
      // Then a wait past the repeat window, inside which a press is part of a
      // run, whose reveal jumps whatever the motion.
      await press(tester, 'R', between: kRepeatWindow * 2);
      await press(tester, 'R', between: kRepeatWindow * 2);
      expectFocus('explore-chips.rating');
      expect(tester.getRect(_clear).right, greaterThan(row.right));
      final before = position.pixels;
      // One press, its one frame, and no time after it: Clear is in.
      await press(tester, 'R', between: Duration.zero);
      expectFocus('explore-chips.clear');
      expect(position.pixels, greaterThan(before));
      final clear = tester.getRect(_clear);
      expect(clear.left, greaterThanOrEqualTo(row.left));
      expect(clear.right, lessThanOrEqualTo(row.right));
      // And nothing is left to glide.
      final at = position.pixels;
      await tester.pumpAndSettle();
      expect(position.pixels, at);
    },
  );

  testWidgets(
    'the header is the group explore-header, entered on Search, and the chips explore-chips on their line under it',
    (tester) async {
      final state = _anime(filters: const ExploreFilters(genre: _action));
      FocusGroup groupOf(String stop) => tester.widget<FocusGroup>(
        find
            .ancestor(of: findStop(stop), matching: find.byType(FocusGroup))
            .first,
      );
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.desktop,
      ]) {
        await _pump(tester, state: state, preset: preset);
        final header = groupOf('explore-filters');
        final chips = groupOf('explore-chips.genre');
        expect(
          [
            header.id,
            header.kind,
            header.entry,
            header.entryStopId,
            header.bandReveal,
          ],
          [
            'explore-header',
            FocusGroupKind.band,
            FocusEntry.first,
            'explore-search',
            const RevealPolicy.pageStart(),
          ],
          reason: preset.name,
        );
        expect(
          [chips.id, chips.kind, chips.entry, chips.bandReveal],
          [
            'explore-chips',
            FocusGroupKind.chips,
            FocusEntry.first,
            const RevealPolicy.pageStart(),
          ],
          reason: preset.name,
        );
      }

      // The arrows go along the line as the eye does, from start to end, and
      // stay at both ends of a TV's.
      for (final (preset, stops) in [
        (
          FormFactorPreset.tv,
          ['explore-source', 'explore-search', 'explore-filters'],
        ),
        (
          FormFactorPreset.desktop,
          ['explore-search', 'explore-filters', 'explore-source'],
        ),
        (
          FormFactorPreset.phoneLandscape,
          ['explore-search', 'explore-filters', 'explore-source'],
        ),
        (
          FormFactorPreset.tabletPortrait,
          ['explore-search', 'explore-filters', 'explore-source'],
        ),
        (
          FormFactorPreset.phonePortrait,
          ['explore-source', 'explore-filters', 'explore-search'],
        ),
      ]) {
        final why = preset.name;
        await _pump(tester, state: state, preset: preset);
        expect(_enter(tester, 'explore-header'), isTrue, reason: why);
        await tester.pump();
        expect(focusedStopId(), 'explore-search', reason: why);
        var at = stops.indexOf('explore-search');
        for (final key in 'LLLRRRRRRLLLLLL'.split('')) {
          await press(tester, key);
          at = (at + (key == 'L' ? -1 : 1)).clamp(0, stops.length - 1);
          expect(focusedStopId(), stops[at], reason: '$why: $key');
        }
      }

      // Off a TV the chips lie between the header's line and the page: Down
      // enters them on the first, and Up goes back to the header.
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        await _pump(tester, state: state, preset: preset);
        expect(_enter(tester, 'explore-header'), isTrue, reason: why);
        await tester.pump();
        await press(tester, 'D');
        expect(focusedStopId(), 'explore-chips.genre', reason: why);
        await press(tester, 'U');
        expect(focusedStopId(), startsWith('explore-'), reason: why);
        expect(
          focusedStopId(),
          isNot(startsWith('explore-chips')),
          reason: why,
        );
      }
    },
  );

  testWidgets('in hi and kn, and right to left', (tester) async {
    final handle = tester.ensureSemantics();
    const french = 'French';
    for (final code in ['hi', 'kn']) {
      final locale = Locale(code);
      final l10n = lookupAppLocalizations(locale);
      await _pump(
        tester,
        state: _tmdb(filters: _all, language: 'fr-FR'),
        locale: locale,
      );
      expect(tester.takeException(), isNull, reason: code);
      expect(_sourceShows(tester), (
        l10n.explore,
        l10n.exploreSourceMovies,
        NfIcons.film,
      ), reason: code);
      expect(
        tester.getSemantics(_source),
        isSemantics(label: l10n.exploreSourceNamed(l10n.exploreSourceMovies)),
        reason: code,
      );
      expect(exploreFiltersShow(tester), (
        3,
        l10n.exploreFiltersActive(3),
      ), reason: code);
      // The Language chip names the language in English, never translated.
      expect(_chips(tester), [
        _drama.name,
        '2024',
        l10n.exploreRatingAtLeast(7),
        l10n.exploreLanguageChip(french),
      ], reason: code);
      expect(
        _heard(tester),
        containsAllInOrder([
          '${_drama.name}, ${l10n.exploreRemoveFilter}',
          '${l10n.exploreLanguageChip(french)}, ${l10n.exploreRemoveFilter}',
        ]),
        reason: code,
      );
      expect(
        find.descendant(of: _clear, matching: find.text(l10n.exploreClear)),
        findsOneWidget,
        reason: code,
      );
      // Anime's Title Lang chip, in English, Romaji and Native.
      for (final (language, word) in [
        (AniListTitleLanguage.english, l10n.english),
        (AniListTitleLanguage.romaji, l10n.exploreTitleRomaji),
        (AniListTitleLanguage.native, l10n.exploreTitleNative),
      ]) {
        await _pump(
          tester,
          state: _anime(titleLanguage: language),
          locale: locale,
        );
        expect(_chips(tester), [
          l10n.exploreTitleLanguageChip(word),
        ], reason: '$code ${language.name}');
      }
    }

    // Right to left: the source at the start, on the right, and what follows it
    // to the left of it, but on a tablet and a desktop Search on the right and the
    // source last, at the left; the chips from the right, Clear last, at their
    // left.
    for (final (preset, order) in [
      (FormFactorPreset.phonePortrait, [_source, _filters, _search]),
      (FormFactorPreset.tabletPortrait, [_search, _filters, _source]),
      (FormFactorPreset.desktop, [_search, _filters, _source]),
      (FormFactorPreset.tv, [_source, _search, _filters]),
    ]) {
      await _pump(
        tester,
        state: _tmdb(filters: _all, language: 'fr-FR'),
        preset: preset,
        locale: const Locale('ar'),
      );
      expect(tester.takeException(), isNull, reason: preset.name);
      final places = [
        for (final control in order) tester.getRect(control).center.dx,
      ];
      expect(
        places,
        [...places]..sort((a, b) => b.compareTo(a)),
        reason: preset.name,
      );
      if (preset.isTv) continue;
      final ends = [
        for (final chip in tester.widgetList<NfInputChip>(
          find.byType(NfInputChip),
        ))
          tester.getRect(find.widgetWithText(NfInputChip, chip.label)).right,
        tester.getRect(_clear).right,
      ];
      expect(
        ends,
        [...ends]..sort((a, b) => b.compareTo(a)),
        reason: preset.name,
      );
    }
    handle.dispose();
  });
}
