/// The rows of Settings as a layout uses them: a title, a line that stays true,
/// and for a choice its options and a pick. A page holds rows of many types,
/// so nothing here asks a row for the type of its value.
library;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart' show Color, SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfIcons;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart' show PrefKey, Preferences;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/setting_value.dart';
import 'package:skystream/common/settings/settings_row.dart';
import 'package:skystream/common/settings/settings_scope.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/settings_tree_check.dart';

final _l10n = AppLocalizationsEn();

const _autoplay = PrefValue(PrefKey<bool>('autoplay', true));
const _seconds = PrefValue(PrefKey<int?>('seconds', null));

enum _Quality { low, high }

/// Reads whatever it doesn't know as low.
const _quality = MappedPref<String, _Quality>(
  PrefKey('quality', 'low'),
  decode: _readQuality,
  encode: _writeQuality,
);

_Quality _readQuality(String stored) =>
    stored == 'high' ? _Quality.high : _Quality.low;
String _writeQuality(_Quality quality) => quality.name;

bool _whileAutoplayIsOn(SettingsScope scope) => scope.watch(_autoplay.current);

SwitchRow _autoplayRow({SettingsLine? line}) => SwitchRow(
  id: 'player.autoplay',
  icon: NfIcons.settings,
  title: (_) => 'Autoplay',
  value: _autoplay,
  line: line,
);

ChoiceRow<int?> _bufferRow({
  String Function(AppLocalizations l10n, int? seconds)? other,
}) => ChoiceRow<int?>(
  id: 'player.buffer',
  icon: NfIcons.settings,
  title: (_) => 'Buffer',
  value: _seconds,
  options: [
    SettingsOption(null, (_) => 'Auto', line: (_, _) => 'By the device'),
    SettingsOption(60, (_) => '1 minute'),
    SettingsOption(300, (_) => '5 minutes', shownWhen: _whileAutoplayIsOn),
    SettingsOption(1800, (_) => '30 minutes'),
  ],
  other: other,
);

final _qualityRow = ChoiceRow(
  id: 'player.quality',
  icon: NfIcons.settings,
  title: (_) => 'Quality',
  value: _quality,
  options: [
    SettingsOption(_Quality.low, (_) => 'Low'),
    SettingsOption(_Quality.high, (_) => 'High'),
  ],
);

class _DiskFull implements Exception {}

/// A store in memory whose text writes fail with [_DiskFull] while it is [full].
final class _FullDisk extends InMemorySharedPreferencesAsync {
  _FullDisk() : super.empty();

  bool full = true;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => full
      ? Future<bool>.error(_DiskFull())
      : super.setString(key, value, options);
}

/// What a row is told on a phone, over [prefs]. It follows the values these
/// rows show, as rows on a screen do.
ContainerSettingsScope _over(Preferences prefs) {
  final container = ProviderContainer.test(
    overrides: [preferencesProvider.overrideWithValue(prefs)],
  );
  container
    ..listen(_autoplay.current, (_, _) {})
    ..listen(_seconds.current, (_, _) {})
    ..listen(_quality.current, (_, _) {});
  return ContainerSettingsScope(container);
}

/// Saves the option at [place] of [choices], which [row] gave.
Future<void> _saveOf(
  ChoiceRow<Object?> row,
  SettingsChoices choices,
  ContainerSettingsScope scope,
  int place,
) => row.value.save(scope.container.read, choices.options[place].value);

/// Saves the option at [place] of those that [row] offers now.
Future<void> _save(
  ChoiceRow<Object?> row,
  ContainerSettingsScope scope,
  int place,
) => _saveOf(row, row.choices(_l10n, scope), scope, place);

/// What the arrows of [row] lead to now: back, on, and the same when held.
({Object? less, Object? more, Object? farLess, Object? farMore}) _around(
  SteppedRow row,
  ContainerSettingsScope scope,
) {
  final steps = row.steps(_l10n, scope);
  return (
    less: steps.towards(-1, held: false)?.value,
    more: steps.towards(1, held: false)?.value,
    farLess: steps.towards(-1, held: true)?.value,
    farMore: steps.towards(1, held: true)?.value,
  );
}

const _percent = PrefValue(PrefKey<int>('percent', 100));

