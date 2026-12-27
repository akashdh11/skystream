// Settings whose value is changed where it stands (plan 6B, Task 6B-2): a TV's
// steppers and their panels, the form with a slider everywhere else, options
// that ask for a value, what is said when a value can't be kept, what stays in
// sight over the rows, and what a step builds. How values are saved while they
// change is test/common/settings/setting_editor_test.dart's.
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusStop,
        NfButton,
        NfDialogSurface,
        NfIcons,
        NfInfoNote,
        NfRow,
        NfSlider,
        NfStepperRow,
        NfToastHost,
        NfTvPanelSurface;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart' show PrefKey, Preferences;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, hold, press;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_stepper.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/builds.dart';
import '../../support/settings_fakes.dart';

final _l10n = AppLocalizationsEn();

const _volume = PrefValue(PrefKey('volume', 100));

/// 0 to 1000 % by tens, 100 of them the default.
final _volumeRow = RangeRow(
  id: 'player.volume',
  icon: NfIcons.volume,
  title: (_) => 'Volume',
  value: _volume,
  min: 0,
  max: 1000,
  step: 10,
  describe: (_, value) => '$value %',
  help: (_) => 'How loud a film is.',
);

const _colour = PrefValue(PrefKey('colour', 'white'));

final _colourRow = ChoiceRow<String>(
  id: 'player.colour',
  icon: NfIcons.drop,
  title: (_) => 'Colour',
  value: _colour,
  options: [
    SettingsOption('white', (_) => 'White', swatch: const Color(0xFFFFFFFF)),
    SettingsOption('red', (_) => 'Red', swatch: const Color(0xFFFF0000)),
    SettingsOption('blue', (_) => 'Blue', swatch: const Color(0xFF0000FF)),
  ],
  onTv: OnTv.loop,
  note: (_) => 'Of the words.',
);

final _boxRows = [
  ChoiceRow<String>(
    id: 'player.box',
    icon: NfIcons.layers,
    title: (_) => 'Box',
    value: fakeBoxColour,
    options: [
      SettingsOption('off', (_) => 'Off'),
      SettingsOption('black', (_) => 'Black'),
      SettingsOption('grey', (_) => 'Grey'),
    ],
    onTv: OnTv.loop,
  ),
  RangeRow(
    id: 'player.opacity',
    icon: NfIcons.contrast,
    title: (_) => 'Opacity',
    value: fakeBoxOpacity,
    min: 10,
    max: 100,
    step: 10,
    describe: (_, value) => '$value %',
    shownWhen: (scope) =>
        scope.watch(fakeBoxColour.shown.select((colour) => colour != 'off')),
  ),
];

/// A setting that no store takes, and that stays what it was.
final class _Refused extends SettingValue<bool> {
  const _Refused();

  @override
  ProviderListenable<bool> get current => Provider((_) => false);

  @override
  bool get initial => false;

  @override
  Set<String> get names => const {'refused'};

  @override
  Future<void> save(SettingsReader read, bool value) =>
      Future.delayed(const Duration(milliseconds: 40), () => throw Exception());
}

/// A number that no store takes, which it says after 300 ms.
final class _RefusedNumber extends SettingValue<int> {
  const _RefusedNumber();

  @override
  ProviderListenable<int> get current => Provider((_) => 100);

  @override
  int get initial => 100;

  @override
  Set<String> get names => const {'refused-number'};

  @override
  Future<void> save(SettingsReader read, int value) => Future.delayed(
    const Duration(milliseconds: 300),
    () => throw Exception(),
  );
}

/// A store in memory that takes 50 ms for a number, and counts them.
final class _SlowDisk extends InMemorySharedPreferencesAsync {
  _SlowDisk() : super.empty();

  int writes = 0;

  @override
  Future<bool> setInt(
    String key,
    int value,
    SharedPreferencesOptions options,
  ) async {
    writes++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return super.setInt(key, value, options);
  }
}

