import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Something the engine asks mpv for that a press in the media controls could
/// have done as well.
enum MpvAsk {
  play,
  pause,

  /// `frame-step` or `frame-back-step`: mpv plays and pauses to do it.
  frameStep,

  /// A seek. Also a setting that can have mpv seek to where it is: `hwdec`,
  /// `deinterlace`, `video-rotate`, `vf`, `af`.
  seek,

  /// `loadfile`, for an `open` as for a `reopen`.
  load,

  stop,
}

/// What a jump in the film meant that nobody here asked mpv for.
///
/// With [goBackTo] a button moved the film only by the way: the engine seeks
/// back there, and shows neither the jump nor an end that mpv says meanwhile.
/// [command] is null when the button stands for something the app doesn't
/// offer.
typedef RemoteJump = ({RemoteCommand? command, Duration? goBackTo});

/// mpv's own media controls on Windows: what the engine gives them to show, and
/// what a press in them was.
///
/// Such a press acts on mpv itself and is told to nobody. So the engine says
/// what it asks mpv for, and then what happened. What nobody here asked for was
/// a press.
///
/// **Next and Previous** are made of chapters, for mpv has no other use for the
/// two buttons: it offers Next as soon as a film has a chapter, and Previous
/// from the second one on. So the engine writes [chapters] over those of the
/// film. Next then jumps to the end of the film, since there is no later
/// chapter, and Previous to one of the two at the start.
///
/// Positions and lengths are mpv's own, times those of [skyMonotonicMicros].
final class RemoteInference {
  RemoteInference({required this.appName});

  final String appName;

  /// What the controls show and offer. The engine writes [title] and [chapters]
  /// again when it changes.
  MediaMetadata? metadata;

  /// How long mpv may take to show what it was asked for.
  static const _grace = Duration(milliseconds: 500);

  /// How long it may take to begin a seek, and the engine to read where it went.
  /// mpv first shows a picture of the one before, and the computer may be busy.
  static const _seekGrace = Duration(seconds: 2);

  /// How far mpv can be from the place it jumped to when the engine reads where
  /// it is: on the first picture behind it, and a little further.
  static const _nearby = Duration(milliseconds: 200);

  /// Before a place lies the keyframe that a quick seek to it lands on.
  static const _keyframes = Duration(seconds: 10);

  /// Where the film is as good as over: a jump from here to its end is the end.
  static const _lastSeconds = Duration(seconds: 3);

  /// Not at zero, where a viewer goes who starts the film again.
  static const _firstChapter = Duration(milliseconds: 250);
  static const _secondChapter = Duration(milliseconds: 500);

  final _askedAt = <MpvAsk, int>{};

  /// Where our own jumps go that mpv hasn't begun yet, the oldest first.
  final _targets = <Duration>[];

  /// The last jump in this film, whoever wanted it.
  ({Duration from, Duration to})? _lastJump;
  bool _isStepping = false;
  bool _isLeaving = false;

  /// The line for `force-media-title`. It is never empty: mpv would show a
  /// piece of the film's address.
  String get title {
    final title = _oneLine(metadata?.title);
    final subtitle = _oneLine(metadata?.subtitle);
    return [
      title.isEmpty ? _oneLine(appName) : title,
      if (subtitle.isNotEmpty) subtitle,
    ].join(' \u2013 ');
  }

  /// The value for `chapter-list`. mpv takes it only while a film is open whose
  /// length it knows.
  List<Map<String, Object>> get chapters => [
    for (final chapter in _chapters)
      {'time': chapter.inMicroseconds / Duration.microsecondsPerSecond},
  ];

  List<Duration> get _chapters => switch (metadata) {
    MediaMetadata(hasPrevious: true) => const [_firstChapter, _secondChapter],
    MediaMetadata(hasNext: true) => const [_firstChapter],
    _ => const [],
  };

  /// The engine asks mpv for something: a seek [to] a place, or a film that
  /// starts there. Said once for each request, as it goes out.
  void asked(MpvAsk ask, int nowMicros, {Duration? to}) {
    _askedAt[ask] = nowMicros;
    switch (ask) {
      case MpvAsk.play:
        _isStepping = false;
      case MpvAsk.frameStep:
        _isStepping = true;
      case MpvAsk.load:
        _isLeaving = true;
        _targets.clear();
        _lastJump = null;
      case MpvAsk.stop:
        _isLeaving = true;
      case MpvAsk.pause || MpvAsk.seek:
    }
    if (to != null) _targets.add(to);
  }

  /// mpv has answered, which can take a while. What it does shows only now.
  void answered(MpvAsk ask, int nowMicros) => _askedAt[ask] = nowMicros;

  /// The film that was asked for last has begun: its `START_FILE`.
  void fileStarted() => _isLeaving = false;

