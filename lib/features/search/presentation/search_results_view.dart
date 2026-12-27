/// Search's results under the bar (plan 3G, Tasks 3G-12a, 3G-12b, 3G-13,
/// 3G-15a and 3G-15b; Rulings 3G-15, 3G-16, 3G-17, 3G-19, 3G-20, 3G-62,
/// 3G-63, 3G-64, 3G-65, 3G-67, 3G-68, 3G-83, 3G-87, 3G-89, 3G-106, 3G-107,
/// 3G-108, 3G-112, 3G-120, 3G-121, 3G-122, 3G-130 and 3G-131; R3-3 and rule
/// 5; plan 3I, decisions 6, 8 and 9): one scroll view of the status line and
/// the chips while a section is in scope, the check section and the standing
/// sections, or the
/// state that shows in their place, kept in its place by a section across a
/// switch of tabs, with TV-low's lever 1 and a TV's entry rule.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show clampDouble, immutable, listEquals, precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show FocusSemanticEvent, RenderParagraph, RenderSliverFixedExtentList;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfContext,
        NfLive,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        RevealPolicy,
        afterFrameFocus,
        reduceMotionOf;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_summary.dart' show SearchSummary;
import 'package:skystream/common/search/search_u3.dart' show searchColumnGroup;
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/kept_offset_scroll.dart';
import 'package:skystream/common/widgets/lazy_fixed_extent_list.dart';
import 'package:skystream/common/widgets/offset_correction_sliver.dart';
import 'package:skystream/common/widgets/told_when_shown.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_bar.dart'
    show searchPillsGroup;
import 'package:skystream/features/search/presentation/search_checks_view.dart';
import 'package:skystream/features/search/presentation/search_chips.dart';
import 'package:skystream/features/search/presentation/search_one_view.dart'
    show isSearchOneStop;
import 'package:skystream/features/search/presentation/search_section_entry.dart';
import 'package:skystream/features/search/presentation/search_section_view.dart';
import 'package:skystream/features/search/presentation/search_states.dart';
import 'package:skystream/features/search/presentation/search_status.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the field, the bar's (`SearchQueryBar`): where focus goes when
/// no chip and no section can take it (Ruling 3G-63).
const String _fieldStop = 'search-field';

/// How many sections the list keeps built past each edge of its view on every
/// device but TV-low, which keeps none (lever 1, Ruling 3G-20): one, so the
/// section next to the view is built, its cards stops a press of the D-pad
/// can reach, and no more are held (Ruling 3G-68(1)). A searching section has
/// no stop (Ruling 3G-64(5)): a TV's entry rule reaches past it.
const int _cachedSections = 1;

/// Whether a device of [facts] is TV-low, by its one rule
/// (`DeviceFacts.isTvLow`, Ruling 3G-13): what the list watches for lever 1.
bool _tvLowOf(DeviceFacts facts) => facts.isTvLow;

/// Where the list keeps its place in the page's storage (Ruling 3G-19).
const String _placeStorage = 'search-place';

/// The list's place as it last left the tree (Rulings 3G-19, 3G-67(3),
/// 3G-122 and 3G-130): the query's generation and the choice it showed, the
/// sections' [layout] it last built, its [offset], the section it keeps its
/// place by ([anchor], or null for none), the card or the tile the results
/// column remembers when the anchor is its section on a TV ([remembered],
/// plan 3T, Ruling 3T-8), the length of its view ([viewport], null for a list
/// never laid out), and the page storage that holds its rails' offsets, and
/// its band's.
typedef _Place = ({
  int generation,
  SearchChoice choice,
  _Layout layout,
  double offset,
  String? anchor,
  String? remembered,
  double? viewport,
  PageStorageBucket rails,
});

