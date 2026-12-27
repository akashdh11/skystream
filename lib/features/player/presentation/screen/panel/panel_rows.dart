import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfContext,
        NfEmptyState,
        NfSpinner,
        afterFrameFocus;

import '../../../../../common/widgets/focus_follow.dart' show stopIdOf;
import '../../../../../common/widgets/held_list.dart'
    show HeldHandles, HeldList;
import '../../../../../common/widgets/scaled_line_height.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../../view_models/player_panel_model.dart';
import 'panel_host.dart';
import 'panel_row_tile.dart';

/// Draws what a tab or a page of the options panel shows, [content].
///
/// It opens on the row that the content names, and keeps still what a person
/// looks at while it changes: see [HeldList]. A row that says the same as
/// before isn't drawn again.
///
/// Each row is one stop of the focus, `player.panel.<id>.<row id>`. What stands
/// over a row, a caption or a note, scrolls into view with it.
class PanelRows<V extends Object> extends StatefulWidget {
  const PanelRows({
    super.key,
    required this.panel,
    required this.id,
    required this.content,
    required this.onPress,
    this.onStep,
    this.leading = const [],
    this.draw,
  });

  final PanelHost panel;

  /// What tells its stops from those of the panel's other lists.
  final String id;
  final PanelContent<V> content;

  /// Told [PanelRow.does] of a row that was pressed.
  final ValueChanged<V> onPress;

  /// A [PanelStepper] is to go a step. `held` says that a key or a finger stays
  /// down, for whoever makes the steps larger then.
  final PanelStepped<V>? onStep;

  /// What scrolls over the rows.
  final List<Widget> leading;

  /// Draws a [PanelEpisode], which the panel has no look for.
  final Widget Function(PanelEpisode<V> row, HeldHandles handles)? draw;

  @override
  State<PanelRows<V>> createState() => _PanelRowsState<V>();
}

class _PanelRowsState<V extends Object> extends State<PanelRows<V>> {
  late List<_Place<V>> _places;

  /// What stands there while there is no row to stand over.
  late List<Object> _alone;

  late PanelRowLook _look;

  /// How often the list has opened anew.
  int _opened = 0;

  @override
  void initState() {
    super.initState();
    _arrange();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look = PanelRowLook(context.nf, AppLocalizations.of(context)!);
  }

  @override
  void didUpdateWidget(PanelRows<V> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The list takes the same rows for no news.
    if (widget.content == oldWidget.content) return;
    _arrange();
    _keepFocus();
  }

  String get _group => 'player.panel.${widget.id}';

  /// The stop of a row of this list that has the focus, if one has.
  String? _here() {
    final at = stopIdOf(FocusManager.instance.primaryFocus);
    return at != null && at.startsWith('$_group.') ? at : null;
  }

  /// [HeldList] hands the focus of a row that goes to the next one, by the same
  /// node. A row of another kind takes that node with it, or had one of its own:
  /// then the focus has to come in again, and the list knows where to.
  ///
  /// Whoever is still on [PanelRow.retry] waits for the rows that take its
  /// place: the list opens anew on them, with the focus on the one that is on.
  void _keepFocus() {
    final at = _here();
    if (at == null || _places.any((place) => at == '$_group.${place.row.id}')) {
      return;
    }
    afterFrameFocus(() {
      if (!mounted) return;
      if (at == '$_group.${PanelRow.retry}') {
        // Let go first: where a stop goes that has the focus, the engine finds
        // the one beside it.
        if (_here() != null) FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _opened++);
        afterFrameFocus(_enter, requestFrame: true);
      } else if (_here() == null) {
        _enter();
      }
    });
  }

  void _enter() {
    if (mounted) FocusEngine.of(context).requestEntry(_group);
  }

  void _arrange() {
    final places = <_Place<V>>[];
    var over = <Object>[];
    for (final PanelSection(:caption, :notes, :blank, :rows)
        in widget.content.sections) {
      if (caption != null) over.add(caption);
      over.addAll(notes);
      if (blank != null) over.add(blank);
      for (final row in rows) {
        places.add(_Place(row, over: over, first: places.isEmpty));
        over = [];
      }
    }
    if (places.isNotEmpty && over.isNotEmpty) {
      final _Place(:row, over: before, :first) = places.removeLast();
      places.add(_Place(row, over: before, under: over, first: first));
      over = [];
    }
    _places = places;
    _alone = over;
  }

  static Object _keyOf(_Place place) => place.row.id;

  void _press(_Place<V> place) {
    final row = place.row;
    final does = row.does;
    if (does == null || row is PanelOption<V> && row.busy) return;
    // A click leaves the focus where it was, and with it the place that a page
    // comes back to. A finger brings none in.
    final stop = '$_group.${row.id}';
    if (_here() case final at? when at != stop) {
      FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    widget.onPress(does);
  }

  void _step(PanelStepper<V> row, PanelStep step, {required bool held}) =>
      widget.onStep?.call(row, step, held: held);

  @override
  Widget build(BuildContext context) {
    final padding = widget.panel.padding;
    if (_places.isEmpty && widget.leading.isEmpty) {
      return _Alone(_alone, look: _look, padding: padding);
    }
    return HeldList<_Place<V>>(
      key: ValueKey(_opened),
      id: _group,
      rows: _places,
      keyOf: _keyOf,
      draw: _draw,
      onPick: _press,
      leading: [
        ...widget.leading,
        if (_places.isEmpty)
          for (final said in _alone) _Said(said, look: _look),
      ],
      opensOn: widget.content.entryRow?.id,
      gap: _look.gap,
      // The next one's upper edge and half of its title's first line.
      edge:
          _look.padding.vertical / 2 +
          scaledLineHeight(MediaQuery.textScalerOf(context), _look.title) / 2,
      padding: padding,
    );
  }

  Widget _draw(_Place<V> place, HeldHandles handles) => _Placed<V>(
    place: place,
    look: _look,
    child: switch (place.row) {
      final PanelOption<V> row => PanelOptionTile(row, _look, handles),
      final PanelStepper<V> row => PanelStepperTile<V>(
        row,
        _look,
        handles,
        onStep: _step,
      ),
      final PanelEpisode<V> row =>
        widget.draw?.call(row, handles) ??
            (throw FlutterError('PanelRows(draw:) draws the episodes')),
    },
  );
}

