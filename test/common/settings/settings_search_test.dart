// What a search over Settings finds (plan 6F, Task 6F-12), over a small tree of
// its own. That every row of the app is found is app_settings_test.dart's, and
// the field and the way to a row are settings_search_field_test.dart's.
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Provider, ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKey, Preferences;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../app/support/test_preferences.dart';
import '../../support/settings_tree_check.dart';

/// A text of the app, whose language says which one.
SettingsText _in({required String en, String? hi}) =>
    (l10n) => l10n.localeName == 'hi' ? hi ?? en : en;

ActionRow _row(
  String id,
  SettingsText title, {
  SettingsLine? line,
  SettingsCondition? shownWhen,
}) => ActionRow(
  id: id,
  icon: NfIcons.settings,
  title: title,
  line: line,
  shownWhen: shownWhen,
  onPressed: (_, _) async {},
);

final _look = SettingsPageSpec(
  id: 'look',
  title: _in(en: 'Appearance', hi: 'दिखावट'),
  groups: [
    SettingsGroup(
      id: 'letters',
      title: _in(en: 'Letters'),
      rows: [
        _row('words.size', _in(en: 'Text size', hi: 'आकार')),
        ChoiceRow<String>(
          id: 'words.colour',
          icon: NfIcons.settings,
          title: _in(en: 'Colour', hi: 'रंग'),
          value: const PrefValue(PrefKey<String>('colour', 'white')),
          options: [
            SettingsOption('white', _in(en: 'White')),
            SettingsOption('green', _in(en: 'Señal verde')),
            SettingsOption('gold', _in(en: 'Gold'), shownWhen: onTv),
          ],
        ),
      ],
    ),
  ],
);

final _tree = SettingsTree([
  [
    SettingsSection(
      id: 'words',
      title: _in(en: 'Subtitles', hi: 'उपशीर्षक'),
      line: (_, _) => 'Languages and style',
      icon: NfIcons.key,
      page: SettingsPageSpec(
        id: 'words',
        title: _in(en: 'Subtitles', hi: 'उपशीर्षक'),
        groups: [
          SettingsGroup(
            id: 'default',
            rows: [
              _row(
                'words.language',
                _in(en: 'Language of subtitles'),
                line: (_, _) => 'Hindi',
              ),
              _row('words.remote', _in(en: 'Remote keys'), shownWhen: onTv),
              PageRow(
                id: 'words.look',
                icon: NfIcons.settings,
                title: _look.title,
                line: (_, _) => 'How they look',
                page: _look,
              ),
            ],
          ),
        ],
      ),
    ),
  ],
]);

