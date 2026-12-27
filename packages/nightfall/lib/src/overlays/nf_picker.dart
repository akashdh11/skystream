import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble, immutable, internal;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show OverlayIntent, OverlayKind;
import '../adaptive/form_factor.dart' show FormFactor;
import '../focus/focus_engine.dart' show FocusEngine, afterFrameFocus;
import '../focus/focus_group.dart' show FocusGroup, FocusGroupKind;
import '../focus/focus_memory.dart' show FocusMemory;
import '../focus/focus_stop.dart' show FocusStop;
import '../input/input_modality.dart' show InputModalityScope;
import '../kit/feedback/nf_info_note.dart' show NfInfoNote;
import '../kit/feedback/nf_scroll_thumb.dart' show NfScrollThumb;
import '../semantics/list_count.dart' show kNoListCount;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;
import 'nf_menu.dart' show NfMenuAction, NfMenuList, NfMenuRow;
import 'nf_overlay_route.dart' show NfOverlayRoute;
import 'nf_presenters.dart' show popoverAnchorOf;

/// The most options a picker shows in a menu's surface. With more it takes a
/// picker's (plan 6A, Ruling 6A-R6).
const int _menuMost = 8;

/// How many rows of one line the list of a dialog is high at the most, which is
/// near the height that the boards give it on a desktop. The room alone would
/// let it be twice as high on an upright tablet, and higher still in a large
/// window.
///
/// The half row is no sign that the list goes on: how much of a row shows at an
/// end depends on where the list stands and on how high its rows are. The thumb
/// says it ([NfScrollThumb]).
const double _dialogRows = 10.5;

/// How many rows of one line the list keeps built past each of its ends, besides
/// the longest run of options that can't be picked ([_Rows.longest]).
///
/// The arrows and a screen reader move among the rows that are built, so this
/// is how far each can go past what shows before the next frame: a key held on
/// a slow TV then goes on row by row. More of them would only be built for
/// nothing.
const int _rowsPastEnd = 2;

/// The list's focus group, and what the ids of its rows' stops start with:
/// `picker.<index>`.
const String _group = 'picker';

/// One option of a picker ([showNfPicker]): a row that says [label], with
/// [line] under it, when there is one.
@immutable
final class NfPickerOption {
  /// An option that says [label].
  const NfPickerOption(
    this.label, {
    this.line,
    this.icon,
    this.swatch,
    this.enabled = true,
  }) : assert(icon == null || swatch == null, 'one of them leads the label');

  /// What the option is called. It is a parameter because the kit holds no
  /// strings.
  final String label;

  /// A second line that says what the option does, or null for none.
  final String? line;

  /// A line icon ahead of the label, or null for none.
  final IconData? icon;

  /// The colour that the option stands for, as a disc where the [icon] would
  /// be, or null for none. The [label] names it, which is all that a screen
  /// reader hears.
  final Color? swatch;

  /// Whether the option can be picked. One that can't is dimmed, takes no tap
  /// and no focus, and the arrows and a typed letter pass over it.
  final bool enabled;
}

