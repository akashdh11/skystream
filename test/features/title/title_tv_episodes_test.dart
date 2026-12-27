// A series' seasons and episodes on a TV (plan 4C, Task 4C-5): where the cards
// stand, where every key goes from every part of them, that a held key gets
// through and back, what a choice forgets, and where the focus is after the
// player. The page over them is title_page_tv_test.dart's, and which episodes are
// shown title_shelf_range_test.dart's.
import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_list.dart'
    show nextEpisodesStop, seasonRetryStop;
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show titleOrderStop, titleRangeStop, titleSelectStop;
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/app_golden.dart';
import '../../support/own_way.dart' show expectOwnWay;
import 'support/page_support.dart' show tmdbSeries;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/watch_fakes.dart';

const _screen = Rect.fromLTWH(0, 0, 960, 540);

/// A series whose seasons have [counts] episodes. With [kinds] each is there as a
/// Sub and as a Dub.
LoadedTitle _series(List<int> counts, {bool kinds = false}) => skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: [
    for (final (index, count) in counts.indexed)
      for (final kind
          in kinds
              ? const [DubStatus.subbed, DubStatus.dubbed]
              : const [DubStatus.none])
        for (var n = 1; n <= count; n++)
          Episode(
            name: 'The Descent $n',
            url: 'https://site.test/${index + 1}/$n/${kind.name}',
            season: index + 1,
            episode: n,
            runtime: 48,
            description: 'Two of them go down, and one comes back up.',
            dubStatus: kind,
          ),
  ],
);

String _episode(int n, {int season = 1}) => 'title-episode-$season-$n';

/// The page of [loaded] on a TV, everything on it landed. [at]: the episode of
/// its first season that was left half-way, by its number.
Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle loaded, {
  int? at,
  Locale? locale,
  double textScale = 1,
}) async {
  final page = await openTitle(
    tester,
    loaded,
    preset: FormFactorPreset.tv,
    locale: locale,
    textScale: textScale,
    history: FakeHistory(
      row: at == null
          ? null
          : rowOf(
              loaded.item.url,
              loaded.item.episodes!.firstWhere((it) => it.episode == at),
            ),
    ),
  );
  await page.land();
  await tester.pumpAndSettle();
  expectFocus('title-play');
  return page;
}

/// Presses [keys] and lets the page come to rest.
Future<void> _go(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
}

/// Presses [key], and expects the focus to go from [from] to [to].
Future<void> _goes(
  WidgetTester tester,
  String key,
  String from,
  String to,
) async {
  expectFocus(from);
  await _go(tester, key);
  expect(focusedStopId(), to, reason: '$key from $from');
}

/// Goes down from Play to the episodes, and says which it came to.
Future<String> _toEpisodes(WidgetTester tester) async {
  for (var step = 0; step < 4; step++) {
    if (focusedStopId()!.startsWith('title-episode-')) break;
    await _go(tester, 'D');
  }
  return focusedStopId()!;
}

ScrollPosition _positionOf(WidgetTester tester) => tester
    .stateList<ScrollableState>(find.byType(Scrollable))
    .firstWhere((it) => it.position.axis == Axis.vertical)
    .position;

/// Expects what has the focus on the screen, all of it.
void _expectSeen(WidgetTester tester, String when) {
  final stop = focusedStopId();
  expect(stop, isNotNull, reason: when);
  final place = tester.getRect(findStop(stop!));
  expect(
    _screen.contains(place.topLeft) &&
        place.right <= _screen.right &&
        place.bottom <= _screen.bottom,
    isTrue,
    reason: '$stop at $place, $when',
  );
}

