/// The JS worker isolate (plan 2D).
///
/// The pool spawns it with `Isolate.spawn(jsWorkerMain, events.sendPort)`. It
/// hosts runtime slots, one QuickJS runtime each ([JsSlot]), and serves the
/// pool's [JsRequest]s in the order they arrive. The isolate runs one event at
/// a time, so each slot's entries run one at a time. Calls are not queued
/// behind one another, though: a call that waits for its answer holds up
/// nothing.
///
/// The job pump is one timer for the whole worker (facts §3.1):
/// - while any call waits, it ticks every 16 ms, and each slot with a waiting
///   call runs `executePendingJob` eight times;
/// - otherwise it ticks once a second, and every slot runs it once.
///
/// Each run is under the earliest deadline of its slot's calls (Ruling 2D-6),
/// or 2 s from its start when none is open (Ruling 2D-52), as is the work of
/// the slot's timers. The calls past their deadline are answered then.
/// Deadlines are instants on the pool's own clock (Ruling 2D-30), so time a
/// request spends waiting here counts against it. A call's deadline moves by
/// the time its slot's run clock is held while it is open, which the slot
/// reads from words the pool writes, never from a message, up to its hard
/// deadline (Rulings 2E-3 and 2E-17).
///
/// Every second fast tick, 32 ms, each slot with a waiting call also runs its
/// kind's tick (`JsSlot.tick`): a `nuvio` slot hands its scraper's timers the
/// run clock's time, unless the clock is held.
///
/// The worker publishes the entry it is running in two native words. The pool
/// reads them from its own isolate to tell whether the worker is wedged, and
/// in whose slot (Ruling 2D-32). Before it handles each message, the worker
/// answers the calls past their deadline, so a request read just after a
/// call's deadline never runs ahead of that call's answer.
///
/// A slot's script reaches the main isolate through the forwarded channels
/// (plan 2D-7): each call leaves as a [BridgeCall] with an id unique in the
/// worker, and its [BridgeReply] goes to the slot that made it. A reply for a
/// slot that has closed since is dropped.
///
/// **Killed slots close in the event that finds them** (Ruling 2D-29, as the
/// final review amended it). An abandoned worker has every slot's kill flag
/// set, and a kill that lands before its next event. So when an entry ends on
/// its kill flag, the worker closes every slot whose flag is set, in that same
/// event: the runtimes beside the one it was stuck in are freed before the
/// kill lands, and no queued request runs. It looks again at the end of each
/// message and each tick of the pump, for a worker held outside every entry.
library;

import 'dart:async';
import 'dart:isolate';

import '../entry_words.dart';
import '../protocol.dart';
import 'js_slot.dart';

/// The worker isolate's entry. It sends [WorkerReady] with the port it takes
/// requests on, then serves them until [Shutdown].
void jsWorkerMain(SendPort events) {
  final requests = ReceivePort('js worker');
  final entryWords = JsEntryWords.allocate();
  final worker = _Worker(events.send, requests.close, entryWords);
  events.send(
    WorkerReady(
      requests.sendPort,
      entrySlotAddress: entryWords.slotAddress,
      entryDeadlineAddress: entryWords.deadlineAddress,
      entryBaseNs: entryWords.baseNs,
    ),
  );
  requests.listen(worker.handle);
}

final class _Worker {
  _Worker(this._emit, this._closeRequests, this._entryWords);

  final void Function(JsEvent event) _emit;
  final void Function() _closeRequests;

  /// Where the slots publish the entry they run (Ruling 2D-32).
  final JsEntryWords _entryWords;
  final _slots = <int, JsSlot>{};
  Timer? _pump;
  bool _pumpFast = false;
  bool _shutDown = false;

  /// The fast pump's ticks: every second one runs the kinds' ticks, every
  /// 32 ms, as v2's Nuvio engine did (Ruling 2E-3).
  int _fastTicks = 0;

  /// The last bridge call's id. One count for every slot of the worker, so a
  /// reply's id names one call.
  int _lastBridgeId = 0;

  int _nextBridgeId() => ++_lastBridgeId;

