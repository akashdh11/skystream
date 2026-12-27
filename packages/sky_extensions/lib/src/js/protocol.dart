/// The messages between the pool and a JS worker isolate (plan 2D).
///
/// The pool sends [JsRequest]s and the worker answers with [JsEvent]s. Each
/// message is a final, immutable class that [SendPort.send] carries within the
/// isolate group: it holds no closure, and no port but a [SendPort].
///
/// The answers follow five rules:
/// - **Loads.** Every [EvalSource] gets one [EvalDone].
/// - **Calls.** Every [InvokeExport] gets one [CallDone], unless a [CancelCall]
///   reaches it first. A cancelled call gets no answer.
/// - **Slots.** Every [OpenSlot] gets one [SlotOpened] or one
///   [SlotOpenFailed]. A failed open never ends the worker (Ruling 2D-20).
/// - **Reads.** Every [ReadUsage] gets one [UsageRead] (Ruling 2D-50).
/// - **Requests the worker cannot serve.** A request for a slot that is not
///   open (never opened, closed, or killed) is answered [JsErrorKind.killed],
///   and a [ReadUsage] for one is answered with no bytes.
///
/// The rest are never answered: [CancelCall], [RaiseLimit], [CloseSlot],
/// [BridgeReply] and [Shutdown]. One for a slot that is not open is ignored.
///
/// `toString` names a message's ids, never its payload: source, arguments,
/// values and preferences can carry plugin code, tokens and addresses.
///
/// **Deadlines are instants** (Ruling 2D-30): [EvalSource] and [InvokeExport]
/// carry the moment their work must stop, on [jsMonotonicNow]'s clock, not a
/// budget. The pool reads that clock on its own isolate, and a request that
/// waited in the worker behind other work still stops at the pool's moment.
///
/// **A call's deadline moves with its slot's run clock** (Rulings 2E-3 and
/// 2E-17). A slot's bridge slot holds the slot's run clock while the run waits
/// on the main isolate, as for a bot check a person works through:
/// - the clock lives in two native words per slot (`RunClockWords`), which the
///   worker allocates when the slot opens and hands over in [SlotOpened], and
///   which the pool alone writes, from its own isolate. No message carries a
///   hold, so none waits behind another slot's entry;
/// - a call's deadline ([InvokeExport.deadlineNs]) moves later by the time its
///   slot's clock is held while the call is open, in the worker and in the
///   pool's wedge watch alike, both reading the same words;
/// - nothing moves it past its hard deadline ([InvokeExport.hardDeadlineNs]),
///   the scheduler's timeout. A hold that is never let go ends the call
///   there.
///
/// A load's deadline never moves.
library;

import 'dart:isolate';

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart'
    show QuickJsRuntime2;
import 'package:meta/meta.dart';

import '../skystream/skystream_secrets.dart' show SkyStreamSecretKeys;

/// How long a load may run (Ruling 2D-6): the pool gives an [EvalSource] its
/// deadline this far ahead.
const Duration kLoadDeadline = Duration(seconds: 30);

/// How long JS may run in one entry while none of its slot's calls is open
/// (Ruling 2D-52): a plugin's timers and promise jobs after its answer, run by
/// the job pump and the worker's own bridge. The scheduler counts the lane as
/// free then, so the slot holds its worker from the plugins beside it for no
/// longer than this at a time.
const Duration kOutsideCallDeadline = Duration(seconds: 2);

/// Now, in nanoseconds, on the clock deadlines are kept on: QuickJS's
/// `CLOCK_MONOTONIC`. It is one clock for the whole process, so an instant
/// read on the pool's isolate means the same in a worker (Ruling 2D-30).
int jsMonotonicNow() => QuickJsRuntime2.monotonicNowNs();

/// The instant [after] from now, on [jsMonotonicNow]'s clock.
int jsDeadlineIn(Duration after) =>
    jsMonotonicNow() + after.inMicroseconds * _nsPerMicrosecond;

const _nsPerMicrosecond = 1000;

