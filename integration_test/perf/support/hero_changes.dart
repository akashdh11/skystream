/// What the kit's perf suites read of the hero's slide changes, through its
/// debug hook (plan 3C, Rulings 3C-3, 3C-25 and 3C-30), and each phase as it
/// comes for a suite that asks (plan 3B, Ruling 3B-23). It needs no device:
/// `test/integration_support/hero_changes_test.dart` drives the hook by hand
/// on the host.
library;

import 'dart:async' show Completer;
import 'dart:developer' show Timeline;

import 'package:flutter_test/flutter_test.dart' show TestFailure;
import 'package:nightfall/nightfall.dart' show NfHero, NfHeroTransitionPhase;

/// The slide changes of every hero on screen, as `NfHero.transitionHook`
/// reports them, from [install] until [uninstall].
///
/// A change runs from its `start` to its `settled`: the fade, and the settle
/// frame after it in which the image cache lets go of the outgoing decode
/// (Ruling 3C-30). That is the span an idle suite leaves out of its count,
/// through `PerfBinding.excluding` set to [changing]. The hero calls the hook
/// in debug and profile builds, so in the perf runs, and never in release.
///
/// It keeps no fade length (M4): 3E's `hero.transition_max_ms` reads `start`
/// to `fadeEnd` itself. What it times is the settle, from `fadeEnd` to
/// `settled` ([settles], [settleMs]), which the rotating idle test holds to
/// the one frame after the fade's last (M5).
final class HeroChanges {
  HeroChanges._(this._onPhase);

  /// Starts hearing every hero's changes: sets `NfHero.transitionHook`, which
  /// the suite takes off with [uninstall] in a tear-down, so no later test
  /// hears it.
  ///
  /// [onPhase], when given, is told each phase as it is heard, in order, once
  /// the counts have taken it in: at a `start`, [changing] is already true
  /// and [started] counts it. So it runs before a wait for that `settled`
  /// ([untilSettled]) ends. cache_cap_test reads the decode audit there (plan
  /// 3B, Ruling 3B-23).
  static HeroChanges install({
    void Function(NfHeroTransitionPhase phase)? onPhase,
  }) {
    final changes = HeroChanges._(onPhase);
    NfHero.transitionHook = changes._hook;
    return changes;
  }

  /// What [install] was given to tell each phase, or null.
  final void Function(NfHeroTransitionPhase phase)? _onPhase;

  /// This one's hook, kept so that [uninstall] knows it.
  late final void Function(NfHeroTransitionPhase phase) _hook = _hear;

  /// Stops hearing: clears `NfHero.transitionHook`, unless another hook has
  /// taken its place since.
  void uninstall() {
    if (identical(NfHero.transitionHook, _hook)) NfHero.transitionHook = null;
  }

  /// Whether a change is in progress: from its `start` to its `settled`.
  bool get changing => _changing;
  bool _changing = false;

  /// How many changes have started.
  int get started => _started;
  int _started = 0;

  /// How many changes have settled: each `settled` heard, with or without a
  /// `fadeEnd`. Every change that starts settles, so a suite that compares it
  /// with [started] over its window sees a change that never did, whose span
  /// would hide every request after it (plan 3C, Ruling 3C-65).
  int get settled => _settled;
  int _settled = 0;

  /// How many fades have ended: for the message of a wait that gives up.
  int _faded = 0;

  /// For each change that faded in, in order, when its `fadeEnd` and its
  /// `settled` were heard, on the timeline's clock in microseconds
  /// (`Timeline.now`). Between them lies the frame after the fade's last,
  /// which the hero asks for (Ruling 3C-30). The engine's frame timings are on
  /// the same clock, so a suite can count the frames begun between the two.
  ///
  /// A hero removed in the middle of its fade reports `settled` with no
  /// `fadeEnd`, and that change has no entry. One removed between its
  /// `fadeEnd` and its `settled` reports `settled` as it goes, after its
  /// `fadeEnd`, so its entry ends at the removal.
  List<({int fadeEnd, int settled})> get settles =>
      List<({int fadeEnd, int settled})>.unmodifiable(_settles);
  final List<({int fadeEnd, int settled})> _settles = [];

  /// For each change in [settles], the milliseconds from its `fadeEnd` to its
  /// `settled`.
  List<double> get settleMs => [
    for (final (:fadeEnd, :settled) in _settles) (settled - fadeEnd) / 1000,
  ];

  /// When the change in progress faded in, on the timeline's clock in
  /// microseconds, or null.
  int? _fadeEndAt;

  /// The waits for the next `settled`.
  final List<Completer<void>> _waiters = [];

  /// Completes at the next `settled` heard after the call, in real time and
  /// with no pump. When none comes [within], it fails with a [TestFailure]
  /// that names the changes seen since [install].
  Future<void> untilSettled({required Duration within}) {
    final waiter = Completer<void>();
    _waiters.add(waiter);
    return waiter.future.timeout(
      within,
      onTimeout: () {
        _waiters.remove(waiter);
        throw TestFailure(
          'No hero change settled within ${within.inMilliseconds / 1000} s. '
          'Seen since the hook was installed: $_started started, $_faded '
          'faded in and $_settled settled'
          '${_changing ? ', with one in progress' : ''}.',
        );
      },
    );
  }

  void _hear(NfHeroTransitionPhase phase) {
    final now = Timeline.now;
    switch (phase) {
      case NfHeroTransitionPhase.start:
        _started++;
        _changing = true;
        _fadeEndAt = null;
      case NfHeroTransitionPhase.fadeEnd:
        _faded++;
        _fadeEndAt = now;
      case NfHeroTransitionPhase.settled:
        _settled++;
        _changing = false;
        final fadeEndAt = _fadeEndAt;
        _fadeEndAt = null;
        if (fadeEndAt != null) {
          _settles.add((fadeEnd: fadeEndAt, settled: now));
        }
        final waiters = List.of(_waiters);
        _waiters.clear();
        for (final waiter in waiters) {
          waiter.complete();
        }
    }
    // After the counts, and before any waiter's future runs, which a
    // completer's listeners do in a later microtask.
    _onPhase?.call(phase);
  }
}