  /// mpv's `pause` is another now.
  RemoteCommand? pauseChanged({required bool paused, required int nowMicros}) {
    final wasAsked =
        _wasJustAsked(paused ? MpvAsk.pause : MpvAsk.play, nowMicros) ||
        _wasJustAsked(MpvAsk.frameStep, nowMicros) ||
        _wasJustAsked(MpvAsk.load, nowMicros);
    // A step ends with a pause, and that can take until the picture is there.
    final endsStep = paused && _isStepping;
    if (paused || !wasAsked) _isStepping = false;
    if (wasAsked || endsStep) return null;
    return RemoteCommand(
      paused ? RemoteAction.pause : RemoteAction.play,
      handled: true,
    );
  }

  /// The film has left mpv: its `END_FILE`, with `stop` as the reason.
  RemoteCommand? fileStopped() =>
      _isLeaving ? null : const RemoteCommand(RemoteAction.stop, handled: true);

  /// mpv says `SEEK`, each one counts. [from] is the last `time-pos` known by
  /// then, [to] the first one behind it: the place itself, for mpv has yet to go
  /// there. A jump of Next on a live stream never arrives, so don't wait for
  /// that.
  ///
  /// [length] is mpv's `duration` as it was before the jump, also on a live
  /// stream, or zero. [isAtEnd] is its `eof-reached` as it is now, with [to].
  RemoteJump? jumped({
    required Duration from,
    required Duration to,
    required Duration length,
    required bool isAtEnd,
    required int nowMicros,
    bool isLive = false,
  }) {
    final jump = (from: from, to: to);
    final last = _lastJump;
    _lastJump = jump;
    // The first one of a film is its start, however long the server took.
    final isDue =
        last == null || _wasJustAsked(MpvAsk.seek, nowMicros, _seekGrace);
    if (_isOwn(to, isAtEnd: isAtEnd, isDue: isDue)) return null;
    // A press can overtake a seek of ours that waits in mpv, also the way back
    // from the press before.
    final start = (isDue ? _targets.lastOrNull : null) ?? from;
    // mpv only draws the picture anew, or it began two jumps before the engine
    // read where the film is. Next is a short way, too, in the first moments of a
    // film, but it goes to its chapter exactly.
    final isNext = to > start && _chapters.contains(to);
    if (_isNear(to, start) && !isNext || jump == last) return null;
    // The jump before found nothing: the server refused it, or the film is
    // shorter than it says. So mpv goes on to the end, for a last picture.
    if (isAtEnd && from == last?.to) return null;

    final button = _pressed(
      from: start,
      to: to,
      length: length,
      isLive: isLive,
    );
    if (button != null) {
      // Next is also there when only Previous is wanted.
      final isWanted =
          button == RemoteAction.previous || (metadata?.hasNext ?? false);
      return (
        command: isWanted ? RemoteCommand(button) : null,
        goBackTo: start,
      );
    }
    final isEnd =
        _isKnown(length) && from >= length - _lastSeconds && to > from;
    if (isEnd ||
        _wasJustAsked(MpvAsk.seek, nowMicros) ||
        _wasJustAsked(MpvAsk.frameStep, nowMicros)) {
      return null;
    }
    return (
      command: RemoteCommand(RemoteAction.seekTo, position: to, handled: true),
      goBackTo: null,
    );
  }

  /// Whether it is a jump of ours that begins now. mpv leaves out a seek that
  /// the next one overtakes, and nobody hears of that.
  bool _isOwn(Duration to, {required bool isAtEnd, required bool isDue}) {
    // Read late, the film is elsewhere already: it plays on, or it landed on a
    // keyframe, or there was nothing and it is at its end.
    bool isIt(Duration target) =>
        _isNear(to, target) ||
        isDue &&
            (isAtEnd || to >= target - _keyframes && to <= target + _seekGrace);
    final own = _targets.indexWhere(isIt);
    _targets.removeRange(0, own + 1);
    return own >= 0;
  }

  /// Which of the two buttons jumps like this.
  RemoteAction? _pressed({
    required Duration from,
    required Duration to,
    required Duration length,
    required bool isLive,
  }) {
    // Without a length mpv has no chapters either.
    if (_chapters.isEmpty || !_isKnown(length)) return null;
    bool isOn(Duration chapter) => to >= chapter && to < chapter + _seekGrace;
    if (to < from) {
      final hasPrevious = metadata?.hasPrevious ?? false;
      return hasPrevious && _chapters.any(isOn) ? RemoteAction.previous : null;
    }
    // A live stream plays close to its end all the time.
    final end = length - (isLive ? _nearby : _lastSeconds);
    final isOnEnd = from < end && to >= end;
    final isOnLater = _chapters.any((c) => from < c && isOn(c));
    return isOnLater || isOnEnd ? RemoteAction.next : null;
  }

  bool _wasJustAsked(MpvAsk ask, int nowMicros, [Duration within = _grace]) {
    final at = _askedAt[ask];
    return at != null && nowMicros - at <= within.inMicroseconds;
  }

  static bool _isKnown(Duration length) => length > Duration.zero;

  static bool _isNear(Duration a, Duration b) => (a - b).abs() < _nearby;

  /// [text] without line breaks, which no title line has room for.
  static String _oneLine(String? text) =>
      (text ?? '').replaceAll(RegExp(r'[\s\x00-\x1F\x7F]+'), ' ').trim();
}
