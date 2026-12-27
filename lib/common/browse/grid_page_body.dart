import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable, immutable;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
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
        FormFactor,
        InitialFocus,
        NfAction,
        NfArtwork,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfChip,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfMotion,
        NfPosterCard,
        NfPosterGrid,
        NfSpinner,
        NfWideCard,
        afterFrameFocus,
        kNoListCount;
import 'package:sky_core/sky_core.dart'
    show ForYouGrid, GridTarget, ProviderSectionGrid, SettingsPage, TmdbTitle;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/grid_skeleton.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/browse/kept_place.dart';
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/provider_section_seeds.dart'
    show providerSectionShapeProvider;
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/for_you/not_interested.dart';
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/common/widgets/kept_offset_scroll.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Where the grid keeps its own offset in its page's storage, with its target
/// and the filter it was under (Ruling 3B-66).
const String _offsetStorage = 'grid-page.offset';

/// An offset as a grid keeps it: a page that shows one target after another,
/// as Explore's search does, starts each at its top.
typedef _KeptOffset = ({GridTarget target, double offset, String? filter});

/// The most filters whose chips are built at once. An add-on's catalog may
/// list hundreds of genres, and a longer row builds the chips in view.
const int _mostBuilt = 12;

/// The gap between one row of the grid and the next: 16 dp, a TV's too (the
/// board's 32 px). The skeleton's rows keep it, and the footer sits that far
/// under the grid.
const double _rowGap = 16;

/// Builds the wide first card of a grid ([GridPageBody.lead]): [item]'s, [width]
/// wide with art [height] high. A tap calls [onOpen], its options [onOptions], and
/// its stop is [stopId], the first of the grid's order.
typedef GridLead = Widget Function({
  required BrowseItem item,
  required double width,
  required double height,
  required VoidCallback onOpen,
  required void Function(Offset? at) onOptions,
  required String stopId,
});

/// The ids of a grid's focus groups and stops, which its page names (plan 3S,
/// Task 3S-11). Each is written whole, in the app's kebab-case, so a page's
/// ids are all to be read in one place.
@immutable
final class GridPageIds {
  const GridPageIds({
    required this.cards,
    required this.filters,
    required this.retry,
    required this.verify,
    required this.moreRetry,
    required this.moreVerify,
    required this.addons,
  });

  /// The cards' group, and the start of their stops (`<cards>.<index>`). The
  /// scroll view is keyed by it too, which scopes the filter row's own offset
  /// in the page's storage.
  final String cards;

  /// The filter row's group, and the start of its chips' stops
  /// (`<filters>.<k>`, All is 0). The row's own offset is stored under it.
  final String filters;

  /// The stop of Retry after a failed page 0.
  final String retry;

  /// The stop of Verify beside it, for a page 0 that waits for a site's check.
  final String verify;

  /// The stop of Retry after a failed later page, at the grid's end.
  final String moreRetry;

  /// The stop of Verify beside it, for a page that waits for a site's check.
  final String moreVerify;

  /// The stop of the button to the add-ons, for a grid whose add-on is off or
  /// gone, or that has no add-on to ask.
  final String addons;

  /// The stop of the card at [index].
  String cardAt(int index) => '$cards.$index';

  /// The index of the card whose stop is [stopId], or null for a stop that is
  /// no card of the grid.
  int? cardIndexOf(String? stopId) {
    final prefix = '$cards.';
    if (stopId == null || !stopId.startsWith(prefix)) return null;
    return int.tryParse(stopId.substring(prefix.length));
  }
}

