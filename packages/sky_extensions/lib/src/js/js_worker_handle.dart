/// One worker isolate of the JS pool, and its supervision (plan 2D-8).
///
/// The pool keeps a [JsWorkerHandle] for each worker it runs. A handle:
/// - **starts its worker** through a [JsWorkerSpawner], with `onExit` and
///   `onError` ports, `errorsAreFatal: true` and the name `js-worker-<n>`
///   (Ruling 2D-9). The wait for [WorkerReady], 10 s, starts before the spawn,
///   so a spawn that never returns fails too (Ruling 2D-31).
/// - **carries the pool's requests.** [open], [eval], [call] and [readUsage]
///   give the worker's answer, or fail with [JsWorkerGone] when it will never
///   come.
/// - **hands on** the worker's [BridgeCall]s and [WorkerLog]s.
/// - **sees the worker end.** An exit or an uncaught error fails every waiting
///   request at once.
/// - **watches for a wedge** (Rulings 2D-29, 2D-30 and 2D-32), below.
///
/// **The wedge.** QuickJS stops a script at its deadline, but not Dart code
/// that a channel runs for it. A worker held by such code answers nothing
/// more: it is wedged. The worker publishes the entry it is inside, its slot
/// and that entry's own deadline, in two native words (`JsEntryWords`), which
/// the handle reads here. Each request with a deadline gets a look at its
/// deadline plus the grace, and while it waits unanswered, the look sees:
/// - **an entry past its own deadline plus the grace:** the worker is stuck
///   in it. It is abandoned, and that slot's package is charged;
/// - **an entry within its time:** the worker is busy, not stuck. The look
///   comes back when that entry is due;
/// - **no entry:** the worker is stuck outside every runtime, in the Dart of a
///   message or a timer, once every request held by the first one's deadline
///   is overdue too. It is abandoned, and nobody is charged.
///
/// **A held run clock** (Rulings 2E-3, 2E-17 and 2E-21). The handle writes
/// each slot's run clock words for the pool ([holdRunClock], `RunClockWords`),
/// and reads a call's deadline from them as the worker does: moved later by
/// the time held while the call is open, never past the call's hard deadline.
/// The move counts only where the call waits:
/// - an entry is interrupted at its own published deadline, so one stuck past
///   it is a wedge whatever any call's clock: the look checks the running
///   entry first;
/// - a look that finds the worker inside no entry comes back when its call's
///   moved deadline is due, so a held call alone is never looked at as
///   wedged before its hard deadline. It then waits for the other requests'
///   deadlines unmoved by any hold, since a held call keeps the worker in no
///   Dart.
///
/// Every abandon rests on two looks at least 1 ms apart, each reading the
/// words afresh (Ruling 2E-20): a release seen in the wrong order for a moment
/// fools one look at most.
///
/// A look decides only when it runs on time, and only on a second sight of
/// the same thing, a confirmation (2 s) later: an answer already sent can
/// still wait in the pool's queue behind the timers, and a worker frozen with
/// the app needs time to answer once it thaws. A look held up more than 1 s,
/// by a freeze or a stalled pool isolate, decides nothing: it comes back after
/// the confirmation, and starts again.
///
/// A wedged worker is **abandoned**, never killed with `Isolate.immediate`.
/// That kill ends the whole process while plugin JS is inside a channel, and
/// every channel, the `cb` path included, is a synchronous FFI callback inside
/// `JS_Eval`. The handle sets each slot's kill flag, sends a `beforeNextEvent`
/// kill that lands once the handler returns, fails every waiting request, and
/// stops listening, except for the isolate's exit.
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart'
    show QuickJsRuntime2;
import 'package:sky_core/sky_core.dart' show ExtensionId;

import 'entry_words.dart';
import 'protocol.dart';
import 'run_clock.dart';
import 'worker/js_worker_main.dart';

/// Starts a worker isolate that runs [jsWorkerMain] with [events], reports
/// to [onExit] and [onError], and is named [debugName]. [spawnJsWorker] is
/// the pool's own; tests stand in for it.
typedef JsWorkerSpawner = Future<Isolate> Function(
  SendPort events, {
  required SendPort onExit,
  required SendPort onError,
  required String debugName,
});

