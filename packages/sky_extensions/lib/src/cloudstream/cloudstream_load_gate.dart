/// The gate a CloudStream call's load waits at for room under the RAM
/// class's cap (plan 2F, Ruling 2F-93). Not exported: the runtime builds it
/// (Ruling 2F-99).
///
/// - A call's load starts at once when no call waits and it fits under the
///   cap ([CloudStreamLoadGate.admits]). Otherwise it waits here
///   ([CloudStreamLoadGate.wait]), outside the lane, so its call holds no lane
///   slot meanwhile: a call holding one would wait on the calls queued behind
///   it.
/// - Waiting loads go by their call's priority, then by arrival. A cancel of
///   the call's scope takes one out at once, and so does its bound, the
///   call's own timeout (Ruling 2F-101): a wait no use ever frees room for
///   ends as the call would.
/// - Each end of a use pumps the gate ([CloudStreamLoadGate.pump]): the most
///   urgent loads that fit start, each making room first. Once one doesn't
///   fit, none after it starts. A waiting call whose plugin loads by another
///   way meanwhile, or is refused, goes on without a load to start.
library;

import 'dart:async';

import '../scheduler/call.dart' show CallPriority;
import '../scheduler/call_scope.dart';

/// How a wait at the gate ended ([CloudStreamLoadGate.wait]).
enum CloudStreamGateWait {
  /// It may go on: its load started, or it needs none to start any more.
  go,

  /// Its call's scope was cancelled first: it left the gate.
  cancelled,

  /// Its bound passed first: it left the gate.
  timedOut,
}

/// The gate, over the runtime's plugins, of type [P]. See the library's doc.
final class CloudStreamLoadGate<P extends Object> {
  /// A gate that asks [_needsLoad] whether a waiting call's plugin still
  /// needs a load started (it is registered and not refused, and none of its
  /// loads is under way or done), [_fits] whether that load fits under the
  /// cap now, and [_start] to make room for it and start it.
  CloudStreamLoadGate({
    required this._needsLoad,
    required this._fits,
    required this._start,
  });

  final bool Function(P plugin) _needsLoad;
  final bool Function(P plugin) _fits;
  final void Function(P plugin) _start;

  /// The waiting loads, most urgent first: by their call's priority, then by
  /// arrival.
  final _waiting = <_Waiting<P>>[];

  /// [pump] is running, and is to go round once more.
  bool _pumping = false;
  bool _again = false;

  /// Whether a new load of [plugin] may start at once: no call waits, and it
  /// fits.
  bool admits(P plugin) => _waiting.isEmpty && _fits(plugin);

  /// Waits until a call's load of [plugin], at [priority], may go on: [pump]
  /// started it, or it needs none to start any more. [scope]'s cancel, or
  /// [bound] passing, takes it out of the gate at once first, which the
  /// outcome says.
  Future<CloudStreamGateWait> wait(
    P plugin,
    CallPriority priority,
    CallScope scope,
    Duration bound,
  ) async {
    final waiting = _Waiting<P>(plugin, priority);
    final behind = _waiting.indexWhere(
      (other) => other.priority.index > priority.index,
    );
    _waiting.insert(behind < 0 ? _waiting.length : behind, waiting);
    pump();
    final outcome = await _first(waiting.ready.future, scope, bound);
    if (outcome != CloudStreamGateWait.go) _waiting.remove(waiting);
    return outcome;
  }

  /// Starts the waiting loads that fit under the cap now, most urgent first;
  /// once one doesn't fit, none after it starts. A call whose plugin needs no
  /// load any more goes on. A pump asked for while one runs (making room
  /// unloads, and an unload pumps) makes it go round once more, never nested.
  void pump() {
    if (_pumping) {
      _again = true;
      return;
    }
    _pumping = true;
    try {
      do {
        _again = false;
        var full = false;
        for (final waiting in [..._waiting]) {
          final plugin = waiting.plugin;
          if (_needsLoad(plugin)) {
            if (full || !_fits(plugin)) {
              full = true;
              continue;
            }
            _start(plugin);
          }
          _waiting.remove(waiting);
          waiting.go();
        }
      } while (_again);
    } finally {
      _pumping = false;
    }
  }
}

/// Whichever comes first: [ready], [scope]'s cancel, or [bound] passing. The
/// wait hangs on a child scope of its own, detached after, and its timer goes
/// with it.
Future<CloudStreamGateWait> _first(
  Future<void> ready,
  CallScope scope,
  Duration bound,
) {
  if (scope.isCancelled) return Future.value(CloudStreamGateWait.cancelled);
  final wait = CallScope(parent: scope);
  final outcome = Completer<CloudStreamGateWait>();
  void end(CloudStreamGateWait how) {
    if (!outcome.isCompleted) outcome.complete(how);
  }

  final timer = Timer(bound, () => end(CloudStreamGateWait.timedOut));
  ready.then<void>((_) => end(CloudStreamGateWait.go));
  wait.whenCancelled.then<void>((_) => end(CloudStreamGateWait.cancelled));
  return outcome.future.whenComplete(() {
    timer.cancel();
    wait.detach();
  });
}

/// A call's load waiting at the gate.
final class _Waiting<P> {
  _Waiting(this.plugin, this.priority);

  final P plugin;

  /// Its call's priority: the most urgent goes first.
  final CallPriority priority;

  /// Completes when it may go on: its load started, or none is to start.
  final ready = Completer<void>();

  void go() {
    if (!ready.isCompleted) ready.complete();
  }
}
