import 'dart:collection' show UnmodifiableMapView;
import 'dart:convert';
import 'dart:ffi';
import 'dart:io' show sleep;
import 'dart:isolate' show TransferableTypedData;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_js_ng/flutter_js.dart'
    show HandlePromises, JavascriptRuntime, JsEvalResult, QuickJsRuntime2;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show redactAndCut;

import '../../nuvio/worker/nuvio_channels.dart';
import '../../nuvio/worker/nuvio_polyfill_js.dart';
import '../../skystream/skystream_secrets.dart';
import '../entry_words.dart';
import '../protocol.dart';
import '../run_clock.dart';
import '../stack_policy.dart';
import 'forwarded_bridge.dart';
import 'local_bridge.dart';
import 'polyfill_js.dart';

/// Channels every slot of this isolate registers after its own, for tests
/// only: the pool's test gives a handler that spins in Dart, as the handler of
/// a wedged worker does (plan 2D-8). Its worker entry sets it before it calls
/// `jsWorkerMain`.
@visibleForTesting
Map<String, Object? Function(Object? args)>? debugExtraChannels;

/// For tests only: told the id of each slot whose runtime this isolate frees.
/// A worker's test entry sets it before it calls `jsWorkerMain`, as it sets
/// [debugExtraChannels], to see which runtimes an abandoned worker freed
/// before its kill landed (Ruling 2D-29).
@visibleForTesting
void Function(int slotId)? debugSlotFreed;

/// For tests only: handed the channel host of each `nuvio` slot this isolate
/// opens, after the kind's own channels, so a test's worker can register a
/// channel that reaches the host (Ruling 2E-2). Its worker entry sets it
/// before it calls `jsWorkerMain`, as it sets [debugExtraChannels].
@visibleForTesting
void Function(NuvioChannelHost host)? debugNuvioHost;

/// For tests only: called with the instant a slot of this isolate read its
/// run clock and found a call past its deadline, before it waits to read the
/// clock again (Ruling 2E-20). A test writes there what the pool's write
/// would land as in that time.
@visibleForTesting
void Function(int firstReadNs)? debugRunClockConfirming;

/// One runtime slot in a JS worker: a QuickJS runtime of its own, with its own
/// heap limit, stack limit, deadline, run clock and kill flag (Rulings 2D-4,
/// 2D-16 and 2E-3).
///
/// The slot's life:
/// - **Open.** [JsSlot.open] checks the limits, then builds the runtime as
///   v2's realm was built, with flutter_js_ng's promise helpers. It keeps only
///   its own channels: the `cb` channel, its kind's, and none of
///   flutter_js_ng's. It then evaluates its kind's scripts in order: for
///   `skyStream` v2's, the lockdown last. A failed open is answered, and never
///   ends the worker (Ruling 2D-20).
/// - **Its kind** (Ruling 2E-2) names its scripts and its channels: for
///   `skyStream`, SkyStream's local and forwarded channels; for `nuvio`, the
///   Nuvio channels (`registerNuvioChannels`) and the forwarded `nuvio_fetch`
///   and `nuvio_cf_solve`.
/// - **Entries.** Each load, call and pump arms the runtime's deadline first
///   and clears it after (Ruling 2D-6). A deadline is an instant on
///   [jsMonotonicNow]'s clock, the pool's own (Ruling 2D-30), so a load or a
///   call read after its instant is answered timed out and never runs. An
///   entry that fails is mapped like this:
///   - QuickJS's `interrupted` is [JsErrorKind.timedOut], or
///     [JsErrorKind.killed] when the kill flag is set;
///   - its `out of memory` is [JsErrorKind.outOfMemory];
///   - anything else is [JsErrorKind.script].
///
///   Every error from a live runtime carries the bytes it held (Ruling 2D-7).
///
///   Each entry is published in the worker's entry words while it runs: the
///   slot's id and the entry's deadline (Ruling 2D-32). So is the job pump's
///   run, and the work of the local bridge's timers, which runs Dart for the
///   slot outside its runtime.
/// - **Calls.** A call stays open after its entry until the export answers,
///   through `cb`, by returning a value or by returning a promise. If it has
///   not answered by its deadline, the job pump answers it timed out.
/// - **The run clock** (Rulings 2E-3 and 2E-17) starts when the slot opens,
///   and stops while the slot's bridge slot holds it. It lives in two native
///   words that the slot allocates and the pool alone writes
///   (`RunClockWords`), which the slot reads at every deadline check, every
///   entry it publishes and every tick. A call's deadline moves later by the
///   time the clock is held while the call is open, and the entries' with
///   it, but never past the call's hard deadline. A `nuvio` slot's [tick]
///   hands the clock's time to its scraper's timers.
///
///   Once the clock has been held, a call ends for time only when a second
///   read of the clock, at least 1 ms after the one that found it past its
///   deadline, finds it past too (Ruling 2E-20). The pool's two writes of a
///   release can be seen in the wrong order for a moment, which counts the
///   hold short; by the second read both are seen. A clock never held cannot
///   be read so, and its calls end on one read, with no wait, as a SkyStream
///   slot's always do (Ruling 2E-21).
/// - **Parsers** (Ruling 2D-42). A call that carries a parser keeps its answer
///   until the entry that produced it has returned. The parser then runs on
///   it in an entry of its own, published as this slot's with the call's
///   deadline, so a parse that never ends is blamed on the slot. What it makes
///   is the answer. A parser that throws answers a script error that names the
///   export and the error's type only. A keyed parse (plan 3E, Ruling 3E-17)
///   is a parser in all of this, run on the answer with the call's key.
/// - **Kill.** The flag is read before every entry, since a short entry may
///   never reach an interrupt check, and after every entry. Once it is set,
///   the slot closes: its waiting calls are answered [JsErrorKind.killed], its
///   runtime is freed, and every later request is answered killed too. A slot
///   that closes on its flag tells its worker, which then closes every other
///   slot whose flag is set, in the same event (Ruling 2D-29).
/// - **The bridge.** The worker answers some channels itself (`LocalBridge`,
///   plan 2D-6). The rest go to the main isolate as [BridgeCall]s
///   (`ForwardedBridge`, plan 2D-7), and [reply] settles each one's promise
///   with the [BridgeReply] that comes back.
final class JsSlot {
  JsSlot._(
    this.slotId,
    this.kind,
    this._runtime,
    this._emit,
    this._nextBridgeId,
    this._entryWords,
    this._onKilled,
    Map<String, String> preferences,
    this._secretKeys,
  ) : killFlagAddress = _runtime.killFlagAddress,
      preferences = {...preferences},
      _openedNs = jsMonotonicNow(),
      // Holds count from the worker's base, which the pool knows; a slot
      // alone has no writer, and counts from its own open.
      _clock = RunClockWords.allocate(
        baseNs: _entryWords?.baseNs ?? jsMonotonicNow(),
      );

