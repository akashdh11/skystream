/// The page of one of the person's collections (batch 1, part 12).
library;

import 'dart:async' show unawaited;

import 'package:collection/collection.dart' show IterableExtension;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        NfAction,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfEmptyState,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfPageHeaderPart,
        NfToast,
        NfToastAction,
        NfToasts;
import 'package:sky_data/sky_data.dart' show ListedBookmark, TitleCollection;
import 'package:skystream/common/browse/card_actions.dart' show CardKind;
import 'package:skystream/common/browse/collection_sheet.dart'
    show showAddToCollection;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/data/data_providers.dart'
    show collectionStoreProvider;
import 'package:skystream/common/data/try_write.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/library/application/library_collections.dart';
import 'package:skystream/features/library/presentation/bookmark_undo.dart';
import 'package:skystream/features/library/presentation/collection_actions.dart';
import 'package:skystream/features/library/presentation/collection_frame.dart';
import 'package:skystream/features/library/presentation/collection_order.dart';
import 'package:skystream/features/library/presentation/library_write.dart';
import 'package:skystream/features/library/presentation/saved_bookmark.dart';
import 'package:skystream/features/library/presentation/saved_grid.dart';
import 'package:skystream/features/library/presentation/tmdb_watchlist_page.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The grid's focus group: its cards' stops are `collection.<place>`.
const String _grid = 'collection';

const String _moreStop = 'collection-more';
const String _retryStop = 'collection-retry';

/// The id of the watchlist at TMDB among the collections. Theirs are never like it.
const String kTmdbWatchlistId = 'tmdb-watchlist';

/// The collection [id]: its name and how many titles it has, then their posters in
/// the person's order.
///
/// On a phone held upright its first posters stand large behind the name; every
/// other window has the header that all pages have. "…" names it anew, deletes it,
/// or changes the order: the same page then lists the titles as rows to move
/// ([CollectionOrder]).
///
/// It closes by itself once the collection is gone, by its own menu, by a sync or a
/// backup. For [kTmdbWatchlistId] it is the [TmdbWatchlistPage].
class CollectionPage extends StatelessWidget {
  const CollectionPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => id == kTmdbWatchlistId
      ? const TmdbWatchlistPage()
      : BookmarkUndo(child: _Page(id: id));
}

class _Page extends ConsumerStatefulWidget {
  const _Page({required this.id});

  final String id;

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page> {
  final _order = GlobalKey<CollectionOrderState>();
  bool _isOrdering = false;
  bool _isLeaving = false;

  /// What the page showed last, for its way out.
  TitleCollection? _last;

  void _leave() {
    if (_isLeaving) return;
    _isLeaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _startOrdering() {
    setState(() => _isOrdering = true);
    if (context.nf.device != DeviceClass.tv) return;
    // The "…" that asked for it is gone, and the first title is what one is here
    // for.
    FocusEngine.of(context).requestEntry(CollectionOrder.group);
  }

  void _endOrdering() {
    // What is in hand is put down first.
    if (_order.currentState?.putDown() ?? false) return;
    setState(() => _isOrdering = false);
  }

  /// Takes the title of [row] out of the collection. Off a TV, whose messages have no
  /// button, Undo puts it back where it was.
  Future<void> _takeOut(
    BuildContext context,
    TitleCollection from,
    ListedBookmark row,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final isTv = context.nf.device == DeviceClass.tv;
    final store = ref.read(collectionStoreProvider);
    final url = row.bookmark.url;
    final name = inOwnDirection(context, from.name);
    final gone = await tryRemoval(
      context,
      () => store.put(url, outOf: {from.id}).then((_) => true),
    );
    if (gone == null) return;
    void undo() => unawaited(
      tryWrite(
        toasts,
        () => store.put(url, into: {from.id}).then((_) => true),
        refused: l10n.settingsNotSavedUndone,
      ),
    );
    toasts.show(
      NfToast(
        l10n.collectionTakenOut(name),
        action: isTv
            ? null
            : NfToastAction(label: l10n.libraryUndo, onPressed: undo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(libraryCollectionsProvider);
    final titles = ref.watch(collectionTitlesProvider(widget.id));
    final here = all.value?.firstWhereOrNull((one) => one.id == widget.id);
    if (here != null) _last = here;
    if (here == null && all.hasValue && !all.isLoading) {
      // A page over this one goes first.
      if (ModalRoute.isCurrentOf(context) ?? true) _leave();
    }
    final one = here ?? _last;
    final rows = titles.value;
    final l10n = AppLocalizations.of(context)!;
    final isOrdering = _isOrdering && (rows?.isNotEmpty ?? false);
    final name = switch (one) {
      final one? => inOwnDirection(context, one.name),
      null => l10n.collections,
    };
    return CollectionFrame(
      name: name,
      title: isOrdering ? l10n.collectionChangeOrder : name,
      line: isOrdering
          ? name
          : one == null
          ? null
          : l10n.collectionTitles(one.count),
      first: isOrdering ? const [] : one?.first ?? const [],
      end: isOrdering
          ? NfPageHeaderPart(_done())
          : one == null
          ? null
          : NfPageHeaderPart.iconButton(_more(one)),
      // The first title also before it is there: it is waited for.
      entryStop: switch (rows) {
        [] => _moreStop,
        null when titles.hasError => _retryStop,
        _ => '$_grid.0',
      },
      place: isOrdering ? 'collection-order' : 'collection',
      onBack: isOrdering ? _endOrdering : null,
      slivers: [
        if (one != null && rows != null)
          if (isOrdering)
            CollectionOrder(key: _order, id: one.id, rows: rows)
          else if (rows.isEmpty)
            SliverToBoxAdapter(
              child: CollectionWithout(hint: l10n.collectionEmpty),
            )
          else
            _titles(one, rows)
        else if (titles.hasError)
          SliverToBoxAdapter(
            child: NfEmptyState(
              icon: NfIcons.alert,
              error: true,
              title: l10n.libraryBookmarksFailed,
              primary: NfAction(
                label: l10n.retry,
                stopId: _retryStop,
                onPressed: () => ref
                  ..invalidate(libraryCollectionsProvider)
                  ..invalidate(collectionTitlesProvider(widget.id)),
              ),
              claimFocus: false,
            ),
          ),
      ],
    );
  }

  Widget _more(TitleCollection one) => Builder(
    builder: (button) => NfIconButton(
      icon: NfIcons.more,
      tooltip: AppLocalizations.of(button)!.moreOptions,
      style: NfIconButtonStyle.floating,
      stopId: _moreStop,
      onPressed: () {
        final box = button.findRenderObject()! as RenderBox;
        unawaited(
          showCollectionMenu(
            context,
            ref,
            one,
            at: box.localToGlobal(box.size.bottomLeft(Offset.zero)),
            onChangeOrder: one.count > 1 ? _startOrdering : null,
          ),
        );
      },
    ),
  );

  Widget _done() => NfButton(
    label: AppLocalizations.of(context)!.librarySelectDone,
    style: NfButtonStyle.filled,
    size: NfButtonSize.s,
    stopId: 'collection-done',
    onPressed: () {
      _order.currentState?.putDown();
      setState(() => _isOrdering = false);
    },
  );

  Widget _titles(TitleCollection one, List<ListedBookmark> rows) =>
      SliverPadding(
        padding: EdgeInsets.only(top: context.nf.spacing.s16),
        sliver: SavedGrid<ListedBookmark>(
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
          onTakeOut: (row) => _takeOut(context, one, row),
        ),
      );
}
