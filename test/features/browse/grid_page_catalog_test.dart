// Plan 3S (Task 3S-9): the grid page of an add-on's catalog, from the add-on to
// the screen: the page's controller, the catalog's source and a real Stremio
// runtime over a faked port (stremio_catalog_fakes.dart).
//
// - The header: "Popular · Movies", with the add-on's name and icon.
// - Cards with their years; landscape ones where the first title is one, their
//   skeleton too; four across on a TV.
// - The genres' chips, built as they come into view when there are many.
// - An add-on that is off or gone: the page says so, with the button to the
//   add-ons, which has focus on a TV.
// - The place: over a tab switch, and over a refresh of a list 30 minutes old,
//   also one that is answered from memory before the return's focus has landed.
//
// What every grid page does is grid_page_test.dart's, and what the pager asks
// is catalog_grid_test.dart's. The page is hosted as the shell hosts a screen,
// in the rig's container, and its pictures never answer (SilentCacheManager).
// The goldens skip off Linux; none is committed. Every add-on, its address and
// the key in it are made up. The answers are small: a runtime parses a large
// one in an isolate, which a widget test never sees end.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusMemory,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfChip,
        NfEmptyState,
        NfIcons,
        NfPageHeader,
        NfPosterCard,
        NfPosterGrid,
        NfSkeleton,
        NfWideCard,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show SettingsPage, StremioCatalogGrid, StremioTitle;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, StremioAddon;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        focusedStopId,
        hold,
        press,
        skipGoldens,
        tabTo;
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/kept_lists.dart' show kKeptListMaxAge;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/widgets/addon_icon.dart';
import 'package:skystream/features/browse/browse.dart';

import '../../support/app_golden.dart';
import '../../support/grid_fakes.dart' show settleGridPage;
import '../../support/silent_cache_manager.dart';
import '../../support/stremio_catalog_fakes.dart';
import '../developer/support/fakes.dart';

/// The catalog as a row opens it, under the name the row gave it, and with
/// [genre] in force.
StremioCatalogGrid _catalog({String? genre}) => StremioCatalogGrid(
  addonRefAt('films.test'),
  'movie',
  'top',
  genre: genre,
  name: 'Popular · Movies',
);

/// The add-on, whose catalog takes `skip` and lists [genres].
StremioAddon _films({
  String? logo,
  List<String> genres = const [],
  bool enabled = true,
}) => addonAt(
  'films.test',
  name: 'Films',
  logo: logo,
  enabled: enabled,
  catalogs: [
    catalogOf(
      'movie',
      'top',
      name: 'Popular',
      genres: genres,
      extra: const [
        {'name': 'skip'},
      ],
    ),
  ],
);

final _other = addonAt('other.test', catalogs: [catalogOf('movie', 'top')]);

/// The films `<prefix>1` on, [count] of them, with no picture.
List<Map<String, Object?>> _titles(int count, {String prefix = 'tt'}) => [
  for (var at = 1; at <= count; at++) entryOf('$prefix$at'),
];

/// A catalog's page over its add-on.
final class _Page {
  _Page({
    StremioAddon? addon,
    List<Map<String, Object?>>? entries,
    String? genre,
  }) : _addon = addon ?? _films(),
       target = ValueNotifier(_catalog(genre: genre)) {
    if (entries != null) http.give('films.test movie/top', entries);
  }

  final StremioAddon _addon;

  /// The list the page shows.
  final ValueNotifier<StremioCatalogGrid> target;
  final navigator = FakeNavigator();
  final cache = SilentCacheManager();

  /// Whether the page is in the tree, as it is while its tab shows.
  final shown = ValueNotifier<bool>(true);

  late final rig = CatalogRig(
    addons: [_addon, _other],
    overrides: [
      appNavigatorProvider.overrideWithValue(navigator),
      appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
    ],
  );

