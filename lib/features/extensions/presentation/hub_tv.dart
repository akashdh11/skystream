/// What an extension hub has on a TV alone (plan 6C-11): the way of the arrows
/// through its rows, the band over them, and a text to read with a remote.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/page_place.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart'
    show HubPart;

/// How far from a TV's top and foot a stop comes to rest: the safe area's 27 dp.
final double hubTvSafeArea = tvPx(54);

/// Where the stops over a hub's rows put the page: at its start, as long as they
/// show whole there, so the page's own words stand over them.
final RevealPolicy _overRows = RevealPolicy.nearPageStart(hubTvSafeArea);

/// A remote's arrows on a page of a hub's rows, and where the focus comes back
/// to.
///
/// ## The focus engine moves it
///
/// The page is one list of stops in the focus engine: what stands over the rows,
/// then each row, a group of its own whose parts lie beside each other: the row,
/// its button and its switch. So ↑ and ↓ go from row to row and keep to the part's
/// column, ← and → go from part to part, and ← from a row leaves the page for the
/// list of the sections.
/// All that is the kit's, with its glide and its jumps.
///
/// **It can only go to a row that is built.** A key that repeats faster than a
/// weak device draws gets past those, and so does a press whose next row lies
/// under a caption at the view's foot. Those presses are taken here ([walk]): the
/// page jumps to where the kit would have put the row, and the row has the focus
/// as soon as it is there. A press that comes before that counts from the row on
/// its way, so each goes one step.
///
/// ## Back to a row
///
/// From outside, the focus comes to the stop it left, and on the first visit to
/// the first row. The engine can bring a row back that its list has let go of, by
/// the row's place, but it doesn't know that of a stop in a row's own group: the
/// page tells it, at each step ([FocusMemory.remember]). When that row goes while
/// the focus is elsewhere, the next one takes its place in the memory, else the
/// one before; and when only its button or its switch goes, the row itself
/// ([mend]).
mixin HubTvWalk<W extends StatefulWidget> on State<W>, PagePlace<W> {
  /// Whether the app runs on a TV. Elsewhere none of this does anything.
  bool get onTv;

  /// The page's group in Settings, which its stops are named by.
  String get group;

  /// The page's rows as they stand now, which the next frame draws.
  HubLayout get rowsNow;

  /// The rows' sliver, a [SliverRowList].
  GlobalKey get rowList;

  /// Whether the list on the screen is [rowsNow].
  bool get isDrawn;

  /// The page's group that stands right over the rows.
  String get overRows => bandId;

  /// The band with the search.
  String get bandId => '$group.band';

  /// The group round all stops of the page.
  String get tvGroup => '$group.page';

  /// Where the line [index] of the list starts on the page and how high it is,
  /// and where the page has to stand to show it in the middle of what it covers
  /// nothing of; null before the page was laid out.
  double? middleOf(int index);

  /// The stop that a TV's focus comes to first; null for the page's first one.
  String? get entryStop;

  /// The search's stop, where a page may have the focus wait for its rows.
  String get searchStop;

  /// Gives the focus to [stop], and says whether it is there to have it.
  bool focusStop(String stop);

  /// Whether the page is about to go to a row by itself.
  bool get isGoing;

  /// The row that is on its way to the focus, its line's id, and which part of it
  /// is to have it: the first of [parts] that is a stop.
  ({String id, List<HubPart> parts})? _entering;

  /// Whether a frame will [_land] it, and how many have tried.
  bool _isLanding = false;
  int _tries = 0;

  /// Whether what the engine remembers was compared with the page's first rows.
  bool _isMended = false;

  /// Whether this is the focus' first visit to the page, asked before its first
  /// rows are there: on another it comes back to the stop it left.
  bool? _isFirstVisit;

  /// Where the focus of a first visit came to before the page's first rows were
  /// there, and the keys that had been pressed by then; null once the page has
  /// sent it elsewhere, and on a page that had another [entryStop] than its
  /// search without them.
  ({String stop, int keys})? _early;

  /// The [entryStop] of the page as it was last built, by which the focus comes
  /// in: the rows may be there before a frame has drawn them.
  String? _drawnEntry;

  /// The stop of [line], which its other parts' begin with ([HubPart.id]).
  String stopOf(HubLine line) => switch (line.kind) {
    HubLineKind.row || HubLineKind.installed => '$group.${line.id}$_open',
    _ => '$group.${line.id}',
  };

  static bool isStop(HubLine line) => switch (line.kind) {
    HubLineKind.row || HubLineKind.installed => true,
    HubLineKind.own => line.isStop,
    HubLineKind.caption || HubLineKind.still || HubLineKind.nothing => false,
  };

  /// The line of [layout] that the stop [stop] is of, and which part of it that
  /// is; null for a stop over the rows, and for none.
  ({int index, HubPart part})? lineOf(HubLayout layout, String? stop) {
    final start = '$group.';
    if (stop == null || !stop.startsWith(start)) return null;
    var id = stop.substring(start.length);
    final part = HubPart.values.lastWhere((part) => id.endsWith(part.id));
    id = id.substring(0, id.length - part.id.length);
    if (id.endsWith(_open)) id = id.substring(0, id.length - _open.length);
    final index = layout.lines.indexWhere((l) => l.id == id && isStop(l));
    return index < 0 ? null : (index: index, part: part);
  }

  static const String _open = '.open';

  /// The next line of [now] for one who was on the line [at] of [before], which
  /// is not in [now]: the next that stayed, else the one before; -1 for none.
  static int nextOf(HubLayout before, int at, HubLayout now) {
    final there = {
      for (final (index, line) in now.lines.indexed)
        if (isStop(line)) line.id: index,
    };
    for (var i = at + 1; i < before.lines.length; i++) {
      if (there[before.lines[i].id] case final index?) return index;
    }
    for (var i = at - 1; i >= 0; i--) {
      if (there[before.lines[i].id] case final index?) return index;
    }
    return -1;
  }

  FocusEngineController get _engine => FocusEngine.of(context);

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_noteFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_noteFocus);
    super.dispose();
  }

  /// [page], as one group for the arrows, which is entered on the stop [first]
  /// until the focus has been in it. On anything but a TV, [page].
  Widget tvPage({required String? first, required Widget page}) {
    _drawnEntry = first;
    if (!onTv) return page;
    return FocusGroup(
      id: tvGroup,
      kind: FocusGroupKind.list,
      entryStopId: first,
      revealOrder: _bringBack,
      child: page,
    );
  }

  // The arrows.

  /// Takes an Up or a Down to a row that isn't built, or from one that is still
  /// on its way; every other key is the engine's.
  KeyEventResult walk(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (!onTv ||
        event is KeyUpEvent ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed ||
        keys.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    final entering = _entering;
    if (step == 0) {
      if (entering == null) return KeyEventResult.ignored;
      return switch (event.logicalKey) {
        // Along the row on its way: from part to part, or out of the page, which
        // is come back to on that row.
        LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowRight => () {
          final isLtr = Directionality.of(context) == TextDirection.ltr;
          final isRight = event.logicalKey == LogicalKeyboardKey.arrowRight;
          final toEnd = isRight == isLtr;
          final at = lineOf(rowsNow, '$group.${entering.id}');
          final line = at == null ? null : rowsNow.lines[at.index];
          final from = entering.parts.first;
          if (!toEnd && from == HubPart.row) {
            if (line != null) leaveOn(stopOf(line));
            goesNoFurther();
            return KeyEventResult.ignored;
          }
          _entering = (
            id: entering.id,
            parts: [
              ..._partsOf(line, from, toEnd: toEnd),
              from,
              HubPart.row,
            ],
          );
          return KeyEventResult.handled;
        }(),
        LogicalKeyboardKey.goBack || LogicalKeyboardKey.escape => () {
          goesNoFurther();
          return KeyEventResult.ignored;
        }(),
        // The volume, say.
        _ => KeyEventResult.ignored,
      };
    }
    final layout = rowsNow;
    final at = entering == null
        ? lineOf(layout, focusedHere())
        : lineOf(layout, '$group.${entering.id}');
    if (at == null) {
      _entering = null;
      return KeyEventResult.ignored;
    }
    final lines = layout.lines;
    var to = at.index + step;
    while (to >= 0 && to < lines.length && !isStop(lines[to])) {
      to += step;
    }
    if (entering == null && (to < 0 || to >= lines.length || _isBuilt(to))) {
      return KeyEventResult.ignored;
    }
    if (to < 0) {
      _entering = null;
      _engine.requestEntry(overRows);
    } else if (to < lines.length) {
      final part = entering?.parts.first ?? at.part;
      // A row that hasn't that part has the focus on its last one, as the engine
      // goes from row to row (`FocusEntry.sameOrder`).
      goToLine(to, [part, if (part != HubPart.row) ...HubPart.values.reversed]);
    }
    return KeyEventResult.handled;
  }

  /// Whether a row is on its way to the focus. The one that was left has it
  /// until a frame has built the other: an OK would open or install what the
  /// person has gone past.
  bool get isOnTheWay => _entering != null;

  /// The row on its way isn't wanted any more: the person points at another, or
  /// leaves.
  void goesNoFurther() {
    _entering = null;
    // Nor is the focus sent on from where the person has just put it.
    _early = null;
    _isFirstVisit = false;
  }

  /// Whether the line [index] of [rowsNow] is on the page now, or beside it.
  bool _isBuilt(int index) {
    final list = rowList.currentContext?.findRenderObject();
    if (!isDrawn || list is! RenderSliverRowList) return false;
    final first = list.firstChild, last = list.lastChild;
    return first != null &&
        last != null &&
        list.indexOf(first) <= index &&
        index <= list.indexOf(last);
  }

  /// The parts of [line] after [from], or before it where not [toEnd], the
  /// nearest first.
  static List<HubPart> _partsOf(
    HubLine? line,
    HubPart from, {
    required bool toEnd,
  }) {
    final all = [
      for (final part in HubPart.values)
        if (line?.shape.has(part) ?? false) part,
    ];
    return toEnd
        ? [...all.where((part) => part.index > from.index)]
        : [...all.reversed.where((part) => part.index < from.index)];
  }

  /// Gives the focus to the line [index] of [rowsNow], to the first of its [parts]
  /// that is a stop: now, or once a frame has built it.
  void goToLine(int index, [List<HubPart> parts = const [HubPart.row]]) {
    final line = rowsNow.lines[index];
    if (_isBuilt(index) && _focus(line, parts)) {
      _entering = null;
      return;
    }
    _entering = (id: line.id, parts: parts);
    _tries = 0;
    showLine(index);
    _landSoon();
  }

  void _landSoon() {
    if (_isLanding) return;
    _isLanding = true;
    afterFrameFocus(_land, requestFrame: true);
  }

  void _land() {
    _isLanding = false;
    final entering = _entering;
    if (!mounted || entering == null) return;
    final at = lineOf(rowsNow, '$group.${entering.id}');
    if (at == null) {
      _entering = null;
      return;
    }
    if (_isBuilt(at.index) && _focus(rowsNow.lines[at.index], entering.parts)) {
      _entering = null;
      return;
    }
    // The list wasn't drawn yet as it was asked to go there.
    if (++_tries > 3) {
      _entering = null;
      return;
    }
    showLine(at.index);
    _landSoon();
  }

  bool _focus(HubLine line, List<HubPart> parts) {
    final route = pageRouteKey;
    if (route == null) return false;
    final stop = stopOf(line);
    return parts.any((part) => _engine.focusStop(route, '$stop${part.id}'));
  }

  /// Puts the page where the line [index] is in the middle of the view, which
  /// builds it with the next frame.
  void showLine(int index) {
    if (middleOf(index) case final place?) {
      pageScrollable()?.position.jumpTo(place);
    }
  }

  // Back to a row.

  /// The line the arrows count from in [layout]: the one on its way, else the
  /// one with the focus; -1 for none.
  int lineWithFocus(HubLayout layout) {
    final entering = _entering;
    final stop = entering == null ? focusedHere() : '$group.${entering.id}';
    return lineOf(layout, stop)?.index ?? -1;
  }

  /// Tells the engine the place of the row that has just got the focus.
  void _noteFocus() {
    final route = pageRouteKey;
    if (!onTv || !mounted || route == null) return;
    final stop = focusedHere();
    if (!_isMended &&
        (_isFirstVisit ?? false) &&
        (_drawnEntry == null || _drawnEntry == searchStop) &&
        (stop?.startsWith('$group.') ?? false)) {
      _early ??= (stop: stop!, keys: _engine.keyDowns);
    }
    if (lineOf(rowsNow, stop) case final at?) {
      FocusMemory.of(context).remember(route, tvGroup, stop!, order: at.index);
    }
  }

  /// The engine enters the page on a stop that the list has let go of.
  void _bringBack(int order) {
    final route = pageRouteKey;
    if (route == null) return;
    final left = FocusMemory.of(context).lastStop(route, tvGroup);
    final at = lineOf(rowsNow, left)?.index ?? order;
    if (at < rowsNow.lines.length) showLine(at);
  }

  /// Has the focus come back to the row with the key [key], when it comes from
  /// outside; or, where there is none, to the line at its place.
  void leaveAt(String key) => leaveOn('$group.$key$_open');

  /// Takes the focus on to the row with the key [key] once it is on the page,
  /// which has just come in the place of the one that the row opened.
  ///
  /// The focus was lost with that page, and the engine puts one that is lost on
  /// a row that is built, the first one say, and remembers that
  /// (`FocusRecovery`). A key that comes before this counts from there.
  void followTo(String key) {
    if (!onTv) return;
    final engine = _engine, keys = _engine.keyDowns;
    afterFrameFocus(() {
      if (!mounted || engine.keyDowns != keys) return;
      final stop = focusedHere(), row = '$group.$key$_open';
      // One on the list of the sections beside the page stays there.
      if (stop == row || !(stop?.startsWith('$group.') ?? false)) return;
      if (lineOf(rowsNow, row) case final at?) goToLine(at.index);
    });
  }

  /// The same for the stop [stop].
  void leaveOn(String stop) {
    if (!onTv) return;
    _early = null;
    FocusMemory.of(context).remember(
      // It is noted as the page is built, and one that comes in the place of a
      // repository's page asks before that.
      pageRouteKey ?? FocusMemory.routeKeyOf(context),
      tvGroup,
      stop,
      order: lineOf(rowsNow, stop)?.index,
    );
  }

  /// Leads what is remembered on from a row that has gone, as the rows go from
  /// [before] to [rowsNow], or for null as the page draws its first ones: they
  /// may have gone while there was no page.
  void mend(HubLayout? before) {
    final route = pageRouteKey;
    if (!onTv || route == null) return;
    final memory = FocusMemory.of(context);
    final left = memory.lastStop(route, tvGroup);
    if (left == null) return;
    final now = rowsNow;
    final here = lineOf(now, left);
    var to = here?.index ?? -1;
    final isWhole = here != null && now.lines[to].shape.has(here.part);
    if (here == null) {
      if (before != null) {
        if (lineOf(before, left) case final at?) {
          to = nextOf(before, at.index, now);
        }
      } else if (memory.lastOrder(route, tvGroup) case final order?) {
        to = now.lines.indexWhere(isStop, math.min(order, now.lines.length));
        if (to < 0) to = now.lines.lastIndexWhere(isStop);
      }
      if (to < 0) return;
    }
    // Whether the page itself had the focus as it was left, and not the list of
    // the sections: the shell has put it there now if that stop isn't built.
    final had = before == null && memory.lastFocused(route) == left;
    if (!isWhole) {
      memory.replaceStop(route, left, stopOf(now.lines[to]), order: to);
    }
    if (!had || !focusShows) return;
    final keys = _engine.keyDowns, id = now.lines[to].id;
    // One that the system's switch has dimmed is no stop: its row has it then.
    final parts = [if (isWhole) here.part, HubPart.row];
    afterFrameFocus(() {
      if (!mounted ||
          _engine.keyDowns != keys ||
          !_engine.isShown(pageRoute) ||
          lineOf(rowsNow, focusedHere()) != null) {
        return;
      }
      if (lineOf(rowsNow, '$group.$id') case final at?) {
        goToLine(at.index, parts);
      }
    });
  }

  /// [mend]s what is remembered for the page's first rows, once they are all
  /// there. A focus that came before them found only what stands over them: it
  /// goes on to the [entryStop], unless a key was pressed since or the page goes
  /// elsewhere ([isGoing]).
  void mendOnce({required bool isReading}) {
    if (_isMended || !onTv) return;
    if (isReading) {
      if (pageRouteKey case final route?) {
        _isFirstVisit ??=
            FocusMemory.of(context).lastStop(route, tvGroup) == null;
      }
      return;
    }
    _isMended = true;
    final early = _early;
    if (early == null) return mend(null);
    afterFrameFocus(() {
      if (!mounted ||
          isGoing ||
          _early == null ||
          _engine.keyDowns != early.keys ||
          focusedHere() != early.stop) {
        return;
      }
      if (entryStop case final first? when first != early.stop) {
        focusStop(first);
      }
    });
  }
}