/// A page's grid (plan 3B, Rulings 3B-11 to 3B-14): [target]'s whole list, as
/// poster cards, a page at a time, from the grid's source
/// (`gridSourceProvider`) through its `GridPageController`. Two pages show
/// one: the page of a View all, a catalog and a search's section, `GridPage`,
/// and Explore's search (plan 3S, Task 3S-11).
///
/// ## Layout
///
/// One scroll view, as wide as the box its page gives it, the columns shared
/// out in that width. The page draws what lies behind it and keeps it clear of
/// the system's bars at the top and the sides; its content ends above the
/// bottom bar. Its offset is its own to keep (A tab return, below). From the
/// top:
///
/// 1. **The header,** [header], the page's own sliver, which scrolls with the
///    grid; or nothing, for a page whose header stands above it.
/// 2. **The filter row,** when the source has filters: All, then each filter,
///    as chips on one line from the gutter, scrolling sideways when they don't
///    fit. The chip of the filter in force is selected, and a tap or OK on
///    another reloads page 0 under it. A row of more than 12 filters builds
///    its chips as they come into view (plan 3S, Task 3S-9).
/// 3. **The content,** `NfSpacing.headerToCards` under the header or the
///    filter row, and nothing else between (Ruling 3C-51): two rows of static
///    skeleton cells while page 0 loads; the grid (`NfPosterGrid`) once it
///    has; or what is to say instead, centred in the room left:
///    - nothing to show, for an empty list;
///    - "Couldn't load this list", the reason's one line, or "You're offline"
///      where the device has no connection, and Retry, for a
///      failed page 0, and for a failed page 1 after a page 0 with no items;
///      with Verify beside Retry where it waits for a site's check that a
///      person can pass (plan 3S, Task 3S-16);
///    - "This list isn't available", with no action, for a grid with no
///      source: Back leaves;
///    - "This add-on is off or no longer installed", with the button to the
///      add-ons' settings, for a catalog whose add-on is
///      ([AddonGoneGridSource]), and "No add-ons yet" with the same button for
///      a search of them all with none switched on ([EveryAddonGridSource]).
/// 4. **The footer,** under a loaded grid: a spinner while the next page
///    loads, or "Couldn't load more" and Retry when it failed, with Verify as
///    for page 0. Nothing else.
///
/// Every extent is known before the data: the header, the filter row and the
/// grid's rows are laid out from what the source says synchronously, so a
/// page that lands adds rows below and moves nothing above.
///
/// Each card is an `NfPosterCard` at the grid's cell width: its poster
/// through `NfArtwork`, fetched with the item's headers and showing its title
/// while it has none, its title, and at two caption lines its years, else its
/// year. A tap opens its title through the app's navigator.
///
/// A list whose first title is landscape ([BrowseItem.landscape]), as an
/// add-on's catalog may be, is a grid of `NfWideCard`s, each with its wide
/// picture (plan 3S, decision 22). That is the add-on's word, known before any
/// picture, so nothing changes shape once it shows. The skeleton has the cells
/// of the list the page showed last, and a poster's before the first; a
/// provider section's has its row's on Home (`providerSectionShapeProvider`;
/// plan 3I, decision 24).
///
/// ## The pager
///
/// Whenever less than one view of the grid lies below what is shown, the next
/// page is asked for, and the controller asks only when it may: one page at a
/// time, never after a failure or the last. The page looks after each scroll,
/// each change of the scroll view's size, and once each page has landed and
/// been laid out, since a page that leaves the content inside the view changes
/// no scroll metrics. So pages load until the view is full, an empty first
/// page with more to come included, and then as the person nears the end, a
/// D-pad's reveal included. A page covered by another, as a title opened
/// over it, is not laid out, and asks for nothing until it is shown again,
/// when it looks once more.
///
/// ## Motion
///
/// Page 0's content fades in once on the page's visit, over
/// `NfMotion.sectionFade` (150 ms) on the standard curve: the grid, or what
/// the page says instead of it. The skeleton before it shows at once, as do a
/// later page, a page 0 after a retry or a filter change, and a list that
/// comes back from the kept lists on a tab return (A tab return). The fade's
/// controller is made when page 0 first lands and let go when it ends, and
/// under Reduce Motion none is made, so nothing runs at rest. Each poster
/// still fades in over 120 ms on its first decode.
///
/// ## Focus
///
/// The bands are the filter row, then the grid, below the header's own. The
/// page names the grid's groups and stops ([ids]): the cards, the chips, Retry,
/// the footer's Retry and the button to the add-ons.
/// - **On a TV** first focus lands on card 1 (`InitialFocus`), and on a
///   return to the page, on the card focused last; a failed page 0 starts on
///   Retry, and a catalog whose add-on is off or gone on its button, also as
///   the add-on goes while the page shows.
///   A tab return whose stop focused last is gone, the footer's Retry,
///   lands on the card now at its place, the last card (A tab return, below;
///   Ruling 3E-33(a)). A first page 0 that lands empty or unavailable under a
///   filter row, or with no items but more and then an empty page after it,
///   puts focus on the chip in force, as page 0's Retry does, unless a key
///   has gone down since the page was pushed, the viewer doesn't see it, or
///   focus already sits on a stop, as a chip brought back on a tab return
///   (Rulings 3B-66, M3, and 3B-71, R1 and R3). Up from the grid's first row
///   enters the filter row, and Down from its last row reaches the footer's
///   Retry while it shows (Ruling 3B-44).
/// - **On a TV beside something else that has first focus,** as a search's
///   letter grid, nothing that lands takes focus ([takesFirstFocus]).
/// - **Off a TV** Tab goes from the header to the chips, then the grid, then
///   the footer's Retry.
/// - **Verify** is the stop after its Retry, which keeps first focus. It keeps
///   focus while the check is open, and when it is closed or fails.
///
/// A Retry pressed with focus moves focus on as follows, and a tap on one
/// moves none (Ruling 3B-44):
/// - **The footer's Retry** gives focus back to the card it was reached from
///   as it is pressed, before the frame that takes it away.
/// - **Page 0's Retry** leaves focus to what lands: card 1 as page 0 lands
///   with its cards, the new Retry if it fails again, and the chip in force if
///   it lands empty or unavailable, else no stop. A key pressed before it
///   lands ends the wait, the viewer having acted, and so does a filter
///   change, a tap's too. Once it has landed nothing later moves focus, and a
///   page the viewer doesn't see, under one pushed over it or over the whole
///   shell, takes none (Ruling 3B-50).
/// - **A check that clears** asks again by itself, and focus on Verify or Retry
///   moves on in the same two ways ([_GridPageBodyState._leaveButtons]).
///
/// A new page 0 starts the grid's focus memory afresh (Ruling 3B-39): a
/// filter change's, a retry's or a new source's is another list, whose cards
/// keep their ids by index, so the grid is entered on its first card, never
/// on the place of the last list's.
///
/// ## A tab return
///
/// A tab switch unmounts the page. Its list stays in the app's kept lists,
/// by the page's route key, and its return shows it at once, with no fetch
/// and no fade (plan 3E, Rulings 3E-2 and 3E-3; the owner's decision of
/// 2026-11-25). The page keeps its own offset in its page storage, with the
/// filter it was under, as it leaves the tree, and its scroll view is made
/// once, at its first build, at that offset when the list comes back under
/// that filter (I5): the first frame lays the list out where it was left.
/// So on a TV the card focused last is mounted when the shell's entry and
/// `InitialFocus` look, after that frame, and focus comes back to it. A list
/// that comes back under another filter than its offset's starts at the top.
/// An offset kept past the list's end, as a footer the kept list doesn't
/// draw leaves one (a next page's spinner, or "Couldn't load more"), starts
/// at the end instead, quietly at that first layout: nothing springs back,
/// and the pager asks that page again once the frame is done (Ruling 3E-32).
/// A stop focused last that the return can't bring back, the footer's Retry,
/// gives way to the card now at its place, the owner's fallback: the end's,
/// the last card, which `InitialFocus` names, and the shell's entry finds by
/// that name (Ruling 3E-33(a)). So a TV's focus never lands on nothing.
///
/// A list not kept, or dropped at a critical memory warning, loads page 0
/// again, under the source's own filter (Ruling 3B-10). Until it lands the
/// skeleton shows at the top. Once page 0 has laid out on that visit the
/// page jumps back to its offset, up to page 0's extent (Ruling 3B-66); past
/// page 0, or kept under another filter, the grid comes back at its top. A
/// page covered by another as page 0 lands jumps once it is shown. The
/// scroll view keeps no offset of its own: restored over the skeleton, it
/// would spring back to the top before page 0 lands.
///
/// ## A list replaced in place
///
/// A list kept 30 minutes or more is fetched again behind it, and replaced
/// whole when that lands (Ruling 3E-3). With focus shown on a card, focus
/// then follows the card's title into the new list (Ruling 3E-4,
/// `keptPlaceOf`): to its new place, else to the card now at its place,
/// else to card 1, once the frame has laid the new list out, with a jump.
/// An answer from memory may land before a TV's return has put focus back on
/// its card: focus then follows that card's title in the same way (Ruling
/// 3E-32(c)). Not when a key has gone down since the page was made, as the
/// refresh began then: focus stays where the key put it. With no focus shown,
/// as after a touch, nothing moves, and the offset stays, clamped to the new
/// list's extent.
///
/// ## A card's menu
///
/// A card's options open its menu (plan 3E, Ruling 3E-11; R3-35 to R3-38):
/// a long press, a right click, Shift+F10, the Menu key, OK held on a TV,
/// and off a TV the ⋯ a pointer over the card shows, named More options.
/// It is the kit's menu (`showCardActions`): a sheet on a phone, headed by
/// the card's title; a popover on a tablet and a desktop, at the pointer, or
/// under the focused card for a key; the side panel on a TV. It offers a
/// poster's actions (`cardActionsOf`): View details, which opens the title,
/// then Add to bookmarks, or Remove from bookmarks when a bookmark was made
/// from the address the card lists its title by, read once as the menu opens
/// (`BookmarkStore.watchMadeFrom`; R3-15). Enter picks View details, the
/// first row, and Delete the remove action.
///
/// That address is the one rule's every browse surface shares
/// (`listingAddressOf`, Ruling 3E-41(a)): a provider title's own; an AniList
/// title's `anilist:<id>`, never its key, which only its checked load knows
/// (3K's M8), so its card offers View details and the bookmark (plan 3F,
/// Ruling 3F-6); else the title's key (`titleKeyOf`). A blank address is
/// none: such a card offers View details alone.
///
/// An add goes through the bookmark toggle (`bookmarkToggleProvider`), made
/// from the card's address, its load under a scope of its own, which the
/// page cancels as it goes, its adds no longer wanted (rule 11). One that
/// fails says "Couldn't add to bookmarks" in a toast: the one helper every
/// browse surface adds through (`addBookmarkWithToast`, Ruling 3E-44, M3).
/// A remove goes through the toggle too.
class GridPageBody extends ConsumerStatefulWidget {
  const GridPageBody({
    super.key,
    required this.target,
    required this.ids,
    this.header,
    this.empty,
    this.takesFirstFocus = true,
    this.scrollCacheExtent,
    this.leastCell,
    this.lead,
    this.onOpen,
  });

