import 'dart:async' show unawaited;
import 'dart:developer' show Timeline;
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/rendering.dart' show RenderSliver, ScrollCacheExtent;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusMemory,
        FormFactor,
        InitialFocus,
        NfContext,
        NfPullToRefresh,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfSectionReveal,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, kHomeFeedMaxSections;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/navigation/page_pill.dart'
    show PagePillReveals;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/sync/sync.dart'
    show openedWhatIsSynced, syncNow;
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show focusShowsIn;
import 'package:skystream/common/widgets/lazy_fixed_extent_list.dart';
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/common/widgets/row_walk.dart';
import 'package:skystream/common/widgets/rows_kept.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_entry.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/presentation/home_continue.dart';
import 'package:skystream/features/home/presentation/home_for_you.dart';
import 'package:skystream/features/home/presentation/home_header.dart';
import 'package:skystream/features/home/presentation/home_header_layout.dart';
import 'package:skystream/features/home/presentation/home_hero.dart';
import 'package:skystream/features/home/presentation/home_rails.dart';
import 'package:skystream/features/home/presentation/home_skeleton.dart';
import 'package:skystream/features/home/presentation/home_states.dart';
import 'package:skystream/features/home/presentation/home_synced.dart';
import 'package:skystream/features/home/presentation/provider_picker.dart';
import 'package:skystream/features/profiles/profiles.dart'
    show showsProfilePicture;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// Opens the provider picker over Home and gives what the person picked, or
/// null when they dismissed it (plan 3E, Ruling 3E-14; I4). [choice] is
/// Home's choice as it stands, whose row the picker shows as the current one.
typedef ProviderPickerOpener = Future<ProviderPick?> Function(
  BuildContext context, {
  required HomeChoiceState choice,
});

/// What the screen's own frame reads of Home's state: whether it loads; whether
/// it [waits], as it does too while a site's check is tried by itself, a state
/// with no button that ends in another; whether it shows rows, the shape of
/// each provider rail they hold (plan 3I, decision 24), whether Continue
/// watching has rows, whether the synced row's slot shows, its rows or its
/// reservation, and whether that slot is reserved with no list yet (plan 3H,
/// Ruling 3H-13). The view gives Continue watching and the synced row nothing
/// while Home loads. [watching] stays Continue watching's rows alone, which
/// its sliver needs (I5).
typedef _Frame = ({
  bool loading,
  bool waits,
  bool rows,
  _Shapes rails,
  bool watching,
  bool synced,
  bool syncedPending,
  bool forYou,
});

/// The shape of each provider rail, top down, equal by their values: a landing
/// that changes none builds the rail that landed, and not the screen.
@immutable
class _Shapes {
  const _Shapes(this.all);

  final List<RowShape> all;

  @override
  bool operator ==(Object other) =>
      other is _Shapes && listEquals(other.all, all);

  @override
  int get hashCode => Object.hashAll(all);
}

_Frame _frameOf(HomeViewState view) {
  final synced = view.synced.isNotEmpty;
  return switch (view.body) {
    HomeRowsBody(:final rails) => (
      loading: false,
      waits: false,
      rows: true,
      rails: _Shapes([for (final rail in rails) rail.shape]),
      watching: view.continueWatching.isNotEmpty,
      synced: synced || view.syncedReserved,
      syncedPending: view.syncedReserved && !synced,
      forYou: view.forYou.isNotEmpty,
    ),
    final body => (
      loading: body is HomeLoadingBody,
      waits: switch (body) {
        HomeLoadingBody() => true,
        HomeCheckBody(:final check) => check.state == HostCheckState.checking,
        _ => false,
      },
      rows: false,
      rails: const _Shapes([]),
      watching: view.continueWatching.isNotEmpty,
      synced: synced || view.syncedReserved,
      syncedPending: view.syncedReserved && !synced,
      forYou: view.forYou.isNotEmpty,
    ),
  };
}

/// What the status over [view]'s rows says, or null for none.
HomeStatusKind? _statusKindOf(HomeViewState view) => switch (view.body) {
  HomeRowsBody(:final status) => status?.kind,
  _ => null,
};

/// The keys of the page's slivers between the header and the body, so that
/// each keeps its element as the ones around it come and go: the hero's, on
/// the `Focus` round it, Continue watching's, and the body's. The slots of the
/// synced row and of "For you", and the provider rails' list have keys of their
/// own, the screen's ([_HomeScreenState._synced], [_HomeScreenState._forYou],
/// [_HomeScreenState._rails]).
const ValueKey<String> _statusSliverKey = ValueKey<String>('home.status');
const ValueKey<String> _heroSliverKey = ValueKey<String>('home.hero.sliver');
const ValueKey<String> _continueSliverKey = ValueKey<String>('home.continue');
const ValueKey<String> _bodySliverKey = ValueKey<String>('home.body');

/// Whether [facts] are TV-low's (plan 3E, Ruling 3E-24): a TV of the low RAM
/// class, where Home's page builds no rail beyond its view (lever 1).
bool _tvLowOf(DeviceFacts facts) => facts.isTvLow;

/// Whether [facts] are a TV's, of either class, where Up and Down go by
/// [RowWalk].
bool _tvOf(DeviceFacts facts) => facts.isTv;

/// The slot of the synced row, or of "For you": a list of [delegate]'s one child,
/// [itemExtent] long, keyed [key]: on TV-low Home's own, which builds nothing while it lies
/// wholly past the view, where the framework's builds its first child
/// wherever it lies (plan 3H, Ruling 3H-21; C1), and which, made with
/// [anchor], moves the page by its whole extent at its first layout, so the
/// slivers below it keep their place on screen (N1); on every other device
/// the framework's, as plan 3E has it.
Widget _slotList({
  required Key key,
  required bool tvLow,
  required double itemExtent,
  required SliverChildDelegate delegate,
  bool anchor = false,
}) => tvLow
    ? LazyFixedExtentList(
        key: key,
        delegate: delegate,
        itemExtent: itemExtent,
        anchor: anchor,
      )
    : SliverFixedExtentList(
        key: key,
        delegate: delegate,
        itemExtent: itemExtent,
      );

/// A stop of a provider row's, `home-row.<k>.…`: a card, or the row's end.
final RegExp _providerRowStop = RegExp(r'^home-row\.(\d+)\.');

/// A stop of the synced row's, `home-synced.<i>`: a card (plan 3H, Ruling
/// 3H-11).
final RegExp _syncedRowStop = RegExp(r'^home-synced\.');

/// Home's bands under its header, top down, as a TV's key rule numbers them
/// ([RowWalk]; plan 3H, Ruling 3H-21): the hero's, Continue watching's, the
/// synced row's and that of "For you", then the provider rows, numbered from 0.
const int _heroRow = -4;
const int _continueRow = -3;
const int _syncedRow = -2;
const int _forYouRow = -1;

/// The band that is row 1 of [frame]'s page, which keeps the hero in view on a
/// TV ([rowRevealOf]; Ruling 3E-14, M21): Continue watching when it has
/// rows, else the synced row when its slot shows, reserved or not (plan 3H,
/// Ruling 3H-13, I5), else "For you" when it shows, else the first provider row.
int _rowOneOf(_Frame frame) => frame.watching
    ? _continueRow
    : frame.synced
    ? _syncedRow
    : frame.forYou
    ? _forYouRow
    : 0;

/// What the rows' hero reads of Home's state: its section and titles, and
/// the provider's name.
typedef _Hero = ({HomeHero hero, String name});

_Hero? _heroOf(HomeViewState view) => switch (view.body) {
  HomeRowsBody(:final hero, :final name) => (hero: hero, name: name),
  _ => null,
};

