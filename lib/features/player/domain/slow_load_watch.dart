/// Whether a film runs dry while it plays, by what the engine reports: it waits
/// in mid-play, or little is ahead and less comes than is played.
///
/// It goes by the film's own time and by no clock, so it doesn't matter how
/// often the engine reports, or how fast the film runs. And it goes from one
/// arrival to another: some engines load in steps of ten seconds, and between
/// two of them nothing comes.
///
/// It says nothing of why. A line that is too narrow for the film looks the same
/// as a server that slows each connection.
final class SlowLoadWatch {
  /// With no more than this ahead a film is close to a wait. More may be all that
  /// an engine's memory holds of a heavy film, and then no more can come than is
  /// played.
  static const Duration _little = Duration(seconds: 5);

  /// With this much ahead nothing is counted: an engine may rest until less is
  /// there.
  static const Duration _enough = Duration(seconds: 10);

  /// How much of the film has to be played before it is judged.
  static const Duration _window = Duration(seconds: 4);

  /// What has to come, of what was played, in percent.
  static const int _percent = 90;

  /// How much was played before a wait counts: the wait for a film's start, or
  /// for the place somebody jumped to, says nothing.
  static const Duration _begun = Duration(seconds: 1);

  /// How much of a film may be missing at its end: it isn't worth a new open, and
  /// one track may end before the others.
  static const Duration _tail = Duration(seconds: 10);

  /// How far a report may be behind the one before it without a jump: between two
  /// of the engine's the app lets the position run on.
  static const Duration _drift = Duration(seconds: 1);

  /// Whether it has played at all since its start, the last jump or a pause. A
  /// film that has just come to another place mostly waits there first.
  bool get hasBegun => switch (_playsFrom) {
    final from? => _last > from,
    null => false,
  };

  /// Where the film was as more of it came, and how far that reached.
  final List<({Duration position, Duration buffered})> _arrivals = [];
  Duration? _playsFrom;
  Duration _last = Duration.zero;
  Object? _asked;

  /// One report of the engine. [buffered] is how far the buffer reaches, as a
  /// position. True where the film runs dry. A film that neither plays nor waits
  /// nor is [paused] is about to wait: nothing is forgotten then.
  ///
  /// Without [buffered], or with zero, only a wait says it: the engine doesn't
  /// tell, or what it has ahead means nothing, as with a channel, whose server
  /// has no more to give than is played. A [duration] of zero is one that nobody
  /// knows.
  ///
  /// [asked] is what the viewer has asked for so far. With another place or
  /// another sound track the engine fetches anew, and the film is judged anew.
  bool reported({
    required Duration position,
    required Duration? buffered,
    required Duration duration,
    required Object asked,
    required bool paused,
    required bool stalled,
  }) {
    if (asked != _asked || position < _last - _drift) startOver();
    _asked = asked;
    _last = position;
    final reach = buffered == Duration.zero ? null : buffered;
    if (reach != null &&
        duration > Duration.zero &&
        reach >= duration - _tail) {
      // Nothing more is to come.
      startOver();
      return false;
    }
    final from = _playsFrom;
    if (stalled) {
      _arrivals.clear();
      return from != null && position - from >= _begun;
    }
    if (paused) {
      startOver();
      return false;
    }
    _playsFrom ??= position;
    if (reach == null || reach - position >= _enough) {
      _arrivals.clear();
      return false;
    }
    if (_arrivals.isEmpty || reach > _arrivals.last.buffered) {
      _arrivals.add((position: position, buffered: reach));
    }
    while (_arrivals.length > 2 &&
        _arrivals.last.position - _arrivals[1].position >= _window) {
      _arrivals.removeAt(0);
    }
    final played = _arrivals.last.position - _arrivals.first.position;
    final came = _arrivals.last.buffered - _arrivals.first.buffered;
    return reach - position <= _little &&
        played >= _window &&
        came * 100 < played * _percent;
  }

  /// What comes next is judged by itself: another open, a pause, another place.
  void startOver() {
    _arrivals.clear();
    _playsFrom = null;
  }
}