  /// Opens the slot [request] asks for, and answers the pool with [SlotOpened]
  /// or [SlotOpenFailed] (Ruling 2D-20). It returns the slot, or null when it
  /// did not open. It never throws, so a failed open cannot end the worker
  /// and the other slots it holds.
  ///
  /// The limits are checked first:
  /// - **The stack** must be in (0, [JsStackPolicy.maxStackBytes]]. For a
  ///   stack of 0, QuickJS would keep its own 1 MiB, more than a worker thread
  ///   can spare (Ruling 2D-8).
  /// - **The heap** must be above 0 MiB.
  ///
  /// A runtime that cannot be built, that has no kill flag, or that cannot be
  /// set up fails the open too, and is freed when it exists.
  ///
  /// [emit] sends events to the pool. [nextBridgeId] numbers the slot's bridge
  /// calls: the worker shares one among its slots, so that a [BridgeReply]
  /// finds the one slot that waits for it. A slot alone numbers its own.
  /// [entryWords] are the worker's, where the slot publishes the entry it
  /// runs; a slot alone publishes none. [onKilled] is told when the slot has
  /// closed on its kill flag: the worker then closes the other slots killed
  /// with it (Ruling 2D-29). [newRuntime] stands in for flutter_js_ng's
  /// constructor in tests.
  static JsSlot? open(
    OpenSlot request, {
    required void Function(JsEvent event) emit,
    int Function()? nextBridgeId,
    JsEntryWords? entryWords,
    void Function()? onKilled,
    QuickJsRuntime2 Function(OpenSlot request)? newRuntime,
  }) {
    final id = request.slotId;
    void fail(String why) => emit(
      SlotOpenFailed(
        id,
        JsCallError(JsErrorKind.script, 'slot $id did not open: $why'),
      ),
    );
    final refusal = _refusal(request);
    if (refusal != null) {
      fail(refusal);
      return null;
    }
    final QuickJsRuntime2 runtime;
    try {
      runtime = (newRuntime ?? _newRuntime)(request);
    } on Object catch (error) {
      fail('its runtime could not be built (${_cut('$error')})');
      return null;
    }
    var lastBridgeId = 0;
    final slot = JsSlot._(
      id,
      request.kind,
      runtime,
      emit,
      nextBridgeId ?? () => ++lastBridgeId,
      entryWords,
      onKilled,
      request.preferences,
      request.secretKeys,
    );
    if (slot.killFlagAddress == 0) {
      slot.close('slot $id did not open');
      fail('its runtime has no kill flag');
      return null;
    }
    try {
      slot._setUp();
    } on Object catch (error) {
      slot.close('slot $id did not open');
      fail('it could not be set up (${_cut('$error')})');
      return null;
    }
    emit(
      SlotOpened(
        id,
        slot.killFlagAddress,
        runClockAddress: slot._clock.address,
        engineVersion: _engineVersion ?? 0,
        engineBuild: _engineBuild,
      ),
    );
    return slot;
  }

  /// Why [request]'s limits are refused, or null when they are in range.
  static String? _refusal(OpenSlot request) {
    final maxStack = JsStackPolicy.maxStackBytes();
    if (request.stackBytes <= 0 || request.stackBytes > maxStack) {
      return 'a stack of ${request.stackBytes} bytes is outside '
          '(0, $maxStack]';
    }
    if (request.memoryMb <= 0) {
      return 'a heap limit of ${request.memoryMb} MiB is not above 0';
    }
    return null;
  }

  final int slotId;
  final JsSlotKind kind;

  /// The address of the runtime's kill flag, for `QuickJsRuntime2.killAt`
  /// from any isolate. It stays valid after the runtime is freed.
  final int killFlagAddress;

  /// The package's preference snapshot (Ruling 2D-12). The preference channels
  /// read and write it.
  final Map<String, String> preferences;

  final QuickJsRuntime2 _runtime;
  final void Function(JsEvent event) _emit;
  final int Function() _nextBridgeId;
  final JsEntryWords? _entryWords;
  final void Function()? _onKilled;

  /// The open calls by id. A cancelled call stays until its deadline.
  final _calls = <int, _Call>{};

  /// The calls answered in the entry that runs now, or ran last, whose answer
  /// waits for its parser (Ruling 2D-42), in the order they answered. Each is
  /// still open in [_calls] until [_parseAnswers] takes it.
  final _toParse = <_Call>[];
  bool _closed = false;

  /// How many times each of these happened in this isolate, which is one
  /// worker, for tests only (plan 2D-9): sources compiled, cached sources evaluated
  /// as text (the fallback), bytecode evaluated, and polyfill scripts compiled.
  @visibleForTesting
  static int debugCompiles = 0;
  @visibleForTesting
  static int debugTextEvals = 0;
  @visibleForTesting
  static int debugBytecodeEvals = 0;
  @visibleForTesting
  static int debugPolyfillCompiles = 0;
  @visibleForTesting
  static int debugPolyfillTextEvals = 0;
  @visibleForTesting
  static int debugPolyfillBytecodeEvals = 0;

