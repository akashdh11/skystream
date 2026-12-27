// Plan 4D (4D-R14; Task 4D-9): the search by hand in the sources panel: the
// button, the form over the panel, what a press asks for and what stays, Reset,
// every way back, and the empty list's own button.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfIconButton, NfTextField;
import 'package:sky_core/sky_core.dart' show Episode, TmdbKind;
import 'package:sky_test/sky_test.dart'
    show expectFocus, findStop, focusedStopId, FormFactorPreset, press;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/application/sources_by_hand.dart'
    show NuvioAim;

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;
const _links = NuvioRunOutcome.links;

final _button = findStop('sources-by-hand');
final _field = find.byType(NfTextField);
final _panel = find.byType(SourceList);

const TmdbRow _orbit = (TmdbKind.movie, 42, 'Low Orbit', 2019);

/// A panel whose add-on gave a link and whose scraper gave the wrong film's.
Future<PanelPage> _filled(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
  LoadedTitle? title,
  Episode? episode,
  Locale? locale,
  double scale = 1,
}) async {
  final page = await openPanel(
    tester,
    preset: preset,
    title: title,
    episode: episode,
    nuvio: true,
    locale: locale,
    scale: scale,
  );
  page.tmdb.found
    ..['Stand-in Film 1'] = [(TmdbKind.movie, 1, 'Stand-in Film 1', 2001)]
    ..['Low Orbit'] = [_orbit, (TmdbKind.movie, 43, 'Low Orbit Two', null)];
  await page.addons({addonA: linked}, [at(720)]);
  await page.scrapers(
    {scraperOne: _links},
    [nuvioStream(scraperOne, 'https://n.test/wrong.mkv')],
  );
  await _settle(page);
  return page;
}

/// Lets what came show, with the links that are tested then: a card turns until
/// its test is over.
Future<void> _settle(PanelPage page) async {
  await page.tester.pump();
  await page.tester.pump();
  for (final test in [...page.probe.running]) {
    test.answer(testWorks);
  }
  await page.settle();
}

Future<void> _tap(WidgetTester tester, String stop) async {
  await tester.tap(findStop(stop));
  await tester.pumpAndSettle();
}

/// Types [text] into the open form, and lets what it finds land.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText).last, text);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

