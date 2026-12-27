import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/painting.dart' show EdgeInsets, Size, TextScaler;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show PlayerEngine, SubtitleStyle;

import '../../settings/settings.dart' show PlayerSettings;
import '../domain/subtitle_style.dart' show LinesPlace, LinesRoom, SubtitleRoom;
import 'engine_settings.dart' show engineSubtitleStyleFrom;

/// The player's window, as far as it has a say in where an engine's lines stand:
/// how large it and the system's text are, how much of its lower edge the [bars]
/// take, what the discs leave the lines while they are up ([between]), and what
/// the options panel or the card of the next episode covers of the engine's picture
/// at a side ([covered]).
typedef LinesWindow = ({
  Size size,
  TextScaler textScaler,
  double bars,
  LinesRoom? between,
  EdgeInsets covered,
});

/// The parts of its picture that an engine keeps its lines out of.
typedef _Insets = ({double bottom, double left, double right});

/// What the engine is told of the lines that it draws itself: how they look, by
/// the viewer's settings, and how far they stand from the lower edge and from the
/// sides, by the window. While the discs are up the window has a say in both, so it is put
/// together here, whichever of the two has changed, and the engine hears only
/// what is new to it.
final class EngineSubtitles {
  EngineSubtitles(this._engine);

  final PlayerEngine _engine;

  PlayerSettings _settings = const PlayerSettings();
  bool _overStyled = false;
  LinesWindow? _window;

  /// What the engine was told last.
  SubtitleStyle? _style;
  _Insets _insets = _none;

  static const _Insets _none = (bottom: 0, left: 0, right: 0);

  /// The viewer's look is that of [settings], with [overStyled] also for
  /// subtitles that bring one of their own.
  void dress(PlayerSettings settings, {required bool overStyled}) {
    _settings = settings;
    _overStyled = overStyled;
    _tell();
  }

  /// The lines stand in [window], on Android. mpv's own window sees to it itself.
  void place(LinesWindow window) {
    if (window == _window) return;
    _window = window;
    _tell();
  }

  /// Best effort. An engine shows what it can of it, and nothing about the rest
  /// is worth a word to the viewer.
  void _tell() {
    final (style, insets) = _now;
    if (style != _style) {
      _style = style;
      unawaited(_engine.setSubtitleStyle(style));
    }
    if (insets != _insets) {
      _insets = insets;
      unawaited(
        _engine.setSubtitleInsets(
          bottomFraction: insets.bottom,
          leftFraction: insets.left,
          rightFraction: insets.right,
        ),
      );
    }
  }

  (SubtitleStyle, _Insets) get _now {
    final style = engineSubtitleStyleFrom(_settings, overStyled: _overStyled);
    final window = _window;
    if (window == null || window.size.isEmpty) return (style, _none);

    final (:size, :textScaler, :bars, :between, :covered) = window;
    double share(double part) => (part / size.height).clamp(0.0, 1.0);
    _Insets above(double part) => (
      bottom: share(part),
      left: (covered.left / size.width).clamp(0.0, 1.0),
      right: (covered.right / size.width).clamp(0.0, 1.0),
    );
    final room = SubtitleRoom.android(_settings, size, textScaler);
    LinesPlace at({LinesRoom? between}) => room.place(
      bars: bars,
      between: between,
      left: covered.left,
      right: covered.right,
    );
    final place = at(between: between);
    if (place == at()) return (style, above(bars));
    // The larger of the two gaps counts, so neither may be larger than the place.
    return (
      style.copyWith(
        fontScale: place.size,
        bottomOffsetFraction: math.min(
          style.bottomOffsetFraction,
          share(place.bottom),
        ),
      ),
      above(math.min(bars, place.bottom)),
    );
  }
}