/// The pool's [JsWorkerSpawner]: [jsWorkerMain] in an isolate of its own,
/// whose uncaught errors end it (Ruling 2D-9).
Future<Isolate> spawnJsWorker(
  SendPort events, {
  required SendPort onExit,
  required SendPort onError,
  required String debugName,
}) => Isolate.spawn(
  jsWorkerMain,
  events,
  onExit: onExit,
  onError: onError,
  errorsAreFatal: true,
  debugName: debugName,
);

/// Why a worker will never answer a request.
enum JsWorkerEnd {
  /// It exited: it crashed, or something killed it.
  exited,

  /// It was abandoned as wedged (Ruling 2D-29).
  wedged,

  /// It never started: its spawn threw, it ended before it was ready, or it
  /// was not ready in time.
  spawnFailed,

  /// The pool stopped it, or closed the slot the request was for.
  stopped,
}

/// A request its worker will never answer, and why.
final class JsWorkerGone implements Exception {
  const JsWorkerGone(this.end, {this.error, this.stack});

  final JsWorkerEnd end;

  /// What a worker that never started threw or reported, for the report.
  final Object? error;
  final StackTrace? stack;

  @override
  String toString() => 'JsWorkerGone(${end.name})';
}

/// What the pool hears from its workers.
abstract interface class JsWorkerListener {
  /// [worker]'s slot made a bridge call, for the main isolate to answer.
  void bridgeCall(JsWorkerHandle worker, BridgeCall call);

  /// [worker] sent a line for the log.
  void workerLog(JsWorkerHandle worker, WorkerLog line);

  /// [worker] ended on its own, as [end] says: it exited, with [error] when it
  /// reported one (as the VM sends it, `[error, stack]`), or it was abandoned
  /// as wedged inside an entry of [culprit]'s, or, with no culprit, outside
  /// every entry.
  void workerEnded(
    JsWorkerHandle worker,
    JsWorkerEnd end, {
    Object? error,
    ExtensionId? culprit,
  });

  /// [worker], abandoned as wedged, has exited at last.
  void abandonedExited(JsWorkerHandle worker);
}

/// One worker isolate, as the pool supervises it.
final class JsWorkerHandle {
  JsWorkerHandle._(
    this.index,
    this._grace,
    this._confirmation,
    this._readyTimeout,
    this._listener,
  );

  /// Starts worker [index] with [spawn], and completes once it is ready. A
  /// worker whose spawn throws, that ends first, or that is not ready within
  /// [readyTimeout] of the spawn's start fails with [JsWorkerEnd.spawnFailed],
  /// carrying what went wrong. A request with no answer [grace] past its
  /// deadline gets a look for a wedge; a look held up by a freeze comes back
  /// after [confirmation].
  static Future<JsWorkerHandle> start(
    int index, {
    required JsWorkerSpawner spawn,
    required Duration grace,
    required Duration confirmation,
    required Duration readyTimeout,
    required JsWorkerListener listener,
  }) async {
    final worker = JsWorkerHandle._(
      index,
      grace,
      confirmation,
      readyTimeout,
      listener,
    );
    await worker._start(spawn);
    return worker;
  }

  /// The worker's place in the pool, which its name carries.
  final int index;

  /// `js-worker-<index>`: the isolate's debug name, and the name its errors
  /// are reported under.
  String get name => nameOf(index);

  /// The name of the worker at [index].
  static String nameOf(int index) => 'js-worker-$index';

  final Duration _grace;
  final Duration _confirmation;
  final Duration _readyTimeout;
  final JsWorkerListener _listener;
  final _events = ReceivePort('js worker events');
  final _errors = ReceivePort('js worker errors');
  final _exits = ReceivePort('js worker exits');
  Isolate? _isolate;
  SendPort? _port;
  final _ready = Completer<void>();
  _State _state = _State.starting;
  JsWorkerEnd _endedAs = JsWorkerEnd.stopped;
  Completer<void>? _stopped;

  /// Where the worker publishes the entry it is inside (Ruling 2D-32).
  JsEntryWords? _words;

  final _opens = <int, _Entry>{};
  final _evals = <int, _Entry>{};
  final _calls = <int, _Entry>{};
  final _reads = <int, _Entry>{};

