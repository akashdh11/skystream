/// The subtitle rows of Settings: what each offers and says, that a pick reaches
/// the player's settings and the store as v2 wrote it, how the box behind them
/// and its opacity go together (Ruling 6B-R6), and the reset. What the preview
/// draws is test/app/settings/subtitle_preview_test.dart's.
library;

import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfIcons, NfRow, NfToastHost;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/memory_preferences.dart';
import '../../support/player_settings_store.dart';
import '../../support/settings_tree_check.dart' show ContainerSettingsScope;

final _l10n = AppLocalizationsEn();

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

Widget _noPreview(BuildContext context) => const SizedBox();
final _sizeRow = subtitleSizeRow(preview: _noPreview);
final _opacityRow = subtitleBackgroundOpacityRow(preview: _noPreview);

/// The eleven that a reset puts back, each as somebody left it.
const _changed = <String, Object>{
  'player_sub_size': 40.0,
  'player_sub_color': 0xFFEF5350,
  'player_sub_bg': 0xFFFFFFFF,
  'player_sub_bg_opacity': 0.9,
  'player_sub_outline': 'thick',
  'player_sub_raise': 0.15,
  'player_sub_bold': true,
  'player_sub_font': 'serif',
  'player_sub_text_opacity': 0.5,
  'player_sub_encoding': 'Windows-1251',
  'player_styled_subtitles_mine': true,
};

