/// Explore's own search (plan 3S, Tasks 3S-11 and 3S-12).
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart'
    show Material, MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        InitialFocus,
        NavChrome,
        NfButtonSize,
        NfContext,
        NfEmptyState,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfLetterGrid,
        NfSectionHeader,
        NfSpinner,
        NfTextField,
        TvTextEntry,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/grid_page_body.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart' show GridPhase;
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/l10n/letter_grid_labels.dart';
import 'package:skystream/common/metadata/explore_words.dart'
    show ExploreMode, exploreModeOf;
import 'package:skystream/common/search/search_lines.dart';
import 'package:skystream/common/search/search_results_grid.dart';
import 'package:skystream/common/search/search_u3.dart';
import 'package:skystream/features/explore/application/explore_search_controller.dart';
import 'package:skystream/features/explore/application/explore_search_state.dart';
import 'package:skystream/features/explore/presentation/explore_search_lead.dart';
import 'package:skystream/features/explore/presentation/explore_search_wide.dart';
import 'package:skystream/features/explore/presentation/explore_source_picker.dart'
    show exploreSourceOf;
import 'package:skystream/features/explore/presentation/explore_suggestion_row.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Where the page keeps its search in its own storage.
const String _holderStorage = 'explore-search';

/// How wide the window is where the page has its wide form, off a TV.
const double _wideFrom = 760;

/// The widest the field is there.
const double _widestField = 720;

/// The row of Back and the field; on a TV what is round the field's own row.
const String _barGroup = 'explore-search-bar';

/// The field and its × on a TV.
const String _fieldGroup = 'explore-search-field';

/// The stop of Back, off a TV.
const String _backStop = 'explore-search-back';

/// The keys a TV's remote types with.
const String _lettersGroup = 'explore-search-letters';

/// The ids of the results' grid.
const GridPageIds _gridIds = GridPageIds(
  cards: 'explore-search-grid',
  filters: 'explore-search-filters',
  retry: 'explore-search-retry',
  verify: 'explore-search-verify',
  moreRetry: 'explore-search-more-retry',
  moreVerify: 'explore-search-more-verify',
  addons: 'explore-search-addons',
);

