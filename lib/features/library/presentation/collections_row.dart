/// The person's collections over their bookmarks (batch 1, part 12).
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfAction,
        NfButton,
        NfButtonSize,
        NfContext,
        NfIcons,
        NfRail,
        NfRailArt,
        NfSectionHeader,
        NfWideCard;
import 'package:skystream/common/browse/collection_parts.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/tmdb_account/tmdb_account.dart'
    show signedInTmdbAccountProvider;
import 'package:skystream/features/library/application/library_collections.dart';
import 'package:skystream/features/library/application/tmdb_watchlist.dart';
import 'package:skystream/features/library/presentation/collection_actions.dart';
import 'package:skystream/features/library/presentation/collection_page.dart'
    show kTmdbWatchlistId;
import 'package:skystream/features/library/presentation/tmdb_watchlist_page.dart'
    show firstPostersOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The row's focus group: its cards' stops are `library-collections.<place>`.
const String collectionsGroup = 'library-collections';

/// A row of the collections, each with its first three posters, its name and how many
/// titles it has, and behind them the card that makes a new one. For somebody who is
/// signed in at TMDB their watchlist there comes first, as one more of them.
///
/// It takes the page's whole width, and keeps clear of what lies over its sides by
/// itself.
class CollectionsRow extends ConsumerWidget {
  const CollectionsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final all =
        ref.watch(libraryCollectionsProvider.select((state) => state.value)) ??
        const [];
    final hasWatchlist = ref.watch(
      signedInTmdbAccountProvider.select((account) => account != null),
    );
    final own = hasWatchlist ? 1 : 0;
    return NfRail(
      id: collectionsGroup,
      title: l10n.collections,
      art: NfRailArt.wide,
      itemCount: own + all.length + 1,
      maxItems: own + all.length + 1,
      inset: ShellInsets.sidesOf(context),
      itemBuilder: (context, place) {
        final stopId = '$collectionsGroup.$place';
        if (place < own) return _WatchlistCard(stopId: stopId, order: place);
        if (place == own + all.length) {
          return NfWideCard(
            artwork: const CollectionArt.add(),
            title: l10n.collectionNew,
            stopId: stopId,
            order: place,
            onTap: () => unawaited(makeCollection(context, ref)),
          );
        }
        final one = all[place - own];
        return NfWideCard(
          artwork: CollectionArt(first: one.first),
          title: one.name,
          subtitle: l10n.collectionTitles(one.count),
          moreLabel: l10n.moreOptions,
          stopId: stopId,
          order: place,
          onTap: () =>
              unawaited(ref.read(appNavigatorProvider).openCollection(one.id)),
          onOptions: (at) =>
              unawaited(showCollectionMenu(context, ref, one, at: at)),
        );
      },
    );
  }
}

/// The card of the watchlist at TMDB. It is there before the list is, and also when
/// TMDB doesn't answer: its page says so.
class _WatchlistCard extends ConsumerWidget {
  const _WatchlistCard({required this.stopId, required this.order});

  final String stopId;
  final int order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final list = ref.watch(
      tmdbWatchlistRowsProvider.select((state) => state.value),
    );
    return NfWideCard(
      artwork: CollectionArt(first: firstPostersOf(list?.rows ?? const [])),
      title: l10n.tmdbWatchlist,
      subtitle: list == null ? null : l10n.collectionTitles(list.count),
      stopId: stopId,
      order: order,
      onTap: () => unawaited(
        ref.read(appNavigatorProvider).openCollection(kTmdbWatchlistId),
      ),
    );
  }
}

/// The head over the grid of all bookmarks. With no collection yet it has the button
/// that makes the first one ([canMake]). Over the grid's shapes ([isShape]) it has
/// that button's room alone, since nobody knows yet whether it will be there.
class AllBookmarksHead extends ConsumerWidget {
  const AllBookmarksHead({
    super.key,
    this.isFirst = false,
    this.canMake = false,
  }) : isShape = false;

  /// The room it takes with its button, however its words break, and nothing to
  /// see: whether there are bookmarks isn't known yet.
  const AllBookmarksHead.shape({super.key})
    : isFirst = true,
      canMake = true,
      isShape = true;

  /// Whether no row stands over it.
  final bool isFirst;

  final bool canMake;

  final bool isShape;

  static const String _stop = 'library-collections-new';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    void make() => unawaited(makeCollection(context, ref));
    final isTv = tokens.device == DeviceClass.tv;
    final stop = isShape ? null : _stop;
    final title = NfSectionHeader(
      title: l10n.collectionsAllBookmarks,
      action: canMake && !isTv
          ? NfAction(
              label: l10n.collectionNew,
              icon: NfIcons.add,
              stopId: stop,
              onPressed: make,
            )
          : null,
    );
    // A TV's header shows no action, and there is no row here whose last tile
    // could be it.
    final head = canMake && isTv
        ? Row(
            children: [
              Expanded(child: title),
              Padding(
                padding: EdgeInsetsDirectional.only(end: tokens.spacing.gutter),
                child: NfButton(
                  label: l10n.collectionNew,
                  icon: NfIcons.add,
                  size: NfButtonSize.s,
                  stopId: stop,
                  onPressed: make,
                ),
              ),
            ],
          )
        : title;
    return Padding(
      padding: EdgeInsets.only(
        top: isFirst ? 0 : tokens.spacing.rowGap,
        bottom: tokens.spacing.s12,
      ),
      child: isShape
          ? Visibility(
              visible: false,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: head,
            )
          : canMake && isTv
          ? FocusGroup(
              id: 'library-bookmarks-head',
              kind: FocusGroupKind.band,
              entry: FocusEntry.first,
              child: head,
            )
          : head,
    );
  }
}
