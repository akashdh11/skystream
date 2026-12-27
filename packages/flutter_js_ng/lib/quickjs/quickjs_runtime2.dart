/* START PARTS IMPORT QJS ENGINE */
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import '../flutter_js.dart';

import 'ffi.dart';

export 'ffi.dart' show JSEvalFlag, JSRef;

part './isolate.dart';
part './object.dart';
part './wrapper.dart';

/// Handler function to manage js module.
typedef _JsModuleHandler = String Function(String name);

/// Handler to manage unhandled promise rejection.
typedef _JsHostPromiseRejectionHandler = void Function(dynamic reason);

/// Quickjs engine for flutter.
class QuickJsRuntime2 extends JavascriptRuntime {
  Pointer<JSRuntime>? _rt;
  Pointer<JSContext>? _ctx;

  /// Max stack size for quickjs.
  int stackSize;

  /// Max stack size for quickjs.
  final int? timeout;

  /// Max memory for quickjs.
  final int? memoryLimit;

  /// Message Port for event loop. Close it to stop dispatching event loop.
  ReceivePort port = ReceivePort();

  /// Runtimes built so far on this isolate. Statics are per isolate in Dart.
  static int _built = 0;

  /// This runtime's key in [JavascriptRuntime.channelFunctionsRegistered]:
  /// unique among the runtimes of its isolate. A hash code is not, so two live
  /// runtimes could share one channel table. The prefix keeps it apart from
  /// the other engines' keys, which are bare numbers.
  final String _engineId = 'quickjs2:${_built++}';

  /// Handler function to manage js module.
  final _JsModuleHandler? moduleHandler;

  /// Handler function to manage js module.
  final _JsHostPromiseRejectionHandler? hostPromiseRejectionHandler;

  /// Where the error of a failed pending job goes: a job whose function threw,
  /// as a throwing `queueMicrotask` callback does, or one a deadline
  /// interrupted. Its text is whatever the script threw. With no handler it is
  /// printed with [debugPrint], as it always was.
  final void Function(String error)? onJobError;

  /// Where the name of a channel nobody registered goes, when a script sends
  /// to it. A script picks the name, so it is the script's text. With no
  /// handler it is printed with [debugPrint], as it always was.
  final void Function(String channelName)? onUnregisteredChannel;

  QuickJsRuntime2({
    this.moduleHandler,
    this.stackSize = 1024 * 1024,
    this.timeout,
    this.memoryLimit,
    this.hostPromiseRejectionHandler,
    this.onJobError,
    this.onUnregisteredChannel,
  }) {
    init();
  }

  void _ensureEngine() {
    if (_rt != null) return;
    final rt = jsNewRuntime((ctx, type, ptr) {
      try {
        switch (type) {
          case JSChannelType.METHON:
            final pdata = ptr.cast<Pointer<JSValue>>();
            final argc = pdata[1].cast<Int32>().value;
            final pargs = [];
            for (var i = 0; i < argc; ++i) {
              pargs.add(_jsToDart(
                ctx,
                Pointer.fromAddress(
                  pdata[2].address + sizeOfJSValue * i,
                ),
              ));
            }
            final JSInvokable func = _jsToDart(
              ctx,
              pdata[3],
            );
            return _dartToJs(
                ctx,
                func.invoke(
                  pargs,
                  _jsToDart(ctx, pdata[0]),
                ));
          case JSChannelType.MODULE:
            if (moduleHandler == null) throw JSError('No ModuleHandler');
            final ret = moduleHandler!(
              ptr.cast<Utf8>().toDartString(),
            ).toNativeUtf8();
            Future.microtask(() {
              malloc.free(ret);
            });
            return ret.cast();
          case JSChannelType.PROMISE_TRACK:
            final err = _parseJSException(ctx, ptr);
            if (hostPromiseRejectionHandler != null) {
              hostPromiseRejectionHandler!(err);
            } else {
              debugPrint('unhandled promise rejection: $err');
            }
            return nullptr;
          case JSChannelType.FREE_OBJECT:
            final rt = ctx.cast<JSRuntime>();
            _DartObject.fromAddress(rt, ptr.address)?.free();
            return nullptr;
        }
        throw JSError('call channel with wrong type');
      } catch (e) {
        if (type == JSChannelType.FREE_OBJECT) {
          debugPrint('DartObject release error: $e');
          return nullptr;
        }
        if (type == JSChannelType.MODULE) {
          debugPrint('host Promise Rejection Handler error: $e');
          return nullptr;
        }
        final throwObj = _dartToJs(ctx, e);
        final err = jsThrow(ctx, throwObj);
        jsFreeValue(ctx, throwObj);
        if (type == JSChannelType.MODULE) {
          jsFreeValue(ctx, err);
          return nullptr;
        }
        return err;
      }
    }, timeout ?? 0);
    final stackSize = this.stackSize;
    if (stackSize > 0) jsSetMaxStackSize(rt, stackSize);
    final memoryLimit = this.memoryLimit ?? 0;
    if (memoryLimit > 0) jsSetMemoryLimit(rt, memoryLimit);
    _rt = rt;
    _ctx = jsNewContext(rt);
  }

