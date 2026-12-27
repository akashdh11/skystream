/// Search's results while one provider is chosen (plan 3I, Task 3I-7c, decision
/// 10): that provider's titles as one grid.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusMemory,
        NfArtwork,
        NfContext,
        NfLive,
        NfPosterCard,
        NfPosterGrid,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:skystream/common/browse/grid_skeleton.dart';
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection;
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_section_grid_source.dart'
    show browseItemOfHit;
import 'package:skystream/common/search/search_u3.dart' show searchColumnGroup;
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/kept_offset_scroll.dart';
import 'package:skystream/common/widgets/offset_correction_sliver.dart';
import 'package:skystream/common/widgets/told_when_shown.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_checks_view.dart';
import 'package:skystream/features/search/presentation/search_section_entry.dart';
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchSectionFirstStop;
import 'package:skystream/features/search/presentation/search_states.dart';
import 'package:skystream/features/search/presentation/search_status.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The grid's focus group, and what its cards' stops start with. No section's
/// group is called so: every provider's id holds a colon.
const String searchOneGroup = 'search-one';

/// The stop of the grid's card at [index].
String searchOneStop(int index) => '$searchOneGroup.$index';

/// Whether [stop] is one of the grid's cards, or the status line's Retry.
bool isSearchOneStop(String stop) =>
    stop == searchOneRetryStop || stop.startsWith('$searchOneGroup.');

/// The card a TV's return to Search lands on, in [state], one provider's
/// results, where its column was left on [stop]: that card while the grid holds
/// one at its place, else the last, as a grid that holds fewer titles now is
/// shown at its end. Null for a stop that is no card of the grid's, and while
/// there is no grid.
String? searchOneReturnOf(SearchViewState state, String stop) {
  if (!stop.startsWith('$searchOneGroup.')) return null;
  final place = int.tryParse(stop.substring(searchOneGroup.length + 1));
  final section = _titled(state);
  if (place == null || place < 0 || section == null) return null;
  return searchOneStop(math.min(place, section.hits.length - 1));
}

/// The chosen provider's section while it has titles to show, whole or cut
/// short; null while it searches, and once it ended with none.
SearchSection? _titled(SearchViewState state) {
  final section = state.sections.firstOrNull;
  return section == null || searchSectionFirstStop(section) == null
      ? null
      : section;
}

/// The stop of the field, the bar's: where focus goes when nothing here can
/// take it.
const String _fieldStop = 'search-field';

/// Where the view keeps its place in the page's storage. The sections' list has
/// a place of its own, which stands while one provider is chosen.
const String _placeStorage = 'search-one-place';

/// The view's place as it last left the tree: the query and the choice it
/// showed, its offset, and how much lay above the grid.
typedef _Place = ({
  int generation,
  SearchChoice choice,
  double offset,
  double leading,
});

bool _tvLowOf(DeviceFacts facts) => facts.isTvLow;

