import 'package:flutter/painting.dart' show BorderRadius, Color, Offset;
import 'package:nightfall/nightfall.dart' show NfMotion, NfSizes;
import 'package:sky_player_mpv/osd.dart';

import 'osd_look.dart';

/// How long the spinner takes for a turn.
final Duration spinnerTurn = const NfMotion().spinnerTurn;

/// The kit's large spinner in the middle of the screen, [turned] so far of a
/// whole turn. It has a disc under it, as the picture may be white.
OsdScene spinnerScene(OsdLook look, double turned) {
  final metrics = look.metrics;
  final sizes = NfSizes.forDevice(metrics.device);
  final center = metrics.window.center(Offset.zero);
  final disc = look.square(center, metrics.playFace);
  return OsdScene([
    OsdBox(
      disc,
      fill: metrics.middleFill,
      radius: BorderRadius.circular(disc.width / 2),
    ),
    spinnerPart(
      look,
      center: center,
      side: sizes.spinnerL,
      stroke: sizes.spinnerStrokeL,
      color: metrics.waits,
      turned: turned,
    ),
  ]);
}

/// A spinner of the kit's, [side] dp wide.
OsdArc spinnerPart(
  OsdLook look, {
  required Offset center,
  required double side,
  required double stroke,
  required Color color,
  required double turned,
}) {
  final place = look.square(center, side);
  return OsdArc(
    center: place.center,
    radius: place.width / 2,
    width: look.px(stroke),
    color: color,
    track: look.metrics.colors.spinnerRing,
    start: turned % 1,
    sweep: 0.25,
  );
}
