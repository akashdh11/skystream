/// What Settings' suite walks through, and where its hold ends (plan 6A, Task
/// 6A-8): the app's own Settings, with one section more at its end, whose page
/// is long. The app's pages are short now and grow with each lane's rows, so the
/// hold needs one that stays as it is.
///
/// It knows nothing of the perf harness, so a host test walks the same way
/// (`test/app/settings/settings_hold_ends_test.dart`) and pins both ends.
library;

import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/settings/settings.dart';

/// The section that [withLongPage] adds, the last of the list.
const String longSection = 'long';

/// How many rows its page has: four kinds of rows, one after the other.
const int longRows = 40;

/// The stop on its page that a person comes to first.
const String longPageStart = 'settings-long.row-0';

/// How often Down repeats there from [longPageStart], which makes one move more,
/// and the stop it ends on: twenty stops on, past six facts, which are none.
const int longRepeats = 19;
const String longPageEnd = 'settings-long.row-26';

/// The sections of [app], and [longSection] after them.
SettingsTree withLongPage(SettingsTree app) => SettingsTree([
  ...app.groups,
  [
    SettingsSection(
      id: longSection,
      title: (_) => 'Long page',
      line: (_, _) => '$longRows rows',
      icon: NfIcons.settings,
      page: SettingsPageSpec(
        id: longSection,
        title: (_) => 'Long page',
        groups: [
          for (var first = 0; first < longRows; first += _groupOf)
            SettingsGroup(
              id: 'group-${first ~/ _groupOf}',
              title: (_) => 'Group ${first ~/ _groupOf + 1}',
              rows: [
                for (var at = first; at < first + _groupOf; at++) _row(at),
              ],
            ),
        ],
      ),
    ),
  ],
]);

/// How many rows stand under one caption.
const int _groupOf = 8;

const _setting = PrefValue(PrefKeys.watchHistoryEnabled);

/// A row of each kind in turn, none of which the suite presses: a switch and a
/// choice that read a setting, a row that does something, and a fact.
SettingsRow _row(int at) {
  final id = '$longSection.row-$at';
  final title = 'Row ${at + 1} of the long page';
  return switch (at % 4) {
    0 => SwitchRow(
      id: id,
      icon: NfIcons.history,
      title: (_) => title,
      value: _setting,
      line: (_, _) => 'A switch with a line under its name',
    ),
    1 => ChoiceRow<bool>(
      id: id,
      icon: NfIcons.globe,
      title: (_) => title,
      value: _setting,
      options: [
        SettingsOption(true, (_) => 'The first of two options'),
        SettingsOption(false, (_) => 'The second of two options'),
      ],
    ),
    2 => ActionRow(
      id: id,
      icon: NfIcons.settings,
      title: (_) => title,
      line: (_, _) => 'A row that does something',
      onPressed: (_, _) async {},
    ),
    _ => FactRow(
      id: id,
      icon: NfIcons.info,
      title: (_) => title,
      value: (_, _) => 'A row that only says something',
    ),
  };
}
