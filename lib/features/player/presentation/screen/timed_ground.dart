import 'package:flutter/widgets.dart';

/// The ground of a button that has a time, with round ends: [light] from the
/// start of the line as far as [share] of its width, and [dark] after that.
class TimedGround extends CustomPainter {
  const TimedGround({
    required this.share,
    required this.light,
    required this.dark,
    required this.direction,
  });

  /// 0 to 1.
  final double share;
  final Color light;
  final Color dark;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    final width = size.width * share;
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(whole, Radius.circular(size.height / 2)),
      )
      ..drawRect(whole, Paint()..color = dark)
      ..drawRect(
        Offset(direction == TextDirection.rtl ? size.width - width : 0, 0) &
            Size(width, size.height),
        Paint()..color = light,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(TimedGround old) =>
      old.share != share ||
      old.light != light ||
      old.dark != dark ||
      old.direction != direction;
}
