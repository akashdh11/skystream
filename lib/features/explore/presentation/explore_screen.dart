/// Explore's screen (plan 3F, Rulings 3F-18 and 3F-36): one scroll view of
/// the shown mode's page, the header and the chips over the hero, and the rows,
/// or the page's state under the header; and a TV's focus over it (Ruling
/// 3F-19).
library;

import 'dart:async' show scheduleMicrotask, unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusMemory,
        InitialFocus,
        NfAction,
        NfArtGround,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfOverArt,
        NfPullToRefresh,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/l10n/extension_failure_text.dart'
    show extensionFailureText;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/page_pill.dart'
    show PagePillReveals;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/common/widgets/page_rest.dart';
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/common/widgets/row_walk.dart';
import 'package:skystream/common/widgets/rows_kept.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_bands.dart';
import 'package:skystream/features/explore/presentation/explore_chip_row.dart';
import 'package:skystream/features/explore/presentation/explore_header.dart';
import 'package:skystream/features/explore/presentation/explore_header_layout.dart';
import 'package:skystream/features/explore/presentation/explore_hero.dart';
import 'package:skystream/features/explore/presentation/explore_notice.dart';
import 'package:skystream/features/explore/presentation/explore_rows.dart';
import 'package:skystream/features/settings/settings.dart' show showTmdbKeyForm;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The keys of the page's slivers, so that each keeps its element as the
/// ones around it come and go: the header's, the chip row's, the hero's, the
/// rows' and the body's. Each band is a sliver of its own, which the TV's
/// focus wraps (Task 3F-14).
const ValueKey<String> _headerSliver = ValueKey<String>('explore.header');
const ValueKey<String> _chipsSliver = ValueKey<String>('explore.chips');
const ValueKey<String> _heroSliver = ValueKey<String>('explore.hero');
const ValueKey<String> _noticeSliver = ValueKey<String>('explore.notice');
const ValueKey<String> _rowsSliver = ValueKey<String>('explore.rows');
const ValueKey<String> _bodySliver = ValueKey<String>('explore.body');

/// A row of the page as its place goes: what it is called ([ExploreRowView.id])
/// and the room it takes.
typedef _RowPlace = (String id, ExploreRowShape shape);

/// What the screen's own build reads of the view: the mode shown, whether the
/// chip row shows or is still to come, the room each of the page's rows takes,
/// whether the notice over them shows, and the state shown in its place, null
/// while the page shows. The hero's landing changes none of it, nor a row's but
/// one that comes back empty or shows that its pictures are wide, so no other
/// landing builds the screen again; nor the header or the chip row, which each
/// watch their own parts of the view, by value (Ruling 3F-78).
typedef _Frame = ({
  ExploreMode mode,
  bool chips,
  bool chipsDue,
  bool filtered,
  _Rows rows,
  bool notice,
  ExploreBody? state,
});

/// The rows' places, top down, equal by value.
@immutable
class _Rows {
  const _Rows(this.all);

  final List<_RowPlace> all;

  @override
  bool operator ==(Object other) =>
      other is _Rows && listEquals(other.all, all);

  @override
  int get hashCode => Object.hashAll(all);
}

/// The frame of [view]: whether it has a chip, which it gives none in
/// [ExploreNeedsKey] (Ruling 3F-64), and whether a filter is set, which the
/// header's layout reads for whether the chip row shows.
_Frame _frameOf(ExploreViewState view) {
  final body = view.body;
  final page = body is ExplorePage ? body : null;
  return (
    mode: view.mode,
    chips: view.chips.isNotEmpty,
    // Stremio's page has the add-ons' chip as soon as they are known.
    chipsDue:
        page != null && view.mode == ExploreMode.stremio && view.chips.isEmpty,
    filtered: !view.filters.isEmpty,
    rows: _Rows([
      for (final row in page?.rows ?? const <ExploreRowView>[])
        (row.id, row.shape),
    ]),
    notice: view.noStreams,
    state: page == null ? body : null,
  );
}

/// Whether the hero of [view] shows its art: not while it loads, and not where it has
/// no slide.
bool _hasArt(ExploreViewState view) => switch (view.body) {
  ExplorePage(:final hero) => hero.slides.isNotEmpty,
  _ => false,
};

/// Whether [facts] are TV-low's (plan 3E, Ruling 3E-24): a TV of the low RAM
/// class, where the page builds no row beyond its view (lever 1).
bool _tvLowOf(DeviceFacts facts) => facts.isTvLow;

/// Whether [facts] are a TV's, of either class: where the key rule and the
/// move after the recovery act (Ruling 3F-45, Q1).
bool _tvOf(DeviceFacts facts) => facts.isTv;

/// Hears [onKey], the keys that reach the band [child] holds, without
/// taking focus itself or adding to its semantics; off a TV [onKey] is
/// null, and it hears nothing.
Widget _hearing(FocusOnKeyEventCallback? onKey, Widget child) => Focus(
  canRequestFocus: false,
  skipTraversal: true,
  includeSemantics: false,
  onKeyEvent: onKey,
  child: child,
);

/// What the hero shows: the mode shown, the hero's view and the shown
/// mode's feed generation.
typedef _Hero = ({ExploreMode mode, ExploreHeroView hero, int generation});

/// The hero of [view]'s page, or null while a state shows.
_Hero? _heroOf(ExploreViewState view) => switch (view.body) {
  ExplorePage(:final hero, :final feedGeneration) => (
    mode: view.mode,
    hero: hero,
    generation: feedGeneration,
  ),
  _ => null,
};

/// What a row's slot shows: the mode shown, the row's view and the shown
/// mode's feed generation.
typedef _Row = ({ExploreMode mode, ExploreRowView row, int generation});

/// Row [index] of [view]'s page, or null while a state shows, or past the
/// page's rows.
_Row? _rowOf(ExploreViewState view, int index) => switch (view.body) {
  ExplorePage(:final rows, :final feedGeneration) when index < rows.length => (
    mode: view.mode,
    row: rows[index],
    generation: feedGeneration,
  ),
  _ => null,
};

/// The identifier [mode]'s feed generation is kept under in Explore's
/// route's page storage, beside the hero's slide's.
String _generationStorageOf(ExploreMode mode) =>
    'explore.${mode.name}.generation';

