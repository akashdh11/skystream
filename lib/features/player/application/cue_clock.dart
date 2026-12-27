import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Where playback is between two reports, for subtitle lines the app draws.
/// It notifies when its course changes: a start, a pause, a seek, a new rate.
abstract interface class CueClock implements Listenable {
  Duration get position;

  /// How long until playback reaches [target]: zero when it is there or past
  /// it, null when it is not moving.
  Duration? timeUntil(Duration target);
}

/// A [CueClock] over the engine's snapshots.
final class SnapshotCueClock extends ChangeNotifier implements CueClock {
  PlaybackClock _clock = PlaybackClock.zero;

  /// The least that [position] reads until the next turn: what it read before
  /// the last correction.
  Duration _floor = Duration.zero;

  bool _sought = false;

  /// A seek is on its way: the next clock is where it goes, however near.
  void seeking() => _sought = true;

  /// Takes the clock of a new snapshot.
  void take(PlaybackClock clock) {
    // An engine corrects itself by a little now and then, which is no seek.
    // Nobody is told, so the position waits where it is: a step back would
    // bring back a line that is just gone.
    const correction = Duration(milliseconds: 300);
    final turned =
        _sought ||
        clock.playing != _clock.playing ||
        clock.rate != _clock.rate ||
        (clock.now - _clock.now).abs() > correction;
    _sought = false;
    _floor = turned ? Duration.zero : position;
    _clock = clock;
    if (turned) notifyListeners();
  }

  @override
  Duration get position {
    final now = _clock.now;
    return now < _floor ? _floor : now;
  }

  @override
  Duration? timeUntil(Duration target) {
    final now = _clock.now;
    if (target <= now || target <= _floor) return Duration.zero;
    if (!_clock.playing || _clock.rate <= 0) return null;
    return (target - now) * (1 / _clock.rate);
  }
}