  FakeCatalogHttp get http => rig.http;

  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
  }) async {
    addTearDown(target.dispose);
    addTearDown(shown.dispose);
    await pumpAppScreen(
      tester,
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: cache,
        child: ListenableBuilder(
          listenable: Listenable.merge([target, shown]),
          builder: (_, _) => shown.value
              ? GridPage(target: target.value)
              : const SizedBox.expand(),
        ),
      ),
      preset: preset,
      locale: locale,
      container: rig.container,
    );
    await settleGridPage(tester);
  }

  /// A tab switch away, for [time]: the page goes, and its controller with it.
  Future<void> leave(
    WidgetTester tester, {
    Duration time = Duration.zero,
  }) async {
    final routeKey = FocusMemory.routeKeyOf(
      tester.element(find.byType(GridPage)),
    );
    shown.value = false;
    await tester.pump();
    expect(
      rig.container.read(
        gridPageControllerProvider(target.value, routeKey).exists,
      ),
      isFalse,
    );
    await tester.pump(time);
  }

  /// The tab comes back: the page is built anew on its route, and its first
  /// frame drawn.
  Future<void> back(WidgetTester tester) async {
    shown.value = true;
    await tester.pump();
  }
}

/// The card of the title [id]: a poster's or a landscape one.
Finder _cardOf(String id) => find.byWidgetPredicate(
  (widget) => switch (widget) {
    NfPosterCard(:final title) ||
    NfWideCard(:final title) => title == 'Made-up $id',
    _ => false,
  },
  description: 'the card of $id',
);

/// The stop of the title [id]'s card.
String? _stopOf(WidgetTester tester, String id) =>
    switch (tester.widget(_cardOf(id))) {
      NfPosterCard(:final stopId) || NfWideCard(:final stopId) => stopId,
      _ => null,
    };

/// The page's offset.
double _offset(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
    )
    .position
    .pixels;

/// The boxes of the skeleton's cells.
List<Size> _boxes(WidgetTester tester) => [
  for (final box in tester.widgetList<NfSkeleton>(find.byType(NfSkeleton)))
    if (box.height != null) Size(box.width, box.height!),
];

/// The grid's layout across the whole window.
({int columns, double cellWidth, double rowExtent}) _layout(
  WidgetTester tester, {
  required bool landscape,
}) => NfPosterGrid.layoutOf(
  tester.element(find.byType(GridPage)),
  tester.view.physicalSize.width / tester.view.devicePixelRatio,
  landscape: landscape,
);

/// Three hundred genres.
final _manyGenres = [for (var at = 1; at <= 300; at++) 'Genre $at'];

/// The chips built, in view or near it, by their labels.
List<String> _chips(WidgetTester tester) => [
  for (final chip in tester.widgetList<NfChip>(
    find.byType(NfChip, skipOffstage: false),
  ))
    chip.label,
];

const _tv = FormFactorPreset.tv;

