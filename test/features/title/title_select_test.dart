// Selecting episodes on a title's page and marking them together (plan 4E, Task
// 4E-4; 4E-R3, 4E-R4), over the app's own stores: how it begins and ends, what
// each press does meanwhile, by finger, mouse, keyboard and remote, and that the
// bar hides nothing. Which episodes are ticked is title_selection_test.dart's.
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfDock, NfMenuRow, NfToolbar;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_list.dart'
    show nextEpisodesStop;
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show EpisodeTools, titleSelectStop, titleUndoStop;
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;
import 'package:skystream/features/title/presentation/selection_bar.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/app_golden.dart';
import '../../support/fake_title_downloads.dart';
import 'support/page_support.dart' show tmdbSeries;
import 'support/sources_fakes.dart';
import 'support/stores_page.dart';
import 'support/title_fakes.dart';

const _close = '$selectionBar.close', _all = '$selectionBar.all';
const _watched = '$selectionBar.watched',
    _unwatched = '$selectionBar.unwatched';

/// One season of 45.
final _long = skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: episodesOf(45),
);

/// Marks that can't be written.
final class _Refusing extends EpisodeWatchStore {
  _Refusing(super.db);

  @override
  Future<MarksChange> change(Map<String, bool> marks) =>
      Future.error(StateError('the disk is full'));
}

extension on StoresPage {
  /// Whether the card of each of the first three episodes is ticked, or null
  /// where cards show no tick.
  List<bool?> get ticks => ticksOf(1);

  List<bool?> ticksOf(int season) => [
    for (var n = 1; n <= 3; n++)
      tester
          .widget<EpisodeCard>(
            find.ancestor(
              of: findStop(episodeStopOf(n, season: season)),
              matching: find.byType(EpisodeCard),
            ),
          )
          .look
          .isTicked,
  ];

  Future<void> tap(String stop) async {
    await tester.tap(findStop(stop));
    await settle();
  }
}

/// A page on a phone that is so tall that three cards are built.
Future<StoresPage> _openTall(
  WidgetTester tester, {
  LoadedTitle? loaded,
  EpisodeWatchStore Function(AppDatabase db)? marks,
  FakeTitleDownloads? downloads,
}) => openOverStores(
  tester,
  loaded: loaded,
  marks: marks,
  downloads: downloads,
  window: const Size(390, 1600),
);