/// A query's results, top to bottom, in one scroll view keyed `search-sections`
/// (Ruling 3G-15): the status line before the chips, on their line or over it
/// ([SearchHead], [SearchChipsBand]; plan 3I, decision 8), the check section
/// while a row stands ([SearchChecksView]), then the standing sections
/// ([SearchViewState.shown]): those with titles in the order they came in, then
/// those that still search. While none stands, none, failed and offline show in
/// their place ([SearchStateView], Ruling 3G-65(5)), filling the room the rest
/// leave in the view, and the status, the chips and the check section stay
/// above them. While no section is in scope, as under none with no section
/// (Ruling 3G-55) or failed with none (Ruling 3G-56), neither the status nor
/// the chips show, which would say nothing, and the state draws at their place
/// (Ruling 3G-87).
///
/// The screen keys it anew by the query's generation and what the person chose
/// ([choice]), so a new query or a new choice starts at the top, its rails at
/// their start.
///
/// ## Its place across a switch of tabs (Rulings 3G-19, 3G-67(3) and 3G-122)
///
/// As the list leaves the tree, as a switch of tabs takes Search away, it
/// keeps its place in the page's storage, which the shell keeps for the tab
/// (`search-place`): the query's generation and the choice it shows, the
/// sections' layout it last built, its offset, its anchor, the length of its
/// view, and the page storage of its rails. The anchor is the section it
/// keeps its place by (Ruling 3G-122, which amends Ruling 3G-67(3)):
/// - the section that holds focus;
/// - else, on a TV, the section of the card or the View all tile focused
///   last on the route (Ruling 3G-131), the stop the focus engine's memory
///   keeps for it, read as the screen's entry reads it ([searchCardAt]),
///   while that section stands with hits. The memory is found while the list
///   is in the tree, as the page's storage is: an element that leaves has no
///   ancestor to look it up by;
/// - else Ruling 3G-89's rule: none while the view's top lies above the
///   sections, else the first answered section whose bottom lies below it.
///
/// Nothing is kept while a kept offset is still to come back: a list made at
/// its kept offset and not laid out since, as one built again under a page
/// pushed over Search, leaves that place for the next visit (the grid page's
/// rule).
///
/// As the list is made, the place kept for the query's generation and the
/// choice is read, and the list's first build, before its first layout, starts
/// it where that place puts it: at the kept offset moved as the anchor's
/// correction in the tree would move it, by the anchor's top in the layout it
/// builds less its top in the kept one. An anchor that collapsed while away
/// gives its place to the section that moves up into it; with no anchor the
/// kept offset stands. That is the scroll's initial offset
/// ([KeptOffsetController.initialScrollOffset]), so the first frame lays the
/// list out there and no frame draws it anywhere else. On a TV, where the
/// anchor is the remembered stop's section, the route's entry will land on that
/// stop and reveal its slot, so the list starts where the entry will leave it
/// (Ruling 3G-130): since plan 3T, U3's keyline, the slot's top on the view's
/// top, within the list's extents, and the list's start for the first section
/// while its slot lies whole in the view there, as the entry's reveal puts it
/// (Ruling 3T-13(e)). The view is not laid out at the first build, so its
/// length is the one the list left with: on a TV the results column's, which a
/// switch of tabs leaves as it was. So on a TV of either class the remembered
/// stop's section is built, on TV-low too, and the entry lands on the stop with
/// the list where its first frame drew it, moving nothing; off a TV, the
/// section first on screen keeps its top. The rails read their offsets from the
/// storage kept, so a tile left is built again where it was. An offset past
/// where the sections now end, as after sections below that searched as Search
/// went answered none and collapsed, starts at their end, taken at the first
/// layout, with nothing springing back ([KeptOffsetController]). A place kept
/// for another query or another choice, or none, starts the list at its top,
/// with a storage of its own.
///
/// ## What it watches
///
/// It watches the ids of the sections in scope and of those that stand, what
/// the check section's height hangs on ([SearchChecksSize]), whether a state
/// shows, and the buttons it shows (`select`), so it is built again only when a
/// section joins, leaves or collapses, the check section comes, goes, opens or
/// closes, or changes a row while it is open, or a state or a button of it
/// shows or goes: one that goes under focus is the list's to follow (Ruling
/// 3G-120). Each chip and each section watches its own, so an answer that
/// changes one section builds its chip and its section again, and nothing else;
/// the status line watches the summary, the check section what it shows, and
/// the state what it reads. The list keeps the band's widget while its chips
/// are the same (Ruling 3G-121), so a section that collapses, which builds the
/// list again, builds its own chip again and none of the others.
///
/// ## Fixed extents (rule 5)
///
/// Every standing section is a poster rail's height with two caption lines and
/// a heading that opens it (`NfRail.heightOf`, Ruling 3G-16), with the gap between
/// rails round it, its own part above ([searchSectionGapOf]) and the rest after
/// it, searching or answered, built as it comes into view. The status line and
/// the chips keep their extent from the first build, whatever they say, while a
/// section is in scope ([SearchHeadLayout.extent]), and the check section's is
/// counted before it is laid out, closed and open
/// ([SearchChecksView.extentOf]), from the [width] the screen gives the list.
/// So a section's place is its index, and the extent above the first section is
/// known without a layout. In a debug build the state's sliver checks that the
/// extent drawn above it is the one counted.
///
/// ## A query's own memory
///
/// Its rails, and the band, keep their offsets in a page storage of the
/// list's own, so a rail scrolled away and back keeps its place while the
/// query lasts, a switch of tabs included, and a new list's rails start at
/// their start (the screen forgets the focus memory of the page at each
/// submit, so they are entered on their first card).
///
/// ## The anchor (R3-3)
///
/// A section that answers none, fails, or is cut short with no hits collapses
/// to its chip: it leaves the list in the frame that tells it, with no
/// animation, and the sections under it move up. When the list's layout
/// changes, it finds the anchor (Ruling 3G-89): the section that holds focus;
/// else, while the view's top lies above the sections, none; else the first
/// answered section whose bottom lies below the view's top. With only sections
/// that search in view there is none either: the offset stays, and an answer
/// shows where it comes in. An answer comes in under those before it, so it
/// moves no anchor (plan 3I, decision 6). When the extent above the
/// anchor changes, as when a section above it collapses or comes back after
/// a Retry, a pending plugin's one section above it becomes its providers'
/// sections, or the check section comes, goes or grows, the offset moves by the
/// change in the same layout ([OffsetCorrectionSliver]): no frame shows the
/// shift, and
/// what is in view stays put. An anchor that collapses itself keeps its place
/// for the section that moves up into it. The section that holds focus stays
/// put even where the sections are too short for the list to scroll so far:
/// the list gets the room under them that it needs, and gives it back as it
/// needs it no more. Across a switch of tabs the list
/// keeps its place by the same rule, with a TV's remembered card or tile
/// before the first on screen (Rulings 3G-122 and 3G-131, "Its place across
/// a switch of tabs").
///
/// While the view's top lies above the sections, in the status line, the chips
/// or the check section, with no section focused, it corrects
/// nothing: what sits at the view's top stays put, and what changes under it
/// flows. The check section opens under its line, a section a chip's Retry
/// brings back shows at the front, and the sections move down. Focus on a chip
/// or in the check section is no section's.
///
/// A reveal under way, as a TV's after a press, glides to an offset it took
/// before the layout changed, and would undo the correction. So when the list
/// moves with a section holding focus, the focused stop's reveal is asked
/// again after the frame, with a jump: it lands where the reveal meant to.
/// On a TV the first section's reveal keeps the list at its start (below),
/// which would undo a correction made at rest at the next press along the
/// section: so its reveal leaves the list where it is, until focus goes
/// elsewhere on the screen.
///
/// A section is known by its provider's id, so one that moves keeps its
/// element, its focus and its rail's offset.
///
/// ## To a chip's section (plan 3I, decision 9)
///
/// Off a TV an answered chip goes to its section, built or not: a section's
/// place is its index. The list glides there, or jumps where that is more than
/// two views away or motion is reduced, and ends with the section at the view's
/// top, or as near it as the sections' end lets it. Where the
/// sections above it change on the way, it goes on to where the section lies
/// now. After a key's press focus goes to the section's first card, or the one
/// it was last left on, as into any row, unless another key has gone down
/// since; after a finger's or a pointer's it stays where it is, and a screen
/// reader goes on to the section's heading. A finger or the wheel takes the list
/// over on its way, and nothing more follows.
///
/// ## What is heard
///
/// A screen reader hears how the search ended, in the status line's words, as
/// it ends: once, wherever the list stands, and again only as it ends after
/// more was asked, as by a Retry. An end that the list is made with, as when
/// Search shows again, says nothing.
///
/// ## On a TV (Task 3G-15b)
///
/// On TV-low, a TV of the low RAM class (`DeviceFacts.isTvLow`), the list
/// builds nothing past its view (lever 1, Ruling 3G-20): its cache extent is
/// 0, and its sections are a [LazyFixedExtentList], which builds nothing while
/// it lies wholly past the view, as below a check section that fills it,
/// where Flutter's list would still build its first section (Ruling 3H-21's
/// C1). Every other device keeps Flutter's list, and one section past each
/// edge (Ruling 3G-68(1)).
///
/// So on a TV the section with hits a press of Up or Down goes to may not be
/// built: past the view on TV-low, as for a press that comes while the list
/// glides; and past sections that search, which have no stop, on every TV,
/// since two of them in a row leave the next past one section's cache (Ruling
/// 3G-83). Such a press goes to the next section with hits that way, past those
/// that search ([_SearchResultsViewState._enter]). One the list has built is
/// the engine's to enter, as it glides to it, where the engine finds it: for
/// Down, one whose top lies at or below the view's top, as the engine takes
/// only a box whose top lies below that of the stop it leaves, and so from the
/// bar, above the view, can miss one that starts above the view (Rulings 3G-108
/// and 3G-112); for Up, one that lies in part in the view (Ruling 3G-107). Else
/// the list jumps to where the engine's reveal would put it, which builds it,
/// and the engine enters it once a frame has, on its remembered card, else its
/// first (`FocusEngineController.requestEntry`), revealed with a jump. A
/// section's band is its slot, the gap after it included, which on a TV is a
/// band group of its own (`search-<id>.band`) declaring U3's keyline (plan 3T,
/// Ruling 3T-13(e)): the engine puts the slot's top on the view's top, the
/// results column's, within the list's extents, and keeps the list at its
/// start for the first section while its slot lies whole in the view there.
/// So the list jumps to that place (Rulings 3G-106 and 3T-13(e)). A TV of
/// another class, whose cache holds the section, lands on the same card with
/// the list in the same place, and the jump draws no frame with the list
/// anywhere else. With no section with hits below, a press of Down is
/// the engine's, which finds no stop: focus stays, and the list doesn't move.
///
/// Up with no section with hits above goes on by a TV's order (Ruling
/// 3G-68(4)): the bar, the chips' Retry stops, the check section, then the
/// sections. From the first section it goes to the check section while it
/// stands, back on the stop it was left on, else to the chips while one offers
/// Retry, else to the bar's pills, never the field (plan 3T, Ruling 3T-8); from
/// the check section's first line, its Verify and its chevron, to the chips,
/// else the pills. Each group is entered by its own rule, on its remembered
/// stop, else its first, as a press that goes into it is, revealed with a jump
/// (Ruling 3G-107): the engine alone picks by the boxes it finds, and misses
/// the band once it lies out of view (Task 3G-12a's concern 3). Down from the
/// check section's last line of stops ([searchCheckStops]), its hidden rows
/// read first, and from a chip while the check section doesn't stand, goes to
/// the first section with hits by the same rule. Down from a pill of the bar,
/// which the screen hands on ([SearchSectionEntry.fromBar]), and End from the
/// letter grid's end-most key ([SearchSectionEntry.enterFirstBand]) go by the
/// order wherever the list stands (Rulings 3G-108 and 3T-8): to the chips while
/// one offers Retry, else to the check section while it stands, else to the
/// first section with hits. From above, the bar or a chip, the check section is
/// entered on its first line, on Verify while it stands and else on the
/// chevron (TVN-15). The engine looks below the bar, and would miss the band,
/// the check section and a section the list holds above its view, where Up into
/// the pills leaves them.
///
/// ## A focused stop that goes
///
/// The kit's recovery picks the next stop by its registry's order, not by
/// what the person meant, so once it has acted ([afterFrameFocus]) the list
/// moves focus on, with the list's offset as the frame laid it out:
/// - a section whose focused card goes, as it runs again and shows its
///   skeleton, or collapses as its entry comes back failed, puts it on the
///   first card of the next standing section with hits, else on that of the
///   previous one, by the order they stood in as it went, else on the field
///   (Rulings 3G-63 and 3G-64): its chip is pending or away then, and no stop;
/// - a chip whose Retry ran its section again puts it on the next chip that is
///   a stop, else the previous one, else the first card of the first standing
///   section with hits, else the field (Ruling 3G-63);
/// - the state's primary, its Retry as its sections run again or as it
///   submits the query again, or Search all as it asks every provider, and the
///   check section as it goes whole, put it on the first card of the first
///   standing section with hits, else on the field (Ruling 3G-120). A Verify
///   that goes is the recovery's, within the check section, whose chevron
///   always stands.
///
/// A searching section is no target. It does as the recovery does: nothing
/// while focus is hidden, as after a touch, and nothing when focus is outside
/// the screen, as on a page that opened over it ([followsFocus]). The move
/// opens neither the screen's panel nor its flyout: the list holds the panel
/// shut from the build that drops the stop until the move has acted
/// ([holdPanel], Ruling 3G-120).
class SearchResultsView extends ConsumerStatefulWidget {
  const SearchResultsView({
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

  /// The generation of the query the list shows: its place is kept under it.
  final int generation;

  /// What the person chose, which the list shows: its place is kept under it.
  final SearchChoice choice;

  /// How wide the list is, [padding] included. The check section's height
  /// hangs on it, which the list counts before it is laid out; the screen
  /// knows it from the window's width and the chrome's.
  final double width;

  /// The room round the results: clear of the chrome and the bars.
  final EdgeInsetsDirectional padding;

  /// Opens a card's title.
  final void Function(TitleSeed seed) onOpen;

  /// Runs the section keyed by its id again: a chip's Retry.
  final void Function(String sectionId) onRetry;

  /// Submits a query as the screen's field does: the failed state's Retry
  /// with no section in scope ([SearchStateView]).
  final void Function(String query) onSubmit;

  /// Whether focus shows, and is in the screen: where the kit's recovery
  /// acts, and so where the list moves focus on after it (`focusShowsIn`).
  final bool Function() followsFocus;

  /// Holds the screen's panel shut while the list moves focus on from a stop
  /// of its own that went under focus (Ruling 3G-120), from the build that
  /// drops the stop: gives what lets go of the hold, called once the move has
  /// acted.
  final VoidCallback Function() holdPanel;

  /// The key of the route the list is on, which its focus is remembered by,
  /// as the screen's `RouteNote` heard it, or null before it has: read as
  /// the list acts, never as it builds, so a page pushed over Search and
  /// popped builds it not (Ruling 3G-19).
  final Object? Function() routeKey;

  /// What hands the bar's presses to the list's entry rule on a TV, or null
  /// for none ([SearchSectionEntry]).
  final SearchSectionEntry? sectionEntry;

  @override
  ConsumerState<SearchResultsView> createState() => _SearchResultsViewState();
}

class _SearchResultsViewState extends ConsumerState<SearchResultsView>
    implements SearchResultsEntry {
  /// The list's scroll, made with the list: at the offset of the place kept
  /// for the query's generation and the choice, moved by its anchor in the
  /// first build ([_resume]), else at the top. It keeps no offset in a page
  /// storage of its own: the list keeps its place ([_keepPlace]).
  late final ScrollController _scroll;

  /// The page storage of the query's rails and its band: their offsets while
  /// it lasts, the place's when the list comes back to it.
  late final PageStorageBucket _storage;

  /// The page's storage, which keeps the list's place while another tab
  /// shows: found while the list is in the tree, as an element that leaves
  /// it has no parent to look it up by.
  PageStorageBucket? _page;

  /// The place kept for the query's generation and the choice, read as the
  /// list is made, until its first build starts the list where it puts it
  /// ([_resume]); null for none.
  _Place? _kept;

  /// On a TV, the focus engine's memory, where the list reads the card the
  /// results column focused last as it keeps its place (Rulings 3G-122 and
  /// 3T-8); null off a TV. Found while the list is in the tree, as [_page]
  /// is.
  FocusMemory? _memory;

  /// Each section's slot, by its provider's id, kept while its height is.
  final _slots = <String, _SectionSlot>{};

  /// The corrections of the offset asked for, and the last one's amount.
  int _corrections = 0;
  double _correction = 0;

  /// The room under the sections that the one that holds focus needs to stay
  /// where it is, as they are too short for the list to scroll so far
  /// ([_anchor]).
  double _room = 0;

  /// On a TV, the first section, while it stays where a correction put it
  /// with the list no longer at its start ([_bandRevealOf]): until focus goes
  /// elsewhere on the screen ([_focusMoved]). Null for none.
  String? _steady;

  /// The sections' layout as the list last built it: the layout on screen.
  _Layout? _built;

  /// The way to a pressed chip's section that the list is on, or null for none
  /// ([_goTo]), and how many times it has set out: what a way does at its end
  /// is the last one's to do.
  _Way? _way;
  int _ways = 0;

  /// The list of the sections, which a TV's entry rule asks what it has built.
  final _list = GlobalKey(debugLabel: 'search-sections-list');

  @override
  void initState() {
    super.initState();
    widget.sectionEntry?.take(this);
    _page = PageStorage.maybeOf(context);
    final kept = _page?.readState(context, identifier: _placeStorage);
    if (kept is _Place &&
        kept.generation == widget.generation &&
        kept.choice == widget.choice) {
      // Moved by the anchor in the first build ([_resume]).
      _scroll = KeptOffsetController(kept.offset);
      _storage = kept.rails;
      _kept = kept;
    } else {
      _scroll = ScrollController(keepScrollOffset: false);
      _storage = PageStorageBucket();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not a dependency: found again as the list moves, which comes here.
    _page = PageStorage.maybeOf(context);
    // Not a dependency either: an engine keeps one memory while it is in the
    // tree.
    _memory = context.nf.device == DeviceClass.tv
        ? FocusMemory.of(context)
        : null;
    // The text scale, the language or the window may have changed.
    _checksExtent = null;
    _headLayout = null;
  }

  @override
  void didUpdateWidget(SearchResultsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sectionEntry, widget.sectionEntry)) {
      oldWidget.sectionEntry?.letGo(this);
      widget.sectionEntry?.take(this);
    }
  }

  @override
  void deactivate() {
    _keepPlace();
    super.deactivate();
  }

  @override
  void dispose() {
    widget.sectionEntry?.letGo(this);
    FocusManager.instance.removeListener(_focusMoved);
    _scroll.dispose();
    super.dispose();
  }

  /// The summary last heard, which tells an end from what stood before it: a
  /// weak listener is told no value before its first, and each build makes a
  /// new one.
  SearchSummary? _heard;

  /// The end that was told last, until a search begins again: from then on it is
  /// old, and a reader that hasn't got to it leaves it out.
  String? _end;

  /// Tells a screen reader how the search ended, once: as it does, or, where a
  /// page covers Search then, as Search shows again. A cover pauses what the
  /// build watches but no weak listener, which hears the end as soon as
  /// anything reads the state.
  void _tellEnd() {
    if (!TickerMode.getValuesNotifier(context).value.enabled) return;
    final now = ref.read(searchScreenControllerProvider).summary;
    final was = _heard;
    _heard = now;
    if (!now.ended) _end = null;
    if (was == null || was.ended || !now.ended || now.providers == 0) return;
    final direction = Directionality.of(context);
    final said = searchStatusOf(AppLocalizations.of(context)!, now, direction);
    _end = said;
    NfLive.say(context, said, holds: () => mounted && _end == said);
  }

  /// Keeps the list's place in the page's storage as it leaves the tree
  /// (Rulings 3G-67(3) and 3G-122): the query's generation and the choice, the
  /// sections' layout last built, the list's offset, its anchor
  /// ([_keptAnchor]), and its rails' storage. Nothing is kept while a kept
  /// offset is still to come back: a list made at its kept offset and not
  /// laid out since leaves that place, its layout and its anchor, for the
  /// next visit.
  void _keepPlace() {
    final page = _page;
    final layout = _built;
    if (page == null || layout == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (_scroll is KeptOffsetController && !position.hasContentDimensions) {
      return;
    }
    final pixels = position.pixels;
    final anchor = _keptAnchor(layout, pixels);
    // Under an identifier of its own, the bucket reads nothing of the context.
    page.writeState(context, (
      generation: widget.generation,
      choice: widget.choice,
      layout: layout,
      offset: pixels,
      anchor: anchor.section,
      remembered: anchor.remembered,
      viewport: position.hasViewportDimension
          ? position.viewportDimension
          : null,
      rails: _storage,
    ), identifier: _placeStorage);
  }

  /// The section the list keeps its place by as it leaves the tree with the
  /// sections of [layout] at [pixels] (Ruling 3G-122), among [layout]'s, or
  /// null for none:
  /// - the section that holds focus, read by its stop's id
  ///   ([_sectionHoldingFocus]): a stop outside the list may have left the
  ///   tree first, and has no ancestor to look up;
  /// - else, on a TV, the section of the card or the View all tile the
  ///   results column focused last, which the focus engine's memory keeps
  ///   for the column's group ([searchColumnGroup], plan 3T, Rulings 3T-8
  ///   and 3T-14), read as the screen's entry reads it ([searchCardAt],
  ///   Ruling 3G-131), while it stands with hits: focus may have left the
  ///   screen for the shell's rail, on a TV through the letter grid or the
  ///   band, whose stop is then the route's last;
  /// - else Ruling 3G-89's: none while the view's top lies above the
  ///   sections, else the first answered section whose bottom lies below it,
  ///   and none with only sections that search there.
  ///
  /// With the second, and with the first on a TV, where the column's memory
  /// is the focused card, it gives the stop remembered too: the route's
  /// entry will land on it and reveal its slot, which the return resolves
  /// the place by (Rulings 3G-130 and 3T-13(e)). On a TV the reveal pins the
  /// slot's top on the keyline, or the list's start for the first section,
  /// which is not always where a section left focused lies after the
  /// sections above it change.
  ///
  /// Called as the list leaves the tree, before its own stops and sections
  /// do.
  ({String? section, String? remembered}) _keptAnchor(
    _Layout layout,
    double pixels,
  ) {
    final ids = layout.ids;
    final focused = _sectionHoldingFocus();
    final memory = _memory;
    final routeKey = widget.routeKey();
    final remembered = memory == null || routeKey == null
        ? null
        : memory.lastStop(routeKey, searchColumnGroup);
    // Read, not watched: the state as the list leaves.
    final stop = remembered == null
        ? null
        : searchCardAt(
            ref.read(searchScreenControllerProvider).shown,
            remembered,
          );
    if (focused != null && ids.contains(focused)) {
      return (
        section: focused,
        remembered: stop?.section == focused ? remembered : null,
      );
    }
    if (stop != null && ids.contains(stop.section)) {
      return (section: stop.section, remembered: remembered);
    }
    if (pixels < layout.leading) return (section: null, remembered: null);
    return (section: _firstOnScreen(layout, pixels), remembered: null);
  }

  /// Starts the list where the place kept for its query's generation and
  /// choice puts it, in its first build, which lays out [layout], before its
  /// scroll makes its position (Rulings 3G-122 and 3G-130): the scroll's
  /// initial offset ([KeptOffsetController.initialScrollOffset]), so the
  /// first frame lays the list out there and no frame draws it anywhere else
  /// ([_resumedAt]).
  void _resume(_Layout layout) {
    final kept = _kept;
    _kept = null;
    final scroll = _scroll;
    if (kept == null || scroll is! KeptOffsetController) return;
    // Read, not watched: the list's build watches what it lays out.
    final state = ref.read(searchScreenControllerProvider);
    scroll.initialScrollOffset = _resumedAt(
      kept,
      layout,
      state,
      bottom: widget.padding.bottom,
    );
  }

  /// Where the list starts, its sections laid out as [now] above the room
  /// [bottom], from the place [kept] (Ruling 3G-122): the kept offset moved as
  /// [_anchor] would correct it, by the kept anchor's top in [now] less its top
  /// in the kept layout, and never above the list's top. An anchor that
  /// collapsed while away gives its place to the section that moves up into it
  /// ([_placeOf]). With no anchor, the kept offset stands. An offset past where
  /// the sections now end starts at their end, which the scroll takes at the
  /// first layout ([KeptOffsetController]).
  ///
  /// On a TV, where the anchor is the section of the card the results
  /// column remembers, which the route's entry will land on while the
  /// section stands with hits ([searchCardAt]), the list starts where the
  /// entry will leave it, so the entry moves nothing (Ruling 3G-130): the
  /// section's top on the view's top, U3's keyline, within the list's
  /// extents, and the list's start for the first section while its slot
  /// lies whole in the view there, as the entry's reveal puts it
  /// ([_revealedAt], Ruling 3T-13(e)). The view is not laid out at the first
  /// build: its length is the one the list left with, on a TV the results
  /// column's, which a switch of tabs leaves as it was.
  static double _resumedAt(
    _Place kept,
    _Layout now,
    SearchViewState state, {
    required double bottom,
  }) {
    final anchor = kept.anchor;
    if (anchor == null) return kept.offset;
    final was = kept.layout;
    final from = was.ids.indexOf(anchor);
    if (from < 0) return kept.offset;
    final to = _placeOf(anchor, was: was.ids, now: now.ids);
    final place = math.max(0.0, kept.offset + now.topOf(to) - was.topOf(from));
    final remembered = kept.remembered;
    final viewport = kept.viewport;
    if (remembered == null ||
        viewport == null ||
        searchCardAt(state.shown, remembered)?.section != anchor) {
      return place;
    }
    final content = now.topOf(now.ids.length) + bottom;
    final furthest = math.max(0.0, content - viewport);
    return _revealedAt(
      top: now.topOf(to),
      extent: now.extent,
      viewport: viewport,
      first: to == 0,
      min: 0,
      max: furthest,
    );
  }

  /// What the list does as its layout goes from [was] to [now]: it moves
  /// focus on from a focused section that has gone, and asks for the
  /// correction that keeps the anchor in its place.
  void _relayout(_Layout was, _Layout now) {
    final focused = _focused();
    if (focused != null && !now.ids.contains(focused.section)) {
      // It collapsed (Ruling 3G-63).
      final gone = focused.section;
      _moveFocus((state) => _afterSection(state, gone, was.ids));
    }
    _anchor(was, now, focused);
    // A glide goes on to the offset it set out for, whatever the anchor's
    // correction does.
    if (_way case final way?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_way, way)) _setOut(way);
      });
    }
  }

  /// Goes to the section [id], whose answered chip was pressed, and had focus
  /// for [focused] (plan 3I, decision 9; the class's "To a chip's section"). A
  /// key's press takes focus along; a pointer's hides it, wherever a key had
  /// put it, and then nothing follows.
  void _goTo(String id, {required bool focused}) => _setOut(
    _Way(
      id,
      keys: focused && widget.followsFocus()
          ? FocusEngine.of(context).keyDowns
          : null,
    ),
  );

  /// Sets out on [way], or again from where the list is, as the sections above
  /// its end have changed.
  void _setOut(_Way way) {
    final index = _built?.ids.indexOf(way.section) ?? -1;
    if (index < 0 || !_scroll.hasClients) {
      _way = null;
      _ways++;
      return;
    }
    final position = _scroll.position;
    final to = _built!
        .topOf(index)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (identical(_way, way) && way.to == to) return;
    _way = way..to = to;
    final at = ++_ways;
    void arrived() {
      if (!mounted || at != _ways) return;
      _way = null;
      if ((position.pixels - to).abs() > precisionErrorTolerance) return;
      final keys = way.keys;
      if (keys == null) return _moveReader(way.section);
      if (!widget.followsFocus()) return;
      final engine = FocusEngine.of(context);
      if (engine.keyDowns != keys) return;
      engine.requestEntry(searchSectionGroup(way.section));
    }

    final far = (to - position.pixels).abs() > 2 * position.viewportDimension;
    if (far || reduceMotionOf(context)) {
      position.jumpTo(to);
      return arrived();
    }
    final motion = context.nf.motion;
    unawaited(
      position
          .animateTo(to, duration: motion.standard, curve: motion.standardCurve)
          .then((_) => arrived()),
    );
  }

  /// Has a screen reader that is on go on from the chip to the heading of the
  /// section [id], which the list has just brought to its view: it stays with
  /// what was pressed else, and says nothing of where that led. The section may
  /// be built by the next frame alone, as after a jump. Android and iOS can be
  /// asked for this, no other system.
  void _moveReader(String id) {
    if (!MediaQuery.accessibleNavigationOf(context)) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final list = mounted ? _list.currentContext : null;
        if (list != null) {
          _nameIn(list, id)?.sendSemanticsEvent(const FocusSemanticEvent());
        }
      })
      ..scheduleFrame();
  }

  /// The first text of the section [id] under [list], its provider's name, or
  /// null while that section isn't built.
  static RenderParagraph? _nameIn(BuildContext list, String id) {
    RenderObject? section;
    void find(Element element) {
      if (section != null) return;
      if (element.widget case SearchSectionView(section: final held)) {
        if (held.provider.id == id) section = element.renderObject;
        return;
      }
      element.visitChildElements(find);
    }

    list.visitChildElements(find);
    RenderParagraph? name;
    void read(RenderObject child) {
      if (name != null) return;
      child is RenderParagraph ? name = child : child.visitChildren(read);
    }

    section?.visitChildren(read);
    return name;
  }

  /// Asks for the correction that keeps the anchor in its place, when the
  /// layout [was] is [now].
  ///
  /// The anchor is the section that holds focus, [focused]; else none while
  /// the view's top lies above [was]'s sections; else the first answered
  /// section whose bottom lies below the view's top (Ruling 3G-89), and none
  /// with only sections that search there. When it has gone, its place is the
  /// one of the section that moves up into it ([_placeOf]).
  ///
  /// While [focused] stands and most of it is in view, the list gets the room
  /// it needs under the sections ([_room]); else it only gives room back, as
  /// far as it needs it no more where it stands. A section scrolled away from
  /// by the wheel or a finger still holds focus: room for it would leave the
  /// page empty once the sections below it end with nothing.
  void _anchor(_Layout was, _Layout now, _Focused? focused) {
    if (!_scroll.hasClients || was.extent <= 0) return;
    final position = _scroll.position;
    // A list not laid out yet, as one made at its kept offset under a page
    // over Search, has no view to keep an anchor in: its first layout takes
    // the offset as it was kept.
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return;
    }
    final pixels = position.pixels;
    final viewport = position.viewportDimension;
    // Where the sections will end, and the room under them that the list
    // needs to stand at an offset.
    final content = now.topOf(now.ids.length) + widget.padding.bottom;
    double roomAt(double offset) => math.max(0, offset + viewport - content);
    _room = math.min(_room, roomAt(pixels));
    var anchor = focused?.section;
    if (anchor == null) {
      // While the view's top lies above the sections, what sits there stays
      // put, and what changes under it flows (Ruling 3G-89).
      if (pixels < was.leading) return;
      anchor = _firstOnScreen(was, pixels);
    }
    if (anchor == null) return;
    final from = was.ids.indexOf(anchor);
    if (from < 0) return;
    final to = _placeOf(anchor, was: was.ids, now: now.ids);
    final moved = now.topOf(to) - was.topOf(from);
    // A focused stop that has gone is followed after the recovery instead.
    final stands = focused != null && now.ids.contains(focused.section);
    final middle = was.topOf(from) + was.height / 2;
    if (stands && middle > pixels && middle < pixels + viewport) {
      _room = roomAt(pixels + moved);
    }
    // The offset can't go past the end of the sections as they will be, and
    // of the room under them.
    final furthest = math.max(0.0, content + _room - viewport);
    final target = (pixels + moved).clamp(0.0, furthest);
    final correction = target - pixels;
    if (correction.abs() < precisionErrorTolerance) return;
    _correction = correction;
    _corrections++;
    if (!stands) return;
    if (!position.isScrollingNotifier.value) {
      if (to == 0 && context.nf.device == DeviceClass.tv) _keepSteady(anchor);
      return;
    }
    final routeKey = widget.routeKey();
    if (routeKey == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FocusEngine.of(context).focusStop(routeKey, focused.stop);
    });
  }

  /// Keeps the section [id], the first, where a correction put it, on a TV:
  /// from the build that asks for the correction on ([_steady]).
  void _keepSteady(String id) {
    if (_steady == null) FocusManager.instance.addListener(_focusMoved);
    _steady = id;
  }

  /// Focus moved: elsewhere on the screen, the section kept steady goes by
  /// its own rule again. Off the screen, as on the rail or a title's page, it
  /// may still come back to the card it left, which lies where it was.
  void _focusMoved() {
    if (_sectionHoldingFocus() == _steady || !widget.followsFocus()) return;
    FocusManager.instance.removeListener(_focusMoved);
    setState(() => _steady = null);
  }

  /// The section that holds focus, and the stop in it that has it, or null
  /// when focus is in no section.
  _Focused? _focused() {
    final node = FocusManager.instance.primaryFocus;
    final context = node?.context;
    if (node == null || context == null || !context.mounted) return null;
    final view = context.findAncestorWidgetOfExactType<SearchSectionView>();
    if (view == null) return null;
    final stop = stopIdOf(node);
    if (stop == null) return null;
    return (section: view.section.provider.id, stop: stop);
  }

  /// The place among [now], the standing sections' ids, of the section [id],
  /// which stood in [was]: its index, or for one that has collapsed, that of
  /// the section that moves up into its place: the next after it in [was] that
  /// still stands, else the end of those that stood before it.
  static int _placeOf(
    String id, {
    required List<String> was,
    required List<String> now,
  }) {
    final index = now.indexOf(id);
    if (index >= 0) return index;
    final from = was.indexOf(id);
    for (final next in was.skip(from + 1)) {
      final place = now.indexOf(next);
      if (place >= 0) return place;
    }
    for (final previous in was.take(math.max(0, from)).toList().reversed) {
      final place = now.indexOf(previous);
      if (place >= 0) return place + 1;
    }
    return 0;
  }

  /// The first answered section of [layout] whose bottom lies below the view's
  /// top at [pixels], or null while only sections that search do.
  static String? _firstOnScreen(_Layout layout, double pixels) {
    final below = (pixels - layout.leading - layout.height) / layout.extent;
    final index = math.max(0, below.floor() + 1);
    return index < layout.answered ? layout.ids[index] : null;
  }

  /// Where focus goes from the section [id], whose focused card went as it
  /// ran again or collapsed (Rulings 3G-63 and 3G-64): the first card of the
  /// next standing section with hits, else that of the previous one, by the
  /// order [was] in which they stood as it went; else that of one that has come
  /// in since, else the field. Its chip is no stop then: pending as it runs
  /// again, away as its entry comes back failed.
  static _Target _afterSection(
    SearchViewState state,
    String id,
    List<String> was,
  ) {
    final from = was.indexOf(id);
    for (final other in [
      ...was.skip(from + 1),
      ...was.take(math.max(0, from)).toList().reversed,
    ]) {
      final section = state.sectionOf(other);
      if (section != null && _hasHits(section)) return _firstStopOf(section);
    }
    return _firstWithHits(state);
  }

  /// Where focus goes once the chip of the section [id] ran it again (Ruling
  /// 3G-63, 3C-47's carry): the next chip that is a stop, else the previous
  /// one, else the first card of the first standing section with hits, else
  /// the field.
  static _Target _afterChip(SearchViewState state, String id) {
    final sections = state.sections;
    final at = sections.indexWhere((section) => section.provider.id == id);
    bool retries(SearchSection section) => _chipRetries(state, section);
    for (var index = at + 1; index < sections.length; index++) {
      if (retries(sections[index])) {
        return (
          stop: searchChipStop(sections[index].provider.id),
          section: null,
        );
      }
    }
    for (var index = at - 1; index >= 0; index--) {
      if (retries(sections[index])) {
        return (
          stop: searchChipStop(sections[index].provider.id),
          section: null,
        );
      }
    }
    return _firstWithHits(state);
  }

  /// Where focus goes from the state's primary, or from the check section,
  /// gone under focus (Ruling 3G-120): the first card of the first standing
  /// section with hits, else the field.
  static _Target _firstWithHits(SearchViewState state) {
    for (final standing in state.shown) {
      if (_hasHits(standing)) return _firstStopOf(standing);
    }
    return (stop: _fieldStop, section: null);
  }

  /// Whether [section] is a target for focus: it stands with hits, done or
  /// cut short, and so has a first card ([searchSectionFirstStop]). A
  /// searching section is none: it has no stop (Rulings 3G-63 and 3G-64).
  static bool _hasHits(SearchSection section) =>
      searchSectionFirstStop(section) != null;

  /// The first card of the standing [section], which has hits ([_hasHits]).
  static _Target _firstStopOf(SearchSection section) =>
      (stop: searchSectionFirstStop(section)!, section: section.provider.id);

  /// Moves focus on from a chip whose stop went as its Retry ran its section
  /// again (Ruling 3G-63).
  void _chipStopGone(String id) => _moveFocus((state) => _afterChip(state, id));

  /// Moves focus on from the standing section [id], whose focused card went
  /// as it ran again and showed its skeleton (Rulings 3G-63 and 3G-64).
  void _sectionStopGone(String id) {
    final was = _built?.ids ?? const <String>[];
    _moveFocus((state) => _afterSection(state, id, was));
  }

  /// Moves focus on from the check section, gone whole under focus as no
  /// provider left in the scope met a check (Ruling 3G-120).
  void _checksStopGone() => _moveFocus(_firstWithHits);

  /// Moves focus on from a button of the state that held focus, should it have
  /// gone with this build (Ruling 3G-120): Retry, as its sections run again
  /// and the state goes, or as it submits the query again; Search all, as it
  /// asks them all. A submit and a choice key a new list, whose first build
  /// this is, while the stop still holds focus in the list that goes: so too
  /// where the one provider that was chosen has gone, with focus in its grid
  /// ([isSearchOneStop]). [shown] are the buttons that show now.
  void _followGone(Set<String> shown) {
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    if (stop == null ||
        shown.contains(stop) ||
        !searchStateStops.contains(stop) && !isSearchOneStop(stop)) {
      return;
    }
    _moveFocus(_firstWithHits);
  }

  /// Puts focus, once the kit's recovery has acted, on the stop [pick] names
  /// as the state then stands, or nowhere for null.
  ///
  /// The stop that held focus has gone in this frame, and the recovery acts
  /// in Flutter's focus update after it, overriding a focus moved before
  /// (`focus_recovery.dart`), so this asks after the frame
  /// ([afterFrameFocus]). The list's offset as the frame laid it out is put
  /// back first, which also stops a reveal still gliding: the recovery's
  /// reveal leaves no trace, and the stop picked is revealed from there,
  /// which moves nothing while it is in view. A section's stop past the
  /// list's cache is not built: the list brings its section into view, and
  /// focuses the stop once the next frame has built it.
  ///
  /// The screen's panel is held shut from this call, in the build that drops
  /// the stop, until the move has acted, whatever it picked (Ruling 3G-120;
  /// [SearchResultsView.holdPanel]): Flutter's landing on the scope's last
  /// focused stop and the recovery's pick both come before the move, and
  /// either may land on the field, which would open the panel. The move's own
  /// focus is applied at once, so the screen hears it within the hold.
  ///
  /// It does as the recovery does: nothing while focus is hidden, as after a
  /// touch, and nothing when focus is outside the screen, as on a page that
  /// opened over it ([SearchResultsView.followsFocus]).
  void _moveFocus(_Target? Function(SearchViewState state) pick) {
    final release = widget.holdPanel();
    double? laidOut;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) laidOut = _scroll.position.pixels;
    });
    afterFrameFocus(() {
      var handedOn = false;
      try {
        if (!mounted) return;
        final routeKey = widget.routeKey();
        if (routeKey == null || !widget.followsFocus()) return;
        final target = pick(ref.read(searchScreenControllerProvider));
        if (target == null) return;
        final pixels = laidOut;
        if (pixels != null && _scroll.hasClients) {
          final position = _scroll.position;
          if ((position.pixels - pixels).abs() > precisionErrorTolerance ||
              position.isScrollingNotifier.value) {
            position.jumpTo(pixels);
          }
        }
        if (_focusNow(routeKey, target.stop)) return;
        final section = target.section;
        final layout = _built;
        if (section == null || layout == null || !_scroll.hasClients) return;
        final index = layout.ids.indexOf(section);
        if (index < 0) return;
        final position = _scroll.position;
        position.jumpTo(
          layout
              .topOf(index)
              .clamp(position.minScrollExtent, position.maxScrollExtent),
        );
        // The hold lasts until the stop, built by the next frame, has focus.
        handedOn = true;
        afterFrameFocus(() {
          try {
            if (mounted && widget.followsFocus()) {
              _focusNow(routeKey, target.stop);
            }
          } finally {
            release();
          }
        }, requestFrame: true);
      } finally {
        if (!handedOn) release();
      }
    });
  }

  /// Focuses the stop [stop] on the route [routeKey], and has the focus
  /// manager apply it at once, so the screen hears it while its panel is held
  /// shut (Ruling 3G-120). Whether the stop was built to take it.
  bool _focusNow(Object routeKey, String stop) {
    if (!FocusEngine.of(context).focusStop(routeKey, stop)) return false;
    FocusManager.instance.applyFocusChangesIfNeeded();
    return true;
  }

  void _open(TitleSeed seed) => widget.onOpen(seed);

  void _retry(String sectionId) => widget.onRetry(sectionId);

  @override
  KeyEventResult enterFromBar(KeyEvent event) => _enter(event, fromBar: true);

  /// A press in the list on a TV: its entry rule's ([_enter]).
  KeyEventResult _intoSection(FocusNode node, KeyEvent event) =>
      _enter(event, fromBar: false);

  /// What a press of Up or Down does on a TV, from a stop in the list, or
  /// from the bar for [fromBar] (Rulings 3G-20, 3G-68(4), 3G-83 and 3G-108;
  /// the class's "On a TV"): handled when the list moved focus itself; else
  /// ignored, and the press is the engine's. So is a key let go, an arrow
  /// with a modifier, which steers nothing, and any other key.
  ///
  /// - From a section: to the next section with hits that way, past those
  ///   that search ([_into]). Up with none goes on by a TV's order: to the
  ///   check section while it stands, else the chips while one offers Retry,
  ///   else the bar's pills ([_enterGroup]; plan 3T, Ruling 3T-8). Down with
  ///   none is the engine's, which finds no stop: focus stays and the list
  ///   doesn't move.
  /// - From the check section's first line, Up: to the chips, else the pills.
  ///   From its last line of stops, Down: to the first section with hits, once
  ///   the box has shown the rows it hid, whose press doesn't come here.
  ///   Between its lines, the engine moves.
  /// - From a chip, Down: to the check section's first line while it stands
  ///   (TVN-15), else to the first section with hits.
  /// - From a pill of the bar, Down goes by a TV's order wherever the list
  ///   stands (Ruling 3G-108): to the chips while one offers Retry, else as
  ///   from a chip. The engine looks below the bar's stop, and would miss what
  ///   the list holds above its view: the band, the check section, a section
  ///   its cache holds.
  KeyEventResult _enter(KeyEvent event, {required bool fromBar}) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        !mounted) {
      return KeyEventResult.ignored;
    }
    final down = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => true,
      LogicalKeyboardKey.arrowUp => false,
      _ => null,
    };
    final layout = _built;
    if (down == null || layout == null || widget.routeKey() == null) {
      return KeyEventResult.ignored;
    }
    // Read, not watched: the state as it stands at the press.
    final state = ref.read(searchScreenControllerProvider);
    final checkStops = searchCheckStops(state);
    final retries = _retries(state);
    final ids = layout.ids;
    final focused = fromBar ? null : _focused();
    if (focused != null) {
      final from = ids.indexOf(focused.section);
      if (from < 0) return KeyEventResult.ignored;
      final target = _withHits(state, ids, from, down: down);
      if (target != null) return _into(target, ids[target], down: down);
      if (down) return KeyEventResult.ignored;
      return _enterGroup(
        checkStops.isNotEmpty
            ? searchChecksGroup
            : retries
            ? searchChipsGroup
            : searchPillsGroup,
      );
    }
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    final line = checkStops.indexWhere((stops) => stops.contains(stop));
    if (line >= 0) {
      if (!down) {
        if (line > 0) return KeyEventResult.ignored;
        return _enterGroup(retries ? searchChipsGroup : searchPillsGroup);
      }
      if (line < checkStops.length - 1) return KeyEventResult.ignored;
    } else {
      final fromChip = searchChipSectionOf(stop) != null;
      if (!down || !fromChip && !fromBar) return KeyEventResult.ignored;
      if (!fromChip && retries) return _enterGroup(searchChipsGroup);
      if (checkStops.isNotEmpty) return _enterGroup(searchChecksHeadGroup);
    }
    final target = _withHits(state, ids, -1, down: true);
    return target == null
        ? KeyEventResult.ignored
        : _into(target, ids[target], down: true);
  }

  /// [SearchSectionEntry.enterFirstBand]'s entry: Down from the bar's, as
  /// [_enter] makes it, with no key (plan 3T, Rulings 3T-8 and 3T-28). The
  /// chips, on their remembered stop, else the check section, on its first
  /// line, else the first section with hits, on its remembered card. Where
  /// [_into] leaves Down to the engine, for that section built in view, it
  /// asks the engine to enter the section's group itself. True once it has
  /// asked for an entry, whatever the engine says: a remembered card its
  /// rail brings back is focused a frame later, and the engine's answer is
  /// false meanwhile. False with nothing to enter.
  @override
  bool enterFirstBand() {
    final layout = _built;
    if (!mounted || layout == null || widget.routeKey() == null) return false;
    // Read, not watched: the state as it stands at the press.
    final state = ref.read(searchScreenControllerProvider);
    final engine = FocusEngine.of(context);
    if (_retries(state)) {
      engine.requestEntry(searchChipsGroup);
      return true;
    }
    if (searchCheckStops(state).isNotEmpty) {
      engine.requestEntry(searchChecksHeadGroup);
      return true;
    }
    final ids = layout.ids;
    final target = _withHits(state, ids, -1, down: true);
    if (target == null) return false;
    if (_into(target, ids[target], down: true) == KeyEventResult.ignored) {
      engine.requestEntry(searchSectionGroup(ids[target]));
    }
    return true;
  }

  /// Whether a chip of [state]'s offers Retry, so is a stop.
  static bool _retries(SearchViewState state) =>
      state.sections.any((section) => _chipRetries(state, section));

  /// Whether the chip of [section], one of [state]'s, offers Retry: it failed
  /// or was cut short, its provider is not away, and it waits on no site's
  /// check ([searchChipRetries]).
  static bool _chipRetries(SearchViewState state, SearchSection section) =>
      searchChipRetries(
        section,
        away: state.away.contains(section.provider.id),
        atCheck: state.atCheck.contains(section.provider.id),
      );

  /// The index in [ids] of the first section with hits past the one at
  /// [from], down or up, as [state] stands: past those that search, which
  /// have no stop (Ruling 3G-83). Null when that way has none.
  static int? _withHits(
    SearchViewState state,
    List<String> ids,
    int from, {
    required bool down,
  }) {
    final step = down ? 1 : -1;
    for (
      var index = from + step;
      index >= 0 && index < ids.length;
      index += step
    ) {
      final section = state.sectionOf(ids[index]);
      if (section != null && _hasHits(section)) return index;
    }
    return null;
  }

  /// A press [down] or up into the section [id], at [index] in the list:
  /// ignored where the engine finds it by its boxes, and enters it as it
  /// glides to it; else the list jumps to where the engine's reveal would put
  /// it, its slot's top on the view's top, within the list's extents, or the
  /// list's start for the first section while its slot lies whole in the
  /// view there (Rulings 3G-106 and 3T-13(e), [_revealedAt]), and asks the
  /// engine to enter it once a frame has built it, and the press is handled
  /// (Rulings 3G-20 and 3G-107).
  ///
  /// Down, the engine finds a section the list has built where its top lies at
  /// or below the view's top, as it takes only a box whose top lies below that
  /// of the stop it leaves: from a section, the next with hits starts below the
  /// view's top, and nothing but sections lies below; from the bar, whose stops
  /// lie above the view, the engine can miss a section that starts above the
  /// view, so such a section jumps as one not built does, on every TV (Rulings
  /// 3G-108 and 3G-112). Up, it finds one only while some of it lies in the
  /// view: past the view, the bar above the list lies nearer than a section the
  /// cache holds above it, and the engine would go there (Ruling 3G-83).
  KeyEventResult _into(int index, String id, {required bool down}) {
    final list = _list.currentContext?.findRenderObject();
    final layout = _built;
    if (list is! RenderSliverFixedExtentList ||
        layout == null ||
        !_scroll.hasClients) {
      return KeyEventResult.ignored;
    }
    final position = _scroll.position;
    if (!position.hasPixels ||
        !position.hasContentDimensions ||
        !position.hasViewportDimension) {
      return KeyEventResult.ignored;
    }
    final extent = list.itemExtent;
    final top = list.constraints.precedingScrollExtent + index * extent;
    final pixels = position.pixels;
    if (down) {
      final first = list.firstChild;
      final last = list.lastChild;
      if (first != null &&
          last != null &&
          list.indexOf(first) <= index &&
          index <= list.indexOf(last) &&
          top >= pixels - precisionErrorTolerance) {
        return KeyEventResult.ignored;
      }
    } else if (top < pixels + position.viewportDimension &&
        top + layout.height > pixels) {
      return KeyEventResult.ignored;
    }
    // The engine puts a card's band, its section's slot, the gap after it
    // included, on U3's keyline (Ruling 3T-13(e)).
    position.jumpTo(
      _revealedAt(
        top: top,
        extent: extent,
        viewport: position.viewportDimension,
        first: index == 0,
        min: position.minScrollExtent,
        max: position.maxScrollExtent,
      ),
    );
    FocusEngine.of(context).requestEntry(searchSectionGroup(id));
    return KeyEventResult.handled;
  }

  /// Enters the group [groupId], above the sections, as a press that goes
  /// into it does, on its remembered stop, else its first, revealed with a
  /// jump (Ruling 3G-68(4)); the press is handled.
  KeyEventResult _enterGroup(String groupId) {
    FocusEngine.of(context).requestEntry(groupId);
    return KeyEventResult.handled;
  }

  /// The check section as last built, and the width it was built for.
  ({double width, Widget view})? _checks;

  /// The check section, [width] wide: one widget while its width is the same,
  /// so a build of the list builds it not again, as it watches what it shows.
  /// It tells the list when it went under focus ([_checksStopGone]).
  Widget _checksOf(double width) {
    final checks = _checks;
    if (checks != null && checks.width == width) return checks.view;
    final view = SearchChecksView(width: width, onStopsGone: _checksStopGone);
    _checks = (width: width, view: view);
    return view;
  }

  /// The check section's height as last counted, and what it hung on: counted
  /// anew only as one of them changes, or the page's text or window does
  /// ([didChangeDependencies]), and not at each answer.
  ({SearchChecksSize size, double width, double extent})? _checksExtent;

  double _checksExtentOf(SearchChecksSize size, double width) {
    final counted = _checksExtent;
    if (counted != null && counted.size == size && counted.width == width) {
      return counted.extent;
    }
    final extent = SearchChecksView.extentOf(context, size, width: width);
    _checksExtent = (size: size, width: width, extent: extent);
    return extent;
  }

  /// Where the status and the chips lie, as last counted, and what it hung on:
  /// counted anew only as one of them changes, or the page's words, text or
  /// window do ([didChangeDependencies]), as it measures the status.
  ({int providers, double width, SearchHeadLayout layout})? _headLayout;

  SearchHeadLayout _headLayoutOf(int providers, double width) {
    final counted = _headLayout;
    if (counted != null &&
        counted.providers == providers &&
        counted.width == width) {
      return counted.layout;
    }
    final layout = SearchHeadLayout.of(
      context,
      providers: providers,
      width: width,
    );
    _headLayout = (providers: providers, width: width, layout: layout);
    return layout;
  }

  /// The chips band as last built, and what it was built for.
  ({List<String> chips, double start, Widget band})? _band;

  /// The band of [chips], the first [start] from its start: the one last built
  /// while both are the same (`listEquals`), else a new one (Ruling 3G-121).
  /// Kept, it is built not again with the list, so a build for a section that
  /// collapses builds no chip again: each chip watches its own section.
  Widget _bandOf(List<String> chips, double start) {
    final band = _band;
    if (band != null && band.start == start && listEquals(band.chips, chips)) {
      return band.band;
    }
    final made = SearchChipsBand(
      ids: chips,
      start: start,
      onRetry: _retry,
      onGo: context.nf.device == DeviceClass.tv ? null : _goTo,
      onStopGone: _chipStopGone,
    );
    _band = (chips: chips, start: start, band: made);
    return made;
  }

  @override
  Widget build(BuildContext context) {
    final ids = ref.watch(searchScreenControllerProvider.select(_Ids.new));
    final checks = ref.watch(
      searchScreenControllerProvider.select(SearchChecksSize.new),
    );
    final stated = ref.watch(
      searchScreenControllerProvider.select(searchStateShows),
    );
    final buttons = ref.watch(
      searchScreenControllerProvider.select(searchStateStopsOf),
    );
    final tvLow = ref.watch(deviceFactsProvider.select(_tvLowOf));
    _heard ??= ref.read(searchScreenControllerProvider).summary;
    // Weakly: the watches alone keep the controller watched, so a page over
    // Search pauses it.
    ref.listen(
      searchScreenControllerProvider.select((state) => state.summary),
      (_, _) => _tellEnd(),
      weak: true,
    );
    final spacing = context.nf.spacing;
    // Every standing section's one extent, searching or answered (Ruling
    // 3G-16): a poster rail's, with two caption lines and a heading that opens it,
    // and the room above it that is its own. The rest of the row gap lies
    // under it.
    final own = searchSectionGapOf(context);
    final height = NfRail.heightOf(
      context,
      art: NfRailArt.poster,
      captionLines: 2,
      end: NfRailEndKind.page,
      gap: own,
    );
    final width = widget.width - widget.padding.start - widget.padding.end;
    // With no section in scope there are no chips and no status (Ruling
    // 3G-87): the state draws at their place.
    final head = ids.chips.isEmpty
        ? null
        : _headLayoutOf(ids.chips.length, width);
    final layout = _Layout(
      ids: ids.shown,
      answered: ids.answered,
      // Every extent above the sections: the status and the chips while a
      // section is in scope, and the check section, counted in the build that
      // draws them, so what comes, goes or opens above the view moves nothing
      // in view.
      leading:
          widget.padding.top +
          (head?.extent ?? 0) +
          _checksExtentOf(checks, width),
      height: height,
      extent: height + spacing.rowGap - own,
    );
    // Against the layout on screen: a list covered by a page is not built
    // while its changes come (Riverpod pauses it), and is built once for all
    // of them when it shows again. The first build starts the list at its
    // kept place, moved by its anchor (Ruling 3G-122).
    final built = _built;
    if (built == null) {
      _resume(layout);
    } else if (built != layout) {
      _relayout(built, layout);
    }
    _built = layout;
    _followGone(buttons);
    final sides = EdgeInsetsDirectional.only(
      start: widget.padding.start,
      end: widget.padding.end,
    );

    return PageStorage(
      bucket: _storage,
      // On a TV a press of Up or Down from a stop in the list is its entry
      // rule's first ([_enter]); every other press is the engine's.
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: context.nf.device == DeviceClass.tv ? _intoSection : null,
        child: ToldWhenShown(
          controller: _scroll,
          onShown: _tellEnd,
          child: CustomScrollView(
            key: const ValueKey<String>('search-sections'),
            controller: _scroll,
            // Lever 1 on TV-low: nothing built past the view (Ruling 3G-20).
            scrollCacheExtent: tvLow
                ? const ScrollCacheExtent.pixels(0)
                : ScrollCacheExtent.pixels(layout.extent * _cachedSections),
            slivers: [
              OffsetCorrectionSliver(serial: _corrections, amount: _correction),
              SliverPadding(
                padding: sides.copyWith(top: widget.padding.top),
                sliver: SliverToBoxAdapter(
                  child: head == null
                      ? null
                      : SearchHead(
                          layout: head,
                          chips: _bandOf(ids.chips, head.chipsStart),
                        ),
                ),
              ),
              SliverPadding(
                padding: sides,
                sliver: SliverToBoxAdapter(child: _checksOf(width)),
              ),
              if (stated) _state(layout) else _sections(layout, tvLow: tvLow),
            ],
          ),
        ),
      ),
    );
  }

  /// The state that shows while no section stands (Ruling 3G-65(5)), in the
  /// room the status, the chips and the check section leave in the view, in
  /// the sections' place: none stands, so no slot is kept. With no section in
  /// scope it draws at the chips' place (Ruling 3G-87). [layout] says what
  /// the list counts above it.
  Widget _state(_Layout layout) {
    _slots.clear();
    return FillRemainingSliver(
      leading: layout.leading,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: widget.padding.start + context.nf.spacing.gutter,
          end: widget.padding.end + context.nf.spacing.gutter,
          bottom: widget.padding.bottom,
        ),
        child: Center(child: SearchStateView(onSubmit: widget.onSubmit)),
      ),
    );
  }

  /// The policy the band of the section at [index] of [layout] declares on a
  /// TV (plan 3T, Ruling 3T-13(e)), as the list's sliver builds the section,
  /// once the view's length is known: the list's start for the first section
  /// while its slot lies whole in the view from there, so the column stays
  /// at its top while focus is in the band or that section; else U3's
  /// keyline, the results column's top, the view's own top. The reveal pins
  /// the section's top there, within the list's extents, and so does
  /// [_revealedAt], for the jump and the return, by the same rule
  /// ([_keepsStart]). The section kept steady lies whole in view where it is,
  /// and leaves the list there ([_steady]).
  RevealPolicy _bandRevealOf(int index, _Layout layout) {
    if (layout.ids[index] == _steady) {
      return const RevealPolicy.centreIfClipped();
    }
    final position = _scroll.hasClients ? _scroll.position : null;
    final keepsStart =
        position != null &&
        position.hasViewportDimension &&
        _keepsStart(
          first: index == 0,
          top: layout.topOf(index),
          extent: layout.extent,
          viewport: position.viewportDimension,
        );
    return keepsStart
        ? const RevealPolicy.pageStart()
        : const RevealPolicy.browseKeyline(0);
  }

  /// The standing sections, [layout]'s: a fixed-extent list, each section
  /// built as it comes into view, one [_SectionSlot] each, which watches its
  /// own section, over the room the focused one needs ([_room]). The list's
  /// one sliver of sections: on TV-low, for [tvLow], a [LazyFixedExtentList],
  /// which builds nothing while it lies wholly past the view (lever 1);
  /// Flutter's on every other device.
  Widget _sections(_Layout layout, {required bool tvLow}) {
    final ids = layout.ids;
    final height = layout.height;
    final gap = layout.extent - height;
    final tv = context.nf.device == DeviceClass.tv;
    final indexOf = {for (final (index, id) in ids.indexed) id: index};
    _slots.removeWhere(
      (id, slot) => !indexOf.containsKey(id) || slot.height != height,
    );
    // A slot is kept while its band's policy is the same: only a section
    // that becomes the first, or stops being it, or whose slot comes to lie
    // whole in the view from the list's start or stops, is built again.
    _SectionSlot slotOf(String id, RevealPolicy? band) {
      final kept = _slots[id];
      if (kept != null && kept.band == band) return kept;
      return _slots[id] = _SectionSlot(
        id: id,
        height: height,
        band: band,
        onOpen: _open,
        stopGone: _sectionStopGone,
      );
    }

    final delegate = SliverChildBuilderDelegate(
      (context, index) {
        final id = ids[index];
        return Padding(
          key: ValueKey<String>(id),
          padding: EdgeInsetsDirectional.only(bottom: gap),
          // On a TV each section is a band of the results column's, revealed
          // on U3's keyline (Ruling 3T-13(e)).
          child: slotOf(id, tv ? _bandRevealOf(index, layout) : null),
        );
      },
      childCount: ids.length,
      addAutomaticKeepAlives: false,
      // A section that moves keeps its element: its focus, its stops and its
      // rail's offset.
      findChildIndexCallback: (key) =>
          key is ValueKey<String> ? indexOf[key.value] : null,
    );
    return SliverPadding(
      padding: EdgeInsetsDirectional.only(
        start: widget.padding.start,
        end: widget.padding.end,
        bottom: widget.padding.bottom + _room,
      ),
      sliver: tvLow
          ? LazyFixedExtentList(
              key: _list,
              delegate: delegate,
              itemExtent: layout.extent,
            )
          : SliverFixedExtentList(
              key: _list,
              delegate: delegate,
              itemExtent: layout.extent,
            ),
    );
  }
}

