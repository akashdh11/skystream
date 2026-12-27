/// A gate in front of one lane of the scheduler (Rulings 2G-33, 2E-8 and
/// 2E-64): Stremio's walk gate, shared, and the search fan-out's pacer's
/// (Ruling 2J-23, M1).
library;

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../model/extension_failure.dart';
import 'call.dart';
import 'call_scope.dart';
import 'extension_scheduler.dart';
import 'lanes.dart';

/// At most `max(1, limit - 1)` pieces of work past the gate at once, `limit`
/// being [lane]'s, read from the scheduler at each start: the gate's room.
/// Long work that holds a lane's slot (a Stremio walk, up to 55 s; a Nuvio
/// run, up to 195 s) would otherwise take every slot on a low device, and the
/// scheduler keeps no slot for on-screen work but from background calls: a
/// meta, a search or a catalog asked on screen would wait behind it. So a
/// slot stays free (the 2G final review's I4).
///
/// - Work past the gate holds its place until it gives it back with [leave],
///   exactly once. Its owner says when: a Stremio walk when its run returns,
///   or when its call ends without having run; a Nuvio run once its slot is
///   closed, or when it ends without having opened one.
/// - Work waiting at the gate holds no slot. The most urgent goes first
///   (onScreen, then sources, then background), then the first to come.
/// - A cancel of a waiting piece's scope takes it out at once, failing
///   [ExtensionCancelled].
/// - With [onePerOwner], at most one piece of an owner is past the gate at a
///   time, and none while its owner is held ([hold]): the most urgent waiter
///   whose owner is free goes first, then the first to come of those.
/// - With [keepOneFree] off, the room is the lane's whole limit: the search
///   fan-out's pacer, whose calls are short and on screen (Ruling 2J-23, M1).
/// - While [paused], nothing is let through, and the pieces past the gate go
///   on: the pacer of a search whose screen is covered (Ruling 2J-5).
///
/// Background work let through, then queued while the scheduler is paused,
/// keeps its place until the scheduler resumes.
final class LaneGate {
  /// A gate in front of [lane] of [scheduler], whose limit it reads at each
  /// start, with [onePerOwner] and [keepOneFree] as they say.
  LaneGate(
    this._scheduler,
    this.lane, {
    this.onePerOwner = false,
    this.keepOneFree = true,
  });

  final ExtensionScheduler _scheduler;

  /// The lane whose limit bounds the gate.
  final ExtensionLane lane;

  /// Whether at most one piece of an owner is past the gate at a time, and
  /// none while the owner is held (Ruling 2E-64): Nuvio's runs, of which the
  /// pool runs one of a scraper at a time, so a second past the gate would
  /// hold a place idle. Off, as Stremio's walks have it, an owner's pieces go
  /// through side by side.
  final bool onePerOwner;

  /// Whether the room keeps one of the lane's slots free, at
  /// `max(1, limit - 1)`, as Stremio's walks and Nuvio's runs have it. Off,
  /// the room is the lane's whole limit: the search fan-out's pacer (Ruling
  /// 2J-23, M1), which only holds a search's calls to one per slot.
  final bool keepOneFree;

  /// How many pieces of work are past the gate.
  int _inside = 0;

  /// Whether nothing is let through, from [pause] to [resume].
  bool _paused = false;

  /// The pieces waiting, in the order they came.
  final _waiting = <_GateWaiter>[];

  /// With [onePerOwner], each busy owner and how many marks it has: one for
  /// its piece past the gate, and one for each hold.
  final _marks = <ExtensionId, int>{};

  /// How many pieces may be past the gate now.
  int get _room {
    final limit = _scheduler.stats.limits[lane];
    if (!keepOneFree) return limit;
    return limit > 1 ? limit - 1 : 1;
  }

  /// Whether the gate is paused: nothing is let through until [resume].
  bool get paused => _paused;

  /// Lets nothing through from now on, until [resume]. The pieces past the
  /// gate go on, and give their places back as they end, and the waiters
  /// keep theirs: a cancel still takes one out at once.
  void pause() => _paused = true;

