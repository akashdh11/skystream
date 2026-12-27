/// What Explore's search shows under its field in a wide window (the owner, 27
/// December 2026): Explore's own rows before a person types, and the results as they
/// do.
library;

import 'dart:async' show scheduleMicrotask, unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusEngineController,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfArtwork,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfChip,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfPosterCard,
        NfPosterGrid,
        NfSectionHeader,
        NfWideCard,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_body.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart'
    show GridPaging, GridPhase;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/search/search_lines.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show focusShowsIn;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show exploreRowTitleOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The line of the recent searches, and the start of its chips' stops.
const String _recentsGroup = 'explore-search-recents';

/// The start of the ids of the rows' groups: `<rows>.<row>`.
const String _rowsGroup = 'explore-search-row';

/// How many of Explore's rows show at the most.
const int _mostRows = 6;

/// The widest a recent search's chip is: a longer one ends in an ellipsis.
const double _widestChip = 280;

/// The room above what shows under the field, with what a grid keeps of its own.
double _topOf(BuildContext context) => context.nf.spacing.s16;

/// The start of Explore's search in a wide window, while nothing is typed: the
/// recent searches as chips on one line with Clear, then the first of Explore's
/// rows, each one line of its posters over the whole width.
///
/// The rows are what Explore had loaded as this was built: nothing is asked for, and
/// nothing moves as one lands there. Where Explore shows another source than the one
/// searched, or has gone, there are none.
class ExploreSearchStart extends ConsumerStatefulWidget {
  const ExploreSearchStart({
    super.key,
    required this.mode,
    required this.recents,
    required this.onPick,
    required this.onClear,
    required this.onOpen,
    required this.onOptions,
  });

  /// The source that is searched.
  final ExploreMode mode;

  /// The recent searches, newest first.
  final List<String> recents;

  /// Searches for one of them.
  final ValueChanged<String> onPick;

  /// Clears them, once the person has confirmed it.
  final Future<void> Function() onClear;

  /// Opens the title of a card.
  final ValueChanged<BrowseItem> onOpen;

  /// Opens a card's menu, which outlives the start.
  final void Function(BrowseItem item, Offset? at) onOptions;

  @override
  ConsumerState<ExploreSearchStart> createState() => _ExploreSearchStartState();
}

class _ExploreSearchStartState extends ConsumerState<ExploreSearchStart> {
  late final List<ExploreRowView> _rows;
  late final bool _narrowed;

  @override
  void initState() {
    super.initState();
    final view = ref.read(exploreControllerProvider.exists)
        ? ref.read(exploreControllerProvider)
        : null;
    _narrowed = view?.narrowed ?? false;
    _rows = [
      if (view?.mode == widget.mode)
        if (view?.body case ExplorePage(:final rows))
          ...rows
              .where((row) => row.status == ExploreRowStatus.shown)
              .take(_mostRows),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    return CustomScrollView(
      key: const PageStorageKey<String>('explore-search-start'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(height: _topOf(context) + spacing.headerToCards),
        ),
        if (widget.recents.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _Recents(
              recents: widget.recents,
              onPick: widget.onPick,
              onClear: widget.onClear,
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: spacing.s24)),
        ],
        for (final row in _rows) ...[
          SliverToBoxAdapter(
            child: NfSectionHeader(
              title: exploreRowTitleOf(
                widget.mode,
                row,
                l10n,
                narrowed: _narrowed,
              ),
              maxLines: 1,
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: spacing.headerToCards)),
          _RowOfCards(
            id: '$_rowsGroup.${row.id}',
            row: row,
            onOpen: widget.onOpen,
            onOptions: widget.onOptions,
          ),
          SliverToBoxAdapter(child: SizedBox(height: spacing.rowGap)),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.viewPaddingOf(context).bottom),
        ),
      ],
    );
  }
}

/// "Recent searches", a chip for each and Clear, on one line that scrolls sideways
/// where they don't fit.
class _Recents extends StatelessWidget {
  const _Recents({
    required this.recents,
    required this.onPick,
    required this.onClear,
  });

  final List<String> recents;
  final ValueChanged<String> onPick;
  final Future<void> Function() onClear;