SettingsTree _treeOf(
  List<SettingsRow> rows, {
  SettingsText? note,
  Widget Function(BuildContext context)? pinned,
}) => SettingsTree([
  [
    SettingsSection(
      id: 'player',
      title: (_) => 'player',
      line: (_, _) => 'about player',
      icon: NfIcons.settings,
      page: SettingsPageSpec(
        id: 'player',
        title: (_) => 'player',
        groups: [SettingsGroup(id: 'default', rows: rows, note: note)],
        pinned: pinned,
      ),
    ),
  ],
]);

/// The page of [tree]'s one section, with the focus on it on a TV.
Future<void> _pump(
  WidgetTester tester,
  SettingsTree tree, {
  Preferences? prefs,
  FormFactorPreset preset = FormFactorPreset.tv,
  Locale? locale,
}) async {
  final stored = prefs ?? await testPreferences();
  final at = SettingsPlace.tryParse('player')!;
  final note = SettingsNote()..leave(at);
  addTearDown(note.dispose);
  await pumpAppScreen(
    tester,
    NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: preset == FormFactorPreset.tv
          ? SettingsScreen(
              tree: tree,
              open: at,
              twoPanes: true,
              onGo: (_) {},
              note: note,
            )
          : SettingsPlacePage(tree: tree, place: at, onGo: (_) {}),
    ),
    preset: preset,
    locale: locale,
    overrides: [preferencesProvider.overrideWithValue(stored)],
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// A key of a remote with no frame after it, as a slow TV gets two in one.
Future<void> _key(
  WidgetTester tester,
  LogicalKeyboardKey logical,
  PhysicalKeyboardKey physical,
) => tester.sendKeyEvent(logical, platform: 'android', physicalKey: physical);

NfStepperRow _stepper(WidgetTester tester, String title) =>
    tester.widget(find.widgetWithText(NfStepperRow, title).last);

/// The stops of the panel that is open, top to bottom.
List<String> _panelStops(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: find.byType(NfTvPanelSurface),
      matching: find.byType(FocusStop),
    ),
  ))
    stop.id,
];

