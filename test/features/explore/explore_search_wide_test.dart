// Explore's search in a wide window (the owner, 27 December 2026): where its field
// stands, what shows before a person types, the results as they do, the wide first
// card and its logo, the keys, Back, and a window that crosses 760 dp.
//
// Every case runs the app's real router, as explore_search_page_test.dart. Every
// title, word and address is made up.
library;

import 'dart:async' show Completer, StreamController;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, FileResponse;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfArtworkScope,
        NfChip,
        NfContext,
        NfPosterCard,
        NfSkeleton,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show AppDestination, MultimediaContentType, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/browse/bookmark_toggle.dart'
    show BookmarkToggle, bookmarkToggleProvider;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/grid_source.dart' show GridFetchFailed;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_row_titles.dart'
    show exploreTmdbRowTitleOf;
import 'package:skystream/common/metadata/explore_words.dart'
    show ExploreMode, kExploreTmdbRows;
import 'package:skystream/features/explore/application/explore_search_logo.dart';
import 'package:skystream/features/explore/presentation/explore_search_lead.dart';
import 'package:skystream/features/explore/presentation/explore_search_wide.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart' show pumpAppScreen;
import '../../support/grid_fakes.dart';
import 'support/explore_fakes.dart';
import 'support/explore_search_rig.dart';

final _en = lookupAppLocalizations(const Locale('en'));

const _desktop = FormFactorPreset.desktop;

/// The windows of the wide form, and how many posters a line of each has.
const _windows = [
  (_desktop, Size(760, 620), 4),
  (_desktop, Size(1280, 720), 6),
  (_desktop, Size(1728, 1000), 8),
  (_desktop, Size(3440, 1440), 17),
  (FormFactorPreset.tabletPortrait, Size(834, 1194), 5),
  (FormFactorPreset.tabletLandscape, Size(1194, 834), 7),
  (FormFactorPreset.phoneLandscape, Size(844, 390), 6),
];

final Finder _first = findStop('explore-search-grid.0');
final Finder _lead = find.byType(ExploreSearchLead);

/// Titles, the first with a wide picture, as TMDB lists them.
List<BrowseItem> _found(int count, {String name = 'Harbor', String? logo}) => [
  BrowseItem(
    title: name,
    target: const TmdbTitle(TmdbKind.tv, 7),
    posterUrl: 'https://img.test/poster/7.jpg',
    backdropUrl: 'https://img.test/wide/7.jpg',
    logoUrl: logo,
    type: MultimediaContentType.series,
    year: 2026,
    score: 7.8,
  ),
  ...gridItems(count - 1, from: 1),
];

/// Explore with its first and its third row loaded.
List<Override> _loaded() => [
  exploreFeedProvider.overrideWith(
    () => FixedExploreFeed(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          rows: {0: exploreTmdbRow(20), 2: exploreTmdbRow(20, from: 100)},
        ),
      ),
    ),
  ),
];

/// No logo is asked for, but what a case says.
Override _logos(Future<String?> Function(TmdbTitle title) answer) =>
    exploreSearchLogoProvider.overrideWith((ref, title) => answer(title));

Future<SearchRig> _open(
  WidgetTester tester, {
  FormFactorPreset preset = _desktop,
  Size size = const Size(1280, 720),
  List<String> recents = const [],
  String mode = 'tmdb',
  TextDirection textDirection = TextDirection.ltr,
  List<Override>? overrides,
}) => openSearch(
  tester,
  preset: preset,
  size: size,
  recents: recents,
  mode: mode,
  textDirection: textDirection,
  pictures: _NoPictures(),
  overrides: [
    ..._loaded(),
    bookmarkStoreProvider.overrideWithValue(_NoBookmarks()),
    ...overrides ?? [_logos((_) async => null)],
  ],
);

/// Pictures that never come.
final class _NoPictures extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => StreamController<FileResponse>().stream;
}

/// The bookmarks: none was made from any address. A watch's cancel hands back no
/// future, so the menu's one read ends in fake time.
final class _NoBookmarks extends Fake implements BookmarkStore {
  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    late final StreamController<Bookmark?> out;
    return (out = StreamController(onListen: () => out.add(null))).stream;
  }
}

