import 'package:skystream/common/settings/settings.dart';

/// The page that stands beside the list of the sections, where Settings has two
/// panes (plan 6A, R4): the first of these that this device shows now.
///
/// 1. The section the arrow keys [rest] on: its own page, or the page that is
///    open in it when it is the section of [place].
/// 2. [place], which the location names, or the nearest page above it (R2).
/// 3. The section whose page was shown [last]: its own page.
/// 4. The first section's.
///
/// So a page that is open in one section isn't on show while the keys rest on
/// another, and is there again as they come back. Null when the tree has
/// nothing to show at all.
SettingsPlace? settingsShownPlace(
  SettingsTree tree,
  SettingsScope scope, {
  String? rest,
  SettingsPlace? place,
  String? last,
}) {
  final asked = [
    if (rest != null && rest != place?.section) SettingsPlace.tryParse(rest),
    place,
    if (last != null) SettingsPlace.tryParse(last),
  ];
  for (final at in asked.nonNulls) {
    if (tree.nearest(at, scope) case final shown?) return shown;
  }
  final first = tree.shown(scope).firstOrNull;
  return first == null ? null : SettingsPlace.tryParse(first.id);
}

/// Where the focus shows, as far as Back goes by it ([SettingsBack]).
enum SettingsFocus {
  /// Nowhere: nothing has it, or it doesn't show, as while a person uses a
  /// finger or a mouse.
  none,

  /// On a section in the list.
  list,

  /// On the page beside it: a row, or its Back.
  page,

  /// Outside Settings: on the TV's rail or the pill.
  chrome,
}

/// What Back and Esc do in Settings with two panes (plan 6A, §5). One press is
/// one step.
enum SettingsBack {
  /// Closes the page that was opened in the pane.
  closesPage,

  /// Takes the focus from the page to its section.
  toSection;

  /// The step to take now, or null when Back isn't Settings' and the shell goes
  /// on, to the rail, the start tab or out of the app.
  ///
  /// [opened] says whether the pane shows a page that was opened from another.
  /// With the focus on the list or outside, Back closes nothing: the person is
  /// on the way out, and a page would close behind their back.
  static SettingsBack? of({
    required bool opened,
    required SettingsFocus focus,
  }) => switch (focus) {
    SettingsFocus.list || SettingsFocus.chrome => null,
    SettingsFocus.none => opened ? closesPage : null,
    SettingsFocus.page => opened ? closesPage : toSection,
  };
}