  /// Every table of requests that wait for their answers.
  late final _waiting = [_opens, _evals, _calls, _reads];

  /// The kill-flag address of each slot open in the worker.
  final _killFlags = <int, int>{};

  /// The run clock words of each slot open here (Ruling 2E-17), from its
  /// `SlotOpened`. The handle alone writes them, for the pool.
  final _clocks = <int, RunClockWords>{};

  /// The package of each slot opened here. A closed slot's stays until the
  /// worker is seen to have handled its `CloseSlot`, by an answer to a
  /// request sent after it: until then the worker can be stuck inside it.
  final _owners = <int, ExtensionId>{};

  /// Each closed slot whose owner is kept, with the sequence of its
  /// `CloseSlot`.
  final _closing = <int, int>{};

  /// The sequence of the last request sent. The worker reads its port in
  /// order.
  int _sent = 0;

  /// The kill-flag address of slot [slotId], while it is open here.
  int? killFlagOf(int slotId) => _killFlags[slotId];

  /// The package of slot [slotId]: while it is open here, and after it is
  /// closed until the worker is seen to have handled its `CloseSlot`, so the
  /// lines it sent before then are still named.
  ExtensionId? ownerOf(int slotId) => _owners[slotId];

  /// How many slots' owners the handle keeps: those open, and those closed
  /// whose `CloseSlot` the worker has not yet been seen to handle.
  int get ownersKept => _owners.length;

  /// How many slots' run clock words the handle keeps: one per open slot.
  int get clocksKept => _clocks.length;

  /// Whether the worker is up and serving.
  bool get isReady => _state == _State.ready;

  Future<void> _start(JsWorkerSpawner spawn) async {
    // A death before anyone awaits the start must not be reported unhandled.
    _ready.future.ignore();
    _events.listen(_onEvent);
    _errors.listen(_onError);
    _exits.listen(_onExit);
    // The wait starts before the spawn: a VM that never starts the isolate
    // never returns from the spawn either.
    final timeout = Timer(
      _readyTimeout,
      () => _failStart(
        StateError(
          '$name sent no WorkerReady within '
          '${_readyTimeout.inMilliseconds} ms',
        ),
      ),
    );
    // Future.sync: a spawner that throws at once fails the start as one that
    // fails later does.
    unawaited(
      Future<Isolate>.sync(
        () => spawn(
          _events.sendPort,
          onExit: _exits.sendPort,
          onError: _errors.sendPort,
          debugName: name,
        ),
      ).then((isolate) {
        _isolate = isolate;
        // One that comes up after its start failed is ended now: never
        // Isolate.immediate (Ruling 2D-29).
        if (_state == _State.gone) {
          isolate.kill(priority: Isolate.beforeNextEvent);
        }
      }, onError: (Object error, StackTrace stack) => _failStart(error, stack)),
    );
    try {
      await _ready.future;
    } on JsWorkerGone {
      _isolate?.kill(priority: Isolate.beforeNextEvent);
      _end(JsWorkerEnd.spawnFailed);
      rethrow;
    } finally {
      timeout.cancel();
    }
  }

  void _failStart(Object error, [StackTrace? stack]) {
    if (_ready.isCompleted) return;
    _ready.completeError(
      JsWorkerGone(JsWorkerEnd.spawnFailed, error: error, stack: stack),
    );
  }

  /// Opens a slot: [SlotOpened] or [SlotOpenFailed]. The slot's set-up is
  /// watched as a load is: its scripts run under the load deadline.
  Future<JsEvent> open(OpenSlot request, {required ExtensionId owner}) {
    _owners[request.slotId] = owner;
    return _send(
      _opens,
      request.slotId,
      request,
      owner,
      request.slotId,
      jsDeadlineIn(kLoadDeadline),
    );
  }

  /// Evaluates a source, and gives its [EvalDone].
  Future<EvalDone> eval(
    EvalSource request, {
    required ExtensionId owner,
  }) async => await _send(
    _evals,
    request.requestId,
    request,
    owner,
    request.slotId,
    request.deadlineNs,
  ) as EvalDone;

