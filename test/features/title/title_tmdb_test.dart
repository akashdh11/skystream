// The two lines for TMDB in a title's "…" (batch 2, part B): for which titles they are
// there, and what they do at TMDB, which is a stand-in here.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/tracking/tracker.dart' show TrackerAccount;
import 'package:skystream/features/title/application/title_tmdb.dart';
import 'package:skystream/features/title/presentation/tmdb_rating_sheet.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/tmdb_account_stand_in.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

final _menu = findStop('title-menu');
final _add = find.text('Add to TMDB watchlist');
final _remove = find.text('Remove from TMDB watchlist');
final _rate = find.text('Rate on TMDB');

Future<void> _settles(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await _settles(tester);
}

/// Opens the page of [loaded] for somebody with [tmdb], and its menu.
Future<OpenPage> _open(
  WidgetTester tester,
  StandInTmdb tmdb, {
  LoadedTitle? loaded,
  FormFactorPreset? preset,
  bool isAdult = false,
}) async {
  final page = await openTitle(
    tester,
    loaded ?? tmdbLoaded(),
    preset: preset,
    adultCheck: (_) async => isAdult,
    more: tmdb.overrides,
  );
  await page.land();
  await _settles(tester);
  await _tap(tester, _menu);
  return page;
}

/// Closes the menu.
Future<void> _leave(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _settles(tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  group("Which of TMDB's titles one is", () {
    MultimediaItem item(MultimediaContentType type, {int? tmdbId}) =>
        skyLoaded(type: type, tmdbId: tmdbId).item;

    test("TMDB's own by its key, and a season's page is no title", () {
      expect(tmdbRefOf(tmdbLoaded(id: 7).item), film(7));
      expect(tmdbRefOf(tmdbLoaded(kind: TmdbKind.tv, id: 7).item), show(7));
      expect(
        tmdbRefOf(tmdbLoaded().item.copyWith(url: tmdbEpisodeKey(7, 1, 2))),
        isNull,
      );
    });

    test("another's by the id that it says, or that was found for it", () {
      expect(tmdbRefOf(item(MultimediaContentType.movie, tmdbId: 7)), film(7));
      expect(tmdbRefOf(item(MultimediaContentType.series), found: 8), show(8));
      expect(
        tmdbRefOf(item(MultimediaContentType.movie, tmdbId: 7), found: 8),
        film(7),
      );
      expect(tmdbRefOf(item(MultimediaContentType.movie)), isNull);
      expect(tmdbRefOf(item(MultimediaContentType.movie, tmdbId: 0)), isNull);
    });

    test('a film with several episodes is none', () {
      final film = item(MultimediaContentType.movie, tmdbId: 7);
      Episode episode(int number) => Episode(
        name: 'E$number',
        url: 'e$number',
        season: 1,
        episode: number,
      );
      expect(tmdbRefOf(film.copyWith(episodes: [episode(1)])), isNotNull);
      expect(
        tmdbRefOf(film.copyWith(episodes: [episode(1), episode(2)])),
        isNull,
      );
    });

    test('an anime is a series only where it was looked for among those, and a '
        'channel is none', () {
      expect(tmdbRefOf(item(MultimediaContentType.anime), found: 8), show(8));
      expect(tmdbRefOf(item(MultimediaContentType.anime, tmdbId: 7)), isNull);
      expect(
        tmdbRefOf(item(MultimediaContentType.livestream, tmdbId: 7)),
        isNull,
      );
    });
  });

  group('The lines', () {
    testWidgets('are not there while nobody is signed in, and TMDB is asked '
        'nothing', (tester) async {
      final tmdb = StandInTmdb(account: TrackerAccount.notConnected);
      await _open(tester, tmdb);
      expect(find.text('Add to a collection'), findsOneWidget);
      expect(_add, findsNothing);
      expect(_rate, findsNothing);
      expect(tmdb.asked, isEmpty);
    });

    testWidgets('put a title on the watchlist and take it off again', (
      tester,
    ) async {
      final tmdb = StandInTmdb();
      await _open(tester, tmdb);
      await _tap(tester, _add);
      expect(tmdb.listed, [film(1)]);
      expect(find.text('Added to TMDB watchlist'), findsOneWidget);
      await _tap(tester, _menu);
      expect(_add, findsNothing);
      await _tap(tester, _remove);
      expect(tmdb.listed, isEmpty);
      expect(
        [
          for (final request in tmdb.asked)
            if (request.contains('states')) request,
        ],
        hasLength(1),
        reason: 'the page knows what the app has changed',
      );
    });

    testWidgets('are there for a film of an extension by its id, once the '
        'extension has said that it is for everybody', (tester) async {
      final loaded = skyLoaded(tmdbId: 7);
      final tmdb = StandInTmdb(listed: [film(7)]);
      await _open(tester, tmdb, loaded: loaded);
      expect(_remove, findsOneWidget);
      await _leave(tester);

      final other = StandInTmdb();
      await _open(tester, other, loaded: loaded, isAdult: true);
      expect(_add, findsNothing);
      expect(other.asked, isEmpty);
    });

    group("by IMDb's number, where that is all that came:", () {
      const id = 'tt0816692';

      testWidgets('for the film of an extension, asked for once', (
        tester,
      ) async {
        final tmdb = StandInTmdb(listed: [film(7)])..found[id] = film(7);
        await _open(tester, tmdb, loaded: skyLoaded(imdbId: id));
        expect(_remove, findsOneWidget);
        expect(_rate, findsOneWidget);
        await _leave(tester);
        await _tap(tester, _menu);
        expect(_remove, findsOneWidget);
        expect(tmdb.named, [id]);
      });

      testWidgets('for the film of a Stremio add-on', (tester) async {
        final tmdb = StandInTmdb()..found[id] = film(7);
        await _open(tester, tmdb, loaded: stremioLoaded());
        await _tap(tester, _add);
        expect(tmdb.listed, [film(7)]);
      });

      testWidgets('for a series', (tester) async {
        final tmdb = StandInTmdb()..found[id] = show(7);
        final loaded = skyLoaded(
          type: MultimediaContentType.series,
          imdbId: id,
        );
        await _open(tester, tmdb, loaded: loaded);
        await _tap(tester, _add);
        expect(tmdb.listed, [show(7)]);
      });

      testWidgets('not where it is of another kind, or of nothing', (
        tester,
      ) async {
        final tmdb = StandInTmdb()..found[id] = show(7);
        await _open(tester, tmdb, loaded: skyLoaded(imdbId: id));
        expect(_add, findsNothing);
        await _leave(tester);

        final other = StandInTmdb();
        await _open(tester, other, loaded: skyLoaded(imdbId: id));
        expect(_add, findsNothing);
        expect(other.asked, isEmpty);
      });

      testWidgets('and nobody is asked for a title for adults, or while '
          'nobody is signed in', (tester) async {
        final tmdb = StandInTmdb()..found[id] = film(7);
        final loaded = skyLoaded(imdbId: id);
        await _open(tester, tmdb, loaded: loaded, isAdult: true);
        expect(_add, findsNothing);
        expect(tmdb.named, isEmpty);
        await _leave(tester);

        final out = StandInTmdb(account: TrackerAccount.notConnected)
          ..found[id] = film(7);
        await _open(tester, out, loaded: loaded);
        expect(_add, findsNothing);
        expect(out.named, isEmpty);
      });

      testWidgets('later, when TMDB did not answer', (tester) async {
        final tmdb = StandInTmdb()
          ..found[id] = film(7)
          ..status = 0;
        await _open(tester, tmdb, loaded: skyLoaded(imdbId: id));
        expect(_add, findsNothing);
        tmdb.status = null;
        await _leave(tester);
        await _tap(tester, _menu);
        await _leave(tester);
        await _tap(tester, _menu);
        expect(_add, findsOneWidget);
      });
    });

    testWidgets('are not there for a title that nobody knows at TMDB', (
      tester,
    ) async {
      final tmdb = StandInTmdb();
      await _open(tester, tmdb, loaded: skyLoaded());
      expect(_add, findsNothing);
      expect(tmdb.asked, isEmpty);
    });

    testWidgets(
      'come later when TMDB did not answer: each menu that opens asks '
      'again',
      (tester) async {
        final tmdb = StandInTmdb()..status = 0;
        await _open(tester, tmdb);
        expect(_add, findsNothing);
        tmdb.status = null;
        for (var i = 0; i < 2; i++) {
          await _leave(tester);
          await _tap(tester, _menu);
        }
        expect(_add, findsOneWidget);
      },
    );

    testWidgets('say why something was not done', (tester) async {
      final tmdb = StandInTmdb();
      await _open(tester, tmdb);
      tmdb.status = 0;
      await _tap(tester, _add);
      expect(find.textContaining("Can't reach TMDB"), findsOneWidget);
      expect(find.text('Added to TMDB watchlist'), findsNothing);
    });
  });

  group('Rating', () {
    testWidgets('sends the stars, and says so; the menu knows that the title '
        'has left the list', (tester) async {
      final tmdb = StandInTmdb(listed: [film(1)]);
      await _open(tester, tmdb);
      await _tap(tester, _rate);
      expect(find.text('Stand-in Film 1'), findsWidgets);
      expect(find.text('Remove rating'), findsNothing);
      final row = tester.getRect(find.byType(TmdbStars));
      await tester.tapAt(row.centerLeft + Offset(row.width * 0.75, 0));
      await tester.pump();
      expect(find.text('8'), findsOneWidget);
      await _tap(tester, find.text('Save'));
      expect(tmdb.ratings, {film(1): 8});
      expect(find.text('Rated 8'), findsOneWidget);
      // TMDB takes it off a moment after it has taken the rating.
      await tester.pump(const Duration(seconds: 2));
      await _settles(tester);
      await _tap(tester, _menu);
      expect(_add, findsOneWidget);
    });

    testWidgets('takes a rating back', (tester) async {
      final tmdb = StandInTmdb()..ratings[film(1)] = 8.5;
      await _open(tester, tmdb);
      await _tap(tester, _rate);
      expect(find.text('8.5'), findsOneWidget);
      await _tap(tester, find.text('Remove rating'));
      expect(tmdb.ratings, isEmpty);
      expect(find.text('Rating removed'), findsOneWidget);
    });

    testWidgets('left, or saved as it was, sends nothing', (tester) async {
      final tmdb = StandInTmdb()..ratings[film(1)] = 6;
      await _open(tester, tmdb);
      await _tap(tester, _rate);
      await _tap(tester, find.text('Save'));
      await _tap(tester, _menu);
      await _tap(tester, _rate);
      await _leave(tester);
      expect(tmdb.changed, isEmpty);
    });
  });
}
