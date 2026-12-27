/// The check of the settings tree finds each fault: every test here hands it a
/// tree with one, and expects that one and no other.
library;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKey, Preferences;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../app/support/test_preferences.dart';
import 'settings_fakes.dart';
import 'settings_tree_check.dart';

const _autoplay = PrefValue(PrefKey<bool>('autoplay', true));
const _expert = PrefValue(PrefKey<bool>('expert', false));
const _seconds = PrefValue(PrefKey<int>('seconds', 60));

/// The texts that the trees below use, in every language.
const _texts = {
  'en': {'settings', 'general', 'enabled', 'disabled', 'playerForwardSeconds'},
  'hi': {'settings', 'general', 'enabled', 'disabled', 'playerForwardSeconds'},
  'kn': {'settings', 'general', 'enabled', 'disabled', 'playerForwardSeconds'},
};

/// [_texts] without [name] in [language].
Map<String, Set<String>> _without(String name, String language) => {
  for (final MapEntry(key: each, value: names) in _texts.entries)
    each: each == language ? names.difference({name}) : names,
};

/// A title like all the others here, for whatever is not about its title.
String _title(AppLocalizations l10n) => l10n.settings;

SwitchRow _switch(
  String id, {
  SettingValue<bool> value = _autoplay,
  SettingsText? title,
  SettingsLine? line,
  SettingsCondition? shownWhen,
}) => SwitchRow(
  id: id,
  icon: NfIcons.settings,
  title: title ?? _title,
  value: value,
  line: line,
  shownWhen: shownWhen,
);

ChoiceRow<int> _choice(
  String id,
  List<SettingsOption<int>> options, {
  SettingValue<int> value = _seconds,
  SettingsCondition? shownWhen,
  String Function(AppLocalizations l10n, int seconds)? other,
}) => ChoiceRow(
  id: id,
  icon: NfIcons.settings,
  title: _title,
  value: value,
  options: options,
  shownWhen: shownWhen,
  other: other,
);

int _within(int value) => value.clamp(10, 100);

/// From 10 to 100, by 45 unless a step is given.
RangeRow _range(
  String id, {
  SettingValue<int> value = _seconds,
  int max = 100,
  int step = 45,
  String Function(AppLocalizations l10n, int value)? describe,
}) => RangeRow(
  id: id,
  icon: NfIcons.settings,
  title: _title,
  value: value,
  min: 10,
  max: max,
  step: step,
  describe: describe ?? (_, value) => '$value',
);

SettingsOption<int> _option(int seconds, {SettingsCondition? shownWhen}) =>
    SettingsOption(seconds, (_) => '$seconds s', shownWhen: shownWhen);

PageRow _opens(String id, SettingsPageSpec page) => PageRow(
  id: id,
  icon: NfIcons.settings,
  title: _title,
  line: (_, _) => '',
  page: page,
);

SettingsPageSpec _page(String id, List<SettingsRow> rows) => SettingsPageSpec(
  id: id,
  title: _title,
  groups: [SettingsGroup(id: 'default', rows: rows)],
);

SettingsSection _section(String id, SettingsPageSpec page) => SettingsSection(
  id: id,
  title: _title,
  line: (_, _) => '',
  icon: NfIcons.settings,
  page: page,
);

/// Player alone, with [rows].
SettingsTree _player(List<SettingsRow> rows) => SettingsTree([
  [_section('player', _page('player', rows))],
]);