/// Opens a picker of [options] under [title], and completes with the index of
/// the one that is picked, the current one's too, or with null when the person
/// left it as it was: by Back, by Esc or by a press outside (plan 6A, Ruling
/// 6A-R6). A pick closes it.
///
/// [current] is the index of the option that holds now. It is marked as the
/// current row of a menu is: tinted, at 600, with a check. Null, or an index
/// that no option has, such as the -1 of an `indexOf` that found nothing, marks
/// none.
///
/// ## Where
///
/// Up to eight options open in the surface of a menu (`OverlayIntent.menu`): a
/// sheet on a phone and in a narrow window, a popover on a tablet and a desktop
/// and a panel on a TV. More than eight open in a picker's
/// (`OverlayIntent.picker`), which is a dialog, 560 wide, where a menu's is a
/// popover. The popover is `NfSizes.menuWidthWide` wide, 300, because options
/// have a second line. It opens where `showNfPopover` puts it: under [anchor],
/// the box of the row that opens it, in the window's coordinates, or else under
/// the control that has focus. The other surfaces ignore [anchor].
///
/// A sheet, a dialog and a panel draw [title]. A popover does not, and is named
/// by it for a screen reader.
///
/// ## The list
///
/// An option is an [NfMenuRow] whose label and line both wrap and are never cut,
/// at any text size, so rows differ in height. The list builds the rows near
/// what shows alone, and still opens on the right one: each option is measured
/// once for the width at hand ([NfMenuRow.heightIn]), and the slots of the
/// list, its own height and where it opens all come from those heights.
///
/// It is as high as its rows, up to the room that the surface has, and up to ten
/// rows and a half in a dialog. While its rows are higher than that, a thin thumb
/// beside them shows that the list goes on, on every device and without fading.
/// Off a TV a mouse can drag it.
///
/// A [note] says something about all of the options: it stands after the last
/// one, as an [NfInfoNote], and scrolls with them. It is no stop, so what the
/// arrows can reach brings it into view: the last option that can be picked
/// does, with whatever is after it, unless the note is too high to show with
/// it. The list opens with the current option in its middle all the same, or as
/// near to that as shows the note, when that option is the last.
///
/// ## Focus and keys
///
/// The current option has the focus as the picker opens, and stands in the
/// middle, or as near to it as the ends of the list let it. With no current
/// option the first that can be picked has the focus. When the current one can't
/// be picked it still stands in the middle, and the nearest that can has the
/// focus.
///
/// A typed letter goes to the next option that starts with it, round the end, as
/// in a menu. Focus goes back to what opened the picker, as from every overlay
/// ([NfOverlayRoute]).
///
/// When the window changes while the picker is open, or the text size does, the
/// option that has the focus stays where it was in the list, or as near as it
/// can and in view.
///
/// The rows are the stops `picker.<index>`.
///
/// ## When it answers
///
/// As the picker starts to close, so that what was picked holds at once. With
/// [waitUntilGone] it answers once the picker has left the screen, still with
/// the index or null. That is for a pick that changes the whole app, as another
/// language does: made while the picker closes, the change redraws everything in
/// the middle of the animation, and one that turns the direction of the text
/// throws a TV's panel to the other side.
Future<int?> showNfPicker(
  BuildContext context, {
  required String title,
  required List<NfPickerOption> options,
  int? current,
  Rect? anchor,
  bool waitUntilGone = false,
  String? note,
}) {
  assert(options.isNotEmpty, 'A picker needs an option to offer.');
  final tokens = context.nf;
  final surface = FormFactor.of(context).overlayFor(
    options.length <= _menuMost ? OverlayIntent.menu : OverlayIntent.picker,
  );
  final popover = surface == OverlayKind.popover;
  final there = current != null && current >= 0 && current < options.length;
  final route = NfOverlayRoute<int>(
    kind: surface,
    title: title,
    width: popover ? tokens.sizes.menuWidthWide : null,
    anchorRect: popover ? popoverAnchorOf(context, anchor) : null,
    bleed: NfPickerList.bleedOf(tokens, surface),
    scrollable: false,
    builder: (_) => NfPickerList(
      options: options,
      current: there ? current : null,
      surface: surface,
      note: note,
    ),
  );
  final picked = NfOverlayRoute.open<int>(context, route);
  return waitUntilGone ? route.completed : picked;
}

/// How wide the room beside the rows of a picker is, at their end: from there to
/// the edge of its [surface], or to a popover's hairline. The thumb of the list
/// is in it ([NfScrollThumb.room]).
double _roomOf(NfTokens tokens, OverlayKind surface) {
  final NfTokens(:sizes, :radii) = tokens;
  final rows = NfMenuList.bleedOf(tokens).end;
  return switch (surface) {
    OverlayKind.popover => radii.popover - radii.popoverRow - sizes.hairline,
    OverlayKind.dialog560 => sizes.dialogPadding.end - rows,
    OverlayKind.tvPanel720 => sizes.tvPanelPadding.end - rows,
    _ => sizes.sheetPadding.end - rows,
  };
}

