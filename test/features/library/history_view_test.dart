// Plan 5A, task 5A-7: Library's History on the app's own router and shell, over
// a real store in memory: what a card says of a title that was begun and of one
// that was finished, what a press opens, the menu, Remove and Clear All, and
// the line that says nothing new is recorded.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfCardBadge, NfMenuRow, NfPosterCard, NfPosterGrid, NfToolbar;
import 'package:sky_core/sky_core.dart'
    show AppDestination, LibraryTab, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/app/router/route_extra_codec.dart' show TitlePushed;
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/features/library/application/saved_limit.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/library_harness.dart';
import 'support/shelf.dart';

final _l10n = AppLocalizationsEn();

const _tv = FormFactorPreset.tv;
const _clear = 'library-history-bar.clear';
const _notRemoved = "Couldn't remove it. Try again.";

String _stop(int place) => 'library-history.$place';

/// The card at [place], in view or not.
Finder _cardAt(int place) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == _stop(place),
  skipOffstage: false,
);

NfPosterCard _card(WidgetTester tester, int place) =>
    tester.widget(_cardAt(place));

/// The titles in the grid, as far as they are built.
List<String> _titles(WidgetTester tester) => [
  for (var place = 0; _cardAt(place).evaluate().isNotEmpty; place++)
    _card(tester, place).title,
];

/// The open menu's rows, top down.
List<String> _menu(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
    row.label,
];

/// Library on its History, with [shelf]'s.
Future<LibraryHarness> _pump(
  WidgetTester tester,
  Shelf shelf, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  final library = await pumpLibrary(
    tester,
    preset: preset,
    textDirection: textDirection,
    counts: countsOf(downloads: 0),
    shelf: shelf,
  );
  await settleShelf(tester);
  if (library.chosen != LibraryTab.history) {
    await library.choose(LibraryTab.history);
    await settleShelf(tester);
  }
  return library;
}

