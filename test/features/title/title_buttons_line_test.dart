// How a title's buttons stand under its facts (`TitleButtonsLine`): in one line for as
// long as that is possible, first with their words, then with Bookmark and Download as
// discs; never with an empty line under them; and on a phone with the line about the
// add-ons under the last of them. Every address is synthetic, and nothing is fetched.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfButton, NfIconButton, NfIcons;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:sky_test/sky_test.dart' show expectFocus, findStop, press;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadStop;
import 'package:skystream/features/title/presentation/download_press.dart'
    show DownloadPress;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/download_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _l10n = AppLocalizationsEn();

const _play = 'title-play';
const _find = 'title-find-streams';
const _mark = 'title-bookmark';
const _menu = 'title-menu';
const _trailer = 'title-trailer';
const _all = [_play, _find, _mark, _menu, titleDownloadStop, _trailer];

/// An iPad held upright, and a phone.
const _tablet = Size(820, 1180);
const _phone = Size(390, 844);

final LoadedTitle _addonFilm = stremioLoaded();
final LoadedTitle _addonSeries = stremioLoaded(
  type: 'series',
  id: 'tt1',
  videos: [
    for (final n in [1, 2, 3])
      StremioVideo(id: 'tt1:1:$n', title: 'Part $n', season: 1, episode: n),
  ],
);
final LoadedTitle _ownFilm = skyLoaded(
  title: 'Hollow Peak',
  episodes: [Episode(name: 'Hollow Peak', url: 'https://films.test/one.mp4')],
);
final LoadedTitle _found = () {
  final bare = tmdbLoaded();
  return LoadedTitle(
    bare.item,
    bare.origin,
    facts: const TitleFacts(
      source: TmdbSource(),
      trailers: [TitleTrailer('own', name: 'The trailer')],
    ),
  );
}();

/// The page of [title], with downloads to offer unless not [hasDownloads].
Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle title,
  Size window, {
  double textScale = 1,
  Locale? locale,
  bool begun = false,
  bool hasDownloads = true,
  HeardDownloads? downloads,
  void Function(BuildContext context, DownloadPress press)? onDownload,
}) async {
  final page = await openTitle(
    tester,
    title,
    window: window,
    textScale: textScale,
    locale: locale,
    seed: seedOf(title, type: title.item.contentType, year: 2014),
    history: begun
        ? FakeHistory(
            row: rowOf(title.item.url, title.item.episodes?.firstOrNull),
          )
        : null,
    downloads: hasDownloads ? downloads ?? HeardDownloads() : null,
    onDownload: onDownload,
    prepare: (page) {
      page.own
        ..own = cinema
        ..addons = 1;
      page.calls
        ..hasTmdbKey = true
        ..switchOn(scrapers: 1, addons: 1);
    },
  );
  await tester.pump();
  return page;
}

/// Where each button of the title stands, in the order they are read.
Map<String, Rect> _placesOf(WidgetTester tester) => {
  for (final stop in _all)
    if (findStop(stop).evaluate().isNotEmpty)
      stop: tester.getRect(findStop(stop)),
};

/// How many of them stand in each of their lines.
List<int> _countsOf(WidgetTester tester) {
  final counts = <int, int>{};
  for (final place in _placesOf(tester).values) {
    counts.update(place.center.dy.round(), (n) => n + 1, ifAbsent: () => 1);
  }
  return [...counts.values];
}

int _linesOf(WidgetTester tester) => _countsOf(tester).length;

Finder get _asked => find.byKey(const ValueKey<String>('title-asked-addons'));

/// The room between the last button and the line about the add-ons.
double _roomOverAsked(WidgetTester tester) =>
    tester.getRect(_asked).top -
    _placesOf(tester).values
        .map((place) => place.bottom)
        .reduce((a, b) => a > b ? a : b);

bool _isDisc(String stop) => find
    .ancestor(of: findStop(stop), matching: find.byType(NfIconButton))
    .evaluate()
    .isNotEmpty;

