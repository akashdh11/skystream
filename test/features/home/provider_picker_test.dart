// Plan 3E (Task 3E-4; Rulings 3E-10, 3E-12, 3E-14 and 3E-15; M7, M18 and I4's
// other half; Ruling 3D-42(a)): the provider pill's picker,
// showProviderPicker, the opener Home's screen takes by default.
//
// - What it is: titled Choose provider and subtitled Home shows one provider
//   at a time, a sheet on a phone, the 560 dialog on a tablet and a desktop
//   and the 360 side panel on a TV; a search field over one lazy list of rows
//   listRow2 apart, None and then the providers by name, with Manage
//   extensions fixed under it (plan 3I, Task 3I-4). The chips by kind, and
//   the shape for little room, are in provider_picker_kinds_test.dart.
// - What it does: only a ready row can be chosen; it watches the view while
//   it is open (M7), so an entry that turns ready is enabled in place; it
//   answers a ProviderPick, or null when dismissed, and writes nothing, as
//   Home's controller does that; Back and Esc close it, and focus goes back
//   to the pill.
// - Plan 3E, Task 3E-5: a long name keeps to one line at 200 % text, cut and
//   heard whole (Ruling 3E-39(a)); a view that comes after the picker opened
//   brings the chosen row into view and focus, once (Ruling 3E-39(b)); two
//   picks in one frame, a search's return to the top, rows keyed across a
//   view's changes on a TV, and the TV's goldens opened by OK (Ruling 3E-40).
// - Most cases open it from a page of their own, which watches the view as
//   Home's controller listens to it, over a view the case gives on a stream
//   (support/provider_picker_pump.dart). The cases from Home pump HomeScreen with no opener of its own,
//   over homeScreenOverrides (Task 3E-2b), whose choice notes each choice
//   made (FixedHomeChoice). Home's state lands a microtask after a change
//   (Ruling 3E-35).
// - Right to left is Arabic (1E Ruling 30). Reduce Motion and 200 % text have
//   their cases. The goldens skip off Linux (skipGoldens); the kit-goldens
//   workflow and the Ubuntu VM draw them, and none is committed.
//
// Every package, provider and plugin is made up.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        NfButton,
        NfDialogSurface,
        NfMenuRow,
        NfPickerPill,
        NfSheetSurface,
        NfTokens,
        NfTvPanelSurface,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, SettingsPage;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        press,
        skipGoldens,
        stopNode,
        tabTo;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart' show HomeFeedState;
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/home.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../common/home/support/home_fakes.dart'
    show alphaBase, alphaSub, homeCs;
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';
import 'support/provider_picker_pump.dart';

final _l10n = AppLocalizationsEn();

/// Home as a case pumped it, its pill and its buttons opening the picker.
final class _Home {
  _Home(this.tester, this.navigator);

  final WidgetTester tester;

  final FakeNavigator navigator;

  /// Home's choice, which notes each choice made through it.
  FixedHomeChoice get choice => ProviderScope.containerOf(
    tester.element(find.byType(HomeScreen)),
    listen: false,
  ).read(homeChoiceProvider.notifier) as FixedHomeChoice;
}

/// Pumps Home as the shell hosts it, with no opener of its own, laid out like
/// [preset], in the state [choice], a view listing [providers] and [feed]
/// make, with Continue watching known and empty; then lets the microtasks
/// run.
Future<_Home> _pumpHome(
  WidgetTester tester, {
  required List<HomeProvider> providers,
  HomeChoiceState choice = const HomeUnchosen(),
  HomeFeedState? feed,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  ProviderKind? pickerKind,
}) async {
  final navigator = FakeNavigator();
  await pumpAppScreen(
    tester,
    // The app's artwork scope, whose cache never answers: Home's rails draw
    // their cards' posters through it (Task 3E-7).
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: const HomeScreen(),
    ),
    preset: preset,
    locale: locale,
    overrides: homeScreenOverrides(
      choice: choice,
      view: AsyncData(HomeProviders(providers)),
      feed: feed,
      continueWatching: const [],
      navigator: navigator,
      pickerKind: pickerKind,
    ),
  );
  await tester.pump();
  return _Home(tester, navigator);
}

/// [entry], ready, at its plugin's first registration: the same id and name.
HomeProvider _readied(HomeProvider entry) => HomeProvider(
  id: entry.id,
  plugin: entry.plugin,
  name: entry.name,
  registration: '1',
  state: SearchableState.ready,
);

