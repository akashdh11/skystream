// Plan 5A, task 5A-6: Library's Bookmarks on the app's own router and shell,
// over a real store in memory: the grid and how it grows, what a press opens,
// the menu, Remove with its Undo, and where focus and the page stay as titles
// come and go.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show StreamController;
import 'dart:math' as math;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfCountBadge, NfMenuRow, NfPosterCard, NfPosterGrid, NfSkeleton;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        ExtensionId,
        ExtensionSystem,
        LibraryTab,
        ProviderTitle,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart' show Bookmark, HistoryEntry;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/app/router/route_extra_codec.dart' show TitlePushed;
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_handover.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/application/saved_limit.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';

import '../../support/search_fakes.dart' show liveKinds, onlyOf, skyEntry;
import 'support/library_harness.dart';
import 'support/shelf.dart';

const _tv = FormFactorPreset.tv;

String _stop(int place) => 'library-bookmarks.$place';

/// The card at [place], in view or not.
Finder _cardAt(int place) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == _stop(place),
  skipOffstage: false,
);

/// The title of the card at [place], or null when none is built there.
String? _titleAt(WidgetTester tester, int place) =>
    tester.widgetList<NfPosterCard>(_cardAt(place)).firstOrNull?.title;

/// How many titles the grid has.
int _count(WidgetTester tester) =>
    tester.widget<NfPosterGrid>(find.byType(NfPosterGrid)).itemCount;

/// The open menu's rows, top down.
List<String> _menu(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
    row.label,
];

/// Library with [shelf]'s bookmarks, and nothing in its other tabs, so that it
/// opens on them.
Future<LibraryHarness> _pump(
  WidgetTester tester,
  Shelf shelf, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  Stream<SearchableProviders>? providers,
}) async {
  final library = await pumpLibrary(
    tester,
    preset: preset,
    textDirection: textDirection,
    counts: countsOf(downloads: 0),
    shelf: shelf,
    providers: providers,
  );
  await settleShelf(tester);
  return library;
}