  /// For tests: how many of the next polyfill compiles fail, as an
  /// out-of-memory compile would.
  @visibleForTesting
  static int debugFailPolyfillCompiles = 0;

  /// Stands in for the engine's version string in tests (Ruling 2D-37).
  @visibleForTesting
  static String? debugEngineBuild;

  /// The engine's own version string, read once per isolate.
  static String get _engineBuild =>
      debugEngineBuild ?? (_engineBuildRead ??= _readEngineBuild());
  static String? _engineBuildRead;

  static String _readEngineBuild() {
    try {
      return QuickJsRuntime2.engineVersion();
    } on Object {
      return '';
    }
  }

  /// The worker's compiled polyfill scripts, by kind and name: compiled once
  /// per isolate (Ruling 2D-10).
  ///
  /// A script that did not compile is kept as null, so that it is not compiled
  /// again at every slot open.
  static final _polyfill = <String, Uint8List?>{};

  /// QuickJS's bytecode version: the first byte of any compile.
  static int? _engineVersion;

  /// The channels the worker answers itself (plan 2D-6). Its log lines are
  /// the plugin's console, for the pool's debug log (Ruling 2D-51).
  late final LocalBridge _bridge = LocalBridge(
    log: (line) => _emit(WorkerLog(line, console: true, slotId: slotId)),
    evaluate: _evalLocal,
    around: _asEntry,
    scrub: _secrets?.scrub,
  );

  /// What the pool knew of the settings of the plugin as the slot opened.
  final SkyStreamSecretKeys? _secretKeys;

  /// The passwords among a `skyStream` slot's preferences, which its script
  /// can write to the console (6D-R5). Null for a `nuvio` slot, whose channel
  /// brings its run's own scrub.
  late final SkyStreamSecrets? _secrets = kind == JsSlotKind.skyStream
      ? (SkyStreamSecrets(_secretKeys)..noteAll(preferences))
      : null;

  /// The channels the main isolate answers (plan 2D-7): its kind's.
  late final ForwardedBridge _forwarded = ForwardedBridge(
    slotId: slotId,
    kind: kind,
    preferences: preferences,
    nextBridgeId: _nextBridgeId,
    emit: _emit,
    evaluate: _evalLocal,
    stored: _secrets?.note,
  );

  /// When the slot opened: where its run clock's time counts from.
  final int _openedNs;

  /// The slot's run clock (Rulings 2E-3 and 2E-17): two native words that
  /// only the pool writes, and that the slot reads at every deadline check,
  /// every entry and every tick. They are never freed, so a write the pool
  /// makes after the slot closes lands in memory that is still the slot's.
  final RunClockWords _clock;

  /// Whether the slot's runtime is freed: closed, or killed.
  bool get isClosed => _closed;

  /// Whether a call that is not cancelled waits for its answer.
  bool get isWaiting =>
      !_closed && _calls.values.any((call) => !call.cancelled);

  /// Evaluates the source of [request], and answers with [EvalDone]. A load
  /// read after its deadline is answered timed out and never runs.
  ///
  /// With a cache key (Ruling 2D-10):
  /// - **Bytes given.** They are evaluated. They are trusted: the pool read
  ///   them from a file that carried this key. If they fail to run as
  ///   bytecode, the text is compiled and run instead, and its bytes are
  ///   answered for the pool to rewrite. A timeout, an out-of-memory or a kill
  ///   is never retried.
  /// - **No bytes.** The text is compiled once and the compiled bytes are
  ///   evaluated, so nothing is parsed twice. They are answered when the load
  ///   succeeded.
  ///
  /// A text that does not compile is evaluated as text, for QuickJS's own
  /// error.
  void eval(EvalSource request) {
    if (_refused()) {
      _emit(EvalDone(request.requestId, error: _killed));
      return;
    }
    if (request.deadlineNs <= jsMonotonicNow()) {
      _emit(EvalDone(request.requestId, error: _lateError()));
      return;
    }
    final deadline = request.deadlineNs;
    if (request.cacheKey == null) {
      _emit(EvalDone(request.requestId, error: _evalText(request, deadline)));
      return;
    }
    final cached = request.bytecode?.materialize().asUint8List();
    if (cached != null) {
      debugBytecodeEvals++;
      final error = _enter(deadline, () => _runtime.evalBytes(cached));
      if (error == null || error.kind != JsErrorKind.script) {
        _emit(EvalDone(request.requestId, error: error));
        return;
      }
      // The bytes failed to run: they were stale or damaged.
    }
    final compiled = _compile(request.source, deadline);
    if (compiled == null) {
      _emit(EvalDone(request.requestId, error: _evalText(request, deadline)));
      return;
    }
    debugBytecodeEvals++;
    final error = _enter(deadline, () => _runtime.evalBytes(compiled));
    _emit(
      EvalDone(
        request.requestId,
        error: error,
        compiled: error == null
            ? TransferableTypedData.fromList([compiled])
            : null,
      ),
    );
  }

  JsCallError? _evalText(EvalSource request, int deadline) {
    if (request.cacheKey != null) debugTextEvals++;
    return _enter(deadline, () => _runtime.evaluate(request.source));
  }

  /// Compiles [source] without running it, as an entry of this slot. Null when
  /// it does not compile, or the runtime cannot.
  Uint8List? _compile(String source, int deadlineNs) {
    debugCompiles++;
    try {
      return _published(deadlineNs, () => _runtime.compileToBytes(source));
    } on Object {
      return null;
    }
  }