/// The option that has the focus as a picker of [options] opens: the [current]
/// one, else the nearest to it that can be picked, the one after it of two that
/// are as near; with no current one the first that can be picked. Null when none
/// can.
int? _firstFocus(List<NfPickerOption> options, int? current) {
  final from = current ?? 0;
  for (var step = 0; step < options.length; step++) {
    for (final index in [from + step, from - step]) {
      if (index < 0 || index >= options.length) continue;
      if (options[index].enabled) return index;
    }
  }
  return null;
}

/// The rows of a picker as [showNfPicker] puts them in its [surface]: a list of
/// [NfMenuRow]s, one for each of [options], that builds what shows of them and a
/// little past each end, and opens on the [current] one, with the thumb of the
/// list beside them.
///
/// A row pops the route it is in with its option's index. Every row says whether
/// it is selected.
///
/// Internal to the overlays: the barrel does not export it. It is public so the
/// golden specimen can draw what `showNfPicker` holds without opening a route.
@internal
class NfPickerList extends StatefulWidget {
  /// The rows for [options].
  const NfPickerList({
    super.key,
    required this.options,
    required this.current,
    required this.surface,
    this.note,
  });

  /// What the picker offers, top to bottom: one at the least.
  final List<NfPickerOption> options;

  /// The index of the option that holds now, or null for none.
  final int? current;

  /// The surface the list is in. A popover's rows are rounder than another's,
  /// and a dialog's list ends after ten rows and a half.
  final OverlayKind surface;

  /// What is said under the options, or null for nothing.
  final String? note;

  /// How far the list reaches into the padding of [surface]. At the start that is
  /// as far as the rows of a menu do: [NfMenuList.bleedOf], and nothing in a
  /// popover. At the end it is all the way, because the thumb beside the rows is
  /// the list's, and a mouse takes it only inside the list.
  static EdgeInsetsDirectional bleedOf(NfTokens tokens, OverlayKind surface) {
    final rows = surface == OverlayKind.popover
        ? EdgeInsetsDirectional.zero
        : NfMenuList.bleedOf(tokens);
    return rows + EdgeInsetsDirectional.only(end: _roomOf(tokens, surface));
  }

  @override
  State<NfPickerList> createState() => _NfPickerListState();
}

class _NfPickerListState extends State<NfPickerList> {
  /// The option that has the focus as the list is first built, or null for none.
  late final int? _first = _firstFocus(widget.options, widget.current);

  /// The options as a menu knows its own, for a typed letter
  /// ([NfMenuList.typedMatch]).
  late final List<NfMenuAction<int>> _actions = [
    for (final (index, option) in widget.options.indexed)
      NfMenuAction(label: option.label, value: index, enabled: option.enabled),
  ];

  /// The list's scroll, made as the list is first laid out, when it is known
  /// where it opens.
  ScrollController? _scroll;

  /// Where the rows lie, and how high the list's view of them is, as they were
  /// last laid out.
  _Rows? _rows;
  double _view = 0;

  /// Whether something the rows were measured by has changed since.
  bool _stale = false;

  /// Whether an option has been picked, so that the picker closes.
  bool _picked = false;

  /// The option a typed letter has gone to, while its row waits to be built and
  /// given the focus.
  int? _awaited;

  /// The context the list is built in, below this State's, once it has been laid
  /// out. What depends on the route is read from it ([didChangeDependencies]).
  BuildContext? _inner;