RangeRow _percentRow({int? heldStep, SettingsLine? line}) => RangeRow(
  id: 'player.percent',
  icon: NfIcons.settings,
  title: (_) => 'Percent',
  value: _percent,
  min: 0,
  max: 200,
  step: 10,
  heldStep: heldStep,
  describe: (_, value) => '$value %',
  line: line,
);

/// Three sizes on a scale.
ChoiceRow<int> _sizeRow(OnTv onTv) => ChoiceRow(
  id: 'player.size',
  icon: NfIcons.settings,
  title: (_) => 'Size',
  value: const PrefValue(PrefKey<int>('size', 20)),
  options: [
    for (final size in const [10, 20, 30]) SettingsOption(size, (_) => '$size'),
  ],
  onTv: onTv,
);

const _white = Color(0xFFFFFFFF);
const _red = Color(0xFFFF0000);

/// Colours by name, one of which stands for every name with "red" in it.
ChoiceRow<String> _colourRow() => ChoiceRow(
  id: 'player.colour',
  icon: NfIcons.settings,
  title: (_) => 'Colour',
  value: const PrefValue(PrefKey<String>('colour', 'white')),
  options: [
    SettingsOption('white', (_) => 'White', swatch: _white),
    SettingsOption(
      'red',
      (_) => 'Red',
      swatch: _red,
      covers: (value) => value.contains('red'),
    ),
    SettingsOption('none', (_) => 'None'),
  ],
  onTv: OnTv.loop,
  otherSwatch: (value) => value == 'blue' ? const Color(0xFF0000FF) : null,
);

