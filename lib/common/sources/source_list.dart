/// A list of links that keeps still while links arrive (phase 4, contract 1):
/// the sources panel's and the player's Sources tab's.
///
/// It gets its rows as data (`source_row.dart`) and hands every press back. It
/// never sorts, opens no route, reads no provider, and knows no title page, no
/// add-on and no player.
///
/// It is made of five parts. `source_places.dart` knows where everything stands
/// before anything is built, and where the list goes as that changes. A
/// [SourceDrawing] knows how high things are and draws them,
/// `source_slivers.dart` lays them out, and [SourcePresses] knows what a press
/// is for. The state here moves the focus, and brings the others together.
library;

import 'dart:async' show scheduleMicrotask;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show clampDouble, precisionErrorTolerance;
import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEngineController,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfContext,
        NfMotion,
        NfTokens,
        afterFrameFocus;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_places.dart';
import 'package:skystream/common/sources/source_presses.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/common/sources/source_rows_view.dart';
import 'package:skystream/common/sources/source_slivers.dart';
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/focus_way.dart';
import 'package:skystream/common/widgets/quiet_row.dart' show QuietRowLook;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How a [SourceList] is drawn.
enum SourceLook {
  /// The sources panel's: they are ranked again, and have headings and buttons.
  cards,

  /// The rows of the player's Sources tab.
  rows,
}

/// The [sections] of links, under what scrolls with them, [leading].
///
/// ## The looks
///
/// What stands below is how the [SourceLook.cards] behave, a list that is
/// ranked again as links arrive and are checked.
///
/// The [SourceLook.rows] are for one that keeps its order. They have no
/// headings, no sections that open, no still cards and no buttons that save.
/// Each is as high as what it says, and gets higher as that grows. The list
/// opens with its [entry] in the middle, the first frame already, and [autofocus]
/// puts the focus there, once. Then the row with the focus stays where it is,
/// else what is at the view's upper edge, and the focus goes on as in the cards
/// if its row goes. Such a list keeps no blank room, and a press picks the row
/// that is there.
///
/// ## Where the focus is
///
/// Its stops are `<id>.<row>`, `<id>.<row>.download`, `<id>.<section>` for the
/// line of a section that opens, and `<id>.waiting` for the first still card on
/// a TV.
///
/// - With an [entry] the focus goes there once, by [autofocus].
/// - Without one it is on the first place until the person moves: the still
///   card's, then the first link's, then that of every better link that takes
///   the place. A person has moved with the first arrow key or Tab the list
///   hears, or when the focus comes to a row that the list didn't put it on.
/// - From then on it stays with its row. If the row goes, the next one has the
///   focus, else the one before.
///
/// The focus is handed on inside one frame: the element that has it draws the
/// other row from that frame on. So there is never a moment with no focus, nor
/// one where OK would pick another row than the one that is lit.
///
/// ## Where the rows are
///
/// Until the person moves, the first place shows with everything over it. From
/// then on the row with the focus stays where it is on the screen whatever
/// happens round it, also when there is nothing left to scroll: the list then
/// keeps blank room, which goes as soon as it is scrolled. With no focus to
/// follow, a list at its very top stays there, and any other keeps what is at
/// the view's upper edge where it is, a row or a part of [leading].
///
/// ## What a press picks
///
/// What the person read: within half a second after the row at a place
/// changed, the one that stood there before. On the row with the focus only
/// what has changed since the focus came to it counts.
class SourceList extends StatelessWidget {
  const SourceList({
    super.key,
    required this.id,
    required this.sections,
    required this.onPick,
    this.onDownload,
    this.picksSave = false,
    this.onToggleSection,
    this.onHeld,
    this.look = SourceLook.cards,
    this.leading = const [],
    this.entry,
    this.autofocus = false,
    this.waiting = false,
    this.busy = false,
    this.padding,
    this.controller,
  }) : assert(
         look == SourceLook.cards ||
             !waiting &&
                 onDownload == null &&
                 !picksSave &&
                 onToggleSection == null &&
                 onHeld == null,
         'only the cards have still ones that wait, buttons that save, and '
         'sections that open, and say which one has the focus',
       );

  /// The prefix of its focus stops.
  final String id;

  /// The rows, in the order they are shown. A section without rows shows
  /// nothing. One that opens and closes ([SourceSection.open]) has a heading.
  final List<SourceSection> sections;

