import 'dart:ui' show Color;

/// What stands on a picture: words, signs and lines, which have no shadow and no
/// rim (the owner, 26 December 2026). What makes them read is the ground under
/// them: a shade, or a see-through black of their own.
///
/// All of it reads on a plain white picture: small words at 4.5:1, large ones and
/// signs at 3:1.
abstract final class NfOverArt {
  /// The ground of a control there: text-1 on it reads 3:1 on white by itself, and
  /// a small label 4.5:1 with a fifth of a shade under it. It isn't quite black,
  /// so that the disc of a sign can still be seen on black: a film's bars, a
  /// night scene, the shade over a picture.
  static const Color control = Color(0x8C242424);

  /// The ground of small words where nothing else is dark under them: text-1 on it
  /// reads 4.5:1 on white.
  static const Color ground = Color(0x8F000000);

  /// The ink of quiet words there: text-2 is too dark on a light shade.
  static const Color quiet = Color(0xE6FFFFFF);

  /// How dark a picture is behind words, at the most but for its foot.
  static const double shade = .60;
}
