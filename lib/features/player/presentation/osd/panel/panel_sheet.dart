import 'package:flutter/painting.dart';
import 'package:sky_player_mpv/osd.dart';

import '../../view_models/player_panel_metrics.dart';
import '../osd_look.dart';

/// The surface of a panel beside the film, on mpv's screen: the options and the
/// party stand on the same one.
final class PanelSheet {
  factory PanelSheet(OsdLook look, {required DeviceClass device}) {
    final window = Offset.zero & look.metrics.window;
    final metrics = PanelMetrics(
      device: device,
      window: window.size,
      safeArea: look.metrics.safeArea,
      rtl: look.mirrored,
    );
    final Size(:width, :height) = metrics.size;
    return PanelSheet._(
      look,
      metrics,
      metrics.fromBelow
          ? Rect.fromLTWH(0, window.bottom - height, width, height)
          : Rect.fromLTWH(
              look.mirrored ? 0 : window.right - width,
              0,
              width,
              height,
            ),
    );
  }

  /// One that lies over nothing: it has [width] dp of the window to itself, beside
  /// the film, and all of its height.
  factory PanelSheet.beside(
    OsdLook look, {
    required DeviceClass device,
    required double width,
  }) {
    final window = look.metrics.window;
    return PanelSheet._(
      look,
      PanelMetrics(
        device: device,
        window: window,
        safeArea: look.metrics.safeArea,
        rtl: look.mirrored,
      ),
      Rect.fromLTWH(
        look.mirrored ? 0 : window.width - width,
        0,
        width,
        window.height,
      ),
      isBeside: true,
    );
  }

  const PanelSheet._(
    this._look,
    this.metrics,
    this.place, {
    this._isBeside = false,
  });

  /// Whether a panel on this screen comes from below, and not from the side.
  static bool isFromBelow(OsdLook look) => PanelMetrics(
    device: look.metrics.device,
    window: look.metrics.window,
  ).fromBelow;

  final bool _isBeside;

  final OsdLook _look;
  final PanelMetrics metrics;

  /// In dp.
  final Rect place;

  /// What its edges leave.
  Rect get inner => metrics.insets.deflateRect(place);

  /// How far out of the window it is before it comes in, in pixels.
  Offset get away =>
      (metrics.fromBelow
          ? Offset(0, place.height)
          : Offset(_look.mirrored ? -place.width : place.width, 0)) *
      _look.scale;

  /// The surface. It is square and has no rim: beside the film its colour alone
  /// parts it from the picture. From below it has round upper corners, as a sheet.
  List<OsdPart> draw(String id) {
    final corner = Radius.circular(metrics.corner.x * _look.scale);
    return [
      OsdBox(
        _look.rect(place),
        id: id,
        fill: _look.metrics.colors.sheet,
        radius: metrics.fromBelow && !_isBeside
            ? BorderRadius.vertical(top: corner)
            : BorderRadius.zero,
      ),
    ];
  }
}
