/// The grid of the titles a person keeps: Library's Bookmarks and its History
/// (plan 5A, 5A-R17 to 5A-R19).
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusMemory,
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfArtwork,
        NfCardBadge,
        NfContext,
        NfPosterCard,
        NfPosterGrid,
        NfSkeleton,
        afterFrameFocus,
        showNfAlert;
import 'package:sky_core/sky_core.dart' show MultimediaContentType, TitleTarget;
import 'package:skystream/common/browse/card_actions.dart';
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_handover.dart'
    show searchElsewhere;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/features/library/presentation/title_lookup.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the person does with a title that nothing opens.
enum _Instead { search, remove }

/// What a card of the grid shows.
@immutable
final class SavedCard {
  /// A card named [title].
  const SavedCard({
    required this.title,
    this.line,
    this.artUrl,
    this.progress,
    this.mark,
    this.label,
  });

  /// The title's name.
  final String title;

  /// The line under it, in a grid of two caption lines.
  final String? line;

  /// Its poster, or null for a placeholder with its name.
  final String? artUrl;

  /// How much of it has been watched, from 0 to 1, or null for no bar.
  final double? progress;

  /// A word on its art, such as "Watched".
  final String? mark;

  /// What a screen reader calls it, where [title] and [line] leave out what the
  /// art says.
  final String? label;
}

/// The line under a row's title in its card's menu, in [l10n]'s words: [target]
/// is what opens the row, null for nothing, and [view] the installed providers,
/// null while they aren't known.
typedef SavedAbout<T> = String? Function(
  T row,
  AppLocalizations l10n,
  TitleTarget? target,
  SearchableProviders? view,
);

/// A grid of saved titles, each a card that opens its title.
///
/// It is a sliver, the kit's [NfPosterGrid], and brings the page's gutters with
/// it. Its cards' stops are `<id>.<place>`.
///
/// ## A press
///
/// It opens the title's page ([savedTitleTarget]), whose first frame shows what
/// the card did. What nothing opens is found out then, and says so: the person
/// can search for its name or take it out of the list, and its menu has no View
/// details. While the extension that opens it may still be loading, that is what
/// the message says, and it offers neither.
///
/// ## A card's place is its title's
///
/// The titles are newest first, so one that is added, removed or watched moves
/// others. The stop a TV comes back to, and focus that shows on a card, go with
/// their title. When that one is gone they stay at its place, which the next
/// title has now, or go to the last. Nothing moves the page or a focus that
/// doesn't show, as after a touch.
///
/// ## More
///
/// When less than two screens lie below, [onNearEnd] is called, once for each
/// number of rows. The cards that were there stay as they are when others come
/// after them.
class SavedGrid<T extends Object> extends ConsumerStatefulWidget {
  /// The grid [id] of [rows].
  const SavedGrid({
    super.key,
    required this.id,
    required this.rows,
    required this.keyOf,
    required this.cardOf,
    required this.titleOf,
    required this.seedOf,
    required this.menu,
    required this.onRemove,
    this.onCollections,
    this.onTakeOut,
    this.playsOn,
    this.aboutOf,
    this.captionLines = 2,
    this.onNearEnd,
  });

  /// The grid's focus group, and the start of its cards' stops.
  final String id;

  /// What is in the grid, in order. Two equal rows have the same card.
  final List<T> rows;

  /// Which title a row is, whatever else about it changes.
  final String Function(T row) keyOf;

  /// What a row's card shows.
  final SavedCard Function(T row, AppLocalizations l10n) cardOf;

  /// What is known of a row's title for opening it.
  final SavedTitle Function(T row) titleOf;

  /// What the page of a row's title shows until it has loaded.
  final TitleSeed Function(T row, TitleTarget target) seedOf;

  /// Which menu a card has.
  final CardKind menu;

  /// Takes a row out of the list, or its title out of the bookmarks.
  final Future<void> Function(T row) onRemove;

