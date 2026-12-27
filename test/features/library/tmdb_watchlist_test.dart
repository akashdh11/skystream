// Batch 2, part B: somebody's watchlist at TMDB in Library: its card before their own
// collections, and its page, over the app's own router and client. TMDB is a stand-in.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfMenuRow, NfPosterCard, NfWideCard;
import 'package:sky_core/sky_core.dart'
    show LibraryTab, MemoryPressureLevel, TitleTarget, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show TmdbRef;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/common/browse/collection_parts.dart';
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupTimeline, startupTimelineProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/tracking/tracker.dart' show TrackerAccount;
import 'package:skystream/features/library/application/tmdb_watchlist.dart';
import 'package:skystream/features/library/presentation/collection_page.dart';
import 'package:skystream/features/library/presentation/tmdb_watchlist_page.dart';

import '../../support/tmdb_account_stand_in.dart';
import 'support/library_harness.dart';
import 'support/shelf.dart';

const _tv = FormFactorPreset.tv;

/// A stopwatch that stands.
final class _Since extends Fake implements Stopwatch {
  _Since(this.elapsed);

  @override
  final Duration elapsed;

  @override
  void start() {}
}

/// An app that has started [ago].
Override _started(Duration ago) => startupTimelineProvider.overrideWithValue(
  StartupTimeline(newStopwatch: () => _Since(ago)),
);

