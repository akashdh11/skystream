import 'dart:math' as math;

import 'package:flutter/rendering.dart' show OffsetLayer, RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What is drawn along the middle of [pill], read from the pixels of its last frame:
/// each sign, the name and the chevron as the room it takes, in dp from the pill's start,
/// in the reading direction. The air that a glyph has in its square is no part of it, so
/// this is what an eye sees. A name's letters and words are one drawing: less than [apart]
/// between two columns joins them.
Future<List<({double from, double to})>> drawnAcross(
  WidgetTester tester,
  Finder pill, {
  double apart = 7,
}) async {
  const scale = 4;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: pill, matching: find.byType(RepaintBoundary)).first,
  );
  final box = tester.renderObject<RenderBox>(pill);
  final rect = MatrixUtils.transformRect(
    box.getTransformTo(boundary),
    Offset.zero & box.size,
  );
  final columns = (await tester.runAsync(() async {
    final image = await (boundary.debugLayer! as OffsetLayer).toImage(
      rect,
      pixelRatio: scale.toDouble(),
    );
    final pixels = (await image.toByteData())!;
    final (width, height) = (image.width, image.height);
    image.dispose();
    int at(int x, int y, int channel) =>
        pixels.getUint8((y * width + x) * 4 + channel);
    // The pill's own ground, inside its line and before anything stands on it.
    final middle = height ~/ 2;
    final ground = [for (var c = 0; c < 3; c++) at(6 * scale, middle, c)];
    bool drawn(int x, int y) {
      var off = 0;
      for (var c = 0; c < 3; c++) {
        off = math.max(off, (at(x, y, c) - ground[c]).abs());
      }
      return off > 60;
    }

    return [
      for (var x = 4 * scale; x < width - 4 * scale; x++)
        if ([for (var y = middle - 10 * scale; y < middle + 10 * scale; y++) y]
            .any((y) => drawn(x, y)))
          x / scale,
    ];
  }))!;
  final runs = <({double from, double to})>[];
  for (final x in columns) {
    if (runs.isNotEmpty && x - runs.last.to < apart) {
      runs.last = (from: runs.last.from, to: x + 1 / scale);
    } else {
      runs.add((from: x, to: x + 1 / scale));
    }
  }
  if (Directionality.of(tester.element(pill)) == TextDirection.ltr) return runs;
  return [
    for (final run in runs.reversed)
      (from: rect.width - run.to, to: rect.width - run.from),
  ];
}

/// Checks that what is drawn in [pill], [count] things, looks even: as far from one to the
/// next all along, and from the first and the last to the pill's ends. It gives back
/// how far that is, inside and at the ends.
Future<({double gap, double end})> expectEven(
  WidgetTester tester,
  Finder pill, {
  required int count,
  required String reason,
}) async {
  final drawn = await drawnAcross(tester, pill);
  expect(drawn, hasLength(count), reason: '$reason: $drawn');
  final gaps = [
    for (var i = 1; i < count; i++) drawn[i].from - drawn[i - 1].to,
  ];
  final ends = [drawn.first.from, tester.getSize(pill).width - drawn.last.to];
  for (final (which, what) in [(gaps, 'inside'), (ends, 'at its ends')]) {
    expect(
      which.reduce(math.max) - which.reduce(math.min),
      // Linux draws the edges of a glyph up to a quarter further than a Mac.
      lessThanOrEqualTo(1.75),
      reason: '$reason: $which $what',
    );
  }
  double mean(List<double> of) => of.reduce((a, b) => a + b) / of.length;
  return (gap: mean(gaps), end: mean(ends));
}