/// What a runtime slot hosts (Rulings 2D-16 and 2E-2).
///
/// A kind names:
/// - the scripts a slot evaluates when it opens;
/// - the channels those scripts call: the worker's own, and those it forwards
///   to the main isolate;
/// - the bridge slot that answers the forwarded ones there;
/// - the snapshot a reopened slot gets;
/// - the install script that follows each load.
///
/// A slot's runtime, limits, deadlines and run clock are its own, whatever its
/// kind.
enum JsSlotKind {
  /// A SkyStream plugin package. Its runtime evaluates v2's polyfill, timers,
  /// entities and lockdown, and calls SkyStream's channels. Its bridge slot is
  /// `SkyStreamBridgeSlot`, its snapshot the package's stored preferences, and
  /// its install script hands each namespace its token.
  skyStream,

  /// One run of a Nuvio scraper (Ruling 2E-1). Its runtime evaluates the
  /// Nuvio scripts and calls Nuvio's channels: its own in the worker, and
  /// `nuvio_fetch` and `nuvio_cf_solve` forwarded to its bridge slot,
  /// `NuvioBridgeSlot`. Its snapshot is the run's values it opened with, and
  /// its install script calls the scraper's installer. While a call of it is
  /// open, its scraper's timers tick on its run clock.
  nuvio,
}

/// Why a call or a load did not give an answer.
enum JsErrorKind {
  /// It ran past its deadline. Either QuickJS interrupted it, or it never
  /// called back in time.
  timedOut,

  /// QuickJS ran out of memory under the slot's limit (Ruling 2D-7).
  outOfMemory,

  /// The script threw, or QuickJS refused it.
  script,

  /// The slot's runtime is gone: it was killed or closed, or the slot was
  /// never opened.
  killed,
}

/// A call or a load that failed.
@immutable
final class JsCallError {
  const JsCallError(this.kind, this.message, {this.usedBytes});

  final JsErrorKind kind;

  /// What went wrong. For a script error, a timeout or out of memory, this is
  /// QuickJS's text. It may quote the plugin: redact it before it is logged.
  final String message;

  /// The bytes the runtime held when the error came back. It is set for every
  /// error from a live runtime (Ruling 2D-7), and null for [JsErrorKind.killed]
  /// and for a call's parser that failed ([JsResultParser]), which is the
  /// result's failure, not the runtime's.
  final int? usedBytes;

  @override
  String toString() =>
      'JsCallError(${kind.name}'
      '${usedBytes == null ? '' : ', $usedBytes bytes used'})';
}

/// A message from the pool to a worker.
@immutable
sealed class JsRequest {
  const JsRequest();
}

/// Opens slot [slotId]: a runtime of its own, of [kind], with a heap limit of
/// [memoryMb] MiB and a stack limit of [stackBytes] (Rulings 2D-4, 2D-7 and
/// 2D-8). It is answered with [SlotOpened].
final class OpenSlot extends JsRequest {
  OpenSlot(
    this.slotId,
    this.kind, {
    required this.memoryMb,
    required this.stackBytes,
    required Map<String, String> preferences,
    this.secretKeys,
  }) : preferences = Map.unmodifiable(preferences);

  final int slotId;
  final JsSlotKind kind;
  final int memoryMb;
  final int stackBytes;

  /// The package's stored preferences, which its runtime holds as a snapshot
  /// (Ruling 2D-12).
  final Map<String, String> preferences;

  /// Which of them are passwords, as far as the pool's side knows, for a
  /// `skyStream` slot's console (6D-R5).
  final SkyStreamSecretKeys? secretKeys;

  @override
  String toString() =>
      'OpenSlot(slot $slotId, ${kind.name}, $memoryMb MiB, '
      '$stackBytes B stack, ${preferences.length} preferences)';
}

/// Evaluates [source] in slot [slotId], as plugin namespace [namespace],
/// until [deadlineNs]. It is answered with [EvalDone].
///
/// A load with a [cacheKey] goes through the bytecode cache (Ruling 2D-10):
/// - with [bytecode], the worker evaluates those bytes, and falls back to
///   [source] when they fail to run;
/// - without it, the worker compiles [source] once, evaluates the bytes it
///   compiled, and answers them in [EvalDone.compiled].
///
/// A load with no [cacheKey] evaluates [source] as text and is never cached:
/// the bridge's install script, which carries a token.
///
/// **Why the fallback is safe.** When cached bytes fail with a script error,
/// the worker runs [source] again as text. That is safe only because a cached
/// source's top level runs no plugin code: v2's installer text does nothing
/// but assign `__ssInstall_<ns>`, and the plugin's body runs in the install
/// script, which is never cached. A raw script, whose top level is plugin code,
/// must not go through the cache unless `jsEvalBytes` is split into a read and
/// a run, so that only a failed read falls back.
final class EvalSource extends JsRequest {
  const EvalSource(
    this.requestId,
    this.slotId,
    this.namespace,
    this.source, {
    required this.deadlineNs,
    this.cacheKey,
    this.bytecode,
  });

