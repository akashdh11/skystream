// The title page in windows of every shape, up to a wall of a monitor (the
// owner's point 6 of 26 December): it begins and ends where Home does, whatever
// the window is, and what is beside its text stands nowhere else on it. Every
// address is synthetic.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, StremioOrigin;
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/features/title/presentation/title_aside.dart';
import 'package:skystream/features/title/presentation/title_cast.dart';
import 'package:skystream/features/title/presentation/title_details_list.dart';
import 'package:skystream/features/title/presentation/title_synopsis.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/readable.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

final _l10n = AppLocalizationsEn();

const _desktop = FormFactorPreset.desktop;

/// Its pages' gutter, as Home's.
const _gutter = 48.0;

/// 16:9, wider, twice as wide as that, a monitor on its side, and the least that
/// the app allows.
const _windows = [
  Size(1280, 720),
  Size(1920, 1080),
  Size(2560, 1440),
  Size(3008, 1692),
  Size(3840, 2160),
  Size(2560, 1080),
  Size(3440, 1440),
  Size(3840, 1080),
  Size(5120, 1440),
  Size(1080, 1920),
  Size(800, 600),
];

const _text =
    'When the harbour freezes for the first time in a century, a lighthouse '
    'keeper finds a boat that nobody has reported missing. What she takes out '
    'of it changes the town, its three families and the winter that follows. '
    'A slow, warm film about what people owe each other when nobody is looking, '
    'about who may forgive whom, and about why the light has to stay on through '
    'the whole of the night.';

const _art = 'https://img.test/back.png';

List<Actor> _people(int count, {bool pictures = true}) => [
  for (var at = 1; at <= count; at++)
    Actor(
      name: 'Made-up Person $at',
      role: 'Part $at',
      image: pictures ? 'https://img.test/person-$at.png' : null,
    ),
];

final _facts = TitleFacts(
  source: const TmdbSource(),
  tagline: 'Every winter keeps something.',
  status: 'Released',
  releaseDate: DateTime.utc(2024, 2, 9),
  originalLanguage: 'no',
  countries: const ['NO'],
  budget: 48000000,
  revenue: 212000000,
  directors: const ['Mara Okafor'],
  companies: const [CompanyFacts('Northlight')],
);

/// A film of TMDB's, with what a page can have.
LoadedTitle _film({
  List<Actor>? cast,
  bool hasFacts = true,
  String? text = _text,
  String? art = _art,
  String poster = '',
}) {
  final film = tmdbLoaded(title: 'The Lantern at the End of the Harbour');
  return LoadedTitle(
    film.item.copyWith(
      description: text,
      year: 2024,
      score: 7.8,
      tags: const ['Drama', 'Mystery'],
      bannerUrl: art,
      posterUrl: poster,
      cast: cast ?? _people(20),
    ),
    film.origin,
    facts: hasFacts ? _facts : null,
  );
}

/// A series of a Stremio add-on's, whose cast has names alone, and what TMDB adds
/// to it.
LoadedTitle _addonSeries() {
  final series = stremioLoaded(
    type: 'series',
    videos: const [
      StremioVideo(id: 'one', title: 'The Harbour', season: 1, episode: 1),
      StremioVideo(id: 'two', title: 'The Boat', season: 1, episode: 2),
    ],
  );
  return LoadedTitle(
    series.item.copyWith(
      description: 'A lighthouse keeper finds a boat.',
      cast: _people(8, pictures: false),
      bannerUrl: _art,
    ),
    series.origin,
    facts: stremioFactsOf(
      (series.origin as StremioOrigin).meta,
      addonName: cinema.name,
    ),
  );
}

final _added = TmdbAddition(facts: _facts, cast: _people(20));

/// A provider's series of 26 episodes.
LoadedTitle _series() {
  final series = skyLoaded(
    title: 'Hollow Peak',
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 26),
  );
  return LoadedTitle(
    series.item.copyWith(
      description: _text,
      bannerUrl: _art,
      cast: _people(20),
      tags: const ['Drama'],
    ),
    series.origin,
  );
}

Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle title,
  Size window, {
  double textScale = 1,
  Locale? locale,
  bool hasLinks = false,
}) async {
  final page = await openTitle(
    tester,
    title,
    preset: _desktop,
    window: window,
    textScale: textScale,
    locale: locale,
    prepare: hasLinks ? findsLinks : null,
  );
  await page.land();
  return page;
}

final _synopsis = find.text('Synopsis');
final _aside = find.byType(TitleAside);
final _more = findStop('title-read-more');

