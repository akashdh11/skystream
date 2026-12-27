// Search's provider picker, showSearchProviderPicker (plan 3I, decision 3; plan
// 3G, Rulings 3G-14 and 3G-60; M11), opened from the bar's provider pill:
//
// - All providers first, the chosen one right under it, then the others as the
//   controller gives them, in source order, every row with a second line: how
//   many providers there are, or the system's name and the plugin's, or a
//   SkyStream one's repository's; the checked row has focus, and the list opens
//   at its top however many there are.
// - Its field filters the providers by the title words (`titleMatches`), and
//   All providers shows only while it is blank.
// - A pick asks one provider, or all; Esc, Back and a tap outside change
//   nothing.
//
// Every address is synthetic. The goldens skip off Linux (skipGoldens); the
// Ubuntu VM draws them.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        NfDialogSurface,
        NfMenuRow,
        NfSheetSurface,
        NfTextField,
        NfTvPanelSurface;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press, skipGoldens, stopNode;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/features/search/presentation/search_bar.dart';
import 'package:skystream/features/search/presentation/search_picker.dart';

import '../../support/app_golden.dart';
import '../../support/search_fakes.dart';
import 'support/search_bar_support.dart';

/// Opens the picker with a tap on the provider pill.
Future<void> _open(WidgetTester tester) async {
  await tester.tap(findStop('search-provider'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppTestFonts);

  final zeta = skyEntry('com.zeta', name: 'Zeta');
  final nimbus = csEntry('Nimbus');
  final beta = addonEntry('beta.test');

  testWidgets('All providers first, then the providers in source order with '
      'their systems; opened again the chosen one stands right under All '
      'providers, checked and with focus', (tester) async {
    final told = await pumpSearchBar(
      tester,
      views: Stream.value(viewOf([zeta, nimbus, beta, nuvioEntry])),
      preset: FormFactorPreset.desktop,
    );
    await _open(tester);
    expect(find.byType(NfDialogSurface), findsOne);
    expect(find.text('Choose provider'), findsOne);
    // The view's order, never by name, each captioned with its system.
    expect(pickerLabels(tester), [
      'All providers',
      'Zeta',
      'Nimbus',
      'beta.test',
      'Nuvio',
    ]);
    // Nuvio's own row says what is inside: its system's name is its own.
    expect(
      [for (final row in pickerRows(tester)) row.caption],
      [
        '4 providers',
        'SkyStream',
        'CloudStream',
        'Stremio',
        'Scrapers that find sources',
      ],
    );
    expect(pickerRows(tester).every((row) => row.oneLine), isTrue);
    expect(pickerChecked(tester), ['All providers']);
    expectFocus('search-picker.0');
    expect(told.providers, isEmpty, reason: 'opening it chooses nothing');

    await tester.tap(pickerRow(3));
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsNothing);
    expect(told.providers, ['beta.test']);
    expect(pillLabel(tester, 'search-provider'), 'Only beta.test');

    await _open(tester);
    expect(pickerLabels(tester), [
      'All providers',
      'beta.test',
      'Zeta',
      'Nimbus',
      'Nuvio',
    ]);
    expect(pickerChecked(tester), ['beta.test']);
    expectFocus('search-picker.1');

    // All of them again.
    await tester.tap(pickerRow(0));
    await tester.pumpAndSettle();
    expect(told.providers, ['beta.test', null]);
    expect(pillLabel(tester, 'search-provider'), 'All providers');
    expect(barState(tester).choice, const SearchChoice());
  });

  testWidgets('the field keeps the providers whose names have its words at a '
      "word's start, and All providers only while it is blank", (tester) async {
    await pumpSearchBar(
      tester,
      views: Stream.value(viewOf([zeta, nimbus, beta])),
      preset: FormFactorPreset.desktop,
    );
    barController(tester).chooseProvider(nimbus);
    await tester.pump();
    await _open(tester);
    final all = ['All providers', 'Nimbus', 'Zeta', 'beta.test'];
    expect(pickerLabels(tester), all);

    await tester.enterText(pickerField, 'NÍM');
    await tester.pump();
    expect(pickerLabels(tester), ['Nimbus']);
    expect(findStop('search-picker.0'), findsOne);
    expect(pickerChecked(tester), ['Nimbus']);
    // With none left the list says so, in place of rows.
    final empty = find.descendant(
      of: pickerList,
      matching: find.text('No provider matches'),
    );
    expect(empty, findsNothing);
    for (final text in ['bus', 'all']) {
      await tester.enterText(pickerField, text);
      await tester.pump();
      expect(pickerLabels(tester), isEmpty, reason: text);
      expect(empty, findsOne, reason: text);
    }
    await tester.enterText(pickerField, 'TEST');
    await tester.pump();
    expect(pickerLabels(tester), ['beta.test']);
    expect(empty, findsNothing);
    await tester.enterText(pickerField, ' ');
    await tester.pump();
    expect(pickerLabels(tester), all);
  });

  testWidgets('Esc, a tap outside and Back change nothing', (tester) async {
    final told = await pumpSearchBar(
      tester,
      views: Stream.value(viewOf([zeta, nimbus])),
      preset: FormFactorPreset.desktop,
    );
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsNothing);
    await _open(tester);
    expect(find.byType(NfDialogSurface), findsOne);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsNothing);
    expect(told.providers, isEmpty);

    final phone = await pumpSearchBar(
      tester,
      views: Stream.value(viewOf([zeta, nimbus])),
    );
    await _open(tester);
    expect(find.byType(NfSheetSurface), findsOne);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(phone.providers, isEmpty);
    expect(barState(tester).choice, const SearchChoice());
  });

  testWidgets('a long list opens at its top on the chosen provider, and on a '
      'TV the way back to all is one press and OK', (tester) async {
    final many = [
      for (var n = 1; n <= 30; n++)
        skyEntry('com.p$n', name: 'Provider ${'$n'.padLeft(2, '0')}'),
    ];
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      final told = await pumpSearchBar(
        tester,
        views: Stream.value(viewOf(many)),
        preset: preset,
      );
      barController(tester).chooseProvider(many[24]);
      await tester.pump();
      told.providers.clear();
      if (preset.isTv) {
        // With the remote, which leaves focus on the pill.
        stopNode('search-provider')!.requestFocus();
        await tester.pump();
        await press(tester, 'O');
        await tester.pumpAndSettle();
      } else {
        await _open(tester);
      }
      final list = tester.state<ScrollableState>(
        find.descendant(of: pickerList, matching: find.byType(Scrollable)),
      );
      expect(list.position.pixels, 0, reason: preset.name);
      expect(pickerLabels(tester).take(3), [
        'All providers',
        'Provider 25',
        'Provider 01',
      ], reason: preset.name);
      expect(pickerChecked(tester), ['Provider 25'], reason: preset.name);
      // The panel at the side of a TV has no outlines.
      final field = tester.widget<NfTextField>(
        find.byWidgetPredicate(
          (widget) =>
              widget is NfTextField && widget.hint == 'Search providers',
        ),
      );
      expect(field.filled, preset.isTv, reason: preset.name);
      expectFocus('search-picker.1');
      if (preset != FormFactorPreset.tv) continue;
      expect(find.byType(NfTvPanelSurface), findsOne);
      await press(tester, 'U');
      expectFocus('search-picker.0');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(told.providers, [null]);
      expectFocus('search-provider');
    }
  });

  testWidgets("the caption names an entry's plugin after its system, where the "
      'two names differ (plan 3I, decision 16), else its repository, '
      'and is heard with the row', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSearchBar(
      tester,
      views: Stream.value(
        viewOf([
          skyEntry('com.nimbus', sub: 'kids', pluginName: 'Nimbus'),
          csEntry('Atlas', provider: 'Nova', pluginName: 'Atlas'),
          csEntry('Nova', provider: 'Nova'),
          skyEntry('Zeta', repositoryName: 'Synthetic Repo'),
        ]),
      ),
    );
    await _open(tester);
    // The names stand isolated: they are foreign text.
    expect(
      [for (final row in pickerRows(tester).skip(1)) row.caption],
      [
        'SkyStream · \u2068Nimbus\u2069',
        'CloudStream · \u2068Atlas\u2069',
        'CloudStream',
        'SkyStream · \u2068Synthetic Repo\u2069',
      ],
    );
    expect(
      tester.getSemantics(pickerRow(4)),
      isSemantics(label: 'Zeta, SkyStream · \u2068Synthetic Repo\u2069'),
    );
    semantics.dispose();
  });

  testWidgets("it lists the view state's providers and leaves nothing out "
      "itself: Nuvio's entry is absent while the controller leaves it out for "
      'want of a key', (tester) async {
    final sources = FakeSearchSources()..canSearchTmdb = false;
    final told = await pumpSearchBar(
      tester,
      sources: sources,
      views: Stream.value(viewOf([zeta, nuvioEntry, nimbus])),
      preset: FormFactorPreset.desktop,
    );
    await _open(tester);
    expect(pickerLabels(tester), ['All providers', 'Zeta', 'Nimbus']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // With a key the controller lists it, and the picker with it, where the
    // view has it.
    sources.canSearchTmdb = true;
    await tester.enterText(barField, 'd');
    await tester.pump();
    await _open(tester);
    expect(pickerLabels(tester), ['All providers', 'Zeta', 'Nuvio', 'Nimbus']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // It lists what it is given, and answers the pick, choosing nothing itself.
    Future<SearchProviderPick?> ask({String? current}) =>
        showSearchProviderPicker(
          tester.element(find.byType(SearchQueryBar)),
          providers: [zeta, nuvioEntry],
          current: current,
        );
    final one = ask(current: kNuvioSectionId);
    await tester.pumpAndSettle();
    expect(pickerLabels(tester), ['All providers', 'Nuvio', 'Zeta']);
    expect(pickerChecked(tester), ['Nuvio']);
    await tester.tap(pickerRow(2));
    await tester.pumpAndSettle();
    expect(await one, (provider: zeta));
    // One that isn't listed, as while its plugin loads: no row is checked.
    final gone = ask(current: 'skystream:com.gone');
    await tester.pumpAndSettle();
    expect(pickerChecked(tester), isEmpty);
    expectFocus('search-picker.0');
    await tester.tap(pickerRow(0));
    await tester.pumpAndSettle();
    expect(await gone, (provider: null));
    final dismissed = ask();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await dismissed, isNull);
    expect(told.providers, isEmpty);
  });

  // -- Goldens -----------------------------------------------------------------

  // Opened from the pill, one provider chosen. Right to left is Arabic (1E
  // Ruling 30).
  for (final (preset, dir, locale) in [
    (FormFactorPreset.phonePortrait, 'ltr', null),
    (FormFactorPreset.desktop, 'ltr', null),
    (FormFactorPreset.desktop, 'rtl', const Locale('ar')),
    (FormFactorPreset.tv, 'ltr', null),
  ]) {
    testWidgets('golden: search picker, ${preset.name}, $dir', (tester) async {
      await pumpSearchBar(
        tester,
        views: Stream.value(viewOf([zeta, nimbus, beta])),
        preset: preset,
        locale: locale,
      );
      barController(tester).chooseProvider(nimbus);
      await tester.pump();
      await _open(tester);
      expect(tester.widget<NfMenuRow>(pickerRow(1)).selected, isTrue);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/search_picker_${preset.name}_$dir.png'),
      );
    }, skip: skipGoldens);
  }
}
