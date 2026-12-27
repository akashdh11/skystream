/// A list of rows as high as they want to be, which opens on one of them and
/// then keeps still what a person looks at (phase 4, 4A-R2).
library;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEngineController,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfMotion,
        afterFrameFocus;
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/focus_way.dart';
import 'package:skystream/common/widgets/held_sliver_list.dart';

/// What a [HeldList] gives the widget of a row: its place in the focus, and what
/// a press on it does.
@immutable
final class HeldHandles {
  const HeldHandles({
    required this.stopId,
    required this.node,
    required this.autofocus,
    required this.onPress,
  });

  final String stopId;
  final FocusNode node;
  final bool autofocus;
  final VoidCallback onPress;
}

/// The [rows], under what scrolls with them, [leading].
///
/// It is for a list whose rows say more or less, and more or less from one
/// moment to the next: a source whose check comes back, an episode that gets its
/// mark. Rows may come and go, but it is not for a list that is ranked again
/// while it shows; that is `SourceList`'s cards.
///
/// **It opens** on the row [opensOn], in the middle of the view where the list
/// is long enough: the first frame stands there. With [autofocus] that row takes
/// the focus, once. After that the focus never moves by itself. A list that was
/// empty opens again with its next rows, but asks for no focus again.
///
/// **From outside** the focus comes to the row that had it last, else to the one
/// the list opened on, wherever a wheel has scrolled the list to. In one that was
/// given no such row it comes to the first stop, as in any list.
///
/// **It keeps still** the row with the focus while that shows, else the first
/// row that starts in the view, whatever changes over it. See [HeldSliverList].
///
/// **If the row with the focus goes,** the next one has it, else the one before.
/// The element that has the focus draws the other row from that frame on, so
/// there is never a moment with no focus, nor one where OK would pick another row
/// than the one that is lit.
///
/// A row is built as it scrolls in, and drawn again only when it is another one
/// ([T]'s `==`) or [draw] is another function. Its stop is `<id>.<key>`.
class HeldList<T extends Object> extends StatefulWidget {
  const HeldList({
    super.key,
    required this.id,
    required this.rows,
    required this.keyOf,
    required this.draw,
    required this.onPick,
    this.leading = const [],
    this.opensOn,
    this.autofocus = false,
    this.gap = 0,
    this.edge = 0,
    this.padding,
    this.controller,
  });

  /// The prefix of its focus stops.
  final String id;

  /// The rows, in the order they are shown.
  final List<T> rows;

  /// What a row is known by while others come and go: no two are alike.
  final Object Function(T row) keyOf;

  /// The widget of a row, which is one thing to press.
  final Widget Function(T row, HeldHandles handles) draw;

  /// A row was pressed.
  final ValueChanged<T> onPick;

  /// What scrolls over the rows. Each is as high as it wants to be, and its
  /// stops are the caller's own.
  final List<Widget> leading;

  /// The key of the row the list opens on. The first one, with everything over
  /// it, where this is null or names none.
  final Object? opensOn;

  /// Whether that row takes the focus as the list appears.
  final bool autofocus;

  /// The room under each row.
  final double gap;

  /// How much of its neighbours shows beside the row that has the focus, so
  /// that a person sees there is more.
  final double edge;

  /// The room round everything that scrolls.
  final EdgeInsetsGeometry? padding;

  final ScrollController? controller;

  @override
  State<HeldList<T>> createState() => _HeldListState<T>();
}

class _HeldListState<T extends Object> extends State<HeldList<T>> {
  /// The way to the row that just took the focus.
  final FocusWay _way = FocusWay();

  late final SliverHold _hold = SliverHold(
    placeOf: (element) => _places[element],
    focused: () => _places[_lit],
    bound: () => _way.end,
    onMoved: _way.shift,
    onReach: _way.endBy,
  );

  ScrollController? _ownController;
  ScrollController get _controller =>
      widget.controller ??
      (_ownController ??= ScrollController(keepScrollOffset: false));