void main() {
  setUpAll(loadAppTestFonts);

  group('by finger', () {
    testWidgets('the button begins it, a tap ticks and plays nothing, and what '
        'is ticked is marked together', (tester) async {
      final page = await _openTall(tester);
      expect(page.ticks, [null, null, null]);
      await page.tap(titleSelectStop);
      expect(page.ticks, [false, false, false]);
      expect(find.text('0 selected'), findsOneWidget);
      // With none ticked nothing can be marked.
      await page.tap(_watched);
      expect(find.text('0 selected'), findsOneWidget);

      await page.tap(episodeStopOf(1));
      await page.tap(episodeStopOf(3));
      expect(page.ticks, [true, false, true]);
      expect(find.text('2 selected'), findsOneWidget);
      await page.tap(episodeStopOf(3));
      await page.tap(episodeStopOf(2));
      expect(page.ticks, [true, true, false]);
      expect(page.open.navigator.launches, isEmpty);

      await page.tap(_watched);
      expect(find.byType(NfToolbar), findsNothing);
      expect(page.ticks, [null, null, null]);
      expect([page.status(1), page.status(2)], ['Watched', 'Watched']);
      expect(page.status(3), isNot('Watched'));
      expect(page.play, 'Play S1 E3');
      expect(find.text('2 episodes marked as watched'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await page.settle();
      expect(page.play, 'Play S1 E1');
      expect(await page.markRows(), isEmpty);
    });

    for (final (preset, window) in [
      (FormFactorPreset.phonePortrait, const Size(390, 1600)),
      (FormFactorPreset.tabletLandscape, null),
    ]) {
      testWidgets('a tap ticks an episode whose menu was left by Back: '
          '${preset.name}', (tester) async {
        final page = await openOverStores(
          tester,
          preset: preset,
          window: window,
        );
        await tester.longPress(findStop(episodeStopOf(2)));
        await page.settle();
        expect(find.byType(NfMenuRow), findsWidgets);
        await tester.binding.handlePopRoute();
        await page.settle();
        expect(find.byType(NfMenuRow), findsNothing);
        await page.tap(titleSelectStop);
        await page.tap(episodeStopOf(2));
        expect(page.ticks, [false, true, false]);
        expect(find.text('1 selected'), findsOneWidget);
      });
    }

    testWidgets(
      "a menu begins it with its episode, and its last tick ends it",
      (tester) async {
        final page = await _openTall(tester);
        await page.menuOf(2);
        await page.pick('Select');
        expect(page.ticks, [false, true, false]);
        expect(find.text('1 selected'), findsOneWidget);
        await page.tap(episodeStopOf(2));
        expect(page.ticks, [null, null, null]);
        expect(find.byType(NfToolbar), findsNothing);
      },
    );

    testWidgets('meanwhile an episode held has what can be done with all that '
        'are ticked', (tester) async {
      final page = await _openTall(tester);
      await page.tap(titleSelectStop);
      await page.tap(episodeStopOf(1));
      await page.menuOf(2);
      expect(
        [
          for (final row in tester.widgetList<NfMenuRow>(
            find.byType(NfMenuRow),
          ))
            row.label,
        ],
        [
          'Select all',
          'Mark as watched',
          'Mark as unwatched',
          'Stop selecting',
        ],
      );
      await page.pick('Select all');
      expect(page.ticks, [true, true, true]);
      await page.menuOf(1);
      await page.pick('Stop selecting');
      expect(page.ticks, [null, null, null]);
      expect(page.open.navigator.launches, isEmpty);
    });

    testWidgets('Select all takes the season, says how many the title has, and '
        'then takes those', (tester) async {
      final page = await _openTall(tester);
      await page.tap(titleSelectStop);
      await tester.tap(findStop(_all));
      await tester.tap(findStop(_all));
      await page.settle();
      expect(find.text('3 selected'), findsOneWidget, reason: 'pressed twice');
      expect(find.text('All 6'), findsOneWidget);
      await tester.binding.delayed(const Duration(milliseconds: 600));
      await tester.pump();
      await page.tap(_all);
      expect(find.text('6 selected'), findsOneWidget);
      await page.season(2);
      expect(page.ticksOf(2), [true, true, true]);
      await page.tap(_unwatched);
      expect(find.text('6 episodes marked as unwatched'), findsOneWidget);
    });

    testWidgets('a season that is asked for is said in place of the count, and '
        "one that doesn't come leaves all as it was", (tester) async {
      final page = await _openTall(
        tester,
        loaded: tmdbSeries(),
        downloads: FakeTitleDownloads(),
      );
      page.open.calls.switchOn(scrapers: 1);
      bool canSave() =>
          tester
              .widget<NfToolbar>(find.byType(NfToolbar))
              .actions
              .singleWhere((action) => action.id == 'download')
              .onPressed !=
          null;
      final asked = page.open.service.episodeLoads;
      asked.single.answer(tmdbEpisodesAt(1001, 1, 3));
      await page.settle();
      await page.tap(titleSelectStop);
      for (var n = 1; n <= 3; n++) {
        await page.tap(episodeStopOf(n));
      }
      await tester.tap(findStop(_all));
      await tester.pump();
      expect(asked.last.season, 2);
      expect(find.text('3 selected'), findsOneWidget);
      // What it ticks as it comes would be left behind, from the press on.
      expect(canSave(), isFalse);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text('Loading Season 2…'), findsOneWidget);
      expect(canSave(), isFalse);
      asked.last.fail(const TmdbOffline());
      await page.settle();
      expect(find.text('3 selected'), findsOneWidget);
      expect(canSave(), isTrue);
      expect(
        find.text("Couldn't load Season 2. Nothing more was selected."),
        findsOneWidget,
      );
    });

    testWidgets("marks that can't be saved leave them ticked", (tester) async {
      final page = await _openTall(tester, marks: _Refusing.new);
      await page.tap(titleSelectStop);
      await page.tap(episodeStopOf(1));
      await page.tap(_watched);
      expect(find.text("Couldn't save. Nothing was marked."), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
      expect(page.ticks, [true, false, false]);
    });

    testWidgets('Back ends it before it leaves the page, the menu first of '
        'all', (tester) async {
      final page = await _openTall(tester);
      await page.tap(titleSelectStop);
      await page.tap(episodeStopOf(1));
      await page.menuOf(1);
      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await page.settle();
      }

      await back();
      expect(find.byType(NfMenuRow), findsNothing);
      expect(find.text('1 selected'), findsOneWidget);
      await back();
      expect(page.ticks, [null, null, null]);
      expect(find.byType(TitleScreen), findsOneWidget);

      await page.tap(titleSelectStop);
      await page.tap(_close);
      expect(page.ticks, [null, null, null]);
    });

    testWidgets('one tick builds one card again', (tester) async {
      final page = await _openTall(tester);
      await page.tap(titleSelectStop);
      List<EpisodeCard> cards() =>
          tester.widgetList<EpisodeCard>(find.byType(EpisodeCard)).toList();
      final before = cards();
      await page.tap(episodeStopOf(2));
      final after = cards();
      expect(after, hasLength(before.length));
      expect(
        [
          for (final (i, card) in after.indexed)
            if (!identical(card, before[i])) card.look.episode.episode,
        ],
        [2],
      );
    });

    testWidgets('a ticked episode is heard as selected', (tester) async {
      final semantics = tester.ensureSemantics();
      final page = await _openTall(tester);
      await page.tap(titleSelectStop);
      await page.tap(episodeStopOf(1));
      expect(
        tester.getSemantics(findStop(episodeStopOf(1))),
        isSemantics(isSelected: true, hasSelectedState: true),
      );
      expect(
        tester.getSemantics(findStop(episodeStopOf(2))),
        isSemantics(isSelected: false, hasSelectedState: true),
      );
      semantics.dispose();
    });
  });

  group('the bar hides nothing', () {
    testWidgets(
      'the card that it began with is over it, however low it stood',
      (tester) async {
        final page = await openOverStores(
          tester,
          loaded: skyLoaded(
            title: 'Hollow Peak',
            type: MultimediaContentType.series,
            episodes: episodesOf(20),
          ),
        );
        // The lowest card that is whole in the window.
        final window =
            tester.view.physicalSize.height / tester.view.devicePixelRatio;
        var low = 0;
        for (var n = 1; n <= 20; n++) {
          final card = findStop(episodeStopOf(n));
          if (card.evaluate().isEmpty) continue;
          if (tester.getRect(card).bottom <= window) low = n;
        }
        expect(low, greaterThan(0));
        await page.menuOf(low);
        await page.pick('Select');
        expect(
          tester.getRect(findStop(episodeStopOf(low))).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(NfDock)).top),
        );
      },
    );

    for (final (what, window, textScale, safe) in const [
      ('a phone', Size(390, 844), 1.0, 34.0),
      ('a small phone at 200 %', Size(320, 640), 2.0, 34.0),
      ('a phone on its side', Size(844, 390), 1.0, 21.0),
      ('a tablet', Size(834, 1194), 1.0, 20.0),
      ('a desktop', Size(1440, 900), 1.0, 0.0),
    ]) {
      testWidgets('the last card and the way on are over it: $what', (
        tester,
      ) async {
        final page = await openOverStores(
          tester,
          loaded: _long,
          window: window,
          textScale: textScale,
        );
        final ratio = tester.view.devicePixelRatio;
        tester.view.viewPadding = FakeViewPadding(bottom: safe * ratio);
        tester.view.padding = FakeViewPadding(bottom: safe * ratio);
        addTearDown(tester.view.reset);
        await page.settle();
        await tester.scrollUntilVisible(
          findStop(episodeStopOf(1)),
          100,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 30,
        );
        await tester.pumpAndSettle();
        await page.menuOf(1);
        await page.pick('Select');
        final vertical = tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .where((it) => it.position.axis == Axis.vertical);
        for (var i = 0; i < 20; i++) {
          for (final it in vertical) {
            it.position.jumpTo(it.position.maxScrollExtent);
          }
          await tester.pump();
        }
        final bar = tester.getRect(find.byType(NfDock));
        expect(bar.bottom, window.height);
        expect(
          tester.getRect(findStop(nextEpisodesStop)).bottom,
          lessThanOrEqualTo(bar.top),
        );
        for (final stop in [_close, _all, _watched, _unwatched]) {
          final place = tester.getRect(findStop(stop));
          expect(
            place.bottom,
            lessThanOrEqualTo(window.height - safe),
            reason: stop,
          );
          expect(place.left, greaterThanOrEqualTo(0), reason: stop);
          expect(place.right, lessThanOrEqualTo(window.width), reason: stop);
        }
        expect(tester.takeException(), isNull);
      });
    }

    for (final width in [320.0, 360.0]) {
      for (final language in ['en', 'hi', 'kn']) {
        testWidgets('its words are whole on $width dp, beside Download '
            'too: $language', (tester) async {
          final page = await openOverStores(
            tester,
            loaded: _long,
            window: Size(width, 700),
            locale: Locale(language),
            downloads: FakeTitleDownloads(),
          );
          await page.tap(titleSelectStop);
          expect(findStop('$selectionBar.download'), findsOneWidget);
          // Two lines, as without it, but one more where its disc has no room
          // beside the other words, and one where "All" has none on the first.
          expect(
            tester.getSize(find.byType(NfToolbar)).height,
            96 + (width < 360 ? 48 : 0) + (language == 'kn' ? 48 : 0),
            reason: [
              for (final stop in [_all, _watched, _unwatched])
                tester.getRect(findStop(stop)),
            ].join('\n'),
          );
          final texts = find.descendant(
            of: find.byType(NfToolbar),
            matching: find.byType(RichText),
          );
          expect(texts, findsWidgets);
          for (final text in tester.renderObjectList<RenderParagraph>(texts)) {
            expect(
              text.didExceedMaxLines,
              isFalse,
              reason: text.text.toPlainText(),
            );
          }
        });
      }
    }
  });

  group('by mouse and keyboard', () {
    testWidgets("the system's keys select all, Back ends it, and Shift and a "
        'click takes all between', (tester) async {
      final page = await openOverStores(
        tester,
        loaded: _long,
        preset: FormFactorPreset.desktop,
      );
      final isMac = defaultTargetPlatform == TargetPlatform.macOS;
      final modifier = isMac
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      Future<void> allKeys() async {
        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(modifier);
        await page.settle();
      }

      // While nobody selects they do nothing.
      await allKeys();
      expect(find.byType(NfToolbar), findsNothing);
      await page.tap(titleSelectStop);
      await allKeys();
      expect(find.text('45 selected'), findsOneWidget);
      // What the app's Esc does (`BackShortcuts`; title_page_test).
      await tester.binding.handlePopRoute();
      await page.settle();
      expect(page.ticks, [null, null, null]);
      expect(find.byType(TitleScreen), findsOneWidget);

      await page.tap(titleSelectStop);
      await page.tap(episodeStopOf(1));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await page.tap(episodeStopOf(3));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await page.settle();
      expect(page.ticks, [true, true, true]);
      expect(find.text('3 selected'), findsOneWidget);
      // The system's modifier and a click is a tick, as anywhere else.
      await tester.sendKeyDownEvent(modifier);
      await page.tap(episodeStopOf(2));
      await tester.sendKeyUpEvent(modifier);
      expect(page.ticks, [true, false, true]);
      expect(page.open.navigator.launches, isEmpty);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('Select pressed by a key gives the focus to the episodes, and '
        'the bar is reached from the last of them', (tester) async {
      final page = await openOverStores(
        tester,
        preset: FormFactorPreset.desktop,
      );
      await tabTo(tester, titleSelectStop, max: 40);
      await press(tester, 'O');
      await page.settle();
      expectFocus(episodeStopOf(1));
      await press(tester, 'O');
      await page.settle();
      expect(page.ticks, [true, false, false]);
      await tabTo(tester, _watched, max: 40);
      await press(tester, 'O');
      await page.settle();
      expect(page.status(1), 'Watched');
      // The bar has gone, and the focus is where it was among the episodes.
      expectFocus(episodeStopOf(3));
      expect(findStop(titleUndoStop), findsOneWidget);
    });
  });

  group('on a TV', () {
    testWidgets('the bar stands in the place of the tools, one press over the '
        'grid, and nothing under it moves', (tester) async {
      final page = await openOverStores(tester, preset: FormFactorPreset.tv);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus(seasonStop(1));
      await press(tester, 'D');
      await tester.pumpAndSettle();
      final tools = tester.getRect(find.byType(EpisodeTools));
      for (var i = 0; i < 6 && focusedStopId() != titleSelectStop; i++) {
        await press(tester, 'R');
      }
      final card = tester.getRect(findStop(episodeStopOf(1)));
      await press(tester, 'O');
      await page.settle();
      expectFocus(episodeStopOf(1));
      expect(tester.getSize(find.byType(SelectionBar)).height, tools.height);
      // The page may have scrolled for the focus, and the two go together.
      expect(
        tester.getRect(findStop(episodeStopOf(1))).top -
            tester.getRect(find.byType(SelectionBar)).top,
        card.top - tools.top,
      );

      // With none ticked there is nothing but all of them, or an end to it.
      await press(tester, 'U');
      expectFocus(_all);
      await press(tester, 'D');
      expectFocus(episodeStopOf(1));
      await press(tester, 'ORO');
      await page.settle();
      expect(page.ticks, [true, true, false]);
      expect(page.open.navigator.launches, isEmpty);
      await press(tester, 'U');
      expectFocus(_watched);
      await press(tester, 'O');
      await page.settle();
      expect([page.status(1), page.status(2)], ['Watched', 'Watched']);
      expect(
        find.text('2 episodes marked as watched. Undo is above the episodes.'),
        findsOneWidget,
      );
      expectFocus(episodeStopOf(2));
      expect(findStop(titleUndoStop), findsOneWidget);
    });

    testWidgets('OK held has the actions, Back ends it, and the focus stays on '
        'its episode', (tester) async {
      final page = await openOverStores(tester, preset: FormFactorPreset.tv);
      for (var i = 0; i < 6 && focusedStopId() != episodeStopOf(1); i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      await press(tester, 'RM');
      await tester.pumpAndSettle();
      await page.pick('Select');
      expect(page.ticks, [false, true, false]);
      expectFocus(episodeStopOf(2));
      await press(tester, 'M');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NfMenuRow, 'Select all'), findsOneWidget);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(page.ticks, [false, true, false]);
      expectFocus(episodeStopOf(2));
      await press(tester, 'B');
      await page.settle();
      expect(page.ticks, [null, null, null]);
      expect(find.byType(TitleScreen), findsOneWidget);
      expectFocus(episodeStopOf(2));
    });

    testWidgets('from right to left the bar is walked the other way', (
      tester,
    ) async {
      final page = await openOverStores(
        tester,
        preset: FormFactorPreset.tv,
        locale: const Locale('ar'),
      );
      for (var i = 0; i < 6 && focusedStopId() != episodeStopOf(1); i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      await press(tester, 'M');
      await tester.pumpAndSettle();
      final last = tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)).last;
      await page.pick(last.label);
      await press(tester, 'U');
      expectFocus(_watched);
      await press(tester, 'L');
      expectFocus(_unwatched);
      await press(tester, 'L');
      expectFocus(_unwatched);
      await press(tester, 'RRR');
      expectFocus(_close);
      await press(tester, 'U');
      expectFocus(seasonStop(1));
    });

    testWidgets('Up from a card goes to Watched, also when Select all had the '
        'focus before', (tester) async {
      final page = await openOverStores(tester, preset: FormFactorPreset.tv);
      for (var i = 0; i < 8 && focusedStopId() != episodeStopOf(1); i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      await press(tester, 'U');
      for (var i = 0; i < 6 && focusedStopId() != titleSelectStop; i++) {
        await press(tester, 'R');
      }
      await press(tester, 'O');
      await page.settle();
      expectFocus(episodeStopOf(1));
      await press(tester, 'U');
      expectFocus('$selectionBar.all');
      await press(tester, 'D');
      await press(tester, 'O');
      await page.settle();
      await press(tester, 'U');
      expectFocus('$selectionBar.watched');
    });

    testWidgets(
      'Select all of a title of one season turns itself off, and keeps '
      'the focus',
      (tester) async {
        final page = await openOverStores(
          tester,
          preset: FormFactorPreset.tv,
          loaded: skyLoaded(
            title: 'Hollow Peak',
            type: MultimediaContentType.series,
            episodes: episodesOf(3),
          ),
        );
        for (var i = 0; i < 8 && focusedStopId() != episodeStopOf(1); i++) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
        }
        await press(tester, 'U');
        for (var i = 0; i < 6 && focusedStopId() != titleSelectStop; i++) {
          await press(tester, 'R');
        }
        await press(tester, 'O');
        await page.settle();
        await press(tester, 'U');
        expectFocus('$selectionBar.all');
        await press(tester, 'O');
        await page.settle();
        expect(find.text('3 selected'), findsOneWidget);
        // A second OK does nothing, and not what the next button does.
        expectFocus(_all);
        await press(tester, 'O');
        await page.settle();
        expect(find.text('3 selected'), findsOneWidget);
        expect(await page.markRows(), isEmpty);
        await press(tester, 'R');
        expectFocus(_watched);
      },
    );
  });
}