/// The ids of a query's sections in scope, the chips, and of those that
/// stand, the list, in their order, and how many of these have landed, which
/// come first: a value equal by all three, so the list is built again only when
/// they change.
@immutable
final class _Ids {
  _Ids(SearchViewState state)
    : chips = [for (final section in state.sections) section.provider.id],
      shown = [for (final section in state.shown) section.provider.id],
      answered = state.shown.where((section) => section.landed != null).length;

  final List<String> chips;
  final List<String> shown;
  final int answered;

  @override
  bool operator ==(Object other) =>
      other is _Ids &&
      listEquals(other.chips, chips) &&
      listEquals(other.shown, shown) &&
      other.answered == answered;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(chips), Object.hashAll(shown), answered);
}

/// Where the list's sections lie as a build laid them out: their [ids] top to
/// bottom, the first [answered] of them landed, the extent above the first
/// ([leading]: the padding, the status and the chips while a section is in
/// scope, and the check section), and
/// each one's [extent], its own [height] with the gap after it.
@immutable
final class _Layout {
  const _Layout({
    required this.ids,
    required this.answered,
    required this.leading,
    required this.height,
    required this.extent,
  });

  final List<String> ids;
  final int answered;
  final double leading;
  final double height;
  final double extent;

  /// The offset in the list of the top of the section at [index].
  double topOf(int index) => leading + index * extent;

