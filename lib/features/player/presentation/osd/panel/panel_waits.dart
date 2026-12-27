import 'dart:ui' show Rect;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show Listenable;
import 'package:sky_player_mpv/osd.dart';

import '../osd_host.dart';
import '../osd_look.dart';
import '../osd_motion.dart' show OsdRides;
import '../spinner_scene.dart' show spinnerTurn;
import 'panel_pen.dart' show PanelSpinner;

/// What turns in a panel. It is drawn again and again, and the panel isn't.
final class PanelWaits implements OsdRides {
  const PanelWaits(
    this.news, {
    required this.on,
    required this._spinners,
    required this._clip,
  });

  /// The panel, whose picture has to be drawn before this one.
  @override
  final Listenable news;

  @override
  final OsdLayer on;

  /// Those of its last picture, and where they may show, in pixels.
  final List<PanelSpinner> Function() _spinners;
  final Rect Function() _clip;

  @override
  Duration? get beat => const Duration(milliseconds: 40);

  @override
  String? get barrier => null;

  @override
  OsdScene? scene(OsdLook look) {
    final spinners = _spinners();
    if (spinners.isEmpty) return null;
    final turn = spinnerTurn.inMilliseconds;
    final turned = clock.now().millisecondsSinceEpoch % turn / turn;
    return OsdScene([
      OsdGroup([
        for (final PanelSpinner(:place, :stroke, :arc, :ring) in spinners)
          OsdArc(
            center: place.center,
            radius: place.width / 2,
            width: stroke,
            color: arc,
            track: ring,
            start: turned,
            sweep: 0.25,
          ),
      ], clip: _clip()),
    ]);
  }
}