  /// Calls the export [request] names, and answers with [CallDone]: now when
  /// the call fails or answers at once, or later through `cb`, the job pump or
  /// its deadline. A call read after its deadline is answered timed out and
  /// never runs: the pool has given up on it.
  void invoke(InvokeExport request) {
    if (_refused()) {
      _emit(CallDone(request.callId, error: _killed));
      return;
    }
    final id = request.callId;
    final call = _Call(
      id,
      request.deadlineNs,
      hardDeadlineNs: request.hardDeadlineNs ?? request.deadlineNs,
      heldAtStartNs: request.heldAtStartNs,
      export: request.export,
      parse: request.parse,
      keyedParse: request.keyedParse,
      parseKey: request.parseKey,
    );
    // Its deadline as the run clock has moved it (Ruling 2E-17): a call sent
    // again while its slot is held, after the deadline it started with, is
    // still in time. One that looks late is so only on a second read
    // (Ruling 2E-20).
    var now = jsMonotonicNow();
    var deadlineNs = _deadlineOf(call, _clock.heldNs(now));
    if (deadlineNs <= now && _clock.wasHeld) {
      now = _readAgainAfter(now);
      deadlineNs = _deadlineOf(call, _clock.heldNs(now));
    }
    if (deadlineNs <= now) {
      _emit(CallDone(id, error: _lateError()));
      return;
    }
    final enteredNs = now;
    _calls[id] = call;
    final error = _enter(
      deadlineNs,
      () => _runtime.evaluate(_invocation(request)),
    );
    // A call that answered before its entry failed keeps its answer. One
    // whose entry ran out its time ends only once a second read of the run
    // clock confirms the deadline the entry ran under (Ruling 2E-20); else it
    // stays open, to answer or to time out later.
    if (error != null &&
        _calls[id]?.answered == false &&
        (error.kind != JsErrorKind.timedOut ||
            _pastOnReadAgain(call, enteredNs))) {
      _calls.remove(id);
      _emit(CallDone(id, error: error));
    }
    _parseAnswers();
  }

  /// Answers this slot's calls past their deadline [JsErrorKind.timedOut]. The
  /// worker runs it before it handles each message (Ruling 2D-32), between
  /// the pump's ticks.
  void expireOverdue() {
    if (_refused()) return;
    _expire();
  }

  /// Drops the answer of call [callId]. Its deadline still bounds this slot's
  /// jobs until it passes (Ruling 2D-6). Whether the call was open here.
  bool cancel(int callId) {
    final call = _calls[callId];
    if (call == null) return false;
    call.cancelled = true;
    return true;
  }

  /// Settles the plugin's promise for the forwarded call [reply] answers.
  /// Whether this slot made that call and was still waiting for it: the
  /// worker asks each slot in turn. A slot whose kill flag was set takes the
  /// reply and drops it as it closes, and a closed slot takes none.
  bool reply(BridgeReply reply) {
    if (_closed || !_forwarded.isWaiting(reply.bridgeId)) return false;
    if (_refused()) return true;
    return _forwarded.answer(reply);
  }

  /// The bytes the runtime holds now: QuickJS's own count of its heap
  /// (Ruling 2D-50). Null once the slot is closed or killed.
  int? readUsedBytes() => _refused() ? null : _runtime.memoryUsedBytes;

  /// Sets the heap limit to [memoryMb] MiB, in place (Ruling 2D-7).
  void raiseLimit(int memoryMb) {
    if (_refused()) return;
    if (memoryMb <= 0) {
      _emit(
        WorkerLog(
          'slot $slotId: ignored a heap limit of $memoryMb MiB',
          warning: true,
        ),
      );
      return;
    }
    _runtime.setMemoryLimit(memoryMb * _mib);
  }

  /// The tick of the slot's kind (Ruling 2E-3): for a `nuvio` slot with a
  /// call waiting and its run clock running, `globalThis.__nuvio_tick(<run
  /// clock ms>)`, which runs the scraper's timers that are due. The run
  /// clock's time is the time since the slot opened, less the time it was
  /// held. The worker's pump calls it every 32 ms. It is an entry of the slot
  /// under its earliest call's deadline, and what it throws is dropped, as a
  /// failed job's error is. A `skyStream` slot has none: its timers are the
  /// local bridge's.
  void tick() {
    if (!_ticks(kind) || _refused() || _clock.isHeld) return;
    _expire();
    if (!isWaiting) return;
    final deadlineNs = _earliestDeadline();
    if (deadlineNs == null) return;
    final now = jsMonotonicNow();
    final runMs = (now - _openedNs - _clock.heldNs(now)) ~/ _nsPerMs;
    _enter(
      deadlineNs,
      () => _runtime.evaluate(
        'if (typeof globalThis.__nuvio_tick === "function") '
        'globalThis.__nuvio_tick($runMs);',
      ),
    );
    _parseAnswers();
  }

  /// Runs pending jobs [times] times. Each run is under the earliest deadline
  /// of this slot's calls, or [kOutsideCallDeadline] from now when none is
  /// open (Ruling 2D-52). Calls past their deadline are answered timed out
  /// before each run and after the last.
  void pump(int times) {
    if (_refused()) return;
    try {
      for (var i = 0; i < times; i++) {
        _expire();
        // The earliest deadline bounds every job, whichever call it serves,
        // because QuickJS jobs carry no call identity. So a job cut at an
        // earlier call's deadline is lost to the call that owned it, which
        // then answers at its own deadline. That is rare, and stays within one
        // package (Ruling 2D-6; accepted in 2D-5's review).
        final deadlineNs =
            _earliestDeadline() ?? jsDeadlineIn(kOutsideCallDeadline);
        _runtime.setDeadlineAt(deadlineNs);
        // flutter_js_ng runs jobs until none is left, and stops at one that
        // fails. Its error, such as a deadline's interrupt, goes to
        // onJobError, which drops it: the deadline check above and after
        // answers for it.
        _published(deadlineNs, _runtime.executePendingJob);
        if (_refused()) return;
      }
    } finally {
      if (!_closed) _runtime.setDeadline(null);
    }
    _parseAnswers();
    _expire();
  }

