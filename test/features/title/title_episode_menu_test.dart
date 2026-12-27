// Marking a series' episodes by hand on its page, and Undo (plan 4E, Task 4E-3;
// 4E-R1, 4E-R2 and 4E-R2a), over the app's own stores: after each step the card,
// Play and the page's words say the same. What the menu offers is
// episode_menu_test.dart's, and what the stores hold title_marks_test.dart's.
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfMenuRow;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/playback/external_players.dart';
import 'package:skystream/features/title/application/other_player.dart'
    show OtherPlayer;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart'
    show EpisodeLook;
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show EpisodeTools, titleOrderStop, titleUndoStop;

import 'support/page_support.dart' show tmdbSeries;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/stores_page.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _mpv = externalPlayerById('mpv')!;

const _marked = '1 episode marked as watched';

/// The toast that says [message].
Finder _toast(String message) => find.text(message);

/// Marks that can't be written.
final class _Refusing extends EpisodeWatchStore {
  _Refusing(super.db);

  @override
  Future<MarksChange> change(Map<String, bool> marks) =>
      Future.error(StateError('the disk is full'));
}

void main() {
  group('a mark', () {
    testWidgets('of the episode that was begun: its card, Play and a toast say '
        'so, and the Undo in the toast takes it back', (tester) async {
      final page = await openOverStores(tester, leftAt: 0.4);
      expect(page.play, 'Resume S1 E1');
      final begun = page.status(1);
      expect(begun, '36 min left');

      await page.menuOf(1);
      expect(find.text('S1 E1'), findsOneWidget);
      expect(find.widgetWithText(NfMenuRow, 'Resume'), findsOneWidget);
      await page.pick('Mark as watched');
      expect(page.status(1), 'Watched');
      expect(page.play, 'Play S1 E2');
      expect(_toast(_marked), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await page.settle();
      expect(page.status(1), begun);
      expect(page.play, 'Resume S1 E1');
      expect(_toast('Undone'), findsOneWidget);
      expect(_toast(_marked), findsNothing);
      expect(findStop(titleUndoStop), findsNothing);
    });

    testWidgets('up to here takes all before it, the season before too', (
      tester,
    ) async {
      final page = await openOverStores(tester);
      await page.season(2);
      await page.menuOf(2, season: 2);
      await page.pick('Mark as watched up to here');
      expect(_toast('5 episodes marked as watched'), findsOneWidget);
      expect(page.play, 'Play S2 E3');
      await page.season(1);
      expect(
        [page.status(1), page.status(2), page.status(3)],
        ['Watched', 'Watched', 'Watched'],
      );
    });

    testWidgets('as unwatched: the place it was left at has gone as well', (
      tester,
    ) async {
      final page = await openOverStores(tester, leftAt: 0.95);
      expect(page.status(1), 'Watched');
      await page.menuOf(1);
      expect(find.widgetWithText(NfMenuRow, 'Mark as watched'), findsNothing);
      await page.pick('Mark as unwatched');
      expect(_toast('1 episode marked as unwatched'), findsOneWidget);
      expect(page.status(1), isNot('Watched'));
      expect(page.play, 'Play S1 E1');
    });

    testWidgets("that can't be saved says so, and all is as it was", (
      tester,
    ) async {
      final page = await openOverStores(
        tester,
        leftAt: 0.4,
        marks: _Refusing.new,
      );
      final begun = page.status(1);
      await page.menuOf(1);
      await page.pick('Mark as watched');
      expect(_toast("Couldn't save. Nothing was marked."), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      expect(page.status(1), begun);
      expect(page.play, 'Resume S1 E1');
      expect(findStop(titleUndoStop), findsNothing);
    });

    group("up to here with a season that isn't here", () {
      /// The page of a TMDB series that shows season 3, with season 2 not here.
      Future<StoresPage> onThird(WidgetTester tester) async {
        final page = await openOverStores(
          tester,
          loaded: tmdbSeries(seasons: [1, 2, 3]),
        );
        makeRoomForSources(tester);
        final asked = page.open.service.episodeLoads;
        asked.single.answer(tmdbEpisodesAt(1001, 1, 3));
        await page.settle();
        await page.season(3);
        asked.last.answer(tmdbEpisodesAt(1001, 3, 3));
        await page.settle();
        await page.menuOf(2, season: 3);
        await tester.tap(
          find.widgetWithText(NfMenuRow, 'Mark as watched up to here'),
        );
        await tester.pump();
        return page;
      }

      EpisodeLook look(WidgetTester tester) => tester
          .widgetList<EpisodeCard>(find.byType(EpisodeCard))
          .map((card) => card.look)
          .firstWhere((look) => look.episode.episode == 2);

      testWidgets('asks for it, and the card says so after half a second', (
        tester,
      ) async {
        final page = await onThird(tester);
        final asked = page.open.service.episodeLoads;
        expect(asked.last.season, 2);
        await tester.pump(const Duration(milliseconds: 400));
        expect(look(tester).isWaiting, isFalse);
        await tester.pump(const Duration(milliseconds: 200));
        expect(look(tester).status, 'Loading Season 2…');
        expect(look(tester).isWaiting, isTrue);
        expect(find.text('Loading Season 2…'), findsOneWidget);

        asked.last.answer(tmdbEpisodesAt(1001, 2, 3));
        await page.settle();
        expect(look(tester).isWaiting, isFalse);
        expect(look(tester).status, 'Watched');
        expect(_toast('8 episodes marked as watched'), findsOneWidget);
      });

      testWidgets('that comes at once says nothing of it', (tester) async {
        final page = await onThird(tester);
        page.open.service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          expect(find.textContaining('Loading'), findsNothing);
        }
        expect(_toast('8 episodes marked as watched'), findsOneWidget);
      });

      testWidgets("that doesn't come: nothing is marked, and it says so", (
        tester,
      ) async {
        final page = await onThird(tester);
        page.open.service.episodeLoads.last.fail(const TmdbOffline());
        await page.settle();
        expect(
          _toast("Couldn't load Season 2. Nothing was marked."),
          findsOneWidget,
        );
        expect(look(tester).isWaiting, isFalse);
        expect(look(tester).status, isNot('Watched'));
        expect(findStop(titleUndoStop), findsNothing);
      });
    });
  });

  group('Undo over the episodes', () {
    testWidgets('is there as long as there is something to take back, in the '
        "count's place, and nothing beside it moves", (tester) async {
      final page = await openOverStores(tester);
      final order = tester.getRect(findStop(titleOrderStop));
      final cards = tester.getRect(findStop(episodeStopOf(1)));
      expect(findStop(titleUndoStop), findsNothing);
      await page.menuOf(1);
      await page.pick('Mark as watched');
      expect(find.byMaterialTooltip('Undo: $_marked'), findsOneWidget);
      expect(tester.getRect(findStop(titleOrderStop)), order);
      expect(tester.getRect(findStop(episodeStopOf(1))), cards);

      // Long after the toast.
      await tester.pump(const Duration(seconds: 10));
      await page.settle();
      expect(_toast(_marked), findsNothing);
      await tester.tap(findStop(titleUndoStop));
      await page.settle();
      expect(page.play, 'Play S1 E1');
      expect(_toast('Undone'), findsOneWidget);
      expect(findStop(titleUndoStop), findsNothing);
    });

    testWidgets('pressed twice in one frame undoes once, and says so once', (
      tester,
    ) async {
      final page = await openOverStores(tester);
      await page.menuOf(1);
      await page.pick('Mark as watched');
      final at = tester.getCenter(findStop(titleUndoStop));
      await tester.tapAt(at);
      await tester.tapAt(at);
      await page.settle();
      expect(_toast('Undone'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await page.settle();
      expect(_toast('Undone'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a second change takes the place of the first, in the toast '
        'and in the tool', (tester) async {
      final page = await openOverStores(tester);
      await page.menuOf(1);
      await page.pick('Mark as watched');
      await page.menuOf(1);
      await page.pick('Mark as unwatched');
      const second = '1 episode marked as unwatched';
      expect(_toast(_marked), findsNothing);
      expect(_toast(second), findsOneWidget);
      expect(find.byMaterialTooltip('Undo: $second'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await page.settle();
      expect(page.status(1), 'Watched');
      expect(findStop(titleUndoStop), findsNothing);
    });

    testWidgets('the one in the toast still works when the page has closed', (
      tester,
    ) async {
      final page = await openOverStores(tester);
      await page.menuOf(1);
      await page.pick('Mark as watched');
      expect(await page.markRows(), hasLength(1));
      page.open.isOpen.value = false;
      await page.settle();
      expect(_toast(_marked), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await page.settle();
      expect(await page.markRows(), isEmpty);
      expect(_toast('Undone'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets("the system's keys do it as well, and with nothing to take "
        'back they do nothing', (tester) async {
      final page = await openOverStores(
        tester,
        preset: FormFactorPreset.desktop,
      );
      final isMac = defaultTargetPlatform == TargetPlatform.macOS;
      final modifier = isMac
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      Future<void> undoKeys() async {
        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(modifier);
        await page.settle();
      }

      await undoKeys();
      expect(_toast('Undone'), findsNothing);

      // By the mouse, which puts the focus on nothing.
      await tester.tap(
        findStop(episodeStopOf(1)),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await page.pick('Mark as watched');
      expect(page.play, 'Play S1 E2');
      await undoKeys();
      expect(_toast('Undone'), findsOneWidget);
      expect(page.play, 'Play S1 E1');
      await undoKeys();
      expect(page.play, 'Play S1 E1');
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('an iPad: after a touch, which leaves the focus nowhere, ⌘ + Z '
        'takes the mark back', (tester) async {
      final page = await openOverStores(
        tester,
        preset: FormFactorPreset.tabletLandscape,
      );
      await page.menuOf(1);
      await page.pick('Mark as watched');
      expect(await page.markRows(), hasLength(1));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await page.settle();
      expect(await page.markRows(), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  group('the menu', () {
    testWidgets('opens once, and gives the focus back to its episode', (
      tester,
    ) async {
      final page = await openOverStores(
        tester,
        preset: FormFactorPreset.desktop,
      );
      await tabTo(tester, episodeStopOf(2), max: 40);
      // Two in one frame.
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.text('Mark as watched'), findsOneWidget);
      expectFocus('menu.0');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(find.byType(NfMenuRow), findsNothing);
      expectFocus(episodeStopOf(2));

      await press(tester, 'M');
      await tester.pumpAndSettle();
      await press(tester, 'DO');
      await page.settle();
      expect(_toast(_marked), findsOneWidget);
      expectFocus(episodeStopOf(2));
    });

    for (final (name, start, word) in [
      ('takes a place', _mpv.starts[TargetPlatform.linux]!, 'Resume'),
      ('starts at the beginning', const MacAppStart('Stand-in'), 'Play'),
    ]) {
      testWidgets(
        'of an episode that was begun says $word where another player '
        '$name',
        (tester) async {
          final series = skyLoaded(
            title: 'Glass Harbor',
            episodes: episodesOf(3),
          );
          final page = await openTitle(
            tester,
            series,
            window: const Size(390, 2400),
            history: FakeHistory(
              row: rowOf(series.item.url, series.item.episodes!.first),
            ),
            otherPlayer: OtherPlayer(_mpv, start),
          );
          await page.land();
          await letLand(tester);
          await tester.longPress(findStop('title-episode-1-1'));
          await tester.pumpAndSettle();
          expect(
            tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)).first.label,
            word,
          );
        },
      );
    }

    testWidgets('whose page goes under it does nothing', (tester) async {
      final page = await openOverStores(tester);
      await page.menuOf(1);
      page.open.isOpen.value = false;
      await page.settle();
      if (find.byType(NfMenuRow).evaluate().isNotEmpty) {
        await page.pick('Mark as watched');
      }
      expect(_toast(_marked), findsNothing);
      expect(await page.markRows(), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('of a Stremio episode opens the add-ons first of all', (
      tester,
    ) async {
      final page = await openOverStores(
        tester,
        loaded: stremioLoaded(
          type: 'series',
          videos: [
            for (var n = 1; n <= 3; n++)
              StremioVideo(
                id: 'tt1:1:$n',
                title: 'Part $n',
                season: 1,
                episode: n,
              ),
          ],
        ),
      );
      await page.menuOf(1);
      await page.pick('Search Stremio add-ons');
      expect(findStop('sources-close'), findsOneWidget);
    });

    for (final width in [320.0, 360.0]) {
      testWidgets('is whole at 200 % on $width dp, and so are the tools with '
          'Undo and without it', (tester) async {
        final page = await openOverStores(
          tester,
          window: Size(width, 800),
          textScale: 2,
        );
        // The tools aren't laid out yet at this size.
        for (final it in [
          findStop(titleOrderStop),
          findStop(episodeStopOf(2)),
        ]) {
          await tester.scrollUntilVisible(
            it,
            200,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 30,
          );
          await tester.pumpAndSettle();
        }
        final tools = tester.getSize(find.byType(EpisodeTools));
        await page.menuOf(2);
        for (final row in tester.widgetList<NfMenuRow>(
          find.byType(NfMenuRow),
        )) {
          final text = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(row.label),
              matching: find.byType(RichText),
            ),
          );
          expect(text.didExceedMaxLines, isFalse, reason: row.label);
        }
        await page.pick('Mark as watched up to here');
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(EpisodeTools)), tools);
        final undo = tester.getRect(findStop(titleUndoStop));
        expect(undo.left, greaterThanOrEqualTo(0));
        expect(undo.right, lessThanOrEqualTo(width));
        expect(
          undo.overlaps(tester.getRect(findStop(titleOrderStop))),
          isFalse,
        );
      });
    }
  });

  group('on a TV', () {
    testWidgets('OK held opens the menu and never plays, and after a mark Undo '
        'is one press over the grid', (tester) async {
      final page = await openOverStores(tester, preset: FormFactorPreset.tv);
      expectFocus('title-play');
      await press(tester, 'D');
      for (var i = 0; i < 6 && focusedStopId() != episodeStopOf(1); i++) {
        await press(tester, 'D');
      }
      expectFocus(episodeStopOf(1));
      await hold(
        tester,
        'O',
        repeats: 6,
        initialDelay: const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
      expect(find.text('S1 E1'), findsOneWidget);
      expect(page.open.navigator.launches, isEmpty);
      expectFocus('menu.0');
      await press(tester, 'DO');
      await page.settle();
      expect(page.status(1), 'Watched');
      expect(_toast('$_marked. Undo is above the episodes.'), findsOneWidget);
      expect(find.text('Undo'), findsNothing, reason: 'no button can be hit');
      expectFocus(episodeStopOf(1));

      await press(tester, 'U');
      expectFocus(titleUndoStop);
      await press(tester, 'D');
      expectFocus(episodeStopOf(1));
      await press(tester, 'UO');
      await page.settle();
      expect(page.play, 'Play S1 E1');
      expect(findStop(titleUndoStop), findsNothing);
      expectFocus(titleOrderStop);
      expect(page.open.navigator.launches, isEmpty);
    });
  });
}