  /// Opens the person's collections for a row's title: what the menu of a grid of
  /// bookmarks asks for.
  final Future<void> Function(T row)? onCollections;

  /// Takes a row out of the collection that the grid shows, or null when it shows
  /// none. It is what Delete does then, in place of [onRemove].
  final Future<void> Function(T row)? onTakeOut;

  /// Whether a press on a row plays on where it was left.
  final bool Function(T row)? playsOn;

  /// What a row's menu says under its title. Without it, its card's line.
  final SavedAbout<T>? aboutOf;

  /// How many lines a card has under its art: 1, the title, or 2.
  final int captionLines;

  /// Asks for more rows, or null when there are none.
  final VoidCallback? onNearEnd;

  @override
  ConsumerState<SavedGrid<T>> createState() => _SavedGridState<T>();
}

class _SavedGridState<T extends Object> extends ConsumerState<SavedGrid<T>> {
  /// The grid's route, and the key the focus memory names it by.
  ModalRoute<Object?>? _route;
  Object? _routeKey;

  /// The page's place, whose scroll view the grid lies in.
  ScrollPosition? _position;

  /// How many rows there were when more were asked for.
  int? _askedAt;

  /// Moves on when a card that is built has to be built again
  /// (`NfPosterGrid.generation`).
  int _generation = 0;