  @override
  bool operator ==(Object other) =>
      other is _Layout &&
      listEquals(other.ids, ids) &&
      other.answered == answered &&
      other.leading == leading &&
      other.height == height &&
      other.extent == extent;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(ids), answered, leading, height, extent);
}

/// A way to the section [section] that a press on its chip set out on, and what
/// follows it ([_SearchResultsViewState._goTo]).
class _Way {
  _Way(this.section, {required this.keys});

  /// The id of the section's provider.
  final String section;

  /// How many keys had gone down when a key's press set out on it, after which
  /// focus follows unless one more has; null after a finger's or a pointer's,
  /// which moves no focus.
  final int? keys;

  /// The offset it goes to, as the sections last lay.
  double? to;
}

/// One section of the list: it watches its own section by its id (`select`),
/// so it is built again only when it changes.
///
/// When the section runs again under focus, its skeleton showing, the card
/// that held focus goes with its cards: it has the list move focus on as
/// Rulings 3G-63 and 3G-64 say ([stopGone]), since a searching section has no
/// stop.
class _SectionSlot extends ConsumerStatefulWidget {
  const _SectionSlot({
    required this.id,
    required this.height,
    required this.band,
    required this.onOpen,
    required this.stopGone,
  });

  final String id;
  final double height;

  /// On a TV, the policy the section's band is revealed by in the results
  /// column (Ruling 3T-13(e)); null off a TV, where the section is no band.
  final RevealPolicy? band;

