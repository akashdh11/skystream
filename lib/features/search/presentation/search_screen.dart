import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyEvent,
        KeyUpEvent,
        LogicalKeyboardKey,
        TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusMemory,
        FormFactor,
        InitialFocus,
        NavChrome,
        NfAction,
        NfContext,
        NfIcons,
        NfLetterGrid,
        TvTextEntry,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/l10n/letter_grid_labels.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/page_pill.dart'
    show RisesWithShellPill;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_field_call.dart';
import 'package:skystream/common/search/search_handover.dart';
import 'package:skystream/common/search/search_u3.dart';
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/plain_message.dart';
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart'
    show lineStrut;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_bar.dart';
import 'package:skystream/features/search/presentation/search_checks_view.dart'
    show searchChecksGroup;
import 'package:skystream/features/search/presentation/search_chips.dart'
    show searchChipsGroup;
import 'package:skystream/features/search/presentation/search_one_view.dart';
import 'package:skystream/features/search/presentation/search_panel.dart';
import 'package:skystream/features/search/presentation/search_results_view.dart';
import 'package:skystream/features/search/presentation/search_section_entry.dart';
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchCardAt, searchTileStandIn;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the field, the bar's (`SearchQueryBar`).
const String _fieldStop = 'search-field';

/// The stop of the field's ×, which shows while the field holds text.
const String _clearStop = '$_fieldStop.clear';

/// The stops of the bar's pills: what is searched for, and the provider.
const String _scopeStop = 'search-scope';
const String _providerStop = 'search-provider';

/// The letter grid's group on a TV, in U3's keyboard column (Ruling 3T-3):
/// each key's stop is `search-grid.<key>`.
const String _gridGroup = 'search-grid';

/// The stop of the Extensions button, with no extension to search.
const String _extensionsStop = 'search-extensions';

/// Where the committed query is kept in the page's storage.
const String _queryStorage = 'search-query';

/// What the screen's own frame reads of the state: the bar's query and phase,
/// which of its bodies shows, the query's generation and what the person chose,
/// which key its results, whether the bar has its first pill, and whether the
/// panel holds a row, a recent or a suggestion, so may show (Ruling 3G-66(1)).
/// A TV's frame reads no row ([_tvFrameOf]).
///
/// The choice, the chosen provider's name and the first pill change the pills'
/// width and the field's with it, so the screen builds again and the flyout is
/// measured again from the field ([_flyoutOf]), where only the bar would be
/// built.
typedef _Frame = ({
  String query,
  SearchPhase phase,
  bool listed,
  int generation,
  SearchChoice choice,
  String? only,
  bool kinds,
  bool rows,
});

_Frame _frameOf(SearchViewState state) => (
  query: state.query,
  phase: state.phase,
  listed: state.sections.isNotEmpty,
  generation: state.generation,
  choice: state.choice,
  only: searchOnlyNameOf(state),
  kinds: hasSearchKinds(state),
  rows: _rowsOf(state),
);

/// A TV's frame (plan 3T, Ruling 3T-9): [_frameOf]'s, whether the panel holds
/// a row left out. On a TV the screen reads `typing` instead, latched for
/// each edit, so a key that fills or empties the panel builds the frame not
/// again; before a query the idle body's own parts read the rows
/// ([_IdlePart]).
_Frame _tvFrameOf(SearchViewState state) => (
  query: state.query,
  phase: state.phase,
  listed: state.sections.isNotEmpty,
  generation: state.generation,
  choice: state.choice,
  only: searchOnlyNameOf(state),
  kinds: hasSearchKinds(state),
  rows: false,
);

/// Whether the panel holds a row: a recent or a suggestion.
bool _rowsOf(SearchViewState state) =>
    state.panel.recents.isNotEmpty || state.panel.suggestions.isNotEmpty;

/// Whether [state] lets the grid's typing hold the panel on a TV (plan 3T,
/// Ruling 3T-9): the panel's text, trimmed, is not empty and is not the
/// query, and the panel holds a row, a recent or a suggestion.
///
/// It is the start of the screen's `typing`, latched for each edit, which
/// the screen reads through `select` on a TV alone: `typing` turns true
/// while this holds and focus is in the keyboard column or the band, and
/// stays true until the panel's text is the query again.
bool searchTypingOf(SearchViewState state) {
  final panel = state.panel;
  final text = panel.text.trim();
  return text.isNotEmpty &&
      text != state.query &&
      (panel.recents.isNotEmpty || panel.suggestions.isNotEmpty);
}

/// What a TV's latch hears of the state (plan 3T, Ruling 3T-9): whether
/// `typing` may start ([searchTypingOf]), and whether the panel's text,
/// trimmed, is the query again, which ends it.
typedef _Latch = ({bool starts, bool ends});

_Latch _latchOf(SearchViewState state) => (
  starts: searchTypingOf(state),
  ends: state.panel.text.trim() == state.query,
);

/// The stop a TV's entry into Search's route lands on (plan 3T, Ruling 3T-8,
/// which amends Rulings 3G-19 and 3G-65(6) on a TV), by [state], the stop
/// the results column focused last, [column] (its group's memory,
/// [searchColumnGroup]), and the stop focused last on the route, [last]:
/// 1. while results are held, the column's remembered card: that card while
///    its section stands with hits and holds a card at its place, as a card
///    keeps its id by place (`search-<id>.<j>`), so the card now at its
///    place; else the section's first card (the owner's rule; AA:168). Or
///    its View all tile (`search-<id>.end`), while the section stands
///    (Ruling 3G-131). [searchCardAt] reads it, as the results' list does to
///    keep its place by the card's section (Rulings 3G-122 and 3G-130).
///    While one provider is chosen, its grid's card by the same rule
///    ([searchOneReturnOf]; plan 3I, Task 3I-7c);
/// 2. else the key or the pill the route was left on: a stop of the letter
///    grid, or either pill while it is a stop;
/// 3. else the field.
///
/// A fresh entry remembers nothing, so lands on the field (AA:162). No
/// state's primary is an entry, so a state that comes late takes nothing.
String _entryOf(SearchViewState state, {String? column, String? last}) =>
    (column == null
        ? null
        : state.choice.only == null
        ? searchCardAt(state.shown, column)?.stop
        : searchOneReturnOf(state, column)) ??
    (last != null && _keptOnReturn(state, last) ? last : null) ??
    _fieldStop;

/// Whether a TV's return lands on [stop], the route's last, with no card held
/// ([_entryOf]): a key of the letter grid, or a pill of the bar while it is
/// there and can be pressed, the first one while no provider is chosen.
bool _keptOnReturn(SearchViewState state, String stop) =>
    stop.startsWith('$_gridGroup.') ||
    switch (stop) {
      _scopeStop => hasSearchKinds(state) && state.choice.only == null,
      _providerStop => hasSearchProviders(state),
      _ => false,
    };

/// Whether [event] is a press of [key] alone, down or held: what a TV's own
/// moves of focus answer, as the results' entry rule reads a press. A key
/// let go, and an arrow with a modifier, which steers nothing, are none.
bool _pressOf(KeyEvent event, LogicalKeyboardKey key) {
  final keyboard = HardwareKeyboard.instance;
  return event is! KeyUpEvent &&
      event.logicalKey == key &&
      !keyboard.isControlPressed &&
      !keyboard.isAltPressed &&
      !keyboard.isMetaPressed &&
      !keyboard.isShiftPressed;
}

/// Whether [phase] comes after a query, so its body is the results or the
/// query's state, which the panel shows over while it is open.
bool _afterQuery(SearchPhase phase) => switch (phase) {
  SearchPhase.searching ||
  SearchPhase.done ||
  SearchPhase.none ||
  SearchPhase.failed ||
  SearchPhase.offline => true,
  SearchPhase.idle ||
  SearchPhase.noExtensions ||
  SearchPhase.allOff ||
  SearchPhase.safeStart => false,
};

/// What the results are built for: a query's generation and the choice, how
/// wide they are, and the insets they are laid out in.
typedef _Built = ({
  int generation,
  SearchChoice choice,
  double width,
  EdgeInsetsDirectional padding,
  Widget view,
});

