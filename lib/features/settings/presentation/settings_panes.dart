import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        NfContext,
        NfPageHeader,
        NfTokens,
        afterFrameFocus;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/settings/presentation/settings_list.dart';
import 'package:skystream/features/settings/presentation/settings_note.dart';
import 'package:skystream/features/settings/presentation/settings_page_header.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_pane_rules.dart';
import 'package:skystream/features/settings/presentation/settings_scope_of.dart';
import 'package:skystream/features/settings/presentation/settings_search_field.dart';
import 'package:skystream/features/settings/presentation/settings_section_list.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How long after the last key the page of the section that has the focus shows.
/// A key that is held builds one at most, that of the section it waits on before
/// it repeats (400 ms on Android). From then on it passes every section and
/// builds none.
const Duration settingsRest = Duration(milliseconds: 150);

/// Settings with two panes: the list of the sections, and the page of one of
/// them beside it (plan 6A, Task 6A-7).
///
/// Both are one page of the app, the tab's own, so the pill stays on show and a
/// place is in the location's query (R1). [settingsShownPlace] says which page
/// is beside the list (R4), out of three things:
/// - **the place**, which the location names and this widget is given;
/// - **the rest**, the section the keys rest on while it isn't the place's. It
///   starts [settingsRest] after the last key, wherever that was pressed: a TV's
///   remote may leave the list for the rail and come back sooner. Focus that
///   comes to a section without a key starts none. Walking the list writes no
///   location and closes no page;
/// - **the section shown last**, for a location that names none.
///
/// ## What makes a section the place
///
/// A click or a tap on it, and whatever brings a person into its page: → and OK
/// in the list, Tab, or a press on the page. So whoever works on a page is at
/// its place, and finds it again when the window turns to one pane. A click on
/// the section whose page is on show closes the page that is open in it; with
/// keys one goes into that page.
///
/// The page shows at once and the location follows, so nothing else is drawn in
/// between.
///
/// ## On a TV
///
/// It is the same, with a remote for the keys. "Settings" stands over the list,
/// and the page's name is its first caption ([SettingsPageView]), so nothing on
/// the page but its rows takes the focus. As the tab opens the shell puts the
/// focus on the section whose page shows, or where it was left.
///
/// ## The focus
///
/// The list is the group [settingsListGroup], and the page the group of its
/// place, as in one pane. Keys that come to the list from outside begin on the
/// section whose page shows ([SettingsSectionList]). → goes into the page, to the
/// row that was left last there; ← goes from it to the page's section, by its
/// name and not by where it lies. A page that opens takes the focus while the
/// focus shows. After a tap or a click it waits, unseen, on the page's Back, or on
/// the row that was clicked when the page opened beside that one.
///
/// ## Back
///
/// [SettingsBack] says what it does, and it is the shell's `BackLevel.pane`. The
/// route hears at once whose Back it is, as the focus moves or stops showing
/// ([_BackScope]), and neither pane is built again for it.
///
/// ## What it keeps
///
/// The rest and the section shown last are in the storage of the tab's page,
/// since a tab that isn't on show is unmounted. A place that has changed
/// meanwhile, by a link, goes before both, and one pane forgets the rest
/// ([forgetRest]). Where each page is scrolled to is in the [note]: a section's
/// own page keeps it while another shows, and a page that Back closes doesn't. A
/// page that draws itself is built when it is shown, and goes when another is.
class SettingsPanes extends ConsumerStatefulWidget {
  /// The sections of [tree], and beside them the page at [place].
  const SettingsPanes({
    super.key,
    required this.tree,
    required this.place,
    required this.onGo,
    required this.note,
    this.onSearch,
  });

  /// All of Settings.
  final SettingsTree tree;

  /// The place the location names, or null when it names none.
  final SettingsPlace? place;

  /// Goes to a place.
  final ValueChanged<SettingsPlace> onGo;

  /// What the app leaves when it opens a page of Settings from elsewhere.
  final SettingsNote note;

  /// Opens the search, whose button stands over the list then. Null for none, as
  /// on a TV.
  final VoidCallback? onSearch;

  static const Object _storageId = 'settings-panes';

  /// How wide the page at [place] of [tree], or the list for null, may be on
  /// [device], whatever the window has.
  static double mostOf(
    SettingsTree tree,
    SettingsPlace? place,
    DeviceClass device,
  ) {
    final sizes = _PaneSizes.of(device);
    return place != null && (tree.find(place)?.wide ?? false)
        ? sizes.wide
        : sizes.page;
  }

