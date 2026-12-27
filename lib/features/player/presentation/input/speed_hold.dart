import 'dart:async';
import 'dart:math' as math;

import '../../application/playback_notifier.dart';
import 'player_readout.dart';

/// Double speed for as long as something is held: Space, a finger or a mouse's
/// button on the picture.
final class SpeedHold {
  SpeedHold(this.playback, this.readout, {required bool Function() hasOwnSpeed})
    : _hasOwnSpeed = hasOwnSpeed;

  final PlaybackNotifier playback;
  final PlayerReadout readout;

  /// Whether what plays has one speed only: a live stream, which has nothing to
  /// run ahead into, or a film that people watch together.
  final bool Function() _hasOwnSpeed;

  /// The speed to go back to, while it is held.
  double? _before;

  bool get on => _before != null;

  /// Whether the film can play at another speed at all.
  bool get possible {
    final can = playback.capabilities;
    return !_hasOwnSpeed() && can.maxRate > can.minRate;
  }

  /// Says whether it is on now.
  bool start() {
    if (on) return true;
    final now = playback.value;
    if (!now.isPlaying || !possible) return false;
    // Also from a speed that is as fast or faster: a hold is a hold.
    final rate = math.min(2.0, playback.capabilities.maxRate);
    _before = now.rate;
    unawaited(playback.setRate(rate));
    readout.say(SaidRate(rate, held: true), going: true);
    return true;
  }

  void end() {
    final before = _before;
    if (before == null) return;
    _before = null;
    unawaited(playback.setRate(before));
    if (readout.value case SaidRate(held: true)) readout.clear();
  }
}