  @override
  void initState() {
    super.initState();
    // Not a Focus around the list, which would hear a key only while one of its
    // rows has the focus: a wheel can scroll the row that has it so far away
    // that it is no longer built, and then none has.
    FocusManager.instance.addEarlyKeyEventHandler(_type);
  }

  // The rows are measured with this State's context ([_measured]) and nothing
  // else makes it depend on anything, so this is called when a height may have
  // changed, by the text size, bold text or the language say, and at no other
  // time: not because the route closes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stale = true;
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_type);
    _scroll?.dispose();
    super.dispose();
  }

  /// The row of the option at [index], as the list builds it and as it is
  /// measured before that.
  NfMenuRow _row(int index, {VoidCallback? onPressed}) {
    final option = widget.options[index];
    return NfMenuRow(
      label: option.label,
      caption: option.line,
      captionLines: null,
      icon: option.icon,
      swatch: option.swatch,
      selected: index == widget.current,
      popover: widget.surface == OverlayKind.popover,
      autofocus: index == _first,
      stopId: '$_group.$index',
      order: index,
      onPressed: onPressed,
    );
  }

  /// Where the rows lie when they are [width] wide. They are measured again only
  /// for another width, or when something else that they were measured by has
  /// changed: setting the text of 43 options is work that a weak TV would show.
  ///
  /// Once one is picked they stay as they are. A pick can change what they were
  /// measured by, as another language does, in the very frame that draws the
  /// whole app anew, and what closes needs no new heights.
  _Rows _measured(double width) {
    final rows = _rows;
    if (rows != null && rows.width == width && (!_stale || _picked)) {
      return rows;
    }
    _stale = false;
    final note = widget.note;
    return _Rows(
      width: width,
      heights: [
        for (var i = 0; i < widget.options.length; i++)
          _row(i).heightIn(context, width),
      ],
      gap: NfMenuList.gapOf(context.nf),
      line: NfMenuRow.heightOf(context),
      skipped: [for (final option in widget.options) !option.enabled],
      note: note == null
          ? 0
          : context.nf.spacing.s8 +
                NfInfoNote(note)
                    .heightIn(context, width - _noteInset.horizontal),
    );
  }

  /// How far the note lies inside the rows, at each side: its card lines up
  /// with what the rows say, and with the title over them. In a popover, which
  /// shows no title, it is as wide as the rows.
  EdgeInsetsDirectional get _noteInset => widget.surface == OverlayKind.popover
      ? EdgeInsetsDirectional.zero
      : NfMenuList.bleedOf(context.nf);

  /// Moves the list, whose rows have come to lie as [rows] says in a view [view]
  /// high, so that what is looked at stays where it was in the view, or as near
  /// as it can and in it: the option that has the focus, when it showed, else
  /// the one that was in the middle, as after a finger has scrolled the other
  /// away.
  ///
  /// It is called as the list is laid out, so the first frame has it right.
  void _keep(_Rows rows, double view) {
    final position = _scroll!.position;
    final before = _rows!;
    final from = position.pixels;
    final focused = _focused();
    final kept = focused != null && before.shows(focused, from, _view)
        ? focused
        : before.at(from + _view / 2);
    final to = rows.offsetFor(
      kept,
      // A window can get too small to show any of the list.
      share: _view > 0 ? (before.middleOf(kept) - from) / _view : .5,
      view: view,
      whole: kept,
    );
    position.correctPixels(to);
    // A glide would go on to where it was going, which is somewhere else now.
    if (position.isScrollingNotifier.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scroll!.jumpTo(to);
      });
    }
  }

  /// The option whose row has the focus, or had it last while something other
  /// than the picker has it, as another window. Null for none.
  int? _focused() {
    final node = FocusScope.of(context, createDependency: false).focusedChild;
    final id = FocusStop.idOf(node);
    return id == null || !id.startsWith('$_group.')
        ? null
        : int.parse(id.substring(_group.length + 1));
  }

  /// Whether the focus is in the picker's route, on an option or on none: not in
  /// the window's own bar, nor in the page once the picker closes.
  bool get _hasFocus =>
      FocusScope.of(context, createDependency: false).hasFocus;

  /// Closes the picker with [index], once: only while its route is the current
  /// one. A pick pops it at once, and a second in the same frame would pop the
  /// route below (Ruling 3C-53). A key that comes while a typed letter's option
  /// waits for the focus picks that one, and not the one that still has it.
  void _pick(int index) {
    final context = _inner!;
    if (ModalRoute.isCurrentOf(context) != true) return;
    _picked = true;
    Navigator.of(context).pop<int>(_awaited ?? index);
  }

  /// Gives the focus to the next option that starts with the letter [event]
  /// types, and shows it, and says it used the key. Any other key is not this
  /// list's, nor is one typed while the focus is not in its route.
  KeyEventResult _type(KeyEvent event) {
    final next = NfMenuList.typedMatch(
      event,
      _actions,
      _awaited ?? _focused() ?? -1,
    );
    final context = _inner;
    if (next == null || context == null || !_hasFocus) {
      return KeyEventResult.ignored;
    }
    final engine = FocusEngine.of(context);
    final route = FocusMemory.routeKeyOf(context);
    bool focus() => engine.focusStop(route, '$_group.$next');
    _awaited = null;
    if (!focus()) {
      // Its row is not built: the list goes there, and it has the focus once the
      // next frame has built it.
      _awaited = next;
      _scroll!.jumpTo(
        _rows!.offsetFor(next, share: .5, view: _view, whole: next),
      );
      afterFrameFocus(() {
        if (!mounted || _awaited != next) return;
        _awaited = null;
        if (_hasFocus) focus();
      }, requestFrame: true);
    }
    // As in a menu: a letter is no steering key, and what Enter picks next must
    // show.
    InputModalityScope.revealFocus(context);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _list);

  /// The list in the room [box].
  Widget _list(BuildContext context, BoxConstraints box) {
    _inner = context;
    final room = _roomOf(context.nf, widget.surface);
    final rows = _measured(box.maxWidth - room);
    final most = widget.surface == OverlayKind.dialog560
        ? _dialogRows * (rows.line + rows.gap)
        : double.infinity;
    final view = box.constrainHeight(math.min(rows.total, most));
    if (_scroll == null) {
      final marked = widget.current ?? _first ?? 0;
      _scroll = ScrollController(
        initialScrollOffset: rows.offsetFor(
          marked,
          share: .5,
          view: view,
          whole: _first ?? marked,
        ),
      );
    } else if (rows != _rows || view != _view) {
      _keep(rows, view);
    }
    _rows = rows;
    _view = view;
    return FocusGroup(
      id: _group,
      kind: FocusGroupKind.list,
      child: SizedBox(
        height: view,
        child: NfScrollThumb(
          controller: _scroll!,
          room: room,
          child: ListView.custom(
            controller: _scroll,
            padding: EdgeInsetsDirectional.only(end: room),
            scrollCacheExtent: ScrollCacheExtent.pixels(
              _rowsPastEnd * (rows.line + rows.gap) + rows.longest,
            ),
            semanticChildCount: kNoListCount,
            // Another function each time, so that the list lays its rows out
            // again when their heights change and its own size does not.
            itemExtentBuilder: (index, _) => rows.slotOf(index),
            childrenDelegate: _Slots(
              (_, index) => _slot(rows, index),
              childCount: rows.slots,
              total: rows.total,
            ),
          ),
        ),
      ),
    );
  }

  /// What lies in the slot [index] of the list: its row, with the gap under it,
  /// and in the last slot the note too, with any row between them.
  Widget _slot(_Rows rows, int index) {
    Widget row(int index) => Padding(
      padding: EdgeInsetsDirectional.only(bottom: rows.gapAfter(index)),
      child: _row(
        index,
        onPressed: widget.options[index].enabled ? () => _pick(index) : null,
      ),
    );
    final note = widget.note;
    if (note == null || index < rows.slots - 1) return row(index);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = index; i < widget.options.length; i++) row(i),
        SizedBox(height: context.nf.spacing.s8),
        Padding(padding: _noteInset, child: NfInfoNote(note)),
      ],
    );
  }
}