  /// Whether the page at [place], or one of its own at a place in it, stands
  /// beside what else is on it where a page has [room] at the most
  /// ([SettingsPageSpec.beside]).
  static bool isInTwo(
    SettingsTree tree,
    SettingsPlace place,
    DeviceClass device, {
    required double room,
  }) {
    final beside = tree.find(place)?.beside;
    final part = tree.partAt(place);
    if (beside == null ||
        device == DeviceClass.tv ||
        (part == null ? place : place.parent!).parent != null) {
      return false;
    }
    return beside(math.min(room, mostOf(tree, place, device)));
  }

  /// Forgets the section the keys rested on. With one pane they rest on none, and
  /// the page that is open there is what shows as the window grows again.
  static void forgetRest(BuildContext context) {
    final storage = PageStorage.maybeOf(context);
    final kept = storage?.readState(context, identifier: _storageId);
    if (kept case (
      place: final SettingsPlace? place,
      rest: String _,
      last: String? _,
    )) {
      storage?.writeState(context, (
        place: place,
        rest: null,
        last: place?.section,
      ), identifier: _storageId);
    }
  }

  @override
  ConsumerState<SettingsPanes> createState() => _SettingsPanesState();
}

class _SettingsPanesState extends ConsumerState<SettingsPanes> {
  /// The section the keys rest on, or null while they rest on none, or on the
  /// place's own.
  String? _rest;

  /// The section whose page showed last.
  String? _last;

  /// Runs from a key until the focus has rested.
  Timer? _resting;

  /// The place beside the list, as it was built last.
  SettingsPlace? _shown;

  /// Whether the pages of its own that the page beside the list has stand in it,
  /// beside what else is on it ([SettingsPageSpec.beside]).
  bool _isBeside = false;

  /// Whether a place has been gone to since the tab came on show.
  bool _went = false;

  /// The section that has been asked for as the place, until it is, or the frame
  /// is over in which it would have come: the focus is in its page before.
  String? _asked;

  /// The page that a row opened, until the focus is in it or an arrow goes
  /// somewhere else. It may have nothing to focus yet, and the focus waits on the
  /// list meanwhile: Back is about the page then, and not on its way out.
  SettingsPlace? _entering;

  /// The page that a click or a tap on a row opened, until it is the place.
  SettingsPlace? _clicked;

  /// The way an arrow points that leads from the list to the page. The other way
  /// leads back.
  TraversalDirection _toPage = TraversalDirection.right;

  /// The name of this page in the focus memory.
  late Object _route;

  /// The scope of this page: it has the focus while anything on the page has.
  late FocusScopeNode _page;

  final FocusNode _list = FocusNode(debugLabel: 'Settings, the list');
  final FocusNode _pane = FocusNode(debugLabel: 'Settings, the page');

  /// Whether Back isn't Settings' now, but the shell's.
  final ValueNotifier<bool> _passesBack = ValueNotifier(true);

  @override
  void initState() {
    super.initState();
    final kept = PageStorage.maybeOf(context)
        ?.readState(context, identifier: SettingsPanes._storageId);
    if (kept case (
      place: final SettingsPlace? place,
      rest: final String? rest,
      last: final String? last,
    )) {
      // A page that is opened from elsewhere shows at once.
      if (place == widget.place && !widget.note.isFor(place)) _rest = rest;
      _last = last;
    }
    if (_rest == null) _last = widget.place?.section ?? _last;
    FocusManager.instance
      ..addListener(_followBack)
      ..addHighlightModeListener(_followHighlight);
    HardwareKeyboard.instance.addHandler(_onKey);
    widget.note.addListener(_noteSoon);
    afterFrameFocus(() {
      if (!mounted) return;
      _followBack();
      _takeNote();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = FocusMemory.routeKeyOf(context);
    // Without a dependency: the scope tells of every change of focus, and each
    // would build both panes again.
    _page = FocusScope.of(context, createDependency: false);
    _toPage = Directionality.of(context) == TextDirection.ltr
        ? TraversalDirection.right
        : TraversalDirection.left;
  }

  @override
  void didUpdateWidget(SettingsPanes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.note, oldWidget.note)) {
      oldWidget.note.removeListener(_noteSoon);
      widget.note.addListener(_noteSoon);
    }
    if (widget.place == oldWidget.place) return;
    // What was asked for last is what shows. A place that Settings went to by
    // itself is older than a key that came since, which goes on.
    if (_asked == null || widget.place?.section != _asked) _resting?.cancel();
    _rest = _asked = null;
    if (widget.place != _entering) _entering = null;
    if (widget.place case final place?) {
      _last = place.section;
      _went = true;
    }
    _keep();
    final clicked = widget.place != null && widget.place == _clicked;
    _clicked = null;
    afterFrameFocus(clicked ? _waitOnBack : _takeAlong);
  }

