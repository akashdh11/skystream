import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show PlaybackState, SeekMode;

import '../application/playback_notifier.dart';
import 'view_models/player_seek_bar.dart';

/// What the seek bar shows, and all that a finger or a mouse does with it. The
/// bar draws its [value], the clock beside the buttons reads it, and both follow
/// the finger.
///
/// Make one for each [playback]. It listens to the engine only while somebody
/// listens to it, a step is on its way or the film follows a finger, so a bar
/// that isn't on the screen costs nothing.
///
/// Steps, by a key, a wheel, a tap or a screen reader, are counted by whoever
/// takes them all (`SeekSteps`), and come here as places ([stepTo]).
final class SeekBarController extends ChangeNotifier
    implements ValueListenable<SeekBarModel> {
  SeekBarController(
    this.playback, {
    required SeekFacts facts,
    this.bufferedFraction,
    this.isInHand,
    this.mayJump,
  }) : _facts = facts;

  final PlaybackNotifier playback;

  /// How much of the film is loaded from its start, 0 to 1.
  final ValueListenable<double>? bufferedFraction;

  /// Whether people watch the film together. Then it goes only where the steps
  /// or the finger end, and [mayJump] is asked there: for everybody else, each
  /// place on the way would be a jump as well.
  final bool Function()? isInHand;
  final bool Function(Duration place)? mayJump;

  bool get _isInHand => isInHand?.call() ?? false;

  /// How long to wait before an engine that had no picture is asked again.
  static const askAgain = Duration(milliseconds: 500);

  /// How long after the last of some steps the film goes exactly to its place,
  /// whatever is under way: somebody who has arrived isn't kept waiting for a
  /// place they have left behind.
  static const settled = Duration(milliseconds: 500);

  SeekFacts _facts;
  late SeekBarModel _value;

  /// What the listeners were told last.
  late SeekBarModel _told;
  ScrubState _scrub = const ScrubState.off();

  // While steps are taken, and until a tap or a drag has its answer.

  /// Where they are going by now, as a place and in the engine's time. The
  /// engine may not know it yet.
  ({double place, Duration time})? _aim;

  /// Whether that is in a film in the making, where places are hours of it.
  bool _aimsInTheMaking = false;

  /// The place that was sent last, until the film is at the last of them.
  double? _sent;

  /// Whether that is to be met exactly. If not, the picture nearest to it shows
  /// until nothing more comes.
  bool _exactly = true;

  /// Whether the engine has begun with it, and whether the film is there.
  bool _begun = false;
  bool _landed = false;

  /// Counts them, and whether it is known yet that the film goes to the last.
  int _sends = 0;
  bool _unanswered = false;

  /// Hears that the film doesn't go where the last steps went, since its source
  /// can't. The bar is back where the film is by then.
  VoidCallback? onRefused;
  Timer? _settle;

  /// Whether it listens to the engine.
  bool _hears = false;

  /// Counts the drags, so that a picture for the last one isn't shown in this.
  int _drags = 0;
  bool _disposed = false;

  // While the film itself follows the finger.
  bool _follows = false;
  Duration _origin = Duration.zero;
  bool _moved = false;
  bool _underWay = false;
  Duration? _next;

  // While pictures of it do.
  int _pictureWidth = 0;
  bool _asking = false;
  Duration? _wanted;
  Timer? _again;

  SeekFacts get facts => _facts;
  set facts(SeekFacts facts) {
    if (facts == _facts) return;
    _facts = facts;
    if (hasListeners) _refresh();
  }

  @override
  SeekBarModel get value => hasListeners ? _value : _read();

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      _told = _value = _read();
      bufferedFraction?.addListener(_refresh);
    }
    super.addListener(listener);
    _hear();
  }

  @override
  void removeListener(VoidCallback listener) {
    final listened = hasListeners;
    super.removeListener(listener);
    if (listened && !hasListeners) _stopListening();
    _hear();
  }

  /// Listens to the engine for as long as that is of use to anybody.
  void _hear() {
    final wanted = !_disposed && (hasListeners || _sent != null || _follows);
    if (wanted == _hears) return;
    _hears = wanted;
    wanted
        ? playback.addListener(_onPlayback)
        : playback.removeListener(_onPlayback);
  }

  void _stopListening() => bufferedFraction?.removeListener(_refresh);

  SeekBarModel _read() => SeekBarModel(
    value: playback.value,
    facts: _facts,
    target: _aim?.time,
    scrub: _scrub,
    loaded: switch (bufferedFraction?.value) {
      final fraction? when fraction > 0 => [(0, fraction)],
      _ => const [],
    },
  );

  void _refresh() {
    if (_disposed) return;
    _outlivesTheMaking();
    // Another source, or the end of this one: there is nothing left to seek in,
    // and what the finger does belongs to no film any more.
    if (_scrub.on && !_read().seekable) _letGo();
    if (_aim != null && !_read().canStep) _dropSteps();
    if (!hasListeners) return;
    final value = _value = _read();
    if (value == _told) return;
    // An engine may report four times a second, and how much is loaded is new
    // each time. The bar is drawn as the clock turns, and all of it together.
    if (playback.value.moving && _told.saysAsMuch(value)) return;
    _told = value;
    notifyListeners();
  }

  void _onPlayback() {
    _outlivesTheMaking();
    if (_sent != null) {
      if (!_read().canStep) {
        // Another source, and nothing has landed.
        _dropSteps();
      } else if (_landed) {
        // It waits for the next step, or for the end of them.
      } else if (_seeking) {
        _begun = true;
      } else if (_begun) {
        _stepLanded();
      }
    }
    if (_underWay && playback.engine.current.state != PlaybackState.buffering) {
      _underWay = false;
      if (_next case final next?) unawaited(_follow(next));
    }
    _refresh();
  }

  // A tap, a click, a drag, a step. Places are 0 at the bar's start and 1 at its
  // end.

  /// Goes to [place], the last of one or more steps. The bar shows it at once.
  ///
  /// A step alone goes exactly there. One that comes while it is under way breaks
  /// it off, for the picture nearest to the new place: that shows in no time,
  /// where an exact one needs every picture before it. From then on there is one
  /// seek at a time, and of the places passed meanwhile none is asked for. The
  /// last place is met exactly once nothing more has come ([settled]).
  void stepTo(double place) {
    if (_scrub.on || !value.canStep) return;
    _aimsInTheMaking = !value.seekable;
    final at = value.nearest(place);
    _aim = (place: at, time: _timeAt(at));
    _settle?.cancel();
    _settle = Timer(settled, _onSettled);
    if (_isInHand) {
      // Once nothing more comes.
    } else if (_sent == null) {
      _sendStep(at);
    } else if (_sent != at && (_exactly || _landed)) {
      _sendStep(at, exactly: false);
    }
    _refresh();
  }

  /// Its length is known now, or that it is a channel, and places are parts of
  /// that from here on. The last step still goes to the time it was for.
  void _outlivesTheMaking() {
    final aim = _aim;
    if (aim == null || !_aimsInTheMaking || !_read().seekable) return;
    final isMet = _sent == aim.place && _exactly;
    _dropSteps();
    if (!isMet && (mayJump?.call(aim.time) ?? true)) {
      unawaited(playback.seekTo(aim.time));
    }
  }

  void _onSettled() {
    _outlivesTheMaking();
    final aim = _aim;
    if (aim == null) return;
    if (_sent == aim.place &&
        !_unanswered &&
        playback.engine.current.state == PlaybackState.ended) {
      // The step before has brought the film to its end. Once more there would
      // only have it end again.
      _dropSteps();
      _refresh();
    } else if (_sent != aim.place || !_exactly) {
      _sendStep(aim.place);
      _settle = Timer(settled, _onSettled);
    } else if (_unanswered) {
      _settle = Timer(settled, _onSettled);
    } else if (!_seeking) {
      // It was there so soon that nobody saw it on its way.
      _stepLanded();
      _refresh();
    }
  }

  void _stepLanded() {
    final aim = _aim;
    if (aim == null || _exactly) return _dropSteps();
    _landed = true;
    if (aim.place != _sent) _sendStep(aim.place, exactly: false);
  }

  void _sendStep(double place, {bool exactly = true}) {
    _sent = place;
    _exactly = exactly;
    _begun = false;
    _landed = false;
    _hear();
    final send = ++_sends;
    _unanswered = true;
    unawaited(
      _seek(place, mode: exactly ? SeekMode.exact : SeekMode.keyframe).then((
        goes,
      ) {
        if (send != _sends || _disposed) return;
        _unanswered = false;
        if (goes) return;
        if (!exactly) {
          // Whether the source can go there the exact one tells.
          _landed = true;
          return;
        }
        _dropSteps();
        _refresh();
        onRefused?.call();
      }),
    );
  }

  void _dropSteps() {
    _sends++;
    _unanswered = false;
    _settle?.cancel();
    _aim = null;
    _sent = null;
    _aimsInTheMaking = false;
    _hear();
  }

  /// Whether a seek hasn't landed yet. One that failed lands once the film has
  /// opened again there.
  bool get _seeking => switch (playback.engine.current.state) {
    PlaybackState.ready || PlaybackState.ended => false,
    PlaybackState.idle ||
    PlaybackState.opening ||
    PlaybackState.buffering ||
    PlaybackState.failed => true,
  };

  /// Seeks to [place], where a tap or a click was.
  void seekTo(double place) {
    if (_scrub.on) return;
    _goTo(place);
  }

  /// Seeks to [place] at once. The bar stays there while the source is asked
  /// whether it can.
  void _goTo(double place) {
    _dropSteps();
    // Where there is no thumb a place on the line is none in the film.
    if (value.seekable) {
      final seek = _seek(place);
      final at = value.nearest(place);
      _aim = (place: at, time: _timeAt(at));
      final ask = _sends;
      unawaited(
        seek.whenComplete(() {
          if (ask != _sends || _disposed) return;
          _aim = null;
          _refresh();
        }),
      );
    }
    _refresh();
  }

  /// The thumb is taken hold of. [pictureWidth] is how many pixels wide a
  /// picture of the film can be shown, 0 for none.
  void scrubStart(double place, {int pictureWidth = 0}) {
    if (_scrub.on || !value.seekable) return;
    _dropSteps();
    final engine = playback.capabilities;
    _drags++;
    _pictureWidth = engine.seekPreviews && _facts.showsPictures
        ? pictureWidth
        : 0;
    // Where the engine can give no pictures, the film is one.
    _follows = engine.scrubbing && !engine.seekPreviews && !_isInHand;
    _origin = playback.value.position;
    _moved = false;
    if (_follows) {
      _hear();
      unawaited(playback.engine.setScrubbing(true));
    }
    _scrubTo(place);
  }

  void scrubTo(double place) {
    if (_scrub.on) _scrubTo(place);
  }

  /// The finger lifts: the one seek of a drag.
  void scrubEnd() {
    final place = _scrub.place;
    if (place == null) return;
    _letGo();
    _goTo(place);
  }

  /// The system took the finger for a gesture of its own, or the bar went from
  /// under it. Nothing has happened, so a film that followed it goes back.
  void scrubCancel() {
    if (!_scrub.on || _disposed) return;
    final back = _moved ? _origin : null;
    _letGo();
    if (back != null) unawaited(playback.seekTo(back));
    _refresh();
  }

  void _scrubTo(double place) {
    final at = value.nearest(place);
    if (at == _scrub.place) return;
    final target = _timeAt(at);
    _scrub = ScrubState(at, target, picture: _scrub.picture);
    if (_follows) unawaited(_follow(target));
    if (_pictureWidth > 0) _ask(target);
    _refresh();
  }

  /// Ends the drag, and seeks nowhere.
  void _letGo() {
    _scrub = const ScrubState.off();
    _underWay = false;
    _next = null;
    _wanted = null;
    _again?.cancel();
    if (!_follows) return;
    _follows = false;
    _hear();
    unawaited(playback.engine.setScrubbing(false));
  }

  /// Seeks to [place], and says whether the film goes there.
  Future<bool> _seek(double place, {SeekMode mode = SeekMode.exact}) async {
    final bar = value;
    if (!bar.canStep) return false;
    final to = _timeAt(bar.nearest(place));
    if (!(mayJump?.call(to) ?? true)) return false;
    return playback.seekTo(to, mode: mode);
  }

  /// The place [at] in the time the engine counts in. A live window is looked up
  /// anew each time: it moves on while the finger holds the thumb, and it may
  /// have left behind the position of a stream that was paused.
  Duration _timeAt(double at) {
    final bar = value;
    final part = Duration(
      milliseconds: (bar.measure.inMilliseconds * at).round(),
    );
    if (!bar.live) return part;
    final now = playback.value;
    final start =
        playback.engine.current.seekableStart ??
        now.position - bar.length * (now.windowFraction ?? 0);
    return start + part;
  }

  /// Shows the film at [target], or once the seek that is under way has landed:
  /// one at a time, and of those that wait only the last.
  Future<void> _follow(Duration target) async {
    if (_underWay) {
      _next = target;
      return;
    }
    _next = null;
    _underWay = true;
    final moved = _moved;
    _moved = true;
    final drag = _drags;
    final goes = await playback.seekTo(target, mode: SeekMode.keyframe);
    if (goes || drag != _drags || !_follows) return;
    // It stays where it is, so no news of it will come.
    _underWay = false;
    _moved = moved;
    if (_next case final next?) unawaited(_follow(next));
  }

  void _ask(Duration of) {
    _again?.cancel();
    _wanted = of;
    if (!_asking) unawaited(_askOn());
  }

  /// Asks for one picture after the other, always for the newest place, until
  /// there is one of the place where the finger rests.
  Future<void> _askOn() async {
    _asking = true;
    while (_wanted != null) {
      final of = _wanted!;
      final drag = _drags;
      _wanted = null;
      final bytes = await playback.engine.seekPreview(
        of,
        maxWidth: _pictureWidth,
      );
      if (_disposed) return;
      if (drag != _drags || !_scrub.on) continue;
      if (bytes != null) {
        _scrub = ScrubState(
          _scrub.place!,
          _scrub.target,
          picture: SeekPicture(bytes, of),
        );
        _refresh();
      } else if (_wanted == null) {
        // None yet. The engine goes on fetching it.
        _again = Timer(askAgain, () => _ask(of));
      }
    }
    _asking = false;
  }

  @override
  void dispose() {
    _disposed = true;
    _settle?.cancel();
    _again?.cancel();
    if (hasListeners) _stopListening();
    _hear();
    super.dispose();
  }
}