/// Explore's screen (Ruling 3F-18): the shown mode's page in one
/// `CustomScrollView`, keyed `PageStorageKey<String>('explore.<mode>')`, so
/// each mode keeps its own offset in the route's page storage, and a mode
/// chosen again comes back where it was left.
///
/// ## The page
///
/// Its slivers, each a band of its own, at its fixed extent in every state but
/// a row's that came back empty, so nothing moves as the page's parts land (OV3
/// rule 5):
/// 1. **the header**, where [ExploreHeaderLayout] puts it. In a window with the
///    shell's pill at its top it is a pill of the page's own at the end of that line,
///    which stays there over whatever scrolls ([ExplorePillBand]); else it is
///    [ExploreHeader]. Off a TV it lies over the hero and takes no room
///    ([BandSliver]); on an upright phone it stays at the top as the page scrolls, in
///    the page's colour before a word gets under it ([PinnedBandSliver]; plan 3S,
///    decision 11). On a TV, and over a state, it has its own room. It is one element through
///    a change of mode, moved from one mode's page to the other's, so the
///    source keeps its focus node, and focus never leaves it;
/// 2. **the chips** ([ExploreChipRow]), while the page shows them
///    ([ExploreHeaderLayout.showsChips]), on a line of their own under the header:
///    over the hero too, and they scroll away with it. A TV has none (decision 12);
/// 3. **the hero** ([ExploreHero]), [ExploreHero.heightOf] high, while the
///    page shows, its words clear of what lies over its top. It takes the
///    window's width: off a TV the kit's frame reads the window, and its foot
///    lies over the gap above the first row ([heroFootOf]); on a TV the hero
///    keeps clear of the rail itself. With no slide it says why, in the same
///    room;
/// 4. **the notice** ([ExploreNotice]), over Stremio's rows while none of the
///    person's add-ons finds a stream (plan 3S, decision 24);
/// 5. **the rows,** while the page shows: one list on every device
///    ([SliverRowList]), each slot [exploreRowExtentOf] high, the row gap at its
///    top, with no gap of the page's own. A row that came back empty is 0 high
///    (plan 3S, decision 17). On TV-low, by the device's facts, the page builds
///    nothing past its view (plan 3E's lever 1); elsewhere it has the
///    framework's cache. The list runs the page's width: each row keeps
///    clear of the shell's chrome and the view's padding at the sides itself,
///    so its gutter is the header's and the chips' line, and its rail's view
///    runs under them, where a scrolled card is drawn on to the window's edge
///    (Task 3F-13c). Nothing on the page is kept alive: a slot past the view
///    and its cache is let go, and built afresh as it comes back;
/// 6. **the body** ([FillRemainingSliver]): the room under the page, with the
///    bottom's room past the shell's chrome, or the page's state.
///
/// **A row that goes, or comes back,** moves nothing a person looks at
/// ([_ExploreScreenState._keepRows]): off a TV the rows in view stay where they
/// are as one above the view goes, and one cut by the view's top gives its place
/// there to the next; on a TV the row with focus stays. The same holds as the
/// notice comes and goes, as a catalog turns out to have landscape pictures,
/// and as an add-on that a person installs, removes or switches off brings its
/// rows or takes them: Stremio's rows are known by their catalog's id
/// ([ExploreRowView.id]), never by their place.
///
/// **A pull** in Movies & Shows and over Stremio's page asks for the page again
/// (`NfPullToRefresh`; plan 3S, decision 14): touch alone, and what shows stays
/// until its answer lands; over a page that failed it does as Retry does.
/// AniList's rows have none, since it takes 30 calls a minute and no more.
///
/// ## The states
///
/// In the body, centred in the room under the header and the chips, in the
/// page's place, so no slot of the page's is kept while a state shows:
/// - [ExploreNeedsKey]: that Explore needs a TMDB key, or that TMDB refused
///   the key, the line that the other sources need none, a button for each of
///   them, Explore Anime (`explore-state.anime`) and Explore Stremio
///   (`explore-state.stremio`), and one that opens the form for a key
///   (`explore-state.key`; plan 6E, 6E-R11). It asks nothing;
/// - [ExploreFailed]: that Explore couldn't load, the reason's line, and
///   Retry (`explore-state.retry`), the controller's `retry`, which asks the
///   mode's failed rows again; a row never asked asks as its slot is built;
/// - [ExploreNoCatalogs]: why Stremio's page has no row (plan 3S, decision 24),
///   with Manage add-ons (`explore-state.addons`) where there is no add-on or
///   none with a catalog, Retry where every catalog is empty, and no button
///   where this launch leaves extensions out.
///
/// None claims focus as it mounts (`claimFocus: false`): where focus
/// starts is the screen's, on a TV.
///
/// ## A TV's focus (Ruling 3F-19)
///
/// **The bands,** built on every device, as Home's are (Ruling 3F-33, M15): the
/// header's (`explore-header`, entered on Search) and the hero's
/// (`explore-hero`), each with the page's start as its reveal, and the chips'
/// where they have a line of their own (`explore-chips`); and each row's,
/// `explore-<mode>.<k>.band` by the row's name ([ExploreRowView.id]), round the
/// row's whole slot, the row gap at its top included, entered on its first
/// stop, and off a TV on its heading or its cards, whichever lies nearer
/// ([rowGroupOf]), with the row's reveal ([rowRevealOf]). So the page is at its
/// top while focus is in the header or on the hero. Up on the hero's art enters the
/// header on Search, past any chips (plan 3S, decision 13).
///
/// **First focus,** on a TV alone (`InitialFocus`): the stop focused last on
/// the route, else the view's entry stop ([exploreEntryStopOf]; plan 3S,
/// decision 13): the hero, or its card that says why it has no slide, while
/// that has a button; else the first row that isn't empty, on its card 1, or on
/// its Retry when it failed; with no such row, the header's Search; and the
/// state's button in a state. While the hero loads it has no stop: focus waits
/// in the header, and goes on as the hero lands, with slides or with none
/// ([_ExploreScreenState._enterPage]); so it does from the hero's Retry and
/// Clear, as the hero loads again. A row the page hasn't built is brought in by
/// the key rule's jump. A key pressed meanwhile leaves focus where the person
/// put it, on the shell's rail too.
///
/// **The key rule,** on every TV (`DeviceFacts.isTv`; Ruling 3F-45, Q1), is
/// [RowWalk], which Home has too: Up and Down go to the next band that holds a
/// stop, read from the view, past every empty row, one band a press however
/// few frames are drawn, and a row the page hasn't built is brought to where
/// its reveal puts it and entered there (Rulings 3F-47, R1, and 3F-80, M1).
///
/// **A row that lands under focus** keeps it by the engine's recovery: a
/// loading row's first card takes its skeleton's stop and focus with it, and a
/// failed row's Retry takes it in its place (Ruling 3F-34). A row that comes
/// back empty goes, as does one whose add-on goes, and the next row that holds
/// a stop takes its place and its focus, else the row above
/// ([_ExploreScreenState._rowStopGone]; Ruling 3F-41). It does as the recovery
/// does: nothing while focus doesn't show inside the screen. Both classes land
/// on the same card with the page in the same place.
///
/// **A state's return:** Retry on the page's failure brings the page back in
/// its own turn, and so do Explore Anime and Explore Stremio in the no-key
/// state, with their pages. The page is then entered as at first: from the
/// button that went, focus goes to the entry stop, and waits in the header
/// while the hero loads, so that a Retry that fails again is under the next OK
/// (carry C-F; Ruling 3F-80, M2; plan 3S, Task 3S-1b).
///
/// **A new generation** of the shown mode, an apply or a language, forgets
/// each of its rows' remembered cards, the row's group and its band's, as
/// Home's reload does (`FocusMemory.forgetGroup`): focus is outside the rows
/// then, and the route keeps its note of where it is. Made on the page itself,
/// it starts at the page's top.
///
/// ## The return and the cover (Rulings 3F-13 and 3F-18)
///
/// **The place** is the route's page storage, which the shell's `TabMemory`
/// keeps for the tab's page through a tab switch: each mode's offset, the
/// hero's slide, the chip row's offset and each rail's at its generation,
/// and each mode's feed generation as the page last showed it
/// (`explore.<mode>.generation`). The extents are fixed and known at the
/// first frame, so a page built again comes back where it was. While a
/// state shows, the page is no longer than the view and stays at its top,
/// an offset the page keeps as its extent changes
/// ([_ExploreScreenState._keepOffset]), so a mode that passed through one
/// comes back at its top.
///
/// **The leave:** the screen's watches pause under a covering page, and its
/// listen to the controller is weak, so nothing keeps the controller
/// listened to then, and the feed leaves (`onCancel`), as at a tab switch,
/// which disposes the screen. A covered page is still built, at a resize, a
/// new locale or a drop, and laid out again where its layout is dirty,
/// though the navigator's overlay lays out no covered route itself: so its
/// hero's slot and its rows' may be built there, and each asks after its
/// frame as at any build. Whatever a slot asks while Explore isn't watched
/// the feed holds, and asks once as Explore comes back (carry C-A; Ruling
/// 3F-82, I1): nothing is sent while a page covers Explore.
///
/// **The return** ([_ExploreScreenState._comeBack]), as the screen is built
/// on its route again: a generation of the shown mode other than the one
/// kept came while Explore was away, as a language changed in Settings
/// makes, and the mode's rows' remembered cards are forgotten, as at any new
/// generation. On a TV, first focus goes to the stop focused last on the
/// route while the page still holds it. A stop of a row that the row no
/// longer holds, a card of a generation gone or the first skeleton of a row
/// that landed empty while Explore was away, gives way to one by the entry
/// rule: the row's first stop while it holds one, else the first stop of the
/// next row below that holds one, else of the next above, else, with no row
/// that holds one, the page's entry stop; and so does any other stop gone, the
/// hero while it loads anew or the button of a state left, as with the TMDB
/// key set in Settings meanwhile. A row the page hasn't built is
/// entered by the key rule's jump once first focus has been decided, so
/// focus lands in view, on a stop that exists, never on nothing.
///
/// **A drop** (Ruling 3F-18): the shell forgets the route's page storage
/// and focus memory, and the tab's root page builds the screen afresh on
/// the new storage (`TabPage`): at once while the screen is mounted, under a
/// page over the shell too, as a title page (Ruling 3F-82, I2), else as its
/// tab comes back. So by each way the feed drops Explore comes back fresh,
/// as Home's reload does (Ruling 3E-64(c)): at its top, the hero on its
/// first slide, the chip row and each rail at their starts, its rows
/// loading again, and on a TV first focus as at the first open, with its
/// filters and languages kept, which the feed keeps through its drop.
/// Nothing of the old screen stays, its header and its keys among it.
///
/// ## The asks (Ruling 3F-36)
///
/// The hero asks after its frame, and each row's slot says that it was built
/// and that it is gone, which the feed asks by (plan 3S, decision 14): as each
/// is built, and when the shown mode's feed generation
/// ([ExplorePage.feedGeneration]), which the page passes them, or the mode
/// moves. A slot built afresh asks though nothing moved (carry C-B), as the
/// page's slots come back after a state; a slot 0 high asks as any other. A
/// catalog's slot waits until the page rests ([PageRest]), so that a held Down
/// asks for none of the rows it passes.
///
/// ## The adds
///
/// A card menu's bookmark add runs under the screen's [BookmarkAdds], whose
/// scope the screen cancels as it goes (Ruling 3G-64(4)).
class ExploreScreen extends ConsumerStatefulWidget {
  /// Explore's screen.
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen>
    with RowWalk, PagePlace {
  /// The header's key: the header keeps its element, and with it its stops'
  /// focus nodes, as the page of one mode gives way to the other's, so the
  /// source keeps focus on the same node; and as the page gives way to a state,
  /// where another sliver holds it.
  final GlobalKey _header = GlobalKey(debugLabel: 'explore.header');

  /// What the rows' bookmark adds run under ([BookmarkAdds]): cancelled as
  /// the screen goes.
  final CallScope _adds = CallScope();

  /// Each mode's rows' list, so that a TV's key rule finds the rows the page
  /// has built ([rowAt]): one key a mode, as each mode's page is a scroll view
  /// of its own.
  final Map<ExploreMode, GlobalKey> _lists = {
    for (final mode in ExploreMode.values)
      mode: GlobalKey(debugLabel: 'explore.${mode.name}.rows'),
  };

  /// The key the focus memory names Explore's route by, as the note round
  /// the page last heard it ([RouteNote]): null until the page's first
  /// build is done; and the route. Read without depending on the route (Ruling
  /// 3E-58).
  Object? _routeKey;
  ModalRoute<Object?>? _route;

  @override
  GlobalKey get pageHeader => _header;
  @override
  ModalRoute<Object?>? get pageRoute => _route;
  @override
  Object? get pageRouteKey => _routeKey;

  /// The rows' places as the page was last built with them, whether the notice
  /// was over them, and in which mode: what a row that goes or comes back is
  /// told from ([_keepRows]).
  ({ExploreMode mode, List<_RowPlace> rows, bool notice})? _built;

  /// Whether the page rests, which a catalog's row waits for to ask.
  final PageRest _rest = PageRest();

  /// How many keys had gone down (`FocusEngineController.keyDowns`) when the
  /// page last began to wait for the stop it is entered on, [_underPage] while
  /// a page over Explore holds the wait back; null while it waits for none
  /// ([_enterPage]). And whether a look at what it waits for is due.
  int? _entryKeys;
  bool _entryDue = false;
  static const int _underPage = -1;

  /// The feed generation of each mode's page as the screen last saw it: a
  /// new one forgets the mode's rows' remembered cards ([_forgetRows]). The
  /// route's page storage keeps it too, for a screen built on the route again
  /// ([_keptGenerationOf]).
  final Map<ExploreMode, int> _generations = {};

  /// The page's extents and offset at its last metrics, which tell an
  /// extent's change from a scroll ([_keepOffset]); null before the first.
  ({double min, double max, double view, double pixels})? _metrics;

  @override
  void initState() {
    super.initState();
    // Weak, so it never keeps the controller listened to past the screen's
    // watches, which pause under a covering page: the cover brings the
    // feed's leave (Ruling 3F-13). The first view is the return's to read
    // ([_comeBack]).
    ref.listenManual(exploreControllerProvider, _viewChanged, weak: true);
  }

  @override
  void dispose() {
    _adds.cancel();
    _rest.dispose();
    super.dispose();
  }

  /// Hears Explore's route key from the note round the page. The first time,
  /// as the screen is built on its route, the screen comes back to it
  /// ([_comeBack]).
  void _noteRoute(ModalRoute<Object?>? route, Object routeKey) {
    final first = _routeKey == null;
    _route = route;
    _routeKey = routeKey;
    if (first) _comeBack(routeKey);
  }

  /// Comes back to Explore's route [routeKey] as the screen is built on it:
  /// at the first open, at a tab's return and after a drop (Ruling 3F-18).
  /// It runs as the note round the page is first built, before the page's
  /// first focus reads the stop focused last on the route (`InitialFocus`).
  ///
  /// A generation of the shown mode other than the one the route's page
  /// storage kept ([_keptGenerationOf]) came while Explore was away, and the
  /// mode's rows' remembered cards are forgotten ([_forgetRows]).
  ///
  /// On a TV, first focus lands on the stop focused last on the route while the
  /// view has it ([exploreHasStop]). A stop of a row that the row no longer
  /// holds, or a card of a generation gone, is put back on a stop by the entry
  /// rule (`FocusMemory.replaceStop`): the row's first stop while it holds one
  /// ([exploreFirstStopOf]), else the first stop of the next row below that
  /// holds one, else of the next above ([exploreNextBandOf]). Once first focus
  /// has been decided, a row the page hasn't built is entered by the key rule's
  /// jump ([enterRow]), the held stop's too: rows above it that went or came
  /// meanwhile leave it out of the view that the page's kept offset shows. With
  /// no such row, or any other stop gone, the hero while it loads anew or the
  /// button of a state left, and with none focused last, the page is entered on
  /// its own stop ([_awaitEntry]).
  void _comeBack(Object routeKey) {
    final view = ref.read(exploreControllerProvider);
    final mode = view.mode;
    final body = view.body;
    final rows = body is ExplorePage ? body.rows : const <ExploreRowView>[];
    var renewed = false;
    if (body is ExplorePage) {
      final generation = body.feedGeneration;
      final kept = _keptGenerationOf(mode);
      renewed = kept != null && kept != generation;
      _generations[mode] = generation;
      if (kept != generation) _keepGeneration(mode, generation);
      if (renewed) _forgetRows(mode, rows);
    }
    if (!ref.read(deviceFactsProvider).isTv) return;
    final memory = FocusMemory.of(context);
    final last = memory.lastFocused(routeKey);
    final row = exploreRowOfStop(last, mode);
    final band = row == null ? null : exploreRowBandOf(view, row);
    final held =
        last != null && exploreHasStop(view, last) && !(renewed && row != null);
    if (held && band == null) return;
    final into = held || band == null || exploreHoldsStop(view, band)
        ? band
        : exploreNextBandOf(view, band, 1) ?? exploreNextBandOf(view, band, -1);
    if (into == null || into < 0) {
      _awaitEntry();
      return;
    }
    if (!held) {
      memory.replaceStop(routeKey, last!, exploreFirstStopOf(mode, rows[into]));
    }
    final id = rows[into].id;
    // In a microtask after first focus's own, which this frame's end queues
    // after this one's.
    afterFrameFocus(
      () => scheduleMicrotask(() {
        if (!mounted) return;
        final view = ref.read(exploreControllerProvider);
        final band = view.mode == mode ? exploreRowBandOf(view, id) : null;
        if (band != null) enterRow(band);
      }),
    );
  }

  /// The feed generation of [mode]'s page that the route's page storage
  /// kept, or null when none was: the route's first, or after a drop.
  int? _keptGenerationOf(ExploreMode mode) {
    final kept = PageStorage.maybeOf(context)
        ?.readState(context, identifier: _generationStorageOf(mode));
    return kept is int ? kept : null;
  }

  /// Keeps [generation] as [mode]'s in the route's page storage.
  void _keepGeneration(ExploreMode mode, int generation) {
    PageStorage.maybeOf(
      context,
    )?.writeState(context, generation, identifier: _generationStorageOf(mode));
  }

  /// Hears each view the controller shows after the screen's return, [next]
  /// after [previous]: a new generation of the mode shown forgets its rows'
  /// remembered cards ([_forgetRows]); and on a TV, what the page's entry
  /// waited for has landed ([_enterPage]); and while focus is on a stop of the
  /// page that the view takes away, the page moves it on once the recovery has
  /// acted: from a row that comes back empty, or whose add-on goes
  /// ([_rowStopGone]), from the hero's Retry or Clear as it loads again, and
  /// from a state's button as the page or another state comes ([_awaitEntry]).
  void _viewChanged(ExploreViewState? previous, ExploreViewState next) {
    // A view heard before the note round the page is first built: the
    // return reads the view itself ([_comeBack]).
    if (_routeKey == null) return;
    final focused = ref.read(deviceFactsProvider).isTv
        ? stopIdOf(FocusManager.instance.primaryFocus)
        : null;
    // Explore Anime's OK brings Anime's page: the mode changes with the
    // state, so this comes before the mode's gate (Ruling 3F-80, M2). While
    // the form for a key lies over Explore, the entry waits until it is gone.
    if ((focused != null &&
            focused.startsWith('explore-state.') &&
            !exploreHasStop(next, focused)) ||
        _keyButtonGoes(previous, next)) {
      _awaitEntry();
    } else if (_entryKeys != null && !exploreHeroLoads(next)) {
      _enterPage();
    }
    final body = next.body;
    if (body is! ExplorePage) return;
    final mode = next.mode;
    final seen = _generations[mode] ?? _keptGenerationOf(mode);
    _generations[mode] = body.feedGeneration;
    if (seen != body.feedGeneration) {
      _keepGeneration(mode, body.feedGeneration);
      if (seen != null) {
        _forgetRows(mode, body.rows);
        // Filters or a language applied on this page: other titles in every row.
        if (previous?.mode == mode) toTop();
      }
    }
    if (previous == null || previous.mode != mode || focused == null) return;
    final before = previous.body;
    if (before is! ExplorePage) return;
    if (focused == exploreHeroStop) {
      if (before.hero.noSlides != body.hero.noSlides) _awaitEntry();
      return;
    }
    final row = exploreRowOfStop(focused, mode);
    final was = row == null ? null : exploreRowBandOf(previous, row);
    if (was == null || !exploreHoldsStop(previous, was)) return;
    final now = exploreRowBandOf(next, row!);
    if (now == null || !exploreHoldsStop(next, now)) {
      _rowStopGone([
        for (final row in before.rows.skip(was + 1)) row.id,
        for (final row in before.rows.take(was).toList().reversed) row.id,
      ]);
    }
  }

  /// Whether, on a TV, [next] takes away the button for a TMDB key, after
  /// [previous], while it is the stop focused last on Explore's route: a key is
  /// typed in a form over Explore, which gives focus back to its button.
  bool _keyButtonGoes(ExploreViewState? previous, ExploreViewState next) =>
      previous?.body is ExploreNeedsKey &&
      !exploreHasStop(next, exploreKeyStop) &&
      ref.read(deviceFactsProvider).isTv &&
      FocusMemory.of(context).lastFocused(_routeKey!) == exploreKeyStop;

  /// Forgets what Explore's route remembers of the [rows] of [mode]'s
  /// page, each row's group and its band's (`FocusMemory.forgetGroup`), as a
  /// new generation shows (Ruling 3F-19), as Home's reload does: an entry
  /// then lands on the row's first card, not on a card of the generation
  /// gone.
  void _forgetRows(ExploreMode mode, List<ExploreRowView> rows) {
    final routeKey = _routeKey;
    if (routeKey == null || !mounted) return;
    final memory = FocusMemory.of(context);
    for (final row in rows) {
      final group = exploreRowGroupOf(mode, row.id);
      memory
        ..forgetGroup(routeKey, group)
        ..forgetGroup(routeKey, '$group.band');
    }
  }

  /// Up on the hero's art: enters the header on Search, past the chips (Ruling
  /// 3F-19; plan 3S, decision 13), and says whether it did. The header is
  /// always built, at the page's top; were it not, the key would be the
  /// engine's, with no entry left waiting.
  bool _upToHeader() {
    final engine = FocusEngine.of(context);
    if (engine.requestEntry(exploreHeaderGroup)) return true;
    engine.cancelEntry();
    return false;
  }

  @override
  int? bandAfter(int from, int step) =>
      exploreNextBandOf(ref.read(exploreControllerProvider), from, step);

  @override
  WalkedRow? rowAt(int band) {
    final view = ref.read(exploreControllerProvider);
    final body = view.body;
    if (band < 0 || body is! ExplorePage || band >= body.rows.length) {
      return null;
    }
    return (
      id: exploreRowGroupOf(view.mode, body.rows[band].id),
      list: _lists[view.mode]!,
      index: band,
      rowOne: band == exploreRowOneOf(view),
    );
  }

  @override
  String groupAt(int band) => switch (band) {
    exploreHeaderBand => exploreHeaderGroup,
    _ => exploreHeroGroup,
  };

  /// Moves focus on from a row of the page shown that held it and has no stop
  /// any more: it came back empty, or its add-on went (Ruling 3F-41; Ruling
  /// 3F-43, P2; plan 3S, decision 17). It goes to the first of [near] that has
  /// one, the rows around it by name: the one now in its place, the next, else
  /// the one above.
  ///
  /// The row's stops went in this frame, and the recovery acts in Flutter's
  /// focus update after it, on a stop that is built and near. So this asks after
  /// the frame ([afterFrameFocus]), and does as the recovery does: nothing while
  /// focus doesn't show inside the screen, as after a touch or under a page
  /// opened over it. The row is entered as Down enters it, on its remembered
  /// card, else its first ([enterBand]). With no other row that holds a stop, the
  /// recovery's choice stands.
  void _rowStopGone(List<String> near) => afterFrameFocus(() {
    if (!mounted || !focusShowsIn<_ExploreScreenState>(this)) return;
    final view = ref.read(exploreControllerProvider);
    for (final id in near) {
      final band = exploreRowBandOf(view, id);
      if (band != null && exploreHoldsStop(view, band)) {
        enterBand(band);
        return;
      }
    }
  });

  /// Keeps what a person looks at where it is on screen, in the frame being
  /// built, as rows of [mode]'s page go, come back or change their height, and
  /// as the [notice] over them comes or goes: [rows] now, against the ones it
  /// was last built with (plan 3S, decision 17; [PagePlace.keepRows]).
  ///
  /// The row with focus stays where it is, or on a TV the one that focus is on
  /// its way into; off a TV only while focus shows and the row is in view. It
  /// is then asked for again ([refocus]): it may be row 1 now, and a key's
  /// glide under way goes to the old place. Else what stays is the first row in
  /// view, under the foot of the header, [covered] down; [above] the rows the
  /// page is this long.
  ///
  /// The page never goes past its own end, which rows that went brought nearer.
  void _keepRows(
    ExploreMode mode,
    List<_RowPlace> rows, {
    required bool notice,
    required double above,
    required double covered,
    required bool tv,
  }) {
    final built = _built;
    _built = (mode: mode, rows: rows, notice: notice);
    if (built == null ||
        built.mode != mode ||
        (built.notice == notice && listEquals(built.rows, rows))) {
      return;
    }
    List<PlacedRow> placed(List<_RowPlace> rows) => [
      for (final (id, shape) in rows)
        (id: id, height: exploreRowExtentOf(context, shape)),
    ];
    final before = placed(built.rows);
    final after = placed(rows);
    final noticeExtent = ExploreNotice.extentOf(context);
    final aboveBefore =
        above + (built.notice ? noticeExtent : 0) - (notice ? noticeExtent : 0);
    var stop = tv || focusShowsIn<_ExploreScreenState>(this)
        ? focusedHere()
        : null;
    var focused = exploreRowOfStop(stop, mode);
    if (!tv &&
        focused != null &&
        !rowShows(before, focused, above: aboveBefore, covered: covered)) {
      stop = focused = null;
    }
    final entering = tv ? enteringBand : null;
    final moved = keepRows(
      before: before,
      after: after,
      aboveBefore: aboveBefore,
      above: above,
      covered: covered,
      kept: entering == null ? focused : rows[entering].$1,
    );
    if (moved &&
        focused != null &&
        after.any((row) => row.id == focused && row.height > 0)) {
      refocus(stop!);
    }
  }

  /// Begins the page's entry on its own stop, from now until a key goes down:
  /// at a first entry, and from the button of a state that went as the page
  /// came, the failure's Retry (carry C-F) or the no-key state's Explore Anime
  /// (Ruling 3F-80, M2).
  void _awaitEntry() {
    _entryKeys = FocusEngine.of(context).keyDowns;
    _enterPage();
  }

  /// Enters the page on its entry stop ([exploreEntryStopOf]), once the frame
  /// is done and first focus has been decided, or the recovery has acted.
  ///
  /// While the hero loads there is no stop to enter: focus waits in the
  /// header, which every page has, and this runs again as what the page waits
  /// for has landed ([_viewChanged]), the hero, with slides or with none, or
  /// the page's failure. As Home's own entry after loading (Rulings 3E-37(a)
  /// and 3E-40(c)), it does nothing once a key has gone down since the wait
  /// began ([_awaitEntry]), the viewer having acted, nor while focus is on a
  /// stop outside the page, as the shell's rail.
  ///
  /// Under a page over Explore, as after a drop there, the keys are that
  /// page's, the Back that closes it among them. The wait then starts as
  /// Explore shows again, as first focus does.
  ///
  /// A row the page hasn't built is entered by the key rule's jump
  /// ([enterRow]): first focus, `InitialFocus`, waits for a stop to be built
  /// and brings none in.
  void _enterPage() {
    if (_entryDue) return;
    _entryDue = true;
    // In a microtask after first focus's own, which this frame's end queues
    // after this one's.
    afterFrameFocus(
      () => scheduleMicrotask(() {
        _entryDue = false;
        final routeKey = _routeKey;
        final keys = _entryKeys;
        if (!mounted || routeKey == null || keys == null) return;
        final engine = FocusEngine.of(context);
        if (keys != _underPage && engine.keyDowns != keys) {
          _entryKeys = null;
          return;
        }
        if (!engine.isShown(_route)) {
          _entryKeys = _underPage;
          _enterPage();
          return;
        }
        if (keys == _underPage) _entryKeys = engine.keyDowns;
        if (stopIdOf(FocusManager.instance.primaryFocus) != null &&
            !focusShowsIn<_ExploreScreenState>(this)) {
          return;
        }
        final view = ref.read(exploreControllerProvider);
        if (exploreHeroLoads(view)) {
          engine.requestEntry(exploreHeaderGroup);
          return;
        }
        _entryKeys = null;
        final stop = exploreEntryStopOf(view);
        final row = exploreRowOfStop(stop, view.mode);
        final band = row == null ? null : exploreRowBandOf(view, row);
        if (band == null || !enterRow(band)) {
          engine.focusStop(routeKey, stop);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final frame = ref.watch(exploreControllerProvider.select(_frameOf));
    // Lever 1 (Ruling 3E-24): on TV-low, by the device's facts, the page
    // builds no row beyond its view.
    final tvLow = ref.watch(deviceFactsProvider.select(_tvLowOf));
    // On a TV of either class, the key rule (Ruling 3F-45, Q1).
    final tv = ref.watch(deviceFactsProvider.select(_tvOf));
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final insets = ShellInsets.of(context);
    // The view's padding, not the media's (1E Ruling 31).
    final safe = MediaQuery.viewPaddingOf(context);
    final bottom = math.max(insets.bottom, safe.bottom) + spacing.s24;
    final sides = exploreSidesOf(context);
    final state = frame.state;
    final layout = ExploreHeaderLayout.of(context);
    final chips = layout.showsChips(any: frame.chips, filtered: frame.filtered);
    // Whether the hero lies under the header, and the chips under it, or a TV's
    // page or a state gives them their room.
    final overHero = state == null && layout.overHero;
    // Chips still to come have their room from the start: in large text the hero is
    // as high as that asks for, and would grow under them.
    final topInset = layout.insetOf(
      context,
      chips: layout.showsChips(
        any: frame.chips || frame.chipsDue,
        filtered: frame.filtered,
      ),
    );
    final heroExtent = ExploreHero.heightOf(context, topInset: topInset);
    final heroFoot = heroFootOf(context);
    final rows = frame.rows.all;
    final heights = [
      for (final (_, shape) in rows) exploreRowExtentOf(context, shape),
    ];
    // How long the page is above its rows.
    final aboveRows =
        (overHero ? 0.0 : layout.extentWith(chips: chips)) +
        (state == null ? heroExtent - heroFoot : 0.0) +
        (frame.notice ? ExploreNotice.extentOf(context) : 0.0);
    _keepRows(
      frame.mode,
      rows,
      notice: frame.notice,
      above: aboveRows,
      covered: overHero && layout.stays ? layout.extent : 0,
      tv: tv,
    );
    final place = layout.place;
    final header = _HeaderView(
      key: _header,
      onKey: tv ? (_, event) => walk(event, from: exploreHeaderBand) : null,
    );
    // Pull to refresh, but for AniList's rows (plan 3S, decision 14).
    final pullable = frame.mode != ExploreMode.anime;
    final page = CustomScrollView(
      key: PageStorageKey<String>('explore.${frame.mode.name}'),
      // On TV-low nothing past the view: no row is built or decoded before
      // it scrolls in (lever 1). Elsewhere the framework's cache extent.
      scrollCacheExtent: tvLow ? const ScrollCacheExtent.pixels(0) : null,
      // A page that a filter left shorter than the view can be pulled too.
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (place != null) ...[
          KeyedSubtree(
            key: _header,
            child: ExplorePillBand(place: place),
          ),
          // The pill takes no room of its own, which a state needs.
          if (!overHero)
            SliverToBoxAdapter(child: SizedBox(height: layout.extent)),
        ] else if (overHero && layout.stays)
          Consumer(
            key: _headerSliver,
            builder: (context, ref, child) => PinnedBandSliver(
              color: tokens.colors.base,
              fade: layout.fadeOf(context, chips: chips),
              overArt: ref.watch(exploreControllerProvider.select(_hasArt)),
              child: child!,
            ),
            child: header,
          )
        else
          BandSliver(
            key: _headerSliver,
            overlap: overHero ? double.infinity : 0,
            child: _ArtGround(
              color: NfOverArt.control,
              over: overHero,
              child: header,
            ),
          ),
        if (chips)
          BandSliver(
            key: _chipsSliver,
            overlap: overHero ? double.infinity : 0,
            // Down from the page's top, or from the header's foot over a state.
            child: Padding(
              padding: EdgeInsets.only(
                top: layout.chipsTop - (overHero ? 0 : layout.extent),
              ),
              child: SizedBox(
                height: layout.chipsLine,
                child: _ArtGround(
                  color: NfOverArt.ground,
                  over: overHero,
                  child: const ExploreChipRow(),
                ),
              ),
            ),
          ),
        if (state == null) ...[
          BandSliver(
            key: _heroSliver,
            overlap: heroFoot,
            free: heroFootFreeOf(context),
            // A TV's Down from the hero's card (Ruling 3F-47, R1).
            child: SizedBox(
              height: heroExtent,
              child: _hearing(
                tv ? (_, event) => walk(event, from: exploreHeroBand) : null,
                _HeroView(
                  topInset: topInset,
                  wordsAboveFoot: layout.wordsAboveFoot,
                  smallWordsAboveFoot: layout.smallWordsAboveFoot,
                  onUp: _upToHeader,
                ),
              ),
            ),
          ),
          if (frame.notice)
            const SliverToBoxAdapter(
              key: _noticeSliver,
              child: ExploreNotice(),
            ),
          // The rows run the page's width: each row keeps clear of the
          // chrome and the bars at the sides itself, and its rail's view runs
          // under them, so a card scrolled there is drawn on to the window's
          // edge (Task 3F-13c; Task 3F-13a's review, M2).
          KeyedSubtree(
            key: _rowsSliver,
            child: SliverRowList(
              key: _lists[frame.mode],
              heights: heights,
              // Keyed by name, so that a row keeps its element, and with it its
              // call, where add-ons come, go and move.
              findChildIndexCallback: (key) {
                final at = rows.indexWhere((row) => ValueKey(row.$1) == key);
                return at < 0 ? null : at;
              },
              itemBuilder: (context, index) => _RowView(
                key: ValueKey(rows[index].$1),
                index: index,
                rest: _rest,
                onKey: tv ? (_, event) => walk(event, from: index) : null,
              ),
            ),
          ),
        ],
        FillRemainingSliver(
          key: _bodySliver,
          // What the bands above draw, checked in a debug build.
          leading: heights.fold<double>(
            aboveRows,
            (length, height) => length + height,
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.only(bottom: bottom),
            child: state == null
                ? null
                : Padding(
                    padding: sides,
                    child: Center(child: _stateOf(context, state)),
                  ),
          ),
        ),
      ],
    );
    return RouteNote(
      onRoute: _noteRoute,
      child: _EntryFocus(
        child: BookmarkAdds(
          scope: _adds,
          host: context,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: _keepOffset,
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: _noteStep,
              child: PagePillReveals(
                place: place,
                child: pullable
                    ? NfPullToRefresh(
                        onRefresh: ref
                            .read(exploreControllerProvider.notifier)
                            .refresh,
                        // Out from under the header and the chips.
                        edgeOffset: overHero
                            ? topInset
                            : layout.extentWith(chips: chips),
                        child: page,
                      )
                    : page,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Tells the rows' rest of a step of the page's own scroll, in Stremio mode,
  /// whose rows alone wait for it.
  bool _noteStep(ScrollUpdateNotification notification) {
    if (notification.depth == 0 &&
        ref.read(exploreControllerProvider).mode == ExploreMode.stremio) {
      _rest.moved();
    }
    return false;
  }

  /// Keeps the page's offset in the route's page storage when a change of
  /// its extents moves it, with no scroll to save it: as a state shows, the
  /// page, no longer than the view, is held at its top by the scroll's
  /// physics, and nothing saves that offset, which a scroll saves as it ends.
  /// So a return finds the page where it was left, and a mode that passed
  /// through a state at its top (Ruling 3F-18). A notification with the
  /// extents of the one before, as each frame of a scroll or a glide gives,
  /// writes nothing, so the route's storage keeps where the page was until
  /// the scroll ends and saves it (Ruling 3F-82, M1). The page's own metrics
  /// alone: a rail's, the hero's or the chips' come from deeper.
  bool _keepOffset(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    final last = _metrics;
    final now = (
      min: metrics.minScrollExtent,
      max: metrics.maxScrollExtent,
      view: metrics.viewportDimension,
      pixels: metrics.pixels,
    );
    _metrics = now;
    if (last == null ||
        last.pixels == now.pixels ||
        (last.min == now.min && last.max == now.max && last.view == now.view)) {
      return false;
    }
    final scrollable = _header.currentContext
        ?.findAncestorStateOfType<ScrollableState>();
    final position = scrollable?.position;
    if (scrollable == null || position == null || !position.hasPixels) {
      return false;
    }
    PageStorage.maybeOf(scrollable.context)
        ?.writeState(scrollable.context, position.pixels);
    return false;
  }

  /// The page's [state] in the words of [context]: the no-key state, the
  /// page's failure (Ruling 3F-18), or that there is no catalog to show.
  Widget _stateOf(BuildContext context, ExploreBody state) {
    final l10n = AppLocalizations.of(context)!;
    final retry = NfAction(
      label: l10n.retry,
      stopId: exploreRetryStop,
      onPressed: () => ref.read(exploreControllerProvider.notifier).retry(),
    );
    switch (state) {
      case ExploreNeedsKey(:final refused):
        return NfEmptyState(
          icon: refused ? NfIcons.alert : NfIcons.info,
          error: refused,
          title: refused ? l10n.titleTmdbKeyRefused : l10n.exploreNeedsTmdbKey,
          body: l10n.exploreNeedsTmdbKeyHint,
          primary: NfAction(
            label: l10n.exploreAnime,
            stopId: exploreAnimeStop,
            onPressed: () => ref
                .read(exploreControllerProvider.notifier)
                .setMode(ExploreMode.anime),
          ),
          secondary: NfAction(
            label: l10n.exploreStremio,
            stopId: exploreStremioStop,
            onPressed: () => ref
                .read(exploreControllerProvider.notifier)
                .setMode(ExploreMode.stremio),
          ),
          tertiary: NfAction(
            label: l10n.accountTmdbEnter,
            stopId: exploreKeyStop,
            onPressed: () => unawaited(showTmdbKeyForm(context, ref)),
          ),
          claimFocus: false,
        );
      case ExploreFailed(:final reason, :final offline):
        final failed = NfEmptyState(
          icon: offline ? NfIcons.wifiOff : NfIcons.alert,
          error: true,
          title: l10n.exploreLoadFailed,
          body: offline
              ? l10n.youreOffline
              : extensionFailureText(l10n, reason),
          primary: retry,
          claimFocus: false,
        );
        return offline
            ? failed
            : WifiSignInOr(claimFocus: false, retry: retry, child: failed);
      case ExploreNoCatalogs(:final why):
        final addons = NfAction(
          label: l10n.gridManageAddons,
          stopId: exploreStateAddonsStop,
          onPressed: () => ref
              .read(exploreControllerProvider.notifier)
              .openAddons(toPick: true),
        );
        return switch (why) {
          ExploreNoRows.noAddons => NfEmptyState(
            icon: NfIcons.puzzle,
            title: l10n.exploreNoAddons,
            body: l10n.exploreNoAddonsHint,
            primary: addons,
            claimFocus: false,
          ),
          ExploreNoRows.noCatalogs => NfEmptyState(
            icon: NfIcons.puzzle,
            title: l10n.exploreNoCatalogs,
            body: l10n.exploreNoCatalogsHint,
            primary: addons,
            claimFocus: false,
          ),
          ExploreNoRows.allEmpty => WifiSignInOr(
            claimFocus: false,
            retry: retry,
            child: NfEmptyState(
              icon: NfIcons.film,
              title: l10n.exploreCatalogsEmpty,
              primary: retry,
              claimFocus: false,
            ),
          ),
          ExploreNoRows.off => NfEmptyState(
            icon: NfIcons.puzzle,
            title: l10n.extensionsOffThisLaunch,
            claimFocus: false,
          ),
        };
      case ExplorePage():
        return const SizedBox.shrink();
    }
  }
}

/// The first focus on Explore (Ruling 3F-19): `InitialFocus` on the stop
/// [exploreEntryStopOf] gives the view, or the stop focused last on Explore's
/// route; off a TV for a page that a key opened alone (`KeyEntryFocus`).
///
/// It watches that stop alone (`select`), so a landing that leaves it as it
/// was builds nothing here.
class _EntryFocus extends ConsumerWidget {
  const _EntryFocus({required this.child});

  /// The page.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => InitialFocus(
    stopId: ref.watch(exploreControllerProvider.select(exploreEntryStopOf)),
    child: child,
  );
}

/// The header ([ExploreHeader]), with a TV's Down from it heard round it
/// ([onKey]): inside the header's own element, which it keeps through a
/// change of mode and of sliver. It watches nothing: the header watches its own
/// parts of the view (Ruling 3F-78), and the key rule reads the view as a key
/// goes down.
class _HeaderView extends StatelessWidget {
  const _HeaderView({super.key, required this.onKey});

  /// A TV's Down from the header (Ruling 3F-47, R1), or null off a TV.
  final FocusOnKeyEventCallback? onKey;

  @override
  Widget build(BuildContext context) => _hearing(onKey, const ExploreHeader());
}

/// The controls of [child] on [color], a see-through black (`NfArtGround`), where they
/// lie [over] the hero and that shows its art. It alone is built again as the art
/// comes.
class _ArtGround extends ConsumerWidget {
  const _ArtGround({
    required this.color,
    required this.over,
    required this.child,
  });

  final Color color;
  final bool over;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasArt = ref.watch(exploreControllerProvider.select(_hasArt));
    return NfArtGround(color: over && hasArt ? color : null, child: child);
  }
}

/// The page's hero ([ExploreHero]), at the shown mode's feed generation.
///
/// It watches the hero, the mode and the generation alone (`select`), so a
/// row's landing builds no hero.
class _HeroView extends ConsumerWidget {
  const _HeroView({
    required this.topInset,
    required this.wordsAboveFoot,
    required this.smallWordsAboveFoot,
    required this.onUp,
  });

  /// What lies over the hero's top ([ExploreHero.topInset]), and where the words
  /// end that have no ground of their own there ([ExploreHero.wordsAboveFoot]).
  final double topInset;
  final double wordsAboveFoot;
  final double smallWordsAboveFoot;

  /// Up on the art: into the header, on Search (Ruling 3F-19).
  final bool Function() onUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hero = ref.watch(exploreControllerProvider.select(_heroOf));
    if (hero == null) return const SizedBox.shrink();
    return ExploreHero(
      mode: hero.mode,
      hero: hero.hero,
      feedGeneration: hero.generation,
      topInset: topInset,
      wordsAboveFoot: wordsAboveFoot,
      smallWordsAboveFoot: smallWordsAboveFoot,
      onUp: onUp,
    );
  }
}

/// The slot of the page's row [index] ([ExploreRowSlot]), at the shown
/// mode's feed generation, in its band, `explore-<mode>.<k>.band` (Ruling
/// 3F-19): a band group round the whole slot, the row gap at its top
/// included, entered on its first stop, with the row's reveal
/// ([rowRevealOf]). It stays as the row loads, lands, empties or fails,
/// so a loading row's first card takes its skeleton's place in the same
/// band (Ruling 3F-34).
///
/// The band's box is the slot's, the list's child: the box the engine
/// reveals, and the one the root's band and beam rules read, each slot
/// lying under the one above it with no overlap.
///
/// It watches its own row, the mode, the generation and whether it is row 1
/// alone (`select`), so another row's landing builds no slot of its but where it
/// makes this row the first.
class _RowView extends ConsumerWidget {
  const _RowView({
    super.key,
    required this.index,
    required this.rest,
    required this.onKey,
  });

  /// The row's place on the page: the builder's index.
  final int index;

  /// Whether the page rests ([ExploreRowSlot.rest]).
  final PageRest rest;

  /// A TV's Up and Down from the row ([RowWalk.walk]), or null off a TV.
  final FocusOnKeyEventCallback? onKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = ref.watch(
      exploreControllerProvider.select((view) => _rowOf(view, index)),
    );
    final rowOne = ref.watch(
      exploreControllerProvider.select(
        (view) => exploreRowOneOf(view) == index,
      ),
    );
    if (row == null) return const SizedBox.shrink();
    final group = rowGroupOf(context);
    return _hearing(
      onKey,
      FocusGroup(
        id: '${exploreRowGroupOf(row.mode, row.row.id)}.band',
        kind: group.kind,
        entry: group.entry,
        bandReveal: rowRevealOf(rowOne: rowOne),
        child: ExploreRowSlot(
          mode: row.mode,
          index: index,
          row: row.row,
          feedGeneration: row.generation,
          rest: rest,
        ),
      ),
    );
  }
}
