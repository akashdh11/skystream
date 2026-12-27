// The seasons of a TMDB series by their posters (plan 4D, 4D-R10; Task 4D-5b):
// when a page in one column shows them so, what a tile says, that nothing on the
// first screen moves as they come, and a row of forty.
import 'dart:ui' show Locale, Size;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfChip, NfSeasonTile;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press, tabTo;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_season_posters.dart';
import 'package:skystream/features/title/presentation/season_chips.dart'
    show SeasonTilePlaces;

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

const _phone = FormFactorPreset.phonePortrait;

String _posterOf(int season) => 'https://img.test/season-$season.jpg';

/// A series of [seasons], of which [posters] have one.
LoadedTitle _series(
  List<int> seasons, {
  Iterable<int>? posters,
  String description = 'Made up, and served to tests.',
}) {
  final bare = tmdbSeries(seasons: seasons);
  return LoadedTitle(
    bare.item.copyWith(
      description: description,
      tags: const ['Drama', 'Mountains'],
    ),
    bare.origin,
    facts: TitleFacts(
      source: const TmdbSource(),
      creators: const ['Ines Falk'],
      seasons: [
        for (final season in seasons)
          SeasonFacts(
            season,
            episodeCount: season == 0 ? 2 : 12,
            posterUrl: (posters ?? seasons).contains(season)
                ? _posterOf(season)
                : null,
          ),
      ],
    ),
  );
}

Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle title, {
  FormFactorPreset preset = _phone,
  Size? window,
  double textScale = 1,
  Locale? locale,
}) => openTitle(
  tester,
  title,
  preset: preset,
  window: window,
  textScale: textScale,
  locale: locale,
  seed: seedOf(title, type: title.item.contentType, year: 2019),
  prepare: findsLinks,
);

Future<void> _land(OpenPage page) async {
  await page.land();
  for (final season in page.service.episodeLoads) {
    if (!season.answered) {
      season.answer(tmdbEpisodesAt(1001, season.season, 12));
    }
  }
  await letLand(page.tester);
  await page.tester.pump(const Duration(milliseconds: 300));
}

Finder _tiles({bool skipOffstage = true}) =>
    find.byType(NfSeasonTile, skipOffstage: skipOffstage);

