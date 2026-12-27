import 'dart:ui';

import 'package:collection/collection.dart';

import 'host_info.dart';

/// A screen as Flutter tells of it.
typedef HostScreen = ({Size size, double scale});

/// How many pixels each screen of this computer has, as well as anybody knows.
final class ScreenSizes {
  ScreenSizes(this._host);

  final MpvHostInfo _host;

  double? _width;
  double? _height;

  /// The screen that these two are of. mpv keeps silent once its window is gone,
  /// and another one may be there by then.
  HostScreen? _screen;

  /// mpv has told [value] of its property [name], which can be any.
  void hear(String name, Object? value) {
    if (value is! num || value <= 0) return;
    switch (name) {
      case 'display-width':
        _width = value.toDouble();
      case 'display-height':
        _height = value.toDouble();
      default:
        return;
    }
    _screen = _host.screens().singleOrNull;
  }

  /// Those of now. Empty if nobody knows of a screen.
  ///
  /// On Wayland Flutter's numbers leave room for a guess. mpv knows better once
  /// its window has been up, but only of the screen that it is on.
  List<Size> get all {
    final screens = _host.screens().where((it) => !it.size.isEmpty);
    if (!_isGuess) {
      final isX11 = _host.platform == MpvPlatform.linux;
      return [
        for (final (:size, :scale) in screens) isX11 ? size * scale : size,
      ];
    }
    final seen = switch ((_width, _height)) {
      (final width?, final height?) => Size(width, height),
      _ => null,
    };
    final isStillThere = _screen != null && screens.singleOrNull == _screen;
    if (seen != null && isStillThere) return [seen];
    return [for (final (:size, :scale) in screens) guessOnWayland(size, scale)];
  }

  bool get _isGuess =>
      _host.platform == MpvPlatform.linux && _host.isWaylandSession;

  /// The pixels of a screen that GTK says is [size] at [scale].
  ///
  /// That size is right, but the scale is the next whole number: a screen of 1080
  /// lines at 125 % has a size of 864 at a scale of 2. People set quarters. So it
  /// is taken for the smallest usual screen that a quarter leads to; else for the
  /// tallest one that there is room for. Too small a guess makes the first film a
  /// little less sharp, too large a one makes it a needless load.
  static Size guessOnWayland(Size size, double scale) {
    final height = size.shortestSide;
    if (scale <= 1) return size;
    // At 125 %, 1200 lines look like 1440 at 150 %, but for the screen's shape.
    final is16To10 = (size.longestSide / height - 1.6).abs() < 0.01;
    final heights = is16To10 ? _usualOf16To10 : _usual;
    final usual = heights.firstWhereOrNull((lines) {
      final quarters = lines / height * 4;
      return quarters > (scale - 1) * 4 + 0.01 &&
          quarters < scale * 4 + 0.01 &&
          (quarters - quarters.round()).abs() < 0.01;
    });
    final most = height * scale;
    final lines = usual ?? heights.lastWhereOrNull((it) => it <= most) ?? most;
    return size * (lines / height);
  }

  static const _usual = [720, 1080, 1440, 2160, 4320];
  static const _usualOf16To10 = [800, 1200, 1600, 1800, 2400];
}