  final void Function(TitleSeed seed) onOpen;

  /// Moves focus on from the section of the id it is given, which runs again
  /// under focus, once the kit's recovery has acted.
  final void Function(String sectionId) stopGone;

  @override
  ConsumerState<_SectionSlot> createState() => _SectionSlotState();
}

class _SectionSlotState extends ConsumerState<_SectionSlot> {
  /// Whether the section searched as it was last built, or null before it
  /// was.
  bool? _searched;

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final section = ref.watch(
      searchScreenControllerProvider.select((state) => state.sectionOf(id)),
    );
    if (section == null) {
      _searched = null;
      return const SizedBox.shrink();
    }
    final searching = section.status == SearchSectionStatus.searching;
    final searched = _searched;
    _searched = searching;
    // The card that holds focus goes as the section, built again, runs
    // again; a section that has collapsed is the list's to follow.
    if (searched == false && searching && _holdsFocus(id) && _stands(id)) {
      widget.stopGone(id);
    }
    final view = SearchSectionView(
      section: section,
      height: widget.height,
      onOpen: widget.onOpen,
    );
    final band = widget.band;
    if (band == null) return view;
    // On a TV the section is a band of the results column's (plan 3T, Ruling
    // 3T-13(e)), as Home builds its rows: its one child is the rail's group,
    // so its first child hands the entry to the rail's own, its remembered
    // card, and its reveal pins the section's top on U3's keyline, or keeps
    // the list at its start for the first section ([_bandRevealOf]). The
    // rail's group is still the one 3G's entry rule enters
    // ([searchSectionGroup]).
    return FocusGroup(
      id: '${searchSectionGroup(id)}.band',
      kind: FocusGroupKind.band,
      entry: FocusEntry.first,
      bandReveal: band,
      child: view,
    );
  }

  /// Whether focus is on one of the section [id]'s stops
  /// ([_sectionHoldingFocus]): read by the stop's id, never by an ancestor, as
  /// another section built first in this frame may have let the focused stop
  /// go.
  static bool _holdsFocus(String id) => _sectionHoldingFocus() == id;

  /// Whether the section [id] still stands.
  bool _stands(String id) => ref
      .read(searchScreenControllerProvider)
      .shown
      .any((section) => section.provider.id == id);
}

