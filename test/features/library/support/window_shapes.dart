import 'dart:ui' show Size;

/// Windows of a desktop, in dp: common monitors, ultrawide ones, one on its side
/// and the smallest the app allows (the owner's feedback of 26 December, point
/// 6).
const kWindowShapes = [
  Size(1280, 720),
  Size(1920, 1080),
  Size(2560, 1440),
  Size(3008, 1692),
  Size(3840, 2160),
  Size(2560, 1080),
  Size(3440, 1440),
  Size(3840, 1080),
  Size(5120, 1440),
  Size(1080, 1920),
  Size(360, 640),
];