  /// The press being answered: a later one takes its turn.
  Object? _press;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // In a window made larger all the rows may be in view: then nothing scrolls,
    // and nothing else would ask for more.
    MediaQuery.sizeOf(context);
    final position = Scrollable.of(context).position;
    if (!identical(position, _position)) {
      _position?.removeListener(_lookBelow);
      _position = position..addListener(_lookBelow);
    }
    _lookOnceLaidOut();
  }

  @override
  void didUpdateWidget(SavedGrid<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.rows, now = widget.rows;
    if (!_begins(now, before)) {
      _generation++;
      _keepPlaces(before, now);
    }
    _lookOnceLaidOut();
  }

  @override
  void dispose() {
    _position?.removeListener(_lookBelow);
    super.dispose();
  }

  /// Whether [now] begins with the very rows [before] had.
  bool _begins(List<T> now, List<T> before) {
    if (identical(now, before)) return true;
    if (now.length < before.length) return false;
    for (var i = 0; i < before.length; i++) {
      if (now[i] != before[i]) return false;
    }
    return true;
  }

  // --- More ---

  void _lookOnceLaidOut() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _lookBelow();
  });

  void _lookBelow() {
    final more = widget.onNearEnd, position = _position;
    final count = widget.rows.length;
    if (more == null ||
        position == null ||
        _askedAt == count ||
        !position.hasContentDimensions ||
        !position.hasViewportDimension ||
        position.extentAfter >= 2 * position.viewportDimension) {
      return;
    }
    _askedAt = count;
    more();
  }

  // --- A card's place ---

  String _stopAt(int place) => '${widget.id}.$place';

  /// The place of the card whose stop is [stop], or null when it is no card's.
  int? _placeOf(String? stop) {
    final start = '${widget.id}.';
    if (stop == null || !stop.startsWith(start)) return null;
    return int.tryParse(stop.substring(start.length));
  }

  /// The rows [before] have become [now]: what the route remembers of the grid
  /// goes with its title, and so does focus once the new cards are laid out.
  void _keepPlaces(List<T> before, List<T> now) {
    final routeKey = _routeKey;
    if (routeKey == null || now.isEmpty) return;
    int follow(int place) {
      if (place < before.length) {
        final title = widget.keyOf(before[place]);
        final to = now.indexWhere((row) => widget.keyOf(row) == title);
        if (to >= 0) return to;
      }
      return math.min(place, now.length - 1);
    }

    final memory = FocusMemory.of(context);
    if (_placeOf(memory.lastStop(routeKey, widget.id)) case final last?) {
      final to = follow(last);
      memory.replaceStop(routeKey, _stopAt(last), _stopAt(to), order: to);
    }
    final engine = FocusEngine.of(context);
    afterFrameFocus(() {
      final manager = FocusManager.instance;
      if (!mounted ||
          manager.highlightMode != FocusHighlightMode.traditional ||
          !engine.isShown(_route)) {
        return;
      }
      // Where focus is now: on the card that had it, on the one that the page's
      // first focus went to by the old places, or, when that card has gone, on
      // the kit's choice.
      final place = _placeOf(stopIdOf(manager.primaryFocus));
      if (place == null) return;
      final to = follow(place);
      if (to == place || engine.focusStop(routeKey, _stopAt(to))) return;
      // A card further off than the grid has built comes back as a remembered
      // one does when the grid is entered.
      memory.remember(routeKey, widget.id, _stopAt(to), order: to);
      engine.requestEntry(widget.id);
    });
  }

  // --- A press ---

  /// Finds what opens [row] ([lookUpTitle]) and hands it to [then], unless
  /// another card is pressed meanwhile or the tab is left.
  Future<void> _answer(
    T row,
    void Function(TitleTarget? target, SearchableProviders? view) then,
  ) async {
    final press = _press = Object();
    final (:target, :view) = await lookUpTitle(ref, widget.titleOf(row));
    if (!mounted || !identical(press, _press)) return;
    then(target, view);
  }

  void _open(T row) => unawaited(
    _answer(row, (target, view) {
      if (target == null) {
        unawaited(_sayNothingOpens(row, view));
      } else {
        _go(row, target, autoPlay: widget.playsOn?.call(row) ?? false);
      }
    }),
  );

  void _go(T row, TitleTarget target, {bool autoPlay = false}) {
    ref.read(titleSeedsProvider).put(widget.seedOf(row, target));
    unawaited(
      ref.read(appNavigatorProvider).openTitle(target, autoPlay: autoPlay),
    );
  }

  /// Says that nothing opens [row], or that nobody knows yet, and does what the
  /// person makes of it.
  Future<void> _sayNothingOpens(T row, SearchableProviders? view) async {
    final waits = waitsForProviders(widget.titleOf(row), view);
    final picked = await showNfAlert<_Instead>(
      context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return NfAlert(
          title: inOwnDirection(context, widget.cardOf(row, l10n).title),
          body: switch (view) {
            _ when !waits => l10n.libraryCantOpen,
            SearchableProviders(safeStart: true) =>
              l10n.extensionsOffThisLaunch,
            _ => l10n.libraryStillLoading,
          },
          actions: [
            NfAlertAction(
              id: 'close',
              label: l10n.close,
              onPressed: () => NfAlert.close(context),
            ),
            if (!waits) ...[
              NfAlertAction(
                id: 'remove',
                label: l10n.cloudStreamRemove,
                role: NfAlertRole.danger,
                onPressed: () => NfAlert.close(context, _Instead.remove),
              ),
              NfAlertAction(
                id: 'search',
                label: l10n.search,
                role: NfAlertRole.main,
                onPressed: () => NfAlert.close(context, _Instead.search),
              ),
            ],
          ],
        );
      },
    );
    if (!mounted) return;
    switch (picked) {
      case _Instead.remove:
        await (widget.onTakeOut ?? widget.onRemove)(row);
      case _Instead.search:
        final saved = widget.titleOf(row);
        searchElsewhere(
          ref,
          saved.title,
          live: saved.contentType == MultimediaContentType.livestream.name,
        );
      case null:
        break;
    }
  }

  void _options(T row, Offset? at) => unawaited(
    _answer(row, (target, view) => unawaited(_showMenu(row, target, view, at))),
  );

  Future<void> _showMenu(
    T row,
    TitleTarget? target,
    SearchableProviders? view,
    Offset? at,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final card = widget.cardOf(row, l10n);
    final about = widget.aboutOf;
    final picked = await showCardActions(
      context,
      actions: [
        for (final action in cardActionsOf(
          widget.menu,
          l10n,
          bookmarked: true,
          inCollection: widget.onTakeOut != null,
        ))
          if (target != null || action.value != CardAction.viewDetails) action,
      ],
      title: card.title,
      subtitle: about == null ? card.line : about(row, l10n, target, view),
      at: at,
    );
    if (!mounted) return;
    switch (picked) {
      case CardAction.viewDetails when target != null:
        _go(row, target);
      case CardAction.removeBookmark ||
          CardAction.removeFromHistory ||
          CardAction.removeFromTmdbWatchlist:
        await widget.onRemove(row);
      case CardAction.addToCollection:
        await widget.onCollections?.call(row);
      case CardAction.takeOutOfCollection:
        await widget.onTakeOut?.call(row);
      case _:
        // Left without a choice.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    return RouteNote(
      onRoute: (route, routeKey) {
        _route = route;
        _routeKey = routeKey;
      },
      child: NfPosterGrid(
        id: widget.id,
        itemCount: rows.length,
        captionLines: widget.captionLines,
        generation: _generation,
        itemBuilder: (context, place, width) => _SavedPoster<T>(
          row: rows[place],
          cardOf: widget.cardOf,
          stopId: _stopAt(place),
          order: place,
          width: width,
          onOpen: _open,
          onOptions: _options,
        ),
      ),
    );
  }
}