  /// Closes the slot and frees its runtime. Each call still waiting is answered
  /// [JsErrorKind.killed], with [reason] as the message.
  void close(String reason) {
    if (_closed) return;
    _closed = true;
    // A call whose answer waits for its parser is still waiting.
    final waiting = [
      for (final call in _calls.values)
        if (!call.cancelled) call.id,
    ];
    _calls.clear();
    _toParse.clear();
    // Before the runtime goes: no timer of the bridge may fire after it, and
    // no answer from the main isolate may be evaluated in it.
    _bridge.close();
    _forwarded.close();
    for (final id in waiting) {
      _emit(CallDone(id, error: JsCallError(JsErrorKind.killed, reason)));
    }
    try {
      _runtime.dispose();
      debugSlotFreed?.call(slotId);
    } on Object catch (error) {
      _emit(
        WorkerLog(
          'slot $slotId: freeing its runtime failed (${error.runtimeType})',
          warning: true,
        ),
      );
    }
  }

  /// Closes the slot when its kill flag is set, as every entry would. Whether
  /// the slot is closed now. The worker asks each slot when one has closed on
  /// its flag (Ruling 2D-29).
  bool closeIfKilled() => _refused();

  void _setUp() {
    // flutter_js_ng's init registers two channels of its own on every runtime.
    // `ConsoleLog` prints what a script sends. `SetTimeout` starts a Dart
    // timer that evaluates a script's callback outside every entry: with no
    // deadline, keeping the isolate alive, and after close building a new
    // engine. A slot keeps only the channels it registers itself (the 2D-5
    // review's Important 1). The globals stay, so what a plugin sees does not
    // change.
    JavascriptRuntime.channelFunctionsRegistered[_runtime.getEngineInstanceId()]
        ?.clear();
    _runtime.onMessage('js_dispatch_callback', _answer);
    // The worker's own channels (2D-6), then the ones it forwards to the main
    // isolate (2D-7), each as the slot's kind names them (Ruling 2E-2). The
    // bridges' rules: no handler returns a Future, and every script they
    // evaluate goes through [_evalLocal], an entry that checks [_refused]
    // first. [close] cancels the local bridge's timers and forgets the
    // forwarded calls still waiting.
    switch (kind) {
      case JsSlotKind.skyStream:
        _bridge.register(_runtime.onMessage);
      case JsSlotKind.nuvio:
        final host = _NuvioHost(this);
        registerNuvioChannels(host);
        debugNuvioHost?.call(host);
    }
    _forwarded.register(_runtime.onMessage);
    // Test channels last, after every channel of the slot's own.
    debugExtraChannels?.forEach(_runtime.onMessage);
    for (final (name, script) in _scriptsOf(kind)) {
      // The compile is inside the entry, so it runs under the deadline and
      // the worker's entry words.
      final error = _enter(
        jsDeadlineIn(kLoadDeadline),
        () => _polyfillRun(name, script),
      );
      if (error == null) continue;
      _emit(
        WorkerLog(
          'slot $slotId: its $name script failed: '
          '${redactAndCut(error.message, max: 300)}',
          warning: true,
        ),
      );
    }
    _readEngineVersion();
  }

  /// Runs one of the kind's scripts from the worker's compiled copy, which the
  /// first slot to need it makes and every later slot of the worker reuses
  /// (Ruling 2D-10). The first compile also gives the engine's bytecode
  /// version. A script that does not compile runs as text. It is called inside
  /// an entry, so the compile too runs under its deadline.
  JsEvalResult _polyfillRun(String name, String script) {
    final key = '${kind.name}/$name';
    if (!_polyfill.containsKey(key)) {
      debugPolyfillCompiles++;
      Uint8List? bytes;
      try {
        if (debugFailPolyfillCompiles > 0) {
          debugFailPolyfillCompiles--;
          throw StateError('a compile that failed');
        }
        bytes = _runtime.compileToBytes(script);
      } on Object {
        bytes = null;
      }
      _polyfill[key] = bytes;
      if (bytes != null) _engineVersion ??= bytes.first;
    }
    final compiled = _polyfill[key];
    if (compiled == null) {
      debugPolyfillTextEvals++;
      return _runtime.evaluate(script);
    }
    debugPolyfillBytecodeEvals++;
    return _runtime.evalBytes(compiled);
  }

  /// Reads the engine's bytecode version from a compile of a one-token script,
  /// when no polyfill script compiled: otherwise a worker whose first slot
  /// could not compile one would report 0 for every slot, and cache nothing.
  void _readEngineVersion() {
    if (_engineVersion != null) return;
    try {
      final bytes = _published(
        jsDeadlineIn(kLoadDeadline),
        () => _runtime.compileToBytes('0'),
      );
      if (bytes != null && bytes.isNotEmpty) _engineVersion = bytes.first;
    } on Object {
      // The version stays unknown: this slot's loads run as text.
    }
  }

  /// Evaluates [script] for the bridge: a timer's callback, or the answer of an
  /// asynchronous channel. It runs in an entry of its own, after [_refused], so
  /// it never runs on a closed runtime or without a deadline. The deadline is
  /// [_bridgeDeadline]. A failure is logged by kind only: its text is the
  /// plugin's.
  void _evalLocal(String script) {
    if (_refused()) return;
    final error = _enter(_bridgeDeadline(), () => _runtime.evaluate(script));
    // A timer's callback can answer a call, through `cb`.
    _parseAnswers();
    if (error == null || error.kind == JsErrorKind.killed) return;
    _emit(
      WorkerLog(
        'slot $slotId: a timer or an answer failed (${error.kind.name})',
        warning: true,
      ),
    );
  }