/// How high the links are that are shown.
Set<int?> _shown(WidgetTester tester) => {
  for (final card in tester.widgetList<SourceCard>(find.byType(SourceCard)))
    card.row.height,
};

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('the button is there while a scraper is on, and only then', (
    tester,
  ) async {
    final page = await openPanel(tester, preset: _phone);
    await page.addons({addonA: linked}, [at(720)]);
    await _settle(page);
    expect(_button, findsNothing);

    await _filled(tester);
    expect(_button, findsOneWidget);
    expect(
      tester
          .widget<NfIconButton>(
            find.ancestor(of: _button, matching: find.byType(NfIconButton)),
          )
          .tooltip,
      'Search manually',
    );
  });

  testWidgets('a press on a match asks the scrapers alone for it: their links '
      'go, the add-on keeps its own, and the header says so', (tester) async {
    final page = await _filled(tester);
    expect(find.byType(SourceCard), findsNWidgets(2));
    await _tap(tester, 'sources-by-hand');
    // The page's own title stands in the field, all of it selected.
    final text = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(text.controller.text, 'Stand-in Film 1');
    expect(
      text.controller.selection.textInside(text.controller.text),
      'Stand-in Film 1',
    );
    expect(findStop('form.match.1'), findsOneWidget);
    expect(findStop('form.reset'), findsNothing);

    await _type(tester, 'Low Orbit');
    expect(find.text('2019 · Movie'), findsOneWidget);
    await _tap(tester, 'form.match.42');

    expect(_field, findsNothing);
    expect(page.calls.stremioCalls, hasLength(1));
    expect(page.calls.nuvioCalls, hasLength(2));
    final asked = page.calls.nuvioCalls.last.request;
    expect((asked.normalizedId, asked.mediaType), ('42', 'movie'));
    expect(find.byType(SourceCard), findsOneWidget);
    expect(find.text('Searching: Low Orbit, 2019'), findsOneWidget);

    await page.scrapers(
      {scraperOne: _links},
      [nuvioStream(scraperOne, 'https://n.test/right.mkv', quality: '480p')],
    );
    await _settle(page);
    expect(find.byType(SourceCard), findsNWidgets(2));
    expect(_shown(tester), {720, 480});

    // Refresh asks for the same again.
    await _tap(tester, 'sources-refresh');
    expect(page.calls.nuvioCalls.last.request.normalizedId, '42');
    expect(find.text('Searching: Low Orbit, 2019'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reset goes back to the title of the page', (tester) async {
    final page = await _filled(tester);
    await _tap(tester, 'sources-by-hand');
    await _type(tester, 'tmdb:77');
    await _tap(tester, 'form.search');
    expect(page.calls.nuvioCalls.last.request.normalizedId, '77');
    expect(find.text('Searching: TMDB ID 77'), findsOneWidget);

    await _tap(tester, 'sources-by-hand');
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).last)
          .controller
          .text,
      'tmdb:77',
    );
    await _tap(tester, 'form.reset');
    expect(page.calls.nuvioCalls.last.request.normalizedId, '1');
    expect(find.textContaining('Searching:'), findsNothing);
    await _tap(tester, 'sources-by-hand');
    expect(findStop('form.reset'), findsNothing);
    await _tap(tester, 'form.cancel');
    expect(page.calls.nuvioCalls, hasLength(3));
    expect(_panel, findsOneWidget);
  });

  testWidgets('of a series the same episode is asked for', (tester) async {
    final page = await _filled(
      tester,
      title: tmdbLoaded(
        kind: TmdbKind.tv,
        id: 1001,
        title: 'Stand-in Series 1001',
        seasons: const [1, 2],
      ),
      episode: tmdbEpisodesAt(1001, 2, 3).last,
    );
    page.tmdb.found['Low Orbit'] = [(TmdbKind.tv, 90, 'Low Orbit', 2020)];
    await _tap(tester, 'sources-by-hand');
    await _type(tester, 'Low Orbit');
    await _tap(tester, 'form.search');
    final asked = page.calls.nuvioCalls.last.request;
    expect(
      (asked.normalizedId, asked.mediaType, asked.season, asked.episode),
      ('90', 'tv', 2, 3),
    );
    expect(find.text('Searching: Low Orbit, 2020 · S2 E3'), findsOneWidget);
  });

  testWidgets('answers of the first round that come late are not shown', (
    tester,
  ) async {
    final page = await openPanel(tester, preset: _phone, nuvio: true);
    await page.scrapers({scraperOne: NuvioRunOutcome.running});
    final first = page.calls.nuvioCalls.single;
    await tester.tap(_button);
    // The still cards turn: nothing settles before a link is here.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(EditableText).last, 'tmdb:42');
    await tester.pump();
    await tester.tap(findStop('form.search'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(first.scope.isCancelled, isTrue);
    first.send(
      NuvioStreamsProgress(
        statuses: [nuvioStatus(scraperOne, _links)],
        streams: [nuvioStream(scraperOne, 'https://n.test/wrong.mkv')],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(SourceCard), findsNothing);
    await page.addons({addonA: linked}, [at(720)]);
    await page.scrapers(
      {scraperOne: _links},
      [nuvioStream(scraperOne, 'https://n.test/right.mkv', quality: '480p')],
    );
    await _settle(page);
    expect(find.byType(SourceCard), findsNWidgets(2));
  });

  group('TV:', () {
    testWidgets(
      'the field has the focus and the keyboard waits for OK; its own '
      'key looks the name up, and Down and OK take a match',
      (tester) async {
        final page = await _filled(tester, preset: _tv);
        await keys(tester, 'UUUR');
        expectFocus('sources-by-hand');
        await keys(tester, 'O');
        expectFocus('form.title');
        expect(tester.testTextInput.isVisible, isFalse);
        await keys(tester, 'O');
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.enterText(find.byType(EditableText).last, 'Low Orbit');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        // Nobody has seen yet what that finds.
        expect(page.calls.nuvioCalls, hasLength(1));
        expectFocus('form.title');

        await keys(tester, 'D');
        expectFocus('form.match.42');
        await keys(tester, 'D');
        expectFocus('form.match.43');
        await keys(tester, 'O');
        expect(page.calls.nuvioCalls.last.request.normalizedId, '43');
        expect(find.text('Searching: Low Orbit Two'), findsOneWidget);
        expectFocus('sources-by-hand');
      },
    );

    testWidgets('Back leaves the form first and then the panel', (
      tester,
    ) async {
      final page = await _filled(tester, preset: _tv);
      await keys(tester, 'UUURO');
      expect(_field, findsOneWidget);
      await keys(tester, 'B');
      expect(_field, findsNothing);
      expect(_panel, findsOneWidget);
      expectFocus('sources-by-hand');
      expect(page.calls.nuvioCalls, hasLength(1));
      await keys(tester, 'B');
      expect(_panel, findsNothing);
      expect(page.picks, [null]);
      expectFocus('opener');
    });
  });

  testWidgets('desktop: Enter in the field takes the first match, Esc leaves '
      'the form alone', (tester) async {
    final page = await _filled(tester, preset: _desktop);
    await _tap(tester, 'sources-by-hand');
    expectFocus('form.title');
    await _type(tester, 'Low Orbit');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(page.calls.nuvioCalls.last.request.normalizedId, '42');

    await _tap(tester, 'sources-by-hand');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_field, findsNothing);
    expect(_panel, findsOneWidget);
    expect(page.calls.nuvioCalls, hasLength(2));
  });

  group('the empty list offers it', () {
    testWidgets('where nobody found anything, and goes on to the links that '
        'come', (tester) async {
      final page = await openPanel(tester, nuvio: true);
      page.tmdb.found['Stand-in Film 1'] = [_orbit];
      await page.addons({addonA: StremioQueryOutcome.empty});
      await page.scrapers({scraperOne: NuvioRunOutcome.empty});
      await _settle(page);
      expectFocus('sources-name');
      await keys(tester, 'OD');
      expectFocus('form.match.42');
      await keys(tester, 'O');
      expect(page.calls.nuvioCalls.last.request.normalizedId, '42');
      expect(focusedStopId(), startsWith('sources'));
      await page.scrapers(
        {scraperOne: _links},
        [nuvioStream(scraperOne, 'https://n.test/right.mkv', quality: '480p')],
      );
      await _settle(page);
      expect(find.byType(SourceCard), findsOneWidget);
      expect(focusedStopId(), startsWith('sources.'));
    });

    testWidgets('where an AniList title is linked to nothing', (tester) async {
      final page = await openPanel(
        tester,
        preset: _phone,
        nuvio: true,
        title: aniListLoaded(),
      );
      await _settle(page);
      expect(page.calls.nuvioCalls, isEmpty);
      await _tap(tester, 'sources-name');
      await _type(tester, 'tmdb:42');
      await _tap(tester, 'form.search');
      expect(page.calls.nuvioCalls.single.request.normalizedId, '42');
      await page.scrapers({scraperOne: NuvioRunOutcome.empty});
      await _settle(page);
      expect(findStop('sources-name'), findsOneWidget);
    });
  });

  testWidgets('without a TMDB key an id is all that works, and the form says '
      'so', (tester) async {
    final page = await _filled(tester);
    page.tmdb.hasKey = false;
    await _tap(tester, 'sources-by-hand');
    expect(
      find.text('Without a TMDB key only an ID works, such as tmdb:603.'),
      findsOneWidget,
    );
    await _type(tester, '603');
    expect(find.text('TMDB ID 603'), findsOneWidget);
    await _tap(tester, 'form.match.603');
    expect(page.calls.nuvioCalls.last.request.normalizedId, '603');
    expect(page.tmdb.asked, isEmpty);
  });

  for (final (preset, locale, scale) in const [
    (_phone, Locale('en'), 2.0),
    (_phone, Locale('hi'), 2.0),
    (_phone, Locale('ar'), 1.0),
    (_tv, Locale('en'), 2.0),
    (_tv, Locale('kn'), 1.0),
    (_desktop, Locale('ur'), 2.0),
  ]) {
    testWidgets('it fits: ${preset.name}, $locale, text x$scale', (
      tester,
    ) async {
      final page = await _filled(
        tester,
        preset: preset,
        locale: locale,
        scale: scale,
      );
      page.controller.searchByHand(
        const NuvioAim(
          id: '9',
          title: 'A film with a rather long name',
          year: 2019,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(_button);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (preset == _tv) {
        await press(tester, 'O');
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.enterText(find.byType(EditableText).last, 'Low Orbit');
      if (preset == _tv) {
        await tester.testTextInput.receiveAction(TextInputAction.search);
      }
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(seconds: 1));
      expect(findStop('form.match.42'), findsOneWidget);
      expect(findStop('form.reset'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