/// The slots of a picker's list, which are [total] high together. A list whose
/// last rows are not built guesses that from the rows it has, and its thumb
/// jumps as rows of other heights come in.
class _Slots extends SliverChildBuilderDelegate {
  _Slots(super.builder, {required super.childCount, required this.total});

  final double total;

  @override
  double estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => total;
}

/// Where the rows of a picker lie in its list, from their [heights], which were
/// measured for rows [width] wide.
class _Rows {
  /// The rows of [heights], of which the arrows pass over those that are
  /// [skipped], with a [note] under them.
  _Rows({
    required this.width,
    required this.heights,
    required this.gap,
    required this.line,
    required List<bool> skipped,
    required this.note,
  }) : slots = note == 0 || !skipped.contains(false)
           ? heights.length
           : skipped.lastIndexOf(false) + 1 {
    var top = 0.0;
    var run = 0.0;
    for (final (index, height) in heights.indexed) {
      _tops.add(top);
      top += height + gap;
      run = skipped[index] ? run + height + gap : 0;
      longest = math.max(longest, run);
    }
  }

  final double width;

  final List<double> heights;

  /// How far apart two rows lie.
  final double gap;

  /// How high a row of one line is.
  final double line;

  /// How high the note under the rows is, with the gap over it: 0 for none.
  final double note;

