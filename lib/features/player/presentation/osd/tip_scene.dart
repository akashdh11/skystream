import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart' show NfType;
import 'package:sky_player_mpv/osd.dart';

import 'osd_look.dart';

/// What the part at [target] is called, beside it: below where there is room,
/// else above it. As the app's own tooltips are.
OsdScene tipScene(OsdLook look, String label, Rect target) {
  const margin = 10.0;
  const toMiddle = 24.0;
  const inset = Offset(8, 4);
  final metrics = look.metrics;
  final screen = metrics.window;
  final style = NfType.forDevice(metrics.device).label
      .copyWith(color: metrics.colors.text1);
  final room = screen.width - 2 * margin - 2 * inset.dx;
  final lineHeight = look.lineHeight(style);
  final size = Size(
    look.fit(label, style, room: room).width + 2 * inset.dx,
    math.max(24, lineHeight + 2 * inset.dy),
  );
  final middle = target.center;
  final below = middle.dy + toMiddle;
  final place =
      Offset(
        (middle.dx - size.width / 2).clamp(
          margin,
          math.max(margin, screen.width - margin - size.width),
        ),
        below + size.height <= screen.height - margin
            ? below
            : middle.dy - toMiddle - size.height,
      ) &
      size;
  return OsdScene([
    look.box(
      place,
      fill: metrics.colors.surface4,
      radius: 8,
      outline: metrics.colors.hairline,
    ),
    look.text(
      label,
      style,
      at: Offset(place.center.dx, place.center.dy - lineHeight / 2),
      align: OsdAlign.center,
      width: size.width - 2 * inset.dx,
    ),
  ]);
}