  /// Asks first. With keys in use focus goes to the field, which stays: Clear goes
  /// with what it clears. Under touch that would bring up the keyboard.
  Future<void> _clear(BuildContext context) async {
    if (FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      focusSearchField(context);
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    if (await confirmClearRecents(context)) unawaited(onClear());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    return FocusGroup(
      id: _recentsGroup,
      kind: FocusGroupKind.chips,
      child: SingleChildScrollView(
        key: const PageStorageKey<String>(_recentsGroup),
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
        child: Row(
          spacing: spacing.s8,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.only(end: spacing.s8),
              child: Semantics(
                container: true,
                header: true,
                headingLevel: 2,
                child: Text(
                  l10n.recentSearches,
                  maxLines: 1,
                  style: tokens.typography.titleM.copyWith(
                    color: tokens.colors.text1,
                  ),
                ),
              ),
            ),
            for (final (i, query) in recents.indexed)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _widestChip),
                child: NfChip(
                  label: query,
                  icon: NfIcons.history,
                  onSelected: (_) => onPick(query),
                  stopId: '$_recentsGroup.$i',
                  order: i,
                ),
              ),
            NfButton(
              label: l10n.searchClearRecents,
              onPressed: () => unawaited(_clear(context)),
              style: NfButtonStyle.text,
              size: NfButtonSize.s,
              stopId: '$_recentsGroup.clear',
              order: recents.length,
            ),
          ],
        ),
      ),
    );
  }
}

/// One line of [row]'s cards over the whole width, as many as it has columns: as
/// large as on Explore, and as they look there.
class _RowOfCards extends StatelessWidget {
  const _RowOfCards({
    required this.id,
    required this.row,
    required this.onOpen,
    required this.onOptions,
  });

  final String id;
  final ExploreRowView row;
  final ValueChanged<BrowseItem> onOpen;
  final void Function(BrowseItem item, Offset? at) onOptions;

  @override
  Widget build(BuildContext context) {
    final wide = row.shape == ExploreRowShape.wide;
    final captionLines = row.shape == ExploreRowShape.posters ? 2 : 1;
    final leastCell = wide ? null : context.nf.sizes.poster.width;
    final moreLabel = AppLocalizations.of(context)!.moreOptions;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = NfPosterGrid.layoutOf(
          context,
          constraints.crossAxisExtent,
          captionLines: captionLines,
          landscape: wide,
          leastCell: leastCell,
        ).columns;
        return NfPosterGrid(
          id: id,
          itemCount: math.min(columns, row.items.length),
          // This is built at every step of a scroll, and the cards, whose row never
          // changes, only with the language.
          generation: moreLabel.hashCode,
          captionLines: captionLines,
          landscape: wide,
          leastCell: leastCell,
          itemBuilder: (context, i, width) {
            final item = row.items[i];
            final artwork = NfArtwork.expand(
              url: wide ? item.wideUrl : item.posterUrl,
              kind: wide ? ArtworkKind.card : ArtworkKind.poster,
              headers: item.artHeaders,
              fallbackTitle: item.title,
            );
            void open() => onOpen(item);
            void options(Offset? at) => onOptions(item, at);
            if (wide) {
              return NfWideCard(
                width: width,
                artwork: artwork,
                title: item.title,
                onTap: open,
                onOptions: options,
                moreLabel: moreLabel,
                stopId: '$id.$i',
                order: i,
              );
            }
            final year = captionLines == 2 ? item.year : null;
            return NfPosterCard(
              width: width,
              artwork: artwork,
              title: item.title,
              subtitle: year == null ? null : '$year',
              onTap: open,
              onOptions: options,
              moreLabel: moreLabel,
              stopId: '$id.$i',
              order: i,
            );
          },
        );
      },
    );
  }
}

/// The results of Explore's search in a wide window: the grid of [target], over the
/// whole width, its posters as large as on Explore's rows.
///
/// As the person types on, [target] is another one, and the results that show stay
/// until its first page has landed, or failed. So nothing blinks between two
/// letters, and only the first search shows the grey cells. While a card's menu, or
/// anything else, lies over the page they stay too: what is picked there is theirs.
class ExploreSearchResults extends ConsumerStatefulWidget {
  const ExploreSearchResults({
    super.key,
    required this.target,
    required this.ids,
    required this.empty,
    required this.lead,
    required this.onOpen,
    required this.onDragged,
  });

  final ExploreSearchGrid target;
  final GridPageIds ids;

  /// What a search that finds nothing says.
  final NfEmptyState empty;

  /// The wide first card. One function for as long as the page lives.
  final GridLead lead;

  /// Called with the title a card opens.
  final ValueChanged<BrowseItem> onOpen;

  /// Called as a finger starts to drag the results: a keyboard goes then.
  final VoidCallback onDragged;