/// A row with what stands [over] it, so that it scrolls and stays with it. The
/// last row has what comes after it too.
@immutable
final class _Place<V extends Object> {
  const _Place(
    this.row, {
    required this.over,
    this.under = const [],
    required this.first,
  });

  final PanelRow<V> row;

  /// Captions, [PanelNote]s and [PanelBlank]s.
  final List<Object> over;
  final List<Object> under;

  /// Whether nothing at all is over it.
  final bool first;

  @override
  bool operator ==(Object other) =>
      other is _Place<V> &&
      other.row == row &&
      other.first == first &&
      listEquals(other.over, over) &&
      listEquals(other.under, under);

  @override
  int get hashCode =>
      Object.hash(row, first, Object.hashAll(over), Object.hashAll(under));
}

class _Placed<V extends Object> extends StatelessWidget {
  const _Placed({required this.place, required this.look, required this.child});

  final _Place<V> place;
  final PanelRowLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final _Place(:over, :under, :first) = place;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (over.isNotEmpty && !first) SizedBox(height: look.overSection),
        for (final said in over) _Said(said, look: look),
        KeyedSubtree(key: const ValueKey('row'), child: child),
        if (under.isNotEmpty) SizedBox(height: look.overSection),
        for (final said in under) _Said(said, look: look),
      ],
    );
  }
}

/// A caption, a note, or what is said where there is nothing.
class _Said extends StatelessWidget {
  const _Said(this.said, {required this.look});

  final Object said;
  final PanelRowLook look;

  @override
  Widget build(BuildContext context) => switch (said) {
    final String caption => Padding(
      padding: EdgeInsetsDirectional.only(
        start: look.padding.start,
        end: look.padding.end,
        bottom: look.underCaption,
      ),
      child: Semantics(
        container: true,
        header: true,
        headingLevel: 2,
        child: Text(caption, style: look.caption),
      ),
    ),
    PanelNote(:final text, :final icon) => PanelWords(text, look, icon: icon),
    PanelBlank(isReading: true) => Padding(
      padding: EdgeInsets.all(look.roundBlank),
      child: Center(child: NfSpinner(semanticLabel: look.l10n.loading)),
    ),
    PanelBlank(:final text, :final icon, :final failed) => PanelWords(
      text!,
      look,
      icon: icon,
      isBad: failed,
    ),
    _ => throw ArgumentError.value(said),
  };
}

/// What a tab says that has no row: in the middle, and scrolled where large text
/// needs more room than there is.
class _Alone extends StatelessWidget {
  const _Alone(this.said, {required this.look, required this.padding});

  final List<Object> said;
  final PanelRowLook look;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (box.maxHeight - padding.vertical).clamp(0, 9999),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final said in said)
              if (said case PanelBlank(
                :final text?,
                :final icon?,
                :final failed,
              ))
                NfEmptyState(
                  icon: icon,
                  title: text,
                  error: failed,
                  claimFocus: false,
                )
              else
                _Said(said, look: look),
          ],
        ),
      ),
    ),
  );
}
