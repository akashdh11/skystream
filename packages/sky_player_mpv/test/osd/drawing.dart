import 'dart:ui';

/// The shape [drawing] fills, read as libass reads it: every point is absolute,
/// a letter holds for all points up to the next one, a contour closes by
/// itself, and contours that run against each other leave a hole.
Path pathOf(String drawing) {
  final path = Path()..fillType = PathFillType.nonZero;
  var command = '';
  final points = <double>[];
  void flush() {
    final size = command == 'b' ? 6 : 2;
    if (points.length % size != 0) {
      throw FormatException(
        '"$command" with ${points.length} numbers',
        drawing,
      );
    }
    for (var i = 0; i < points.length; i += size) {
      final p = points.sublist(i, i + size);
      switch (command) {
        case 'm':
          path.moveTo(p[0], p[1]);
        case 'l':
          path.lineTo(p[0], p[1]);
        case 'b':
          path.cubicTo(p[0], p[1], p[2], p[3], p[4], p[5]);
        default:
          throw FormatException('no such drawing command: "$command"', drawing);
      }
    }
    points.clear();
  }

  for (final word in drawing.split(' ')) {
    final number = double.tryParse(word);
    if (number != null) {
      points.add(number);
    } else {
      flush();
      command = word;
    }
  }
  flush();
  return path;
}

/// How often the letter of [command] stands in [drawing], each `b` counted once
/// for every curve it draws.
int curvesIn(String drawing) =>
    RegExp(r'b((?: -?[\d.]+)+)')
        .allMatches(drawing)
        .fold(0, (n, b) => n + b[1]!.trim().split(' ').length ~/ 6);