  /// Calls an export, and gives its [CallDone]. A call the pool stops waiting
  /// for on its timeout stays watched until its answer comes, which is then
  /// dropped, or until a look finds the worker wedged (Ruling 2D-30). Its
  /// looks follow its deadline as its slot's run clock moves it, up to its
  /// hard deadline (Ruling 2E-17).
  Future<CallDone> call(
    InvokeExport request, {
    required ExtensionId owner,
  }) async => await _send(
    _calls,
    request.callId,
    request,
    owner,
    request.slotId,
    request.deadlineNs,
    hardDeadlineNs: request.hardDeadlineNs,
    heldAtStartNs: request.heldAtStartNs,
    clock: _clocks[request.slotId],
  ) as CallDone;

  /// Reads a slot's used bytes, and gives its [UsageRead] (Ruling 2D-50). The
  /// worker answers between entries, so a call that runs holds the answer
  /// back. It is watched as a load is: a worker that never answers is found
  /// wedged and abandoned, and the read fails.
  Future<UsageRead> readUsage(
    ReadUsage request, {
    required ExtensionId owner,
  }) async => await _send(
    _reads,
    request.requestId,
    request,
    owner,
    request.slotId,
    jsDeadlineIn(kLoadDeadline),
  ) as UsageRead;

  /// Drops call [callId], for the caller's own cancel: the worker drops its
  /// answer, and the pool stops watching it. Work it started that runs on is
  /// still published, and a look for any other request sees it.
  void cancelCall(int callId) {
    final entry = _calls.remove(callId);
    if (entry == null) return;
    entry.watch?.cancel();
    if (_state == _State.ready) _port!.send(CancelCall(callId));
  }

  /// Takes a hold of slot [slotId]'s run clock when [held], or lets one go
  /// (Rulings 2E-3 and 2E-17): it writes the slot's words, which the worker
  /// reads at its next deadline check, whatever entry it is running. Holds
  /// nest; the handle keeps the count. A slot not open here, or a worker not
  /// serving, is ignored.
  void holdRunClock(int slotId, {required bool held}) {
    if (_state != _State.ready) return;
    _clocks[slotId]?.hold(held: held, nowNs: jsMonotonicNow());
  }

  /// The run clock words of slot [slotId], while it is open here.
  RunClockWords? runClockOf(int slotId) => _clocks[slotId];

  /// Closes slot [slotId]: its waiting requests fail with
  /// [JsWorkerEnd.stopped] at once, and the worker frees its runtime.
  ///
  /// Its kill flag is set first. A closed runtime is never used again
  /// (Ruling 2D-6b), and a worker stuck while its `CloseSlot` waits then
  /// frees it with the other killed slots, before an abandon's or a
  /// shutdown's kill lands (Ruling 2D-29): that kill sets only the flags of
  /// the slots still open.
  void closeSlot(int slotId) {
    _clocks.remove(slotId);
    final flag = _killFlags.remove(slotId);
    if (flag != null) QuickJsRuntime2.killAt(flag);
    for (final entries in _waiting) {
      final ids = [
        for (final MapEntry(:key, :value) in entries.entries)
          if (value.slotId == slotId) key,
      ];
      for (final id in ids) {
        final entry = entries.remove(id)!;
        entry.watch?.cancel();
        entry.answer.completeError(const JsWorkerGone(JsWorkerEnd.stopped));
      }
    }
    if (_state != _State.ready) {
      _owners.remove(slotId);
      return;
    }
    _closing[slotId] = ++_sent;
    _port!.send(CloseSlot(slotId));
  }

  /// Sends [request], which needs no answer: a [BridgeReply], or a
  /// [RaiseLimit]. Dropped once the worker is not serving.
  void send(JsRequest request) {
    if (_state == _State.ready) _port!.send(request);
  }

  /// Stops the worker: its waiting requests fail with [JsWorkerEnd.stopped]
  /// at once, and it is sent [Shutdown]. One that has not exited within
  /// [timeout] has every slot's kill flag set and a kill that lands once it
  /// is back in its event loop (Ruling 2D-29). Its exit is not reported.
  Future<void> shutDown({Duration timeout = const Duration(seconds: 5)}) async {
    switch (_state) {
      case _State.gone || _State.abandoned:
        return;
      case _State.stopping:
        return _stopped!.future;
      case _State.starting || _State.ready:
        break;
    }
    final stopped = _stopped = Completer<void>();
    _state = _State.stopping;
    _failAll(JsWorkerEnd.stopped);
    _port?.send(const Shutdown());
    try {
      await stopped.future.timeout(timeout);
    } on TimeoutException {
      _killAll();
      _end(JsWorkerEnd.stopped);
      // A second shutDown waits on this too.
      if (!stopped.isCompleted) stopped.complete();
    }
  }