  /// A row was pressed.
  final ValueChanged<SourceRow> onPick;

  /// The button at a row's end was pressed, which saves the link. Null in a
  /// list that has no such buttons, whatever its rows offer.
  final ValueChanged<SourceRow>? onDownload;

  /// Whether [onPick] saves the link, where it plays it else: the best link's
  /// button has the arrow and the word for that. For the cards.
  final bool picksSave;

  /// The line of a section that opens and closes was pressed. For the cards.
  final ValueChanged<SourceSection>? onToggleSection;

  /// The number of the row that has the focus once the person has moved: the
  /// one they went to, or the one that got the focus when that went. Null until
  /// then, when the focus leaves the rows, and when a touch hides it.
  ///
  /// It is told once for each change, never in a build, and starts with null
  /// without saying so. For the cards.
  final ValueChanged<int?>? onHeld;

  final SourceLook look;

  /// What scrolls with the list, over its rows: a note, a check line. Each is
  /// as high as it wants to be, and its stops are the caller's own.
  final List<Widget> leading;

  /// The number of the row the list opens on; null for the first.
  final int? entry;

  /// Whether that row takes the focus as the list appears.
  final bool autofocus;

  /// Whether more links are on their way. While there is no row yet, still
  /// cards stand in for them.
  final bool waiting;

  /// Whether a pick is being worked on: the rows stay, and presses do nothing.
  final bool busy;

  /// The room round everything that scrolls. The ground of a [SourceLook.cards] row
  /// reaches beyond it at the sides, so that its words stand under what is over them.
  final EdgeInsetsGeometry? padding;

  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => switch (look) {
    // A layer of its own: a video can lie behind it.
    SourceLook.cards => RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, room) => _SourceCards(this, width: room.maxWidth),
      ),
    ),
    SourceLook.rows => SourceRowsView(
      id: id,
      sections: sections,
      onPick: onPick,
      leading: leading,
      entry: entry,
      autofocus: autofocus,
      busy: busy,
      padding: padding,
      controller: controller,
    ),
  };
}

/// The look [SourceLook.cards].
class _SourceCards extends StatefulWidget {
  const _SourceCards(this.list, {required this.width});

  final SourceList list;

  /// How wide the list is, by which a name has one line or two.
  final double width;

  @override
  State<_SourceCards> createState() => _SourceCardsState();
}

class _SourceCardsState extends State<_SourceCards> {
  SourceList get _list => widget.list;