/// The Search tab (plan 2J, Rulings 2J-5 and 2J-6): a field, and the query's
/// sections under it, one per provider of every system.
///
/// ## The field
///
/// The bar, `SearchQueryBar` (Ruling 3G-14), holds it, with the pills of what
/// is searched. The field's controller and its node are the screen's (Ruling
/// 3G-9, M6), and so is a submit, which the bar hands over.
///
/// It searches on submit alone, never as the person types: the keyboard's
/// search key or Enter, or OK on a TV's entry; on a TV also the letter grid's
/// Search and its Keyboard key's answer (below). A blank field searches
/// nothing.
///
/// On a TV focus starts where the route's entry lands ([_entryOf]; plan 3T,
/// Ruling 3T-8, which amends Rulings 3G-19 and 3G-65(6) on a TV), decided
/// once, as the screen is first built ([_SearchEntry]):
/// 1. while results are held, on the column's remembered card, else the card
///    now at that card's place, else that section's first;
/// 2. else on the key or the pill the route was left on;
/// 3. else on the field, as a fresh entry does.
///
/// No state's primary is an entry, so a state that comes late takes nothing.
/// Off a TV Search takes focus itself on a computer alone, where the cursor
/// stands in the field as it opens with nothing searched
/// ([_SearchScreenState._takeCursor]). Else a key that opened it starts at the
/// first stop beside the field (`KeyEntryFocus`), which would open its panel.
///
/// The committed query is kept in the page's storage (`search-query`), which
/// the shell keeps for the tab while another shows. The screen built again,
/// after a switch of tabs, shows it in the field and searches nothing: the
/// query survives, and so do its results, which the search's holder keeps
/// (plan 3G, Ruling 3G-7).
///
/// ## On a TV: U3 (plan 3T, Rulings 3T-2, 3T-3, 3T-11 and 3T-14)
///
/// A TV lays the page out as Appendix A's U3 ([SearchU3]) in the page's
/// content box: the bar in the band; under it the keyboard column, which
/// never scrolls, with the letter grid (`NfLetterGrid`, `search-grid`) and
/// the caption's kept line; and beside it the results column, what shows
/// under the field elsewhere, laid out with U3's start padding and clipped
/// short of the keys. The field stays read-only, as the kit's TV field is,
/// so no caret blinks at rest.
///
/// - **A key** writes the field's controller, the caret at its end, and tells
///   the controller's `setText` (TF§3.2). The results are not built again,
///   nor the screen's frame unless the key flips `typing`, which the frame
///   reads, latched for each edit, so once as an edit starts and once as it
///   ends (Ruling 3T-9; the panel, below); and no text input connection
///   opens: the system keyboard opens only in the field's entry (Ruling
///   3T-12).
/// - **Search** submits the field's text through [_submit], as the field's
///   own confirm does: trimmed, a blank one searching nothing.
/// - **Keyboard** asks the field's entry, `TvTextEntry.of`, with the field's
///   text, the search hint and the search action. Its answer replaces the
///   text, is told and is submitted, and focus stays on the key
///   ([_keyboard]).
///
/// Off a TV the page is the bar over what shows under it, and builds none of
/// U3.
///
/// ## The return (Rulings 3G-19, 3G-45, 3G-48, 3G-67, 3G-101 and 3G-105)
///
/// The screen built again after a switch of tabs writes the field from the
/// committed query in `initState`, and hands that query to the controller's
/// `restore` once its first frame is drawn, a post-frame callback, as no
/// provider may change while the tree builds.
///
/// - **Over a holder that holds the query,** the results it kept, `restore`
///   runs nothing: Search comes back with no request, its list in its kept
///   place, its rails at their offsets ([SearchResultsView]), and a TV's
///   focus on its remembered card.
/// - **Over a holder that holds none,** as after a critical warning dropped
///   the results while Search was away, it runs the query again, once, with
///   no history; the list starts at its top. Until the run lands, the field
///   keeping a query over a holder with none draws the still searching line,
///   never the idle body or the panel, the first frame included. Under a
///   page pushed over Search, the run is made paused, as nothing watches the
///   holder, and asks nothing until the pop.
/// - **A drop under a covering page** is the controller's own: it runs its
///   kept query at the pop, and nothing before it.
///
/// Every run over a holder a drop emptied forgets the route's focus memory,
/// so a TV enters the new run fresh: the old run's remembered card means
/// nothing in it. Two forgets do it, each a plain map's removal:
///
/// - **The build's** (Ruling 3G-101): a screen building a generation new
///   since its last build forgets the memory then, before its entry reads
///   it. It alone covers the controller's run at the pop, after a drop under
///   a covering page.
/// - **`restore`'s** (Ruling 3G-105): a screen handing its kept query to a
///   holder that holds none forgets the memory first. It alone covers
///   `restore`'s run under a page pushed over Search when a second tab
///   return before the pop disposes that screen unbuilt: the next screen's
///   first build has no generation to compare, its `restore` finds the run
///   held, and the pop moves no generation.
///
/// Where the screen that handed `restore` the query builds its run, at once
/// or at the pop, both forget. A tab return over a held query keeps the
/// memory, and so does a new choice, which keeps the generation.
///
/// The screen reads its route through a `RouteNote`, never itself: a page
/// pushed over Search and popped builds the note alone, and neither the
/// screen nor its list.
///
/// ## Under the field
///
/// Each message is the kit's empty state, claiming no focus of its own (plan
/// 3G, Ruling 3G-17), and on a TV the route's entry never lands on its
/// primary: it is Ruling 3T-8's three steps, the remembered card, else the
/// key or the pill the route was left on, else the field, decided once ("The
/// field", above).
///
/// - before a query: the panel ([SearchPanel], below), or "Search your
///   providers" while it holds no row; "Loading…" instead while the field
///   keeps a query that `restore` has still to run again (above);
/// - with no extension to search: "Add extensions to search them", with Go to
///   Extensions (`search-extensions`, `AppNavigator.openSettings`);
/// - under safe start: that extensions are off for this launch;
/// - a query whose providers are not listed yet: "Loading…";
/// - otherwise the results, in one scroll view ([SearchResultsView], or
///   [SearchOneView] while one provider is chosen, plan 3I, decision 10; Ruling
///   3G-15): the status line and the chips, the check section while a host
///   needs the person, and the standing sections, with a card's tap opening
///   its title (`AppNavigator.openTitle`) and a chip's Retry running its
///   section again; or, while no section stands, the query's state in their
///   place, under the status and the chips while a section is in scope
///   (Ruling 3G-87), and under the check section while a row stands: none,
///   with Search all providers while narrowed to one; failed, whose Retry runs
///   the failed sections again or, with none in scope, submits the query
///   again as the field does; offline, with Retry. The results are keyed anew
///   by the query's generation and the choice, so a new query or a new choice
///   starts at the top, its rails at their start.
///
/// A card's bookmark add runs under a scope the screen owns, and its failure
/// says so in a toast through the screen ([BookmarkAdds]; Rulings 3G-64(4)
/// and 3G-85), so an add outlives the section the list lets go, and is
/// cancelled as the screen goes (rule 11).
///
/// ## The panel (Task 3G-14; Rulings 3G-18 and 3G-66)
///
/// [SearchPanel], the recents and the suggestions, shows only while it holds
/// a row (Ruling 3G-66(1)), given the field's controller and the screen's
/// pick.
///
/// - **Before a query** it is the body, on every form factor.
/// - **After one,** focusing the field opens it, and so do typing and a tap
///   in the field while it has focus, off a TV:
///   - on a phone, in place of the results, which stay built under it,
///     offstage with their tickers off and taking no focus, so they come
///     back as they were when it closes, their list's offset, their rails'
///     offsets and the focus memory with them, built not again (Ruling
///     3G-66(2));
///   - on a tablet and a desktop, as a flyout ([SearchPanelFlyout]) in the
///     page's overlay (`OverlayPortal.overlayChildLayoutBuilder`), placed
///     from the field's box, the bar's target, 8 dp under it from its start,
///     as wide as it, over the results, which take no focus while it shows.
///     No follower places it, so the tooltips in it can lay themselves out
///     (Ruling 3G-100). The device class picks it, a bar on two lines too,
///     the flyout then over the pills' line (Rulings 3G-77, 3G-78 and
///     3G-79), so the bar's pills take no focus while it shows either. It is
///     at most what is left of the page under the field;
///   - on a TV, by `typing` alone (below).
/// - **It closes** at a submit, a pick, Esc, Back, a tap outside the field and
///   the panel, which are one `TextFieldTapRegion` group, and focus leaving
///   both (Ruling 3G-66(3)). Down from the field into it keeps it open, and so
///   does its Clear's confirm, a route it opened, which it is told of
///   ([SearchPanelConfirmNotification]).
/// - **Back and Esc:** while it shows over the results, a `PopScope` at the
///   tab's root, the shell's `BackLevel.mode` rung, takes Back and closes it,
///   before the shell sees it (Ruling 3G-66(4)). Esc closes it by an action
///   of the screen's own for `DismissIntent`, nearer the focus than the
///   page's Back, so Esc and Back part (Ruling 3G-98). On a TV both are the
///   mode rung's ladder (below).
/// - **The field as it closes** (Rulings 3G-98 and 3G-99): on a phone and a
///   tablet, a tap outside that closes it while the field has focus lets go
///   of the field, as a touch's pick does, so the keyboard goes and the
///   results show, and so does Back while the person uses touch. With keys in
///   use, Back leaves focus in the field, and so does Return, and Down goes
///   on from there into the results. Esc leaves focus in the field on every
///   device, and a desktop lets go of it only where the platform does, at a
///   click outside. Focus on its rows goes to the field at Back and at Esc.
/// - **What opens it** is the person's own focusing: a tap in the field, a key
///   move into it, typing. Focus that a route over Search took from the field
///   comes back to it as the route closes, and opens nothing (Ruling
///   3G-98(4)).
/// - **A pick** writes the field, its text and the caret at its end, and tells
///   `setText`, as a fill does; keeps the query (`search-query`); forgets the
///   route's focus memory, as a submit does; then tells the controller's
///   `pick`, which runs it and adds it to the history. Focus on the panel's
///   row goes to the field, as it does at Back from a row; a touch's pick
///   lets go of the field, so the keyboard goes and the results show.
///
/// Nothing on it animates while it loads (spec §6), so a screen that waits
/// draws no frame (spec §7).
///
/// It watches the state through `select`: its frame by the query, the phase,
/// which body shows, and the query's generation and the choice; the results by
/// the sections' ids, and each chip and each section by its own (Ruling 2J-11).
/// An answer builds its own chip and section again, and nothing else.
///
/// ### On a TV (plan 3T, Rulings 3T-9 and 3T-13(a))
///
/// The panel lies in U3's results column, in the results' place and outside
/// their group ([SearchU3]'s `panel`), so the column's memory, which a tab
/// return reads, stays the results'. It follows `typing`, the grid's typing,
/// latched for each edit:
///
/// - **It turns true** while the field's text, trimmed, is not empty and is
///   not the query, the panel holds a row ([searchTypingOf]), and focus is in
///   the keyboard column or the band. The screen hears the first two through
///   `select` ([_latchOf]), and focus coming back to the keyboard column or
///   the band through its focus listener ([_latchOnFocus]), so rows that come
///   while focus is in the results wait for focus to come back.
/// - **It stays true** for the edit, until the panel's text is the query
///   again: a submit, a pick, or Backspace back to it. Meanwhile the panel
///   shows the rows the controller holds, none while the next suggestions
///   come.
/// - **The frame reads it** and never the rows ([_tvFrameOf]), so a key
///   builds the frame again only as an edit starts and as it ends.
///
/// Before a query the panel is the idle body: shown while `typing` holds,
/// and else while it holds a row, the idle message in its place while it
/// holds none ([_IdlePart]). After one it shows in the results' place while
/// `typing` holds; the results stay built under it, offstage, their tickers
/// off and taking no focus, as on a phone (Ruling 3G-66(2)), and show again
/// as they were once it ends. A pick, a submit and the Keyboard key's answer
/// write the query itself, and focus alone shows nothing.
///
/// `_setOpen` does nothing on a TV, where nothing depends on it: focus that
/// lands on the field on its way, as a jump's does, builds the screen not at
/// all. Back there is the mode rung's (below), which reads `typing`, never
/// the panel `_setOpen` opens.
///
/// ## Back on a TV: the mode rung (plan 3T, Rulings 3T-10, 3T-22 and 3T-43)
///
/// Search's `PopScope`, at the tab's root, is the shell's `BackLevel.mode`
/// rung. Every Back reaches it as `popRoute`: a remote's, whose `goBack` key
/// no widget takes, so one press is one Back, as Android 16 delivers it too;
/// and Esc, through the page's Back. An overlay over Search, the system
/// keyboard's panel or a confirm, closes first.
///
/// - **`canPop` is false** while Back undoes something ([_undoes]): the field
///   holds text or a query is held, and focus is in Search's content, the
///   band, the keyboard column or the results column, never on the rail. The
///   value is kept from the focus listener, the field's text and the frame's
///   query, in a listenable of the screen's. The `PopScope` and the caption
///   are each built from it by a builder of their own, the page passed
///   through built, so a key or a D-pad move that flips it builds those two
///   again and never the screen's frame.
/// - **Its ladder** ([_backOnTv]), run only while focus is in Search's
///   content, so a pop that finds focus gone, `canPop` not yet built again,
///   does nothing (Ruling 3T-46): with the panel over held results, Back
///   closes it, the field showing the query again, told by the controller's
///   `endEdit`, which follows no suggestion (Ruling 3T-45); otherwise, with
///   text or a query held, Back clears the search: the field, `''` kept as
///   the query, the route's focus memory and the controller's `clear`.
///   Otherwise `canPop` is true, and Back is the shell's, focus to the rail's
///   item; from the rail it is the shell's whatever the query.
/// - **The caption** "Back clears the search" shows on its kept line exactly
///   while the clear would run: while Back's value holds and the panel lies
///   not over held results.
/// - A Back writes no history, deletes none and asks nothing.
///
/// Off a TV Back and Esc are 3G's: the `PopScope`'s `canPop` is `!over`.
///
/// ## Covered
///
/// An opaque route over the shell turns its ticker mode off, which pauses its
/// watch of the controller (flutter_riverpod's own): the controller's listens
/// go inactive, and the search's holder, unwatched, starts no waiting call
/// meanwhile (plan 3G, Ruling 3G-7). The screen tells the controller nothing
/// of it.
///
/// ## Layout
///
/// It is clear of the chrome by [ShellInsets], and of the system's bars by the
/// view's padding where no chrome is.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  /// The field's controller: the screen's, which a pick and the panel's fill
  /// write into.
  final _field = TextEditingController();

  /// The field's focus: the node of the bar's field, which the screen keeps,
  /// as it keeps the field's controller (Ruling 3G-9, M6), so what follows
  /// the field's focus, the panel under it (Task 3G-14), follows this node.
  final _focus = FocusNode(debugLabel: 'search-field');

  /// The key of the route the screen is on, which its focus is remembered
  /// by, as the screen's `RouteNote` hears it: the screen itself reads
  /// nothing of its route, so a page pushed over it and popped builds it not.
  Object? _routeKey;

  /// That route.
  ModalRoute<Object?>? _route;

  /// Whether the field's kept query is still to land through `restore`
  /// (Ruling 3G-67(2)): from a build that keeps one until the view state
  /// holds a query. Meanwhile a holder with none draws the still searching
  /// line.
  var _restoring = false;

  /// The generation of the query the screen last built, or null before its
  /// first build. A new one after that is a new run, and the route's focus
  /// memory is forgotten as the screen builds it (Ruling 3G-101).
  int? _seenGeneration;

  /// What the cards' bookmark adds run under ([BookmarkAdds]): cancelled
  /// as the screen goes, its adds no longer wanted (rule 11).
  final CallScope _adds = CallScope();

  /// What marks the field's box for the flyout ([_fieldBox]): its target is
  /// the bar's, round the field.
  final _anchor = LayerLink();

  /// The flyout's place in the page's overlay, while it shows.
  final _portal = OverlayPortalController();

  /// Whether the panel is open, so shows over the results while it holds a
  /// row. Before a query it is the body whatever this says. Never set on a
  /// TV ([_setOpen]).
  var _panelOpen = false;

  /// Whether the screen was last built on a TV: read where no build is, as
  /// in the focus listener, which may hear a change while the screen is
  /// going.
  var _onTv = false;

  /// Search's content on a TV, the band, the keyboard column and the results
  /// column, which its node holds: focus in it, never on the rail, is where
  /// Back may undo something (plan 3T, Ruling 3T-10). It takes no focus of
  /// its own, and no traversal stops on it.
  final _content = FocusNode(
    debugLabel: 'search-content',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Whether Back undoes something on a TV, so Search's `PopScope` holds it
  /// (plan 3T, Rulings 3T-10 and 3T-43): the field holds text or a query is
  /// held, and focus is in Search's content ([_content]). [_updateBack]
  /// keeps it from the focus listener, the field's text and the frame's
  /// query. The `PopScope` and the caption are each built from it by a
  /// builder of their own, so a key or a D-pad move that flips it builds
  /// those two again and never the screen's frame. Never true off a TV.
  final _undoes = ValueNotifier<bool>(false);

  /// Whether the frame last built held a query: [_updateBack]'s part of the
  /// state, which the frame reads anyway.
  var _held = false;

  /// Whether the grid's typing holds the panel on a TV (plan 3T, Ruling
  /// 3T-9), latched for each edit: true from a text that isn't the query
  /// while the panel holds a row and focus is in the keyboard column or the
  /// band, until the panel's text is the query again ([_heardLatch] and
  /// [_latchOnFocus]). The frame reads it.
  var _typing = false;

  /// Whether a check of `typing`'s start waits for the frame to end, focus
  /// having come back to the keyboard column or the band ([_latchOnFocus]).
  var _latchDue = false;

  /// Whether the Keyboard key's answer is being written and submitted
  /// ([_keyboard]): a text it submits at once starts no edit.
  var _answering = false;

  /// Whether the field had focus at the last change of focus.
  var _hadField = false;

  /// Whether the field's next taking of focus is the screen's own, from the
  /// panel at a pick, at Back or at Esc, which opens nothing.
  var _quiet = false;

  /// Whether the field lost focus to a route over Search, which hands it
  /// back as it closes: that taking of focus opens nothing (Ruling 3G-98(4)).
  /// It lasts only through the hand-back, going as focus next lands in Search
  /// on the field or off it, and at a tap in the field.
  var _handBack = false;

  /// How many of the results' own moves of focus hold the panel shut (Ruling
  /// 3G-120): each from the frame a stop of theirs went under focus until the
  /// move has acted ([_holdPanel]). Meanwhile the field taking focus opens
  /// nothing, whoever gave it: Flutter's landing, the kit's recovery or the
  /// move itself.
  var _moves = 0;

  /// Esc while the panel shows over the results: it closes the panel, and is
  /// heard before the page's own Back (`BackOnDismiss`), so focus in the field
  /// stays there (Ruling 3G-98(2)).
  late final _escCloses = CallbackAction<DismissIntent>(
    onInvoke: (_) {
      _closeByEsc();
      return null;
    },
  );

  /// How many confirms the panel's Clear has open: while one is, the panel
  /// stays open, whatever has focus and whatever is tapped.
  var _confirming = 0;

  /// The field's text as last heard, so a move of the caret is no typing.
  String _text = '';

  /// The results last built, kept so the panel that opens and closes over
  /// them builds them not again (Ruling 3G-66(2)).
  _Built? _built;

  /// Whether the Keyboard key's entry is open ([_keyboard]): a second press
  /// meanwhile does nothing, as on the field (`NfTextField`).
  var _asking = false;

  /// What hands a press of Down on a pill, and End from the letter grid, to
  /// the results' entry rule on a TV (Rulings 3G-83 and 3T-8): each results
  /// view built answers through it.
  final _sectionEntry = SearchSectionEntry();

  /// A key on the field, which its own node hears before the field's
  /// shortcuts, as the bar's `Focus` hears its other stops' keys. On a TV,
  /// Down from the field enters the letter grid under it, on its first key,
  /// a (plan 3T, Ruling 3T-8), and goes no further, so the bar's `Focus`
  /// never hears it; every other press is the engine's.
  KeyEventResult _fieldKey(FocusNode node, KeyEvent event) {
    if (!mounted ||
        context.nf.device != DeviceClass.tv ||
        !_pressOf(event, LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.ignored;
    }
    FocusEngine.of(context).requestEntry(_gridGroup);
    return KeyEventResult.handled;
  }

  /// A key on the bar on a TV, heard by the bar's `Focus` after the focused
  /// stop's own node (plan 3T, Rulings 3T-8 and 3T-13(b)):
  /// - Down from the field's × enters the letter grid, as the field's own
  ///   Down does;
  /// - Down from a pill goes to the panel's line nearest it while the panel
  ///   shows, else to the results' entry ([SearchSectionEntry.fromBar]), and
  ///   else on to the engine, which finds a message's primary below. While
  ///   the panel lies over the results holding no line, it goes on to the
  ///   engine at once: the results under it take no focus (Ruling 3T-9).
  ///
  /// The field's own Down never reaches it, so the results' entry hears a
  /// press once. Every other press is the engine's.
  KeyEventResult _barKey(FocusNode node, KeyEvent event) {
    if (!mounted || !_pressOf(event, LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.ignored;
    }
    final focused = FocusManager.instance.primaryFocus;
    final engine = FocusEngine.of(context);
    switch (stopIdOf(focused)) {
      case _clearStop:
        engine.requestEntry(_gridGroup);
        return KeyEventResult.handled;
      case _scopeStop || _providerStop:
        if (focused != null &&
            engine.requestEntryNear(
              searchPanelLinesGroup,
              from: focused,
              direction: TraversalDirection.down,
            )) {
          return KeyEventResult.handled;
        }
        if (_typedOver) return KeyEventResult.ignored;
        return _sectionEntry.fromBar(node, event);
      default:
        return KeyEventResult.ignored;
    }
  }

  /// The page's start as a side of the screen: Left left to right, Right
  /// right to left.
  TraversalDirection get _startSide =>
      Directionality.of(context) == TextDirection.ltr
      ? TraversalDirection.left
      : TraversalDirection.right;

  /// What a press does at an edge of the letter grid on a TV, [direction]
  /// its side of the screen (plan 3T, Ruling 3T-8):
  /// - Up from the top row goes to the field;
  /// - Down from the action row stays;
  /// - start from the start-most keys goes on to the rail: the groups around
  ///   the grid are asked;
  /// - end from the end-most keys is the results' entry ([_intoColumn]).
  bool _gridEdge(TraversalDirection direction) {
    final routeKey = _routeKey;
    if (!mounted || routeKey == null) return false;
    if (direction == TraversalDirection.up) {
      return FocusEngine.of(context).focusStop(routeKey, _fieldStop);
    }
    if (direction == TraversalDirection.down) return true;
    if (direction == _startSide) return false;
    return _intoColumn(direction);
  }

  /// End from the grid's end-most key, [direction] its side of the screen
  /// (plan 3T, Rulings 3T-8 and 3T-28): one chain, each step tried when the
  /// one before it moved nothing, an entry requested that waits for a card
  /// brought back counting as moved:
  /// 1. while the panel shows, its line nearest the key; while it lies over
  ///    the results holding no line, nothing more, as the results under it
  ///    take no focus (Ruling 3T-9);
  /// 2. else the results' entry, as Down from a pill makes it
  ///    ([SearchSectionEntry.enterFirstBand]): a chip's Retry, else the
  ///    check rows, else the first section with hits, on its remembered
  ///    card;
  /// 3. else what lies nearest the key in the results column, which then
  ///    offers a state's primary alone: Search all, Retry or Go to
  ///    Extensions;
  /// 4. else focus stays: nothing found under All, or every section still
  ///    searching with no chip and no check row.
  ///
  /// The press is used either way.
  bool _intoColumn(TraversalDirection direction) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null) return true;
    final engine = FocusEngine.of(context);
    if (engine.requestEntryNear(
          searchPanelLinesGroup,
          from: from,
          direction: direction,
        ) ||
        _typedOver ||
        _sectionEntry.enterFirstBand()) {
      return true;
    }
    engine.requestEntryNear(
      searchColumnGroup,
      from: from,
      direction: direction,
    );
    return true;
  }

  /// What a press does at an edge of the results column on a TV, the
  /// panel's in its place included, [direction] its side of the screen
  /// (plan 3T, Ruling 3T-8):
  /// - Up from the first band, the panel's top or a message's primary goes
  ///   to the pills, entered by their own rule, never the field;
  /// - start from a section's first card, a chip, a Verify, a check row or a
  ///   panel line goes to the grid's key at its height, never the rail.
  ///
  /// Its other edges are the groups' around, which keep focus where it is.
  bool _columnEdge(TraversalDirection direction) {
    if (!mounted) return false;
    final engine = FocusEngine.of(context);
    if (direction == TraversalDirection.up) {
      engine.requestEntry(searchPillsGroup);
      return true;
    }
    final from = FocusManager.instance.primaryFocus;
    return direction == _startSide &&
        from != null &&
        engine.requestEntryNear(_gridGroup, from: from, direction: direction);
  }

  @override
  void initState() {
    super.initState();
    // What another page has just searched for goes before the field's own.
    final handed = ref.read(searchHandoverProvider);
    final kept =
        handed ??
        PageStorage.maybeOf(context)
            ?.readState(context, identifier: _queryStorage);
    if (kept is String) _field.text = kept;
    _text = _field.text;
    _field.addListener(_textChanged);
    // The field's own node hears its keys first: a TV's read-only field turns
    // its arrows into moves of focus just above it (Ruling 3G-83).
    _focus.onKeyEvent = _fieldKey;
    FocusManager.instance.addListener(_focusChanged);
    // The kept query goes to the controller once the first frame is drawn
    // (Ruling 3G-19): no provider may change while the tree builds.
    if (kept is String && kept.trim().isNotEmpty) {
      _restoring = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (handed != null) _take(handed);
        _restore(kept);
      });
    } else if (_field.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (handed != null) _take(handed);
        _takeCursor();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _answerCall());
  }

  /// Puts the cursor in the field where whoever opened Search asked for it
  /// ([SearchFieldCall]), and nothing opens under it.
  void _answerCall() {
    if (!mounted || !ref.read(searchFieldCallProvider)) return;
    ref.read(searchFieldCallProvider.notifier).answered();
    _focusFieldQuietly();
  }

  /// On a computer, puts the cursor in the field as Search opens with nothing
  /// searched, so that a person types at once; nothing opens under it. Whether
  /// focus shows says nothing here: the click that opened Search hides it. Not
  /// under a page that covers Search already, as a title's link opens one.
  void _takeCursor() {
    if (!mounted ||
        context.nf.device != DeviceClass.desktop ||
        !FocusEngine.of(context).isShown(_route) ||
        ref.read(searchScreenControllerProvider).query.isNotEmpty) {
      return;
    }
    _focusFieldQuietly();
  }

  /// Hears the route the screen is on, and its key, from its `RouteNote`.
  void _noteRoute(ModalRoute<Object?>? route, Object routeKey) {
    _route = route;
    _routeKey = routeKey;
  }

  /// The key of the route the screen is on, as last heard.
  Object? _currentRouteKey() => _routeKey;

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    _field.removeListener(_textChanged);
    _adds.cancel();
    _field.dispose();
    _focus.dispose();
    _content.dispose();
    _undoes.dispose();
    super.dispose();
  }

  /// Keeps [query], which another page searched for ([SearchHandover]), as if
  /// it had been typed here: for the next return, and with its results entered
  /// fresh. An empty one is a new search, over which none comes back.
  void _take(String query) {
    if (!mounted) return;
    PageStorage.maybeOf(context)
        ?.writeState(context, query, identifier: _queryStorage);
    _forgetFocus();
    ref.read(searchHandoverProvider.notifier).taken();
  }

  /// Hands the field's kept [query] to the controller's `restore`, once the
  /// screen's first frame is drawn (Ruling 3G-19).
  ///
  /// Over a holder that holds no query, as after a drop while Search was
  /// away, `restore` runs it again, and a TV enters the new run fresh: the
  /// route's focus memory is forgotten here (Ruling 3G-105), before this
  /// screen builds the run, and again as it builds it (Ruling 3G-101). Under
  /// a page pushed over Search that build waits for the pop, and a second tab
  /// return before it disposes this screen unbuilt; the next finds the run
  /// held and forgets nothing, so on that path the forget here is the only
  /// one. It forgets on `restore`'s own answer that it ran, the one source
  /// (3G-15a's re-review 2), never on the view's query.
  ///
  /// Over a held query `restore` runs nothing, and the memory holds, so a TV
  /// comes back to its card (Ruling 3G-67(1)).
  void _restore(String query) {
    if (!mounted) return;
    if (ref.read(searchScreenControllerProvider.notifier).restore(query)) {
      _forgetFocus();
    }
  }

  /// Forgets the route's focus memory for a new run: the stop focused last
  /// and each group's, so a TV enters the new run's rails on their first
  /// card. A submit and a pick call it, `_restore` over a holder a drop
  /// emptied (Ruling 3G-105), and the build at a new generation (Ruling
  /// 3G-101). The memory is a plain map, so this marks nothing to build.
  void _forgetFocus() {
    final routeKey = _routeKey;
    if (routeKey != null) FocusMemory.of(context).forget(routeKey);
  }

  /// Searches [text], trimmed, unless it is blank, and keeps it as the
  /// committed query.
  ///
  /// The new query's rails start afresh: its results, keyed by its
  /// generation, keep their offsets in a storage of their own, and the page's
  /// focus memory is forgotten here, so a rail is entered on its first card,
  /// not on the card the last query's was left on. Within the query the
  /// memory holds.
  ///
  /// A submit closes the panel. The field lets go of focus at its action, as it
  /// should under a keyboard on the screen. With keys in use and none there it
  /// keeps it, as at Esc and at Back (Ruling 3G-99): else the next Down would
  /// come into the field from outside, and open the panel over the results,
  /// where it goes on into them now.
  void _submit(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    PageStorage.maybeOf(context)
        ?.writeState(context, query, identifier: _queryStorage);
    _forgetFocus();
    ref.read(searchScreenControllerProvider.notifier).submit(query);
    if (!_onTv &&
        _focus.hasFocus &&
        FocusManager.instance.highlightMode != FocusHighlightMode.touch &&
        View.of(context).viewInsets.bottom == 0) {
      _focus.requestFocus();
    }
    _setOpen(false);
  }

  /// Tells the controller of the field's new [text], which a key on a TV's
  /// letter grid wrote, the caret at its end, or the Keyboard key's answer:
  /// as the bar tells it of typing, and as a pick and a fill do (plan 3T,
  /// TF§3.2). The field shows its text. Of the typing, the screen's frame
  /// reads only `typing`, which the latch flips as an edit starts and as it
  /// ends (Ruling 3T-9), and the results read none.
  void _setText(String text) =>
      ref.read(searchScreenControllerProvider.notifier).setText(text);

  /// The letter grid's Keyboard key on a TV (Ruling 3T-11), for the scripts
  /// beyond the grid's: it asks the field's entry, `TvTextEntry.of`, the
  /// system keyboard's in the app, as OK on the field does, with the field's
  /// text, the search hint and the search action.
  ///
  /// The answer is the field's whole text, as the field's own confirm takes
  /// it (`NfTextField`): written into the field, the caret at its end, and
  /// told to the controller ([_setText]) when it changes the text; then
  /// submitted by [_submit], blank or not, which trims it. Back, which
  /// answers nothing, writes and searches nothing. A press while the entry
  /// is open does nothing. The answer, submitted at once, starts no edit,
  /// and so no `typing` ([_answering], Ruling 3T-9).
  ///
  /// Focus comes back to the key. The overlay hands it back once the frame
  /// the entry closed in is done, and the route, current again, then reads
  /// the stop focused last on it, the key, to land its first focus on at the
  /// end of the next frame (`InitialFocus`). A submit forgets that memory
  /// for the new run, so it waits for both frames: before them the route
  /// would read nothing and land on the field.
  Future<void> _keyboard() async {
    if (_asking) return;
    final l10n = AppLocalizations.of(context)!;
    final entry = TvTextEntry.of(context);
    _asking = true;
    final String? answer;
    try {
      answer = await entry.edit(
        context,
        initial: _field.text,
        hint: l10n.searchHint,
        textInputAction: TextInputAction.search,
      );
    } finally {
      _asking = false;
    }
    if (!mounted || answer == null) return;
    final text = answer;
    _answering = true;
    if (text != _field.text) {
      _field.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      _setText(text);
    }
    afterFrameFocus(() {
      if (!mounted) return;
      afterFrameFocus(() {
        _answering = false;
        if (mounted) _submit(text);
      }, requestFrame: true);
    }, requestFrame: true);
  }

  /// Runs [query], a recent or a suggestion the panel picked, and closes the
  /// panel.
  ///
  /// The field takes it first, the caret at its end, and the controller is
  /// told of it as a fill tells it, so the panel opened again is the field's.
  /// Then, as [_submit] does, it is kept as the committed query and the
  /// route's focus memory is forgotten, so a rail is entered on its first
  /// card; and last the controller's `pick` runs it, with the history's add.
  ///
  /// Focus on the panel's row goes to the field, which opens nothing: the
  /// row goes as the panel closes. A touch's pick, the field focused, lets go
  /// of the field, so the keyboard goes and the results show; a pick by a
  /// mouse or a key leaves focus in it.
  void _pick(String query) {
    _field.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    final controller = ref.read(searchScreenControllerProvider.notifier)
      ..setText(query);
    PageStorage.maybeOf(context)
        ?.writeState(context, query.trim(), identifier: _queryStorage);
    _forgetFocus();
    controller.pick(query);
    final manager = FocusManager.instance;
    if (inSearchPanel(manager.primaryFocus)) {
      _focusFieldQuietly();
    } else if (_focus.hasPrimaryFocus &&
        manager.highlightMode == FocusHighlightMode.touch) {
      _focus.unfocus();
    }
    _setOpen(false);
  }

  /// Back while the panel shows over the results: it closes, and focus on its
  /// rows goes to the field. Focus in the field lets go of it on a phone and
  /// a tablet while the person uses touch, the test a touch's pick makes
  /// ([_letGo]). With keys in use, focus stays in the field: keys bring up no
  /// keyboard, and Down goes on from the field into the results (Ruling
  /// 3G-99).
  void _closeByBack() {
    final manager = FocusManager.instance;
    if (inSearchPanel(manager.primaryFocus)) {
      _focusFieldQuietly();
    } else if (manager.highlightMode == FocusHighlightMode.touch) {
      _letGo();
    }
    _setOpen(false);
  }

  /// Back on a TV, which Search's `PopScope` held, as Back undoes something
  /// there ([_undoes]): the mode rung's ladder (plan 3T, Ruling 3T-10), run
  /// as the pop did not happen. Every Back comes to it as `popRoute`: a
  /// remote's, whose `goBack` key no widget takes, and Esc's, through the
  /// page's Back. An overlay over Search, the system keyboard's panel or a
  /// confirm, is popped before it.
  ///
  /// It runs only while focus is in Search's content ([_content], Ruling
  /// 3T-46). A pop that finds focus gone, as when a key that moved it to the
  /// rail and the pop are handled in one turn, before `canPop` is built
  /// again, does nothing: that Back is swallowed, and the next is the
  /// shell's.
  ///
  /// 1. **With the panel over held results** ([_typedOver]), it closes: the
  ///    field shows the query again, the caret at its end, and the
  ///    controller's `endEdit` is told, which ends `typing` (Ruling 3T-9), so
  ///    the results, built offstage meanwhile, show again as they were, at
  ///    their place. Focus on a line of the panel goes to the field; on a
  ///    key, a pill or the field it stays. It writes no history and asks
  ///    nothing: `endEdit` follows no suggestion, so TMDB is asked nothing
  ///    even with its client's memo emptied (Ruling 3T-45).
  /// 2. **Otherwise, with text or a query held,** it clears the search
  ///    (AA:172): focus on a stop that goes with it moves to the field first,
  ///    while on the field, a key or a pill it stays ([_staysAtClear]); the
  ///    field empties; `''` is kept as the query (`search-query`), so a tab
  ///    return hands `restore` nothing to run; the route's focus memory is
  ///    forgotten, so the next query is entered fresh; and the controller's
  ///    `clear` empties the panel's text and the holder, its calls cancelled
  ///    with every scope. It writes no history and asks nothing.
  /// 3. **Otherwise** nothing is left to undo: `canPop` is true then, and the
  ///    pop is the shell's, which comes not here.
  void _backOnTv() {
    if (!mounted || !_content.hasFocus) return;
    final query = ref.read(searchScreenControllerProvider).query;
    if (_typedOver) {
      _field.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
      ref.read(searchScreenControllerProvider.notifier).endEdit(query);
      if (inSearchPanel(FocusManager.instance.primaryFocus)) {
        _focusFieldQuietly();
      }
      return;
    }
    if (_field.text.isEmpty && query.isEmpty) return;
    if (!_staysAtClear(stopIdOf(FocusManager.instance.primaryFocus))) {
      _focusFieldQuietly();
    }
    _field.clear();
    PageStorage.maybeOf(context)
        ?.writeState(context, '', identifier: _queryStorage);
    _forgetFocus();
    ref.read(searchScreenControllerProvider.notifier).clear();
  }

  /// Whether focus on [stop] stays where it is as Back clears the search on
  /// a TV (Ruling 3T-10's rung 2): the field, a key of the letter grid or a
  /// pill, which the clear leaves standing, with the choice
  /// it keeps. Any other stop goes with what the clear empties, or may: the
  /// field's ×, a line of the panel, a card, a chip, a check row or a
  /// state's primary.
  bool _staysAtClear(String? stop) =>
      stop != null &&
      (stop == _fieldStop ||
          stop == _scopeStop ||
          stop == _providerStop ||
          stop.startsWith('$_gridGroup.'));

  /// Esc while the panel shows over the results: it closes, and focus on its
  /// rows goes to the field. Focus in the field stays there, on every device
  /// (Rulings 3G-18 and 3G-98(2)).
  void _closeByEsc() {
    if (inSearchPanel(FocusManager.instance.primaryFocus)) {
      _focusFieldQuietly();
    }
    _setOpen(false);
  }

  /// Lets go of the field on a phone and a tablet, while it has focus, so the
  /// keyboard goes and the results show (Ruling 3G-98(1)): at a tap outside,
  /// and at Back under touch (Ruling 3G-99). A route over Search that closes
  /// then gives the field nothing back. A desktop keeps focus where it is: a
  /// mouse lets go of the field by the platform's own rule, at a click
  /// outside it.
  void _letGo() {
    final device = context.nf.device;
    if (device != DeviceClass.phone && device != DeviceClass.tablet) return;
    if (_focus.hasPrimaryFocus) _focus.unfocus();
  }

  /// Moves focus to the field without opening the panel.
  void _focusFieldQuietly() {
    final routeKey = _routeKey;
    if (routeKey == null) return;
    if (!_focus.hasFocus) _quiet = true;
    if (!FocusEngine.of(context).focusStop(routeKey, _fieldStop)) {
      _quiet = false;
    }
  }

  /// Holds the panel shut while the results move focus themselves, as a stop
  /// of theirs went under focus (Ruling 3G-120): from the frame the stop
  /// goes, in the build that drops it, as Flutter's landing and the kit's
  /// recovery act before the move and either may land on the field. Gives
  /// what lets go of the hold, once the move has acted, whatever it picked;
  /// called again, it does nothing.
  VoidCallback _holdPanel() {
    _moves++;
    var held = true;
    return () {
      if (!held) return;
      held = false;
      _moves--;
    };
  }

  /// Focus moved, anywhere: the field taking it opens the panel, unless the
  /// screen moved it there itself, a route that closed handed it back, or the
  /// results' own move holds the panel shut ([_holdPanel]), and focus leaving
  /// the field and the panel both closes it (Ruling 3G-66(3)).
  ///
  /// The field losing focus to a route over Search marks the hand-back to
  /// come (Ruling 3G-98(4)). The mark holds while focus is on such a route,
  /// and goes as it lands in Search instead of on the field.
  ///
  /// On a TV, where nothing opens or closes the panel ([_setOpen]), focus
  /// back in the keyboard column or the band may start `typing`
  /// ([_latchOnFocus]), and focus coming into Search's content or leaving it
  /// for the rail may flip Back's value ([_updateBack]).
  void _focusChanged() {
    if (!mounted) return;
    if (_onTv) {
      _latchOnFocus();
      _updateBack();
    }
    final inField = _focus.hasFocus;
    final gained = inField && !_hadField;
    final lost = _hadField && !inField;
    _hadField = inField;
    if (gained) {
      final opens = !_quiet && !_handBack && _moves == 0;
      _quiet = false;
      _handBack = false;
      if (opens) _setOpen(true);
    } else if (!inField) {
      if (lost || _handBack) _handBack = _focusOnRouteOver();
      _left();
    }
  }

  /// Whether focus is on a route over Search's: in a navigator Search is in,
  /// on a route other than the one that holds Search, as a page over its own
  /// in the tab, or a title, a menu or a dialog the app's navigator shows
  /// over the shell.
  ///
  /// It reads the focus tree, where each route's scope is a child of its
  /// navigator's node: a route that takes focus has it from the frame of its
  /// push, a frame before the scopes of the routes under it are told. The
  /// nearest navigator that has focus answers. It takes no dependency.
  bool _focusOnRouteOver() {
    for (
      var navigator = context.findAncestorStateOfType<NavigatorState>();
      navigator != null;
      navigator = navigator.context.findAncestorStateOfType<NavigatorState>()
    ) {
      final node = navigator.focusNode;
      if (!node.hasFocus) continue;
      for (FocusNode? at = _focus; at != null; at = at.parent) {
        if (identical(at.parent, node)) return !at.hasFocus;
      }
      return false;
    }
    return false;
  }

  /// Closes the panel unless focus is in it, or its confirm is open.
  void _left() {
    if (!_panelOpen || _confirming > 0) return;
    if (inSearchPanel(FocusManager.instance.primaryFocus)) return;
    _setOpen(false);
  }

  /// The field's text changed, typed or written: the panel opens while the
  /// field has focus. On a TV, a text that comes or goes may flip Back's
  /// value ([_updateBack]).
  void _textChanged() {
    final text = _field.text;
    if (text == _text) return;
    _text = text;
    _updateBack();
    if (_focus.hasFocus) _setOpen(true);
  }

  /// Keeps Back's value on a TV, [_undoes] (plan 3T, Ruling 3T-10): whether
  /// the field holds text or a query is held ([_held]), and focus is in
  /// Search's content ([_content]), not on the rail. The focus listener, the
  /// field's listener and the build call it, as each of the three changes; a
  /// value it leaves as it was notifies nothing. Off a TV it does nothing.
  void _updateBack() {
    if (!_onTv) return;
    _undoes.value = _content.hasFocus && (_field.text.isNotEmpty || _held);
  }

  /// A tap outside the field and the panel: it closes, unless its confirm,
  /// which the tap is on, is open. The confirm is a route over the shell, and
  /// the tab's page stays its own navigator's current route, so the field's
  /// region hears a tap on the confirm as one outside it.
  ///
  /// A tap that closes it as it shows over the results lets go of the field
  /// on a phone and a tablet, as Back does ([_letGo]). With it not showing
  /// there, a tap changes nothing, and a touch leaves the field its focus, as
  /// Flutter has it.
  void _tappedOutside() {
    if (_confirming > 0) return;
    if (_shownOver(_frameOf(ref.read(searchScreenControllerProvider)))) {
      _letGo();
    }
    _setOpen(false);
  }

  /// A tap on the field or the panel: it opens again while the field has
  /// focus, as after Esc (Ruling 3G-96). The tap is the person's own, so a
  /// route's hand-back mark goes with it.
  void _tappedInside() {
    _handBack = false;
    if (_focus.hasFocus) _setOpen(true);
  }

  /// The panel's Clear opened its confirm: the panel stays open until it has
  /// closed.
  bool _confirmOpened(SearchPanelConfirmNotification notification) {
    _confirming++;
    unawaited(notification.closed.whenComplete(() => _confirming--));
    return true;
  }

  /// Opens or closes the panel over the results (Rulings 3G-18 and 3G-66).
  ///
  /// On a TV it does nothing (plan 3T, Ruling 3T-13(a)): the panel there
  /// never depends on it, but on `typing` (Ruling 3T-9), so focus landing on
  /// the field, as a jump's does on its way, builds the screen not at all.
  void _setOpen(bool open) {
    if (_onTv || _panelOpen == open || !mounted) return;
    setState(() => _panelOpen = open);
  }

  /// Whether the panel lies over the results on a TV: after a query, while
  /// `typing` holds (Ruling 3T-9). The results under it take no focus.
  bool get _typedOver =>
      _typing && _afterQuery(ref.read(searchScreenControllerProvider).phase);

  /// Whether focus is where the grid's typing may start `typing` on a TV
  /// (Ruling 3T-9): on a key of the letter grid, in the keyboard column, or
  /// on a stop of the band, the field, its × or a pill. Not while the
  /// results move focus themselves ([_holdPanel]), whose landings may pass
  /// through the field, nor while the Keyboard key's answer is written and
  /// submitted ([_answering]).
  bool _focusTypes() {
    if (_moves > 0 || _answering) return false;
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    return stop != null &&
        (stop.startsWith('$_gridGroup.') ||
            stop == _fieldStop ||
            stop == _clearStop ||
            stop == _scopeStop ||
            stop == _providerStop);
  }

  /// Hears the latch's part of the state on a TV ([_latchOf], Ruling 3T-9):
  /// the panel's text back at the query ends `typing`; `typing`'s start,
  /// heard while focus is in the keyboard column or the band, starts it. A
  /// start heard while focus is elsewhere, as rows that come while it is in
  /// the results, waits for focus to come back ([_latchOnFocus]).
  void _heardLatch(_Latch latch) {
    if (latch.ends) {
      _setTyping(false);
    } else if (latch.starts && _focusTypes()) {
      _setTyping(true);
    }
  }

  /// Focus moved on a TV: back in the keyboard column or the band while
  /// `typing`'s start holds, as after rows came while it was in the results,
  /// `typing` starts once the frame is done and focus is still there, so a
  /// landing on the way to another stop starts nothing (Ruling 3T-9).
  void _latchOnFocus() {
    if (_typing || _latchDue || !_focusTypes() || !_startsNow()) return;
    _latchDue = true;
    afterFrameFocus(() {
      _latchDue = false;
      if (mounted && !_typing && _focusTypes() && _startsNow()) {
        _setTyping(true);
      }
    }, requestFrame: true);
  }

  /// Whether `typing`'s start holds now ([searchTypingOf]).
  bool _startsNow() => searchTypingOf(ref.read(searchScreenControllerProvider));

  /// Sets `typing`, which the frame reads (Ruling 3T-9).
  void _setTyping(bool typing) {
    if (_typing == typing || !mounted) return;
    setState(() => _typing = typing);
  }

  /// Whether the panel shows over [frame]'s results: after a query, while it
  /// is open and holds a row, and never on a TV (Rulings 3G-18 and 3G-66).
  bool _shownOver(_Frame frame) =>
      _afterQuery(frame.phase) &&
      _panelOpen &&
      frame.rows &&
      context.nf.device != DeviceClass.tv;

  /// Opens [seed]'s title page, which starts with what its card showed (plan
  /// 4A, contract 4).
  void _open(TitleSeed seed) {
    ref.read(titleSeedsProvider).put(seed);
    unawaited(ref.read(appNavigatorProvider).openTitle(seed.item.target));
  }

  void _retry(String sectionId) =>
      ref.read(searchScreenControllerProvider.notifier).retry(sectionId);

  void _openExtensions() =>
      ref.read(appNavigatorProvider).openSettings(SettingsPage.extensions);

  /// Goes to where what is off is switched on again.
  void _openSwitches() => ref
      .read(appNavigatorProvider)
      .openSettings(
        ref.read(searchableProvidersProvider).value?.switchesPage() ??
            SettingsPage.extensions,
      );

  /// Whether focus shows, and is in this screen: where the kit's recovery
  /// acts, and so where the results move focus on after it ([focusShowsIn]).
  bool _followsFocus() => focusShowsIn<_SearchScreenState>(this);

  /// The results for [frame]'s query and choice, [width] wide and laid out in
  /// [padding]: the ones last built while those are the same, so the panel that
  /// opens and closes over them builds them not again (Ruling 3G-66(2)).
  Widget _resultsOf(
    _Frame frame,
    EdgeInsetsDirectional padding, {
    required double width,
  }) {
    final built = _built;
    if (built != null &&
        built.generation == frame.generation &&
        built.choice == frame.choice &&
        built.width == width &&
        built.padding == padding) {
      return built.view;
    }
    final view = KeyedSubtree(
      // Each query's results, and each choice's, are a list of their own.
      key: ValueKey<(int, SearchChoice)>((frame.generation, frame.choice)),
      child: frame.choice.only == null
          ? SearchResultsView(
              generation: frame.generation,
              choice: frame.choice,
              width: width,
              padding: padding,
              onOpen: _open,
              onRetry: _retry,
              onSubmit: _submit,
              followsFocus: _followsFocus,
              holdPanel: _holdPanel,
              routeKey: _currentRouteKey,
              sectionEntry: _sectionEntry,
            )
          : SearchOneView(
              generation: frame.generation,
              choice: frame.choice,
              width: width,
              padding: padding,
              onOpen: _open,
              onRetry: _retry,
              onSubmit: _submit,
              followsFocus: _followsFocus,
              holdPanel: _holdPanel,
              routeKey: _currentRouteKey,
              sectionEntry: _sectionEntry,
            ),
    );
    _built = (
      generation: frame.generation,
      choice: frame.choice,
      width: width,
      padding: padding,
      view: view,
    );
    return view;
  }

  /// The field's box, which the flyout is placed from: the box of the bar's
  /// target on [_anchor], round the field. Null while the field is not built.
  RenderBox? _fieldBox() {
    RenderBox? box;
    _focus.context?.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is! CompositedTransformTarget ||
          !identical(widget.link, _anchor)) {
        return true;
      }
      box = element.renderObject as RenderBox?;
      return false;
    });
    return box;
  }

  /// The flyout, 8 dp under the field from its start and as wide as it, in
  /// the overlay that [info] tells of, over a page whose bottom inset is
  /// [bottom]: at most what is left of the page under the field, which ends
  /// above the pills' line when the bar takes two.
  ///
  /// It is placed from the field's box, measured where this frame lays it, in
  /// the overlay's space, which [context]'s box shares (Ruling 3G-100). The
  /// overlay lays the flyout out after the bar, and again in a frame where
  /// the bar's place in it moves, and the screen builds it again as the
  /// choice, the bar's pills, the text's scale and the window change. No
  /// `CompositedTransformFollower` places it: a tooltip in it lays itself out
  /// from its paint transform, which a follower's layer leaves unknown until
  /// it composites.
  ///
  /// Without the field's box, it is placed from the bar's bottom less its
  /// padding, across the page, which leaves no more room than the field's
  /// would.
  Widget _flyoutOf(
    BuildContext context,
    OverlayChildLayoutInfo info,
    double bottom,
  ) {
    final spacing = context.nf.spacing;
    final field = _fieldBox();
    final overlay = context.findRenderObject();
    final Rect box;
    if (field != null && field.hasSize && overlay != null) {
      box = MatrixUtils.transformRect(
        field.getTransformTo(overlay),
        Offset.zero & field.size,
      );
    } else {
      final under = MatrixUtils.transformPoint(
        info.childPaintTransform,
        Offset.zero,
      );
      box = Rect.fromLTWH(
        under.dx,
        under.dy - _airOf(context),
        info.childSize.width,
        0,
      );
    }
    final top = box.bottom + spacing.s8;
    final room = info.overlaySize.height - top - bottom - spacing.s16;
    // The overlay lays its child out as a stack does.
    return Positioned(
      left: box.left,
      top: top,
      width: box.width,
      child: SearchPanelFlyout(
        maxHeight: math.max(0, room),
        child: SearchPanel(field: _field, onPick: _pick),
      ),
    );
  }

  /// The room over the field and under the bar's last line off a TV: 16 dp under
  /// the shell's pill, and over the bottom pill what puts the field in the middle
  /// of the bar that every page has at its top.
  static double _airOf(BuildContext context) {
    final sizes = context.nf.sizes;
    final chrome = FormFactor.of(context).navChrome;
    return chrome == NavChrome.bottomPill
        ? sizes.barMiddle(chrome) - sizes.searchField / 2
        : context.nf.spacing.s16;
  }

  /// A gutter at the sides for the messages and the panel, in [padding]: a
  /// rail keeps its own gutter.
  EdgeInsetsDirectional _messageIn(EdgeInsetsDirectional padding) {
    final spacing = context.nf.spacing;
    return EdgeInsetsDirectional.fromSTEB(
      padding.start + spacing.gutter,
      padding.top,
      padding.end + spacing.gutter,
      padding.bottom,
    );
  }

  /// What shows under the bar for [frame], laid out in [padding], the
  /// results' own insets: off a TV clear of the chrome and the bars at the
  /// sides and at the bottom; on a [tv] U3's results column's (Ruling
  /// 3T-14). The panel shows over the results [inPlace] on a phone, as the
  /// [flyout] on a tablet and a desktop, and in U3's panel slot on a TV while
  /// [typedOver] (Ruling 3T-9). [width] is the body's, [padding] included.
  Widget _bodyIn(
    EdgeInsetsDirectional padding, {
    required double width,
    required _Frame frame,
    required bool tv,
    required bool inPlace,
    required bool flyout,
    required bool typedOver,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final message = _messageIn(padding);

    // The panel as a page of its own: before a query, and in place of the
    // results on a phone. On a TV U3 lays it over the results column,
    // outside the results' group (`panelIn`, in [build]).
    final panel = SingleChildScrollView(
      primary: false,
      padding: message,
      child: SearchPanel(field: _field, onPick: _pick),
    );

    // "Search your providers": before a query, while the panel shows not.
    final idleMessage = PlainMessage(
      icon: NfIcons.search,
      title: l10n.searchIdleTitle,
      padding: message,
      claimFocus: false,
    );

    // The still searching line, with no spinner: while the providers to
    // search are not listed yet, and while the field keeps a query that
    // `restore` is still to run again over a holder with none, in place of
    // the idle body and the panel (Ruling 3G-67(2)).
    final searchingLine = PlainMessage(
      icon: NfIcons.search,
      title: l10n.loading,
      padding: message,
    );
    return switch (frame.phase) {
      SearchPhase.idle when _restoring => searchingLine,
      // On a TV the panel lies over the column, in U3's panel slot, and the
      // idle message shows while it doesn't (Ruling 3T-9).
      SearchPhase.idle when tv => _IdlePart(
        typing: _typing,
        panel: false,
        child: idleMessage,
      ),
      SearchPhase.idle when frame.rows => panel,
      SearchPhase.idle => idleMessage,
      SearchPhase.noExtensions => PlainMessage(
        icon: NfIcons.puzzle,
        title: l10n.searchNoExtensions,
        primary: NfAction(
          label: l10n.goToExtensions,
          onPressed: _openExtensions,
          stopId: _extensionsStop,
        ),
        padding: message,
        claimFocus: false,
      ),
      SearchPhase.allOff => PlainMessage(
        icon: NfIcons.puzzle,
        title: l10n.providersAllOff,
        body: l10n.providersAllOffBody,
        primary: NfAction(
          label: l10n.goToExtensions,
          onPressed: _openSwitches,
          stopId: _extensionsStop,
        ),
        padding: message,
        claimFocus: false,
      ),
      SearchPhase.safeStart => PlainMessage(
        icon: NfIcons.puzzle,
        title: l10n.extensionsOffThisLaunch,
        padding: message,
        claimFocus: false,
      ),
      SearchPhase.searching ||
      SearchPhase.done ||
      SearchPhase.none ||
      SearchPhase.failed ||
      SearchPhase.offline => Stack(
        fit: StackFit.expand,
        children: [
          // Under the panel on a phone and on a TV they stay built,
          // offstage, their tickers off and taking no focus; under the
          // flyout they show and take no focus.
          Visibility(
            visible: !inPlace && !typedOver,
            maintainState: true,
            child: ExcludeFocus(
              excluding: flyout,
              child: frame.phase == SearchPhase.searching && !frame.listed
                  // The providers to search are not listed yet.
                  ? searchingLine
                  : _resultsOf(frame, padding, width: width),
            ),
          ),
          if (inPlace) panel,
        ],
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final device = context.nf.device;
    final tv = device == DeviceClass.tv;
    _onTv = tv;
    final frame = ref.watch(
      searchScreenControllerProvider.select(tv ? _tvFrameOf : _frameOf),
    );
    // On a TV `typing`'s latch hears the state (Ruling 3T-9), weakly, so the
    // frame's own watch alone keeps the controller watched, and a covering
    // page pauses it (Covered, above).
    if (tv) {
      ref.listen(
        searchScreenControllerProvider.select(_latchOf),
        (_, latch) => _heardLatch(latch),
        weak: true,
      );
    }
    // Asked for while Search shows; the first frame answers what was asked for
    // before.
    ref.listen(searchFieldCallProvider, (_, isAsked) {
      if (isAsked) _answerCall();
    });
    // A new run since the last build (Ruling 3G-101): `restore`'s or the
    // controller's owed one over a holder a drop emptied, or a submit's. The
    // memory is forgotten here, before the entry below reads it, so a TV
    // enters the new run fresh. The first build forgets nothing, as a tab
    // return over a held query keeps its card, and a new choice keeps the
    // generation. `_restore` forgets too (Ruling 3G-105), for the run of
    // `restore`'s that a screen disposed under a page never builds.
    final seen = _seenGeneration;
    _seenGeneration = frame.generation;
    if (seen != null && seen != frame.generation) _forgetFocus();
    // The kept query's run has landed once the view state holds a query.
    if (_restoring && frame.query.isNotEmpty) _restoring = false;
    // Back's value on a TV reads whether a query is held, which the frame
    // reads anyway (Ruling 3T-10). A flip builds the `PopScope` and the
    // caption below again, each apart from the frame (Ruling 3T-43).
    _held = frame.query.isNotEmpty;
    _updateBack();
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    final insets = ShellInsets.of(context);
    // The view's padding, not the media's (1E Ruling 31): where the chrome
    // takes an edge, its insets hold the bar beside it already.
    final safe = MediaQuery.viewPaddingOf(context);
    // The page's sides, worked out once (Task 3F-13c).
    final sides = ShellInsets.sidesOf(context);
    final start = sides.start;
    final end = sides.end;
    final top = math.max(insets.top, safe.top);
    final bottom = math.max(insets.bottom, safe.bottom);
    // On a phone held sideways the bar and what is under it take the pill's
    // room while the pill is out of the way.
    final rise = FormFactor.of(context).navChrome == NavChrome.landscapeTopPill
        ? top - safe.top
        : 0.0;
    // How wide what shows under the bar is: the window, its insets the
    // body's own, but on a TV, whose page is clear of them round it all.
    final width = MediaQuery.sizeOf(context).width - (tv ? start + end : 0);

    // After a query, the panel shows over the results while it is open and
    // holds a row: on a phone in their place, on a tablet and a desktop as
    // the flyout (Rulings 3G-18 and 3G-66); on a TV in their place while
    // `typing` holds, in U3's panel slot (Ruling 3T-9).
    final over = _shownOver(frame);
    final inPlace = over && device == DeviceClass.phone;
    final flyout = over && !inPlace;
    final typedOver = tv && _typing && _afterQuery(frame.phase);

    // On a TV, Down from the field's × enters the grid, and Down from a pill
    // is the panel's nearest line or the results' entry rule's (Rulings
    // 3G-83, 3G-108 and 3T-8); every other press is the engine's. A TV's bar
    // is U3's band, which U3 places (Ruling 3T-2); elsewhere it is clear of
    // the chrome and the bars, with a gutter at the sides.
    final queryBar = SearchQueryBar(
      field: _field,
      focus: _focus,
      onSubmit: _submit,
      anchor: _anchor,
      flyoutOpen: flyout,
      onTapOutside: _tappedOutside,
      onTapInside: _tappedInside,
    );
    final bar = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: tv ? _barKey : null,
      child: tv
          ? queryBar
          : Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                start + spacing.gutter,
                top + _airOf(context),
                end + spacing.gutter,
                _airOf(context),
              ),
              child: queryBar,
            ),
    );
    // A portal let go of hands its showing back: the next one is shown anew.
    if (flyout && !_portal.isShowing) _portal.show();

    // The panel in U3's results column on a TV: before a query, while
    // `typing` holds or it holds a row, and after one while `typing` holds
    // (Ruling 3T-9). Over the column's body, outside the results' group, its
    // edges the column's (Ruling 3T-8).
    Widget panelIn(EdgeInsetsDirectional padding) => SingleChildScrollView(
      primary: false,
      padding: _messageIn(padding),
      child: SearchPanel(field: _field, onPick: _pick, onEdge: _columnEdge),
    );

    // On a TV, U3 in the page's content box (plan 3T, Ruling 3T-2): the band,
    // the keyboard column, where the letter grid writes the field, and the
    // results column. Elsewhere the bar over what shows under it.
    final Widget page;
    if (tv) {
      // Before a query the panel's part reads the rows itself, so the frame
      // reads none of them ([_IdlePart]).
      final idle = frame.phase == SearchPhase.idle && !_restoring;
      // Search's content, whose node tells Back's value whether focus is in
      // it, never on the rail (Ruling 3T-10).
      page = Focus(
        focusNode: _content,
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(start, top, end, bottom),
          child: SearchU3(
            bar: bar,
            // The grid types into the field's controller, key by key, and
            // the controller is told; its Search is the screen's submit, and
            // its Keyboard key the field's entry (Rulings 3T-3 and 3T-11).
            // Its edges are U3's order's (Ruling 3T-8).
            grid: NfLetterGrid(
              id: _gridGroup,
              controller: _field,
              labels: letterGridLabels(l10n),
              onChanged: _setText,
              onSubmit: _submit,
              onKeyboard: () => unawaited(_keyboard()),
              onEdge: _gridEdge,
            ),
            // "Back clears the search", on its kept line: shown exactly
            // while Back would clear the search, so while Back's value holds
            // and the panel lies not over held results, which Back would
            // close (Ruling 3T-10). Its builder alone hears the value, so a
            // flip builds it and not the frame, which builds again as
            // `typing` flips anyway (Ruling 3T-43).
            caption: ValueListenableBuilder<bool>(
              valueListenable: _undoes,
              builder: (context, undoes, caption) =>
                  Visibility(visible: undoes && !typedOver, child: caption!),
              // U3 draws it in the caption's type.
              child: Text(
                l10n.searchBackClears,
                strutStyle: lineStrut(context.nf.typography.caption),
              ),
            ),
            results: (padding) => _bodyIn(
              padding,
              width: width,
              frame: frame,
              tv: tv,
              inPlace: inPlace,
              flyout: flyout,
              typedOver: typedOver,
            ),
            onColumnEdge: _columnEdge,
            panel: idle
                ? (padding) => _IdlePart(
                    typing: _typing,
                    panel: true,
                    child: panelIn(padding),
                  )
                : typedOver
                ? panelIn
                : null,
          ),
        ),
      );
    } else {
      page = RisesWithShellPill(
        by: rise,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            bar,
            // The flyout's place in the page's overlay, there only while it
            // shows: no layout of it is owed at rest. The flyout is placed from
            // the field's box.
            if (flyout)
              OverlayPortal.overlayChildLayoutBuilder(
                controller: _portal,
                overlayChildBuilder: (context, info) =>
                    _flyoutOf(context, info, bottom),
                child: const SizedBox(height: 0),
              )
            else
              const SizedBox.shrink(),
            Expanded(
              child: _bodyIn(
                EdgeInsetsDirectional.only(
                  start: start,
                  // 16 dp from the bar's last line, less what the bar has under it.
                  top: spacing.s16 - _airOf(context),
                  end: end,
                  bottom: bottom + spacing.s24 + rise,
                ),
                width: width,
                frame: frame,
                tv: tv,
                inPlace: inPlace,
                flyout: flyout,
                typedOver: typedOver,
              ),
            ),
          ],
        ),
      );
    }

    // The route is heard through the note, which alone depends on it (Ruling
    // 3G-19). The cards' adds outlive the sections the list lets go, and
    // toast through the screen (Ruling 3E-46). First focus is the entry's
    // ([_SearchEntry]). Off a TV, while the panel shows over the results,
    // Back closes it before the shell sees it (Ruling 3G-66(4)), and so does
    // Esc, before the page's Back hears it (Ruling 3G-98(2)): at rest the
    // page's Back is next in line, as no action of the screen's stands in
    // its way. On a TV the `PopScope` is the mode rung (Ruling 3T-10): it
    // holds Back while Back undoes something ([_undoes]), and its ladder runs
    // ([_backOnTv]); Esc reaches it as the page's Back. Its builder alone
    // hears that value, the page passed through it built, so a flip builds
    // the `PopScope` again and never the frame (Ruling 3T-43).
    return RouteNote(
      onRoute: _noteRoute,
      child: ValueListenableBuilder<bool>(
        valueListenable: _undoes,
        builder: (context, undoes, content) => PopScope(
          canPop: tv ? !undoes : !over,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (tv) {
              _backOnTv();
            } else {
              _closeByBack();
            }
          },
          child: content!,
        ),
        child: NotificationListener<SearchPanelConfirmNotification>(
          onNotification: _confirmOpened,
          child: BookmarkAdds(
            scope: _adds,
            host: context,
            child: _SearchEntry(
              routeKey: _currentRouteKey,
              child: Actions(
                actions: over
                    ? <Type, Action<Intent>>{DismissIntent: _escCloses}
                    : const <Type, Action<Intent>>{},
                child: page,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A part of a TV's idle body before a query (plan 3T, Ruling 3T-9, amended
/// by Ruling 3T-41): [child], the panel over the results column, or the idle
/// message in it, shown by whether the panel shows. The panel shows while
/// [typing] holds, whatever it holds, so a key never swaps it to the idle
/// message; and else while it holds a row, which this part reads through
/// `select` while [typing] does not hold, so the screen's frame reads none of
/// it.
class _IdlePart extends ConsumerWidget {
  const _IdlePart({
    required this.typing,
    required this.panel,
    required this.child,
  });

  /// Whether the grid's typing holds the panel.
  final bool typing;

  /// Whether [child] is the panel, shown while the panel shows; else the idle
  /// message, shown while it doesn't.
  final bool panel;

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shows =
        typing || ref.watch(searchScreenControllerProvider.select(_rowsOf));
    return shows == panel ? child : const SizedBox.shrink();
  }
}

/// The screen's first focus (plan 3T, Ruling 3T-8, which amends Rulings
/// 3G-19 and 3G-65(6) on a TV): on a TV the stop the route's entry lands on
/// ([_entryOf]), the field on a fresh entry and the return's stop on a tab
/// return; off a TV the field, which nothing gives focus to but a computer
/// ([_SearchScreenState._takeCursor]).
///
/// The entry is decided once, as the screen is first built with its route's
/// key: the screen is built anew for each tab return, and a state that comes
/// late takes nothing. The engine's entry lands on the stop focused last on
/// the route while it is built, the route's `InitialFocus` and the shell's
/// alike; so where the return's stop is another, the memory is told first
/// that the route was left on it ([_landOn]), as the stop focused last.
///
/// A View all tile may have gone all the same, as only its row knows whether
/// its titles fit. So once the row is laid out, the section's first card takes
/// its place where it has ([searchTileStandIn]).
///
/// The memory is read through the key the screen's `RouteNote` heard
/// ([routeKey]), never through the route, so a page pushed over Search and
/// popped builds this not: its pop lands on the stop it was opened from.
class _SearchEntry extends ConsumerStatefulWidget {
  const _SearchEntry({required this.routeKey, required this.child});

  /// The key of the route the screen is on, as the screen last heard it.
  final Object? Function() routeKey;

  final Widget child;

  @override
  ConsumerState<_SearchEntry> createState() => _SearchEntryState();
}

class _SearchEntryState extends ConsumerState<_SearchEntry> {
  /// The stop a TV's entry lands on, decided at the first build that knows
  /// the route's key; null until then, and off a TV.
  String? _stop;

  @override
  Widget build(BuildContext context) {
    if (context.nf.device != DeviceClass.tv) {
      return InitialFocus(stopId: _fieldStop, child: widget.child);
    }
    final stop = _stop ??= _decide();
    return InitialFocus(stopId: stop ?? _fieldStop, child: widget.child);
  }

  /// The stop the route's entry lands on ([_entryOf]), by the state and the
  /// memory as the screen is built, told to the memory as the stop focused
  /// last ([_landOn]); null while the route's key is not heard yet. Read,
  /// not watched: the entry is decided once.
  String? _decide() {
    final key = widget.routeKey();
    if (key == null) return null;
    final memory = FocusMemory.of(context);
    final last = memory.lastFocused(key);
    final stop = ref.read(searchFieldCallProvider)
        ? _fieldStop
        : _entryOf(
            ref.read(searchScreenControllerProvider),
            column: memory.lastStop(key, searchColumnGroup),
            last: last,
          );
    if (last == null) return stop;
    if (last != stop) _landOn(memory, key, last, stop);
    if (searchTileStandIn(stop) case final card?) _landOnTile(key, stop, card);
    return stop;
  }

  /// Lands on the View all tile [tile], or on the section's first card where the
  /// row has no tile now.
  ///
  /// A row that was left at its end, and holds fewer titles now, is there with
  /// neither for a frame or more, until it has found its place again: the
  /// entry stands on the field so long. A key in between ends the wait.
  void _landOnTile(Object key, String tile, String card) {
    final engine = FocusEngine.of(context);
    final keyDowns = engine.keyDowns;
    var frames = 0;
    void land() {
      if (!mounted || engine.keyDowns != keyDowns) return;
      if (engine.focusStop(key, tile) || engine.focusStop(key, card)) return;
      if (++frames < _framesToLand) afterFrameFocus(land, requestFrame: true);
    }

    afterFrameFocus(land);
  }

  static const _framesToLand = 10;
}

/// Tells [memory] that the route [key] was left on [stop], where it was left
/// on [last], so the engine's entry lands there: the route's `InitialFocus`
/// and the shell's entry into its content both land on the stop focused
/// last on the route while it is built (`FocusMemory.lastFocused`). Each
/// group of Search's that kept [last] as its own keeps it: those a press
/// enters by their memory, and the results column's, which the next return
/// reads. A plain map's change, which marks nothing to build.
void _landOn(FocusMemory memory, Object key, String last, String stop) {
  final kept = [
    for (final group in _rememberingGroups)
      if (memory.lastStop(key, group) == last)
        (group: group, order: memory.lastOrder(key, group)),
  ];
  memory.replaceStop(key, last, stop);
  for (final (:group, :order) in kept) {
    memory.remember(key, group, last, order: order);
  }
}

/// The groups of Search's on a TV whose memory a return keeps as it was
/// ([_landOn]): the bar's and its pills', the grid's, the chips', the check
/// rows', the results column's, and the panel's and its lines'.
const List<String> _rememberingGroups = [
  searchBarGroup,
  searchPillsGroup,
  _gridGroup,
  searchChipsGroup,
  searchChecksGroup,
  searchColumnGroup,
  searchPanelGroup,
  searchPanelLinesGroup,
];