void main() {
  setUpAll(loadAppTestFonts);

  group('A stepper on a TV', () {
    testWidgets('changes its value where it stands, and keeps the focus at its '
        'ends too', (tester) async {
      final prefs = await testPreferences({'volume': 990});
      await _pump(tester, _treeOf([_volumeRow, _colourRow]), prefs: prefs);
      expectFocus('settings-player.volume');
      expect(_stepper(tester, 'Volume').line, isNull);
      await press(tester, 'RRR');
      expectFocus('settings-player.volume');
      expect(_stepper(tester, 'Volume').value, '1000 %');
      expect(_stepper(tester, 'Volume').atEnd, isTrue);
      expect(prefs.peekRaw('volume'), 1000);
      await press(tester, 'L');
      expect(prefs.peekRaw('volume'), 990);
    });

    testWidgets('goes round a list without an order, with the colour', (
      tester,
    ) async {
      final prefs = await testPreferences();
      await _pump(tester, _treeOf([_colourRow]), prefs: prefs);
      expect(_stepper(tester, 'Colour').swatch, const Color(0xFFFFFFFF));
      await press(tester, 'L');
      expect(_stepper(tester, 'Colour').value, 'Blue');
      expect(_stepper(tester, 'Colour').swatch, const Color(0xFF0000FF));
      expect(prefs.peekRaw('colour'), 'blue');
      await press(tester, 'R');
      expect(prefs.peekRaw('colour'), 'white');
    });

    testWidgets('held, ends on the right value with fewer saves than steps, '
        'and builds its row and the preview alone', (tester) async {
      final disk = _SlowDisk();
      SharedPreferencesAsyncPlatform.instance = disk;
      final prefs = await Preferences.open();
      await _pump(
        tester,
        _treeOf(
          [_volumeRow, _colourRow, ...fakeRows('player', 3)],
          pinned: (_) => Consumer(
            builder: (_, ref, _) => Text('seen ${ref.watch(_volume.shown)}'),
          ),
        ),
        prefs: prefs,
      );
      final built = await builtBy(tester, () async {
        // Quicker than a store that takes 50 ms.
        await hold(
          tester,
          'R',
          repeats: 20,
          interval: const Duration(milliseconds: 20),
        );
        expect(_stepper(tester, 'Volume').value, '310 %');
        expect(find.text('seen 310'), findsOneWidget);
      });
      expect(prefs.peekRaw('volume'), 310);
      expect(
        await disk.getInt('volume', const SharedPreferencesOptions()),
        310,
      );
      expect(disk.writes, inInclusiveRange(2, 12));

      expect(built.whereType<SettingsPageView>(), isEmpty);
      expect(built.whereType<SettingsRowView>(), isEmpty);
      expect(
        {for (final stepper in built.whereType<SettingsStepper>()) stepper.row},
        {_volumeRow},
      );
      expect(
        {for (final row in built.whereType<NfRow>()) row.title},
        {'Volume'},
      );
      expect(built.whereType<Consumer>(), hasLength(21));
    });

    testWidgets('an opacity that is still being saved does not undo the Off '
        'picked after it', (tester) async {
      final disk = _SlowDisk();
      SharedPreferencesAsyncPlatform.instance = disk;
      final prefs = await Preferences.open();
      await _pump(tester, _treeOf(_boxRows), prefs: prefs);
      await press(tester, 'D');
      expectFocus('settings-player.opacity');
      await press(tester, 'RRRUL', between: Duration.zero);
      expect(_stepper(tester, 'Box').value, 'Off');
      // No frame is due while the disk writes.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('box'), 0);
      expect(await disk.getInt('box', const SharedPreferencesOptions()), 0);
      expect(find.text('Opacity'), findsNothing);
      expectFocus('settings-player.box');
    });

    testWidgets('takes two arrows in one frame for two steps', (tester) async {
      final prefs = await testPreferences();
      await _pump(tester, _treeOf([_volumeRow]), prefs: prefs);
      for (var count = 0; count < 2; count++) {
        await _key(
          tester,
          LogicalKeyboardKey.arrowRight,
          PhysicalKeyboardKey.arrowRight,
        );
      }
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('volume'), 120);
    });

    testWidgets('that goes hands its focus on', (tester) async {
      final prefs = await testPreferences();
      await _pump(tester, _treeOf(_boxRows), prefs: prefs);
      await press(tester, 'D');
      expectFocus('settings-player.opacity');
      await prefs.set(fakeBox, 0);
      await tester.pumpAndSettle();
      expect(find.text('Opacity'), findsNothing);
      expectFocus('settings-player.box');
    });

    testWidgets('opens its options with OK, the one in force first, and Reset '
        'last', (tester) async {
      final prefs = await testPreferences({'colour': 'red'});
      await _pump(tester, _treeOf([_volumeRow, _colourRow]), prefs: prefs);
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      expect(_panelStops(tester), [
        'picker.0',
        'picker.1',
        'picker.2',
        'picker.3',
      ]);
      expectFocus('picker.1');
      expect(find.text('Of the words.'), findsOneWidget);
      expect(find.text(_l10n.resetToDefault), findsOneWidget);
      expect(_stepper(tester, 'Colour').open, isTrue);

      await press(tester, 'DDD');
      expectFocus('picker.3');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsNothing);
      expect(prefs.peekRaw('colour'), 'white');
      expectFocus('settings-player.colour');

      // The default is in force: there is nothing to reset.
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_panelStops(tester), ['picker.0', 'picker.1', 'picker.2']);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus('settings-player.colour');
      expect(prefs.peekRaw('colour'), 'white');
    });

    testWidgets('of a scale opens a panel with what it does, the stepper and '
        'Reset, and OK closes it', (tester) async {
      final prefs = await testPreferences();
      await _pump(tester, _treeOf([_volumeRow]), prefs: prefs);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text('How loud a film is.'), findsOneWidget);
      expect(_panelStops(tester), ['range.value']);
      expectFocus('range.value');

      await press(tester, 'RR');
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('volume'), 120);
      expectFocus('range.value');
      expect(_panelStops(tester), ['range.value', 'range.reset']);
      expect(
        find.descendant(
          of: find.byType(NfTvPanelSurface),
          matching: find.text('100 %'),
        ),
        findsOneWidget,
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsNothing);
      expect(prefs.peekRaw('volume'), 120);
      expectFocus('settings-player.volume');

      await press(tester, 'O');
      await tester.pumpAndSettle();
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsNothing);
      expect(prefs.peekRaw('volume'), 100);
      expectFocus('settings-player.volume');
    });
  });

  // The first closes the panel, and the second is the row's again, as it is a
  // moment later. The page stays under both.
  testWidgets("two OKs in one frame close a scale's panel, and not the page", (
    tester,
  ) async {
    await _pump(tester, _treeOf([_volumeRow]));
    await press(tester, 'O');
    await tester.pumpAndSettle();
    for (var count = 0; count < 2; count++) {
      await _key(tester, LogicalKeyboardKey.select, PhysicalKeyboardKey.select);
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SettingsPageView), findsOneWidget);
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus('settings-player.volume');
  });

  testWidgets('A key held on a disk that refuses has one toast say so, and a '
      'press once it has gone another', (tester) async {
    final row = RangeRow(
      id: 'player.volume',
      icon: NfIcons.volume,
      title: (_) => 'Volume',
      value: const _RefusedNumber(),
      min: 0,
      max: 1000,
      step: 10,
      describe: (_, value) => '$value %',
    );
    await _pump(tester, _treeOf([row]));
    final said = find.textContaining("Couldn't save this.");
    // Each save has failed before the next repeat comes.
    for (var repeat = 0; repeat < 4; repeat++) {
      await press(tester, 'R');
      await tester.pump(const Duration(milliseconds: 350));
    }
    expect(said, findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(said, findsNothing);
    await press(tester, 'R');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    expect(said, findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('Reset, gone from under the focus because nothing was saved, '
      'leaves it in the panel', (tester) async {
    await _pump(
      tester,
      _treeOf([
        RangeRow(
          id: 'player.refused',
          icon: NfIcons.volume,
          title: (_) => 'Refused',
          value: const _RefusedNumber(),
          min: 0,
          max: 200,
          step: 10,
          describe: (_, value) => '$value %',
        ),
      ]),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await press(tester, 'RD');
    expectFocus('range.reset');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(_panelStops(tester), ['range.value']);
    expectFocus('range.value');
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  group('A range off a TV', () {
    for (final button in ['Close', _l10n.resetToDefault]) {
      testWidgets('is closed by a double tap on $button, and the page is not', (
        tester,
      ) async {
        await _pump(
          tester,
          _treeOf([_volumeRow]),
          prefs: await testPreferences({'volume': 200}),
          preset: FormFactorPreset.phonePortrait,
        );
        await _tap(tester, find.widgetWithText(NfRow, 'Volume'));
        final at = tester.getCenter(find.widgetWithText(NfButton, button));
        await tester.tapAt(at);
        await tester.tapAt(at);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(NfSlider), findsNothing);
        expect(find.byType(SettingsPlacePage), findsOneWidget);
      });
    }

    testWidgets('keeps the focus of a keyboard as − reaches the end', (
      tester,
    ) async {
      final prefs = await testPreferences({'volume': 10});
      await _pump(
        tester,
        _treeOf([_volumeRow]),
        prefs: prefs,
        preset: FormFactorPreset.desktop,
      );
      await _tap(tester, find.widgetWithText(NfRow, 'Volume'));
      for (var tabs = 0; tabs < 6; tabs++) {
        if (focusedStopId() == 'range.less') break;
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expectFocus('range.less');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('volume'), 0);
      expect(focusedStopId(), startsWith('range.'));
    });

    for (final (preset, dialogs) in [
      (FormFactorPreset.phonePortrait, 0),
      (FormFactorPreset.desktop, 1),
    ]) {
      testWidgets('opens its form on ${preset.name}, where each step counts at '
          'once', (tester) async {
        final prefs = await testPreferences();
        await _pump(
          tester,
          _treeOf([_volumeRow]),
          prefs: prefs,
          preset: preset,
        );
        expect(find.text('100 %'), findsOneWidget);
        await _tap(tester, find.widgetWithText(NfRow, 'Volume'));
        expect(find.byType(NfSlider), findsOneWidget);
        expect(find.byType(NfDialogSurface), findsNWidgets(dialogs));
        expect(find.text('How loud a film is.'), findsOneWidget);
        String shown() => tester
            .widget<Text>(find.byKey(const ValueKey('range.shown')))
            .data!;
        NfButton reset() =>
            tester.widget(find.widgetWithText(NfButton, _l10n.resetToDefault));
        expect(shown(), '100 %');
        expect(reset().onPressed, isNull);

        await _tap(tester, find.byIcon(NfIcons.add));
        await _tap(tester, find.byIcon(NfIcons.add));
        await _tap(tester, find.byIcon(NfIcons.dash));
        expect(shown(), '110 %');
        expect(prefs.peekRaw('volume'), 110);

        // The slider's end.
        final slider = tester.getRect(find.byType(NfSlider));
        await tester.tapAt(slider.centerRight - const Offset(2, 0));
        await tester.pumpAndSettle();
        expect(shown(), '1000 %');
        expect(prefs.peekRaw('volume'), 1000);

        await _tap(tester, find.widgetWithText(NfButton, 'Close'));
        expect(find.byType(NfSlider), findsNothing);
        expect(
          tester.widget<NfRow>(find.widgetWithText(NfRow, 'Volume')).line,
          '1000 %',
        );

        await _tap(tester, find.widgetWithText(NfRow, 'Volume'));
        await _tap(tester, find.widgetWithText(NfButton, _l10n.resetToDefault));
        expect(find.byType(NfSlider), findsNothing);
        expect(prefs.peekRaw('volume'), 100);
      });
    }

    testWidgets('tells a screen reader what − and + set, and leaves it to the '
        'slider to say its own', (tester) async {
      final semantics = tester.ensureSemantics();
      List<String> told() => [
        for (final node
            in find.semantics
                .byPredicate((node) => node.flagsCollection.isLiveRegion)
                .evaluate())
          node.label,
      ];
      await _pump(
        tester,
        _treeOf([_volumeRow]),
        preset: FormFactorPreset.phonePortrait,
      );
      await _tap(tester, find.widgetWithText(NfRow, 'Volume'));
      expect(told(), isNot(contains('100 %')));
      await _tap(tester, find.byIcon(NfIcons.add));
      expect(told(), contains('110 %'));
      final slider = tester.getRect(find.byType(NfSlider));
      await tester.tapAt(slider.centerRight - const Offset(2, 0));
      await tester.pumpAndSettle();
      expect(told(), isNot(contains('1000 %')));
      semantics.dispose();
    });

    testWidgets('has the slider under a keyboard first, so its arrows set the '
        'value', (tester) async {
      final prefs = await testPreferences();
      await _pump(
        tester,
        _treeOf([_volumeRow]),
        prefs: prefs,
        preset: FormFactorPreset.desktop,
      );
      for (var tabs = 0; tabs < 6; tabs++) {
        if (focusedStopId() == 'settings-player.volume') break;
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expectFocus('settings-player.volume');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expectFocus('range.slider');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('volume'), 110);
      expectFocus('range.slider');
    });

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      testWidgets('has what the row looks like over the value on '
          '${preset.name}, and it follows each step', (tester) async {
        final row = RangeRow(
          id: 'player.volume',
          icon: NfIcons.volume,
          title: (_) => 'Volume',
          value: _volume,
          min: 0,
          max: 1000,
          step: 10,
          describe: (_, value) => '$value %',
          preview: (_) => Consumer(
            builder: (_, ref, _) => Text('looks ${ref.watch(_volume.shown)}'),
          ),
        );
        await _pump(tester, _treeOf([row]), preset: preset);
        expect(find.text('looks 100'), findsNothing);
        if (preset == FormFactorPreset.tv) {
          await press(tester, 'O');
        } else {
          await _tap(tester, find.widgetWithText(NfRow, 'Volume'));
        }
        await tester.pumpAndSettle();
        expect(find.text('looks 100'), findsOneWidget);
        if (preset == FormFactorPreset.tv) {
          await press(tester, 'R');
          await tester.pumpAndSettle();
        } else {
          await _tap(tester, find.byIcon(NfIcons.add));
        }
        expect(find.text('looks 110'), findsOneWidget);
      });
    }

    testWidgets('has room at twice the text size, in Kannada too', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
        tester,
        _treeOf([_volumeRow]),
        preset: FormFactorPreset.phonePortrait,
        locale: const Locale('kn'),
      );
      await _tap(tester, find.widgetWithText(NfRow, 'Volume'));
      expect(find.byType(NfSlider), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('An option that asks', () {
    late List<String> log;
    String? answer;

    ChoiceRow<String> server() => ChoiceRow<String>(
      id: 'player.server',
      icon: NfIcons.server,
      title: (_) => 'Server',
      value: const PrefValue(PrefKey('server', 'one')),
      options: [
        SettingsOption('one', (_) => 'One'),
        SettingsOption(
          'own:',
          (_) => 'Own',
          covers: (value) => value.startsWith('own:'),
          ask: (context, _) async {
            log.add(
              'asked, picker gone: ${find.text('One').evaluate().isEmpty}',
            );
            return answer;
          },
        ),
      ],
      line: (l10n, scope) =>
          'at the ${scope.watch(const PrefValue(PrefKey('server', 'one')).shown)}',
    );

    setUp(() => log = []);

    testWidgets('saves the answer, has the tick for it, and leaves all as it '
        'was without one', (tester) async {
      final prefs = await testPreferences();
      await _pump(
        tester,
        _treeOf([server()]),
        prefs: prefs,
        preset: FormFactorPreset.phonePortrait,
      );
      answer = null;
      await _tap(tester, find.widgetWithText(NfRow, 'Server'));
      await _tap(tester, find.text('Own'));
      expect(log, ['asked, picker gone: true']);
      expect(prefs.peekRaw('server'), isNull);

      answer = 'own:mine';
      await _tap(tester, find.widgetWithText(NfRow, 'Server'));
      await _tap(tester, find.text('Own'));
      expect(prefs.peekRaw('server'), 'own:mine');
      expect(find.text('at the own:mine'), findsOneWidget);

      await _tap(tester, find.widgetWithText(NfRow, 'Server'));
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Own'),
            matching: find.byType(FocusStop),
          ),
          matching: find.byIcon(NfIcons.check),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets(
    'a value that is not kept, and not shown either, says no more than '
    'that',
    (tester) async {
      await _pump(
        tester,
        _treeOf([
          SwitchRow(
            id: 'player.refused',
            icon: NfIcons.settings,
            title: (_) => 'Refused',
            value: const _Refused(),
          ),
        ]),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.tap(find.widgetWithText(NfRow, 'Refused'));
      await tester.pump();
      bool on() =>
          tester.widget<NfRow>(find.widgetWithText(NfRow, 'Refused')).value!;
      expect(on(), isTrue);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 500));
      expect(on(), isFalse);
      expect(find.text("Couldn't save this."), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'a value that is not kept is spoken of although its row has gone',
    (tester) async {
      const there = PrefKey('there', true);
      final prefs = await testPreferences();
      await _pump(
        tester,
        _treeOf([
          SwitchRow(
            id: 'player.refused',
            icon: NfIcons.settings,
            title: (_) => 'Refused',
            value: const _Refused(),
            shownWhen: (scope) => scope.watch(const PrefValue(there).shown),
          ),
          _volumeRow,
        ]),
        prefs: prefs,
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.tap(find.widgetWithText(NfRow, 'Refused'));
      await prefs.set(there, false);
      await tester.pump();
      await tester.pump();
      expect(find.text('Refused'), findsNothing);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text("Couldn't save this."), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  group("What stands over a page's rows", () {
    Widget preview(BuildContext context) =>
        const SizedBox(height: 120, child: Text('Preview'));

    testWidgets('stays in sight while they scroll', (tester) async {
      await _pump(
        tester,
        _treeOf(fakeRows('player', 40), pinned: preview),
        preset: FormFactorPreset.phonePortrait,
      );
      final at = tester.getTopLeft(find.text('Preview'));
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('player row 0'), findsNothing);
      expect(tester.getTopLeft(find.text('Preview')), at);
      expect(
        tester.getTopLeft(find.byType(ListView)).dy,
        greaterThanOrEqualTo(at.dy + 120),
      );
    });

    testWidgets('is no stop on a TV, where the first row still shows the '
        "page's name", (tester) async {
      await _pump(tester, _treeOf(fakeRows('player', 40), pinned: preview));
      expectFocus('settings-player.row-0');
      await press(tester, 'DDDDDDDDDDDDDDDDDDDDDD');
      await tester.pumpAndSettle();
      expect(find.text('Preview').hitTestable(), findsOneWidget);
      await press(tester, 'UUUUUUUUUUUUUUUUUUUUUUU');
      await tester.pumpAndSettle();
      expectFocus('settings-player.row-0');
    });

    testWidgets('is the first thing in the list of a low window', (
      tester,
    ) async {
      await _pump(
        tester,
        _treeOf(fakeRows('player', 40), pinned: preview),
        preset: FormFactorPreset.phoneLandscape,
      );
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Preview'),
        ),
        findsOneWidget,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('Preview'), findsNothing);
    });

    testWidgets('leaves the rows who they are when the window gets low with '
        'their options open', (tester) async {
      final prefs = await testPreferences();
      await _pump(
        tester,
        _treeOf([_colourRow, ...fakeRows('player', 3)], pinned: preview),
        prefs: prefs,
        preset: FormFactorPreset.desktop,
      );
      State row() => tester.state(
        find.ancestor(
          of: find.text('Colour'),
          matching: find.byType(SettingsRowView),
        ),
      );
      final before = row();
      await _tap(tester, find.widgetWithText(NfRow, 'Colour'));
      tester.view.physicalSize = Size(
        tester.view.physicalSize.width,
        470 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(before.mounted, isTrue);
      await _tap(tester, find.text('Red').last);
      expect(prefs.peekRaw('colour'), 'red');
      expect(row(), same(before));
    });

    testWidgets('includes a sentence about a group, right over its first row', (
      tester,
    ) async {
      await _pump(
        tester,
        _treeOf(fakeRows('player', 2), note: (_) => 'From the next film on.'),
      );
      final note = tester.getRect(find.byType(NfInfoNote));
      final first = tester.getRect(find.widgetWithText(NfRow, 'player row 0'));
      expect(note.bottom, lessThan(first.top));
      expect(first.top - note.bottom, lessThan(16));
      expectFocus('settings-player.row-0');
      await press(tester, 'U');
      expectFocus('settings-player.row-0');
    });
  });
}
