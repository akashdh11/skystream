import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show VoidCallback;

/// Why a hero does not rotate on its own (plan 3C, Ruling 3C-5). Each is held
/// and released on its own; the hero rotates while none is held.
enum HeroPause {
  /// Focus is inside the hero, and shown (`InputModality.focusVisibleOf`). A
  /// tap that leaves focus on a hero button on a phone shows none.
  focused,

  /// Under half of the hero's height is in its vertical scroll view's
  /// viewport.
  outOfView,

  /// The hero's `TickerMode` is off.
  tickersOff,

  /// A kit overlay is open, or the hero's route is not the current one.
  covered,

  /// The app is not resumed: inactive, hidden, paused or detached.
  background,

  /// A minute has passed with no key or pointer event
  /// (`InputModalityScope.idleFor`).
  idle,

  /// Reduce Motion is on (`NfMotion.reduced`).
  reducedMotion,

  /// A screen reader is on (`MediaQuery.accessibleNavigationOf`), where a
  /// phone or a TV has no pause control (WCAG 2.2.2).
  screenReader,

  /// The person pressed the desktop pause toggle (Ruling 3C-10).
  person,

  /// A mouse is over the hero (plan 3S, decision 7). A finger or a pen is none.
  hovered,
}

/// The dwell of a hero that rotates on its own (plan 3C, Rulings 3C-4, 3C-5
/// and 3C-31): a slide is current for [_dwell], 5 s, from its change's start,
/// on a one-shot `Timer`, never a periodic one (OV3 rule 6).
///
/// The kit's own: the barrel does not export it. The hero's state owns one.
///
/// - **Nothing is armed before [start],** which the hero calls once first
///   focus has landed (Ruling 3C-31): a hero focused at launch holds its focus
///   pause by then, and arms nothing.
/// - **It rotates** ([rotating]) once started, while no pause is held, with
///   two slides or more. A hero of one slide never does.
/// - **A dwell is armed** when the rotation starts, when a slide becomes
///   current at a change's start, when the last pause is released, and when a
///   second slide comes; each time while it rotates, and each time a fresh one.
///   `onDwellStart` hears each.
/// - **A pause** cancels the dwell. Its release arms nothing while another
///   pause is held, and the last release arms a fresh dwell: no slide changes
///   the moment a pause ends.
/// - **The dwell's end** is heard once, by `onDwellEnd`; the hero starts its
///   change then, once the next slide's precache has completed (Ruling 3C-6).
/// - **Disposed,** it cancels its timer and hears nothing more.
class HeroRotation {
  /// A rotation that tells `onDwellStart` whenever it arms a dwell, and
  /// `onDwellEnd` when one runs out, `dwell` after it was armed.
  HeroRotation({
    required this._onDwellStart,
    required this._onDwellEnd,
    this._dwell = const Duration(seconds: 5),
  });

  final VoidCallback _onDwellStart;
  final VoidCallback _onDwellEnd;
  final Duration _dwell;

  /// The pauses held now.
  final Set<HeroPause> _held = <HeroPause>{};

  /// How many slides the hero has.
  int _count = 0;

  /// Whether [start] has been called, and [dispose] not.
  bool _started = false;
  bool _disposed = false;

  /// The dwell, while one is armed.
  Timer? _timer;

  /// Whether the hero rotates on its own: started, no pause held, and two
  /// slides or more.
  bool get rotating => _started && !_disposed && _held.isEmpty && _count >= 2;

  /// Starts the rotation, and arms its first dwell when it rotates. Nothing is
  /// armed before it, and a second call does nothing.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    if (rotating) _arm();
  }

  /// Holds [why], which cancels the dwell. A pause held already is held once.
  void hold(HeroPause why) {
    if (_disposed || !_held.add(why)) return;
    _cancel();
  }

  /// Releases [why]. The last release arms a fresh dwell; one while another
  /// pause is held, or of a pause that is not held, arms nothing.
  void release(HeroPause why) {
    if (_disposed || !_held.remove(why)) return;
    if (rotating) _arm();
  }

  /// A slide became current at a change's start: a fresh dwell, when it
  /// rotates, so changes start a dwell apart.
  void slideBecameCurrent() {
    if (rotating) _arm();
  }

  /// The hero has [count] slides now: a hero that comes to one stops, and one
  /// that comes to two starts a dwell.
  set slideCount(int count) {
    if (count == _count) return;
    final before = rotating;
    _count = count;
    if (before && !rotating) _cancel();
    if (!before && rotating) _arm();
  }

  /// Cancels the dwell: nothing is pending, and nothing is heard after.
  void dispose() {
    _disposed = true;
    _cancel();
  }

  void _arm() {
    _timer?.cancel();
    _timer = Timer(_dwell, _end);
    _onDwellStart();
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void _end() {
    _timer = null;
    if (!_disposed) _onDwellEnd();
  }
}
