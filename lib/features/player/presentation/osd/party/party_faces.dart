import 'package:flutter/painting.dart';
import 'package:sky_player_mpv/osd.dart';

import '../../../../../common/playback/window_party.dart' show PartyLook;
import '../osd_look.dart';

/// Somebody's face, [size] dp wide round [center]: a disc with two eyes and a
/// mouth, the same for all, in the colours of theirs. The app's own window has a
/// drawing for each. The host has a small crown.
List<OsdPart> partyFace(
  OsdLook look,
  PartyLook face, {
  required Offset center,
  required double size,
  bool isHost = false,
}) {
  final disc = look.square(center, size);
  return [
    _dot(disc.center, disc.width / 2, face.ground),
    // Drawn in a square of 100, as the app's.
    for (final x in const [38.0, 62.0])
      _dot(
        disc.topLeft + Offset(x, 44) * (disc.width / 100),
        disc.width * .06,
        face.ink,
      ),
    OsdArc(
      center: disc.topLeft + const Offset(50, 45.2) * (disc.width / 100),
      radius: disc.width * .248,
      width: disc.width * .06,
      color: face.ink,
      start: .369,
      sweep: .262,
    ),
    if (isHost) ..._crown(look, disc),
  ];
}

OsdBox _dot(Offset center, double radius, Color fill) => OsdBox(
  Rect.fromCircle(center: center, radius: radius),
  fill: fill,
  radius: BorderRadius.circular(radius),
);

/// It reaches out of the face at its foot, where a line ends: a band with two
/// bites out of its upper edge, which leave three points.
List<OsdPart> _crown(OsdLook look, Rect face) {
  final colors = look.metrics.colors;
  final out = face.width / 10;
  final size = face.width * .45;
  final corner = Offset(
    look.mirrored ? face.left - out : face.right + out - size,
    face.bottom + out - size,
  );
  final one = size / 20;
  Offset at(double x, double y) => corner + Offset(x, y) * one;
  return [
    _dot(at(10, 10), 10 * one, colors.sheet),
    OsdBox(Rect.fromPoints(at(4, 5.9), at(16, 14.5)), fill: colors.skip),
    for (final x in const [6.9, 13.1])
      _dot(at(x, 5.9), 2.9 * one, colors.sheet),
  ];
}