/// The provider's id of the section one of whose stops holds focus, its
/// cards and its View all, read by the stop's id, `search-<id>.<part>`
/// ([searchStopParts], Ruling 3G-64(5)). Null while focus is on no stop of
/// that shape.
///
/// It looks up no ancestor of the focused stop, which may have left the tree
/// first: in a frame where another section let it go, and as the list leaves
/// the tree, where a stop outside it, as the bar's, can leave before it.
String? _sectionHoldingFocus() {
  final stop = stopIdOf(FocusManager.instance.primaryFocus);
  return stop == null ? null : searchStopParts(stop)?.section;
}

/// Where a TV's focus engine leaves the list as it reveals a stop of a
/// section, by the policy the section's band declares (plan 3T, Ruling
/// 3T-13(e); [_bandRevealOf]), the band being the section's slot, the gap
/// after it included: the slot [extent] long from [top] has its top on the
/// view's top, U3's keyline, the results column's top
/// (`RevealPolicy.browseKeyline(0)`); the [first] section's, while its slot
/// lies whole in a view [viewport] long from the list's start, keeps the list
/// at its start (`RevealPolicy.pageStart()`). Either within the list's
/// extents, [min] to [max]. Where the list stands makes no difference.
///
/// The list's one statement of that rule, for a slot whose top and length it
/// knows without a layout, where the kit's reveal reads them from boxes laid
/// out: the jump that brings a section the engine would miss into view
/// ([_SearchResultsViewState._into], Ruling 3G-106), and the return that
/// starts the list where the tab's entry will leave it
/// ([_SearchResultsViewState._resumedAt], Ruling 3G-130).
double _revealedAt({
  required double top,
  required double extent,
  required double viewport,
  required bool first,
  required double min,
  required double max,
}) => clampDouble(
  _keepsStart(first: first, top: top, extent: extent, viewport: viewport)
      ? 0
      : top,
  min,
  max,
);

/// Whether a TV's reveal of a section, whose slot lies [extent] long from
/// [top] in the list, keeps the list at its start (Ruling 3T-13(e)): the
/// [first] section's does while its slot lies whole in a view [viewport]
/// long from the list's start, which check rows tall enough above it
/// prevent; every other section's is pinned on the keyline.
bool _keepsStart({
  required bool first,
  required double top,
  required double extent,
  required double viewport,
}) => first && top + extent <= viewport + _revealTolerance;

/// Offsets that differ by less than this are one, as the kit's reveal takes
/// them (1D Ruling 17).
const double _revealTolerance = 1e-6;

/// What [_SearchResultsViewState._focused] gives: the section that holds
/// focus, by its provider's id, and the stop that has focus.
typedef _Focused = ({String section, String stop});

/// Where the list moves focus: a [stop], and the standing [section] it is in,
/// which the list brings into view when the stop is not built, or null for a
/// stop outside the sections.
typedef _Target = ({String stop, String? section});
