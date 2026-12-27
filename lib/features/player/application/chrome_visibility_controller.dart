import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'screen_reader.dart';

/// Whether the player chrome is on screen, and the one clock that takes it
/// away.
///
/// The timer has no public surface. Callers say what happened - a [poke], a
/// [toggle], a hold for as long as a sheet or a drag or a resting mouse lasts -
/// and the clock is a consequence.
///
/// A [ValueNotifier] rather than widget state so gesture callbacks, key
/// handlers, sheet lifetimes and hover can all drive it without any of them
/// owning a setState; the chrome listens once.
class ChromeVisibilityController extends ValueNotifier<bool> {
  /// Born visible and armed. Nothing hides until [isPlaying] reports true, so
  /// the bars stay up through resolution and buffering.
  ChromeVisibilityController({
    required bool Function() isPlaying,
    this.hideAfter = const Duration(seconds: 3),
  }) : _isPlaying = isPlaying,
       super(true) {
    _restart();
  }

  final Duration hideAfter;
  final bool Function() _isPlaying;

  Timer? _timer;

  /// Until when it stays at least ([show]).
  DateTime? _until;
  int _holds = 0;
  bool _disposed = false;

  /// Whether a key has taken the focus into the bars. The player's keys say it.
  bool Function() keyIsInBars = () => false;

  /// Somebody is at the player: a finger, a key, the mouse.
  void Function()? onViewer;

  /// Whether the bars stay for a screen reader. On a computer they do so only for
  /// somebody who has gone into them with a key ([screenReaderIsGuessed]).
  bool get _staysForReader => screenReaderIsGuessed
      ? screenReaderIsLikely && keyIsInBars()
      : screenReaderIsOn;

  /// True while something owns the screen - a sheet, a drag, a mouse resting
  /// on a bar - and the chrome must not go out from under it.
  bool get isHeld => _holds > 0;

  /// Something happened that the viewer should see the chrome for. Reveals it
  /// if hidden and restarts the clock either way.
  ///
  /// With [hold] the clock stops instead, until the matching [release]. Holds
  /// nest, so a sheet opened from a hovered bar comes out right whichever
  /// ends first.
  void poke({bool hold = false}) {
    onViewer?.call();
    if (hold) _holds++;
    value = true;
    _restart();
  }

  /// Something has come with it by itself that takes a while to read, so it is
  /// there for [atLeast]. What the viewer does meanwhile makes that no shorter;
  /// putting it away ends it.
  void show({required Duration atLeast}) {
    _until = clock.now().add(atLeast);
    value = true;
    _restart();
  }

  /// Ends one hold. The clock re-arms only when the last one goes.
  void release() {
    assert(_holds > 0, 'release without a matching hold');
    if (_holds > 0) _holds--;
    _restart();
  }

  /// Keeps visible chrome alive without revealing hidden chrome. For raw
  /// pointer-down: a tap that dismisses the bars also produces one, and if
  /// that re-showed them the bars could never be dismissed at all.
  void keepAlive() {
    onViewer?.call();
    if (value) _restart();
  }

  /// A screen reader was switched on or off in the middle of the film. It can
  /// only read what is there, and once it has gone the bars go as ever.
  void readerChanged() {
    if (_staysForReader) {
      poke();
    } else if (value) {
      _restart();
    }
  }

  /// Back puts it away whatever holds it, a key that is down among them. The
  /// holds end as ever, and none of them brings it back.
  void dismiss() {
    if (value) _hide();
  }

  /// The bare tap on the video. Hiding here is the viewer's explicit choice,
  /// so it goes through even while paused; a hold still wins, because what is
  /// being held is not what was tapped.
  void toggle() {
    if (!value) {
      poke();
    } else if (isHeld) {
      _restart();
    } else {
      _hide();
    }
  }

  /// Holds for the life of [action] - a sheet, a dialog, a menu - then re-arms.
  /// Everything the player itself opens over the film goes through here
  /// ([hasOpened]).
  Future<T> whileHeld<T>(Future<T> Function() action) async {
    poke(hold: true);
    _opened++;
    try {
      return await action();
    } finally {
      _opened--;
      release();
    }
  }

  /// Whether something the player itself has opened lies over it. Whatever else
  /// does is somebody else's, as a site's check.
  bool get hasOpened => _opened > 0;
  int _opened = 0;

  void _restart() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || !value || isHeld) return;
    // A screen reader explores by swiping or flicking between elements, which
    // dispatches no pointer event to Flutter, so nothing in that exploration
    // pokes this clock. Hiding mid-exploration is not just visual: both bars
    // hide behind an opacity-0 AnimatedOpacity, and RenderAnimatedOpacityMixin
    // drops a fully transparent subtree from the semantics tree, so every
    // bottom-bar control leaves the accessibility tree and focus resets. So
    // while an assistive technology is driving, the chrome stays. On a computer
    // the clock goes on and asks again: nobody tells it that the focus has left
    // the bars.
    if (_staysForReader && !screenReaderIsGuessed) return;
    final left = _until?.difference(clock.now()) ?? Duration.zero;
    _timer = Timer(left > hideAfter ? left : hideAfter, _expire);
  }

  void _expire() {
    // Paused means the viewer is looking at something, so wait and re-check
    // rather than hiding on a schedule. Same for a screen reader switched on
    // after this timer was armed: [_restart] declines to re-arm.
    if (!_isPlaying() || _staysForReader) {
      _restart();
      return;
    }
    _hide();
  }

  void _hide() {
    _timer?.cancel();
    _timer = null;
    _until = null;
    value = false;
  }

  /// A sheet can outlive the player and release its hold afterwards; that
  /// must not start a timer into a dead notifier.
  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