  void _onEvent(Object? message) {
    if (_state == _State.gone || _state == _State.abandoned) return;
    switch (message) {
      case WorkerReady(:final port):
        _port = port;
        if (_state != _State.starting) return;
        _words = JsEntryWords.at(
          slotAddress: message.entrySlotAddress,
          deadlineAddress: message.entryDeadlineAddress,
          baseNs: message.entryBaseNs,
        );
        _state = _State.ready;
        if (!_ready.isCompleted) _ready.complete();
      case SlotOpened(
        :final slotId,
        :final killFlagAddress,
        :final runClockAddress,
      ):
        _killFlags[slotId] = killFlagAddress;
        final words = _words;
        if (runClockAddress != 0 && words != null) {
          // Holds count from the worker's base, as the worker reads them.
          _clocks[slotId] = RunClockWords.at(
            runClockAddress,
            baseNs: words.baseNs,
          );
        }
        _settle(_opens.remove(slotId), message);
      case SlotOpenFailed(:final slotId):
        _owners.remove(slotId);
        _clocks.remove(slotId);
        _settle(_opens.remove(slotId), message);
      case EvalDone(:final requestId):
        _settle(_evals.remove(requestId), message);
      case CallDone(:final callId):
        // A call the pool gave up on at its timeout is answered here too, and
        // its answer goes nowhere.
        _settle(_calls.remove(callId), message);
      case UsageRead(:final requestId):
        _settle(_reads.remove(requestId), message);
      case BridgeCall():
        _listener.bridgeCall(this, message);
      case WorkerLog():
        _listener.workerLog(this, message);
      default:
        // A worker sends nothing else.
        break;
    }
  }

  void _onError(Object? message) {
    if (_state == _State.gone || _state == _State.abandoned) return;
    _died(message);
  }

  void _onExit(Object? _) {
    switch (_state) {
      case _State.abandoned:
        _state = _State.gone;
        _exits.close();
        _listener.abandonedExited(this);
      case _State.gone:
        break;
      case _State.starting || _State.ready || _State.stopping:
        _died(null);
    }
  }

  /// The worker ended: with [error], the VM's `[error, stack]`, when it
  /// reported one before its exit.
  void _died(Object? error) {
    final was = _state;
    _end(JsWorkerEnd.exited);
    switch (was) {
      case _State.starting:
        _failStart(error ?? StateError('$name exited before it was ready'));
      case _State.stopping:
        final stopped = _stopped;
        if (stopped != null && !stopped.isCompleted) stopped.complete();
      case _State.ready:
        _listener.workerEnded(this, JsWorkerEnd.exited, error: error);
      case _State.gone || _State.abandoned:
        break;
    }
  }

  Future<JsEvent> _send(
    Map<int, _Entry> entries,
    int id,
    JsRequest request,
    ExtensionId owner,
    int slotId,
    int deadlineNs, {
    int? hardDeadlineNs,
    int heldAtStartNs = 0,
    RunClockWords? clock,
  }) {
    if (_state != _State.ready) return Future.error(JsWorkerGone(_endedAs));
    final now = jsMonotonicNow();
    final entry = _Entry(
      owner,
      slotId,
      deadlineNs,
      now,
      ++_sent,
      hardDeadlineNs: hardDeadlineNs ?? deadlineNs,
      heldAtStartNs: heldAtStartNs,
      clock: clock,
    );
    entries[id] = entry;
    _lookAt(entry, entry.deadlineAt(now) + _graceNs);
    _port!.send(request);
    return entry.answer.future;
  }

  void _settle(_Entry? entry, JsEvent event) {
    if (entry == null) return;
    entry.watch?.cancel();
    if (!entry.answer.isCompleted) entry.answer.complete(event);
    _forgetClosedBefore(entry.seq);
  }

