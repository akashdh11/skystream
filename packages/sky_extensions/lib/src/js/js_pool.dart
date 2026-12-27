/// The JS pool (plan 2D-8): the worker isolates, where each plugin's runtime
/// lives, how its calls are scheduled, and how a worker is supervised.
///
/// **Workers and placement** (Ruling 2D-5). There are at most
/// `RuntimeLimits.jsConcurrency` workers, `js-worker-0` up, spawned on first
/// need. A new slot goes to the worker with the fewest slots, ties to the
/// lowest index, and stays pinned there. [JsPool.resize] moves no slot: a
/// worker above a lowered limit keeps its slots, gets no new ones, and stops
/// once it is empty.
///
/// **Kinds** (Rulings 2D-16 and 2E-2). A slot's [JsSlotKind] names its
/// scripts and channels in the worker, its bridge slot here
/// ([MainBridge.attach]), the snapshot a reopen gives it, and its install
/// script.
///
/// **Calls.** Each [JsPool.invoke] is one call on the scheduler's `js` lane,
/// keyed by its plugin and namespace, so the calls of a namespace run one at a
/// time with their priorities intact, and one that waits holds no lane slot
/// (Ruling 2D-34). Its deadline in the worker is an instant counted from its
/// start (Ruling 2D-30): the call's own budget, or the scheduler's timeout. Its
/// hard deadline is the scheduler's timeout, which no hold moves it past
/// (Ruling 2E-17), so the worker always answers by then:
/// - the caller's cancel sends `CancelCall` and ends the call at once;
/// - on the scheduler's timeout the pool frees the lane and the namespace,
///   sends nothing, and keeps watching for the worker's answer, which it then
///   drops. No answer by the hard deadline, plus the grace, proves a wedge.
///
/// **The run clock** (Rulings 2E-3 and 2E-17). A slot's bridge slot can hold
/// the slot's run clock, as around a bot check a person works through. The
/// pool writes the hold into the slot's run clock words, which the worker
/// reads at its next deadline check, whatever entry it runs. A call's deadline
/// moves later by the time held while it is open, in the worker and in the
/// wedge watch alike, and each attempt of the call carries the same deadlines
/// and the time held when the call started. The hard deadline does not move:
/// it is the backstop.
///
/// **Memory** (Rulings 2D-7, 2D-39 and 2E-81). A call or a load fails for
/// memory when QuickJS ran out, or when it failed holding at least 90% of its
/// limit, as does a plugin that catches the out of memory and fails in its
/// own words. What happens then is the slot's kind's:
/// - **`skyStream`.** A slot starts at the policy's limit. A call or a load
///   that fails for memory climbs: it runs again after the slot's limit is
///   raised in place to `min(2 × limit, safeMax)`, and again after each
///   failure, up to the safe maximum, at most three retries on any device
///   class. A call climbs within its own deadline. The raised limit stays
///   with that slot, through reopens and unloads, until it closes; other
///   slots keep theirs. What still fails for memory has a failure row of kind
///   `load`: a climb that fails at the safe maximum is [ExtensionTooLarge],
///   and an attempt that began at the safe maximum is [ExtensionOutOfMemory],
///   and runs no more.
/// - **`nuvio`.** A slot is one run's, so it opens at its scraper's limit for
///   the session: the policy's start raised to `kNuvioHeapFloorMb` (v2's
///   96 MB) when the safe maximum allows, or the limit the scraper has been
///   raised to, when that is higher. It never runs anything again in place:
///   a run's realm must stay fresh (Review Focus 4), and an attempt that
///   failed leaves its fetches, timers and pending answers live there. A call
///   or a load that fails for memory raises its scraper's limit for the
///   session to `min(2 × limit, safeMax)` and fails [ExtensionOutOfMemory],
///   which the runtime answers with a whole new run in a fresh slot; at the
///   safe maximum it fails [ExtensionTooLarge]. Only that last one writes the
///   failure row: a failure the runtime answers with a new run writes none,
///   as a climb that answers writes none, since the rows count in the
///   Settings badge (Ruling 2E-86).
///
/// **Supervision** (Rulings 2D-9, 2D-29 and 2D-31):
/// - a worker that exits fails its waiting calls `ExtensionCrashed('worker')`
///   at once, and is reported;
/// - a wedged worker is abandoned, and its calls fail
///   `ExtensionCrashed('wedged')`. A package that wedges a worker twice is
///   refused for the rest of the session, with a failure row;
/// - a worker restarts on the next call that needs it, after a backoff of
///   1 s, 5 s, then 30 s. Three exits within 60 s rest it for 5 minutes;
/// - its slots stay pinned to it and reopen on their next call. The pool keeps
///   each slot's sources and runs them again, each under a new token.
///
/// **Unload** (plan 2D-11, Rulings 2D-5, 2D-15, 2D-40 and 2D-41). A slot is in
/// use while a call or a load of it runs. A call that waits in the scheduler's
/// queue is not use: it holds nothing, and reopens its slot when it starts.
/// - A slot not in use for [JsPool.idleUnload] (10 minutes) is unloaded. Its
///   runtime is killed (Ruling 2D-6b), then freed with its bridge. The slot
///   keeps its pin, its sources and its limit, raised or not, and its next
///   call or load reopens it, from the cache.
/// - A worker that holds no runtime, with no slot of it in use, stops after the
///   same time. That stop is planned: no exit is counted and nothing is
///   reported.
/// - Critical memory pressure unloads every slot not in use at once, and stops
///   each worker that it leaves with no runtime. Background pressure frees
///   nothing: it is no sign the process is going (overview §2).
///
/// The idle time is read from the pool's clock, as the backoff is.
///
/// No plugin code ever runs on the calling isolate, and nothing logged
/// carries plugin text: a line names a worker and an `ExtensionId.label`. The
/// one exception is a plugin's own console output, cut and redacted in its
/// worker, which goes to the debug log (Ruling 2D-51).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate' show Isolate, TransferableTypedData;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart'
    show QuickJsRuntime2;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        IdleContext,
        MemoryPressureLevel,
        RuntimeLimits,
        WorkerErrorReporter;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, ExtensionFailureStore;

import '../catalog/load_fault.dart';
import '../logging/extension_log.dart';
import '../model/duration_text.dart';
import '../model/extension_failure.dart';
import '../nuvio/nuvio_limits.dart' show kNuvioHeapFloorMb;
import '../runtime/extension_runtime.dart';
import '../runtime/extension_worker.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lanes.dart';
import 'bridge/main_bridge.dart';
import 'bytecode_cache.dart';
import 'js_worker_handle.dart';
import 'memory_policy.dart';
import 'protocol.dart';
import 'run_clock.dart';
import 'stack_policy.dart';

/// The pool of JS workers, and the one way to run plugin code. It is the `js`
/// [ExtensionRuntime] that the app registers with its hub (Ruling 2D-15).
final class JsPool implements ExtensionRuntime {
  /// A pool that runs its calls on [scheduler]'s `js` lane, with at most
  /// `limits.jsConcurrency` workers. Slots open under [memory], or the
  /// policy [limits] give.
  ///
  /// [bridge] answers the slots' bridge calls, [failures] keeps the row of a
  /// refused package, [reportError] hears each worker's crash and wedge, and
  /// [log] takes warnings. [debugLog] takes the lines only a developer reads:
  /// a plugin's own console, which the app logs at debug level, as v2 did
  /// (Ruling 2D-51). Without it they go nowhere. A call given no timeout gets
  /// [callTimeout]. [idleUnload] is how long a slot may idle, and an empty
  /// worker run (plan 2D-11). The backoff, the rest and the idle time read
  /// [clock].
  ///
  /// For tests only: [spawnWorker] stands in for [spawnJsWorker], and
  /// [wedgeGrace] for the 10 s a call may run past its deadline unanswered
  /// before its worker counts as wedged.
  JsPool({
    required this._scheduler,
    required RuntimeLimits limits,
    required this._bridge,
    required this._failures,
    required this._reportError,
    this._log,
    this._debugLog,
    this._cache,
    this.wrapperVersion = kJsWrapperVersion,
    @visibleForTesting Future<void>? holdCacheWrites,
    @visibleForTesting Duration cacheDrainTimeout = const Duration(seconds: 2),
    JsMemoryPolicy? memory,
    this.callTimeout = const Duration(seconds: 90),
    this.idleUnload = const Duration(minutes: 10),
    Clock? clock,
    @visibleForTesting JsWorkerSpawner? spawnWorker,
    @visibleForTesting Duration wedgeGrace = const Duration(seconds: 10),
    @visibleForTesting Duration wedgeConfirmation = const Duration(seconds: 2),
    @visibleForTesting
    Duration workerReadyTimeout = const Duration(seconds: 10),
  }) : _limits = limits,
       _memory = memory ?? JsMemoryPolicy.forLimits(limits),
       _hold = holdCacheWrites,
       _drainTimeout = cacheDrainTimeout,
       _memoryFollowsLimits = memory == null,
       _clock = clock ?? const Clock(),
       _spawn = spawnWorker ?? spawnJsWorker,
       _grace = wedgeGrace,
       _confirmation = wedgeConfirmation,
       _readyTimeout = workerReadyTimeout {
    _addPositions(limits.jsConcurrency);
  }

  final ExtensionScheduler _scheduler;
  RuntimeLimits _limits;
  final MainBridge _bridge;
  final ExtensionFailureStore _failures;
  final WorkerErrorReporter _reportError;
  final ExtensionLog? _log;

  /// Where a plugin's console lines go (Ruling 2D-51).
  final void Function(String line)? _debugLog;

  /// Compiled plugin scripts, or null for none: every load then runs its
  /// text (Ruling 2D-10).
  final JsBytecodeCache? _cache;

  /// The wrapper's version, a part of every cache key.
  final int wrapperVersion;

  /// Cache writes in flight, by key: one writer per key.
  final _writing = <String, Future<void>>{};

  /// Every write waits for this first, in tests that hold the disk back.
  final Future<void>? _hold;

  /// How long [close] waits for the cache writes still in flight.
  final Duration _drainTimeout;

  /// For tests: the keys the pool hashed, and the cache writes it started.
  @visibleForTesting
  int debugKeysComputed = 0;
  @visibleForTesting
  int debugCacheWritesStarted = 0;

  /// For tests: the debug name of the isolate the last key was hashed in
  /// (Ruling 2D-53).
  @visibleForTesting
  String? debugKeyIsolate;

  /// For tests: the loads a call raced against its scope while it waited.
  @visibleForTesting
  int debugLoadWaits = 0;

  /// The keys each running cache sweep has seen in flight or written
  /// (Ruling 2D-38).
  final _sweeps = <Set<String>>[];

  /// What wakes the look at idle slots and workers, while it is armed.
  Timer? _idleTimer;
  JsMemoryPolicy _memory;
  final bool _memoryFollowsLimits;
  final Clock _clock;
  final JsWorkerSpawner _spawn;
  final Duration _grace;
  final Duration _confirmation;
  final Duration _readyTimeout;

  /// How long a call may run when [invoke] is given no timeout: 90 s, as in
  /// v2.
  final Duration callTimeout;

