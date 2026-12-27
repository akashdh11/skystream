import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackInfo;

import '../domain/playback_value.dart' show PlaybackPhase;
import 'playback_notifier.dart';

/// The subtitle that shows beside the one that is on, for people who read two
/// languages at once: null while there is none.
///
/// No engine reports it, so it is remembered here, for as long as the player
/// lives. It ends with what plays, as it does in the engine, and when a person
/// picks the same track to be the only one.
class SecondSubtitle extends ChangeNotifier
    implements ValueListenable<TrackInfo?> {
  SecondSubtitle(this._playback) {
    _playback.addListener(_onReport);
  }

  final PlaybackNotifier _playback;

  /// Whether the engine can show two.
  bool get isOffered => _playback.capabilities.secondarySubtitles;

  @override
  TrackInfo? get value => _value;
  TrackInfo? _value;

  /// Puts [track] beside the one that is on, or takes it off again. Fails where
  /// the engine refuses it, and then the one before stays.
  Future<void> pick(TrackInfo? track) async {
    final before = _value;
    _say(track);
    try {
      await _playback.engine.selectSecondarySubtitle(track?.ref);
    } on Object {
      // An engine that can't show two refuses with an error, no exception.
      // Unless something else was picked in the meantime.
      if (_value == track) _say(before);
      rethrow;
    }
  }

  void _onReport() {
    final value = _value;
    if (value == null) return;
    final now = _playback.value;
    if (now.phase case PlaybackPhase.opening || PlaybackPhase.idle) {
      _say(null);
    } else if (now.activeTextId == value.ref.id) {
      // The engine drops it by itself, one of them sooner than another.
      unawaited(pick(null).onError<Object>((_, _) {}));
    }
  }

  void _say(TrackInfo? track) {
    if (_disposed || track == _value) return;
    _value = track;
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _playback.removeListener(_onReport);
    super.dispose();
  }
}
