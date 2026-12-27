// The deadline, the kill switch, the memory read and the per-runtime leaks
// (plan 2D-2). Each test builds QuickJsRuntime2 directly, as the extension
// runtime's JS pool does. Needs LIBQUICKJSC_TEST_PATH (tool/check.sh sets it).
import 'dart:ffi';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_js_ng/javascript_runtime.dart';
import 'package:flutter_js_ng/quickjs/ffi.dart' show runtimeOpaques;
import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late QuickJsRuntime2 runtime;

  setUp(() => runtime = QuickJsRuntime2());
  tearDown(() => runtime.dispose());

  test('a deadline interrupts a loop that try/catch cannot swallow', () {
    runtime.setDeadline(const Duration(milliseconds: 200));
    final watch = Stopwatch()..start();
    final result = runtime.evaluate(
      'try { while (true) {} } catch (e) { "swallowed" }',
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(result.isError, isTrue);
    expect(result.stringResult, contains('interrupted'));
  });

  test('clearing the deadline lets the runtime run again', () {
    runtime.setDeadline(const Duration(milliseconds: 100));
    expect(runtime.evaluate('while (true) {}').isError, isTrue);
    runtime.setDeadline(null);
    expect(runtime.evaluate('1 + 1').rawResult, 2);
  });

  test('a deadline in the future does not stop quick work', () {
    runtime.setDeadline(const Duration(seconds: 30));
    expect(runtime.evaluate('1 + 1').rawResult, 2);
  });

  // Ruling 2D-30: a deadline is an instant on one clock for the whole process,
  // so an instant read on one isolate holds in another.
  test(
    'setDeadlineAt stops a loop at an instant read on another isolate',
    () async {
      runtime.evaluate('1');
      final before = QuickJsRuntime2.monotonicNowNs();
      final port = ReceivePort();
      await Isolate.spawn(_readClock, port.sendPort);
      final there = await port.first as int;
      final after = QuickJsRuntime2.monotonicNowNs();
      expect(there, inInclusiveRange(before, after));
      runtime.setDeadlineAt(there + 200 * 1000 * 1000);
      final watch = Stopwatch()..start();
      final result = runtime.evaluate('while (true) {}');
      expect(result.isError, isTrue);
      expect(result.stringResult, contains('interrupted'));
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    },
  );

  test('setDeadlineAt at an instant already past stops a loop at once, and 0 '
      'clears it', () {
    runtime.evaluate('1');
    runtime.setDeadlineAt(QuickJsRuntime2.monotonicNowNs() - 1);
    final watch = Stopwatch()..start();
    expect(runtime.evaluate('while (true) {}').isError, isTrue);
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
    runtime.setDeadlineAt(0);
    // A million turns pass the interrupt check about a hundred times.
    expect(
      runtime
          .evaluate('var n = 0; for (var i = 0; i < 1e6; i++) n++; n')
          .rawResult,
      1000000,
    );
  });

  // Ruling 2D-32: a JS worker publishes the entry it runs in two words that
  // the pool reads from its own isolate.
  test('allocateWords gives zeroed words, never freed, that another isolate '
      'reads and writes', () async {
    final first = QuickJsRuntime2.allocateWords(2);
    expect(first, isNot(0));
    expect(first % 4, 0, reason: 'a word is aligned');
    final words = Pointer<Int32>.fromAddress(first);
    expect([words[0], words[1]], [0, 0]);
    words[0] = 7;
    final port = ReceivePort();
    await Isolate.spawn(_bumpWord, (first + 4, port.sendPort));
    expect(await port.first, 7, reason: 'the other isolate read word 0');
    expect(words[1], 42, reason: 'the other isolate wrote word 1');
    expect(QuickJsRuntime2.allocateWords(2), isNot(first));
  });

  test('killAt interrupts a loop that is already running', () async {
    runtime.evaluate('1');
    final address = runtime.killFlagAddress;
    final port = ReceivePort();
    // The spawned isolate waits, then kills while this isolate is in the loop.
    await Isolate.spawn(_killLater, (address, port.sendPort));
    await port.first; // the isolate is up
    final result = runtime.evaluate('while (true) {}');
    expect(result.isError, isTrue);
    expect(result.stringResult, contains('interrupted'));
  });

  test('memoryUsedBytes grows by at least 8 MB for a big array', () {
    runtime.evaluate('1');
    final before = runtime.memoryUsedBytes;
    runtime.evaluate('globalThis.a = new Array(2e6).fill(1.5)');
    expect(runtime.memoryUsedBytes - before, greaterThan(8 * 1024 * 1024));
  });

  test('setMemoryLimit raises the limit of a live runtime', () {
    const mib = 1024 * 1024;
    final limited = QuickJsRuntime2(memoryLimit: 16 * mib);
    addTearDown(limited.dispose);
    const allocate = 'new Uint8Array(32 * 1024 * 1024).length';
    final refused = limited.evaluate(allocate);
    expect(refused.isError, isTrue);
    expect(refused.stringResult, contains('out of memory'));
    limited.setMemoryLimit(64 * mib);
    expect(limited.evaluate(allocate).rawResult, 32 * mib);
  });

  // Ruling 2D-8, as the 2D final review amended it: the stack's top is taken
  // at the outermost entry only. A channel's callback converts each string it
  // is given from inside JS; when that conversion took the top again, the
  // limit moved deeper with every channel call, and a recursion that crossed
  // a channel ran off the thread's stack and ended the process.
  group('a recursion that crosses a channel ends in a RangeError', () {
    late QuickJsRuntime2 limited;
    late int pings;

    setUp(() {
      // A JS worker's limit on a 64-bit build: half its 1 MiB thread stack.
      limited = QuickJsRuntime2(stackSize: 512 * 1024);
      pings = 0;
      limited.onMessage('ping', (args) => pings++);
    });
    tearDown(() => limited.dispose());

    for (final period in [1, 100, 400]) {
      test('with a channel call every $period levels, and the runtime runs '
          'on', () {
        final result = limited.evaluate('''
          function down(n) {
            if (n % $period === 0) sendMessage('ping', JSON.stringify(n));
            return down(n + 1) + 1;
          }
          down(0);
        ''');
        expect(result.isError, isTrue);
        expect(result.stringResult, contains('RangeError'));
        expect(pings, greaterThan(1), reason: 'it crossed the channel');
        expect(limited.evaluate('1 + 1').rawResult, 2);
      });
    }
  });

  // A script may throw any value, not only an Error. A load's message is the
  // plugin's own words (Ruling 2D-48), so it must be what was thrown.
  test('a thrown value that is no Error fails with its own text', () {
    final thrown = runtime.evaluate('throw "plain text"');
    expect(thrown.isError, isTrue);
    expect(thrown.stringResult, 'plain text');
    final bytes = runtime.compileToBytes('throw "compiled text"');
    final ran = runtime.evalBytes(bytes!);
    expect(ran.isError, isTrue);
    expect(ran.stringResult, 'compiled text');
  });

  test('500 create-and-dispose cycles leave the maps where they began', () {
    final opaques = runtimeOpaques.length;
    final channels = JavascriptRuntime.channelFunctionsRegistered.length;
    for (var i = 0; i < 500; i++) {
      final r = QuickJsRuntime2();
      r.evaluate('1 + 1');
      r.dispose();
    }
    expect(runtimeOpaques.length, opaques);
    expect(JavascriptRuntime.channelFunctionsRegistered.length, channels);
  });

  // A JS worker holds many runtimes (plan 2D, Ruling 2D-19), so a channel table
  // keyed by hash code would let two of them share one.
  test('runtimes whose hash codes collide still get a channel table each', () {
    final runtimes = [for (var i = 0; i < 50; i++) _SameHash()];
    addTearDown(() {
      for (final r in runtimes) {
        r.dispose();
      }
    });
    expect(runtimes.map((r) => r.hashCode).toSet(), hasLength(1));
    final keys = runtimes.map((r) => r.getEngineInstanceId()).toSet();
    expect(keys, hasLength(50));
    expect(
      JavascriptRuntime.channelFunctionsRegistered.keys,
      containsAll(keys),
    );
  });

  test('disposing one runtime leaves another\'s channels working', () {
    final first = _SameHash();
    final second = _SameHash();
    addTearDown(second.dispose);
    final heard = <String>[];
    first.onMessage('reply', (args) => heard.add('first: $args'));
    second.onMessage('reply', (args) => heard.add('second: $args'));
    first.evaluate("sendMessage('reply', JSON.stringify('a'))");
    second.evaluate("sendMessage('reply', JSON.stringify('b'))");
    first.dispose();
    second.evaluate("sendMessage('reply', JSON.stringify('c'))");
    expect(heard, ['first: a', 'second: b', 'second: c']);
  });

  // A failed job's text is whatever the script threw, so a host must be able to
  // take it instead of the print, which release builds keep (plan 2D-5).
  group('a failed job', () {
    const throwing =
        "queueMicrotask(function () { throw new Error('job text'); })";
    late List<String> printed;

    setUp(() {
      printed = [];
      final original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) =>
          printed.add('$message');
      addTearDown(() => debugPrint = original);
    });

    test('goes to onJobError when one is set, and is not printed', () {
      final errors = <String>[];
      final handled = QuickJsRuntime2(onJobError: errors.add);
      addTearDown(handled.dispose);
      handled.evaluate(throwing);
      handled.executePendingJob();
      expect(errors, [contains('job text')]);
      expect(printed, isEmpty);
    });

    test('is printed when no onJobError is set, as before', () {
      runtime.evaluate(throwing);
      runtime.executePendingJob();
      expect(printed, [contains('job text')]);
    });
  });

  group('a message to a channel nobody registered', () {
    const unknown = "sendMessage('chan_text', JSON.stringify('x'))";
    late List<String> printed;

    setUp(() {
      printed = [];
      final original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) =>
          printed.add('$message');
      addTearDown(() => debugPrint = original);
    });

    test(
      'goes to onUnregisteredChannel when one is set, and is not printed',
      () {
        final names = <String>[];
        final handled = QuickJsRuntime2(onUnregisteredChannel: names.add);
        addTearDown(handled.dispose);
        expect(handled.evaluate(unknown).isError, isFalse);
        expect(names, ['chan_text']);
        expect(printed, isEmpty);
      },
    );

    test('is printed when no onUnregisteredChannel is set, as before', () {
      expect(runtime.evaluate(unknown).isError, isFalse);
      expect(printed, ['No channel chan_text registered']);
    });
  });
}

/// Every instance has the same hash code: the collision that a table keyed by
/// hash code cannot survive.
class _SameHash extends QuickJsRuntime2 {
  @override
  int get hashCode => 7;

  @override
  bool operator ==(Object other) => identical(this, other);
}

void _killLater((int, SendPort) args) {
  args.$2.send('up');
  final watch = Stopwatch()..start();
  while (watch.elapsedMilliseconds < 300) {}
  QuickJsRuntime2.killAt(args.$1);
}

/// Writes 42 at [args.$1], then sends the word before it: the write lands
/// before the test reads it.
void _bumpWord((int, SendPort) args) {
  final (address, port) = args;
  Pointer<Int32>.fromAddress(address).value = 42;
  port.send(Pointer<Int32>.fromAddress(address - 4).value);
}

/// Sends this isolate's reading of the deadline clock.
void _readClock(SendPort port) => port.send(QuickJsRuntime2.monotonicNowNs());