/// [BookmarkToggle], faked: it notes what each add runs under, and answers it as the
/// case completes [answer].
final class _Toggle implements BookmarkToggle {
  final scopes = <CallScope>[];
  final answer = Completer<bool>();

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) {
    scopes.add(scope);
    return answer.future;
  }

  @override
  Future<void> remove(Bookmark bookmark) async {}
}

Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

/// How many titles' cards lie on the line of [finder]'s first, and their left edges.
Set<double> _columnsOf(WidgetTester tester, String group) => {
  for (final element in find.byType(NfPosterCard).evaluate())
    if ((element.widget as NfPosterCard).stopId?.startsWith('$group.') ?? false)
      tester.getTopLeft(find.byElementPredicate((e) => e == element)).dx,
};

void main() {
  testWidgets(
    "the field stands in the middle of the shell's pill's line, as high as "
    'that and 720 dp wide at the most, with Back where every page has it',
    (tester) async {
      for (final (preset, size, _) in _windows) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${size.width} ${direction.name}';
          final search = await _open(
            tester,
            preset: preset,
            size: size,
            textDirection: direction,
          );
          final field = tester.getRect(findStop('search-field'));
          final back = tester.getRect(findStop('explore-search-back'));
          expect(field.center.dx, closeTo(size.width / 2, 1), reason: why);
          expect(field.width, lessThanOrEqualTo(720), reason: why);
          expect(field.height, size.width >= 1200 ? 56 : 52, reason: why);
          expect(field.center.dy, closeTo(back.center.dy, .5), reason: why);
          expect(field.overlaps(back), isFalse, reason: why);
          if (size.width >= 1200) expect(field.width, 720, reason: why);

          // It stays there with its results.
          await tester.enterText(searchField, 'harbor');
          await search.pressSearch();
          await search.answer('harbor', gridItems(30));
          expect(tester.getRect(findStop('search-field')), field, reason: why);
          expect(tester.takeException(), isNull, reason: why);
          await _done(tester);
        }
      }
    },
  );

  testWidgets("beside a notch the field's middle is the window's", (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      await _open(
        tester,
        preset: FormFactorPreset.phoneLandscape,
        size: const Size(844, 390),
        textDirection: direction,
      );
      tester.view.viewPadding = FakeViewPadding(
        left: 47 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(findStop('search-field')).dx,
        closeTo(422, .5),
        reason: direction.name,
      );
      await _done(tester);
      tester.view.resetViewPadding();
    }
  });

  group('before a person types', () {
    testWidgets(
      "the recent searches are chips, and Explore's loaded rows a line "
      'each over the whole width; nothing is asked for',
      (tester) async {
        for (final (preset, size, columns) in _windows) {
          final why = '${preset.name} ${size.width}';
          final search = await _open(
            tester,
            preset: preset,
            size: size,
            recents: ['harbor', 'meadow'],
          );
          expect(find.text(_en.recentSearches), findsOneWidget, reason: why);
          expect(find.byType(NfChip), findsNWidgets(2), reason: why);
          expect(
            find.text(_en.searchClearRecents),
            findsOneWidget,
            reason: why,
          );
          expect(
            find.text(
              exploreTmdbRowTitleOf(kExploreTmdbRows[0], _en, narrowed: false),
            ),
            findsOneWidget,
            reason: why,
          );
          final cards = _columnsOf(tester, 'explore-search-row.0');
          expect(cards, hasLength(columns), reason: why);
          expect(search.targets, isEmpty, reason: why);
          expect(search.suggester.asks, isEmpty, reason: why);
          await _done(tester);
        }
      },
    );

    testWidgets('a chip searches for its words, and Clear asks first', (
      tester,
    ) async {
      final search = await _open(tester, recents: ['harbor', 'meadow']);
      await tester.tap(findStop('explore-search-recents.clear'));
      await tester.pumpAndSettle();
      expect(find.text(_en.searchClearRecentsTitle), findsOneWidget);
      await search.systemBack();
      expect(search.history.entries, ['harbor', 'meadow']);
      expect(find.byType(NfChip), findsNWidgets(2));

      await tester.tap(findStop('explore-search-recents.1'));
      await tester.pump();
      expect(typedIn(tester), 'meadow');
      expect(search.targets.single.query, 'meadow');
      expect(search.history.entries, ['meadow', 'harbor']);
    });

    testWidgets('a confirmed Clear leaves the rows, with focus in the field', (
      tester,
    ) async {
      final search = await _open(tester, recents: ['harbor']);
      await tester.tap(findStop('explore-search-recents.clear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.searchClearRecents).last);
      await tester.pumpAndSettle();
      expect(search.history.entries, isEmpty);
      expect(find.text(_en.recentSearches), findsNothing);
      expect(findStop('explore-search-row.0.0'), findsOneWidget);
      expect(fieldHasFocus(tester), isTrue);
    });

    testWidgets('under touch Clear brings up no keyboard', (tester) async {
      final search = await _open(
        tester,
        preset: FormFactorPreset.tabletPortrait,
        size: const Size(834, 1194),
        recents: ['harbor'],
      );
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(findStop('explore-search-recents.clear'));
      await tester.pumpAndSettle();
      expect(find.text(_en.searchClearRecentsTitle), findsOneWidget);
      await search.systemBack();
      expect(fieldHasFocus(tester), isFalse);
    });

    testWidgets('a scroll builds no card again', (tester) async {
      await _open(tester);
      final card = find.byWidgetPredicate(
        (widget) =>
            widget is NfPosterCard && widget.stopId == 'explore-search-row.0.1',
      );
      final before = tester.widget(card);
      final top = tester.getTopLeft(card).dy;
      await tester.drag(
        find.byType(ExploreSearchStart),
        const Offset(0, -60),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(tester.getTopLeft(card).dy, lessThan(top));
      expect(tester.widget(card), same(before));
    });

    testWidgets("a card's menu still opens its title once a search began", (
      tester,
    ) async {
      final search = await _open(tester);
      await tester.enterText(searchField, 'harbor');
      await tester.tap(
        findStop('explore-search-row.0.1'),
        buttons: kSecondaryButton,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(_en.viewDetailsAction), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));
      expect(search.targets.single.query, 'harbor');
      expect(find.byType(ExploreSearchStart), findsNothing);
      await tester.tap(find.text(_en.viewDetailsAction));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(TitleScreen), findsOneWidget);
    });

    testWidgets("a row's title opens, and is no search", (tester) async {
      final search = await _open(tester);
      await tester.tap(findStop('explore-search-row.0.1'));
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      expect(search.history.added, isEmpty);
      await search.systemBack();
      expect(findStop('explore-search-row.0.1'), findsOneWidget);
    });

    testWidgets("over another source than Explore's there are no rows", (
      tester,
    ) async {
      await _open(tester, mode: 'anime', recents: ['harbor']);
      expect(find.byType(NfChip), findsOneWidget);
      expect(find.byType(NfPosterCard).hitTestable(), findsNothing);
    });
  });

  group('while a person types', () {
    testWidgets(
      'the results come as they pause, and stay until the next are there',
      (tester) async {
        final search = await _open(tester);
        await search.type('harbor');
        expect(search.targets.single.query, 'harbor');
        expect(search.suggester.asks, isEmpty);
        expect(find.byType(NfSkeleton), findsWidgets);
        await search.answer('harbor', gridItems(30));
        expect(find.text('Title 0'), findsOneWidget);
        expect(_columnsOf(tester, 'explore-search-grid'), hasLength(6));

        await search.type('harbor li');
        expect(search.targets.last.query, 'harbor li');
        expect(find.text('Title 0'), findsOneWidget);
        expect(find.byType(NfSkeleton), findsNothing);
        await search.answer('harbor li', gridItems(3, from: 50));
        expect(find.text('Title 0'), findsNothing);
        expect(find.text('Title 50'), findsOneWidget);
        expect(search.history.added, isEmpty);
        expect(fieldHasFocus(tester), isTrue);

        // Nothing found, and a failure, take their place too.
        await search.type('harbor lim');
        await search.answer('harbor lim', const []);
        expect(find.text(_en.exploreSearchNone), findsOneWidget);
        await search.type('harbor lime');
        expect(find.text(_en.exploreSearchNone), findsOneWidget);
        search.sources['harbor lime']!.fetches.last.fail(
          const GridFetchFailed(FailureReason.other),
        );
        await settleGridPage(tester);
        expect(findStop('explore-search-retry'), findsOneWidget);
        expect(fieldHasFocus(tester), isTrue);

        // The × empties the field, and the start is back.
        await tester.enterText(searchField, '');
        await tester.pumpAndSettle();
        expect(findStop('explore-search-row.0.0'), findsOneWidget);
      },
    );

    testWidgets('an answer that comes after more letters is not shown', (
      tester,
    ) async {
      final search = await _open(tester);
      await search.type('harbor');
      final late = search.sources['harbor']!.fetches.last;
      await search.type('meadow');
      await search.answer('meadow', gridItems(3, from: 50));
      late.answer(gridItems(3));
      await settleGridPage(tester);
      expect(find.text('Title 50'), findsOneWidget);
      expect(find.text('Title 0'), findsNothing);
    });

    testWidgets(
      "results that land under a card's menu wait until it has closed",
      (tester) async {
        final search = await _open(tester);
        await search.type('harbor');
        await search.answer('harbor', gridItems(9));
        for (final picks in [false, true]) {
          final next = picks ? 'harbor lig' : 'harbor li';
          await search.type(next);
          await tester.longPress(findStop('explore-search-grid.1'));
          await tester.pumpAndSettle();
          final old = picks ? 'Title 51' : 'Title 1';
          await search.answer(next, gridItems(9, from: picks ? 100 : 50));
          expect(find.text(old), findsWidgets, reason: 'the menu is open');
          expect(find.text(_en.viewDetailsAction), findsOneWidget);
          if (picks) {
            await tester.tap(find.text(_en.viewDetailsAction));
            await tester.pumpAndSettle();
            expect(find.byType(TitleScreen), findsOneWidget);
            expect(search.history.added, [old]);
            await search.systemBack();
            expect(find.text('Title 101'), findsOneWidget);
          } else {
            await search.systemBack();
            expect(find.text('Title 51'), findsOneWidget);
          }
          expect(find.text(old), findsNothing);
        }
      },
    );

    testWidgets(
      'a bookmark that is being added goes on as other results come',
      (tester) async {
        final toggle = _Toggle();
        final search = await _open(
          tester,
          overrides: [
            _logos((_) async => null),
            bookmarkToggleProvider.overrideWithValue(toggle),
          ],
        );
        await search.type('harbor');
        await search.answer('harbor', _found(9));
        await tester.longPress(_first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(_en.addToBookmarks));
        await tester.pumpAndSettle();
        await search.type('meadow');
        await search.answer('meadow', gridItems(9));
        expect(_lead, findsNothing);
        expect(toggle.scopes.single.isCancelled, isFalse);
        toggle.answer.complete(true);
        // It is said after the next frame, and drawn in the one after that.
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(find.text(_en.bookmarkAdded), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );

    testWidgets('a first page with nothing to show asks for the next one', (
      tester,
    ) async {
      final search = await _open(tester);
      await search.type('harbor');
      await search.answer('harbor', gridItems(9));
      await search.type('meadow');
      await search.answer('meadow', const [], more: true);
      expect(find.text('Title 1'), findsOneWidget);
      expect(search.sources['meadow']!.fetches, hasLength(2));
      await search.answer('meadow', gridItems(9, from: 50));
      expect(find.text('Title 1'), findsNothing);
      expect(find.text('Title 51'), findsOneWidget);
    });

    testWidgets('a result that opens is remembered by its name', (
      tester,
    ) async {
      final search = await _open(tester);
      await search.type('har');
      await search.answer('har', gridItems(3));
      await tester.tap(findStop('explore-search-grid.1'));
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      expect(search.history.added, ['Title 1']);
      await search.systemBack();
      expect(find.text('Title 1'), findsOneWidget);
      expect(typedIn(tester), 'har');
    });
  });

  group('the first card', () {
    testWidgets(
      'with a wide picture lies over three columns, its art as high as the '
      "posters'; its words say what it is",
      (tester) async {
        for (final (preset, size, columns) in _windows) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${size.width} ${direction.name}';
            final search = await _open(
              tester,
              preset: preset,
              size: size,
              textDirection: direction,
            );
            await search.type('harbor');
            await search.answer('harbor', _found(40));
            final lead = tester.getRect(_first);
            final next = tester.getRect(findStop('explore-search-grid.1'));
            final gap = tester.element(searchField).nf.sizes.railGapPoster;
            expect(
              lead.width,
              closeTo(3 * next.width + 2 * gap, .5),
              reason: why,
            );
            expect(lead.height, closeTo(1.5 * next.width, .5), reason: why);
            expect(lead.top, next.top, reason: why);
            expect(
              _columnsOf(tester, 'explore-search-grid'),
              hasLength(columns),
              reason: why,
            );
            for (final text in ['Harbor', '2026', '7.8', _en.homeMoreInfo]) {
              expect(
                find.descendant(
                  of: _lead,
                  // A name can stand between marks of its own direction.
                  matching: find.textContaining(text),
                ),
                direction == TextDirection.ltr || text != _en.homeMoreInfo
                    ? findsOneWidget
                    : anything,
                reason: '$why: $text',
              );
            }
            expect(tester.takeException(), isNull, reason: why);
            await _done(tester);
          }
        }
      },
    );

    testWidgets('without one is a poster like the others', (tester) async {
      final search = await _open(tester);
      await search.type('harbor');
      await search.answer('harbor', gridItems(9));
      expect(_lead, findsNothing);
      expect(
        tester.getSize(_first),
        tester.getSize(findStop('explore-search-grid.1')),
      );
    });

    testWidgets('is one button, with a menu, that opens its title', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final search = await _open(tester);
      await search.type('harbor');
      await search.answer('harbor', _found(9));
      expect(
        find.bySemanticsLabel(
          'Harbor, ${_en.series}, 2026, ${_en.exploreRated('7.8')}',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(_en.homeMoreInfo), findsNothing);
      await tester.longPress(_first);
      await tester.pumpAndSettle();
      expect(find.text(_en.viewDetailsAction), findsOneWidget);
      await search.systemBack();
      await tester.tap(
        find.descendant(of: _lead, matching: find.text(_en.homeMoreInfo)),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      expect(search.history.added, ['Harbor']);
      semantics.dispose();
    });

    testWidgets(
      "asks for its logo once the results are the text's, and keeps the "
      'one it has while more is typed',
      (tester) async {
        final asked = <int>[];
        final answer = Completer<String?>();
        final search = await _open(
          tester,
          overrides: [
            _logos((title) {
              asked.add(title.id);
              return answer.future;
            }),
          ],
        );
        Finder logo() => find.descendant(
          of: _lead,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is NfArtwork &&
                widget.url == 'https://img.test/logo.png',
            skipOffstage: false,
          ),
          skipOffstage: false,
        );

        await tester.enterText(searchField, 'harbor');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.enterText(searchField, 'harbor l');
        await search.answer('harbor', _found(9));
        expect(_lead, findsOneWidget);
        expect(asked, isEmpty, reason: 'more was typed');

        await tester.enterText(searchField, 'harbor');
        await tester.pump();
        expect(asked, [7]);
        final name = find.descendant(of: _lead, matching: find.text('Harbor'));
        final at = tester.getRect(name);
        answer.complete('https://img.test/logo.png');
        await tester.pump();
        await tester.pump();
        expect(logo(), findsOneWidget);
        expect(
          tester.getRect(name),
          at,
          reason: 'the name until its picture is there',
        );

        await tester.enterText(searchField, 'harbor l');
        await tester.pump();
        expect(logo(), findsOneWidget);
      },
    );

    testWidgets('shows its logo whole, whatever its size', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final scale in [1.0, 1.4, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        for (final (preset, size, _) in _windows) {
          final search = await _open(tester, preset: preset, size: size);
          await search.type('harbor');
          await search.answer(
            'harbor',
            _found(9, logo: 'https://img.test/own.png'),
          );
          final logo = find.descendant(
            of: _lead,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is NfArtwork && widget.kind == ArtworkKind.logo,
              skipOffstage: false,
            ),
            skipOffstage: false,
          );
          final place = tester.getRect(
            find.ancestor(of: logo, matching: find.byType(Stack)).first,
          );
          final at = tester.getRect(logo);
          final why = '${preset.name} ${size.width} $scale';
          expect(place.expandToInclude(at), place, reason: why);
          expect(at.height, greaterThan(24), reason: why);
          await _done(tester);
        }
      }
    });

    testWidgets('that brings its own logo asks for none', (tester) async {
      final asked = <int>[];
      final search = await _open(
        tester,
        overrides: [
          _logos((title) async {
            asked.add(title.id);
            return null;
          }),
        ],
      );
      await search.type('harbor');
      await search.answer(
        'harbor',
        _found(9, logo: 'https://img.test/own.png'),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(asked, isEmpty);
    });

    testWidgets("of a list loaded again takes the new title's logo", (
      tester,
    ) async {
      final rests = Provider((ref) => true);
      final item = ValueNotifier(_found(1).single);
      addTearDown(item.dispose);
      await pumpAppScreen(
        tester,
        ValueListenableBuilder(
          valueListenable: item,
          builder: (context, item, _) => ExploreSearchLead(
            item: item,
            width: 600,
            height: 264,
            rests: rests,
            onOpen: () {},
            onOptions: (_) {},
            stopId: 'grid.0',
          ),
        ),
        preset: _desktop,
        around: (navigator) => NfArtworkScope(
          resolver: const PassThroughArtworkUrlResolver(),
          cacheManager: _NoPictures(),
          child: navigator,
        ),
        overrides: [
          _logos((title) async => 'https://img.test/logo/${title.id}.png'),
        ],
      );
      await tester.pump();
      String? logo() => tester
          .widgetList<NfArtwork>(find.byType(NfArtwork, skipOffstage: false))
          .last
          .url;
      expect(logo(), 'https://img.test/logo/7.png');

      item.value = const BrowseItem(
        title: 'Meadow',
        target: TmdbTitle(TmdbKind.movie, 8),
        backdropUrl: 'https://img.test/wide/8.jpg',
      );
      await tester.pump();
      await tester.pump();
      expect(logo(), 'https://img.test/logo/8.png');
    });
  });

  group('with keys', () {
    testWidgets(
      'Enter puts focus on the first result, now or as it lands, and Up '
      'goes back to the field',
      (tester) async {
        final search = await _open(tester);
        search.keys = true;
        await tester.enterText(searchField, 'harbor');
        await search.pressSearch();
        expectFocus('search-field');
        expect(search.history.added, ['harbor']);
        await search.answer('harbor', _found(40));
        await tester.pumpAndSettle();
        expectFocus('explore-search-grid.0');

        await press(tester, 'R');
        await tester.pumpAndSettle();
        expectFocus('explore-search-grid.1');
        await press(tester, 'D');
        await tester.pumpAndSettle();
        // The place under it, two further on than in a plain grid.
        expectFocus('explore-search-grid.7');
        await press(tester, 'U');
        await tester.pumpAndSettle();
        expectFocus('explore-search-grid.1');
        await press(tester, 'U');
        await tester.pumpAndSettle();
        expectFocus('search-field');

        // The same words again: the first result at once.
        await search.pressSearch();
        await tester.pumpAndSettle();
        expectFocus('explore-search-grid.0');
      },
    );

    testWidgets(
      'a key pressed before the results land leaves focus where it goes',
      (tester) async {
        final search = await _open(tester);
        search.keys = true;
        await tester.enterText(searchField, 'harbor');
        await search.pressSearch();
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await search.answer('harbor', _found(9));
        await tester.pumpAndSettle();
        expectFocus('search-field');
      },
    );

    testWidgets(
      'Enter goes to Retry after a failure, and stays where nothing was '
      'found',
      (tester) async {
        final search = await _open(tester);
        search.keys = true;
        await tester.enterText(searchField, 'harbor');
        await search.pressSearch();
        search.sources['harbor']!.fetches.last.fail(
          const GridFetchFailed(FailureReason.other),
        );
        await settleGridPage(tester);
        await tester.pumpAndSettle();
        expectFocus('explore-search-retry');

        await tester.enterText(searchField, 'meadow');
        await search.pressSearch();
        await search.answer('meadow', const []);
        await tester.pumpAndSettle();
        expectFocus('search-field');
      },
    );

    testWidgets(
      'Down goes from the field over the chips into the rows, and Up the '
      'same way back',
      (tester) async {
        await _open(tester, recents: ['harbor', 'meadow']);
        expectFocus('search-field');
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(focusedStopId(), startsWith('explore-search-recents.'));
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(focusedStopId(), startsWith('explore-search-row.0.'));
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(focusedStopId(), startsWith('explore-search-row.2.'));
        await press(tester, 'U');
        await press(tester, 'U');
        await press(tester, 'U');
        await tester.pumpAndSettle();
        expectFocus('search-field');
      },
    );

    testWidgets('results that change under the focus keep it on the first', (
      tester,
    ) async {
      final search = await _open(tester);
      await search.type('harbor');
      await search.answer('harbor', gridItems(30));
      await tester.enterText(searchField, 'harbor li');
      await press(tester, 'D');
      await press(tester, 'R');
      expect(focusedStopId(), startsWith('explore-search-grid.'));
      await tester.pump(const Duration(milliseconds: 350));
      await search.answer('harbor li', gridItems(30, from: 50));
      await tester.pumpAndSettle();
      expectFocus('explore-search-grid.0');
    });
  });

  testWidgets('Back leaves at once, with results and more letters typed', (
    tester,
  ) async {
    final search = await _open(tester);
    await search.type('harbor');
    await search.answer('harbor', gridItems(9));
    await search.type('harbor li');
    await search.systemBack();
    expect(search.app.location, '/explore');
  });

  testWidgets('a tab switch keeps the text, the results and their place', (
    tester,
  ) async {
    final search = await _open(tester);
    await search.type('harbor');
    await search.answer('harbor', _found(60));
    await tester.drag(searchGrid, const Offset(0, -700));
    await tester.pumpAndSettle();
    final offset = gridOffset(tester);
    expect(offset, greaterThan(300));
    await search.goTab(AppDestination.library);
    await search.goTab(AppDestination.explore);
    expect(typedIn(tester), 'harbor');
    expect(gridOffset(tester), offset);
    expect(search.sources['harbor']!.requests, hasLength(1));
  });

  testWidgets('a window that crosses 760 dp keeps the text and its results', (
    tester,
  ) async {
    final search = await _open(tester);
    await search.type('harbor');
    await search.answer('harbor', _found(30));
    expect(_lead, findsOneWidget);

    tester.view.physicalSize = const Size(700, 720);
    await tester.pumpAndSettle();
    expect(_lead, findsNothing);
    expect(typedIn(tester), 'harbor');
    expect(find.text('Title 1'), findsOneWidget);
    expect(find.byType(ExploreSearchResults), findsNothing);

    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(_lead, findsOneWidget);
    expect(search.sources['harbor']!.requests, hasLength(1));

    // Letters typed in the narrow window are searched for in the wide one.
    tester.view.physicalSize = const Size(700, 720);
    await tester.pumpAndSettle();
    await search.type('harbor li');
    expect(findStop('explore-search-grid.0'), findsNothing);
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(search.targets.last.query, 'harbor li');
  });

  testWidgets('a window that crosses 760 dp keeps the same field, typing on', (
    tester,
  ) async {
    final search = await _open(tester);
    final field = tester.state(searchField);
    expect(fieldHasFocus(tester), isTrue);
    for (final width in [700.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 720);
      await tester.pumpAndSettle();
      expect(tester.state(searchField), same(field));
      expect(fieldHasFocus(tester), isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);
    }

    // One that has let go of the keyboard brings none up.
    await search.type('harbor');
    await search.answer('harbor', _found(9));
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    for (final width in [700.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 720);
      await tester.pumpAndSettle();
      expect(fieldHasFocus(tester), isFalse);
    }
  });

  testWidgets(
    'at 200 % text nothing overflows, and the first card keeps its name',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const name = 'Harbor and a long line of words that is cut';
      for (final (preset, size, _) in _windows) {
        for (final direction in TextDirection.values) {
          // The shell's labels under the page have no room there in Arabic: the
          // test's fonts draw it as squares, twice as wide as its letters.
          if (size.width == 1280 && direction == TextDirection.rtl) continue;
          final why = '${preset.name} ${size.width} ${direction.name}';
          final search = await _open(
            tester,
            preset: preset,
            size: size,
            recents: [name, 'meadow'],
            textDirection: direction,
          );
          expect(tester.takeException(), isNull, reason: '$why: the start');
          await tester.enterText(searchField, 'harbor');
          await search.pressSearch();
          await search.answer('harbor', _found(30, name: name));
          expect(tester.takeException(), isNull, reason: '$why: the results');
          final words = find.descendant(
            of: _lead,
            matching: find.textContaining(name),
          );
          expect(words, findsOneWidget, reason: why);
          final lead = tester.getRect(_first);
          expect(lead.contains(tester.getTopLeft(words)), isTrue, reason: why);
          expect(
            lead.contains(tester.getBottomRight(words)),
            isTrue,
            reason: why,
          );
          await _done(tester);
        }
      }
    },
  );
}