  @override
  ConsumerState<ExploreSearchResults> createState() =>
      ExploreSearchResultsState();
}

class ExploreSearchResultsState extends ConsumerState<ExploreSearchResults> {
  /// The target whose results show.
  late ExploreSearchGrid _shown = widget.target;

  /// Whether focus goes into the results as they land, and the engine's count of keys
  /// as it was asked for: a key since then ends the wait.
  bool _enters = false;
  int _keys = 0;

  /// Whether the next frame's end looks again.
  bool _looksAgain = false;

  GridPageControllerProvider _listOf(ExploreSearchGrid target) =>
      gridPageControllerProvider(target, FocusMemory.routeKeyOf(context));

  @override
  void didUpdateWidget(ExploreSearchResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.target != oldWidget.target) _look();
  }

  /// Puts focus on the first result, as soon as there is one: Enter's. Where the
  /// search failed it goes to Retry, and where there is nothing it stays in the
  /// field.
  void enter() {
    _enters = true;
    _keys = FocusEngine.of(context).keyDowns;
    _look();
  }

  /// Shows the results asked for once they have landed, and brings focus into them
  /// where it waits for them, or was on one of those that go.
  void _look() {
    final target = widget.target;
    final list = ref.read(_listOf(target));
    if (list.phase == GridPhase.loading) return;
    if (list.phase == GridPhase.loaded && list.items.isEmpty) {
      // Its first pages held nothing to show. A grid that shows asks for more itself.
      if (list.paging == GridPaging.loading) return;
      if (list.paging == GridPaging.more) return _askOn(target);
    }
    if (target != _shown) {
      if (!FocusEngine.of(context).isShown(ModalRoute.of(context))) {
        return _lookAgain();
      }
      if (focusShowsIn<ExploreSearchResultsState>(this)) {
        _enters = true;
        _keys = FocusEngine.of(context).keyDowns;
      }
      // Its cards keep their ids by index.
      FocusMemory.of(context)
          .forgetGroup(FocusMemory.routeKeyOf(context), widget.ids.cards);
      setState(() => _shown = target);
    }
    if (_enters) {
      _enters = false;
      _land(list.phase);
    }
  }

  /// Asks for [target]'s next page, once nothing is being built.
  void _askOn(ExploreSearchGrid target) => scheduleMicrotask(() {
    if (mounted && widget.target == target) {
      ref.read(_listOf(target).notifier).loadMore();
    }
  });

  /// Looks again after the next frame, whatever draws it: what lies over the page
  /// draws some as it goes.
  void _lookAgain() {
    if (_looksAgain) return;
    _looksAgain = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _looksAgain = false;
      if (mounted) _look();
    });
  }

  void _land(GridPhase phase) {
    final engine = FocusEngine.of(context);
    final routeKey = FocusMemory.routeKeyOf(context);
    final keys = _keys;
    // Once the frame has built them, and an empty state's own.
    afterFrameFocus(() {
      if (!mounted || engine.keyDowns != keys) return;
      switch (phase) {
        case GridPhase.loaded:
          _focusFirst(engine, routeKey);
        case GridPhase.failed:
          engine.focusStop(routeKey, widget.ids.retry);
        case GridPhase.unavailable:
          engine.focusStop(routeKey, widget.ids.addons);
        case GridPhase.empty:
          focusSearchField(context);
        case GridPhase.loading:
          break;
      }
    }, requestFrame: true);
  }

  /// Focuses the first card, which a list that has gone far down brings back first.
  void _focusFirst(FocusEngineController engine, Object routeKey) {
    final cards = widget.ids.cards;
    final first = widget.ids.cardAt(0);
    if (engine.focusStop(routeKey, first)) return;
    FocusMemory.of(context).remember(routeKey, cards, first, order: 0);
    engine.requestEntry(cards);
  }

  bool _dragged(ScrollStartNotification start) {
    if (start.dragDetails != null) widget.onDragged();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(_listOf(widget.target), (_, _) => _look());
    return NotificationListener<ScrollStartNotification>(
      onNotification: _dragged,
      child: GridPageBody(
        key: ValueKey(_shown),
        target: _shown,
        ids: widget.ids,
        header: SliverToBoxAdapter(child: SizedBox(height: _topOf(context))),
        empty: widget.empty,
        takesFirstFocus: false,
        leastCell: context.nf.sizes.poster.width,
        lead: widget.lead,
        onOpen: widget.onOpen,
      ),
    );
  }
}