  /// The keys that move the focus.
  static final Set<LogicalKeyboardKey> _steering = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.tab,
  };

  // ---------------------------------------------------------------- drawing

  late SourceDrawing _drawing;

  /// What [_drawing] was made of, so that it is made again for a change of
  /// these alone: every row is built anew with it.
  (NfTokens, AppLocalizations, TextScaler, bool, bool)? _drawnFor;

  /// Whether the person asked for less motion.
  bool _reduced = false;

  bool _tv = false;

  // ----------------------------------------------------------------- places

  /// Where everything stands from the next layout on.
  SourcePlaces _places = SourcePlaces.none;

  /// How the list was laid out last, in a view how high, and at which offset
  /// without its blank room. This is what the screen shows until the next
  /// layout, however far the scroll has gone since.
  SourceLayout? _shown;
  double _view = 0;
  double _offset = 0;

  /// The room at the list's end, as the caller asked for it.
  double _foot = 0;

  /// Blank room over the list and under it, kept while a row holds its place
  /// on the screen where the list has nothing to scroll.
  double _lead = 0;
  double _tail = 0;

  ScrollController? _ownController;
  ScrollController get _controller =>
      _list.controller ??
      (_ownController ??= ScrollController(keepScrollOffset: false));

  final FocusWay _way = FocusWay();

  // ------------------------------------------------------------------ focus

  late FocusEngineController _engine;

  /// The node round everything here, which has the focus when anything in it
  /// does.
  final FocusNode _around = FocusNode();

  /// The rows' states that are built.
  final Set<_CellState> _cells = {};

  /// The element of the row that the focus shows on, if it shows on any.
  ///
  /// It is noted as the focus moves and as it shows or hides, for a layout to
  /// read: by then the row that had it may be on its way out, with nothing left
  /// to ask.
  Object? _lit;

  /// The element of each entry that isn't drawn by one of its own: two entries
  /// trade theirs when the focus goes from the one to the other.
  final Map<Object, Object> _traded = {};

  /// The entry the focus is on until the person moves, by its key.
  Object? _home;

  /// Whether the person has moved.
  bool _moved = false;

  /// Whether the focus has been in the rows since the list began.
  bool _entered = false;

  /// Whether a row has asked for the focus as the list appeared.
  bool _claimed = false;

  /// The row [SourceList.onHeld] was last told of.
  int? _held;

  /// How many keys had gone down when the focus last moved, anywhere.
  int _keys = 0;

  // ---------------------------------------------------------------- presses

  final SourcePresses _presses = SourcePresses();

  /// Whether the list is scrolling, or a finger has only just stopped it.
  bool _scrolling = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance
      ..addListener(_onFocusMoved)
      ..addHighlightModeListener(_onFocusShown);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _engine = FocusEngine.of(context);
    _reduced = NfMotion.reduced(context);
    final tokens = context.nf;
    final drawnFor = (
      tokens,
      AppLocalizations.of(context)!,
      MediaQuery.textScalerOf(context),
      MediaQuery.boldTextOf(context),
      _reduced,
    );
    if (drawnFor == _drawnFor) return;
    if (_drawnFor == null) _keys = _engine.keyDowns;
    _drawnFor = drawnFor;
    _tv = tokens.device == DeviceClass.tv;
    _drawing = _draw();
    _arrange();
  }

  SourceDrawing _draw() => SourceCardDrawing.of(
    context,
    width: math.max(
      0,
      widget.width - _besideRows(context, _list.padding).horizontal,
    ),
    picksSave: _list.picksSave,
    saves: _list.onDownload != null,
  );

  /// The room at the sides of the rows, whose ground reaches as far beyond their
  /// words as [padding] has room for.
  static EdgeInsets _besideRows(
    BuildContext context,
    EdgeInsetsGeometry? padding,
  ) {
    final EdgeInsets(:left, :right) = (padding ?? EdgeInsets.zero).resolve(
      Directionality.of(context),
    );
    final beyond = QuietRowLook(context.nf).padding.start;
    return EdgeInsets.only(
      left: math.max(0, left - beyond),
      right: math.max(0, right - beyond),
    );
  }

  @override
  void didUpdateWidget(_SourceCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    final was = oldWidget.list;
    final isDrawnAnew =
        was.picksSave != _list.picksSave ||
        (was.onDownload == null) != (_list.onDownload == null) ||
        oldWidget.width != widget.width ||
        was.padding != _list.padding;
    if (isDrawnAnew) _drawing = _draw();
    if (isDrawnAnew ||
        !identical(was.sections, _list.sections) ||
        was.waiting != _list.waiting ||
        was.entry != _list.entry) {
      _arrange();
    }
  }

  @override
  void dispose() {
    FocusManager.instance
      ..removeListener(_onFocusMoved)
      ..removeHighlightModeListener(_onFocusShown);
    _around.dispose();
    _ownController?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------- the rows have changed

  /// Works out where everything stands now, and who has the focus.
  void _arrange() {
    final entries = sourceEntriesOf(_list.sections, waiting: _list.waiting);
    assert(
      _list.sections.every((at) => at.open == null || at.heading != null),
      'a section that opens needs words to press',
    );
    if (_isGhost(entries) && !_isGhost(_places.entries)) {
      // It begins, for the first time or, after a refresh, once more.
      _moved = _entered = false;
    }
    _noteButtons();
    _passFocus(entries);
    _places = SourcePlaces(
      entries,
      heightOf: _drawing.heightOf,
      gap: _drawing.gap,
      elementOf: _elementOf,
    );
    if (_holding != _held) {
      // The row with the focus has gone, and another has it; or the list begins
      // again. Nobody is told anything in a build.
      scheduleMicrotask(() {
        if (mounted) _tellHeld(_holding);
      });
    }
  }

  static bool _isGhost(List<SourceEntry> entries) =>
      entries.isNotEmpty && entries.first is SourceGhostEntry;

  Object _elementOf(Object key) => _traded[key] ?? key;

  /// Whether [entry] takes the focus.
  bool _isStop(SourceEntry entry) => switch (entry) {
    SourceCardEntry() || SourceFoldEntry() => true,
    SourceHeadingEntry() => false,
    // Off a TV nothing is waiting for a key, and a still card is no control.
    SourceGhostEntry(:final index) => index == 0 && _tv,
  };

  /// The last part of the name of [entry]'s stop.
  static String _nameOf(SourceEntry entry) => switch (entry) {
    SourceCardEntry(:final row) => '${row.id}',
    SourceFoldEntry(:final section) ||
    SourceHeadingEntry(:final section) => section.id,
    SourceGhostEntry() => 'waiting',
  };

  /// Hands the focus on where the rows' change asks for it, by letting the
  /// element that has it draw the entry that gets it.
  void _passFocus(List<SourceEntry> entries) {
    SourceEntry? stopOf(Object key) => entries
        .where((entry) => entry.key == key && _isStop(entry))
        .firstOrNull;
    final entry = _list.entry;
    final opened = entry == null ? null : stopOf(entry);
    final home = opened ?? entries.where(_isStop).firstOrNull;
    if (_litIndex(_places) case final lit?) {
      final from = _places.entries[lit];
      final to = !_moved && from.key == _home
          ? home
          : stopOf(from.key) ?? _heirOf(lit, entries);
      if (to != null && to.key != from.key) _trade(from, to);
    }
    _home = home?.key;
    // An entry gets the focus once, and then it is the person's.
    if (opened != null) _moved = true;
  }

  /// Who of the [entries] has the focus after the one that was at [gone] and
  /// isn't there any more: the next one, else the one before, else the first.
  SourceEntry? _heirOf(int gone, List<SourceEntry> entries) {
    final was = _places.entries;
    final stops = {
      for (final entry in entries)
        if (_isStop(entry)) entry.key: entry,
    };
    for (var i = gone + 1; i < was.length; i++) {
      if (stops[was[i].key] case final next?) return next;
    }
    for (var i = gone - 1; i >= 0; i--) {
      if (stops[was[i].key] case final before?) return before;
    }
    return stops.values.firstOrNull;
  }

  /// Lets [from] and [to] trade their elements, and with them the focus.
  void _trade(SourceEntry from, SourceEntry to) {
    final element = _elementOf(from.key);
    _traded[from.key] = _elementOf(to.key);
    _traded[to.key] = element;
    // What comes back to the list comes back to the row that has the focus now.
    final memory = FocusMemory.of(context);
    final route = FocusMemory.routeKeyOf(context);
    for (final end in const ['', '.download']) {
      memory.replaceStop(
        route,
        '${_list.id}.${_nameOf(from)}$end',
        '${_list.id}.${_nameOf(to)}',
      );
    }
  }

  // ------------------------------------------------------------ the focus

  /// The row that has the focus, while the focus shows. After a touch it does
  /// not, and then it moves nothing.
  _CellState? _noteFocus() {
    final inside = _around.hasFocus && focusShowsIn(this);
    final cell = inside
        ? _cells.where((cell) => cell.hasFocus).firstOrNull
        : null;
    _lit = cell?.element;
    _presses.focusOn(_lit);
    return cell;
  }

  int? _litIndex(SourcePlaces places) {
    final element = _lit;
    return element == null ? null : places.indexOfElement(element);
  }

  void _onFocusShown(FocusHighlightMode _) {
    _noteFocus();
    _tellHeldSoon();
  }

  /// The row that is the person's to hold, as things stand: the one with the
  /// focus, once they have moved.
  int? get _holding {
    final index = _moved ? _litIndex(_places) : null;
    final entry = index == null ? null : _places.entries[index];
    return entry is SourceCardEntry ? entry.key : null;
  }

  void _tellHeld(int? held) {
    if (held == _held) return;
    _held = held;
    _list.onHeld?.call(held);
  }

  /// Tells which row is held once the key that is on its way has moved the
  /// focus, so that nobody hears of the row it only leaves.
  void _tellHeldSoon() => scheduleMicrotask(() {
    if (!mounted) return;
    FocusManager.instance.applyFocusChangesIfNeeded();
    _tellHeld(_holding);
  });

  /// Whether the row of [key] is to ask for the focus as it is built.
  bool _claim(Object key) {
    if (!_list.autofocus || _claimed || key != _home) return false;
    return _claimed = true;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent || !_steering.contains(key)) {
      return KeyEventResult.ignored;
    }
    _moved = true;
    if (_held == null) _tellHeldSoon();
    final far = switch (key) {
      LogicalKeyboardKey.arrowUp => _stepsFar(-1),
      LogicalKeyboardKey.arrowDown => _stepsFar(1),
      _ => false,
    };
    return far ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// Takes a step up (-1) or down (1) to a row that isn't built, and says
  /// whether it was one.
  ///
  /// The engine goes by the rows there are. After a wheel has scrolled the row
  /// with the focus away, its neighbour isn't one of them, and nor is the next
  /// row after a few presses between two frames. So it is brought in here, and
  /// has the focus as soon as it is drawn.
  bool _stepsFar(int step) {
    final entries = _places.entries;
    var to = _litIndex(_places);
    if (to == null) return false;
    do {
      to = to! + step;
      if (to < 0 || to >= entries.length) return false;
    } while (!_isStop(entries[to]));
    final element = _places.elements[to];
    if (_cells.any((cell) => cell.element == element)) return false;
    _show(to, glide: false);
    final stop = '${_list.id}.${_nameOf(entries[to])}';
    afterFrameFocus(() {
      if (mounted) {
        _engine.focusStop(FocusMemory.routeKeyOf(context), stop);
      }
    }, requestFrame: true);
    return true;
  }

  void _onFocusMoved() {
    final steered = _engine.keyDowns != _keys;
    _keys = _engine.keyDowns;
    final cell = _noteFocus();
    if (cell == null) return _tellHeld(null);
    if (cell.widget.entry.key != _home || (steered && !_entered)) {
      _moved = true;
    }
    _entered = true;
    _tellHeld(_holding);
    if (cell.buttonHasFocus) {
      // Up and Down go from row to row, so whoever leaves the list from a
      // button comes back to its row.
      FocusMemory.of(context).remember(
        FocusMemory.routeKeyOf(context),
        _list.id,
        '${_list.id}.${_nameOf(cell.widget.entry)}',
      );
    }
    final index = _shown?.places.indexOfElement(cell.element);
    // The repeats of a held key, which count as no key going down, come too
    // fast for a glide.
    if (index != null) _show(index, glide: steered && !_reduced);
  }

  /// Brings the entry at [index] into view, with a neighbour's edge, or what
  /// is over the first one.
  ///
  /// The engine has just begun to do the same for what got the focus. It
  /// centres what is clipped and knows nothing of headings, blank room or rows
  /// that arrive on the way, so this takes its scroll over before a frame of it
  /// is drawn.
  void _show(int index, {required bool glide}) {
    final shown = _shown;
    if (shown == null || index >= shown.places.length) return;
    final position = _controller.position;
    // With a glide under way, what counts is where that ends.
    final end = _way.end ?? position.pixels;
    final target = shown.revealOf(
      index,
      at: end - _lead,
      view: _view,
      edge: _drawing.edge,
    );
    // It is in view, or will be: only a jump doesn't wait for the glide.
    if (target == null && (glide || _way.end == null)) return;
    _way.go(position, target == null ? end : target + _lead, glide: glide);
  }

  // ----------------------------------------------------------- the offset

  /// Where the list is to stand at this layout ([SourceSettle]).
  ({double room, double move}) _settle(double head, double view) {
    final position = _controller.position;
    final was = _shown;
    final now =
        was != null &&
            identical(was.places, _places) &&
            was.head == head &&
            was.foot == _foot
        ? was
        : SourceLayout(_places, head: head, foot: _foot);
    final here = position.pixels - _lead;
    final at = (_way.end ?? position.pixels) - _lead;
    final stand = now.settle(
      was,
      (at: at, lead: _lead, tail: _tail),
      here: here,
      viewWas: _view,
      view: view,
      edge: _drawing.edge,
      moved: _moved,
      lit: _lit,
      // A TV's focus is on its way to the first place, which is built only when
      // it is near the view.
      opensOn:
          _list.entry ?? (_tv && _list.autofocus && !_claimed ? _home : null),
      pulled: _pulledBy(position),
    );
    final by = stand.at - at;
    final move = by + stand.lead - _lead;
    if (was != null && (!identical(now, was) || view != _view)) {
      _presses.note(was, moved: by);
    }
    _shown = now;
    _view = view;
    _offset = here + by;
    _lead = stand.lead;
    _tail = stand.tail;
    if (move.abs() < precisionErrorTolerance) return (room: _lead, move: 0);
    _way.shift(move);
    return (room: _lead, move: move);
  }

  /// How far a finger is pulling the list past one of its ends right now. The
  /// scroll's own physics bring it back.
  static double _pulledBy(ScrollPosition position) =>
      position.hasContentDimensions
      ? position.pixels -
            clampDouble(
              position.pixels,
              position.minScrollExtent,
              position.maxScrollExtent,
            )
      : 0;

  // ----------------------------------------------------------- the presses

  bool _onScroll(ScrollNotification notification) {
    // What is over the rows may scroll by itself.
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _scrolling = true;
    } else if (notification is ScrollEndNotification) {
      // A finger that goes down on a list in motion stops it before the list
      // hears of the finger. That touch is spent on stopping it.
      scheduleMicrotask(() {
        if (mounted) {
          _scrolling = _controller.position.isScrollingNotifier.value;
        }
      });
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    final shown = _shown;
    if (_scrolling || shown == null) return;
    _noteButtons();
    _presses.down(
      event.pointer,
      Offset(event.position.dx, event.localPosition.dy),
      shown,
      _offset,
    );
  }

  void _noteButtons() {
    for (final cell in _cells) {
      if (cell.button case (:final tone, :final at)?) {
        _presses.buttons[tone] = at;
      }
    }
  }

  /// The button on [element] has gone, and has left the focus to its row.
  void _onButtonLost(Object element) {
    if (_shown case final shown?) _presses.note(shown, lost: element);
  }

  /// A tap that no widget of a row took.
  void _onTap() {
    if (_shown case final shown?) _pick(_presses.tapped(shown, _offset));
  }

  /// A press that the widget of [cell] took.
  void _onCell(_CellState cell, {required bool download}) {
    final now = (key: cell.widget.entry.key, download: download);
    _pick(_presses.pressed(cell.element, now, _places));
  }

  void _pick(SourceChoice? choice) {
    if (choice == null || _list.busy) return;
    final index = _places.indexOf(choice.key);
    if (index == null) return;
    switch (_places.entries[index]) {
      case SourceCardEntry(:final row) when !choice.download:
        _list.onPick(row);
      case SourceCardEntry(:final row) when row.download.isOffered:
        _list.onDownload?.call(row);
      case SourceFoldEntry(:final section):
        _list.onToggleSection?.call(section);
      case _:
    }
  }

  // -------------------------------------------------------------- the build

  @override
  Widget build(BuildContext context) {
    final places = _places;
    final padding = (_list.padding ?? EdgeInsets.zero).resolve(
      Directionality.of(context),
    );
    // With nothing under it, the leading has the room at the end itself.
    final bare = places.length == 0;
    _foot = bare ? 0 : padding.bottom;
    return Focus(
      focusNode: _around,
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _onKey,
      child: FocusGroup(
        id: _list.id,
        kind: FocusGroupKind.list,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: (event) => _presses.up(event.pointer),
            onPointerCancel: (event) => _presses.cancel(event.pointer),
            child: GestureDetector(
              excludeFromSemantics: true,
              onTap: _onTap,
              child: CustomScrollView(
                controller: _controller,
                slivers: [
                  SourceHead(
                    places: places,
                    settle: _settle,
                    child: Padding(
                      padding: _besideRows(context, padding).copyWith(
                        top: padding.top,
                        bottom: bare ? padding.bottom : 0,
                      ),
                      child: _list.leading.isEmpty ? null : _leading(padding),
                    ),
                  ),
                  SliverPadding(
                    padding: _besideRows(context, padding),
                    sliver: SourceRows(
                      places: places,
                      room: () => _foot + _tail,
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _Cell(
                          key: ValueKey<Object>(places.elements[index]),
                          list: this,
                          entry: places.entries[index],
                          index: index,
                          drawing: _drawing,
                          saves: _list.onDownload != null,
                        ),
                        childCount: places.length,
                        findChildIndexCallback: (key) => places.indexOfElement(
                          (key as ValueKey<Object>).value,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What scrolls over the rows. Up from the first row goes to the nearest of
  /// its stops, one line of them at a time.
  Widget _leading(EdgeInsets padding) {
    final beyond = _besideRows(context, padding);
    final sides = EdgeInsets.only(
      left: padding.left - beyond.left,
      right: padding.right - beyond.right,
    );
    return FocusGroup(
      id: '${_list.id}.leading',
      kind: FocusGroupKind.grid,
      entry: FocusEntry.nearest,
      order: -1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final part in _list.leading)
            part is SourceGround ? part : Padding(padding: sides, child: part),
        ],
      ),
    );
  }
}

/// A part of [SourceList.leading] that lies on a ground of its own, which reaches as
/// far to the sides as that of a row.
class SourceGround extends StatelessWidget {
  const SourceGround({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// One entry of the list: it holds the focus of what it draws, and keeps the
/// widget until something that is drawn in it changes.
///
/// It lives as long as its element, which may come to draw another entry: that
/// is how the focus goes on to it.
class _Cell extends StatefulWidget {
  const _Cell({
    required ValueKey<Object> super.key,
    required this.list,
    required this.entry,
    required this.index,
    required this.drawing,
    required this.saves,
  });

  final _SourceCardsState list;
  final SourceEntry entry;

  /// Its place, which the arrows go by.
  final int index;
  final SourceDrawing drawing;

  /// Whether the list saves links.
  final bool saves;

  @override
  State<_Cell> createState() => _CellState();
}

class _CellState extends State<_Cell> with AutomaticKeepAliveClientMixin {
  FocusNode _node = FocusNode();
  FocusNode _buttonNode = FocusNode();

  /// What the look made of the entry, until something in it changes.
  Widget? _drawn;

  /// [_drawn] at its place, until that changes.
  Widget? _placed;

  Object get element => (widget.key! as ValueKey<Object>).value;

  bool get hasFocus => _node.hasFocus || _buttonNode.hasFocus;

  bool get buttonHasFocus => _buttonNode.hasFocus;

  // The row that has the focus is kept when it scrolls away.
  @override
  bool get wantKeepAlive => hasFocus;

  bool get _hasButton => switch (widget.entry) {
    SourceCardEntry(:final row) => widget.saves && row.download.isOffered,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    widget.list._cells.add(this);
    _node.addListener(updateKeepAlive);
    _buttonNode.addListener(updateKeepAlive);
  }

  @override
  void didUpdateWidget(_Cell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_buttonNode.hasFocus &&
        (!_hasButton || widget.entry.key != oldWidget.entry.key)) {
      // The button has gone, or is another link's. The row takes the focus
      // over with the node that has it.
      final node = _buttonNode;
      _buttonNode = _node;
      _node = node;
      widget.list._onButtonLost(element);
      _drawn = null;
    }
    if (widget.entry != oldWidget.entry ||
        !identical(widget.drawing, oldWidget.drawing) ||
        widget.saves != oldWidget.saves) {
      _drawn = null;
    }
    if (_drawn == null || widget.index != oldWidget.index) _placed = null;
  }

  @override
  void dispose() {
    widget.list._cells.remove(this);
    _node.dispose();
    _buttonNode.dispose();
    super.dispose();
  }

  /// Where the button is on a card that shows one, and the card's tone.
  ({SourceSectionTone tone, Rect at})? get button {
    final entry = widget.entry;
    if (entry is! SourceCardEntry ||
        !widget.saves ||
        !entry.row.download.isShown) {
      return null;
    }
    final at = _buttonNode.rect.translate(0, -_node.rect.top);
    // A row that has the focus and is out of view is kept, but laid out
    // nowhere.
    return at.isFinite && !at.isEmpty ? (tone: entry.tone, at: at) : null;
  }

  void _press() => widget.list._onCell(this, download: false);

  void _save() => widget.list._onCell(this, download: true);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _placed ??= _place();
  }

  Widget _place() {
    final list = widget.list;
    final entry = widget.entry;
    final stop = list._isStop(entry)
        ? '${list._list.id}.${_SourceCardsState._nameOf(entry)}'
        : null;
    final drawn = _drawn ??= widget.drawing.draw(
      entry,
      stop == null
          ? null
          : SourceHandles(
              stopId: stop,
              node: _node,
              downloadNode: _buttonNode,
              autofocus: list._claim(entry.key),
              onPress: _press,
              onDownload: widget.saves ? _save : null,
            ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: widget.drawing.gap),
      child: stop == null
          ? drawn
          : FocusGroup(
              id: '$stop.row',
              kind: FocusGroupKind.row,
              entry: FocusEntry.first,
              order: widget.index,
              child: drawn,
            ),
    );
  }
}
