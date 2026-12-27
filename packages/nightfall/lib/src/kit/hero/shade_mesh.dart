import 'dart:math' as math;
import 'dart:typed_data' show Float32List, Int32List, Uint16List;
import 'dart:ui' as ui show VertexMode, Vertices;
import 'dart:ui' show Color, Size;

import 'hero_scrim.dart' show HeroScrimStop;

/// A shade on a picture of [size] as dark as [down] and [across] together, the one
/// times the other: a grid with a corner at each of their stops, to be drawn with
/// `BlendMode.dst`, its own colours alone. [across] goes from the start side.
///
/// Two gradients over each other can't draw it, and a layer would cost a weak TV too
/// much. Each goes on beyond its stops as its first and its last, but there is none
/// above the first of [down]. The grid goes as far as the stops do, which may be past
/// the picture, and [past] dp past its start side and its foot at the least.
ui.Vertices shadeMesh({
  required List<HeroScrimStop> down,
  required List<HeroScrimStop> across,
  required Size size,
  required bool isLtr,
  required Color color,
  double past = 0,
}) {
  final rows = [
    ...down,
    if (down.last.at < 1) (at: 1.0, alpha: down.last.alpha),
  ];
  final columns = [
    if (across.first.at > 0) (at: 0.0, alpha: across.first.alpha),
    ...across,
  ];
  final places = Float32List(rows.length * columns.length * 2);
  final colors = Int32List(rows.length * columns.length);
  var corner = 0;
  for (final (y, row) in rows.indexed) {
    for (final (x, column) in columns.indexed) {
      final from = column.at * size.width;
      final start = x == 0 ? math.min(-past, from) : from;
      places[2 * corner] = isLtr ? start : size.width - start;
      places[2 * corner + 1] =
          row.at * size.height + (y == rows.length - 1 ? past : 0);
      colors[corner++] = color
          .withValues(alpha: math.min(1, row.alpha * column.alpha))
          .toARGB32();
    }
  }
  final cells = Uint16List((rows.length - 1) * (columns.length - 1) * 6);
  var at = 0;
  for (var y = 0; y < rows.length - 1; y++) {
    for (var x = 0; x < columns.length - 1; x++) {
      final a = y * columns.length + x, b = a + columns.length;
      for (final one in [a, a + 1, b, a + 1, b + 1, b]) {
        cells[at++] = one;
      }
    }
  }
  return ui.Vertices.raw(
    ui.VertexMode.triangles,
    places,
    colors: colors,
    indices: cells,
  );
}
