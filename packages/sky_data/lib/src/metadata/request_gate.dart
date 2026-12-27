import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:meta/meta.dart' show visibleForTesting;

import 'metadata_support.dart' show MetadataCancelled;

/// One request at a time, with a minimum gap between sends and a hold after a
/// 429: how a metadata client paces a service (plan 3A, Ruling 3A-10; D1).
///
/// - **Order:** one turn at a time, in arrival order.
/// - **A cached answer:** when a request's turn comes, its `cached` reader is
///   read first, before any wait. An answer there is returned at once: nothing
///   is sent, and the gap's clock is left alone. So a queued twin of a request
///   just answered spends no gap.
/// - **The gap:** a send starts no earlier than `minGap` after the last send
///   ended, in success or failure, and no earlier than a hold's end. The gap
///   is between turns: sky_net's retries inside one send keep their own
///   back-off.
/// - **A hold:** [holdFor] holds the gate until its wait has passed; of two
///   holds, the later end wins. A turn that waits already is held too.
/// - **The wait's limit:** a request whose send would start more than
///   `maxWait` from now throws [RequestGateHeld] with the time left, sending
///   nothing, and so does each request behind it while the hold lasts.
///   `maxWait` is `RetryPolicy.maxRetryAfter`'s 10 s, so no screen waits on a
///   long hold.
/// - **A cancel:** a request whose cancel token is cancelled while it waits
///   throws [MetadataCancelled] then, sends nothing, and the queue moves on. A
///   cancel once the request is sent is dio's own.
///
/// Time comes from `clock.now()` and `Future.delayed`, so `fakeAsync` drives
/// it in tests. In the app, `clock.now()` is the wall clock, which can be set
/// back or forward while time runs on. A step back is taken out of the gate's
/// times, so the gap and a hold keep what they had left, rather than last the
/// step or fail every request as held. A step forward counts as time passing:
/// a send may go early, and a hold end early (Ruling 3A-37).
final class RequestGate {
  RequestGate({
    required this._minGap,
    this._maxWait = const Duration(seconds: 10),
  });

  final Duration _minGap;
  final Duration _maxWait;

  /// When the last send ended, or null before the first.
  DateTime? _lastSendEnded;

  /// When the latest hold ends, or null before the first.
  DateTime? _heldUntil;

  /// The latest the clock is known to read: the gate's own latest reading, or
  /// the end of a wait that ran its whole length. A reading before it means
  /// the clock was set back ([_now]).
  DateTime? _lastSeen;

  /// Completes once the turn queued last is over.
  Future<void> _queue = Future<void>.value();

  /// The wake of the turn that waits for its start, while one does: a hold
  /// that moves completes it, so that the turn reads its start again. Each
  /// wait has its own, dropped when the wait ends, so a finished wait leaves
  /// nothing behind. A wake shared by every wait would keep a listener for
  /// each until a hold moved, which with no 429 is never (Ruling 3A-39).
  _Wake? _wake;

  /// For tests: how many waits listen to the wake the gate holds. One while a
  /// turn waits, and none between waits.
  @visibleForTesting
  int get debugWakeListeners => _wake?.listeners ?? 0;

  /// Sends [send] at this request's turn, once the gap and any hold allow, and
  /// gives its answer or its failure; or gives `cached`'s answer at the turn,
  /// sending nothing, when it has one.
  ///
  /// Throws [RequestGateHeld] when the send would wait more than `maxWait`,
  /// and [MetadataCancelled] when [cancelToken] is cancelled before the send.
  ///
  /// **The token:** each wait, in line or for the start, hangs a listener on
  /// [cancelToken], which keeps that wait reachable, about 1 KB, until the
  /// token is cancelled or dropped (3A-2's re-review). So give each request,
  /// or each provider, a token of its own, cancelled or dropped with it: never
  /// one token for many requests. The clients give the gate a token of each
  /// call's own, linked to their caller's (`linkCancel`).
  ///
  /// **How late:** a send waits at most `maxWait` for its start, save in one
  /// unplanned pattern. A [holdFor] that reads the clock while a wait is under
  /// way, with a step back of the clock between the two readings, can add up
  /// to that wait again, at most `maxWait`, so a request can wait more than
  /// 10 s in all (3A-2's re-review; [_waitForStart]). Holds come from a 429
  /// inside a send, which no wait overlaps, so the clients never meet it.
  Future<T> run<T>(
    Future<T> Function() send, {
    T? Function()? cached,
    CancelToken? cancelToken,
  }) async {
    final turnBefore = _queue;
    final over = Completer<void>();
    // The turn behind waits for this one and for the one before it, so a turn
    // that ends early, by a cancel, lets nothing pass the turn before it.
    _queue = turnBefore.then((_) => over.future);
    try {
      await _waitForTurn(turnBefore, cancelToken);
      final answer = cached?.call();
      if (answer != null) return answer;
      await _waitForStart(cancelToken);
      try {
        return await send();
      } finally {
        _lastSendEnded = _now();
      }
    } finally {
      over.complete();
    }
  }

  /// Holds every send until [retryAfter] from now has passed, unless a hold
  /// already ends later.
  void holdFor(Duration retryAfter) {
    final end = _now().add(retryAfter);
    final heldUntil = _heldUntil;
    if (heldUntil != null && !end.isAfter(heldUntil)) return;
    _heldUntil = end;
    final wake = _wake;
    _wake = null;
    wake?.complete();
  }