  /// The deadline of the bridge's own work: the earliest of the open calls,
  /// as the job pump's is, or [kOutsideCallDeadline] from now when none is
  /// open (Ruling 2D-52), and never less than [_minBudget] away.
  int _bridgeDeadline() {
    final soonest = jsDeadlineIn(_minBudget);
    final deadline = _earliestDeadline() ?? jsDeadlineIn(kOutsideCallDeadline);
    return deadline < soonest ? soonest : deadline;
  }

  /// Runs the local bridge's timer [work], which runs Dart for this slot and
  /// may evaluate in its runtime, as an entry of this slot in the worker's
  /// entry words (Ruling 2D-32): a parse that never ends is this slot's. A
  /// kill that came while it ran closes the slot after it (Ruling 2D-29).
  void _asEntry(void Function() work) {
    try {
      _published(_bridgeDeadline(), work);
    } finally {
      _refused();
    }
  }

  /// Runs [run] with the worker's entry words naming this slot and
  /// [deadlineNs], and restores what they held after.
  T _published<T>(int deadlineNs, T Function() run) {
    final words = _entryWords;
    if (words == null) return run();
    final previous = words.enter(slotId, deadlineNs);
    try {
      return run();
    } finally {
      words.restore(previous);
    }
  }

  /// The `cb` path. The polyfill's `executeCallback` sends a call's answer here
  /// as `{callbackId, result, error}`. A second answer to the same call, as
  /// when an export both calls `cb` and returns a promise, finds the call gone,
  /// or answered and waiting for its parser.
  ///
  /// It runs inside the entry whose script answered, with the plugin's JS on
  /// the stack. So a call with a parser only keeps its value here, and
  /// [_parseAnswers] parses it once that entry has returned (Ruling 2D-42).
  Object? _answer(Object? payload) {
    if (payload is! Map) return null;
    final id = payload['callbackId'];
    final call = _calls[id];
    if (call == null || call.answered) return null;
    if (call.cancelled) {
      _calls.remove(id);
      return null;
    }
    final error = payload['error'];
    if (error != null) {
      _calls.remove(id);
      _emit(CallDone(call.id, error: _callbackError(error.toString())));
      return null;
    }
    final result = payload['result'];
    final value = result == _voidResult ? null : result;
    if (!call.hasParser) {
      _calls.remove(id);
      _emit(CallDone(call.id, value: value));
      return null;
    }
    call
      ..answered = true
      ..value = value;
    _toParse.add(call);
    return null;
  }

  /// Parses the answers that wait for their parser, in the order they came,
  /// each in an entry of its own: published as this slot's, with its call's
  /// deadline, so a parse that never ends is blamed on the slot
  /// (Rulings 2D-32 and 2D-42). It runs after every entry that can answer a
  /// call, once the entry has returned: a call, the job pump, and the bridge's
  /// timers and answers. A call cancelled meanwhile is dropped.
  void _parseAnswers() {
    while (_toParse.isNotEmpty && !_closed) {
      final call = _toParse.removeAt(0);
      if (_calls.remove(call.id) == null || call.cancelled) continue;
      _emitParsed(call);
    }
  }

  /// Parses [call]'s answer and sends what the parser made, or its failure:
  /// a script error that names the export and the error's type only, never
  /// the value's content nor a keyed parse's key, and carries no usage, since
  /// the failure is the result's and not the runtime's (Ruling 2D-42).
  void _emitParsed(_Call call) {
    JsCallError failure(String what, Object error) => JsCallError(
      JsErrorKind.script,
      '${call.export} gave a result that could not be $what '
      '(${error.runtimeType})',
    );
    final CallDone done;
    try {
      done = CallDone(
        call.id,
        value: _published(
          _deadlineOf(call, _clock.heldNs(jsMonotonicNow())),
          call.parseValue,
        ),
      );
    } on Object catch (error) {
      _emit(CallDone(call.id, error: failure('read', error)));
      return;
    }
    try {
      _emit(done);
    } on Object catch (error) {
      // What the parser made holds something no port carries.
      _emit(CallDone(call.id, error: failure('sent', error)));
    }
  }

  /// Arms the deadline at [deadlineNs], runs [run] and clears the deadline.
  /// Answers the error the entry ended with, or null when it ended well.
  ///
  /// An entry that ends with the kill flag set closes the slot, however it
  /// ended: the JS after a stuck handler may finish before any interrupt
  /// check. The worker then closes the other slots killed with this one, in
  /// this same event (Ruling 2D-29).
  JsCallError? _enter(int deadlineNs, JsEvalResult Function() run) {
    // A closed runtime never runs again. Evaluating it would make flutter_js_ng
    // build a new engine that nothing frees.
    if (_closed) return _killed;
    String? failure;
    _runtime.setDeadlineAt(deadlineNs);
    try {
      final result = _published(deadlineNs, run);
      if (result.isError) failure = result.stringResult;
    } on Object catch (error) {
      // flutter_js_ng failed in Dart, as when it could not convert a value.
      failure = error.toString();
    } finally {
      _runtime.setDeadline(null);
    }
    if (_killFlagSet) return _closeKilled();
    return failure == null ? null : _entryError(failure);
  }

  /// The error an entry ended with, as QuickJS gave it in [text], its kill
  /// flag not set. Only an entry can end in QuickJS's `interrupted`, which no
  /// script can catch.
  JsCallError _entryError(String text) {
    final kind = text.contains(_interrupted)
        ? JsErrorKind.timedOut
        : text.contains(_outOfMemory)
        ? JsErrorKind.outOfMemory
        : JsErrorKind.script;
    return JsCallError(kind, _cut(text), usedBytes: _runtime.memoryUsedBytes);
  }

