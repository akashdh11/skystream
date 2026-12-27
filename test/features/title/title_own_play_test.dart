// The page of a Stremio title (plan 4D, 4D-R9; Task 4D-7): its Play, which plays
// what the add-on that listed it has, and "Search add-ons" beside it, which opens
// what all of them have. Which stands there, that nothing moves as Play goes, what
// a press, an episode and a page opened to play do, and where the focus is. When
// the add-on is asked is title_own_links_test.dart's.
import 'dart:async' show Completer;
import 'dart:ui' show Locale, Rect, Size;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Text, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfButtonStyle, NfMenuRow;
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, SafeStartDecision, SettingsPage;
import 'package:sky_data/sky_data.dart' show TmdbNotFound;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioStream, StremioVideo;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/sources_calls.dart' show FindersOn;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;
import 'package:skystream/features/title/presentation/second_press.dart'
    show SecondPress;
import 'package:skystream/features/title/presentation/title_page_tv.dart'
    show titleForgetStop;

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _phone = FormFactorPreset.phonePortrait;
const _tablet = FormFactorPreset.tabletPortrait;
const _tv = FormFactorPreset.tv;
const _play = 'title-play';
const _find = 'title-find-streams';

StremioVideo _video(int season, int episode) => StremioVideo(
  id: 'tt1:$season:$episode',
  title: 'Part $season.$episode',
  season: season,
  episode: episode,
);

final _film = stremioLoaded();
final _series = stremioLoaded(
  type: 'series',
  id: 'tt1',
  videos: [
    for (final season in [1, 2])
      for (final n in [1, 2, 3]) _video(season, n),
  ],
);
final _link = stremioStream(cinema, 'https://cdn.test/own.m3u8');

/// The page of [title], whose own add-on has its links unless it [isAlone].
Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle title, {
  FormFactorPreset preset = _phone,
  Size? window,
  double textScale = 1,
  Locale? locale,
  bool isAlone = false,
  bool autoPlay = false,
  bool begun = false,
  bool isAsked = false,
  int addons = 3,
  int scrapers = 0,
}) async {
  final page = await openTitle(
    tester,
    title,
    preset: preset,
    window: window,
    textScale: textScale,
    locale: locale,
    autoPlay: autoPlay,
    seed: seedOf(
      title,
      type: title.item.contentType,
      year: 2014,
      isAsked: isAsked,
    ),
    history: begun
        ? FakeHistory(
            row: rowOf(
              title.item.url,
              title == _film ? null : title.item.episodes![1],
            ),
          )
        : null,
    prepare: (page) {
      page.own
        ..own = isAlone ? null : cinema
        ..addons = addons;
      if (scrapers > 0) page.calls.switchOn(scrapers: scrapers);
      page.calls.hasTmdbKey = true;
    },
  );
  await tester.pump();
  return page;
}

/// The add-on answers the call that runs.
Future<void> _answer(OpenPage page, List<StremioStream> links) async {
  page.own.asks.lastWhere((ask) => ask.runs).answer(links);
  await letLand(page.tester);
  await page.tester.pump(const Duration(milliseconds: 300));
}

String _labelOf(WidgetTester tester, String stop) => tester
    .widget<NfButton>(
      find.ancestor(of: findStop(stop), matching: find.byType(NfButton)).first,
    )
    .label;

NfButtonStyle _styleOf(WidgetTester tester, String stop) => tester
    .widget<NfButton>(
      find.ancestor(of: findStop(stop), matching: find.byType(NfButton)).first,
    )
    .style;

/// What stands on the page beside the two buttons and the line under them.
Map<String, Rect> _rest(WidgetTester tester) => standing(tester)
  ..removeWhere(
    (what, _) =>
        what == 'button $_play' ||
        what == 'button $_find' ||
        what.contains('from your enabled add-ons'),
  );