  @override
  void dispose() {
    _resting?.cancel();
    FocusManager.instance
      ..removeListener(_followBack)
      ..removeHighlightModeListener(_followHighlight);
    HardwareKeyboard.instance.removeHandler(_onKey);
    widget.note.removeListener(_noteSoon);
    _passesBack.dispose();
    _list.dispose();
    _pane.dispose();
    super.dispose();
  }

  // What shows.

  SettingsPlace? _toShow(SettingsReader read) => settingsShownPlace(
    widget.tree,
    settingsScopeOf(context, read),
    rest: _rest,
    place: widget.place,
    last: _last,
  );

  /// Shows [section]'s page though it isn't the place, or, for null, the
  /// place's again.
  void _restOn(String? section) {
    _last = section ?? widget.place?.section ?? _last;
    if (_rest != section) setState(() => _rest = section);
    _keep();
  }

  void _keep() => PageStorage.maybeOf(context)?.writeState(context, (
    place: widget.place,
    rest: _rest,
    last: _last,
  ), identifier: SettingsPanes._storageId);

  /// Makes [section] the place, and its page the one beside the list. With
  /// [enter] the focus goes into it, once it is there.
  void _choose(String section, {required bool enter}) {
    _resting?.cancel();
    final place = widget.place;
    if (section != place?.section) {
      _restOn(section);
      _ask(section);
    } else if (_rest != null) {
      // The keys rested on another one: the place's page comes back as it was.
      _restOn(null);
    } else if (!enter && place?.parent != null) {
      _ask(section);
    }
    if (!enter) {
      afterFrameFocus(_takeAlong);
    } else if (_toShow(ref.read) case final to?) {
      // Into the whole of a page that another stands in: that one may have nothing
      // to focus yet.
      FocusEngine.of(context)
          .requestEntry(settingsGroupOf(_standsBeside(to) ? to.parent! : to));
    }
  }

  /// Goes to [section]'s own page, once for as long as that takes.
  void _ask(String section) {
    if (_asked == section) return;
    _asked = section;
    afterFrameFocus(() => _asked = null, requestFrame: true);
    if (SettingsPlace.tryParse(section) case final to?) widget.onGo(to);
  }

  /// Opens the page at [place], which a row of the page beside the list leads
  /// to.
  void _open(SettingsPlace place) {
    if (!_focusShows) {
      _clicked = place;
      return widget.onGo(place);
    }
    widget.onGo(place);
    // One that opens beside the row leaves the focus there until it has something
    // to focus, and Back is about that row.
    if (!_standsBeside(place)) _entering = place;
    FocusEngine.of(context).requestEntry(settingsGroupOf(place));
  }

  // The list.

  static final Set<LogicalKeyboardKey> _arrows = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  /// Hears each key before the focus tree does, and leaves it all of them.
  bool _onKey(KeyEvent event) {
    if (event is! KeyUpEvent) {
      _resting?.cancel();
      _resting = Timer(settingsRest, _rested);
      if (_entering != null && _arrows.contains(event.logicalKey)) {
        _entering = null;
        _followBack();
      }
    }
    return false;
  }

  void _rested() {
    // A place that was asked for is still on its way, since a frame can take
    // longer than a rest. It would undo this one, so it goes first.
    if (_asked != null) return afterFrameFocus(_rested);
    // Any key gets here, Cmd too, and the focus may be where the keys left it
    // before a click.
    if (!mounted || !_focusShows) return;
    final section = _focusedSection;
    if (section == null || section == _shown?.section) return;
    _restOn(section == widget.place?.section ? null : section);
  }

  /// Takes a focus that doesn't show along to the section whose page does, once
  /// that has been drawn. The next arrow starts there, as from a tab that has
  /// been clicked (WAI-ARIA's tabs pattern).
  void _takeAlong() {
    if (!mounted || _focusShows) return;
    final section = _focusedSection;
    if (section != null && section != _shown?.section) _toSection();
  }

