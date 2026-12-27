import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:sky_player_mpv/osd.dart';

import '../view_models/player_stats.dart';
import 'osd_look.dart';

/// The numbers of the film that plays, in a corner of the picture: what
/// `StatsOverlay` is in the app's own window. No part of it takes the pointer.
OsdScene? figuresScene(OsdLook look, PlayerStatsModel stats) {
  final metrics = look.metrics;
  final inset = metrics.bubbleInset;
  final Rect(:top, width: room, height: most) = metrics.statsOverlayRoom;
  final wide = math.min(room, metrics.statsOverlayWidth);
  if (stats.lines.isEmpty || most <= 0) return null;

  // The numbers begin beside the longest of the names.
  final names = [
    for (final line in stats.lines) look.widthOf(line.label, metrics.small),
  ].reduce(math.max);
  final from = names.ceilToDouble() + inset;
  final beside = wide - 2 * inset - from;
  final left = look.mirrored
      ? metrics.window.width - metrics.side - wide
      : metrics.side;
  double x(double from) =>
      look.mirrored ? left + wide - inset - from : left + inset + from;
  final start = look.mirrored ? OsdAlign.right : OsdAlign.left;

  final parts = <OsdPart>[];
  var y = top + inset;
  for (final (:label, :value) in stats.lines) {
    // What doesn't fit is the engine's own, which comes last.
    if (y >= top + most) break;
    const lines = 4;
    final high = look
        .fit(value, metrics.stat, room: beside, maxLines: lines)
        .lines;
    parts
      ..add(look.text(label, metrics.small, at: Offset(x(0), y), align: start))
      ..add(
        look.text(
          value,
          metrics.stat,
          at: Offset(x(from), y),
          align: start,
          width: beside,
          maxLines: lines,
          direction: TextDirection.ltr,
        ),
      );
    y += math.max(
      // A paragraph is whole dp high, and many of them stand below each other.
      look.lineHeight(metrics.small).ceilToDouble(),
      high * look.lineHeight(metrics.stat),
    );
  }
  final box = Rect.fromLTWH(left, top, wide, math.min(y + inset - top, most));
  return OsdScene([
    look.box(box, fill: metrics.sayFill, radius: metrics.bubbleRadius),
    OsdGroup(parts, clip: look.rect(box)),
  ]);
}
