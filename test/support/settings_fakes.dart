/// Sections, pages and rows of Settings for a test. Each is called what its id
/// says, and stores nothing.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKey;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/settings.dart';

/// The section [id], with [rows] on its page. Its line is `about <id>`.
SettingsSection fakeSection(
  String id,
  List<SettingsRow> rows, {
  SettingsLine? line,
  int Function(SettingsScope scope)? attention,
}) => SettingsSection(
  id: id,
  title: (_) => id,
  line: line ?? (_, _) => 'about $id',
  icon: NfIcons.settings,
  page: fakePage(id, rows),
  attention: attention,
);

/// The page [id], with [rows] in one group.
SettingsPageSpec fakePage(String id, List<SettingsRow> rows) =>
    SettingsPageSpec(
      id: id,
      title: (_) => id,
      groups: [SettingsGroup(id: 'default', rows: rows)],
    );

/// [count] rows that can be pressed and do nothing, `<section>.row-<from>` and
/// on.
List<ActionRow> fakeRows(String section, int count, {int from = 0}) => [
  for (var index = from; index < from + count; index++)
    ActionRow(
      id: '$section.row-$index',
      icon: NfIcons.settings,
      title: (_) => '$section row $index',
      onPressed: (_, _) async {},
    ),
];

/// The row of [section]'s page that opens [page], `<section>.<its id>`.
PageRow fakePageRow(
  String section,
  SettingsPageSpec page, {
  SettingsCondition? shownWhen,
}) => PageRow(
  id: '$section.${page.id}',
  icon: NfIcons.settings,
  title: page.title,
  line: (_, _) => 'about ${page.id}',
  page: page,
  shownWhen: shownWhen,
);

/// A box behind some words that two settings share, stored as one number: its
/// opacity, and 1000 more when it is grey. 0 is none.
const fakeBox = PrefKey<int>('box', 50);

final class _BoxColour extends SettingValue<String> {
  const _BoxColour();

  @override
  ProviderListenable<String> get current =>
      storedPrefProvider(fakeBox)
          .select((box) => box == 0 ? 'off' : (box < 1000 ? 'black' : 'grey'));

  @override
  String get initial => 'black';

  @override
  Set<String> get names => {fakeBox.name};

  @override
  Set<String> get shared => names;

  @override
  Future<void> save(SettingsReader read, String value) async {
    final prefs = read(preferencesProvider);
    final opacity = prefs.peek(fakeBox) % 1000;
    await prefs.set(fakeBox, switch (value) {
      'off' => 0,
      'grey' => 1000 + (opacity == 0 ? 50 : opacity),
      _ => opacity == 0 ? 50 : opacity,
    });
  }
}

final class _BoxOpacity extends SettingValue<int> {
  const _BoxOpacity();

  @override
  ProviderListenable<int> get current =>
      storedPrefProvider(fakeBox).select((box) => box % 1000);

  @override
  int get initial => 50;

  @override
  Set<String> get names => {fakeBox.name};

  @override
  Set<String> get shared => names;

  @override
  Future<void> save(SettingsReader read, int value) async {
    final prefs = read(preferencesProvider);
    await prefs.set(fakeBox, prefs.peek(fakeBox) ~/ 1000 * 1000 + value);
  }
}

/// Its colour: off, black or grey. A colour picked while there is none comes at
/// 50.
const fakeBoxColour = _BoxColour();

/// Its opacity, from 10 to 100.
const fakeBoxOpacity = _BoxOpacity();