  /// Waits until [turnBefore] is over, or throws [MetadataCancelled] as soon
  /// as [token] is cancelled: the race itself throws ([_cancelOf]).
  Future<void> _waitForTurn(Future<void> turnBefore, CancelToken? token) async {
    _throwIfCancelled(token);
    await (token == null
        ? turnBefore
        : Future.any<void>([turnBefore, _cancelOf(token)]));
    _throwIfCancelled(token);
  }

  /// Waits until a send may start. Throws [RequestGateHeld] when that is more
  /// than `maxWait` away, and [MetadataCancelled] as soon as [token] is
  /// cancelled. A hold that moves while it waits is read again.
  Future<void> _waitForStart(CancelToken? token) async {
    while (true) {
      // The cancel is read first, and raced below as a future that throws
      // ([_cancelOf]). A token's own `whenCancel` stays completed once it is
      // cancelled: a race on it would return at once, every time, and a loop
      // that missed this check would spin on microtasks and freeze the
      // isolate. The throwing race ends the wait instead (Ruling 3A-37, M1).
      _throwIfCancelled(token);
      final now = _now();
      final wait = _waitAt(now);
      if (wait <= Duration.zero) return;
      if (wait > _maxWait) throw RequestGateHeld(wait);
      final wake = _wake = _Wake();
      final Object? woke;
      try {
        woke = await Future.any<Object?>([
          Future<Object?>.delayed(wait, () => _waitedOut),
          wake.future,
          if (token != null) _cancelOf(token),
        ]);
      } finally {
        if (identical(_wake, wake)) _wake = null;
      }
      // A wait that ran its whole length means the clock reads at least its
      // end now; a reading below that is a step back, which [_now] takes out.
      // Only when nothing else read the clock meanwhile: a holdFor's reading
      // has taken out part of any step already, in the frame after it, and
      // the wait's end, in the frame before it, would take that part out a
      // second time, and could let a send pass a hold (Ruling 3A-39).
      //
      // The cost of that rule is lateness, never an early send: the step the
      // wait's end would have taken out stays in, so the next wait runs up to
      // this wait's length longer, at most `maxWait`, and a request can wait
      // more than `maxWait` in all. Only a holdFor during a wait that a step
      // back crosses does it (3A-2's re-review measured 15.0 s with holds up
      // to 9.5 s); the clients hold only inside a send.
      if (identical(woke, _waitedOut) && identical(_lastSeen, now)) {
        _sawAtLeast(now.add(wait));
      }
    }
  }

  /// The clock's reading. A reading before the latest the gate knows of
  /// ([_lastSeen]) means the clock was set back: the last send's end and the
  /// hold's end move back by the same step, so the gap and the hold keep what
  /// they had left. The step is measured from what the gate last knew, so
  /// time that passed before the step, while the gate read no clock, is lost:
  /// a wait then runs that much longer, never more than the gap or the hold.
  /// A hold that this makes read as more than `maxWait` away fails its
  /// requests as held, rather than making them wait (Ruling 3A-39).
  ///
  /// A reading after it is taken as time passing, a step forward with it.
  DateTime _now() {
    final now = clock.now();
    final lastSeen = _lastSeen;
    if (lastSeen != null && now.isBefore(lastSeen)) {
      final step = lastSeen.difference(now);
      _lastSendEnded = _lastSendEnded?.subtract(step);
      _heldUntil = _heldUntil?.subtract(step);
    }
    _lastSeen = now;
    return now;
  }

  /// Notes that the clock reads at least [time] now.
  void _sawAtLeast(DateTime time) {
    final lastSeen = _lastSeen;
    if (lastSeen == null || time.isAfter(lastSeen)) _lastSeen = time;
  }

  /// How long a send must wait at [now]: until `minGap` after the last send
  /// ended, and until the hold's end. Zero or less when it may start.
  Duration _waitAt(DateTime now) {
    var start = now;
    final lastSendEnded = _lastSendEnded;
    if (lastSendEnded != null) {
      final afterGap = lastSendEnded.add(_minGap);
      if (afterGap.isAfter(start)) start = afterGap;
    }
    final heldUntil = _heldUntil;
    if (heldUntil != null && heldUntil.isAfter(start)) start = heldUntil;
    return start.difference(now);
  }

  static void _throwIfCancelled(CancelToken? token) {
    if (token?.isCancelled ?? false) throw const MetadataCancelled();
  }

  /// A future that fails with [MetadataCancelled] once [token] is cancelled.
  /// A wait races it, so that the cancel itself ends the wait.
  static Future<Never> _cancelOf(CancelToken token) =>
      token.whenCancel.then<Never>((_) => throw const MetadataCancelled());

  /// What a wait's timer gives when the wait runs its whole length.
  static const Object _waitedOut = Object();
}

/// A request the gate would hold more than its `maxWait`: a 429's
/// `Retry-After` too long to wait at a screen. It sends nothing.
///
/// The clients read it as rate limited, with [remaining] as the wait
/// (Ruling 3A-6).
final class RequestGateHeld implements Exception {
  const RequestGateHeld(this.remaining);

  /// How long the request would have waited for its send.
  final Duration remaining;

  @override
  String toString() => 'RequestGateHeld($remaining)';
}

/// What wakes a waiting turn when a hold moves. It counts the waits that
/// raced it, each of which left a listener on its future.
final class _Wake {
  final Completer<void> _completer = Completer<void>();

  /// How many waits raced [future].
  int listeners = 0;

  /// The future a wait races, which then holds a listener of that wait's.
  Future<void> get future {
    listeners++;
    return _completer.future;
  }

  void complete() => _completer.complete();
}
