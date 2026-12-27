// Plan 4A (Task 4A-8b, 4A-R7): the search among the links of the sources
// panel: what it finds, the names that fill it, what it costs, and the field
// by a finger, by a remote and by a keyboard.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Locale, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfTextField;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        expectFocus,
        findStop,
        focusedStopId;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;

final _lumentrio = stremioAddon('https://t.test/manifest.json', 'Lumentrio');
final _bridge = stremioAddon('https://b.test/manifest.json', 'Bridge');

/// A link of [addon], with the [provider] inside it.
StremioStream _stream(
  StremioAddon addon, {
  String? provider,
  int height = 1080,
  String title = 'Interstellar',
  String? description,
}) => StremioStream(
  addon: addon.id,
  addonName: addon.name,
  url: 'https://cdn.test/k3y/$provider$height${title.hashCode}.mkv',
  name: provider == null ? '${height}p' : '$provider ${height}p',
  title: title,
  description: description,
);

/// The numbers of the links that [text] leaves in [panel].
Set<int> _found(Panel panel, String text) {
  panel.filters = panel.filters.searching(text);
  return {for (final rows in rowsOf(panel.show()).values) ...rows};
}

/// The words on the names' chips, the one that is on in brackets.
List<String> _names(Panel panel) => [
  for (final name in panel.show().names)
    name.selected ? '[${name.label}]' : name.label,
];