  /// Lets the waiters through again, while there is room, in their order.
  /// Resuming a gate that is not paused does nothing.
  void resume() {
    if (!_paused) return;
    _paused = false;
    _admit();
  }

  /// Lets a piece of work of [owner] at [priority] through: null when it goes
  /// through at once, else a future that completes when it does, or fails
  /// [ExtensionCancelled] when [scope] is cancelled first. A piece let
  /// through must [leave] once.
  Future<void>? enter(
    ExtensionId owner,
    CallPriority priority,
    CallScope scope,
  ) {
    if (scope.isCancelled) return Future.error(ExtensionCancelled(owner));
    if (!_paused && _waiting.isEmpty && _inside < _room && !_isBusy(owner)) {
      _take(owner);
      return null;
    }
    // Its own scope, detached once it is let through, so that [scope] keeps
    // nothing of a wait that is over.
    final waiter = _GateWaiter(owner, priority, CallScope(parent: scope));
    _waiting.add(waiter);
    unawaited(
      waiter.scope.whenCancelled.then((_) {
        if (_waiting.remove(waiter)) {
          waiter.done.completeError(ExtensionCancelled(owner));
        }
      }),
    );
    _admit();
    // With [onePerOwner], the pieces waiting may all be of busy owners, and
    // this one may go through at once past them.
    if (onePerOwner && waiter.done.isCompleted) return null;
    return waiter.done.future;
  }

  /// Gives back the place of a piece let through: with [onePerOwner], the
  /// piece of [owner], whose mark goes with it.
  void leave([ExtensionId? owner]) {
    _inside--;
    if (onePerOwner) _unmark(owner!);
    _admit();
  }

  /// Holds [owner], taking no place, so that no piece of it is let through
  /// until [release]: a Nuvio settings run, which passes the gate by, while
  /// it runs (Ruling 2E-64). Only with [onePerOwner].
  void hold(ExtensionId owner) {
    assert(onePerOwner, 'a hold needs a gate of one piece per owner');
    _mark(owner);
  }

  /// Lets go of a [hold] of [owner], once.
  void release(ExtensionId owner) {
    _unmark(owner);
    _admit();
  }

  bool _isBusy(ExtensionId owner) => onePerOwner && (_marks[owner] ?? 0) > 0;

  void _take(ExtensionId owner) {
    _inside++;
    if (onePerOwner) _mark(owner);
  }

  void _mark(ExtensionId owner) => _marks[owner] = (_marks[owner] ?? 0) + 1;

  void _unmark(ExtensionId owner) {
    final left = (_marks[owner] ?? 0) - 1;
    if (left == 0) {
      _marks.remove(owner);
    } else {
      _marks[owner] = left;
    }
  }

  /// Lets the waiting pieces through while there is room, unless the gate is
  /// paused: the most urgent first, then the first to come, passing over,
  /// with [onePerOwner], any whose owner is busy.
  void _admit() {
    if (_paused) return;
    while (_inside < _room) {
      _GateWaiter? next;
      for (final waiter in _waiting) {
        if (_isBusy(waiter.owner)) continue;
        if (next == null || waiter.priority.index < next.priority.index) {
          next = waiter;
        }
      }
      if (next == null) return;
      _waiting.remove(next);
      next.scope.detach();
      _take(next.owner);
      next.done.complete();
    }
  }

  /// How many pieces are past the gate, for tests: every place given back
  /// exactly once leaves none.
  @visibleForTesting
  int get debugInside => _inside;

  /// How many pieces wait, for tests.
  @visibleForTesting
  int get debugWaiting => _waiting.length;

  /// How many marks the owners hold, places and holds together, for tests:
  /// every one given back exactly once leaves none.
  @visibleForTesting
  int get debugMarks => _marks.values.fold(0, (sum, marks) => sum + marks);
}

/// One piece of work waiting at a [LaneGate].
final class _GateWaiter {
  _GateWaiter(this.owner, this.priority, this.scope);

  final ExtensionId owner;
  final CallPriority priority;

  /// The wait's own scope, a child of the work's.
  final CallScope scope;

  final Completer<void> done = Completer();
}