  /// Free Runtime and Context which can be recreate when evaluate again.
  void close() {
    final rt = _rt;
    final ctx = _ctx;
    _rt = null;
    _ctx = null;
    if (ctx != null) jsFreeContext(ctx);
    if (rt == null) return;
    _executePendingJob();
    try {
      for (final obj in localContext.values) {
        JSRef.freeRecursive(obj);
      }
      jsFreeRuntime(rt);
    } on String catch (e) {
      throw JSError(e);
    }
  }

  /// Set the external interrupt flag to force-terminate any running JS execution.
  /// QuickJS checks this flag every ~10,000 opcodes and throws "interrupted".
  void setInterrupted(bool flag) {
    if (_rt != null) jsSetInterrupted(_rt!, flag ? 1 : 0);
  }

  /// Clear the interrupt flag. Must be called before resuming JS execution
  /// after a previous interrupt.
  void clearInterrupted() {
    if (_rt != null) jsSetInterrupted(_rt!, 0);
  }

  /// Arms a deadline [fromNow], checked inside QuickJS's interrupt handler, so
  /// a script that outlives it stops with an uncatchable `interrupted` error.
  /// Null clears it. Does nothing before the engine exists.
  void setDeadline(Duration? fromNow) {
    final rt = _rt;
    if (rt == null) return;
    jsSetDeadline(
      rt,
      fromNow == null ? 0 : jsMonotonicNowNs() + fromNow.inMicroseconds * 1000,
    );
  }

  /// Arms the deadline at [monotonicNs], an instant on [monotonicNowNs]'s
  /// clock. That clock is one for the whole process, so an instant read on one
  /// isolate holds in another. An instant already past stops the next check;
  /// 0 clears the deadline, as `setDeadline(null)` does. Does nothing before
  /// the engine exists.
  void setDeadlineAt(int monotonicNs) {
    final rt = _rt;
    if (rt == null) return;
    jsSetDeadline(rt, monotonicNs);
  }

  /// Now, in nanoseconds, on the clock deadlines are kept on: CLOCK_MONOTONIC
  /// (QueryPerformanceCounter on Windows). Safe from any isolate, and the same
  /// clock in each.
  static int monotonicNowNs() => jsMonotonicNowNs();

  /// QuickJS-ng's own version string (`JS_GetVersion`), such as `0.17.0`. The
  /// bytecode cache keys on it beside the bytecode's own version byte, so an
  /// engine upgrade never runs bytecode an older engine wrote.
  static String engineVersion() => jsEngineVersion();

  /// Allocates [count] zeroed 32-bit words that are never freed, as the
  /// kill flag's opaque is not, and answers the address of the first. Any
  /// isolate of the process reads and writes them through
  /// `Pointer<Int32>.fromAddress`: an aligned 32-bit load or store is atomic
  /// on every target.
  static int allocateWords(int count) => calloc<Int32>(count).address;

  /// The address of this runtime's kill flag, for [killAt] from any isolate.
  /// 0 before the engine exists. Valid for the life of the process, because
  /// the native opaque holding the flag is never freed.
  int get killFlagAddress => _rt == null ? 0 : jsKillFlagAddress(_rt!);

  /// Sets the kill flag at [flagAddress] (see [killFlagAddress]). Safe from
  /// any isolate, and after the runtime is gone. The flag is sticky: abandon
  /// the runtime afterwards. An address of 0, read before the engine existed or
  /// after it was closed, is a silent no-op: read the address once the engine
  /// exists, and check it is not 0.
  static void killAt(int flagAddress) => jsKillAt(flagAddress);

  /// Bytes QuickJS has allocated for this runtime. 0 before the engine exists.
  int get memoryUsedBytes => _rt == null ? 0 : jsMemoryUsedBytes(_rt!);

  /// Sets the live engine's memory limit to [bytes], in place. QuickJS keeps
  /// the limit as a plain field, so it can be raised at any time between
  /// evaluations. 0 removes the limit. Does nothing before the engine exists.
  /// [memoryLimit] keeps the value the runtime was built with.
  void setMemoryLimit(int bytes) {
    final rt = _rt;
    if (rt != null) jsSetMemoryLimit(rt, bytes);
  }

  /// Trigger garbage collection to free cyclic references.
  /// Call after batch operations (e.g., search across many plugins) to
  /// reclaim memory from HTML parsing and JSON processing.
  void runGC() {
    if (_rt != null) jsRunGC(_rt!);
  }

