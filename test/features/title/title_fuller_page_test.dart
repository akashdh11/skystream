// Plan 4G (4G-R2, R5 and R6): a provider's page filled from TMDB. What the provider
// sent stays; what TMDB has of it comes in the background, and never moves what is in
// the window or has the focus. When it is asked is title_addition_test.dart's, and
// which title it is tmdb_match_test.dart's. Every address is synthetic.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbListItem, TmdbOffline;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadStop;
import 'package:skystream/features/title/presentation/title_art.dart';
import 'package:skystream/features/title/presentation/title_cast.dart';
import 'package:skystream/features/title/presentation/title_more.dart';
import 'package:skystream/features/title/presentation/title_page_tv.dart'
    show titleForgetStop;
import 'package:skystream/features/title/presentation/title_section.dart';
import 'package:skystream/features/title/presentation/title_trailers.dart';

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import 'support/download_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

/// Eight people, a trailer and three titles like it, and more that is known of it.
final _added = TmdbAddition(
  facts: TitleFacts(
    source: const TmdbSource(),
    trailers: const [TitleTrailer('theirs-one1', name: 'Their trailer')],
    similar: _theirs,
  ),
  cast: _people('Their', 8),
);

final _theirs = [
  for (var i = 1; i <= 3; i++)
    TmdbListItem(
      kind: TmdbKind.movie,
      id: i,
      title: 'Theirs $i',
      posterUrl: 'https://img.test/theirs-$i.jpg',
    ),
];

List<Actor> _people(String whose, int count) => [
  for (var i = 0; i < count; i++)
    Actor(name: '$whose person $i', image: 'https://img.test/$whose-$i.jpg'),
];

/// A provider's film with what it sent of the three parts.
LoadedTitle _film({
  int people = 0,
  bool hasTrailer = false,
  int similar = 0,
  bool isComing = false,
}) {
  final title = skyLoaded(
    title: 'Hollow Peak',
    episodes: [Episode(name: 'Hollow Peak', url: 'https://films.test/one.mp4')],
  );
  return LoadedTitle(
    title.item.copyWith(
      description: 'A rescue pilot climbs.',
      comingSoon: isComing,
      cast: _people('Own', people),
      trailers: [
        if (hasTrailer) Trailer(url: 'https://films.test/two.mp4', raw: true),
      ],
      recommendations: [
        for (var i = 0; i < similar; i++)
          MultimediaItem(
            title: 'Own $i',
            url: 'https://site.test/alike/$i',
            posterUrl: 'https://img.test/own-$i.jpg',
          ),
      ],
    ),
    title.origin,
  );
}

final _story = find.textContaining('A rescue pilot climbs.');
final _button = findStop('title-play');

double _topOf(WidgetTester tester, Type section) =>
    tester.getTopLeft(find.byType(section, skipOffstage: false)).dy;

