import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfContext, NfInteractionKind, NfInteractive, NfMotion;

import '../../../../common/sources/source_labels.dart';
import '../../../../common/sources/source_row.dart';
import '../../../../common/sources/source_row_face.dart';
import '../../../../common/widgets/focus_follow.dart' show focusShowsIn;
import '../../../../common/widgets/held_list.dart';
import '../../../../common/widgets/quiet_row.dart';
import '../../../../common/widgets/scaled_line_height.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../player_keys.dart';

/// The links, or the videos of a torrent, as the rows of the options panel: the
/// name, and one quiet line of what people choose by. The one that is being opened
/// says so there and has a ring at its end, and one that failed says why.
///
/// The row that is being opened stays in view: it is the second from the top, so
/// that the one before it, which just failed, still shows. Once all have failed the
/// list goes back to its first row, unless somebody is on one of them.
class StartupRows extends StatefulWidget {
  const StartupRows({
    super.key,
    required this.rows,
    required this.areFiles,
    required this.current,
    required this.ended,
    required this.follows,
    required this.padding,
    required this.onPress,
  });

  final List<SourceRow> rows;
  final bool areFiles;

  /// The [SourceRow.id] of the row that is being opened.
  final int? current;

  /// Whether nothing is opened any more: all of them have failed.
  final bool ended;

  /// Whether the list goes along with [current], and doesn't leave that to the
  /// focus.
  final bool follows;

  /// The room round the rows, which they scroll through.
  final EdgeInsets padding;
  final ValueChanged<SourceRow> onPress;

  /// How high a row is at the least: with a name of one line and the line under
  /// it, which may yet come.
  static double leastOf(QuietRowLook look, TextScaler scaler) => math.max(
    look.least,
    look.padding.vertical +
        scaledLineHeight(scaler, look.title) +
        look.underTitle +
        scaledLineHeight(scaler, look.detail),
  );

  @override
  State<StartupRows> createState() => StartupRowsState();
}

class StartupRowsState extends State<StartupRows> {
  _Drawing? _drawing;

  /// Another one opens the list anew.
  int _opened = 0;

  /// Whether a mouse is on the list.
  bool _pointed = false;

  @override
  void didUpdateWidget(StartupRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.follows) return;
    if (widget.current != oldWidget.current) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    }
    if (widget.ended && !oldWidget.ended) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToTop());
    }
  }

  /// The focus of the row [id], or null while that is too far away to be built.
  /// Then [open] brings it.
  FocusNode? nodeOf(int id) {
    final node = _drawing?.nodes[id];
    // A node still names the row it was in last once that is gone.
    return node?.context?.mounted ?? false ? node : null;
  }

  /// Opens the list anew, on [StartupRows.current].
  void open() => setState(() => _opened++);

  /// Where the list is scrolled to, or null for one that has no row yet.
  ScrollPosition? get _position {
    final built = _drawing?.nodes.values
        .map((node) => node.context)
        .nonNulls
        .where((row) => row.mounted)
        .firstOrNull;
    return built == null ? null : Scrollable.of(built).position;
  }

  void _goToTop() {
    if (!mounted || !widget.ended || _pointed) return;
    final position = _position;
    // Not out of a finger that is scrolling it, nor from a row with the focus.
    if (position == null ||
        position.userScrollDirection != ScrollDirection.idle ||
        focusShowsIn(this) &&
            _drawing!.nodes.values.any((node) => node.hasFocus)) {
      return;
    }
    final top = position.minScrollExtent;
    if (NfMotion.reduced(context)) return position.jumpTo(top);
    unawaited(position.animateTo(top, duration: _glide, curve: Curves.easeOut));
  }

  static const _glide = Duration(milliseconds: 220);

  void _follow() {
    final current = widget.current;
    if (!mounted || current == null) return;
    final row = nodeOf(current)?.context;
    final position = _position;
    // Not out of a finger that is scrolling it.
    if (position != null &&
        position.userScrollDirection != ScrollDirection.idle) {
      return;
    }
    if (row == null || position == null) return open();
    final list = position.viewportDimension;
    final own = row.size!.height;
    Scrollable.ensureVisible(
      row,
      alignment: list <= own ? 0 : math.min(1, own / (list - own)),
      duration: NfMotion.reduced(context) ? Duration.zero : _glide,
      curve: Curves.easeOut,
    );
  }

  /// The drawing of the rows, the same one until all of them have to be drawn
  /// again.
  _Drawing _drawn(QuietRowLook look, TextScaler scaler) {
    final l10n = AppLocalizations.of(context)!;
    final of = [
      look.tokens,
      l10n,
      scaler,
      for (final row in widget.rows) row.id,
    ];
    final last = _drawing;
    if (last != null && listEquals(last.of, of)) return last;
    return _drawing = _Drawing(
      of,
      look: look,
      least: StartupRows.leastOf(look, scaler),
      labels: SourceLabels(l10n),
      places: {for (final (i, row) in widget.rows.indexed) row.id: i},
      nodes: last?.nodes ?? {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final drawing = _drawn(
      QuietRowLook(context.nf),
      MediaQuery.textScalerOf(context),
    );
    return MouseRegion(
      onEnter: (_) => _pointed = true,
      onExit: (_) => _pointed = false,
      opaque: false,
      child: HeldList<SourceRow>(
        key: ValueKey((widget.areFiles, _opened)),
        id: 'startup',
        rows: widget.rows,
        keyOf: _idOf,
        draw: drawing.draw,
        onPick: widget.onPress,
        opensOn: widget.current,
        gap: drawing.look.gap,
        edge: drawing.look.least / 2,
        padding: widget.padding,
      ),
    );
  }

  static Object _idOf(SourceRow row) => row.id;
}

final class _Drawing {
  _Drawing(
    this.of, {
    required this.look,
    required this.least,
    required this.labels,
    required this.places,
    required this.nodes,
  });

  /// All that the rows are drawn by, beside themselves.
  final List<Object> of;
  final QuietRowLook look;
  final double least;
  final SourceLabels labels;
  final Map<int, int> places;

  /// The focus of every row that has been built.
  final Map<int, FocusNode> nodes;

  Widget draw(SourceRow row, HeldHandles handles) {
    nodes[row.id] = handles.node;
    return StartupRowTile._(
      row,
      this,
      handles,
      key: PlayerKeys.startupRow(places[row.id]!),
    );
  }
}

/// One link or one video: all of it is one thing to press.
class StartupRowTile extends StatelessWidget {
  const StartupRowTile._(this.row, this._drawing, this._handles, {super.key});

  final SourceRow row;
  final _Drawing _drawing;
  final HeldHandles _handles;

  @override
  Widget build(BuildContext context) => NfInteractive(
    kind: NfInteractionKind.row,
    shape: _drawing.look.shape,
    stopId: _handles.stopId,
    focusNode: _handles.node,
    autofocus: _handles.autofocus,
    onTap: _handles.onPress,
    // The one that is being opened is the only one with a note.
    selected: row.note != null,
    semanticLabel: _drawing.labels.semanticsOf(row),
    builder: (context, state) => ExcludeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: _drawing.least),
        child: SourceRowFace(
          row,
          look: _drawing.look,
          labels: _drawing.labels,
          state: state,
          whileOpening: true,
        ),
      ),
    ),
  );
}