void main() {
  test('rows of several types in one list are read and chosen from without '
      'knowing their type', () async {
    final prefs = await testPreferences({'seconds': 60});
    final scope = _over(prefs);
    final rows = <SettingsRow>[
      _autoplayRow(),
      _bufferRow(),
      _qualityRow,
      PageRow(
        id: 'app.developer',
        icon: NfIcons.settings,
        title: (_) => 'Developer options',
        line: (_, _) => 'Logs',
        page: SettingsPageSpec.body(
          id: 'developer',
          title: (_) => 'Developer options',
          body: (_) => const SizedBox(),
        ),
      ),
      ActionRow(
        id: 'about.website',
        icon: NfIcons.settings,
        title: (_) => 'Website',
        onPressed: (_, _) async {},
      ),
      FactRow(
        id: 'about.version',
        icon: NfIcons.settings,
        title: (_) => 'Version',
        value: (_, _) => '3.0.0',
      ),
    ];

    expect(
      [
        for (final row in rows)
          if (row.isShown(scope)) (row.title(_l10n), row.line(_l10n, scope)),
      ],
      [
        ('Autoplay', 'Enabled'),
        ('Buffer', '1 minute'),
        ('Quality', 'Low'),
        ('Developer options', 'Logs'),
        ('Website', null),
        ('Version', '3.0.0'),
      ],
    );

    final picked = <String>[];
    for (final row in rows) {
      if (row is! ChoiceRow<Object?>) continue;
      final choices = row.choices(_l10n, scope);
      picked.add(choices.options[choices.chosen!].label);
      await _saveOf(row, choices, scope, choices.options.length - 1);
    }
    expect(picked, ['1 minute', 'Low']);
    expect(prefs.peekRaw('seconds'), 1800);
    expect(prefs.peekRaw('quality'), 'high');
  });

  group('a switch', () {
    test('says whether it is on, unless it has a line of its own', () async {
      final prefs = await testPreferences();
      final scope = _over(prefs);
      final own = _autoplayRow(
        line: (_, scope) => scope.watch(_autoplay.current) ? 'Goes on' : 'Ends',
      );
      expect(_autoplayRow().line(_l10n, scope), 'Enabled');
      expect(own.line(_l10n, scope), 'Goes on');

      await _autoplay.save(scope.container.read, false);
      await pumpEventQueue();
      expect(_autoplayRow().line(_l10n, scope), 'Disabled');
      expect(own.line(_l10n, scope), 'Ends');
    });
  });

  group('a choice', () {
    test(
      'offers its options with their lines, and says which is chosen',
      () async {
        final scope = _over(await testPreferences({'seconds': 300}));

        final choices = _bufferRow().choices(_l10n, scope);

        expect(
          [for (final option in choices.options) (option.label, option.line)],
          [
            ('Auto', 'By the device'),
            ('1 minute', null),
            ('5 minutes', null),
            ('30 minutes', null),
          ],
        );
        expect(choices.chosen, 2);
        expect(_bufferRow().line(_l10n, scope), '5 minutes');
      },
    );

    test('shows a stored value that is no option as it is, with none chosen, '
        'and keeps it until somebody picks', () async {
      final prefs = await testPreferences({'seconds': 45});
      final scope = _over(prefs);

      expect(_bufferRow().line(_l10n, scope), '45');
      final described = _bufferRow(other: (_, seconds) => '$seconds seconds');
      expect(described.line(_l10n, scope), '45 seconds');
      final choices = described.choices(_l10n, scope);
      expect(choices.chosen, isNull);
      expect(choices.options, hasLength(4));
      expect(prefs.peekRaw('seconds'), 45);

      await _saveOf(described, choices, scope, 1);
      expect(prefs.peekRaw('seconds'), 60);
    });

    test('leaves out an option that is not shown, and still has its text when '
        'it is the one stored', () async {
      final prefs = await testPreferences({'autoplay': false, 'seconds': 300});
      final scope = _over(prefs);

      final choices = _bufferRow().choices(_l10n, scope);

      expect(
        [for (final option in choices.options) option.label],
        ['Auto', '1 minute', '30 minutes'],
      );
      expect(choices.chosen, isNull);
      expect(_bufferRow().line(_l10n, scope), '5 minutes');

      // The place is one of the shown list.
      await _saveOf(_bufferRow(), choices, scope, 2);
      expect(prefs.peekRaw('seconds'), 1800);
    });

    test('a pick is the option that was shown, whatever the row offers by the '
        'time it comes', () async {
      final prefs = await testPreferences();
      final scope = _over(prefs);
      final choices = _bufferRow().choices(_l10n, scope);

      await _autoplay.save(scope.container.read, false);
      await pumpEventQueue();
      expect(_bufferRow().choices(_l10n, scope).options, hasLength(3));

      await _saveOf(_bufferRow(), choices, scope, 3);
      expect(prefs.peekRaw('seconds'), 1800);
    });

    test('a pick that the disk refused can be made again once there is '
        'room', () async {
      final disk = _FullDisk();
      SharedPreferencesAsyncPlatform.instance = disk;
      final scope = _over(await Preferences.open());
      Future<void> pickHigh() => _save(_qualityRow, scope, 1);
      Future<String?> stored() =>
          disk.getString('quality', const SharedPreferencesOptions());

      await expectLater(pickHigh(), throwsA(isA<_DiskFull>()));
      await pumpEventQueue();
      // The app goes on with it until it closes, so it is the one with the
      // tick, and the store knows nothing of it.
      expect(_qualityRow.choices(_l10n, scope).chosen, 1);
      expect(await stored(), isNull);

      disk.full = false;
      await pickHigh();
      expect(await stored(), 'high');
    });

    test('a pick of what is chosen already is saved like any other', () async {
      // Read as low, and stored as it came.
      final prefs = await testPreferences({'quality': 'medium'});
      final scope = _over(prefs);
      final choices = _qualityRow.choices(_l10n, scope);
      expect(choices.chosen, 0);
      expect(prefs.peekRaw('quality'), 'medium');

      await _saveOf(_qualityRow, choices, scope, 0);
      expect(prefs.peekRaw('quality'), 'low');
    });

    test('a pick that could not be kept fails its future', () async {
      SharedPreferencesAsyncPlatform.instance = _FullDisk();
      final scope = _over(await Preferences.open());

      await expectLater(
        _save(_qualityRow, scope, 1),
        throwsA(isA<_DiskFull>()),
      );
      await pumpEventQueue();
      expect(_qualityRow.line(_l10n, scope), 'High');
    });
  });

  group('a choice by steps', () {
    test('goes from an option to its neighbours, and no further than the '
        'ends', () async {
      final prefs = await testPreferences({'size': 10});
      final scope = _over(prefs);
      final row = _sizeRow(OnTv.steps);

      expect(row.steps(_l10n, scope).label, '10');
      expect(row.stepTexts(_l10n, scope), ['10', '20', '30']);
      expect(_around(row, scope), (
        less: null,
        more: 20,
        farLess: null,
        farMore: 20,
      ));
      await prefs.setRaw('size', 30);
      await pumpEventQueue();
      expect(row.steps(_l10n, scope).more, isNull);
      expect(row.steps(_l10n, scope).less!.label, '20');
    });

    test('goes round the ends of a list without an order', () async {
      final prefs = await testPreferences({'size': 10});
      final scope = _over(prefs);
      final row = _sizeRow(OnTv.loop);
      expect(row.steps(_l10n, scope).less!.value, 30);
      await prefs.setRaw('size', 30);
      await pumpEventQueue();
      expect(row.steps(_l10n, scope).more!.value, 10);
    });

    test('goes from a number that is no option to the nearest one that way, '
        'and from anything else to the first', () async {
      final prefs = await testPreferences({'size': 24, 'colour': 'blue'});
      final scope = _over(prefs);
      for (final onTv in [OnTv.steps, OnTv.loop]) {
        final steps = _sizeRow(onTv).steps(_l10n, scope);
        expect(
          (steps.label, steps.less!.value, steps.more!.value),
          ('24', 20, 30),
        );
      }
      await prefs.setRaw('size', 99);
      await pumpEventQueue();
      final past = _sizeRow(OnTv.steps).steps(_l10n, scope);
      expect((past.less!.value, past.more), (30, null));

      final colour = _colourRow().steps(_l10n, scope);
      expect((colour.label, colour.swatch), ('blue', const Color(0xFF0000FF)));
      expect((colour.less!.value, colour.more!.value), ('white', 'white'));
    });

    test(
      'has the colour of its option, and none where that has none',
      () async {
        final prefs = await testPreferences({'colour': 'dark red'});
        final scope = _over(prefs);
        final row = _colourRow();
        expect(row.steps(_l10n, scope).swatch, _red);
        expect(row.steps(_l10n, scope).label, 'Red');
        expect(row.swatchOf(scope), _red);
        await prefs.setRaw('colour', 'none');
        await pumpEventQueue();
        expect(row.steps(_l10n, scope).swatch, isNull);
      },
    );
  });

  group('an option that covers more than it saves', () {
    test('has the tick and the text for all of it', () async {
      final scope = _over(await testPreferences({'colour': 'dark red'}));
      final choices = _colourRow().choices(_l10n, scope);
      expect((choices.chosen, choices.initial), (1, 0));
      expect(_colourRow().line(_l10n, scope), 'Red');
      expect(choices.options.first.swatch, _white);
    });

    test('is what one that asks has to say', () {
      expect(
        () => SettingsOption<int>(1, (_) => 'Own', ask: (_, _) async => 2),
        throwsAssertionError,
      );
    });
  });

  group('a range', () {
    test('says its value, or its own line', () async {
      final scope = _over(await testPreferences({'percent': 150}));
      expect(_percentRow().line(_l10n, scope), '150 %');
      expect(_percentRow().ownLine(_l10n, scope), isNull);
      final own = _percentRow(line: (_, _) => 'Louder');
      expect(
        (own.line(_l10n, scope), own.ownLine(_l10n, scope)),
        ('Louder', 'Louder'),
      );
      expect(_percentRow().stepTexts(_l10n, scope), [
        '0 %',
        '10 %',
        '100 %',
      ], reason: 'one for each number of figures');
    });

    test('goes by a step, by a longer one when held, and always to a step of '
        'the scale', () async {
      final prefs = await testPreferences({'percent': 100});
      final scope = _over(prefs);
      expect(_around(_percentRow(), scope), (
        less: 90,
        more: 110,
        farLess: 90,
        farMore: 110,
      ));
      final row = _percentRow(heldStep: 50);
      expect(_around(row, scope), (
        less: 90,
        more: 110,
        farLess: 50,
        farMore: 150,
      ));
      // From between two steps the nearest one that way is a step gone.
      await prefs.setRaw('percent', 35);
      await pumpEventQueue();
      expect(_around(row, scope), (
        less: 30,
        more: 40,
        farLess: 0,
        farMore: 80,
      ));
    });

    test('stops at its ends, and comes back from past them', () async {
      final prefs = await testPreferences({'percent': 200});
      final scope = _over(prefs);
      final row = _percentRow(heldStep: 50);
      expect(_around(row, scope), (
        less: 190,
        more: null,
        farLess: 150,
        farMore: null,
      ));
      await prefs.setRaw('percent', 180);
      await pumpEventQueue();
      expect(_around(row, scope).farMore, 200);
      await prefs.setRaw('percent', 235);
      await pumpEventQueue();
      expect(_around(row, scope), (
        less: 200,
        more: null,
        farLess: 200,
        farMore: null,
      ));
      await prefs.setRaw('percent', -5);
      await pumpEventQueue();
      expect(_around(row, scope), (
        less: null,
        more: 0,
        farLess: null,
        farMore: 0,
      ));
    });
  });

  group('what is shown', () {
    SwitchRow row(String id, SettingsCondition? shownWhen) => SwitchRow(
      id: id,
      icon: NfIcons.settings,
      title: (_) => id,
      value: _autoplay,
      shownWhen: shownWhen,
    );

    SettingsPageSpec page(List<List<SettingsRow>> groups) => SettingsPageSpec(
      id: 'page',
      title: (_) => 'Page',
      groups: [
        for (final (index, rows) in groups.indexed)
          SettingsGroup(id: 'group-$index', rows: rows, title: (_) => '$index'),
      ],
    );

    test('a row is shown while its condition holds', () async {
      final prefs = await testPreferences();
      final scope = _over(prefs);
      final conditional = row('a.b', _whileAutoplayIsOn);
      expect(row('a.a', null).isShown(scope), isTrue);
      expect(conditional.isShown(scope), isTrue);

      await _autoplay.save(scope.container.read, false);
      await pumpEventQueue();
      expect(conditional.isShown(scope), isFalse);
    });

    test(
      'a page has the rows that are shown, and no group without one',
      () async {
        final scope = _over(await testPreferences());
        final shown = page([
          [row('a.a', (_) => false)],
          [row('a.b', null), row('a.c', (_) => false), row('a.d', null)],
        ]).shown(scope);

        expect([for (final group in shown) group.id], ['group-1']);
        expect([for (final row in shown.single.rows) row.id], ['a.b', 'a.d']);
        expect(shown.single.title!(_l10n), '1');
      },
    );

    test(
      'a row that opens a page is shown while the page has something',
      () async {
        final scope = _over(await testPreferences());
        PageRow opens(SettingsPageSpec page, [SettingsCondition? shownWhen]) =>
            PageRow(
              id: 'a.page',
              icon: NfIcons.settings,
              title: (_) => 'Page',
              line: (_, _) => '',
              page: page,
              shownWhen: shownWhen,
            );
        final some = page([
          [row('a.b', null)],
        ]);
        final none = page([
          [row('a.b', (_) => false)],
          [],
        ]);
        final body = SettingsPageSpec.body(
          id: 'page',
          title: (_) => 'Page',
          body: (_) => const SizedBox(),
        );

        expect(opens(some).isShown(scope), isTrue);
        expect(opens(some, (_) => false).isShown(scope), isFalse);
        expect(opens(none).isShown(scope), isFalse);
        expect(opens(body).isShown(scope), isTrue);
        // However deep the nothing is.
        expect(
          opens(
            page([
              [opens(none)],
            ]),
          ).isShown(scope),
          isFalse,
        );
      },
    );
  });

  test('a row that is made is counted', () {
    // For the test that the app makes none before Settings opens.
    final before = debugSettingsRowsMade;
    _autoplayRow();
    _bufferRow();
    expect(debugSettingsRowsMade, before + 2);
  });

  test('the conditions for a device or a system', () {
    final container = ProviderContainer.test();
    const conditions = {
      'onTouch': onTouch,
      'onTv': onTv,
      'offTv': offTv,
      'onDesktop': onDesktop,
      'onAndroid': onAndroid,
    };
    List<String> holding(DeviceClass device, TargetPlatform platform) => [
      for (final MapEntry(key: name, value: holds) in conditions.entries)
        if (holds(
          ContainerSettingsScope(container, device: device, platform: platform),
        ))
          name,
    ];

    expect(holding(DeviceClass.phone, TargetPlatform.android), [
      'onTouch',
      'offTv',
      'onAndroid',
    ]);
    expect(holding(DeviceClass.tablet, TargetPlatform.iOS), [
      'onTouch',
      'offTv',
    ]);
    expect(holding(DeviceClass.desktop, TargetPlatform.windows), [
      'offTv',
      'onDesktop',
    ]);
    expect(holding(DeviceClass.tv, TargetPlatform.android), [
      'onTv',
      'onAndroid',
    ]);
  });
}
