/// What the engine plays in a test of the player's screen, and the volume of
/// the device beside it.
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A track the app asked for; -1 is "no subtitles".
typedef TrackPick = ({bool audio, int id});

/// The engine that plays a [PlayedFilm].
abstract interface class FilmPlayer {
  /// Reports [event], one of [PlayedFilm.event].
  void say(Map<String, Object?> event);

  /// The tracks the app has asked for since the last call, in order.
  List<TrackPick> takePicks();
}

/// A film, as a case describes it: its tracks by number and name, and which of
/// them are on. A track the app asks for goes on.
class PlayedFilm {
  /// The channel of the device's own volume.
  static const MethodChannel deviceChannel = MethodChannel('device_levels');

  /// Each track an `id` and a `name`: `Track 2 - [Hindi]` has a language and no
  /// title, `Hindi 5.1 - [Hindi]` has both. A `language` beside them goes
  /// before the one in the name.
  List<Map<String, Object?>> audio = const [];
  List<Map<String, Object?>> subtitle = const [];

  /// Whether a pick of a sound track has no effect.
  bool keepsItsAudio = false;

  /// What plays this.
  FilmPlayer? player;

  int get activeAudioId {
    _hearPicks();
    return _activeAudioId;
  }

  set activeAudioId(int id) {
    _hearPicks();
    _activeAudioId = id;
  }

  int _activeAudioId = -1;

  int get activeSubtitleId {
    _hearPicks();
    return _activeSubtitleId;
  }

  set activeSubtitleId(int id) {
    _hearPicks();
    _activeSubtitleId = id;
  }

  int _activeSubtitleId = -1;

  void _hearPicks() {
    for (final (:audio, :id) in player?.takePicks() ?? const <TrackPick>[]) {
      if (!audio) {
        _activeSubtitleId = id;
      } else if (!keepsItsAudio) {
        _activeAudioId = id;
      }
    }
  }

  /// A report of the film as it plays, with [partial] over it.
  Map<String, Object?> event([Map<String, Object?> partial = const {}]) => {
    'state': 'playing',
    'position': 1500,
    'duration': 0,
    'volume': 100,
    'playbackSpeed': 1.0,
    'isSeekable': true,
    'isLive': false,
    ...partial,
  };

  /// The engine reports [event], and with it any change to the tracks.
  Future<void> emit([Map<String, Object?> partial = const {}]) async =>
      player!.say(event(partial));

  /// The device's own volume, from 0 to 1. Null on a device without one.
  double? systemVolume;

  /// What the app asked of the device's volume.
  final List<MethodCall> deviceCalls = <MethodCall>[];

  /// Answers for the device's volume.
  void install() => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(deviceChannel, (call) async {
        deviceCalls.add(call);
        return switch (call.method) {
          'setSystemVolume' when systemVolume != null =>
            systemVolume =
                (call.arguments as Map<Object?, Object?>)['level']! as double,
          'getSystemVolume' => systemVolume,
          _ => null,
        };
      });

  void dispose() {
    player = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceChannel, null);
  }
}
