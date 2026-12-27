import 'package:flutter/foundation.dart' show defaultTargetPlatform;

import '../../../../../common/settings/settings.dart'
    show ActionRow, SettingsRow, SettingsScope, SteppedRow, SwitchRow;
import '../../view_models/player_panel_model.dart';
import '../../view_models/player_subtitle_style.dart';
import 'panel_pane.dart';

/// What the rows of Settings ask, answered as things are now. A pane that uses it
/// follows the settings itself, `PanelPane.followSettings`.
SettingsScope settingsNow(PanelDesk desk) => SettingsScope(
  device: desk.device,
  platform: defaultTargetPlatform,
  watch: desk.app.read,
);

/// Settings' own rows for how the subtitles look, those that change something in
/// what is on now.
List<SettingsRow> styleRowsNow(PanelDesk desk) => subtitleStyleRows(
  desk.parts.playback.capabilities,
  fileIsOn: desk.parts.sideCars?.active != null,
);

/// How the subtitles look, changed while the film shows them.
///
/// These are Settings' own rows, and what they change is the person's setting from
/// then on.
final class StylePane extends ContentPane<SettingsRow> {
  StylePane(super.desk) {
    // Another file goes on, or the engine says anew what it can.
    if (desk.parts.sideCars case final sideCars?) follow(sideCars);
    followCapabilities();
    followSettings();
  }

  @override
  String get title => l10n.subtitleStyle;

  @override
  PanelContent<SettingsRow> content() =>
      subtitleStyleContent(styleRowsNow(desk), settingsNow(desk), l10n);

  @override
  void ask(SettingsRow does) {
    switch (does) {
      case SwitchRow(:final value):
        desk.app.saver(value, rowId: does.id)(!desk.app.read(value.shown));
      case ActionRow():
        desk.app.act(does);
      default:
        break;
    }
  }

  @override
  void step(String id, PanelStep step, {required bool held}) {
    for (final row in styleRowsNow(desk)) {
      if (row is! SteppedRow || subtitleStyleRowId(row) != id) continue;
      if (step == PanelStep.reset) {
        return desk.app.saver(row.picked, rowId: row.id)(row.picked.initial);
      }
      final save = desk.app.saver(row.setting, rowId: row.id);
      final to = row
          .steps(l10n, settingsNow(desk))
          .towards(step == PanelStep.more ? 1 : -1, held: held);
      if (to != null) save(to.value);
    }
  }
}
