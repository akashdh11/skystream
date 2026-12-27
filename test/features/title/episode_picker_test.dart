// Select Episode (plan 4D, 4D-R11; Task 4D-5b): the question that "Choose an
// episode" asks. It shows the page's own shelf, opens on the episode that Play
// plays, and what is picked in it has its links looked for. A made-up series with
// one scraper on; the seasons come when the test says so.
import 'dart:ui' show Locale, Offset, Size;

import 'package:flutter/widgets.dart'
    show CustomScrollView, Scrollable, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfIcons, NfSheetSurface, NfSideSheetSurface;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press;
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/sources_panel_header.dart';
import 'package:skystream/features/title/title.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_sign_in_probe.dart';
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _l10n = AppLocalizationsEn();

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _desktop = FormFactorPreset.desktop;

const _card = 'title-direct-links';
const _title = 'Select episode';

const _loading = ValueKey<String>('title-picker-loading');
const _failed = ValueKey<String>('title-season-failed');

/// Longer than a second press of OK is taken for a slip.
const _rest = Duration(milliseconds: 600);

String _row(int episode, {int season = 1}) =>
    'pick-title-episode-$season-$episode';

/// The rows that are built, by their stops.
List<String> _rows(WidgetTester tester) => [
  for (final card in tester.widgetList<EpisodeCard>(
    find.byType(EpisodeCard, skipOffstage: false),
  ))
    if (card.stopId.startsWith('pick-')) card.stopId,
];

final _list = find
    .ancestor(
      of: find.byWidgetPredicate(
        (widget) => widget is EpisodeCard && widget.stopId.startsWith('pick-'),
      ),
      matching: find.byType(CustomScrollView),
    )
    .first;

/// The page of a series whose season 1 has [count] episodes and where [played] is
/// under way, with a scraper on. Without [episodes] its season is still to come.
Future<OpenPage> _open(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
  List<int> seasons = const [1, 2],
  int count = 60,
  int? played = 47,
  List<Episode>? episodes,
  bool lands = true,
  Size? window,
  double textScale = 1,
  Locale? locale,
  FakeSignInProbe? wifi,
}) async {
  final title = tmdbSeries(seasons: seasons);
  final all = episodes ?? tmdbEpisodesAt(1001, 1, count);
  final page = await openTitle(
    tester,
    title,
    preset: preset,
    window: window,
    textScale: textScale,
    locale: locale,
    seed: seedOf(title, type: title.item.contentType),
    history: played == null
        ? null
        : FakeHistory(row: rowOf(title.item.url, all[played - 1])),
    prepare: findsLinks,
    more: [if (wifi != null) signInProbeProvider.overrideWithValue(wifi)],
  );
  if (!lands) return page;
  await page.land();
  await _answer(page, all);
  return page;
}

/// Answers the seasons that were asked for and wait.
Future<void> _answer(OpenPage page, List<Episode> episodes) async {
  for (final load in page.service.episodeLoads) {
    if (!load.answered) load.answer(episodes);
  }
  await letLand(page.tester);
  await page.tester.pump(const Duration(milliseconds: 300));
}

/// Puts the focus on [stop] of the page.
Future<void> _focus(WidgetTester tester, String stop) async {
  final context = tester.element(
    find
        .descendant(
          of: find.byType(TitleScreen),
          matching: find.byType(CustomScrollView),
        )
        .first,
  );
  FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);
  await tester.pump();
}

/// Presses "Choose an episode" with the keys, and waits until it has opened.
Future<void> _askByKey(WidgetTester tester) async {
  // The page's own first focus.
  await press(tester, 'D');
  await _focus(tester, _card);
  expect(focusedStopId(), _card);
  await press(tester, 'O');
  await tester.pump(_rest);
}

