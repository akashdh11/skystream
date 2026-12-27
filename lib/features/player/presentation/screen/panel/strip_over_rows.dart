import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusEntry, FocusGroup, FocusGroupKind;

import 'panel_host.dart';

/// Chips over a list of the panel. They stay while the list scrolls, and the
/// focus comes to the list first.
///
/// Up from the first row goes to the chips, and so does the start direction from
/// any row that has no use for it: the 150th episode is far from the first.
class StripOverRows extends StatefulWidget {
  const StripOverRows({
    super.key,
    required this.panel,
    required this.id,
    required this.strip,
    required this.rows,
  });

  final PanelHost panel;

  /// The prefix of its focus groups.
  final String id;

  /// Null while there is nothing to choose with it.
  final Widget? strip;
  final Widget rows;

  @override
  State<StripOverRows> createState() => _StripOverRowsState();
}

class _StripOverRowsState extends State<StripOverRows> {
  /// Knows whether the focus is in the rows, and never has it itself.
  final FocusNode _rows = FocusNode(
    debugLabel: 'StripOverRows',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  bool _onEdge(TraversalDirection direction) {
    final start = switch (Directionality.of(context)) {
      TextDirection.ltr => TraversalDirection.left,
      TextDirection.rtl => TraversalDirection.right,
    };
    return direction == start &&
        widget.strip != null &&
        _rows.hasFocus &&
        FocusEngine.of(context).requestEntry('${widget.id}.strip');
  }

  @override
  Widget build(BuildContext context) {
    final StripOverRows(:panel, :id, :strip, :rows) = widget;
    return FocusGroup(
      id: '$id.around',
      kind: FocusGroupKind.grid,
      entry: FocusEntry.first,
      onEdge: _onEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (strip != null)
            Padding(
              padding: panel.chips,
              child: FocusGroup(
                id: '$id.strip',
                kind: FocusGroupKind.row,
                order: 1,
                child: strip,
              ),
            ),
          Expanded(
            // The same one whether there is a strip or not.
            key: const ValueKey('rows'),
            child: FocusGroup(
              id: '$id.list',
              kind: FocusGroupKind.list,
              entry: FocusEntry.first,
              order: 0,
              child: Focus(
                focusNode: _rows,
                includeSemantics: false,
                child: rows,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