void main() {
  setUpAll(loadAppTestFonts);

  group('on a tablet held upright', () {
    testWidgets("a film of an add-on has all of them in one line, Bookmark and "
        'Download as discs, and the line about the add-ons right under them', (
      tester,
    ) async {
      // The tests' letters have no Arabic ones: each of those is as wide as it is high.
      for (final (locale, window) in const [
        (Locale('en'), _tablet),
        (Locale('ar'), Size(1194, 834)),
      ]) {
        final page = await _open(tester, _addonFilm, window, locale: locale);
        final early = _placesOf(tester)..remove(titleDownloadStop);
        await page.land();
        await tester.pumpAndSettle();
        final places = _placesOf(tester);
        expect(places.keys, [_play, _find, _mark, _menu, titleDownloadStop]);
        expect(_linesOf(tester), 1, reason: '$locale');
        if (window == _tablet) {
          expect((_isDisc(_mark), _isDisc(titleDownloadStop)), (true, true));
        }
        expect(_roomOverAsked(tester), closeTo(8, .01));
        final lefts = [for (final place in places.values) place.left];
        expect(
          lefts,
          locale.languageCode == 'ar'
              ? ([...lefts]..sort((a, b) => b.compareTo(a)))
              : ([...lefts]..sort()),
        );
        for (final MapEntry(:key, :value) in early.entries) {
          expect(places[key], value, reason: '$key moved as the title came');
        }
      }
    });

    testWidgets('a series that somebody is in the middle of has no empty line '
        'under them', (tester) async {
      final page = await _open(tester, _addonSeries, _tablet, begun: true);
      await page.land();
      await tester.pumpAndSettle();
      expect(_placesOf(tester).keys, [_play, _find, _mark, _menu]);
      expect(_linesOf(tester), 1);
      expect(_roomOverAsked(tester), closeTo(8, .01));
    });

    testWidgets("a provider's film keeps the words", (tester) async {
      final page = await _open(tester, _ownFilm, _tablet);
      await page.land();
      await tester.pumpAndSettle();
      expect(_placesOf(tester).keys, [_play, _mark, _menu, titleDownloadStop]);
      expect(_linesOf(tester), 1);
      expect((_isDisc(_mark), _isDisc(titleDownloadStop)), (false, false));
    });

    testWidgets('a film of TMDB has its trailer in that line too', (
      tester,
    ) async {
      final page = await _open(tester, _found, _tablet);
      await page.land();
      await tester.pumpAndSettle();
      expect(_placesOf(tester).keys, [
        _find,
        _mark,
        _menu,
        titleDownloadStop,
        _trailer,
      ]);
      expect(_linesOf(tester), 1);
      expect((_isDisc(_mark), _isDisc(titleDownloadStop)), (true, true));
    });

    testWidgets(
      'letters twice as large make several lines, and none of them is '
      'empty',
      (tester) async {
        for (final title in [_addonFilm, _addonSeries, _ownFilm, _found]) {
          for (final window in const [_tablet, Size(1194, 834)]) {
            final page = await _open(
              tester,
              title,
              window,
              textScale: 2,
              begun: title == _addonSeries,
            );
            await page.land();
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(_linesOf(tester), lessThanOrEqualTo(3), reason: '$window');
            if (_asked.evaluate().isNotEmpty) {
              expect(
                _roomOverAsked(tester),
                closeTo(8, .01),
                reason: '$window',
              );
            }
          }
        }
      },
    );
  });

  testWidgets(
    'every tablet has them in one line, and in no window does one stand alone '
    'under the others',
    (tester) async {
      for (final title in [_addonFilm, _addonSeries, _ownFilm, _found]) {
        for (final width in [700.0, 744.0, 820.0, 1024.0, 1180.0, 1366.0]) {
          for (final begun in [false, true]) {
            final page = await _open(
              tester,
              title,
              Size(width, width > 1000 ? 820 : 1180),
              begun: begun,
            );
            await page.land();
            await tester.pumpAndSettle();
            final counts = _countsOf(tester);
            final why = '${title.item.contentType} at $width, begun: $begun';
            // From about 840 on the episodes of a series stand beside them.
            final isBesideList = title == _addonSeries && width > 840;
            isBesideList || width < 744
                ? expect(counts.length, lessThanOrEqualTo(2), reason: why)
                : expect(counts, hasLength(1), reason: why);
            expect(counts.skip(1), everyElement(greaterThan(1)), reason: why);
            expect(tester.takeException(), isNull);
          }
        }
      }
    },
  );

  testWidgets(
    'Download as a disc shows how it goes, is heard so, and is pressed '
    'and reached like the button',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final downloads = HeardDownloads();
      final pressed = <DownloadPress>[];
      final page = await _open(
        tester,
        _addonFilm,
        _tablet,
        downloads: downloads,
        onDownload: (_, press) => pressed.add(press),
      );
      await page.land();
      await tester.pumpAndSettle();
      final place = tester.getRect(findStop(titleDownloadStop));
      for (final (:state, :icon, :ring, word: _, :name, :spoken)
          in downloadCases) {
        downloads.put(_addonFilm, null, state);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final disc = tester.widget<NfIconButton>(
          find.ancestor(
            of: findStop(titleDownloadStop),
            matching: find.byType(NfIconButton),
          ),
        );
        expect((disc.icon, disc.ring, disc.tooltip), (icon, ring, name));
        expect(find.bySemanticsLabel(spoken), findsOneWidget);
        expect(tester.getRect(findStop(titleDownloadStop)), place);
        await tester.tap(findStop(titleDownloadStop));
        await tester.pump();
        expect(pressed.last.state, state);
      }
      await tester.pump(const Duration(seconds: 1));
      final here = tester.element(findStop(_play));
      FocusEngine.of(here).focusStop(FocusMemory.routeKeyOf(here), _play);
      await tester.pump();
      for (final stop in [_find, _mark, _menu, titleDownloadStop]) {
        await press(tester, 'R');
        expectFocus(stop);
      }
      semantics.dispose();
    },
  );

  group('on a phone the line about the add-ons', () {
    testWidgets('stands under the last button', (tester) async {
      for (final (title, hasDownloads, stops) in [
        (_addonFilm, true, [_play, _mark, _menu, _find, titleDownloadStop]),
        (_addonFilm, false, [_play, _mark, _menu, _find]),
        (_addonSeries, true, [_play, _mark, _menu, _find]),
      ]) {
        for (final textScale in [1.0, 2.0]) {
          final page = await _open(
            tester,
            title,
            _phone,
            hasDownloads: hasDownloads,
            textScale: textScale,
          );
          await page.land();
          await tester.pumpAndSettle();
          expect(_placesOf(tester).keys, unorderedEquals(stops));
          expect(_roomOverAsked(tester), closeTo(8, .01));
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('and Download stay where they are as Play goes', (
      tester,
    ) async {
      final page = await _open(tester, _addonFilm, _phone);
      await page.land();
      await tester.pumpAndSettle();
      final play = tester.getRect(findStop(_play));
      final before = (
        tester.getRect(findStop(titleDownloadStop)),
        tester.getRect(_asked),
      );
      page.own.asks.lastWhere((ask) => ask.runs).answer(const []);
      await letLand(tester);
      await tester.pumpAndSettle();
      expect(findStop(_play), findsNothing);
      expect(tester.getRect(findStop(_find)), play);
      expect((
        tester.getRect(findStop(titleDownloadStop)),
        tester.getRect(_asked),
      ), before);
    });

    testWidgets('comes up under the search as Play of a series goes', (
      tester,
    ) async {
      final page = await _open(tester, _addonSeries, _phone);
      await page.land();
      await tester.pumpAndSettle();
      page.own.asks.lastWhere((ask) => ask.runs).answer(const []);
      await letLand(tester);
      await tester.pumpAndSettle();
      expect(findStop(_play), findsNothing);
      expect(_roomOverAsked(tester), closeTo(8, .01));
    });
  });

  testWidgets("a title's own words of a button are whole", (tester) async {
    final page = await _open(tester, _ownFilm, _tablet);
    await page.land();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(NfButton, _l10n.bookmark), findsOneWidget);
    expect(find.widgetWithIcon(NfButton, NfIcons.download), findsOneWidget);
  });
}