  /// Puts a focus that doesn't show on the Back of the page that a click has
  /// opened. The next arrow walks that page, and doesn't leave it for another
  /// section's. On a row Enter or Space would work a switch that nobody sees is
  /// chosen; on Back they only close the page again. A page that opened beside the
  /// row has no Back, and the focus stays on that row: there they open it again.
  ///
  /// A TV's page has no Back. A pointer is rare there, and the focus waits on
  /// the page's first row.
  void _waitOnBack() {
    final place = _shown;
    if (!mounted || _focusShows || place == null) return;
    final engine = FocusEngine.of(context);
    if (_standsBeside(place)) {
      engine.focusStop(_route, _openerOf(place));
      return;
    }
    final group = settingsGroupOf(place);
    if (!engine.focusStop(_route, '$group.back')) engine.requestEntry(group);
  }

  /// The stop on a page that draws itself that opened its own page at [place].
  String _openerOf(SettingsPlace place) =>
      '${settingsGroupOf(place.parent!)}.${widget.tree.partAt(place)}.open';

  /// The section the focus is on, or null when it is on none, as on the search
  /// over them.
  String? get _focusedSection {
    if (!_list.hasFocus) return null;
    const sections = '$settingsListGroup.';
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    return stop != null && stop.startsWith(sections)
        ? stop.substring(sections.length)
        : null;
  }

  bool _onListEdge(TraversalDirection direction) {
    if (direction != _toPage) return false;
    // From the search it goes into the page that shows.
    final section = _focusedSection ?? _shown?.section;
    if (section == null) return false;
    _choose(section, enter: true);
    return true;
  }

  static const SingleActivator _tab = SingleActivator(LogicalKeyboardKey.tab);

  /// Tab goes from the list into the page, by itself. Before the focus has
  /// rested that is still the page of the section before, so Tab does what →
  /// does then.
  KeyEventResult _onListKey(FocusNode _, KeyEvent event) {
    if (!_tab.accepts(event, HardwareKeyboard.instance)) {
      return KeyEventResult.ignored;
    }
    final section = _focusedSection;
    if (section == null || section == _shown?.section) {
      return KeyEventResult.ignored;
    }
    _choose(section, enter: true);
    return KeyEventResult.handled;
  }

  // The page.

  bool _onPaneEdge(TraversalDirection direction) =>
      direction ==
          (_toPage == TraversalDirection.right
              ? TraversalDirection.left
              : TraversalDirection.right) &&
      _toSection();

  /// Puts the focus on the section of the page beside the list.
  bool _toSection() =>
      FocusEngine.of(context)
          .focusStop(_route, '$settingsListGroup.${_shown?.section}');

  /// Somebody works on the page: it is the place now, if it was only shown.
  void _onPage() {
    _entering = null;
    final section = _shown?.section;
    if (section != null && section != widget.place?.section) {
      _choose(section, enter: false);
    }
  }

  // Back.

  /// What Back does as things are now: a second one may come before the first has
  /// been drawn.
  SettingsBack? get _back => SettingsBack.of(
    // One that stands beside what opened it is no step on the way.
    opened: _shown?.parent != null && !_isBeside,
    focus: _where,
  );

  void _followBack() => _passesBack.value = _back == null;

  void _onBack() {
    switch (_back) {
      case SettingsBack.closesPage:
        _close();
      case SettingsBack.toSection:
        _toSection();
      case null:
        break;
    }
  }

  /// Closes the page that is open in the pane. The focus, while it shows, goes to
  /// the row that opened it.
  void _close() {
    final place = _shown;
    final parent = place?.parent;
    if (place == null || parent == null) return;
    final group = settingsGroupOf(parent);
    if (widget.tree.rowTo(place) case final row?) {
      FocusMemory.of(context)
          .remember(_route, group, settingsStopOf(group, row.id));
    } else if (widget.tree.partAt(place) != null) {
      FocusMemory.of(context).remember(_route, group, _openerOf(place));
    }
    widget.onGo(parent);
    if (_focusShows) FocusEngine.of(context).requestEntry(group);
  }