  /// The error a call gave through `cb`'s error path, as [text]: what the
  /// export threw, or its promise rejected with.
  JsCallError _callbackError(String text) => JsCallError(
    text.contains(_outOfMemory) ? JsErrorKind.outOfMemory : JsErrorKind.script,
    _cut(text),
    usedBytes: _runtime.memoryUsedBytes,
  );

  /// Whether the slot refuses work because it is closed. A slot whose kill
  /// flag is set closes here.
  bool _refused() {
    if (_closed) return true;
    if (!_killFlagSet) return false;
    _closeKilled();
    return true;
  }

  JsCallError _closeKilled() {
    close(_killedText);
    // An abandoned worker's kill lands before its next event, so the slots
    // killed with this one are freed now or never (Ruling 2D-29).
    _onKilled?.call();
    return _killed;
  }

  /// Reads the bridge's `std::atomic<int32_t>` kill flag with a plain aligned
  /// 32-bit load, which is atomic on every target. 2D-2 has no getter for it,
  /// and the address outlives the runtime.
  bool get _killFlagSet =>
      Pointer<Int32>.fromAddress(killFlagAddress).value != 0;

  /// Answers each call past its deadline [JsErrorKind.timedOut], and forgets
  /// each cancelled call past its deadline. A call that has answered and waits
  /// for its parser keeps its answer. A deadline is as the run clock has
  /// moved it ([_deadlineOf]): while the clock is held, a call that was in
  /// time when the hold began does not fall due before its hard deadline.
  ///
  /// Once the run clock has been held, a call is past its deadline only on
  /// two reads of it, the second at least 1 ms after the first
  /// (Ruling 2E-20): a release seen in the wrong order, its hold's end before
  /// its new total, never ends a held call. The wait comes only when a call
  /// looks past due, once per sweep that finds one, and a call answered then
  /// is still answered before the next message is read (Ruling 2D-32). A
  /// clock never held is read once, with no wait (Ruling 2E-21).
  void _expire() {
    if (_calls.isEmpty) return;
    final firstNs = jsMonotonicNow();
    final firstHeld = _clock.heldNs(firstNs);
    final due = [
      for (final call in _calls.values)
        if (_deadlineOf(call, firstHeld) <= firstNs && !call.answered) call,
    ];
    if (due.isEmpty) return;
    final List<_Call> overdue;
    if (_clock.wasHeld) {
      final now = _readAgainAfter(firstNs);
      final held = _clock.heldNs(now);
      overdue = [
        for (final call in due)
          if (_deadlineOf(call, held) <= now) call,
      ];
    } else {
      overdue = due;
    }
    for (final call in overdue) {
      _calls.remove(call.id);
      if (call.cancelled) continue;
      _emit(
        CallDone(
          call.id,
          error: JsCallError(
            JsErrorKind.timedOut,
            'no answer by its deadline',
            usedBytes: _runtime.memoryUsedBytes,
          ),
        ),
      );
    }
  }

  /// The error of a load or a call read after its deadline.
  JsCallError _lateError() => JsCallError(
    JsErrorKind.timedOut,
    'its deadline had passed when it was read',
    usedBytes: _runtime.memoryUsedBytes,
  );

  /// The earliest deadline of this slot's calls, cancelled ones included, as
  /// the run clock has moved them ([_deadlineOf]), or null when none is open.
  int? _earliestDeadline() {
    if (_calls.isEmpty) return null;
    final held = _clock.heldNs(jsMonotonicNow());
    int? earliest;
    for (final call in _calls.values) {
      final deadline = _deadlineOf(call, held);
      if (earliest == null || deadline < earliest) earliest = deadline;
    }
    return earliest;
  }

  /// Whether [call] is past its deadline on a read of the run clock at least
  /// 1 ms after [firstNs], the read its entry ran under (Ruling 2E-20), or at
  /// once for a clock never held (Ruling 2E-21).
  bool _pastOnReadAgain(_Call call, int firstNs) {
    if (!_clock.wasHeld) return true;
    final now = _readAgainAfter(firstNs);
    return _deadlineOf(call, _clock.heldNs(now)) <= now;
  }

  /// Waits until at least [_readAgainNs] has passed since [firstNs], a read of
  /// the run clock that found a call past its deadline, and answers the
  /// instant to read it again at (Ruling 2E-20). By then both writes of a
  /// release the pool made at the first read are seen.
  static int _readAgainAfter(int firstNs) {
    debugRunClockConfirming?.call(firstNs);
    final until = firstNs + _readAgainNs;
    var now = jsMonotonicNow();
    if (now >= until) return now;
    sleep(Duration(microseconds: (until - now + 999) ~/ 1000));
    now = jsMonotonicNow();
    // A sleep that ends early, on its own clock, is made up here.
    while (now < until) {
      now = jsMonotonicNow();
    }
    return now;
  }

  /// [call]'s deadline when the slot's run clock has been held [heldNs] in
  /// all (Ruling 2E-17): later by the time held since the call started, but
  /// never past its hard deadline.
  static int _deadlineOf(_Call call, int heldNs) => math.min(
    call.hardDeadlineNs,
    call.deadlineNs + math.max(0, heldNs - call.heldAtStartNs),
  );

  static List<(String, String)> _scriptsOf(JsSlotKind kind) => switch (kind) {
    JsSlotKind.skyStream => kSkyStreamScripts,
    JsSlotKind.nuvio => kNuvioScripts,
  };

  /// Whether a slot of [kind] has a [tick].
  static bool _ticks(JsSlotKind kind) => switch (kind) {
    JsSlotKind.skyStream => false,
    JsSlotKind.nuvio => true,
  };