/// A button of a [HubTvBand].
typedef HubTvButton = ({
  String label,
  IconData icon,
  String stopId,
  bool busy,
  VoidCallback onPressed,
});

/// The band over a hub's rows on a TV: the [field], and after it the [buttons].
///
/// They stand in one line where all of them fit into [width], and else the
/// buttons go under the field, as at large text and in a language of long words.
/// ← and → walk a line, ↑ and ↓ go between two. From the rows the focus comes to
/// the stop it was on last, else to the field ([fieldStop]), and the page goes to
/// its start.
class HubTvBand extends StatelessWidget {
  const HubTvBand({
    super.key,
    required this.id,
    required this.order,
    required this.width,
    required this.field,
    required this.fieldStop,
    this.buttons = const [],
  });

  final String id;
  final int order;
  final double width;
  final Widget field;
  final String fieldStop;
  final List<HubTvButton> buttons;

  /// The least the field is wide beside buttons.
  static final double _leastField = tvPx(392);
  static final double _gap = tvPx(36);

  @override
  Widget build(BuildContext context) {
    final spacing = context.nf.spacing;
    final drawn = [
      for (final (at, button) in buttons.indexed)
        NfButton(
          // One that comes before it mustn't take its place, with the focus.
          key: ValueKey<String>(button.stopId),
          label: button.label,
          icon: button.icon,
          busy: button.busy,
          // The bar over the band moves already.
          spins: false,
          onPressed: button.onPressed,
          stopId: button.stopId,
          order: at + 1,
        ),
    ];
    final needed = buttons.fold<double>(
      _leastField,
      (sum, button) =>
          sum + _gap + NfButton.widthOf(context, button.label, icon: true),
    );
    return FocusGroup(
      id: id,
      kind: FocusGroupKind.grid,
      entryStopId: fieldStop,
      bandReveal: _overRows,
      order: order,
      child: needed <= width
          ? Row(
              spacing: _gap,
              children: [
                Expanded(child: field),
                ...drawn,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: spacing.s12,
              children: [
                field,
                if (drawn.isNotEmpty)
                  Wrap(
                    spacing: spacing.s12,
                    runSpacing: spacing.s12,
                    children: drawn,
                  ),
              ],
            ),
    );
  }
}

/// What can be done with all of a repository, on a TV: one line of buttons, which
/// ← and → walk, and ↑ and ↓ leave. The arrows come back to the button they
/// left. The page goes to its start with it.
class HubTvLine extends StatelessWidget {
  const HubTvLine({
    super.key,
    required this.id,
    required this.order,
    required this.child,
  });

