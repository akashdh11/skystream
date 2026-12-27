/// One SkyStream package's runtime slot, shared by its providers (plan 2D-12,
/// Rulings 2D-4 and 2D-44).
library;

import 'dart:async';

import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../js/bridge/main_bridge.dart';
import '../js/js_pool.dart';
import '../js/protocol.dart';
import '../model/extension_failure.dart';

/// One SkyStream package's runtime slot, which every provider of the package
/// shares: its namespaces are evaluated into it (Rulings 2D-4 and 2D-44).
///
/// - **Opening.** The first call of any of the package's namespaces opens it,
///   with the package's preference snapshot from the pool's own bridge
///   ([MainBridge.preferencesOf], Ruling 2D-49: its preferences by their own
///   keys, without its storage keys or the runtime's providers cache, after
///   every write its slots queued). Calls that need it at once share one
///   open. A snapshot that cannot be read fails the open as [ExtensionFailed],
///   naming the error's type only, and the next call tries again. The pool
///   reopens the slot itself after an unload or a worker's death, so it serves
///   until it is closed.
/// - **[refresh]** closes it through [JsPool.closeSlot], so its running calls
///   end [ExtensionCancelled], and the next call opens a fresh one with a
///   fresh snapshot (Ruling 2D-26). A call still waiting for an open that the
///   refresh overtook ends cancelled too: its slot holds the old snapshot.
/// - **[close]** does the same for good: later calls end cancelled.
/// - **The settings change hands** (plan 6C, 6C-13) when code from another
///   address takes the package's place (`MainBridge.handsOf`). A slot opened
///   before has the snapshot of the old ones: the next call closes it, as a
///   refresh does, and opens a fresh one.
/// - **The drain** (plan 2H-5, Ruling 2H-17). Every call the runtime sends to
///   the slot runs through [use], which counts it in flight from its start to
///   its end: a provider's call, and so the providers-list ask, from before
///   its script is read until it answers or fails. [closeWhenIdle] closes the
///   slot once none is in flight, at once when none is, and takes no new call
///   meanwhile: an update lets the calls of the code it replaces answer on
///   that code.
/// - **A load that failed** (Ruling 2D-46). When a namespace's load fails with
///   [ExtensionFailed], the plugin's own syntax error or top-level throw, the
///   slot remembers it, by namespace and wrapped text
///   ([rememberLoadFailure]). Later calls of that namespace fail at once with
///   the same failure ([loadFailureOf]): they open nothing and compile
///   nothing, as v2's provider kept its `_error`. [refresh] and [close]
///   forget it. No other failure is remembered.
/// - **What is told of the loads** (plan 6C-2). Whoever made the slot hears how
///   its loads go, for the package's `load` row: once that one failed, however
///   many of its namespaces do, for they are one script, and once that all of
///   them work. While the last load of one failed, in whatever way, nothing is
///   told to work: each namespace runs a copy of the script, so the last one
///   may be the one that finds no memory. A [refresh] and [forgetLoadFailures]
///   begin anew. A failure for memory is the pool's to keep, which has its row
///   already, and one of a worker that ended is nobody's. A call that ran out
///   of memory has such a row too: that all works again is told once a later
///   one answers.
final class SkyStreamSlot {
  /// [opening] runs before each open reads the snapshot, for what the pool
  /// should know of the package first. [loadTold] hears of the loads: a failure,
  /// or null once they work.
  SkyStreamSlot({
    required this._pool,
    required this.owner,
    void Function()? opening,
    this._loadTold,
  }) : _beforeOpen = opening;

  final JsPool _pool;
  final void Function()? _beforeOpen;
  final void Function(ExtensionFailure? failure)? _loadTold;

  /// The package whose slot this is.
  final ExtensionId owner;

  JsSlotRef? _slot;
  Future<JsSlotRef>? _opening;

  /// What [hands] was as [_slot] opened.
  int _openedAt = 0;

  /// Counts refreshes: an open that a refresh overtook is stale.
  int _generation = 0;
  bool _closed = false;