  /// The script for [request]: v2's invoke wrapper
  /// (`js_engine_worker.dart:216-245`), so a plugin sees the same calling
  /// convention:
  /// - the export is called on no receiver, with the arguments and then
  ///   `dart_cb`;
  /// - it answers through `dart_cb`, by returning a value, or by returning a
  ///   promise.
  ///
  /// Two things differ from v2, and a plugin sees neither. The export is found
  /// on its namespace directly, rather than by splitting a dotted name. Errors
  /// leave as `String(e)`, which also handles a thrown `null`.
  static String _invocation(InvokeExport request) {
    final id = request.callId;
    final name = jsonEncode('${request.namespace}.${request.export}');
    return '''
(function () {
  try {
    var dart_cb = function (res) {
      executeCallback($id, res !== undefined ? res : "$_voidResult", null);
    };
    var holder = globalThis[${jsonEncode(request.namespace)}];
    var fn = holder == null ? undefined : holder[${jsonEncode(request.export)}];
    if (typeof fn !== 'function') throw "Function " + $name + " not found";
    var args = ${request.argsJson};
    args.push(dart_cb);
    var res = fn.apply(null, args);
    if (res && (typeof res.then === 'function' || res instanceof Promise)) {
      res.then(dart_cb).catch(function (err) {
        executeCallback($id, null, String(err));
      });
    } else if (res !== undefined) {
      dart_cb(res);
    }
  } catch (e) {
    executeCallback($id, null, String(e));
  }
})();
''';
  }

  /// The slot's runtime, with the limits [request] asks for and the two
  /// handlers below.
  static QuickJsRuntime2 _newRuntime(OpenSlot request) => QuickJsRuntime2(
    stackSize: request.stackBytes,
    memoryLimit: request.memoryMb * _mib,
    hostPromiseRejectionHandler: _dropRejection,
    onJobError: _dropJobError,
    onUnregisteredChannel: _dropChannel,
  )..enableHandlePromises();

  /// Unhandled promise rejections are dropped. flutter_js_ng would print the
  /// reason, which is plugin text and can hold addresses. A call's own failure
  /// reaches the pool through its answer.
  static void _dropRejection(Object? reason) {}

  /// A failed job's error is dropped for the same reason: its text is whatever
  /// the plugin threw. A call that the job would have answered answers at its
  /// deadline.
  static void _dropJobError(String error) {}

  /// The name of a channel that is not registered is dropped, as flutter_js_ng
  /// would print it: a script picks the name.
  static void _dropChannel(String name) {}

  static const _killed = JsCallError(JsErrorKind.killed, _killedText);
  static const _killedText = 'the runtime was killed';
}

/// What a `nuvio` slot gives its kind's channels (Ruling 2E-2): its runtime's
/// channels, its snapshot, which never changes, and its console, under the
/// local bridge's limits (Ruling 2D-51).
final class _NuvioHost implements NuvioChannelHost {
  _NuvioHost(this._slot);

  final JsSlot _slot;

  @override
  void sync(String channel, Object? Function(Object? payload) handler) =>
      _slot._runtime.onMessage(channel, handler);

  @override
  Map<String, String> get snapshot => UnmodifiableMapView(_slot.preferences);

  @override
  void console(
    String line, {
    bool warning = false,
    String Function(String text)? scrub,
  }) => _slot._bridge.console(line, warning: warning, scrub: scrub);
}

/// An open call, and its deadlines on [jsMonotonicNow]'s clock.
final class _Call {
  _Call(
    this.id,
    this.deadlineNs, {
    required this.hardDeadlineNs,
    required this.heldAtStartNs,
    required this.export,
    this.parse,
    this.keyedParse,
    this.parseKey,
  });

  final int id;

  /// Its deadline were the slot's run clock never held, and the one nothing
  /// moves it past (Ruling 2E-17): see [JsSlot._deadlineOf].
  final int deadlineNs;
  final int hardDeadlineNs;

  /// How long the slot's run clock had been held when the call started.
  final int heldAtStartNs;

  /// The export it calls, which a parser's failure names.
  final String export;

  /// What its answer is parsed with before it is sent (Ruling 2D-42).
  final JsResultParser? parse;

  /// What its answer is parsed with, given [parseKey], in place of [parse]
  /// (plan 3E, Ruling 3E-17).
  final JsKeyedResultParser? keyedParse;

  /// The key [keyedParse] is given.
  final String? parseKey;

  /// Whether its answer waits for a parser: [parse], or [keyedParse].
  bool get hasParser => parse != null || keyedParse != null;

  /// What its parser makes of [value]: [parse]'s, else [keyedParse]'s given
  /// [parseKey].
  Object? parseValue() {
    final parse = this.parse;
    return parse != null ? parse(value) : keyedParse!(value, parseKey!);
  }

  /// A cancelled call is never answered (Ruling 2D-6). It stays until its
  /// deadline, which still bounds the slot's jobs.
  bool cancelled = false;

  /// Whether its export has answered with [value], which waits for its
  /// parser.
  bool answered = false;
  Object? value;
}

const _mib = 1024 * 1024;

const _nsPerMs = 1000 * 1000;

/// How long after a read of the run clock that finds a call past its deadline
/// the slot reads it again, before it ends the call (Ruling 2E-20).
const _readAgainNs = _nsPerMs;

/// The least a bridge entry is given when a call's deadline is already due.
const _minBudget = Duration(milliseconds: 1);

/// What `dart_cb` passes for `undefined`, so `cb()` answers null.
const _voidResult = '__dart_void__';

const _interrupted = 'InternalError: interrupted';
const _outOfMemory = 'InternalError: out of memory';

/// [text], cut to at most [max] UTF-16 code units, never inside a surrogate
/// pair. A plugin can throw a string of any size.
String _cut(String text, {int max = 2000}) {
  if (text.length <= max) return text;
  final high = (text.codeUnitAt(max - 1) & 0xFC00) == 0xD800;
  return text.substring(0, high ? max - 1 : max);
}