  /// The worker has answered request [seq], so it has handled every
  /// `CloseSlot` sent before it: those slots' owners go.
  void _forgetClosedBefore(int seq) {
    final handled = [
      for (final MapEntry(key: slotId, value: closeSeq) in _closing.entries)
        if (closeSeq < seq) slotId,
    ];
    for (final slotId in handled) {
      _closing.remove(slotId);
      _owners.remove(slotId);
    }
  }

  /// Gives [entry] a look at [dueNs], carrying [seen], what the look before
  /// it saw.
  void _lookAt(_Entry entry, int dueNs, {_Sight? seen}) {
    entry.watch = Timer(_until(dueNs), () => _look(entry, dueNs, seen));
  }

  /// [entry] is unanswered at its look, which was due at [dueNs]: is the
  /// worker wedged (Ruling 2D-32)? It is abandoned only on a second, on-time
  /// sight of the same thing as [seen].
  void _look(_Entry entry, int dueNs, _Sight? seen) {
    entry.watch = null;
    if (_state != _State.ready || entry.answer.isCompleted) return;
    final now = jsMonotonicNow();
    if (now - dueNs > _lateNs) {
      // A freeze or a stalled pool isolate held the look up, and the worker
      // has had no time to answer since: decide after a confirmation.
      _lookAt(entry, now + _confirmationNs);
      return;
    }
    // The running entry first, whatever this call's clock: an entry stops at
    // its own published deadline, so one stuck past it is a wedge, a held
    // call or not (Ruling 2E-21).
    final words = _words;
    final running = words?.read();
    if (identical(running, JsEntryWords.changing)) {
      // Moving from one entry to the next: busy, not stuck.
      _lookAt(entry, now + _secondLookNs);
      return;
    }
    if (running != null) {
      final overdueAt = running.deadlineNs + _graceNs;
      if (now < overdueAt) {
        // Inside an entry within its own time: look again when it is due.
        _lookAt(entry, overdueAt);
        return;
      }
      final sight = (running.slotId, running.deadlineNs);
      if (seen == sight) {
        _abandon(_owners[running.slotId]);
      } else {
        _lookAt(entry, now + _confirmationNs, seen: sight);
      }
      return;
    }
    // Inside no entry. A call whose slot's run clock was held since this look
    // was armed waits for the release, not for a stuck worker: its deadline
    // has moved, and the look moves with it, never past its hard deadline
    // (Ruling 2E-17).
    final deadline = entry.deadlineAt(now);
    if (now < deadline + _graceNs) {
      _lookAt(entry, deadline + _graceNs);
      return;
    }
    // The requests held by this one's deadline may have kept the worker in
    // the Dart of their messages until their own deadlines, unmoved by any
    // hold: a held call keeps the worker in no Dart (Ruling 2E-21).
    final allDue = _latestDeadlineSentBy(deadline) + _graceNs;
    if (now < allDue) {
      _lookAt(entry, allDue);
      return;
    }
    if (seen == _outside) {
      _abandon(null);
    } else {
      // An answer already sent may wait in the pool's queue behind the
      // timers, and a worker frozen with the app needs time once it thaws.
      _lookAt(entry, now + _confirmationNs, seen: _outside);
    }
  }

  /// The latest deadline among the requests that wait for their answers and
  /// were sent by [instant], each as it was sent, unmoved by any hold of its
  /// slot's run clock: a held call keeps the worker in no Dart
  /// (Ruling 2E-21). A read holds the worker for no time, so its own deadline
  /// extends nobody's (Ruling 2D-50).
  int _latestDeadlineSentBy(int instant) {
    var latest = instant;
    for (final entries in [_opens, _evals, _calls]) {
      for (final entry in entries.values) {
        if (entry.sentNs <= instant && entry.deadlineNs > latest) {
          latest = entry.deadlineNs;
        }
      }
    }
    return latest;
  }

  /// Abandons the wedged worker (Ruling 2D-29). [culprit] is the package of
  /// the entry it was stuck in, or null when it was stuck outside every
  /// entry.
  void _abandon(ExtensionId? culprit) {
    _state = _State.abandoned;
    _endedAs = JsWorkerEnd.wedged;
    _killAll();
    _failAll(JsWorkerEnd.wedged);
    _events.close();
    _errors.close();
    _listener.workerEnded(this, JsWorkerEnd.wedged, culprit: culprit);
  }