  /// How many slots the list has: one for each row. With a [note], the last row
  /// that can be picked shares its slot with every row after it and with the
  /// note, because the focus engine brings into view all of the slot that the
  /// focus is in, when it fits.
  final int slots;

  /// How high the longest run of rows is that the arrows pass over, with the
  /// gaps under them: 0 when every option can be picked. The arrows must still
  /// find a row that far past what shows.
  double longest = 0;

  /// Where each row starts.
  final List<double> _tops = [];

  /// How high all the rows are together, with the gaps between them and the
  /// note under them.
  double get total => _tops.last + heights.last + note;

  /// The gap under the row [index]: the last has none.
  double gapAfter(int index) => index == heights.length - 1 ? 0 : gap;

  /// How much of the list the slot [index] takes, with the gap under it, or
  /// null past the last one.
  double? slotOf(int index) => index >= slots
      ? null
      : (index == slots - 1 ? total : _tops[index + 1]) - _tops[index];

  /// Where the middle of the row [index] lies.
  double middleOf(int index) => _tops[index] + heights[index] / 2;

  /// The row that lies at [offset], or the one over it in a gap.
  int at(double offset) =>
      math.max(0, _tops.lastIndexWhere((top) => top <= offset));

  /// Whether any of the row [index] shows in a view [view] high at [offset].
  bool shows(int index, double offset, double view) =>
      _tops[index] < offset + view && _tops[index] + heights[index] > offset;

  /// Where a view [view] high is scrolled to so that the middle of the row
  /// [index] lies at [share] of its height, or as near to that as shows the row
  /// [whole] from its top to its bottom, or from its top when it is higher than
  /// the view, and as the ends of the list allow. A row that shares its slot
  /// with the [note] shows all of that, where it fits.
  double offsetFor(
    int index, {
    required double share,
    required double view,
    required int whole,
  }) {
    final top = _tops[whole];
    final shared = note > 0 && whole >= slots - 1 && total - top <= view;
    final bottom = shared ? total : top + heights[whole];
    final offset = math.min(
      top,
      math.max(bottom - view, middleOf(index) - share * view),
    );
    return clampDouble(offset, 0, math.max(0, total - view));
  }
}
