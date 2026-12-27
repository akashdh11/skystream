/// A card's actions (plan 3E, Ruling 3E-11; R3-35 to R3-38, LIB-21 to
/// LIB-24): what a browse card's menu offers, as data, and the one presenter
/// that shows them, the kit's menu (rule 10).
library;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        ModalRoute,
        Navigator,
        NavigatorState,
        Offset,
        SingleActivator,
        WidgetsBinding;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        NfIcons,
        NfMenuAction,
        NfToast,
        NfToastKind,
        NfToasts,
        showNfMenu;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a card's menu offers.
enum CardAction {
  /// Opens the title's page.
  viewDetails,

  /// Bookmarks the title (`BookmarkToggle.add`).
  addBookmark,

  /// Removes the title's bookmark (`BookmarkToggle.remove`).
  removeBookmark,

  /// Opens the person's collections, to tick those the title is to be in
  /// (`showAddToCollection`).
  addToCollection,

  /// Takes the title out of the collection whose page the card is on.
  takeOutOfCollection,

  /// Takes the title out of "For you", for good.
  notInterested,

  /// Takes the title out of Continue watching's history.
  removeFromHistory,

  /// Removes the title's progress from the person's Trakt account, behind a
  /// confirm (plan 3H, Ruling 3H-11).
  removeFromTrakt,

  /// Takes the title off the person's watchlist at TMDB (batch 2, part B).
  removeFromTmdbWatchlist,
}

/// Which card a menu is for, which says what it offers ([cardActionsOf]).
enum CardKind {
  /// A title's poster: Home's rails, the grid page's cards, and plans 3F's,
  /// 3G's and 3S's.
  poster,

  /// A row of Continue watching.
  continueWatching,

  /// A card of Home's synced row, "Synced from Trakt" (plan 3H, Ruling
  /// 3H-11).
  synced,

  /// A title on the page of the person's watchlist at TMDB (batch 2, part B).
  tmdbWatchlist,
}

/// The key that picks a menu's remove action, wherever focus is in it. On an
/// Apple keyboard that is the one that reports itself as Backspace, too.
const SingleActivator _delete = SingleActivator(LogicalKeyboardKey.delete);

/// The root navigators a card's menu is open on (Ruling 3E-42, M1): one card
/// menu at a time on each. Held weakly, so a navigator that goes takes its
/// mark with it, as a test's does at its end, whether or not its menu ever
/// answered.
final Expando<bool> _menuOpenOn = Expando<bool>('card menu open');

/// The actions of a [kind] card's menu, in [l10n]'s words, in order (R3-35),
/// each in the app's sentence case:
/// - **a poster's**: View details, then Add to a collection, on a collection's
///   page ([inCollection]) Remove from this collection, and last Add to
///   bookmarks, or Remove from bookmarks when the card's title is [bookmarked]
///   (`viewDetailsAction`, Ruling 3E-42, M5); and after them Not interested, for
///   one that is only [suggested];
/// - **Continue watching's**: View details, then Remove from history, which
///   is destructive (`viewDetailsAction` and `removeFromHistoryAction`,
///   Ruling 3E-43(c)); [bookmarked] says nothing to it. The title-cased
///   `viewDetails` and `removeFromHistory` stay for their other uses;
/// - **a synced card's**: View details, then Remove from Trakt, which is
///   destructive (`viewDetailsAction` and `removeFromTraktAction`; plan 3H,
///   Ruling 3H-11, R3-35); [bookmarked] says nothing to it;
/// - **a watchlist's**: View details, Add to a collection, then Remove from TMDB
///   watchlist; [bookmarked] says nothing to it.
///
/// View details always comes first, a harmless first row (1C Ruling 131): it
/// has focus as the menu opens, so Enter picks it. The kit keeps Enter for
/// the row that has focus, so the action says so by its hint, "Enter", alone,
/// and has no shortcut (Rulings 3C-23 and 3C-53). Delete picks the remove
/// action, Remove from bookmarks, from history, from Trakt or from the watchlist,
/// wherever focus is, and its hint says "Del"; the actions that add have neither
/// (LIB-24). On a collection's page the key takes the title out of that
/// collection, and Remove from bookmarks has none. A popover,
/// the form of the devices with a keyboard, draws the hints; a sheet and a
/// TV's panel draw none. Each row has its glyph, as the app's menus have.
List<NfMenuAction<CardAction>> cardActionsOf(
  CardKind kind,
  AppLocalizations l10n, {
  bool bookmarked = false,
  bool inCollection = false,
  bool suggested = false,
}) {
  final details = NfMenuAction(
    label: l10n.viewDetailsAction,
    value: CardAction.viewDetails,
    icon: NfIcons.info,
    hint: l10n.keyHintEnter,
  );
  final collection = NfMenuAction(
    label: l10n.collectionAdd,
    value: CardAction.addToCollection,
    icon: NfIcons.library,
  );
  return switch (kind) {
    CardKind.poster => [
      details,
      collection,
      if (inCollection)
        NfMenuAction(
          label: l10n.collectionTakeOut,
          value: CardAction.takeOutOfCollection,
          icon: NfIcons.close,
          hint: l10n.keyHintDelete,
          shortcut: _delete,
        ),
      if (bookmarked)
        NfMenuAction(
          label: l10n.removeFromBookmarks,
          value: CardAction.removeBookmark,
          icon: NfIcons.bookmarked,
          hint: inCollection ? null : l10n.keyHintDelete,
          shortcut: inCollection ? null : _delete,
        )
      else
        NfMenuAction(
          label: l10n.addToBookmarks,
          value: CardAction.addBookmark,
          icon: NfIcons.bookmark,
        ),
      if (suggested)
        NfMenuAction(
          label: l10n.notInterested,
          value: CardAction.notInterested,
          icon: NfIcons.eyeOff,
        ),
    ],
    CardKind.continueWatching => [
      details,
      NfMenuAction(
        label: l10n.removeFromHistoryAction,
        value: CardAction.removeFromHistory,
        icon: NfIcons.trash,
        danger: true,
        hint: l10n.keyHintDelete,
        shortcut: _delete,
      ),
    ],
    CardKind.synced => [
      details,
      NfMenuAction(
        label: l10n.removeFromTraktAction,
        value: CardAction.removeFromTrakt,
        icon: NfIcons.trash,
        danger: true,
        hint: l10n.keyHintDelete,
        shortcut: _delete,
      ),
    ],
    CardKind.tmdbWatchlist => [
      details,
      collection,
      NfMenuAction(
        label: l10n.tmdbWatchlistRemove,
        value: CardAction.removeFromTmdbWatchlist,
        icon: NfIcons.bookmarked,
        hint: l10n.keyHintDelete,
        shortcut: _delete,
      ),
    ],
  };
}