const _fresh = <String, Object>{
  'player_sub_size': 22.0,
  'player_sub_color': 0xFFFFFFFF,
  'player_sub_bg': 0x00000000,
  'player_sub_bg_opacity': 0.75,
  'player_sub_raise': 0.0,
  'player_sub_bold': false,
  'player_sub_font': 'standard',
  'player_sub_text_opacity': 1.0,
  'player_sub_encoding': '',
  'player_styled_subtitles_mine': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Preferences prefs;
  late ContainerSettingsScope scope;

  Future<void> open([Map<String, Object> stored = const {}]) async {
    prefs = await testPreferences(stored);
    scope = ContainerSettingsScope(
      ProviderContainer.test(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          deviceFactsProvider.overrideWithValue(_phone),
          ...playerSettingsInPreferences,
        ],
      ),
    );
  }

  Map<String, Object?> kept(Iterable<String> names) => {
    for (final name in names) name: prefs.peekRaw(name),
  };

  String line(SettingsRow row) => row.line(_l10n, scope)!;

  String? chosen(ChoiceRow<Object?> row) {
    final choices = row.choices(_l10n, scope);
    return choices.chosen == null
        ? null
        : choices.options[choices.chosen!].label;
  }

  Future<void> pick(ChoiceRow<Object?> row, String label) => row.value.save(
    scope.container.read,
    row
        .choices(_l10n, scope)
        .options
        .singleWhere((option) => option.label == label)
        .value,
  );

  test('say this while nobody has picked anything, and a fresh install\'s '
      'stored clear black is the Black box at 75 %', () async {
    for (final stored in [
      const <String, Object>{},
      const {'player_sub_bg': 0x00000000, 'player_sub_bg_opacity': 0.75},
    ]) {
      await open(stored);
      expect(
        [
          for (final SettingsRow row in [
            subtitleDefaultRow,
            _sizeRow,
            subtitleColourRow,
            subtitleBackgroundRow,
            _opacityRow,
            subtitleOutlineRow,
            subtitlePositionRow,
            subtitleBoldRow,
            subtitleFontRow,
            subtitleTextOpacityRow,
            subtitleEncodingRow,
            subtitleResetRow,
          ])
            line(row),
        ],
        [
          'Auto',
          '22',
          'White',
          'Black',
          '75%',
          'None',
          'Bottom',
          'Disabled',
          'Default',
          '100%',
          'Auto',
          'Back to white text at size 22',
        ],
        reason: '$stored',
      );
      expect(chosen(subtitleBackgroundRow), 'Black', reason: '$stored');
      expect(_opacityRow.isShown(scope), isTrue, reason: '$stored');
    }
  });

  test('offer what v2 and the player offer', () async {
    await open();
    List<String> offered(ChoiceRow<Object?> row) => [
      for (final option in row.choices(_l10n, scope).options) option.label,
    ];
    expect(offered(subtitleDefaultRow), ['Auto', 'Off']);
    expect(offered(subtitleColourRow), [
      'White',
      'Yellow',
      'Cyan',
      'Green',
      'Magenta',
      'Red',
      'Black',
    ]);
    expect(offered(subtitleBackgroundRow), [
      'Off',
      'Black',
      'Dark grey',
      'White',
    ]);
    expect(offered(subtitleOutlineRow), ['None', 'Thin', 'Normal', 'Thick']);
    expect(offered(subtitlePositionRow), [
      'Bottom',
      '+5%',
      '+10%',
      '+15%',
      '+20%',
    ]);
    expect(offered(subtitleFontRow), ['Default', 'Serif', 'Monospace']);
    expect(offered(subtitleTextOpacityRow), ['25%', '50%', '75%', '100%']);
    expect(offered(subtitleEncodingRow), [
      'Auto',
      'Central European',
      'Cyrillic',
      'Western',
      'Greek',
      'Turkish',
      'Hebrew',
      'Arabic',
      'Baltic',
      'Vietnamese',
    ]);
    expect((_sizeRow.min, _sizeRow.max, _sizeRow.step), (10, 80, 1));
    expect((_opacityRow.min, _opacityRow.max, _opacityRow.step), (10, 100, 5));
    // Every colour is shown, and no box is no colour.
    for (final row in <ChoiceRow<Object?>>[
      subtitleColourRow,
      subtitleBackgroundRow,
    ]) {
      expect(
        [
          for (final option in row.choices(_l10n, scope).options)
            if (option.swatch == null) option.label,
        ],
        [if (row == subtitleBackgroundRow) 'Off'],
      );
    }
  });

  test('keep a pick where the player reads it, under the name and in the form '
      'v2 stored it', () async {
    await open();
    for (final (row, label, name, stored) in [
      (subtitleDefaultRow, 'Off', 'player_subtitle_default', 'off'),
      (subtitleColourRow, 'Yellow', 'player_sub_color', 0xFFFFEB3B),
      (subtitleBackgroundRow, 'Dark grey', 'player_sub_bg', 0xFF303030),
      (subtitleOutlineRow, 'Normal', 'player_sub_outline', 'normal'),
      (subtitlePositionRow, '+15%', 'player_sub_raise', 0.15),
      (subtitleFontRow, 'Monospace', 'player_sub_font', 'monospace'),
      (subtitleTextOpacityRow, '25%', 'player_sub_text_opacity', 0.25),
      (subtitleEncodingRow, 'Greek', 'player_sub_encoding', 'Windows-1253'),
    ]) {
      await pick(row, label);
      expect(prefs.peekRaw(name), stored, reason: row.id);
      expect((line(row), chosen(row)), (label, label), reason: row.id);
      expect(row.value.names, contains(name), reason: row.id);
    }
    await _sizeRow.value.save(scope.container.read, 63);
    await _opacityRow.value.save(scope.container.read, 80);
    await subtitleBoldRow.value.save(scope.container.read, true);
    expect(
      kept(['player_sub_size', 'player_sub_bg_opacity', 'player_sub_bold']),
      {
        'player_sub_size': 63.0,
        'player_sub_bg_opacity': 0.8,
        'player_sub_bold': true,
      },
    );
    final settings = scope.container.read(playerSettingsProvider).requireValue;
    expect(
      (
        settings.subtitleDefault,
        settings.subtitleSize,
        settings.subtitleColor,
        settings.subtitleBackgroundColor,
        settings.subtitleBackgroundOpacity,
        settings.subtitleOutline,
        settings.subtitleRaise,
        settings.subtitleBold,
        settings.subtitleFont,
        settings.subtitleTextOpacity,
        settings.subtitleEncoding,
      ),
      (
        SubtitleDefault.off,
        63.0,
        0xFFFFEB3B,
        0xFF303030,
        0.8,
        SubtitleOutline.normal,
        0.15,
        true,
        SubtitleFont.monospace,
        0.25,
        'Windows-1253',
      ),
    );
  });

  group('the box and its opacity:', () {
    const box = ['player_sub_bg', 'player_sub_bg_opacity'];

    test('off keeps the colour and hides the opacity, and a colour picked '
        'then comes at 75 %', () async {
      await open({'player_sub_bg': 0xFF303030, 'player_sub_bg_opacity': 0.8});
      await pick(subtitleBackgroundRow, 'Off');
      expect(kept(box), {
        'player_sub_bg': 0xFF303030,
        'player_sub_bg_opacity': 0.0,
      });
      expect(line(subtitleBackgroundRow), 'Off');
      expect(_opacityRow.isShown(scope), isFalse);

      await pick(subtitleBackgroundRow, 'White');
      expect(kept(box), {
        'player_sub_bg': 0xFFFFFFFF,
        'player_sub_bg_opacity': 0.75,
      });
      expect(_opacityRow.isShown(scope), isTrue);
      expect(line(_opacityRow), '75%');
    });

    test('another colour keeps the opacity', () async {
      await open({'player_sub_bg': 0xFF303030, 'player_sub_bg_opacity': 0.35});
      expect(line(_opacityRow), '35%');
      final steps = _opacityRow.steps(_l10n, scope);
      expect((steps.less!.label, steps.more!.label), ('30%', '40%'));
      await pick(subtitleBackgroundRow, 'Black');
      expect(kept(box), {
        'player_sub_bg': 0xFF000000,
        'player_sub_bg_opacity': 0.35,
      });
    });

    test('an opacity that still waits does not bring a box back that was '
        'switched off after it, and one set before a colour stays', () async {
      await open({'player_sub_bg': 0xFF000000, 'player_sub_bg_opacity': 0.5});
      final edits = scope.container.read(settingEditsProvider.notifier);
      void set(SettingValue<Object?> setting, Object? value) =>
          edits.set(setting, value, onLost: (_, error) => fail('$error'));
      set(_opacityRow.value, 60);
      set(_opacityRow.value, 90);
      set(subtitleBackgroundRow.value, null);
      expect(line(subtitleBackgroundRow), 'Off');
      expect(_opacityRow.isShown(scope), isFalse);
      await pumpEventQueue();
      expect(scope.container.read(settingEditsProvider), isEmpty);
      expect(prefs.peekRaw('player_sub_bg_opacity'), 0.0);

      set(subtitleBackgroundRow.value, 0xFF303030);
      // At once at the opacity it will have, before anything is stored.
      expect(line(_opacityRow), '75%');
      set(_opacityRow.value, 70);
      set(subtitleBackgroundRow.value, 0xFFFFFFFF);
      await pumpEventQueue();
      expect(kept(box), {
        'player_sub_bg': 0xFFFFFFFF,
        'player_sub_bg_opacity': 0.7,
      });
    });
  });

  test('show a stored value that nobody offers as what it is', () async {
    await open({
      'player_sub_size': 17.5,
      'player_sub_color': 0x00FF8800,
      'player_sub_bg': 0x00123456,
      'player_sub_bg_opacity': 0.05,
      'player_sub_raise': 0.07,
      'player_sub_text_opacity': 0.6,
      'player_sub_encoding': 'Windows-874',
    });
    for (final (row, text) in <(ChoiceRow<Object?>, String)>[
      (subtitleColourRow, '#FF8800'),
      (subtitleBackgroundRow, '#123456'),
      (subtitlePositionRow, '+7%'),
      (subtitleTextOpacityRow, '60%'),
    ]) {
      expect((line(row), chosen(row)), (text, null), reason: row.id);
    }
    // One that this build can't read is Auto, for the player too.
    expect(
      (line(subtitleEncodingRow), chosen(subtitleEncodingRow)),
      ('Auto', 'Auto'),
    );
    // As the player draws them, whatever opacity came with the colour.
    expect(subtitleColourRow.swatchOf(scope), const Color(0xFFFF8800));
    expect(subtitleBackgroundRow.swatchOf(scope), const Color(0xFF123456));
    expect(line(_opacityRow), '5%');
    expect(_opacityRow.steps(_l10n, scope).more!.label, '10%');
    // The remote's steps go to the nearest that are offered, and where there is
    // no order to the first.
    final position = subtitlePositionRow.steps(_l10n, scope);
    expect((position.less!.label, position.more!.label), ('+5%', '+10%'));
    final opacity = subtitleTextOpacityRow.steps(_l10n, scope);
    expect((opacity.less!.label, opacity.more!.label), ('50%', '75%'));
    final colour = subtitleColourRow.steps(_l10n, scope);
    expect((colour.less!.label, colour.more!.label), ('White', 'White'));
  });

  group('Reset', () {
    /// The page with [row] alone, and a [store] of the player's settings.
    Future<ProviderContainer> show(
      WidgetTester tester,
      Preferences Function(Map<String, Object> stored) store,
    ) async {
      prefs = store({
        ..._changed,
        'player_subtitle_default': 'off',
        'player_seek_duration': 30,
      });
      await pumpAppScreen(
        tester,
        NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: SettingsPlacePage(
            tree: _resetAlone,
            place: SettingsPlace.tryParse('subtitles')!,
            onGo: (_) {},
          ),
        ),
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          ...playerSettingsInPreferences,
        ],
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(SettingsPlacePage)),
      );
    }

    testWidgets('puts all eleven back at a press, and nothing else', (
      tester,
    ) async {
      final container = await show(tester, _Store.new);
      await tester.tap(find.text('Reset subtitle appearance'));
      await tester.pumpAndSettle();
      expect(kept(_fresh.keys), _fresh);
      expect(kept(['player_subtitle_default', 'player_seek_duration']), {
        'player_subtitle_default': 'off',
        'player_seek_duration': 30,
      });
      final settings = container.read(playerSettingsProvider).requireValue;
      expect(settings.subtitleSize, 22);
      expect(settings.subtitleDefault, SubtitleDefault.off);
      expect(container.read(settingEditsProvider), isEmpty);
    });

    testWidgets('stays on a TV\'s screen when it brings the opacity back above '
        'itself', (tester) async {
      prefs = await testPreferences({
        ..._changed,
        'player_sub_bg_opacity': 0.0,
      });
      final note = SettingsNote()..leave(SettingsPlace.tryParse('subtitles')!);
      addTearDown(note.dispose);
      await pumpAppScreen(
        tester,
        NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: SettingsScreen(
            tree: _wholePage,
            open: SettingsPlace.tryParse('subtitles'),
            twoPanes: true,
            onGo: (_) {},
            note: note,
          ),
        ),
        preset: FormFactorPreset.tv,
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          deviceFactsProvider.overrideWithValue(_phone),
          ...playerSettingsInPreferences,
        ],
      );
      await tester.pumpAndSettle();
      final opacity = find.text(_opacityRow.title(_l10n));
      expect(opacity, findsNothing);
      await press(tester, 'DDDDDDDDDDDD');
      await tester.pumpAndSettle();
      expectFocus('settings-subtitles.reset');
      Rect reset() => tester.getRect(
        find.widgetWithText(NfRow, 'Reset subtitle appearance'),
      );
      expect(reset().bottom, lessThanOrEqualTo(540));

      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('player_sub_bg_opacity'), 0.75);
      expectFocus('settings-subtitles.reset');
      expect(reset().bottom, lessThanOrEqualTo(540));
      await press(tester, 'UUUUUUU');
      await tester.pumpAndSettle();
      expect(opacity, findsWidgets);
    });

    testWidgets('waits for a value that is still being saved, so that it '
        'cannot come back', (tester) async {
      final held = Completer<void>();
      final container = await show(
        tester,
        (stored) => _Store(stored, holds: held.future),
      );
      container
          .read(settingEditsProvider.notifier)
          .set(_sizeRow.value, 77, onLost: (_, error) => fail('$error'));
      await tester.pump();
      await tester.tap(find.text('Reset subtitle appearance'));
      await tester.pump();
      expect(prefs.peekRaw('player_sub_size'), 40.0);
      held.complete();
      await tester.pumpAndSettle();
      expect(kept(_fresh.keys), _fresh);
      expect(
        container.read(playerSettingsProvider).requireValue.subtitleSize,
        22,
      );
    });

    testWidgets('says so when it cannot be kept', (tester) async {
      await show(tester, FullPreferences.new);
      await tester.tap(find.text('Reset subtitle appearance'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text("Couldn't save this."), findsOneWidget);
      expect(kept(_changed.keys), _changed);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  });
}