  void handle(Object? message) {
    if (_shutDown) return;
    if (message is! JsRequest) {
      _emit(
        WorkerLog(
          'ignored a message that is not a request: ${message.runtimeType}',
          warning: true,
        ),
      );
      return;
    }
    // The calls past their deadline are answered first: the job pump would
    // answer them only at its next tick (Ruling 2D-32).
    for (final slot in [..._slots.values]) {
      slot.expireOverdue();
    }
    switch (message) {
      case OpenSlot():
        _open(message);
      case EvalSource(:final slotId):
        final slot = _slots[slotId];
        if (slot == null) {
          _emit(EvalDone(message.requestId, error: _notOpen(slotId)));
        } else {
          slot.eval(message);
        }
      case InvokeExport(:final slotId):
        final slot = _slots[slotId];
        if (slot == null) {
          _emit(CallDone(message.callId, error: _notOpen(slotId)));
        } else {
          slot.invoke(message);
        }
      case CancelCall(:final callId):
        for (final slot in _slots.values) {
          if (slot.cancel(callId)) break;
        }
      case RaiseLimit(:final slotId, :final memoryMb):
        _slots[slotId]?.raiseLimit(memoryMb);
      case CloseSlot(:final slotId):
        _slots.remove(slotId)?.close('slot $slotId was closed');
      case ReadUsage(:final requestId, :final slotId):
        // Between entries, as every request is read (Ruling 2D-50).
        _emit(UsageRead(requestId, _slots[slotId]?.readUsedBytes()));
      case BridgeReply():
        for (final slot in _slots.values) {
          if (slot.reply(message)) break;
        }
      case Shutdown():
        _shutDownAll();
        return;
    }
    _closeKilled();
    _syncPump();
  }

  void _open(OpenSlot request) {
    final id = request.slotId;
    final earlier = _slots.remove(id);
    if (earlier != null) {
      _emit(
        WorkerLog(
          'slot $id was opened again; its earlier runtime is closed',
          warning: true,
        ),
      );
      earlier.close('slot $id was opened again');
    }
    // The slot answers SlotOpened or SlotOpenFailed itself (Ruling 2D-20).
    final slot = JsSlot.open(
      request,
      emit: _emit,
      nextBridgeId: _nextBridgeId,
      entryWords: _entryWords,
      onKilled: _closeKilled,
    );
    if (slot != null) _slots[id] = slot;
  }

  /// Whether [_closeKilled] runs now: each slot it closes tells it again.
  bool _sweeping = false;

  /// Closes every slot whose kill flag is set, now, in this event
  /// (Ruling 2D-29). The slots stay in the table, closed, until their
  /// `CloseSlot`: one may be the slot whose entry called this.
  void _closeKilled() {
    if (_sweeping) return;
    _sweeping = true;
    try {
      for (final slot in [..._slots.values]) {
        slot.closeIfKilled();
      }
    } finally {
      _sweeping = false;
    }
  }

  /// Starts, switches or stops the pump to match the slots. It is fast while a
  /// call waits, slow while any slot is open, and off when none is.
  void _syncPump() {
    final open = _slots.values.where((slot) => !slot.isClosed);
    if (open.isEmpty) {
      _pump?.cancel();
      _pump = null;
      return;
    }
    final fast = open.any((slot) => slot.isWaiting);
    if (_pump != null && fast == _pumpFast) return;
    _pump?.cancel();
    _pumpFast = fast;
    _pump = Timer.periodic(
      fast ? const Duration(milliseconds: 16) : const Duration(seconds: 1),
      (_) => _tick(),
    );
  }

  void _tick() {
    final kindsTick = _pumpFast && (++_fastTicks).isEven;
    for (final slot in [..._slots.values]) {
      if (!_pumpFast) {
        slot.pump(1);
      } else if (slot.isWaiting) {
        slot.pump(8);
        if (kindsTick) slot.tick();
      }
    }
    _closeKilled();
    _syncPump();
  }

  void _shutDownAll() {
    _shutDown = true;
    _pump?.cancel();
    _pump = null;
    for (final slot in _slots.values) {
      slot.close('the worker shut down');
    }
    _slots.clear();
    _closeRequests();
  }

  static JsCallError _notOpen(int slotId) =>
      JsCallError(JsErrorKind.killed, 'slot $slotId is not open');
}