  /// How long a slot may go with no call or load running before it is
  /// unloaded, and how long a worker may hold no runtime before it stops
  /// (plan 2D-11, Rulings 2D-5 and 2D-15).
  final Duration idleUnload;

  /// The memory policy that new slots open under. It follows [resize] unless
  /// the pool was given one.
  JsMemoryPolicy get memory => _memory;

  /// The bridge that answers the slots' calls, and takes the preference
  /// snapshot of each slot the pool reopens. A runtime over the pool takes its
  /// first snapshots from it too, so both wait for the same queued store
  /// writes (Ruling 2D-49).
  MainBridge get bridge => _bridge;

  /// One place per worker, by index. Places above a lowered limit stay while
  /// they hold slots.
  final _positions = <_Position>[];

  /// The slots open, and the physical slot of each loaded one by its id.
  final _slots = <JsSlotRef>{};
  final _lives = <int, _Live>{};

  /// How many workers each package has wedged, and those refused for it.
  final _wedges = <ExtensionId, int>{};
  final _refused = <ExtensionId>{};

  /// The limit, in MB, each scraper whose `nuvio` run failed for memory has
  /// been raised to for the session (Ruling 2E-81): its next slot opens
  /// there.
  final _remembered = <ExtensionId, int>{};

  /// Those without a `load` row, as far as [noteWorked] knows.
  final _worked = <ExtensionId>{};

  late final _listener = _Listener(this);

  /// Completes when the pool closes, which ends a backoff's wait at once.
  final _closing = Completer<void>();
  int _abandoned = 0;
  int _openCalls = 0;
  int _lastSlotId = 0;
  int _lastRequestId = 0;
  int _lastCallId = 0;
  bool _closed = false;

  /// How many slots' owners the running workers keep, for tests.
  @visibleForTesting
  int get debugOwnerRecords => _positions.fold(
    0,
    (sum, position) => sum + (position.worker?.ownersKept ?? 0),
  );

  /// How many slots' run clock words the running workers' handles keep, for
  /// tests (Ruling 2E-17).
  @visibleForTesting
  int get debugRunClockRecords => _positions.fold(
    0,
    (sum, position) => sum + (position.worker?.clocksKept ?? 0),
  );

  /// The limit, in MB, a new slot of [kind] for [owner] would open with now,
  /// for tests (Ruling 2E-81).
  @visibleForTesting
  int debugStartMbOf(ExtensionId owner, JsSlotKind kind) =>
      _startMbOf(owner, kind);

  /// The workers, their slots and their calls, right now.
  JsPoolStats get stats => JsPoolStats(
    positions: [
      for (final position in _positions)
        if (position.index < _limits.jsConcurrency ||
            position.worker != null ||
            position.slots.isNotEmpty)
          JsWorkerStats(
            index: position.index,
            running: position.worker?.isReady ?? false,
            slots: position.slots.length,
            loaded: _loadedOn(position),
            restartAt: position.restartAt,
            restingUntil: position.restingUntil,
          ),
    ],
    openCalls: _openCalls,
    abandonedIsolates: _abandoned,
    wedges: _wedges,
  );

  /// Opens a runtime of [kind] for [owner], a plugin package or a scraper's
  /// run, with [preferences] as its snapshot (Rulings 2D-12a and 2E-1). It
  /// goes to the worker with the fewest slots, which starts if it is not
  /// running (Ruling 2D-5), with its kind's starting memory ([_startMbOf])
  /// and [JsStackPolicy]'s stack.
  ///
  /// With [leavesNoRow], a failure of the slot for memory writes no `load` row:
  /// a person's test of a scraper leaves nothing behind (6G-R2).
  ///
  /// It fails with [ExtensionCrashed] when the worker cannot start, or every
  /// worker rests, and [ExtensionFailed] when the worker refuses the slot
  /// (Ruling 2D-20), which leaves the worker up.
  Future<JsSlotRef> openSlot(
    ExtensionId owner,
    JsSlotKind kind, {
    required Map<String, String> preferences,
    bool leavesNoRow = false,
  }) async {
    if (_closed) throw ExtensionCancelled(owner);
    if (_refused.contains(owner)) throw ExtensionCrashed(owner, 'wedged');
    final position = _place(owner);
    final slot = JsSlotRef._(
      owner,
      kind,
      Map.unmodifiable(preferences),
      _bridge.handsOf(owner),
      _startMbOf(owner, kind),
      position.index,
      _clock.now(),
      leavesNoRow: leavesNoRow,
    );
    position.slots.add(slot);
    _slots.add(slot);
    // In use until it is open (plan 2D-11).
    _use(slot);
    try {
      final worker = await _workerAt(position, owner);
      final live = await _openOn(slot, worker, preferences);
      if (_closed) {
        _closeLive(live);
        throw ExtensionCancelled(owner);
      }
      slot._live = live;
      return slot;
    } on Object catch (error, stack) {
      _forget(slot);
      Error.throwWithStackTrace(_failureOf(error, owner), stack);
    } finally {
      _release(slot);
    }
  }

  /// Evaluates [source] in [slot] as [namespace], under the 30 s load
  /// deadline, then hands the namespace its token: the bridge's install
  /// script, which is never kept. The pool keeps [source] to run again if the
  /// slot reopens.
  ///
  /// **Why the text may run again after cached bytes fail.** This holds for
  /// any load that goes through the cache, not only a reopen. After a script
  /// error from cached bytes the worker evaluates the text as well. That is
  /// safe only because the text of a cached source runs no plugin code at its
  /// top level: v2's installer only assigns `__ssInstall_<ns>`, and the
  /// plugin's body runs in the install script, which is never cached. A raw
  /// script must not be loaded through the cache unless `jsEvalBytes` is split
  /// into a read and a run.
  ///
  /// **One load per namespace** (plan 2D-9). The slot keeps one load future
  /// per namespace: a second `evalIn` of the same [source] while it runs, or
  /// after it ran, returns that future and loads nothing, and [invoke] waits
  /// for it before it submits (the scheduler has no turn chain to do that,
  /// Ruling 2D-34). A load that fails leaves no entry, so a later `evalIn`
  /// tries again. A different [source] for the namespace loads again, after
  /// the earlier load ends, and replaces the kept source.
  ///
  /// With a cache the source is evaluated from its cached bytecode when there
  /// is some, and compiled in the worker (never here) when not
  /// (Ruling 2D-10).
  ///
  /// A load that fails for memory climbs as a call does, each evaluation under
  /// a load deadline of its own (Rulings 2D-7, 2D-18 and 2D-39). Calls of the
  /// namespace wait for the whole climb. A `nuvio` slot's load, like its
  /// call, runs once (Ruling 2E-81).
  Future<void> evalIn(JsSlotRef slot, String namespace, String source) {
    try {
      _refuse(slot);
    } on Object catch (error, stack) {
      return Future.error(error, stack);
    }
    final existing = slot._loads[namespace];
    if (existing != null && existing.source == source) return existing.done;
    final load = _Load(source);
    // A load in flight keeps its slot in use, so neither the idle time nor
    // memory pressure unloads it (Ruling 2D-41).
    load.done = _inUse(
      slot,
      () => _loadOnce(slot, namespace, source, load, after: existing?.done),
    );
    // Callers that never await it must not leave it unhandled.
    load.done.ignore();
    slot._loads[namespace] = load;
    return load.done;
  }

  Future<void> _loadOnce(
    JsSlotRef slot,
    String namespace,
    String source,
    _Load load, {
    Future<void>? after,
  }) async {
    try {
      if (after != null) {
        try {
          await after;
        } on Object {
          // The earlier load's failure is its own.
        }
      }
      _refuse(slot);
      final live = await _race(_loaded(slot), slot);
      final kept = await _load(live, slot, namespace, source);
      _stopIfClosed(slot);
      slot._sources[namespace] = kept;
      load.succeeded = true;
    } on Object catch (error, stack) {
      if (identical(slot._loads[namespace], load)) {
        slot._loads.remove(namespace);
      }
      Error.throwWithStackTrace(_failureOf(error, slot.owner), stack);
    }
  }

  /// Calls [namespace]'s [export] in [slot] with [args], and gives what it
  /// answers. It runs as one call on the scheduler's `js` lane, keyed by the
  /// plugin and the namespace, so it starts once no call of its namespace
  /// runs; while it waits it holds no slot and keeps its priority
  /// (Ruling 2D-34). [timeout], the scheduler's, defaults to [callTimeout],
  /// and counts from the call's start.
  ///
  /// Its deadline in the worker is [budget] from its start, or [timeout] when
  /// it is given none; a [budget] above [timeout] is cut to it. Its slot's run
  /// clock, held, moves the deadline later by the time held while the call is
  /// open (Ruling 2E-3). Nothing moves it past [timeout] from its start, its
  /// hard deadline and the backstop (Ruling 2E-17), so a hold that is never
  /// let go ends the call there. A call the worker answers at its deadline
  /// fails as [ExtensionTimedOut] after [budget].
  ///
  /// Arguments that are not JSON fail as [ExtensionFailed], naming their type
  /// only.
  ///
  /// [parse], when given, is what the worker makes of the answer before it
  /// sends it (Ruling 2D-42): the call then gives what [parse] returned. It
  /// must be a top-level or a static function ([JsResultParser]), and it goes
  /// with every attempt, the retries for memory included. A parse that throws
  /// fails the call as [ExtensionFailed], naming the export and the error's
  /// type only.
  ///
  /// [keyedParse], when given, is such a parser that the worker gives
  /// [parseKey] beside the answer (plan 3E, Ruling 3E-17): a key no parser
  /// could capture, such as the one section of a home to read. It is a parse
  /// in every way above: it runs in the worker, goes with every attempt with
  /// its key, and fails the call naming the export and the error's type only,
  /// never the key. A call has one parser at most, and [parseKey] goes with
  /// [keyedParse] alone: [parse] and [keyedParse] together, [parseKey] with
  /// no [keyedParse], or [keyedParse] with no [parseKey], is the caller's
  /// mistake, an [ArgumentError] at the call, before anything is asked.
  ///
  /// [scope]'s cancel ends it at once as [ExtensionCancelled]. At its timeout
  /// it ends as [ExtensionTimedOut]. A script error is [ExtensionFailed]. A
  /// call that fails for memory runs again with its slot's limit raised, step
  /// by step up to the safe maximum, within the same timeout. When it does not
  /// fit there, it fails as [ExtensionTooLarge], or as [ExtensionOutOfMemory]
  /// when it began there (Rulings 2D-7 and 2D-39). A `nuvio` slot's call runs
  /// once: one that fails for memory raises its scraper's limit for the
  /// session and fails [ExtensionOutOfMemory], or [ExtensionTooLarge] at the
  /// safe maximum (Ruling 2E-81).
  Future<Object?> invoke(
    JsSlotRef slot,
    String namespace,
    String export,
    List<Object?> args, {
    required CallPriority priority,
    required CallScope scope,
    Duration? timeout,
    Duration? budget,
    JsResultParser? parse,
    JsKeyedResultParser? keyedParse,
    String? parseKey,
  }) {
    // Neither message holds the key: it is the caller's data.
    if (parse != null && keyedParse != null) {
      throw ArgumentError('parse and keyedParse given together');
    }
    if (parseKey != null && keyedParse == null) {
      throw ArgumentError('parseKey given with no keyedParse');
    }
    if (keyedParse != null && parseKey == null) {
      throw ArgumentError('keyedParse given with no parseKey');
    }
    return _invoke(
      slot,
      namespace,
      export,
      args,
      priority: priority,
      scope: scope,
      timeout: timeout,
      budget: budget,
      parse: parse,
      keyedParse: keyedParse,
      parseKey: parseKey,
    );
  }