  final int requestId;
  final int slotId;
  final String namespace;
  final String source;

  /// The instant the load must stop, on [jsMonotonicNow]'s clock. A load read
  /// after it is answered [JsErrorKind.timedOut] and never runs.
  final int deadlineNs;

  /// The bytecode cache's key for [source], or null for a load that is never
  /// cached.
  final String? cacheKey;

  /// The cached bytes for [cacheKey], read by the pool. Bytecode is trusted
  /// input: only a file that the cache wrote under this key reaches here.
  final TransferableTypedData? bytecode;

  @override
  String toString() =>
      'EvalSource(#$requestId, slot $slotId, $namespace, '
      '${source.length} chars${cacheKey == null ? '' : ', cached'}'
      '${bytecode == null ? '' : ', bytes'})';
}

/// What a worker makes of a call's value before it answers (Ruling 2D-42),
/// such as `sky_core` entities: it is given the value as JSON decodes it,
/// with the void sentinel as null.
///
/// - **Where it runs.** In the worker, after the export has answered, in an
///   entry of its own, published as the slot's (Ruling 2D-32), as the DOM
///   parse is. So a large result is never parsed on the calling isolate
///   (Ruling 2D-13), and a parse that never ends is blamed on its slot.
/// - **What it must be.** A top-level or a static function. The worker shares
///   the pool's isolate group, so the function crosses as a reference, where a
///   closure would carry its captures with it. What it returns crosses back
///   as an object, so it holds nothing a [SendPort] cannot carry.
/// - **When it throws.** The call is answered [JsErrorKind.script], with a
///   message that names the export and the error's type only, never the
///   value's content, and with no usage: the failure is the result's, not the
///   runtime's, so it never counts as one for memory.
typedef JsResultParser = Object? Function(Object? value);

/// A [JsResultParser] that is given a key beside the value (plan 3E, Ruling
/// 3E-17), such as the name of the one section of a home it reads: what a
/// worker makes of a call's value with [InvokeExport.parseKey].
///
/// It is a parser in every other way. It runs in the worker where a parser
/// runs, and must be a top-level or a static function, so the key rides the
/// call beside it as data, plain text, where a closure would carry it as a
/// capture. What it returns crosses back as an object. When it throws, the
/// call is answered [JsErrorKind.script] with a message that names the export
/// and the error's type only, never the value's content or the key, and with
/// no usage.
typedef JsKeyedResultParser = Object? Function(Object? value, String key);

/// Calls [namespace]'s export [export] in slot [slotId] with the arguments in
/// [argsJson], a JSON array, until [deadlineNs], moved by its slot's run clock
/// up to [hardDeadlineNs]. It is answered with [CallDone].
final class InvokeExport extends JsRequest {
  const InvokeExport(
    this.callId,
    this.slotId,
    this.namespace,
    this.export,
    this.argsJson, {
    required this.deadlineNs,
    this.hardDeadlineNs,
    this.heldAtStartNs = 0,
    this.parse,
    this.keyedParse,
    this.parseKey,
  }) : assert(
         parse == null || keyedParse == null,
         'a call has one parser at most',
       ),
       assert(
         (keyedParse == null) == (parseKey == null),
         'a keyed parse goes with its key, and a key with a keyed parse',
       );

  final int callId;
  final int slotId;
  final String namespace;
  final String export;
  final String argsJson;

  /// The instant the call must have answered by, on [jsMonotonicNow]'s clock,
  /// were its slot's run clock never held: its budget from its start. The
  /// time the clock is held while the call is open moves it later, up to
  /// [hardDeadlineNs] (Ruling 2E-17). A call read after its deadline is
  /// answered [JsErrorKind.timedOut] and never runs.
  final int deadlineNs;

  /// The instant no hold moves the call past: its start plus the scheduler's
  /// timeout, the backstop (Ruling 2E-17). Null for a call whose [deadlineNs]
  /// is hard too.
  final int? hardDeadlineNs;

  /// How long the slot's run clock had been held when the call started, in
  /// ns: the call's deadline moves only by what is held after it. The pool
  /// reads it from the same words the worker does. It can be negative, for a
  /// call that carries over the time held on an earlier runtime of its slot.
  final int heldAtStartNs;

