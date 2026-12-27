import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../common/settings/settings.dart'
    show ActionRow, SettingsRow, SteppedRow, SwitchRow;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../../../settings/settings.dart' show settingSaver, settingsScopeOf;
import '../../view_models/player_panel_model.dart' show PanelStep;
import '../../view_models/player_subtitle_style.dart';
import '../../select.dart';
import 'panel_host.dart';
import 'panel_rows.dart';

/// How the subtitles look, changed while the film shows them.
///
/// These are Settings' own rows, and what they change is the person's setting
/// from then on. Each changes where it stands, on every device: a list that
/// opens over the film would hide what it is about.
class SubtitleStylePage extends StatelessWidget {
  const SubtitleStylePage(this.panel, {super.key});

  final PanelHost panel;

  @override
  Widget build(BuildContext context) {
    final PanelParts(:playback, :sideCars) = panel.parts;
    // Another file goes on, or the engine says anew what it can.
    return ListenableBuilder(
      listenable: Listenable.merge([sideCars]),
      builder: (context, _) => Select(
        to: playback,
        select: () => playback.capabilities,
        builder: (context, can) => Consumer(
          builder: (context, ref, _) => _rows(
            context,
            ref,
            subtitleStyleRows(can, fileIsOn: sideCars?.active != null),
          ),
        ),
      ),
    );
  }

  Widget _rows(BuildContext context, WidgetRef ref, List<SettingsRow> rows) =>
      PanelRows<SettingsRow>(
        panel: panel,
        id: 'style',
        content: subtitleStyleContent(
          rows,
          settingsScopeOf(context, ref.watch),
          AppLocalizations.of(context)!,
        ),
        onPress: (row) => _press(context, ref, row),
        onStep: (at, step, {required held}) {
          for (final row in rows) {
            if (row is SteppedRow && subtitleStyleRowId(row) == at.id) {
              _step(context, ref, row, step, held: held);
            }
          }
        },
      );

  static void _press(BuildContext context, WidgetRef ref, SettingsRow row) {
    switch (row) {
      case SwitchRow(:final value):
        final on = ref.read(value.shown);
        settingSaver(context, value, rowId: row.id)(!on);
      case ActionRow(:final onPressed):
        unawaited(onPressed(context, ref));
      default:
        break;
    }
  }

  static void _step(
    BuildContext context,
    WidgetRef ref,
    SteppedRow row,
    PanelStep step, {
    required bool held,
  }) {
    if (step == PanelStep.reset) {
      final picked = row.picked;
      return settingSaver(context, picked, rowId: row.id)(picked.initial);
    }
    final save = settingSaver(context, row.setting, rowId: row.id);
    final to = row
        .steps(
          AppLocalizations.of(context)!,
          settingsScopeOf(context, ref.read),
        )
        .towards(step == PanelStep.more ? 1 : -1, held: held);
    if (to != null) save(to.value);
  }
}