  /// [invoke]'s, once its parsers are known to be one at most.
  Future<Object?> _invoke(
    JsSlotRef slot,
    String namespace,
    String export,
    List<Object?> args, {
    required CallPriority priority,
    required CallScope scope,
    required Duration? timeout,
    required Duration? budget,
    required JsResultParser? parse,
    required JsKeyedResultParser? keyedParse,
    required String? parseKey,
  }) async {
    _refuse(slot);
    final String argsJson;
    try {
      argsJson = jsonEncode(args);
    } on Object catch (error) {
      // Its type only: the arguments are the caller's, and may hold anything.
      throw ExtensionFailed(
        slot.owner,
        'its arguments are not JSON (${error.runtimeType})',
        isOurs: true,
      );
    }
    final allowed = timeout ?? callTimeout;
    // Waiting for the namespace's load holds no lane slot (Ruling 2D-35).
    try {
      await _waitForLoad(slot, namespace, scope);
    } on _Stopped {
      throw ExtensionCancelled(slot.owner);
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(_failureOf(error, slot.owner), stack);
    }
    return _scheduler.run(
      ExtensionCall<Object?>(
        extension: slot.owner,
        lane: ExtensionLane.js,
        priority: priority,
        timeout: allowed,
        scope: scope,
        // One call of a namespace at a time, as v2 serialised them
        // (Ruling 2D-34).
        exclusiveKey: (slot.owner, namespace),
        // In use from its start to its end (plan 2D-11). While it waits in
        // the queue it holds nothing, and the slot may unload; it then
        // reopens the slot when it starts.
        run: (context) => _inUse(
          slot,
          () => _run(
            slot,
            namespace,
            export,
            argsJson,
            allowed,
            budget == null || budget > allowed ? allowed : budget,
            scope,
            context,
            priority == CallPriority.background,
            parse,
            keyedParse,
            parseKey,
          ),
        ),
      ),
    );
  }

  /// Closes [slot] for good: its calls fail [ExtensionCancelled] at once, as
  /// do later ones, and its worker frees its runtime. The runtime is killed
  /// first (Ruling 2D-6b), so a slice it is running stops at once and frees
  /// the worker for its other slots.
  Future<void> closeSlot(JsSlotRef slot) async {
    if (slot._closed) return;
    final live = slot._live;
    slot._live = null;
    if (live != null) {
      _kill(live);
      _closeLive(live);
    }
    _forget(slot);
    // Its worker may hold no runtime now: it stops once that has lasted the
    // idle time (Ruling 2D-5), and serves a new slot until then.
    _noteIdle();
  }

  /// The bytes [slot]'s runtime holds now: QuickJS's own count of its heap,
  /// `malloc_size`, read in its worker (Ruling 2D-50). The read goes through
  /// no lane. Its worker reads it between entries, so a call running there,
  /// of any slot, delays the answer until that call ends.
  ///
  /// Null when [slot] is closed, or not open on a worker: not open yet,
  /// unloaded, or on a worker that is gone. The read reopens nothing. Null too
  /// when its worker stops, or is abandoned as wedged, before it answers.
  Future<int?> usedBytesOf(JsSlotRef slot) async {
    // A closed slot, and every slot of a closed pool, holds no runtime.
    final live = slot._live;
    if (live == null) return null;
    try {
      final read = await live.worker.readUsage(
        ReadUsage(++_lastRequestId, live.slotId),
        owner: slot.owner,
      );
      return read.usedBytes;
    } on JsWorkerGone {
      return null;
    }
  }

  /// Takes [limits] for new placements, and when the pool was given no
  /// memory policy, the policy they give for new slots. No slot moves: a
  /// worker above a lowered limit stops once it holds none.
  void resize(RuntimeLimits limits) {
    _limits = limits;
    if (_memoryFollowsLimits) _memory = JsMemoryPolicy.forLimits(limits);
    _addPositions(limits.jsConcurrency);
    for (final position in _positions) {
      _stopIfSurplus(position);
    }
  }