/// The Home tab (plan 3E, Rulings 3E-13 and 3E-14): the chosen provider's
/// home, over Home's controller, on every form factor.
///
/// ## Its state
///
/// It reads [HomeController]'s state alone, never the feed, through `select`
/// for each part: the frame by whether Home loads or shows rows and how many
/// rails they hold, the header by its pill and status ([HomeHeader]), the
/// hero by its section, its titles and the provider's name ([HomeHeroView]),
/// each provider rail by its own rail ([HomeRailView]), the states by their
/// body ([HomeStates]), and the TV's entry by its stop. A landing builds
/// what changed: a section that lands builds its own rail alone (rule 8).
/// The controller lands a change a microtask after it hears it.
///
/// ## The page
///
/// One `CustomScrollView` keyed `PageStorageKey<String>('home')`, the tab's
/// primary vertical scrollable at depth 0, which drives the phone pill's
/// shrink and the landscape pill's hide (R3-65), and whose offset `TabMemory`
/// keeps by Home's page key (Ruling 3E-5). A drop forgets it, and the shell's
/// `TabPage` builds Home afresh on the new storage, at its top, under a page
/// over the shell too, as a title page (Ruling 3E-64(c); Ruling 3F-82, I3).
/// Its slivers, top down:
///
/// 1. the header ([HomeHeader]): the wordmark on an upright phone, Refresh, the
///    provider pill and the status, over the hero, and on a TV in a band of its
///    own above the hero's card (plan 3S, decision 9). Off a TV it stays at the
///    top as the page scrolls, an upright phone's where that leaves the page
///    room enough ([HomeHeaderLayout.stays]). Where the page has a pill of its
///    own beside the shell's, the room the header takes and a wide window's
///    status are a sliver after it ([HomeStatusBand]);
/// 2. while Home loads or shows rows, the hero's sliver, [NfHero.heightOf]
///    high: the skeleton's hero box while Home loads ([HomeSkeletonHero],
///    heard as loading), then the hero ([HomeHeroView], Task 3E-6). Off a TV
///    its foot lies over the gap above the first row ([heroFootOf]);
/// 3. Continue watching ([HomeContinueView], Task 3E-9a), when it has rows:
///    its rail, [NfRail.heightOf] high for a Continue watching rail of two
///    caption lines with its text button, and the row gap above it, fixed by
///    the layout. It shows over every body but loading, under which the view
///    gives it no rows, safe start's included (R3-69 amended, Rulings 3E-13
///    and 3E-35): between the hero and the provider rails, and over a state,
///    which is centred in the room left under it;
/// 4. the synced row's slot ([HomeSyncedView], plan 3H, Rulings 3H-10 and
///    3H-11), while Home loads and whenever the slot shows, its rows or its
///    reservation: a fixed-extent list of one, its extent the row gap and the
///    rail, [NfRail.heightOf] high for a poster rail of two caption lines with
///    no end, fixed by the layout, and 0 while Home loads. Its rows show over
///    every body but loading, as Continue watching's do, a state under them;
///    while its list is still to come and Home showed the row last, the slot is
///    reserved and holds the skeleton's row ([HomeSkeletonRow]), so nothing
///    below it moves as the row lands. The framework's list
///    (`SliverFixedExtentList`) builds its row wherever the page lies, and lets
///    it go once the page has scrolled well past it; on TV-low the list is
///    Home's own ([LazyFixedExtentList], plan 3H, Ruling 3H-21), which builds
///    nothing while it lies wholly past the view;
/// 5. "For you" ([HomeForYouView]), when it has titles, over every body but
///    loading: a slot like the synced row's, and as high as a provider rail of
///    posters. Home waits for its titles, so it is never reserved and never comes
///    in once Home shows;
/// 6. then the provider rails, one lazy list on every device ([SliverRowList]),
///    each [homeRowExtentOf] high: a rail of one caption line whose heading
///    opens it, and the row gap above it (Ruling 3E-9), of posters or of wide
///    cards, as its section's pictures are (plan 3I, decision 24): while Home
///    loads, the skeleton's rows, posters all, in the rails' places
///    ([HomeSkeletonRow]), then a [HomeRailView] at each index, a rail of the
///    section there, the hero's included. Each is built as it comes near the
///    view, and its extent is known before it is: a kept offset comes back
///    exactly (Ruling 3E-5). On TV-low, a TV of the low RAM class by the
///    device's facts (`deviceFactsProvider`), the page's cache extent is 0, so
///    no rail beyond the view is built or decoded before it scrolls in (lever
///    1, Ruling 3E-24). Every other device keeps the framework's cache extent.
///    The list builds nothing while it lies wholly past the view and its cache,
///    as while the synced row pushes the rails there;
/// 7. the body, which fills the room the slivers above leave, clear of the
///    chrome's footprint at the bottom ([ShellInsets]), and grows past it
///    with what it holds, as `SliverFillRemaining(hasScrollBody: false)`
///    does, but without asking its child's intrinsic height
///    ([FillRemainingSliver]):
///    a state centred in the room left ([HomeStates]), or over rows the
///    bottom inset alone.
///
/// What shows after the skeleton fades in once, over 150 ms, out of the
/// skeleton's place ([NfSectionReveal], spec §6, R3-70): a state, or the
/// hero and each rail on screen, each out of its own box or row; at once
/// under Reduce Motion. A landing or a refresh fades nothing again, a rail
/// the page first builds as it scrolls to it shows at once, and a body that
/// follows another shows at once. Each time Home goes back to loading, as at
/// a Retry or a pick, the skeleton shows again, and what comes after it fades
/// in once more. Continue watching has no skeleton's place, as the view gives
/// it no rows while Home loads: its reveal is made then, holding nothing, so
/// its rail fades in once with the hero and the rails as Home first shows
/// what it holds, and rows that come later, or change, show at once (Ruling
/// 3E-50). The synced row's slot is made while Home loads too, 0 high, its
/// reveal holding nothing under the showing's key, so a list kept across a
/// pick or a Retry fades in once with the hero and the rails (M15); a
/// reserved slot shows the skeleton's row, and the row fades into it once as
/// its list lands; a row that comes with no reservation once Home shows is
/// built anew and shows at once (Ruling 3H-11). A slot reserved again after
/// its rows showed, as when its feed dropped its list while a page covered
/// Home, shows the skeleton's row again, its reveal made anew, and the row
/// fades into it once more as its list lands (Ruling 3H-35). Nothing on it
/// moves at rest.
///
/// The rails' bookmark adds run under a scope the screen cancels as it goes
/// ([BookmarkAdds]; rule 11).
///
/// **A row whose shape is found out** on the page moves nothing a person looks
/// at (plan 3I, decision 24; [_HomeScreenState._keepRows]): the row with focus
/// stays where it is while focus shows and the row is in view, and else the
/// first row whose title is, as rows above it grow or shrink, in that same
/// frame.
///
/// ## The picker
///
/// The pill, Select provider and Choose provider each call [openPicker] with
/// Home's choice, read at the press, and hand an answer to
/// [HomeController.pick]; a dismissal goes nowhere. Its default is the
/// picker, [showProviderPicker] (Task 3E-4); a test gives its own.
///
/// ## A TV's first focus
///
/// `InitialFocus` names the stop [homeEntryStopOf] gives the state, with the
/// stop focused last on Home's route: each state's primary, the hero's art
/// over rows and while Home loads, and none under safe start, where focus
/// parks on the rail's item, as on a tab with no stop. It reads the stop at
/// each look while it waits, so the state that lands gives it. Continue
/// watching's remembered card is its title, not its slot, and so is the
/// synced row's: a Home built again points the route's memory at each
/// title's place before the entry decides ([keepContinuePlace], Ruling
/// 3E-64(a); [keepSyncedPlace], plan 3H, Ruling 3H-13).
///
/// Once Home has loaded, what lands takes focus by the same rule where
/// loading, not the viewer, left focus (Rulings 3E-37(a) and 3E-40(c)): on
/// the rail's item, where the shell parks it for a Home with no stop while
/// it loads at a cold start, or on the pill, where the recovery puts it when
/// a pressed Retry's state goes with the skeleton, so a Retry that fails
/// again gives focus back to Retry. A key pressed meanwhile keeps focus where
/// the viewer put it.
///
/// Each time Home goes back to loading after it showed something, it
/// forgets its route's focus memory, every row's remembered card with it:
/// what comes next is a fresh showing (Ruling 3E-55(a)), a Retry's or a
/// pick's, whose rows are another load's or another provider's. A drop needs
/// none of it: the shell forgets the route's focus memory, and Home after it
/// is a new screen, built afresh under a page over it too, whose opener of
/// that page is gone with the old one (Ruling 3E-5; Ruling 3F-82, I3). A
/// stop of the header's band that has focus then keeps its
/// own note, the pill a pick went back to or a status button: it outlives
/// the reload, and focus stays on it as the new rows land, so a tab return
/// from there lands on it again; every row's card still goes (Ruling
/// 3E-59(a)). A tab return keeps the memory: Home shows what it kept, and
/// loads nothing.
///
/// ## Its first frame of saved rows
///
/// `startup.home_cached_ms` times a launch from the process's start to the
/// rasterized frame that first shows Home's saved rows (Ruling 3E-22). The
/// launch's first frame that builds a provider rail decides it, whichever of
/// Home's screens builds it: when that rail is of a section of Home's
/// snapshot (`live` false), Home marks [StartupMarks.homeCached] at the
/// frame's raster end, read from the frame's own `FrameTiming`, the one with
/// its frame number ([_CachedFrameMark]; Ruling 3E-62), and logs Home's
/// cached line once the process's age is known too ([reportHomeCached]);
/// when it landed live, the launch marks nothing. A frame whose timing never
/// comes, as when the engine drops its layer tree, marks nothing either, and
/// every later frame marks nothing. The mark outlives the screen that made
/// it.
///
/// ## Its route, read through a note
///
/// What Home asks of its route, the key its focus memory names it by and
/// whether it shows, it reads through a note round its page
/// ([RouteNote]), never with its own context: the note depends on the
/// route, so a page pushed over Home or popped, as a View all, builds the
/// note alone and not Home's screen (Ruling 3E-58). Its rails and its hero
/// read theirs the same way.
///
/// ## A TV's bands
///
/// Top down (Ruling 3E-14; R3-73, AA §4; plan 3S, decision 13): the header
/// (the pill, then the status's buttons), the hero, one stop, Continue
/// watching, the synced row (plan 3H, Ruling 3H-13), "For you", then the provider
/// rows, each entered on its remembered card, its end tile last. The page's geometry
/// gives the rest: Down from the header to the hero, from the hero to the next
/// row, and Up back again; the start direction from a row's first card, and
/// from the hero's first slide, to the rail. Each row is a band of the page
/// (`<rail>.band`) that places itself as focus enters it ([rowRevealOf]): row
/// 1, Continue watching when it has rows, else the synced row when its slot
/// shows, else "For you", else the first provider row, scrolls the page by the least that shows
/// it whole, so the hero stays in view and rotating, where the header and the
/// hero keep the page at its top; a row after it takes the browse keyline, 48
/// dp down (M21; AA §4.2). A reserved slot's skeleton holds no stop. Off a TV
/// Up and Down go through a row's heading and its cards ([rowGroupOf]).
///
/// The next row may not be built yet: on TV-low the page builds no rail beyond
/// its view, and its lists nothing while they lie wholly past it; and on any
/// TV a held key outruns the frames that build the rows. So Up and Down go by
/// the rule Explore has too ([RowWalk]): such a row comes to where its band's
/// reveal puts it and takes focus once a frame has built it, on its remembered
/// card, else its first, and each press counts (Rulings 3E-24, 3E-69 and
/// 3E-70; plan 3H, Rulings 3H-13 and 3H-21; plan 3S, Task 3S-1b). A row that
/// is built is the focus engine's, as everywhere.
///
/// The synced row landing with no reservation while Home shows rows pushes
/// the provider rows down by its slot. With a TV's focus on a provider row's
/// stop, focus stays there, and the page moves down by the slot in the
/// landing's frame, so the focused card keeps its place on screen: on
/// TV-low the slot's list is made with `anchor`, which keeps the focused row
/// built, and on any other TV the page's offset is corrected before the
/// frame's layout. Once the frame has laid the row out, the engine focuses
/// that stop again, which reveals it on the keyline, where it lands on both
/// TV classes ([_HomeScreenState._keepRows]; plan 3H, Rulings 3H-13,
/// 3H-21, 3H-22 and 3H-45, N1).
///
/// The synced row's slot going while Home shows rows, as a sync lands an
/// empty list or the feed signs out, would pull the rows below up by its
/// slot, and a TV's focused card below it out of view. So the page moves up
/// by the slot in the frame it goes, as far as its offset allows, and the
/// rows below keep their place on screen; with a TV's focus on a provider
/// row's stop, the engine focuses that stop again once the frame is done,
/// which reveals it by its band's rule, where a 4 GB TV's refocus puts it,
/// on both TV classes ([_HomeScreenState._keepRows]; plan 3H, Ruling
/// 3H-43). With a TV's focus in the synced row itself, the page keeps its
/// offset, and the first provider row takes the row's place and its focus
/// (Ruling 3H-45).
///
/// A move of the page's in a landing's or a going's frame reaches the page's
/// scroll listeners, and its page storage, once the frame is done, as a
/// jump's does ([PagePlace.reportMove]; Ruling 3H-45).
class HomeScreen extends ConsumerStatefulWidget {
  /// The Home tab, whose picker [openPicker] opens.
  const HomeScreen({super.key, @visibleForTesting this.openPicker});

