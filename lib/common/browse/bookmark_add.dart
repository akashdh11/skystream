/// A person's bookmark add from a browse surface (plan 3E, Rulings 3E-11 and
/// 3E-44, M3): the toggle's add under the caller's scope, and the toast that
/// says it failed. One helper for every surface that adds one: the grid
/// page's cards, Home's hero, Home's rails and Search's sections. And the
/// one holder of what a screen's adds run under (plan 3G, Rulings 3G-64(4)
/// and 3G-85), each screen making its own.
library;

import 'package:flutter/widgets.dart' show BuildContext, InheritedWidget;
import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind, NfToasts;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Bookmarks [item]'s title through [toggle], made from [madeFrom], the
/// address its card or slide lists it by, and answers whether it did.
///
/// It is bookmarked at once. A load that its key needs runs on under [parent], which
/// the caller cancels as it goes (rule 11): the bookmark stays all the same. An add
/// that fails says "Couldn't add to bookmarks" in a toast, once, while [context] is
/// mounted (`bookmarkAddFailed`); one that succeeds says nothing here: a hero's
/// button shows it, and a card's menu says it (`showPosterCardMenu`).
Future<bool> addBookmarkWithToast(
  BuildContext context,
  BookmarkToggle toggle,
  BrowseItem item, {
  required String madeFrom,
  CallScope? parent,
}) async {
  final added = await toggle.add(
    item,
    madeFrom: madeFrom,
    scope: parent ?? CallScope(),
  );
  if (!added && context.mounted) {
    NfToasts.of(context).show(
      NfToast(
        AppLocalizations.of(context)!.bookmarkAddFailed,
        kind: NfToastKind.error,
      ),
    );
  }
  return added;
}

/// What the bookmark adds of a screen's cards run under (rule 11; Rulings
/// 3E-46 and 3G-64(4)): the load that an add's key needs under [scope], which the
/// screen cancels as it goes; and the toast of one that fails goes through [host],
/// the screen.
///
/// The screen puts it above its cards, so a load outlives the rail or the
/// section it was asked from, as the screen's lazy list lets one far out of
/// view go, and the toast still reaches the person through the screen,
/// which outlives them as the scope does. Each screen makes its own, with
/// its own scope: Home's above its rails, Search's above its results.
class BookmarkAdds extends InheritedWidget {
  /// The scope [scope] of the cards' adds, and [host], the screen, above
  /// [child].
  const BookmarkAdds({
    super.key,
    required this.scope,
    required this.host,
    required super.child,
  });

  /// What the loads for the adds of the cards below run under.
  final CallScope scope;

  /// The screen, whose life the adds share: what an add that fails says so
  /// through, while it is mounted, so the toast reaches the person after the
  /// list let the card's row go.
  final BuildContext host;

  /// The adds above [context], or null for none. Read at a press, so
  /// [context] depends on nothing.
  static BookmarkAdds? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BookmarkAdds>();

  @override
  bool updateShouldNotify(BookmarkAdds oldWidget) =>
      !identical(scope, oldWidget.scope) || host != oldWidget.host;
}