  /// The calls [use] runs now.
  int _calls = 0;

  /// Completed when the last call in flight ends, while [closeWhenIdle] waits
  /// for that.
  Completer<void>? _idle;

  /// [closeWhenIdle]'s close, from its first call on.
  Future<void>? _closingWhenIdle;

  /// Each namespace whose load failed with [ExtensionFailed] in the open slot,
  /// with the wrapped text that failed (Ruling 2D-46).
  final _loadFailures = <String, ({String source, ExtensionFailed failure})>{};

  /// The namespaces whose last load in the open slot failed, in whatever way
  /// but with the slot or its worker. While one is left, nothing works.
  final _unloaded = <String>{};

  /// What was told last of the loads in the open slot: whether one failed.
  /// Null before anything was.
  bool? _toldFailed;

  /// Whether a call or a load in the open slot failed for memory, and none has
  /// answered since.
  bool _ranOut = false;

  /// The [ExtensionFailed] that [namespace]'s load of [source] ended with in
  /// this slot, or null when it has not failed so.
  ExtensionFailed? loadFailureOf(String namespace, String source) {
    final known = _loadFailures[namespace];
    return known != null && known.source == source ? known.failure : null;
  }

  /// Notes that [namespace]'s load of [source] in [slot] failed with
  /// [failure]. Only an [ExtensionFailed] is kept, for the calls after it, and
  /// only while [slot] is the open one: a load of a slot refreshed since,
  /// answering late, is not. The first failure is told, and so is a load that
  /// took too long; one for memory isn't, whose row the pool writes.
  void rememberLoadFailure(
    JsSlotRef slot,
    String namespace,
    String source,
    Object failure,
  ) {
    if (!identical(_slot, slot)) return;
    switch (failure) {
      case ExtensionFailed():
        _loadFailures[namespace] = (source: source, failure: failure);
        _unloaded.add(namespace);
        _tellFailed(failure);
      case ExtensionTimedOut():
        _unloaded.add(namespace);
        _tellFailed(failure);
      case ExtensionOutOfMemory() || ExtensionTooLarge():
        _unloaded.add(namespace);
        // The call it was for may have been cancelled, and then says nothing.
        _ranOut = true;
      default:
    }
  }

  void _tellFailed(ExtensionFailure failure) {
    if (_toldFailed ?? false) return;
    _toldFailed = true;
    _loadTold?.call(failure);
  }

  /// Notes that [namespace] is loaded in [slot], which is told unless the last
  /// load of another one failed there, or it was told before.
  void noteLoaded(JsSlotRef slot, String namespace) {
    if (!identical(_slot, slot)) return;
    _unloaded.remove(namespace);
    if (_unloaded.isNotEmpty || !(_toldFailed ?? true)) return;
    _toldFailed = false;
    _ranOut = false;
    _loadTold?.call(null);
  }

  /// Whether a load that failed was told since the last [refresh] or
  /// [forgetLoadFailures].
  bool get toldLoadFailed => _toldFailed ?? false;

  /// Whether anything was told of a load since then.
  bool get toldOfLoad => _toldFailed != null;

  /// How often the package's settings have changed hands: what was read at
  /// another number, of them or of the package's folder, may be another
  /// address's (`MainBridge.handsOf`).
  int get hands => _pool.bridge.handsOf(owner);

  /// The package's slot, opened first when it is not open, or was opened with
  /// settings that are another address's now.
  Future<JsSlotRef> open() {
    if (_closed) return Future.error(ExtensionCancelled(owner));
    final slot = _slot;
    if (slot != null && !slot.isClosed) {
      if (_openedAt == hands) return Future.value(slot);
      unawaited(refresh());
    }
    _slot = null;
    return _opening ??= _openFresh();
  }