void main() {
  late Preferences prefs;
  setUp(() async => prefs = await testPreferences());

  SettingsSearch over({
    SettingsTree? tree,
    DeviceClass device = DeviceClass.phone,
    String language = 'en',
  }) => SettingsSearch(
    tree ?? _tree,
    ContainerSettingsScope(
      ProviderContainer.test(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      ),
      device: device,
    ),
    l10n: lookupAppLocalizations(Locale(language)),
    english: lookupAppLocalizations(const Locale('en')),
  );

  /// `<place> <row> <title>` of each hit.
  List<String> found(SettingsSearch search, String query) => [
    for (final hit in search.find(query))
      '${hit.place} ${hit.row ?? '-'} ${hit.title}',
  ];

  test('finds a row by the start of a word, whatever its capitals', () {
    final search = over();
    expect(found(search, 'siz'), ['words/look words.size Text size']);
    expect(found(search, 'TEXT  si'), ['words/look words.size Text size']);
    expect(found(search, 'ize'), isEmpty);
    expect(found(search, 'text colour'), isEmpty);
  });

  test('finds a row by its line and by an option, without accents', () {
    final search = over();
    expect(found(search, 'hindi'), [
      'words words.language Language of subtitles',
    ]);
    expect(found(search, 'senal'), ['words/look words.colour Colour']);
  });

  test('puts what has the words in its title before the others', () {
    // The section's own line has "languages"; the row's title has "Language".
    expect(found(over(), 'language'), [
      'words words.language Language of subtitles',
      'words - Subtitles',
    ]);
  });

  test('takes a page once, and opens it instead of standing on its row', () {
    final search = over();
    expect(found(search, 'appearance'), ['words/look - Appearance']);
    expect(found(search, 'look'), ['words/look - Appearance']);
  });

  test('takes the words of the way only beside one of its own', () {
    final search = over();
    expect(found(search, 'subtitles colour'), [
      'words/look words.colour Colour',
    ]);
    expect(found(search, 'appearance size'), [
      'words/look words.size Text size',
    ]);
    // Not every row of the page.
    expect(found(search, 'subtitles'), [
      'words - Subtitles',
      'words words.language Language of subtitles',
    ]);
  });

  test('finds a row by the caption over its group', () {
    expect(found(over(), 'letters'), [
      'words/look words.size Text size',
      'words/look words.colour Colour',
    ]);
  });

  test('says which way a row lies', () {
    final search = over();
    expect(search.find('subtitles').first.path, isEmpty);
    expect(search.find('subtitles').first.icon, NfIcons.key);
    expect(search.find('appearance').single.path, ['Subtitles']);
    expect(search.find('size').single.path, ['Subtitles', 'Appearance']);
  });

  test('looks in the language of the app and in English', () {
    final search = over(language: 'hi');
    expect(found(search, 'रंग'), ['words/look words.colour रंग']);
    expect(found(search, 'colour'), ['words/look words.colour रंग']);
    expect(found(search, 'उपशीर्षक size'), ['words/look words.size आकार']);
    expect(search.find('size').single.path, ['उपशीर्षक', 'दिखावट']);
  });

  test('has nothing that this device does not show', () {
    expect(found(over(), 'remote'), isEmpty);
    expect(found(over(), 'gold'), isEmpty);
    final tv = over(device: DeviceClass.tv);
    expect(found(tv, 'remote'), ['words words.remote Remote keys']);
    expect(found(tv, 'gold'), ['words/look words.colour Colour']);
  });

  test('leaves out rows whose number changes, and asks for none', () {
    final search = over(
      tree: SettingsTree([
        [
          SettingsSection(
            id: 'own',
            title: (_) => 'Own',
            line: (_, _) => '',
            icon: NfIcons.key,
            page: SettingsPageSpec(
              id: 'own',
              title: (_) => 'Own',
              groups: [
                SettingsGroup(
                  id: 'default',
                  rowsOf: (_) => fail('nobody looks at them'),
                  rows: [_row('own.add', _in(en: 'Add a thing'))],
                ),
              ],
            ),
          ),
        ],
      ]),
    );
    expect(found(search, 'thing'), ['own own.add Add a thing']);
  });

  test('finds nothing for no word at all', () {
    final search = over();
    expect(search.find(''), isEmpty);
    expect(search.find('  – ? '), isEmpty);
  });

  test('passes over a line that says how something stands, and starts nothing '
      'for it', () {
    var counts = 0;
    final counted = Provider<String>((_) {
      counts++;
      return 'Calculating';
    });
    final search = over(
      tree: SettingsTree([
        [
          SettingsSection(
            id: 'space',
            title: _in(en: 'Space'),
            line: (_, scope) => scope.watch(counted),
            searchText: _in(en: 'What the app keeps'),
            icon: NfIcons.key,
            page: SettingsPageSpec(
              id: 'space',
              title: _in(en: 'Space'),
              groups: [
                SettingsGroup(
                  id: 'default',
                  rows: [
                    ActionRow(
                      id: 'space.clear',
                      icon: NfIcons.settings,
                      title: _in(en: 'Clear'),
                      line: (_, scope) =>
                          'Old pictures ${scope.watch(counted)}',
                      searchText: _in(en: 'Old pictures'),
                      onPressed: (_, _) async {},
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ]),
    );
    expect(found(search, 'calculating'), isEmpty);
    expect(found(search, 'pictures'), ['space space.clear Clear']);
    expect(found(search, 'space'), ['space - Space']);
    expect(found(search, 'keeps'), ['space - Space']);
    expect(counts, 0);
  });
}