void main() {
  setUpAll(loadAppTestFonts);

  group('it finds a link', () {
    late final panel = Panel()
      ..links = [
        SourceLink.stremio(
          1,
          _stream(_lumentrio, title: 'Interstellar.2014.REMUX.DV-GROUP'),
        ),
        SourceLink.stremio(
          2,
          _stream(_bridge, provider: 'LyraMovies', height: 720),
        ),
        SourceLink.stremio(
          3,
          _stream(
            _bridge,
            height: 2160,
            title: 'DTS+Atmos (5.1) गेम्स',
            description: 'Dual Audio',
          ),
        ),
        scraperLink(4, name: 'MovieUrn', height: 480),
      ];

    test('by who found it, and by the provider inside an add-on', () {
      expect(_found(panel, 'lumentrio'), {1});
      expect(_found(panel, 'BRIDGE'), {2, 3});
      expect(_found(panel, 'lyra'), {2});
      expect(_found(panel, 'movieurn'), {4});
    });

    test('by its quality, in each way of saying it', () {
      expect(_found(panel, '4k'), {3});
      expect(_found(panel, '2160p'), {3});
      expect(_found(panel, '1080'), {1});
      expect(_found(panel, '480p'), {4});
    });

    test('by what it says of itself, also what its row has no room for', () {
      expect(_found(panel, 'remux'), {1});
      expect(_found(panel, 'dual audio'), {3});
    });

    test('by all the words, in any order, with any room between them', () {
      expect(_found(panel, '720 bridge'), {2});
      expect(_found(panel, '  bridge \t 720p '), {2});
      expect(_found(panel, 'lumentrio 720'), isEmpty);
    });

    test('by the letters as they stand: a "+", a "(" and a "." are no '
        'pattern', () {
      expect(_found(panel, 'dts+'), {3});
      expect(_found(panel, '(5.1'), {3});
      expect(_found(panel, 'dts.atmos'), isEmpty);
    });

    test('in Hindi, also by the first letters of a word', () {
      expect(_found(panel, 'गेम्स'), {3});
      expect(_found(panel, 'गेम'), {3});
    });

    test('and with nothing typed every link', () {
      expect(_found(panel, ''), {1, 2, 3, 4});
      expect(_found(panel, '   '), {1, 2, 3, 4});
    });
  });

  test('a height that a test finds counts from then on', () {
    final panel = nuvioPanel()
      ..links = [scraperLink(1, height: null), scraperLink(2, height: 720)];
    expect(_found(panel, '1080p'), isEmpty);
    panel.tests = {1: tested(LinkTestOutcome.works, height: 1080)};
    expect(_found(panel, '1080p'), {1});
  });

  group('it narrows the list as a chip does', () {
    test('what a pick gives, the counts and the order to test in follow it, '
        'with the chips', () {
      final panel = stremioPanel()
        ..links = [
          addonLink(1, height: 2160, release: 'Alpha'),
          addonLink(2, height: 1080, release: 'Beta'),
          addonLink(3, height: 720, release: 'Beta'),
          addonLink(4, height: 480, release: 'Alpha Beta'),
        ];
      expect(_found(panel, 'beta'), {2, 3, 4});
      expect(panel.order, [2, 3, 4, 1]);
      final pick = panel.maker.pick(3)!;
      expect([for (final link in pick.links) link.id], [3, 2, 4]);
      expect(panel.maker.pick(1), isNull);
      panel.press(['1080p']);
      expect(rowsOf(panel.show()), {
        'top': [2],
      });
    });

    test('new links that match come in while it stands', () {
      final panel = stremioPanel()..links = [addonLink(1, release: 'Alpha')];
      expect(_found(panel, 'beta'), isEmpty);
      panel.links = [...panel.links, addonLink(2, release: 'Beta')];
      expect(rowsOf(panel.show()), {
        'top': [2],
      });
    });

    test('and with nothing left it says so; what helps is to empty it, and it '
        'stays open', () {
      final panel = stremioPanel()..links = [addonLink(1)];
      expect(_found(panel, 'nobody'), isEmpty);
      expect(
        panel.show().empty,
        const SourcesEmpty(
          SourcesEmptyCause.filtered,
          'No sources match the current filters.',
          [SourcesOffer.clearFilters],
        ),
      );
      panel.press(['1080p']);
      panel.filters = panel.filters.cleared;
      expect(rowsOf(panel.show()), {
        'top': [1],
      });
      expect(panel.show().isSearching, isTrue);
      expect(chipsOf(panel.show()), ['1080p+']);
      panel.filters = panel.filters.searching(null).cleared;
      expect(panel.show().isSearching, isFalse);
    });

    test('it is there once a link is, and an open one stays without any', () {
      final panel = stremioPanel()..gathering = true;
      expect(panel.show().canSearch, isFalse);
      panel.links = [addonLink(1)];
      expect(panel.show().canSearch, isTrue);
      panel
        ..filters = panel.filters.searching('alpha')
        ..links = const [];
      expect(panel.show().canSearch, isTrue);
      expect(panel.show().isSearching, isTrue);
      expect(panel.filters.search, 'alpha');
    });
  });

  group('the names', () {
    test(
      'are the add-ons and the providers inside them, A to Z, each once',
      () {
        final panel = Panel()
          ..links = [
            SourceLink.stremio(1, _stream(_lumentrio)),
            SourceLink.stremio(2, _stream(_bridge, provider: 'LyraMovies')),
            SourceLink.stremio(3, _stream(_bridge, provider: 'MovieUrn')),
            SourceLink.stremio(4, _stream(_bridge, provider: 'MovieUrn')),
            scraperLink(5, name: 'A scraper'),
          ];
        expect(_names(panel), isEmpty);
        panel.filters = panel.filters.searching('');
        expect(_names(panel), [
          'Bridge',
          'Lumentrio',
          'LyraMovies',
          'MovieUrn',
        ]);
        // They are a way out too, so what is typed hides none.
        panel.filters = panel.filters.searching('lyra');
        expect(_names(panel), [
          'Bridge',
          'Lumentrio',
          'LyraMovies',
          'MovieUrn',
        ]);
      },
    );

    test('one is on when it is what is searched for, and not when it is a '
        'part of that', () {
      final box = stremioAddon('https://m.test/manifest.json', 'Box');
      final boxes = stremioAddon('https://n.test/manifest.json', 'Box Office');
      final panel = stremioPanel()
        ..links = [addonLink(1, by: box), addonLink(2, by: boxes)];
      expect(_found(panel, 'box'), {1, 2});
      expect(_names(panel), ['[Box]', 'Box Office']);
      expect(_found(panel, 'Box Office '), {2});
      expect(_names(panel), ['Box', '[Box Office]']);
    });

    test('with scrapers alone there are none: each has its chip already', () {
      final panel = nuvioPanel()..links = [scraperLink(1)];
      panel.filters = panel.filters.searching('');
      expect(_names(panel), isEmpty);
    });
  });

  test('with 300 links the text of each is put together once, at the first '
      'letter, and no row is made again', () {
    final panel = Panel()
      ..links = [
        for (var id = 0; id < 300; id++)
          id.isEven ? addonLink(id) : scraperLink(id),
      ];
    panel.show();
    panel.filters = panel.filters.searching('');
    panel.show();
    expect(panel.maker.debugTexts, 0);
    final rankings = panel.maker.debugRankings;
    panel.filters = panel.filters.searching('r');
    panel.show();
    expect(panel.maker.debugTexts, 300);
    panel.filters = panel.filters.searching('release 1');
    panel.show();
    final rows = panel.maker.debugRows;
    panel.filters = panel.filters.searching('release 12');
    panel.show();
    expect(panel.maker.debugTexts, 300);
    expect(panel.maker.debugRankings, rankings);
    expect(panel.maker.debugRows, rows);
  });

  /// A panel with links of two add-ons, one of them with two providers.
  Future<PanelPage> filled(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.tv,
    Locale? locale,
    bool? byKey,
  }) async {
    final page = await openPanel(
      tester,
      preset: preset,
      locale: locale,
      byKey: byKey,
    );
    await page.addons(
      {_lumentrio: linked, _bridge: linked},
      [
        _stream(_lumentrio, height: 2160),
        _stream(_lumentrio, height: 480),
        _stream(_bridge, provider: 'LyraMovies'),
        _stream(_bridge, provider: 'MovieUrn', height: 720),
      ],
    );
    await page.settle();
    return page;
  }

  Finder cards() => find.byType(SourceCard);
  bool isKeyboardUp(WidgetTester tester) => tester.testTextInput.isVisible;

  group('with a finger', () {
    testWidgets('the button opens the field with the keyboard, and one letter '
        'makes one view', (tester) async {
      final page = await openPanel(tester, preset: _phone);
      expect(findStop('sources-search'), findsNothing);
      final refresh = tester.getRect(findStop('sources-refresh'));
      await page.addons({_lumentrio: linked}, [_stream(_lumentrio)]);
      await page.settle();
      // The button that comes moves none that is there.
      expect(tester.getRect(findStop('sources-refresh')), refresh);
      expect(find.byMaterialTooltip('Search sources'), findsOneWidget);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsOneWidget);
      expect(isKeyboardUp(tester), isTrue);
      expect(find.byMaterialTooltip('Close search'), findsOneWidget);
      final made = page.controller.debugViews;
      await tester.enterText(find.byType(NfTextField), 'x');
      await tester.pumpAndSettle();
      expect(page.controller.debugViews, made + 1);
      expect(cards(), findsNothing);
      expect(
        find.text('No sources match the current filters.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('x'), findsNothing);
      expect(find.byType(NfTextField), findsOneWidget);
      expect(cards(), findsOneWidget);
    });

    testWidgets('Close search puts the field and the keyboard away, and every '
        'link is there again', (tester) async {
      await filled(tester, preset: _phone);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(NfTextField), 'lyra');
      await tester.pumpAndSettle();
      expect(cards(), findsOneWidget);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsNothing);
      expect(isKeyboardUp(tester), isFalse);
      expect(cards(), findsWidgets);
      // It opens empty.
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      expect(find.text('lyra'), findsNothing);
    });

    testWidgets('a name fills the field, and empties it again', (tester) async {
      await filled(tester, preset: _phone);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      final name = findStop('sources-search-chip.movieurn');
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NfTextField, 'MovieUrn'), findsOneWidget);
      expect(cards(), findsOneWidget);
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NfTextField, 'MovieUrn'), findsNothing);
      expect(find.byType(NfTextField), findsOneWidget);
    });

    testWidgets('Refresh keeps it, over the links that come then', (
      tester,
    ) async {
      final page = await filled(tester, preset: _phone);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(NfTextField), 'lyra');
      await tester.pumpAndSettle();
      await tester.tap(findStop('sources-refresh'));
      await page.settle();
      expect(find.widgetWithText(NfTextField, 'lyra'), findsOneWidget);
      await page.addons(
        {_lumentrio: linked, _bridge: linked},
        [_stream(_lumentrio), _stream(_bridge, provider: 'LyraMovies')],
      );
      await page.settle();
      expect(cards(), findsOneWidget);
    });

    for (final (preset, keyboard) in [
      (_phone, 336.0),
      (FormFactorPreset.phoneLandscape, 200.0),
      (FormFactorPreset.tabletLandscape, 400.0),
    ]) {
      testWidgets('${preset.name}: over the keyboard the field and a link are '
          'in view, and the field keeps it', (tester) async {
        await filled(tester, preset: preset);
        await tester.tap(findStop('sources-details'));
        await tester.pumpAndSettle();
        expect(findStop('sources-details-copy'), findsOneWidget);
        await tester.tap(findStop('sources-search'));
        await tester.pumpAndSettle();
        // It comes up over some frames.
        for (final share in const [0.3, 0.7, 1.0]) {
          tester.view.viewInsets = FakeViewPadding(
            bottom: keyboard * share * tester.view.devicePixelRatio,
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final height =
            tester.view.physicalSize.height / tester.view.devicePixelRatio;
        final list = tester.getRect(find.byType(SourceList));
        expect(list.bottom, lessThanOrEqualTo(height - keyboard));
        final field = tester.getRect(find.byType(NfTextField));
        expect(field.top, greaterThanOrEqualTo(list.top));
        final card = tester.getRect(cards().first);
        expect(field.bottom, lessThan(card.top));
        expect(card.intersect(list).height, greaterThanOrEqualTo(48));
        // The chips and Details over the field have made room for them.
        expect(field.top - list.top, lessThan(16));
        expect(find.text('1080p+'), findsNothing);
        expect(findStop('sources-details-copy'), findsNothing);
        expect(isKeyboardUp(tester), isTrue);
        await tester.enterText(find.byType(NfTextField), 'lyra');
        await tester.pumpAndSettle();
        expect(cards(), findsOneWidget);
        // The keyboard goes, and all of the panel is there again.
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();
        expect(find.text('Stremio Sources').hitTestable(), findsOneWidget);
        expect(find.widgetWithText(NfTextField, 'lyra'), findsOneWidget);
        expect(find.text('1080p+'), findsOneWidget);
      });
    }
  });

  // What the keyboard of a phone held on its side leaves is a line or two.
  for (final (size, keyboard) in const [
    (Size(640, 360), 220.0),
    (Size(844, 390), 219.0),
    (Size(914, 411), 261.0),
  ]) {
    testWidgets('$size over a keyboard of $keyboard: what the search finds is '
        'counted beside the field', (tester) async {
      await filled(tester, preset: FormFactorPreset.phoneLandscape);
      tester.view.physicalSize = size * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      expect(find.text('4 sources'), findsNothing);
      tester.view.viewInsets = FakeViewPadding(
        bottom: keyboard * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final field = tester.getRect(find.byType(NfTextField));
      expect(field.bottom, lessThan(size.height - keyboard));
      final count = tester.getRect(find.text('4 sources').hitTestable());
      expect(count.left, greaterThan(field.right));
      expect(count.center.dy, moreOrLessEquals(field.center.dy, epsilon: 1));
      await tester.enterText(find.byType(NfTextField), 'lyra');
      await tester.pumpAndSettle();
      expect(find.text('1 source').hitTestable(), findsOneWidget);
      expect(isKeyboardUp(tester), isTrue);
      await tester.enterText(find.byType(NfTextField), 'nothing has this');
      await tester.pumpAndSettle();
      expect(find.text('0 sources').hitTestable(), findsOneWidget);
    });
  }

  group('with a remote', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets('${locale.languageCode}: the walk goes one line at a time '
          'past the chips, the field and its names', (tester) async {
        await filled(tester, locale: locale);
        final first = focusedStopId()!;
        final toEnd = locale.languageCode == 'ar' ? 'L' : 'R';
        await keys(tester, 'UUU');
        expectFocus('sources-search');
        await keys(tester, 'O');
        expectFocus('sources-search-field');
        await keys(tester, 'D');
        expectFocus('sources-search-chip.bridge');
        await keys(tester, 'D');
        expectFocus(first);
        await keys(tester, 'U');
        expectFocus('sources-search-chip.bridge');
        await keys(tester, toEnd);
        expectFocus('sources-search-chip.lumentrio');
        await keys(tester, 'U');
        expectFocus('sources-search-field');
        await keys(tester, 'U');
        expect(focusedStopId(), startsWith('sources-chip.'));
        await keys(tester, 'U');
        expectFocus('sources-details');
        await keys(tester, 'D');
        expect(focusedStopId(), startsWith('sources-chip.'));
        await keys(tester, 'D');
        expectFocus('sources-search-field');
      });
    }

    testWidgets('a name narrows the list with the focus on it, and Close '
        'search gives the button the focus', (tester) async {
      final page = await filled(tester);
      await keys(tester, 'UUUOD');
      await keys(tester, 'RRRO');
      expectFocus('sources-search-chip.movieurn');
      expect(cards(), findsOneWidget);
      // The × is beside the field.
      await keys(tester, 'U');
      expectFocus('sources-search-field');
      await keys(tester, 'R');
      expectFocus('sources-search-field.clear');
      await keys(tester, 'O');
      expectFocus('sources-search-field');
      expect(cards(), findsWidgets);
      await keys(tester, 'UUU');
      expectFocus('sources-search');
      await keys(tester, 'O');
      expectFocus('sources-search');
      expect(find.byType(NfTextField), findsNothing);
      await keys(tester, 'B');
      expect(page.picks, [null]);
    });

    testWidgets("the system's keyboard lies over the panel, which stays as it "
        'is', (tester) async {
      await filled(tester);
      await keys(tester, 'UUUODU');
      expectFocus('sources-search-field');
      final list = tester.getRect(find.byType(SourceList));
      addTearDown(tester.view.resetViewInsets);
      for (final height in const [260.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(
          bottom: height * tester.view.devicePixelRatio,
        );
        await tester.pumpAndSettle();
        // The field loses the focus to the keyboard, and gets it back.
        await keys(tester, 'DU');
        expectFocus('sources-search-field');
        expect(find.text('1080p+'), findsOneWidget, reason: '$height');
        expect(tester.getRect(find.byType(SourceList)), list);
      }
    });

    testWidgets('Back closes the panel, with a search too', (tester) async {
      final page = await filled(tester);
      await keys(tester, 'UUUOD');
      await keys(tester, 'O');
      await keys(tester, 'B');
      expect(page.picks, [null]);
      expectFocus('opener');
    });
  });

  group('with a keyboard', () {
    Future<void> esc(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    testWidgets('Esc puts a search with a text away, and then closes the '
        'panel', (tester) async {
      final page = await filled(tester, preset: _desktop, byKey: true);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(NfTextField), 'lyra');
      await tester.pumpAndSettle();
      expect(cards(), findsOneWidget);
      await esc(tester);
      expect(page.picks, isEmpty);
      expect(find.byType(NfTextField), findsNothing);
      expect(cards(), findsWidgets);
      await esc(tester);
      if (page.picks.isEmpty) await esc(tester);
      expect(page.picks, [null]);
    });

    testWidgets('Esc closes the panel at once where nothing is typed', (
      tester,
    ) async {
      final page = await filled(tester, preset: _desktop, byKey: true);
      await tester.tap(findStop('sources-search'));
      await tester.pumpAndSettle();
      await esc(tester);
      expect(page.picks, [null]);
    });

    testWidgets('the focus stays on the button that has it as the search comes '
        'before it', (tester) async {
      final page = await openPanel(tester, preset: _desktop, byKey: true);
      expectFocus('sources-refresh');
      // A key, so that the first link does not take the focus.
      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await page.addons({_lumentrio: linked}, [_stream(_lumentrio)]);
      await page.settle();
      expect(findStop('sources-search'), findsOneWidget);
      expectFocus('sources-refresh');
    });
  });
}
