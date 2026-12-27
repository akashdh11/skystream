import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// How the picture fills the window.
Map<String, Object> fitOptions(VideoFit fit) => {
  'keepaspect': fit != VideoFit.stretch,
  'panscan': fit == VideoFit.crop ? 1.0 : 0.0,
  'video-unscaled': fit == VideoFit.original ? 'yes' : 'no',
};

/// Leaves [left] and [right], parts of [area]'s width, free of the picture, which
/// fills the rest as [fit] says. [area] is the window, and [video] is the size
/// the picture is meant to be shown at.
///
/// mpv leaves nothing free with [VideoFit.stretch], as it then goes by no shape at
/// all. So the picture keeps its shape there, and each side is made as much
/// longer as that leaves of the room. While one of the sizes isn't known, it
/// fits. mpv takes one option after the other, and no frame between two of them
/// is to look like neither: so what tells it to go by the shape comes last, and
/// goes first.
Map<String, Object> roomOptions({
  required double left,
  required double right,
  required VideoFit fit,
  required Size area,
  required Size video,
}) {
  final leavesFree = left != 0 || right != 0;
  var (scaleX, scaleY) = (1.0, 1.0);
  final room = roomOf(area, left: left, right: right);
  if (leavesFree &&
      fit == VideoFit.stretch &&
      !room.isEmpty &&
      !video.isEmpty) {
    final perWidth = room.width / video.width;
    final perHeight = room.height / video.height;
    final fitted = math.min(perWidth, perHeight);
    (scaleX, scaleY) = (perWidth / fitted, perHeight / fitted);
  }
  return {
    if (!leavesFree) 'keepaspect': fit != VideoFit.stretch,
    'video-margin-ratio-left': left.clamp(0.0, 1.0),
    'video-margin-ratio-right': right.clamp(0.0, 1.0),
    'video-scale-x': scaleX,
    'video-scale-y': scaleY,
    if (leavesFree) 'keepaspect': true,
  };
}

/// What is left of [window] for the picture.
Size roomOf(Size window, {required double left, required double right}) =>
    Size(window.width * (1 - left - right).clamp(0.0, 1.0), window.height);

/// Scales the picture by [scale] and moves it by [panX] and [panY], fractions of
/// [area], the room it has in the window, in pixels. [video] is the size the
/// picture is meant to be shown at, `dw` and `dh`, with its sides changed over
/// where it is turned.
///
/// mpv counts a move in the size the picture has on the screen, so all of this
/// goes into it: ask again when any of it changes. While one of the sizes isn't
/// known, nothing moves. With [VideoFit.stretch] mpv does neither, unless a part
/// of the window is left free: see [roomOptions].
Map<String, Object> transformOptions({
  required double scale,
  required double panX,
  required double panY,
  required VideoFit fit,
  required Size area,
  required Size video,
}) {
  final perWidth = area.width / video.width;
  final perHeight = area.height / video.height;
  final unscaled = switch (fit) {
    VideoFit.fit => video * math.min(perWidth, perHeight),
    VideoFit.crop => video * math.max(perWidth, perHeight),
    VideoFit.stretch => area,
    VideoFit.original => video,
  };
  final shown = unscaled * scale;
  return {
    'video-zoom': (math.log(scale) / math.ln2).clamp(-20.0, 20.0),
    'video-pan-x': shown.width > 0 ? panX * area.width / shown.width : 0.0,
    'video-pan-y': shown.height > 0 ? panY * area.height / shown.height : 0.0,
  };
}
