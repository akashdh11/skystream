// The style page: which of Settings' rows it has for which engine, and what each
// says and leads to.
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/settings/settings.dart'
    show ChoiceRow, RangeRow, SettingsRow;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/features/player/presentation/view_models/player_subtitle_style.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../app/support/test_preferences.dart';
import '../../../support/player_settings_store.dart';
import '../../../support/settings_tree_check.dart' show ContainerSettingsScope;

const _look = [
  'size',
  'colour',
  'background',
  'background-opacity',
  'outline',
  'position',
  'bold',
  'font',
  'text-opacity',
];

const _all = FakePlayerEngine.everything;
final _none = _all.copyWith(
  subtitleStyleFields: const {},
  assStyleOverride: false,
  subtitleEncoding: false,
);

List<String> _ids(List<SettingsRow> rows) => [
  for (final row in rows) subtitleStyleRowId(row),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = lookupAppLocalizations(const Locale('en'));

  group('It has', () {
    test('every row where the engine can do everything', () {
      expect(_ids(subtitleStyleRows(_all, fileIsOn: false)), [
        ..._look,
        'styled',
        'encoding',
        'reset',
      ]);
    });

    test('no row for what the engine doesn’t list, and none at all where '
        'nothing is left', () {
      expect(
        _ids(
          subtitleStyleRows(
            _none.copyWith(
              subtitleStyleFields: const {
                SubtitleStyleField.fontScale,
                SubtitleStyleField.bottomOffset,
              },
            ),
            fileIsOn: false,
          ),
        ),
        ['size', 'position', 'reset'],
      );
      expect(subtitleStyleRows(_none, fileIsOn: false), isEmpty);
    });

    test('the whole look for what the app draws, whatever the engine lists: a '
        'file, and the lines of an engine that draws none', () {
      expect(_ids(subtitleStyleRows(_none, fileIsOn: true)), [
        ..._look,
        'encoding',
        'reset',
      ]);
      expect(
        _ids(
          subtitleStyleRows(
            _none.copyWith(rendersTextSubtitles: false),
            fileIsOn: false,
          ),
        ),
        [..._look, 'reset'],
      );
      expect(
        _ids(
          subtitleStyleRows(
            _all.copyWith(rendersTextSubtitles: false),
            fileIsOn: false,
          ),
        ),
        contains('styled'),
        reason: 'it draws those itself, and leaves the plain ones to the app',
      );
      expect(
        _ids(subtitleStyleRows(_all, fileIsOn: true)),
        isNot(contains('styled')),
        reason: 'only an engine draws those as their maker wanted',
      );
    });
  });

  group('A row says', () {
    late ContainerSettingsScope scope;

    Future<void> open([Map<String, Object> stored = const {}]) async {
      final prefs = await testPreferences(stored);
      scope = ContainerSettingsScope(
        ProviderContainer.test(
          overrides: [
            preferencesProvider.overrideWithValue(prefs),
            // Which rows there are hangs on the device.
            deviceFactsProvider.overrideWithValue(
              const DeviceFacts(
                isTv: false,
                isDesktopOs: true,
                osLowRamFlag: false,
                is32BitUserland: false,
                totalRamMb: 16384,
              ),
            ),
            ...playerSettingsInPreferences,
          ],
        ),
      );
    }

    List<SettingsRow> rows() => subtitleStyleRows(_all, fileIsOn: false);
    PanelContent<SettingsRow> content() =>
        subtitleStyleContent(rows(), scope, l10n);
    PanelRow<SettingsRow> row(String id) =>
        content().rows.singleWhere((row) => row.id == id);
    PanelStepper<SettingsRow> stepper(String id) =>
        row(id) as PanelStepper<SettingsRow>;

    test('its value, what it would be one step on, and whether it can go back '
        'to the default', () async {
      await open(const {
        'player_sub_size': 28.0,
        'player_sub_outline': 'thick',
      });
      final size = stepper('size');
      expect((size.less, size.value, size.more), ('27', '28', '29'));
      expect(size.canReset, isTrue);
      expect(size.widest, ['10']);

      final outline = stepper('outline');
      expect(
        (outline.less, outline.value, outline.more),
        ('Normal', 'Thick', null),
      );
      expect(stepper('colour').canReset, isFalse);
      expect(stepper('styled').value, 'As made');
    });

    test('an outline that goes by the box until one is chosen, "None" too, and '
        'only then something to take back', () async {
      (String, bool) outline() =>
          (stepper('outline').value, stepper('outline').canReset);
      await open();
      expect(outline(), ('None', false));
      await open(const {'player_sub_bg_opacity': 0.0});
      expect(outline(), ('Thin', false));
      await open(const {
        'player_sub_bg_opacity': 0.0,
        'player_sub_outline': 'none',
      });
      expect(outline(), ('None', true));
      await open(const {'player_sub_outline': 'none'});
      expect(outline(), ('None', true));
    });

    test('nothing about how opaque a box is that isn’t there', () async {
      await open(const {'player_sub_bg_opacity': 0.0});
      expect(stepper('background').value, 'Off');
      expect(content().rows.map((row) => row.id), [
        for (final id in _look)
          if (id != 'background-opacity') id,
        'styled',
        'encoding',
        'reset',
      ]);
    });

    test('that a switch is on, while the page opens on the first row '
        'all the same', () async {
      await open(const {'player_sub_bold': true});
      final bold = row('bold') as PanelOption<SettingsRow>;
      expect((bold.toggled, bold.chosen), (true, null));
      expect(bold.does, isNotNull);
      expect(content().entryRow!.id, 'size');
    });

    test('everything in Hindi and Kannada too', () async {
      await open();
      List<String> words(String language) {
        final l10n = lookupAppLocalizations(Locale(language));
        return [
          l10n.subtitleStyle,
          l10n.resetToDefault,
          for (final row in rows()) ...[
            row.title(l10n),
            if (row is ChoiceRow)
              for (final choice in row.choices(l10n, scope).options)
                choice.label,
            if (row is RangeRow) ...row.stepTexts(l10n, scope),
          ],
        ];
      }

      final english = words('en');
      expect(english, containsAll(['White', 'Thick', 'Bottom', 'Text size']));
      // "22" and "+10%" are the same in all of them.
      final figures = RegExp(r'^[\d\s%+−-]*$');
      for (final language in ['hi', 'kn']) {
        final there = words(language);
        expect(there, hasLength(english.length));
        for (final (i, word) in english.indexed) {
          if (figures.hasMatch(word)) continue;
          expect(there[i], isNot(word), reason: '"$word" in $language');
        }
      }
    });

    test('and the tab’s row says the first two in short', () async {
      await open(const {'player_sub_color': 0xFFFFEB3B});
      expect(subtitleStyleLine(rows(), scope, l10n), '22 · Yellow');
      expect(subtitleStyleLine(const [], scope, l10n), isNull);
    });
  });
}