/// The big button of a film whose sources are looked for, and its stop.
const _find = 'title-find-streams';

/// The boxes of all texts that scroll down with the page alone: not those in a
/// row, which goes on past the window's end, nor what stands over the page.
Map<String, Rect> _textsOfPage(WidgetTester tester) => {
  for (final element in find.byType(RichText).evaluate())
    if (_scrollsDown(element))
      (element.widget as RichText).text.toPlainText(): tester.getRect(
        find.byWidget(element.widget),
      ),
};

/// Whether [element] scrolls with the page. What its header holds stays, further out
/// than the gutter (title_bar_test.dart).
bool _scrollsDown(Element element) {
  if (element.findAncestorWidgetOfExactType<FocusGroup>()?.id ==
      'title-header') {
    return false;
  }
  final list = element.findAncestorStateOfType<ScrollableState>();
  return list != null && list.widget.axis == Axis.vertical;
}

Future<void> _downTo(WidgetTester tester, double share) async {
  final at = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .firstWhere((list) => list.widget.axis == Axis.vertical)
      .position;
  at.jumpTo(at.maxScrollExtent * share);
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(loadAppTestFonts);
  setUpAll(initializeDateFormatting);

  for (final (name, title) in [
    ('a film', _film()),
    ('a series', _series()),
    (
      'a film with nothing but its name',
      _film(cast: const [], hasFacts: false, text: null, art: null),
    ),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('$name at x$textScale: in every window it goes from the '
          "page's gutter to the other, all the way down", (tester) async {
        await _open(tester, title, _windows.first, textScale: textScale);
        for (final window in _windows) {
          await resizeTo(tester, window);
          for (final share in [0.0, .5, 1.0]) {
            await _downTo(tester, share);
            final where = '$window, $share down';
            expect(tester.takeException(), isNull, reason: where);
            expect(outOfReach(tester), isEmpty, reason: where);
            // Two panes have a gutter of their own (title_panes_test.dart).
            if (window.width < 1200) continue;
            for (final MapEntry(key: text, value: box) in _textsOfPage(
              tester,
            ).entries) {
              expect(
                box.left,
                greaterThanOrEqualTo(_gutter - .5),
                reason: '"$text", $where',
              );
              expect(
                box.right,
                lessThanOrEqualTo(window.width - _gutter + .5),
                reason: '"$text", $where',
              );
            }
          }
          await _downTo(tester, 0);
          if (window.width >= 1200) {
            expect(tester.getRect(_synopsis).left, _gutter, reason: '$window');
          }
        }
      });
    }
  }

  testWidgets('something of what is under the picture is in sight in every '
      'window', (tester) async {
    await _open(tester, _film(), _windows.first);
    for (final window in _windows) {
      await resizeTo(tester, window);
      // In one column its sources come first.
      final next = window.width < 840
          ? find.text(_l10n.availableSources)
          : _synopsis;
      expect(
        tester.getRect(next).bottom,
        lessThan(window.height),
        reason: '$window',
      );
    }
  });

  group('from 1600 on, beside its text', () {
    testWidgets('its cast goes on to the end of the page, and is there once', (
      tester,
    ) async {
      // High enough for all of it.
      await _open(tester, _film(), const Size(1599, 4000));
      expect(_aside, findsNothing);
      expect(find.byType(TitleCast), findsOneWidget);
      final under = tester.getRect(find.text('Cast')).top;
      expect(under, greaterThan(tester.getRect(_synopsis).bottom + 100));

      for (final width in [1600.0, 1920.0, 3840.0, 5120.0]) {
        await resizeTo(tester, Size(width, 4000));
        expect(find.byType(TitleCast), findsOneWidget, reason: '$width');
        final cast = tester.getRect(find.byType(TitleCast));
        final text = tester.getRect(find.byType(TitleSynopsis));
        expect(cast.right, width, reason: 'its row goes under the end');
        // As wide as 70 letters are, and a gutter on.
        expect(
          tester.getRect(find.text('Cast')).left,
          _gutter + 700 + _gutter,
          reason: '$width',
        );
        expect(
          tester.getRect(find.text('Cast')).top,
          tester.getRect(_synopsis).top,
          reason: '$width: the two headings stand on one line',
        );
        expect(cast.top, lessThan(text.bottom));
        expect(find.byType(TitleDetailsList), findsOneWidget);
        expect(
          tester.getRect(find.byType(TitleDetailsList)).left,
          lessThanOrEqualTo(_gutter),
        );
      }
    });

    testWidgets('its details have room for an amount and a date on one line', (
      tester,
    ) async {
      for (final window in const [
        Size(1600, 1000),
        Size(1680, 1050),
        Size(1728, 1117),
        Size(1920, 1080),
        Size(2560, 1440),
      ]) {
        for (final textScale in [1.0, 2.0]) {
          await _open(
            tester,
            _film(cast: const []),
            window,
            textScale: textScale,
          );
          for (final amount in [r'$48,000,000', r'$212,000,000', 'Released']) {
            final words = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: _aside,
                matching: find.textContaining(amount, findRichText: true),
              ),
            );
            expect(
              words.getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: words.text.toPlainText().length,
                ),
              ),
              hasLength(1),
              reason: '$amount, $window, x$textScale',
            );
          }
        }
      }
    });

    testWidgets("a Stremio title's cast comes from TMDB into a place kept for "
        'it, and nothing under it moves', (tester) async {
      for (final added in [_added, null]) {
        for (final textScale in [1.0, 2.0]) {
          final page = await _open(
            tester,
            _addonSeries(),
            const Size(2560, 1440),
            textScale: textScale,
          );
          final before = tester.getRect(find.textContaining('The Harbour'));
          // Nobody knows yet what stands there, so it stands nowhere.
          expect(find.byType(TitleCast), findsNothing);
          expect(find.byType(TitleDetailsList), findsNothing);
          expect(find.byType(TitleCastLine), findsNothing);
          page.service.additions.single.answer(added);
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: _aside,
              matching: find.byType(
                added == null ? TitleDetailsList : TitleCast,
              ),
            ),
            findsOneWidget,
          );
          expect(tester.getRect(find.textContaining('The Harbour')), before);
        }
      }
    });

    testWidgets('a Stremio title has what its add-on sent there after three '
        "seconds without TMDB, and TMDB's cast whenever it comes, and nothing "
        'under it moves', (tester) async {
      final page = await _open(tester, _addonSeries(), const Size(2560, 1440));
      final before = tester.getRect(find.textContaining('The Harbour'));
      final sent = find.descendant(
        of: _aside,
        matching: find.byWidgetPredicate(
          (it) => it is TitleDetailsList || it is TitleCastLine,
        ),
      );
      expect(sent, findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(sent, findsWidgets);
      expect(tester.getRect(find.textContaining('The Harbour')), before);
      await tester.pump(const Duration(seconds: 40));
      page.service.additions.single.answer(_added);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: _aside, matching: find.byType(TitleCast)),
        findsOneWidget,
      );
      expect(tester.getRect(find.textContaining('The Harbour')), before);
    });

    testWidgets('its details, when nobody in its cast has a picture', (
      tester,
    ) async {
      for (final cast in [const <Actor>[], _people(8, pictures: false)]) {
        await _open(tester, _film(cast: cast), const Size(2560, 4000));
        final details = find.byType(TitleDetailsList);
        expect(details, findsOneWidget);
        expect(find.descendant(of: _aside, matching: details), findsOneWidget);
        expect(
          find.byType(TitleCastLine),
          cast.isEmpty ? findsNothing : findsOneWidget,
        );
        expect(
          tester.getRect(find.textContaining('Every winter keeps')).left,
          greaterThan(_gutter + 700),
        );
      }
    });

    testWidgets('the names of its cast, when that is all there is', (
      tester,
    ) async {
      await _open(
        tester,
        _film(cast: _people(8, pictures: false), hasFacts: false),
        const Size(2560, 4000),
      );
      final names = find.byType(TitleCastLine);
      expect(names, findsOneWidget);
      expect(find.descendant(of: _aside, matching: names), findsOneWidget);
      expect(find.byType(TitleDetailsList), findsNothing);
    });

    testWidgets('nothing, and the text stands as it does with something', (
      tester,
    ) async {
      await _open(tester, _film(), const Size(2560, 1440));
      final text = tester.getRect(_synopsis);
      await _open(
        tester,
        _film(cast: const [], hasFacts: false),
        const Size(2560, 1440),
      );
      expect(tester.getRect(_synopsis), text);
      expect(tester.getSize(_aside).height, lessThan(50));
    });

    testWidgets('from right to left it is the mirror image', (tester) async {
      await _open(
        tester,
        _film(),
        const Size(2560, 1440),
        locale: const Locale('ar'),
      );
      expect(tester.takeException(), isNull);
      final cast = tester.getRect(find.byType(TitleCast));
      expect(cast.left, 0);
      expect(cast.right, 2560 - _gutter - 700);
      expect(tester.getRect(findStop(_find)).right, 2560 - _gutter);
    });
  });

  testWidgets('nothing under the text moves when the title lands', (
    tester,
  ) async {
    for (final textScale in [1.0, 2.0]) {
      final page = await openTitle(
        tester,
        _film(),
        preset: _desktop,
        window: const Size(2560, 1440),
        textScale: textScale,
        seed: seedOf(_film(), year: 2024, score: 7.8),
        prepare: findsLinks,
      );
      final before = tester.getRect(find.text(_l10n.availableSources));
      final button = tester.getRect(findStop(_find));
      await page.land();
      expect(tester.getRect(find.text(_l10n.availableSources)), before);
      expect(tester.getRect(findStop(_find)).topLeft, button.topLeft);
    }
  });

  testWidgets('a window dragged past 1600 and back keeps the open text, the '
      'focus and the place', (tester) async {
    await _open(tester, _series(), const Size(1500, 900));
    for (var at = 0; at < 12 && focusedStopId() != 'title-read-more'; at++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusedStopId(), 'title-read-more');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Show less'), findsOneWidget);
    for (final window in const [
      Size(1700, 900),
      Size(5120, 1440),
      Size(1500, 900),
      Size(1920, 1080),
    ]) {
      await resizeTo(tester, window);
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget, reason: '$window');
      expect(focusedStopId(), 'title-read-more', reason: '$window');
      final box = tester.getRect(_more);
      expect(box.top, greaterThan(0), reason: '$window');
      expect(box.bottom, lessThan(window.height), reason: '$window');
    }
  });

  // Another would come anew, out of grey.
  testWidgets('a window dragged from any width to any other, or turned, keeps '
      'the picture it has', (tester) async {
    for (final title in [_film(), _series()]) {
      await _open(tester, title, const Size(1500, 900));
      final picture = find.byWidgetPredicate(
        (it) => it is NfArtwork && it.url == _art,
      );
      final had = tester.element(picture);
      for (final window in const [
        Size(1700, 900),
        Size(2600, 900),
        Size(1300, 900),
        Size(1100, 900),
        Size(800, 900),
        Size(500, 900),
        Size(1000, 900),
        Size(1250, 900),
        Size(834, 1194),
        Size(1194, 834),
      ]) {
        await resizeTo(tester, window);
        expect(tester.element(picture), same(had), reason: '$window');
      }
    }
  });

  testWidgets(
    'the keys go from the big button to the text and on to the sources, past '
    'what stands beside it',
    (tester) async {
      await _open(tester, _film(), const Size(2560, 1440), hasLinks: true);
      for (var at = 0; at < 12 && focusedStopId() != _find; at++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focusedStopId(), _find);
      await press(tester, 'D');
      expect(focusedStopId(), 'title-read-more');
      await press(tester, 'R');
      expect(focusedStopId(), 'title-read-more');
      await press(tester, 'D');
      expect(focusedStopId(), isNot('title-read-more'));
      await press(tester, 'U');
      expect(focusedStopId(), 'title-read-more');
      await press(tester, 'U');
      expect(focusedStopId(), _find);
    },
  );

  testWidgets('at 200 % nothing is cut beside each other', (tester) async {
    for (final window in _windows) {
      if (window.width < 1600) continue;
      await _open(tester, _film(), window, textScale: 2);
      expect(tester.takeException(), isNull, reason: '$window');
      final cut = cutTexts(tester)
        ..removeWhere((text) => text.startsWith('When the harbour'));
      expect(cut, isEmpty, reason: '$window');
      // The text has no more than a half of the page.
      expect(
        tester.getRect(find.text('Cast')).left,
        lessThanOrEqualTo((window.width + _gutter) / 2 + .5),
        reason: '$window',
      );
    }
  });

  testWidgets(
    'a poster alone stands whole beside the name, on the line of what '
    'is beside the text',
    (tester) async {
      const poster = 'https://img.test/poster.png';
      for (final window in _windows) {
        if (window.width < 1600) continue;
        final page = await _open(
          tester,
          _film(art: null, poster: poster),
          window,
        );
        await page.pictures.give(tester, poster, size: const Size(200, 300));
        final box = tester.getRect(
          find.byWidgetPredicate((it) => it is NfArtwork && it.url == poster),
        );
        expect(
          box.left,
          tester.getRect(find.text('Cast')).left,
          reason: '$window',
        );
        expect(box.right, lessThan(window.width - _gutter), reason: '$window');
        expect(box.width / box.height, closeTo(2 / 3, .01), reason: '$window');
        expect(
          box.bottom,
          lessThanOrEqualTo(tester.getRect(_synopsis).top),
          reason: '$window',
        );
      }
    },
  );
}
