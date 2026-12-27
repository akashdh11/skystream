import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:sky_player_mpv/osd.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../view_models/figure.dart';
import '../view_models/player_places.dart';
import '../view_models/torrent_stats.dart';
import 'osd_look.dart';

/// How the torrent that plays is doing: its speed, its peers and how much of it
/// is there. No part of it takes the pointer. Null while it gives way to a disc
/// ([discsUp]); [noticeUp]: whether the player says at the top what the film
/// waits for.
OsdScene? torrentScene(
  OsdLook look,
  TorrentStats stats,
  AppLocalizations l10n, {
  required bool discsUp,
  required bool noticeUp,
}) {
  final metrics = look.metrics;
  final inset = metrics.cardInset;
  final gap = inset * 2 / 3;
  final glyph = metrics.pillGlyph;
  final name = look.lineHeight(metrics.said);
  final small = look.lineHeight(metrics.small);
  final head = math.max(glyph, name);
  final figures = math.max(glyph, name + small);
  final line = stats.share == null ? 0.0 : metrics.statsLine + gap;
  final width = metrics.statsWidth;
  final card = metrics.statsPlace(
    Size(width, 2 * inset + head + gap + figures + gap + line + small),
    direction: look.direction,
    discsUp: discsUp,
    noticeUp: noticeUp,
  );
  if (card == null) return null;
  final inside = card.deflate(inset);

  // From where a line starts, on the right in a mirrored script.
  double x(double from) =>
      look.mirrored ? inside.right - from : inside.left + from;
  OsdText text(
    String text,
    TextStyle style, {
    required double from,
    required double middle,
    required double room,
    bool atEnd = false,
  }) => look.text(
    text,
    style,
    at: Offset(x(from), middle - look.lineHeight(style) / 2),
    align: atEnd != look.mirrored ? OsdAlign.right : OsdAlign.left,
    width: room,
  );

  /// As large as there is room for: half a number says nothing.
  OsdText whole(
    String of,
    TextStyle style, {
    required double from,
    required double middle,
    required double room,
  }) {
    final width = look.widthOf(of, style);
    return text(
      of,
      width <= room
          ? style
          : style.copyWith(fontSize: style.fontSize! * room / width),
      from: from,
      middle: middle,
      room: math.max(room, 1) + 1,
    );
  }

  OsdIcon icon(IconData glyphOf, Color color, double from, double middle) =>
      look.icon(
        glyphOf,
        center: Offset(x(from + glyph / 2), middle),
        size: glyph,
        color: color,
      );

  // Its digits are equally wide, so nothing moves as they count.
  TextStyle counts(TextStyle style) =>
      style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  final headMiddle = inside.top + head / 2;
  final figuresMiddle = inside.top + head + gap + figures / 2;
  final column = (inside.width - gap) / 2;
  List<OsdPart> counted(
    double from,
    IconData glyphOf,
    String value,
    String of,
  ) {
    final beside = glyph + inset * 2 / 3;
    return [
      icon(glyphOf, metrics.small.color!, from, figuresMiddle),
      whole(
        figure(value, l10n),
        counts(metrics.said),
        from: from + beside,
        middle: figuresMiddle - small / 2,
        room: column - beside,
      ),
      whole(
        of,
        metrics.small,
        from: from + beside,
        middle: figuresMiddle + name / 2,
        room: column - beside,
      ),
    ];
  }

  final percent = switch (stats.percent) {
    final percent? => figure(percent, l10n),
    null => null,
  };
  final percentWidth = percent == null
      ? 0.0
      : look.widthOf(percent, counts(metrics.small)) + gap;
  final lastMiddle = inside.bottom - small / 2;
  return OsdScene([
    look.box(
      card,
      fill: metrics.card,
      radius: metrics.cardRadius,
      outline: metrics.edge,
    ),
    icon(Icons.downloading_outlined, metrics.icon, 0, headMiddle),
    text(
      look.own(stats.name),
      metrics.said,
      from: glyph + gap,
      middle: headMiddle,
      room: inside.width - glyph - gap,
    ),
    ...counted(0, Icons.download_outlined, stats.speed, l10n.speed),
    ...counted(
      column + gap,
      Icons.people_outlined,
      stats.peers,
      l10n.seedsPeers,
    ),
    if (stats.share case final share?)
      ..._share(
        look,
        Rect.fromLTWH(
          inside.left,
          inside.bottom - small - gap - metrics.statsLine,
          inside.width,
          metrics.statsLine,
        ),
        share,
      ),
    whole(
      figure(stats.amount, l10n),
      counts(metrics.small),
      from: 0,
      middle: lastMiddle,
      room: inside.width - percentWidth,
    ),
    if (percent != null)
      text(
        percent,
        counts(metrics.small),
        from: inside.width,
        middle: lastMiddle,
        room: percentWidth,
        atEnd: true,
      ),
  ]);
}

/// How much is there, from where the text starts. It is no place in the film, so
/// it is mirrored with the card.
List<OsdPart> _share(OsdLook look, Rect line, double share) {
  final metrics = look.metrics;
  final radius = line.height / 2;
  final there = line.width * share;
  return [
    look.box(line, fill: metrics.track, radius: radius),
    if (there > 0)
      OsdGroup(
        [look.box(line, fill: metrics.played, radius: radius)],
        clip: look.rect(
          Rect.fromLTWH(
            look.mirrored ? line.right - there : line.left,
            line.top,
            there,
            line.height,
          ),
        ),
      ),
  ];
}