/// Library with the films 0 to [count].
Future<(LibraryHarness, Shelf)> _pumpFilms(
  WidgetTester tester, {
  int count = 5,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final shelf = Shelf();
  await shelf.fill(count);
  return (await _pump(tester, shelf, preset: preset), shelf);
}

/// The bookmark that v2 made under the name of a provider, `Vista`, with a key
/// that only that provider knows.
final _byName = Bookmark(
  url: '{"id": 7}',
  title: 'An Old Title',
  posterUrl: '',
  contentType: 'movie',
  provider: 'Vista',
  addedAtMs: 1,
);

/// The plugin that has [_byName]'s provider: loading, or with its providers.
SearchableProviders _plugin({required bool loading}) => SearchableProviders([
  SearchableProvider(
    id: loading ? 'cloudstream:bundle' : 'cs3:bundle/Vista',
    system: ExtensionSystem.cloudstream,
    plugin: const ExtensionId(ExtensionSystem.cloudstream, 'bundle'),
    provider: loading ? null : 'Vista',
    name: loading ? 'Bundle' : 'Vista',
    state: loading ? SearchableState.pending : SearchableState.ready,
  ),
]);

/// Removes the title at [place] by its card's menu, in the Library on top: with
/// a finger, or on a TV by the remote from the card that has focus.
Future<void> _remove(WidgetTester tester, int place, {bool tv = false}) async {
  if (tv) {
    expectFocus(_stop(place));
    await press(tester, 'M');
    await tester.pumpAndSettle();
    await press(tester, 'DDO');
  } else {
    await tester.longPress(_cardAt(place).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from bookmarks'));
  }
  await settleShelf(tester);
}

void main() {
  group('the grid', () {
    testWidgets('a wider window has more posters in a line, not larger ones, '
        'and as many more as fill it', (tester) async {
      final shelf = Shelf();
      await shelf.fill(500);
      await _pump(tester, shelf, preset: FormFactorPreset.desktop);
      for (final (size, columns) in [
        (const Size(1280, 800), 6),
        (const Size(1920, 1080), 10),
        (const Size(2560, 1440), 14),
        (const Size(3008, 1692), 16),
        (const Size(3840, 2160), 21),
        (const Size(5120, 1440), 28),
      ]) {
        tester.view.physicalSize = size;
        await settleShelf(tester);
        final first = tester.getRect(_cardAt(0));
        final last = tester.getRect(_cardAt(columns - 1));
        expect((first.left, first.top), (48, last.top), reason: '$size');
        expect(last.right, moreOrLessEquals(size.width - 48), reason: '$size');
        expect(first.width, inInclusiveRange(160, 184), reason: '$size');
        expect(tester.getRect(_cardAt(columns)).left, 48, reason: '$size');
        // Two more screens lie below the last line in view, or all there is.
        final scroll = Scrollable.of(tester.element(_cardAt(0))).position;
        expect(
          _count(tester) == 500 ||
              scroll.extentAfter >= 2 * scroll.viewportDimension,
          isTrue,
          reason: '$size',
        );
      }
    });

    testWidgets('has one line under each poster, the newest first', (
      tester,
    ) async {
      await _pumpFilms(tester);
      expect(
        [for (var i = 0; i < 5; i++) _titleAt(tester, i)],
        ['Film 0', 'Film 1', 'Film 2', 'Film 3', 'Film 4'],
      );
      final card = tester.widget<NfPosterCard>(_cardAt(0));
      expect((card.subtitle, card.progress), (null, null));
      expect(card.badges, isEmpty);
    });

    for (final preset in FormFactorPreset.values) {
      testWidgets("${preset.name}: begins and ends at the page's gutters, "
          'where its shapes were while it loaded', (tester) async {
        // The bookmarks come later.
        final library = await pumpLibrary(
          tester,
          preset: preset,
          real: true,
          counts: countsOf(downloads: 0, history: false),
        );
        await library.choose(LibraryTab.bookmarks);
        await tester.pump(const Duration(milliseconds: 300));
        final shapes = find.byType(NfSkeleton);
        expect(shapes, findsWidgets);
        final shape = tester.getRect(shapes.first);
        // The page's own, not the one of the desktop's bar.
        final heading = find.descendant(
          of: find.byType(LibraryScreen),
          matching: find.text('Library'),
        );
        expect(shape.left, tester.getRect(heading).left);
        library.count(countsOf(downloads: 0, bookmarks: 30, history: false));
        await tester.pumpAndSettle();
        expect(shapes, findsNothing);
        final card = tester.getRect(_cardAt(0));
        expect(card.topLeft, shape.topLeft);
        expect(card.width, moreOrLessEquals(shape.width, epsilon: 0.01));
      });
    }

    for (final count in [119, 120, 121]) {
      testWidgets('of $count titles has them all, and stops asking for more', (
        tester,
      ) async {
        final (library, _) = await _pumpFilms(tester, count: count);
        expect(_count(tester), math.min(count, kSavedPage));
        for (var i = 0; i < 3; i++) {
          await library.scrollTo(library.scroll.maxScrollExtent);
          await settleShelf(tester);
        }
        expect(_count(tester), count);
        expect(_titleAt(tester, count - 1), 'Film ${count - 1}');
        expect(
          library.container.read(savedLimitProvider(LibraryTab.bookmarks)),
          count < kSavedPage ? kSavedPage : 2 * kSavedPage,
        );
      });
    }

    testWidgets('grows as the person scrolls, and nothing on screen moves or '
        'is built anew', (tester) async {
      final (library, _) = await _pumpFilms(tester, count: 300);
      var grown = 0;
      while (_cardAt(199).evaluate().isEmpty) {
        final offset = library.scroll.pixels + 500;
        library.scroll.jumpTo(offset);
        await tester.pump();
        final count = _count(tester);
        final shown = find.byType(NfPosterCard).evaluate().first;
        final box = tester.getRect(find.byWidget(shown.widget));
        await settleShelf(tester);
        if (_count(tester) == count) continue;
        grown++;
        expect(library.scroll.pixels, offset);
        expect(shown.mounted, isTrue);
        expect(tester.getRect(find.byWidget(shown.widget)), box);
      }
      expect(grown, 1);
      expect(_titleAt(tester, 199), 'Film 199');
    });

    testWidgets('of 3,000 titles begins with 120, says how many there are, and '
        'is there at once when the person comes back to it', (tester) async {
      final (library, _) = await _pumpFilms(tester, count: 3000);
      expect(_count(tester), kSavedPage);
      expect(
        tester.widget<NfCountBadge>(find.byType(NfCountBadge)).count,
        3000,
      );
      await library.scrollTo(library.scroll.maxScrollExtent);
      await settleShelf(tester);
      expect(_count(tester), 2 * kSavedPage);
      final offset = library.scroll.pixels;
      await library.goTab(AppDestination.home);
      library.app.router.go('/library');
      await tester.pump();
      expect(_count(tester), 2 * kSavedPage);
      await tester.pumpAndSettle();
      expect(library.scroll.pixels, offset);
    });

    testWidgets('grows under a TV that goes down it', (tester) async {
      await _pumpFilms(tester, count: 200, preset: _tv);
      expectFocus(_stop(0));
      final columns = tester
          .widgetList<NfPosterCard>(find.byType(NfPosterCard))
          .map((card) => tester.getTopLeft(find.byWidget(card)).dx)
          .toSet()
          .length;
      for (var row = 0; row < 150 ~/ columns; row += 5) {
        await press(tester, 'DDDDD');
        await settleShelf(tester);
      }
      final place = int.parse(focusedStopId()!.split('.').last);
      expect(place, greaterThanOrEqualTo(150 - columns));
      expect(place % columns, 0);
      expect(_titleAt(tester, place), 'Film $place');
    });

    testWidgets('shows how much of a film was watched, and says it; a show has '
        'no bar', (tester) async {
      final shelf = Shelf();
      await shelf.fill(3);
      await shelf.bookmarks.add(
        Bookmark(
          url: 'tmdb:tv:1',
          title: 'A Show',
          posterUrl: '',
          contentType: 'series',
          addedAtMs: 2000000,
        ),
      );
      for (final (url, type) in [
        ('tmdb:tv:1', 'series'),
        (filmAt(0).url, 'movie'),
      ]) {
        await shelf.history.saveProgress(
          HistoryEntry(
            titleUrl: url,
            title: url,
            posterUrl: '',
            contentType: type,
            positionMs: 45,
            durationMs: 100,
            updatedAtMs: 1,
          ),
        );
      }
      final semantics = tester.ensureSemantics();
      await _pump(tester, shelf);
      NfPosterCard card(int place) => tester.widget(_cardAt(place));
      expect((card(0).title, card(0).progress), ('A Show', null));
      expect((card(1).title, card(1).progress), ('Film 0', 0.45));
      expect((card(2).title, card(2).progress), ('Film 1', null));
      expect(
        [
          for (final name in ['A Show', 'Film 0, 45% watched', 'Film 1']) name,
        ].map(find.bySemanticsLabel).map((found) => found.evaluate().length),
        everyElement(1),
      );
      semantics.dispose();
    });
  });

  group('a press', () {
    testWidgets("opens the title's page with what its card showed, and plays "
        'nothing', (tester) async {
      final (library, _) = await _pumpFilms(tester);
      await tester.tap(_cardAt(1));
      await tester.idle();
      // The page takes it as it is first built.
      const target = TmdbTitle(TmdbKind.movie, 2, name: 'Film 1');
      expect(
        library.container.read(titleSeedsProvider).take(target),
        TitleSeed.ofBookmark(filmAt(1), target),
      );
      await tester.pumpAndSettle();
      expect(library.app.location, '/title');
      final extra = library.app.router.state.extra! as TitlePushed;
      expect(extra.autoPlay, isFalse);
    });

    testWidgets('on what nothing opens offers to search for its name', (
      tester,
    ) async {
      final shelf = Shelf();
      // As v2's Home saved a title whose page hadn't loaded.
      await shelf.bookmarks.add(
        Bookmark(
          url: 'https://site.test/title/7',
          title: 'A Lost Title',
          posterUrl: '',
          contentType: 'movie',
          addedAtMs: 1,
        ),
      );
      final library = await _pump(tester, shelf);
      // Search still has what was typed there before, and one provider alone.
      await library.goTab(AppDestination.search);
      await tester.enterText(find.byType(EditableText), 'Something else');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      library.container
          .read(searchLastChoiceProvider.notifier)
          .keep(onlyOf(skyEntry('com.test.gone')));
      String typed() => tester
          .widget<EditableText>(find.byType(EditableText))
          .controller
          .text;
      expect(typed(), 'Something else');
      await library.goTab(AppDestination.library);
      await settleShelf(tester);

      await tester.tap(_cardAt(0));
      await tester.pumpAndSettle();
      await tester.tap(findStop('alert.search'));
      await tester.pumpAndSettle();
      expect(library.app.location, '/search');
      final held = library.container.read(searchResultsProvider);
      expect(held.query, 'A Lost Title');
      expect(held.scope, const SearchScope.all());
      expect(typed(), 'A Lost Title');

      // From then on it is Search's own.
      await library.goTab(AppDestination.library);
      await settleShelf(tester);
      expect(_titleAt(tester, 0), 'A Lost Title');
      await library.goTab(AppDestination.search);
      expect(typed(), 'A Lost Title');
      expect(library.container.read(searchHandoverProvider), isNull);
    });

    testWidgets('and a live channel that nothing opens is searched for among '
        'the live channels', (tester) async {
      final shelf = Shelf();
      await shelf.bookmarks.add(
        Bookmark(
          url: 'https://site.test/channel/7',
          title: 'A Lost Channel',
          posterUrl: '',
          contentType: 'livestream',
          addedAtMs: 1,
        ),
      );
      final library = await _pump(
        tester,
        shelf,
        providers: Stream.value(
          SearchableProviders([
            skyEntry('com.test.films'),
            skyEntry('com.test.tv', kinds: liveKinds),
          ]),
        ),
      );
      await tester.tap(_cardAt(0));
      await tester.pumpAndSettle();
      await tester.tap(findStop('alert.search'));
      await tester.pumpAndSettle();
      final held = library.container.read(searchResultsProvider);
      expect(held.query, 'A Lost Channel');
      expect(held.scope, const SearchScope.live());
    });

    testWidgets('waits for an extension that still loads, and opens the title '
        'with it', (tester) async {
      final views = StreamController<SearchableProviders>.broadcast();
      addTearDown(views.close);
      final shelf = Shelf();
      await shelf.bookmarks.add(_byName);
      final library = await _pump(tester, shelf, providers: views.stream);
      views.add(_plugin(loading: true));
      await tester.tap(_cardAt(0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(library.app.location, '/library');
      expect(findStop('alert.close'), findsNothing);
      views.add(_plugin(loading: false));
      await tester.idle();
      expect(
        library.container
            .read(titleSeedsProvider)
            .take(
              const ProviderTitle(
                ExtensionId(ExtensionSystem.cloudstream, 'bundle'),
                '{"id": 7}',
                provider: 'Vista',
                name: 'An Old Title',
              ),
            ),
        isNotNull,
      );
      await tester.pumpAndSettle();
      expect(library.app.location, '/title');
    });

    for (final (what, view, line) in [
      (
        'whose extension takes long to load',
        _plugin(loading: true),
        'Extensions are still loading. Try again in a moment.',
      ),
      (
        'in a launch without extensions',
        const SearchableProviders([], safeStart: true),
        "Extensions are off for this launch, because the app didn't start "
            'properly. They load again next time.',
      ),
    ]) {
      testWidgets('on a title $what says that, and never offers to remove '
          'it', (tester) async {
        final shelf = Shelf();
        await shelf.bookmarks.add(_byName);
        final library = await _pump(
          tester,
          shelf,
          preset: _tv,
          providers: Stream.value(view),
        );
        await press(tester, 'O');
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text(line), findsOneWidget);
        expect(findStop('alert.remove'), findsNothing);
        expect(findStop('alert.search'), findsNothing);
        expectFocus('alert.close');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(library.app.location, '/library');
        expectFocus(_stop(0));
      });
    }

    testWidgets("on what nothing opens says so, and offers to remove it; its "
        'menu has no page to open', (tester) async {
      final shelf = Shelf();
      await shelf.bookmarks.add(
        Bookmark(
          url: 'A name and no more',
          title: 'A Lost Title',
          posterUrl: '',
          contentType: 'movie',
          addedAtMs: 1,
        ),
      );
      final library = await _pump(tester, shelf);
      final question = find.text("This title can't be opened from here.");
      await tester.longPress(_cardAt(0));
      await tester.pumpAndSettle();
      expect(_menu(tester), ['Add to a collection', 'Remove from bookmarks']);
      await library.back();

      await tester.tap(_cardAt(0));
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(library.app.location, '/library');
      expect(_titleAt(tester, 0), 'A Lost Title');

      await tester.tap(_cardAt(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await settleShelf(tester);
      expect(find.text('No bookmarks yet'), findsOneWidget);
      expect(await shelf.bookmarks.all(), isEmpty);
    });

    testWidgets('on a TV the message starts on Search, and Back closes '
        'it', (tester) async {
      final shelf = Shelf();
      await shelf.bookmarks.add(
        Bookmark(
          url: 'A name and no more',
          title: 'A Lost Title',
          posterUrl: '',
          contentType: 'movie',
          addedAtMs: 1,
        ),
      );
      await _pump(tester, shelf, preset: _tv);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('alert.search');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text("This title can't be opened from here."), findsNothing);
      expectFocus(_stop(0));
    });
  });

  group('Remove', () {
    testWidgets('asks nothing, says it, and Undo brings the title back to its '
        'place, whatever was added meanwhile', (tester) async {
      final (_, shelf) = await _pumpFilms(tester);
      final before = await shelf.bookmarks.all();
      await tester.longPress(_cardAt(1));
      await tester.pumpAndSettle();
      expect(_menu(tester), [
        'View details',
        'Add to a collection',
        'Remove from bookmarks',
      ]);
      await tester.tap(find.text('Remove from bookmarks'));
      await settleShelf(tester);
      expect(_count(tester), 4);
      expect(_titleAt(tester, 1), 'Film 2');
      expect(find.text('Removed from bookmarks'), findsOneWidget);

      final added = Bookmark(
        url: 'tmdb:movie:77',
        title: 'Just added',
        posterUrl: '',
        contentType: 'movie',
        addedAtMs: 3000000,
      );
      await shelf.bookmarks.add(added);
      await settleShelf(tester);
      // Twice, as an impatient finger does.
      final undo = find.text('Undo');
      await tester.tap(undo);
      await tester.tap(undo, warnIfMissed: false);
      await settleShelf(tester);
      expect(await shelf.bookmarks.all(), [added, ...before]);
      expect(
        [for (var i = 0; i < 4; i++) _titleAt(tester, i)],
        ['Just added', 'Film 0', 'Film 1', 'Film 2'],
      );
      expect(undo, findsNothing);
    });

    testWidgets('can be undone from another tab of the app', (tester) async {
      final (library, shelf) = await _pumpFilms(tester);
      await _remove(tester, 4);
      await library.goTab(AppDestination.settings);
      await tester.tap(find.text('Undo'));
      await settleShelf(tester);
      await library.goTab(AppDestination.library);
      await settleShelf(tester);
      expect(await shelf.bookmarks.all(), hasLength(5));
      expect(_titleAt(tester, 4), 'Film 4');
    });

    testWidgets('can be undone by a keyboard, which never reaches a message', (
      tester,
    ) async {
      final (library, shelf) = await _pumpFilms(
        tester,
        count: 1,
        preset: FormFactorPreset.desktop,
      );
      Future<void> pressUndo({LogicalKeyboardKey? hold}) async {
        final held = hold ?? LogicalKeyboardKey.controlLeft;
        await tester.sendKeyDownEvent(held);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(held);
        await settleShelf(tester);
      }

      await _remove(tester, 0);
      expect(await shelf.bookmarks.all(), isEmpty);
      await pressUndo(hold: LogicalKeyboardKey.shiftLeft);
      expect(await shelf.bookmarks.all(), isEmpty);
      await pressUndo();
      expect(await shelf.bookmarks.all(), [filmAt(0)]);

      // It counts once, and not under another tab.
      await shelf.bookmarks.clear();
      await settleShelf(tester);
      await pressUndo();
      expect(await shelf.bookmarks.all(), isEmpty);
      await shelf.fill(1);
      await settleShelf(tester);
      await _remove(tester, 0);
      library.container
          .read(libraryTabProvider.notifier)
          .choose(LibraryTab.history);
      await settleShelf(tester);
      await pressUndo();
      expect(await shelf.bookmarks.all(), isEmpty);
    });

    testWidgets(
      'a key brings back only what the Library on top has removed, and '
      'nothing under a title',
      (tester) async {
        final (library, shelf) = await _pumpFilms(
          tester,
          count: 3,
          preset: FormFactorPreset.desktop,
        );
        Future<void> pressUndo() async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await settleShelf(tester);
        }

        await _remove(tester, 0);
        await library.openTitle();
        await pressUndo();
        expect(await shelf.bookmarks.all(), hasLength(2));

        library.container
            .read(appNavigatorProvider)
            .openLibrary(LibraryTab.bookmarks);
        await settleShelf(tester);
        await _remove(tester, 0);
        expect(await shelf.bookmarks.all(), hasLength(1));
        await pressUndo();
        expect(await shelf.bookmarks.all(), hasLength(2), reason: 'its own');
        await pressUndo();
        expect(
          await shelf.bookmarks.all(),
          hasLength(2),
          reason: 'not the tab\'s',
        );
      },
    );

    testWidgets("says so when the database can't take it back", (tester) async {
      final (_, shelf) = await _pumpFilms(tester);
      await _remove(tester, 1);
      shelf.refuseAdditions('bookmarks');
      await tester.tap(find.text('Undo'));
      await settleShelf(tester);
      expect(find.text("Couldn't add to bookmarks"), findsOneWidget);
      expect(await shelf.bookmarks.all(), hasLength(4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('and an Undo leave a title alone that was added again '
        'meanwhile', (tester) async {
      final (_, shelf) = await _pumpFilms(tester);
      await _remove(tester, 1);
      final again = Bookmark(
        url: filmAt(1).url,
        title: 'Film 1, again',
        posterUrl: '',
        contentType: 'movie',
        addedAtMs: 3000000,
      );
      await shelf.bookmarks.add(again);
      await settleShelf(tester);
      await tester.tap(find.text('Undo'));
      await settleShelf(tester);
      expect((await shelf.bookmarks.all()).first.title, 'Film 1, again');
      expect((await shelf.bookmarks.all()).first.addedAtMs, 3000000);
      expect(_count(tester), 5);
    });

    testWidgets('on a TV gives focus to the next title, then the one before, '
        'then the tab; its message has no button', (tester) async {
      await _pumpFilms(tester, count: 3, preset: _tv);
      await press(tester, 'R');
      await _remove(tester, 1, tv: true);
      expect(find.text('Removed from bookmarks'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expectFocus(_stop(1));
      expect(_titleAt(tester, 1), 'Film 2');
      await _remove(tester, 1, tv: true);
      expectFocus(_stop(0));
      expect(_titleAt(tester, 0), 'Film 0');
      await _remove(tester, 0, tv: true);
      expect(find.text('No bookmarks yet'), findsOneWidget);
      expectFocus(tabStop(LibraryTab.bookmarks));
    });
  });

  group('a title that comes or goes elsewhere', () {
    testWidgets('leaves focus on its title, and moves no page', (tester) async {
      final (library, shelf) = await _pumpFilms(tester, count: 60, preset: _tv);
      await press(tester, 'DDDDR');
      await tester.pumpAndSettle();
      final place = int.parse(focusedStopId()!.split('.').last);
      final offset = library.scroll.pixels;
      await shelf.bookmarks.add(
        Bookmark(
          url: 'tmdb:movie:777',
          title: 'Just added',
          posterUrl: '',
          contentType: 'movie',
          addedAtMs: 3000000,
        ),
      );
      await settleShelf(tester);
      expectFocus(_stop(place + 1));
      expect(_titleAt(tester, place + 1), 'Film $place');
      expect(library.scroll.pixels, offset);
      await shelf.bookmarks.remove('tmdb:movie:777');
      await settleShelf(tester);
      expectFocus(_stop(place));
      expect(_titleAt(tester, place), 'Film $place');
    });

    testWidgets('gives focus to nothing off a TV, and moves no page', (
      tester,
    ) async {
      final (library, shelf) = await _pumpFilms(tester, count: 60);
      await library.scrollTo(900);
      await shelf.bookmarks.remove(filmAt(0).url);
      await settleShelf(tester);
      expect(_count(tester), 59);
      expect(focusedStopId(), isNull);
      expect(library.scroll.pixels, 900);
    });

    testWidgets("on its own page over Library: back is on the next title's "
        "card, or on its own in its new place", (tester) async {
      final (library, shelf) = await _pumpFilms(tester, preset: _tv);
      await press(tester, 'RO');
      await tester.pumpAndSettle();
      expect(library.app.location, '/title');
      await shelf.bookmarks.remove(filmAt(1).url);
      await settleShelf(tester);
      await library.back();
      expectFocus(_stop(1));
      expect(_titleAt(tester, 1), 'Film 2');

      await press(tester, 'O');
      await tester.pumpAndSettle();
      await shelf.bookmarks.remove(filmAt(0).url);
      await settleShelf(tester);
      await library.back();
      expectFocus(_stop(0));
      expect(_titleAt(tester, 0), 'Film 2');
    });

    testWidgets('while another tab of the app is on show: focus comes back to '
        'a title that is there', (tester) async {
      final (library, shelf) = await _pumpFilms(tester, preset: _tv);
      await press(tester, 'RRRR');
      expectFocus(_stop(4));
      await library.goTab(AppDestination.home);
      await shelf.bookmarks.remove(filmAt(4).url);
      await shelf.bookmarks.remove(filmAt(3).url);
      await library.goTab(AppDestination.library);
      await settleShelf(tester);
      expect(_count(tester), 3);
      expect(focusedStopId(), startsWith('library-bookmarks.'));
    });
  });

  testWidgets("a title the database can't take out stays, and the person is "
      'told', (tester) async {
    final (_, shelf) = await _pumpFilms(tester, count: 2);
    shelf.refuseRemovals('bookmarks');
    await tester.longPress(_cardAt(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from bookmarks'));
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
    expect(find.text("Couldn't remove it. Try again."), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
    await settleShelf(tester);
    expect(_titleAt(tester, 1), 'Film 1');
  });

  testWidgets('on a TV the way back from the rail is to the title that had '
      'focus, though others came before it meanwhile', (tester) async {
    final (_, shelf) = await _pumpFilms(tester, preset: _tv);
    // Left from the first card, which is the last one to have focus.
    expectFocus(_stop(0));
    await press(tester, 'L');
    expect(focusedStopId(), isNot(startsWith('library-')));
    await shelf.bookmarks.add(
      Bookmark(
        url: 'tmdb:movie:777',
        title: 'Just added',
        posterUrl: '',
        contentType: 'movie',
        addedAtMs: 3000000,
      ),
    );
    await settleShelf(tester);
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expectFocus(_stop(1));
    expect(_titleAt(tester, 1), 'Film 0');
  });

  testWidgets('on a TV focus follows its title further than the grid has '
      'built', (tester) async {
    final (_, shelf) = await _pumpFilms(tester, count: 3, preset: _tv);
    await press(tester, 'R');
    expectFocus(_stop(1));
    // Not in `runAsync`: the grid's own query waits there for the test's time,
    // and the next write waits for the query.
    for (var place = 0; place < 100; place++) {
      await shelf.bookmarks.add(
        Bookmark(
          url: 'tmdb:movie:${1000 + place}',
          title: 'New $place',
          posterUrl: '',
          contentType: 'movie',
          addedAtMs: 3000000 + place,
        ),
      );
    }
    await settleShelf(tester);
    expectFocus(_stop(101));
    expect(_titleAt(tester, 101), 'Film 1');
  });

  testWidgets('a title that is saved elsewhere while there were none is what '
      'the person comes back to, and never an old "nothing yet"', (
    tester,
  ) async {
    final shelf = Shelf();
    final library = await _pump(tester, shelf);
    await library.choose(LibraryTab.bookmarks);
    await settleShelf(tester);
    final empty = find.text('No bookmarks yet');
    expect(empty, findsOneWidget);
    await library.goTab(AppDestination.explore);
    // Long enough for Library to forget that there was nothing.
    await tester.pump(const Duration(seconds: 1));
    await shelf.bookmarks.add(filmAt(0));
    library.container.read(appNavigatorProvider).goTab(AppDestination.library);
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(empty, findsNothing);
      await tester.runAsync(pumpEventQueue);
    }
    expect(_titleAt(tester, 0), 'Film 0');
  });

  testWidgets("on a TV the button of an empty tab has focus again after it was "
      'used, unless there is a title by then', (tester) async {
    final shelf = Shelf();
    final library = await _pump(tester, shelf, preset: _tv);
    await library.choose(LibraryTab.bookmarks);
    await settleShelf(tester);
    for (final saved in [false, true]) {
      await press(tester, 'U');
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      expect(library.app.location, '/explore');
      if (saved) await shelf.bookmarks.add(filmAt(0));
      await library.goTab(AppDestination.library);
      await settleShelf(tester);
      expectFocus(saved ? _stop(0) : 'library-state.explore');
    }
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('${preset.name}: a long name and an Arabic one at 200 % text '
        'stay under their own posters, and nothing is drawn while nothing '
        'happens', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final dir in TextDirection.values) {
        final shelf = Shelf();
        await shelf.fill(12);
        for (final (at, name) in [
          'A name that is far too long for one line under one poster',
          'حكاية طويلة جدا لا يتسع لها سطر واحد تحت الملصق',
        ].indexed) {
          await shelf.bookmarks.add(
            Bookmark(
              url: 'tmdb:movie:${500 + at}',
              title: name,
              posterUrl: '',
              contentType: 'movie',
              addedAtMs: 2000000 + at,
            ),
          );
        }
        await _pump(tester, shelf, preset: preset, textDirection: dir);
        final boxes = [
          for (var place = 0; place < 9; place++)
            if (_cardAt(place).evaluate().isNotEmpty)
              tester.getRect(_cardAt(place)),
        ];
        expect(boxes, hasLength(greaterThan(3)));
        for (final (i, box) in boxes.indexed) {
          for (final other in boxes.skip(i + 1)) {
            expect(box.overlaps(other), isFalse, reason: '$box, $other');
          }
        }
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });
  }
}
