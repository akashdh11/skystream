import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show ArtworkKind, artworkAspectOf;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';

/// A row whose cards take the shape of its pictures ([RowShape]): once it is
/// built, it has the poster that tells the shape read, and hands the answer on
/// (plan 3I, decision 24). It draws [child] and nothing of its own.
///
/// A row that isn't built asks nothing, so a home of 24 rows reads the pictures
/// of the ones that come into view. A row that goes before its answer hands
/// nothing on, and asks again when it is back. A poster that can't be read
/// tells nothing, and is asked for again when the row is built anew or its
/// headers change.
class RowShapeProbe extends StatefulWidget {
  const RowShapeProbe({
    required this.toJudge,
    required this.size,
    required this.onTold,
    required this.child,
    super.key,
  });

  /// The title whose poster has yet to tell the row's shape, or null when there
  /// is nothing to ask. It is read each time the row is built.
  final BrowseItem? Function() toJudge;

  /// The box of a poster card's picture in this row: the poster is asked for as
  /// that card asks for it, so that the file is loaded once.
  final Size size;

  /// Takes the shape, and the address of the poster that told it.
  final void Function(String picture, RowShape shape) onTold;

  final Widget child;

  @override
  State<RowShapeProbe> createState() => _RowShapeProbeState();
}

class _RowShapeProbeState extends State<RowShapeProbe> {
  /// The title asked last.
  BrowseItem? _asked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ask();
  }

  @override
  void didUpdateWidget(RowShapeProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ask();
  }

  void _ask() {
    final title = widget.toJudge();
    final picture = title?.posterUrl;
    if (title == null || picture == null) return;
    if (_asked case final asked?
        when asked.posterUrl == picture &&
            mapEquals(asked.artHeaders, title.artHeaders)) {
      return;
    }
    _asked = title;
    unawaited(_tell(title, picture));
  }

  Future<void> _tell(BrowseItem title, String picture) async {
    final aspect = await artworkAspectOf(
      context,
      url: picture,
      kind: ArtworkKind.poster,
      size: widget.size,
      headers: title.artHeaders,
    );
    if (aspect == null || !mounted || !identical(_asked, title)) return;
    widget.onTold(picture, RowShape.of(aspect));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