  /// Closes every slot and stops every worker. Calls waiting, and every later
  /// call, fail [ExtensionCancelled].
  ///
  /// Every loaded runtime is killed first (Ruling 2D-6b), so whatever it runs
  /// stops at once, and its worker reads the shutdown.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _closing.complete();
    _idleTimer?.cancel();
    _idleTimer = null;
    for (final slot in _slots) {
      slot
        .._live = null
        .._close();
    }
    _slots.clear();
    for (final live in _lives.values) {
      _kill(live);
      live.bridge.close();
    }
    _lives.clear();
    // The cache writes still in flight end alongside the workers, so that a
    // shutdown leaves no `.tmp` file behind and teardown is deterministic. The
    // wait is bounded: a write stuck on disk, as on a failing drive or a
    // network share, must not stop the close. A write cut off costs one
    // compile at the next launch.
    final drained = Future.wait(<Future<void>>[..._writing.values])
        .timeout(_drainTimeout, onTimeout: () => const <void>[]);
    final stops = <Future<void>>[];
    for (final position in _positions) {
      position.slots.clear();
      final worker = position.worker;
      position.worker = null;
      if (worker != null) stops.add(worker.shutDown());
      final starting = position.starting;
      if (starting != null) {
        // It stops itself once it sees the pool closed.
        stops.add(starting.then<void>((_) {}, onError: (Object _) {}));
      }
    }
    await Future.wait(stops);
    await drained;
    final left = _writing.length;
    if (left > 0) {
      _warn(
        '$left cache write${left == 1 ? '' : 's'} did not finish before the '
        'pool closed',
      );
    }
  }

  // -- The runtime's hooks (Ruling 2D-15) -------------------------------------

  @override
  String get name => 'js';

  /// Lets go of memory as [level] asks, and returns at once: it only posts.
  /// - **`critical`** unloads every slot that no call or load is using.
  ///   - A slot with a call or a load running keeps its runtime, so no work
  ///     in progress fails (Ruling 2D-41).
  ///   - Each worker left with no runtime stops too: the level asks for
  ///     everything that can be rebuilt, and a worker respawns on the next
  ///     call.
  ///   - It is one pass: a slot in use then keeps its runtime until its own
  ///     idle time ends.
  /// - **`background`** frees nothing. It is no sign the process is going,
  ///   so a plugin keeps its state through a short switch (overview §2).
  @override
  void onMemoryPressure(MemoryPressureLevel level) {
    switch (level) {
      case MemoryPressureLevel.background:
        return;
      case MemoryPressureLevel.critical:
        _freeForPressure();
    }
  }

  /// The app left the foreground. The pool holds nothing back (Ruling 2D-41),
  /// and no background load starts all the same:
  /// - **Reopens:** the loads the pool starts itself run inside scheduled
  ///   calls. The scheduler pauses with the hub (Ruling 2B-10), so no
  ///   background call starts, nor the reopen it would need.
  /// - **First loads:** the background work that makes them, 2H's update pass,
  ///   is an idle task, which the app pauses too.
  ///
  /// A load already running goes on. So does the idle unload: unloading in the
  /// background frees memory, and a suspension only runs the look late.
  @override
  void pause() {}

  /// The app is back. The pool held nothing back, so it has nothing to let go.
  @override
  void resume() {}

  /// Sweeps the bytecode cache, as an `IdleTask`'s run (Ruling 2D-38). Every
  /// `.tmp` file goes, and so does every compiled script not modified for
  /// [JsBytecodeCache.staleAfter] by the pool's clock. A removed file costs
  /// one compile.
  ///
  /// It keeps the files of a key whose write is in flight, or was in flight at
  /// any time since the sweep began. A write that ends between the sweep's look
  /// at its file and the removal must not lose the file it has just written.
  /// It does nothing without a cache, or once the pool is closed. The app
  /// schedules it (2D-13).
  Future<void> sweepCache(IdleContext context) async {
    final cache = _cache;
    if (cache == null || _closed) return;
    final written = <String>{..._writing.keys};
    _sweeps.add(written);
    try {
      final removed = await cache.sweep(
        now: _clock.now(),
        keep: (key) => _writing.containsKey(key) || written.contains(key),
        context: context,
      );
      if (removed > 0) {
        _info(
          'the bytecode cache sweep removed $removed '
          'file${removed == 1 ? '' : 's'}',
        );
      }
    } finally {
      _sweeps.remove(written);
    }
  }

  // -- Calls ------------------------------------------------------------------

  Future<Object?> _run(
    JsSlotRef slot,
    String namespace,
    String export,
    String argsJson,
    Duration allowed,
    Duration budget,
    CallScope scope,
    CallContext context,
    bool background,
    JsResultParser? parse,
    JsKeyedResultParser? keyedParse,
    String? parseKey,
  ) async {
    // The run starts as the scheduler's timeout does: its deadline is its
    // budget from now, and its hard deadline the scheduler's timeout, both as
    // instants the worker keeps to (Ruling 2D-30). The time its slot's run
    // clock is held moves the first, never past the second (Rulings 2E-3 and
    // 2E-17). Each retry of the climb for memory (Rulings 2D-7 and 2D-39) is a
    // further attempt within this run, under these same deadlines. So the
    // climb never outlives them: an attempt read after its deadline is
    // answered timed out, which ends it. The climb also keeps the run's lane
    // slot and its namespace's key (Ruling 2D-34). Every attempt carries the
    // call's parser (Ruling 2D-42), a keyed parse with its key (Ruling 3E-17).
    final startNs = jsMonotonicNow();
    final deadline = _CallDeadline(
      startNs + budget.inMicroseconds * _nsPerMicrosecond,
      hardNs: startNs + allowed.inMicroseconds * _nsPerMicrosecond,
    );
    try {
      return await _retryingForMemory(
        slot,
        () => _attempt(
          slot,
          namespace,
          export,
          argsJson,
          budget,
          deadline,
          scope,
          context,
          background,
          parse,
          keyedParse,
          parseKey,
        ),
      );
    } on _Stopped {
      // The scheduler has failed the call already, with the same failure.
      throw scope.isCancelled
          ? ExtensionCancelled(slot.owner)
          : ExtensionTimedOut(slot.owner, allowed);
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(_failureOf(error, slot.owner), stack);
    }
  }

  /// One attempt at a call: [export] sent to [slot]'s runtime as it is now,
  /// to answer by [deadline], with [parse], or [keyedParse] and [parseKey],
  /// for the worker to apply to the answer. It gives the export's answer, as
  /// that parser made it, and throws [_OutOfMemory] when the attempt failed
  /// for memory. A timeout in the worker fails it after [allowed], the call's
  /// budget.
  Future<Object?> _attempt(
    JsSlotRef slot,
    String namespace,
    String export,
    String argsJson,
    Duration allowed,
    _CallDeadline deadline,
    CallScope scope,
    CallContext context,
    bool background,
    JsResultParser? parse,
    JsKeyedResultParser? keyedParse,
    String? parseKey,
  ) async {
    _refuse(slot);
    // A load that began since [invoke] looked comes first (plan 2D-9): a call
    // must not reach the worker between a load's source and its install
    // script. The worker is taken after that wait, never before: it may have
    // died while the call waited, and its slot reopened.
    await _waitForLoad(slot, namespace, context.scope);
    _refuse(slot);
    final live = await _race(_loaded(slot), slot, scope: context.scope);
    _refuse(slot);
    final limitMb = _syncLimit(live, slot);
    final end = live.bridge.openCall(namespace, export, background: background);
    final callId = ++_lastCallId;
    _openCalls++;
    try {
      final answer = live.worker.call(
        InvokeExport(
          callId,
          live.slotId,
          namespace,
          export,
          argsJson,
          deadlineNs: deadline.ns,
          hardDeadlineNs: deadline.hardNs,
          heldAtStartNs: deadline.heldAtStartOn(
            live.worker.runClockOf(live.slotId),
          ),
          parse: parse,
          keyedParse: keyedParse,
          parseKey: parseKey,
        ),
        owner: slot.owner,
      );
      final done = await _race(
        answer,
        slot,
        scope: context.scope,
        onCancel: () {
          // Only the caller's own cancel drops the call. On the timeout the
          // worker answers by the call's hard deadline, the same instant, and
          // the handle keeps watching for that answer (Rulings 2D-30 and
          // 2E-17).
          if (scope.isCancelled) live.worker.cancelCall(callId);
        },
      );
      return _valueOf(done, slot, allowed, limitMb);
    } finally {
      _openCalls--;
      end();
    }
  }

  /// Waits for [namespace]'s current load, and for the loads that replace it
  /// meanwhile, raced against [scope] and the slot's close. A namespace with
  /// no load, or one that failed and left none, returns at once: the call then
  /// meets the worker's own "not found". A failed load that a newer one has
  /// replaced is not this call's failure: the newer one is waited for.
  Future<void> _waitForLoad(
    JsSlotRef slot,
    String namespace,
    CallScope scope,
  ) async {
    _Load? waited;
    while (true) {
      final load = slot._loads[namespace];
      // A load that succeeded needs no wait: no race, no listener.
      if (load == null || load.succeeded || identical(load, waited)) return;
      debugLoadWaits++;
      // A child scope for this wait alone, detached after, as the scheduler
      // does for its calls: [scope] covers a whole group of calls, and keeps
      // nothing per finished one.
      final wait = CallScope(parent: scope);
      try {
        await _race(load.done, slot, scope: wait);
      } on _Stopped {
        rethrow;
      } on Object {
        final current = slot._loads[namespace];
        if (current == null || identical(current, load)) rethrow;
        continue;
      } finally {
        wait.detach();
      }
      waited = load;
    }
  }

  /// [work]'s outcome, unless [slot] or the pool closes first, which fails
  /// it [ExtensionCancelled] at once, or [scope] is cancelled first, which
  /// runs [onCancel] and fails it with [_Stopped].
  Future<T> _race<T>(
    Future<T> work,
    JsSlotRef slot, {
    CallScope? scope,
    void Function()? onCancel,
  }) async {
    final outcome = Completer<T>();
    void stop(Object reason) {
      if (!outcome.isCompleted) outcome.completeError(reason);
    }

    void closed() => stop(ExtensionCancelled(slot.owner));
    unawaited(
      work.then(
        (value) {
          if (!outcome.isCompleted) outcome.complete(value);
        },
        onError: (Object error, StackTrace stack) {
          if (!outcome.isCompleted) outcome.completeError(error, stack);
        },
      ),
    );
    if (scope != null) {
      void cancelled() {
        if (outcome.isCompleted) return;
        onCancel?.call();
        stop(const _Stopped());
      }

      if (scope.isCancelled) {
        cancelled();
      } else {
        unawaited(scope.whenCancelled.then((_) => cancelled()));
      }
    }
    if (_closed || slot._closed) {
      closed();
    } else {
      slot._onClose.add(closed);
    }
    try {
      return await outcome.future;
    } finally {
      slot._onClose.remove(closed);
    }
  }

  /// What [done] answers, from an attempt that ran under a limit of [limitMb]:
  /// its value, or its failure. One for memory is [_OutOfMemory].
  Object? _valueOf(
    CallDone done,
    JsSlotRef slot,
    Duration allowed,
    int limitMb,
  ) {
    final error = done.error;
    if (error == null) return done.value;
    if (isMemoryFailure(error, limitMb)) throw _OutOfMemory(limitMb);
    throw _failureOfError(error, slot, allowed, limitMb);
  }

  /// The failure a worker's [error] means, for a call or a load that was
  /// given [allowed] and sent under a limit of [limitMb].
  ExtensionFailure _failureOfError(
    JsCallError error,
    JsSlotRef slot,
    Duration allowed,
    int limitMb,
  ) => switch (error.kind) {
    JsErrorKind.timedOut => ExtensionTimedOut(slot.owner, allowed),
    // Not reached from a call or a load: each takes every out of memory as a
    // failure for memory first. It reports the attempt's own limit.
    JsErrorKind.outOfMemory => ExtensionOutOfMemory(slot.owner, limitMb),
    JsErrorKind.script => ExtensionFailed(slot.owner, error.message),
    // The pool closed the slot itself, or something else killed it.
    JsErrorKind.killed =>
      _closed || slot._closed
          ? ExtensionCancelled(slot.owner)
          : ExtensionCrashed(slot.owner, 'killed'),
  };

  /// [error] as the failure [owner]'s caller gets: a worker that will never
  /// answer becomes the failure its end means, and the rest go as they are.
  Object _failureOf(Object error, ExtensionId owner) => switch (error) {
    JsWorkerGone(end: JsWorkerEnd.exited) => ExtensionCrashed(owner, 'worker'),
    JsWorkerGone(end: JsWorkerEnd.wedged) => ExtensionCrashed(owner, 'wedged'),
    JsWorkerGone(end: JsWorkerEnd.spawnFailed) => ExtensionCrashed(
      owner,
      'spawn',
    ),
    // A refused package's calls are stopped with it (Ruling 2D-29).
    JsWorkerGone(end: JsWorkerEnd.stopped) when _refused.contains(owner) =>
      ExtensionCrashed(owner, 'wedged'),
    JsWorkerGone(end: JsWorkerEnd.stopped) => ExtensionCancelled(owner),
    _ => error,
  };

  /// Throws [ExtensionCancelled] once [slot] or the pool is closed, or the
  /// settings of its package have changed hands ([MainBridge.handsOf]): what it
  /// runs is the code of the address they went away with, which a reopen would
  /// give the other one's.
  void _stopIfClosed(JsSlotRef slot) {
    if (_closed || slot._closed || _bridge.handsOf(slot.owner) != slot._hands) {
      throw ExtensionCancelled(slot.owner);
    }
  }

  /// Whether [owner] is refused until the app starts again: it wedged a worker
  /// twice (Ruling 2D-29), and no other try can help.
  bool isRefused(ExtensionId owner) => _refused.contains(owner);

  /// Gives [owner] its `load` row again when it is refused ([isRefused]) and
  /// has none: the switch takes the row with it, and an extension that is
  /// switched on again still doesn't run before the app starts again. Whoever
  /// registers an extension calls it, and Nuvio's runtime when a run meets the
  /// refusal ([_countWedge]).
  Future<void> keepRefusal(ExtensionId owner) async {
    if (!isRefused(owner)) return;
    await _recordLoadFailure(owner, storedHungTwice, ifNone: true);
  }

  /// Takes [owner]'s `load` row away: it has just loaded and answered, so what
  /// the row told of is over. It asks the store once a session, and once more
  /// after each row the pool writes.
  Future<void> noteWorked(ExtensionId owner) async {
    if (_closed || isRefused(owner) || !_worked.add(owner)) return;
    try {
      await _failures.clear(owner, kind: ExtensionFailureKinds.load);
    } on Object catch (error) {
      _worked.remove(owner);
      _warn('${owner.label}: its failure row stays (${error.runtimeType})');
    }
  }

  /// Throws when [slot] may run nothing: closed, or its package refused.
  void _refuse(JsSlotRef slot) {
    if (_closed || slot._closed) throw ExtensionCancelled(slot.owner);
    if (_refused.contains(slot.owner)) {
      throw ExtensionCrashed(slot.owner, 'wedged');
    }
  }

  // -- Memory -----------------------------------------------------------------

  /// The limit, in MB, a new slot of [kind] for [owner] opens with (Rulings
  /// 2D-7 and 2E-81):
  /// - a `skyStream` package's, the policy's start;
  /// - a `nuvio` run's, the policy's start raised to [kNuvioHeapFloorMb], v2's
  ///   limit, but never past the safe maximum; or the limit its scraper has
  ///   been raised to this session ([_rememberedFailure]), when that is
  ///   higher.
  int _startMbOf(ExtensionId owner, JsSlotKind kind) => switch (kind) {
    JsSlotKind.skyStream => _memory.startMb,
    JsSlotKind.nuvio => math.max(
      math.min(math.max(_memory.startMb, kNuvioHeapFloorMb), _memory.safeMaxMb),
      _remembered[owner] ?? 0,
    ),
  };

  /// Whether a slot of [kind] that fails for memory runs again in place,
  /// raised (the climb of Rulings 2D-7 and 2D-39). A `nuvio` slot never does
  /// (Ruling 2E-81): an attempt that failed leaves its fetches, timers and
  /// pending answers live in the realm, which a run must find fresh (Review
  /// Focus 4), so the run goes again whole, in a fresh slot.
  static bool _climbsInPlace(JsSlotKind kind) => switch (kind) {
    JsSlotKind.skyStream => true,
    JsSlotKind.nuvio => false,
  };

  /// Runs [attempt], and while it fails for memory, raises [slot]'s limit and
  /// runs it again: the climb of Rulings 2D-7 and 2D-39. Each raise is to
  /// `min(2 × limit, safeMax)` of the limit the failed attempt ran under. The
  /// raises go to [slot] alone, and stay with it until it closes.
  ///
  /// **Why it ends.** A retry follows only once the slot is above the failed
  /// attempt's limit, and [_syncLimit] sends the next attempt at the slot's
  /// own limit. So each attempt runs strictly higher than the one before,
  /// until one fails at the safe maximum: at most three retries on any device
  /// class. A call's attempts all share its deadline.
  ///
  /// What fails for memory at the safe maximum fails with a row of kind
  /// `load`:
  /// - after a climb, [ExtensionTooLarge], needing twice the limit it failed
  ///   at;
  /// - when its first attempt already ran there, [ExtensionOutOfMemory].
  ///
  /// A slot of a kind that never climbs in place ([_climbsInPlace]) runs
  /// [attempt] once, and a failure for memory raises its owner's limit
  /// instead ([_rememberedFailure]), with a row only at the safe maximum.
  ///
  /// An attempt that fails some other way fails as that. A call's deadline
  /// ends its climb as a timeout.
  Future<T> _retryingForMemory<T>(
    JsSlotRef slot,
    Future<T> Function() attempt,
  ) async {
    var climbed = false;
    while (true) {
      final int limitMb;
      try {
        return await attempt();
      } on _OutOfMemory catch (failure) {
        limitMb = failure.limitMb;
      }
      // A closed or refused slot is neither raised nor run again.
      _refuse(slot);
      if (!_climbsInPlace(slot.kind)) throw _rememberedFailure(slot, limitMb);
      if (!_raiseAfter(slot, limitMb)) {
        throw _memoryFailure(
          slot,
          climbed
              ? ExtensionTooLarge(slot.owner, 2 * limitMb, _memory.safeMaxMb)
              : ExtensionOutOfMemory(slot.owner, limitMb),
        );
      }
      climbed = true;
    }
  }

  /// Raises [slot]'s limit after an attempt under [limitMb] failed for
  /// memory, and says whether a retry may follow: only when the slot ends up
  /// above [limitMb], so not when [limitMb] is already the safe maximum. A
  /// limit that another attempt raised since this one was sent, as one of
  /// another namespace of the slot, is not raised again: the retry runs under
  /// it.
  ///
  /// The worker hears of the raise from [_syncLimit], before the next request
  /// to the slot's runtime, which is the retry.
  bool _raiseAfter(JsSlotRef slot, int limitMb) {
    if (slot._memoryMb > limitMb) return true;
    if (!_memory.canRaise(limitMb)) return false;
    final raised = _memory.raised(limitMb);
    slot._memoryMb = raised;
    // Whether it then runs again is for the caller's cancel and the deadline.
    _warn(
      '${slot.owner.label} ran short of memory at $limitMb MB; its limit is '
      'now $raised MB',
    );
    return true;
  }

  /// The failure of [slot], a slot of a kind that never climbs in place (a
  /// `nuvio` run's), after an attempt under [limitMb] failed for memory
  /// (Ruling 2E-81). Its owner's limit for the session is raised, as a
  /// climb would raise the slot's, to `min(2 × limitMb, safeMax)`, unless an
  /// attempt of another slot of the owner has raised it past [limitMb]
  /// already; then:
  /// - while the owner's next slot opens above [limitMb], it is
  ///   [ExtensionOutOfMemory] at [limitMb], which the owner's runtime answers
  ///   with a whole new run in a fresh slot ([_startMbOf]). It writes no
  ///   failure row, as a step of a climb writes none: the run may yet answer,
  ///   and a scraper that climbs once and then works must leave no row in the
  ///   Settings badge (Ruling 2E-86);
  /// - once [limitMb] is the safe maximum, it is [ExtensionTooLarge], needing
  ///   twice that, as a climb's end is built, with the failure row written
  ///   ([_memoryFailure]).
  ExtensionFailure _rememberedFailure(JsSlotRef slot, int limitMb) {
    final owner = slot.owner;
    if ((_remembered[owner] ?? 0) <= limitMb) {
      if (!_memory.canRaise(limitMb)) {
        return _memoryFailure(
          slot,
          ExtensionTooLarge(owner, 2 * limitMb, _memory.safeMaxMb),
        );
      }
      final raised = _remembered[owner] = _memory.raised(limitMb);
      _warn(
        '${owner.label} ran short of memory at $limitMb MB; its next runtime '
        'opens at $raised MB',
      );
    }
    return ExtensionOutOfMemory(owner, limitMb);
  }

  /// [failure], one of [slot]'s for memory, with its failure row written: of
  /// kind `load`, by its code and in the failure's own words, which hold no
  /// plugin text (Ruling 2D-7). Nothing waits for the row. A slot that leaves
  /// none has none ([openSlot]).
  ExtensionFailure _memoryFailure(JsSlotRef slot, ExtensionFailure failure) {
    if (!slot._leavesNoRow) {
      unawaited(_recordLoadFailure(slot.owner, storedLoadFailure(failure)));
    }
    return failure;
  }

  /// Brings [live]'s runtime to [slot]'s limit, before a request is sent to
  /// it, and gives the limit that request runs under. The worker reads its
  /// port in order, so it raises the limit before it reads the request. This
  /// covers a slot that reopened while its limit was raised.
  int _syncLimit(_Live live, JsSlotRef slot) {
    if (live.memoryMb < slot._memoryMb) {
      live.memoryMb = slot._memoryMb;
      live.worker.send(RaiseLimit(live.slotId, live.memoryMb));
    }
    return live.memoryMb;
  }

  /// Whether [error], from an attempt sent under a limit of [limitMb], is a
  /// failure for memory (Ruling 2D-7). Either QuickJS ran out, or a script
  /// error came with the runtime holding at least 90% of that limit. The
  /// second is how a plugin that catches the out of memory and fails in its
  /// own words is told apart. A plain script error that is thrown that full
  /// counts too, at the cost of a retry.
  ///
  /// A timeout never counts: its attempt has no time left to run again in. A
  /// killed runtime holds nothing.
  ///
  /// [limitMb] is the limit when the attempt was sent. Another namespace of
  /// the slot can raise the limit while an asynchronous export waits, and that
  /// export's failure is then measured against the smaller limit, so it can
  /// look fuller than it was. The cost is one extra attempt, with no extra
  /// raise: it runs at the raised limit and is judged against that.
  @visibleForTesting
  static bool isMemoryFailure(JsCallError error, int limitMb) =>
      switch (error.kind) {
        JsErrorKind.outOfMemory => true,
        JsErrorKind.script =>
          (error.usedBytes ?? 0) * 10 >= limitMb * _bytesPerMb * 9,
        JsErrorKind.timedOut || JsErrorKind.killed => false,
      };

  // -- Slots ------------------------------------------------------------------

  /// [slot]'s physical slot, reopened first when its worker is gone. Calls
  /// that need it at once share one reopen.
  ///
  /// The reopen is a use of the slot in its own right (plan 2D-11): it can
  /// outlive every caller. While it runs, its worker is not idle, and when it
  /// ends, the slot's idle time starts and the look is armed.
  Future<_Live> _loaded(JsSlotRef slot) {
    final live = slot._live;
    if (live != null && live.worker.isReady) return Future.value(live);
    final reopening = slot._reopening ??= _inUse(
      slot,
      () => _reopen(slot),
    ).whenComplete(() => slot._reopening = null);
    // A reopen every caller gave up on must not be reported unhandled.
    reopening.ignore();
    return reopening;
  }

  /// Opens [slot] again on its worker, restarted, and runs its sources in
  /// the order they ran, each followed by a fresh install script (C1). Its
  /// preferences come from the store, so they hold the plugin's own writes.
  Future<_Live> _reopen(JsSlotRef slot) async {
    slot._live = null;
    var position = _positions[slot._position];
    if (position.index >= _limits.jsConcurrency) {
      // Its worker is above a lowered limit: it goes where a new slot would.
      // Placed first, so that when every worker rests it stays where it was.
      final target = _place(slot.owner);
      position.slots.remove(slot);
      _stopIfSurplus(position);
      target.slots.add(slot);
      slot._position = target.index;
      position = target;
    }
    final worker = await _workerAt(position, slot.owner);
    _stopIfClosed(slot);
    final preferences = await _snapshotOf(slot);
    _stopIfClosed(slot);
    final live = await _openOn(slot, worker, preferences);
    try {
      for (final MapEntry<String, _Kept>(key: namespace, value: kept) in [
        ...slot._sources.entries,
      ]) {
        // A closed slot's sources never run again.
        _stopIfClosed(slot);
        slot._sources[namespace] = await _load(
          live,
          slot,
          namespace,
          kept.source,
          kept: kept,
        );
      }
      _stopIfClosed(slot);
    } on Object {
      _closeLive(live);
      rethrow;
    }
    slot._live = live;
    return live;
  }

  /// The preference snapshot a reopened [slot] gets: a SkyStream package's
  /// stored preferences, which hold its own writes, or a Nuvio run's values,
  /// as it opened with them (Ruling 2E-1).
  Future<Map<String, String>> _snapshotOf(JsSlotRef slot) async =>
      switch (slot.kind) {
        JsSlotKind.skyStream => await _skyStreamSnapshot(slot),
        JsSlotKind.nuvio => slot._preferences,
      };

  Future<Map<String, String>> _skyStreamSnapshot(JsSlotRef slot) async {
    try {
      return await _bridge.preferencesOf(slot.owner);
    } on Object catch (error) {
      _warn(
        '${slot.owner.label}: its preferences could not be read '
        '(${error.runtimeType}); it reopens with those it opened with',
      );
      return slot._preferences;
    }
  }

  /// Opens a runtime for [slot] on [worker], with a bridge of its own, its
  /// kind's.
  Future<_Live> _openOn(
    JsSlotRef slot,
    JsWorkerHandle worker,
    Map<String, String> preferences,
  ) async {
    final slotId = ++_lastSlotId;
    // A bridge per physical slot: a reply to a worker that has gone is
    // dropped, and never reaches a new worker's call of the same id (C1). Its
    // holds of the run clock are this physical slot's alone.
    final bridge = _bridge.attach(
      slot.owner,
      kind: slot.kind,
      preferences: preferences,
      reply: worker.send,
      holdClock: ({required bool held}) => _holdClock(slotId, held: held),
    );
    // The slot's limit, raised or not, goes with it to every runtime it opens.
    final memoryMb = slot._memoryMb;
    final live = _Live(worker, slotId, bridge, memoryMb);
    _lives[slotId] = live;
    // Its worker holds a runtime again (plan 2D-11).
    _positions[worker.index].emptySince = null;
    try {
      final opened = await worker.open(
        OpenSlot(
          slotId,
          slot.kind,
          memoryMb: memoryMb,
          stackBytes: JsStackPolicy.maxStackBytes(),
          preferences: preferences,
          secretKeys: slot.kind == JsSlotKind.skyStream
              ? _bridge.secretsOf(slot.owner).keys
              : null,
        ),
        owner: slot.owner,
      );
      if (opened case SlotOpenFailed(:final error)) {
        // The worker's own text, about limits and runtimes: no plugin text.
        throw ExtensionFailed(slot.owner, error.message, isOurs: true);
      }
      if (opened is SlotOpened) {
        live
          ..engineVersion = opened.engineVersion
          ..engineBuild = opened.engineBuild;
      }
      return live;
    } on Object {
      _lives.remove(slotId);
      bridge.close();
      rethrow;
    }
  }

  /// Loads [source] as [namespace] in [live]'s slot: the source, from its
  /// cached bytecode or compiled in the worker, then the install script. Gives
  /// what the pool keeps to run it again.
  ///
  /// [kept] is the earlier load of this source, on a reopen: its key is reused
  /// while the engine's stamp is the same, so a reopen hashes nothing
  /// (Ruling 2D-36). A first load hashes it in an isolate of its own
  /// (Ruling 2D-53). The cache write starts after the install script and is
  /// not awaited.
  ///
  /// A load that fails for memory climbs (Rulings 2D-7, 2D-18 and 2D-39), and
  /// each attempt runs whole: the install script took the installer off
  /// `globalThis`, and the source defines it again. Each evaluation of each
  /// attempt has a load deadline of its own. A load is no scheduled call, so no
  /// timeout of the scheduler's bounds it; the climb's end at the safe maximum
  /// does.
  ///
  /// A source that was compiled, not read from the cache, is compiled again at
  /// each step when its install script ran out of memory: compiled bytes are
  /// written only once a load succeeds. That costs a few compiles on a rare
  /// path, and is accepted.
  Future<_Kept> _load(
    _Live live,
    JsSlotRef slot,
    String namespace,
    String source, {
    _Kept? kept,
  }) async {
    final cache = _cache;
    String? key;
    if (cache != null &&
        live.engineVersion > 0 &&
        live.engineBuild.isNotEmpty) {
      key = kept != null && kept.stampedAs(live)
          ? kept.key
          : await _keyOf(source, namespace, live);
      _stopIfClosed(slot);
    }
    await _retryingForMemory(
      slot,
      () => _loadAttempt(live, slot, namespace, source, cache, key),
    );
    return _Kept(source, key, live.engineVersion, live.engineBuild);
  }

  /// One attempt at a load of [source] as [namespace], under [key] in [cache]
  /// when it has one. It throws [_OutOfMemory] when the source or the install
  /// script failed for memory.
  Future<void> _loadAttempt(
    _Live live,
    JsSlotRef slot,
    String namespace,
    String source,
    JsBytecodeCache? cache,
    String? key,
  ) async {
    Uint8List? cached;
    if (cache != null && key != null) {
      try {
        cached = await cache.read(key);
      } on Object catch (error) {
        _warn(
          '${slot.owner.label}: its cache read failed (${error.runtimeType})',
        );
      }
      _stopIfClosed(slot);
    }
    final compiled = await _evaluate(
      live,
      slot,
      namespace,
      source,
      key: key,
      cached: cached,
      cache: cache,
    );
    await _evaluate(
      live,
      slot,
      namespace,
      live.bridge.installScript(namespace),
    );
    if (cache != null && key != null && compiled != null) {
      _startWrite(cache, slot, key, compiled);
    }
  }

  /// [source]'s cache key, hashed in an isolate of its own: it hashes the
  /// whole wrapped text, 11.8 ms a MB on an M1, so it never runs on the
  /// calling isolate (Ruling 2D-53). Null when that isolate fails: the load
  /// then runs its text, and caches nothing.
  Future<String?> _keyOf(String source, String namespace, _Live live) async {
    debugKeysComputed++;
    try {
      final (key, isolate) = await _hashKey(
        source: source,
        wrapperVersion: wrapperVersion,
        namespace: namespace,
        engineVersion: live.engineVersion,
        engineBuild: live.engineBuild,
      );
      debugKeyIsolate = isolate;
      return key;
    } on Object catch (error) {
      _warn('a cache key could not be made (${error.runtimeType})');
      return null;
    }
  }

  /// Starts writing [compiled] as [key]'s file, unless a write of that key is
  /// already in flight: one writer per key, so two workers' identical bytes
  /// never share the `.tmp` file. Nothing waits for it, and a failure is only
  /// warned (Ruling 2D-36).
  void _startWrite(
    JsBytecodeCache cache,
    JsSlotRef slot,
    String key,
    Uint8List compiled,
  ) {
    // A closed pool starts none, so that [close]'s drain sees every write.
    if (_closed || _writing.containsKey(key)) return;
    debugCacheWritesStarted++;
    // A sweep that is running keeps this key's files (Ruling 2D-38).
    for (final written in _sweeps) {
      written.add(key);
    }
    final write = () async {
      try {
        await _hold;
        await cache.write(key, compiled);
      } on Object catch (error) {
        _warn(
          '${slot.owner.label}: its cache write failed (${error.runtimeType})',
        );
      }
    }();
    _writing[key] = write;
    unawaited(write.whenComplete(() => _writing.remove(key)));
  }

  /// Evaluates [source] in [live]'s slot. With a [key] the worker goes
  /// through the cache: from [cached] bytes when it has them, else by compiling
  /// the text. Gives the bytes the worker compiled, for the cache, or null.
  /// Bytes the worker rejected, whose text then failed too, are removed, but
  /// not for a failure for memory (Ruling 2D-7), which throws [_OutOfMemory].
  Future<Uint8List?> _evaluate(
    _Live live,
    JsSlotRef slot,
    String namespace,
    String source, {
    String? key,
    Uint8List? cached,
    JsBytecodeCache? cache,
  }) async {
    final limitMb = _syncLimit(live, slot);
    final done = await live.worker.eval(
      EvalSource(
        ++_lastRequestId,
        live.slotId,
        namespace,
        source,
        deadlineNs: jsDeadlineIn(kLoadDeadline),
        cacheKey: key,
        bytecode: cached == null
            ? null
            : TransferableTypedData.fromList([cached]),
      ),
      owner: slot.owner,
    );
    final error = done.error;
    if (error != null) {
      final forMemory = isMemoryFailure(error, limitMb);
      if (error.kind == JsErrorKind.script &&
          !forMemory &&
          cached != null &&
          cache != null &&
          key != null) {
        // Bytes the worker rejected, and whose text failed too, are no use. A
        // timeout, a failure for memory or a kill says nothing about them.
        unawaited(cache.remove(key).catchError((Object _) {}));
      }
      if (forMemory) throw _OutOfMemory(limitMb);
      throw _failureOfError(error, slot, kLoadDeadline, limitMb);
    }
    return done.compiled?.materialize().asUint8List();
  }

  /// Takes a hold of physical slot [slotId]'s run clock when [held], or lets
  /// one go, for its bridge slot (Rulings 2E-3 and 2E-17): its handle writes
  /// the slot's run clock words, which the worker reads at its next deadline
  /// check and the wedge watch at its next look. A hold for a slot no longer
  /// open is ignored.
  void _holdClock(int slotId, {required bool held}) {
    _lives[slotId]?.worker.holdRunClock(slotId, held: held);
  }

  void _closeLive(_Live live) {
    _lives.remove(live.slotId);
    live.bridge.close();
    live.worker.closeSlot(live.slotId);
  }

  /// Takes [slot] out of the pool, closed.
  void _forget(JsSlotRef slot) {
    slot._close();
    _slots.remove(slot);
    final position = _positions[slot._position];
    position.slots.remove(slot);
    _stopIfSurplus(position);
  }

  /// Sets [live]'s kill flag (Ruling 2D-6b): whatever its runtime runs stops at
  /// its next check. Only for a runtime that is abandoned, never used again.
  void _kill(_Live live) {
    final flag = live.worker.killFlagOf(live.slotId);
    if (flag != null) QuickJsRuntime2.killAt(flag);
  }

  // -- Unload (plan 2D-11) ----------------------------------------------------

  /// Runs [work] with [slot] in use: a call from its start, or a load. The
  /// slot's idle time starts again when the last of them ends.
  Future<T> _inUse<T>(JsSlotRef slot, Future<T> Function() work) async {
    _use(slot);
    try {
      return await work();
    } finally {
      _release(slot);
    }
  }

  void _use(JsSlotRef slot) {
    slot._uses++;
    // Its worker is not idle while it is in use.
    _positions[slot._position].emptySince = null;
  }

  void _release(JsSlotRef slot) {
    if (--slot._uses > 0) return;
    slot._idleSince = _clock.now();
    _noteIdle();
  }

  /// Whether [slot] can be unloaded: loaded, with no call or load running.
  static bool _unloadable(JsSlotRef slot) =>
      !slot._closed && slot._live != null && slot._uses == 0;

  /// Whether [position]'s worker is running with no runtime, and no slot of
  /// it in use, which would bring it one (Ruling 2D-5). A worker in that state
  /// has no bridge open either: a runtime's close cancels its bridge's
  /// requests (Ruling 2D-23), so there is no HTTP to wait for.
  bool _workerIdle(_Position position) {
    final worker = position.worker;
    if (worker == null || !worker.isReady) return false;
    for (final live in _lives.values) {
      if (identical(live.worker, worker)) return false;
    }
    for (final slot in position.slots) {
      if (slot._uses > 0) return false;
    }
    return true;
  }

  /// The runtimes loaded on [position]'s worker now, opening ones included.
  int _loadedOn(_Position position) {
    final worker = position.worker;
    if (worker == null) return 0;
    return _lives.values.where((live) => identical(live.worker, worker)).length;
  }

  /// Notes what may have gone idle after a change: a worker left with no
  /// runtime starts its idle time now. Then the look is armed.
  void _noteIdle() {
    if (_closed) return;
    final now = _clock.now();
    for (final position in _positions) {
      if (_workerIdle(position)) {
        position.emptySince ??= now;
      } else {
        position.emptySince = null;
      }
    }
    _armIdle();
  }

  /// Arms the look for the moment the first idle slot or worker falls due,
  /// unless it is armed already. An armed look is due no later than that,
  /// since an idle time that starts now runs a full [idleUnload].
  ///
  /// The time is the pool's clock's, and the timer only wakes the look, which
  /// decides by the clock. A wait is never longer than [idleUnload]: a clock
  /// set back starts each idle time again. Nor is it shorter than a tenth of
  /// it, so a clock that stands still never spins the look.
  void _armIdle() {
    if (_closed || _idleTimer != null) return;
    final now = _clock.now();
    DateTime? next;
    for (final slot in _slots) {
      if (!_unloadable(slot)) continue;
      final since = slot._idleSince = _notAfter(slot._idleSince, now);
      final due = since.add(idleUnload);
      if (next == null || due.isBefore(next)) next = due;
    }
    for (final position in _positions) {
      final empty = position.emptySince;
      final worker = position.worker;
      if (empty == null || worker == null || !worker.isReady) continue;
      final since = position.emptySince = _notAfter(empty, now);
      final due = since.add(idleUnload);
      if (next == null || due.isBefore(next)) next = due;
    }
    if (next == null) return;
    final wait = next.difference(now);
    final least = _leastWait;
    _idleTimer = Timer(wait < least ? least : wait, _idleLook);
  }

  /// The look at what is idle: each slot unused for [idleUnload] is unloaded,
  /// then each worker that has held no runtime for [idleUnload] stops.
  void _idleLook() {
    _idleTimer = null;
    if (_closed) return;
    final now = _clock.now();
    for (final slot in [..._slots]) {
      if (!_unloadable(slot)) continue;
      final since = slot._idleSince = _notAfter(slot._idleSince, now);
      if (now.difference(since) < idleUnload) continue;
      _unload(slot);
      _info(
        '${slot.owner.label} was unloaded: idle for '
        '${durationText(idleUnload)}',
      );
    }
    for (final position in _positions) {
      if (!_workerIdle(position)) {
        position.emptySince = null;
        continue;
      }
      final since = position.emptySince = _notAfter(
        position.emptySince ?? now,
        now,
      );
      if (now.difference(since) < idleUnload) continue;
      _stopWorker(position);
      _info(
        '${JsWorkerHandle.nameOf(position.index)} stopped: no runtime for '
        '${durationText(idleUnload)}',
      );
    }
    _armIdle();
  }

  /// Critical pressure's one pass: every slot not in use is unloaded, then
  /// each worker left with no runtime stops.
  void _freeForPressure() {
    if (_closed) return;
    var freed = 0;
    for (final slot in [..._slots]) {
      if (!_unloadable(slot)) continue;
      _unload(slot);
      freed++;
    }
    var stopped = 0;
    for (final position in _positions) {
      if (!_workerIdle(position)) continue;
      _stopWorker(position);
      stopped++;
    }
    _info(
      'memory pressure: $freed runtime${freed == 1 ? '' : 's'} freed, '
      '$stopped worker${stopped == 1 ? '' : 's'} stopped',
    );
  }

  /// Unloads [slot]: its runtime is killed, so whatever it runs stops at once,
  /// then freed in its worker, with its bridge and the bridge's requests. The
  /// slot keeps its pin, its sources, its loads and its limit, and its next
  /// call or load reopens it through [_reopen] (Ruling 2D-40).
  void _unload(JsSlotRef slot) {
    final live = slot._live;
    if (live == null) return;
    slot._live = null;
    _kill(live);
    _closeLive(live);
  }

  /// Stops [position]'s worker, which holds no runtime: an idle stop, or a
  /// surplus one. The stop is planned, so no exit is counted, nothing is
  /// reported, and it adds no backoff. Its slots stay pinned, and the next call
  /// that needs it starts it again.
  ///
  /// A worker that stayed up [_healthyUptime] starts the crash streak again
  /// here, as an exit after that long would (Ruling 2D-31): its up time goes
  /// with it, and the next start's would not count it.
  void _stopWorker(_Position position) {
    final worker = position.worker;
    final upSince = position.upSince;
    if (upSince != null && _clock.now().difference(upSince) >= _healthyUptime) {
      position.streak = 0;
    }
    position
      ..worker = null
      ..upSince = null
      ..emptySince = null;
    if (worker != null) unawaited(worker.shutDown());
  }

  /// The shortest wait between two looks: a tenth of [idleUnload], and at
  /// least 1 ms.
  Duration get _leastWait {
    const floor = Duration(milliseconds: 1);
    final tenth = idleUnload ~/ 10;
    return tenth < floor ? floor : tenth;
  }

  /// [since], or [now] when the clock has gone back past it.
  static DateTime _notAfter(DateTime since, DateTime now) =>
      since.isAfter(now) ? now : since;

  // -- Workers ----------------------------------------------------------------

  void _addPositions(int count) {
    while (_positions.length < count) {
      _positions.add(_Position(_positions.length));
    }
  }

  /// Where a new slot of [owner] goes: the worker with the fewest slots below
  /// the limit, ties to the lowest index, skipping those at rest
  /// (Rulings 2D-5 and 2D-31).
  _Position _place(ExtensionId owner) {
    final now = _clock.now();
    _Position? best;
    for (final position in _positions.take(_limits.jsConcurrency)) {
      final resting = position.restingUntil;
      if (resting != null && now.isBefore(resting)) continue;
      if (best == null || position.slots.length < best.slots.length) {
        best = position;
      }
    }
    if (best == null) throw ExtensionCrashed(owner, 'worker');
    return best;
  }

  /// [position]'s worker, started when it is not running. A worker at rest
  /// fails at once. Calls that need it at once share one start, which first
  /// waits out what is left of the backoff (Ruling 2D-31).
  Future<JsWorkerHandle> _workerAt(_Position position, ExtensionId owner) {
    final worker = position.worker;
    if (worker != null && worker.isReady) return Future.value(worker);
    final resting = position.restingUntil;
    if (resting != null) {
      if (_clock.now().isBefore(resting)) {
        return Future.error(ExtensionCrashed(owner, 'worker'));
      }
      position.restingUntil = null;
    }
    final starting = position.starting ??= _start(position)
        .whenComplete(() => position.starting = null);
    starting.ignore();
    return starting;
  }

  Future<JsWorkerHandle> _start(_Position position) async {
    final restartAt = position.restartAt;
    if (restartAt != null) {
      final wait = restartAt.difference(_clock.now());
      if (wait > Duration.zero) await _waitUnlessClosed(wait);
    }
    if (_closed) throw const JsWorkerGone(JsWorkerEnd.stopped);
    final name = JsWorkerHandle.nameOf(position.index);
    final JsWorkerHandle worker;
    try {
      worker = await JsWorkerHandle.start(
        position.index,
        spawn: _spawn,
        grace: _grace,
        confirmation: _confirmation,
        readyTimeout: _readyTimeout,
        listener: _listener,
      );
    } on JsWorkerGone catch (failure) {
      // A start that fails counts as an exit (Ruling 2D-31).
      _exited(position);
      _warn('$name did not start (${failure.error.runtimeType})');
      _report(
        name,
        failure.error ?? StateError('$name did not start'),
        failure.stack,
      );
      rethrow;
    }
    if (_closed) {
      await worker.shutDown();
      throw const JsWorkerGone(JsWorkerEnd.stopped);
    }
    position
      ..worker = worker
      ..upSince = _clock.now()
      ..emptySince = null;
    return worker;
  }

  /// Waits [wait], or until the pool closes: [close] does not wait out a
  /// backoff.
  Future<void> _waitUnlessClosed(Duration wait) async {
    final waited = Completer<void>();
    final timer = Timer(wait, waited.complete);
    await Future.any([waited.future, _closing.future]);
    timer.cancel();
  }

  /// Stops [position]'s worker once it is above the limit and holds no slot.
  void _stopIfSurplus(_Position position) {
    if (position.index < _limits.jsConcurrency || position.slots.isNotEmpty) {
      return;
    }
    _stopWorker(position);
  }

  /// Counts an exit of [position]'s worker: it sets the backoff, or a rest
  /// after three exits within 60 s (Ruling 2D-31). A worker that stayed up
  /// 60 s starts the streak again, as a rest does.
  void _exited(_Position position) {
    final now = _clock.now();
    final upSince = position.upSince;
    position.upSince = null;
    if (upSince != null && now.difference(upSince) >= _healthyUptime) {
      position.streak = 0;
    }
    position.streak += 1;
    position.exits
      ..add(now)
      ..removeWhere((at) => now.difference(at) >= _restWindow);
    if (position.exits.length >= _exitsToRest) {
      final until = now.add(_rest);
      position
        ..restingUntil = until
        ..restartAt = until
        ..streak = 0;
      position.exits.clear();
      _warn(
        '${JsWorkerHandle.nameOf(position.index)} exited $_exitsToRest times '
        'within ${durationText(_restWindow)}; it rests '
        '${_rest.inMinutes} minutes',
      );
      return;
    }
    final step = math.min(position.streak, _backoff.length) - 1;
    position.restartAt = now.add(_backoff[step]);
  }

  void _onBridgeCall(JsWorkerHandle worker, BridgeCall call) {
    final live = _lives[call.slotId];
    if (live == null || !identical(live.worker, worker)) return;
    unawaited(live.bridge.handle(call));
  }

  /// A worker's [line]: a plugin's console line goes to the debug log, named
  /// by its package (Ruling 2D-51), and the worker's own to the log. A log
  /// that throws stops nothing, as in [_warn].
  void _onWorkerLog(JsWorkerHandle worker, WorkerLog line) {
    try {
      if (line.console) {
        final slotId = line.slotId;
        final owner = slotId == null ? null : worker.ownerOf(slotId);
        final label = owner?.label ?? 'slot $slotId';
        _debugLog?.call('${worker.name}: $label: ${line.line}');
      } else {
        _log?.call('${worker.name}: ${line.line}', warning: line.warning);
      }
    } on Object {
      // A log that throws must not stop the pool.
    }
  }

  void _onWorkerEnded(
    JsWorkerHandle worker,
    JsWorkerEnd end, {
    Object? error,
    ExtensionId? culprit,
  }) {
    final position = _positions[worker.index];
    if (identical(position.worker, worker)) position.worker = null;
    // Its slots wait to reopen there on their next call (Ruling 2D-31).
    for (final MapEntry(key: slotId, value: live) in [..._lives.entries]) {
      if (!identical(live.worker, worker)) continue;
      _lives.remove(slotId);
      live.bridge.close();
    }
    for (final slot in _slots) {
      if (identical(slot._live?.worker, worker)) slot._live = null;
    }
    _exited(position);
    if (end == JsWorkerEnd.wedged) {
      _abandoned += 1;
      _warn(
        '${worker.name} is wedged: a request had no answer '
        '${durationText(_grace)} past its deadline. It is abandoned',
      );
      _report(worker.name, StateError('${worker.name} wedged'), null);
      if (culprit != null) _countWedge(culprit);
      return;
    }
    _warn('${worker.name} exited');
    _report(worker.name, error ?? StateError('${worker.name} exited'), null);
  }

  void _onAbandonedExited(JsWorkerHandle worker) {
    if (_abandoned > 0) _abandoned -= 1;
  }

  /// Counts a wedge against [owner], whose request proved it. The second in a
  /// session refuses the package until the app restarts (Ruling 2D-29), so
  /// one plugin cannot pile up spinning threads.
  ///
  /// The row of a refused Nuvio scraper is its runtime's to ask for
  /// ([keepRefusal]): a person's test counts here as any run does, and leaves
  /// no row (6G-R2).
  void _countWedge(ExtensionId owner) {
    final count = _wedges[owner] = (_wedges[owner] ?? 0) + 1;
    if (count < _wedgesToRefuse || !_refused.add(owner)) return;
    _warn(
      '${owner.label} has wedged $count workers; it is refused until the '
      'app restarts',
    );
    // Its runtimes on other workers are killed and freed: none of its code
    // runs again (Ruling 2D-6b).
    for (final slot in _slots) {
      if (slot.owner != owner) continue;
      final live = slot._live;
      slot._live = null;
      if (live != null) {
        _kill(live);
        _closeLive(live);
      }
    }
    // A worker left with no runtime stops once idle (Ruling 2D-5).
    _noteIdle();
    if (owner.system == ExtensionSystem.nuvio) return;
    unawaited(_recordLoadFailure(owner, storedHungTwice));
  }

  /// Writes [owner]'s failure row of kind `load`, with [message]: the pool's
  /// own words, never plugin text.
  Future<void> _recordLoadFailure(
    ExtensionId owner,
    String message, {
    bool ifNone = false,
  }) async {
    _worked.remove(owner);
    try {
      await _failures.record(
        owner,
        ExtensionFailureKinds.load,
        message,
        ifNone: ifNone,
      );
    } on Object catch (error) {
      _warn('${owner.label}: its failure row failed (${error.runtimeType})');
    }
  }

  void _report(String worker, Object error, StackTrace? stack) {
    try {
      _reportError(worker, error, stack);
    } on Object catch (failure) {
      _warn('$worker: its report failed (${failure.runtimeType})');
    }
  }

  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop the pool.
    }
  }

  void _info(String line) {
    try {
      _log?.call(line);
    } on Object {
      // A log that throws must not stop the pool.
    }
  }

  static const _backoff = [
    Duration(seconds: 1),
    Duration(seconds: 5),
    Duration(seconds: 30),
  ];
  static const _healthyUptime = Duration(seconds: 60);
  static const _restWindow = Duration(seconds: 60);
  static const _exitsToRest = 3;
  static const _rest = Duration(minutes: 5);
  static const _wedgesToRefuse = 2;

  /// A heap limit's megabyte, as the worker counts it: a MiB.
  static const _bytesPerMb = 1024 * 1024;

  /// The failure row of a refused package: the pool's own words.
}

