import 'dart:async';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'mpv_subtitles.dart';

/// How the subtitles look, and how high they are over what covers the lower edge of
/// the film. Both outlive that.
///
/// They belong together: mpv lifts a line by a part of what is above its own margin,
/// and the margin is a matter of the look.
final class SubtitleHeight {
  /// [keep] has mpv follow what this comes to.
  SubtitleHeight({required this._keep});

  final Future<void> Function(Map<String, Object> settings) _keep;

  SubtitleStyle _style = const SubtitleStyle();
  double _covered = 0;
  bool _haveOwnPlaces = false;

  Future<void> setStyle(SubtitleStyle style) {
    _style = style;
    return _keep({...subtitleStyleOptions(style), if (_covered != 0) ..._lift});
  }

  /// Lifts them over the lower [part] of the window's height.
  Future<void> setCovered(double part) {
    _covered = part;
    return _keep(_lift);
  }

  /// Whether what shows has its places from its file ([hasOwnPlaces]).
  set areInOwnPlaces(bool value) {
    if (value == _haveOwnPlaces) return;
    _haveOwnPlaces = value;
    if (_covered != 0) unawaited(_keep(_lift));
  }

  Map<String, Object> get _lift =>
      subtitleInsetOptions(_covered, lines: _haveOwnPlaces ? null : _style);
}
