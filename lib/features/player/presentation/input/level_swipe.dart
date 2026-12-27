import 'dart:async';

import '../../../settings/settings.dart' show PlayerGesture;
import '../../application/player_kept.dart';
import '../../application/volume_controller.dart';
import '../../data/player_brightness.dart';
import 'player_readout.dart';

/// A finger that goes up or down on one half of the picture, for the volume or
/// the brightness: the whole height is the whole range.
///
/// The level is read anew as each swipe begins. It can have moved without a word
/// to the player: iOS tells of no change while the film is paused, and the
/// brightness moves in the system's own panel.
final class LevelSwipe {
  LevelSwipe({
    required this.volume,
    required this.brightness,
    required this.readout,
    required int Function() maxVolume,
    required PlayerKept kept,
  }) : _maxVolume = maxVolume,
       _kept = kept;

  final VolumeController volume;
  final PlayerBrightness brightness;
  final PlayerReadout readout;
  final int Function() _maxVolume;

  /// What the swipe that is under way changes, or null for none.
  PlayerGesture? _gesture;

  /// Counts the swipes, so that a level read for the last one isn't used in
  /// this one.
  int _swipe = 0;

  /// The level so far: percent of the volume, or the brightness from 0 to 1.
  /// Null until it has been read.
  double? _level;

  /// How far the finger went before that.
  double _waiting = 0;

  /// Whether this swipe may go past 100 %: only one that starts there does, so
  /// that nobody gets the boost by accident.
  bool _mayBoost = false;

  /// Whether the finger has been lifted.
  bool _over = true;

  /// Has the last brightness set here, for a system that doesn't tell.
  final PlayerKept _kept;

  Future<void> start(PlayerGesture gesture) async {
    final swipe = ++_swipe;
    _gesture = gesture;
    _level = null;
    _waiting = 0;
    _over = false;
    switch (gesture) {
      case PlayerGesture.none:
        return;
      case PlayerGesture.volume:
        await volume.readSystem(stillWanted: () => swipe == _swipe);
        if (swipe != _swipe) return;
        _level = volume.level.toDouble();
        _mayBoost = _level! >= 100;
      case PlayerGesture.brightness:
        final now = await brightness.read();
        if (swipe != _swipe) return;
        _level = now ?? _kept.brightness ?? 0.5;
    }
    // A flick can be over before the level is there: it counts all the same.
    final waiting = _waiting;
    _waiting = 0;
    if (waiting != 0) _move(waiting);
  }

  /// The finger went up by [share] of the picture's height, down when negative.
  void move(double share) {
    if (_over || _gesture == PlayerGesture.none) return;
    _level == null ? _waiting += share : _move(share);
  }

  void end() {
    if (_over) return;
    _over = true;
    if (_level != null && _gesture != PlayerGesture.none) readout.end();
  }

  /// Something else has set the volume to [level]: the device's own keys, or a
  /// limit of the system's. A swipe that is under way goes on from there.
  void onSystemVolume(int level) {
    final swipes = !_over && _gesture == PlayerGesture.volume;
    if (swipes && _level != null) _level = level.toDouble();
    readout.say(SaidVolume(level), going: swipes);
  }

  void _move(double share) {
    if (_gesture == PlayerGesture.volume) {
      final most = _maxVolume();
      var level = (_level! + share * most).clamp(0.0, most.toDouble());
      if (level < 100) _mayBoost = false;
      final held = level > 100 && !_mayBoost;
      if (held) level = 100;
      _level = level;
      readout.say(
        SaidVolume(volume.set(level.round()), held: held),
        going: !_over,
      );
    } else {
      final level = _kept.brightness = _level = (_level! + share).clamp(
        0.0,
        1.0,
      );
      brightness.set(level);
      readout.say(SaidBrightness(level), going: !_over);
    }
  }

  void dispose() => _swipe++;
}