/// A slot of the pool: one plugin package's runtime (Ruling 2D-4), wherever
/// it is loaded now. The pool reopens it after its worker dies, or after an
/// unload (plan 2D-11), so the same slot serves on.
final class JsSlotRef {
  JsSlotRef._(
    this.owner,
    this.kind,
    this._preferences,
    this._hands,
    this._memoryMb,
    this._position,
    this._idleSince, {
    required this._leavesNoRow,
  });

  /// The package whose runtime this is.
  final ExtensionId owner;

  /// What the slot hosts.
  final JsSlotKind kind;

  /// Whether the slot is closed, by [JsPool.closeSlot] or [JsPool.close]. A
  /// closed slot refuses every call as [ExtensionCancelled].
  bool get isClosed => _closed;

  /// Whether the slot's runtime is loaded now. One that is not, because it was
  /// unloaded or its worker died, reopens on its next call or load.
  bool get isLoaded => _live != null;

  /// Whether a call or a load of the slot runs now, for tests.
  @visibleForTesting
  bool get debugInUse => _uses > 0;

  /// The kill flag of the slot's runtime while it is loaded, for tests.
  @visibleForTesting
  int? get debugKillFlagAddress {
    final live = _live;
    if (live == null) return null;
    return live.worker.killFlagOf(live.slotId);
  }