/// Library's Bookmarks for somebody with [tmdb], who has [films] bookmarks and, unless
/// they have none of their [own], the collection `Weekend`.
Future<(LibraryHarness, Shelf)> _pump(
  WidgetTester tester,
  StandInTmdb tmdb, {
  int films = 2,
  bool own = true,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final shelf = Shelf();
  await shelf.fill(films);
  if (own) await shelf.collections.make('Weekend');
  final library = await pumpLibrary(
    tester,
    preset: preset,
    counts: countsOf(downloads: 0),
    shelf: shelf,
    more: [...tmdb.overrides, _started(const Duration(minutes: 1))],
  );
  await settleShelf(tester);
  await library.choose(LibraryTab.bookmarks);
  await settleShelf(tester);
  return (library, shelf);
}

/// [_pump], with the page of the watchlist open.
Future<(LibraryHarness, Shelf)> _pumpPage(
  WidgetTester tester,
  StandInTmdb tmdb, {
  bool own = true,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final all = await _pump(tester, tmdb, own: own, preset: preset);
  await _tap(tester, find.text('TMDB watchlist'));
  expect(find.byType(TmdbWatchlistPage), findsOneWidget);
  return all;
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await settleShelf(tester);
}

/// The names and the lines of the cards in the row.
List<(String, String?)> _row(WidgetTester tester) => [
  for (final card in tester.widgetList<NfWideCard>(find.byType(NfWideCard)))
    (card.title, card.subtitle),
];

/// The titles on the page, as far as they are built.
List<String> _cards(WidgetTester tester) => [
  for (final card in tester.widgetList<NfPosterCard>(
    find.descendant(
      of: find.byType(TmdbWatchlistPage),
      matching: find.byType(NfPosterCard),
    ),
  ))
    card.title,
];

/// All titles that the page has.
List<String> _held(LibraryHarness library) => [
  for (final row
      in library.container.read(tmdbWatchlistRowsProvider).value!.rows)
    row.title,
];

Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

Future<void> _hold(WidgetTester tester, String title) async {
  final card = find.descendant(
    of: find.byType(TmdbWatchlistPage),
    matching: find.text(title),
  );
  await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.longPress(card);
  await tester.pumpAndSettle();
}

void main() {
  group('The card', () {
    testWidgets(
      "comes before the person's own collections, with its first three "
      'posters and how many titles there are',
      (tester) async {
        final tmdb = StandInTmdb(listed: [film(1), show(2), film(3), film(4)]);
        final (library, _) = await _pump(tester, tmdb);
        expect(_row(tester).take(2), [
          ('TMDB watchlist', '4 titles'),
          ('Weekend', 'No titles yet'),
        ]);
        final art = tester.widget<CollectionArt>(
          find.byType(CollectionArt).first,
        );
        expect(
          [for (final poster in art.first) poster.title],
          ['Film 1', 'Show 2', 'Film 3'],
        );
        // Theirs still opens what it is.
        await _tap(tester, find.text('Weekend'));
        expect(find.byType(CollectionPage), findsOneWidget);
        expect(find.byType(TmdbWatchlistPage), findsNothing);
        await library.back();
      },
    );

    testWidgets('is there with nothing bookmarked and nothing collected', (
      tester,
    ) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      await _pump(tester, tmdb, films: 0, own: false);
      expect(_row(tester), [
        ('TMDB watchlist', '1 title'),
        ('New collection', null),
      ]);
      expect(find.textContaining('Bookmark a title'), findsOneWidget);
    });

    testWidgets(
      'is nothing to somebody who is not signed in, and TMDB is asked '
      'nothing',
      (tester) async {
        final tmdb = StandInTmdb(account: TrackerAccount.notConnected);
        await _pump(tester, tmdb);
        expect(_row(tester).first.$1, 'Weekend');
        expect(tmdb.asked, isEmpty);
        // A sign-in brings it.
        tmdb.session.account = TrackerAccount.connected;
        await settleShelf(tester);
        expect(_row(tester).first.$1, 'TMDB watchlist');
        tmdb.session.account = TrackerAccount.ended;
        await settleShelf(tester);
        expect(_row(tester).first.$1, 'Weekend');
      },
    );

    testWidgets('is there without a network, and its page says why it has '
        'nothing', (tester) async {
      final tmdb = StandInTmdb(listed: [film(1)])..status = 0;
      await _pumpPage(tester, tmdb);
      expect(find.textContaining("Can't reach TMDB"), findsOneWidget);
      tmdb.status = null;
      await _tap(tester, find.text('Retry'));
      expect(_cards(tester), ['Film 1']);
    });

    testWidgets('on a TV it has the focus first', (tester) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      await _pump(tester, tmdb, preset: _tv);
      expectFocus('library-collections.0');
      await press(tester, 'O');
      await settleShelf(tester);
      expectFocus('collection.0');
      await press(tester, 'B');
      await settleShelf(tester);
      expectFocus('library-collections.0');
    });
  });

  group('The page', () {
    testWidgets('has films and series in turn, the newest of each first, and a '
        'press opens one', (tester) async {
      final tmdb = StandInTmdb(
        listed: [film(1), film(3), film(4), show(2), show(5)],
      );
      final (library, _) = await _pumpPage(tester, tmdb);
      expect(_held(library), [
        'Film 1',
        'Show 2',
        'Film 3',
        'Show 5',
        'Film 4',
      ]);
      expect(find.text('5 titles'), findsWidgets);
      expect(findStop('collection-more'), findsNothing);
      await _tap(tester, find.text('Show 2').last);
      expect(library.app.location, '/title');
      expect(
        TitleTarget.fromQuery(library.app.router.state.uri.queryParameters),
        const TmdbTitle(TmdbKind.tv, 2, name: 'Show 2'),
      );
    });

    testWidgets('its menu takes one off, which Undo puts back in front', (
      tester,
    ) async {
      final tmdb = StandInTmdb(listed: [film(1), film(3)]);
      final (library, _) = await _pumpPage(tester, tmdb);
      await _hold(tester, 'Film 3');
      expect(
        [
          for (final row in tester.widgetList<NfMenuRow>(
            find.byType(NfMenuRow),
          ))
            row.label,
        ],
        ['View details', 'Add to a collection', 'Remove from TMDB watchlist'],
      );
      await _tap(tester, _menuRow('Remove from TMDB watchlist'));
      expect(tmdb.listed, [film(1)]);
      expect(_held(library), ['Film 1']);
      expect(find.text('Removed from TMDB watchlist'), findsOneWidget);
      expect(find.text('1 title'), findsWidgets);
      await _tap(tester, find.text('Undo'));
      expect(tmdb.listed, [film(3), film(1)]);
      expect(_held(library), ['Film 3', 'Film 1']);
    });

    testWidgets(
      "one that was taken off here and put back on TMDB's own site is "
      'there again',
      (tester) async {
        final tmdb = StandInTmdb(listed: [film(1), film(3)]);
        final (library, _) = await _pumpPage(tester, tmdb);
        final rows = library.container.read(tmdbWatchlistRowsProvider.notifier);
        Future<void> opened(Duration later) async {
          await tester.pump(later);
          await writeBeside(tester, rows.pageOpened);
          await settleShelf(tester);
        }

        await writeBeside(
          tester,
          () => tmdb.account.setListed(film(3), isListed: false),
        );
        await settleShelf(tester);
        tmdb.listed.insert(0, film(3));
        await opened(const Duration(seconds: 35));
        expect(_held(library), ['Film 1'], reason: 'it may be an old answer');
        await opened(const Duration(seconds: 35));
        expect(_held(library), ['Film 3', 'Film 1']);
        expect(find.text('2 titles'), findsWidgets);
      },
    );

    testWidgets('one that TMDB keeps stays, and a message says why', (
      tester,
    ) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      final (library, _) = await _pumpPage(tester, tmdb);
      tmdb.status = 0;
      await _hold(tester, 'Film 1');
      await _tap(tester, _menuRow('Remove from TMDB watchlist'));
      expect(_held(library), ['Film 1']);
      expect(find.textContaining("Can't reach TMDB"), findsOneWidget);
    });

    testWidgets('one goes into a collection from there', (tester) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      await _pumpPage(tester, tmdb);
      await _hold(tester, 'Film 1');
      await _tap(tester, _menuRow('Add to a collection'));
      expect(
        [
          for (final row in tester.widgetList<CollectionRow>(
            find.byType(CollectionRow),
          ))
            row.name,
        ],
        ['Weekend', 'New collection'],
      );
    });

    testWidgets('an empty one says how a title gets there', (tester) async {
      final tmdb = StandInTmdb();
      await _pumpPage(tester, tmdb);
      expect(find.text('No titles yet'), findsWidgets);
      expect(
        find.text(
          'To add a title, choose “Add to TMDB watchlist” in its menu.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('it closes when the sign-in goes', (tester) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      await _pumpPage(tester, tmdb);
      tmdb.session.account = TrackerAccount.ended;
      await settleShelf(tester);
      expect(find.byType(TmdbWatchlistPage), findsNothing);
      expect(_row(tester).first.$1, 'Weekend');
    });

    testWidgets('it follows what is changed elsewhere in the app', (
      tester,
    ) async {
      final tmdb = StandInTmdb(listed: [film(1), show(2)]);
      final (library, _) = await _pumpPage(tester, tmdb);
      await writeBeside(
        tester,
        () => tmdb.account.setListed(show(9), isListed: true),
      );
      await settleShelf(tester);
      expect(_held(library), ['Film 1', 'Show 9', 'Show 2']);
      await writeBeside(tester, () => tmdb.account.rate(film(1), 8));
      await tester.pump(const Duration(seconds: 2));
      await settleShelf(tester);
      expect(_held(library), ['Show 9', 'Show 2']);
    });

    testWidgets(
      'it is forgotten when memory runs critically low, but not under '
      "somebody's eyes",
      (tester) async {
        final tmdb = StandInTmdb(listed: [film(1), show(2)]);
        final (library, _) = await _pump(tester, tmdb);
        void warn(MemoryPressureLevel level) =>
            library.container.read(memoryPressureBusProvider).emit(level);

        /// Whether TMDB is asked again by somebody who looks at another tab and comes back,
        /// with a warning of [level] meanwhile.
        Future<bool> asksAgain([MemoryPressureLevel? level]) async {
          final asked = tmdb.asked.length;
          await library.choose(LibraryTab.history);
          await settleShelf(tester);
          if (level != null) warn(level);
          await settleShelf(tester);
          await library.choose(LibraryTab.bookmarks);
          await settleShelf(tester);
          expect(_row(tester).first, ('TMDB watchlist', '2 titles'));
          return tmdb.asked.length > asked;
        }

        expect(await asksAgain(), isFalse);
        expect(await asksAgain(MemoryPressureLevel.background), isFalse);
        expect(await asksAgain(MemoryPressureLevel.critical), isTrue);

        // One that came while it was looked at holds as soon as they leave.
        final asked = tmdb.asked.length;
        warn(MemoryPressureLevel.critical);
        await settleShelf(tester);
        expect(_row(tester).first, ('TMDB watchlist', '2 titles'));
        expect(tmdb.asked, hasLength(asked));
        expect(await asksAgain(), isTrue);
      },
    );
  });

  // The library is hidden meanwhile, so nobody looks and nothing is reckoned.
  test('it is one person\'s: whoever signs in next never sees it, however soon '
      'they look', () async {
    final tmdb = StandInTmdb(listed: [film(1), film(3)]);
    final app = ProviderContainer.test(overrides: tmdb.overrides);
    Future<List<String>> look() async {
      final looking = app.listen(tmdbWatchlistRowsProvider, (_, _) {});
      final shown = await app.read(tmdbWatchlistRowsProvider.future);
      looking.close();
      return [for (final row in shown!.rows) row.title];
    }

    expect(await look(), ['Film 1', 'Film 3']);
    await tmdb.session.signOut();
    tmdb.session.begin(2);
    tmdb.listed
      ..clear()
      ..add(film(9));
    expect(await look(), ['Film 9']);
  });

  group('While the app starts', () {
    /// The rows of [tmdb] in an app that started [ago], and what looks at them.
    (ProviderContainer, void Function()) look(StandInTmdb tmdb, Duration ago) {
      final app = ProviderContainer.test(
        overrides: [...tmdb.overrides, _started(ago)],
      );
      final looking = app.listen(tmdbWatchlistRowsProvider, (_, _) {});
      return (app, looking.close);
    }

    testWidgets('the card asks for nothing until ten seconds are over', (
      tester,
    ) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      final (app, _) = look(tmdb, const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 5900));
      expect(tmdb.asked, isEmpty);
      await tester.pump(const Duration(milliseconds: 200));
      await settleShelf(tester);
      expect(app.read(tmdbWatchlistRowsProvider).value?.count, 1);
      app.dispose();
    });

    testWidgets('whoever opens the page waits for nothing', (tester) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      final (app, _) = look(tmdb, const Duration(seconds: 4));
      unawaited(app.read(tmdbWatchlistRowsProvider.notifier).pageOpened());
      await settleShelf(tester);
      expect(app.read(tmdbWatchlistRowsProvider).value?.count, 1);
      app.dispose();
    });

    testWidgets('nothing is asked for whoever has left by then', (
      tester,
    ) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      final (_, leave) = look(tmdb, const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      leave();
      await tester.pump(const Duration(seconds: 20));
      await settleShelf(tester);
      expect(tmdb.asked, isEmpty);
    });
  });

  group('A long list', () {
    List<TmdbRef> many() => [for (var id = 1; id <= 45; id++) film(id)];

    testWidgets('comes page by page, as somebody goes down it', (tester) async {
      final tmdb = StandInTmdb(listed: many());
      final (library, _) = await _pumpPage(tester, tmdb);
      // The count is TMDB's.
      expect(find.text('45 titles'), findsWidgets);
      for (var n = 0; n < 12; n++) {
        await tester.fling(
          find.byType(CustomScrollView).last,
          const Offset(0, -2000),
          4000,
        );
        await settleShelf(tester);
      }
      expect(_held(library), [for (var id = 1; id <= 45; id++) 'Film $id']);
      expect(
        [
          for (final request in tmdb.asked)
            if (request.contains('tv')) request,
        ],
        ['GET /account/548/watchlist/tv?page=1'],
        reason: 'there is no more of them',
      );
    });

    testWidgets('leaves nobody out after some were taken off', (tester) async {
      final tmdb = StandInTmdb(listed: many());
      final (library, _) = await _pumpPage(tester, tmdb);
      final rows = library.container.read(tmdbWatchlistRowsProvider.notifier);
      for (final id in [2, 4, 6]) {
        await writeBeside(
          tester,
          () => tmdb.account.setListed(film(id), isListed: false),
        );
      }
      await writeBeside(tester, rows.more);
      await writeBeside(tester, rows.more);
      await settleShelf(tester);
      expect(_held(library), [
        for (var id = 1; id <= 45; id++)
          if (!const {2, 4, 6}.contains(id)) 'Film $id',
      ]);
    });

    testWidgets('says that a page did not come, and asks for it again', (
      tester,
    ) async {
      final tmdb = StandInTmdb(listed: many())
        ..refuses = (request) => request.endsWith('page=2');
      final (library, _) = await _pumpPage(tester, tmdb);
      await writeBeside(
        tester,
        library.container.read(tmdbWatchlistRowsProvider.notifier).more,
      );
      await settleShelf(tester);
      expect(_held(library), hasLength(20));
      tmdb.refuses = null;
      await tester.scrollUntilVisible(
        find.text('Retry'),
        600,
        scrollable: find
            .descendant(
              of: find.byType(TmdbWatchlistPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('Retry'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Retry'));
      expect(_held(library).length, greaterThan(20));
      expect(find.text('Retry'), findsNothing);
    });
  });
}
