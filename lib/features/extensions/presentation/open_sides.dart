import 'package:flutter/widgets.dart';

/// Cuts what scrolls at the top and the bottom alone: a button with a remote's
/// focus is wider than the column it stands in.
class OpenSides extends CustomClipper<Rect> {
  const OpenSides();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, 0, 2 * size.width, size.height);

  @override
  bool shouldReclip(OpenSides oldClipper) => false;
}
