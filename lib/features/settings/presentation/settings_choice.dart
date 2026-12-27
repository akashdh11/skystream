import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfPickerOption, NfRow, showNfPicker;
import 'package:skystream/common/settings/settings.dart'
    show SettingsChoice, SettingsChoices;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the kit's picker of [choices] under [title], and answers with the
/// option that was picked, or with null when the person left it as it was (plan
/// 6A, R6).
///
/// [context] is the row that opens it. On a tablet and a desktop a short list
/// opens in a popover under the row, which starts where the row's text does.
/// The focus is back on the row when the picker has gone.
///
/// [note] says something about all of the options, under them. With [resets] the
/// last row is "Reset to Default", which says what the default is, for as long
/// as something else is in force (plan 6B, Ruling 6B-R5). To pick it is to pick
/// the default.
///
/// It answers at the pick, or with [waitUntilGone] once the picker has left the
/// screen.
Future<SettingsChoice?> showSettingsChoices(
  BuildContext context, {
  required String title,
  required SettingsChoices choices,
  String? note,
  bool resets = false,
  bool waitUntilGone = false,
}) async {
  final SettingsChoices(:options, :chosen, :initial) = choices;
  final reset = resets && initial != null && initial != chosen
      ? options[initial]
      : null;
  final place = await showNfPicker(
    context,
    title: title,
    options: [
      for (final option in options)
        NfPickerOption(option.label, line: option.line, swatch: option.swatch),
      if (reset != null)
        NfPickerOption(
          AppLocalizations.of(context)!.resetToDefault,
          line: reset.label,
          icon: NfIcons.reset,
        ),
    ],
    current: chosen,
    anchor: _fromTextOf(context),
    waitUntilGone: waitUntilGone,
    note: note,
  );
  return place == null
      ? null
      : place < options.length
      ? options[place]
      : reset;
}

/// The box of the row at [context], in the window's coordinates, from where its
/// text starts to its end; null while it has none.
Rect? _fromTextOf(BuildContext context) {
  final row = context.findRenderObject();
  if (row is! RenderBox || !row.attached || !row.hasSize) return null;
  final box = row.localToGlobal(Offset.zero) & row.size;
  final start = NfRow.textStartOf(context);
  return switch (Directionality.of(context)) {
    TextDirection.ltr => Rect.fromLTRB(
      box.left + start,
      box.top,
      box.right,
      box.bottom,
    ),
    TextDirection.rtl => Rect.fromLTRB(
      box.left,
      box.top,
      box.right - start,
      box.bottom,
    ),
  };
}