  /// Opens the provider picker: [showProviderPicker] when null, as the app
  /// has it, or a test's own.
  final ProviderPickerOpener? openPicker;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with RowWalk, PagePlace {
  /// The page's key, so that it keeps its element, its scroll and its focus
  /// when the TV's `InitialFocus` comes or goes round it.
  final GlobalKey _page = GlobalKey(debugLabel: 'home.page');

  /// What the rails' bookmark adds run under ([BookmarkAdds]): cancelled as
  /// Home goes, its adds no longer wanted (rule 11).
  final CallScope _railAdds = CallScope();

  /// How many times Home went back to loading after it showed something:
  /// each reveal is made anew each time, so the skeleton shows again and
  /// what comes after it fades in once more.
  int _reloads = 0;

  /// Whether Home was loading when the screen was last built, or null before
  /// its first build.
  bool? _wasLoading;

  /// The same of whether it still had something to wait for
  /// (`_Frame.waits`), by which a TV's focus goes.
  bool? _waited;

  /// The showing, by [_reloads], whose last frame that wasn't loading showed
  /// the synced row's rows, or null when that frame didn't; and how many
  /// times the synced slot went from its rows to reserved within this
  /// showing (plan 3H, Ruling 3H-35). The slot's reveal is made anew each
  /// time, as a reveal never goes back to its skeleton once it has shown: the
  /// skeleton's row shows again, and the row fades into it once more as its
  /// list lands. A showing that begins reserved turns nothing, and nor does
  /// a pick or a Retry, which go back to loading.
  int? _syncedRowsIn;
  int _syncedReservations = 0;

  /// Whether the synced row's slot was in the page at the screen's last
  /// build, or null before its first: a build that brings it in while Home
  /// shows rows lands its row with no reservation (plan 3H, Ruling 3H-13, N1),
  /// and one that takes it out keeps the rows below it in their place (Ruling
  /// 3H-43; [_keepRows]).
  bool? _syncedSlotWas;

  /// The shapes of the provider rows as the page was last built with them, or
  /// null when it had none: what [_keepRows] tells a change from.
  List<RowShape>? _built;

  /// How many keys had gone down (`FocusEngineController.keyDowns`) when Home
  /// last began to load, at its first build or as it went back to loading;
  /// and the stop of Home's that had focus then, or, as a return builds the
  /// screen, the one focused last on its route, if one was ([_noteRoute]).
  int? _loadKeys;
  String? _loadFocus;

  /// Home's route, and the key the focus memory names it by, as the note
  /// round the page last heard them ([RouteNote]): null until the page's
  /// first build is done. Read without depending on the route (Ruling 3E-58).
  ModalRoute<Object?>? _route;
  Object? _routeKey;

  /// The header's band, the page's first sliver: what the page's scroll is
  /// found from ([pageScrollable]).
  final GlobalKey _header = GlobalKey(debugLabel: 'home.header');

  @override
  GlobalKey get pageHeader => _header;
  @override
  ModalRoute<Object?>? get pageRoute => _route;
  @override
  Object? get pageRouteKey => _routeKey;

  /// The provider rails' list, so that it keeps its element as the slivers
  /// around it come and go, and so that a TV's key rule finds the rows it has
  /// built ([rowAt]).
  final GlobalKey _rails = GlobalKey(debugLabel: 'home.rails');

  /// The synced row's slot, its list of one (plan 3H, Ruling 3H-11), so that
  /// it keeps its element as the slivers around it come and go, and so that a
  /// TV's key rule finds whether it has built its row ([rowAt]).
  final GlobalKey _synced = GlobalKey(debugLabel: 'home.synced');

  /// The same of the slot of "For you".
  final GlobalKey _forYou = GlobalKey(debugLabel: 'home.for-you');

  /// Hears Home's route from the note round its page: first as the screen is
  /// built, before the shell's entry puts focus into it.
  void _noteRoute(ModalRoute<Object?>? route, Object routeKey) {
    if (_routeKey == null) {
      _loadFocus ??= FocusMemory.of(context).lastFocused(routeKey);
    }
    _route = route;
    _routeKey = routeKey;
  }

  /// Whether this screen's rails' list has built a slot with its rail in it:
  /// the first such frame decides the launch's cached mark ([_railBuilt]).
  bool _railSeen = false;

  /// The rails' list built the slot at [index] with its rail in it, in the
  /// frame being laid out. The launch's first such frame, whichever of Home's
  /// screens builds it, decides `startup.home_cached_ms`'s mark (Ruling 3E-22,
  /// M22): when its rail is of a section of Home's snapshot, `live` false,
  /// the frame's number is noted here, as the engine names the frame being
  /// drawn (`FrameData.frameNumber`), and the frame's post-frame callback
  /// reads the clocks [_CachedFrameMark] marks [StartupMarks.homeCached]
  /// from, at the raster end of that frame's own timing, the one with its
  /// number (Ruling 3E-62); when it landed live, nothing is marked that
  /// launch. Every later frame marks nothing.
  ///
  /// The mark holds the launch's timeline alone, never this screen, so a
  /// screen that goes before its frame's timing comes takes nothing with it:
  /// the mark is still made, and its line logged (Ruling 3E-62, m3).
  void _railBuilt(int index) {
    if (_railSeen) return;
    _railSeen = true;
    final timeline = ref.read(startupTimelineProvider);
    if (_launchBuiltRails[timeline] ?? false) return;
    _launchBuiltRails[timeline] = true;
    final saved = switch (ref.read(homeControllerProvider).body) {
      HomeRowsBody(:final rails) when index < rails.length =>
        !rails[index].live,
      _ => false,
    };
    if (!saved || timeline[StartupMarks.homeCached] != null) return;
    final scheduler = SchedulerBinding.instance;
    // The frame being laid out: the engine numbered it as it began, and its
    // timing carries that number.
    final frame = scheduler.platformDispatcher.frameData.frameNumber;
    scheduler.addPostFrameCallback((_) {
      // Read together as the frame ends: Dart's timeline clock, which the
      // engine's frame clock is, and the timeline's own.
      final reading = Timeline.now;
      final elapsed = timeline.elapsed;
      _CachedFrameMark(
        timeline,
        frame: frame,
        reading: reading,
        elapsed: elapsed,
      ).listen();
    }, debugLabel: 'HomeScreen.cachedFrame');
  }

  /// Forgets what Home's route remembers of what Home showed, as Home goes
  /// back to loading after it showed something (Ruling 3E-55(a)): the whole
  /// route's memory, every row's remembered card with it. With a stop of the
  /// header's band focused, the pill a pick from its picker went back to or a
  /// status button, the route keeps its note of that stop, which outlives the
  /// reload, and each row's card still goes: every provider row's, Continue
  /// watching's and the synced row's (Ruling 3E-59(a); plan 3H, Ruling
  /// 3H-13).
  void _forgetShowing(Object routeKey) {
    final memory = FocusMemory.of(context);
    if (!HomeHeader.stops.contains(focusedHere())) {
      memory.forget(routeKey);
      return;
    }
    // The feed shows no more sections than this, so no row has a higher
    // index.
    for (var k = 0; k < kHomeFeedMaxSections; k++) {
      memory
        ..forgetGroup(routeKey, 'home-row.$k')
        ..forgetGroup(routeKey, 'home-row.$k.band');
    }
    memory
      ..forgetGroup(routeKey, 'home-continue')
      ..forgetGroup(routeKey, 'home-continue.band')
      ..forgetGroup(routeKey, 'home-synced')
      ..forgetGroup(routeKey, 'home-synced.band')
      ..forgetGroup(routeKey, 'home-for-you')
      ..forgetGroup(routeKey, 'home-for-you.band');
  }

  /// Opens the picker, and hands what the person picked to the controller.
  /// Another choice starts at the page's top: a phone's pill is there however far
  /// the page has scrolled, and the new provider's hero and first row come above
  /// that place.
  void _choose() => unawaited(_pick());

  /// Home began to load: what its entry after loading compares with.
  void _beganLoading() {
    _loadKeys = FocusEngine.of(context).keyDowns;
    _loadFocus = focusedHere();
  }

  /// Home showed what it holds after it loaded: on a TV, once the frame is
  /// done, Home takes focus by its own entry rule ([homeEntryStopOf]), as a
  /// return to it does (Rulings 3E-37(a) and 3E-40(c)), when focus sits where
  /// loading left it, not where the viewer put it:
  /// - on no stop of Home's, as the shell parks it on the rail's item for a
  ///   Home with no stop while it loads, at a cold start;
  /// - or on a stop of Home's other than the one that had focus as Home began
  ///   to load, which loading took away: a Retry pressed with focus, its
  ///   state gone with the skeleton and focus moved to the pill, so a Retry
  ///   that fails again gives focus back to the new Retry, and a second OK
  ///   retries; or the stop focused last, on a return to a Home that loads
  ///   anew, as with another provider chosen meanwhile, whose first focus
  ///   finds that stop gone and waits for no other.
  ///
  /// Nothing moves once a key has gone down since Home began to load, the
  /// viewer having acted, nor while Home's route isn't shown, as under a page
  /// or an overlay. Focus that sat on a stop of Home's as it began to load,
  /// and sits there still, stays: the pill a pick from its picker went back
  /// to, or the one a return comes back to. A focus `InitialFocus` still waits
  /// to give, as at a cold start that entered the pill, is its own.
  void _enterAfterLoad() {
    if (!FormFactor.of(context).isTv) return;
    final keys = _loadKeys;
    final before = _loadFocus;
    final engine = FocusEngine.of(context);
    afterFrameFocus(() {
      final routeKey = _routeKey;
      if (!mounted ||
          routeKey == null ||
          keys == null ||
          engine.keyDowns != keys ||
          !engine.isShown(_route)) {
        return;
      }
      final now = focusedHere();
      if (now != null && (before == null || now == before)) return;
      final stop = homeEntryStopOf(
        ref.read(homeControllerProvider),
        remembered: FocusMemory.of(context).lastFocused(routeKey),
      );
      if (stop != null) engine.focusStop(routeKey, stop);
    });
  }

  /// How many keys had gone down when the status's Retry went with focus on it,
  /// as a load that runs has none; else null.
  int? _retryKeys;

  /// The status over the rows is [now] another, or null for none. On a TV, a load
  /// that fails again gives focus back to its new Retry, for a second OK to
  /// retry, as a state's own does ([_enterAfterLoad]); not once another key has
  /// gone down.
  void _statusIs(HomeStatusKind? now) {
    if (!FormFactor.of(context).isTv) return;
    final engine = FocusEngine.of(context);
    if (now == HomeStatusKind.loading) {
      if (focusedHere() == HomeHeader.retryStop) _retryKeys = engine.keyDowns;
      return;
    }
    final keys = _retryKeys;
    _retryKeys = null;
    if (now == null || keys == null) return;
    afterFrameFocus(() {
      final routeKey = _routeKey;
      if (mounted &&
          routeKey != null &&
          engine.keyDowns == keys &&
          engine.isShown(_route)) {
        engine.focusStop(routeKey, HomeHeader.retryStop);
      }
    });
  }

  /// Keeps what a person looks at where it is on screen, in the frame being
  /// built, as provider rows change their shape and as the synced row's slot
  /// comes in or goes above them ([PagePlace.keepRows]; plan 3I, decision 24;
  /// plan 3H, Rulings 3H-13, 3H-22, 3H-43 and 3H-45): the rails [frame] has
  /// against those the page was last built with. Says whether the slot's list
  /// is made with `anchor`, which then moves the page itself.
  ///
  /// What they look at is the row with focus, on a TV the one it is on its way
  /// into; off a TV only while focus shows and the row is in view, which a
  /// wheel may have left. Else it is the first row whose title is in view. A
  /// row above it that grows or shrinks moves the page by the difference, and
  /// one below it moves nothing. A row is known by its place, as its stops are:
  /// another section there is what the person looks at then.
  ///
  /// The slot:
  /// - **It comes in** ([lands], [slot] high), its row landing with no
  ///   reservation. With a TV's focus in a provider row, or on its way into
  ///   one, the page moves down by the slot: on TV-low as the slot's own list
  ///   is first laid out ([LazyFixedExtentList.anchor]). Off a TV it does so
  ///   where the slot's place is above all that is in view, in the middle of a
  ///   scroll too. Else the page keeps its offset, and the row lands above the
  ///   provider rows.
  /// - **It goes** ([goes]), as a sync lands an empty list or the feed signs
  ///   out: the page moves up by the slot as it was last laid out, as far as
  ///   its top allows. With a TV's focus in the synced row itself, the page
  ///   keeps its offset, and the first provider row takes the row's place on
  ///   screen, and its focus ([_focusInSyncedRow]). With no provider row in
  ///   view it keeps its offset too, so nothing above the slot moves.
  ///
  /// The focused stop is then asked for again, once the frame is done
  /// ([refocus]), if anything down to its row changed: its band's rule may put
  /// the row elsewhere now, as row 1 ([rowRevealOf]), and a key's glide under
  /// way goes to the old place, of the page or along the row. Nothing moves
  /// once focus has left that stop. An entry under way reveals its row itself.
  ///
  /// Home that loads has no rows to keep: what lands takes the skeleton's
  /// places, the page where it was, at its top after another provider's choice
  /// ([_pick]).
  bool _keepRows(
    _Frame frame, {
    required bool lands,
    required bool goes,
    required double slot,
    required bool tvLow,
  }) {
    final built = _built;
    final shapes = _built = frame.rows ? frame.rails.all : null;
    if (built == null || shapes == null) return false;
    final same = listEquals(built, shapes);
    if (same && !lands && !goes) return false;
    final scrollable = pageScrollable();
    final rails = _rails.currentContext?.findRenderObject();
    if (scrollable == null ||
        rails is! RenderSliver ||
        rails.geometry == null) {
      return false;
    }
    final tv = FormFactor.of(context).isTv;
    final aboveBefore = rails.constraints.precedingScrollExtent;
    final position = scrollable.position;
    final pixels = position.pixels;
    List<PlacedRow> placed(List<RowShape> shapes) => [
      for (final (index, shape) in shapes.indexed)
        (id: '$index', height: homeRowExtentOf(context, shape)),
    ];
    final before = placed(built);
    final header = HomeHeaderLayout.of(
      context,
      hasPicture: showsProfilePicture(ref),
    );
    final covered = header.stays
        ? header.extentWith(
            status: homeStatusShows(
              context,
              header,
              homeHeadingOf(ref.read(homeControllerProvider)),
            ),
          )
        : MediaQuery.viewPaddingOf(context).top;
    var stop = tv || focusShowsIn<_HomeScreenState>(this)
        ? focusedHere()
        : null;
    var focused = _providerRowOf(stop);
    if (!tv &&
        focused != null &&
        !rowShows(before, '$focused', above: aboveBefore, covered: covered)) {
      stop = focused = null;
    }
    final entering = tv ? enteringBand : null;
    final row = entering ?? focused;
    final inRow = row != null && row >= 0;

    final went = goes && !_focusInSyncedRow() ? _syncedExtent() : 0.0;
    // Off a TV a slot that comes above all that is in view is not seen to come:
    // the rows stay where they are, also in the middle of a scroll. One that comes
    // in view is, and pushes down what is under it.
    final landsAbove = lands && !tv && aboveBefore <= pixels + covered;
    final came = landsAbove || lands && tv && inRow ? slot : 0.0;
    final anchor = came > 0 && tvLow;
    final above = aboveBefore - went + (anchor ? 0 : came);
    if (!same || above != aboveBefore) {
      keepRows(
        before: before,
        after: placed(shapes),
        aboveBefore: aboveBefore,
        above: above,
        covered: covered,
        kept: inRow
            ? '$row'
            : titledRowOf(
                before,
                above: aboveBefore,
                titleAt: context.nf.spacing.rowGap,
                line: pixels + covered,
                foot: pixels + position.viewportDimension,
              ),
      );
    }
    if (anchor) reportMove(scrollable, pixels);
    if (stop != null &&
        focused != null &&
        entering == null &&
        ((tv && (went > 0 || came > 0)) ||
            !listEquals(
              built.take(focused + 1).toList(),
              shapes.take(focused + 1).toList(),
            ))) {
      refocus(stop);
    }
    return anchor;
  }

  /// How high the synced row's slot was last laid out, 0 for none.
  double _syncedExtent() =>
      switch (_synced.currentContext?.findRenderObject()) {
        RenderSliver(:final geometry?) => geometry.scrollExtent,
        _ => 0,
      };

  /// The provider row that [stop] lies in, a card or the row's end, or null for
  /// a stop elsewhere.
  static int? _providerRowOf(String? stop) {
    final row = stop == null ? null : _providerRowStop.firstMatch(stop)?[1];
    return row == null ? null : int.parse(row);
  }

  /// Whether a TV's focus is in the synced row: on one of its cards; or, with
  /// focus on no stop of Home's route, as with the row's menu or Remove's
  /// confirm over Home, the stop Home's route had focused last is one of the
  /// row's (plan 3H, Ruling 3H-45, A3). Its slot going then moves nothing:
  /// the first provider row takes the row's place, and the kit's recovery
  /// hands it focus there (Ruling 3H-13, M10).
  bool _focusInSyncedRow() {
    if (!FormFactor.of(context).isTv) return false;
    final routeKey = _routeKey;
    final stop =
        focusedHere() ??
        (routeKey == null
            ? null
            : FocusMemory.of(context).lastFocused(routeKey));
    return stop != null && _syncedRowStop.hasMatch(stop);
  }

  @override
  int? bandAfter(int from, int step) {
    final frame = _frameOf(ref.read(homeControllerProvider));
    for (
      var band = from + step;
      band >= _heroRow && band < frame.rails.all.length;
      band += step
    ) {
      final holdsStop = switch (band) {
        _heroRow => frame.rows,
        _continueRow => frame.watching,
        // A reserved slot's skeleton holds none.
        _syncedRow => frame.synced && !frame.syncedPending,
        _forYouRow => frame.forYou,
        _ => true,
      };
      if (holdsStop) return band;
    }
    return null;
  }

  @override
  WalkedRow? rowAt(int band) {
    if (band < _syncedRow) return null;
    final frame = _frameOf(ref.read(homeControllerProvider));
    // The two slots are lists of one.
    final (id, list, index) = switch (band) {
      _syncedRow => ('home-synced', _synced, 0),
      _forYouRow => ('home-for-you', _forYou, 0),
      _ => ('home-row.$band', _rails, band),
    };
    return (id: id, list: list, index: index, rowOne: band == _rowOneOf(frame));
  }

  @override
  String groupAt(int band) =>
      band == _heroRow ? 'home-hero' : 'home-continue.band';

  Future<void> _pick() async {
    final open = widget.openPicker ?? showProviderPicker;
    // Read at the press: the choice's row is the picker's current one.
    final pick = await open(context, choice: ref.read(homeChoiceProvider));
    if (pick == null || !mounted) return;
    final before = ref.read(homeChoiceProvider);
    // The choice is made before the call returns, its writes after.
    final picked = ref.read(homeControllerProvider.notifier).pick(pick);
    if (ref.read(homeChoiceProvider) != before) toTop();
    await picked;
  }

  /// Home is built each time its tab is chosen.
  @override
  void initState() {
    super.initState();
    openedWhatIsSynced(ref);
  }

  @override
  void dispose() {
    _railAdds.cancel();
    _asked.dispose();
    super.dispose();
  }

  /// What the person asked Home again by, for as long as that runs, else null.
  final ValueNotifier<HomeAsk?> _asked = ValueNotifier(null);
  Future<void>? _asking;

  /// Asks the chosen provider for Home again, and the other devices for what they have
  /// (the owner, 29 December 2026): Refresh's press and a pull ([by]) are one action.
  /// It is done when both are through. One that is asked for while another runs waits for
  /// that one; a pull's disc turns then too, so Refresh leaves it to that.
  Future<void> _ask(HomeAsk by) {
    if (_asking == null || by == HomeAsk.pull) _asked.value = by;
    return _asking ??= _askAgain();
  }

  Future<void> _askAgain() async {
    try {
      await Future.wait([
        ref.read(homeControllerProvider.notifier).refresh(),
        syncNow(ref),
        // What is done at once is seen to begin, too.
        WidgetsBinding.instance.endOfFrame,
      ]);
    } finally {
      // A bug in one of them, too, leaves Refresh for the next press.
      _asking = null;
      if (mounted) _asked.value = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final frame = ref.watch(homeControllerProvider.select(_frameOf));
    // Lever 1 (Ruling 3E-24): on TV-low, by the device's facts, the page
    // builds no rail beyond its view.
    final tvLow = ref.watch(deviceFactsProvider.select(_tvLowOf));
    final tv = ref.watch(deviceFactsProvider.select(_tvOf));
    final wasLoading = _wasLoading;
    if (frame.loading && wasLoading == false) {
      _reloads++;
      _syncedReservations = 0;
      // A fresh showing: Home's focus memory goes with what it showed
      // (Ruling 3E-55(a)), but a focused header stop's (Ruling 3E-59(a)).
      // Its route's key as the note heard it, so Home's screen never depends
      // on its route (Ruling 3E-58).
      final routeKey = _routeKey;
      if (routeKey != null) _forgetShowing(routeKey);
    }
    if (frame.waits && _waited != true) _beganLoading();
    if (!frame.waits && _waited == true) _enterAfterLoad();
    _waited = frame.waits;
    _wasLoading = frame.loading;
    if (!frame.loading) {
      // Against the last frame of this showing that wasn't loading: the slot
      // reserved again after its rows showed (Ruling 3H-35).
      if (frame.syncedPending && _syncedRowsIn == _reloads) {
        _syncedReservations++;
      }
      _syncedRowsIn = frame.synced && !frame.syncedPending ? _reloads : null;
    }
    // The synced row's slot coming in while Home shows rows: its row lands
    // with no reservation; or going while Home shows rows ([_keepRows]).
    final syncedSlotIn = frame.loading || frame.synced;
    final syncedLands = syncedSlotIn && _syncedSlotWas == false && frame.rows;
    final syncedGoes = !syncedSlotIn && _syncedSlotWas == true && frame.rows;
    _syncedSlotWas = syncedSlotIn;
    final insets = ShellInsets.of(context);
    final spacing = context.nf.spacing;
    final header = HomeHeaderLayout.of(
      context,
      hasPicture: showsProfilePicture(ref),
    );
    // The view's padding, not the media's (1E Ruling 31).
    final bottom =
        math.max(insets.bottom, MediaQuery.viewPaddingOf(context).bottom) +
        spacing.s24;
    // Every reveal of one showing shares its key: each is made anew when
    // Home goes back to loading. The synced slot's is made anew, too, each
    // time the slot is reserved again after its rows showed (Ruling 3H-35).
    final reveal = ValueKey<int>(_reloads);
    final syncedReveal = ValueKey<(int, int)>((_reloads, _syncedReservations));
    // Each rail's slot is as high as its shape says, the gap above it with it,
    // which is the rail's own (plan 3I, decision 17); the skeleton's rows are
    // posters.
    final heights = [
      for (final shape
          in frame.loading
              ? List.filled(kHomeSkeletonRows, RowShape.posters)
              : frame.rails.all)
        homeRowExtentOf(context, shape),
    ];
    final gap = spacing.rowGap;
    final rowGroup = rowGroupOf(context);
    // The synced row's slot: its rail, NfRail.heightOf high for a poster rail
    // of two caption lines with no end, with the gap above it (Ruling 3H-11).
    final syncedSlot = NfRail.heightOf(
      context,
      art: NfRailArt.poster,
      captionLines: 2,
      end: NfRailEndKind.none,
      gap: gap,
    );
    final anchorSynced = _keepRows(
      frame,
      lands: syncedLands,
      goes: syncedGoes,
      slot: syncedSlot,
      tvLow: tvLow,
    );
    final page = CustomScrollView(
      key: const PageStorageKey<String>('home'),
      // On TV-low nothing past the view: no rail is built or decoded before
      // it scrolls in (lever 1). Elsewhere the framework's cache extent.
      scrollCacheExtent: tvLow ? const ScrollCacheExtent.pixels(0) : null,
      slivers: [
        KeyedSubtree(
          key: _header,
          child: HomeHeader(
            overHero: frame.loading || frame.rows,
            overArt: frame.rows,
            asked: _asked,
            onRefresh: () => unawaited(_ask(HomeAsk.button)),
            onChoose: _choose,
          ),
        ),
        if (header.place != null)
          HomeStatusBand(
            key: _statusSliverKey,
            overHero: frame.loading || frame.rows,
            overArt: frame.rows,
          ),
        if (frame.loading || frame.rows)
          // The hero's band, whose Down on a TV the kit leaves to the page.
          Focus(
            key: _heroSliverKey,
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            onKeyEvent: tv ? (_, event) => walk(event, from: _heroRow) : null,
            child: BandSliver(
              overlap: heroFootOf(context),
              free: heroFootFreeOf(context),
              child: NfSectionReveal(
                key: reveal,
                loading: frame.loading,
                skeleton: const HomeSkeletonHero(),
                child: const _HeroView(),
              ),
            ),
          ),
        // Continue watching, when it has rows: above the provider rails, and
        // above any state but loading, under which the view gives it none
        // (Ruling 3E-13). Its slot is the rail, NfRail.heightOf high for a
        // Continue watching rail of two caption lines with its text button,
        // with the row gap above it, fixed by the layout. Its reveal is made
        // while Home loads, holding nothing, as the skeleton has no row for
        // it, so it fades in once with the hero and the rails (Ruling 3E-50).
        if (frame.loading || frame.watching)
          SliverToBoxAdapter(
            key: _continueSliverKey,
            child: NfSectionReveal(
              key: reveal,
              loading: frame.loading,
              skeleton: const SizedBox.shrink(),
              child: SizedBox(
                height: NfRail.heightOf(
                  context,
                  art: NfRailArt.continueWatching,
                  end: NfRailEndKind.action,
                  gap: gap,
                ),
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  includeSemantics: false,
                  onKeyEvent: tv
                      ? (_, event) => walk(event, from: _continueRow)
                      : null,
                  // Row 1 when it shows ([rowRevealOf]).
                  child: FocusGroup(
                    id: 'home-continue.band',
                    kind: rowGroup.kind,
                    entry: rowGroup.entry,
                    bandReveal: rowRevealOf(rowOne: true),
                    child: const HomeContinueView(),
                  ),
                ),
              ),
            ),
          ),
        // The synced row (plan 3H, Rulings 3H-10 and 3H-11), after Continue
        // watching: a list of one at its fixed extent, there while Home loads
        // and whenever its slot shows, its rows or its reservation. While
        // Home loads it is 0 high and its reveal holds nothing under the
        // showing's key, so a list kept across a pick fades in once with the
        // hero and the rails (M15); a reserved slot holds the skeleton's row,
        // which the row fades into once as its list lands, the slot reserved
        // again after its rows showed included, its reveal made anew (Ruling
        // 3H-35).
        if (syncedSlotIn)
          // A list, not a box adapter, which would keep its cards: the
          // framework's lets its one child go once the page has scrolled well
          // past it, and TV-low's own builds nothing while it lies wholly
          // past the view either (Ruling 3H-21). On TV-low, a row landing
          // with no reservation while focus is on a provider row moves the
          // page by its slot, so that row keeps its place and stays built
          // (N1).
          _slotList(
            key: _synced,
            tvLow: tvLow,
            anchor: anchorSynced,
            itemExtent: frame.loading ? 0 : syncedSlot,
            delegate: SliverChildBuilderDelegate(
              (context, _) => NfSectionReveal(
                key: syncedReveal,
                loading: frame.loading || frame.syncedPending,
                skeleton: frame.loading
                    ? const SizedBox.shrink()
                    : const HomeSkeletonRow(
                        index: 0,
                        captionLines: 2,
                        end: NfRailEndKind.none,
                      ),
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  includeSemantics: false,
                  onKeyEvent: tv
                      ? (_, event) => walk(event, from: _syncedRow)
                      : null,
                  // Row 1 when Continue watching shows no row above it
                  // (Ruling 3H-13).
                  child: FocusGroup(
                    id: 'home-synced.band',
                    kind: rowGroup.kind,
                    entry: rowGroup.entry,
                    bandReveal: rowRevealOf(
                      rowOne: _rowOneOf(frame) == _syncedRow,
                    ),
                    child: const HomeSyncedView(),
                  ),
                ),
              ),
              childCount: 1,
              addAutomaticKeepAlives: false,
            ),
          ),
        // "For you", there while Home loads as the synced row's slot is, 0 high,
        // so that it fades in with the rest.
        if (frame.loading || frame.forYou)
          _slotList(
            key: _forYou,
            tvLow: tvLow,
            itemExtent: frame.loading
                ? 0
                : homeRowExtentOf(context, RowShape.posters),
            delegate: SliverChildBuilderDelegate(
              (context, _) => NfSectionReveal(
                key: reveal,
                loading: frame.loading,
                skeleton: const SizedBox.shrink(),
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  includeSemantics: false,
                  onKeyEvent: tv
                      ? (_, event) => walk(event, from: _forYouRow)
                      : null,
                  child: FocusGroup(
                    id: 'home-for-you.band',
                    kind: rowGroup.kind,
                    entry: rowGroup.entry,
                    bandReveal: rowRevealOf(
                      rowOne: _rowOneOf(frame) == _forYouRow,
                    ),
                    child: const HomeForYouView(),
                  ),
                ),
              ),
              childCount: 1,
              addAutomaticKeepAlives: false,
            ),
          ),
        if (frame.loading || frame.rows)
          // One lazy list of the provider rails, each as high as its shape
          // says, the skeleton's rows in their places while Home loads, so each
          // rail fades in once out of its row as Home's rows first show. It
          // builds nothing while it lies wholly past the view and its cache
          // (Ruling 3H-21).
          SliverRowList(
            key: _rails,
            heights: heights,
            itemBuilder: (context, index) {
              // The slot built with its rail: the launch's first such frame
              // decides Home's cached mark (Ruling 3E-22).
              if (!frame.loading) _railBuilt(index);
              return NfSectionReveal(
                key: reveal,
                loading: frame.loading,
                skeleton: HomeSkeletonRow(index: index),
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  includeSemantics: false,
                  onKeyEvent: tv
                      ? (_, event) => walk(event, from: index)
                      : null,
                  // The first provider row is row 1 when no other shows above
                  // it (I5).
                  child: FocusGroup(
                    id: 'home-row.$index.band',
                    kind: rowGroup.kind,
                    entry: rowGroup.entry,
                    bandReveal: rowRevealOf(rowOne: index == _rowOneOf(frame)),
                    child: HomeRailView(index: index),
                  ),
                ),
              );
            },
          ),
        FillRemainingSliver(
          key: _bodySliverKey,
          child: Padding(
            padding: EdgeInsetsDirectional.only(bottom: bottom),
            child: frame.rows
                ? null
                : NfSectionReveal(
                    key: reveal,
                    loading: frame.loading,
                    // The skeleton is the slivers' above while Home loads.
                    skeleton: const SizedBox.shrink(),
                    child: HomeStates(onChoose: _choose),
                  ),
          ),
        ),
      ],
    );
    return RouteNote(
      onRoute: _noteRoute,
      child: _EntryFocus(
        onStatus: _statusIs,
        child: KeyedSubtree(
          key: _page,
          child: BookmarkAdds(
            scope: _railAdds,
            host: context,
            // A pull asks the provider again, as Refresh does (plan 3S,
            // decision 14). A TV has no touch, and works nothing out for one.
            child: PagePillReveals(
              place: header.place,
              child: tv
                  ? page
                  : _Pull(
                      header: header,
                      overHero: frame.loading || frame.rows,
                      onRefresh: () => _ask(HomeAsk.pull),
                      child: page,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pull of Home's page [child], under its [header]: it asks for Home again
/// ([onRefresh]), and its disc shows a load that nobody pulled for where no Refresh does
/// ([HomeLoader.pull]).
///
/// It watches where a load shows and whether one runs alone, so a landing builds nothing
/// here.
class _Pull extends ConsumerWidget {
  const _Pull({
    required this.header,
    required this.overHero,
    required this.onRefresh,
    required this.child,
  });

  final HomeHeaderLayout header;

  /// Whether the header lies over a hero, or over the skeleton's.
  final bool overHero;

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final heading = ref.watch(homeControllerProvider.select(homeHeadingOf));
    return NfPullToRefresh(
      onRefresh: onRefresh,
      busy:
          heading.status?.kind == HomeStatusKind.loading &&
          homeLoaderOf(context, header, heading) == HomeLoader.pull,
      semanticLabel: AppLocalizations.of(context)!.loading,
      // Out from under the header's controls, and under a header that stays also from
      // under its status's line.
      edgeOffset: overHero && header.stays
          ? header.extentWith(status: homeStatusShows(context, header, heading))
          : header.stateExtent,
      child: child,
    );
  }
}

/// The rows' hero: the hero of the shown section ([HomeHeroView]).
///
/// It watches the hero's section, its titles and the provider's name alone
/// (`select`), so a landing that changes only the rails builds no hero.
class _HeroView extends ConsumerWidget {
  const _HeroView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hero = ref.watch(homeControllerProvider.select(_heroOf));
    if (hero == null) return const SizedBox.shrink();
    return HomeHeroView(hero: hero.hero, providerName: hero.name);
  }
}

/// A TV's first focus on Home: an `InitialFocus` round [child] naming the
/// stop [homeEntryStopOf] gives the state, with the stop focused last on
/// Home's route; none round it under safe start, where it gives none.
///
/// It watches that stop and what the status over the rows says (`select`), so a
/// landing that leaves both as they were builds nothing here. It tells
/// [onStatus] of another status, before the header below takes its Retry away. A
/// watch rests while a page covers Home, unlike `ref.listen`, which would keep
/// Home loading under it.
///
/// As Home is built anew, as a tab return builds it, and before its
/// `InitialFocus` is there to read the route's memory, it points what the
/// route remembers of Continue watching at the title the row remembered as
/// Home went, at its place in the rows Home shows now ([keepContinuePlace],
/// Ruling 3E-64(a)): a title played from another tab may have moved it. The
/// synced row's the same way ([keepSyncedPlace]; plan 3H, Ruling 3H-13): a
/// sync landed while Home was hidden may have moved it. Once, so a page
/// pushed over Home or popped, which builds this alone, moves nothing.
class _EntryFocus extends ConsumerStatefulWidget {
  const _EntryFocus({required this.onStatus, required this.child});

  final ValueChanged<HomeStatusKind?> onStatus;

  final Widget child;

  @override
  ConsumerState<_EntryFocus> createState() => _EntryFocusState();
}

class _EntryFocusState extends ConsumerState<_EntryFocus> {
  /// Whether the remembered cards of Continue watching and the synced row
  /// were pointed at their titles' places, as Home was built.
  bool _placed = false;

  /// What the status said as this was built last.
  HomeStatusKind? _status;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_placed) return;
    _placed = true;
    final routeKey = FocusMemory.routeKeyOf(context);
    final view = ref.read(homeControllerProvider);
    keepContinuePlace(context, routeKey, view.continueWatching);
    keepSyncedPlace(context, routeKey, view.synced);
  }

  @override
  Widget build(BuildContext context) {
    final remembered = FocusMemory.of(context)
        .lastFocused(FocusMemory.routeKeyOf(context));
    final stop = ref.watch(
      homeControllerProvider.select(
        (view) => homeEntryStopOf(view, remembered: remembered),
      ),
    );
    final status = ref.watch(homeControllerProvider.select(_statusKindOf));
    if (status != _status) {
      _status = status;
      widget.onStatus(status);
    }
    final child = widget.child;
    return stop == null ? child : InitialFocus(stopId: stop, child: child);
  }
}

/// Whether a launch's Home has built its first provider rail, by the launch's
/// start-up timeline: the first frame that does decides the launch's cached
/// mark, whichever of Home's screens builds it ([_HomeScreenState._railBuilt]).
final Expando<bool> _launchBuiltRails = Expando<bool>(
  'Home built its first rail in this launch',
);

/// Marks [StartupMarks.homeCached] at the raster end of the frame that first
/// built a rail of Home's saved rows (Ruling 3E-22, M22), read from that
/// frame's own `FrameTiming`: the one whose `frameNumber` is [_frame], the
/// number the engine named the frame by as it was drawn
/// (`FrameData.frameNumber`), which its timing carries (Ruling 3E-62).
///
/// The frame's post-frame callback read Dart's timeline clock, [_reading],
/// and the timeline's own, [_elapsed], together. The engine's frame clock is
/// Dart's timeline clock (`integration_test/perf/support/frame_recorder.dart`),
/// so the timing's raster end lies on that clock, and the mark is [_elapsed]
/// plus how far that raster end lies past [_reading]: the time it names,
/// whenever the timing comes.
///
/// The timings come in batches, a profile build's at most 100 ms after a
/// frame (`SchedulerBinding.addTimingsCallback`), and in the frames' order.
/// A timing of any other frame marks nothing: an earlier frame's is passed
/// over, its own still to come, and a later frame's ends the wait with no
/// mark, since its own then never comes, as when the engine drops the
/// frame's layer tree. The callback goes as its own timing or a later frame's
/// comes; then, with its own, the mark is made and Home's cached line logged
/// if the process's age is known already ([reportHomeCached]).
/// `WidgetsBinding.endOfFrame` would mark the UI thread's end of the frame,
/// before its raster.
///
/// It holds the launch's timeline alone, never the screen that made it, and
/// takes its callback away itself, so a screen that goes before the frame's
/// timing comes takes nothing with it (Ruling 3E-62, m3).
final class _CachedFrameMark {
  _CachedFrameMark(
    this._timeline, {
    required int frame,
    required int reading,
    required Duration elapsed,
  }) : _frame = frame,
       _reading = reading,
       _elapsed = elapsed;

  final StartupTimeline _timeline;

  /// The number of the frame that built the rail, as the engine named it
  /// while it was drawn: the number its timing carries.
  final int _frame;

  /// `Timeline.now` in the frame's post-frame callback, in microseconds.
  final int _reading;

  /// The timeline's elapsed time, read with [_reading].
  final Duration _elapsed;

  /// Whether its callback is in, from [listen] until its frame's timing or a
  /// later frame's comes.
  bool _listening = false;

  /// Listens to the engine's frame timings until its frame's own comes, or a
  /// later frame's does.
  void listen() {
    _listening = true;
    SchedulerBinding.instance.addTimingsCallback(_heard);
  }

  /// Takes its callback away, once.
  void _stop() {
    if (!_listening) return;
    _listening = false;
    SchedulerBinding.instance.removeTimingsCallback(_heard);
  }

  void _heard(List<FrameTiming> timings) {
    for (final timing in timings) {
      final number = timing.frameNumber;
      // An earlier frame's timing: its own is still to come.
      if (number < _frame) continue;
      _stop();
      // A later frame's came first: its own never comes, and no other frame
      // is marked in its place.
      if (number != _frame) return;
      final raster = timing.timestampInMicroseconds(FramePhase.rasterFinish);
      _timeline.markAt(
        StartupMarks.homeCached,
        _elapsed + Duration(microseconds: raster - _reading),
      );
      reportHomeCached(_timeline);
      return;
    }
  }
}