void main() {
  setUpAll(loadAppTestFonts);

  group('the buttons', () {
    for (final preset in [_phone, _tablet, FormFactorPreset.desktop, _tv]) {
      testWidgets('stand from the first frame, and stay as the title and its '
          'links come, ${preset.name}', (tester) async {
        final page = await _open(tester, _film, preset: preset);
        expect(_labelOf(tester, _play), 'Play');
        expect(_labelOf(tester, _find), 'Search Stremio add-ons');
        expect(
          _styleOf(tester, _play),
          preset == _tv ? NfButtonStyle.tonal : NfButtonStyle.filled,
        );
        expect(_styleOf(tester, _find), NfButtonStyle.tonal);
        expect(
          find.text('3 add-ons · Sources from your enabled add-ons'),
          findsOneWidget,
        );
        final before = {
          for (final stop in [_play, _find])
            stop: tester.getRect(findStop(stop)),
        };
        await page.land();
        await _answer(page, [_link]);
        for (final MapEntry(key: stop, value: place) in before.entries) {
          expect(tester.getRect(findStop(stop)), place, reason: stop);
        }
        expect(sourcesPanels, findsNothing);
      });

      testWidgets(
        'with nothing from its own add-on Play goes, the search stands '
        'in its place, and nothing else moves, ${preset.name}',
        (tester) async {
          for (final title in [_film, _series]) {
            final page = await _open(tester, title, preset: preset);
            await page.land();
            final place = tester.getTopLeft(findStop(_play));
            final before = _rest(tester);
            expect(before, contains('button title-bookmark'));
            expect(before, contains('button title-menu'));
            await _answer(page, const []);
            expect(findStop(_play), findsNothing);
            expect(tester.getTopLeft(findStop(_find)), place);
            if (preset != _tv) {
              expect(_styleOf(tester, _find), NfButtonStyle.filled);
            }
            final after = _rest(tester);
            for (final MapEntry(key: what, value: at) in before.entries) {
              expect(after[what], at, reason: what);
            }
          }
        },
      );
    }

    testWidgets('as Play goes under the panel that it opened, the focus stays '
        'in the panel, and is on the search after', (tester) async {
      final page = await _open(tester, _film, preset: _tv);
      await page.land();
      expect(focusedStopId(), _play);
      await press(tester, 'O');
      await _answer(page, const []);
      await tester.pump(const Duration(milliseconds: 300));
      expect(sourcesPanels, findsOneWidget);
      expect(focusedStopId(), isNot(anyOf(_play, _find)));
      await press(tester, 'B');
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(sourcesPanels, findsNothing);
      expect(focusedStopId(), _find);
    });

    testWidgets('without an add-on of its own there is the search alone, and '
        'with nobody else a sentence says so', (tester) async {
      for (final preset in [_phone, _tv]) {
        for (final (title, addons) in [(_film, 3), (_film, 0), (_series, 0)]) {
          final page = await _open(
            tester,
            title,
            preset: preset,
            isAlone: true,
            addons: addons,
          );
          expect(findStop(_play), findsNothing);
          expect(findStop(_find), addons > 0 ? findsOneWidget : findsNothing);
          // A TV's focus has its button before the title comes.
          if (preset == _tv && addons == 0) {
            expect(focusedStopId(), 'title-addons');
          }
          await page.land();
          expect(findStop(_play), findsNothing);
          expect(findStop(_find), addons > 0 ? findsOneWidget : findsNothing);
          expect(
            find.text('None of your add-ons have sources for this title.'),
            addons > 0 ? findsNothing : findsOneWidget,
          );
          expect(findStop('title-bookmark'), findsOneWidget);
          expect(page.own.asks, isEmpty);
          // With the way to one that has some.
          const offer = 'title-addons';
          if (addons > 0) {
            expect(findStop(offer), findsNothing);
            continue;
          }
          expect(_labelOf(tester, offer), 'Manage add-ons');
          if (preset == _tv) {
            expect(focusedStopId(), offer);
            await press(tester, 'O');
          } else {
            await tester.tap(findStop(offer));
          }
          await tester.pump();
          expect(page.navigator.pages, [SettingsPage.stremioDiscover]);
        }
      }
    });

    testWidgets('the way to an add-on stands on a phone from the first frame, '
        'and Bookmark stays where it is', (tester) async {
      for (final scale in [1.0, 2.0]) {
        final page = await _open(
          tester,
          _film,
          isAlone: true,
          addons: 0,
          textScale: scale,
        );
        const stops = ['title-addons', 'title-bookmark'];
        final before = [
          for (final stop in stops) tester.getRect(findStop(stop)),
        ];
        const words = 'None of your add-ons have sources for this title.';
        expect(find.text(words), findsNothing);
        await page.land();
        await tester.pumpAndSettle();
        expect(
          [for (final stop in stops) tester.getRect(findStop(stop))],
          before,
          reason: '$scale',
        );
        expect(
          tester.getRect(find.text(words)).top,
          greaterThanOrEqualTo(before.last.bottom),
        );
      }
    });

    testWidgets('and it stays on a phone when the title does not come', (
      tester,
    ) async {
      for (final failure in [const TmdbNotFound(), StateError('made up')]) {
        for (final scale in [1.0, 2.0]) {
          final page = await _open(
            tester,
            _film,
            isAlone: true,
            addons: 0,
            textScale: scale,
          );
          final before = tester.getRect(findStop('title-addons'));
          expect(findStop('title-bookmark'), findsOneWidget);
          await page.fail(failure);
          await tester.pumpAndSettle();
          expect(findStop('title-retry'), findsOneWidget);
          expect(
            tester.getRect(findStop('title-addons')),
            before,
            reason: '$failure at $scale',
          );
          // There is nothing to bookmark, and nothing comes into its place.
          expect(findStop('title-bookmark'), findsNothing);
          await tester.tap(findStop('title-addons'));
          await tester.pump();
          expect(page.navigator.pages, [SettingsPage.stremioDiscover]);
        }
      }
    });

    testWidgets("the way to an add-on keeps a TV's focus when the title does "
        'not come, with Retry after it', (tester) async {
      final page = await _open(
        tester,
        _film,
        preset: _tv,
        isAlone: true,
        addons: 0,
      );
      expectFocus('title-addons');
      final before = tester.getRect(findStop('title-addons'));
      await page.fail(const TmdbNotFound());
      await tester.pumpAndSettle();
      expectFocus('title-addons');
      expect(tester.getRect(findStop('title-addons')), before);
      await press(tester, 'R');
      expectFocus('title-retry');
      await press(tester, 'L');
      expectFocus('title-addons');
    });

    testWidgets("a TV's Retry has the focus again when the title does not come "
        'a second time, and a second quick press of it presses nothing', (
      tester,
    ) async {
      final page = await _open(
        tester,
        _film,
        preset: _tv,
        isAlone: true,
        addons: 0,
      );
      await page.fail(const TmdbNotFound());
      await tester.pumpAndSettle();
      await tester.pump(SecondPress.rest);
      await press(tester, 'R');
      for (final time in ['second', 'third']) {
        expectFocus('title-retry');
        await press(tester, 'OO');
        expectFocus('title-addons');
        expect(page.navigator.pages, isEmpty, reason: 'the $time load');
        await tester.pump(SecondPress.rest);
        await page.fail(const TmdbNotFound());
        await tester.pumpAndSettle();
        await tester.pump(SecondPress.rest);
      }
      expectFocus('title-retry');
      await press(tester, 'LO');
      expect(page.navigator.pages, [SettingsPage.stremioDiscover]);
    });

    testWidgets('a TV leaves the focus where the person moved it while the '
        'title was asked for again', (tester) async {
      final page = await _open(
        tester,
        _film,
        preset: _tv,
        isAlone: true,
        addons: 0,
      );
      await page.fail(const TmdbNotFound());
      await tester.pumpAndSettle();
      await tester.pump(SecondPress.rest);
      await press(tester, 'ROR');
      expectFocus('title-bookmark');
    });

    testWidgets(
      'the way to an add-on waits for the title where somebody who is '
      'on may still have links for it, and does not come with a failure',
      (tester) async {
        const offer = 'title-addons';
        Future<OpenPage> open(
          Map<ExtensionSystem, FindersOn> others, {
          int addons = 0,
          SafeStartDecision decision = SafeStartDecision.normal,
        }) => openTitle(
          tester,
          _film,
          preset: _tv,
          seed: seedOf(_film, type: _film.item.contentType, year: 2014),
          prepare: (page) {
            page.own
              ..own = null
              ..addons = addons;
            page.calls.switchOn(others: others);
          },
          decision: decision,
        );
        for (final (who, isKnown) in [
          (const <ExtensionSystem, FindersOn>{}, true),
          ({ExtensionSystem.stremio: FindersOn.lists}, true),
          ({ExtensionSystem.stremio: FindersOn.links}, false),
          ({ExtensionSystem.nuvio: FindersOn.links}, false),
        ]) {
          final page = await open(who);
          await tester.pump();
          expect(
            findStop(offer),
            isKnown ? findsOneWidget : findsNothing,
            reason: '$who',
          );
          await page.land();
          expect(findStop(offer), findsOneWidget, reason: '$who');
        }
        const nobody = <ExtensionSystem, FindersOn>{};
        const others = {ExtensionSystem.stremio: FindersOn.links};
        for (final (what, who, addons, failure, decision) in [
          (
            'nobody describes it',
            nobody,
            0,
            const TmdbNotFound(),
            SafeStartDecision.normal,
          ),
          (
            'nobody describes it, and somebody may have links',
            others,
            0,
            const TmdbNotFound(),
            SafeStartDecision.normal,
          ),
          (
            'nobody describes it',
            nobody,
            3,
            const TmdbNotFound(),
            SafeStartDecision.normal,
          ),
          (
            'it failed',
            nobody,
            3,
            StateError('made up'),
            SafeStartDecision.normal,
          ),
          (
            'extensions are off',
            nobody,
            3,
            null,
            const SafeStartDecision(skipExtensions: true, failedStarts: 2),
          ),
        ]) {
          final page = await open(who, addons: addons, decision: decision);
          await tester.pump();
          final stood = findStop(offer).evaluate().isNotEmpty;
          expect(stood, addons == 0 && who.isEmpty, reason: '$what, $addons');
          if (failure != null) await page.fail(failure);
          await tester.pumpAndSettle();
          // It stays where it stood while the title loaded.
          expect(
            findStop(offer),
            stood ? findsOneWidget : findsNothing,
            reason: '$what, $addons',
          );
          if (!decision.skipExtensions) continue;
          await page.land();
          await tester.pumpAndSettle();
          expect(findStop(offer), findsNothing, reason: '$what, loaded');
          expect(find.textContaining('off for this launch'), findsOneWidget);
          expect(find.textContaining('None of your add-ons'), findsNothing);
        }
      },
    );

    testWidgets(
      'the search names the episode that Play plays, and once a season '
      'is picked its first',
      (tester) async {
        final page = await _open(
          tester,
          _series,
          window: const Size(390, 1600),
          begun: true,
        );
        expect(_labelOf(tester, _find), 'Search Stremio add-ons');
        await page.land();
        expect(_labelOf(tester, _play), 'Resume S1 E2');
        expect(_labelOf(tester, _find), 'Search add-ons: S1 E2');
        await tester.tap(findStop(seasonStop(2)));
        await letLand(tester);
        expect(_labelOf(tester, _find), 'Search add-ons: S2 E1');
        await tester.tap(findStop(_find));
        await tester.pumpAndSettle();
        expect(sourcesPanels, findsOneWidget);
        expect(page.calls.stremioCalls.single.request.videoId, 'tt1:2:1');
      },
    );

    testWidgets('with scrapers on it searches for streams, and says how many', (
      tester,
    ) async {
      await _open(tester, _film, scrapers: 2, addons: 1);
      expect(_labelOf(tester, _find), 'Search for sources');
      expect(find.text('1 add-on · 2 scrapers'), findsOneWidget);
    });

    testWidgets(
      "scrapers don't count for a show's only video without a number, "
      'which they could not be asked for',
      (tester) async {
        for (final episode in [1, null]) {
          final show = stremioLoaded(
            type: 'series',
            moviedbId: 1001,
            videos: [
              StremioVideo(
                id: 'pilot',
                title: 'Pilot',
                season: episode,
                episode: episode,
              ),
            ],
          );
          final page = await _open(tester, show, addons: 0, scrapers: 2);
          await page.land();
          expect(
            findStop(_find),
            episode == null ? findsNothing : findsOneWidget,
          );
        }
      },
    );

    for (final (language, scale, width) in [
      ('en', 2.0, 320.0),
      ('en', 1.3, 360.0),
      ('hi', 2.0, 360.0),
      ('kn', 2.0, 360.0),
      ('ar', 1.5, 390.0),
    ]) {
      testWidgets(
        'fit $width dp at $scale in $language, with Play and without',
        (tester) async {
          final page = await _open(
            tester,
            _film,
            window: Size(width, 1400),
            textScale: scale,
            locale: Locale(language),
          );
          await page.land();
          for (final links in [null, const <StremioStream>[]]) {
            if (links != null) await _answer(page, links);
            expect(tester.takeException(), isNull);
            for (final stop in [_play, _find]) {
              for (final text
                  in find
                      .descendant(
                        of: findStop(stop),
                        matching: find.byType(Text),
                      )
                      .evaluate()) {
                final drawn = text.findRenderObject();
                // The test fonts draw each letter of the others as a wide box.
                if (drawn is RenderParagraph && language == 'en') {
                  expect(drawn.didExceedMaxLines, isFalse, reason: stop);
                }
              }
            }
          }
        },
      );
    }
  });

  group('a press on Play', () {
    testWidgets(
      'on a film that was begun keeps the ring and the width while it '
      'says so',
      (tester) async {
        final ring = find.byKey(const ValueKey<String>('nf.button.progress'));
        for (final preset in [_phone, FormFactorPreset.desktop]) {
          final semantics = tester.ensureSemantics();
          final page = await _open(tester, _film, preset: preset, begun: true);
          await page.land();
          expect(_labelOf(tester, _play), 'Resume');
          expect(ring, findsOneWidget);
          final before = tester.getRect(findStop(_play));
          await tester.tap(findStop(_play));
          await tester.pump();
          expect(_labelOf(tester, _play), 'Opening…');
          expect(ring, findsOneWidget);
          expect(tester.getRect(findStop(_play)), before);
          expect(
            find.descendant(
              of: findStop(_play),
              matching: find.textContaining('36 min'),
            ),
            findsNothing,
          );
          expect(tester.getSemantics(find.text('Opening…')).label, 'Opening…');
          await _answer(page, [_link]);
          semantics.dispose();
        }
      },
    );

    testWidgets('waits for the links, says so, and plays them with no panel', (
      tester,
    ) async {
      final page = await _open(tester, _film);
      await tester.tap(findStop(_play));
      await tester.pump();
      expect(_labelOf(tester, _play), 'Opening…');
      await page.land();
      expect(_labelOf(tester, _play), 'Opening…');
      expect(page.navigator.launches, isEmpty);
      await _answer(page, [_link]);
      expect(sourcesPanels, findsNothing);
      final launch = page.navigator.launches.single;
      expect(launch.preloadedStreams!.single.url, 'https://cdn.test/own.m3u8');
      expect(launch.item.streamAddonUrl, cinema.id.id);
      expect(_labelOf(tester, _play), 'Play');
    });

    testWidgets('with nothing to play opens the links of all add-ons, and so '
        'does one that took 10 seconds', (tester) async {
      for (final isLate in [false, true]) {
        final page = await _open(tester, _film);
        await page.land();
        await tester.tap(findStop(_play));
        await tester.pump();
        if (isLate) {
          await tester.pump(const Duration(seconds: 10));
        } else {
          await _answer(page, const []);
        }
        await tester.pumpAndSettle();
        expect(sourcesPanels, findsOneWidget);
        expect(page.navigator.launches, isEmpty);
        // The panel asks for itself.
        expect(page.own.asks.where((ask) => ask.runs), isEmpty);
        await tester.tap(findStop('sources-close'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('twice at once opens one player', (tester) async {
      final page = await _open(tester, _film, preset: _tv);
      // The player stays open, as it does in the app.
      page.navigator.gate = Completer();
      await page.land();
      await _answer(page, [_link]);
      expectFocus(_play);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(page.navigator.launches, hasLength(1));
    });

    testWidgets("nothing of it says where the links are in the app's log", (
      tester,
    ) async {
      talker.cleanHistory();
      final page = await _open(tester, _film);
      await page.land();
      await _answer(page, [_link]);
      await tester.tap(findStop(_play));
      await tester.pumpAndSettle();
      expect(page.navigator.launches, hasLength(1));
      for (final entry in talker.history) {
        expect(entry.generateTextMessage(), isNot(contains('cdn.test')));
      }
    });
  });

  group('a title that was begun, with nothing from its own add-on,', () {
    for (final preset in [_phone, _tablet, FormFactorPreset.desktop, _tv]) {
      testWidgets(
        'has its Play from the start, which nothing moves, and it opens '
        'the links of all add-ons, ${preset.name}',
        (tester) async {
          for (final (title, isAlone) in [
            (_film, true),
            (_film, false),
            (_series, true),
          ]) {
            final page = await _open(
              tester,
              title,
              preset: preset,
              isAlone: isAlone,
              begun: true,
            );
            final places = {
              for (final stop in [_play, _find, 'title-bookmark'])
                stop: tester.getRect(findStop(stop)),
            };
            if (preset == _tv) expectFocus(_play);
            await page.land();
            if (!isAlone) await _answer(page, const []);
            final what = '${title.item.contentType}, alone: $isAlone';
            expect(
              _labelOf(tester, _play),
              title == _film ? 'Resume' : 'Resume S1 E2',
              reason: what,
            );
            for (final MapEntry(key: stop, value: place) in places.entries) {
              expect(
                tester.getRect(findStop(stop)),
                place,
                reason: '$what, $stop',
              );
            }
            if (preset == _tv) {
              expectFocus(_play);
              await press(tester, 'O');
            } else {
              await tester.tap(findStop(_play));
            }
            await tester.pumpAndSettle();
            expect(sourcesPanels, findsOneWidget, reason: what);
            expect(page.navigator.launches, isEmpty);
            expect(
              page.calls.stremioCalls.single.request.videoId,
              title == _film ? isNull : 'tt1:1:2',
              reason: what,
            );
          }
        },
      );
    }

    testWidgets('has the way to an add-on alone where nobody has links', (
      tester,
    ) async {
      final page = await _open(
        tester,
        _film,
        isAlone: true,
        begun: true,
        addons: 0,
      );
      for (final isLoaded in [false, true]) {
        if (isLoaded) await page.land();
        expect(findStop(_play), findsNothing);
        expect(findStop(_find), findsNothing);
        expect(findStop('title-addons'), findsOneWidget);
      }
    });

    testWidgets('opens nothing by itself on a page opened to play', (
      tester,
    ) async {
      final page = await _open(
        tester,
        _film,
        autoPlay: true,
        isAlone: true,
        begun: true,
      );
      await page.land();
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsNothing);
      expect(page.navigator.launches, isEmpty);
      expect(_labelOf(tester, _play), 'Resume');
    });
  });

  testWidgets('the search waits for the title when it is pressed before it', (
    tester,
  ) async {
    final page = await _open(tester, _series, isAlone: true);
    await tester.tap(findStop(_find));
    await tester.pump();
    expect(_labelOf(tester, _find), 'Opening…');
    await page.land();
    await tester.pumpAndSettle();
    expect(sourcesPanels, findsOneWidget);
    expect(page.calls.stremioCalls.single.request.videoId, 'tt1:1:1');
  });

  group('an episode', () {
    const high = Size(390, 1600);

    testWidgets('says that it opens, and plays what the add-on has for it', (
      tester,
    ) async {
      final page = await _open(tester, _series, window: high);
      await page.land();
      await tester.tap(findStop('title-episode-1-3'));
      await tester.pump();
      expect(find.text('Opening…'), findsOneWidget);
      expect(_labelOf(tester, _play), 'Play S1 E1');
      await _answer(page, [_link]);
      expect(find.text('Opening…'), findsNothing);
      expect(page.navigator.launches, hasLength(1));
      expect(sourcesPanels, findsNothing);
    });

    testWidgets(
      'that it has nothing for opens the links of all add-ons for it, '
      'and Play stays',
      (tester) async {
        final page = await _open(tester, _series, window: high);
        await page.land();
        await tester.tap(findStop('title-episode-1-3'));
        await tester.pump();
        await _answer(page, const []);
        await tester.pumpAndSettle();
        expect(sourcesPanels, findsOneWidget);
        expect(page.calls.stremioCalls.single.request.videoId, 'tt1:1:3');
        expect(findStop(_play), findsOneWidget);
      },
    );

    testWidgets('has both in its menu, and the search opens at once', (
      tester,
    ) async {
      final page = await _open(tester, _series, window: high);
      await page.land();
      await tester.longPress(findStop('title-episode-1-2'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NfMenuRow, 'Play'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(NfMenuRow, 'Search Stremio add-ons'),
      );
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsOneWidget);
      expect(page.calls.stremioCalls.single.request.videoId, 'tt1:1:2');
    });

    testWidgets('of a title without a Play opens the links, as its menu says', (
      tester,
    ) async {
      final page = await _open(tester, _series, window: high, isAlone: true);
      await page.land();
      await tester.longPress(findStop('title-episode-1-2'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NfMenuRow, 'Play'), findsNothing);
      await tester.tap(
        find.widgetWithText(NfMenuRow, 'Search Stremio add-ons'),
      );
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsOneWidget);
    });
  });

  group('a page opened to play', () {
    testWidgets('plays what its own add-on has', (tester) async {
      final page = await _open(tester, _film, autoPlay: true);
      expect(_labelOf(tester, _play), 'Opening…');
      await page.land();
      await _answer(page, [_link]);
      expect(page.navigator.launches, hasLength(1));
    });

    testWidgets(
      'opens what the others have where it was asked for from somewhere '
      'else',
      (tester) async {
        for (final isAlone in [true, false]) {
          final page = await _open(
            tester,
            _film,
            autoPlay: true,
            isAsked: true,
            isAlone: isAlone,
          );
          await page.land();
          if (!isAlone) await _answer(page, const []);
          await tester.pump(const Duration(seconds: 12));
          await tester.pumpAndSettle();
          expect(sourcesPanels, findsOneWidget);
          expect(page.navigator.launches, isEmpty);
        }
      },
    );

    testWidgets('opens nothing by itself without it, nor when it has nothing', (
      tester,
    ) async {
      for (final isAlone in [true, false]) {
        final page = await _open(
          tester,
          _film,
          autoPlay: true,
          isAlone: isAlone,
        );
        await page.land();
        if (!isAlone) await _answer(page, const []);
        await tester.pump(const Duration(seconds: 12));
        await tester.pumpAndSettle();
        expect(sourcesPanels, findsNothing);
        expect(page.navigator.launches, isEmpty);
        expect(findStop(_play), findsNothing);
        expect(_labelOf(tester, _find), 'Search Stremio add-ons');
      }
    });
  });

  group('on a TV', () {
    testWidgets('a title that was begun and does not come has no gap in its '
        'row', (tester) async {
      final page = await _open(tester, _film, preset: _tv, begun: true);
      double gap(String left, String right) =>
          tester.getRect(findStop(right)).left -
          tester.getRect(findStop(left)).right;
      final apart = gap(_play, _find);
      expect(findStop(titleForgetStop), findsOneWidget);
      await page.fail(StateError('made up'));
      await tester.pumpAndSettle();
      expectFocus('title-retry');
      expect(findStop('title-bookmark'), findsNothing);
      // The button with the focus is drawn a little larger, each by its size.
      expect(gap('title-retry', titleForgetStop), closeTo(apart, 8));
      await press(tester, 'R');
      expectFocus(titleForgetStop);
    });

    testWidgets('Play has the focus first, Right goes to the search, and the '
        'focus goes there as Play does', (tester) async {
      final page = await _open(tester, _film, preset: _tv);
      expectFocus(_play);
      await page.land();
      await press(tester, 'R');
      expectFocus(_find);
      await press(tester, 'L');
      expectFocus(_play);
      await _answer(page, const []);
      expectFocus(_find);
      // The second of two presses that were meant for Play.
      await press(tester, 'O');
      expect(sourcesPanels, findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsOneWidget);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsNothing);
      expectFocus(_find);
    });

    testWidgets('without an add-on of its own the search has it first', (
      tester,
    ) async {
      final page = await _open(tester, _film, preset: _tv, isAlone: true);
      expectFocus(_find);
      await page.land();
      expectFocus(_find);
    });
  });
}