  /// What the worker makes of the call's value before it answers, or null to
  /// answer the value as JSON decodes it (Ruling 2D-42).
  final JsResultParser? parse;

  /// What the worker makes of the call's value with [parseKey] before it
  /// answers, in place of [parse] (plan 3E, Ruling 3E-17), or null. A call
  /// carries one of the two at most.
  final JsKeyedResultParser? keyedParse;

  /// The key [keyedParse] is given beside the value: plain text, given with
  /// [keyedParse] alone.
  final String? parseKey;

  /// Never the key: it is the caller's data.
  @override
  String toString() =>
      'InvokeExport(#$callId, slot $slotId, $namespace.$export'
      '${parse == null ? '' : ', parsed'}'
      '${keyedParse == null ? '' : ', parsed by key'})';
}

/// Drops call [callId]: it gets no [CallDone], and its callbacks are ignored.
/// Work it left running still ends at its deadline (Ruling 2D-6).
final class CancelCall extends JsRequest {
  const CancelCall(this.callId);

  final int callId;

  @override
  String toString() => 'CancelCall(#$callId)';
}

/// Sets slot [slotId]'s heap limit to [memoryMb] MiB, in place (Ruling 2D-7).
final class RaiseLimit extends JsRequest {
  const RaiseLimit(this.slotId, this.memoryMb);

  final int slotId;
  final int memoryMb;

  @override
  String toString() => 'RaiseLimit(slot $slotId, $memoryMb MiB)';
}

/// Closes slot [slotId] and frees its runtime. Calls still waiting in it are
/// answered [JsErrorKind.killed].
final class CloseSlot extends JsRequest {
  const CloseSlot(this.slotId);

  final int slotId;

  @override
  String toString() => 'CloseSlot(slot $slotId)';
}

/// Reads the bytes slot [slotId]'s runtime holds: QuickJS's own count of its
/// heap, `malloc_size` (Ruling 2D-50). It is answered with [UsageRead]. The
/// worker reads it between entries, as it reads every request, so a call that
/// runs delays the answer until it ends.
final class ReadUsage extends JsRequest {
  const ReadUsage(this.requestId, this.slotId);

  final int requestId;
  final int slotId;

  @override
  String toString() => 'ReadUsage(#$requestId, slot $slotId)';
}

/// The pool's answer to [BridgeCall] [bridgeId]: a [value], an [error], or a
/// body as [bytes].
final class BridgeReply extends JsRequest {
  const BridgeReply(this.bridgeId, {this.value, this.error, this.bytes});

  final int bridgeId;
  final Object? value;
  final String? error;
  final TransferableTypedData? bytes;

  @override
  String toString() =>
      'BridgeReply(#$bridgeId${error == null ? '' : ', error'}'
      '${bytes == null ? '' : ', bytes'})';
}

/// Closes every slot and ends the worker. Calls still waiting are answered
/// [JsErrorKind.killed].
final class Shutdown extends JsRequest {
  const Shutdown();

  @override
  String toString() => 'Shutdown()';
}

/// A message from a worker to the pool.
@immutable
sealed class JsEvent {
  const JsEvent();
}

/// The worker is up, and takes requests on [port]. It is the worker's first
/// message.
///
/// It also hands over the two native words where the worker publishes the
/// entry it is running, and the instant their deadlines count from
/// (Ruling 2D-32, `JsEntryWords`).
final class WorkerReady extends JsEvent {
  const WorkerReady(
    this.port, {
    required this.entrySlotAddress,
    required this.entryDeadlineAddress,
    required this.entryBaseNs,
  });

  final SendPort port;

  /// The word that holds the id of the slot the worker is inside, or 0.
  final int entrySlotAddress;

  /// The word that holds that entry's deadline, in milliseconds from
  /// [entryBaseNs].
  final int entryDeadlineAddress;

  /// The worker's start, on [jsMonotonicNow]'s clock.
  final int entryBaseNs;

  @override
  String toString() => 'WorkerReady()';
}

