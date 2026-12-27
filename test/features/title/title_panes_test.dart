// The title page in two panes and in a wide window (plan 4B, Task 4B-7): the
// story and the episodes beside it or under it, what a turned or a dragged window
// keeps, and where the keys go. Which window has which layout is
// title_layouts_test.dart's, and the darkening the kit's
// nf_title_backdrop_test.dart's.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/episode_card.dart'
    show EpisodeCard;
import 'package:skystream/features/title/presentation/first_picture.dart'
    show FirstPicture;
import 'package:skystream/features/title/presentation/season_chips.dart'
    show SeasonChips;
import 'package:skystream/features/title/presentation/title_page_view.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/watch_fakes.dart';

const _tablet = Size(1024, 768);
const _low = Size(844, 390);
const _desktop = Size(1440, 900);
const _phone = Size(390, 844);

const _art = 'https://img.test/back.png';

/// A series of [seasons] seasons with [count] episodes each, and a text of more
/// lines than show.
LoadedTitle _series({
  int seasons = 2,
  int count = 20,
  String name = 'Glass Harbor',
}) {
  final series = skyLoaded(
    title: name,
    type: MultimediaContentType.series,
    episodes: [
      for (var season = 1; season <= seasons; season++)
        ...episodesAt('https://site.test', count, season: season),
    ],
  );
  return LoadedTitle(
    series.item.copyWith(
      year: 2026,
      status: ShowStatus.ongoing,
      duration: 48,
      score: 7.8,
      description: 'A rescue pilot and a disgraced mountain guide climb. ' * 20,
      bannerUrl: _art,
      tags: const ['Drama', 'Adventure'],
    ),
    series.origin,
  );
}

LoadedTitle _film({String name = 'Glass Harbor'}) {
  final film = skyLoaded(title: name);
  return LoadedTitle(
    film.item.copyWith(
      year: 2026,
      description: 'A desert planet. ' * 60,
      bannerUrl: _art,
    ),
    film.origin,
  );
}

/// Names of about fifty letters. The second has long words.
const _fifty = 'The Long Way Round the Last Lighthouse of Glass Bay';
const _longWords = 'Superintendent Featherstonehaugh Investigates Again';

final _play = findStop('title-play');
final _back = findStop('title-back');
final _name = find.byKey(const ValueKey<String>('title-name'));
final _chips = find.byType(SeasonChips);
final _backdrop = find.byType(NfTitleBackdrop);
final Finder _pane = _groupOf('title-pane');
final Finder _story = _groupOf('title-story');

Finder _groupOf(String id) =>
    find.byWidgetPredicate((widget) => widget is FocusGroup && widget.id == id);

Finder _episode(int number, {int season = 1}) =>
    findStop('title-episode-$season-$number');

ScrollPosition _positionIn(WidgetTester tester, Finder part) => tester
    .stateList<ScrollableState>(
      find.descendant(of: part, matching: find.byType(Scrollable)),
    )
    .firstWhere((it) => it.position.axis == Axis.vertical)
    .position;

Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle loaded, {
  required Size window,
  MultimediaContentType? seeded = MultimediaContentType.series,
  Locale? locale,
  FakeHistory? history,
  double textScale = 1,
  bool lands = true,
}) async {
  final page = await openTitle(
    tester,
    loaded,
    preset: FormFactorPreset.desktop,
    window: window,
    locale: locale,
    history: history,
    textScale: textScale,
    seed: seedOf(loaded, type: seeded, year: 2026),
  );
  if (lands) await page.land();
  return page;
}