final _resetAlone = SettingsTree([
  [
    SettingsSection(
      id: 'subtitles',
      title: (_) => 'Subtitles',
      line: (_, _) => '',
      icon: NfIcons.captions,
      page: SettingsPageSpec(
        id: 'subtitles',
        title: (_) => 'Subtitles',
        groups: [
          SettingsGroup(id: 'default', rows: [subtitleResetRow]),
        ],
      ),
    ),
  ],
]);

final _wholePage = SettingsTree([
  [
    SettingsSection(
      id: 'subtitles',
      title: (_) => 'Subtitles',
      line: (_, _) => '',
      icon: NfIcons.captions,
      page: SettingsPageSpec(
        id: 'subtitles',
        title: (_) => 'Subtitles',
        groups: [
          SettingsGroup(
            id: 'default',
            rows: [
              subtitleDefaultRow,
              _sizeRow,
              subtitleColourRow,
              subtitleBackgroundRow,
              _opacityRow,
              subtitleOutlineRow,
              subtitlePositionRow,
              subtitleBoldRow,
              subtitleFontRow,
              subtitleTextOpacityRow,
              subtitleEncodingRow,
              subtitleResetRow,
            ],
          ),
        ],
      ),
    ),
  ],
]);

/// Preferences whose first write waits for [holds].
final class _Store extends MemoryPreferences {
  _Store(super.stored, {this.holds});

  Future<void>? holds;

  @override
  Future<void> setRaw(String name, Object? value) async {
    final wait = holds;
    holds = null;
    await wait;
    await super.setRaw(name, value);
  }
}
