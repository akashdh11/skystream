// The metadata clients' test rig (plan 3A, Tasks 3A-4 and 3A-5; M15): the
// client the app builds, over a store, an adapter and a clearance hook the test
// reads back, a log that keeps its lines, and a call settled under fake time.
// Since the final fix wave: a call's failure, a network that keeps nothing,
// and collections until weak references let go, which more than one file's
// tests share. Since plan 3I (Task 3I-3): a case's sockets held to the
// loopback, which every suite over this rig asks for first.
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:developer' show reachabilityBarrier;
import 'dart:io' show HttpOverrides, IOOverrides;
import 'dart:typed_data' show Uint8List;

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart'
    show addTearDown, expect, fail, isEmpty;
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_net/sky_net.dart'
    show
        CachedResponse,
        ClearanceHook,
        HttpCacheStore,
        MemoryHttpCacheStore,
        SkyHttpConfig,
        createSkyDio;
import 'package:sky_test/sky_test.dart' show LoopbackDirect, LoopbackOnly;

/// Holds the running case's sockets to the loopback interface
/// ([LoopbackOnly]), so that no request of a test ever leaves the machine,
/// https among them, and sends a loopback host direct whatever a shell's proxy
/// says ([LoopbackDirect]).
///
/// Asked for first, in a suite's `setUp` or `setUpAll`, its tear-down runs
/// last, once the case's clients and stand-ins have closed: it puts back what
/// was there, and fails the case when a host off the loopback was asked.
void holdToLoopback() {
  final io = IOOverrides.current;
  final http = HttpOverrides.current;
  final guard = LoopbackOnly();
  IOOverrides.global = guard;
  HttpOverrides.global = LoopbackDirect(guard);
  addTearDown(() {
    IOOverrides.global = io;
    HttpOverrides.global = http;
    expect(
      guard.refused,
      isEmpty,
      reason: 'a socket was asked off the loopback',
    );
  });
}

/// A clearance hook that is ready at once, and whose interceptor notes each
/// request's `extra` and adds nothing, as debrid's tests' `_RecordingHook`
/// does. So the client stays off the app's real clearance, and a test reads
/// whether each request carried the clearance's opt-out.
///
/// The interceptor sees what the client's clearance gate sees: each request
/// that reaches the network, retries included, and no answer the cache gave.
final class RecordingClearanceHook implements ClearanceHook {
  final List<Map<String, Object?>> _extras = [];

  /// The `extra` of each request, in the order they were sent, each a copy
  /// taken as the request passed.
  List<Map<String, Object?>> get extras => List.unmodifiable(_extras);

  late final Interceptor _interceptor = InterceptorsWrapper(
    onRequest: (options, handler) {
      _extras.add(Map.of(options.extra));
      handler.next(options);
    },
  );

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => _interceptor;
}

/// A metadata client's log that keeps each line it is told, with its level.
///
/// A client takes its [call] method: `log: log.call`.
final class RecordingLog {
  final List<(LogLevel, String)> _entries = [];

  /// Each line with its level, in the order they were told.
  List<(LogLevel, String)> get entries => List.unmodifiable(_entries);

  /// The lines alone, in the order they were told.
  List<String> get lines => [for (final (_, line) in _entries) line];

  /// Keeps [message], told at [level].
  void call(LogLevel level, String message) => _entries.add((level, message));
}

/// A store that keeps the keys it is asked to write, in order, and hands every
/// call to the store it wraps: a [MemoryHttpCacheStore] of its own, or the one
/// given, such as drift's on a database file (M15; Task 3A-5).
///
/// The HTTP cache keeps no list of its keys, and a store in memory gives none,
/// so a test that asks which keys reached the store, and that none holds a
/// secret, reads [writes]. Each row is the wrapped store's, read with
/// `read(key)`.
final class RecordingHttpCacheStore implements HttpCacheStore {
  /// A recording store over [store], or over a new [MemoryHttpCacheStore].
  RecordingHttpCacheStore([HttpCacheStore? store])
    : _store = store ?? MemoryHttpCacheStore();

