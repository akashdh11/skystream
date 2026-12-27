// The main buttons of a TMDB or an AniList title (plan 4D, 4D-R5; Task 4D-5):
// which stands first, by what the device knows as the page opens; that nothing
// moves as the rest comes; a system switched on and off; and what a press on them
// and on an episode does. In tests a title's sources need room under its story.
import 'dart:async' show StreamController, unawaited;
import 'dart:ui' show Locale, Rect, Size;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart'
    show
        Focus,
        Navigator,
        PageRouteBuilder,
        Scrollable,
        SizedBox,
        Text,
        ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfButtonStyle;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline, episodeMarkKey;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press, tabTo;
import 'package:skystream/common/extensions/provider_kinds.dart'
    show ProviderKind;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show LinkGatherer;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableProviders;
import 'package:skystream/common/extensions/sources_calls.dart' show FindersOn;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_finders.dart'
    show TitleFinders;
import 'package:skystream/features/title/application/title_first.dart';
import 'package:skystream/features/title/presentation/episode_tools.dart';
import 'package:skystream/features/title/presentation/sources_panel_header.dart';
import 'package:skystream/features/title/presentation/title_airing.dart';
import 'package:skystream/features/title/presentation/title_screen.dart'
    show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/browser_probe.dart';
import '../../support/search_fakes.dart' as search;
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _l10n = AppLocalizationsEn();

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _find = 'title-find-streams';
const _said = "Pick a source in 'Available sources' to play.";

/// What a person has switched off, or has nothing of.
const _sky = {ExtensionSystem.skystream};
const _nobodyOff = <ExtensionSystem>{};
const _nobody = <ExtensionSystem, FindersOn>{};
const _addonsOff = {ExtensionSystem.stremio: FindersOn.off};
const _scrapersOff = {ExtensionSystem.nuvio: FindersOn.off};

/// The toast that says [text], which the section may say as well.
Finder _toast(String text) => find.descendant(
  of: find.byKey(const ValueKey('nf.toast')),
  matching: find.textContaining(text),
);

LoadedTitle _with(LoadedTitle bare, {List<TitleTrailer> trailers = const []}) =>
    LoadedTitle(
      bare.item.copyWith(description: 'Made up, and served to tests.'),
      bare.origin,
      facts: TitleFacts(
        source: const TmdbSource(),
        trailers: trailers,
        seasons: bare.item.contentType == MultimediaContentType.series
            ? const [SeasonFacts(1, episodeCount: 3)]
            : const [],
      ),
    );

const _trailers = [
  TitleTrailer('fan', name: 'A fan made it'),
  TitleTrailer('own', name: 'The trailer', official: true),
];

final LoadedTitle _film = _with(tmdbLoaded(), trailers: _trailers);
final LoadedTitle _series = _with(tmdbSeries(seasons: const [1]));

FakeHistory _begun(LoadedTitle title) => FakeHistory(
  row: rowOf(
    title.item.url,
    title == _series ? tmdbEpisodesAt(1001, 1, 3)[1] : null,
  ),
);

/// The page's own buttons, in the order they are read.
List<String> _buttons(WidgetTester tester) {
  final places = {
    for (final MapEntry(:key, :value) in standing(tester).entries)
      if (const [
        'button title-play',
        'button title-find-streams',
        'button title-bookmark',
        'button title-trailer',
      ].contains(key))
        key.substring('button title-'.length): value,
  };
  return places.keys.toList()..sort((a, b) {
    final (one, other) = (places[a]!, places[b]!);
    return (one.top - other.top).abs() > 4
        ? one.top.compareTo(other.top)
        : one.left.compareTo(other.left);
  });
}

NfButton _button(WidgetTester tester, String stop) => tester.widget<NfButton>(
  find.ancestor(of: findStop(stop), matching: find.byType(NfButton)).first,
);

/// No word of [stop] is cut. In Hindi and Kannada a test can't tell: its fonts draw
/// each letter of theirs as a wide box.
void _expectWhole(WidgetTester tester, String stop, String reason) {
  for (final text
      in find
          .descendant(of: findStop(stop), matching: find.byType(Text))
          .evaluate()) {
    final drawn = text.findRenderObject();
    if (drawn is RenderParagraph) {
      expect(drawn.didExceedMaxLines, isFalse, reason: '$stop, $reason');
    }
  }
}