  /// The list the grid shows.
  final GridTarget target;

  /// The ids of the grid's focus groups and stops.
  final GridPageIds ids;

  /// The sliver above the grid and its filter row, or null for none.
  final Widget? header;

  /// What a list that ended with no items says, or null for "Nothing here".
  final NfEmptyState? empty;

  /// Whether a TV's first focus on the page is the grid's to give. False beside
  /// something else that has it, as a search's letter grid: then nothing that
  /// lands here takes focus from where it is, but what a Retry pressed here
  /// brings.
  final bool takesFirstFocus;

  /// How far past its view the grid builds, or null for the framework's own.
  final ScrollCacheExtent? scrollCacheExtent;

  /// The least width of a poster's cell off a TV, or null for the grid's own columns
  /// (`NfPosterGrid.leastCell`).
  final double? leastCell;

  /// Builds the first card over three columns, for a grid of posters whose first
  /// title has a wide picture (`NfPosterGrid.lead`); null for a card like the others.
  /// It is one function for as long as the page shows one list: the grid is kept.
  final GridLead? lead;

  /// Called with the title a card opens, before its page is.
  final ValueChanged<BrowseItem>? onOpen;

  @override
  ConsumerState<GridPageBody> createState() => _GridPageBodyState();
}

class _GridPageBodyState extends ConsumerState<GridPageBody>
    with TickerProviderStateMixin {
  /// The controller of the page's scroll view, whose metrics the pager reads
  /// once a page has landed: made once, at the page's first build, at the
  /// offset a kept list comes back at ([_scrollFor]). It keeps no offset in
  /// the page storage: the page keeps its own ([_keepOffset], [_restore]).
  ScrollController? _scroll;

  /// The offset the page kept on its last visit, with the filter it was
  /// under, until it comes back: read as the page is made, and let go as the
  /// scroll view is made at it for a kept list ([_scrollFor]), else once page
  /// 0 has laid out on this visit ([_restore]).
  _KeptOffset? _kept;

  /// Whether the offset kept on the last visit is still to come back: until
  /// page 0 has laid out on this visit, while the page is shown, and never
  /// for a kept list, whose scroll view is made at it ([_scrollFor]). Until
  /// then the page keeps no offset of its own: the skeleton's is no visit's.
  bool _restoreDue = true;

  /// Whether the look after a frame that brings the offset back is due.
  bool _restoreScheduled = false;

  /// The filter in force as the page was last built, which the page keeps
  /// beside its offset as it leaves the tree.
  String? _builtFilter;

  /// The page storage the page keeps its offset in, found while it is in the
  /// tree: as it leaves, an element has no parent to look it up by.
  PageStorageBucket? _storage;

  /// The key of the route the page is on, which its focus is remembered by.
  Object? _routeKey;

  /// The route the page is on, which says whether it is current.
  ModalRoute<Object?>? _route;

  /// Whether page 0 has landed on this visit: its content fades in the first
  /// time only.
  bool _landed = false;

  /// Page 0's fade, only while it runs: made when page 0 first lands and
  /// disposed when the fade ends. Its ticker goes with it, which is why the
  /// state is no `SingleTickerProviderStateMixin`: that one keeps the ticker
  /// it made.
  AnimationController? _fade;

  /// [_fade] on the standard curve, while it runs.
  Animation<double>? _fading;

  /// Whether the pager's look after a frame is already due.
  bool _pagerDue = false;

  /// Whether page 0's Retry was pressed with focus, and page 0 has not landed
  /// since: focus follows what lands (Ruling 3B-44, [_entryLanded]).
  bool _entryWaits = false;

  /// The engine's count of keys gone down as page 0's Retry was pressed: a key
  /// since then ends the wait, the viewer having acted.
  int _entryKeys = 0;

  /// The engine's count of keys gone down as the page was made, as it was
  /// pushed or its tab came back: a key since then is the viewer's. A first
  /// page 0 that lands empty or unavailable then moves no focus
  /// ([_firstLanded]), nor does a list replaced in place ([_followPlace]): a
  /// stale list's background refresh starts as the page is made, its
  /// controller built with it.
  int _pushKeys = 0;

  /// Whether what the visit's first page 0 led to is still to come, for
  /// [_firstLanded]: until the first state that is neither loading nor a
  /// loaded grid with no card yet (Ruling 3B-71, R3).
  bool _firstDue = true;

  /// Whether the page was last built on a TV.
  bool _tv = false;

  /// Whether the list the page showed last has landscape cards, which the
  /// next one's skeleton then has too: a catalog's genres are of one shape.
  bool _landscape = false;

  /// The stop the page's `InitialFocus` names: card 1, or on a return whose
  /// remembered stop is gone, the card now at that stop's place, read once,
  /// at the first build ([_entryOf]; plan 3E, Ruling 3E-33(a)). Card 1 again
  /// once another list replaces the grid's ([_forgetGrid]).
  late String _entryStop = _ids.cardAt(0);

  /// The notifier of the page's ticker mode, off while another page covers
  /// this one, which is then not laid out.
  ValueListenable<TickerModeData>? _shown;

  /// The items the grid was last built for, with its caption lines and its
  /// list's generation, and the grid built for them: the same grid is handed
  /// back while they stay, so a change of the footer alone builds no card
  /// again.
  List<BrowseItem>? _gridItems;
  int? _gridLines;
  int? _gridGeneration;
  double? _gridCell;
  Widget? _grid;

  /// What every bookmark add of the page runs under, each with a scope of
  /// its own made from it: cancelled as the page goes, when its adds are no
  /// longer wanted (rule 11).
  final CallScope _bookmarkAdds = CallScope();

  GridPageIds get _ids => widget.ids;

  /// The page's own list (Rulings 3B-48 and 3B-67): its target's controller
  /// under the key of the route the page is on, which no other page has.
  /// Every read of the family goes through it.
  GridPageControllerProvider get _list =>
      gridPageControllerProvider(widget.target, _routeKey!);

  GridPageController get _controller => ref.read(_list.notifier);

  @override
  void initState() {
    super.initState();
    _pushKeys = FocusEngine.of(context).keyDowns;
    _storage = PageStorage.maybeOf(context);
    final kept = _storage?.readState(context, identifier: _offsetStorage);
    if (kept is _KeptOffset && kept.target == widget.target) _kept = kept;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not a dependency: found again as the page moves, which comes here.
    _storage = PageStorage.maybeOf(context);
    // Both depend on the route, as one dependency.
    _route = ModalRoute.of(context);
    _routeKey = FocusMemory.routeKeyOf(context);
    _listenToShown();
  }

  @override
  void activate() {
    super.activate();
    _listenToShown();
  }

  @override
  void didUpdateWidget(GridPageBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target == widget.target) return;
    // Another list: a visit of its own, and a memory of its own. The offset
    // kept was the last list's.
    _endFade();
    _landed = false;
    _firstDue = true;
    _kept = null;
    _landscape = false;
    _forgetGrid();
  }

  @override
  void deactivate() {
    _keepOffset();
    super.deactivate();
  }

  @override
  void dispose() {
    _bookmarkAdds.cancel();
    _shown?.removeListener(_shownChanged);
    _shown = null;
    _fade?.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  /// Takes up the notifier of the page's ticker mode, when it is not the one
  /// it listens to.
  void _listenToShown() {
    final notifier = TickerMode.getValuesNotifier(context);
    if (identical(notifier, _shown)) return;
    _shown?.removeListener(_shownChanged);
    _shown = notifier..addListener(_shownChanged);
  }

  /// The page was covered, or is shown again. Shown again, the pager looks
  /// below the grid once it has been laid out: what landed while it was
  /// covered may have changed no metrics that a notification would bring.
  void _shownChanged() {
    if (!(_shown?.value.enabled ?? false)) return;
    if (_landed) _restoreAfterFrame();
    final state = ref.read(_list);
    if (state.phase == GridPhase.loaded && state.paging == GridPaging.more) {
      _pageAfterFrame();
    }
  }

  /// The page's state changed from [previous] to [next]: each change the
  /// controller makes, two in one frame included.
  void _changed(GridPageState? previous, GridPageState next) {
    if (previous != null && previous.host != null && next.host == null) {
      _leaveButtons(previous);
    }
    if (next.phase == GridPhase.loading) {
      _forgetGrid();
      return;
    }
    if (previous != null &&
        previous.phase == GridPhase.loaded &&
        next.phase == GridPhase.loaded &&
        next.generation != previous.generation) {
      _followPlace(previous, next);
    }
    if (!_landed) {
      _landed = true;
      _fadeIn();
      _restoreAfterFrame();
    }
    if (_firstDue) _firstLanded(next);
    if (_entryWaits) _entryLanded(next);
    if (next.phase == GridPhase.loaded && next.paging == GridPaging.more) {
      _pageAfterFrame();
    }
  }

  /// The grid's list was replaced in place, [previous]'s by [next]'s, as a
  /// stale list's background refresh lands: its generation moved on a loaded
  /// grid (plan 3E, Ruling 3E-4). With focus shown on a card, focus follows
  /// the card's title into the new list ([keptPlaceOf]): to its new place,
  /// else to the card now at its place, where it stays, else to card 1. It
  /// moves once the frame has laid the new list out, with a jump, and a card
  /// the grid has not built where the page is comes in as an entry brings a
  /// remembered card back (Ruling 3B-31).
  ///
  /// The card is the route's stop focused last. On a TV focus may be still on
  /// its way to it: a return puts focus back once the page's first frame is
  /// done, and a refresh answered from memory can land before that (Ruling
  /// 3E-32(c)). Where the return left focus outside the page, as on the
  /// shell's rail, it stays there.
  ///
  /// Nothing moves when a key has gone down since the page was made, as the
  /// refresh began then ([_pushKeys]), nor when focus doesn't show, as after
  /// a touch, nor on a page the viewer doesn't see ([_seen]): the offset
  /// then stays where it was, clamped to the new list's extent.
  void _followPlace(GridPageState previous, GridPageState next) {
    final routeKey = _routeKey;
    final engine = FocusEngine.of(context);
    final keys = _pushKeys;
    if (next.items.isEmpty || routeKey == null || engine.keyDowns != keys) {
      return;
    }
    // Off a TV a return gives focus after a key alone (`KeyEntryFocus`).
    if (!_tv && !focusShowsIn<_GridPageBodyState>(this)) return;
    final memory = FocusMemory.of(context);
    final index = _ids.cardIndexOf(memory.lastFocused(routeKey));
    if (index == null) return;
    final place = keptPlaceOf(previous.items, next.items, index) ?? 0;
    if (place == index) return;
    afterFrameFocus(() {
      final manager = FocusManager.instance;
      if (!mounted ||
          engine.keyDowns != keys ||
          manager.highlightMode != FocusHighlightMode.traditional ||
          !_seen() ||
          (stopIdOf(manager.primaryFocus) != null &&
              !focusShowsIn<_GridPageBodyState>(this))) {
        return;
      }
      final stop = _ids.cardAt(place);
      if (engine.focusStop(routeKey, stop)) return;
      memory.remember(routeKey, _ids.cards, stop, order: place);
      engine.requestEntry(_ids.cards);
    });
  }

  /// The page that failed as [previous] says, for a site's check, is asked
  /// again: by itself, as the check has cleared, or by Retry. Both buttons go,
  /// and focus on either moves on as from a Retry pressed ([_retryFirst],
  /// [_retryMore]).
  ///
  /// Where focus is, and how many keys have gone down, is read now, and not as
  /// Verify was pressed: the person presses keys in the check's own page. That
  /// page may still lie over this one, or have gone in this frame, with focus
  /// on its way back. Then it is the button the route remembers that counts,
  /// and the footer's gives its place there to the card.
  void _leaveButtons(GridPageState previous) {
    final routeKey = _routeKey;
    final manager = FocusManager.instance;
    if (routeKey == null ||
        manager.highlightMode != FocusHighlightMode.traditional) {
      return;
    }
    final engine = FocusEngine.of(context);
    final memory = FocusMemory.of(context);
    final focused = _seen() ? stopIdOf(manager.primaryFocus) : null;
    final stop = focused ?? memory.lastFocused(routeKey);
    if (previous.phase == GridPhase.failed) {
      if (stop == _ids.retry || stop == _ids.verify) {
        _entryWaits = true;
        _entryKeys = engine.keyDowns;
      }
    } else if (stop == _ids.moreRetry || stop == _ids.moreVerify) {
      if (memory.lastStop(routeKey, _ids.cards) case final card?) {
        memory.replaceStop(routeKey, stop!, card);
      }
      engine.requestEntry(_ids.cards);
    }
  }

  /// Page 0, asked for again by its Retry pressed with focus, or by its check's
  /// clear with focus on one of its buttons ([_leaveButtons]), landed as
  /// [next]: focus follows it, unless a key has gone down since (Ruling
  /// 3B-44), or the viewer doesn't see the page (Ruling 3B-50, [_seen]). The
  /// wait ends here, so nothing that lands later moves focus, except while a
  /// loaded grid has no card yet: then it waits on for the page that brings
  /// one. Under the check's own page, a grid that lands is remembered by its
  /// first card in the button's place, for the return to find; where a chip has
  /// had focus before the button, the return puts focus on that chip instead.
  void _entryLanded(GridPageState next) {
    final engine = FocusEngine.of(context);
    final keys = _entryKeys;
    if (engine.keyDowns != keys) {
      _entryWaits = false;
      return;
    }
    if (next.phase == GridPhase.loaded && next.items.isEmpty) return;
    _entryWaits = false;
    final routeKey = _routeKey;
    if (routeKey == null) return;
    if (!_seen()) {
      if (next.phase != GridPhase.loaded) return;
      final memory = FocusMemory.of(context);
      for (final button in [_ids.retry, _ids.verify]) {
        memory.replaceStop(routeKey, button, _ids.cardAt(0), order: 0);
      }
      return;
    }
    switch (next.phase) {
      case GridPhase.loaded:
        // Card 1 once the frame has laid the grid out: a new page 0's grid
        // remembers no card (Ruling 3B-39), so it is entered on its first.
        engine.requestEntry(_ids.cards);
      case GridPhase.failed:
        // The new Retry, once the frame has built it and the empty state's own
        // first focus has had its say: a frame later.
        afterFrameFocus(
          () => afterFrameFocus(() {
            if (mounted && engine.keyDowns == keys && _seen()) {
              engine.focusStop(routeKey, _ids.retry);
            }
          }, requestFrame: true),
        );
      case GridPhase.empty || GridPhase.unavailable:
        _focusChipInForce(engine, routeKey, next.filter);
      case GridPhase.loading:
        break;
    }
  }

  /// The visit's first page 0 led to [next]. On a TV, ending empty or
  /// unavailable, it puts focus on the chip in force, as page 0's Retry does
  /// ([_entryLanded]): the grid's first card, which `InitialFocus` names,
  /// never mounts, and the filter row is a control to be on (Ruling 3B-66,
  /// M3). Not once a key has gone down since the page was made, the viewer
  /// having acted, nor while the viewer doesn't see the page ([_seen]), nor
  /// while focus already sits on a stop: the rule is for focus parked on
  /// none, and a stop `InitialFocus` brought back on a tab return, a
  /// remembered chip, is the viewer's place (Ruling 3B-71, R1).
  ///
  /// It looks once, at the first state that is neither loading nor a loaded
  /// grid with no card yet. Such a grid, a page 0 with no items but more,
  /// waits on for the page that brings a card or ends the list empty (Ruling
  /// 3B-46), as page 0's Retry waits (Ruling 3B-71, R3).
  void _firstLanded(GridPageState next) {
    if (next.phase == GridPhase.loading ||
        (next.phase == GridPhase.loaded && next.items.isEmpty)) {
      return;
    }
    _firstDue = false;
    if (!_tv ||
        !widget.takesFirstFocus ||
        (next.phase != GridPhase.empty &&
            next.phase != GridPhase.unavailable)) {
      return;
    }
    if (stopIdOf(FocusManager.instance.primaryFocus) != null) return;
    final engine = FocusEngine.of(context);
    final routeKey = _routeKey;
    if (engine.keyDowns != _pushKeys || routeKey == null || !_seen()) return;
    _focusChipInForce(engine, routeKey, next.filter);
  }

  /// Puts focus on the chip of [filter], the filter in force, by its stop on
  /// the route [routeKey] names: the filter row is entered by its memory, not
  /// its selection. A long row may not have built that chip, and is entered
  /// then. With no filter row there is no control, and focus stays parked.
  void _focusChipInForce(
    FocusEngineController engine,
    Object routeKey,
    String? filter,
  ) {
    final filters = ref.read(gridSourceProvider(widget.target)).filters;
    if (filters.isEmpty) return;
    final chip = filters.indexWhere((f) => f.id == filter) + 1;
    if (!engine.focusStop(routeKey, '${_ids.filters}.$chip')) {
      engine.requestEntry(_ids.filters);
    }
  }

  /// Whether the viewer sees the page, so that the page may move focus on its
  /// own: its route is shown, as the kit's own waits read a route, current
  /// and so is every route around it (`FocusEngineController.isShown`), and
  /// its ticker mode is on (Rulings 3B-50 and 3B-67).
  ///
  /// A page pushed over it in its navigator makes its route not current at
  /// once, while the push still shows it. A page, a dialog or the player that
  /// the app's own navigator shows over the shell leaves the page's route
  /// current on its tab's navigator, but not shown: from the frame after its
  /// push, so a dialog opened with no key and a page still sliding in move no
  /// focus here. A page that covers this one turns its ticker mode off too.
  bool _seen() =>
      FocusEngine.of(context).isShown(_route) &&
      (_shown?.value.enabled ?? true);

  /// The controller of the page's scroll view, made at its first build over
  /// [first], the controller's first state (plan 3E, Ruling 3E-3, I5).
  ///
  /// A list loaded already as the page is first built, as one that came back
  /// from the kept lists, starts at the offset the page kept, when that was
  /// kept under the list's filter: the first frame lays the list out there,
  /// so a TV's card focused last is mounted when the shell's entry and
  /// `InitialFocus` look after that frame, and nothing is left to come back
  /// ([_restoreDue]). Anything else starts at the top, and the offset comes
  /// back once page 0 lands, up to its extent ([_restore]). A jump after the
  /// first frame would not do: both looks would find card 1 mounted and the
  /// remembered card not, and take card 1, whose page-start reveal puts the
  /// grid back at its top.
  ///
  /// The kept offset never starts past the list's end: one kept with a footer
  /// that the list no longer draws starts at the end ([KeptOffsetController]).
  /// The entry then names the card at the footer's place ([_entryOf]).
  ScrollController _scrollFor(GridPageState first) {
    final kept = _kept;
    if (kept != null &&
        first.phase == GridPhase.loaded &&
        first.items.isNotEmpty &&
        kept.filter == first.filter) {
      _kept = null;
      _restoreDue = false;
      _entryStop = _entryOf(first);
      return KeptOffsetController(kept.offset);
    }
    return ScrollController(keepScrollOffset: false);
  }

  /// The stop a TV's entry lands on as the page comes back at its kept offset
  /// with [kept], a list from the kept lists (plan 3E, Ruling 3E-33(a)): when
  /// the stop focused last on the route is gone, the card now at that stop's
  /// place, else card 1, the owner's fallback, so that the entry never lands
  /// on nothing. `InitialFocus` names it, and the shell's entry into the tab
  /// reads that name too.
  ///
  /// The stops such a return can't bring back are the footer's Retry and
  /// Verify: the list is kept with more to come, and draws no footer until the
  /// page asks again. Its place is the end, where the page starts, put there by
  /// its first layout ([KeptOffsetController]), so the entry names the last
  /// card, which that layout lays out. Card 1 isn't mounted there: named, it
  /// would leave no stop focused, `InitialFocus` waiting for it, and the
  /// shell's entry would take the route's first stop mounted, rows above the
  /// end.
  /// Every other stop the route remembers is there as it comes back: a card
  /// of the kept list, mounted at its offset (I5), or a chip.
  String _entryOf(GridPageState kept) {
    final routeKey = _routeKey;
    final remembered = routeKey == null
        ? null
        : FocusMemory.of(context).lastFocused(routeKey);
    if ((remembered == _ids.moreRetry || remembered == _ids.moreVerify) &&
        kept.paging != GridPaging.failed) {
      return _ids.cardAt(kept.items.length - 1);
    }
    return _ids.cardAt(0);
  }

  /// Brings the offset kept on the page's last visit back once the frame that
  /// lays out what page 0 landed as is done ([_restore]): before the pager
  /// looks below the grid, which it asks to after the same frame.
  void _restoreAfterFrame() {
    if (!_restoreDue || _restoreScheduled) return;
    _restoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreScheduled = false;
      if (mounted) _restore();
    });
  }

  /// Jumps to the offset kept on the page's last visit, up to page 0's extent
  /// (Ruling 3B-66): when it was kept under the filter in force, and page 0
  /// lays out at least that far. Past page 0, or under another filter, the
  /// grid stays at its top.
  ///
  /// It is done once on a visit, while the page is shown: a page covered by
  /// another is not laid out, and is looked at again once it is shown
  /// ([_shownChanged]).
  void _restore() {
    final scroll = _scroll;
    if (!(_shown?.value.enabled ?? true) ||
        scroll == null ||
        !scroll.hasClients) {
      return;
    }
    final position = scroll.position;
    if (!position.hasContentDimensions) return;
    _restoreDue = false;
    final kept = _kept;
    _kept = null;
    if (kept == null || kept.filter != ref.read(_list).filter) return;
    if (kept.offset > 0 && kept.offset <= position.maxScrollExtent) {
      position.jumpTo(kept.offset);
    }
  }

  /// Keeps the page's offset in its page storage, with the filter in force,
  /// as the page leaves the tree, as a tab switch takes it away. Nothing is
  /// kept while the last visit's offset is still to come back ([_restoreDue]):
  /// what was kept stays for the next visit.
  void _keepOffset() {
    final scroll = _scroll;
    if (_restoreDue || scroll == null || !scroll.hasClients) return;
    // Under an identifier of its own, the bucket reads nothing of the context.
    _storage?.writeState(context, (
      target: widget.target,
      offset: scroll.offset,
      filter: _builtFilter,
    ), identifier: _offsetStorage);
  }

  /// Starts the grid's focus memory afresh: a new page 0 is another list,
  /// whose cards keep their ids by index (Ruling 3B-39). Its entry is card 1,
  /// whatever a return named before ([_entryStop]).
  void _forgetGrid() {
    _entryStop = _ids.cardAt(0);
    final routeKey = _routeKey;
    if (routeKey != null) {
      FocusMemory.of(context).forgetGroup(routeKey, _ids.cards);
    }
  }

  /// Fades page 0's content in, as it first lands: over 150 ms on the
  /// standard curve, and at once, with no controller, under Reduce Motion,
  /// which is read now, as the fade starts.
  void _fadeIn() {
    if (NfMotion.reduced(context)) return;
    final motion = context.nf.motion;
    final fade = _fade = AnimationController(
      vsync: this,
      duration: motion.sectionFade,
    )..addStatusListener(_fadeStatus);
    _fading = fade.drive(CurveTween(curve: motion.standardCurve));
    fade.forward();
  }

  void _fadeStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) setState(_endFade);
  }

  /// Lets the fade go: the content holds a full opacity from now on.
  void _endFade() {
    _fade?.dispose();
    _fade = null;
    _fading = null;
  }

  /// Looks below the grid once the frame that lays out a landed page is done.
  void _pageAfterFrame() {
    if (_pagerDue) return;
    _pagerDue = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pagerDue = false;
      final scroll = _scroll;
      if (!mounted || scroll == null || !scroll.hasClients) return;
      // A page covered by another is not laid out: its metrics are those it
      // had as it was covered. It looks again once it is shown.
      if (!(_shown?.value.enabled ?? true)) return;
      final position = scroll.position;
      if (position.hasContentDimensions && position.hasViewportDimension) {
        _pageIfShort(position);
      }
    });
  }

  /// Asks for the next page while less than one view of the grid lies below
  /// [metrics]: the controller asks only when it may.
  ///
  /// Never from inside a frame's build or layout: a scroll view tells its
  /// notifications there as it corrects an offset out of range, as one that
  /// starts past its end does at its first layout, and the controller's state
  /// may change no widget then. The pager looks again once the frame is done
  /// ([_pageAfterFrame]; Ruling 3E-32). The page's own start is put in range
  /// before that layout's extents are taken ([KeptOffsetController]).
  void _pageIfShort(ScrollMetrics metrics) {
    if (metrics.extentAfter >= metrics.viewportDimension) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _pageAfterFrame();
      return;
    }
    _controller.loadMore();
  }

  bool _scrolled(ScrollNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      _pageIfShort(notification.metrics);
    }
    return false;
  }

  bool _resized(ScrollMetricsNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      _pageIfShort(notification.metrics);
    }
    return false;
  }

  /// Opens [seed]'s title page, which starts with what its card showed (plan
  /// 4A, contract 4).
  void _open(TitleSeed seed) {
    widget.onOpen?.call(seed.item);
    ref.read(titleSeedsProvider).put(seed);
    unawaited(ref.read(appNavigatorProvider).openTitle(seed.item.target));
  }

  /// Whether the stop [stopId] has focus, and focus shows: a Retry pressed by
  /// OK or Enter. A tap hides focus first, so a tap is never this.
  bool _pressedWithFocus(String stopId) =>
      focusShowsIn<_GridPageBodyState>(this) &&
      stopIdOf(FocusManager.instance.primaryFocus) == stopId;

  /// Asks for page 0 again. Pressed with focus, page 0's Retry leaves a wait,
  /// and focus follows the page that lands (Ruling 3B-44).
  void _retryFirst() {
    if (_pressedWithFocus(_ids.retry)) {
      _entryWaits = true;
      _entryKeys = FocusEngine.of(context).keyDowns;
    }
    _controller.retry();
  }

  /// Asks for the later page that failed again. Pressed with focus, the
  /// footer's Retry hands focus to the grid's card focused last, which is
  /// mounted, before it goes, so no frame shows focus on nothing (Ruling
  /// 3B-44).
  void _retryMore() {
    if (_pressedWithFocus(_ids.moreRetry)) {
      FocusEngine.of(context).requestEntry(_ids.cards);
    }
    _controller.retry();
  }

  /// Shows the site's check that the list waits for to a person. The buttons
  /// stay while it is open, and as it is closed or fails, as a row's do.
  void _verify() => unawaited(_controller.verify());

  /// Shows the list under the filter [filterId]. A new list ends the wait of
  /// page 0's Retry, a tap's as a key's: nothing it lands moves focus (Ruling
  /// 3B-50).
  void _select(String? filterId) {
    _entryWaits = false;
    _controller.selectFilter(filterId);
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final state = ref.watch(list);
    ref.listen(list, _changed);
    final source = ref.watch(gridSourceProvider(widget.target));
    _builtFilter = state.filter;
    final target = widget.target;
    if (state.items.isNotEmpty) {
      _landscape = state.items.first.landscape;
    } else if (target is ProviderSectionGrid &&
        state.phase == GridPhase.loading) {
      _landscape =
          ref.watch(providerSectionShapeProvider(target)).value ==
          RowShape.wide;
    }
    // Made once, at the first build, the route key known (I5).
    final scroll = _scroll ??= _scrollFor(state);
    // A page first built over a list loaded already shows it as it is, with
    // no fade: one that came back from the kept lists, or one its controller
    // showed before the page was built anew. Its scroll view starts at the
    // kept offset ([_scrollFor]), else that offset comes back after the frame
    // ([_restore]).
    if (!_landed && state.phase != GridPhase.loading) {
      _landed = true;
      _restoreAfterFrame();
    }
    final spacing = context.nf.spacing;
    final tv = _tv = FormFactor.of(context).isTv;
    // The view's padding, not the media's (1E Ruling 31).
    final end = MediaQuery.viewPaddingOf(context).bottom + spacing.s24;
    final footer = state.phase == GridPhase.loaded ? _footer(state) : null;
    final view = NotificationListener<ScrollMetricsNotification>(
      onNotification: _resized,
      child: NotificationListener<ScrollNotification>(
        onNotification: _scrolled,
        child: CustomScrollView(
          key: PageStorageKey<String>(_ids.cards),
          controller: scroll,
          scrollCacheExtent: widget.scrollCacheExtent,
          slivers: [
            ?widget.header,
            if (source.filters.isNotEmpty)
              SliverPadding(
                padding: EdgeInsetsDirectional.only(top: spacing.headerToCards),
                sliver: SliverToBoxAdapter(
                  child: _filterRow(source.filters, state.filter, tv),
                ),
              ),
            SliverToBoxAdapter(child: SizedBox(height: spacing.headerToCards)),
            SliverFadeTransition(
              opacity: _fading ?? kAlwaysCompleteAnimation,
              // The content is there for a screen reader from the first
              // frame of its fade, while it is still clear.
              alwaysIncludeSemantics: true,
              sliver: _content(state, source, end),
            ),
            if (footer != null) SliverToBoxAdapter(child: footer),
            if (state.phase == GridPhase.loading ||
                state.phase == GridPhase.loaded)
              SliverToBoxAdapter(child: SizedBox(height: end)),
          ],
        ),
      ),
    );
    return widget.takesFirstFocus
        ? InitialFocus(stopId: _entryStop, child: view)
        : view;
  }

  /// All, then each of [filters], as chips: the chip of [inForce], a filter's
  /// id or null for All, selected. More than [_mostBuilt] are built as they
  /// come into view, in a row as high as one that builds them all.
  Widget _filterRow(List<GridFilter> filters, String? inForce, bool tv) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    // A TV keeps its chips apart so that the focused one's growth never
    // touches the next.
    final gap = tv ? spacing.tvControlGap : spacing.s8;
    // Its own place in the page's storage: under the page's key alone, it
    // would share the vertical offset's.
    final key = PageStorageKey<String>(_ids.filters);
    final padding = EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter);
    final count = filters.length + 1;
    // An add-on's genre can be any length. Wider than the page, a chip can't be
    // read whole, and the lazy row would have no next chip built for Right.
    final widest = BoxConstraints(
      maxWidth: MediaQuery.widthOf(context) - 2 * spacing.gutter,
    );
    Widget chip(int k) {
      final filter = k == 0 ? null : filters[k - 1];
      return ConstrainedBox(
        constraints: widest,
        child: NfChip(
          label: filter?.label ?? l10n.all,
          selected: filter?.id == inForce,
          onSelected: (_) => _select(filter?.id),
          stopId: '${_ids.filters}.$k',
          order: k,
        ),
      );
    }

    // A focused chip grows on a TV, past the row's height: neither clips.
    return FocusGroup(
      id: _ids.filters,
      kind: FocusGroupKind.chips,
      child: filters.length > _mostBuilt
          ? SizedBox(
              height: NfChip.heightOf(context),
              child: ListView.builder(
                key: key,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: padding,
                addAutomaticKeepAlives: false,
                itemCount: count,
                semanticChildCount: kNoListCount,
                itemBuilder: (_, k) => Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: k == count - 1 ? 0 : gap,
                  ),
                  child: chip(k),
                ),
              ),
            )
          : SingleChildScrollView(
              key: key,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: padding,
              child: Row(
                spacing: gap,
                children: [for (var k = 0; k < count; k++) chip(k)],
              ),
            ),
    );
  }

  /// What [state] shows under the header and the filter row, as a sliver;
  /// [end] is the room a state keeps under it.
  Widget _content(GridPageState state, GridSource source, double end) {
    final l10n = AppLocalizations.of(context)!;
    return switch (state.phase) {
      // What is loading is the page's to say, not the skeleton's shapes
      // (GridSkeleton): said as the footer's spinner says a later page, and
      // drawn as before (Ruling 3B-66, M4).
      GridPhase.loading => SliverSemantics(
        container: true,
        label: l10n.loading,
        liveRegion: true,
        sliver: GridSkeleton(
          captionLines: source.captionLines,
          landscape: _landscape,
          leastCell: widget.leastCell,
        ),
      ),
      GridPhase.loaded => _gridOf(
        state.items,
        source.captionLines,
        state.generation,
      ),
      GridPhase.empty => _GridMessage(
        end: end,
        child: WifiSignInOr(
          claimFocus: false,
          retry: _retryOf(l10n),
          child:
              widget.empty ??
              NfEmptyState(icon: NfIcons.grid, title: l10n.gridEmpty),
        ),
      ),
      GridPhase.failed => _GridMessage(end: end, child: _failed(state, l10n)),
      GridPhase.unavailable => _GridMessage(
        end: end,
        child: switch (source) {
          AddonGoneGridSource() => _addonsNeeded(
            l10n.gridAddonGone,
            at: SettingsPage.stremio,
          ),
          EveryAddonGridSource() => _addonsNeeded(
            l10n.exploreNoAddons,
            body: l10n.exploreNoAddonsHint,
            at: SettingsPage.stremioDiscover,
          ),
          _ => NfEmptyState(icon: NfIcons.puzzle, title: l10n.gridUnavailable),
        },
      ),
    };
  }

  NfAction _retryOf(AppLocalizations l10n) =>
      NfAction(label: l10n.retry, onPressed: _retryFirst, stopId: _ids.retry);

  /// Why page 0 failed, with Retry; or that the Wi-Fi wants a sign-in. A list
  /// that waits for a site's check has reached the site.
  Widget _failed(GridPageState state, AppLocalizations l10n) {
    final retry = _retryOf(l10n);
    final failed = NfEmptyState(
      error: true,
      claimFocus: widget.takesFirstFocus,
      icon: state.offline ? NfIcons.wifiOff : NfIcons.alert,
      title: l10n.gridLoadFailed,
      body: state.offline
          ? l10n.youreOffline
          : extensionFailureText(l10n, state.reason),
      primary: retry,
      secondary: state.host == null
          ? null
          : NfAction(
              label: l10n.clearanceVerify,
              onPressed: _verify,
              stopId: _ids.verify,
            ),
    );
    return state.offline || state.host != null
        ? failed
        : WifiSignInOr(
            claimFocus: widget.takesFirstFocus,
            retry: retry,
            child: failed,
          );
  }

  /// [title], [body] under it, and a button to the settings of the person's
  /// add-ons, [at] their page or what there is to add.
  Widget _addonsNeeded(
    String title, {
    String? body,
    required SettingsPage at,
  }) => NfEmptyState(
    claimFocus: widget.takesFirstFocus,
    icon: NfIcons.puzzle,
    title: title,
    body: body,
    primary: NfAction(
      label: AppLocalizations.of(context)!.gridManageAddons,
      onPressed: () => ref.read(appNavigatorProvider).openSettings(at),
      stopId: _ids.addons,
    ),
  );

  /// The grid of [items], each card with [captionLines], of the list's
  /// [generation]: the one built last while they are the same. Its cards are
  /// landscape where the first of them is ([_landscape]).
  ///
  /// The grid keeps the cards it has built while the generation stays and
  /// its count only grows, as when a later page lands (plan 3E, Ruling 3E-9).
  /// The controller moves the generation at each list that replaces the
  /// grid's own: a new page 0, a filter's, a retry's, a background refresh's.
  /// It is read from the state itself, never from a change of the state: the
  /// state's equality leaves it out, so a list replaced by an equal one tells
  /// the page nothing (N1).
  Widget _gridOf(List<BrowseItem> items, int captionLines, int generation) {
    final built = _grid;
    if (built != null &&
        identical(items, _gridItems) &&
        captionLines == _gridLines &&
        generation == _gridGeneration &&
        widget.leastCell == _gridCell) {
      return built;
    }
    _gridItems = items;
    _gridLines = captionLines;
    _gridGeneration = generation;
    _gridCell = widget.leastCell;
    final landscape = _landscape;
    final first = items.firstOrNull;
    final lead = widget.lead;
    return _grid = NfPosterGrid(
      id: _ids.cards,
      itemCount: items.length,
      captionLines: captionLines,
      landscape: landscape,
      generation: generation,
      leastCell: landscape ? null : widget.leastCell,
      lead: landscape || lead == null || first?.backdropUrl == null
          ? null
          : (_, width, height) => lead(
              item: first!,
              width: width,
              height: height,
              onOpen: () => _open(TitleSeed(first)),
              onOptions: (at) => unawaited(_options(first, at)),
              stopId: _ids.cardAt(0),
            ),
      itemBuilder: (context, index, cellWidth) => _card(
        context,
        items[index],
        index,
        cellWidth,
        captionLines,
        landscape: landscape,
      ),
    );
  }

  /// The card of [item], the [index]th, [cellWidth] wide, built in its
  /// cell's [context]: a poster's, or a [landscape] one. A tap opens its
  /// title, and its options its menu ([_options]), which its ⋯, named More
  /// options, opens too.
  Widget _card(
    BuildContext context,
    BrowseItem item,
    int index,
    double cellWidth,
    int captionLines, {
    required bool landscape,
  }) {
    final artwork = NfArtwork.expand(
      url: landscape ? item.wideUrl : item.posterUrl,
      kind: landscape ? ArtworkKind.card : ArtworkKind.poster,
      headers: item.artHeaders,
      fallbackTitle: item.title,
    );
    final years = captionLines == 2
        ? item.years ?? item.year?.toString()
        : null;
    void open() => _open(TitleSeed(item));
    void options(Offset? at) => unawaited(_options(item, at));
    final moreLabel = AppLocalizations.of(context)!.moreOptions;
    if (landscape) {
      return NfWideCard(
        width: cellWidth,
        artwork: artwork,
        title: item.title,
        subtitle: years,
        onTap: open,
        onOptions: options,
        moreLabel: moreLabel,
        stopId: _ids.cardAt(index),
        order: index,
      );
    }
    return NfPosterCard(
      width: cellWidth,
      artwork: artwork,
      title: item.title,
      subtitle: years,
      onTap: open,
      onOptions: options,
      moreLabel: moreLabel,
      stopId: _ids.cardAt(index),
      order: index,
    );
  }

  /// Opens the menu of [item]'s card, as its options asked, at [at] for a
  /// pointer, else under the card, which has focus: every poster's menu
  /// (`showPosterCardMenu`; plan 3E, Ruling 3E-11; plan 3G, Ruling 3G-85),
  /// from the page's own context. An add runs under the page's scope, and
  /// one that fails says so in a toast through the page, while it is there;
  /// where a screen that shows one list after another has [BookmarkAdds] above
  /// them, under that and through that screen.
  Future<void> _options(BrowseItem item, Offset? at) => showPosterCardMenu(
    context,
    ref,
    item,
    at,
    onViewDetails: () => _open(TitleSeed(item)),
    onNotInterested: switch ((widget.target, item.target)) {
      (ForYouGrid(), final TmdbTitle title) => (host) => unawaited(
        _notInterested(host, title),
      ),
      _ => null,
    },
    parent: BookmarkAdds.maybeOf(context) == null ? _bookmarkAdds : null,
  );

  /// Takes [title] out of "For you" and out of the grid. With focus on its card,
  /// focus is on the one that takes its place.
  Future<void> _notInterested(BuildContext host, TmdbTitle title) async {
    void Function()? back;
    await notInterestedIn(
      host,
      ref,
      title,
      onGone: () {
        if (mounted) back = _controller.takeOut(title);
      },
      onBack: () => back?.call(),
    );
  }

  /// What a loaded grid shows under it, by [state]'s paging: a spinner while
  /// the next page loads, "Couldn't load more" and Retry when it failed, with
  /// Verify after it when it waits for a site's check, and nothing otherwise.
  /// Where the line and the two buttons don't fit beside each other, as on a
  /// narrow phone at large text, the buttons go under it, and then one under
  /// the other.
  Widget? _footer(GridPageState state) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    switch (state.paging) {
      case GridPaging.loading:
        return Padding(
          padding: const EdgeInsetsDirectional.only(top: _rowGap),
          child: SizedBox(
            height: tokens.sizes.buttonM,
            child: Center(child: NfSpinner(semanticLabel: l10n.loading)),
          ),
        );
      case GridPaging.failed:
        final said = Text(
          l10n.gridMoreFailed,
          style: tokens.typography.body.copyWith(color: tokens.colors.text2),
        );
        final retry = NfButton(
          label: l10n.retry,
          onPressed: _retryMore,
          style: NfButtonStyle.tonal,
          size: NfButtonSize.m,
          stopId: _ids.moreRetry,
        );
        return Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            spacing.gutter,
            _rowGap,
            spacing.gutter,
            0,
          ),
          child: state.host == null
              ? Row(
                  children: [
                    Flexible(child: said),
                    SizedBox(width: spacing.s12),
                    retry,
                  ],
                )
              : Wrap(
                  spacing: spacing.s12,
                  runSpacing: spacing.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    said,
                    Wrap(
                      spacing: _tv ? spacing.tvControlGap : spacing.s8,
                      runSpacing: spacing.s8,
                      children: [
                        retry,
                        NfButton(
                          label: l10n.clearanceVerify,
                          onPressed: _verify,
                          style: NfButtonStyle.tonal,
                          size: NfButtonSize.m,
                          stopId: _ids.moreVerify,
                        ),
                      ],
                    ),
                  ],
                ),
        );
      case GridPaging.more || GridPaging.done:
        return null;
    }
  }
}

/// What the page says in place of the grid, [child], an empty state, centred
/// in the room left under the header and the filter row, which stay, with
/// the gutters at its sides and [end] under it. Where the room is shorter than
/// it, as on a phone held sideways at large text, the page scrolls.
class _GridMessage extends StatelessWidget {
  const _GridMessage({required this.end, required this.child});

  final double end;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gutter = context.nf.spacing.gutter;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(gutter, 0, gutter, end),
        child: Center(child: child),
      ),
    );
  }
}