  final HttpCacheStore _store;
  final List<String> _writes = [];
  final List<Future<void>> _pending = [];

  /// The key of each write, in order: a key written twice is here twice.
  List<String> get writes => List.unmodifiable(_writes);

  /// Completes once every write begun so far has ended, however it ended.
  ///
  /// The HTTP cache does not wait for its writes, so a test that reads a store
  /// on a disk, whose writes take a while, waits for this first.
  Future<void> untilWritten() => Future.wait(_pending);

  @override
  Future<CachedResponse?> read(String key) => _store.read(key);

  @override
  Future<void> write(String key, CachedResponse value) {
    _writes.add(key);
    final written = _store.write(key, value);
    _pending.add(written.then<void>((_) {}, onError: (Object _) {}));
    return written;
  }

  @override
  Future<void> prune({required int maxEntries}) =>
      _store.prune(maxEntries: maxEntries);
}

/// The client the app builds, `createSkyDio(const SkyHttpConfig(), …)`, with
/// [cache] as its HTTP cache and [hook] as its clearance, both off when null.
///
/// With an [adapter], such as a `ScriptedAdapter`, the client sends nothing to
/// the network. Without one it keeps sky_net's own, for a stand-in on the
/// loopback. The test closes the client when the adapter is sky_net's.
Dio metadataDio({
  HttpCacheStore? cache,
  HttpClientAdapter? adapter,
  RecordingClearanceHook? hook,
}) {
  final dio = createSkyDio(
    const SkyHttpConfig(),
    cache: cache,
    clearance: hook,
  );
  if (adapter != null) dio.httpClientAdapter = adapter;
  return dio;
}

/// What [call] came to under [async]'s fake time once [time] has passed: its
/// answer, or what it threw. Fails the test when it has not settled by then.
///
/// A call answered at once needs no time. One whose sends fail waits out
/// sky_net's retries, under 2 s of back-off in all, so it is given a few
/// seconds.
Object? settle(
  FakeAsync async,
  Future<Object?> Function() call, {
  Duration time = Duration.zero,
}) {
  var settled = false;
  Object? outcome;
  unawaited(
    call().then<void>(
      (answer) {
        settled = true;
        outcome = answer;
      },
      onError: (Object error) {
        settled = true;
        outcome = error;
      },
    ),
  );
  async
    ..elapse(time)
    ..flushMicrotasks();
  if (!settled) fail('the call had not settled after $time');
  return outcome;
}

/// What [call] threw. Fails the test when it answered.
Future<Object> failureOf(Future<Object?> call) async {
  try {
    await call;
  } catch (error) {
    return error;
  }
  fail('the call answered');
}

/// A network that answers every request at once, 200 with [answer]'s JSON for
/// it, and keeps nothing of the request: so only what a client keeps can keep
/// a call reachable.
final class ForgetfulAdapter implements HttpClientAdapter {
  ForgetfulAdapter(this._answer);

  final Object Function(RequestOptions options) _answer;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(_answer(options)),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

/// Brings on collections, counted by `reachabilityBarrier` and brought on by
/// allocating, until none of [references] reaches its target once at least
/// two have run, or until [most] have run. A test then reads [references]: a
/// target still alive was kept, by something that outlived every collection.
///
/// At a barrier value, every object that became unreachable before the one
/// before it is gone, so two collections are the least. They are not always
/// enough: alone in its isolate, the last call's own token outlived two in 4
/// runs of 5, in the snapshot's AniList test too, and went at a later one
/// with nothing of the client's holding it (the final fix wave). A token a
/// caller's link keeps lives through all [most].
Future<void> collectGarbage(
  List<WeakReference<Object>> references, {
  int most = 16,
}) async {
  final start = reachabilityBarrier;
  final churn = <List<int>>[];
  while (true) {
    final passed = reachabilityBarrier - start;
    if (passed >= most) return;
    if (passed >= 2 && references.every((ref) => ref.target == null)) return;
    churn.add(List<int>.filled(1 << 16, 0));
    if (churn.length > 64) churn.clear();
    await Future<void>.delayed(Duration.zero);
  }
}