void main() {
  setUpAll(loadAppTestFonts);

  Future<OpenPage> open(
    WidgetTester tester,
    LoadedTitle title, {
    Size? window,
    FormFactorPreset? preset,
  }) async {
    final page = await openTitle(tester, title, window: window, preset: preset);
    await page.land();
    return page;
  }

  Future<void> land(OpenPage page, [TmdbAddition? added]) async {
    page.service.additions.single.answer(added ?? _added);
    await letLand(page.tester);
  }

  testWidgets('people, trailers and similar titles come in under the story, in '
      'their order, and nothing above them moves', (tester) async {
    final page = await open(tester, _film(), window: const Size(390, 1600));
    expect(find.byType(TitleSection), findsNothing);
    final before = [tester.getRect(_story), tester.getRect(_button)];
    await land(page);
    expect([tester.getRect(_story), tester.getRect(_button)], before);
    expect(find.text('Their person 0'), findsOneWidget);
    expect(find.text('Their trailer'), findsOneWidget);
    expect(find.text('Theirs 1'), findsOneWidget);
    final tops = [
      for (final section in [TitleCast, TitleTrailerRow, TitleMore])
        _topOf(tester, section),
    ];
    expect(tops, [...tops]..sort());
    expect(tops.first, greaterThan(before.first.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('what the provider sent stays as it is', (tester) async {
    final page = await open(
      tester,
      _film(people: 2, similar: 2),
      window: const Size(390, 1600),
    );
    await land(page);
    expect(find.text('Own person 0'), findsOneWidget);
    expect(find.textContaining('Their person'), findsNothing);
    expect(find.text('Own 0'), findsOneWidget);
    expect(find.text('Theirs 1'), findsNothing);
    expect(find.text('Their trailer'), findsOneWidget, reason: 'it sent none');
  });

  testWidgets(
    'no answer, none for the title and a failure leave the page as it '
    'was, without a heading',
    (tester) async {
      for (final answer in <void Function(FakeAddition asked)>[
        (_) {},
        (asked) => asked.answer(null),
        (asked) => asked.fail(const TmdbOffline()),
      ]) {
        final page = await open(tester, _film(), window: const Size(390, 1600));
        final before = [tester.getRect(_story), tester.getRect(_button)];
        answer(page.service.additions.single);
        await letLand(tester);
        expect(find.byType(TitleSection), findsNothing);
        expect([tester.getRect(_story), tester.getRect(_button)], before);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('a part that comes while a later one is in the window goes under '
      'it', (tester) async {
    final page = await open(
      tester,
      _film(similar: 3),
      window: const Size(390, 1600),
    );
    final row = tester.getRect(findStop('title-more.0'));
    await land(page);
    expect(tester.getRect(findStop('title-more.0')), row);
    final more = _topOf(tester, TitleMore);
    expect(_topOf(tester, TitleCast), greaterThan(more));
    expect(
      _topOf(tester, TitleTrailerRow),
      greaterThan(_topOf(tester, TitleCast)),
    );
  });

  testWidgets('it takes its usual place while the later one is out of the '
      'window', (tester) async {
    final page = await open(
      tester,
      _film(similar: 3),
      window: const Size(390, 360),
    );
    expect(
      _topOf(tester, TitleMore),
      greaterThan(360),
      reason: 'the test needs it',
    );
    await land(page);
    await resizeTo(tester, const Size(390, 1600));
    expect(_topOf(tester, TitleCast), lessThan(_topOf(tester, TitleMore)));
  });

  testWidgets('what says that there are no episodes stays where it is as parts '
      'come', (tester) async {
    final film = _film();
    final page = await open(
      tester,
      LoadedTitle(
        film.item.copyWith(
          contentType: MultimediaContentType.series,
          episodes: const [],
        ),
        film.origin,
      ),
      window: const Size(390, 1600),
    );
    final notice = find.text('No episodes found');
    final before = tester.getRect(notice);
    await land(page);
    expect(tester.getRect(notice), before);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Their person 0'), findsOneWidget);
    expect(find.byType(TitleMore), findsOneWidget);
  });

  testWidgets(
    'a very wide window keeps the room beside the text for people only '
    'where they can come',
    (tester) async {
      Future<double> below({
        bool mayAdd = true,
        bool isAdult = false,
        bool? extensionIs = false,
      }) async {
        final film = _film(similar: 3);
        final page = await openTitle(
          tester,
          LoadedTitle(film.item.copyWith(isAdult: isAdult), film.origin),
          window: const Size(1920, 1400),
          prepare: (page) => page.service.mayAdd = mayAdd,
          adultCheck: (_) async => extensionIs,
        );
        await page.land();
        final top = _topOf(tester, TitleMore);
        if (page.service.additions.lastOrNull case final asked?) {
          asked.answer(null);
          await letLand(tester);
          expect(_topOf(tester, TitleMore), top, reason: 'nothing came');
        }
        return top;
      }

      final kept = await below();
      final plain = await below(mayAdd: false);
      expect(plain, lessThan(kept));
      expect(await below(isAdult: true), plain);
      expect(await below(extensionIs: true), plain);
      expect(await below(extensionIs: null), plain, reason: 'it says nothing');
    },
  );

  testWidgets('on a TV the card with the focus keeps it and its place, and the '
      'keys go on to what came', (tester) async {
    final page = await open(
      tester,
      _film(similar: 3),
      preset: FormFactorPreset.tv,
    );
    const card = 'title-more.0';
    for (var i = 0; i < 8 && focusedStopId() != card; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expectFocus(card);
    final before = tester.getRect(findStop(card));
    await land(page);
    await tester.pump(const Duration(milliseconds: 600));
    expectFocus(card);
    expect(tester.getRect(findStop(card)), before);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focusedStopId(), startsWith('title-trailers.'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expectFocus(card);
  });

  testWidgets("Explore's own pages and an add-on's have them too", (
    tester,
  ) async {
    final film = LoadedTitle(
      _film().item.copyWith(url: 'tmdb:7'),
      const TmdbOrigin(kind: TmdbKind.movie, id: 7),
      facts: TitleFacts(source: const TmdbSource(), similar: _theirs),
    );
    await open(tester, film, window: const Size(390, 1600));
    expect(find.text('Theirs 1'), findsOneWidget);

    final sent = stremioLoaded();
    final page = await open(
      tester,
      LoadedTitle(
        sent.item,
        sent.origin,
        facts: const TitleFacts(source: AddonSource('Cinema')),
      ),
      window: const Size(390, 1600),
    );
    expect(find.byType(TitleMore), findsNothing);
    await land(page);
    expect(find.text('Theirs 1'), findsOneWidget);
  });

  testWidgets('a similar title of TMDB opens its own page', (tester) async {
    final page = await open(tester, _film(), window: const Size(390, 1600));
    await land(page);
    await tester.tap(findStop('title-more.1'));
    await tester.pump();
    expect(
      page.navigator.targets.single,
      const TmdbTitle(TmdbKind.movie, 2, name: 'Theirs 2'),
    );
  });

  group('Trailer among the buttons', () {
    const stop = 'title-trailer';

    testWidgets(
      'comes at the end of their line in a wide window, with a trailer '
      'from TMDB, and moves none of them',
      (tester) async {
        final page = await open(tester, _film(), window: const Size(1280, 900));
        expect(findStop(stop), findsNothing);
        final before = [
          for (final id in ['title-play', 'title-bookmark'])
            tester.getRect(findStop(id)),
          tester.getRect(_story),
        ];
        await land(page);
        expect([
          for (final id in ['title-play', 'title-bookmark'])
            tester.getRect(findStop(id)),
          tester.getRect(_story),
        ], before);
        final trailer = tester.getRect(findStop(stop));
        expect(trailer.top, before[1].top);
        expect(trailer.left, greaterThan(before[1].right));
        final browser = BrowserProbe(tester);
        await tester.tap(findStop(stop));
        await tester.pump();
        expect(
          browser.opened.single,
          Uri.parse('https://www.youtube.com/watch?v=theirs-one1'),
        );
      },
    );

    testWidgets("is the provider's own where it sent one", (tester) async {
      await open(
        tester,
        _film(hasTrailer: true),
        window: const Size(1280, 900),
      );
      final browser = BrowserProbe(tester);
      await tester.tap(findStop(stop));
      await tester.pump();
      expect(browser.opened.single, Uri.parse('https://films.test/two.mp4'));
    });

    testWidgets('is not there on a phone, nor where the line has no room for '
        'it', (tester) async {
      for (final window in const [Size(390, 1600), Size(620, 1600)]) {
        final page = await open(tester, _film(), window: window);
        final story = tester.getRect(_story);
        await land(page);
        expect(findStop(stop), findsNothing, reason: '$window');
        expect(tester.getRect(_story), story, reason: '$window');
        expect(find.byType(TitleTrailerRow), findsOneWidget);
      }
    });

    testWidgets(
      'stands after Download, in one line, in large text and from right '
      'to left too',
      (tester) async {
        for (final (window, locale, textScale) in [
          (const Size(1280, 900), null, 1.0),
          (const Size(1280, 900), const Locale('ar'), 1.0),
          (const Size(1920, 1200), null, 2.0),
          // A monitor on its side, and a tablet: a film has nothing beside it.
          (const Size(1080, 1920), null, 1.0),
          (const Size(1194, 834), null, 1.0),
        ]) {
          final film = _film(hasTrailer: true);
          final page = await openTitle(
            tester,
            film,
            window: window,
            locale: locale,
            textScale: textScale,
            downloads: HeardDownloads()
              ..put(film, film.item.episodes!.single, savedOne),
          );
          await page.land();
          final reason = '$window $locale $textScale';
          final [play, mark, download, trailer] = [
            for (final id in [
              'title-play',
              'title-bookmark',
              titleDownloadStop,
              stop,
            ])
              tester.getRect(findStop(id)),
          ];
          for (final rect in [mark, download, trailer]) {
            expect(rect.top, play.top, reason: reason);
          }
          if (locale == null) {
            expect(trailer.left, greaterThan(download.right), reason: reason);
          } else {
            expect(trailer.right, lessThan(download.left), reason: reason);
          }
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'no button moves as a title turns out to be a series, which its '
      'card did not say',
      (tester) async {
        final series = skyLoaded(
          title: 'Hollow Peak',
          type: MultimediaContentType.series,
          episodes: [
            for (var i = 1; i <= 3; i++)
              Episode(
                name: 'Ridge $i',
                url: 'https://films.test/$i.mp4',
                season: 1,
                episode: i,
              ),
          ],
        );
        for (final window in const [
          Size(840, 1200),
          Size(900, 1200),
          Size(1080, 1920),
          Size(1194, 834),
        ]) {
          final page = await openTitle(
            tester,
            series,
            seed: seedOf(series),
            window: window,
          );
          await tester.pump(const Duration(milliseconds: 400));
          final before = [
            for (final id in ['title-play', 'title-bookmark'])
              tester.getTopLeft(findStop(id)),
          ];
          await page.land();
          await tester.pumpAndSettle();
          expect(
            [
              for (final id in ['title-play', 'title-bookmark'])
                tester.getTopLeft(findStop(id)),
            ],
            before,
            reason: '$window',
          );
        }
      },
    );

    testWidgets(
      'never lies on the poster beside the words, nor does another button',
      (tester) async {
        final film = _film();
        final posterOnly = LoadedTitle(
          film.item.copyWith(posterUrl: 'https://img.test/own.jpg'),
          film.origin,
        );
        final coming = LoadedTitle(
          posterOnly.item.copyWith(comingSoon: true),
          film.origin,
        );
        final shown = <String>[];
        for (final isTv in [false, true]) {
          for (final (title, language, textScale, wasSeen) in [
            (posterOnly, 'en', 1.0, false),
            for (final language in ['en', 'de', 'fr', 'tr', 'pl', 'es', 'ar'])
              (posterOnly, language, 1.0, true),
            for (final language in ['en', 'de']) (coming, language, 1.0, false),
            (posterOnly, 'en', 1.3, true),
            (posterOnly, 'en', 2.0, true),
          ]) {
            final isRtl = language == 'ar';
            // One that was seen has a button more, "Remove from history".
            final reason =
                '${isTv ? 'TV' : 'wide'} $language $textScale'
                '${title.item.comingSoon ? ' coming' : ''}'
                '${wasSeen ? ' seen' : ''}';
            final page = await openTitle(
              tester,
              title,
              preset: isTv ? FormFactorPreset.tv : null,
              window: isTv ? null : const Size(1920, 1200),
              locale: Locale(language),
              textScale: textScale,
              history: !wasSeen
                  ? null
                  : FakeHistory(
                      row: rowOf(title.item.url, title.item.episodes!.single),
                    ),
            );
            await page.land();
            final story = tester.getRect(_story);
            page.service.additions.single.answer(_added);
            await letLand(tester);
            expect(tester.getRect(_story), story, reason: reason);
            final poster = tester.getRect(find.byType(TitleArt));
            for (final id in [
              'title-play',
              'title-bookmark',
              titleForgetStop,
              titleDownloadStop,
              stop,
            ]) {
              if (findStop(id).evaluate().isEmpty) continue;
              final button = tester.getRect(findStop(id));
              expect(
                isRtl ? button.left - poster.right : poster.left - button.right,
                greaterThanOrEqualTo(10),
                reason: '$reason $id',
              );
            }
            if (findStop(stop).evaluate().isNotEmpty) {
              shown.add(reason);
              expect(
                tester.getRect(findStop(stop)).top,
                tester.getRect(findStop('title-bookmark')).top,
                reason: reason,
              );
            }
            expect(tester.takeException(), isNull, reason: reason);
          }
        }
        // Where the buttons before it leave no room, it isn't there: beside a
        // poster in a wide window at the usual text size, for one, where the
        // words, and with them the line, are narrower than with larger text.
        expect(shown, containsAll(['wide en 1.3 seen', 'TV en 1.0']));
      },
    );

    testWidgets('is there on a TV, one press after the others', (tester) async {
      final page = await open(tester, _film(), preset: FormFactorPreset.tv);
      await land(page);
      expect(findStop(stop), findsOneWidget);
      expectFocus('title-play');
      for (var i = 0; i < 5 && focusedStopId() != stop; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
      }
      expectFocus(stop);
      expect(
        tester.getRect(findStop(stop)).top,
        tester.getRect(findStop('title-play')).top,
      );
    });
  });
}
