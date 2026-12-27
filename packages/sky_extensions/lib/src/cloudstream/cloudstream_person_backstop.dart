/// A CloudStream person call's backstop (plan 2F, Ruling 2F-94). Not
/// exported: the runtime starts one for each person call it runs (Ruling
/// 2F-99).
///
/// The engine makes `load` and `loadLinks` person calls by method, and its
/// clock stands still for them while their plugin's full-screen window shows
/// (a game, a full-screen sign-in), without limit. So their backstop is the
/// runtime's own timer, not the scheduler's timeout: Ruling 2F-4's bound, hold
/// and margin, which stands still while the window shows and counts again once
/// it goes.
///
/// It counts monotonic time, as a timer does (Ruling 2F-99): a jump of the
/// wall clock, as a TV box with no real-time clock makes at its network sync,
/// neither ends it sooner nor later.
library;

import 'dart:async';

/// The person calls' backstops running, each checked again as a screen's
/// windows change. See the library's doc.
final class CloudStreamPersonBackstops {
  /// Backstops that count the time [_monotonic] gives: a monotonic clock's,
  /// which a change of the wall clock never moves.
  CloudStreamPersonBackstops(this._monotonic);

  final Duration Function() _monotonic;
  final _running = Set<CloudStreamPersonBackstop>.identity();

  /// A backstop of [limit], from now: it stands still while [standsStill]
  /// says so, and at its end it runs [expire].
  CloudStreamPersonBackstop start(
    Duration limit, {
    required bool Function() standsStill,
    required void Function() expire,
  }) {
    final backstop = CloudStreamPersonBackstop._(
      limit,
      _monotonic,
      standsStill: standsStill,
      expire: expire,
    );
    _running.add(backstop);
    backstop.check();
    return backstop;
  }

  /// [backstop]'s call has ended: it never runs out.
  void end(CloudStreamPersonBackstop backstop) {
    backstop._stop();
    _running.remove(backstop);
  }

  /// A screen's windows changed, or it opened or ended: each backstop stands
  /// still or counts as its plugin's screens now say.
  void check() {
    for (final backstop in [..._running]) {
      backstop.check();
    }
  }
}

/// One person call's backstop: [limit] of monotonic time, standing still
/// while its plugin's full-screen window shows and counting again once it no
/// longer does; at its end, [expired] is set and its expiry runs.
final class CloudStreamPersonBackstop {
  CloudStreamPersonBackstop._(
    this.limit,
    this._monotonic, {
    required this._standsStill,
    required this._expire,
  }) : _left = limit;

  /// The whole of it: the engine's bound, the hold and the margin.
  final Duration limit;
  final Duration Function() _monotonic;
  final bool Function() _standsStill;
  final void Function() _expire;

  /// What is left of it, as of [_since].
  Duration _left;

  /// Since when it counts, on the monotonic clock; null while it stands
  /// still.
  Duration? _since;
  Timer? _timer;
  bool _stopped = false;

  /// It ran out.
  bool expired = false;

  /// Stands still or counts, as its plugin's screens now say.
  void check() {
    if (_stopped || expired) return;
    final still = _standsStill();
    final since = _since;
    if (still && since != null) {
      _left -= _monotonic() - since;
      _since = null;
      _timer?.cancel();
      _timer = null;
    } else if (!still && since == null) {
      _since = _monotonic();
      _timer = Timer(_left.isNegative ? Duration.zero : _left, _end);
    }
  }

  void _end() {
    if (_stopped || expired) return;
    expired = true;
    _timer = null;
    _expire();
  }

  void _stop() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
  }
}