  late FocusEngineController _engine;
  late FocusMemory _memory;

  /// What the list's route is known by in [_memory].
  Object? _route;

  /// The node round everything here, which has the focus when anything in it
  /// does.
  final FocusNode _around = FocusNode();

  /// The rows' states that are built.
  final Set<_CellState<T>> _cells = {};

  /// The element that draws each row, and the place of each.
  List<Object> _elements = const [];
  Map<Object, int> _places = const {};

  /// The element of each row that isn't drawn by one of its own key's: two rows
  /// trade theirs when the focus goes from the one to the other.
  final Map<Object, Object> _traded = {};

  /// The element of the row that the focus shows on, if it shows on any.
  Object? _lit;

  /// The key of the row the list opened on; null until there is a row.
  Object? _home;

  /// Whether that row has asked for the focus.
  bool _claimed = false;

  /// The key of the row that the focus comes to from outside, if the list knows
  /// better than the focus engine.
  Object? _entry;

  /// How many keys had gone down when the focus last moved, anywhere.
  int _keys = 0;

  bool _reduced = false;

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
    _memory = FocusMemory.of(context);
    final isNew = _route == null;
    _route = FocusMemory.routeKeyOf(context);
    if (isNew) _arrange();
  }

  @override
  void didUpdateWidget(HeldList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.rows, widget.rows)) return;
    _passOn(oldWidget.rows);
    _arrange();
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

  Object _elementOf(Object key) => _traded[key] ?? key;

  String _stopOf(Object key) => '${widget.id}.$key';

  void _arrange() {
    final keys = [for (final row in widget.rows) widget.keyOf(row)];
    _elements = [for (final key in keys) _elementOf(key)];
    _places = {for (final (i, element) in _elements.indexed) element: i};
    assert(_places.length == keys.length, 'two rows have one key in $keys');
    if (keys.isEmpty) {
      _home = _entry = _lit = null;
      _traded.clear();
      return;
    }
    if (_home != null) return;
    final opensOn = widget.opensOn;
    final at = opensOn == null ? -1 : keys.indexOf(opensOn);
    _home = keys[at < 0 ? 0 : at];
    // With the focus on a stop over the rows a person is there, and it stays.
    if ((at >= 0 || widget.autofocus) && !_around.hasFocus) {
      _hold.show(_elements[at < 0 ? 0 : at]);
    }
    // Under the same id the engine may remember a row of the list before this.
    if (at >= 0) _enterOn(_home!);
  }

  /// Hands the focus of a row that has gone, or the entry from outside, on to
  /// the next one that is still here, else to the one before.
  void _passOn(List<T> was) {
    final lit = _places[_lit];
    final from = lit ?? (_entry == null ? null : _places[_elementOf(_entry!)]);
    if (from == null || widget.rows.isEmpty) return;
    final here = {
      for (final (i, row) in widget.rows.indexed) widget.keyOf(row): i,
    };
    final keys = [for (final row in was) widget.keyOf(row)];
    if (here.containsKey(keys[from])) return;
    final to =
        keys.skip(from + 1).where(here.containsKey).firstOrNull ??
        keys.take(from).where(here.containsKey).lastOrNull ??
        here.keys.first;
    if (lit != null) {
      _traded[keys[from]] = _elementOf(to);
      _traded[to] = _lit!;
    }
    _entry = to;
    _memory.replaceStop(
      _route!,
      _stopOf(keys[from]),
      _stopOf(to),
      order: here[to],
    );
  }

  // ------------------------------------------------------------ the focus

  /// The row that has the focus, while the focus shows. After a touch it does
  /// not, and then it holds nothing.
  _CellState<T>? _noteFocus() {
    final cell = _around.hasFocus
        ? _cells.where((cell) => cell._node.hasFocus).firstOrNull
        : null;
    if (cell != null) _enterOn(widget.keyOf(cell.widget.row));
    final shown = focusShowsIn(this) ? cell : null;
    _lit = shown?.element;
    return shown;
  }

  /// Has the focus come to the row of [key] when it comes from outside.
  ///
  /// The engine remembers the row that had the focus, but not its place, for a
  /// row's stop is in a group of its own. Without one it doesn't ask for a row
  /// that isn't laid out, and takes the first that is ([_bringEntry]).
  void _enterOn(Object key) {
    _entry = key;
    _memory.remember(
      _route!,
      widget.id,
      _stopOf(key),
      order: _places[_elementOf(key)],
    );
  }

  /// Lays out the row that the focus is about to come to from outside. It goes by
  /// the row: the place that the engine remembers is that of an earlier moment.
  void _bringEntry(int _) {
    if (_entry == null) return;
    if (_places[_elementOf(_entry!)] case final index?) _layOut(index);
  }

  /// Lays out the row at [index] with the next frame, in the middle of the view.
  void _layOut(int index) {
    // What is left of a scroll would carry the list past the row.
    final position = _controller.position;
    if (position.isScrollingNotifier.value) position.jumpTo(position.pixels);
    _hold.show(_elements[index]);
  }

  void _onFocusShown(FocusHighlightMode _) => _noteFocus();

  void _onFocusMoved() {
    final steered = _engine.keyDowns != _keys;
    _keys = _engine.keyDowns;
    final cell = _noteFocus();
    // The repeats of a held key, which count as no key going down, come too fast
    // for a glide.
    if (cell != null) _show(cell.widget.index, glide: steered && !_reduced);
  }

  /// Brings the row at [index] into view, with an edge of its neighbours, or
  /// with everything over the first one.
  ///
  /// The focus engine has just begun to do the same for what got the focus. It
  /// knows nothing of the neighbours, of what is over the rows, or of rows that
  /// change on the way, so this takes its scroll over before a frame of it is
  /// drawn.
  void _show(int index, {required bool glide}) {
    final position = _controller.position;
    // With a glide under way, what counts is where that ends.
    final at = _way.end ?? position.pixels;
    final found = _hold.revealOf(index, from: at);
    // The row is only kept: it had the focus until a moment ago, and the list has
    // scrolled away from it since. The engine can but guess where it belongs.
    if (found == null) return _layOut(index);
    final to = clampDouble(
      found,
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    // It is in view, or will be: only a jump doesn't wait for the glide.
    if ((to - at).abs() < 0.5 && (glide || _way.end == null)) return;
    _way.go(position, to, glide: glide);
  }

  /// Whether the row of [key] is to ask for the focus as it is built.
  bool _claim(Object key) {
    if (!widget.autofocus || _claimed || key != _home) return false;
    return _claimed = true;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowRight => 0,
      _ => null,
    };
    return event is! KeyUpEvent && step != null && _stepsFar(step)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// Takes a step up (-1) or down (1), or to a side (0), from or to a row that
  /// isn't laid out, and says whether it was one.
  ///
  /// The engine goes by the rows there are. After a wheel has scrolled the row
  /// with the focus away, it and its neighbour aren't among them, and nor is the
  /// next row after a few presses between two frames. So that is brought in
  /// here, and has the focus as soon as it is drawn. Where the list ends, and to
  /// a side, it is the row with the focus that comes back.
  bool _stepsFar(int step) {
    final from = _places[_lit];
    if (from == null) return false;
    bool isThere(int index) => _hold.revealOf(index, from: 0) != null;
    var to = from + step;
    if (to < 0 || to >= _elements.length) to = from;
    if (isThere(from) && isThere(to)) return false;
    _layOut(to);
    final stop = _stopOf(widget.keyOf(widget.rows[to]));
    afterFrameFocus(() {
      if (mounted) _engine.focusStop(_route!, stop);
    }, requestFrame: true);
    return true;
  }

  // -------------------------------------------------------------- the build

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final elements = _elements, places = _places;
    final padding = (widget.padding ?? EdgeInsets.zero).resolve(
      Directionality.of(context),
    );
    // With no row under it, the leading has the room at the end itself.
    final bare = rows.isEmpty;
    return RepaintBoundary(
      child: Focus(
        focusNode: _around,
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: FocusGroup(
          id: widget.id,
          kind: FocusGroupKind.list,
          revealOrder: _bringEntry,
          child: CustomScrollView(
            controller: _controller,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: bare ? padding : padding.copyWith(bottom: 0),
                  child: widget.leading.isEmpty ? null : _leading(),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.only(
                  left: padding.left,
                  right: padding.right,
                ),
                sliver: HeldSliverList(
                  hold: _hold,
                  edge: widget.gap + widget.edge,
                  foot: bare ? 0 : padding.bottom,
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _Cell<T>(
                      key: ValueKey<Object>(elements[index]),
                      list: this,
                      row: rows[index],
                      index: index,
                      draw: widget.draw,
                      gap: widget.gap,
                    ),
                    childCount: rows.length,
                    findChildIndexCallback: (key) =>
                        places[(key as ValueKey<Object>).value],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What scrolls over the rows. Up from the first row goes to the nearest of
  /// its stops, one line of them at a time.
  Widget _leading() => FocusGroup(
    id: '${widget.id}.leading',
    kind: FocusGroupKind.grid,
    entry: FocusEntry.nearest,
    order: -1,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widget.leading,
    ),
  );
}

/// One row: it holds the row's focus, and keeps its widget until something that
/// is drawn in it changes.
///
/// It lives as long as its element, which may come to draw another row: that is
/// how the focus goes on to it.
class _Cell<T extends Object> extends StatefulWidget {
  const _Cell({
    required ValueKey<Object> super.key,
    required this.list,
    required this.row,
    required this.index,
    required this.draw,
    required this.gap,
  });

  final _HeldListState<T> list;
  final T row;

  /// Its place, which the arrows go by.
  final int index;
  final Widget Function(T row, HeldHandles handles) draw;
  final double gap;

  @override
  State<_Cell<T>> createState() => _CellState<T>();
}

class _CellState<T extends Object> extends State<_Cell<T>>
    with AutomaticKeepAliveClientMixin {
  final FocusNode _node = FocusNode();

  /// What [HeldList.draw] made of the row, until something in it changes.
  Widget? _drawn;

  /// [_drawn] at its place, until that changes.
  Widget? _placed;

  Object get element => (widget.key! as ValueKey<Object>).value;

  // The row that has the focus is kept when it scrolls away.
  @override
  bool get wantKeepAlive => _node.hasFocus;

  @override
  void initState() {
    super.initState();
    widget.list._cells.add(this);
    _node.addListener(updateKeepAlive);
  }

  @override
  void didUpdateWidget(_Cell<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.row != oldWidget.row || widget.draw != oldWidget.draw) {
      _drawn = null;
    }
    if (_drawn == null ||
        widget.index != oldWidget.index ||
        widget.gap != oldWidget.gap) {
      _placed = null;
    }
  }

  @override
  void dispose() {
    widget.list._cells.remove(this);
    _node.dispose();
    super.dispose();
  }

  void _press() => widget.list.widget.onPick(widget.row);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _placed ??= _place();
  }

  Widget _place() {
    final list = widget.list;
    final key = list.widget.keyOf(widget.row);
    final stop = list._stopOf(key);
    return Padding(
      padding: EdgeInsets.only(bottom: widget.gap),
      child: FocusGroup(
        id: '$stop.row',
        kind: FocusGroupKind.row,
        entry: FocusEntry.first,
        order: widget.index,
        child: _drawn ??= widget.draw(
          widget.row,
          HeldHandles(
            stopId: stop,
            node: _node,
            autofocus: list._claim(key),
            onPress: _press,
          ),
        ),
      ),
    );
  }
}