  final String id;
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: id,
    kind: FocusGroupKind.band,
    entry: FocusEntry.remembered,
    bandReveal: _overRows,
    order: order,
    child: child,
  );
}

/// Opens all of [text] in a TV's panel headed by [title], as one stop to go
/// through ([HubTvText]). Back closes it.
Future<void> showHubTvText(
  BuildContext context, {
  required String title,
  required String stopId,
  required String text,
}) => showNfTvPanel<void>(
  context,
  title: title,
  scrollable: false,
  builder: (context) {
    final NfTokens(:colors, :typography) = context.nf;
    return HubTvText(
      stopId: stopId,
      child: Text(
        linesInOwnDirection(context, text),
        style: typography.body.copyWith(color: colors.text2),
      ),
    );
  },
);

/// Text that is longer than a TV shows at once: one stop, [stopId], which has the
/// focus as it comes. Up and Down go through it, and held they go on; at either
/// end nothing happens.
class HubTvText extends StatefulWidget {
  const HubTvText({super.key, required this.stopId, required this.child});

  final String stopId;
  final Widget child;

  @override
  State<HubTvText> createState() => _HubTvTextState();
}

class _HubTvTextState extends State<HubTvText> {
  /// How many lines a press goes on by.
  static const int _step = 3;

  late final FocusNode _node = FocusNode(debugLabel: widget.stopId);
  final ScrollController _scroll = ScrollController(keepScrollOffset: false);