void main() {
  setUpAll(loadAppTestFonts);

  test('a TMDB series has them when at least half of its seasons do', () {
    final target = targetOf(_series(const [1, 2])).target;
    bool have(List<int> seasons, List<int> posters) =>
        seasonPostersOf(target, _series(seasons, posters: posters), seasons) !=
        null;
    expect(have([1, 2, 3], [1, 2, 3]), isTrue);
    expect(have([1, 2, 3, 0], [1, 3]), isTrue);
    expect(have([1, 2, 3], [2]), isFalse);
    expect(have([1, 2], []), isFalse);
    expect(seasonPostersOf(target, null, const [1, 2]), isNull);
    const addon = StremioTitle('series', 'tt1', name: 'Another');
    expect(seasonPostersOf(addon, _series(const [1, 2]), const [1, 2]), isNull);
  });

  for (final (what, preset, window, posters, isTiles) in [
    ('a phone', _phone, null, null, true),
    (
      'an upright tablet',
      FormFactorPreset.tabletPortrait,
      const Size(700, 1000),
      null,
      true,
    ),
    ('a phone, most without a poster', _phone, null, const [1], false),
    (
      'a wide window',
      FormFactorPreset.desktop,
      const Size(1280, 800),
      null,
      false,
    ),
    ('a TV', FormFactorPreset.tv, null, null, false),
  ]) {
    testWidgets('$what shows ${isTiles ? 'tiles' : 'chips'}', (tester) async {
      final page = await _open(
        tester,
        _series(const [1, 2, 3, 0], posters: posters),
        preset: preset,
        window: window,
      );
      makeRoomForSources(tester);
      await _land(page);
      expect(_tiles(skipOffstage: false), findsNWidgets(isTiles ? 4 : 0));
      expect(
        find.byType(NfChip, skipOffstage: false),
        isTiles ? findsNothing : findsNWidgets(4),
      );
    });
  }

  testWidgets('a tile has its name, its episodes and its poster; the Specials '
      'are last; one without a poster stands among the others', (tester) async {
    final page = await _open(
      tester,
      _series(const [1, 2, 0], posters: const [1, 0]),
    );
    makeRoomForSources(tester);
    await _land(page);
    final tiles = tester.widgetList<NfSeasonTile>(_tiles()).toList();
    expect(
      [for (final tile in tiles) (tile.name, tile.count, tile.posterUrl)],
      [
        ('Season 1', '12 Episodes', _posterOf(1)),
        ('Season 2', '12 Episodes', null),
        ('Specials', '2 Episodes', _posterOf(0)),
      ],
    );
    expect([for (final tile in tiles) tile.selected], [true, false, false]);
    expect(tester.getSize(findStop('title-season-2')).width, 96);
    final tops = {
      for (final n in [1, 2, 0])
        tester.getTopLeft(findStop('title-season-$n')).dy,
    };
    expect(tops, hasLength(1));

    await tester.tap(findStop('title-season-2'));
    await tester.pump();
    expect(page.service.episodeLoads.last.season, 2);
    expect(
      [
        for (final tile in tester.widgetList<NfSeasonTile>(_tiles()))
          tile.selected,
      ],
      [false, true, false],
    );
  });

  testWidgets('with a keyboard the focus comes to the open one', (
    tester,
  ) async {
    final page = await _open(tester, _series(const [1, 2, 0]));
    makeRoomForSources(tester);
    await _land(page);
    await tabTo(tester, 'title-season-1', max: 30);
    expect(focusedStopId(), 'title-season-1');
    await press(tester, 'RO');
    expect(focusedStopId(), 'title-season-2');
    await press(tester, 'D');
    expect(focusedStopId(), isNot(startsWith('title-season-')));
    await press(tester, 'U');
    expect(focusedStopId(), 'title-season-2');
  });

  for (final direction in const [Locale('en'), Locale('ar')]) {
    testWidgets('forty: the open one is in view, and only those near the view '
        'are built, $direction', (tester) async {
      final seasons = [for (var n = 1; n <= 40; n++) n];
      final page = await _open(tester, _series(seasons), locale: direction);
      makeRoomForSources(tester);
      await _land(page);
      expect(_tiles(skipOffstage: false).evaluate().length, lessThan(12));
      final isLtr = direction.languageCode == 'en';
      final first = tester.getRect(findStop('title-season-1'));
      expect(isLtr ? first.left : 390 - first.right, closeTo(20, .5));
      for (var i = 0; i < 12; i++) {
        await tester.drag(_tiles().first, Offset(isLtr ? -300 : 300, 0));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      await tester.tap(_tiles().hitTestable().last);
      await tester.pumpAndSettle();
      final open = find.byWidgetPredicate(
        (widget) => widget is NfSeasonTile && widget.selected,
      );
      final tile = tester.getRect(open);
      expect(tile.left, greaterThanOrEqualTo(19));
      expect(tile.right, lessThanOrEqualTo(371));
    });
  }

  testWidgets('large text in three languages: nothing runs out, and no English '
      'word is cut', (tester) async {
    for (final locale in const ['en', 'hi', 'kn']) {
      final page = await _open(
        tester,
        _series(const [1, 2, 0]),
        textScale: 2,
        locale: Locale(locale),
      );
      makeRoomForSources(tester, textScale: 3);
      await _land(page);
      expect(tester.takeException(), isNull, reason: locale);
      expect(_tiles(), findsWidgets);
      if (locale != 'en') continue;
      for (final text
          in find
              .descendant(of: _tiles(), matching: find.byType(Text))
              .evaluate()) {
        final drawn = text.findRenderObject();
        if (drawn is! RenderParagraph) continue;
        expect(
          drawn.didExceedMaxLines,
          isFalse,
          reason: '${(text.widget as Text).data}',
        );
      }
    }
  });

  // They reach into the first screen of a high phone and of a tablet, so the page
  // keeps their place from the start (4B-R3).
  for (final (preset, window) in const [
    (_phone, Size(360, 640)),
    (_phone, Size(390, 844)),
    (_phone, Size(430, 932)),
    (FormFactorPreset.tabletPortrait, Size(600, 960)),
    (FormFactorPreset.tabletPortrait, Size(768, 1024)),
    (FormFactorPreset.tabletPortrait, Size(834, 1194)),
  ]) {
    testWidgets('they come where their places were, $window', (tester) async {
      final page = await _open(
        tester,
        // As most have it: a text that is cut, tags, and who made it.
        _series(const [
          1,
          2,
          0,
        ], description: 'What happens in it, told at some length. ' * 20),
        preset: preset,
        window: window,
      );
      makeRoomForSources(tester, textScale: 2);
      await tester.pump();
      final place = tester.getRect(find.byType(SeasonTilePlaces));
      await _land(page);
      expect(find.byType(SeasonTilePlaces), findsNothing);
      final tile = tester.getRect(findStop('title-season-1'));
      expect(tile.top, place.top);
      expect(tile.height, place.height);
    });
  }
}