/// Explore's own search, a page pushed on Explore over the source it shows
/// (plan 3S, decisions 26 to 28; boards `Explore-search-phone` and
/// `Explore-modes-large-screens`). It isn't the Search tab: it searches that
/// one source, and its words never touch Search's.
///
/// ## Layout
///
/// Under the page's own base colour, clear of the system's bars: Back and the
/// field, which stay at the top, and under them the lines or the grid.
///
/// - **The lines** ([SearchLines]) show before the first submit, and again
///   while a person types: the recent searches, from the one history Search
///   has too, then the titles suggested ([ExploreSuggestionRow]), and a
///   spinner under them while a request runs, or "No results found" where a
///   service has nothing for the words and no line shows. They end above the
///   keyboard, and a drag puts it away.
/// - **The grid** ([GridPageBody]) is of the query submitted last, with
///   "No results found" for none, and the grid's own states for the rest. It
///   stays built under the lines, unseen, its tickers off and out of focus's
///   reach, so it comes back as it was.
///
/// ## What a person does
///
/// - The field has focus as the page opens, so a phone's keyboard is up. There
///   is no button beside it: the keyboard's Search key, Enter, or a recent
///   search submits, and a suggestion opens its title, which is a recent then.
/// - Typing, the field's × and a tap in the field bring the lines back over
///   the grid. Focus alone doesn't, so a Tab past the field changes nothing. The
///   × puts the person into the field, the keyboard up.
/// - Back, the arrow as the system's, first goes from the lines to the grid
///   they cover, the field saying what it is of again, and then to Explore. A
///   phone's keyboard takes the first Back itself.
/// - A query submitted again shows the grid it has, at its place; one that had
///   failed is asked again.
///
/// ## What it keeps
///
/// The page goes from the tree on a tab switch. What was typed and what shows
/// are in an [ExploreSearchHolder], kept in the page's storage, which lives and
/// goes with the page, and the grid's list and place are kept as every grid
/// page's are. No location, log or `toString` holds a word of it.
///
/// ## In a wide window
///
/// From 760 dp on, but on a TV (the owner, 27 December 2026):
///
/// - **The field** stands where the shell's pill does on the pages with one, as high
///   as that and at most 720 dp wide, and Back where every page has it.
/// - **Before a person types** the recent searches are chips on one line with Clear,
///   and the first of Explore's rows that it had loaded come under them
///   ([ExploreSearchStart]).
/// - **As they type** the results themselves come once they pause, as posters over the
///   whole width, and no lines ([ExploreSearchResults]). Those that show stay until
///   the next are there. The first is a wide card, where it has a wide picture
///   ([ExploreSearchLead]).
/// - **Enter** puts focus on the first result, and remembers the search; a title
///   opened from the results is remembered by its name. Up from the first row goes to
///   the field, and Back leaves the page at once.
///
/// A window that crosses 760 dp keeps the text and its results.
///
/// ## On a TV
///
/// The page is U3, the layout Search has ([SearchU3]; plan 3S, Task 3S-12): the
/// field over the letter grid, which stay, and beside them the lines or the
/// results, the only part that scrolls. The page's start is the screen's, as it
/// has no rail. Its source heads that column, "Movies & Shows" and TMDB, over
/// the lines as over the results ([SearchResultsGrid]).
///
/// - **First focus** is the field, and on a return the stop focused last. What
///   lands takes focus from nobody.
/// - **The keys** type into the field. Search submits, and leaves focus on it.
///   Keyboard opens the system's, whose answer is searched for at once.
/// - **The field:** Down from it or its × goes to the first key, and Up from
///   the top keys to it.
/// - **Toward the end** from the field or the end-most keys goes into the
///   column: to the line nearest, or to the card focused last, else the first,
///   or to Retry. While nothing there can take it, focus stays.
/// - **In the column** a press toward the start, from the first card of a row,
///   a line or Retry, goes to the key at its height. Up over the top and Down
///   under the end stay: nothing stands over the heading.
/// - **The lines** come back over the results as the person types, and go as
///   the text is the query again, as Search's do.
/// - **Back** puts the system's keyboard away, then the lines over results,
///   then the page. It clears nothing, so nothing says it does.
class ExploreSearchPage extends ConsumerStatefulWidget {
  const ExploreSearchPage({super.key});

  @override
  ConsumerState<ExploreSearchPage> createState() => _ExploreSearchPageState();
}

/// What the page's frame is built by: a key in the field builds only the lines
/// again.
typedef _Frame = ({bool lines, ExploreSearchGrid? results});

_Frame _frameOf(ExploreSearchState state) =>
    (lines: state.lines, results: state.results);

class _ExploreSearchPageState extends ConsumerState<ExploreSearchPage> {
  late final ExploreSearchHolder _holder;

  /// Whether the page has just opened: a page back from a tab switch gives the
  /// field no focus, and brings up no keyboard.
  late final bool _opened;

  late final TextEditingController _field;
  final FocusNode _focus = FocusNode(debugLabel: 'Explore search');
  final ScrollController _linesScroll = ScrollController();
  final GlobalKey<ExploreSearchResultsState> _results = GlobalKey();

  /// What the bookmark adds of the wide form's cards run under ([BookmarkAdds]):
  /// cancelled as the page goes, and not as other results come.
  final CallScope _adds = CallScope();

  /// Whether the page has its wide form, or null before its first build.
  bool? _wide;

  /// Whether the system's keyboard, asked for by its key, is still up.
  bool _asking = false;

  ExploreSearchControllerProvider get _search =>
      exploreSearchControllerProvider(_holder);

  ExploreSearchController get _controller => ref.read(_search.notifier);

