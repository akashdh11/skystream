import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:sky_player_mpv/osd.dart';

import '../screen/player_clock_view.dart' show figureRoom;
import '../view_models/said_look.dart';
import 'osd_look.dart';

/// What the player has just said, over the picture, and below its title while that
/// is up ([titleUp]). No part of it takes the pointer.
OsdScene feedbackScene(
  OsdLook look,
  List<SaidLook> said, {
  required bool titleUp,
}) => OsdScene([
  for (final one in said)
    ...switch (one) {
      final SaidPill pill => _pill(look, pill, titleUp: titleUp),
      final SaidDisc disc => _disc(look, disc),
      final SaidRail rail => _rail(look, rail),
    },
]);

List<OsdPart> _pill(OsdLook look, SaidPill pill, {required bool titleUp}) {
  final metrics = look.metrics;
  final inset = metrics.pillInset;
  final gap = inset / 2;
  final beside = 2 * inset + metrics.pillGlyph + gap;
  final (:width, :lines) = look.fit(
    pill.text,
    metrics.said,
    room: metrics.window.width - 2 * metrics.side - beside,
    maxLines: 2,
  );
  final textHeight = lines * look.lineHeight(metrics.said);
  final height = math.max(
    metrics.pill,
    math.max(textHeight, metrics.pillGlyph) + inset,
  );
  final place = Rect.fromLTWH(
    (metrics.window.width - beside - width) / 2,
    metrics.pillTop(titleUp: titleUp),
    beside + width,
    height,
  );
  double x(double from) =>
      look.mirrored ? place.right - from : place.left + from;
  return [
    look.box(place, fill: metrics.sayFill, radius: metrics.pill / 2),
    look.icon(
      pill.glyph,
      center: Offset(x(inset + metrics.pillGlyph / 2), place.center.dy),
      size: metrics.pillGlyph,
      color: metrics.icon,
    ),
    look.text(
      pill.text,
      metrics.said,
      at: Offset(
        x(inset + metrics.pillGlyph + gap),
        place.center.dy - textHeight / 2,
      ),
      align: look.mirrored ? OsdAlign.right : OsdAlign.left,
      width: width,
      maxLines: 2,
    ),
  ];
}

List<OsdPart> _disc(OsdLook look, SaidDisc disc) {
  final metrics = look.metrics;
  final center = Offset(
    disc.forward ? metrics.window.width - metrics.burstIn : metrics.burstIn,
    metrics.window.height / 2,
  );
  final plain = look.unscaled;
  final lineHeight = plain.lineHeight(metrics.burstText);
  final top = center.dy - (metrics.burstGlyph + lineHeight) / 2;
  return [
    look.disc(center, metrics.burst, metrics.burstFill),
    look.icon(
      disc.forward
          ? Icons.keyboard_double_arrow_right_outlined
          : Icons.keyboard_double_arrow_left_outlined,
      center: Offset(center.dx, top + metrics.burstGlyph / 2),
      size: metrics.burstGlyph,
      color: metrics.icon,
    ),
    plain.text(
      disc.text,
      metrics.burstText,
      at: Offset(center.dx, top + metrics.burstGlyph),
      align: OsdAlign.center,
    ),
  ];
}

List<OsdPart> _rail(OsdLook look, SaidRail rail) {
  final metrics = look.metrics;
  final insets = metrics.railInsets;
  final line = metrics.railLine;
  final textHeight = look.lineHeight(metrics.figures);
  final width =
      insets.horizontal +
      [
        // As in the app's window: the rail doesn't jump with its number.
        figureRoom('100%', metrics.figures, metrics),
        line.width,
        metrics.railGlyph,
      ].reduce(math.max);
  final height =
      insets.vertical +
      textHeight +
      line.height +
      metrics.railGlyph +
      2 * metrics.railGap;
  final place = Rect.fromLTWH(
    rail.left
        ? metrics.railSide
        : metrics.window.width - metrics.railSide - width,
    (metrics.window.height - height) / 2,
    width,
    height,
  );
  final middle = place.center.dx;
  final textTop = place.top + insets.top;
  final track = Rect.fromLTWH(
    middle - line.width / 2,
    textTop + textHeight + metrics.railGap,
    line.width,
    line.height,
  );
  return [
    look.box(place, fill: metrics.sayFill, radius: 28),
    look.text(
      rail.text,
      metrics.figures,
      at: Offset(middle, textTop),
      align: OsdAlign.center,
    ),
    ..._level(look, track, rail),
    look.icon(
      rail.glyph,
      center: Offset(
        middle,
        track.bottom + metrics.railGap + metrics.railGlyph / 2,
      ),
      size: metrics.railGlyph,
      color: metrics.icon,
    ),
  ];
}

/// The rail's line, filled from below. Each stretch is the whole line behind a
/// clip, so its round ends stay its own.
List<OsdPart> _level(OsdLook look, Rect track, SaidRail rail) {
  final metrics = look.metrics;
  OsdPart fill(double from, double to, Color color) => OsdGroup(
    [look.box(track, fill: color, radius: track.width / 2)],
    clip: look.rect(
      Rect.fromLTRB(
        track.left,
        track.bottom - track.height * to,
        track.right,
        track.bottom - track.height * from,
      ),
    ),
  );
  final level = rail.level.clamp(0.0, 1.0);
  final own = math.min(level, rail.boostFrom);
  return [
    // As in the app's window, what is filled lies over the whole track.
    look.box(track, fill: metrics.track, radius: track.width / 2),
    if (own > 0) fill(0, own, metrics.icon),
    if (level > own) fill(own, level, metrics.boost),
  ];
}