/// Covers the page as the player does, [meanwhile] while it is up, and takes the
/// player away again.
Future<void> _play(WidgetTester tester, VoidCallback meanwhile) async {
  final navigator = Navigator.of(tester.element(find.byType(TitleScreen)));
  unawaited(
    navigator.push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) =>
            const Focus(autofocus: true, child: SizedBox.expand()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  meanwhile();
  await tester.pumpAndSettle();
  navigator.pop();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('three cards side by side, every row as high as the next, the '
      'tools beside the heading', (tester) async {
    await _open(tester, _series([20, 3]), at: 1);
    await _toEpisodes(tester);
    Rect of(int n) => tester.getRect(findStop(_episode(n)));
    expect(of(1).left, 48);
    expect(of(1).width, 284);
    expect(of(2).left - of(1).right, 6);
    expect(of(3).right, 912);
    expect(of(4).topLeft, of(1).bottomLeft + const Offset(0, 6));
    // The first stands with the person, the others don't; they are as high.
    expect({for (var n = 1; n <= 6; n++) of(n).height}, hasLength(1));
    final picture = tester.getRect(
      find.byKey(ValueKey<String>('${_episode(1)}.picture')),
    );
    expect(picture, of(1).topLeft + const Offset(6, 6) & const Size(104, 58));

    await _go(tester, 'U U');
    expectFocus(seasonStop(1));
    expect(
      tester.getRect(findStop(seasonStop(2))).left -
          tester.getRect(findStop(seasonStop(1))).right,
      12,
    );
    expect(tester.getRect(findStop(titleSelectStop)).right, 912);
    expect(
      tester.getRect(findStop(titleOrderStop)).center.dy,
      moreOrLessEquals(
        tester
            .getRect(find.textContaining(RegExp(r'^Episodes\s+20$')))
            .center
            .dy,
        epsilon: 2,
      ),
    );
  });

  group('the keys', () {
    for (final (locale, on, back) in const [
      (null, 'R', 'L'),
      (Locale('ar'), 'L', 'R'),
    ]) {
      testWidgets('each goes where it should: ${locale ?? 'en'}', (
        tester,
      ) async {
        await _open(
          tester,
          _series([45, 3]),
          at: 19,
          locale: locale,
          // All buttons on one line: the tests' font draws a letter of Arabic
          // as wide as it is high, about twice what a device's does.
          textScale: locale == null ? 1 : .6,
        );
        Future<void> goes(String key, String from, String to) =>
            _goes(tester, key, from, to);
        final one = seasonStop(1), two = seasonStop(2);
        const range = titleRangeStop, order = titleOrderStop;
        const select = titleSelectStop;
        const next = nextEpisodesStop;

        await goes('D', 'title-play', one);
        await goes(back, one, one);
        await goes(on, one, two);
        await goes(on, two, two);
        await goes('D', two, range);
        await goes('U', range, one);
        await goes('U', one, 'title-play');
        await goes('D', 'title-play', one);
        await goes('D', one, range);
        await goes(back, range, range);
        await goes(on, range, order);
        await goes(on, order, select);
        await goes(on, select, select);
        // Down for the first time: the one that Play plays.
        await goes('D', select, _episode(19));
        if (locale != null) expectOwnWay(tester, 'The Descent');
        await goes(back, _episode(19), _episode(19));
        await goes(on, _episode(19), _episode(20));
        await goes(on, _episode(20), _episode(20));
        await goes('U', _episode(20), _episode(17));
        await goes(on, _episode(17), _episode(18));
        await goes(on, _episode(18), _episode(18));
        // The last row is shorter: its last, then the way on, and back up in
        // the column the focus came from.
        await goes('D', _episode(18), _episode(20));
        await goes('D', _episode(20), next);
        await goes(on, next, next);
        await goes(back, next, next);
        await goes('D', next, next);
        await goes('U', next, _episode(20));
        await goes(back, _episode(20), _episode(19));
        await goes('D', _episode(19), next);
        await goes('U', next, _episode(19));
        // Up in its column to the first row, then the first of the tools, and
        // down again to where it was.
        for (var n = 19; n > 1; n -= 3) {
          await goes('U', _episode(n), _episode(n - 3));
        }
        await goes(on, _episode(1), _episode(2));
        await goes('U', _episode(2), range);
        await goes('D', range, _episode(2));
        await goes('O', _episode(2), _episode(2));
      });
    }

    // Of a season of [count], the range that ends with [last].
    for (final (count, last) in const [(20, 20), (19, 19), (7, 7), (41, 41)]) {
      testWidgets('down and up every column of ${(last - 1) % 20 + 1}', (
        tester,
      ) async {
        await _open(tester, _series([count]), at: last);
        final first = last - (last - 1) % 20;
        final over = count > 20 ? titleRangeStop : titleOrderStop;
        int row(int n) => (n - first) ~/ 3;
        int below(int n) => n + 3 <= last
            ? n + 3
            : row(n) < row(last)
            ? last
            : n;
        await _toEpisodes(tester);
        for (var column = 0; column < math.min(3, last - first + 1); column++) {
          // To the first row, whatever its column, and there to [column].
          for (var step = 0; step < 8 && focusedStopId() != over; step++) {
            await _go(tester, 'U');
          }
          await _go(tester, 'D');
          await _go(tester, 'L L');
          await _go(tester, 'R' * column);
          var n = first + column;
          expectFocus(_episode(n));
          for (; below(n) != n; n = below(n)) {
            await _goes(tester, 'D', _episode(n), _episode(below(n)));
            _expectSeen(tester, 'going down column $column');
          }
          await _goes(tester, 'D', _episode(n), _episode(n));
          for (; n - 3 >= first; n -= 3) {
            await _goes(tester, 'U', _episode(n), _episode(n - 3));
            _expectSeen(tester, 'going up column $column');
          }
          await _goes(tester, 'U', _episode(n), over);
        }
      });
    }

    testWidgets('Down held gets to the end and Up held back to Play, and the '
        'frame round the focused one is always seen', (tester) async {
      await _open(tester, _series([45, 3], kinds: true));
      for (final (key, end) in const [
        ('D', nextEpisodesStop),
        ('U', 'title-play'),
      ]) {
        final been = <String>[];
        await hold(
          tester,
          key,
          repeats: 16,
          wait: (interval) async {
            await tester.pump(interval);
            _expectSeen(tester, 'with $key held');
            final stop = focusedStopId()!;
            if (been.lastOrNull != stop) been.add(stop);
          },
        );
        await tester.pumpAndSettle();
        expectFocus(end);
        final episodes = [
          for (final stop in been)
            if (stop.startsWith('title-episode-')) stop,
        ];
        final rows = [for (var n = 1; n <= 19; n += 3) _episode(n)];
        expect(episodes, key == 'D' ? rows : rows.reversed);
      }
      expect(_positionOf(tester).pixels, 0);
    });

    testWidgets('nothing with the focus is ever off the screen', (
      tester,
    ) async {
      await _open(tester, _series([65, 7, 1], kinds: true), at: 31);
      final random = math.Random(5);
      for (var i = 0; i < 500; i++) {
        await press(tester, 'DDDDUUUULLRR'[random.nextInt(12)]);
        if (i % 5 != 0) continue;
        await tester.pumpAndSettle();
        _expectSeen(tester, 'after $i keys');
      }
    });

    testWidgets(
      'up into the seasons is always to the one that shows, and it is '
      'seen',
      (tester) async {
        await _open(tester, _series(List.filled(24, 2)));
        await _go(tester, 'D');
        expectFocus(seasonStop(1));
        await _go(tester, 'R' * 20);
        expectFocus(seasonStop(21));
        await _go(tester, 'D');
        expectFocus(titleOrderStop);
        await _go(tester, 'U');
        expectFocus(seasonStop(1));
        _expectSeen(tester, 'after another was only looked at');
        await _go(tester, 'R' * 20);
        await _go(tester, 'O');
        expectFocus(seasonStop(21));
        await _go(tester, 'U');
        expectFocus('title-play');
        await _go(tester, 'D');
        expectFocus(seasonStop(21));
        _expectSeen(tester, 'from Play');
      },
    );
  });

  group('another choice is read from its first episode', () {
    testWidgets('a range, from the list and by the button under the last', (
      tester,
    ) async {
      await _open(tester, _series([45]), at: 19);
      await _go(tester, 'D');
      await _goes(tester, 'D', titleRangeStop, _episode(19));
      await _go(tester, 'U' * 7);
      await _goes(tester, 'O', titleRangeStop, 'picker.0');
      await _goes(tester, 'D', 'picker.0', 'picker.1');
      await _goes(tester, 'O', 'picker.1', titleRangeStop);
      await _goes(tester, 'D', titleRangeStop, _episode(21));
      await _goes(tester, 'U', _episode(21), titleRangeStop);
      await _go(tester, 'D' * 8);
      expectFocus(nextEpisodesStop);
      await _goes(tester, 'O', nextEpisodesStop, _episode(41));
      _expectSeen(tester, 'after the button');
      await _goes(tester, 'D', _episode(41), _episode(44));
      await _goes(tester, 'D', _episode(44), _episode(44));
      await _go(tester, 'U U');
      expectFocus(titleRangeStop);
      // The way back to what Play plays is no longer the page's to choose.
      await _go(tester, 'O U U O');
      await _goes(tester, 'D', titleRangeStop, _episode(1));
    });

    testWidgets('a season, with the focus left on its chip', (tester) async {
      await _open(tester, _series([9, 9]), at: 5);
      await _go(tester, 'D D D');
      expectFocus(_episode(5));
      await _go(tester, 'U U U');
      await _goes(tester, 'R', seasonStop(1), seasonStop(2));
      await _goes(tester, 'O', seasonStop(2), seasonStop(2));
      await _goes(tester, 'D', seasonStop(2), titleOrderStop);
      await _goes(tester, 'D', titleOrderStop, _episode(1, season: 2));
      await _go(tester, 'D U U U L O D D');
      expectFocus(_episode(1));
    });

    testWidgets('the Dub, and the other order', (tester) async {
      await _open(tester, _series([9], kinds: true), at: 5);
      await _go(tester, 'D');
      expectFocus('title-kind.subbed');
      await _goes(tester, 'D', 'title-kind.subbed', _episode(5));
      await _go(tester, 'U U');
      expectFocus('title-kind.subbed');
      await _go(tester, 'R O');
      expectFocus('title-kind.dubbed');
      await _goes(tester, 'D', 'title-kind.dubbed', _episode(1));
      await _go(tester, 'R');
      await _goes(tester, 'U', _episode(2), 'title-kind.dubbed');
      await _go(tester, 'R O');
      expectFocus(titleOrderStop);
      await _goes(tester, 'D', titleOrderStop, _episode(9));
    });
  });

  group(
    'Down from the tools comes to the episode Play plays, though its row is '
    'far below',
    () {
      for (final (at, textScale) in const [
        (19, 1.0),
        (19, 1.3),
        (10, 2.0),
        (16, 2.0),
      ]) {
        testWidgets('episode $at at text x$textScale', (tester) async {
          await _open(tester, _series([20]), at: at, textScale: textScale);
          // With a large text the page's buttons have two lines.
          for (var i = 0; i < 3 && focusedStopId() != titleOrderStop; i++) {
            await _go(tester, 'D');
          }
          await _goes(tester, 'D', titleOrderStop, _episode(at));
          _expectSeen(tester, 'at its episode');
          // From there on the focus comes back to where it was.
          await _go(tester, 'L');
          if (focusedStopId() == _episode(at)) await _go(tester, 'R');
          final been = focusedStopId();
          expect(been, isNot(_episode(at)));
          for (var i = 0; i < 8 && focusedStopId() != titleOrderStop; i++) {
            await _go(tester, 'U');
          }
          await _go(tester, 'D');
          expect(focusedStopId(), startsWith('title-episode-'));
          expect(focusedStopId(), isNot(_episode(at)));
        });
      }

      testWidgets('with Sub and Dub', (tester) async {
        await _open(tester, _series([20], kinds: true), at: 19);
        await _go(tester, 'D');
        await _goes(tester, 'D', 'title-kind.subbed', _episode(19));
        _expectSeen(tester, 'at its episode');
      });

      testWidgets('pressed twice while the page still moves', (tester) async {
        await _open(tester, _series([20]), at: 16);
        await press(tester, 'D');
        await tester.pump(const Duration(milliseconds: 60));
        await _go(tester, 'D');
        expectFocus(_episode(16));
        _expectSeen(tester, 'at its episode');
      });
    },
  );

  group('a season that loads', () {
    /// A series of TMDB's with [seasons], and trailers under its episodes.
    Future<OpenPage> open(WidgetTester tester, List<int> seasons) async {
      final series = tmdbSeries(seasons: seasons);
      final page = await openTitle(
        tester,
        LoadedTitle(
          series.item.copyWith(
            trailers: [
              for (var i = 0; i < 3; i++)
                Trailer(url: 'https://films.test/trailer-$i.mp4'),
            ],
          ),
          series.origin,
        ),
        preset: FormFactorPreset.tv,
      );
      await page.land();
      return page;
    }

    testWidgets('keeps Down over its episodes until they are there', (
      tester,
    ) async {
      final page = await open(tester, const [1, 2]);
      page.service.episodeLoads.first.answer(tmdbEpisodesAt(1001, 1, 3));
      await tester.pumpAndSettle();
      // Available Sources stands between Play and the seasons.
      await _go(tester, 'D D R O');
      expectFocus(seasonStop(2));
      await _goes(tester, 'D', seasonStop(2), titleOrderStop);
      await _go(tester, 'D D');
      expectFocus(titleOrderStop);
      page.service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 20));
      await tester.pumpAndSettle();
      expectFocus(titleOrderStop);
      _expectSeen(tester, 'once they are there');
      await _goes(tester, 'D', titleOrderStop, _episode(1, season: 2));
    });

    testWidgets('asked again, and the only one, keeps the focus over its '
        'episodes', (tester) async {
      final page = await open(tester, const [1]);
      page.service.episodeLoads.last.fail(const TmdbOffline());
      await tester.pumpAndSettle();
      for (var i = 0; i < 4 && focusedStopId() != seasonRetryStop; i++) {
        await _go(tester, 'D');
      }
      await _goes(tester, 'O', seasonRetryStop, titleOrderStop);
      page.service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 1, 20));
      await tester.pumpAndSettle();
      expectFocus(titleOrderStop);
      _expectSeen(tester, 'once they are there');
    });
  });

  group('after the player', () {
    testWidgets('the focus is on the episode it was started from', (
      tester,
    ) async {
      final loaded = _series([45]);
      final page = await _open(tester, loaded, at: 4);
      await _toEpisodes(tester);
      await _go(tester, 'D');
      expectFocus(_episode(7));
      final place = _positionOf(tester).pixels;
      await _play(
        tester,
        () => page.history.row.say(
          rowOf(loaded.item.url, loaded.item.episodes![6], time: 2000),
        ),
      );
      expectFocus(_episode(7));
      expect(_positionOf(tester).pixels, place);
    });

    testWidgets('it follows the player to the episode that ran after it', (
      tester,
    ) async {
      final loaded = _series([45]);
      final page = await _open(tester, loaded, at: 4);
      await _toEpisodes(tester);
      await _go(tester, 'D');
      expectFocus(_episode(7));
      void ranOnTo(int n) => page.history.row.say(
        rowOf(loaded.item.url, loaded.item.episodes![n - 1], time: 2000 + n),
      );
      await _play(tester, () => ranOnTo(17));
      expectFocus(_episode(17));
      _expectSeen(tester, 'after the player');
      // Beyond what shows, it stays.
      await _play(tester, () => ranOnTo(22));
      expectFocus(_episode(17));
      expect(findStop(_episode(22)), findsNothing);
    });

    testWidgets('it stays with somebody who has gone on, and on Play', (
      tester,
    ) async {
      final loaded = _series([45]);
      final page = await _open(tester, loaded, at: 4);
      await _play(
        tester,
        () => page.history.row.say(
          rowOf(loaded.item.url, loaded.item.episodes![4], time: 2000),
        ),
      );
      expectFocus('title-play');
      await _toEpisodes(tester);
      final here = focusedStopId()!;
      page.history.row.say(
        rowOf(loaded.item.url, loaded.item.episodes![9], time: 3000),
      );
      await tester.pumpAndSettle();
      expectFocus(here);
    });
  });

  testWidgets('a step from one card to the next builds no card again', (
    tester,
  ) async {
    await _open(tester, _series([20]), at: 1);
    await _toEpisodes(tester);
    await _go(tester, 'R');
    var cards = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is EpisodeCard) cards++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await _go(tester, 'R L L');
    debugOnRebuildDirtyWidget = null;
    expect(cards, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('at twice the text size there are three still, and only a '
      "card's lines are cut", (tester) async {
    await _open(tester, _series([20, 3]), at: 2, textScale: 2);
    await _toEpisodes(tester);
    final cards = [
      for (var n = 1; n <= 3; n++) tester.getRect(findStop(_episode(n))),
    ];
    expect({for (final card in cards) card.top}, hasLength(1));
    expect(cards.last.right, 912);
    expect(tester.takeException(), isNull);
    for (var n = 1; n <= 3; n++) {
      final card = tester.getRect(findStop(_episode(n)));
      for (final element
          in find
              .descendant(
                of: findStop(_episode(n)),
                matching: find.byType(Text),
              )
              .evaluate()) {
        final box = element.renderObject! as RenderBox;
        final place = box.localToGlobal(Offset.zero) & box.size;
        expect(place.bottom, lessThanOrEqualTo(card.bottom));
        expect(place.right, lessThanOrEqualTo(card.right));
      }
    }
  });

  for (final (what, locale, textScale) in const [
    ('ltr', null, 1.0),
    ('rtl', Locale('ar'), 1.0),
    ('large', null, 2.0),
  ]) {
    testWidgets('title episodes golden: tv $what', (tester) async {
      await _open(
        tester,
        _series([45, 24, 3], kinds: true),
        at: 5,
        locale: locale,
        textScale: textScale,
      );
      await _toEpisodes(tester);
      await expectLater(
        find.byType(WidgetsApp).last,
        matchesGoldenFile('goldens/title_episodes_tv_$what.png'),
      );
    }, skip: skipGoldens);
  }
}