/// Lets Home's state land after a change, a microtask on, and draws the
/// frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Puts focus on Manage extensions, as a mouse's press or a long way down would.
Future<void> _focusManage(WidgetTester tester) async {
  final list = tester.element(pickerList);
  FocusEngine.of(list)
      .focusStop(FocusMemory.routeKeyOf(list), 'home-picker.manage');
  await tester.pumpAndSettle();
  expectFocus('home-picker.manage');
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('it is titled Choose provider, subtitled Home shows one provider '
      'at a time: a sheet on a phone, the 560 dialog on a tablet and a '
      'desktop, the 360 side panel on a TV', (tester) async {
    for (final (preset, surface, width) in <(FormFactorPreset, Type, double)>[
      (FormFactorPreset.phonePortrait, NfSheetSurface, 390),
      (FormFactorPreset.tabletPortrait, NfDialogSurface, 560),
      (FormFactorPreset.desktop, NfDialogSurface, 560),
      (FormFactorPreset.tv, NfTvPanelSurface, 360),
    ]) {
      await pumpPicker(tester, providers: [alphaBase], preset: preset);
      final reason = preset.name;
      final picker = find.byType(surface);
      expect(picker, findsOneWidget, reason: reason);
      expect(tester.getSize(picker).width, width, reason: reason);
      for (final text in [
        'Choose provider',
        'Home shows one provider at a time',
        // The search field's hint, while it is empty.
        'Search providers',
      ]) {
        expect(
          find.descendant(of: picker, matching: find.text(text)),
          findsOneWidget,
          reason: '$reason: $text',
        );
      }
      expect(
        find.descendant(of: picker, matching: findStop('home-picker-search')),
        findsOneWidget,
        reason: reason,
      );
    }
  });

  testWidgets('None comes first, captioned Show nothing on Home, then the '
      'providers by name, then Manage extensions', (tester) async {
    // Listed out of order and in either case: by name, case aside.
    await pumpPicker(
      tester,
      providers: [
        pickerBase('gamma'),
        pickerBase('Beta'),
        pickerBase('alpha'),
        pickerBase('Delta'),
      ],
    );
    final rows = pickerRows(tester);
    expect(
      [for (final row in rows) row.label],
      ['None', 'alpha', 'Beta', 'Delta', 'gamma', _l10n.manageExtensions],
    );
    expect(
      [for (final row in rows) row.caption],
      [
        'Show nothing on Home',
        for (var i = 0; i < 4; i++) 'SkyStream',
        // An action under the list, not one of its rows.
        null,
      ],
    );
    expect(
      [for (final row in rows) row.stopId],
      [
        'home-picker.none',
        'home-picker.0',
        'home-picker.1',
        'home-picker.2',
        'home-picker.3',
        'home-picker.manage',
      ],
    );
    // On screen in that order, top down.
    final tops = [
      for (final row in rows) tester.getRect(find.byWidget(row)).top,
    ];
    expect(tops, [...tops]..sort());
  });

  testWidgets("every provider is captioned with its system, and its plugin's "
      "name where that is another, else a SkyStream one's repository's; "
      "a pending entry Loading, a failed one It couldn't load", (tester) async {
    await pumpPicker(
      tester,
      providers: [
        alphaBase,
        alphaSub,
        homeCs,
        pickerBase('Beta', repository: 'Synthetic Repo'),
        pickerCs('Nova', plugin: 'Atlas'),
        pickerPlugin('Orbit', SearchableState.pending),
        pickerPlugin('Nimbus', SearchableState.failed),
        // Why a row can't be chosen comes before its system.
        pickerCsPlugin('Lumen', SearchableState.failed),
        pickerCsPlugin('Kite', SearchableState.pending),
      ],
      // High enough to build every row, the last just out of view.
      preset: FormFactorPreset.desktop,
    );
    expect(
      {
        for (final row in tester.widgetList<NfMenuRow>(
          find.byType(NfMenuRow, skipOffstage: false),
        ))
          row.label: row.caption,
      },
      {
        'None': 'Show nothing on Home',
        // The others' names stand isolated: they are foreign text.
        'Alpha': 'SkyStream',
        'Alpha One': 'SkyStream · \u2068Alpha\u2069',
        'Beta': 'SkyStream · \u2068Synthetic Repo\u2069',
        'Home Provider': 'CloudStream',
        'Kite': 'Loading…',
        'Lumen': "It couldn't load",
        'Nimbus': "It couldn't load",
        'Nova': 'CloudStream · \u2068Atlas\u2069',
        'Orbit': 'Loading…',
        _l10n.manageExtensions: null,
      },
    );
  });

  testWidgets('every row has two lines and is listRow2 high, ready or not; '
      'Manage extensions stands under the list, behind a hairline', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      await pumpPicker(
        tester,
        providers: [
          alphaBase,
          alphaSub,
          homeCs,
          pickerPlugin('Orbit', SearchableState.pending),
        ],
        preset: preset,
      );
      final sizes = NfTokens.forDevice(preset.device).sizes;
      final list = tester.getRect(pickerList);
      // None, Alpha, Alpha One, Home Provider, Orbit, the first at the list's
      // top.
      for (final (index, stop) in [
        'home-picker.none',
        'home-picker.0',
        'home-picker.1',
        'home-picker.2',
        'home-picker.3',
      ].indexed) {
        final reason = '${preset.name} $stop';
        final rect = tester.getRect(pickerRow(stop));
        expect(rect.top, list.top + index * sizes.listRow2, reason: reason);
        expect(rect.height, sizes.listRow2, reason: reason);
      }
      expect(
        [for (final row in pickerRows(tester)) row.caption != null],
        [true, true, true, true, true, false],
        reason: preset.name,
      );
      final manage = tester.getRect(pickerRow('home-picker.manage'));
      expect(list.height, 5 * sizes.listRow2, reason: preset.name);
      expect(
        manage.top,
        moreOrLessEquals(list.bottom + sizes.hairline + 4),
        reason: preset.name,
      );
      expect(manage.height, sizes.menuRow, reason: preset.name);
    }
  });

  testWidgets('only a ready row can be chosen: a pending or failed row is '
      'disabled, and no stop on a TV', (tester) async {
    final providers = [
      alphaBase,
      pickerPlugin('Beta', SearchableState.pending),
      pickerPlugin('Delta', SearchableState.failed),
      pickerBase('Gamma'),
    ];
    final semantics = tester.ensureSemantics();
    try {
      // None, Alpha, Beta, Delta, Gamma and Manage Extensions: a tap on Beta
      // or Delta does nothing, and the picker stays open.
      final host = await pumpPicker(tester, providers: providers);
      for (final stop in ['home-picker.1', 'home-picker.2']) {
        expect(pickerRowOf(tester, stop).onPressed, isNull, reason: stop);
        expect(
          tester.getSemantics(pickerRow(stop)),
          isSemantics(
            hasEnabledState: true,
            isEnabled: false,
            isFocusable: false,
          ),
          reason: stop,
        );
        await tester.tap(pickerRow(stop), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(NfSheetSurface), findsOneWidget, reason: stop);
      }
      expect(host.answers, isEmpty);
      for (final stop in [
        'home-picker.none',
        'home-picker.0',
        'home-picker.3',
        'home-picker.manage',
      ]) {
        expect(pickerRowOf(tester, stop).onPressed, isNotNull, reason: stop);
      }
    } finally {
      semantics.dispose();
    }

    // On a TV the D-pad goes from Alpha to Gamma past them, and back, and
    // neither can take focus.
    await pumpPicker(
      tester,
      providers: providers,
      choice: HomeChosen(alphaBase.id),
      preset: FormFactorPreset.tv,
    );
    expectFocus('home-picker.0');
    await press(tester, 'D');
    expectFocus('home-picker.3');
    await press(tester, 'U');
    expectFocus('home-picker.0');
    for (final stop in ['home-picker.1', 'home-picker.2']) {
      expect(stopNode(stop)?.canRequestFocus ?? false, isFalse, reason: stop);
    }
  });

  testWidgets('a pending entry that turns ready while the picker is open '
      'becomes enabled in place', (tester) async {
    final pending = pickerPlugin('Beta', SearchableState.pending);
    final ready = _readied(pending);
    final views = PickerViews();
    final host = await pumpPicker(
      tester,
      providers: [alphaBase, pending, pickerBase('Gamma')],
      views: views,
    );
    // None, Alpha, Beta, Gamma and Manage Extensions.
    final slot = tester.getRect(pickerRow('home-picker.1')).center;
    expect(pickerRowOf(tester, 'home-picker.1').onPressed, isNull);
    expect(pickerRowOf(tester, 'home-picker.1').caption, 'Loading…');

    await views.give(tester, [alphaBase, ready, pickerBase('Gamma')]);
    final row = pickerRowOf(tester, 'home-picker.1');
    expect(row.label, 'Beta');
    expect(row.onPressed, isNotNull);
    expect(row.caption, 'SkyStream');
    expect(tester.getRect(pickerRow('home-picker.1')).center, slot);
    await tester.tap(pickerRow('home-picker.1'));
    await tester.pumpAndSettle();
    expect(host.answers, [PickedProvider(ready)]);
  });

  testWidgets('the search field filters by name ignoring case and space', (
    tester,
  ) async {
    await pumpPicker(
      tester,
      providers: [
        alphaBase,
        alphaSub,
        pickerBase('Beta'),
        pickerBase('Gamma Ray'),
      ],
    );
    List<String> labels() => [for (final row in pickerRows(tester)) row.label];
    Future<void> type(String text) async {
      await tester.enterText(pickerField, text);
      await tester.pump();
    }

    // The sheet keeps its height while a person types.
    final height = tester.getSize(find.byType(NfSheetSurface)).height;
    await type('ALPHA');
    expect(labels(), ['None', 'Alpha', 'Alpha One', _l10n.manageExtensions]);
    expect(tester.getSize(find.byType(NfSheetSurface)).height, height);
    await type('al pha one');
    expect(labels(), ['None', 'Alpha One', _l10n.manageExtensions]);
    // The stops number the providers shown.
    expect(pickerRowOf(tester, 'home-picker.0').label, 'Alpha One');
    await type('gammaray');
    expect(labels(), ['None', 'Gamma Ray', _l10n.manageExtensions]);
    await type(' bEtA ');
    expect(labels(), ['None', 'Beta', _l10n.manageExtensions]);
    await type('zz');
    expect(labels(), ['None', _l10n.manageExtensions]);
    expect(tester.getSize(find.byType(NfSheetSurface)).height, height);
    await type('   ');
    expect(labels(), [
      'None',
      'Alpha',
      'Alpha One',
      'Beta',
      'Gamma Ray',
      _l10n.manageExtensions,
    ]);
  });

  testWidgets('the current choice is selected, focused, and in the middle of a '
      "long list, or as near as the list's ends let it be", (tester) async {
    final providers = [
      for (var n = 1; n <= 60; n++)
        pickerBase('Provider ${'$n'.padLeft(2, '0')}'),
    ];
    // The first and the 60th, at the list's ends, and the 30th between.
    for (final (index, stop) in [
      (0, 'home-picker.0'),
      (29, 'home-picker.29'),
      (59, 'home-picker.59'),
    ]) {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final semantics = tester.ensureSemantics();
        try {
          await pumpPicker(
            tester,
            providers: providers,
            choice: HomeChosen(providers[index].id),
            preset: preset,
          );
          final reason = '${preset.name} $stop';
          final list = tester.getRect(pickerList);
          final rect = tester.getRect(pickerRow(stop));
          final extent = NfTokens.forDevice(preset.device).sizes.listRow2;
          expect(
            rect.center.dy,
            moreOrLessEquals(switch (index) {
              // None is in view above the first.
              0 => list.top + 1.5 * extent,
              59 => list.bottom - extent / 2,
              _ => list.center.dy,
            }),
            reason: '$reason: $rect in $list',
          );
          expect(
            [
              for (final row in pickerRows(tester))
                if (row.selected ?? false) row.stopId,
            ],
            [stop],
            reason: reason,
          );
          expect(
            tester.getSemantics(pickerRow(stop)),
            isSemantics(hasSelectedState: true, isSelected: true),
            reason: reason,
          );
          expectFocus(stop);
        } finally {
          semantics.dispose();
        }
      }
    }
  });

  testWidgets('it answers PickedProvider, PickedNothing or PickedManage, null '
      'when dismissed, and writes nothing', (tester) async {
    final navigator = FakeNavigator();
    final host = await pumpPicker(
      tester,
      providers: [alphaBase],
      overrides: [
        homeChoiceProvider.overrideWith(
          () => FixedHomeChoice(const HomeUnchosen()),
        ),
        appNavigatorProvider.overrideWithValue(navigator),
      ],
      open: false,
    );
    for (final stop in [
      'home-picker.0',
      'home-picker.none',
      'home-picker.manage',
    ]) {
      await openPicker(tester);
      await tester.tap(pickerRow(stop));
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsNothing, reason: stop);
    }
    // Dismissed: by a tap on the scrim, by Back and by Esc.
    await openPicker(tester);
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    await openPicker(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await openPicker(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(host.answers, [
      const PickedProvider(alphaBase),
      const PickedNothing(),
      const PickedManage(),
      null,
      null,
      null,
    ]);
    // Home's controller acts on an answer: the picker chose nothing and
    // opened nothing.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PickerHostPage)),
      listen: false,
    );
    final choice =
        container.read(homeChoiceProvider.notifier) as FixedHomeChoice;
    expect(choice.calls, isEmpty);
    expect(container.read(homeChoiceProvider), const HomeUnchosen());
    expect(navigator.pages, isEmpty);
  });

  testWidgets('Back and Esc close it, and focus goes back to the pill', (
    tester,
  ) async {
    // A TV, nothing chosen: Select provider has first focus, the pill is
    // above it, and Back closes the panel.
    var home = await _pumpHome(
      tester,
      providers: [alphaBase],
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    expectFocus('home-select-provider');
    await press(tester, 'U');
    expectFocus('home-pill');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus('home-pill');
    expect(home.choice.calls, isEmpty);

    // A desktop, Alpha chosen: the dialog opens on Alpha's row, and Esc
    // closes it.
    home = await _pumpHome(
      tester,
      providers: [alphaBase],
      choice: HomeChosen(alphaBase.id),
      feed: rowsFeed(),
      preset: FormFactorPreset.desktop,
    );
    await tabTo(tester, 'home-pill');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsOneWidget);
    expectFocus('home-picker.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsNothing);
    expectFocus('home-pill');
    expect(home.choice.calls, isEmpty);
  });

  testWidgets(
    'from Home, the pill and Select provider open it, and a pick goes '
    'to HomeController.pick',
    (tester) async {
      final beta = pickerBase('Beta');
      // The pill: Alpha is chosen, its row the current one; Beta is picked.
      var home = await _pumpHome(
        tester,
        providers: [alphaBase, beta],
        choice: HomeChosen(alphaBase.id),
        feed: rowsFeed(),
      );
      await tester.tap(find.byType(NfPickerPill));
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsOneWidget);
      expect(pickerRowOf(tester, 'home-picker.0').selected, isTrue);
      await tester.tap(pickerRow('home-picker.1'));
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsNothing);
      expect(home.choice.calls, ['choose ${beta.id}']);
      await _land(tester);
      expect(tester.takeException(), isNull);

      // Select provider, with nothing chosen: no row is the current one; None
      // is picked.
      home = await _pumpHome(tester, providers: [alphaBase, beta]);
      await tester.tap(find.widgetWithText(NfButton, _l10n.selectProvider));
      await tester.pumpAndSettle();
      expect(
        [for (final row in pickerRows(tester)) row.selected],
        [false, false, false, null],
      );
      await tester.tap(pickerRow('home-picker.none'));
      await tester.pumpAndSettle();
      expect(home.choice.calls, ['chooseNothing']);

      // Choose provider, on None's state, None the current row: Manage
      // extensions goes to SkyStream's extension page.
      home = await _pumpHome(
        tester,
        providers: [alphaBase, beta],
        choice: const HomeShowsNothing(),
      );
      await tester.tap(find.widgetWithText(NfButton, 'Choose provider'));
      await tester.pumpAndSettle();
      expect(pickerRowOf(tester, 'home-picker.none').selected, isTrue);
      await tester.tap(pickerRow('home-picker.manage'));
      await tester.pumpAndSettle();
      expect(home.navigator.pages, [SettingsPage.skystream]);
      expect(home.choice.calls, isEmpty);
    },
  );

  testWidgets("over the app's router, a pick from Home is held: None picked, "
      "Home shows None's state (Ruling 3E-38, M3)", (tester) async {
    // The harness's own choice, nothing chosen, over a view listing Alpha:
    // Home's select state.
    final app = await pumpRouterApp(
      tester,
      overrides: [
        homeProvidersProvider.overrideWithValue(
          const AsyncData(HomeProviders([alphaBase])),
        ),
      ],
    );
    expect(find.text('Select a provider to start watching'), findsOneWidget);
    await tester.tap(find.widgetWithText(NfButton, _l10n.selectProvider));
    await tester.pumpAndSettle();
    await tester.tap(pickerRow('home-picker.none'));
    await tester.pumpAndSettle();
    await _land(tester);
    expect(app.homeChoices, ['chooseNothing']);
    expect(find.text('Nothing on Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('right to left, the rows and captions mirror', (tester) async {
    await pumpPicker(
      tester,
      providers: [alphaBase, alphaSub, homeCs],
      choice: HomeChosen(alphaBase.id),
      locale: const Locale('ar'),
    );
    // A phone's row keeps its content 16 dp in from each edge: the label and
    // the caption end at the right, the caption under the label, and the
    // current row's check at the left.
    final sub = tester.getRect(pickerRow('home-picker.1'));
    final label = tester.getRect(
      find.descendant(
        of: pickerRow('home-picker.1'),
        matching: find.text('Alpha One'),
      ),
    );
    final caption = tester.getRect(
      find.descendant(
        of: pickerRow('home-picker.1'),
        matching: find.text('SkyStream · \u2068Alpha\u2069'),
      ),
    );
    expect(sub.right - label.right, 16);
    expect(caption.right, label.right);
    expect(caption.top, label.bottom);
    final current = tester.getRect(pickerRow('home-picker.0'));
    final check = tester.getRect(
      find.descendant(
        of: pickerRow('home-picker.0'),
        matching: find.byType(Icon),
      ),
    );
    expect(check.left - current.left, 16);
    expect(
      current.right -
          tester
              .getRect(
                find.descendant(
                  of: pickerRow('home-picker.0'),
                  matching: find.text('Alpha'),
                ),
              )
              .right,
      16,
    );

    // A TV's panel is at the end edge: the left, right to left.
    await pumpPicker(
      tester,
      providers: [alphaBase],
      preset: FormFactorPreset.tv,
      locale: const Locale('ar'),
    );
    expect(tester.getRect(find.byType(NfTvPanelSurface)).left, 0);
    await pumpPicker(
      tester,
      providers: [alphaBase],
      preset: FormFactorPreset.tv,
    );
    expect(tester.getRect(find.byType(NfTvPanelSurface)).right, 960);
  });

  testWidgets('under Reduce Motion it opens at once', (tester) async {
    final providers = [
      for (var n = 1; n <= 30; n++)
        pickerBase('Provider ${'$n'.padLeft(2, '0')}'),
    ];
    for (final (preset, surface) in <(FormFactorPreset, Type)>[
      (FormFactorPreset.phonePortrait, NfSheetSurface),
      (FormFactorPreset.tv, NfTvPanelSurface),
    ]) {
      for (final reduceMotion in [true, false]) {
        await pumpPicker(
          tester,
          providers: providers,
          choice: HomeChosen(providers[24].id),
          preset: preset,
          reduceMotion: reduceMotion,
          open: false,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        // The push's first frame: the surface where it is, and the list at
        // the current row, which its first layout put in view.
        final first = tester.getRect(find.byType(surface));
        final offset = tester.state<ScrollableState>(
          find
              .descendant(of: pickerList, matching: find.byType(Scrollable))
              .first,
        );
        final at = offset.position.pixels;
        await tester.pumpAndSettle();
        final reason = '${preset.name}, Reduce Motion $reduceMotion';
        // Under Reduce Motion the surface stands where it ends from the
        // first frame, and fades alone (the kit's rule); without it, it
        // slides in. Either way the list never scrolls to the current row.
        if (reduceMotion) {
          expect(tester.getRect(find.byType(surface)), first, reason: reason);
        } else {
          expect(
            tester.getRect(find.byType(surface)),
            isNot(first),
            reason: reason,
          );
        }
        expect(offset.position.pixels, at, reason: reason);
        expect(at, greaterThan(0), reason: reason);
        expect(pickerRow('home-picker.24'), findsOneWidget, reason: reason);
      }
    }
  });

  testWidgets('at 200 % text on phonePortrait and tv nothing overflows: the '
      'rows keep one extent, their two lines, and a long name '
      'keeps to one line and is heard whole', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const long = HomeProvider(
      id: 'skystream:dev.skystream.picker.long::sub',
      plugin: ExtensionId(
        ExtensionSystem.skystream,
        'dev.skystream.picker.long',
      ),
      provider: 'sub',
      name: 'The Longest Provider Name Anyone Ever Gave to a Home of Its Own',
      pluginName: 'A Plugin Whose Name Is Every Bit as Long as Its Provider',
      registration: '1',
      state: SearchableState.ready,
    );
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      final semantics = tester.ensureSemantics();
      try {
        // Nothing chosen: the list starts at its top.
        await pumpPicker(
          tester,
          providers: [alphaBase, long, homeCs],
          preset: preset,
        );
        final reason = preset.name;
        expect(tester.takeException(), isNull, reason: reason);
        // A row's two lines at 200 %, with its 8 dp above and
        // below: a phone's 44 and 32, a TV's 36 and 28 (the harness scales
        // a TV's text, which the app does not).
        final type = NfTokens.forDevice(preset.device).typography;
        double line(TextStyle style) =>
            (2 * style.fontSize! * style.height! - 1e-9).ceilToDouble();
        final extent = 16 + line(type.body) + line(type.caption);
        final list = tester.getRect(pickerList);
        // The TV's wrapped title and subtitle leave its list short: a row
        // past its end is laid out in the list's cache, off screen.
        for (final (index, stop) in [
          'home-picker.none',
          'home-picker.0',
          'home-picker.1',
          'home-picker.2',
        ].indexed) {
          expect(
            tester.getRect(pickerRow(stop, skipOffstage: false)).center.dy,
            list.top + (index + 0.5) * extent,
            reason: '$reason $stop',
          );
        }
        // By name: Alpha, Home Provider, then the long one, at the list's end.
        await tester.drag(pickerList, const Offset(0, -500));
        await tester.pumpAndSettle();
        final name = tester.widget<Text>(find.text(long.name));
        expect(name.maxLines, 1, reason: reason);
        expect(
          tester.getSemantics(pickerRow('home-picker.2')),
          isSemantics(
            label: '${long.name}, SkyStream · \u2068${long.pluginName}\u2069',
          ),
          reason: reason,
        );
      } finally {
        semantics.dispose();
      }
    }
  });

  testWidgets('at 200 % text on a phone a long name keeps to one line, cut '
      'with an ellipsis: nothing is clipped, and '
      'each is heard whole (Ruling 3E-39(a))', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // A SkyStream base provider, and a sub-provider, whose caption has its
    // plugin's name, each named far past its row: by name, home-picker.0 and
    // home-picker.1.
    final base = pickerBase(
      'A Base Provider Whose Name Runs Far Past the Edge of Its Row',
    );
    const sub = HomeProvider(
      id: 'skystream:dev.skystream.picker.long::sub',
      plugin: ExtensionId(
        ExtensionSystem.skystream,
        'dev.skystream.picker.long',
      ),
      provider: 'sub',
      name: 'The Longest Provider Name Anyone Ever Gave to a Home of Its Own',
      pluginName: 'A Plugin Whose Name Is Every Bit as Long as Its Provider',
      registration: '1',
      state: SearchableState.ready,
    );
    final semantics = tester.ensureSemantics();
    try {
      await pumpPicker(tester, providers: [base, sub]);
      expect(tester.takeException(), isNull);
      // A phone's body line at 200 %, 44 dp, and the slot every row sits in:
      // its two lines, 44 and 32, with 8 dp above and
      // below.
      final type = NfTokens.forDevice(FormFactorPreset.phonePortrait.device)
          .typography;
      double line(TextStyle style) =>
          (2 * style.fontSize! * style.height! - 1e-9).ceilToDouble();
      final slot = 16 + line(type.body) + line(type.caption);
      for (final (stop, name, heard) in [
        ('home-picker.0', base.name, '${base.name}, SkyStream'),
        (
          'home-picker.1',
          sub.name,
          '${sub.name}, SkyStream · \u2068${sub.pluginName}\u2069',
        ),
      ]) {
        final label = find.descendant(
          of: pickerRow(stop),
          matching: find.text(name),
        );
        final text = tester.widget<Text>(label);
        expect(
          [text.maxLines, text.softWrap, text.overflow],
          [1, false, TextOverflow.ellipsis],
          reason: stop,
        );
        // Cut with an ellipsis, and drawn whole on its one line: a label
        // laid out shorter than its own text would be clipped.
        final paragraph = tester.renderObject<RenderParagraph>(label);
        expect(paragraph.didExceedMaxLines, isTrue, reason: stop);
        expect(paragraph.size.height, line(type.body), reason: stop);
        expect(
          paragraph.size.height,
          paragraph.getMaxIntrinsicHeight(paragraph.size.width),
          reason: stop,
        );
        expect(tester.getSize(pickerRow(stop)).height, slot, reason: stop);
        expect(
          tester.getSemantics(pickerRow(stop)),
          isSemantics(label: heard),
          reason: stop,
        );
      }
      // Manage Extensions, under the list, has the lines it needs.
      final manage = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: pickerRow('home-picker.manage'),
          matching: find.text(_l10n.manageExtensions),
        ),
      );
      expect(manage.didExceedMaxLines, isFalse);
      expect(
        manage.size.height,
        manage.getMaxIntrinsicHeight(manage.size.width),
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a view that arrives after the picker opened brings the current '
      'choice into view and focuses it, once; a search typed meanwhile keeps '
      'its list from the top (Ruling 3E-39(b))', (tester) async {
    final providers = [
      for (var n = 1; n <= 60; n++)
        pickerBase('Provider ${'$n'.padLeft(2, '0')}'),
    ];
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final reason = preset.name;
      final views = PickerViews();
      // A cold start: the picker opens before the view has a value, with
      // None and Manage Extensions alone, the 50th provider chosen.
      await pumpPicker(
        tester,
        providers: null,
        views: views,
        choice: HomeChosen(providers[49].id),
        preset: preset,
      );
      expect(
        [for (final row in pickerRows(tester)) row.label],
        ['None', _l10n.manageExtensions],
        reason: reason,
      );
      await views.give(tester, providers);
      await tester.pump();
      final list = tester.getRect(pickerList);
      final rect = tester.getRect(pickerRow('home-picker.49'));
      expect(
        rect.top >= list.top && rect.bottom <= list.bottom,
        isTrue,
        reason: '$reason: $rect in $list',
      );
      expectFocus('home-picker.49');

      // Once: focus moved on, a later view leaves the list and focus where
      // they are.
      await press(tester, 'U');
      expectFocus('home-picker.48');
      final offset = pickerOffsetOf(tester);
      await views.give(tester, [...providers, pickerBase('Provider 61')]);
      await tester.pump();
      expectFocus('home-picker.48');
      expect(pickerOffsetOf(tester), offset, reason: reason);
    }

    // A search typed before the view came, which every provider matches:
    // the list stays at its top, the chosen row far below it, and focus
    // stays in the field.
    final views = PickerViews();
    await pumpPicker(
      tester,
      providers: null,
      views: views,
      choice: HomeChosen(providers[49].id),
    );
    await tester.enterText(pickerField, 'provider');
    await tester.pump();
    await views.give(tester, providers);
    await tester.pump();
    expect(pickerRowOf(tester, 'home-picker.0').label, 'Provider 01');
    expect(pickerRow('home-picker.49'), findsNothing);
    expect(pickerOffsetOf(tester), 0);
    expectFocus('home-picker-search');
  });

  testWidgets('a key pressed before a late view keeps its place: the view '
      'neither moves the list nor takes focus (Ruling 3E-42, M2)', (
    tester,
  ) async {
    final providers = [
      for (var n = 1; n <= 60; n++)
        pickerBase('Provider ${'$n'.padLeft(2, '0')}'),
    ];
    // A cold start on a TV, the 50th provider chosen: the picker opens with
    // None and Manage Extensions alone, focus in its search field. Down
    // moves to None; Up, in the field, moves nothing, and is still a press.
    for (final (key, stop) in [
      ('D', 'home-picker.none'),
      ('U', 'home-picker-search'),
    ]) {
      final views = PickerViews();
      await pumpPicker(
        tester,
        providers: null,
        views: views,
        choice: HomeChosen(providers[49].id),
        preset: FormFactorPreset.tv,
      );
      expectFocus('home-picker-search');
      await press(tester, key);
      expectFocus(stop);
      await views.give(tester, providers);
      await tester.pump();
      await tester.pump();
      expectFocus(stop);
      expect(pickerOffsetOf(tester), 0, reason: key);
      expect(
        pickerRowOf(tester, 'home-picker.0').label,
        'Provider 01',
        reason: key,
      );
    }
  });

  // -- Task 3E-4's review fixes (plan 3E, Ruling 3E-40) -----------------------

  testWidgets('two picks in one frame answer once, and leave the page under '
      'the picker (Ruling 3E-40, M1)', (tester) async {
    final beta = pickerBase('Beta');
    final host = await pumpPicker(tester, providers: [alphaBase, beta]);
    // Two rows picked before a frame is drawn, as a second tap can land in
    // the frame the first one pops the picker in.
    pickerRowOf(tester, 'home-picker.0').onPressed!();
    pickerRowOf(tester, 'home-picker.1').onPressed!();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(host.answers, [const PickedProvider(alphaBase)]);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(find.byType(PickerHostPage), findsOneWidget);
  });

  testWidgets('a search starts the list at its top again, None and the first '
      'matches in view (Ruling 3E-40, M1)', (tester) async {
    final providers = [
      for (var n = 1; n <= 60; n++)
        pickerBase('Provider ${'$n'.padLeft(2, '0')}'),
    ];
    // Opened at the 50th, far down the list.
    await pumpPicker(
      tester,
      providers: providers,
      choice: HomeChosen(providers[49].id),
    );
    expect(pickerOffsetOf(tester), greaterThan(0));
    // Provider 10 to 19 match.
    await tester.enterText(pickerField, 'Provider 1');
    await tester.pump();
    expect(pickerOffsetOf(tester), 0);
    expect(pickerRow('home-picker.none'), findsOneWidget);
    expect(pickerRowOf(tester, 'home-picker.0').label, 'Provider 10');
  });

  testWidgets('on a TV focus stays on its row as entries come and go above it '
      '(Ruling 3E-40, M1)', (tester) async {
    final alpha = pickerBase('Alpha');
    final beta = pickerBase('Beta');
    final gamma = pickerBase('Gamma');
    final omega = pickerBase('Omega');
    final views = PickerViews();
    await pumpPicker(
      tester,
      providers: [alpha, beta, gamma, omega],
      views: views,
      choice: HomeChosen(alpha.id),
      preset: FormFactorPreset.tv,
    );
    expectFocus('home-picker.0');
    await press(tester, 'D D');
    expectFocus('home-picker.2');
    expect(pickerRowOf(tester, 'home-picker.2').label, 'Gamma');
    // An entry added above: Gamma is the fourth provider, and keeps focus.
    await views.give(tester, [
      pickerBase('Aardvark'),
      alpha,
      beta,
      gamma,
      omega,
    ]);
    expectFocus('home-picker.3');
    expect(pickerRowOf(tester, 'home-picker.3').label, 'Gamma');
    // Two removed above: it is the second, and keeps focus still.
    await views.give(tester, [beta, gamma, omega]);
    expectFocus('home-picker.1');
    expect(pickerRowOf(tester, 'home-picker.1').label, 'Gamma');
  });

  testWidgets('rows that come or go above what is looked at leave it in its '
      'place: the focused row, or by hand the rows in view, but at the top', (
    tester,
  ) async {
    final providers = [
      for (var n = 1; n <= 60; n++)
        pickerBase('Provider ${'$n'.padLeft(2, '0')}'),
    ];
    final more = [for (var n = 1; n <= 8; n++) pickerBase('Aardvark $n')];
    // Where the row that says [label] stands in the list.
    double placeOf(String label) =>
        tester
            .getRect(
              find.byWidgetPredicate(
                (widget) => widget is NfMenuRow && widget.label == label,
              ),
            )
            .top -
        tester.getRect(pickerList).top;

    // On a TV, focus on the row in the middle.
    final views = PickerViews();
    await pumpPicker(
      tester,
      providers: providers,
      views: views,
      choice: HomeChosen(providers[29].id),
      preset: FormFactorPreset.tv,
    );
    expectFocus('home-picker.29');
    final focused = placeOf('Provider 30');
    await views.give(tester, [...more, ...providers]);
    await tester.pumpAndSettle();
    expectFocus('home-picker.37');
    expect(placeOf('Provider 30'), focused);
    await views.give(tester, providers.sublist(5));
    await tester.pumpAndSettle();
    expectFocus('home-picker.24');
    expect(placeOf('Provider 30'), focused);

    // Left for Manage extensions, the row is the one Up goes back to.
    await _focusManage(tester);
    await views.give(tester, [...more, ...providers]);
    await tester.pumpAndSettle();
    expect(placeOf('Provider 30'), focused);
    await press(tester, 'U');
    await tester.pumpAndSettle();
    expectFocus('home-picker.37');
    expect(pickerRowOf(tester, 'home-picker.37').label, 'Provider 30');
    await tester.pumpWidget(const SizedBox());

    // By a finger, with no focus to be seen.
    final byHand = PickerViews();
    await pumpPicker(
      tester,
      providers: providers,
      views: byHand,
      preset: FormFactorPreset.phonePortrait,
    );
    await tester.drag(pickerList, const Offset(0, -900));
    await tester.pumpAndSettle();
    final offset = pickerOffsetOf(tester);
    expect(offset, greaterThan(400));
    final row = tester
        .widgetList<NfMenuRow>(
          find.descendant(of: pickerList, matching: find.byType(NfMenuRow)),
        )
        .elementAt(3)
        .label;
    final seen = placeOf(row);
    await byHand.give(tester, [...more, ...providers]);
    await tester.pumpAndSettle();
    expect(placeOf(row), seen);
    expect(pickerOffsetOf(tester), greaterThan(offset));

    // At its top the list stays there, and shows what came in.
    await tester.drag(pickerList, const Offset(0, 5000));
    await tester.pumpAndSettle();
    await byHand.give(tester, [pickerBase('Aachen'), ...more, ...providers]);
    await tester.pumpAndSettle();
    expect(pickerOffsetOf(tester), 0);
    expect(pickerRowOf(tester, 'home-picker.0').label, 'Aachen');
  });

  testWidgets('on a TV the arrows pass a long run of rows that load, to the '
      'row behind it that can be chosen', (tester) async {
    final alpha = pickerBase('Alpha');
    await pumpPicker(
      tester,
      providers: [
        alpha,
        for (var n = 1; n <= 40; n++)
          pickerPlugin(
            'Beta ${'$n'.padLeft(2, '0')}',
            n.isEven ? SearchableState.pending : SearchableState.failed,
          ),
        pickerBase('Zeta'),
      ],
      choice: HomeChosen(alpha.id),
      preset: FormFactorPreset.tv,
    );
    expectFocus('home-picker.0');
    for (final (key, stop) in [
      ('D', 'home-picker.41'),
      ('D', 'home-picker.manage'),
      ('U', 'home-picker.41'),
      ('U', 'home-picker.0'),
      ('U', 'home-picker.none'),
      ('D', 'home-picker.0'),
    ]) {
      await press(tester, key);
      await tester.pumpAndSettle();
      expectFocus(stop);
      if (stop == 'home-picker.manage') continue;
      final (row, list) = (
        tester.getRect(pickerRow(stop)),
        tester.getRect(pickerList),
      );
      expect(
        [row.top >= list.top, row.bottom <= list.bottom],
        [true, true],
        reason: '$stop at $row in $list',
      );
    }
  });

  // -- Goldens -----------------------------------------------------------------

  // Over Home's rows, opened from the pill, with every kind of row: None, the
  // current one, a sub-provider, a CloudStream provider, a pending entry, a
  // failed one and Manage extensions, under the chips of all four kinds. Right
  // to left is Arabic (1E Ruling 30).
  final drawn = [
    pickerOfKinds(alphaBase, const {
      ProviderKind.movies,
      ProviderKind.series,
    }, repository: 'Synthetic Repo'),
    pickerOfKinds(alphaSub, const {ProviderKind.movies, ProviderKind.anime}),
    homeCs,
    pickerCs(
      'Nova',
      plugin: 'Atlas',
      kinds: const {ProviderKind.anime, ProviderKind.live},
    ),
    pickerPlugin('Orbit', SearchableState.pending),
    pickerPlugin('Nimbus', SearchableState.failed),
  ];
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      testWidgets('golden: home picker, ${preset.name}, $dir', (tester) async {
        await _pumpHome(
          tester,
          providers: drawn,
          choice: HomeChosen(alphaBase.id),
          feed: rowsFeed(),
          preset: preset,
          locale: locale,
        );
        // On a computer it stands in the page's own pill.
        await tester.tap(findStop('home-pill'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/home_picker_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }

  // Large text (rule 7C-R5): Manage Extensions, at the foot, on the lines it needs.
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    testWidgets('golden: home picker, phonePortrait, $dir, 200 % text', (
      tester,
    ) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await _pumpHome(
        tester,
        providers: drawn,
        choice: HomeChosen(alphaBase.id),
        feed: rowsFeed(),
        locale: locale,
      );
      await tester.tap(find.byType(NfPickerPill));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/home_picker_phonePortrait_${dir}_large.png'),
      );
    }, skip: skipGoldens);
  }

  // A TV opens the picker with OK on the pill, so its current row shows the
  // TV's focus: the white, its caption in on-white 2 (Ruling 3E-40, M2). The
  // current row is Alpha One, a sub-provider, captioned with its plugin's
  // name, Alpha (Ruling 3E-42, M4).
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    testWidgets('golden: home picker, tv, focused, $dir', (tester) async {
      await _pumpHome(
        tester,
        providers: drawn,
        choice: HomeChosen(alphaSub.id),
        feed: rowsFeed(provider: alphaSub),
        preset: FormFactorPreset.tv,
        locale: locale,
      );
      final home = tester.element(find.byType(HomeScreen));
      expect(
        FocusEngine.of(home)
            .focusStop(FocusMemory.routeKeyOf(home), 'home-pill'),
        isTrue,
      );
      await tester.pump();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsOneWidget);
      expectFocus('home-picker.1');
      expect(pickerRowOf(tester, 'home-picker.1').label, 'Alpha One');
      expect(
        pickerRowOf(tester, 'home-picker.1').caption,
        'SkyStream · \u2068Alpha\u2069',
      );
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/home_picker_tv_focused_$dir.png'),
      );
    }, skip: skipGoldens);
  }

  // The kind Anime remembered, which leaves out the current provider: no row
  // is ticked, and there is no None (plan 3I, Task 3I-4).
  testWidgets('golden: home picker, phonePortrait, anime', (tester) async {
    await _pumpHome(
      tester,
      providers: drawn,
      choice: HomeChosen(alphaBase.id),
      feed: rowsFeed(),
      pickerKind: ProviderKind.anime,
    );
    await tester.tap(find.byType(NfPickerPill));
    await tester.pumpAndSettle();
    expect(pickerChosen(tester), ['Anime']);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/home_picker_phonePortrait_anime.png'),
    );
  }, skip: skipGoldens);

  // A TV's panel with focus on a chip beside the chosen one: white and grown,
  // cut nowhere (plan 3I, Task 3I-4).
  testWidgets('golden: home picker, tv, a chip focused', (tester) async {
    await _pumpHome(
      tester,
      providers: drawn,
      choice: HomeChosen(alphaBase.id),
      feed: rowsFeed(),
      preset: FormFactorPreset.tv,
    );
    await tester.tap(find.byType(NfPickerPill));
    await tester.pumpAndSettle();
    final picker = tester.element(findStop('home-picker-kinds.all'));
    FocusEngine.of(picker)
        .focusStop(FocusMemory.routeKeyOf(picker), 'home-picker-kinds.all');
    await tester.pump();
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expectFocus('home-picker-kinds.movies');
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/home_picker_tv_chip.png'),
    );
  }, skip: skipGoldens);
}