/// Opens a card's menu of [actions] (R3-35 to R3-38) and completes with the
/// action picked, or with null when it is dismissed.
///
/// It is the kit's menu, `showNfMenu`, the one presenter (rule 10): a sheet
/// on a phone, headed by [title] and [subtitle] under it; a popover on a
/// tablet and a desktop, with its start corner at [at] when a pointer asked
/// for it (a right click, a long press, the ⋯), else under the card that has
/// focus, for a key (Shift+F10, the Menu key); and on a TV the side panel,
/// titled, that OK held or the Menu key opens. A popover is named by [title]
/// for a screen reader, and draws it with [subtitle] as a header only when
/// there is a subtitle.
///
/// One card menu at a time (Ruling 3E-42, M1): a request while one is open
/// on the app's root navigator, where the kit's menus go, answers null at
/// once and opens nothing, as a second in the frame of the first does. So a
/// second press while a card reads its bookmark state before its menu opens
/// stacks no second menu, whoever asks: the grid page's cards, Home's rails,
/// any later caller. Once the menu answers, the next request opens one.
///
/// The rows of Library's Downloads have actions of their own, [T], and the same
/// one menu at a time.
Future<T?> showCardActions<T>(
  BuildContext context, {
  required List<NfMenuAction<T>> actions,
  required String title,
  String? subtitle,
  Offset? at,
}) async {
  final NavigatorState root = Navigator.of(context, rootNavigator: true);
  if (_menuOpenOn[root] ?? false) return null;
  _menuOpenOn[root] = true;
  try {
    return await showNfMenu<T>(
      context,
      actions: actions,
      title: inOwnDirection(context, title),
      subtitle: subtitle,
      at: at,
    );
  } finally {
    _menuOpenOn[root] = null;
  }
}

/// Says in a toast that a card's action worked, in [words] (plan 3I, decision
/// 21): what it changed shows nowhere on the card, or went with it. Through
/// [host], the screen the card is on, which outlives the card and its row.
///
/// It is said to the person who still looks at that screen: nothing is said
/// once the screen has gone, or while a page, a dialog or the player covers
/// it, whose own title the words would seem to speak of. The engine tells of
/// the routes around as the last frame left them, and the menu or the dialog
/// that asked may have closed a moment ago, so the next frame decides.
///
/// [route] is the screen's, read from the card (`RouteNote.routeOf`), and never
/// here from [host]: that would have the whole screen built at every push and pop
/// over it from then on (Ruling 3E-58).
void sayCardActionDone(
  BuildContext host,
  ModalRoute<Object?>? route,
  String Function(AppLocalizations l10n) words,
) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (!host.mounted || !FocusEngine.of(host).isShown(route)) return;
      NfToasts.of(host).show(
        NfToast(words(AppLocalizations.of(host)!), kind: NfToastKind.success),
      );
    })
    ..ensureVisualUpdate();
}