  /// Where the glide that is under way ends: a press goes on from there.
  double? _goal;

  @override
  void dispose() {
    _node.dispose();
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final way = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    if (way == 0 || event is KeyUpEvent) return KeyEventResult.ignored;
    final position = _scroll.position;
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      context.nf.typography.body,
    );
    final goal = ((_goal ?? position.pixels) + way * _step * line).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (goal == position.pixels) return KeyEventResult.handled;
    // A held key jumps, as the kit's own lists do: a glide is for one press.
    if (event is KeyRepeatEvent || NfMotion.reduced(context)) {
      _goal = null;
      position.jumpTo(goal);
      return KeyEventResult.handled;
    }
    _goal = goal;
    unawaited(
      position
          .animateTo(
            goal,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          )
          .whenComplete(() {
            if (_goal == goal) _goal = null;
          }),
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Padding(
      // The kit's panel ends closer to the screen's foot than a TV shows for sure.
      padding: EdgeInsets.only(
        bottom: math.max(0, hubTvSafeArea - tokens.sizes.tvPanelPadding.bottom),
      ),
      child: FocusStop(
        id: widget.stopId,
        focusNode: _node,
        child: Focus(
          focusNode: _node,
          autofocus: true,
          onKeyEvent: _onKey,
          child: RawScrollbar(
            controller: _scroll,
            thumbVisibility: true,
            thickness: 3,
            radius: const Radius.circular(2),
            thumbColor: tokens.colors.text2,
            child: SingleChildScrollView(
              controller: _scroll,
              padding: EdgeInsetsDirectional.only(
                end: tokens.spacing.s16,
                bottom: tokens.spacing.s16,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A step inside a TV's panel that tells what [name] is: [children] under [title],
/// as one stop to go through ([HubTvText]). Back leads out of it by [onBack], and
/// leaves the panel open.
class HubTvStep extends StatelessWidget {
  const HubTvStep({
    super.key,
    required this.title,
    required this.name,
    required this.stopId,
    required this.onBack,
    required this.children,
  });

  final String title;
  final String name;
  final String stopId;
  final VoidCallback onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final NfTokens(:colors, :spacing, :typography) = context.nf;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onBack();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            // On its own: TalkBack on a TV stays in a heading that is merged.
            container: true,
            header: true,
            headingLevel: 1,
            namesRoute: true,
            child: Text(
              title,
              style: typography.titleM.copyWith(color: colors.text1),
            ),
          ),
          SizedBox(height: spacing.s4),
          Text(
            name,
            style: typography.label.copyWith(
              fontWeight: FontWeight.w400,
              color: colors.text2,
            ),
          ),
          SizedBox(height: spacing.s16),
          Flexible(
            child: HubTvText(
              stopId: stopId,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: spacing.s8,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
