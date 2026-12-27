import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/diagnostics/error_capture.dart';

class _MemoryStore implements CrashStore {
  final records = <CrashRecord>[];
  @override
  Future<void> record(CrashRecord r) async => records.add(r);
  @override
  Future<List<CrashRecord>> recent({int limit = 20}) async =>
      records.reversed.take(limit).toList();
  @override
  Future<bool> clear() async => true;
}

void main() {
  late LogRing ring;
  late _MemoryStore store;
  late FlutterExceptionHandler? previousFlutter;
  late bool Function(Object, StackTrace)? previousPlatform;

  setUp(() {
    previousFlutter = FlutterError.onError;
    previousPlatform = PlatformDispatcher.instance.onError;
    ring = LogRing(capacity: 64);
    store = _MemoryStore();
  });

  tearDown(() {
    debugResetErrorCapture();
    FlutterError.onError = previousFlutter;
    PlatformDispatcher.instance.onError = previousPlatform;
  });

  test('a worker error is recorded as an isolate error, with its worker '
      'named', () async {
    installErrorCapture(ring: ring, store: store);
    reportWorkerError('js-1', StateError('boom'), StackTrace.current);
    final record = (await store.recent()).single;
    expect(record.kind, CrashKind.isolate);
    expect(record.message, startsWith('[js-1] '));
    expect(record.message, contains('boom'));
    expect(record.stack, isNotNull);
    expect(record.context, 'worker: js-1');
  });

  test('a worker error is redacted like any other', () async {
    installErrorCapture(ring: ring, store: store);
    reportWorkerError('js-1', 'Authorization: Bearer abcdef0123456789', null);
    final record = (await store.recent()).single;
    expect(record.message, isNot(contains('abcdef0123456789')));
    expect(record.message, startsWith('[js-1] '));
  });

  test('a burst of the same worker error is throttled with the others', () {
    fakeAsync((async) {
      installErrorCapture(ring: ring, store: store);
      for (var i = 0; i < 50; i++) {
        reportWorkerError('js-1', StateError('same'), null);
      }
      async.flushMicrotasks();
      expect(store.records, hasLength(1));
      async.elapse(const Duration(seconds: 11));
      reportWorkerError('js-1', StateError('same'), null);
      async.flushMicrotasks();
      expect(store.records, hasLength(2));
      expect(
        ring.snapshot().map((e) => e.message),
        contains(startsWith('Repeated 49 times: [js-1]')),
      );
    });
  });

  test('without a capture, a worker error does nothing', () {
    expect(() => reportWorkerError('js-1', 'x', null), returnsNormally);
    expect(store.records, isEmpty);
  });

  test('workers numbered alike are throttled apart', () async {
    installErrorCapture(ring: ring, store: store);
    reportWorkerError('js-1', StateError('boom'), null);
    reportWorkerError('js-2', StateError('boom'), null);
    final records = await store.recent();
    expect(records.map((r) => r.context), ['worker: js-2', 'worker: js-1']);
  });

  test('a long worker name is cut and the error text is kept', () async {
    installErrorCapture(ring: ring, store: store);
    reportWorkerError('w' * 5000, StateError('the-error-text'), null);
    final record = (await store.recent()).single;
    expect(record.message, contains('the-error-text'));
    expect(record.context!.length, lessThanOrEqualTo('worker: '.length + 64));
  });

  test('a secret in the worker name is redacted everywhere', () async {
    installErrorCapture(ring: ring, store: store);
    reportWorkerError('token=abc123secretvalue', StateError('x'), null);
    final record = (await store.recent()).single;
    expect(record.message, isNot(contains('abc123secretvalue')));
    expect(record.context, isNot(contains('abc123secretvalue')));
  });

  test('a raw error-port message is unpacked', () async {
    installErrorCapture(ring: ring, store: store);
    reportWorkerError('js-1', ['boom', '#0 main (file.dart:1)'], null);
    final record = (await store.recent()).single;
    expect(record.message, '[js-1] boom');
    expect(record.stack, contains('main'));
  });
}