/// The results of a query while one provider is chosen, top to bottom, in one
/// scroll view keyed `search-one-results`: the status line ([SearchOneLine]),
/// the box of a site's check while one stands ([SearchChecksView]), and every
/// title the search holds of the provider (`kSearchSectionMax` at most), in a
/// poster grid. No heading and no chips: the pill above names the provider. No
/// "View all" either, as the grid is it, and no page is asked for at its end: a
/// provider's search answers once.
///
/// While the provider searches, the grid's grey boxes stand where its titles
/// will ([GridSkeleton]). A search that ended with none shows its state
/// ([SearchStateView]) in the middle of the room, in place of the line, whose
/// words the state would say again; its buttons lead to a Retry and to the
/// other providers.
///
/// The screen keys it anew by the query's generation and by the choice, so each
/// starts at its top, with the grey boxes at once in place of the old titles.
///
/// ## Its place
///
/// A switch of tabs takes the view away, and it keeps its offset in the page's
/// storage, for the query and the choice alone, under a name of its own: so the
/// sections stand where they stood once every provider is chosen again. Another
/// choice, or another query, keeps nothing of it, neither the offset nor the
/// card a TV's focus was last on, as that card is another title now. What
/// comes, goes or grows above the grid while the view's top lies in it, as the
/// box of a site's check, moves the offset with it, so what is in view stays
/// put ([OffsetCorrectionSliver]), and so it does across a switch of tabs.
///
/// ## The cards
///
/// A card is a section's (`SearchSectionView`): it opens its title, its menu is
/// every poster's, and it has one line under it, the title. The columns and the
/// gutters are View all's. The grid builds the cards in view alone, and on a
/// weak TV nothing past its view.
///
/// ## What is heard
///
/// A screen reader hears how the search ended, once, as it ends: "24 results",
/// or what the state says. An end that the view is made with says nothing.
///
/// ## Focus
///
/// The grid is the group [searchOneGroup], each card the stop `search-one.<i>`.
/// On a TV the page is a column of the band's right (`SearchU3`), and a press
/// moves by the boxes: row 1 keeps the page at its top, so what stands above it
/// is in view, and Up goes there. From the bar and from the letter grid a press
/// comes in by a TV's order ([SearchResultsEntry]): to Retry, else to the box
/// of the check, else to the grid, on the card focused last in it, else its
/// first. Titles that land take no focus.
///
/// A stop that goes under focus, as Retry when it is pressed, a card as its
/// search runs again, or the box with its last site, hands focus to the first
/// card, else to the field, once the kit's recovery has acted; the screen's
/// panel is held shut meanwhile (Ruling 3G-120).
class SearchOneView extends ConsumerStatefulWidget {
  const SearchOneView({
    super.key,
    required this.generation,
    required this.choice,
    required this.width,
    required this.padding,
    required this.onOpen,
    required this.onRetry,
    required this.onSubmit,
    required this.followsFocus,
    required this.holdPanel,
    required this.routeKey,
    this.sectionEntry,
  });

  /// The generation of the query it shows: its place is kept under it.
  final int generation;

  /// What the person chose: its place is kept under it.
  final SearchChoice choice;

  /// How wide it is, [padding] included: what the box of a site's check is
  /// counted by before it is laid out.
  final double width;

  /// The room round the results: clear of the chrome and the bars.
  final EdgeInsetsDirectional padding;

  /// Opens a card's title.
  final void Function(TitleSeed seed) onOpen;

  /// Runs the section keyed by its id again.
  final void Function(String sectionId) onRetry;

  /// Submits a query as the screen's field does ([SearchStateView]).
  final void Function(String query) onSubmit;

  /// Whether focus shows, and is in the screen (`focusShowsIn`).
  final bool Function() followsFocus;

  /// Holds the screen's panel shut while focus moves on from a stop that went,
  /// and gives what lets go of it.
  final VoidCallback Function() holdPanel;

  /// The key of the route the view is on, as the screen's `RouteNote` heard it.
  final Object? Function() routeKey;

  /// What hands the bar's presses over on a TV, or null for none.
  final SearchSectionEntry? sectionEntry;

  @override
  ConsumerState<SearchOneView> createState() => _SearchOneViewState();
}

