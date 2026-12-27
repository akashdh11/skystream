/// The audio and subtitle tracks of what plays, for a list to choose from.
library;

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'playback_notifier.dart';

/// One reading of the engine's tracks.
@immutable
final class TrackLists {
  const TrackLists({required this.audio, required this.subtitle});

  /// In the engine's own order. None of them is marked as the one that is on:
  /// the playback says that, and a list read once would soon be wrong about it.
  final List<TrackInfo> audio;
  final List<TrackInfo> subtitle;

  @override
  bool operator ==(Object other) =>
      other is TrackLists &&
      listEquals(other.audio, audio) &&
      listEquals(other.subtitle, subtitle);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(audio), Object.hashAll(subtitle));
}

/// The lists as they are now: read when [reload] asks for it, and again
/// whenever the engine says that its tracks have changed.
class TrackListModel extends ChangeNotifier
    implements ValueListenable<TrackLists?> {
  TrackListModel(this._playback) : _revision = _playback.value.trackRevision {
    _playback.addListener(_onReport);
  }

  final PlaybackNotifier _playback;

  /// The engine's track revision that was heard of last.
  int _revision;

  /// Counts the readings, so that one that was overtaken is dropped.
  int _asked = 0;
  bool _disposed = false;

  /// The last reading, or null before there is one.
  @override
  TrackLists? get value => _value;
  TrackLists? _value;

  /// Reads the lists. Whatever was asked for earlier and is still on its way
  /// counts no more. Fails where the engine can't be read.
  Future<TrackLists> reload() {
    _asked++;
    return _read().then(_land);
  }

  /// Every report of the engine comes here, and most only say where it is.
  void _onReport() {
    final revision = _playback.value.trackRevision;
    if (revision == _revision) return;
    _revision = revision;
    final asked = ++_asked;
    // Where it fails the lists stay: the next change brings another reading.
    _read().then((lists) {
      if (asked == _asked) _land(lists);
    }).ignore();
  }

  TrackLists _land(TrackLists lists) {
    if (!_disposed && lists != _value) {
      _value = lists;
      notifyListeners();
    }
    return lists;
  }

  Future<TrackLists> _read() {
    List<TrackInfo> of(TrackType type) => [
      for (final track in _playback.engine.tracks)
        if (track.ref.type == type) track.withSelected(false),
    ];
    return SynchronousFuture(
      TrackLists(audio: of(TrackType.audio), subtitle: of(TrackType.text)),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _playback.removeListener(_onReport);
    super.dispose();
  }
}