  @override
  void initState() {
    super.initState();
    final storage = PageStorage.maybeOf(context);
    final kept = storage?.readState(context, identifier: _holderStorage);
    _opened = kept is! ExploreSearchHolder;
    if (kept is ExploreSearchHolder) {
      _holder = kept;
    } else {
      // Explore writes the source it shows there at once as it changes.
      final mode = ref.read(preferencesProvider).peek(PrefKeys.exploreMode);
      _holder = ExploreSearchHolder(exploreModeOf(mode).name);
      storage?.writeState(context, _holder, identifier: _holderStorage);
    }
    _field = TextEditingController(text: ref.read(_search).text);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wide = !_tv && MediaQuery.widthOf(context) >= _wideFrom;
    if (wide == _wide) return;
    _wide = wide;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.searchAsTyped(_wide!);
    });
  }

  @override
  void dispose() {
    _adds.cancel();
    _field.dispose();
    _focus.dispose();
    _linesScroll.dispose();
    super.dispose();
  }

  bool get _tv => context.nf.device == DeviceClass.tv;

  void _typed(String text) {
    // A TV has no tap that brings the lines over the results, or takes them
    // away, so there they are of the edit alone.
    if (_tv && text.trim() == ref.read(_search).results?.query) {
      _controller.showResults();
    } else {
      _controller.setText(text);
    }
    // Another text's lines start at their top.
    if (_linesScroll.hasClients) _linesScroll.jumpTo(0);
  }

  void _write(String text) => _field.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  /// Searches for [text], the field's or a recent's, and lets go of the field
  /// under touch, so the keyboard goes and the results show. With keys in use
  /// focus stays in it, and Down goes on into the results.
  void _submit(String text) {
    // The keyboard's action let go of the field before this. With keys in use
    // the field keeps focus, for more typing and for Down. On a TV what was
    // pressed keeps it.
    final keys =
        !_tv &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    if (keys) focusSearchField(context);
    final before = ref.read(_search).results;
    if (!_controller.submit(text)) return;
    final results = ref.read(_search).results!;
    final routeKey = FocusMemory.routeKeyOf(context);
    if (results != before) {
      // Another grid, whose cards keep their ids by index.
      FocusMemory.of(context).forgetGroup(routeKey, _gridIds.cards);
    } else {
      final grid = gridPageControllerProvider(results, routeKey);
      if (ref.read(grid).phase == GridPhase.failed) {
        ref.read(grid.notifier).retry();
      }
    }
    if (!keys) return _leaveLines();
    if (_wide!) {
      afterFrameFocus(() => _results.currentState?.enter(), requestFrame: true);
    }
  }

  /// Puts focus where it goes as the lines go: from one of them to the field.
  /// Under touch it lets go of the field, but on a TV, where something always
  /// has focus.
  void _leaveLines() {
    final manager = FocusManager.instance;
    if (inSearchPanel(manager.primaryFocus)) {
      focusSearchField(context);
    } else if (!_tv && manager.highlightMode == FocusHighlightMode.touch) {
      _focus.unfocus();
    }
  }

  void _pick(String recent) {
    _write(recent);
    _submit(recent);
  }

  /// Goes from the lines back to the grid they cover: Back's first step.
  void _backToResults() {
    _leaveLines();
    _controller.showResults();
    _write(ref.read(_search).text);
  }

  /// Opens the title of the suggestion [item]. Under touch the field lets go
  /// first, so that Back shows the lines and not the keyboard over them.
  void _openTitle(BrowseItem item) {
    _letGoUnderTouch();
    _controller.open(item);
  }

  void _letGoUnderTouch() {
    if (!_tv &&
        FocusManager.instance.highlightMode == FocusHighlightMode.touch) {
      _focus.unfocus();
    }
  }

  /// A result opens [item]'s title, in a wide window.
  void _openingResult(BrowseItem item) {
    _letGoUnderTouch();
    _controller.remember(item);
  }

  /// A card of Explore's rows opens [item]'s title, in a wide window.
  void _openCard(BrowseItem item) {
    _letGoUnderTouch();
    _controller.openTitle(item);
  }

  /// The menu of a card of Explore's rows, in a wide window. It is the page's, for the
  /// rows go as soon as a search begins.
  void _cardMenu(BrowseItem item, Offset? at) => unawaited(
    showPosterCardMenu(
      context,
      ref,
      item,
      at,
      onViewDetails: () => _openCard(item),
      parent: _adds,
    ),
  );

  Widget _lead({
    required BrowseItem item,
    required double width,
    required double height,
    required VoidCallback onOpen,
    required void Function(Offset? at) onOptions,
    required String stopId,
  }) => ExploreSearchLead(
    item: item,
    width: width,
    height: height,
    rests: _search.select(_restsOf),
    onOpen: onOpen,
    onOptions: onOptions,
    stopId: stopId,
  );

  static bool _restsOf(ExploreSearchState state) =>
      state.text.trim() == state.results?.query;

  /// The Keyboard key on a TV: asks for the field's whole text by the system's
  /// keyboard, as OK on the field does, and searches for the answer. Back there
  /// answers nothing, and changes nothing.
  Future<void> _keyboard() async {
    if (_asking) return;
    _asking = true;
    final String? answer;
    try {
      answer = await TvTextEntry.of(context).edit(
        context,
        initial: _field.text,
        hint: AppLocalizations.of(context)!.searchHint,
        textInputAction: TextInputAction.search,
      );
    } finally {
      _asking = false;
    }
    if (!mounted || answer == null) return;
    if (answer != _field.text) {
      _write(answer);
      _typed(answer);
    }
    _submit(answer);
  }

  /// The page's start as a side of the screen, as a press goes.
  TraversalDirection get _startSide =>
      Directionality.of(context) == TextDirection.ltr
      ? TraversalDirection.left
      : TraversalDirection.right;

  /// A press [direction] at an edge of the field on a TV.
  bool _fieldEdge(TraversalDirection direction) {
    if (direction == TraversalDirection.down) {
      FocusEngine.of(context).requestEntry(_lettersGroup);
    } else if (direction != TraversalDirection.up && direction != _startSide) {
      _intoColumn(direction);
    }
    return true;
  }

  /// A press [direction] at an edge of the letter grid.
  bool _lettersEdge(TraversalDirection direction) {
    if (direction == TraversalDirection.up) {
      focusSearchField(context);
    } else if (direction != TraversalDirection.down &&
        direction != _startSide) {
      _intoColumn(direction);
    }
    return true;
  }

  /// A press [direction] at an edge of the column, the lines' or the results'.
  bool _columnEdge(TraversalDirection direction) {
    final from = FocusManager.instance.primaryFocus;
    if (direction == _startSide && from != null) {
      FocusEngine.of(context)
          .requestEntryNear(_lettersGroup, from: from, direction: direction);
    }
    return true;
  }

  /// Goes into the column, if it has a stop now. It never waits for one, so
  /// what lands later moves no focus.
  void _intoColumn(TraversalDirection direction) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null) return;
    FocusEngine.of(context).requestEntryNear(
      ref.read(_search).lines ? searchPanelLinesGroup : searchColumnGroup,
      from: from,
      direction: direction,
    );
  }

  @override
  Widget build(BuildContext context) {
    final frame = ref.watch(_search.select(_frameOf));
    final results = frame.results;
    final lines = frame.lines;
    // Nothing on the page names it but the field's hint. It is what the button
    // in Explore's header that opens it is called.
    final name = AppLocalizations.of(context)!.search;
    // The view's padding, not the media's (1E Ruling 31).
    final safe = MediaQuery.viewPaddingOf(context);
    final wide = _wide!;
    return PopScope(
      canPop: wide || !lines || results == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _backToResults();
      },
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: name,
        child: Material(
          color: context.nf.colors.base,
          child: Padding(
            padding: EdgeInsets.fromLTRB(safe.left, safe.top, safe.right, 0),
            child: _tv
                ? _onTv(context, lines: lines, results: results)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Bar(
                        wide: wide,
                        field: _SearchField(
                          controller: _field,
                          focus: _focus,
                          autofocus: _opened,
                          wide: wide,
                          onChanged: _typed,
                          onSubmitted: _submit,
                          onTapInside: () => _controller.showLines(),
                        ),
                      ),
                      Expanded(
                        child: wide
                            ? _underWideField(context, results)
                            : Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (results != null)
                                    _UnderLines(
                                      covered: lines,
                                      child: GridPageBody(
                                        key: ValueKey(results),
                                        target: results,
                                        ids: _gridIds,
                                        empty: _nothing(context),
                                      ),
                                    ),
                                  if (lines)
                                    _Lines(
                                      search: _search,
                                      scroll: _linesScroll,
                                      onPick: _pick,
                                      onOpen: _openTitle,
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// What shows under the field in a wide window: the start, or the [results], down
  /// to a keyboard's top.
  Widget _underWideField(
    BuildContext context,
    ExploreSearchGrid? results,
  ) => Builder(
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: results == null
          ? Consumer(
              builder: (context, ref, _) => ExploreSearchStart(
                mode: exploreModeOf(_holder.source),
                recents: ref.watch(_search.select((state) => state.recents)),
                onPick: _pick,
                onClear: () => _controller.clearRecents(),
                onOpen: _openCard,
                onOptions: _cardMenu,
              ),
            )
          : BookmarkAdds(
              scope: _adds,
              host: this.context,
              child: ExploreSearchResults(
                key: _results,
                target: results,
                ids: _gridIds,
                empty: _nothing(context),
                lead: _lead,
                onOpen: _openingResult,
                onDragged: _letGoUnderTouch,
              ),
            ),
    ),
  );

  /// The page on a TV, as the class says it.
  Widget _onTv(
    BuildContext context, {
    required bool lines,
    required ExploreSearchGrid? results,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final mode = exploreModeOf(_holder.source);
    final heading = NfSectionHeader(
      title: exploreSourceOf(mode, l10n).label,
      note: switch (mode) {
        ExploreMode.tmdb => 'TMDB',
        ExploreMode.anime => 'AniList',
        ExploreMode.stremio => null,
      },
      maxLines: 1,
    );
    return InitialFocus(
      stopId: searchFieldStop,
      child: SearchU3(
        // A panel, whose every edge is asked for: a row by itself keeps focus
        // at its end.
        bar: FocusGroup(
          id: _barGroup,
          kind: FocusGroupKind.panel,
          onEdge: _fieldEdge,
          child: FocusGroup(
            id: _fieldGroup,
            kind: FocusGroupKind.row,
            leavesAtEnd: true,
            child: SizedBox(
              width: kU3ColumnWidth,
              child: _SearchField(
                controller: _field,
                focus: _focus,
                onChanged: _typed,
                onSubmitted: _submit,
              ),
            ),
          ),
        ),
        grid: NfLetterGrid(
          id: _lettersGroup,
          controller: _field,
          labels: letterGridLabels(l10n),
          onChanged: _typed,
          onSubmit: _submit,
          onKeyboard: () => unawaited(_keyboard()),
          onEdge: _lettersEdge,
        ),
        caption: const SizedBox.shrink(),
        results: (padding) => results == null
            ? const SizedBox.shrink()
            : _UnderLines(
                covered: lines,
                child: SearchResultsGrid(
                  key: ValueKey(results),
                  target: results,
                  ids: _gridIds,
                  padding: padding,
                  onLeave: () => _columnEdge(_startSide),
                  heading: heading,
                  empty: _nothing(context),
                ),
              ),
        onColumnEdge: _columnEdge,
        panel: lines
            ? (padding) => _Lines(
                search: _search,
                scroll: _linesScroll,
                onPick: _pick,
                onOpen: _openTitle,
                column: (padding: padding, heading: heading),
                onEdge: _columnEdge,
              )
            : null,
      ),
    );
  }

  static NfEmptyState _nothing(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfEmptyState(
      icon: NfIcons.search,
      title: l10n.exploreSearchNone,
      body: l10n.exploreSearchNoneHint,
    );
  }
}

/// The results under the lines while [covered]: built, but unseen, still and
/// out of focus's reach, so they come back as they were.
class _UnderLines extends StatelessWidget {
  const _UnderLines({required this.covered, required this.child});

  final bool covered;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: covered,
    child: TickerMode(
      enabled: !covered,
      child: ExcludeFocus(excluding: covered, child: child),
    ),
  );
}

/// How far in from the page's start Back's disc stands off a TV: where every
/// page has it (`NfSizes.barSide`), the page being clear of the system's sides.
double _backStartOf(BuildContext context) {
  final tokens = context.nf;
  // The view's padding, not the media's (1E Ruling 31).
  final view = MediaQuery.viewPaddingOf(context);
  final safe = Directionality.of(context) == TextDirection.ltr
      ? view.left
      : view.right;
  return tokens.sizes.barSide(
        FormFactor.of(context).navChrome,
        gutter: tokens.spacing.gutter,
        safe: safe,
      ) -
      safe;
}

/// Where the field begins off a TV, from the page's start: past Back and the
/// gap after it.
double _fieldStartOf(BuildContext context) {
  final tokens = context.nf;
  return _backStartOf(context) +
      tokens.sizes.buttonM +
      tokens.sizes.barGap(FormFactor.of(context).navChrome);
}

/// How far from the page's end the field ends at the most in a wide window: as far
/// from the window's edge as it begins from the other, so that its middle is the
/// window's, as the shell's pill's is, with a notch at one side too.
double _wideFieldEndOf(BuildContext context) {
  final view = MediaQuery.viewPaddingOf(context);
  final notch = Directionality.of(context) == TextDirection.ltr
      ? view.left - view.right
      : view.right - view.left;
  return math.max(0, _fieldStartOf(context) + notch);
}

/// Back and the [field] off a TV, in the bar that every page has at its top, as a
/// pushed page's header has its Back and its title (`NfPageHeader.isBar`): the
/// field from beside Back's disc to the other gutter, over the whole width as
/// Search's, or in a [wide] window in the middle, as the shell's pill.
class _Bar extends StatelessWidget {
  const _Bar({required this.wide, required this.field});

  final bool wide;
  final Widget field;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    // Its touch target is wider than its disc, whose place counts. Beside a phone's
    // notch it has less room before the disc.
    final start = _backStartOf(context);
    final before = math.min(start, (sizes.touchTarget - sizes.buttonM) / 2);
    return FocusGroup(
      id: _barGroup,
      kind: FocusGroupKind.row,
      // Up from the results goes to the field, and never to Back.
      entry: wide ? FocusEntry.first : FocusEntry.remembered,
      entryStopId: wide ? searchFieldStop : null,
      child: Container(
        margin: EdgeInsetsDirectional.only(
          top: sizes.barTop(
            FormFactor.of(context).navChrome,
            safe: MediaQuery.viewPaddingOf(context).top,
          ),
        ),
        constraints: BoxConstraints(minHeight: sizes.barHeight),
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [
            PositionedDirectional(
              start: start - before,
              top: 0,
              bottom: 0,
              width: before + (sizes.touchTarget + sizes.buttonM) / 2,
              child: OverflowBox(
                alignment: AlignmentDirectional.centerEnd,
                maxWidth: sizes.touchTarget,
                child: NfIconButton(
                  icon: NfIcons.back,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => unawaited(Navigator.of(context).maybePop()),
                  style: NfIconButtonStyle.floating,
                  size: NfButtonSize.m,
                  stopId: _backStop,
                  order: 0,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: _fieldStartOf(context),
                end: wide ? _wideFieldEndOf(context) : tokens.spacing.gutter,
              ),
              // The same boxes in both forms, so that the field stays the same one,
              // with its focus and its keyboard, as the window changes between them.
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: wide
                      ? const BoxConstraints(maxWidth: _widestField)
                      : const BoxConstraints(minWidth: double.infinity),
                  child: field,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How high the shell's pill is on the pages that have it at the top.
double _pillHeightOf(BuildContext context) {
  final sizes = context.nf.sizes;
  return FormFactor.of(context).navChrome == NavChrome.labelledTopPill
      ? sizes.topPillLabelled
      : sizes.topPillIcon;
}

/// The page's field.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focus,
    required this.onChanged,
    required this.onSubmitted,
    this.autofocus = false,
    this.wide = false,
    this.onTapInside,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final bool autofocus;

  /// Whether it stands in the place of the shell's pill, as high as that.
  final bool wide;

  /// Called at a tap in the field or on its ×.
  final VoidCallback? onTapInside;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final onTapInside = this.onTapInside;
    return TextFieldTapRegion(
      onTapInside: onTapInside == null ? null : (_) => onTapInside(),
      child: NfTextField(
        controller: controller,
        focusNode: focus,
        search: true,
        pillHeight: wide ? _pillHeightOf(context) : null,
        leading: NfIcons.search,
        hint: l10n.searchHint,
        clearLabel: l10n.searchClearQuery,
        textInputAction: TextInputAction.search,
        autofocus: autofocus,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        stopId: searchFieldStop,
        order: 1,
      ),
    );
  }
}

/// The lines under the field, or in a TV's results column, in a scroll view of
/// their own.
class _Lines extends ConsumerWidget {
  const _Lines({
    required this.search,
    required this.scroll,
    required this.onPick,
    required this.onOpen,
    this.column,
    this.onEdge,
  });

  final ExploreSearchControllerProvider search;
  final ScrollController scroll;
  final ValueChanged<String> onPick;

  /// Opens a suggestion's title.
  final ValueChanged<BrowseItem> onOpen;

  /// On a TV, the padding of U3's results column and what heads it.
  final ({EdgeInsetsDirectional padding, Widget heading})? column;

  /// What a press at their edges does on a TV (`SearchLines.onEdge`).
  final bool Function(TraversalDirection direction)? onEdge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (recents, suggestions, asking, none) = ref.watch(
      search.select(
        (state) => (state.recents, state.suggestions, state.asking, state.none),
      ),
    );
    ExploreSearchController controller() => ref.read(search.notifier);
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final phone = tokens.device == DeviceClass.phone;
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchLines(
          recents: recents,
          onPick: onPick,
          onRemove: (query) => controller().removeRecent(query),
          onClear: () => controller().clearRecents(),
          onEdge: onEdge,
          suggestions: [
            for (final (i, item) in suggestions.indexed)
              ExploreSuggestionRow(
                item: item,
                onTap: () => onOpen(item),
                stopId: 'search-panel.suggestion.$i',
              ),
          ],
        ),
        if (asking)
          Padding(
            padding: EdgeInsets.only(top: spacing.s24),
            child: Center(child: NfSpinner(semanticLabel: l10n.loading)),
          )
        else if (none && recents.isEmpty)
          // In line with the lines' own words.
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              phone ? spacing.s16 : spacing.s12,
              spacing.s16,
              phone ? spacing.s16 : spacing.s12,
              0,
            ),
            child: Text(
              l10n.exploreSearchNone,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
      ],
    );
    const key = PageStorageKey<String>('explore-search-lines');
    if (column case (:final padding, :final heading)) {
      return SingleChildScrollView(
        key: key,
        controller: scroll,
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: spacing.gutter,
              ),
              child: lines,
            ),
          ],
        ),
      );
    }
    // On a phone the rows go from edge to edge, their glyphs on the gutter. A
    // larger page has them under the field, as wide as it is.
    final sides = phone
        ? EdgeInsetsDirectional.zero
        : EdgeInsetsDirectional.only(
            start: _fieldStartOf(context),
            end: spacing.gutter,
          );
    final under = math.max(
      MediaQuery.viewInsetsOf(context).bottom,
      MediaQuery.viewPaddingOf(context).bottom,
    );
    return SingleChildScrollView(
      key: key,
      controller: scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: sides.add(
        EdgeInsets.only(top: spacing.s8, bottom: under + spacing.s24),
      ),
      child: lines,
    );
  }
}
