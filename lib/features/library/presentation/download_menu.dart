/// The menu of a row under Library's Downloads (plan 5A, 5A-R10), as data. The
/// app's one presenter shows it (`showCardActions`).
library;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show IconData, SingleActivator;
import 'package:nightfall/nightfall.dart' show NfIcons, NfMenuAction;
import 'package:skystream/features/library/application/downloads_list.dart'
    show RowAction;
import 'package:skystream/features/library/presentation/download_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the menu of a row offers.
enum DownloadAction {
  /// What the row's own first button does ([RowAction]).
  go,

  /// Opens the card of a show, or closes it.
  episodes,

  /// Opens the title's page.
  details,

  /// Begins picking, with the row ticked.
  select,

  /// Asks to delete the row's downloads, or to stop the one that is on its way.
  delete,

  /// While picking: ticks every download, or none any more.
  all,

  /// While picking: asks to delete what is ticked.
  deleteTicked,

  /// Ends the picking.
  done,
}

/// The key that picks Delete, wherever focus is in the menu.
const SingleActivator _delete = SingleActivator(LogicalKeyboardKey.delete);

/// The glyph of a row's first button, and of the same in its menu.
IconData downloadActionIcon(RowAction action) => switch (action) {
  RowAction.pause => NfIcons.pause,
  RowAction.resume || RowAction.play => NfIcons.play,
  RowAction.retry => NfIcons.refresh,
  RowAction.again => NfIcons.download,
};

/// The actions of a row, in order. [isOpen] is null for a row that is no show's
/// card, [go] is what the row's first button does, null when it has none, and
/// [canOpen] says whether there is a page to open. [isOnItsWay] is for a download
/// that isn't finished and hasn't failed: that is cancelled, and never deleted.
///
/// While somebody is picking, [ticked] is how many are ticked and [areAll]
/// whether that is every one. The menu is then about those, not about its row,
/// so that a remote gets to Delete without the way up to the bar.
///
/// The first is always harmless: it has focus as the menu opens. Delete is red,
/// and has the Delete key.
List<NfMenuAction<DownloadAction>> downloadActionsOf(
  AppLocalizations l10n, {
  bool? isOpen,
  RowAction? go,
  bool canOpen = false,
  bool isOnItsWay = false,
  int? ticked,
  bool areAll = false,
}) => [
  if (go != null && ticked == null)
    NfMenuAction(
      label: l10n.downloadAction(go),
      value: DownloadAction.go,
      icon: downloadActionIcon(go),
    ),
  if (isOpen != null)
    NfMenuAction(
      label: isOpen ? l10n.libraryHideEpisodes : l10n.libraryShowEpisodes,
      value: DownloadAction.episodes,
      icon: isOpen ? NfIcons.chevronUp : NfIcons.chevronDown,
    ),
  if (ticked == null) ...[
    if (canOpen)
      NfMenuAction(
        label: l10n.viewDetailsAction,
        value: DownloadAction.details,
        icon: NfIcons.info,
      ),
    NfMenuAction(
      label: l10n.librarySelect,
      value: DownloadAction.select,
      icon: NfIcons.select,
    ),
    NfMenuAction(
      label: isOpen != null
          ? l10n.deleteAll
          : isOnItsWay
          ? l10n.libraryCancelDownload
          : l10n.delete,
      value: DownloadAction.delete,
      icon: NfIcons.trash,
      danger: true,
      hint: l10n.keyHintDelete,
      shortcut: _delete,
    ),
  ] else ...[
    NfMenuAction(
      label: areAll ? l10n.libraryDeselectAll : l10n.librarySelectAll,
      value: DownloadAction.all,
      icon: NfIcons.select,
    ),
    if (ticked > 0)
      NfMenuAction(
        label: l10n.libraryDeleteCount(ticked),
        value: DownloadAction.deleteTicked,
        icon: NfIcons.trash,
        danger: true,
        hint: l10n.keyHintDelete,
        shortcut: _delete,
      ),
    NfMenuAction(
      label: l10n.librarySelectDone,
      value: DownloadAction.done,
      icon: NfIcons.check,
    ),
  ],
];
