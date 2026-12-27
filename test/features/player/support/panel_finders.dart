/// The rows of the player's options panel as a test of the player reads them,
/// whichever tab has drawn them. The device suites use it too.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfInteractive;
import 'package:skystream/common/sources/source_row.dart' show SourceReach;
import 'package:skystream/common/sources/source_rows_view.dart'
    show SourceRowTile;
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/panel/episode_tile.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_row_tile.dart';

/// What a row says: its name, the line under it or its value, and whether it is
/// the one that is on.
typedef PanelRowSaid = ({String name, String? line, bool on});

PanelRowSaid? _saidBy(Widget widget) => switch (widget) {
  SourceRowTile(:final row) => (
    name: row.title,
    line: row.provider,
    on: row.playing,
  ),
  PanelOptionTile(:final row) => (
    name: row.title,
    line: row.line,
    on: row.isChosen,
  ),
  EpisodeTile(:final row) => (name: row.title, line: row.line, on: row.playing),
  PanelStepperTile(:final row) => (name: row.title, line: row.value, on: false),
  _ => null,
};

/// Every row of the open panel, or those that [are] so, also one that is built
/// and out of sight. A row far down a long list isn't built.
Finder panelRowsThat([bool Function(PanelRowSaid row)? are]) => find.descendant(
  of: find.byKey(PlayerKeys.panel, skipOffstage: false),
  matching: find.byWidgetPredicate(
    (widget) => switch (_saidBy(widget)) {
      final said? => are?.call(said) ?? true,
      null => false,
    },
    description: 'a row of the options panel',
    skipOffstage: false,
  ),
  skipOffstage: false,
);

/// The row called [name].
Finder panelRow(String name) => panelRowsThat((row) => row.name == name);

/// What the rows of the open panel say, from the top.
List<PanelRowSaid> panelRowsSaid(WidgetTester tester) => [
  for (final tile in tester.widgetList(panelRowsThat())) _saidBy(tile)!,
];

/// The names of the rows of the open panel, from the top.
List<String> panelRows(WidgetTester tester) => [
  for (final row in panelRowsSaid(tester)) row.name,
];

/// The names of those that are on.
List<String> panelRowsOn(WidgetTester tester) => [
  for (final row in panelRowsSaid(tester))
    if (row.on) row.name,
];

/// The name of the row that has the focus, or null when none does.
String? focusedPanelRow() {
  String? name;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    name = _saidBy(element.widget)?.name;
    return name == null;
  });
  return name;
}

/// What the sources in the open panel say of whether they can be reached, from
/// the top. It is asked of the row, for not each has a word for it: a check on
/// its way is a ring, and the source that plays says that it does.
List<SourceReach> sourceReaches(WidgetTester tester) => [
  for (final tile in tester.widgetList(panelRowsThat()))
    if (tile case SourceRowTile(:final row)) row.reach,
];

/// The tab in the strip of the open panel that opens [tab].
Finder panelTab(PlayerPanelTab tab) => find.descendant(
  of: find.byKey(PlayerKeys.panel),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is NfInteractive &&
        widget.stopId == 'player.panel.tabs.${tab.name}',
    description: 'the ${tab.name} tab of the options panel',
  ),
);

/// Brings [tab] into view in the strip: where not all have room, the last of
/// them stand out of it.
Future<void> showPanelTab(WidgetTester tester, PlayerPanelTab tab) async {
  await tester.ensureVisible(panelTab(tab));
  await tester.pump();
}

/// Opens [tab] of the open panel as a finger does.
Future<void> pressPanelTab(WidgetTester tester, PlayerPanelTab tab) async {
  await showPanelTab(tester, tab);
  await tester.tap(panelTab(tab));
}
