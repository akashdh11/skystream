import 'package:flutter/painting.dart' show Color;

/// The faces that a profile can have as its picture (batch 1, drawings p1 to
/// p4): the app's own drawings, each a disc of one colour with a face in a
/// lighter one. As many as a device can have profiles, so that everybody can
/// have one of their own.
///
/// `NfFace` draws them. **The names are stored** with a profile and travel to
/// other devices: one may be added, but none renamed.
enum NfFaceLook {
  smile(Color(0xFF4F7CFF), Color(0xFFC9D7FF)),
  laugh(Color(0xFFFF8A5B), Color(0xFFFFE0D1)),
  shades(Color(0xFF2FBF8F), Color(0xFFC8F3E4)),
  surprise(Color(0xFFF2B632), Color(0xFFFFF0C6)),
  squint(Color(0xFF9A6BFF), Color(0xFFE3D6FF)),
  wink(Color(0xFFF06292), Color(0xFFFFD5E3)),
  sleep(Color(0xFF5C6F8F), Color(0xFFD3DCEC)),
  tongue(Color(0xFFE5535D), Color(0xFFFFD6D9));

  const NfFaceLook(this.ground, this.ink);

  /// The colour of the disc.
  final Color ground;

  /// The colour of what is drawn on it.
  final Color ink;

  /// The look that was stored as [name]. For none, and for one that a newer app
  /// has and this one doesn't know, it is the first.
  static NfFaceLook named(String? name) =>
      values.asNameMap()[name] ?? values.first;
}