Future<void> _landSeason(OpenPage page, {int count = 3}) async {
  for (final season in page.service.episodeLoads) {
    if (!season.answered) season.answer(tmdbEpisodesAt(1001, 1, count));
  }
  await letLand(page.tester);
  await page.tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(loadAppTestFonts);

  void hasScrapers(OpenPage page) => page.calls.switchOn(scrapers: 2);

  group('what stands first', () {
    for (final (name, title, begun, isOn, plays) in [
      ('a film never watched', _film, false, true, false),
      ('a film in the history', _film, true, true, true),
      ('a series in the history', _series, true, true, true),
      ('a film in the history, and nobody on', _film, true, false, false),
    ]) {
      for (final preset in [
        _phone,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
        _tv,
      ]) {
        testWidgets('$name, ${preset.name}', (tester) async {
          final page = await openTitle(
            tester,
            title,
            preset: preset,
            seed: seedOf(title, type: title.item.contentType, year: 2019),
            history: begun ? _begun(title) : null,
            prepare: isOn ? hasScrapers : null,
          );
          makeRoomForSources(tester, textScale: 1.5);
          await tester.pump();
          final first = _buttons(tester);
          expect(first.first, plays ? 'play' : 'find-streams');
          expect(first, contains('find-streams'));
          expect(first, isNot(contains('trailer')));
          final before = standing(tester)..remove('text Loading…');

          await page.land();
          await _landSeason(page);
          for (final MapEntry(key: what, value: place) in before.entries) {
            final now = standing(tester)[what];
            // Play's own words grow where nothing keeps their room.
            what == 'button title-play'
                ? expect(now?.topLeft, place.topLeft, reason: what)
                : expect(now, place, reason: what);
          }
          expect(_buttons(tester), [
            if (plays) 'play',
            if (preset != _phone || !plays) 'find-streams',
            'bookmark',
            if (preset == _phone && plays) 'find-streams',
            // Beside Play and the search a tablet held upright has no room for it.
            if (preset != _phone &&
                title == _film &&
                !(plays && preset == FormFactorPreset.tabletPortrait))
              'trailer',
          ]);
          if (preset != _tv) {
            expect(
              _button(tester, _find).style,
              plays ? NfButtonStyle.tonal : NfButtonStyle.filled,
            );
          } else {
            expect(focusedStopId(), plays ? 'title-play' : _find);
          }
          if (plays) {
            expect(
              _button(tester, 'title-play').label,
              title == _film ? 'Resume' : 'Resume E2',
            );
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('episodes marked as watched by hand count as begun', (
      tester,
    ) async {
      final marks = FakeMarks({
        episodeMarkKey(_series.item.url, tmdbEpisodesAt(1001, 1, 3).first): (
          watched: true,
          atMs: 1,
        ),
      });
      final page = await openTitle(
        tester,
        _series,
        stores: (history: FakeHistory(), marks: marks),
        prepare: hasScrapers,
      );
      expect(_buttons(tester).first, 'play');
      await page.land();
      await _landSeason(page);
      expect(_button(tester, 'title-play').label, 'Play E2');
    });

    testWidgets('no button until the history has said, and what it says later '
        'changes nothing', (tester) async {
      final history = _begun(_film)..row.hold();
      await openTitle(tester, _film, history: history, prepare: hasScrapers);
      expect(_buttons(tester), isEmpty);
      expect(find.text(_l10n.availableSources), findsNothing);
      await tester.pump(TitleBegun.longestWait);
      await tester.pump();
      expect(_buttons(tester).first, 'find-streams');
      history.row.letGo();
      await letLand(tester);
      expect(_buttons(tester), isNot(contains('play')));
    });

    testWidgets('a title that is not out yet keeps Find sources', (
      tester,
    ) async {
      final film = LoadedTitle(
        _film.item.copyWith(comingSoon: true),
        _film.origin,
      );
      final page = await openTitle(tester, film);
      await page.land();
      expect(_buttons(tester).first, 'find-streams');
      expect(find.text('Coming Soon'), findsNothing);
    });
  });

  group('without its details', () {
    for (final preset in [_phone, FormFactorPreset.desktop, _tv]) {
      testWidgets('Find sources stays, and Retry stands with the reason where '
          'the text would be, ${preset.name}', (tester) async {
        final page = await openTitle(
          tester,
          _film,
          preset: preset,
          seed: seedOf(_film),
        );
        makeRoomForSources(tester);
        await tester.pump();
        final before = standing(tester)..remove('text Loading…');
        await page.fail(const TmdbOffline());
        await tester.pump(const Duration(seconds: 1));
        for (final what in [
          'button $_find',
          'text ${_l10n.availableSources}',
        ]) {
          expect(standing(tester)[what], before[what], reason: what);
        }
        if (preset == _tv) expect(focusedStopId(), _find);
        final retry = standing(tester)['button title-retry']!;
        final find_ = before['button $_find']!;
        preset == _tv
            ? expect(retry.bottom, lessThanOrEqualTo(find_.top))
            : expect(retry.top, greaterThanOrEqualTo(find_.bottom));
        await tester.tap(findStop('title-retry'));
        await tester.pump();
        expect(page.service.loads, hasLength(2));
        expect(tester.takeException(), isNull);
      });
    }

    for (final preset in [_phone, _tv]) {
      testWidgets('of a film the person had begun Play stays, out of use, and '
          'nothing over the sources moves, ${preset.name}', (tester) async {
        final page = await openTitle(
          tester,
          _film,
          preset: preset,
          history: _begun(_film),
          prepare: hasScrapers,
        );
        makeRoomForSources(tester);
        await tester.pump();
        if (preset == _tv) expect(focusedStopId(), 'title-play');
        final before = standing(tester)..remove('text Loading…');
        await page.fail(const TmdbOffline());
        await tester.pump(const Duration(seconds: 1));
        final now = standing(tester);
        for (final what in [
          'button title-play',
          'button $_find',
          'button title-bookmark',
          'text ${_l10n.availableSources}',
        ]) {
          expect(now[what], before[what], reason: what);
        }
        expect(_button(tester, 'title-play').onPressed, isNull);
        if (preset == _tv) expect(focusedStopId(), _find);
        await tester.tap(findStop('title-retry'));
        await tester.pump();
        expect(_button(tester, 'title-play').onPressed, isNotNull);
        expect(standing(tester)['button $_find'], before['button $_find']);
      });

      testWidgets('an AniList title is searched by its name: Find sources '
          'stays, ${preset.name}', (tester) async {
        final page = await openTitle(tester, aniListLoaded(), preset: preset);
        await page.fail(const TmdbOffline());
        await tester.pump(const Duration(seconds: 1));
        expect(_buttons(tester).first, 'find-streams');
        expect(find.text(_l10n.availableSources), findsOneWidget);
        if (preset == _tv) expect(focusedStopId(), _find);
      });

      testWidgets('an AniList title without a name has nothing to search by: '
          'Retry is first, ${preset.name}', (tester) async {
        final page = await openTitle(
          tester,
          aniListLoaded(title: ''),
          preset: preset,
        );
        expect(_buttons(tester).first, 'find-streams');
        await page.fail(const TmdbOffline());
        await tester.pump(const Duration(seconds: 1));
        expect(findStop(_find), findsNothing);
        expect(find.text(_l10n.availableSources), findsNothing);
        expect(findStop('title-retry'), findsOneWidget);
        if (preset == _tv) expect(focusedStopId(), 'title-retry');
      });
    }
  });

  group('one below the other', () {
    /// Where [what] begins, by its text or its stop.
    double topOf(WidgetTester tester, String what) => tester
        .getTopLeft(
          // The first: how far the person is stands in an episode's row too.
          what.startsWith('title-') ? findStop(what) : find.text(what).first,
        )
        .dy;

    final told = LoadedTitle(
      _series.item.copyWith(
        nextAiring: NextAiring(
          season: 1,
          episode: 4,
          unixTime:
              DateTime.now()
                  .add(const Duration(days: 3))
                  .millisecondsSinceEpoch ~/
              1000,
        ),
      ),
      _series.origin,
      facts: _series.facts,
    );
    const story = 'Made up, and served to tests.';

    for (final preset in [_phone, FormFactorPreset.tabletPortrait]) {
      testWidgets(
        'the buttons, who has it, and then what it is about, and nothing '
        'between the buttons and that for how far the person is, '
        '${preset.name}',
        (tester) async {
          final page = await openTitle(
            tester,
            told,
            preset: preset,
            history: _begun(told),
            prepare: hasScrapers,
          );
          makeRoomForSources(tester, textScale: 1.5);
          await tester.pump();
          final sources = topOf(tester, _l10n.availableSources);
          expect(find.text('36 min left'), findsNothing);
          await page.land();
          await _landSeason(page);
          final tops = [
            topOf(tester, 'title-play'),
            topOf(tester, _l10n.availableSources),
            topOf(tester, 'title-direct-links'),
            tester.getTopLeft(find.byType(TitleAiring)).dy,
            topOf(tester, story),
            tester.getTopLeft(find.byType(EpisodeTools)).dy,
          ];
          expect(tops, [...tops]..sort());
          expect(topOf(tester, _l10n.availableSources), sources);
          expect(
            find.descendant(
              of: findStop('title-play'),
              matching: find.textContaining('36 min'),
            ),
            findsOneWidget,
          );
        },
      );
    }

    for (final preset in [_phone, _tv]) {
      testWidgets(
        'how far the person is has no place when it is known only once '
        'the page stands, ${preset.name}',
        (tester) async {
          final history = FakeHistory();
          final page = await openTitle(
            tester,
            _film,
            preset: preset,
            history: history,
            prepare: hasScrapers,
          );
          makeRoomForSources(tester, textScale: 1.5);
          await tester.pump();
          final sources = topOf(tester, _l10n.availableSources);
          await page.land();
          expect(topOf(tester, _l10n.availableSources), sources);
          // It was played from its card, say, and the page is come back to.
          history.row.say(rowOf(_film.item.url, null));
          await letLand(tester);
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.textContaining('min left'), findsNothing);
          expect(topOf(tester, _l10n.availableSources), sources);
        },
      );

      testWidgets('an anime without a TMDB title and nobody on who has direct '
          'links says under them why it lists no episodes, ${preset.name}', (
        tester,
      ) async {
        for (final (why, says, offer) in [
          (
            AniListNoSources.notLinked,
            "This anime isn't linked to TMDB, so its episodes can't be listed.",
            null,
          ),
          (
            AniListNoSources.needsTmdbKey,
            "The app has no TMDB key, so the episodes can't be listed.",
            'title-key',
          ),
          (
            AniListNoSources.tmdbKeyRefused,
            "TMDB refused the key, so the episodes can't be listed.",
            'title-key',
          ),
          (
            AniListNoSources.tmdbUnreachable,
            "Couldn't reach TMDB, so the episodes can't be listed.",
            'title-retry',
          ),
        ]) {
          final page = await openTitle(
            tester,
            aniListLoaded(why: why),
            preset: preset,
          );
          makeRoomForSources(tester, textScale: 1.5);
          await tester.pump();
          final sources = topOf(tester, _l10n.availableSources);
          await page.land();
          await tester.pump(const Duration(milliseconds: 300));
          expect(topOf(tester, _l10n.availableSources), sources);
          expect(topOf(tester, says), greaterThan(sources));
          for (final stop in ['title-key', 'title-retry']) {
            expect(
              findStop(stop),
              stop == offer ? findsOneWidget : findsNothing,
              reason: why.name,
            );
          }
        }
      });
    }

    testWidgets('with somebody on, the place of the direct links says why', (
      tester,
    ) async {
      final page = await openTitle(
        tester,
        aniListLoaded(),
        preset: _phone,
        prepare: hasScrapers,
      );
      makeRoomForSources(tester, textScale: 1.5);
      await page.land();
      expect(find.textContaining('no more sources'), findsOneWidget);
      expect(find.textContaining('episodes'), findsNothing);
    });

    testWidgets(
      'beside the picture its text stays over them, and a window that '
      'is made narrow keeps it open',
      (tester) async {
        final long = LoadedTitle(
          told.item.copyWith(description: 'A made-up tale. ' * 60),
          told.origin,
          facts: told.facts,
        );
        final page = await openTitle(
          tester,
          long,
          preset: FormFactorPreset.desktop,
        );
        makeRoomForSources(tester, textScale: 2);
        await page.land();
        await _landSeason(page);
        expect(
          topOf(tester, 'title-read-more'),
          lessThan(topOf(tester, _l10n.availableSources)),
        );
        await tester.tap(findStop('title-read-more'));
        await tester.pump();
        tester.view.physicalSize =
            const Size(600, 2600) * tester.view.devicePixelRatio;
        await tester.pumpAndSettle();
        expect(
          topOf(tester, 'title-read-more'),
          greaterThan(topOf(tester, _l10n.availableSources)),
        );
        expect(find.text('Show less'), findsOneWidget);
      },
    );

    testWidgets('Tab and the arrows go as the eye does, also to Retry', (
      tester,
    ) async {
      final page = await openTitle(tester, _film, prepare: hasScrapers);
      makeRoomForSources(tester);
      await page.fail(const TmdbOffline());
      await tester.pumpAndSettle();
      expect(
        topOf(tester, 'title-retry'),
        greaterThan(topOf(tester, _l10n.availableSources)),
      );
      await tabTo(tester, _find);
      // Nothing between them takes the focus: only scrapers are on.
      await press(tester, 'D');
      expect(focusedStopId(), 'title-retry');
      await press(tester, 'U');
      expect(focusedStopId(), _find);
    });
  });

  group('a system is switched', () {
    testWidgets('off while Play has the focus: Find sources gets it, and the '
        'second press does nothing', (tester) async {
      final page = await openTitle(
        tester,
        _film,
        preset: _tv,
        history: _begun(_film),
        prepare: hasScrapers,
      );
      await page.land();
      expect(focusedStopId(), 'title-play');
      page.calls.switchOn();
      await tester.pump();
      await tester.pump();
      expect(findStop('title-play'), findsNothing);
      expect(focusedStopId(), _find);
      await press(tester, 'O');
      expect(focusedStopId(), _find);
      await tester.pump(const Duration(milliseconds: 600));

      hasScrapers(page);
      await tester.pump();
      await tester.pump();
      expect(_buttons(tester).first, 'play');
      expect(focusedStopId(), _find);
    });
  });

  group('a press', () {
    testWidgets(
      'on Find sources with a remote goes to the first place, then to '
      'the first card; Up comes back to it',
      (tester) async {
        final alpha = skyEntry('com.example.alpha');
        final page = await openTitle(
          tester,
          _film,
          preset: _tv,
          history: _begun(_film),
          views: Stream.value(viewOf([alpha])),
          prepare: hasScrapers,
        );
        await page.land();
        await tester.pumpAndSettle();
        await press(tester, 'R');
        expect(focusedStopId(), _find);
        await press(tester, 'O');
        await tester.pump(const Duration(milliseconds: 100));
        expect(focusedStopId(), 'title-sources-wait');
        page.sources.searchOf(alpha).answer(['Stand-in Film 1']);
        await letLand(tester);
        await tester.pump(const Duration(milliseconds: 100));
        expect(focusedStopId(), startsWith('title-source.'));
        // The second of two quick presses.
        await press(tester, 'O');
        expect(page.navigator.targets, isEmpty);

        await tester.pumpAndSettle();
        await press(tester, 'U');
        expect(focusedStopId(), _find);
        await press(tester, 'L');
        await press(tester, 'D');
        expect(focusedStopId(), startsWith('title-source.'));
        await press(tester, 'U');
        expect(focusedStopId(), 'title-play');
      },
    );

    testWidgets('all stand in one line where nothing is beside a film, with '
        'its trailer too', (tester) async {
      for (final (window, history) in [
        // A monitor on its side, a tablet on its side, and a wide window.
        (const Size(1080, 1920), null),
        (const Size(1194, 834), null),
        (const Size(1440, 900), null),
        (const Size(1440, 900), _begun(_film)),
      ]) {
        final page = await openTitle(
          tester,
          _film,
          window: window,
          history: history,
        );
        await page.land();
        final reason = '$window ${history == null ? 'new' : 'begun'}';
        final main = tester.getRect(findStop(_find));
        final mark = tester.getRect(findStop('title-bookmark'));
        final trailer = tester.getRect(findStop('title-trailer'));
        expect(mark.top, main.top, reason: reason);
        expect(trailer.top, main.top, reason: reason);
        expect(trailer.left, greaterThan(mark.right), reason: reason);
        expect(trailer.right, lessThan(window.width - 31), reason: reason);
      }
    });

    testWidgets('on Trailer opens the first official one', (tester) async {
      final browser = BrowserProbe(tester);
      final page = await openTitle(
        tester,
        _film,
        preset: FormFactorPreset.tabletPortrait,
      );
      await page.land();
      await tester.tap(findStop('title-trailer'));
      await tester.pump();
      expect(browser.opened.single.queryParameters, {'v': 'own'});
    });

    // Plan 4D, 4D-R12. ani.zip names the episodes, and nothing plays them.
    for (final preset in [_phone, _tv]) {
      for (final isOn in [false, true]) {
        testWidgets(
          'on an episode of an anime without a TMDB title leads to the '
          'sources, ${preset.name}, ${isOn ? 'scrapers' : 'nobody'} on',
          (tester) async {
            final page = await openTitle(
              tester,
              aniListLoaded(
                episodes: [
                  for (var number = 1; number <= 12; number++)
                    Episode(
                      name: 'Lantern $number',
                      url: '',
                      season: 1,
                      episode: number,
                    ),
                ],
              ),
              preset: preset,
              prepare: isOn ? hasScrapers : null,
            );
            if (preset != _tv) makeRoomForSources(tester);
            await page.land();
            await tester.pumpAndSettle();
            expect(find.textContaining("can't be listed"), findsNothing);
            expect(
              find.textContaining('no more sources'),
              isOn ? findsOneWidget : findsNothing,
            );
            expect(findStop('title-play'), findsNothing);
            final third = findStop('title-episode-1-3');
            if (preset == _tv) {
              for (
                var i = 0;
                i < 6 && focusedStopId() != 'title-episode-1-1';
                i++
              ) {
                await press(tester, 'D');
                await tester.pumpAndSettle();
              }
              await press(tester, 'RR');
              expect(focusedStopId(), 'title-episode-1-3');
              await press(tester, 'O');
            } else {
              await tester.scrollUntilVisible(
                third,
                200,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.pumpAndSettle();
              expect(find.textContaining('Lantern 3'), findsOneWidget);
              await tester.tap(third);
            }
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 100));
            // There is no source either: nobody finds a link for it, or nobody
            // is on.
            expect(
              _toast(
                isOn
                    ? 'no more sources can be found'
                    : 'Add a provider to start watching',
              ),
              findsOneWidget,
            );
            expect(find.byType(SourcesPanelHeader), findsNothing);
            expect(page.calls.nuvioCalls, isEmpty);
            await tester.pump(const Duration(seconds: 7));
          },
        );
      }
    }

    testWidgets('ten on an episode say once where the sources are while '
        'nobody is on, and bring them up', (tester) async {
      final page = await openTitle(
        tester,
        _series,
        views: Stream.value(viewOf([skyEntry('com.example.one')])),
      );
      await page.land();
      await _landSeason(page, count: 12);
      await tester.scrollUntilVisible(
        findStop('title-episode-1-3'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 10; i++) {
        final stop = findStop('title-episode-1-3');
        if (stop.hitTestable().evaluate().isNotEmpty) await tester.tap(stop);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text(_said), findsOneWidget);
      expect(find.byType(SourcesPanelHeader), findsNothing);
      final top = tester.getTopLeft(find.text(_l10n.availableSources)).dy;
      expect(top, inInclusiveRange(0, 120));
      // Its time is over, and no other waited behind it.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(_said), findsNothing);
    });

    testWidgets('on an episode says why there is no source to pick, in the '
        "section's own words", (tester) async {
      for (final (why, views, decision) in [
        (
          'Add a provider to start watching',
          Stream.value(viewOf(const [])),
          SafeStartDecision.normal,
        ),
        (
          'Extensions are off for this launch',
          null,
          const SafeStartDecision(skipExtensions: true, failedStarts: 2),
        ),
      ]) {
        final page = await openTitle(
          tester,
          _series,
          views: views,
          decision: decision,
        );
        await page.land();
        await _landSeason(page);
        await tester.scrollUntilVisible(
          findStop('title-episode-1-1'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        // A tap on a page that still moves only stops it.
        await tester.pumpAndSettle();
        await tester.tap(findStop('title-episode-1-1'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(_said), findsNothing, reason: why);
        expect(_toast(why), findsOneWidget, reason: why);
        await tester.pump(const Duration(seconds: 10));
      }
    });

    testWidgets("on an episode opens that one's links while one is on", (
      tester,
    ) async {
      final page = await openTitle(tester, _series, prepare: hasScrapers);
      makeRoomForSources(tester);
      await page.land();
      await _landSeason(page);
      await tester.ensureVisible(findStop('title-episode-1-3'));
      await tester.pumpAndSettle();
      await tester.tap(findStop('title-episode-1-3'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.calls.nuvioCalls.single.request.episode, 3);
      expect(find.text(_said), findsNothing);
    });
  });

  // A first set-up of many people: an add-on, and no extension that has titles.
  group('where nobody but add-ons and scrapers can have it', () {
    const none = 'Add a provider to start watching';
    const presets = [
      _phone,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      _tv,
    ];

    for (final preset in presets) {
      for (final (name, title, says) in [
        ('a film', _film, 'Search Stremio add-ons'),
        ('a series', _series, 'Search add-ons: S1 E1'),
      ]) {
        testWidgets(
          "the main button asks them at once, as on an add-on's own title: "
          '$name, ${preset.name}',
          (tester) async {
            final page = await openTitle(
              tester,
              title,
              preset: preset,
              prepare: (page) => page.calls.switchOn(addons: 1),
            );
            makeRoomForSources(tester);
            await tester.pump();
            expect(find.text(none), findsNothing);
            expect(findStop('title-sources-extensions'), findsNothing);
            expect(find.text(_l10n.availableSources), findsOneWidget);
            final first = standing(tester)
              ..removeWhere((what, _) => !what.contains('title-'));
            expect(first, contains('button $_find'));
            await page.land();
            if (title == _series) await _landSeason(page);
            await tester.pumpAndSettle();
            expectStill(tester, first, 'the title has landed');
            expect(find.text(none), findsNothing);
            expect(_button(tester, _find).label, says);

            // One press, by a finger or by OK, and the links are looked for.
            if (preset == _tv) {
              expect(focusedStopId(), _find);
              await press(tester, 'O');
            } else {
              await tester.tap(findStop(_find));
            }
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(find.byType(SourcesPanelHeader), findsOneWidget);
            expect(
              page.calls.stremioCalls.single.request.episode,
              title == _series ? 1 : null,
            );
          },
        );
      }

      testWidgets('their card stands where the sources would, and the focus '
          'finds it, ${preset.name}', (tester) async {
        final page = await openTitle(
          tester,
          _film,
          preset: preset,
          prepare: (page) => page.calls.switchOn(addons: 1),
        );
        makeRoomForSources(tester);
        await page.land();
        await tester.pumpAndSettle();
        final heading = tester.getRect(find.text(_l10n.availableSources));
        final card = tester.getRect(findStop('title-direct-links'));
        expect(card.top, greaterThan(heading.bottom));
        await tabTo(tester, _find);
        await press(tester, 'D');
        expect(focusedStopId(), 'title-direct-links');
        await press(tester, 'U');
        expect(focusedStopId(), _find);
      });
    }

    testWidgets('scrapers alone: it says what it looks for', (tester) async {
      final page = await openTitle(tester, _film, prepare: hasScrapers);
      await page.land();
      expect(_button(tester, _find).label, 'Search for sources');
      await tester.tap(findStop(_find));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SourcesPanelHeader), findsOneWidget);
      expect(page.calls.nuvioCalls, hasLength(1));
    });

    testWidgets('with a provider on too it goes to who has it, as ever', (
      tester,
    ) async {
      for (final view in [
        viewOf([skyEntry('com.example.one')]),
        viewOf([csEntry('Alpha')]),
      ]) {
        final page = await openTitle(
          tester,
          _film,
          views: Stream.value(view),
          prepare: (page) => page.calls.switchOn(addons: 1),
        );
        makeRoomForSources(tester);
        await page.land();
        expect(_button(tester, _find).label, 'Searching…');
        expect(findStop('title-sources-wait'), findsOneWidget);
        await tester.tap(findStop(_find));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(SourcesPanelHeader), findsNothing);
        expect(page.calls.stremioCalls, isEmpty);
      }
    });

    testWidgets('nobody on at all: it says so, and where to get one', (
      tester,
    ) async {
      final page = await openTitle(tester, _film);
      makeRoomForSources(tester);
      await page.land();
      expect(_button(tester, _find).label, 'Find sources');
      expect(find.text(none), findsOneWidget);
      expect(findStop('title-sources-extensions'), findsOneWidget);
    });

    testWidgets('what is there but switched off isn\'t passed over, and turns '
        'up as it is switched', (tester) async {
      const providersOff = 'Your providers are switched off';
      const noneOn =
          'No add-on or scraper that finds sources is switched on. Add one in '
          'Extensions.';
      final views = StreamController<SearchableProviders>();
      addTearDown(views.close);
      views.add(viewOf(const []));
      final page = await openTitle(tester, _film, views: views.stream);
      makeRoomForSources(tester);
      await page.land();
      expect(find.text(none), findsOneWidget);
      final live = skyEntry('com.example.live', kinds: {ProviderKind.live});
      for (final (on, off, others, says) in [
        (<SearchableProvider>[], _sky, _nobody, providersOff),
        (<SearchableProvider>[], _nobodyOff, _addonsOff, providersOff),
        (<SearchableProvider>[], _nobodyOff, _scrapersOff, providersOff),
        (<SearchableProvider>[], _sky, _addonsOff, providersOff),
        // One is on, though it has channels alone.
        ([live], _sky, _nobody, 'No results found.'),
        ([live], _nobodyOff, _nobody, 'No results found.'),
        ([live], _nobodyOff, _addonsOff, noneOn),
        ([live], _nobodyOff, _scrapersOff, noneOn),
        (<SearchableProvider>[], _nobodyOff, _nobody, none),
      ]) {
        page.calls.switchOn(others: others);
        views.add(viewOf(on, offIn: off));
        await tester.pump();
        await tester.pump();
        final reason = '${on.length} on, off in $off, $others';
        expect(find.text(says), findsOneWidget, reason: reason);
        expect(
          find.text(none),
          says == none ? findsOneWidget : findsNothing,
          reason: reason,
        );
        expect(findStop('title-sources-extensions'), findsOneWidget);
      }
      // One that is on, for other titles, is what the page speaks of.
      page.calls.switchOn(others: {ExtensionSystem.stremio: FindersOn.links});
      views.add(viewOf(const [], offIn: _sky));
      await tester.pump();
      await tester.pump();
      expect(
        find.text('None of your add-ons have sources for this kind of title.'),
        findsOneWidget,
      );
    });

    // Something is on, so the page doesn't say that nothing is installed.
    for (final (name, others, says) in [
      (
        'an add-on',
        {ExtensionSystem.stremio: FindersOn.links},
        'None of your add-ons have sources for this kind of title.',
      ),
      (
        'a scraper',
        {ExtensionSystem.nuvio: FindersOn.links},
        'None of your scrapers have sources for this kind of title.',
      ),
      (
        'both',
        {
          ExtensionSystem.stremio: FindersOn.links,
          ExtensionSystem.nuvio: FindersOn.links,
        },
        'None of your add-ons or scrapers have sources for this kind of title.',
      ),
      (
        'a scraper beside an add-on that only lists titles',
        {
          ExtensionSystem.stremio: FindersOn.lists,
          ExtensionSystem.nuvio: FindersOn.links,
        },
        'None of your scrapers have sources for this kind of title.',
      ),
      (
        'an add-on that only lists titles',
        {ExtensionSystem.stremio: FindersOn.lists},
        'No add-on or scraper that finds sources is switched on. Add one in '
            'Extensions.',
      ),
    ]) {
      testWidgets('nobody who is on can have it, $name: it says that, and so '
          'does an episode', (tester) async {
        for (final preset in presets) {
          final page = await openTitle(
            tester,
            _series,
            preset: preset,
            prepare: (page) => page.calls.switchOn(others: others),
          );
          makeRoomForSources(tester);
          await page.land();
          await _landSeason(page);
          await tester.pumpAndSettle();
          expect(find.text(none), findsNothing, reason: preset.name);
          expect(find.text(says), findsOneWidget, reason: preset.name);
          expect(findStop('title-sources-extensions'), findsOneWidget);
          expect(_button(tester, _find).label, 'Find sources');
        }
        final page = await openTitle(
          tester,
          _series,
          prepare: (page) => page.calls.switchOn(others: others),
        );
        await page.land();
        await _landSeason(page);
        await tester.scrollUntilVisible(
          findStop('title-episode-1-1'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(findStop('title-episode-1-1'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(_toast(says), findsOneWidget);
        await tester.pump(const Duration(seconds: 10));
      });
    }

    // Nothing stands beside its place that would give way.
    for (final preset in [_phone, _tv]) {
      testWidgets('one that is known late, as after a cold start, has its place '
          'then, ${preset.name}', (tester) async {
        final page = await openTitle(
          tester,
          _film,
          preset: preset,
          prepare: (page) => page.calls.startSlowly(ExtensionSystem.stremio),
        );
        makeRoomForSources(tester);
        await page.land();
        // The place is kept as long as an ask for links waits. Then nothing is
        // said that isn't known.
        for (final (wait, isKept) in [
          (TitleFinders.startLimit, true),
          (LinkGatherer.startLimit, false),
        ]) {
          await tester.pump(wait);
          await tester.pump();
          expect(find.text(none), findsNothing);
          expect(
            _button(tester, _find).label,
            isKept ? 'Search Stremio add-ons' : 'Find sources',
          );
          expect(
            find.text('No results found.'),
            isKept ? findsNothing : findsOneWidget,
          );
        }
        expect(findStop('title-sources-extensions'), findsOneWidget);
        page.calls
          ..addons = 1
          ..started(ExtensionSystem.stremio);
        await letLand(tester);
        await tester.pump();
        expect(find.text('No results found.'), findsNothing);
        expect(findStop('title-direct-links'), findsOneWidget);
        expect(_button(tester, _find).label, 'Search Stremio add-ons');
        if (preset == _tv) expect(focusedStopId(), _find);
      });
    }

    testWidgets(
      'one that is known before the extensions are has its place once '
      'those are, and none of them has titles',
      (tester) async {
        final views = StreamController<SearchableProviders>();
        addTearDown(views.close);
        final page = await openTitle(
          tester,
          _film,
          views: views.stream,
          prepare: (page) => page.calls.startSlowly(ExtensionSystem.stremio),
        );
        makeRoomForSources(tester);
        await tester.pump(TitleFinders.startLimit);
        page.calls
          ..addons = 1
          ..started(ExtensionSystem.stremio);
        await tester.pump();
        await tester.pump();
        expect(findStop('title-direct-links'), findsNothing);
        // The title is asked for once it is known who is on.
        views.add(viewOf(const []));
        await letLand(tester);
        await page.land();
        await tester.pump();
        expect(findStop('title-direct-links'), findsOneWidget);
        expect(find.text(none), findsNothing);
      },
    );

    testWidgets('the last provider goes while the add-ons still start: their '
        'place comes, and not for good', (tester) async {
      final views = StreamController<SearchableProviders>();
      addTearDown(views.close);
      views.add(viewOf([skyEntry('com.example.alpha')]));
      final page = await openTitle(
        tester,
        // What it is comes with it, so whom it can ask is worked out anew.
        _film,
        opens: const AniListTitle(3),
        views: views.stream,
        prepare: (page) => page.calls.startSlowly(ExtensionSystem.stremio),
      );
      makeRoomForSources(tester);
      await tester.pump(TitleFinders.startLimit);
      await page.land();
      expect(_button(tester, _find).label, 'Searching…');
      views.add(viewOf(const []));
      await tester.pump();
      await tester.pump();
      // An empty place, and no word yet on who is there.
      expect(find.text(none), findsNothing);
      expect(find.text('No results found.'), findsNothing);
      await tester.pump(LinkGatherer.startLimit);
      await tester.pump();
      expect(find.text('No results found.'), findsOneWidget);
      expect(findStop('title-sources-extensions'), findsOneWidget);
    });

    testWidgets('a provider that is switched on has its place again', (
      tester,
    ) async {
      final views = StreamController<SearchableProviders>();
      addTearDown(views.close);
      views.add(viewOf(const []));
      final alpha = skyEntry('com.example.alpha');
      final page = await openTitle(
        tester,
        _film,
        views: views.stream,
        prepare: (page) => page.calls.switchOn(addons: 1),
      );
      makeRoomForSources(tester);
      await page.land();
      expect(findStop('title-sources-wait'), findsNothing);
      views.add(viewOf([alpha]));
      await letLand(tester);
      await tester.pump();
      expect(_button(tester, _find).label, 'Searching…');
      expect(findStop('title-sources-wait'), findsOneWidget);
      page.sources.searchOf(alpha).answer(['Stand-in Film 1']);
      await letLand(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(none), findsNothing);
      expect(findStop('title-direct-links'), findsOneWidget);
    });

    // The page's list of extensions has the add-ons and the scrapers in it too.
    testWidgets('add-ons, scrapers and a provider of live channels alone are '
        'nobody else', (tester) async {
      final page = await openTitle(
        tester,
        _film,
        views: Stream.value(
          viewOf([
            search.addonEntry('addons.example'),
            search.nuvioEntry,
            search.skyEntry('com.example.live', kinds: search.liveKinds),
          ]),
        ),
        prepare: (page) => page.calls.switchOn(addons: 1, scrapers: 2),
      );
      makeRoomForSources(tester);
      await page.land();
      expect(_button(tester, _find).label, 'Search for sources');
      expect(find.text(none), findsNothing);
      await tester.tap(findStop(_find));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SourcesPanelHeader), findsOneWidget);
    });

    for (final preset in [_phone, _tv]) {
      testWidgets('an anime that no link is found by: the button stays as it '
          'is, and says why, ${preset.name}', (tester) async {
        final page = await openTitle(
          tester,
          aniListLoaded(),
          preset: preset,
          prepare: (page) => page.calls.switchOn(addons: 1),
        );
        makeRoomForSources(tester);
        await tester.pump();
        final says = _button(tester, _find).label;
        expect(says, startsWith('Search'));
        final before = {
          for (final MapEntry(:key, :value) in standing(tester).entries)
            if (key.startsWith('button ')) key: value,
        };
        await page.land();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_button(tester, _find).label, says);
        expectStill(tester, before, 'no link is found by it');
        expect(find.text(none), findsNothing);
        expect(find.textContaining('no more sources'), findsOneWidget);
        if (preset == _tv) {
          expect(focusedStopId(), _find);
          await press(tester, 'O');
        } else {
          await tester.tap(findStop(_find));
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(_toast('no more sources'), findsOneWidget);
        expect(find.byType(SourcesPanelHeader), findsNothing);
        if (preset == _tv) expect(focusedStopId(), _find);
        await tester.pump(const Duration(seconds: 8));
      });
    }

    for (final (name, title) in [
      ('a film of TMDB', _film),
      ('an anime of AniList', aniListLoaded()),
    ]) {
      testWidgets(
        '$name that does not load keeps its button, which asks for it '
        'again and then opens the links',
        (tester) async {
          final page = await openTitle(
            tester,
            title,
            prepare: (page) => page.calls.switchOn(addons: 1),
          );
          makeRoomForSources(tester);
          await tester.pump();
          final says = _button(tester, _find).label;
          final place = tester.getRect(findStop(_find));
          await page.fail(const TmdbOffline());
          await tester.pump(const Duration(milliseconds: 300));
          expect(_button(tester, _find).label, says);
          expect(tester.getRect(findStop(_find)), place);
          expect(find.text(none), findsNothing);
          expect(findStop('title-retry'), findsOneWidget);
          // A heading with nothing under it says nothing.
          expect(
            find.text(_l10n.availableSources),
            title == _film ? findsOneWidget : findsNothing,
          );

          await tester.tap(findStop(_find));
          await tester.pump();
          expect(page.service.loads, hasLength(2));
          expect(find.byType(SourcesPanelHeader), findsNothing);
          page.service.loads.last.answer(_film);
          await letLand(tester);
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(SourcesPanelHeader), findsOneWidget);
          expect(page.calls.stremioCalls, hasLength(1));
        },
      );
    }

    testWidgets('a series without an episode: the question says that there is '
        'none', (tester) async {
      final page = await openTitle(
        tester,
        _series,
        prepare: (page) => page.calls.switchOn(addons: 1),
      );
      makeRoomForSources(tester);
      await page.land();
      await _landSeason(page, count: 0);
      await tester.pumpAndSettle();
      await tester.tap(findStop(_find));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SourcesPanelHeader), findsNothing);
      expect(page.calls.stremioCalls, isEmpty);
      expect(find.text('No episodes found'), findsWidgets);
    });

    testWidgets(
      'an add-on that was switched on over the page takes the place of '
      'what pointed to the extensions, and the focus with it',
      (tester) async {
        final page = await openTitle(tester, _film, preset: _tv);
        await page.land();
        await tester.pumpAndSettle();
        await press(tester, 'D');
        expect(focusedStopId(), 'title-sources-extensions');
        final navigator = Navigator.of(
          tester.element(find.byType(TitleScreen)),
          rootNavigator: true,
        );
        unawaited(
          navigator.push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) =>
                  const Focus(autofocus: true, child: SizedBox.expand()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        page.calls.switchOn(addons: 1);
        await tester.pump();
        navigator.pop();
        await tester.pumpAndSettle();
        expect(find.text(none), findsNothing);
        expect(focusedStopId(), 'title-direct-links');
        await press(tester, 'U');
        expect(focusedStopId(), _find);
      },
    );
  });

  group('opened to play', () {
    testWidgets('its links open once, and not again on return', (tester) async {
      final page = await openTitle(
        tester,
        _series,
        autoPlay: true,
        prepare: hasScrapers,
      );
      expect(page.calls.nuvioCalls, isEmpty);
      await page.land();
      await _landSeason(page);
      expect(page.calls.nuvioCalls.single.request.episode, 1);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      page.calls.switchOn(scrapers: 3);
      await tester.pump(const Duration(seconds: 1));
      expect(page.calls.nuvioCalls, hasLength(1));
    });

    testWidgets(
      'on a TV the second press on what opened it takes nothing back',
      (tester) async {
        final page = await openTitle(
          tester,
          _film,
          preset: _tv,
          autoPlay: true,
          prepare: hasScrapers,
        );
        expect(focusedStopId(), _find);
        await press(tester, 'O');
        expect(focusedStopId(), _find);
        await page.land();
        expect(page.calls.nuvioCalls, hasLength(1));
      },
    );
  });

  for (final (preset, window) in [
    (_phone, const Size(320, 568)),
    (_phone, const Size(390, 844)),
    (_phone, const Size(844, 390)),
    (FormFactorPreset.tabletPortrait, const Size(600, 960)),
    (FormFactorPreset.tabletPortrait, const Size(840, 700)),
    (FormFactorPreset.desktop, const Size(1200, 800)),
    (_tv, const Size(960, 540)),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('nothing is cut or runs out, ${window.width.round()} × '
          '${window.height.round()} at $scale', (tester) async {
        for (final language in ['en', 'hi', 'kn']) {
          final page = await openTitle(
            tester,
            _film,
            preset: preset,
            window: window,
            textScale: scale,
            locale: Locale(language),
            history: _begun(_film),
            prepare: (page) => page.calls.switchOn(scrapers: 12, addons: 3),
          );
          await page.land();
          for (final stop in ['title-play', _find]) {
            if (language != 'en') break;
            _expectWhole(tester, stop, '$window');
          }
          final places = standing(tester);
          for (final stop in ['title-play', _find, 'title-bookmark']) {
            final Rect place = places['button $stop']!;
            expect(place.left, greaterThanOrEqualTo(0), reason: stop);
            expect(place.right, lessThanOrEqualTo(window.width), reason: stop);
          }
          await tester.ensureVisible(findStop(_find));
          await tester.pump();
          await tester.tap(findStop(_find));
          await tester.pumpAndSettle();
          if (language == 'en') {
            _expectWhole(tester, 'title-direct-links', '$window');
          }
          expect(tester.takeException(), isNull, reason: language);
        }
      });
    }
  }
}
