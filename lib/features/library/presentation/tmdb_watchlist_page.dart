/// The page of somebody's watchlist at TMDB (batch 2, part B).
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfAction,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfToast,
        NfToastAction,
        NfToasts;
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, TmdbKind, kTmdbItemSource, tmdbTitleKey;
import 'package:sky_data/sky_data.dart'
    show CollectionPoster, TmdbListItem, TmdbRef, TrackerFailure;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/card_actions.dart' show CardKind;
import 'package:skystream/common/browse/poster_card_menu.dart'
    show showCollectionsOf;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/metadata/explore_items.dart'
    show tmdbBrowseItemOf;
import 'package:skystream/common/tmdb_account/tmdb_account.dart';
import 'package:skystream/common/tmdb_account/tmdb_words.dart';
import 'package:skystream/features/library/application/tmdb_watchlist.dart';
import 'package:skystream/features/library/presentation/collection_frame.dart';
import 'package:skystream/features/library/presentation/saved_grid.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const String _grid = 'collection';
const String _backStop = 'collection-back';
const String _retryStop = 'collection-retry';

/// The first posters of [rows], for a collection's picture.
List<CollectionPoster> firstPostersOf(List<TmdbListItem> rows) => [
  for (final row in rows.take(3))
    (title: row.title, posterUrl: row.posterUrl ?? ''),
];

/// The titles that somebody means to watch, by TMDB, as a collection's page shows
/// them. There is nothing to name anew, to put in order or to delete.
///
/// It closes by itself once nobody is signed in at TMDB any more.
class TmdbWatchlistPage extends ConsumerStatefulWidget {
  const TmdbWatchlistPage({super.key});

  @override
  ConsumerState<TmdbWatchlistPage> createState() => _TmdbWatchlistPageState();
}

class _TmdbWatchlistPageState extends ConsumerState<TmdbWatchlistPage> {
  /// What the bookmarks that are made here run under.
  final CallScope _adds = CallScope();
  bool _isLeaving = false;

  @override
  void initState() {
    super.initState();
    // The card that opened it may have read the list a good while ago.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(tmdbWatchlistRowsProvider.notifier).pageOpened());
      }
    });
  }

  @override
  void dispose() {
    _adds.cancel();
    super.dispose();
  }

  void _leave() {
    if (_isLeaving) return;
    _isLeaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  /// Takes [row] off the list. Off a TV, whose messages have no button, Undo puts it
  /// back, at the front.
  Future<void> _takeOff(TmdbListItem row) async {
    final account = ref.read(signedInTmdbAccountProvider);
    if (account == null) return;
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final isTv = context.nf.device == DeviceClass.tv;
    final title = TmdbRef(row.kind, row.id);
    Future<bool> put({required bool isListed}) => tryTmdbChange(
      toasts,
      l10n,
      () => account.setListed(title, isListed: isListed),
    );
    if (!await put(isListed: false)) return;
    toasts.show(
      NfToast(
        l10n.collectionTakenOut(l10n.tmdbWatchlist),
        action: isTv
            ? null
            : NfToastAction(
                label: l10n.libraryUndo,
                onPressed: () => unawaited(put(isListed: true)),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isSignedIn = ref.watch(
      signedInTmdbAccountProvider.select((account) => account != null),
    );
    // A page over this one goes first.
    if (!isSignedIn && (ModalRoute.isCurrentOf(context) ?? true)) _leave();
    final state = ref.watch(tmdbWatchlistRowsProvider);
    final list = state.value;
    final failure = state.error;
    return CollectionFrame(
      name: l10n.tmdbWatchlist,
      line: list == null ? null : l10n.collectionTitles(list.count),
      first: firstPostersOf(list?.rows ?? const []),
      // The first title also before it is there: it is waited for.
      entryStop: switch (list?.rows) {
        [] => _backStop,
        null when failure != null => _retryStop,
        _ => '$_grid.0',
      },
      place: 'tmdb-watchlist',
      slivers: [
        if (list != null) ...[
          if (list.rows.isEmpty)
            SliverToBoxAdapter(
              child: CollectionWithout(hint: l10n.tmdbWatchlistEmpty),
            )
          else
            _titles(list),
          if (list.failure case final failure?)
            _problem(
              failure,
              ref.read(tmdbWatchlistRowsProvider.notifier).more,
            ),
        ] else if (failure != null)
          _problem(
            failure,
            () async => ref.invalidate(tmdbWatchlistRowsProvider),
          ),
      ],
    );
  }

  Widget _problem(Object failure, Future<void> Function() again) {
    final l10n = AppLocalizations.of(context)!;
    return SliverToBoxAdapter(
      child: NfEmptyState(
        icon: NfIcons.alert,
        error: true,
        title: failure is TrackerFailure
            ? tmdbProblemText(l10n, failure)
            : l10n.generalError,
        primary: NfAction(
          label: l10n.retry,
          stopId: _retryStop,
          onPressed: () => unawaited(again()),
        ),
        claimFocus: false,
      ),
    );
  }

  Widget _titles(TmdbWatchlist list) => SliverPadding(
    padding: EdgeInsets.only(top: context.nf.spacing.s16),
    sliver: SavedGrid<TmdbListItem>(
      id: _grid,
      rows: list.rows,
      captionLines: 1,
      keyOf: (row) => tmdbTitleKey(row.kind, row.id),
      cardOf: (row, _) => SavedCard(title: row.title, artUrl: row.posterUrl),
      titleOf: (row) => SavedTitle(
        key: tmdbTitleKey(row.kind, row.id),
        title: row.title,
        contentType: switch (row.kind) {
          TmdbKind.movie => MultimediaContentType.movie.name,
          TmdbKind.tv => MultimediaContentType.series.name,
        },
        source: kTmdbItemSource,
      ),
      seedOf: (row, _) => TitleSeed(tmdbBrowseItemOf(row), tmdbId: row.id),
      menu: CardKind.tmdbWatchlist,
      onRemove: _takeOff,
      onCollections: (row) =>
          showCollectionsOf(context, ref, tmdbBrowseItemOf(row), parent: _adds),
      onNearEnd: list.hasMore && list.failure == null
          ? () => unawaited(ref.read(tmdbWatchlistRowsProvider.notifier).more())
          : null,
    ),
  );
}