  /// The address of the run clock words of the slot's runtime while it is
  /// loaded, for tests (Ruling 2E-17).
  @visibleForTesting
  int? get debugRunClockAddress {
    final live = _live;
    if (live == null) return null;
    return live.worker.runClockOf(live.slotId)?.address;
  }

  /// The slot's heap limit, in MiB, for tests.
  @visibleForTesting
  int get debugMemoryMb => _memoryMb;

  /// The snapshot the slot opened with: what a reopen falls back on.
  final Map<String, String> _preferences;

  /// Whether a failure of the slot writes no row ([JsPool.openSlot]).
  final bool _leavesNoRow;

  /// How often the package's settings had changed hands then
  /// ([MainBridge.handsOf]).
  final int _hands;

  /// The slot's heap limit, in MiB: its kind's start ([JsPool._startMbOf]),
  /// or what a retry for memory raised it to (Ruling 2D-7). A reopen keeps
  /// it, after an unload too (Ruling 2D-40), and it stays until the slot
  /// closes.
  int _memoryMb;

  /// The index of the worker the slot is pinned to.
  int _position;
  bool _closed = false;

  /// The calls and loads of the slot that run now (plan 2D-11). While one
  /// runs the slot is in use: it is not unloaded, and its worker is not
  /// stopped.
  int _uses = 0;