  /// Sets every slot's kill flag, so its JS stops at the next check, and
  /// sends a kill that lands once the worker is back in its event loop. Never
  /// `Isolate.immediate`, which ends the whole process while plugin JS is
  /// inside a channel (Ruling 2D-29).
  void _killAll() {
    for (final address in _killFlags.values) {
      QuickJsRuntime2.killAt(address);
    }
    _isolate?.kill(priority: Isolate.beforeNextEvent);
  }

  void _end(JsWorkerEnd end) {
    _state = _State.gone;
    _endedAs = end;
    _failAll(end);
    _killFlags.clear();
    _clocks.clear();
    _events.close();
    _errors.close();
    _exits.close();
  }

  void _failAll(JsWorkerEnd end) {
    for (final entries in _waiting) {
      for (final entry in entries.values) {
        entry.watch?.cancel();
        if (!entry.answer.isCompleted) {
          entry.answer.completeError(JsWorkerGone(end));
        }
      }
      entries.clear();
    }
  }

  int get _graceNs => _grace.inMicroseconds * _nsPerMicrosecond;

  /// The confirmation, and never less than 1 ms, so the two reads of a run
  /// clock that an abandon rests on are at least that far apart
  /// (Ruling 2E-20).
  int get _confirmationNs => math.max(
    _confirmation.inMicroseconds * _nsPerMicrosecond,
    _leastConfirmationNs,
  );

  /// The time from now until [instant] on the deadline clock, at least none.
  static Duration _until(int instant) {
    final wait = instant - jsMonotonicNow();
    if (wait <= 0) return Duration.zero;
    return Duration(
      microseconds: (wait + _nsPerMicrosecond - 1) ~/ _nsPerMicrosecond,
    );
  }
}

/// What a look saw: the slot and deadline of the entry the worker was inside,
/// or [_outside].
typedef _Sight = (int, int);

/// The sight of a worker inside no entry. Slot ids start at 1.
const _Sight _outside = (0, 0);

/// How late a look may run and still decide: later, a freeze or a stall held
/// it up (Ruling 2D-32).
const _lateNs = 1000 * 1000 * 1000;

/// The wait before looking again at a worker caught between two entries.
const _secondLookNs = 50 * 1000 * 1000;

/// The least time between the two looks an abandon rests on (Ruling 2E-20).
const _leastConfirmationNs = 1000 * 1000;

const _nsPerMicrosecond = 1000;

enum _State {
  /// Spawned, or being spawned, and not ready yet.
  starting,

  /// Serving.
  ready,

  /// Told to shut down.
  stopping,

  /// Ended: exited, stopped, or never started.
  gone,

  /// Abandoned as wedged, and not exited yet.
  abandoned,
}

/// A request that waits for its answer.
final class _Entry {
  _Entry(
    this.owner,
    this.slotId,
    this.deadlineNs,
    this.sentNs,
    this.seq, {
    required this.hardDeadlineNs,
    required this.heldAtStartNs,
    this.clock,
  }) {
    // An answer nobody waits for any more must not be reported unhandled.
    answer.future.ignore();
  }

  final ExtensionId owner;
  final int slotId;

  /// Its deadline as it was sent, and the one nothing moves it past. Only a
  /// call's can differ: a load's and a read's never move.
  final int deadlineNs;
  final int hardDeadlineNs;

  /// For a call, how long its slot's run clock had been held when it
  /// started, and the clock's words; null for anything else.
  final int heldAtStartNs;
  final RunClockWords? clock;
  final int sentNs;

  /// Its place in the order the worker reads its requests.
  final int seq;
  final answer = Completer<JsEvent>();
  Timer? watch;

  /// Its deadline at [nowNs], as the worker reads it (Ruling 2E-17): a
  /// call's moves later by the time its slot's run clock was held since it
  /// started, never past its hard deadline.
  int deadlineAt(int nowNs) {
    final clock = this.clock;
    if (clock == null) return deadlineNs;
    final int moved =
        deadlineNs + math.max(0, clock.heldNs(nowNs) - heldAtStartNs);
    return math.min(moved, hardDeadlineNs);
  }
}
