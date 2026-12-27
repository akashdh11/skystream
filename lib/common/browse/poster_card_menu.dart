/// A poster card's menu (plan 3E, Ruling 3E-11; plan 3G, Rulings 3G-16 and
/// 3G-85): what a title's poster offers and does, written once for every
/// surface that draws one: the grid page's cards, Home's rails and Search's
/// sections.
library;

import 'package:flutter/widgets.dart' show BuildContext, Offset, VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:sky_data/sky_data.dart' show Bookmark;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart';
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/card_actions.dart';
import 'package:skystream/common/browse/collection_sheet.dart';
import 'package:skystream/common/browse/listing_address.dart';
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the menu of [item]'s poster card from [context], as its options
/// asked, at [at] for a pointer, else under the card, which has focus
/// (`showCardActions`): View details, Add to a collection, then Add to
/// bookmarks, or Remove from bookmarks when a bookmark was made from the address
/// the card lists its title by (`listingAddressOf`, Ruling 3E-41(a)), its state
/// read once as the menu opens; View details alone for a card that names no
/// address. Then does what was picked:
/// - **View details:** [onViewDetails];
/// - **Add to a collection:** the sheet with the person's collections
///   (`showCollections`). The first one that is ticked bookmarks the title, as
///   Add to bookmarks does;
/// - **Add to bookmarks:** the bookmark toggle's add, under a scope of its
///   own made from [parent] (rule 11). A toast says "Added to bookmarks", as
///   nothing on the card shows it (plan 3I, decision 21), or that it failed
///   (`addBookmarkWithToast`), through [context]. With no [parent], the add
///   runs under the scope of the screen's [BookmarkAdds] above [context],
///   and its toast goes through that holder's host, the screen, which
///   outlives the card: the screen's list may let the card's row go while
///   the add runs (Ruling 3E-46);
/// - **Remove from bookmarks:** the toggle's remove, and a toast that says
///   so, through the same screen;
/// - **Not interested,** which only a title of "For you" has: [onNotInterested],
///   with the screen it says so through.
///
/// Nothing is done once [context] has gone, before the menu opens or after
/// it answers.
Future<void> showPosterCardMenu(
  BuildContext context,
  WidgetRef ref,
  BrowseItem item,
  Offset? at, {
  required VoidCallback onViewDetails,
  void Function(BuildContext host)? onNotInterested,
  CallScope? parent,
}) async {
  // The address the card lists its title by (Ruling 3E-41(a)).
  final address = listingAddressOf(item.target);
  final Bookmark? bookmark = address == null
      ? null
      : await ref.read(bookmarkStoreProvider).watchMadeFrom(address).first;
  if (!context.mounted) return;
  final actions = cardActionsOf(
    CardKind.poster,
    AppLocalizations.of(context)!,
    bookmarked: bookmark != null,
    suggested: onNotInterested != null,
  );
  final picked = await showCardActions(
    context,
    actions: address == null ? [actions.first] : actions,
    title: item.title,
    at: at,
  );
  if (!context.mounted) return;
  final adds = parent == null ? BookmarkAdds.maybeOf(context) : null;
  final host = adds?.host ?? context;
  final route = RouteNote.routeOf(context);
  final toggle = ref.read(bookmarkToggleProvider);
  switch (picked) {
    case CardAction.viewDetails:
      onViewDetails();
    case CardAction.addToCollection when address != null:
      await _sortIn(
        host,
        ref,
        item,
        address: address,
        bookmark: bookmark,
        parent: parent ?? adds?.scope,
      );
    case CardAction.addBookmark when address != null:
      final added = await addBookmarkWithToast(
        host,
        toggle,
        item,
        madeFrom: address,
        parent: parent ?? adds?.scope,
      );
      if (!added || !host.mounted) return;
      sayCardActionDone(host, route, (l10n) => l10n.bookmarkAdded);
    case CardAction.removeBookmark when bookmark != null:
      await toggle.remove(bookmark);
      if (!host.mounted) return;
      sayCardActionDone(host, route, (l10n) => l10n.bookmarkRemoved);
    case CardAction.notInterested:
      onNotInterested?.call(host);
    case _:
      // Dismissed, or nothing a poster's menu offers.
      break;
  }
}

/// The sheet with the person's collections for [item] (`showCollections`), shown from
/// [host]. The first one that is ticked bookmarks the title, under a scope of its own
/// made from [parent]. Nothing opens for a title whose card names no address.
Future<void> showCollectionsOf(
  BuildContext host,
  WidgetRef ref,
  BrowseItem item, {
  CallScope? parent,
}) async {
  final address = listingAddressOf(item.target);
  if (address == null) return;
  final bookmark = await ref
      .read(bookmarkStoreProvider)
      .watchMadeFrom(address)
      .first;
  if (!host.mounted) return;
  await _sortIn(
    host,
    ref,
    item,
    address: address,
    bookmark: bookmark,
    parent: parent,
  );
}

Future<void> _sortIn(
  BuildContext host,
  WidgetRef ref,
  BrowseItem item, {
  required String address,
  required Bookmark? bookmark,
  required CallScope? parent,
}) {
  final bookmarks = ref.read(bookmarkStoreProvider);
  final toggle = ref.read(bookmarkToggleProvider);
  return showCollections(
    host,
    name: item.title,
    url: bookmark?.url,
    bookmark: () async {
      if (!host.mounted) return null;
      final added = await addBookmarkWithToast(
        host,
        toggle,
        item,
        madeFrom: address,
        parent: parent,
      );
      if (!added) return null;
      return (await bookmarks.watchMadeFrom(address).first)?.url;
    },
  );
}