class _SearchOneViewState extends ConsumerState<SearchOneView>
    implements SearchResultsEntry {
  /// Made with the view, at the place kept for its query and choice, moved by
  /// what changed above the grid since, in the first build ([_resume]).
  late final ScrollController _scroll;

  /// The place kept, until the first build has read it; null for none.
  _Place? _kept;

  /// The page's storage, found while the view is in the tree: an element that
  /// leaves it has no parent to look it up by.
  PageStorageBucket? _page;

  /// The corrections of the offset asked for, and the last one's amount.
  int _corrections = 0;
  double _correction = 0;

  /// How much lay above the grid as last built.
  double? _leading;

  /// The titles the grid was last built for, and that grid: the same one while
  /// they are, so what changes above it builds no card again.
  List<SearchHit>? _gridHits;
  Widget? _grid;

  /// The box of the checks as last built, for its width and the room over it.
  ({double width, double above, Widget view})? _checks;

  @override
  void initState() {
    super.initState();
    widget.sectionEntry?.take(this);
    _page = PageStorage.maybeOf(context);
    final kept = _page?.readState(context, identifier: _placeStorage);
    if (kept is _Place &&
        kept.generation == widget.generation &&
        kept.choice == widget.choice) {
      _kept = kept;
      _scroll = KeptOffsetController(kept.offset);
    } else {
      _scroll = ScrollController(keepScrollOffset: false);
      _forgetCards();
    }
  }

  /// Forgets the card focused last in a grid shown before this one, which was
  /// of another provider or another query: this one is entered on its first
  /// card, and a TV's return finds no card in the column that was never
  /// focused.
  void _forgetCards() {
    final routeKey = widget.routeKey();
    if (routeKey == null) return;
    final memory = FocusMemory.of(context)
      ..forgetGroup(routeKey, searchOneGroup);
    final column = memory.lastStop(routeKey, searchColumnGroup);
    if (column != null && isSearchOneStop(column)) {
      memory.forgetGroup(routeKey, searchColumnGroup);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not a dependency: found again as the view moves, which comes here.
    _page = PageStorage.maybeOf(context);
  }

  @override
  void didUpdateWidget(SearchOneView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.sectionEntry, widget.sectionEntry)) return;
    oldWidget.sectionEntry?.letGo(this);
    widget.sectionEntry?.take(this);
  }

  @override
  void deactivate() {
    _keepPlace();
    super.deactivate();
  }

  @override
  void dispose() {
    widget.sectionEntry?.letGo(this);
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps the view's place as it leaves the tree, or forgets it where the
  /// screen shows another choice or query from now on. Nothing is kept while a
  /// kept offset is still to come back: a view made at it and not laid out
  /// since leaves that place for the next visit.
  void _keepPlace() {
    final page = _page;
    if (page == null) return;
    final state = ref.read(searchScreenControllerProvider);
    if (state.generation != widget.generation ||
        state.choice != widget.choice) {
      page.writeState(context, null, identifier: _placeStorage);
      return;
    }
    final leading = _leading;
    if (leading == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (_scroll is KeptOffsetController && !position.hasContentDimensions) {
      return;
    }
    page.writeState(context, (
      generation: widget.generation,
      choice: widget.choice,
      offset: position.pixels,
      leading: leading,
    ), identifier: _placeStorage);
  }

  /// What lies above the grid is now [leading] high: the first build starts the
  /// view at its kept place, moved by what changed there since, and a later one
  /// moves the offset by the change, each while the view's top lies in the
  /// grid.
  void _follow(double leading) {
    final was = _leading;
    _leading = leading;
    if (was == null) {
      final kept = _kept;
      final scroll = _scroll;
      _kept = null;
      if (kept == null || scroll is! KeptOffsetController) return;
      if (kept.offset < kept.leading) return;
      scroll.initialScrollOffset = math.max(
        0,
        kept.offset + leading - kept.leading,
      );
      return;
    }
    if ((leading - was).abs() < precisionErrorTolerance ||
        !_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    if (!position.hasContentDimensions || position.pixels < was) return;
    _correction = leading - was;
    _corrections++;
  }

  /// Whether the search had ended as last heard: a weak listener is told no
  /// value before its first, and each build makes a new one.
  bool? _settled;

  /// The end that was told last, until a search begins again: from then on it is
  /// old, and a reader that hasn't got to it leaves it out.
  String? _end;

  /// Tells a screen reader how the search ended, once: as it does, or, where a
  /// page covers Search then, as Search shows again. A cover pauses what the
  /// build watches but no weak listener, which hears the end as soon as
  /// anything reads the state.
  void _tellEnd() {
    if (!TickerMode.getValuesNotifier(context).value.enabled) return;
    final state = ref.read(searchScreenControllerProvider);
    final was = _settled;
    _settled = state.settled;
    if (!state.settled) _end = null;
    if (was != false || !state.settled) return;
    final l10n = AppLocalizations.of(context)!;
    final said = switch (state.phase) {
      _ when state.waitsForCheck => l10n.searchOneSiteCheck,
      SearchPhase.none => l10n.searchNoResultsFor(state.query),
      SearchPhase.failed => l10n.searchFailedTitle,
      SearchPhase.offline => l10n.youreOffline,
      _ => searchOneStatusOf(l10n, state)?.text,
    };
    if (said == null) return;
    _end = said;
    NfLive.say(context, said, holds: () => mounted && _end == said);
  }

  /// Moves focus on from a stop of the view's that has gone with this build, by
  /// what stands now: [cards], a [retry] and the state's [buttons].
  void _followGone({
    required bool cards,
    required bool retry,
    required Set<String> buttons,
  }) {
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    if (stop == null) return;
    final gone = searchStateStops.contains(stop)
        ? !buttons.contains(stop)
        : stop == searchOneRetryStop
        ? !retry
        : isSearchOneStop(stop) && !cards;
    if (gone) _moveFocus();
  }

  /// Puts focus on the first card, else on the field, once the kit's recovery
  /// has acted, which picks by its registry's order. It does as the recovery
  /// does: nothing while focus is hidden, as after a touch, and nothing while
  /// it is outside the screen.
  void _moveFocus() {
    final release = widget.holdPanel();
    afterFrameFocus(() {
      try {
        if (!mounted) return;
        final routeKey = widget.routeKey();
        if (routeKey == null || !widget.followsFocus()) return;
        final engine = FocusEngine.of(context);
        final cards = _titled(ref.read(searchScreenControllerProvider)) != null;
        if (!cards || !engine.focusStop(routeKey, searchOneStop(0))) {
          engine.focusStop(routeKey, _fieldStop);
        }
        // At once, so the screen hears it while its panel is held shut.
        FocusManager.instance.applyFocusChangesIfNeeded();
      } finally {
        release();
      }
    });
  }

  @override
  KeyEventResult enterFromBar(KeyEvent event) =>
      enterFirstBand() ? KeyEventResult.handled : KeyEventResult.ignored;

  @override
  bool enterFirstBand() {
    if (!mounted || widget.routeKey() == null) return false;
    final state = ref.read(searchScreenControllerProvider);
    final group = searchOneRetryOf(state) != null
        ? searchOneLineGroup
        : state.checks.isNotEmpty
        ? searchChecksHeadGroup
        : _titled(state) != null
        ? searchOneGroup
        : null;
    if (group == null) return false;
    FocusEngine.of(context).requestEntry(group);
    return true;
  }

  /// The grid of [hits]: the one last built while they are the same.
  Widget _gridOf(List<SearchHit> hits) {
    final built = _grid;
    if (built != null && identical(hits, _gridHits)) return built;
    _gridHits = hits;
    return _grid = NfPosterGrid(
      id: searchOneGroup,
      itemCount: hits.length,
      captionLines: 1,
      itemBuilder: (context, index, cellWidth) =>
          _card(context, hits[index], index, cellWidth),
    );
  }

  Widget _card(BuildContext context, SearchHit hit, int index, double width) {
    void open() => widget.onOpen(TitleSeed(browseItemOfHit(hit)));
    return NfPosterCard(
      width: width,
      artwork: NfArtwork.expand(
        url: hit.posterUrl,
        kind: ArtworkKind.poster,
        headers: hit.posterHeaders,
        fallbackTitle: hit.title,
      ),
      title: hit.title,
      onTap: open,
      onOptions: (at) => unawaited(
        showPosterCardMenu(
          this.context,
          ref,
          browseItemOfHit(hit),
          at,
          onViewDetails: open,
        ),
      ),
      moreLabel: AppLocalizations.of(context)!.moreOptions,
      stopId: searchOneStop(index),
      order: index,
    );
  }

  /// The box of the checks, [width] wide with [above] over it: one widget while
  /// both are the same, as it watches what it shows.
  Widget _checksOf(double width, double above) {
    final checks = _checks;
    if (checks != null && checks.width == width && checks.above == above) {
      return checks.view;
    }
    final view = SearchChecksView(
      width: width,
      above: above,
      onStopsGone: _moveFocus,
    );
    _checks = (width: width, above: above, view: view);
    return view;
  }

  @override
  Widget build(BuildContext context) {
    final section = ref.watch(searchScreenControllerProvider.select(_titled));
    final stated = ref.watch(
      searchScreenControllerProvider.select(searchStateShows),
    );
    final buttons = ref.watch(
      searchScreenControllerProvider.select(searchStateStopsOf),
    );
    final retry = ref.watch(
      searchScreenControllerProvider.select(searchOneRetryOf),
    );
    final checks = ref.watch(
      searchScreenControllerProvider.select(SearchChecksSize.new),
    );
    final tvLow = ref.watch(deviceFactsProvider.select(_tvLowOf));
    _settled ??= ref.read(searchScreenControllerProvider).settled;
    // Weakly: the watches alone keep the controller watched, so a page over
    // Search pauses it.
    ref.listen(
      searchScreenControllerProvider.select((state) => state.settled),
      (_, _) => _tellEnd(),
      weak: true,
    );
    final spacing = context.nf.spacing;
    final padding = widget.padding;
    final width = widget.width - padding.start - padding.end;
    final line = stated ? 0.0 : SearchOneLine.extentOf(context);
    // 16 dp from the line's words to what follows it, and as much round the box
    // of the checks.
    final rest = SearchOneLine.restOf(context);
    final above =
        padding.top +
        line +
        SearchChecksView.extentOf(context, checks, width: width);
    _follow(above + (stated ? 0 : rest));
    _followGone(cards: section != null, retry: retry != null, buttons: buttons);
    final sides = EdgeInsetsDirectional.only(
      start: padding.start,
      end: padding.end,
    );
    return ToldWhenShown(
      controller: _scroll,
      onShown: _tellEnd,
      child: CustomScrollView(
        key: const ValueKey<String>('search-one-results'),
        controller: _scroll,
        // On a weak TV nothing past the view (lever 1, Ruling 3G-20).
        scrollCacheExtent: tvLow ? const ScrollCacheExtent.pixels(0) : null,
        slivers: [
          OffsetCorrectionSliver(serial: _corrections, amount: _correction),
          SliverPadding(
            padding: sides.copyWith(top: padding.top),
            sliver: SliverToBoxAdapter(
              child: stated
                  ? null
                  : Padding(
                      padding: EdgeInsetsDirectional.symmetric(
                        horizontal: spacing.gutter,
                      ),
                      child: SearchOneLine(onRetry: widget.onRetry),
                    ),
            ),
          ),
          SliverPadding(
            padding: sides,
            sliver: SliverToBoxAdapter(child: _checksOf(width, rest)),
          ),
          if (stated)
            FillRemainingSliver(
              leading: above,
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: padding.start + spacing.gutter,
                  end: padding.end + spacing.gutter,
                  bottom: padding.bottom,
                ),
                child: Center(
                  child: SearchStateView(onSubmit: widget.onSubmit),
                ),
              ),
            )
          else
            SliverPadding(
              padding: sides.copyWith(
                top: rest,
                bottom: padding.bottom + spacing.s16,
              ),
              sliver: section == null
                  ? const GridSkeleton(captionLines: 1)
                  : _gridOf(section.hits),
            ),
        ],
      ),
    );
  }
}