void main() {
  /// The store of each device that was looked at.
  final stores = <Preferences>[];
  setUp(stores.clear);

  Future<List<String>> faults(
    SettingsTree tree, [
    Map<String, Set<String>> texts = _texts,
  ]) => settingsTreeFaults(tree, (_, _) async {
    final prefs = await testPreferences();
    stores.add(prefs);
    return ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
  }, texts: texts);

  test('a sound tree has none, and the store is as it was', () async {
    final tree = SettingsTree([
      [
        _section(
          'player',
          SettingsPageSpec(
            id: 'player',
            title: (l10n) => l10n.settings,
            groups: [
              SettingsGroup(
                id: 'default',
                rows: [
                  _switch('player.autoplay', title: (l10n) => l10n.general),
                  _choice('player.seconds', [
                    _option(
                      30,
                      shownWhen: (scope) => scope.watch(_expert.current),
                    ),
                    SettingsOption(60, (l10n) => l10n.playerForwardSeconds(60)),
                  ]),
                ],
              ),
              SettingsGroup(
                id: 'more',
                title: (l10n) => l10n.general,
                rows: [
                  _opens(
                    'player.expert',
                    _page('expert', [_switch('player.on', value: _expert)]),
                  ),
                  FactRow(
                    id: 'player.engine',
                    icon: NfIcons.settings,
                    title: _title,
                    value: (_, _) => 'VLC',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      [],
    ]);

    expect(await faults(tree), isEmpty);
    expect(stores, hasLength(settingsDevices.length));
    for (final prefs in stores) {
      expect(prefs.peek(const PrefKey('autoplay', true)), isTrue);
      expect(prefs.peek(const PrefKey('expert', false)), isFalse);
      expect(prefs.peek(const PrefKey('seconds', 60)), 60);
    }
  });

  test('each device is looked at with what its own container holds, which is '
      'gone afterwards', () async {
    final turns = Provider<bool>((_) => false);
    final tree = _player([
      _switch('player.a'),
      _switch('player.b', shownWhen: (scope) => scope.watch(turns)),
    ]);
    final made = <(DeviceClass, TargetPlatform), ProviderContainer>{};

    final found = await settingsTreeFaults(tree, (device, platform) async {
      final prefs = await testPreferences();
      return made[(device, platform)] = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          turns.overrideWithValue(device == DeviceClass.tv),
        ],
      );
    }, texts: _texts);

    expect(found, ['player.a, player.b: both write "autoplay" (tv, android)']);
    expect(made.keys, settingsDevices);
    for (final container in made.values) {
      expect(() => container.read(turns), throwsStateError);
    }
  });

  group('a double id', () {
    test('of two rows, wherever they are', () async {
      final tree = SettingsTree([
        [
          _section('player', _page('player', [_switch('player.a')])),
        ],
        [
          _section(
            'app',
            _page('app', [
              _opens(
                'app.developer',
                _page('developer', [_switch('player.a', value: _expert)]),
              ),
            ]),
          ),
        ],
      ]);
      expect(await faults(tree), ['player.a: two rows have this id']);
    });

    test('of two rows that no device shows together', () async {
      final tree = _player([
        _switch('player.a', shownWhen: onTv),
        _switch('player.a', shownWhen: offTv),
      ]);
      expect(await faults(tree), ['player.a: two rows have this id']);
    });

    test('of two sections, two pages or two groups', () async {
      SettingsPageSpec body(String id) => SettingsPageSpec.body(
        id: id,
        title: _title,
        body: (_) => const SizedBox(),
      );
      final sections = SettingsTree([
        [_section('player', body('player'))],
        [_section('player', body('player'))],
      ]);
      expect(await faults(sections), ['player: two pages have this place']);

      final pages = _player([
        _opens('player.a', body('controls')),
        _opens('player.b', body('controls')),
      ]);
      expect(await faults(pages), [
        'player/controls: two pages have this place',
      ]);

      final groups = SettingsTree([
        [
          _section(
            'player',
            SettingsPageSpec(
              id: 'player',
              title: _title,
              groups: [
                SettingsGroup(id: 'default', rows: [_switch('player.a')]),
                SettingsGroup(
                  id: 'default',
                  rows: [_switch('player.b', value: _expert)],
                ),
              ],
            ),
          ),
        ],
      ]);
      expect(await faults(groups), ['player: two groups are called default']);
    });
  });

  group('an id in another form', () {
    test('of a page, which no address could lead to', () async {
      final section = SettingsTree([
        [
          _section('Player', _page('Player', [_switch('player.a')])),
        ],
      ]);
      expect(await faults(section), ['Player: no address leads to this place']);

      final page = _player([
        _opens('player.a', _page('seek_bar', [_switch('player.b')])),
      ]);
      expect(await faults(page), [
        'player/seek_bar: no address leads to this place',
      ]);
    });

    test('of a page one level too deep', () async {
      final tree = _player([
        _opens(
          'player.a',
          _page('a', [
            _opens(
              'player.b',
              _page('b', [
                _opens('player.c', _page('c', [_switch('player.d')])),
              ]),
            ),
          ]),
        ),
      ]);
      expect(await faults(tree), [
        'player/a/b/c: no address leads to this place',
      ]);
    });

    test('of a row', () async {
      final tree = _player([
        _switch('player.seekDuration'),
        _switch('volume', value: _expert),
      ]);
      expect(await faults(tree), [
        "player.seekDuration: a row's id is <section>.<row>, in lower case",
        "volume: a row's id is <section>.<row>, in lower case",
      ]);
    });
  });

  group('two rows of one page with one focus stop', () {
    test('as their ids end alike', () async {
      final tree = SettingsTree([
        [
          _section(
            'player',
            SettingsPageSpec(
              id: 'player',
              title: _title,
              groups: [
                SettingsGroup(id: 'default', rows: [_switch('player.size')]),
                SettingsGroup(
                  id: 'more',
                  rows: [_switch('subtitles.size', value: _expert)],
                ),
              ],
            ),
          ),
        ],
      ]);
      expect(await faults(tree), [
        'player: player.size and subtitles.size have one focus stop',
      ]);
    });

    test("as one is called like the page's Back", () async {
      expect(await faults(_player([_switch('player.back')])), [
        "player: the page's Back and player.back have one focus stop",
      ]);
    });

    test('and not on two pages', () async {
      final tree = _player([
        _switch('player.size'),
        _opens(
          'player.more',
          _page('more', [_switch('subtitles.size', value: _expert)]),
        ),
      ]);
      expect(await faults(tree), isEmpty);
    });
  });

  test("a title that is none of the app's texts, wherever it stands", () async {
    String plain(AppLocalizations _) => 'Player';
    SettingsTree tree({
      SettingsText section = _title,
      SettingsText page = _title,
      SettingsText? group,
      SettingsText row = _title,
    }) => SettingsTree([
      [
        SettingsSection(
          id: 'player',
          title: section,
          line: (_, _) => '',
          icon: NfIcons.settings,
          page: SettingsPageSpec(
            id: 'player',
            title: page,
            groups: [
              SettingsGroup(
                id: 'gestures',
                title: group,
                rows: [_switch('player.a', title: row)],
              ),
            ],
          ),
        ),
      ],
    ]);

    expect(await faults(tree()), isEmpty);
    for (final (tree, who) in [
      (tree(section: plain), 'section player'),
      (tree(page: plain), 'page player'),
      (tree(group: plain), 'page player, group gestures'),
      (tree(row: plain), 'player.a'),
    ]) {
      expect(await faults(tree), [
        "$who: its title is none of the app's texts",
      ]);
    }
  });

  group('two rows that write one name', () {
    test('while both are shown', () async {
      final tree = SettingsTree([
        [
          _section('player', _page('player', [_switch('player.a')])),
        ],
        [
          _section('app', _page('app', [_switch('app.b')])),
        ],
      ]);
      expect(await faults(tree), [
        'player.a, app.b: both write "autoplay" (phone, android)',
      ]);
    });

    test('and not when no device shows both', () async {
      final tree = _player([
        _switch('player.a', shownWhen: onTv),
        _switch('player.b', shownWhen: offTv),
      ]);
      expect(await faults(tree), isEmpty);
    });

    test('on the one device that shows both', () async {
      final tree = _player([
        _switch('player.a'),
        _switch('player.b', shownWhen: onTv),
      ]);
      expect(await faults(tree), [
        'player.a, player.b: both write "autoplay" (tv, android)',
      ]);
    });

    test(
      'and not when both of them say so, with the store as it was',
      () async {
        final rows = [
          ChoiceRow<String>(
            id: 'player.box',
            icon: NfIcons.settings,
            title: _title,
            value: fakeBoxColour,
            options: [
              for (final colour in const ['off', 'black', 'grey'])
                SettingsOption(colour, (_) => colour),
            ],
          ),
          _range('player.opacity', value: fakeBoxOpacity, step: 10),
        ];
        // An opacity that is no step, which "Off" takes with it.
        final boxes = <Preferences>[];
        final found = await settingsTreeFaults(_player(rows), (_, _) async {
          final prefs = await testPreferences({'box': 35});
          boxes.add(prefs);
          return ProviderContainer(
            overrides: [preferencesProvider.overrideWithValue(prefs)],
          );
        }, texts: _texts);
        expect(found, isEmpty);
        expect([
          for (final prefs in boxes) prefs.peek(fakeBox),
        ], everyElement(35));
      },
    );

    test('although one of them says so', () async {
      final tree = _player([
        _range('player.opacity', value: fakeBoxOpacity, step: 10),
        _range(
          'player.box',
          value: const MappedPref<int, int>(
            fakeBox,
            decode: _within,
            encode: _within,
          ),
        ),
      ]);
      expect(
        await faults(tree),
        contains(
          'player.opacity, player.box: both write "box" (phone, android)',
        ),
      );
    });

    test('by a form that one of them opens', () async {
      final tree = _player([
        _switch('player.a'),
        ActionRow(
          id: 'player.form',
          icon: NfIcons.settings,
          title: _title,
          onPressed: (_, _) async {},
          writes: const {'autoplay'},
        ),
      ]);
      expect(await faults(tree), [
        'player.a, player.form: both write "autoplay" (phone, android)',
      ]);
    });
  });

  test('two options that save one value', () async {
    final tree = _player([
      _choice('player.seconds', [
        _option(60),
        SettingsOption(60, (_) => 'One minute', shownWhen: onTv),
      ]),
    ]);
    expect(await faults(tree), ['player.seconds: two options save 60']);
  });

  test('two options that stand for one value', () async {
    final tree = _player([
      _choice('player.seconds', [
        _option(60),
        SettingsOption(90, (_) => 'More', covers: (value) => value >= 60),
      ]),
    ]);
    expect(await faults(tree), ['player.seconds: two options stand for 60']);
  });

  group('a range', () {
    test('whose default is no step of it', () async {
      expect(await faults(_player([_range('player.seconds', max: 100)])), [
        'player.seconds: its default, 60, is no step from 10 to 100 by 45',
      ]);
      expect(
        await faults(_player([_range('player.seconds', max: 50, step: 10)])),
        ['player.seconds: its default, 60, is no step from 10 to 50 by 10'],
      );
    });

    test('and none when it is one, its texts are there and its ends are '
        'kept', () async {
      expect(
        await faults(_player([_range('player.seconds', step: 10)])),
        isEmpty,
      );
    });

    test('with a text that is missing for one step', () async {
      final tree = _player([
        _range(
          'player.seconds',
          step: 10,
          describe: (l10n, value) => value == 40 ? l10n.close : '$value',
        ),
      ]);
      expect(await faults(tree), [
        for (final language in const ['en', 'hi', 'kn'])
          'player.seconds asks for "close", which $language has not',
      ]);
    });
  });

  group('a default that is no option', () {
    test('at all', () async {
      final tree = _player([
        _choice('player.seconds', [_option(30), _option(90)]),
      ]);
      expect(await faults(tree), [
        'player.seconds: its default, 60, is no option (phone, android)',
      ]);
    });

    test('where the device does not offer it', () async {
      final tree = _player([
        _choice('player.seconds', [
          _option(30),
          _option(60, shownWhen: onDesktop),
        ]),
      ]);
      expect(await faults(tree), [
        'player.seconds: its default, 60, is no option (phone, android)',
      ]);
    });

    test('and not when its value reads the default as one', () async {
      final tree = _player([
        ChoiceRow<String>(
          id: 'player.colour',
          icon: NfIcons.settings,
          title: _title,
          value: MappedPref(
            const PrefKey<String>('colour', 'clear black'),
            decode: (stored) => stored == 'clear black' ? 'black' : stored,
            encode: (colour) => colour,
          ),
          options: [
            SettingsOption('black', (_) => 'Black'),
            SettingsOption('white', (_) => 'White'),
          ],
        ),
      ]);
      expect(await faults(tree), isEmpty);
    });
  });

  group('a text that is missing in a language', () {
    test('whichever part asks for it', () async {
      SettingsTree tree({
        SettingsText? section,
        SettingsLine? sectionLine,
        SettingsText? page,
        SettingsText? group,
        SettingsText? title,
        SettingsLine? line,
        SettingsText? label,
        SettingsLine? optionLine,
      }) => SettingsTree([
        [
          SettingsSection(
            id: 'player',
            title: section ?? _title,
            line: sectionLine ?? (_, _) => '',
            icon: NfIcons.settings,
            page: SettingsPageSpec(
              id: 'player',
              title: page ?? _title,
              groups: [
                SettingsGroup(
                  id: 'gestures',
                  title: group,
                  rows: [
                    _switch(
                      'player.a',
                      title: title,
                      line: line ?? (_, _) => '',
                    ),
                    _choice('player.seconds', [
                      SettingsOption(60, label ?? (_) => '', line: optionLine),
                    ]),
                  ],
                ),
              ],
            ),
          ),
        ],
      ]);
      String text(AppLocalizations l10n) => l10n.general;
      String line(AppLocalizations l10n, SettingsScope scope) => l10n.general;

      for (final (tree, who) in [
        (tree(section: text), 'section player'),
        (tree(sectionLine: line), 'section player'),
        (tree(page: text), 'page player'),
        (tree(group: text), 'page player, group gestures'),
        (tree(title: text), 'player.a'),
        (tree(line: line), 'player.a'),
        (tree(label: text), 'player.seconds'),
        (tree(optionLine: line), 'player.seconds'),
      ]) {
        expect(await faults(tree, _without('general', 'hi')), [
          '$who asks for "general", which hi has not',
        ]);
        expect(await faults(tree, _without('general', 'kn')), [
          '$who asks for "general", which kn has not',
        ]);
        expect(await faults(tree), isEmpty);
      }
    });

    test('and has a number in it', () async {
      final tree = _player([
        _choice('player.seconds', [
          SettingsOption(60, (l10n) => l10n.playerForwardSeconds(60)),
        ]),
      ]);
      expect(await faults(tree, _without('playerForwardSeconds', 'kn')), [
        'player.seconds asks for "playerForwardSeconds", which kn has not',
      ]);
    });

    test('of a stored value that is no option', () async {
      final tree = _player([
        _choice('player.seconds', [
          _option(60),
        ], other: (l10n, seconds) => l10n.playerForwardSeconds(seconds)),
      ]);
      expect(await faults(tree, _without('playerForwardSeconds', 'hi')), [
        'player.seconds asks for "playerForwardSeconds", which hi has not',
      ]);
    });

    test('of such a value, when the text is made for numbers alone', () async {
      final tree = _player([
        ChoiceRow<int?>(
          id: 'player.seconds',
          icon: NfIcons.settings,
          title: _title,
          value: const PrefValue(PrefKey<int?>('seconds', null)),
          options: [
            SettingsOption(null, (_) => 'Auto'),
            SettingsOption(60, (_) => '60 s'),
          ],
          other: (l10n, seconds) => l10n.playerForwardSeconds(seconds!),
        ),
      ]);
      expect(await faults(tree), isEmpty);
      expect(await faults(tree, _without('playerForwardSeconds', 'kn')), [
        'player.seconds asks for "playerForwardSeconds", which kn has not',
      ]);
    });

    test('also when it is only asked for in another state', () async {
      final tree = _player([_switch('player.a')]);
      expect(await faults(tree, _without('disabled', 'hi')), [
        'player.a asks for "disabled", which hi has not',
      ]);
    });
  });

  group('a condition that throws', () {
    Never broken(SettingsScope scope) => throw StateError('no such device');

    test('of a row', () async {
      final tree = _player([_switch('player.a', shownWhen: broken)]);
      expect(await faults(tree), [
        'player.a: its condition throws Bad state: no such device '
            '(phone, android)',
      ]);
    });

    test('of a row on a page below, by its own name', () async {
      final tree = _player([
        _opens(
          'player.controls',
          _page('controls', [_switch('player.a', shownWhen: broken)]),
        ),
      ]);
      expect(await faults(tree), [
        'player.a: its condition throws Bad state: no such device '
            '(phone, android)',
      ]);
    });

    test('of an option', () async {
      final tree = _player([
        _choice('player.seconds', [
          _option(60),
          _option(90, shownWhen: broken),
        ]),
      ]);
      expect(await faults(tree), [
        "player.seconds: option 90's condition throws Bad state: no such "
            'device (phone, android)',
      ]);
    });

    test('on one device only', () async {
      final tree = _player([
        _switch('player.a', shownWhen: (scope) => onTv(scope) && broken(scope)),
      ]);
      expect(await faults(tree), [
        'player.a: its condition throws Bad state: no such device '
            '(tv, android)',
      ]);
    });

    test('only once another setting is changed', () async {
      final tree = _player([
        _switch('player.autoplay'),
        _choice(
          'player.seconds',
          [_option(60)],
          shownWhen: (scope) => scope.watch(_autoplay.current) || broken(scope),
        ),
      ]);
      expect(await faults(tree), [
        'player.seconds: its condition throws Bad state: no such device '
            '(phone, android, player.autoplay at false)',
      ]);
    });

    test('only once a setting is changed that another one brings up', () async {
      // As a name server's address is asked for once it is a server of one's
      // own, which is only a choice while the servers are used at all.
      final tree = _player([
        _switch('player.expert', value: _expert),
        _choice('player.seconds', [
          _option(60),
          _option(90),
        ], shownWhen: (scope) => scope.watch(_expert.current)),
        _switch(
          'player.autoplay',
          shownWhen: (scope) =>
              scope.watch(_seconds.current) == 60 || broken(scope),
        ),
      ]);
      expect(await faults(tree), [
        'player.autoplay: its condition throws Bad state: no such device '
            '(phone, android, player.expert at true, player.seconds at 90)',
      ]);
    });
  });

  test('a text for a value that is no option, when it always throws', () async {
    final tree = _player([
      _choice('player.seconds', [
        _option(60),
        _option(90),
      ], other: (_, seconds) => throw StateError('not $seconds')),
    ]);
    expect(await faults(tree), [
      'player.seconds: its text for a value that is no option throws '
          'Bad state: not 60',
    ]);
  });

  test('a text that throws is told, and ends nothing', () async {
    final tree = _player([
      _switch('player.a', line: (_, _) => throw StateError('no text')),
      _choice('player.seconds', [_option(30)]),
    ]);
    expect(await faults(tree), [
      'player.a: its line throws Bad state: no text (phone, android)',
      'player.seconds: its default, 60, is no option (phone, android)',
    ]);
  });

  test('a pick that fails', () async {
    final tree = _player([
      _choice(
        'player.seconds',
        [_option(60), _option(90)],
        value: MappedPref(
          const PrefKey<int>('seconds', 60),
          decode: (stored) => stored,
          encode: (seconds) => seconds == 90 ? throw StateError('no') : seconds,
        ),
      ),
    ]);
    expect(await faults(tree), [
      'player.seconds: picking 90 throws Bad state: no (phone, android)',
    ]);
  });

  test('an option that is not read back once it is picked', () async {
    final tree = _player([
      _choice(
        'player.seconds',
        [_option(60), _option(90)],
        value: MappedPref(
          const PrefKey<int>('seconds', 60),
          decode: (stored) => stored,
          // Such as a limit that is lower than what is offered.
          encode: (seconds) => seconds > 80 ? 80 : seconds,
        ),
      ),
    ]);
    expect(await faults(tree), [
      'player.seconds: picking 90 makes it 80 (phone, android)',
    ]);
  });
}