void main() {
  setUpAll(loadAppTestFonts);

  // -- The header and the captions -------------------------------------------

  testWidgets(
    "the header is the catalog's title and the add-on's name with its icon, and a card has its years",
    (tester) async {
      const logo = 'https://img.test/films.png';
      final page = _Page(
        addon: _films(logo: logo),
        entries: [
          entryOf('tt1', {'type': 'series', 'releaseInfo': '2021-2024'}),
          entryOf('tt2', {'releaseInfo': '2019'}),
          entryOf('tt3'),
        ],
      );
      await page.pump(tester);
      final header = tester.widget<NfPageHeader>(find.byType(NfPageHeader));
      expect((header.title, header.subtitle), ('Popular · Movies', 'Films'));
      final icon = find.descendant(
        of: find.byType(NfPageHeader),
        matching: find.byType(AddonIcon),
      );
      expect(tester.getSize(icon), const Size.square(16));
      expect(page.cache.askedUrls, [logo]);
      expect(
        [
          for (final card in tester.widgetList<NfPosterCard>(
            find.byType(NfPosterCard),
          ))
            (card.title, card.subtitle),
        ],
        [
          ('Made-up tt1', '2021-2024'),
          ('Made-up tt2', '2019'),
          ('Made-up tt3', null),
        ],
      );

      await tester.tap(_cardOf('tt2'));
      expect(
        page.navigator.targets.single,
        StremioTitle(
          'movie',
          'tt2',
          addonRef: addonRefAt('films.test'),
          name: 'Made-up tt2',
        ),
      );
    },
  );

  // -- Landscape cards -------------------------------------------------------

  for (final (preset, columns) in [
    (FormFactorPreset.phonePortrait, 2),
    (FormFactorPreset.tabletPortrait, 3),
    (FormFactorPreset.desktop, 4),
    (_tv, 4),
  ]) {
    testWidgets(
      'a catalog whose first title is landscape has landscape cards, each with its wide picture, ${preset.name}',
      (tester) async {
        final page = _Page(
          entries: [
            entryOf('tt1', {
              'posterShape': 'landscape',
              'poster': 'https://img.test/1.jpg',
              'background': 'https://img.test/1-wide.jpg',
              'releaseInfo': '2024-',
            }),
            entryOf('tt2', {
              'poster': 'https://img.test/2.jpg',
              'background': 'https://img.test/2-wide.jpg',
            }),
            entryOf('tt3', {'poster': 'https://img.test/3.jpg'}),
            entryOf('tt4'),
            entryOf('tt5'),
          ],
        );
        await page.pump(tester, preset: preset);
        expect(find.byType(NfPosterCard), findsNothing);
        final layout = _layout(tester, landscape: true);
        expect(layout.columns, columns);
        // Each card's art is its cell's, so it decodes no more than it shows.
        final art = Size(layout.cellWidth, layout.cellWidth * 9 / 16);
        final pictures = find.descendant(
          of: find.byType(NfWideCard),
          matching: find.byType(NfArtwork),
        );
        expect(pictures, findsNWidgets(5));
        for (var at = 0; at < 5; at++) {
          final size = tester.getSize(pictures.at(at));
          expect(size.width, closeTo(art.width, 0.01));
          expect(size.height, closeTo(art.height, 0.01));
        }
        expect(
          [
            for (final picture in tester.widgetList<NfArtwork>(pictures))
              (picture.kind, picture.url),
          ],
          [
            (ArtworkKind.card, 'https://img.test/1.jpg'),
            (ArtworkKind.card, 'https://img.test/2-wide.jpg'),
            (ArtworkKind.card, 'https://img.test/3.jpg'),
            (ArtworkKind.card, null),
            (ArtworkKind.card, null),
          ],
        );
        final first = tester.widget<NfWideCard>(_cardOf('tt1'));
        expect((first.stopId, first.order), ('grid.0', 0));
        expect(first.subtitle, '2024-');
        // The first of row 2 under the first of row 1.
        final below = tester.getTopLeft(find.byType(NfWideCard).at(columns));
        final above = tester.getTopLeft(find.byType(NfWideCard).first);
        expect(below.dx, above.dx);
        expect(below.dy - above.dy, closeTo(layout.rowExtent + 16, 0.01));

        await tester.tap(_cardOf('tt1'));
        expect(page.navigator.targets, hasLength(1));
      },
    );
  }

  testWidgets(
    'any other first title makes them posters, a landscape one after it too',
    (tester) async {
      for (final shape in [null, 'poster', 'square']) {
        final page = _Page(
          entries: [
            entryOf('tt1', {'posterShape': ?shape}),
            entryOf('tt2', {
              'posterShape': 'landscape',
              'poster': 'https://img.test/2.jpg',
              'background': 'https://img.test/2-wide.jpg',
            }),
          ],
        );
        await page.pump(tester);
        expect(find.byType(NfWideCard), findsNothing, reason: '$shape');
        expect(find.byType(NfPosterCard), findsNWidgets(2), reason: '$shape');
        expect(page.cache.askedUrls, [
          'https://img.test/2.jpg',
        ], reason: '$shape');
      }
    },
  );

  testWidgets(
    'the cells of a list that loads are posters, and after a landscape list landscape ones',
    (tester) async {
      final page = _Page(addon: _films(genres: ['Drama', 'Comedy']));
      page.http
        ..hold('films.test movie/top')
        ..hold('films.test movie/top genre=Drama')
        ..hold('films.test movie/top genre=Comedy');
      await page.pump(tester);
      final poster = _layout(tester, landscape: false);
      final wide = _layout(tester, landscape: true);
      expect(_boxes(tester), hasLength(2 * poster.columns));
      expect(_boxes(tester).toSet(), {
        Size(poster.cellWidth, poster.cellWidth * 1.5),
      });

      page.http.last('films.test movie/top').answer([
        entryOf('tt1', {'posterShape': 'landscape'}),
        entryOf('tt2'),
      ]);
      await settleGridPage(tester);
      final cards = [
        tester.getTopLeft(_cardOf('tt1')),
        tester.getTopLeft(_cardOf('tt2')),
      ];
      await tester.tap(find.widgetWithText(NfChip, 'Drama'));
      await settleGridPage(tester);
      expect(_boxes(tester), hasLength(2 * wide.columns));
      expect(_boxes(tester).toSet(), {
        Size(wide.cellWidth, wide.cellWidth * 9 / 16),
      });
      // Where the cards were, and where they come.
      final box = find.byWidgetPredicate(
        (widget) => widget is NfSkeleton && widget.height != null,
      );
      expect(
        [for (var at = 0; at < 2; at++) tester.getTopLeft(box.at(at))],
        [
          offsetMoreOrLessEquals(cards[0], epsilon: 0.01),
          offsetMoreOrLessEquals(cards[1], epsilon: 0.01),
        ],
      );

      // An empty list says nothing of the next one's shape.
      page.http.last('films.test movie/top genre=Drama').answer(const []);
      await settleGridPage(tester);
      expect(find.byType(NfEmptyState), findsOneWidget);
      await tester.tap(find.widgetWithText(NfChip, 'Comedy'));
      await settleGridPage(tester);
      expect(_boxes(tester), hasLength(2 * wide.columns));
      page.http.last('films.test movie/top genre=Comedy').answer(const []);
      await settleGridPage(tester);
    },
  );

  testWidgets(
    "a page given another list in place has a poster's cells while that one loads",
    (tester) async {
      final page = _Page(
        entries: [
          entryOf('tt1', {'posterShape': 'landscape'}),
        ],
      );
      page.http.hold('other.test movie/top');
      await page.pump(tester);
      expect(find.byType(NfWideCard), findsOneWidget);
      page.target.value = StremioCatalogGrid(
        addonRefAt('other.test'),
        'movie',
        'top',
      );
      await settleGridPage(tester);
      final poster = _layout(tester, landscape: false);
      expect(_boxes(tester).toSet(), {
        Size(poster.cellWidth, poster.cellWidth * 1.5),
      });
      page.http.last('other.test movie/top').answer(const []);
      await settleGridPage(tester);
    },
  );

  // -- The genres ------------------------------------------------------------

  testWidgets(
    'of 300 genres the row builds the chips in view, more as it scrolls, and one far along loads its list',
    (tester) async {
      // Twelve, as most catalogs have at most, are built at once.
      final short = _Page(
        addon: _films(genres: _manyGenres.sublist(0, 12)),
        entries: _titles(6),
      );
      await short.pump(tester);
      expect(_chips(tester), hasLength(13));
      List<Rect> places() => [
        tester.getRect(find.widgetWithText(NfChip, 'All')),
        tester.getRect(find.widgetWithText(NfChip, 'Genre 1')),
        tester.getRect(_cardOf('tt1')),
      ];
      final ofShort = places();

      final page = _Page(
        addon: _films(genres: _manyGenres),
        entries: _titles(6),
      );
      page.http.give(
        'films.test movie/top genre=Genre 40',
        _titles(2, prefix: 'g'),
      );
      await page.pump(tester);
      final row = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.right,
      );
      expect(_chips(tester).take(3), ['All', 'Genre 1', 'Genre 2']);
      expect(_chips(tester).length, lessThan(12));
      expect(places(), ofShort, reason: 'laid out as the short row is');

      final far = find.widgetWithText(NfChip, 'Genre 40');
      await tester.scrollUntilVisible(far, 300, scrollable: row);
      await tester.pumpAndSettle();
      expect(_chips(tester), isNot(contains('All')));
      expect(_chips(tester).length, lessThan(16));
      await tester.tap(far);
      await settleGridPage(tester);
      expect(page.http.count('films.test movie/top genre=Genre 40'), 1);
      expect(_cardOf('g1'), findsOneWidget);
      expect(tester.widget<NfChip>(far).selected, isTrue);

      // A tab switch keeps the row where it was, the list under its genre: to
      // within the check that All, out of view, has lost to this one.
      final along = tester.getTopLeft(far).dx;
      await page.leave(tester);
      await page.back(tester);
      expect(tester.getTopLeft(far).dx, closeTo(along, 24));
      expect(tester.widget<NfChip>(far).selected, isTrue);
      expect(_cardOf('g1'), findsOneWidget);
    },
  );

  testWidgets(
    'on a TV Right goes on along 300 genres, held too, and the way back up is to the chip left',
    (tester) async {
      final page = _Page(
        addon: _films(genres: _manyGenres),
        entries: _titles(12),
      );
      await page.pump(tester, preset: _tv);
      expectFocus('grid.0');
      await press(tester, 'U');
      expectFocus('grid-filters.0');
      // The focused chip grows past the row.
      expect(
        tester.widget<ListView>(find.byType(ListView)).clipBehavior,
        Clip.none,
      );
      final seen = <String?>[];
      await hold(
        tester,
        'R',
        repeats: 30,
        initialDelay: const Duration(milliseconds: 400),
        wait: (time) async {
          await tester.pump();
          seen.add(focusedStopId());
          await tester.pump(time);
        },
      );
      expect(seen.take(31), [
        for (var at = 1; at <= 31; at++) 'grid-filters.$at',
      ]);
      await tester.pumpAndSettle();
      expectFocus('grid-filters.31');
      expect(_chips(tester).length, lessThan(30));
      final chip = tester.getRect(find.widgetWithText(NfChip, 'Genre 31'));
      expect(chip.left, greaterThanOrEqualTo(0));
      expect(chip.right, lessThanOrEqualTo(960));

      await press(tester, 'D');
      expectFocus('grid.0');
      await press(tester, 'U');
      expectFocus('grid-filters.31');
    },
  );

  testWidgets(
    "a genre longer than the page ends in an ellipsis inside it, and on a TV Right goes on past it",
    (tester) async {
      for (final genres in [
        ['A' * 400, 'Drama'],
        ['A' * 400, ..._manyGenres.sublist(0, 20)],
      ]) {
        for (final preset in [FormFactorPreset.phonePortrait, _tv]) {
          final why = '${preset.name}, ${genres.length} genres';
          final page = _Page(
            addon: _films(genres: genres),
            entries: _titles(12),
          );
          await page.pump(tester, preset: preset);
          expect(
            tester.getSize(find.widgetWithText(NfChip, 'A' * 400)).width,
            lessThan(preset.logicalSize.width),
            reason: why,
          );
          if (preset == _tv) {
            await press(tester, 'U');
            await press(tester, 'R');
            expectFocus('grid-filters.1');
            await press(tester, 'R');
            expectFocus('grid-filters.2');
          }
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    },
  );

  testWidgets('on a TV a far genre whose list is empty keeps focus', (
    tester,
  ) async {
    final page = _Page(
      addon: _films(genres: _manyGenres),
      entries: _titles(12),
    );
    page.http.give('films.test movie/top genre=Genre 25', const []);
    await page.pump(tester, preset: _tv);
    await press(tester, 'U');
    await press(tester, 'R' * 25);
    expectFocus('grid-filters.25');
    await press(tester, 'O');
    await settleGridPage(tester);
    expect(find.byType(NfEmptyState), findsOneWidget);
    expectFocus('grid-filters.25');
  });

  testWidgets(
    'on a TV a grid opened under a far genre with nothing in it has focus on the row',
    (tester) async {
      final page = _Page(
        addon: _films(genres: _manyGenres),
        genre: 'Genre 200',
      );
      page.http.give('films.test movie/top genre=Genre 200', const []);
      await page.pump(tester, preset: _tv);
      expect(find.byType(NfEmptyState), findsOneWidget);
      expect(_chips(tester), isNot(contains('Genre 200')));
      expectFocus('grid-filters.0');
    },
  );

  // -- An add-on that is off or gone -----------------------------------------

  testWidgets(
    "a grid whose add-on is off or gone says so, and its button opens the add-ons' settings",
    (tester) async {
      for (final addons in [
        [_films(enabled: false), _other],
        [_other],
      ]) {
        final page = _Page()..rig.register(addons);
        await page.pump(tester);
        final header = tester.widget<NfPageHeader>(find.byType(NfPageHeader));
        expect((header.title, header.subtitle), ('Popular · Movies', null));
        final state = tester.widget<NfEmptyState>(find.byType(NfEmptyState));
        expect(
          (state.icon, state.title, state.error),
          (NfIcons.puzzle, 'This add-on is off or no longer installed', false),
        );
        await tester.tap(find.widgetWithText(NfButton, 'Manage add-ons'));
        expect(page.navigator.pages, [SettingsPage.stremio]);
        expect(page.http.asked, isEmpty);
      }
    },
  );

  testWidgets(
    'a catalog the add-on no longer has is not available, with no button',
    (tester) async {
      final page = _Page()
        ..rig.register([
          addonAt('films.test', catalogs: [catalogOf('movie', 'new')]),
        ]);
      await page.pump(tester);
      final state = tester.widget<NfEmptyState>(find.byType(NfEmptyState));
      expect((state.title, state.primary), ("This list isn't available", null));
    },
  );

  testWidgets(
    'on a TV the button has focus as the page opens, and when the add-on goes while a card or a chip has it',
    (tester) async {
      final gone = _Page()..rig.register([_other]);
      await gone.pump(tester, preset: _tv);
      expectFocus('grid-addons');
      await press(tester, 'O');
      expect(gone.navigator.pages, [SettingsPage.stremio]);

      for (final (keys, left) in [
        ('RRD', 'grid.8'),
        ('RU', 'grid-filters.0'),
      ]) {
        final page = _Page(
          addon: _films(genres: ['Drama']),
          entries: _titles(12),
        );
        await page.pump(tester, preset: _tv);
        await press(tester, keys);
        expectFocus(left);
        page.rig.register([_other]);
        await settleGridPage(tester);
        expect(find.byType(NfEmptyState), findsOneWidget);
        expect(focusedStopId(), 'grid-addons', reason: 'from $left');
      }
    },
  );

  testWidgets(
    'on a TV, back from the add-ons, the button has focus while the add-on is off, and the first title once it is on',
    (tester) async {
      final page = _Page(
        addon: _films(genres: ['Drama'], enabled: false),
        entries: _titles(12),
      );
      await page.pump(tester, preset: _tv);
      await press(tester, 'O');
      expect(page.navigator.pages, [SettingsPage.stremio]);
      await page.leave(tester);
      await page.back(tester);
      await settleGridPage(tester);
      expectFocus('grid-addons');

      await page.leave(tester);
      page.rig.register([
        _films(genres: ['Drama']),
        _other,
      ]);
      await page.back(tester);
      await settleGridPage(tester);
      expect(_cardOf('tt1'), findsOneWidget);
      expectFocus('grid.0');
    },
  );

  testWidgets(
    'while the add-on registers the page loads under the name it was opened by, and then lists the catalog',
    (tester) async {
      final page = _Page(entries: _titles(12));
      page.rig
        ..register(const [])
        ..view(pending: ['films.test']);
      await page.pump(tester, preset: _tv);
      final header = tester.widget<NfPageHeader>(find.byType(NfPageHeader));
      expect((header.title, header.subtitle), ('Popular · Movies', null));
      expect(_boxes(tester), isNotEmpty);
      expect(page.http.asked, isEmpty);

      page.rig
        ..register([_films(), _other])
        ..view();
      await settleGridPage(tester);
      expect(_cardOf('tt12'), findsOneWidget);
      expectFocus('grid.0');
    },
  );

  // -- The place -------------------------------------------------------------

  testWidgets(
    'a tab switch keeps the place, and the next page is asked where the list went on',
    (tester) async {
      final page = _Page(entries: _titles(30));
      page.http
        ..give('films.test movie/top skip=30', _titles(30, prefix: 'b'))
        ..give('films.test movie/top skip=60', _titles(3, prefix: 'c'));
      await page.pump(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
      await settleGridPage(tester);
      final offset = _offset(tester);
      final asked = page.http.asked.length;
      expect(offset, greaterThan(0));
      expect(page.http.asked.last, 'films.test movie/top skip=30');

      await page.leave(tester, time: const Duration(minutes: 5));
      await page.back(tester);
      expect(_offset(tester), offset);
      await settleGridPage(tester);
      expect(page.http.asked, hasLength(asked));
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -3000),
        4000,
      );
      await tester.pumpAndSettle();
      expect(page.http.asked[asked], 'films.test movie/top skip=60');
      expect(_cardOf('c3'), findsOneWidget);
    },
  );

  for (final fromMemory in [false, true]) {
    final when = fromMemory
        ? ', answered from memory before focus lands'
        : ', answered a while after';
    testWidgets(
      'on a TV the return to a list 30 minutes old keeps the card and the place over its refresh$when',
      (tester) async {
        final page = _Page(entries: _titles(40));
        await page.pump(tester, preset: _tv);
        await press(tester, 'DDDR');
        expectFocus('grid.19');
        await tester.pumpAndSettle();
        final offset = _offset(tester);
        expect(offset, greaterThan(0));

        Future<void> comeBack(
          List<Map<String, Object?>> answer, {
          required String onto,
        }) async {
          await page.leave(
            tester,
            time: kKeptListMaxAge + const Duration(minutes: 1),
          );
          final asked = page.http.count('films.test movie/top');
          if (fromMemory) {
            // The catalog's row in Explore asked it a moment ago.
            page.http.give('films.test movie/top', answer);
            final addon = page.rig.runtime.enabledAddons.first;
            await page.rig.runtime.catalogPage(
              addon,
              addon.manifest!.catalogs.first,
              scope: CallScope(),
            );
            await page.back(tester);
          } else {
            page.http.hold('films.test movie/top');
            await page.back(tester);
            await tester.pumpAndSettle();
            expectFocus(_stopOf(tester, 'tt20')!);
            page.http.last('films.test movie/top').answer(answer);
          }
          await settleGridPage(tester);
          await tester.pumpAndSettle();
          expect(page.http.count('films.test movie/top'), asked + 1);
          expect(_stopOf(tester, 'tt20'), onto);
          expectFocus(onto);
        }

        // The same titles: the same card, and nothing has moved.
        await comeBack(_titles(40), onto: 'grid.19');
        expect(_offset(tester), offset);
        // Two rows of new ones before them: the card's title, two rows down.
        await comeBack([
          ..._titles(12, prefix: 'new'),
          ..._titles(28),
        ], onto: 'grid.31');
        expect(_offset(tester), greaterThan(offset));
      },
    );
  }

  testWidgets(
    'off a TV that return keeps the offset, and gives nothing focus',
    (tester) async {
      final page = _Page(entries: _titles(40));
      await page.pump(tester, preset: FormFactorPreset.desktop);
      await tabTo(tester, 'grid.11');
      await tester.pumpAndSettle();
      final offset = _offset(tester);
      await page.leave(
        tester,
        time: kKeptListMaxAge + const Duration(minutes: 1),
      );
      page.http.give('films.test movie/top', [
        ..._titles(5, prefix: 'new'),
        ..._titles(35),
      ]);
      await page.back(tester);
      await settleGridPage(tester);
      expect(_stopOf(tester, 'tt12'), 'grid.16');
      expect(_offset(tester), offset);
      expect(focusedStopId(), isNull);
    },
  );

  // -- Goldens ---------------------------------------------------------------

  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final (shape, preset) in [
      ('poster', FormFactorPreset.phonePortrait),
      ('poster', FormFactorPreset.tabletPortrait),
      ('poster', FormFactorPreset.desktop),
      ('poster', _tv),
      ('landscape', FormFactorPreset.phonePortrait),
      ('landscape', _tv),
    ]) {
      testWidgets("golden: an add-on's catalog, $shape, ${preset.name}, $dir", (
        tester,
      ) async {
        final page = _Page(
          addon: _films(
            genres: const [
              'Action',
              'Adventure',
              'Animation',
              'Comedy',
              'Crime',
              'Drama',
            ],
          ),
          entries: [
            for (var at = 1; at <= 40; at++)
              entryOf('tt$at', {
                'posterShape': shape,
                'releaseInfo': at.isEven ? '${2000 + at}-' : '${2000 + at}',
              }),
          ],
        );
        await page.pump(tester, preset: preset, locale: locale);
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(GridPage),
          matchesGoldenFile(
            'goldens/catalog_grid_${shape}_${preset.name}_$dir.png',
          ),
        );
      }, skip: skipGoldens);
    }
  }
}