/// A card of the grid. It reads its words itself, so that it has the right ones
/// when the app's language changes.
class _SavedPoster<T extends Object> extends StatelessWidget {
  const _SavedPoster({
    required this.row,
    required this.cardOf,
    required this.stopId,
    required this.order,
    required this.width,
    required this.onOpen,
    required this.onOptions,
  });

  final T row;
  final SavedCard Function(T row, AppLocalizations l10n) cardOf;
  final String stopId;
  final int order;
  final double width;
  final void Function(T row) onOpen;
  final void Function(T row, Offset? at) onOptions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final card = cardOf(row, l10n);
    return NfPosterCard(
      width: width,
      artwork: NfArtwork.expand(
        url: card.artUrl,
        kind: ArtworkKind.poster,
        fallbackTitle: card.title,
      ),
      title: card.title,
      subtitle: card.line,
      progress: card.progress,
      badges: [if (card.mark case final mark?) NfCardBadge(label: mark)],
      semanticLabel: card.label,
      moreLabel: l10n.moreOptions,
      stopId: stopId,
      order: order,
      onTap: () => onOpen(row),
      onOptions: (at) => onOptions(row, at),
    );
  }
}

/// Still shapes of a grid's first two rows, where the cards will be.
class SavedGridShapes extends StatelessWidget {
  /// The shapes of a grid whose cards have [captionLines] lines.
  const SavedGridShapes({super.key, this.captionLines = 2});

  /// As [SavedGrid.captionLines].
  final int captionLines;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final tokens = context.nf;
      final layout = NfPosterGrid.layoutOf(
        context,
        constraints.crossAxisExtent,
        captionLines: captionLines,
      );
      Widget bar(double part, {bool caption = false}) => Padding(
        padding: EdgeInsets.only(top: tokens.sizes.captionGap),
        child: NfSkeleton.text(
          width: layout.cellWidth * part,
          caption: caption,
        ),
      );
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spacing.gutter),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: layout.columns,
            mainAxisExtent: layout.rowExtent,
            mainAxisSpacing: 16,
            crossAxisSpacing: tokens.sizes.railGapPoster,
          ),
          itemCount: 2 * layout.columns,
          itemBuilder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NfSkeleton.box(
                width: layout.cellWidth,
                height: layout.cellWidth * 1.5,
              ),
              bar(0.8),
              if (captionLines == 2) bar(0.5, caption: true),
            ],
          ),
        ),
      );
    },
  );
}
