import 'package:flutter/widgets.dart' show SizedBox;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineCapabilities, SubtitleStyleField;

import '../../../../common/settings/settings.dart'
    show ActionRow, SettingsRow, SettingsScope, SteppedRow, SwitchRow;
import '../../../../l10n/generated/app_localizations.dart';
import '../../../settings/settings.dart';
import '../../settings/styled_subtitles_row.dart';
import 'player_panel_model.dart';

// Settings shows a sample over these two. Here the film is the sample.
final SettingsRow _size = subtitleSizeRow(
  preview: (_) => const SizedBox.shrink(),
);
final SettingsRow _boxOpacity = subtitleBackgroundOpacityRow(
  preview: (_) => const SizedBox.shrink(),
);

/// The settings that change how the subtitle looks that is on, in the order that
/// Settings has them in; none where nothing can.
///
/// The app draws all of them itself: in a file that it reads ([fileIsOn]), and
/// in a film's own lines where the engine leaves those to it. An engine that
/// draws its lines takes what it says it does, and at once, so nothing waits for
/// the next time the player opens.
List<SettingsRow> subtitleStyleRows(
  EngineCapabilities can, {
  required bool fileIsOn,
}) {
  final byApp = fileIsOn || !can.rendersTextSubtitles;
  bool takes(SubtitleStyleField field) =>
      byApp || can.subtitleStyleFields.contains(field);
  final rows = [
    if (takes(SubtitleStyleField.fontScale)) _size,
    if (takes(SubtitleStyleField.textColor)) subtitleColourRow,
    if (takes(SubtitleStyleField.background)) ...[
      subtitleBackgroundRow,
      _boxOpacity,
    ],
    if (takes(SubtitleStyleField.edgeSize)) subtitleOutlineRow,
    if (takes(SubtitleStyleField.bottomOffset)) subtitlePositionRow,
    if (takes(SubtitleStyleField.bold)) subtitleBoldRow,
    if (takes(SubtitleStyleField.fontFamily)) subtitleFontRow,
    if (takes(SubtitleStyleField.textColor)) subtitleTextOpacityRow,
    if (!fileIsOn && can.assStyleOverride) styledSubtitlesRow,
    if (fileIsOn || can.subtitleEncoding) subtitleEncodingRow,
  ];
  return rows.isEmpty ? rows : [...rows, subtitleResetRow];
}

/// The style page: [rows] with the values that [scope] tells, each of which
/// changes where it stands.
///
/// A press asks for the row's setting. What has several values has no press: the
/// arrows and the buttons go through them.
PanelContent<SettingsRow> subtitleStyleContent(
  List<SettingsRow> rows,
  SettingsScope scope,
  AppLocalizations l10n,
) {
  final shown = [
    for (final row in rows)
      if (row.isShown(scope)) row,
  ];
  return PanelContent([
    PanelSection(
      rows: [
        for (final row in shown)
          if (row is! ActionRow) _rowOf(row, scope, l10n),
      ],
    ),
    PanelSection(
      rows: [
        for (final row in shown)
          if (row is ActionRow) _rowOf(row, scope, l10n),
      ],
    ),
  ], entry: shown.isEmpty ? null : subtitleStyleRowId(shown.first));
}

/// What the page's row for the setting [row] is known by.
String subtitleStyleRowId(SettingsRow row) =>
    row.id.substring(row.id.lastIndexOf('.') + 1);

PanelRow<SettingsRow> _rowOf(
  SettingsRow row,
  SettingsScope scope,
  AppLocalizations l10n,
) {
  final id = subtitleStyleRowId(row);
  final title = row.title(l10n);
  if (row is SteppedRow) {
    final steps = row.steps(l10n, scope);
    return PanelStepper(
      id: id,
      title: title,
      line: row.ownLine(l10n, scope),
      value: steps.label,
      less: steps.less?.label,
      more: steps.more?.label,
      widest: row.stepTexts(l10n, scope),
      canReset: scope.watch(row.picked.shown) != row.picked.initial,
    );
  }
  return PanelOption(
    id: id,
    does: row,
    title: title,
    line: row.line(l10n, scope),
    icon: row is ActionRow ? NfIcons.reset : null,
    toggled: row is SwitchRow ? scope.watch(row.value.shown) : null,
  );
}

/// How the subtitles look, in the words of the first two of [rows]: "22 · White".
/// Null where nothing of it can be changed.
String? subtitleStyleLine(
  List<SettingsRow> rows,
  SettingsScope scope,
  AppLocalizations l10n,
) => rows.isEmpty
    ? null
    : [
        for (final row in rows.take(2))
          if (row is SteppedRow) ?row.line(l10n, scope),
      ].join(' · ');
