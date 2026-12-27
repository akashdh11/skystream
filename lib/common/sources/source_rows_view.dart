/// The second of a sources list's looks, the rows of the player's Sources tab
/// ([SourceLook.rows]; phase 4, 4A-R2).
///
/// @docImport 'package:skystream/common/sources/source_list.dart';
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfContext, NfInteractionKind, NfInteractive, NfTokens;
import 'package:skystream/common/sources/source_labels.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/common/sources/source_row_face.dart';
import 'package:skystream/common/widgets/held_list.dart';
import 'package:skystream/common/widgets/quiet_row.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Links as rows, one under the other: the title on up to two lines, and one line
/// of facts under it ([SourceRowFace]).
///
/// So a row is as high as it wants to be, and gets higher as a note comes that
/// needs a second line. [HeldList] sees to it that nothing under the eye moves
/// then, and says where the focus is. The parameters are [SourceList]'s; the
/// [sections] stand one after the other, with no line between them.
class SourceRowsView extends StatefulWidget {
  const SourceRowsView({
    super.key,
    required this.id,
    required this.sections,
    required this.onPick,
    this.leading = const [],
    this.entry,
    this.autofocus = false,
    this.busy = false,
    this.padding,
    this.controller,
  });

  final String id;
  final List<SourceSection> sections;
  final ValueChanged<SourceRow> onPick;
  final List<Widget> leading;
  final int? entry;
  final bool autofocus;
  final bool busy;
  final EdgeInsetsGeometry? padding;
  final ScrollController? controller;

  @override
  State<SourceRowsView> createState() => _SourceRowsViewState();
}

class _SourceRowsViewState extends State<SourceRowsView> {
  /// The rows of all sections, the same list until those change.
  late List<SourceRow> _rows = _rowsOf(widget.sections);

  /// How the rows are drawn. Every row is drawn again with a new one.
  late _RowDrawing _drawing;
  (NfTokens, AppLocalizations)? _drawnFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tokens = context.nf;
    final l10n = AppLocalizations.of(context)!;
    if ((tokens, l10n) == _drawnFor) return;
    _drawnFor = (tokens, l10n);
    _drawing = _RowDrawing(QuietRowLook(tokens), SourceLabels(l10n));
  }

  @override
  void didUpdateWidget(SourceRowsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sections, widget.sections)) {
      _rows = _rowsOf(widget.sections);
    }
  }

  static List<SourceRow> _rowsOf(List<SourceSection> sections) {
    assert(
      sections.every((at) => at.heading == null && at.open == null),
      'only the cards have headings, and sections that open',
    );
    return [for (final section in sections) ...section.rows];
  }

  static Object _keyOf(SourceRow row) => row.id;

  void _pick(SourceRow row) {
    if (!widget.busy) widget.onPick(row);
  }

  @override
  Widget build(BuildContext context) => HeldList<SourceRow>(
    id: widget.id,
    rows: _rows,
    keyOf: _keyOf,
    draw: _drawing.draw,
    onPick: _pick,
    leading: widget.leading,
    opensOn: widget.entry,
    autofocus: widget.autofocus,
    gap: _drawing.look.gap,
    // The next one's upper edge and half of its title's first line.
    edge:
        _drawing.look.padding.vertical / 2 +
        scaledLineHeight(
              MediaQuery.textScalerOf(context),
              _drawing.look.title,
            ) /
            2,
    padding: widget.padding,
    controller: widget.controller,
  );
}

/// What every row is drawn with.
final class _RowDrawing {
  _RowDrawing(this.look, this.labels);

  final QuietRowLook look;
  final SourceLabels labels;

  /// [HeldList.draw].
  Widget draw(SourceRow row, HeldHandles handles) =>
      SourceRowTile._(row, this, handles);
}

/// A link as a row: all of it is one thing to press.
class SourceRowTile extends StatelessWidget {
  const SourceRowTile._(this.row, this._drawing, this._handles);

  final SourceRow row;
  final _RowDrawing _drawing;
  final HeldHandles _handles;

  @override
  Widget build(BuildContext context) => NfInteractive(
    kind: NfInteractionKind.row,
    shape: _drawing.look.shape,
    stopId: _handles.stopId,
    focusNode: _handles.node,
    autofocus: _handles.autofocus,
    onTap: _handles.onPress,
    selected: row.playing,
    semanticLabel: _drawing.labels.semanticsOf(row),
    builder: (context, state) => ExcludeSemantics(
      child: SourceRowFace(
        row,
        look: _drawing.look,
        labels: _drawing.labels,
        state: state,
      ),
    ),
  );
}