/// Presses Tab until [stop] has the focus.
Future<void> _tabTo(WidgetTester tester, String stop) async {
  for (var i = 0; i < 40 && focusedStopId() != stop; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(focusedStopId(), stop);
  await tester.pumpAndSettle();
}

/// The first episode whose card shows below [top], by its number.
int _firstBelow(WidgetTester tester, double top) {
  final cards = [
    for (final card in find.byType(EpisodeCard).evaluate())
      (
        (card.widget as EpisodeCard).look.episode.episode,
        tester.getRect(find.byElementPredicate((other) => other == card)),
      ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return cards.firstWhere((card) => card.$2.bottom > top + 1).$1;
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a series has its episodes beside its story, or under it over '
      'the full width; a film has none beside it', (tester) async {
    final series = _series();
    final film = _film();
    for (final (loaded, seeded, window, hasPane) in [
      (series, MultimediaContentType.series, _tablet, true),
      (series, MultimediaContentType.series, _low, true),
      (series, MultimediaContentType.series, _desktop, false),
      (film, MultimediaContentType.movie, _tablet, false),
      (film, MultimediaContentType.movie, _low, false),
      (film, MultimediaContentType.movie, _desktop, false),
    ]) {
      final what = '${loaded == film ? 'film' : 'series'} at $window';
      await _open(tester, loaded, window: window, seeded: seeded);
      expect(tester.takeException(), isNull, reason: what);
      expect(_pane, hasPane ? findsOneWidget : findsNothing, reason: what);
      expect(_backdrop, findsOneWidget, reason: what);
      expect(
        find.byKey(const ValueKey<String>('title-poster')),
        findsNothing,
        reason: what,
      );
      final gutter = tester.element(_play).nf.spacing.gutter;
      expect(tester.getRect(_play).left, gutter, reason: what);
      if (loaded == film) continue;
      final card = tester.getRect(find.byType(EpisodeCard).first);
      final story = tester.getRect(_story);
      if (hasPane) {
        expect(card.left, greaterThanOrEqualTo(story.right), reason: what);
        expect(card.top, lessThan(tester.getRect(_play).top), reason: what);
        expect(card.right, lessThan(window.width), reason: what);
      } else {
        expect(card.top, greaterThan(tester.getRect(_play).bottom));
        expect(tester.getRect(_chips).width, window.width);
      }
    }
  });

  group('nothing that is right moves', () {
    for (final (window, name) in [
      (_tablet, 'Glass Harbor'),
      (_low, 'Glass Harbor'),
      (_desktop, 'Glass Harbor'),
      // Where a name has five lines, whatever the title is.
      (const Size(860, 700), _fifty),
    ]) {
      for (final (what, loaded, seeded) in [
        ('a series', _series(name: name), MultimediaContentType.series),
        ('a film', _film(name: name), MultimediaContentType.movie),
        ('a series its card took for a film', _series(name: name), null),
        (
          'a film its card took for a series',
          _film(name: name),
          MultimediaContentType.series,
        ),
      ]) {
        testWidgets('$what lands at ${window.width.round()} by '
            '${window.height.round()}', (tester) async {
          final page = await _open(
            tester,
            loaded,
            window: window,
            seeded: seeded,
            lands: false,
          );
          final before = standing(tester);
          expect(before, contains('button title-play'));
          await page.land();
          final after = standing(tester);
          for (final MapEntry(:key, :value) in before.entries) {
            expect(after[key], value, reason: key);
          }
        });
      }
    }
  });

  testWidgets('from right to left the panes change sides', (tester) async {
    for (final window in [_tablet, _low]) {
      await _open(tester, _series(), window: window);
      final story = tester.getRect(_story);
      final pane = tester.getRect(_pane);
      final play = tester.getRect(_play);
      final card = tester.getRect(find.byType(EpisodeCard).first);
      await _open(
        tester,
        _series(),
        window: window,
        locale: const Locale('ar'),
      );
      expect(tester.takeException(), isNull);
      for (final (was, now) in [
        (story, _story),
        (pane, _pane),
        (play, _play),
        (card, find.byType(EpisodeCard).first),
      ]) {
        final at = tester.getRect(now);
        expect(at.right, moreOrLessEquals(window.width - was.left));
      }
    }
  });

  group('a low window', () {
    for (final (what, left, right) in [
      ('without a cut-out', 0.0, 0.0),
      ('with one at its start', 47.0, 0.0),
      ('with one at its end', 0.0, 47.0),
    ]) {
      testWidgets('has the episodes in a panel, $what', (tester) async {
        // The preset's pixels are as large as the page's.
        final cut = FakeViewPadding(left: left, right: right, bottom: 21);
        tester.view.viewPadding = cut;
        tester.view.padding = cut;
        addTearDown(tester.view.reset);
        await _open(tester, _series(), window: _low);
        final gutter = tester.element(_play).nf.spacing.gutter;
        final panel = tester.getRect(
          find.descendant(of: _pane, matching: find.byType(ClipRRect)).first,
        );
        expect(panel.right, moreOrLessEquals(844 - right - gutter));
        expect(panel.width, moreOrLessEquals(844 * .42));
        expect((panel.top, panel.bottom), (14, 390 - 14));
        expect(tester.getRect(_play).left, left + gutter);
        // Its disc is clear of the cut-out, in its touch target of 48.
        expect(tester.getRect(_back).left + 4, math.max(32, left));
        // Play, Bookmark and the menu fill the row before the panel.
        expect(
          tester.getRect(findStop('title-menu')).right,
          moreOrLessEquals(panel.left - gutter, epsilon: 4),
        );
      });
    }
  });

  testWidgets('on a device that folds the panes meet at the fold', (
    tester,
  ) async {
    // The preset's pixels are as large as the page's.
    tester.view.displayFeatures = [
      const ui.DisplayFeature(
        bounds: Rect.fromLTRB(480, 0, 500, 800),
        type: ui.DisplayFeatureType.hinge,
        state: ui.DisplayFeatureState.unknown,
      ),
    ];
    addTearDown(tester.view.reset);
    await _open(tester, _series(), window: const Size(980, 800));
    expect(tester.getRect(_story).right, 480);
    expect(tester.getRect(_pane).left, 500);
    await _open(
      tester,
      _series(),
      window: const Size(980, 800),
      locale: const Locale('ar'),
    );
    expect(tester.getRect(_story).left, 500);
    expect(tester.getRect(_pane).right, 480);
  });

  testWidgets('each pane scrolls on its own: the seasons stay over the '
      'episodes, and the bar over the story alone', (tester) async {
    await _open(tester, _series(), window: _tablet);
    final chips = tester.getRect(_chips);
    final play = tester.getRect(_play);
    await tester.drag(find.byType(EpisodeCard).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(_positionIn(tester, _pane).pixels, greaterThan(300));
    expect(_positionIn(tester, _story).pixels, 0);
    expect(tester.getRect(_chips), chips);
    expect(tester.getRect(_play), play);

    final list = _positionIn(tester, _pane).pixels;
    final story = _positionIn(tester, _story);
    await tester.tap(findStop('title-read-more'));
    await tester.pumpAndSettle();
    expect(story.maxScrollExtent, greaterThan(300));
    story.jumpTo(story.maxScrollExtent);
    await tester.pump();
    await tester.pump();
    expect(_positionIn(tester, _pane).pixels, list);
    final bar = tester.getRect(findStop('title-bar-bookmark'));
    expect(bar.right, lessThanOrEqualTo(tester.getRect(_story).right));
  });

  testWidgets('another season opens in its place, and the story stays', (
    tester,
  ) async {
    await _open(tester, _series(), window: _tablet);
    final play = tester.getRect(_play);
    await tester.tap(findStop('title-season-2'));
    await tester.pumpAndSettle();
    expect(_episode(1, season: 2), findsOneWidget);
    expect(_episode(1), findsNothing);
    expect(tester.getRect(_play), play);
  });

  group('while it loads, and without a title', () {
    testWidgets('the still rows and the states stand where the episodes would '
        'be', (tester) async {
      for (final (window, isBeside) in [
        (_tablet, true),
        (_low, true),
        (_desktop, false),
      ]) {
        final page = await _open(
          tester,
          _series(),
          window: window,
          lands: false,
        );
        final rows = tester.getRect(
          find.byKey(const ValueKey<String>('title-season-loading')),
        );
        final story = tester.getRect(_story);
        expect(rows.left >= story.right, isBeside, reason: '$window');
        await page.fail(StateError('no such title'));
        final state = tester.getRect(find.byType(NfEmptyState));
        expect(state.left >= story.right, isBeside, reason: '$window');
        expect(findStop('title-retry'), findsOneWidget);
        expect(_play, findsNothing);
        expect(tester.takeException(), isNull, reason: '$window');
      }
    });

    testWidgets("a film's state stands under its story", (tester) async {
      final page = await _open(
        tester,
        _film(),
        window: _tablet,
        seeded: MultimediaContentType.movie,
        lands: false,
      );
      await page.fail(StateError('no such title'));
      expect(_pane, findsNothing);
      expect(
        tester.getRect(find.byType(NfEmptyState)).top,
        greaterThan(tester.getRect(_name).bottom),
      );
    });
  });

  group('a window that is turned or dragged', () {
    testWidgets('keeps the first episode in view: at the top of the list '
        'beside the story, and under the bar in one scroll', (tester) async {
      await _open(tester, _series(count: 200), window: _phone);
      // The range of 41 to 60.
      for (var range = 0; range < 2; range++) {
        await tester.scrollUntilVisible(
          findStop('title-episodes-next'),
          300,
          scrollable: find
              .descendant(of: _story, matching: find.byType(Scrollable))
              .first,
        );
        await tester.pump();
        await tester.tap(findStop('title-episodes-next'));
        await tester.pumpAndSettle();
      }
      final page = _positionIn(tester, _story);
      page.jumpTo(page.pixels + 700);
      await tester.pumpAndSettle();
      final bar = tester.getRect(findStop('title-bar-bookmark')).bottom + 8;
      final first = _firstBelow(tester, bar);
      expect(first, greaterThan(42));

      for (final window in [_low, _tablet, _low]) {
        await resizeTo(tester, window);
        await tester.pumpAndSettle();
        final top = tester.getRect(
          find
              .descendant(of: _pane, matching: find.byType(CustomScrollView))
              .first,
        );
        expect(_firstBelow(tester, top.top), first, reason: '$window');
        expect(_positionIn(tester, _story).pixels, 0, reason: '$window');
        expect(
          find.byType(EpisodeCard).evaluate().length,
          lessThan(20),
          reason: 'only those near the view are built',
        );
      }
      for (final window in [_phone, _desktop, _phone]) {
        await resizeTo(tester, window);
        await tester.pumpAndSettle();
        final foot = tester.getRect(findStop('title-bar-bookmark')).bottom;
        final episode = _firstBelow(tester, foot + 8);
        // In a row of three the first of it.
        expect(episode, lessThanOrEqualTo(first), reason: '$window');
        // A window that shows the page's end can't bring it higher.
        final page = _positionIn(tester, _story);
        if (page.pixels < page.maxScrollExtent) {
          expect(episode, greaterThan(first - 4), reason: '$window');
        }
      }
    });

    testWidgets('its picture stands where the story is, from the very frame in '
        'which the window grows', (tester) async {
      const art = 'https://img.test/art.png';
      final series = _series();
      final loaded = LoadedTitle(
        series.item.copyWith(bannerUrl: art),
        series.origin,
      );
      for (final (from, to) in const [
        (Size(1100, 800), Size(1300, 800)),
        (Size(1300, 800), Size(1100, 800)),
      ]) {
        final page = await _open(tester, loaded, window: from);
        await page.pictures.give(tester, art);
        _positionIn(tester, _story).jumpTo(200);
        await tester.pumpAndSettle();
        await resizeTo(tester, to);
        final stands = await pixelsOf(tester);
        tester.renderObject(_backdrop).markNeedsPaint();
        await tester.pump();
        final right = await pixelsOf(tester);
        for (final row in [4, 60, 400, 560]) {
          expect(
            stands.brightest(row: row),
            right.brightest(row: row),
            reason: '$from to $to, row $row',
          );
        }
      }
    });

    testWidgets('stays at its start with the list at its start', (
      tester,
    ) async {
      await _open(tester, _series(), window: _tablet);
      for (final window in [_phone, _low, _desktop, _tablet]) {
        await resizeTo(tester, window);
        await tester.pumpAndSettle();
        expect(_positionIn(tester, _story).pixels, 0, reason: '$window');
        expect(_play, findsOneWidget);
      }
      expect(_positionIn(tester, _pane).pixels, 0);
    });

    testWidgets('dragged from 1300 to 500 and back it keeps the open text, the '
        'season and the focus, which is in view', (tester) async {
      await _open(tester, _series(), window: const Size(1300, 800));
      await tester.tap(findStop('title-season-2'));
      await tester.pumpAndSettle();
      await tester.tap(findStop('title-read-more'));
      await tester.pumpAndSettle();
      await _tabTo(tester, 'title-episode-2-1');
      const stop = 'title-episode-2-17';
      for (var i = 0; i < 30 && focusedStopId() != stop; i++) {
        final at = int.parse(focusedStopId()!.split('-').last);
        await tester.sendKeyEvent(
          at + 3 <= 17
              ? LogicalKeyboardKey.arrowDown
              : LogicalKeyboardKey.arrowRight,
        );
        await tester.pumpAndSettle();
      }
      expect(focusedStopId(), stop);
      for (final width in [
        for (var width = 1300.0; width >= 500; width -= 50) width,
        for (var width = 500.0; width <= 1300; width += 50) width,
      ]) {
        await resizeTo(tester, Size(width, 800));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width');
        expect(focusedStopId(), stop, reason: '$width');
        final card = tester.getRect(findStop(stop));
        expect(card.top, greaterThanOrEqualTo(0), reason: '$width');
        expect(card.bottom, lessThanOrEqualTo(800), reason: '$width');
      }
      final text = tester.renderObject<RenderParagraph>(
        find
            .descendant(
              of: _story,
              matching: find.textContaining(
                'disgraced',
                findRichText: true,
                skipOffstage: false,
              ),
              skipOffstage: false,
            )
            .first,
      );
      expect(text.maxLines, isNull, reason: 'the text is open');
    });

    testWidgets('has the same story, not a new one', (tester) async {
      await _open(tester, _series(), window: _tablet);
      final hero = find.byType(NfTitleHero);
      final before = tester.element(hero);
      final chips = tester.element(_chips);
      for (final window in [_phone, _low, _desktop, _tablet]) {
        await resizeTo(tester, window);
        expect(tester.element(hero), same(before), reason: '$window');
        expect(tester.element(_chips), same(chips), reason: '$window');
      }
    });
  });

  group('the keys', () {
    for (final locale in [null, const Locale('ar')]) {
      final (onward, back) = locale == null
          ? (LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowLeft)
          : (LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight);
      testWidgets(
        'go from the story to the episode that Play plays and back to '
        'where they came from: ${locale ?? 'ltr'}',
        (tester) async {
          final loaded = _series();
          await _open(
            tester,
            loaded,
            window: _tablet,
            locale: locale,
            history: FakeHistory(
              row: rowOf(loaded.item.url, loaded.item.episodes![2]),
            ),
          );
          await _tabTo(tester, 'title-play');
          Future<void> press(LogicalKeyboardKey key) async {
            await tester.sendKeyEvent(key);
            await tester.pumpAndSettle();
          }

          await press(onward);
          expect(focusedStopId(), 'title-bookmark');
          await press(onward);
          expect(focusedStopId(), 'title-menu');
          await press(onward);
          expect(focusedStopId(), 'title-episode-1-3');
          await press(LogicalKeyboardKey.arrowDown);
          expect(focusedStopId(), 'title-episode-1-4');
          await press(back);
          expect(focusedStopId(), 'title-menu');
          await press(LogicalKeyboardKey.arrowDown);
          expect(focusedStopId(), 'title-read-more');
          await press(onward);
          expect(focusedStopId(), 'title-episode-1-4');
          await press(back);
          expect(focusedStopId(), 'title-read-more');
        },
      );
    }

    testWidgets('Tab goes through the story, then the episodes', (
      tester,
    ) async {
      await _open(tester, _series(), window: _tablet);
      final order = <String?>[];
      for (var i = 0; i < 10; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        order.add(focusedStopId());
      }
      expect(order, [
        'title-back',
        'title-play',
        'title-bookmark',
        'title-menu',
        'title-read-more',
        'title-season-1',
        'title-season-2',
        'title-order',
        'title-select',
        'title-episode-1-1',
      ]);
    });

    testWidgets('Page Down scrolls the pane with the focus, and the episodes '
        'without one', (tester) async {
      await _open(tester, _series(), window: _low);
      double list() => _positionIn(tester, _pane).pixels;
      double story() => _positionIn(tester, _story).pixels;
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      expect(list(), greaterThan(100));
      expect(story(), 0);
      final was = list();
      await _tabTo(tester, 'title-play');
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      expect(story(), greaterThan(50));
      expect(list(), was);
    });
  });

  // Beside the episodes the picture lies behind the name. It is dark from as
  // many lines on as the name has there, so both have to count alike.
  testWidgets('the picture is dark from the first line of a name on, however '
      'wide the window', (tester) async {
    await _open(
      tester,
      _series(name: 'The Long Way Round the Lighthouse at Glass Harbor'),
      window: _tablet,
    );
    final lines = <int>{};
    for (var width = 840.0; width < 1200; width += 20) {
      await resizeTo(tester, Size(width, 768));
      await tester.pumpAndSettle();
      final name = tester.getRect(_name);
      final dark = tester.widget<NfTitleBackdrop>(_backdrop).nameTop!;
      // Give or take what the font rounds a line by: a line is 48.
      expect(dark, closeTo(name.top, 6), reason: 'in a window $width wide');
      lines.add(name.height ~/ 48);
    }
    expect(lines.length, greaterThan(1), reason: 'not all of one kind: $lines');
  });

  testWidgets('a long name stands whole, on a tablet and a desktop too', (
    tester,
  ) async {
    const long = 'The Long Way Round the Last Lighthouse at Glass Harbor';
    const longest = '$long and the Whole Unlikely Way Back';
    // Beside the episodes a tablet's pane is narrow.
    for (final (window, name, lines) in [
      (_tablet, long, 3),
      (_desktop, longest, 3),
      (const Size(834, 1194), longest, 3),
    ]) {
      await _open(tester, _series(name: name), window: window);
      final drawn = tester.renderObject<RenderParagraph>(
        find.descendant(of: _name, matching: find.byType(RichText)),
      );
      expect(drawn.didExceedMaxLines, isFalse, reason: '$window');
      // With one line less it would be cut.
      expect(drawn.size.height ~/ 48, lines, reason: '$window');
    }
  });

  for (final (what, loaded, scale) in [
    for (final scale in [1.0, 1.3, 2.0]) ...[
      ('a series', _series(name: _fifty), scale),
      ('a series with long words', _series(name: _longWords), scale),
    ],
    ('a film', _film(name: _fifty), 1.0),
  ]) {
    testWidgets('a name of fifty letters stands whole in every window from 840 '
        'to 1200 dp: $what, with text x$scale', (tester) async {
      for (var width = 840.0; width < 1200; width += 30) {
        await _open(tester, loaded, window: Size(width, 720), textScale: scale);
        final drawn = tester.renderObject<RenderParagraph>(
          find.descendant(of: _name, matching: find.byType(RichText)),
        );
        expect(drawn.didExceedMaxLines, isFalse, reason: '$width');
        expect(tester.getRect(_play).bottom, lessThan(720), reason: '$width');
      }
    });
  }

  // Phase 4's final review, I1: a long name never takes Play off the screen.
  for (final (window, scale, bars) in [
    (const Size(962, 601), 2.0, 0.0),
    (const Size(840, 480), 1.0, 0.0),
    (const Size(840, 640), 1.3, 0.0),
    (const Size(840, 640), 2.0, 0.0),
    // The system's own bars take of it.
    (const Size(960, 600), 1.3, 24.0),
  ]) {
    testWidgets('in a low window Play stays on the screen under a long name: '
        '${window.width.round()} by ${window.height.round()} with text '
        'x$scale${bars > 0 ? ' and bars' : ''}', (tester) async {
      // The preset's pixels are as large as the page's.
      tester.view.viewPadding = FakeViewPadding(top: bars, bottom: 2 * bars);
      addTearDown(tester.view.reset);
      await _open(
        tester,
        _series(name: 'Watch Glass Harbor Full HD Free Online ' * 5),
        window: window,
        textScale: scale,
      );
      expect(
        tester.getRect(_play).bottom,
        lessThanOrEqualTo(window.height - 2 * bars),
      );
    });
  }

  testWidgets('the picture goes away with the story, and a scroll builds '
      'nothing of the page', (tester) async {
    for (final window in [_tablet, _desktop]) {
      await _open(tester, _series(), window: window);
      await tester.pumpAndSettle();
      final built = <Type>[];
      debugOnRebuildDirtyWidget = (element, _) =>
          built.add(element.widget.runtimeType);
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      _positionIn(tester, _story).jumpTo(40);
      await tester.pump();
      debugOnRebuildDirtyWidget = null;
      expect(built, isNot(contains(TitlePageView)), reason: '$window');
      expect(built, isNot(contains(FirstPicture)), reason: '$window');
      expect(built, isNot(contains(NfTitleBackdrop)), reason: '$window');
      final art = find.byWidgetPredicate(
        (it) => it is NfArtwork && it.url == _art,
      );
      expect(tester.getRect(art).top, -40, reason: '$window');
    }
  });
}
