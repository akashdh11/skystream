import 'dart:ui' show Canvas, Path, Rect, TextDirection;

import 'package:flutter/painting.dart'
    show EdgeInsets, EdgeInsetsDirectional, EdgeInsetsGeometry, ShapeBorder;

/// An outline that lies inset in its box: the stadium of a navigation item
/// inside its slot of the pill (KC-NAV; 1C Ruling 94).
///
/// `NfInteractive` takes the ink, the ripple and the focus ring from its
/// `shape`, and gives it the whole box, grown by what the ring needs. A shape
/// that lies in from whatever box it is handed follows the item inside the
/// box, and the ring grows round it, concentric.
///
/// An item's box is its slot, the whole of what takes a tap, and the item lies
/// inside it, in from each edge by what the pill keeps round it. Those insets
/// are not the same at both ends, for the pill's padding lies on one side of
/// the first item and half a gap on the other, so they can be directional
/// ([NfInsetBorder.directional]), and are resolved in the text direction that
/// the path is asked for in. A box of a fixed size can take even insets too
/// ([NfInsetBorder.new]).
///
/// [base] is the outline drawn in what is left: a `CircleBorder`, a
/// `StadiumBorder`. The shape takes no room and paints nothing: it is a path to
/// follow.
///
/// A control whose box follows its host, a button, a chip or an icon button
/// (the disc that clears a field among them), cannot say how much room there is
/// round its surface when it is built: it takes `NfSurfaceBorder` instead (1C
/// Rulings 73 and 79).
///
/// Internal to the kit: the barrel does not export it. It lives with the
/// controls, and the pills use it (1C Ruling 158).
class NfInsetBorder extends ShapeBorder {
  /// [base], drawn [horizontal] in from the left and right of the box and
  /// [vertical] in from its top and bottom.
  const NfInsetBorder(this.base, {double horizontal = 0, double vertical = 0})
    : _start = horizontal,
      _end = horizontal,
      _top = vertical,
      _bottom = vertical;

  /// [base], drawn in from each side of the box by [insets]: from its start and
  /// its end in the text direction the path is asked for in.
  NfInsetBorder.directional(this.base, EdgeInsetsDirectional insets)
    : _start = insets.start,
      _end = insets.end,
      _top = insets.top,
      _bottom = insets.bottom;

  /// The outline that is drawn inside the box.
  final ShapeBorder base;

  final double _start;
  final double _end;
  final double _top;
  final double _bottom;

  /// How far the outline lies in from each side of the box.
  EdgeInsetsDirectional get insets =>
      EdgeInsetsDirectional.fromSTEB(_start, _top, _end, _bottom);

  Rect _inside(Rect rect, TextDirection? textDirection) {
    assert(
      textDirection != null || _start == _end,
      'asked for the path of insets that differ at the start and the end, '
      'with no text direction to tell them apart by',
    );
    return insets.resolve(textDirection ?? TextDirection.ltr).deflateRect(rect);
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => base
      .getInnerPath(_inside(rect, textDirection), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => base
      .getOuterPath(_inside(rect, textDirection), textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) =>
      NfInsetBorder.directional(base.scale(t), insets * t);

  @override
  bool operator ==(Object other) =>
      other is NfInsetBorder &&
      other.base == base &&
      other._start == _start &&
      other._end == _end &&
      other._top == _top &&
      other._bottom == _bottom;

  @override
  int get hashCode =>
      Object.hash(NfInsetBorder, base, _start, _end, _top, _bottom);
}