/// Slot [slotId] is open. [killFlagAddress] is its runtime's kill flag, for
/// `QuickJsRuntime2.killAt` from any isolate (Ruling 2D-6). [runClockAddress]
/// is its run clock's two words (`RunClockWords`, Ruling 2E-17), which the
/// pool alone writes, from its own isolate, or 0 when it has none.
/// [engineVersion] is QuickJS's bytecode version, read from the first byte of
/// the worker's polyfill compile (Ruling 2D-10), or 0 when none could be read.
/// [engineBuild] is the engine's own version string (Ruling 2D-37), or empty
/// when unknown. With either missing the pool caches nothing.
final class SlotOpened extends JsEvent {
  const SlotOpened(
    this.slotId,
    this.killFlagAddress, {
    this.runClockAddress = 0,
    this.engineVersion = 0,
    this.engineBuild = '',
  });

  final int slotId;
  final int killFlagAddress;
  final int runClockAddress;
  final int engineVersion;
  final String engineBuild;

  @override
  String toString() => 'SlotOpened(slot $slotId)';
}

/// Slot [slotId] did not open, and holds no runtime (Ruling 2D-20). [error]
/// says why, with [JsErrorKind.script]: limits out of range, or a runtime that
/// could not be built. Its later requests are answered [JsErrorKind.killed],
/// as for any slot that is not open. The worker serves its other slots on.
final class SlotOpenFailed extends JsEvent {
  const SlotOpenFailed(this.slotId, this.error);

  final int slotId;
  final JsCallError error;

  @override
  String toString() => 'SlotOpenFailed(slot $slotId, $error)';
}

/// The answer to [EvalSource] [requestId]: done, or [error] (Ruling 2D-18).
///
/// [compiled] holds the bytecode the worker compiled and ran for a load with a
/// cache key and no cached bytes, or whose cached bytes failed. The pool writes
/// it. It is set only when the load succeeded.
final class EvalDone extends JsEvent {
  const EvalDone(this.requestId, {this.error, this.compiled});

  final int requestId;
  final JsCallError? error;
  final TransferableTypedData? compiled;

  @override
  String toString() =>
      'EvalDone(#$requestId${error == null ? '' : ', $error'}'
      '${compiled == null ? '' : ', compiled'})';
}

/// The answer to [InvokeExport] [callId]: the [value] the export gave, or
/// [error].
final class CallDone extends JsEvent {
  const CallDone(this.callId, {this.value, this.error});

  final int callId;

  /// What the export gave through `cb`, its return value or its promise, as
  /// JSON decodes it, or what the call's parser made of that
  /// ([InvokeExport.parse], or [InvokeExport.keyedParse] with its key). Null
  /// when it gave nothing and was not parsed.
  final Object? value;
  final JsCallError? error;

  @override
  String toString() => 'CallDone(#$callId${error == null ? '' : ', $error'})';
}

/// The answer to [ReadUsage] [requestId]: the bytes the slot's runtime holds,
/// or null when the slot is not open (never opened, closed, or killed).
final class UsageRead extends JsEvent {
  const UsageRead(this.requestId, this.usedBytes);

  final int requestId;
  final int? usedBytes;

  @override
  String toString() => 'UsageRead(#$requestId)';
}

/// Slot [slotId]'s script called bridge [channel] with [payload]. The pool
/// answers with a [BridgeReply] of the same [bridgeId].
final class BridgeCall extends JsEvent {
  BridgeCall(
    this.bridgeId,
    this.slotId,
    this.channel,
    Map<String, Object?> payload,
  ) : payload = Map.unmodifiable(payload);

  final int bridgeId;
  final int slotId;
  final String channel;
  final Map<String, Object?> payload;

  @override
  String toString() => 'BridgeCall(#$bridgeId, slot $slotId, $channel)';
}

/// A line for the pool's log. The worker writes it with no plugin code,
/// preference value, token or full address in it.
///
/// A [console] line is a plugin's own console output, cut and redacted, or
/// the count of those the worker dropped. The pool logs it at debug level,
/// named by the package of slot [slotId] (Ruling 2D-51).
final class WorkerLog extends JsEvent {
  const WorkerLog(
    this.line, {
    this.warning = false,
    this.console = false,
    this.slotId,
  });

  final String line;
  final bool warning;

  /// Whether the line is a plugin's console output, for the debug log.
  final bool console;

  /// The slot whose plugin wrote a [console] line; null for the worker's own.
  final int? slotId;

  /// A console line's text is the plugin's, so it is left out.
  @override
  String toString() => console
      ? 'WorkerLog(console of slot $slotId, ${line.length} chars)'
      : 'WorkerLog(${warning ? 'warning: ' : ''}$line)';
}
