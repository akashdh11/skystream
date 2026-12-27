import 'package:flutter/rendering.dart' show CustomPainter;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Canvas,
        CustomPaint,
        Offset,
        Paint,
        PaintingStyle,
        Path,
        RRect,
        Radius,
        Rect,
        Size,
        StatelessWidget,
        StrokeCap,
        StrokeJoin,
        Widget;

import '../../tokens/nf_face_look.dart' show NfFaceLook;

/// The picture of a profile: a drawn face on a disc, [size] across (batch 1,
/// drawings p1 to p4).
///
/// It is a drawing, in the same colours on every surface. A screen reader hears
/// nothing of it: the name of the profile stands beside it, or on the button that
/// it is in.
class NfFace extends StatelessWidget {
  /// The face [look], [size] across.
  const NfFace(this.look, {super.key, required this.size});

  /// Which face.
  final NfFaceLook look;

  /// How wide and high its disc is.
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _FacePainter(look));
}

/// Draws a face in a square of 100 by 100, scaled to the size it gets.
class _FacePainter extends CustomPainter {
  const _FacePainter(this.look);

  final NfFaceLook look;

  static const double _side = 100;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _side, size.height / _side);
    final ground = Paint()..color = look.ground;
    canvas.drawCircle(const Offset(_side / 2, _side / 2), _side / 2, ground);
    final fill = Paint()..color = look.ink;
    final line = Paint()
      ..color = look.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // An arc from ([x], [y]) that is [width] wide and bends [bend] down, or up
    // for less than none.
    void arc(double x, double y, double width, double bend) => canvas.drawPath(
      Path()
        ..moveTo(x, y)
        ..relativeQuadraticBezierTo(width / 2, bend, width, 0),
      line,
    );
    void dot(double x, double y, double radius, [Paint? paint]) =>
        canvas.drawCircle(Offset(x, y), radius, paint ?? fill);
    switch (look) {
      case NfFaceLook.smile:
        dot(38, 44, 6);
        dot(62, 44, 6);
        arc(34, 60, 32, 14);
      case NfFaceLook.laugh:
        arc(30, 45, 16, -10);
        arc(54, 45, 16, -10);
        canvas.drawPath(
          Path()
            ..moveTo(36, 60)
            ..lineTo(64, 60)
            ..arcToPoint(
              const Offset(36, 60),
              radius: const Radius.circular(14),
            ),
          fill,
        );
      case NfFaceLook.shades:
        for (final left in const [24.0, 54.0]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(left, 36, 22, 16),
              const Radius.circular(7),
            ),
            fill,
          );
        }
        canvas
          ..drawRect(const Rect.fromLTWH(44, 39.5, 12, 5), fill)
          ..drawLine(const Offset(40, 66), const Offset(60, 66), line);
      case NfFaceLook.surprise:
        dot(36, 46, 9);
        dot(64, 46, 9);
        dot(38, 47, 4, ground);
        dot(62, 47, 4, ground);
        dot(50, 66, 6);
      case NfFaceLook.squint:
        canvas
          ..drawPath(
            Path()
              ..moveTo(30, 40)
              ..lineTo(44, 46)
              ..lineTo(30, 52),
            line,
          )
          ..drawPath(
            Path()
              ..moveTo(70, 40)
              ..lineTo(56, 46)
              ..lineTo(70, 52),
            line,
          );
        arc(38, 66, 24, 8);
      case NfFaceLook.wink:
        dot(38, 46, 6);
        canvas.drawLine(const Offset(55, 46), const Offset(69, 46), line);
        arc(36, 60, 28, 14);
      case NfFaceLook.sleep:
        arc(30, 45, 16, 9);
        arc(54, 45, 16, 9);
        dot(50, 65, 5);
      case NfFaceLook.tongue:
        dot(38, 42, 6);
        dot(62, 42, 6);
        canvas.drawPath(
          Path()
            ..moveTo(46, 60)
            ..lineTo(60, 60)
            ..lineTo(60, 68)
            ..arcToPoint(const Offset(46, 68), radius: const Radius.circular(7))
            ..close(),
          fill,
        );
        canvas.drawLine(const Offset(34, 59), const Offset(66, 59), line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FacePainter oldDelegate) => oldDelegate.look != look;

  // It says nothing to a screen reader, so a change of it is none for one.
  @override
  bool shouldRebuildSemantics(_FacePainter oldDelegate) => false;
}