  /// The room beside the list in a window [window] wide, up to the gutter.
  double _roomOf(double window, _PaneSizes sizes) {
    final sides = ShellInsets.sidesOf(context);
    final gutter = context.nf.spacing.gutter;
    return math.max(
      0,
      window -
          (sides.start + gutter + sizes.list + sizes.gap) -
          (gutter + sides.end),
    );
  }

  /// Whether the page at [place], or one of its own at a place in it, stands
  /// beside what else is on it in this window.
  bool _isInTwo(SettingsPlace place) {
    final device = context.nf.device;
    return SettingsPanes.isInTwo(
      widget.tree,
      place,
      device,
      room: _roomOf(
        FormFactor.of(context).windowSize.width,
        _PaneSizes.of(device),
      ),
    );
  }

  /// Whether [place] is a page of its own that a page draws beside what else is on
  /// it, and doesn't give its place to.
  bool _standsBeside(SettingsPlace place) =>
      widget.tree.partAt(place) != null && _isInTwo(place);

  // The focus.

  /// Whether focus shows. The input modality sets the highlight to match itself
  /// (`focusShowsIn`), so it is read there, which builds nothing again.
  static bool get _focusShows =>
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  SettingsFocus get _where => switch (null) {
    _ when !_focusShows => SettingsFocus.none,
    _ when _pane.hasFocus => SettingsFocus.page,
    _ when _entering != null && _entering == _shown => SettingsFocus.page,
    _ when _list.hasFocus => SettingsFocus.list,
    _ when _page.hasFocus => SettingsFocus.none,
    _ => SettingsFocus.chrome,
  };

  void _followHighlight(FocusHighlightMode _) => _followBack();

  void _noteSoon() => afterFrameFocus(_takeNote, requestFrame: true);

