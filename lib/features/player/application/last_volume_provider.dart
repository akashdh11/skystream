import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The volume that the viewer last set in a player on a computer. 1.0 is the
/// recording's own.
final class LastVolume {
  /// Null: none has been set since the app began.
  double? get volume => _volume;
  double? _volume;

  /// The last one that wasn't silence: where the end of a mute goes back to,
  /// also in the player after the one that was muted.
  double? get heard => _heard;
  double? _heard;

  void set(double volume) {
    _volume = volume;
    if (volume > 0) _heard = volume;
  }
}

/// Keeps it from one player to the next, which has an engine of its own: whoever
/// turned a film down isn't startled by the one after it.
final lastVolumeProvider = Provider<LastVolume>((ref) => LastVolume());