/// Library with the films 0 to [count] in its History, those at [finished]
/// watched to their end.
Future<(LibraryHarness, Shelf)> _pumpFilms(
  WidgetTester tester, {
  int count = 5,
  Set<int> finished = const {},
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final shelf = Shelf();
  await shelf.watch(count, finished: finished);
  return (await _pump(tester, shelf, preset: preset), shelf);
}

HistoryEntry _show({
  int? season,
  int? episode,
  String? episodeTitle,
  String type = 'series',
}) => HistoryEntry(
  titleUrl: 'tmdb:tv:9',
  title: 'A Show',
  posterUrl: '',
  contentType: type,
  positionMs: 600000,
  durationMs: 3600000,
  updatedAtMs: 5000000,
  season: season,
  episode: episode,
  episodeTitle: episodeTitle,
);

void main() {
  group('a card', () {
    testWidgets('of a title that was begun has its bar and its time left, and '
        'one that was finished says so in their place', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpFilms(tester, count: 3, finished: {1});
      expect(_titles(tester), ['Film 0', 'Film 1', 'Film 2']);
      final begun = _card(tester, 0), finished = _card(tester, 1);
      expect((begun.subtitle, begun.progress), ('50 min left', 1 / 6));
      expect(begun.badges, isEmpty);
      expect((finished.subtitle, finished.progress), (null, null));
      expect(finished.badges.map((badge) => badge.label), ['Watched']);
      for (final name in ['Film 0, 50 min left', 'Film 1, Watched']) {
        expect(find.bySemanticsLabel(name), findsOneWidget);
      }
      semantics.dispose();
    });

    for (final (what, row, line) in [
      (
        'an episode with its name',
        _show(season: 1, episode: 4, episodeTitle: 'The Lighthouse'),
        'S1 E4 · The Lighthouse',
      ),
      ('an episode without a name', _show(season: 1, episode: 4), 'S1 E4'),
      ('an episode without a season', _show(episode: 4), 'E4'),
      ('a show whose episode nobody knows', _show(), '50 min left'),
      ('a live channel', _show(type: 'livestream'), 'Live channel'),
    ]) {
      testWidgets('says $what under its title, as Home does', (tester) async {
        final shelf = Shelf();
        await shelf.history.saveProgress(row);
        await _pump(tester, shelf);
        expect(_card(tester, 0).subtitle, line);
      });
    }

    testWidgets('of a finished show has its last episode under its title', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final shelf = Shelf();
      await shelf.history.saveProgress(
        _show(season: 1, episode: 4, episodeTitle: 'The Lighthouse'),
      );
      await shelf.history.finish('tmdb:tv:9', atMs: 5000000);
      await _pump(tester, shelf);
      expect(_card(tester, 0).subtitle, 'S1 E4 · The Lighthouse');
      expect(
        find.bySemanticsLabel('A Show, Watched, S1 E4 · The Lighthouse'),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  testWidgets(
    '"Watched" stands whole on its picture on the narrowest phone, in every '
    'language that the tests have letters for',
    (tester) async {
      await tester.runAsync(loadAppTestFonts);
      final shelf = Shelf();
      await shelf.watch(3, finished: {1});
      final language = ValueNotifier(const Locale('en'));
      final library = await pumpLibrary(
        tester,
        counts: countsOf(downloads: 0),
        shelf: shelf,
        language: language,
      );
      tester.view.physicalSize =
          const Size(320, 640) * tester.view.devicePixelRatio;
      await library.choose(LibraryTab.history);
      await settleShelf(tester);
      final badge = find.byType(NfCardBadge);
      final latin = RegExp(r'^[\x00-\u024F\u1E00-\u1EFF]+$');
      for (final locale in AppLocalizations.supportedLocales) {
        if (!latin.hasMatch(lookupAppLocalizations(locale).watched)) continue;
        language.value = locale;
        await tester.pumpAndSettle();
        final art = tester.getRect(
          find.ancestor(
            of: badge,
            matching: find.byKey(const ValueKey<String>('nf.art')),
          ),
        );
        final box = tester.getRect(badge);
        expect(box.left, greaterThan(art.left), reason: '$locale');
        expect(box.right, lessThan(art.right), reason: '$locale');
        final word = tester.renderObject<RenderParagraph>(
          find.descendant(of: badge, matching: find.byType(RichText)),
        );
        expect(word.didExceedMaxLines, isFalse, reason: '$locale is cut');
      }
    },
  );

  testWidgets('1,000 titles come 120 at a time', (tester) async {
    final (library, _) = await _pumpFilms(tester, count: 1000);
    int count() =>
        tester.widget<NfPosterGrid>(find.byType(NfPosterGrid)).itemCount;
    expect(count(), kSavedPage);
    await library.scrollTo(library.scroll.maxScrollExtent);
    await settleShelf(tester);
    expect(count(), 2 * kSavedPage);
    // History has no number on its tab.
    expect(find.text('1000'), findsNothing);
  });

  group('a press', () {
    testWidgets('plays on where a title was left, and opens the page of a '
        'finished one without playing', (tester) async {
      final (library, shelf) = await _pumpFilms(
        tester,
        count: 2,
        finished: {1},
      );
      for (final (place, plays) in [(0, true), (1, false)]) {
        final row = (await shelf.watched(tester))[place].entry;
        final target = TmdbTitle(
          TmdbKind.movie,
          place + 1,
          name: 'Film $place',
        );
        await tester.tap(_cardAt(place));
        await tester.idle();
        // The page takes it as it is first built.
        expect(
          library.container.read(titleSeedsProvider).take(target),
          TitleSeed.ofHistory(row, target),
        );
        await tester.pumpAndSettle();
        expect(library.app.location, '/title');
        final extra = library.app.router.state.extra! as TitlePushed;
        expect(extra.autoPlay, plays, reason: 'Film $place');
        await library.back();
      }
    });

    testWidgets('on what nothing opens says so, and offers to remove it', (
      tester,
    ) async {
      final shelf = Shelf();
      await shelf.history.saveProgress(
        const HistoryEntry(
          titleUrl: 'A name and no more',
          title: 'A Lost Title',
          posterUrl: '',
          contentType: 'movie',
          positionMs: 600000,
          durationMs: 3600000,
          updatedAtMs: 1,
        ),
      );
      final library = await _pump(tester, shelf);
      await tester.tap(_cardAt(0));
      await tester.pumpAndSettle();
      expect(
        find.text("This title can't be opened from here."),
        findsOneWidget,
      );
      await tester.tap(findStop('alert.remove'));
      await settleShelf(tester);
      expect(library.app.location, '/library');
      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(await shelf.watched(tester), isEmpty);
    });
  });

  group('the menu', () {
    testWidgets('has the same rows for both, and says what is left of the one '
        'that was begun', (tester) async {
      final (library, _) = await _pumpFilms(tester, count: 2, finished: {1});
      for (final (place, left) in [(0, 1), (1, 0)]) {
        await tester.longPress(_cardAt(place));
        await tester.pumpAndSettle();
        expect(_menu(tester), ['View details', 'Remove from history']);
        // The first card's own line, and the menu's.
        expect(find.text('50 min left'), findsNWidgets(1 + left));
        await library.back();
      }
    });

    testWidgets("View details of one that was begun plays nothing", (
      tester,
    ) async {
      final (library, _) = await _pumpFilms(tester, count: 1);
      await tester.longPress(_cardAt(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(library.app.location, '/title');
      final extra = library.app.router.state.extra! as TitlePushed;
      expect(extra.autoPlay, isFalse);
    });

    for (final finished in [false, true]) {
      testWidgets('takes a ${finished ? 'finished' : 'begun'} title out for '
          'good, and asks nothing', (tester) async {
        final (_, shelf) = await _pumpFilms(
          tester,
          count: 3,
          finished: {if (finished) 1},
        );
        await tester.longPress(_cardAt(1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove from history'));
        await settleShelf(tester);
        expect(find.text('Removed Film 1 from history'), findsOneWidget);
        expect(_titles(tester), ['Film 0', 'Film 2']);
        expect(
          [for (final row in await shelf.watched(tester)) row.entry.title],
          ['Film 0', 'Film 2'],
        );
      });
    }

    testWidgets("says so when the database can't", (tester) async {
      final (_, shelf) = await _pumpFilms(tester, count: 2);
      shelf.refuseRemovals('history_entries');
      await tester.longPress(_cardAt(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from history'));
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(find.text(_notRemoved), findsOneWidget);
      await settleShelf(tester);
      expect(_titles(tester), ['Film 0', 'Film 1']);

      await tester.tap(findStop(_clear));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.clearAll).last);
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(find.text(_notRemoved), findsOneWidget);
      await settleShelf(tester);
      expect(await shelf.watched(tester), hasLength(2));
    });

    testWidgets('on a TV gives focus to the next title, and after the last to '
        'the tab', (tester) async {
      await _pumpFilms(tester, count: 2, preset: _tv);
      for (final (left, stop) in [
        (['Film 1'], _stop(0)),
        (<String>[], tabStop(LibraryTab.history)),
      ]) {
        expectFocus(_stop(0));
        await press(tester, 'M');
        await tester.pumpAndSettle();
        await press(tester, 'DO');
        await settleShelf(tester);
        expect(_titles(tester), left);
        expectFocus(stop);
      }
    });
  });

  group('Clear All', () {
    testWidgets("asks in Home's words; Cancel keeps everything", (
      tester,
    ) async {
      final (_, shelf) = await _pumpFilms(tester, count: 3, finished: {1});
      expect(find.text('Watch history'), findsOneWidget);
      await tester.tap(findStop(_clear));
      await tester.pumpAndSettle();
      expect(find.text('Clear watch history?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settleShelf(tester);
      expect(_titles(tester), hasLength(3));
      expect(await shelf.watched(tester), hasLength(3));
    });

    for (final preset in [FormFactorPreset.phonePortrait, _tv]) {
      testWidgets('on a ${preset.name} clears what was finished too, and the '
          'person is on the tab that says so', (tester) async {
        final (library, shelf) = await _pumpFilms(
          tester,
          count: 3,
          finished: {1},
          preset: preset,
        );
        await shelf.bookmarks.add(filmAt(0));
        if (preset == _tv) {
          expectFocus(_stop(0));
          await press(tester, 'U');
          expectFocus(_clear);
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expectFocus('confirm.cancel');
          await press(tester, 'R');
          expectFocus('confirm.ok');
          await press(tester, 'O');
        } else {
          await tester.tap(findStop(_clear));
          await tester.pumpAndSettle();
          await tester.tap(find.text(_l10n.clearAll).last);
        }
        await settleShelf(tester);
        expect(await shelf.watched(tester), isEmpty);
        expect(await shelf.bookmarks.all(), hasLength(1));
        expect(library.shown, LibraryTab.history);
        expect(find.text('Nothing here yet'), findsOneWidget);
        expect(find.text('Watch history cleared'), findsOneWidget);
        expect(find.byType(NfToolbar), findsNothing);
        expect(
          focusedStopId(),
          preset == _tv ? tabStop(LibraryTab.history) : isNull,
        );
      });
    }
  });

  group('with the watch history off', () {
    const line = 'Watch history is off, so nothing new is added.';

    testWidgets('a line says so over the titles, which stay where they are', (
      tester,
    ) async {
      final (library, _) = await _pumpFilms(tester, count: 60);
      expect(find.text(line), findsNothing);
      final grid = tester.state(
        find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString().startsWith('SavedGrid<'),
        ),
      );
      final top = tester.getRect(_cardAt(0)).top;
      library.record(on: false);
      await tester.pumpAndSettle();
      expect(find.text(line), findsOneWidget);
      final words = tester.getRect(find.text(line));
      final card = tester.getRect(_cardAt(0));
      expect(words.left, card.left);
      expect(card.top, greaterThan(words.bottom));
      expect(grid.mounted, isTrue);
      library.record(on: true);
      await tester.pumpAndSettle();
      expect(find.text(line), findsNothing);
      expect(tester.getRect(_cardAt(0)).top, top);
      expect(grid.mounted, isTrue);
    });

    testWidgets('an empty tab says so too, in place of what would show up', (
      tester,
    ) async {
      final library = await _pump(tester, Shelf());
      const hint = 'What you watch shows up here.';
      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(find.text(hint), findsOneWidget);
      expect(find.text(line), findsNothing);
      library.record(on: false);
      await tester.pumpAndSettle();
      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(find.text(hint), findsNothing);
      expect(find.text(line), findsOneWidget);
    });

    testWidgets('on a TV neither line is a stop, and the page is seen from its '
        'top', (tester) async {
      final (library, _) = await _pumpFilms(tester, count: 2, preset: _tv);
      library.record(on: false);
      await tester.pumpAndSettle();
      await press(tester, 'U');
      expectFocus(_clear);
      await press(tester, 'U');
      expectFocus(tabStop(LibraryTab.history));
      expect(library.scroll.pixels, 0);
      await press(tester, 'DD');
      expectFocus(_stop(0));
    });
  });

  testWidgets('the title that was played meanwhile is first, and a TV comes '
      'back to it there', (tester) async {
    final (library, shelf) = await _pumpFilms(tester, preset: _tv);
    await press(tester, 'RRO');
    await tester.pumpAndSettle();
    expect(library.app.location, '/title');
    final played = watchedAt(2);
    await shelf.history.saveProgress(
      HistoryEntry(
        titleUrl: played.titleUrl,
        title: played.title,
        posterUrl: '',
        contentType: played.contentType,
        positionMs: 1200000,
        durationMs: played.durationMs,
        updatedAtMs: 9000000,
        source: played.source,
      ),
    );
    await settleShelf(tester);
    await library.back();
    await settleShelf(tester);
    expect(_titles(tester).take(3), ['Film 2', 'Film 0', 'Film 1']);
    expect(_card(tester, 0).progress, 1 / 3);
    expectFocus(_stop(0));
  });

  testWidgets('what was watched while there was nothing is what the person '
      'comes back to, and never an old "nothing yet"', (tester) async {
    final shelf = Shelf();
    final library = await _pump(tester, shelf);
    final empty = find.text('Nothing here yet');
    expect(empty, findsOneWidget);
    await library.goTab(AppDestination.explore);
    // Long enough for Library to forget that there was nothing.
    await tester.pump(const Duration(seconds: 1));
    await shelf.watch(1);
    library.app.router.go('/library');
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(empty, findsNothing);
      await tester.runAsync(pumpEventQueue);
    }
    expect(_titles(tester), ['Film 0']);
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets(
      '${preset.name}: long names, an Arabic one among them, stand at '
      '200 % text, and nothing is drawn while nothing happens',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final dir in TextDirection.values) {
          final shelf = Shelf();
          await shelf.watch(12, finished: {0, 5});
          for (final (at, name) in [
            'A name that is far too long for one line under one poster',
            'حكاية طويلة جدا لا يتسع لها سطر واحد تحت الملصق',
          ].indexed) {
            await shelf.history.saveProgress(
              HistoryEntry(
                titleUrl: 'tmdb:tv:${500 + at}',
                title: name,
                posterUrl: '',
                contentType: 'series',
                positionMs: 600000,
                durationMs: 3600000,
                updatedAtMs: 9000000 + at,
                season: 12,
                episode: 104,
                episodeTitle: name,
              ),
            );
          }
          final library = await _pump(
            tester,
            shelf,
            preset: preset,
            textDirection: dir,
          );
          library.record(on: false);
          await tester.pumpAndSettle();
          final boxes = [
            for (var place = 0; place < 9; place++)
              if (_cardAt(place).evaluate().isNotEmpty)
                tester.getRect(_cardAt(place)),
          ];
          expect(boxes, hasLength(greaterThan(1)));
          for (final (i, box) in boxes.indexed) {
            for (final other in boxes.skip(i + 1)) {
              expect(box.overlaps(other), isFalse, reason: '$box, $other');
            }
          }
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse);
        }
      },
    );
  }
}
