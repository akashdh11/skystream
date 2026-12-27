/// Library's Bookmarks on the screen (plan 5A, task 5A-6): the frame of the tab,
/// the row of the person's collections and the grid of all their bookmarks.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:sky_data/sky_data.dart' show ListedBookmark;
import 'package:skystream/common/browse/card_actions.dart' show CardKind;
import 'package:skystream/common/browse/collection_sheet.dart'
    show showAddToCollection;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/tmdb_account/tmdb_account.dart'
    show signedInTmdbAccountProvider;
import 'package:skystream/features/library/application/library_bookmarks.dart';
import 'package:skystream/features/library/application/library_collections.dart';
import 'package:skystream/features/library/application/library_tab.dart'
    show libraryBookmarkCountProvider;
import 'package:skystream/features/library/application/once_ready.dart';
import 'package:skystream/features/library/application/saved_limit.dart';
import 'package:skystream/features/library/presentation/collections_row.dart';
import 'package:skystream/features/library/presentation/library_frame.dart';
import 'package:skystream/features/library/presentation/saved_bookmark.dart';
import 'package:skystream/features/library/presentation/saved_grid.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The grid's focus group: its cards' stops are `library-bookmarks.<place>`.
const String _grid = 'library-bookmarks';

/// The frame of the Bookmarks tab.
///
/// It watches only whether there are any bookmarks and any collections, since it
/// builds the page anew. The row and the grid watch which they are.
///
/// Both have to be known before either shows, or the row would push the grid down
/// under a finger. Collections that can't be read are none: the bookmarks don't
/// wait for them. Whoever is signed in at TMDB has the row for their watchlist there.
LibraryFrame bookmarksFrame(BuildContext context, WidgetRef ref) {
  const tab = LibraryTab.bookmarks;
  final (:some, :failed) = ref.watch(
    libraryBookmarksProvider.select(
      (state) => (some: state.hasSome, failed: state.hasError),
    ),
  );
  final hasWatchlist = ref.watch(
    signedInTmdbAccountProvider.select((account) => account != null),
  );
  final hasOwn = ref.watch(
    libraryCollectionsProvider.select(
      (state) => state.value?.isNotEmpty ?? (state.hasError ? false : null),
    ),
  );
  final hasRow = hasOwn == null ? null : hasOwn || hasWatchlist;
  if (failed && !(some ?? false)) {
    return LibraryFrame(
      tab: tab,
      state: LibraryFailed(
        onRetry: () => ref
          ..invalidate(libraryBookmarksProvider)
          ..invalidate(libraryCollectionsProvider)
          ..invalidate(libraryBookmarkCountProvider),
      ),
    );
  }
  return switch ((some, hasRow)) {
    (null, _) || (_, null) => const LibraryFrame(
      tab: tab,
      state: LibraryLoading(
        shapes: [
          SliverToBoxAdapter(child: AllBookmarksHead.shape()),
          SavedGridShapes(captionLines: 1),
        ],
      ),
    ),
    (false, false) => const LibraryFrame(tab: tab, state: LibraryEmpty()),
    (final some?, final hasRow?) => LibraryFrame(
      tab: tab,
      entryStop: hasRow ? '$collectionsGroup.0' : '$_grid.0',
      row: hasRow ? const CollectionsRow() : null,
      slivers: [
        SliverToBoxAdapter(
          child: AllBookmarksHead(isFirst: !hasRow, canMake: !hasRow),
        ),
        if (some)
          const _Bookmarks()
        else
          const SliverToBoxAdapter(child: _NoBookmarks()),
      ],
    ),
  };
}

/// What stands under the row of collections while nothing is bookmarked.
class _NoBookmarks extends StatelessWidget {
  const _NoBookmarks();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spacing.gutter),
      child: Text(
        AppLocalizations.of(context)!.libraryNoBookmarksHint,
        style: tokens.typography.body.copyWith(color: tokens.colors.text2),
      ),
    );
  }
}

/// The grid of the bookmarks.
class _Bookmarks extends ConsumerWidget {
  const _Bookmarks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows =
        ref.watch(libraryBookmarksProvider.select((state) => state.value)) ??
        const [];
    final limit = savedLimitProvider(LibraryTab.bookmarks);
    return SavedGrid<ListedBookmark>(
      id: _grid,
      rows: rows,
      captionLines: 1,
      keyOf: (row) => row.bookmark.url,
      cardOf: bookmarkCardOf,
      titleOf: (row) => SavedTitle.ofBookmark(row.bookmark),
      seedOf: (row, target) => TitleSeed.ofBookmark(row.bookmark, target),
      menu: CardKind.poster,
      onRemove: (row) => removeBookmark(context, ref, row),
      onCollections: (row) => showAddToCollection(context, row.bookmark),
      onNearEnd: rows.length < ref.watch(limit)
          ? null
          : ref.read(limit.notifier).grow,
    );
  }
}