Future<void> _askByTouch(WidgetTester tester, {Duration waits = _rest}) async {
  await tester.scrollUntilVisible(
    findStop(_card),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(findStop(_card));
  await tester.pump();
  await tester.pump(waits);
}

/// The links that were looked for: of which episodes.
List<(int?, int?)> _asked(OpenPage page) => [
  for (final call in page.calls.nuvioCalls)
    (call.request.season, call.request.episode),
];

void main() {
  setUpAll(loadAppTestFonts);

  group('it opens on the episode that Play plays', () {
    for (final preset in [_phone, FormFactorPreset.tabletPortrait, _tv]) {
      testWidgets('the 47th of 60 in the middle, and builds only the rows near '
          'it, ${preset.name}', (tester) async {
        await _open(tester, preset: preset);
        preset == _tv ? await _askByKey(tester) : await _askByTouch(tester);
        expect(find.text(_title), findsOneWidget);
        expect(find.text('Stand-in Series 1001'), findsWidgets);
        expect(find.text('41–60'), findsWidgets);
        final built = _rows(tester);
        expect(built, contains(_row(47)));
        expect(built.length, lessThan(16));
        for (var n = 1; n <= 40; n++) {
          expect(built, isNot(contains(_row(n))));
        }
        final list = tester.getRect(_list);
        final row = tester.getRect(findStop(_row(47)));
        expect(
          (row.center.dy - list.center.dy).abs(),
          lessThan(row.height / 2),
        );
        if (preset == _tv) expect(focusedStopId(), _row(47));
      });
    }

    testWidgets('on a TV: OK, OK, and Back comes to what asked', (
      tester,
    ) async {
      final page = await _open(tester, preset: _tv);
      await _askByKey(tester);
      await press(tester, 'O');
      await tester.pump(const Duration(milliseconds: 400));
      expect(_asked(page), [(1, 47)]);
      expect(find.text(_title), findsNothing);
      expect(find.byType(SourcesPanelHeader), findsOneWidget);
      await press(tester, 'B');
      await tester.pump(_rest);
      expect(find.byType(SourcesPanelHeader), findsNothing);
      expect(focusedStopId(), _card);
    });

    testWidgets('on a phone held sideways: from the side, as over a film', (
      tester,
    ) async {
      const window = FormFactorPreset.phoneLandscape;
      await _open(tester, preset: window);
      await _askByTouch(tester);
      final panel = tester.getRect(find.byType(NfSideSheetSurface));
      expect(panel.size, Size(340, window.logicalSize.height));
      expect(panel.right, window.logicalSize.width);
      expect(tester.getRect(_list).bottom, panel.bottom);
      expect(_rows(tester), contains(_row(47)));
    });

    testWidgets('with a keyboard, and Back from it comes to what asked too', (
      tester,
    ) async {
      final page = await _open(tester, preset: _desktop);
      await _askByKey(tester);
      expect(find.byType(NfSideSheetSurface), findsOneWidget);
      expect(tester.getSize(find.byType(NfSideSheetSurface)).width, 400);
      expect(focusedStopId(), _row(47));
      await press(tester, 'B');
      await tester.pump(_rest);
      expect(find.text(_title), findsNothing);
      expect(focusedStopId(), _card);
      expect(_asked(page), isEmpty);
    });
  });

  group('two quick presses', () {
    testWidgets('open it once, and pick nothing', (tester) async {
      final page = await _open(tester, preset: _tv);
      await _focus(tester, _card);
      // Both in one frame, and a third as it slides in.
      await press(tester, 'OO', between: Duration.zero);
      await press(tester, 'O', between: const Duration(milliseconds: 200));
      expect(find.text(_title), findsOneWidget);
      expect(_asked(page), isEmpty);
      await tester.pump(_rest);
      await press(tester, 'B');
      await tester.pump(_rest);
      expect(find.text(_title), findsNothing);
      expect(focusedStopId(), _card);
    });

    for (final lands in [true, false]) {
      testWidgets('150 ms apart, a series of one season, '
          '${lands ? 'its episodes here' : 'its episodes on their way'}: they '
          'turn no order, and open no links', (tester) async {
        final page = await _open(
          tester,
          preset: _tv,
          seasons: const [1],
          lands: false,
        );
        await page.land();
        final all = tmdbEpisodesAt(1001, 1, 60);
        if (lands) await _answer(page, all);
        await _focus(tester, _card);
        await press(tester, 'OO', between: const Duration(milliseconds: 150));
        await tester.pump(_rest);
        if (!lands) await _answer(page, all);
        // The focus has just come to the episode.
        if (!lands) await press(tester, 'O');
        await tester.pump(_rest);
        expect(find.text(_title), findsOneWidget);
        expect(focusedStopId(), _row(47));
        expect(_asked(page), isEmpty);
        await press(tester, 'D');
        expect(focusedStopId(), _row(48));
      });
    }

    testWidgets('with a finger: nothing in it takes the second', (
      tester,
    ) async {
      final page = await _open(tester);
      await _askByTouch(tester, waits: Duration.zero);
      await tester.pump(const Duration(milliseconds: 350));
      for (final stop in ['title-order', 'title-season-2', _row(47)]) {
        await tester.tap(findStop(stop).last, warnIfMissed: false);
        await tester.pump();
      }
      await tester.pump(_rest);
      expect(find.text(_title), findsOneWidget);
      expect(_asked(page), isEmpty);
      expect(page.service.episodeLoads, hasLength(1));
      expect(
        tester.getTopLeft(findStop(_row(47))).dy,
        lessThan(tester.getTopLeft(findStop(_row(48))).dy),
      );
    });

    testWidgets('on a row open its links once', (tester) async {
      final page = await _open(tester);
      await _askByTouch(tester);
      await tester.tap(findStop(_row(47)));
      await tester.tap(findStop(_row(47)), warnIfMissed: false);
      await tester.pump();
      await tester.pump(_rest);
      expect(find.byType(SourcesPanelHeader), findsOneWidget);
      expect(_asked(page), [(1, 47)]);
    });
  });

  testWidgets('before the title and its season are known it has still rows. '
      'Presses turn nothing round, and the episode has the focus as it comes', (
    tester,
  ) async {
    final page = await _open(
      tester,
      preset: _tv,
      seasons: const [1],
      lands: false,
    );
    await _focus(tester, _card);
    await press(tester, 'O');
    await tester.pump(_rest);
    expect(find.text(_title), findsOneWidget);
    expect(find.byKey(_loading), findsOneWidget);
    await press(tester, 'O');
    await tester.pump(_rest);
    await page.land();
    await press(tester, 'O');
    await tester.pump(_rest);
    await _answer(page, tmdbEpisodesAt(1001, 1, 60));
    await tester.pump(_rest);
    expect(find.byKey(_loading), findsNothing);
    expect(focusedStopId(), _row(47));
    // Ascending still: Down goes on.
    await press(tester, 'D');
    expect(focusedStopId(), _row(48));
    expect(_asked(page), isEmpty);
  });

  testWidgets('with a finger too a press before the details are here opens it, '
      'and its rows fill in', (tester) async {
    final page = await _open(tester, lands: false);
    await _askByTouch(tester);
    expect(find.text(_title), findsOneWidget);
    expect(find.byKey(_loading), findsOneWidget);
    await page.land();
    await _answer(page, tmdbEpisodesAt(1001, 1, 60));
    expect(find.byKey(_loading), findsNothing);
    await tester.tap(findStop(_row(47)));
    await tester.pump();
    await tester.pump(_rest);
    expect(_asked(page), [(1, 47)]);
  });

  testWidgets('a title that fails to load says why, and Retry has the focus', (
    tester,
  ) async {
    final page = await _open(
      tester,
      preset: _tv,
      seasons: const [1],
      lands: false,
    );
    await _focus(tester, _card);
    await press(tester, 'O');
    await tester.pump(_rest);
    await page.fail(const TmdbOffline());
    await tester.pump(_rest);
    expect(find.byKey(_loading), findsNothing);
    expect(focusedStopId(), 'title-season-retry');
    await press(tester, 'O');
    expect(page.service.loads, hasLength(2));
    page.service.loads.last.answer(page.loaded);
    await letLand(tester);
    await _answer(page, tmdbEpisodesAt(1001, 1, 60));
    await tester.pump(_rest);
    expect(focusedStopId(), _row(47));
  });

  group('a season picked in it', () {
    testWidgets("is the page's, asked for once; the focus stays on its chip, "
        'Down goes past the tools to its first row, Up back to the chip', (
      tester,
    ) async {
      final page = await _open(tester, preset: _tv);
      await _askByKey(tester);
      // From the first of the range that shows to the season's chip.
      await press(tester, 'UUUUUU');
      expect(focusedStopId(), _row(41));
      await press(tester, 'U');
      expect(focusedStopId(), 'title-season-1');
      await press(tester, 'RO');
      expect(focusedStopId(), 'title-season-2');
      expect(find.byKey(_loading), findsOneWidget);
      expect(page.service.episodeLoads.map((load) => load.season), [1, 2]);
      await _answer(page, tmdbEpisodesAt(1001, 2, 12));
      expect(focusedStopId(), 'title-season-2');
      await press(tester, 'D');
      expect(focusedStopId(), 'title-order');
      await press(tester, 'D');
      expect(focusedStopId(), _row(1, season: 2));
      await press(tester, 'U');
      expect(focusedStopId(), 'title-season-2');
      await press(tester, 'B');
      await tester.pump(_rest);
      // The page shows it too.
      expect(find.text('Stand-in Episode 47'), findsNothing);
      expect(findStop('title-episode-2-1'), findsOneWidget);
      expect(page.service.episodeLoads, hasLength(2));
    });

    testWidgets('that comes after the person has moved on leaves the focus '
        'where they are', (tester) async {
      final page = await _open(
        tester,
        preset: _tv,
        seasons: const [1, 2, 3],
        played: null,
        lands: false,
      );
      await page.land();
      await _askByKey(tester);
      expect(find.byKey(_loading), findsOneWidget);
      expect(focusedStopId(), 'title-season-1');
      await press(tester, 'R');
      expect(focusedStopId(), 'title-season-2');
      await _answer(page, tmdbEpisodesAt(1001, 1, 12));
      expect(_rows(tester), isNotEmpty);
      expect(focusedStopId(), 'title-season-2');
    });

    testWidgets('that fails says why here and on the page, with Retry in the '
        'focus, which mends both', (tester) async {
      final page = await _open(tester, preset: _tv);
      await _askByKey(tester);
      await press(tester, 'UUUUUUURO');
      page.service.episodeLoads.last.fail(const TmdbOffline());
      await letLand(tester);
      await tester.pump(_rest);
      expect(find.byKey(_failed, skipOffstage: false), findsNWidgets(2));
      expect(focusedStopId(), 'title-season-retry');
      await press(tester, 'O');
      // The second of two quick presses does nothing.
      await press(tester, 'O');
      expect(page.service.episodeLoads, hasLength(3));
      expect(focusedStopId(), 'title-season-2');
      await _answer(page, tmdbEpisodesAt(1001, 2, 12));
      expect(find.byKey(_failed, skipOffstage: false), findsNothing);
      expect(_rows(tester), contains(_row(1, season: 2)));
      await press(tester, 'B');
      await tester.pump(_rest);
      expect(findStop('title-episode-2-1'), findsOneWidget);
    });

    testWidgets('that fails behind a Wi-Fi that wants a sign-in says that, the '
        'remote stays on Retry, and it loads by itself after it', (
      tester,
    ) async {
      final wifi = FakeSignInProbe()..holds = true;
      final page = await _open(tester, preset: _tv, wifi: wifi);
      await _askByKey(tester);
      await press(tester, 'UUUUUUURO');
      page.service.episodeLoads.last.fail(const TmdbOffline());
      await letLand(tester);
      await tester.pump(_rest);
      // The page under it and the question share the one answer.
      expect(wifi.asks, 1);
      expect(focusedStopId(), 'title-season-retry');
      wifi
        ..holds = false
        ..wanted = true
        ..land(wanted: true);
      await letLand(tester);
      await tester.pump(_rest);
      // In the question, and on the page under it.
      expect(find.text(_l10n.wifiSignInTitle), findsNWidgets(2));
      expect(focusedStopId(), 'title-season-retry');
      await press(tester, 'L');
      expect(focusedStopId(), 'title-season-retry.sign-in');
      await press(tester, 'R');
      expect(focusedStopId(), 'title-season-retry');
      await press(tester, 'LO');
      expect(wifi.opened, 1);
      expect(page.service.episodeLoads, hasLength(2));

      comeBackSignedIn(tester, wifi);
      await letLand(tester);
      await tester.pump(_rest);
      expect(page.service.episodeLoads, hasLength(3));
      expect(find.text(_l10n.wifiSignInTitle), findsNothing);
      // As after a press of Retry: on the season while it loads, then its rows
      // have the focus.
      expect(focusedStopId(), 'title-season-2');
      await _answer(page, tmdbEpisodesAt(1001, 2, 12));
      expect(_rows(tester), contains(_row(1, season: 2)));
      expect(focusedStopId(), 'pick-title-episode-2-1');
    });

    testWidgets('that has none says so', (tester) async {
      final page = await _open(tester);
      await _askByTouch(tester);
      await tester.tap(findStop('title-season-2').last);
      await tester.pump();
      await _answer(page, const []);
      expect(find.text('No episodes found'), findsWidgets);
      expect(_rows(tester), isEmpty);
    });
  });

  testWidgets('another range comes from a list over it, and is the page’s', (
    tester,
  ) async {
    await _open(tester, preset: _tv);
    await _askByKey(tester);
    await press(tester, 'UUUUUUUD');
    expect(focusedStopId(), 'title-range');
    await press(tester, 'O');
    await tester.pump(_rest);
    expect(focusedStopId(), 'picker.2');
    await press(tester, 'UUO');
    await tester.pump(_rest);
    expect(find.text(_title), findsOneWidget);
    expect(focusedStopId(), 'title-range');
    expect(_rows(tester).first, _row(1));
    await press(tester, 'B');
    await tester.pump(_rest);
    expect(findStop('title-episode-1-1'), findsOneWidget);
  });

  group('an episode that is not out', () {
    List<Episode> withLast() {
      final all = tmdbEpisodesAt(1001, 1, 3);
      return [
        ...all.take(2),
        Episode(
          name: 'To come',
          url: all.last.url,
          season: 1,
          episode: 3,
          airDate: '2199-01-16',
        ),
      ];
    }

    testWidgets('says when it is. A remote comes to it, and OK does nothing', (
      tester,
    ) async {
      final page = await _open(
        tester,
        preset: _tv,
        episodes: withLast(),
        played: 2,
      );
      await _askByKey(tester);
      await press(tester, 'D');
      expect(focusedStopId(), _row(3));
      expect(find.text('Airs Jan 16, 2199'), findsWidgets);
      // Only a row that leads on says so.
      final chevrons = [
        for (final it in find.byIcon(NfIcons.chevronForward).evaluate())
          tester.getCenter(find.byElementPredicate((other) => other == it)),
      ];
      int inRow(int episode) => chevrons
          .where(tester.getRect(findStop(_row(episode))).contains)
          .length;
      expect((inRow(2), inRow(3)), (1, 0));
      await press(tester, 'O');
      await tester.pump(_rest);
      expect(find.text(_title), findsOneWidget);
      expect(focusedStopId(), _row(3));
      expect(_asked(page), isEmpty);
    });
  });

  group('on a phone', () {
    testWidgets('a drag on the rows scrolls them, one on the title closes it', (
      tester,
    ) async {
      final page = await _open(tester);
      await _askByTouch(tester);
      final sheet = find.byType(NfSheetSurface);
      final before = tester.getRect(sheet);
      double top() => tester.getTopLeft(findStop(_row(47))).dy;
      final was = top();
      await tester.drag(_list, const Offset(0, 90));
      await tester.pumpAndSettle();
      expect(top(), greaterThan(was + 40));
      expect(tester.getRect(sheet), before);
      // To its first row, and past it.
      await tester.drag(_list, const Offset(0, 900));
      await tester.pumpAndSettle();
      await tester.drag(_list, const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.text(_title), findsOneWidget);
      expect(tester.getRect(sheet), before);

      await tester.drag(find.text(_title), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(find.text(_title), findsNothing);
      expect(_asked(page), isEmpty);
    });

    testWidgets('a tap on the chevron is a tap on the row', (tester) async {
      final page = await _open(tester);
      await _askByTouch(tester);
      final row = tester.getRect(findStop(_row(47)));
      await tester.tapAt(row.topRight + const Offset(-18, 18));
      await tester.pump();
      await tester.pump(_rest);
      expect(_asked(page), [(1, 47)]);
    });
  });

  testWidgets('a system switched off meanwhile: a press says that there is no '
      'source, and the main button has the focus, over the way to one', (
    tester,
  ) async {
    final page = await _open(tester, preset: _tv);
    await _askByKey(tester);
    page.calls.switchOn();
    await tester.pump();
    await tester.pump();
    // The second is one on no other control.
    await press(tester, 'OO', between: const Duration(milliseconds: 150));
    await tester.pump(_rest);
    expect(find.text(_title), findsNothing);
    // There is no source to pick either, with no provider on.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('nf.toast')),
        matching: find.text('Add a provider to start watching'),
      ),
      findsOneWidget,
    );
    expect(find.byType(SourcesPanelHeader), findsNothing);
    expect(focusedStopId(), 'title-find-streams');
    await press(tester, 'D');
    expect(focusedStopId(), 'title-sources-extensions');
    await tester.pump(const Duration(seconds: 6));
  });

  group('it fits, with the episode in view:', () {
    final long = [
      for (final episode in tmdbEpisodesAt(1001, 1, 30))
        Episode(
          name: episode.episode.isEven
              ? 'The Extraordinarily Long Voyage of the Glass Harbor, Part One'
              : 'Low Tide',
          url: episode.url,
          season: 1,
          episode: episode.episode,
          description: 'What happens in it, told at some length. ' * 4,
          airDate: '2024-03-03',
          rating: 7.9,
          runtime: 48,
        ),
    ];
    for (final (preset, window) in const [
      (_phone, Size(320, 568)),
      (_phone, Size(390, 844)),
      (_phone, Size(844, 390)),
      (FormFactorPreset.tabletPortrait, Size(768, 1024)),
      (_desktop, null),
      (_tv, null),
    ]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('${window ?? preset.name} at $scale', (tester) async {
          for (final locale in const ['en', 'hi', 'kn', 'ar']) {
            await _open(
              tester,
              preset: preset,
              window: window,
              textScale: scale,
              locale: Locale(locale),
              episodes: long,
              played: 27,
            );
            if (findStop(_card).evaluate().isEmpty) {
              // Large text on a small phone: it is far down the page.
              await tester.scrollUntilVisible(
                findStop(_card),
                100,
                scrollable: find.byType(Scrollable).first,
              );
            }
            await _focus(tester, _card);
            await press(tester, 'O');
            await tester.pump(_rest);
            final reason = '$locale, $window at $scale';
            expect(tester.takeException(), isNull, reason: reason);
            expect(focusedStopId(), _row(27), reason: reason);
            final row = tester.getRect(findStop(_row(27)));
            final list = tester.getRect(_list);
            expect(row.overlaps(list), isTrue, reason: reason);
            expect(row.center.dy, inInclusiveRange(list.top, list.bottom));
            // One height for all.
            for (final stop in _rows(tester)) {
              expect(
                tester.getSize(findStop(stop, skipOffstage: false)).height,
                closeTo(row.height, .01),
                reason: '$stop, $reason',
              );
            }
          }
        });
      }
    }
  });
}
