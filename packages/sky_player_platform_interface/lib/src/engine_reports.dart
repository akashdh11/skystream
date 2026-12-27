import 'dart:async';

import 'events.dart';
import 'snapshot.dart';
import 'tracks.dart';

/// What an engine tells the app: `current`, `tracks` and the two streams. For
/// engine writers. It keeps two rules of the port. Rule 2: once another source is
/// opened, what still waits in a stream about the old one is dropped. What the
/// player itself says of it after that, the engine drops, by [openId]. Rule 6:
/// events and snapshots arrive in the order they were told.
final class EngineReports {
  /// All that is told, each with its [openId]. Both kinds go through one stream,
  /// since of two streams one can overtake the other.
  final _told = StreamController<(int, Object)>.broadcast();
  int _openId = 0;
  PlayerSnapshot _current = PlayerSnapshot.idle;
  List<TrackInfo> _tracks = const [];

  /// Counts the opens.
  int get openId => _openId;
  PlayerSnapshot get current => _current;
  List<TrackInfo> get tracks => _tracks;
  bool get isClosed => _told.isClosed;

  late final snapshots = _only<PlayerSnapshot>(
    (openId, snapshot) => openId == _openId,
  );
  late final events = _only<PlayerEvent>(
    (openId, event) => openId == _openId || !event.isAboutSource,
  );

  Stream<T> _only<T>(bool Function(int openId, T it) isWanted) => _told.stream
      .where((told) => told.$2 is T && isWanted(told.$1, told.$2 as T))
      .map((told) => told.$2 as T);

  /// Another source is being opened. Answers its [openId].
  int opening({Duration? start, bool autoPlay = true}) {
    _openId++;
    _tracks = const [];
    show(_current.opening(start: start, autoPlay: autoPlay));
    return _openId;
  }

  /// Makes [snapshot] the [current] one and sends it. When it is the first to say
  /// `ended`, [Ended] follows it.
  void show(PlayerSnapshot snapshot) {
    if (isClosed) return;
    final ends =
        snapshot.state == PlaybackState.ended &&
        _current.state != PlaybackState.ended;
    if (snapshot.state == PlaybackState.idle) _tracks = const [];
    _current = snapshot;
    _told.add((_openId, snapshot));
    if (ends) _told.add((_openId, const Ended()));
  }

  /// Sends [event]. [Ended] is not for the engine to send: [show] does.
  void send(PlayerEvent event) {
    assert(event is! Ended, 'show sends it');
    if (isClosed) return;
    if (event is TracksChanged) _tracks = event.tracks;
    _told.add((_openId, event));
  }

  void close() => unawaited(_told.close());
}
