/// The chips a list of links is narrowed with (plan 4A, contract 1): quality
/// tiers, kinds of link, add-ons and scrapers. It stands over a `SourceList`,
/// in the sources panel and in the player's Sources tab, and knows as little
/// of either: the caller says what the chips mean and which are on.
library;

import 'dart:ui' show clampDouble;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, FocusGroup, FocusGroupKind, NfChip, NfContext, NfTokens;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/sources/source_filter.dart';

export 'package:skystream/common/sources/source_filter.dart';

/// The [filters] as chips in one row, which scrolls when it is wider than its
/// box, so the links under it start at the same height on every screen.
///
/// Each is a stop, `<id>.<name>`. The row follows the focus, and when the chip
/// that has it goes, as the last link of its kind does, the kit's recovery
/// puts it on the one after it, else the one before. A mouse's wheel over the
/// row moves it, until it is at its end.
///
/// A list that fills builds its strip again with every link. The row is kept
/// for as long as the chips are the same.
///
/// A chip paints outside the strip as it scrolls out, up to the edge of what
/// holds the strip: every kit surface clips at its own edge. A caller that has
/// none clips it.
class SourceFilterStrip extends StatefulWidget {
  const SourceFilterStrip({
    super.key,
    required this.id,
    required this.filters,
    required this.onToggle,
    this.single = false,
    this.filled = false,
  });

  /// The prefix of its stops, and its group's id.
  final String id;

  /// The chips, in their order. With none the strip takes no room. A change
  /// needs a new list: one that is changed in place looks the same as before.
  final List<SourceFilter> filters;

  /// Told which chip was pressed. The caller decides what that changes, and
  /// builds the strip again.
  final ValueChanged<SourceFilter> onToggle;

  /// Whether it is always one of the chips that is on, and no more than one: the
  /// seasons of a series. That one is in view as the strip appears, and the focus
  /// comes to it from outside, as it does to the open one of some tabs.
  final bool single;

  /// Whether the chips lie on grey and have no outline ([NfChip.filled]).
  final bool filled;

  @override
  State<SourceFilterStrip> createState() => _SourceFilterStripState();
}

class _SourceFilterStripState extends State<SourceFilterStrip> {
  final ScrollController _scroll = ScrollController();

  /// What was built last, for as long as it still holds.
  Widget? _strip;

  /// Its chips by their names, in a [SourceFilterStrip.single] one.
  final Map<String, GlobalKey> _chips = {};

  @override
  void initState() {
    super.initState();
    if (!widget.single) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final on = widget.filters.where((filter) => filter.selected).firstOrNull;
      final chip = _chips[on?.name]?.currentContext?.findRenderObject();
      if (!mounted || chip == null) return;
      final ScrollPosition(:minScrollExtent, :maxScrollExtent) =
          _scroll.position;
      final middle = RenderAbstractViewport.of(chip)
          .getOffsetToReveal(chip, .5);
      _scroll.jumpTo(
        clampDouble(middle.offset, minScrollExtent, maxScrollExtent),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _strip = null;
  }

  @override
  void didUpdateWidget(SourceFilterStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.single != widget.single ||
        oldWidget.filled != widget.filled ||
        !listEquals(oldWidget.filters, widget.filters)) {
      _strip = null;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// A wheel turns up and down and the row goes sideways, so without this a
  /// mouse could not reach the chips past its end: a finger drags them, and a
  /// trackpad, or the wheel with Shift, goes sideways by itself. Dragging with
  /// the mouse is no way out: it takes a press for a drag after one pixel. At
  /// the row's end the wheel is left to what is round it.
  void _turned(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.kind != PointerDeviceKind.mouse) {
      return;
    }
    // Flutter's own: from right to left it turns the other way, and at an end
    // the two would send the row to and fro.
    if (HardwareKeyboard.instance.isShiftPressed) return;
    final position = _scroll.position;
    final by = event.scrollDelta.dy;
    final to = clampDouble(
      position.pixels + by,
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (to == position.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => position.pointerScroll(by),
    );
  }

  @override
  Widget build(BuildContext context) => _strip ??= _build(context.nf);

  Widget _build(NfTokens tokens) {
    final SourceFilterStrip(:id, :filters, :single) = widget;
    String stopOf(SourceFilter filter) => '$id.${filter.name}';
    final on = filters.where((filter) => filter.selected).firstOrNull;
    return FocusGroup(
      id: id,
      // The arrows go the same way in both.
      kind: single ? FocusGroupKind.tabs : FocusGroupKind.chips,
      selectedStopId: single && on != null ? stopOf(on) : null,
      child: Listener(
        onPointerSignal: _turned,
        child: SingleChildScrollView(
          // Its own place in the page's storage, apart from the list's.
          key: PageStorageKey<String>(id),
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          // A focused chip grows on a TV, and has its ring off one.
          clipBehavior: Clip.none,
          child: Row(
            spacing: tokens.device == DeviceClass.tv
                ? tokens.spacing.tvControlGap
                : tokens.spacing.s8,
            children: [
              for (final (index, filter) in filters.indexed)
                // Keyed by its name, so it keeps its focus as others come and
                // go.
                NfChip(
                  key: single
                      ? _chips[filter.name] ??= GlobalKey()
                      : ValueKey<String>(filter.name),
                  label: inOwnDirection(context, filter.label),
                  selected: filter.selected,
                  filled: widget.filled,
                  onSelected: (_) => widget.onToggle(filter),
                  stopId: stopOf(filter),
                  order: index,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