  /// When the slot's last call or load ended, on the pool's clock: where its
  /// idle time counts from.
  DateTime _idleSince;

  /// The physical slot, while loaded on a running worker.
  _Live? _live;
  Future<_Live>? _reopening;

  /// Each source evaluated, in order, as (namespace, source): what a reopen
  /// runs again.
  final _sources = <String, _Kept>{};

  /// The namespaces' loads (plan 2D-9).
  final _loads = <String, _Load>{};

  /// What ends each wait on the slot at once when it closes.
  final _onClose = <void Function()>{};

  /// Closes the slot, and ends every wait on it.
  void _close() {
    _closed = true;
    final waits = [..._onClose];
    _onClose.clear();
    for (final end in waits) {
      end();
    }
  }

  @override
  String toString() => 'JsSlotRef(${owner.label}${_closed ? ', closed' : ''})';
}

/// The pool's workers, their slots and their calls, at one moment.
@immutable
final class JsPoolStats {
  JsPoolStats({
    required List<JsWorkerStats> positions,
    required this.openCalls,
    required this.abandonedIsolates,
    Map<ExtensionId, int> wedges = const {},
  }) : positions = List.unmodifiable(positions),
       wedges = Map.unmodifiable(wedges);

  /// Each worker place below the limit, and any above it still in use, by
  /// index.
  final List<JsWorkerStats> positions;