  /// Goes into the page that a note asks for. It runs after the frame, when the
  /// shell has put the focus where the tab was left.
  void _takeNote() {
    if (!mounted || !widget.note.takeFor(widget.place)) return;
    _resting?.cancel();
    _restOn(null);
    // The page that was asked for is news to a screen reader too.
    if (!_went) setState(() => _went = true);
    if (!_focusShows) return;
    if (_toShow(ref.read) case final to?) {
      FocusEngine.of(context).requestEntry(settingsGroupOf(to));
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown = _toShow(ref.watch);
    final tokens = context.nf;
    final chrome = ShellInsets.of(context);
    final sides = ShellInsets.sidesOf(context);
    final sizes = _PaneSizes.of(tokens.device);
    final gutter = tokens.spacing.gutter;
    // Where the page's name and the first caption start.
    final top = settingsTopOf(context);
    final listEnd = sides.start + gutter + sizes.list;
    final tv = tokens.device == DeviceClass.tv;
    final most = SettingsPanes.mostOf(widget.tree, shown, tokens.device);
    _isBeside = shown != null && _isInTwo(shown);
    _followBack();
    final part = shown == null ? null : widget.tree.partAt(shown);
    final sections = SettingsSectionList(
      tree: widget.tree,
      current: shown?.section,
      // The first caption stands as far under the search as the others under the
      // section before them.
      top: tv ? tokens.spacing.s16 : tokens.spacing.s4 + tokens.spacing.s16,
      onPress: (section) => _choose(section, enter: _focusShows),
    );
    final list = Focus(
      focusNode: _list,
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onListKey,
      child: FocusGroup(
        id: 'settings-sections',
        kind: FocusGroupKind.panel,
        order: 0,
        onEdge: _onListEdge,
        child: tv
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: sides.start),
                    // The header keeps a gutter clear at its end too: it lies
                    // over the gap, and the name has all of the list's width.
                    child: OverflowBox(
                      alignment: AlignmentDirectional.topStart,
                      maxWidth: gutter + sizes.list + gutter,
                      fit: OverflowBoxFit.deferToChild,
                      child: NfPageHeader(
                        title: AppLocalizations.of(context)!.settings,
                        titleLines: 2,
                      ),
                    ),
                  ),
                  Expanded(child: sections),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                // The search stands first, and Tab comes to it first. The list
                // is built before it: a key pressed while nothing has the focus
                // goes to the stop that was there first, and that is the chosen
                // section.
                verticalDirection: VerticalDirection.up,
                children: [
                  Expanded(child: sections),
                  if (widget.onSearch case final onSearch?)
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: sides.start + gutter,
                        top: top,
                      ),
                      child: SettingsSearchButton(
                        onPressed: onSearch,
                        order: 0,
                      ),
                    ),
                ],
              ),
      ),
    );
    final framed = _isBeside && part != null ? shown?.parent : shown;
    final page = shown == null
        ? null
        : Focus(
            focusNode: _pane,
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) {
              if (focused) _onPage();
            },
            child: Listener(
              // Its first button, a finger or a pen. The mouse's Back is no work
              // on the page.
              onPointerDown: (event) {
                if (event.buttons == kPrimaryButton) _onPage();
              },
              child: FocusGroup(
                id: 'settings-pane',
                kind: FocusGroupKind.panel,
                order: 1,
                onEdge: _onPaneEdge,
                child: _Pane(
                  // Each page is one of its own, with its own scroll. One that
                  // stands in another is that one.
                  key: ValueKey<SettingsPlace>(framed!),
                  tree: widget.tree,
                  place: framed,
                  part: part,
                  isBeside: _isBeside,
                  // A page that is only looked at from the list isn't read out,
                  // and nor is the one that is there as the tab opens: that is
                  // Settings.
                  announced: _went && _rest == null,
                  chosen: shown.section == widget.place?.section,
                  onChoose: _onPage,
                  top: top,
                  onGo: _open,
                  onClose: _close,
                  note: widget.note,
                ),
              ),
            ),
          );
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: AppLocalizations.of(context)!.settings,
      child: _BackScope(
        passes: _passesBack,
        onBack: _onBack,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // What the list leaves. A minimised window has no size on Windows.
            final room = math.max(
              0.0,
              constraints.maxWidth - sizes.list - sizes.gap,
            );
            // What the page doesn't use of it. On a computer the page stands in the
            // middle, however wide the window is (the owner's word of 26 December
            // 2026); the list stays at the window's start, as every page does.
            final spare = math.max(
              0.0,
              _roomOf(constraints.maxWidth, sizes) - most,
            );
            final before = tokens.device == DeviceClass.desktop
                ? (spare / 2).floorToDouble()
                : 0.0;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Before the page: keys that come from nowhere begin at what the
                // focus engine heard of first.
                SizedBox(width: listEnd, child: list),
                Expanded(
                  // A page keeps the room at its start clear as if it had the
                  // window to itself, so its box is that much wider than its room
                  // and reaches under the list's. That part of it is empty, and
                  // out of reach for a pointer, which finds the list there.
                  child: OverflowBox(
                    alignment: AlignmentDirectional.centerEnd,
                    minWidth: room,
                    maxWidth: room,
                    child: ShellInsets(
                      insets: EdgeInsetsDirectional.only(
                        start: sides.start + before,
                        // The page scrolls over all of its side, also where a wide
                        // window leaves room beside it.
                        end: sides.end + spare - before,
                        bottom: chrome.bottom,
                      ),
                      child: page ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A `PopScope` that follows [passes] as it changes. A `PopScope` itself is told
/// in the next frame, and the mouse's Back asks before that: it hides the focus
/// and goes back in one press.
class _BackScope extends StatefulWidget {
  const _BackScope({
    required this.passes,
    required this.onBack,
    required this.child,
  });

  /// Whether Back goes by, to whatever is above.
  final ValueListenable<bool> passes;

  /// Takes a Back that doesn't.
  final VoidCallback onBack;

  final Widget child;

  @override
  State<_BackScope> createState() => _BackScopeState();
}

class _BackScopeState extends State<_BackScope> implements PopEntry<Object?> {
  ModalRoute<Object?>? _route;

  @override
  ValueListenable<bool> get canPopNotifier => widget.passes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    _route?.unregisterPopEntry(this);
    _route = route?..registerPopEntry(this);
  }

  @override
  void didUpdateWidget(_BackScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(
      identical(widget.passes, oldWidget.passes),
      'the route listens to it',
    );
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    super.dispose();
  }

  @override
  void onPopInvoked(bool didPop) {}

  @override
  void onPopInvokedWithResult(bool didPop, Object? _) {
    if (!didPop) widget.onBack();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// How wide the panes are, in dp (plan 6A, §4).
@immutable
final class _PaneSizes {
  const _PaneSizes({
    required this.list,
    required this.gap,
    required this.page,
    double? wide,
  }) : wide = wide ?? page;

  factory _PaneSizes.of(DeviceClass device) => switch (device) {
    DeviceClass.phone || DeviceClass.tablet => const _PaneSizes(
      list: 268,
      gap: 24,
      page: 838,
      wide: 1900,
    ),
    DeviceClass.desktop => const _PaneSizes(
      list: 280,
      gap: 40,
      page: 1024,
      wide: 1900,
    ),
    DeviceClass.tv => const _PaneSizes(list: 200, gap: 24, page: 588),
  };

  /// The list.
  final double list;

  /// The room between the list and what is on the page.
  final double gap;

  /// What is on the page, at the most. In a narrower window it is the page that
  /// gives way.
  final double page;

  /// The same for a page that does something with more room
  /// ([SettingsPageSpec.wide]).
  final double wide;
}

/// The page beside the list: its name, with a Back when it was opened from
/// another, over what is on it.
class _Pane extends ConsumerStatefulWidget {
  const _Pane({
    super.key,
    required this.tree,
    required this.place,
    required this.part,
    required this.isBeside,
    required this.announced,
    required this.chosen,
    required this.onChoose,
    required this.top,
    required this.onGo,
    required this.onClose,
    required this.note,
  });

  final SettingsTree tree;
  final SettingsPlace place;

  /// The page of its own that is open in it, or null for none.
  final String? part;

  /// Whether that one stands beside what else is on the page.
  final bool isBeside;

  /// Whether a screen reader says the page's name as it comes.
  final bool announced;

  /// Whether the page is the place, and not only shown.
  final bool chosen;

  /// Makes it the place.
  final VoidCallback onChoose;

  /// Where a tab's title starts.
  final double top;

  final ValueChanged<SettingsPlace> onGo;
  final VoidCallback onClose;
  final SettingsNote note;

  @override
  ConsumerState<_Pane> createState() => _PaneState();
}

class _PaneState extends ConsumerState<_Pane> {
  /// What is on the page: the same widget for as long as the page is, so that
  /// the page isn't built a second time as it becomes the place, in the frame
  /// that shows the focus on it.
  late Widget _view = _made();

  final SettingsBodyLink _link = SettingsBodyLink();

  Widget _made() => SettingsPageView(
    tree: widget.tree,
    place: widget.place,
    onGo: (place) => widget.onGo(place),
    note: widget.note,
  );

  @override
  void didUpdateWidget(_Pane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.tree, oldWidget.tree) ||
        widget.place != oldWidget.place ||
        !identical(widget.note, oldWidget.note)) {
      _view = _made();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final scope = settingsScopeOf(context, ref.watch);
    final names = settingsNamesTo(widget.tree, widget.place, l10n, scope);
    final part = widget.part;
    // The page of its own that stands in this one.
    final beside = widget.isBeside && part != null
        ? SettingsPlace.tryParse('${widget.place}/$part')
        : null;
    final announced = widget.announced;
    // Above the kept page: only what asks for its place follows it.
    return SettingsBodyPlace(
      chosen: widget.chosen,
      page: part,
      isBeside: widget.isBeside,
      partName: beside != null && announced
          ? widget.tree.nameOf(beside, l10n, scope)
          : null,
      partStorage: beside == null ? null : widget.note.scrollOf(beside),
      link: _link,
      choose: widget.onChoose,
      open: (page) => openSettingsPage(widget.place, page, widget.onGo),
      close: part == null ? null : widget.onClose,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        scopesRoute: announced,
        namesRoute: announced,
        label: announced ? names.last : null,
        child: tokens.device == DeviceClass.tv
            ? _view
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context, tokens, names),
                  Expanded(child: _view),
                ],
              ),
      ),
    );
  }

  /// The name, at one height with a Back beside it and without. A Back is a disc
  /// in the middle of a larger touch target, so the two start above the top by the
  /// room round the disc.
  Widget _header(BuildContext context, NfTokens tokens, List<String> names) {
    final sides = ShellInsets.sidesOf(context);
    final opened = widget.place.parent != null;
    final height = tokens.sizes.touchTarget;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: sides.start,
        end: sides.end,
        top: widget.top - (height - tokens.sizes.buttonM) / 2,
        bottom: tokens.spacing.s4,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: SettingsPageHeader(
            title: names.last,
            parents: names.sublist(0, names.length - 1),
            head: widget.tree.find(widget.place)?.head,
            onBack: opened ? widget.onClose : null,
            backStopId: '${settingsGroupOf(widget.place)}.back',
          ),
        ),
      ),
    );
  }
}
