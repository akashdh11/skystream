import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'mpv_picture.dart';
import 'mpv_subtitles.dart';

/// Where the picture is in the window: how much of that it leaves free, how it
/// fills the rest, how much larger it is, and how far it was moved. How much of
/// the window's sides the subtitles leave free belongs to it, as mpv counts that
/// by the picture. All of it outlives the film.
final class PicturePlace {
  /// [window] is how big that is, or null where there is none to know of. [keep]
  /// has mpv follow what this comes to. [hasMarginRight]: see
  /// [subtitleMarginOptions], and [hasRoom]: see [subtitleRoomOptions]. Once there
  /// is a picture, both are known.
  PicturePlace({
    required this._window,
    required this._keep,
    required this._hasMarginRight,
    required this._hasRoom,
  }) {
    _window?.addListener(_moveAgain);
  }

  final ValueListenable<Size>? _window;
  final Future<void> Function(Map<String, Object> settings) _keep;
  final bool Function() _hasMarginRight;
  final bool Function() _hasRoom;

  Size _picture = Size.zero;
  VideoFit _fit = VideoFit.fit;
  double _scale = 1;
  double _panX = 0;
  double _panY = 0;

  /// What the picture leaves free, and what the subtitles do.
  ({double left, double right}) _insets = (left: 0, right: 0);
  ({double left, double right}) _subtitleInsets = (left: 0, right: 0);
  bool _hasStyledLines = false;

  /// The size the picture is meant to be shown at.
  set picture(Size size) {
    _picture = size;
    _moveAgain();
  }

  /// Whether the subtitle that shows is a file with styles and places of its own.
  set hasStyledLines(bool value) {
    if (value == _hasStyledLines) return;
    _hasStyledLines = value;
    if (_hasInsets) unawaited(_keep(_margins));
  }

  /// Leaves these parts of the window's width free of the picture.
  Future<void> setInsets({required double left, required double right}) {
    _insets = (left: left, right: right);
    return _keep({..._room, ..._transform, ..._margins});
  }

  Future<void> setFit(VideoFit fit) {
    _fit = fit;
    return _keep({
      ...fitOptions(fit),
      if (_hasInsets) ..._room,
      ..._transform,
      if (_hasMargins) ..._margins,
    });
  }

  /// Keeps subtitles off these parts of the window's width.
  Future<void> setSubtitleMargins({
    required double left,
    required double right,
  }) {
    _subtitleInsets = (left: left, right: right);
    return _keep(_margins);
  }

  Future<void> setTransform({
    required double scale,
    required double panX,
    required double panY,
  }) {
    _scale = scale;
    _panX = panX;
    _panY = panY;
    return _keep(_transform);
  }

  void dispose() => _window?.removeListener(_moveAgain);

  /// The same place is another number to mpv when one of the sizes changes.
  void _moveAgain() {
    if (_hasInsets && _fit == VideoFit.stretch) unawaited(_keep(_room));
    if (_panX != 0 || _panY != 0) unawaited(_keep(_transform));
    if (_hasMargins) unawaited(_keep(_margins));
  }

  Size get _area => _window?.value ?? Size.zero;

  Size get _roomSize => roomOf(_area, left: _insets.left, right: _insets.right);

  bool get _hasInsets => _insets.left != 0 || _insets.right != 0;

  Map<String, Object> get _room => roomOptions(
    left: _insets.left,
    right: _insets.right,
    fit: _fit,
    area: _area,
    video: _picture,
  );

  Map<String, Object> get _transform => transformOptions(
    scale: _scale,
    panX: _panX,
    panY: _panY,
    fit: _fit,
    area: _roomSize,
    video: _picture,
  );

  bool get _hasMargins =>
      _hasInsets || _subtitleInsets.left != 0 || _subtitleInsets.right != 0;

  /// mpv lays the lines of a text file over the whole window, so they keep off
  /// what the picture leaves free. In a file with styles of its own the lines
  /// have their margins from there. They would go over the window as well where
  /// they show in the app's look, so mpv is to keep them on the picture. So it is
  /// where one margin counts for both sides: the lines would be in the middle of
  /// the window. Every line has its margins from the picture then.
  ///
  /// What has a place of its own is laid into the rest of the window, also where a
  /// picture that is cropped beside something would let it go on below that.
  Map<String, Object> get _margins {
    final hasMarginRight = _hasMarginRight();
    final areOnPicture = _hasInsets && (_hasStyledLines || !hasMarginRight);
    double margin(double picture, double lines) =>
        areOnPicture ? math.max(0, lines - picture) : math.max(picture, lines);
    return {
      ...subtitleMarginOptions(
        left: margin(_insets.left, _subtitleInsets.left),
        right: margin(_insets.right, _subtitleInsets.right),
        fit: _fit,
        area: _area,
        video: _picture,
        room: _roomSize,
        hasMarginRight: hasMarginRight,
      ),
      'sub-use-margins': !areOnPicture,
      if (_hasRoom())
        ...subtitleRoomOptions(
          left: math.max(_insets.left, _subtitleInsets.left),
          right: math.max(_insets.right, _subtitleInsets.right),
        ),
    };
  }
}