  Future<JsSlotRef> _openFresh() async {
    final generation = _generation;
    final hands = this.hands;
    try {
      final Map<String, String> preferences;
      _beforeOpen?.call();
      try {
        preferences = await _pool.bridge.preferencesOf(owner);
      } on Object catch (error) {
        // The store's own error can quote what it holds: its type only. It is
        // the open's failure, no load's, so it is not remembered.
        throw ExtensionFailed(
          owner,
          'its preferences could not be read (${error.runtimeType})',
          isOurs: true,
        );
      }
      if (generation != _generation) throw ExtensionCancelled(owner);
      final slot = await _pool.openSlot(
        owner,
        JsSlotKind.skyStream,
        preferences: preferences,
      );
      if (generation != _generation || hands != this.hands) {
        // A refresh or the close came while it opened, or its settings changed
        // hands: it holds an old snapshot, and nobody keeps it.
        unawaited(_pool.closeSlot(slot));
        throw ExtensionCancelled(owner);
      }
      _openedAt = hands;
      _slot = slot;
      return slot;
    } finally {
      if (generation == _generation) _opening = null;
    }
  }

  /// The bytes the package's runtime holds now, through [JsPool.usedBytesOf]
  /// (Ruling 2D-50), or null when no slot is open. It opens nothing.
  Future<int?> usedBytes() {
    final slot = _slot;
    return slot == null ? Future.value() : _pool.usedBytesOf(slot);
  }

  /// Closes the open slot, so the next call opens a fresh one with a fresh
  /// snapshot (Ruling 2D-26), and forgets the loads that failed in it
  /// (Ruling 2D-46).
  Future<void> refresh() {
    _generation++;
    _opening = null;
    forgetLoadFailures();
    final slot = _slot;
    _slot = null;
    return slot == null ? Future.value() : _pool.closeSlot(slot);
  }

  /// Forgets the loads that failed (Ruling 2D-46), and leaves the slot and its
  /// calls as they are: the next call of such a namespace loads it again, and
  /// what comes of it is told.
  void forgetLoadFailures() {
    _loadFailures.clear();
    _unloaded.clear();
    _toldFailed = null;
    _ranOut = false;
  }

  /// How many calls run through [use] now.
  int get callsInFlight => _calls;

  /// Runs [call], one call of the slot's, counted in flight from now until it
  /// ends, as it answers or fails: what [closeWhenIdle] waits for. A slot
  /// that is closed, or closes once idle, runs no new call: it fails
  /// [ExtensionCancelled] at once, and [call] never runs.
  Future<T> use<T>(Future<T> Function() call) async {
    if (_closed || _closingWhenIdle != null) throw ExtensionCancelled(owner);
    _calls++;
    final generation = _generation;
    try {
      final answer = await call();
      if (generation == _generation) _answered();
      return answer;
    } on ExtensionFailure catch (failure) {
      if (generation == _generation &&
          (failure is ExtensionOutOfMemory || failure is ExtensionTooLarge)) {
        _ranOut = true;
      }
      rethrow;
    } finally {
      if (--_calls == 0) {
        final idle = _idle;
        _idle = null;
        idle?.complete();
      }
    }
  }

  /// A call answered: the row that one before it left for memory can go, unless
  /// a namespace still doesn't load.
  void _answered() {
    if (!_ranOut || _unloaded.isNotEmpty) return;
    _ranOut = false;
    _loadTold?.call(null);
  }

  /// Closes the slot as [close] does once no call is in flight ([use]), at
  /// once when none is, and completes when it has closed. From now on it
  /// takes no new call, and the calls in flight go on, so each answers as it
  /// would have (Ruling 2H-17). A [close] meanwhile ends them, and this
  /// completes then. A second call gives the same future.
  Future<void> closeWhenIdle() => _closingWhenIdle ??= _closeOnceIdle();

  Future<void> _closeOnceIdle() async {
    if (_calls > 0) await (_idle = Completer<void>()).future;
    await close();
  }

  /// Closes the slot for good: later calls end [ExtensionCancelled]. It
  /// forgets the loads that failed, as [refresh] does.
  Future<void> close() {
    _closed = true;
    return refresh();
  }
}