  /// The calls sent to a worker that wait for their answer.
  final int openCalls;

  /// The isolates abandoned as wedged that have not exited yet
  /// (Ruling 2D-29).
  final int abandonedIsolates;

  /// The wedges charged to each package this session: the package whose
  /// entry the worker was stuck in (Ruling 2D-32). Two refuse it.
  final Map<ExtensionId, int> wedges;

  /// The workers running.
  int get workers => positions.where((position) => position.running).length;

  /// The slots pinned to each worker, by index.
  List<int> get slotsPerWorker => [
    for (final position in positions) position.slots,
  ];

  @override
  String toString() =>
      'JsPoolStats($workers workers, slots $slotsPerWorker, '
      '$openCalls open calls, $abandonedIsolates abandoned)';
}

/// One worker place of the pool.
@immutable
final class JsWorkerStats {
  const JsWorkerStats({
    required this.index,
    required this.running,
    required this.slots,
    this.loaded = 0,
    this.restartAt,
    this.restingUntil,
  });

  /// Its index: the worker is `js-worker-<index>`.
  final int index;

  /// Whether its worker is running.
  final bool running;

  /// The slots pinned to it, loaded or waiting to reopen.
  final int slots;

  /// The runtimes its worker holds now, opening ones included (plan 2D-11).
  final int loaded;

  /// The time before which its worker does not restart after its last exit,
  /// on the pool's clock (Ruling 2D-31).
  final DateTime? restartAt;

  /// When set and still ahead, it is at rest: nothing starts or opens on it
  /// until then.
  final DateTime? restingUntil;

  @override
  String toString() =>
      'JsWorkerStats(js-worker-$index, ${running ? 'running' : 'stopped'}, '
      '$slots slots, $loaded loaded)';
}

/// A slot's runtime on one worker: the worker, its slot id there, and the
/// bridge that answers it.
final class _Live {
  _Live(this.worker, this.slotId, this.bridge, this.memoryMb);

  final JsWorkerHandle worker;
  final int slotId;
  final BridgeSlot bridge;

  /// The heap limit its runtime has, in MiB: the one it opened with, or the
  /// last `RaiseLimit` sent to it.
  int memoryMb;

  /// QuickJS's bytecode version, from the worker's compile; 0 when unknown.
  int engineVersion = 0;

  /// The engine's own version string; empty when unknown.
  String engineBuild = '';
}

/// A call's deadlines, on [jsMonotonicNow]'s clock, which every attempt of the
/// call carries (Ruling 2E-17): [ns], its budget from its start, which the
/// time its slot's run clock is held while it is open moves later, and
/// [hardNs], the scheduler's timeout, which nothing moves.
final class _CallDeadline {
  _CallDeadline(this.ns, {required this.hardNs});

  final int ns;
  final int hardNs;

  /// The run clock words the call's last attempt ran under, and how long
  /// that clock had been held when the call started on it.
  RunClockWords? _clock;
  int _heldAtStartNs = 0;

  /// How long [clock], the run clock of the physical slot an attempt is sent
  /// to, had been held when the call started on it: read at the call's first
  /// attempt on that runtime, and kept for its later attempts there, so a
  /// retry in place keeps every hold since the call began. A runtime the call
  /// meets for the first time, as one reopened under a climb, is read as it
  /// stands.
  ///
  /// No held time is ever carried from one runtime to another: a clock is
  /// held only by a `nuvio` slot's bridge, and a `nuvio` call never runs
  /// again, in place or on a reopened runtime (Ruling 2E-81), while a
  /// `skyStream` slot, which climbs, never holds its clock.
  int heldAtStartOn(RunClockWords? clock) {
    if (identical(clock, _clock)) return _heldAtStartNs;
    _clock = clock;
    _heldAtStartNs = clock == null ? 0 : clock.heldNs(jsMonotonicNow());
    return _heldAtStartNs;
  }
}

const _nsPerMicrosecond = 1000;

/// A source the pool keeps to run again, with the cache key it computed and the
/// engine stamp that key holds for (Ruling 2D-36).
final class _Kept {
  _Kept(this.source, this.key, this.engineVersion, this.engineBuild);

  final String source;
  final String? key;
  final int engineVersion;
  final String engineBuild;

  bool stampedAs(_Live live) =>
      key != null &&
      engineVersion == live.engineVersion &&
      engineBuild == live.engineBuild;
}

/// One namespace's load: the source it ran, and its future.
final class _Load {
  _Load(this.source);

  final String source;
  late final Future<void> done;

  /// Whether it ended well. Calls no longer wait for it.
  bool succeeded = false;
}

/// A worker place: its worker, its slots, and its exits.
final class _Position {
  _Position(this.index);

  final int index;
  JsWorkerHandle? worker;

  /// The start in progress, which calls that need the worker share.
  Future<JsWorkerHandle>? starting;
  final slots = <JsSlotRef>{};

  /// The exits in a row; a worker up 60 s, or a rest, starts it again.
  int streak = 0;

  /// The times of the exits within the last 60 s.
  final exits = <DateTime>[];
  DateTime? upSince;
  DateTime? restartAt;
  DateTime? restingUntil;

  /// Since when, on the pool's clock, its running worker has held no runtime,
  /// with no slot of it in use (Ruling 2D-5); null when that does not hold.
  DateTime? emptySince;
}

/// [JsBytecodeCache.keyOf] in an isolate of its own (Ruling 2D-53), with the
/// debug name of the isolate it ran in, for tests. Top level, so the closure
/// sent to that isolate holds these values and nothing of the pool's.
Future<(String, String?)> _hashKey({
  required String source,
  required int wrapperVersion,
  required String namespace,
  required int engineVersion,
  required String engineBuild,
}) => runExtensionWorker(
  () => (
    JsBytecodeCache.keyOf(
      source: source,
      wrapperVersion: wrapperVersion,
      namespace: namespace,
      engineVersion: engineVersion,
      engineBuild: engineBuild,
    ),
    Isolate.current.debugName,
  ),
  debugName: 'js-cache-key',
);

/// A call's scope was cancelled, by the caller or by the timeout.
final class _Stopped implements Exception {
  const _Stopped();
}

/// An attempt that failed for memory under a limit of [limitMb], which
/// [JsPool._retryingForMemory] answers with a raise and a further attempt, up
/// to the safe maximum (Rulings 2D-7 and 2D-39). It never leaves the pool.
final class _OutOfMemory implements Exception {
  const _OutOfMemory(this.limitMb);

  final int limitMb;
}

/// What the pool hears from its workers.
final class _Listener implements JsWorkerListener {
  _Listener(this._pool);

  final JsPool _pool;

  @override
  void bridgeCall(JsWorkerHandle worker, BridgeCall call) =>
      _pool._onBridgeCall(worker, call);

  @override
  void workerLog(JsWorkerHandle worker, WorkerLog line) =>
      _pool._onWorkerLog(worker, line);

  @override
  void workerEnded(
    JsWorkerHandle worker,
    JsWorkerEnd end, {
    Object? error,
    ExtensionId? culprit,
  }) => _pool._onWorkerEnded(worker, end, error: error, culprit: culprit);

  @override
  void abandonedExited(JsWorkerHandle worker) =>
      _pool._onAbandonedExited(worker);
}