  void _executePendingJob() {
    final rt = _rt;
    final ctx = _ctx;
    if (rt == null || ctx == null) return;
    while (true) {
      final int err = jsExecutePendingJob(rt);
      if (err <= 0) {
        if (err < 0) {
          // Read even when nobody is told: it clears the context's exception.
          final error = _parseJSException(ctx).toString();
          final onJobError = this.onJobError;
          if (onJobError == null) {
            debugPrint(error);
          } else {
            onJobError(error);
          }
        }
        break;
      }
    }
  }

  /// Dispatch JavaScript Event loop.
  Future<void> dispatch() async {
    //await for (final _ in port) {
    _executePendingJob();
    //}
  }

  @override
  void setInspectable(bool inspectable) {
    // Nothing to do.
  }

  /// Evaluate js script.
  @override
  JsEvalResult evaluate(
    String command, {
    String? name,
    int? evalFlags,
    String? sourceUrl,
  }) {
    _ensureEngine();
    final ctx = _ctx!;
    final jsval = jsEval(
      ctx,
      command,
      name ?? '<eval>',
      evalFlags ?? JSEvalFlag.GLOBAL,
    );

    if (jsIsException(jsval) != 0) {
      jsFreeValue(ctx, jsval);
      // A script can throw any value, not only an Error: a top-level
      // `throw "text"` fails with that text.
      final exception = _parseJSException(ctx);
      return JsEvalResult(exception.toString(), exception, isError: true);
    }
    final result = _jsToDart(ctx, jsval);
    jsFreeValue(ctx, jsval);
    return JsEvalResult(result?.toString() ?? "null", result);
  }

  @override
  bool get supportsBytecode => true;

  @override
  Uint8List? compileToBytes(String script) {
    _ensureEngine();
    return jsCompileToBytes(_ctx!, script, '<compile>');
  }

  @override
  JsEvalResult evalBytes(Uint8List bytecode) {
    _ensureEngine();
    final ctx = _ctx!;
    final jsval = jsEvalBytes(ctx, bytecode);
    if (jsIsException(jsval) != 0) {
      jsFreeValue(ctx, jsval);
      // Any value, as in [evaluate].
      final exception = _parseJSException(ctx);
      return JsEvalResult(exception.toString(), exception, isError: true);
    }
    final result = _jsToDart(ctx, jsval);
    jsFreeValue(ctx, jsval);
    return JsEvalResult(result?.toString() ?? 'null', result);
  }

  @override
  JsEvalResult callFunction(Pointer<NativeType> fn, Pointer<NativeType> obj) {
    throw UnimplementedError();
  }

  @override
  T? convertValue<T>(JsEvalResult jsValue) {
    return true as T;
  }

  @override
  void dispose() {
    try {
      port.close(); // stop dispatch loop
      close(); // close engine
    } on JSError catch (e) {
      debugPrint(e.toString()); // catch reference leak exception
    } finally {
      JavascriptRuntime.channelFunctionsRegistered.remove(getEngineInstanceId());
    }
  }

  @override
  Future<JsEvalResult> evaluateAsync(String code, {String? sourceUrl}) {
    return Future.value(evaluate(code, sourceUrl: sourceUrl));
  }

  @override
  int executePendingJob() {
    dispatch();
    return 0;
  }

  @override
  String getEngineInstanceId() => _engineId;

  @override
  void initChannelFunctions() {
    JavascriptRuntime.channelFunctionsRegistered[getEngineInstanceId()] = {};
    final setToGlobalObject =
        evaluate("(key, val) => { this[key] = val; }").rawResult;
    localContext['setToGlobalObject'] = setToGlobalObject;
    (setToGlobalObject as JSInvokable).invoke([
      'sendMessage',
      (String channelName, String message) {
        final channelFunctions = JavascriptRuntime
            .channelFunctionsRegistered[getEngineInstanceId()]!;

        if (channelFunctions.containsKey(channelName)) {
          return channelFunctions[channelName]!.call(jsonDecode(message));
        } else {
          final onUnregistered = onUnregisteredChannel;
          if (onUnregistered == null) {
            debugPrint('No channel $channelName registered');
          } else {
            onUnregistered(channelName);
          }
        }
        if (JavascriptRuntime.debugEnabled) {
          debugPrint('CHANNEL: $channelName - Message: $message');
        }
      }
    ]);
  }

  @override
  String jsonStringify(JsEvalResult jsValue) {
    throw UnimplementedError();
  }

  @override
  bool setupBridge(String channelName, void Function(dynamic args) fn) {
    final channelFunctionCallbacks =
        JavascriptRuntime.channelFunctionsRegistered[getEngineInstanceId()]!;

    if (channelFunctionCallbacks.keys.contains(channelName)) return false;

    channelFunctionCallbacks[channelName] = fn;

    return true;
  }
}
