import 'dart:async';

import '../data/system_volume.dart';
import '../domain/volume_routing.dart';
import 'player_kept.dart';

/// The volume the viewer sees and sets, in percent, whichever of the two places
/// it lives in: the system's media volume, the engine's own gain, or both. See
/// volume_routing.dart for which device uses which.
///
/// What the viewer sets goes out to both. What the system reports only comes
/// in: it changes [level] and is told to `onSystemChange`, and nothing is sent
/// anywhere for it, so the two never answer each other.
class VolumeController {
  /// The functions are asked each time: the routing, the maximum and the engine
  /// can all change while this lives.
  ///
  /// [kept] has the level before a mute, for the next one of the same player.
  ///
  /// [engineVolume] is what the engine reports, in percent, and counts only
  /// until something has been set. [onSystemChange] gets the new level when the
  /// system's volume changed from outside the app, as by a phone's keys.
  VolumeController({
    required VolumeRouting Function() routing,
    required int Function() maxVolume,
    required int Function() engineVolume,
    required Future<void> Function(int percent) setEngineVolume,
    required SystemVolume Function() systemFactory,
    void Function(int shown)? onSystemChange,
    PlayerKept? kept,
  }) : _routing = routing,
       _maxVolume = maxVolume,
       _reportedVolume = engineVolume,
       _setEngineVolume = setEngineVolume,
       _systemFactory = systemFactory,
       _onSystemChange = onSystemChange,
       _kept = kept ?? PlayerKept();

  final VolumeRouting Function() _routing;
  final int Function() _maxVolume;
  final int Function() _reportedVolume;
  final Future<void> Function(int percent) _setEngineVolume;
  final SystemVolume Function() _systemFactory;
  final void Function(int shown)? _onSystemChange;

  /// The level last asked of the engine. The snapshot that reports a volume
  /// back arrives a platform round trip later - and on Android it is the
  /// pre-duck level, not the audible one - so the steps and the mute toggle
  /// count from what was applied, not from what has been reported.
  int? _applied;

  /// The last level that was not silence, for the end of a mute: a level set by
  /// a swipe or by a key is exactly the one a mute has to come back to.
  int? get _beforeMute => _kept.beforeMute;
  set _beforeMute(int? level) => _kept.beforeMute = level;
  final PlayerKept _kept;

  /// The platform's media volume. Built only on a routing that reads it, so a
  /// desktop registers no platform listener at all.
  SystemVolume? _system;
  StreamSubscription<double>? _systemChanges;

  /// The system's level, 0..1. Null until the platform has answered, and on
  /// every routing that never asks it.
  double? _systemLevel;

  bool _disposed = false;

  /// Whether the platform said that apps can't change the device's volume, for
  /// the routing to ask: the player's own gain then carries the whole range.
  /// See [VolumeRouting.of].
  bool get systemFixed => _systemFixed;
  bool _systemFixed = false;

  int get _engineLevel => _applied ?? _reportedVolume();

  /// What the next step or toggle counts from, and what the player shows.
  ///
  /// On a handset that is the system stream up to unity, because the rocker
  /// moves it behind the player's back and the number on screen has to be the
  /// platform's rather than whatever this app last asked for. Everywhere else
  /// it is what was last set, and before that what the engine reports.
  int get level => joinVolume(
    routing: _routing(),
    engine: _engineLevel,
    system: _systemLevel,
  );

  /// Sets [level], or the nearest one this device offers, and returns the one
  /// it became.
  ///
  /// The level is split by [VolumeRouting] before it goes anywhere: on a
  /// handset the bottom of the scale is the platform's media stream and only
  /// the top is the engine's amplifier, on a desktop it is all the engine's,
  /// and on a television it never goes below unity at all.
  int set(int level) {
    final routing = _routing();
    final clamped = level.clamp(routing.minimum, _maxVolume());
    final split = splitVolume(clamped, routing: routing);

    _applied = split.engine;
    // Zero is the mute, never a level to come back to.
    if (clamped != 0) _beforeMute = clamped;
    unawaited(_setEngineVolume(split.engine));

    final system = split.system;
    if (system != null) {
      // Mirrored immediately so the rail reads the finger rather than waiting
      // for the platform's echo, which arrives a round trip later and would
      // make a drag feel like it was lagging behind itself.
      _systemLevel = system;
      unawaited(_system?.write(system) ?? Future<void>.value());
    }
    return clamped;
  }

  /// [set], [delta] from here.
  int step(int delta) => set(level + delta);

  /// Silence, or from silence back to the last level that was not. Returns the
  /// new level, which on a television is never silence.
  int toggleMute() {
    final current = level;
    if (current == 0) return set(_beforeMute ?? 100);
    // Also covers a level never set here - the engine's own starting volume -
    // which [set] has had no chance to record.
    _beforeMute = current;
    return set(0);
  }

  /// Starts to follow the system's volume, on a device that routes through it.
  /// Does nothing on any other, and nothing the second time: it is called again
  /// whenever the device's form may have become known.
  void watchSystem() {
    if (_disposed || _system != null || !_routing().touchesSystem) return;
    final system = _system = _systemFactory();
    // The player draws its own rail off this number: on iOS the platform's
    // HUD on top of it would be the same reading twice, over the video, and on
    // Android the volume keys should move the film's volume even while it is
    // paused.
    unawaited(system.setPlayerShown(true));
    unawaited(
      system.isFixed().then((fixed) {
        if (fixed) _systemFixed = true;
      }),
    );
    unawaited(readSystem());
    _systemChanges = system.changes.listen((level) {
      _systemLevel = level;
      _onSystemChange?.call(this.level);
    });
  }

  /// Reads the system's level again, where it is followed: it can move with no
  /// word to the app. A platform with no answer leaves the last one standing,
  /// and so does [stillWanted] when it says no to an answer that came too late.
  Future<void> readSystem({bool Function()? stillWanted}) async {
    final level = await _system?.read();
    if (_disposed || level == null) return;
    if (stillWanted != null && !stillWanted()) return;
    _systemLevel = level;
  }

  void dispose() {
    _disposed = true;
    // The platform's own HUD is a global setting, and the rest of the app has
    // no rail of its own to replace it with.
    unawaited(_system?.setPlayerShown(false) ?? Future<void>.value());
    unawaited(_systemChanges?.cancel() ?? Future<void>.value());
    _system?.dispose();
  }
}
