import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';

const String _base = 'http://cache.test';

/// The key of a plain GET of `/m`.
const String _keyM = 'GET http://cache.test/m';

const HttpCachePolicy _sixHours = HttpCachePolicy(ttl: Duration(hours: 6));

/// What `{'v': 1}` is on the wire.
final Uint8List _v1Bytes = Uint8List.fromList(utf8.encode('{"v":1}'));

final ScriptedAnswer _connectionError = ScriptedAnswer.error(
  DioExceptionType.connectionError,
);

ScriptedAnswer _notModified({Map<String, List<String>> headers = const {}}) =>
    ScriptedAnswer.bytes(const [], status: 304, headers: headers);

/// Options that opt a GET in to the cache.
Options _cached({
  HttpCachePolicy policy = _sixHours,
  String? language,
  ResponseType? responseType,
  ValidateStatus? validateStatus,
  Map<String, Object?> extra = const {},
}) => Options(
  headers: {'Accept-Language': ?language},
  responseType: responseType,
  validateStatus: validateStatus,
  extra: {SkyNetExtra.cache: policy, ...extra},
);

/// The error [request] ends in. The request is observed from this call on, so
/// an error that comes before the test awaits it is not left unhandled.
Future<DioException> _failureOf(Future<Response<dynamic>> request) async {
  try {
    await request;
  } on DioException catch (e) {
    return e;
  }
  fail('the request was expected to fail');
}

/// How a request ended, readable once it has.
class _Outcome {
  Response<dynamic>? response;
  Object? failure;
}

_Outcome _start(Future<Response<dynamic>> request) {
  final outcome = _Outcome();
  unawaited(
    request.then<void>(
      (response) => outcome.response = response,
      onError: (Object error) => outcome.failure = error,
    ),
  );
  return outcome;
}

/// Lets the event loop run until [done] holds. It gives up after a few
/// thousand turns, so a condition that never comes fails the test that checks
/// it instead of hanging it.
Future<void> _until(bool Function() done) async {
  for (var turn = 0; turn < 5000 && !done(); turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Nothing the cache used on the way may stay on the response's options: the
/// raw body, or the entry it kept for a conditional request.
void _expectNoLeftovers(Response<dynamic> response) =>
    _expectNoLeftoversOn(response.requestOptions);

/// Nothing the cache used on the way may stay on [options]: the raw body, the
/// entry it kept for a conditional request, or its key.
void _expectNoLeftoversOn(RequestOptions options) {
  final extra = options.extra;
  expect(
    extra.containsKey(SkyNetExtra.rawBody),
    isFalse,
    reason: 'the raw body is not left on the options',
  );
  expect(
    extra.values.whereType<CachedResponse>(),
    isEmpty,
    reason: 'the kept entry is not left on the options',
  );
  expect(
    extra.keys.where((key) => key.startsWith('sky.cache.')),
    isEmpty,
    reason: 'no private slot of the cache is left on the options',
  );
}

/// A store that keeps its entries in plain sight and records how it was used,
/// with switches for the failures a disk can have.
class _SpyStore implements HttpCacheStore {
  final Map<String, CachedResponse> entries = {};
  final List<String> reads = [];
  final List<String> writes = [];
  int prunes = 0;

  /// When set, `read` fails with it.
  Object? failReads;

  /// When set, `write` fails with it.
  Object? failWrites;

  /// Whether a failure is thrown before the method returns its future, as a
  /// careless implementation can, instead of arriving through the future.
  bool failAtOnce = false;

  /// When set, `write` waits for it before it stores anything.
  Completer<void>? writeGate;

  /// When set, every read after this many finds nothing, whatever the store
  /// holds: an entry pruned between two reads.
  int? forgetAfter;

  @override
  Future<CachedResponse?> read(String key) {
    reads.add(key);
    final forget = forgetAfter;
    if (forget != null && reads.length > forget) {
      return Future<CachedResponse?>.value();
    }
    final failure = failReads;
    if (failure != null && failAtOnce) {
      throw failure;
    }
    return _read(key, failure);
  }

  Future<CachedResponse?> _read(String key, Object? failure) async {
    if (failure != null) {
      throw failure;
    }
    return entries[key];
  }

  @override
  Future<void> write(String key, CachedResponse value) {
    writes.add(key);
    final failure = failWrites;
    if (failure != null && failAtOnce) {
      throw failure;
    }
    return _write(key, value, failure);
  }

  Future<void> _write(String key, CachedResponse value, Object? failure) async {
    final gate = writeGate;
    if (gate != null) {
      await gate.future;
    }
    if (failure != null) {
      throw failure;
    }
    entries[key] = value;
  }

  @override
  Future<void> prune({required int maxEntries}) async {
    prunes++;
  }
}

/// Counts what passes an interceptor that sits behind the cache.
class _Probe extends Interceptor {
  int requests = 0;
  int responses = 0;
  int errors = 0;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    requests++;
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    responses++;
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    errors++;
    handler.next(err);
  }
}

/// Sends every request somewhere else, in place, as the clearance gate does for
/// a site that has moved to another domain.
class _Rewriter extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.path = '/moved';
    handler.next(options);
  }
}

/// A 200 that is a bot-check page, as Anubis-style checks answer: it looks like
/// a good answer to the cache, and only the gate can tell what it is.
final ScriptedAnswer _checkPage = ScriptedAnswer.bytes(
  utf8.encode('<html>checking your browser</html>'),
  headers: {
    'content-type': ['text/html'],
    'x-check': ['1'],
  },
);

/// Stands in for the clearance gate in the one way that matters to the cache.
/// It sits between the cache and the write step, recognises a check page in
/// `onResponse` and answers the request itself, which ends the response
/// handlers, as the real gate does. With [solves] it first sends the request
/// again through the whole client, as the real gate does after a solve, and
/// answers with what comes back. Without, it answers with the check page.
/// [beforeResend] runs just before it sends again: what the store may do
/// meanwhile.
class _FakeGate extends Interceptor {
  _FakeGate({this.solves = true, this.beforeResend});

  final bool solves;
  final void Function()? beforeResend;
  late Dio dio;
  int resends = 0;

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final options = response.requestOptions;
    if (response.headers.value('x-check') == null ||
        options.extra['fake.resent'] == true) {
      handler.next(response);
      return;
    }
    if (!solves) {
      handler.resolve(response);
      return;
    }
    resends++;
    beforeResend?.call();
    // The copy carries the options' extra, as the real gate's does.
    final replacement = await dio.fetch<dynamic>(
      options.copyWith(extra: {...options.extra, 'fake.resent': true}),
    );
    handler.resolve(replacement);
  }
}

/// Plays the scripted answers until told to fail every request with a raw
/// error, as dart:io throws it, or with an error built for the request. A
/// request that [failureFor] gives null for gets the next scripted answer.
class _RawFailureAdapter implements HttpClientAdapter {
  _RawFailureAdapter(this.inner);

  final HttpClientAdapter inner;
  Object? failure;
  Object? Function(RequestOptions options)? failureFor;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final raw = failure ?? failureFor?.call(options);
    if (raw != null) {
      return Future<ResponseBody>.error(raw);
    }
    return inner.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => inner.close(force: force);
}

/// Hands the test the very list the transformer leaves in `extra` as the raw
/// body, to show the cache does not keep it.
class _CapturingTransformer extends BackgroundJsonTransformer {
  Uint8List? captured;

  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody responseBody,
  ) async {
    final data = await super.transformResponse(options, responseBody);
    final raw = options.extra[SkyNetExtra.rawBody];
    if (raw is Uint8List) {
      captured = raw;
    }
    return data;
  }
}

/// Keeps the raw body for the first body it reads and leaves `extra` as it
/// found it for every body after, as a transformer that could not record a body
/// would.
class _ForgetfulTransformer extends BackgroundJsonTransformer {
  int reads = 0;

  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody responseBody,
  ) async {
    final before = options.extra[SkyNetExtra.rawBody];
    final data = await super.transformResponse(options, responseBody);
    if (++reads > 1) {
      if (before == null) {
        options.extra.remove(SkyNetExtra.rawBody);
      } else {
        options.extra[SkyNetExtra.rawBody] = before;
      }
    }
    return data;
  }
}

void main() {
  late DateTime now;
  late ScriptedAdapter adapter;
  late _SpyStore store;
  late Dio dio;

  DateTime clockNow() => now;

  /// A client with the chain under test, in the order the real client has it:
  /// coalescing (if asked), the cache, the interceptors in [between] (where the
  /// clearance gate goes), retry (if asked), the write step (unless [write] is
  /// off) and stale-if-error. The clock is the test's `now`, unless [ownClock]
  /// leaves it to the default.
  Dio buildClient({
    HttpClientAdapter? over,
    HttpCacheStore? cache,
    bool coalescing = false,
    bool retry = false,
    RetryPolicy retryPolicy = const RetryPolicy(baseDelay: Duration.zero),
    bool write = true,
    bool stale = true,
    List<Interceptor> between = const [],
    Transformer? transformer,
    bool ownClock = false,
  }) {
    final client = Dio(BaseOptions(baseUrl: _base))
      ..httpClientAdapter = over ?? adapter
      ..transformer = transformer ?? BackgroundJsonTransformer();
    client.interceptors.addAll([
      if (coalescing) CoalescingInterceptor(dio: client),
      HttpCacheInterceptor(
        dio: client,
        store: cache ?? store,
        clock: ownClock ? null : clockNow,
      ),
      ...between,
      if (retry) RetryInterceptor(dio: client, policy: retryPolicy),
      if (write)
        HttpCacheWriteInterceptor(
          store: cache ?? store,
          clock: ownClock ? null : clockNow,
        ),
      if (stale)
        StaleIfErrorInterceptor(dio: client, clock: ownClock ? null : clockNow),
    ]);
    return client;
  }

  /// Fetches `/m` once from the network, so that the store holds an entry that
  /// expires six hours from `now`.
  Future<Response<dynamic>> prime({
    Map<String, List<String>> headers = const {
      'etag': ['"a"'],
    },
    Object body = const {'v': 1},
  }) {
    adapter.enqueue(ScriptedAnswer.json(body, headers: headers));
    return dio.get<dynamic>('/m', options: _cached());
  }

  void pass(Duration time) => now = now.add(time);

  setUp(() {
    now = DateTime.utc(2026, 10, 22, 12);
    adapter = ScriptedAdapter();
    store = _SpyStore();
    dio = buildClient();
  });

  group('the cache key and the policy', () {
    RequestOptions request(
      String path, {
      Map<String, Object?>? headers,
      Map<String, Object?>? query,
    }) => RequestOptions(
      path: path,
      baseUrl: _base,
      headers: headers,
      queryParameters: query ?? const {},
    );

    test('the key is GET and the address', () {
      expect(httpCacheKey(request('/m')), 'GET http://cache.test/m');
    });
    test('the key includes the query', () {
      expect(
        httpCacheKey(request('/m', query: {'a': 1, 'b': 'x'})),
        'GET http://cache.test/m?a=1&b=x',
      );
    });
    test('the key adds a newline and Accept-Language when there is one', () {
      expect(
        httpCacheKey(request('/m', headers: {'Accept-Language': 'hi'})),
        'GET http://cache.test/m\nhi',
      );
    });
    test('the key finds Accept-Language whatever its case', () {
      expect(
        httpCacheKey(request('/m', headers: {'accept-language': 'hi'})),
        'GET http://cache.test/m\nhi',
      );
    });
    test('no other header is part of the key', () {
      final key = httpCacheKey(
        request('/m', headers: {'Authorization': 'Bearer x', 'X-Y': 'z'}),
      );
      expect(key, 'GET http://cache.test/m');
    });
    test('a policy serves stale-if-error up to 7 days by default', () {
      const policy = HttpCachePolicy(ttl: Duration(hours: 1));
      expect(policy.ttl, const Duration(hours: 1));
      expect(policy.staleIfError, isTrue);
      expect(policy.maxStale, const Duration(days: 7));
      expect(HttpCachePolicy.defaultMaxEntries, 1000);
    });
  });

  group('a fresh entry', () {
    test('a fresh entry answers without the network', () async {
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 1},
          headers: {
            'etag': ['"a"'],
          },
        ),
      );
      await dio.get<dynamic>('/m', options: _cached());
      now = now.add(const Duration(hours: 5));
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(1));
    });

    test('the first answer is stored, and says so', () async {
      final r = await prime(
        headers: {
          'etag': ['"a"'],
          'last-modified': ['Wed, 21 Oct 2015 07:28:00 GMT'],
        },
      );
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      expect(store.entries.keys, [_keyM]);
      final entry = store.entries[_keyM]!;
      expect(entry.statusCode, 200);
      expect(entry.body, _v1Bytes);
      expect(entry.storedAt, now);
      expect(entry.expiresAt, now.add(const Duration(hours: 6)));
      expect(entry.etag, '"a"');
      expect(entry.lastModified, 'Wed, 21 Oct 2015 07:28:00 GMT');
      expect(entry.headers['content-type'], [
        'application/json; charset=utf-8',
      ]);
      expect(entry.headers['etag'], ['"a"']);
      _expectNoLeftovers(r);
    });

    test('an entry is fresh until its expiry and stale from it', () async {
      await prime();
      pass(const Duration(hours: 6) - const Duration(milliseconds: 1));
      final fresh = await dio.get<dynamic>('/m', options: _cached());
      expect(fresh.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(1));
      pass(const Duration(milliseconds: 1));
      adapter.enqueue(ScriptedAnswer.json({'v': 2}));
      final stale = await dio.get<dynamic>('/m', options: _cached());
      expect(stale.data, {'v': 2});
      expect(adapter.calls, hasLength(2));
    });

    test(
      'the request\'s own policy sets how long the entry is fresh',
      () async {
        const short = HttpCachePolicy(ttl: Duration(minutes: 1));
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        await dio.get<dynamic>('/m', options: _cached(policy: short));
        final entry = store.entries[_keyM]!;
        expect(entry.expiresAt, now.add(const Duration(minutes: 1)));
      },
    );

    test(
      'a fresh hit never reaches the interceptors behind the cache',
      () async {
        final probe = _Probe();
        dio = buildClient(between: [probe]);
        await prime();
        expect((probe.requests, probe.responses, probe.errors), (1, 1, 0));
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.extra[SkyNetExtra.cacheResult], 'fresh');
        expect((probe.requests, probe.responses, probe.errors), (1, 1, 0));
      },
    );

    test(
      'a hit is a whole response: status, headers and the request',
      () async {
        await prime(
          headers: {
            'etag': ['"a"'],
            'x-multi': ['1', '2'],
          },
        );
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.statusCode, 200);
        expect(r.headers['etag'], ['"a"']);
        expect(r.headers['X-Multi'], ['1', '2']);
        expect(r.headers[Headers.contentTypeHeader], [
          'application/json; charset=utf-8',
        ]);
        expect(r.isRedirect, isFalse);
        expect(r.requestOptions.uri, Uri.parse('$_base/m'));
        expect(r.requestOptions.extra[SkyNetExtra.cache], same(_sixHours));
        _expectNoLeftovers(r);
      },
    );

    test('a hit keeps the header case the request asks for', () async {
      await prime();
      final preserved = await dio.get<dynamic>(
        '/m',
        options: _cached().copyWith(preserveHeaderCase: true),
      );
      expect(preserved.headers.preserveHeaderCase, isTrue);
      final plain = await dio.get<dynamic>('/m', options: _cached());
      expect(plain.headers.preserveHeaderCase, isFalse);
    });

    test('the cached bytes are the raw body, decoded per caller', () async {
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final asMap = await dio.get<Map<String, dynamic>>(
        '/m',
        options: _cached(),
      );
      expect(asMap.data, {'v': 1});
      final asText = await dio.get<String>('/m', options: _cached());
      expect(asText.data, '{"v":1}');
      expect(asText.extra[SkyNetExtra.cacheResult], 'fresh');
      final asBytes = await dio.get<List<int>>(
        '/m',
        options: _cached(responseType: ResponseType.bytes),
      );
      expect(asBytes.data, isA<Uint8List>());
      expect(asBytes.data, _v1Bytes);
      expect(adapter.calls, hasLength(1));
    });

    test('a caller\'s own responseDecoder reads the cached bytes', () async {
      await prime();
      final seen = <int>[];
      final r = await dio.get<String>(
        '/m',
        options: _cached().copyWith(
          responseDecoder: (bytes, options, body) {
            seen.addAll(bytes);
            return 'decoded by the caller';
          },
        ),
      );
      expect(r.data, 'decoded by the caller');
      expect(seen, _v1Bytes);
      expect(r.extra[SkyNetExtra.cacheResult], 'fresh');
    });

    test(
      'an empty body without a content type stays an empty string',
      () async {
        adapter.enqueue(ScriptedAnswer.bytes(const []));
        final network = await dio.get<dynamic>('/m', options: _cached());
        expect(network.data, '');
        expect(network.extra[SkyNetExtra.cacheResult], 'stored');
        final hit = await dio.get<dynamic>('/m', options: _cached());
        expect(hit.data, '');
        expect(hit.extra[SkyNetExtra.cacheResult], 'fresh');
        expect(adapter.calls, hasLength(1));
      },
    );

    test('a different query is a different entry', () async {
      adapter
        ..enqueue(ScriptedAnswer.json({'p': 1}))
        ..enqueue(ScriptedAnswer.json({'p': 2}));
      await dio.get<dynamic>(
        '/m',
        queryParameters: {'page': 1},
        options: _cached(),
      );
      final second = await dio.get<dynamic>(
        '/m',
        queryParameters: {'page': 2},
        options: _cached(),
      );
      expect(second.data, {'p': 2});
      final again = await dio.get<dynamic>(
        '/m',
        queryParameters: {'page': 1},
        options: _cached(),
      );
      expect(again.data, {'p': 1});
      expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(2));
    });

    test('the key includes Accept-Language', () async {
      adapter
        ..enqueue(ScriptedAnswer.json({'l': 'en'}))
        ..enqueue(ScriptedAnswer.json({'l': 'hi'}));
      await dio.get<dynamic>('/m', options: _cached(language: 'en'));
      await dio.get<dynamic>('/m', options: _cached(language: 'hi'));
      expect(adapter.calls, hasLength(2));
      expect(store.entries.keys, unorderedEquals(['$_keyM\nen', '$_keyM\nhi']));
      final en = await dio.get<dynamic>('/m', options: _cached(language: 'en'));
      final hi = await dio.get<dynamic>('/m', options: _cached(language: 'hi'));
      expect(en.data, {'l': 'en'});
      expect(hi.data, {'l': 'hi'});
      expect(en.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(hi.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(2));
    });

    test('an entry that cannot be read back is fetched again', () async {
      store.entries[_keyM] = CachedResponse(
        statusCode: 200,
        headers: const {
          'content-type': ['application/json'],
        },
        body: Uint8List.fromList(utf8.encode('{broken')),
        storedAt: now,
        expiresAt: now.add(const Duration(hours: 1)),
        etag: '"stale-validator"',
      );
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      expect(
        adapter.calls.single.headers.containsKey('if-none-match'),
        isFalse,
        reason: 'a damaged entry is not used to ask the server',
      );
      expect(store.entries[_keyM]!.body, _v1Bytes);
    });
  });

  group('a stale entry', () {
    test(
      'a stale entry revalidates with If-None-Match and a 304 serves the cache',
      () async {
        await prime();
        pass(const Duration(hours: 7));
        adapter.enqueue(_notModified());
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(adapter.calls, hasLength(2));
        expect(adapter.calls[1].headers['if-none-match'], '"a"');
        expect(
          adapter.calls[1].headers.containsKey('if-modified-since'),
          isFalse,
        );
        expect(r.data, {'v': 1});
        expect(r.statusCode, 200);
        expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
        final entry = store.entries[_keyM]!;
        expect(entry.expiresAt, now.add(const Duration(hours: 6)));
        expect(entry.storedAt, now);
        _expectNoLeftovers(r);
        // The confirmed entry is fresh again, for a full ttl.
        pass(const Duration(hours: 5));
        final again = await dio.get<dynamic>('/m', options: _cached());
        expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
        expect(adapter.calls, hasLength(2));
      },
    );

    test('a ttl of zero asks the server every time', () async {
      const always = HttpCachePolicy(ttl: Duration.zero);
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 1},
          headers: {
            'etag': ['"a"'],
          },
        ),
      );
      await dio.get<dynamic>('/m', options: _cached(policy: always));
      adapter.enqueue(_notModified());
      final r = await dio.get<dynamic>('/m', options: _cached(policy: always));
      expect(adapter.calls[1].headers['if-none-match'], '"a"');
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(r.data, {'v': 1});
    });

    test('Last-Modified becomes If-Modified-Since', () async {
      const date = 'Wed, 21 Oct 2015 07:28:00 GMT';
      await prime(
        headers: {
          'last-modified': [date],
        },
      );
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls[1].headers['if-modified-since'], date);
      expect(adapter.calls[1].headers.containsKey('if-none-match'), isFalse);
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(r.data, {'v': 1});
    });

    test('an entry with both validators sends both', () async {
      const date = 'Wed, 21 Oct 2015 07:28:00 GMT';
      await prime(
        headers: {
          'etag': ['"a"'],
          'last-modified': [date],
        },
      );
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls[1].headers['if-none-match'], '"a"');
      expect(adapter.calls[1].headers['if-modified-since'], date);
    });

    test('an entry with no validator is fetched in full', () async {
      await prime(headers: const {});
      pass(const Duration(hours: 7));
      adapter.enqueue(ScriptedAnswer.json({'v': 2}));
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls[1].headers.containsKey('if-none-match'), isFalse);
      expect(
        adapter.calls[1].headers.containsKey('if-modified-since'),
        isFalse,
      );
      expect(r.data, {'v': 2});
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
    });

    test('a 200 on revalidation replaces the entry', () async {
      await prime();
      pass(const Duration(hours: 7));
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 2},
          headers: {
            'etag': ['"b"'],
          },
        ),
      );
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls[1].headers['if-none-match'], '"a"');
      expect(r.data, {'v': 2});
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      _expectNoLeftovers(r);
      final entry = store.entries[_keyM]!;
      expect(entry.body, utf8.encode('{"v":2}'));
      expect(entry.etag, '"b"');
      expect(entry.storedAt, now);
      expect(entry.expiresAt, now.add(const Duration(hours: 6)));
      pass(const Duration(hours: 1));
      final again = await dio.get<dynamic>('/m', options: _cached());
      expect(again.data, {'v': 2});
      expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(2));
    });

    test('a replaced entry loses the old validators', () async {
      await prime(
        headers: {
          'etag': ['"a"'],
          'last-modified': ['Wed, 21 Oct 2015 07:28:00 GMT'],
        },
      );
      pass(const Duration(hours: 7));
      adapter.enqueue(ScriptedAnswer.json({'v': 2}));
      await dio.get<dynamic>('/m', options: _cached());
      final entry = store.entries[_keyM]!;
      expect(entry.etag, isNull);
      expect(entry.lastModified, isNull);
    });

    test('a 304 makes the entry the newest, so prune keeps it', () async {
      final memory = MemoryHttpCacheStore();
      dio = buildClient(cache: memory);
      adapter.enqueue(
        ScriptedAnswer.json(
          {'p': 'a'},
          headers: {
            'etag': ['"a"'],
          },
        ),
      );
      await dio.get<dynamic>('/a', options: _cached());
      pass(const Duration(hours: 1));
      adapter.enqueue(ScriptedAnswer.json({'p': 'b'}));
      await dio.get<dynamic>('/b', options: _cached());
      pass(const Duration(hours: 6));
      adapter.enqueue(_notModified());
      final r = await dio.get<dynamic>('/a', options: _cached());
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      await memory.prune(maxEntries: 1);
      expect(await memory.read('GET $_base/a'), isNotNull);
      expect(await memory.read('GET $_base/b'), isNull);
    });

    test('a 304 merges its headers into the stored ones', () async {
      await prime(
        headers: {
          'etag': ['"a"'],
          'cache-control': ['max-age=60'],
          'x-keep': ['1'],
          'X-Trace': ['t1'],
          'content-length': ['7'],
        },
      );
      pass(const Duration(hours: 7));
      adapter.enqueue(
        _notModified(
          headers: {
            'ETag': ['"a2"'],
            'x-trace': ['t2'],
            'cache-control': ['max-age=120'],
            'date': ['Thu, 22 Oct 2026 19:00:00 GMT'],
            'content-length': ['0'],
            'content-type': ['text/html'],
            'content-encoding': ['br'],
          },
        ),
      );
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.data, {'v': 1}, reason: 'the content type is still JSON');
      final entry = store.entries[_keyM]!;
      expect(entry.headers['etag'], ['"a2"']);
      expect(
        entry.headers.keys.where((name) => name.toLowerCase() == 'etag'),
        hasLength(1),
        reason: 'a name is replaced whatever its case',
      );
      expect(entry.headers['cache-control'], ['max-age=120']);
      expect(entry.headers['X-Trace'], ['t2'], reason: 'it keeps its spelling');
      expect(
        entry.headers.keys.where((name) => name.toLowerCase() == 'x-trace'),
        hasLength(1),
      );
      expect(entry.headers['date'], ['Thu, 22 Oct 2026 19:00:00 GMT']);
      expect(entry.headers['x-keep'], ['1']);
      expect(entry.headers['content-length'], ['7']);
      expect(entry.headers['content-type'], [
        'application/json; charset=utf-8',
      ]);
      expect(entry.headers.containsKey('content-encoding'), isFalse);
      expect(entry.etag, '"a2"');
      expect(r.headers['etag'], ['"a2"']);
      // The next revalidation asks with the new validator.
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls[2].headers['if-none-match'], '"a2"');
    });

    test('a 304 that brings a new Last-Modified updates it', () async {
      await prime(
        headers: {
          'last-modified': ['Wed, 21 Oct 2015 07:28:00 GMT'],
        },
      );
      pass(const Duration(hours: 7));
      adapter.enqueue(
        _notModified(
          headers: {
            'last-modified': ['Thu, 22 Oct 2015 07:28:00 GMT'],
          },
        ),
      );
      await dio.get<dynamic>('/m', options: _cached());
      expect(
        store.entries[_keyM]!.lastModified,
        'Thu, 22 Oct 2015 07:28:00 GMT',
      );
    });

    test(
      'a 304 settles the request: the error handlers behind never see it',
      () async {
        final probe = _Probe();
        dio = buildClient(between: [probe]);
        await prime();
        pass(const Duration(hours: 7));
        adapter.enqueue(_notModified());
        await dio.get<dynamic>('/m', options: _cached());
        expect(probe.errors, 0);
        expect(probe.requests, 2, reason: 'the conditional request went out');
      },
    );

    test(
      'a 304 that the request\'s validateStatus accepts is revalidated too',
      () async {
        await prime();
        pass(const Duration(hours: 7));
        adapter.enqueue(_notModified());
        final r = await dio.get<dynamic>(
          '/m',
          options: _cached(validateStatus: (s) => s != null && s < 500),
        );
        expect(r.statusCode, 200);
        expect(r.data, {'v': 1});
        expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
        expect(
          store.writes,
          [_keyM, _keyM],
          reason:
              'the first answer and the refresh; the write step leaves a '
              'revalidated answer alone',
        );
        final entry = store.entries[_keyM]!;
        expect(entry.storedAt, now);
        expect(entry.expiresAt, now.add(const Duration(hours: 6)));
        _expectNoLeftovers(r);
      },
    );

    test('only a bad response is a 304 to settle', () async {
      final raw = _RawFailureAdapter(adapter);
      dio = buildClient(over: raw);
      await prime();
      pass(const Duration(hours: 7));
      raw.failureFor = (options) => DioException(
        requestOptions: options,
        type: DioExceptionType.unknown,
        response: Response<dynamic>(requestOptions: options, statusCode: 304),
      );
      final error = await _failureOf(
        dio.get<dynamic>('/m', options: _cached()),
      );
      expect(error.type, DioExceptionType.unknown);
    });

    test('a 304 with no entry kept is an ordinary error', () async {
      adapter.enqueue(_notModified());
      final error = await _failureOf(
        dio.get<dynamic>(
          '/m',
          options: _cached().copyWith(headers: {'If-None-Match': '"mine"'}),
        ),
      );
      expect(error.type, DioExceptionType.badResponse);
      expect(error.response?.statusCode, 304);
    });

    test(
      'a 304 for a caller who cannot decode the entry fails as the 200 would',
      () async {
        await prime();
        pass(const Duration(hours: 7));
        adapter.enqueue(_notModified());
        // dio reads the (empty) body of the 304 too, so the decoder must get
        // through that to let the cache see the 304 at all.
        final error = await _failureOf(
          dio.get<String>(
            '/m',
            options: _cached().copyWith(
              responseDecoder: (bytes, options, body) => bytes.isEmpty
                  ? ''
                  : throw const FormatException('cannot decode'),
            ),
          ),
        );
        expect(error.type, DioExceptionType.unknown);
        expect(error.error, isA<FormatException>());
        expect(
          error.requestOptions.extra.values.whereType<CachedResponse>(),
          isEmpty,
        );
        expect(
          store.entries[_keyM]!.storedAt,
          now,
          reason: 'the server\'s confirmation is kept all the same',
        );
      },
    );

    test('the same when the request accepts the 304 as a response', () async {
      await prime();
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      final error = await _failureOf(
        dio.get<String>(
          '/m',
          options: _cached(validateStatus: (s) => s != null && s < 500)
              .copyWith(
                responseDecoder: (bytes, options, body) => bytes.isEmpty
                    ? ''
                    : throw const FormatException('cannot decode'),
              ),
        ),
      );
      expect(error.type, DioExceptionType.unknown);
      expect(error.error, isA<FormatException>());
      expect(store.entries[_keyM]!.storedAt, now);
    });
  });

  group('storing', () {
    test('no-store is never written', () async {
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 1},
          headers: {
            'cache-control': ['no-store'],
          },
        ),
      );
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'miss');
      expect(store.entries, isEmpty);
      expect(store.writes, isEmpty);
      adapter.enqueue(ScriptedAnswer.json({'v': 2}));
      final again = await dio.get<dynamic>('/m', options: _cached());
      expect(again.data, {'v': 2});
      expect(adapter.calls, hasLength(2));
      _expectNoLeftovers(r);
    });

    for (final directives in [
      ['No-Store'],
      ['private, no-store, max-age=0'],
      ['max-age=60 , NO-STORE'],
      ['public', 'no-store'],
    ]) {
      test('no-store is found in $directives', () async {
        adapter.enqueue(
          ScriptedAnswer.json({'v': 1}, headers: {'cache-control': directives}),
        );
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.extra[SkyNetExtra.cacheResult], 'miss');
        expect(store.entries, isEmpty);
      });
    }

    for (final directives in [
      'max-age=0',
      'no-cache',
      'private',
      'public, max-age=60',
      'max-age=60, x-no-store=1',
    ]) {
      test('"$directives" does not keep a response out of the cache', () async {
        adapter.enqueue(
          ScriptedAnswer.json(
            {'v': 1},
            headers: {
              'cache-control': [directives],
            },
          ),
        );
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.extra[SkyNetExtra.cacheResult], 'stored');
        expect(store.entries.keys, [_keyM]);
      });
    }

    for (final status in [203, 206]) {
      test('a $status is not stored', () async {
        adapter.enqueue(ScriptedAnswer.json({'v': 1}, status: status));
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.statusCode, status);
        expect(r.extra[SkyNetExtra.cacheResult], 'miss');
        expect(store.entries, isEmpty);
      });
    }

    test('a 404 that the request accepts is not stored', () async {
      adapter.enqueue(ScriptedAnswer.json({'e': 'gone'}, status: 404));
      final r = await dio.get<dynamic>(
        '/m',
        options: _cached(validateStatus: (s) => s != null && s < 500),
      );
      expect(r.statusCode, 404);
      expect(r.extra[SkyNetExtra.cacheResult], 'miss');
      expect(store.entries, isEmpty);
    });

    test(
      'a response with no raw body to keep is stored only if it is bytes',
      () async {
        dio = buildClient(transformer: FusedTransformer());
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        final json = await dio.get<dynamic>('/m', options: _cached());
        expect(json.extra[SkyNetExtra.cacheResult], 'miss');
        expect(store.entries, isEmpty);
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        final bytes = await dio.get<List<int>>(
          '/m',
          options: _cached(responseType: ResponseType.bytes),
        );
        expect(bytes.extra[SkyNetExtra.cacheResult], 'stored');
        expect(store.entries[_keyM]!.body, _v1Bytes);
      },
    );

    test('the response carries none of the cache\'s working state', () async {
      final r = await prime();
      _expectNoLeftovers(r);
      expect(adapter.calls.single.extra[SkyNetExtra.keepRawBody], isTrue);
    });
  });

  group('what the store costs a response', () {
    test('a write that never finishes does not delay the response', () async {
      store.writeGate = Completer<void>();
      final r = await prime().timeout(const Duration(seconds: 5));
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      expect(store.writes, [_keyM]);
      expect(store.entries, isEmpty, reason: 'the write is still waiting');
      store.writeGate!.complete();
      await pumpEventQueue();
      expect(store.entries.keys, [_keyM]);
    });

    test('nor does a write that refreshes an entry after a 304', () async {
      await prime();
      pass(const Duration(hours: 7));
      store.writeGate = Completer<void>();
      adapter.enqueue(_notModified());
      final r = await dio
          .get<dynamic>('/m', options: _cached())
          .timeout(const Duration(seconds: 5));
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(store.writes, [_keyM, _keyM]);
      store.writeGate!.complete();
      await pumpEventQueue();
      expect(store.entries[_keyM]!.storedAt, now);
    });

    for (final atOnce in [false, true]) {
      final how = atOnce ? 'thrown at once' : 'failed through its future';
      test('a write that fails is ignored ($how)', () async {
        store
          ..failWrites = StateError('disk full')
          ..failAtOnce = atOnce;
        final uncaught = <Object>[];
        final r = await runZonedGuarded(() async {
          final response = await prime();
          await pumpEventQueue();
          return response;
        }, (error, stack) => uncaught.add(error));
        expect(r?.data, {'v': 1});
        expect(r?.extra[SkyNetExtra.cacheResult], 'stored');
        expect(store.writes, [_keyM]);
        expect(uncaught, isEmpty);
      });

      test('a refresh write that fails is ignored ($how)', () async {
        await prime();
        pass(const Duration(hours: 7));
        store
          ..failWrites = StateError('disk full')
          ..failAtOnce = atOnce;
        adapter.enqueue(_notModified());
        final uncaught = <Object>[];
        final r = await runZonedGuarded(() async {
          final response = await dio.get<dynamic>('/m', options: _cached());
          await pumpEventQueue();
          return response;
        }, (error, stack) => uncaught.add(error));
        expect(r?.extra[SkyNetExtra.cacheResult], 'revalidated');
        expect(r?.data, {'v': 1});
        expect(uncaught, isEmpty);
      });

      test('a read that fails is a miss ($how)', () async {
        store
          ..failReads = StateError('corrupt')
          ..failAtOnce = atOnce;
        final r = await prime();
        expect(r.data, {'v': 1});
        expect(r.extra[SkyNetExtra.cacheResult], 'stored');
        expect(store.reads, [_keyM]);
      });
    }

    test('it never prunes', () async {
      await prime(); // a miss
      await dio.get<dynamic>('/m', options: _cached()); // a fresh hit
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      await dio.get<dynamic>('/m', options: _cached()); // a revalidation
      pass(const Duration(days: 1));
      adapter.enqueue(_connectionError);
      await dio.get<dynamic>('/m', options: _cached()); // a stale answer
      expect(store.prunes, 0);
    });
  });

  group('stale-if-error', () {
    // 1H's Ruling 35 (e): every failure passes the cache's clean-up, and dio
    // keeps a hand-built request's extra as it was given, a const map that
    // refuses every remove.
    test(
      'a request whose hand-built extra is const gets its own error',
      () async {
        adapter.enqueue(_connectionError);
        final failure = await _failureOf(
          dio.fetch<dynamic>(
            RequestOptions(
              path: '/m',
              baseUrl: _base,
              extra: const {'hand.built': true},
            ),
          ),
        );
        expect(failure.type, DioExceptionType.connectionError);
      },
    );

    test('a network failure serves a stale entry up to 7 days old', () async {
      await prime();
      pass(const Duration(days: 6));
      adapter.enqueue(_connectionError);
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.data, {'v': 1});
      expect(r.statusCode, 200);
      expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      expect(adapter.calls, hasLength(2));
      _expectNoLeftovers(r);
    });

    test('beyond maxStale the error is passed on', () async {
      await prime();
      pass(const Duration(days: 8));
      adapter.enqueue(_connectionError);
      final error = await _failureOf(
        dio.get<dynamic>('/m', options: _cached()),
      );
      expect(error.type, DioExceptionType.connectionError);
    });

    test(
      'maxStale counts from when the entry went stale, limit included',
      () async {
        await prime();
        pass(const Duration(hours: 6, days: 7));
        adapter.enqueue(_connectionError);
        final atLimit = await dio.get<dynamic>('/m', options: _cached());
        expect(atLimit.extra[SkyNetExtra.cacheResult], 'stale');
        pass(const Duration(milliseconds: 1));
        adapter.enqueue(_connectionError);
        final past = await _failureOf(
          dio.get<dynamic>('/m', options: _cached()),
        );
        expect(past.type, DioExceptionType.connectionError);
      },
    );

    test('the request\'s policy sets maxStale', () async {
      await prime();
      const tight = HttpCachePolicy(
        ttl: Duration(hours: 6),
        maxStale: Duration(hours: 1),
      );
      pass(const Duration(hours: 7));
      adapter.enqueue(_connectionError);
      final r = await dio.get<dynamic>('/m', options: _cached(policy: tight));
      expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      pass(const Duration(milliseconds: 1));
      adapter.enqueue(_connectionError);
      final past = await _failureOf(
        dio.get<dynamic>('/m', options: _cached(policy: tight)),
      );
      expect(past.type, DioExceptionType.connectionError);
    });

    test('a policy with staleIfError off never serves stale', () async {
      await prime();
      pass(const Duration(days: 1));
      adapter.enqueue(_connectionError);
      final error = await _failureOf(
        dio.get<dynamic>(
          '/m',
          options: _cached(
            policy: const HttpCachePolicy(
              ttl: Duration(hours: 6),
              staleIfError: false,
            ),
          ),
        ),
      );
      expect(error.type, DioExceptionType.connectionError);
    });

    test('an entry with no validator serves stale too', () async {
      await prime(headers: const {});
      pass(const Duration(days: 1));
      adapter.enqueue(_connectionError);
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      expect(r.data, {'v': 1});
    });

    test('with no entry the error is passed on', () async {
      adapter.enqueue(_connectionError);
      final error = await _failureOf(
        dio.get<dynamic>('/m', options: _cached()),
      );
      expect(error.type, DioExceptionType.connectionError);
    });

    for (final type in [
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      test('a ${type.name} is answered from the stale entry', () async {
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(ScriptedAnswer.error(type));
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.extra[SkyNetExtra.cacheResult], 'stale');
        expect(r.data, {'v': 1});
      });
    }

    for (final status in [500, 502, 503, 504, 599]) {
      test('a $status is answered from the stale entry', () async {
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(ScriptedAnswer.json({'e': status}, status: status));
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.extra[SkyNetExtra.cacheResult], 'stale');
        expect(r.data, {'v': 1});
        expect(r.statusCode, 200);
      });
    }

    for (final status in [400, 401, 403, 404, 408, 429]) {
      test('a $status is passed on', () async {
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(ScriptedAnswer.json({'e': status}, status: status));
        final error = await _failureOf(
          dio.get<dynamic>('/m', options: _cached()),
        );
        expect(error.response?.statusCode, status);
      });
    }

    for (final type in [
      DioExceptionType.badCertificate,
      DioExceptionType.cancel,
      DioExceptionType.transformTimeout,
      DioExceptionType.unknown,
    ]) {
      test('a ${type.name} is passed on', () async {
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(ScriptedAnswer.error(type));
        final error = await _failureOf(
          dio.get<dynamic>('/m', options: _cached()),
        );
        expect(error.type, type);
      });
    }

    test(
      'a connection that breaks after the headers is a transport error',
      () async {
        final raw = _RawFailureAdapter(adapter);
        dio = buildClient(over: raw);
        await prime();
        pass(const Duration(days: 1));
        // dio reports these as `unknown` with the dart:io error inside.
        for (final failure in <Object>[
          const SocketException('Connection reset by peer'),
          const HttpException('Connection closed while receiving data'),
        ]) {
          raw.failure = failure;
          final r = await dio.get<dynamic>('/m', options: _cached());
          expect(r.extra[SkyNetExtra.cacheResult], 'stale', reason: '$failure');
        }
      },
    );

    test(
      'an unknown error that is not a broken connection is passed on',
      () async {
        final raw = _RawFailureAdapter(adapter);
        dio = buildClient(over: raw);
        await prime();
        pass(const Duration(days: 1));
        for (final failure in <Object>[
          const FormatException('not JSON'),
          const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
          StateError('a bug'),
        ]) {
          raw.failure = failure;
          final error = await _failureOf(
            dio.get<dynamic>('/m', options: _cached()),
          );
          expect(error.type, DioExceptionType.unknown, reason: '$failure');
          expect(error.error, failure);
        }
      },
    );

    test(
      'a redirect loop or limit is not an outage, and is passed on',
      () async {
        // A RedirectException is an HttpException, but it is the server's
        // answer, not a broken connection.
        final raw = _RawFailureAdapter(adapter);
        dio = buildClient(over: raw);
        await prime();
        pass(const Duration(days: 1));
        for (final redirect in const [
          RedirectException('Redirect loop detected', []),
          RedirectException('Redirect limit exceeded', []),
        ]) {
          raw.failure = redirect;
          final error = await _failureOf(
            dio.get<dynamic>('/m', options: _cached()),
          );
          expect(error.type, DioExceptionType.unknown, reason: '$redirect');
          expect(error.error, redirect);
        }
      },
    );

    test(
      'a cancelled request is passed on, not answered from the stale entry',
      () async {
        await prime();
        pass(const Duration(days: 1));
        final gate = Completer<ScriptedAnswer>();
        adapter.enqueue(ScriptedAnswer.hold(gate));
        final token = CancelToken();
        final failure = _failureOf(
          dio.get<dynamic>('/m', options: _cached(), cancelToken: token),
        );
        await _until(() => adapter.calls.length == 2);
        token.cancel('no longer needed');
        final error = await failure;
        expect(error.type, DioExceptionType.cancel);
        expect(adapter.cancels, 1);
      },
    );

    test('a 5xx the request accepts is an answer, not an error', () async {
      await prime();
      pass(const Duration(days: 1));
      adapter.enqueue(ScriptedAnswer.json({'e': 'down'}, status: 503));
      final r = await dio.get<dynamic>(
        '/m',
        options: _cached(validateStatus: (_) => true),
      );
      expect(r.statusCode, 503);
      expect(r.data, {'e': 'down'});
      expect(r.extra[SkyNetExtra.cacheResult], 'miss');
    });

    test(
      'the cache alone serves no stale: that is the other interceptor',
      () async {
        dio = buildClient(stale: false);
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(_connectionError);
        final network = await _failureOf(
          dio.get<dynamic>('/m', options: _cached()),
        );
        expect(network.type, DioExceptionType.connectionError);
        adapter.enqueue(ScriptedAnswer.json({'e': 1}, status: 503));
        final unavailable = await _failureOf(
          dio.get<dynamic>('/m', options: _cached()),
        );
        expect(unavailable.response?.statusCode, 503);
      },
    );

    test(
      'a stale entry the caller cannot decode leaves the error to be seen',
      () async {
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(_connectionError);
        final error = await _failureOf(
          dio.get<String>(
            '/m',
            options: _cached().copyWith(
              responseDecoder: (bytes, options, body) =>
                  throw const FormatException('cannot decode'),
            ),
          ),
        );
        expect(error.type, DioExceptionType.connectionError);
      },
    );

    test('an error that is passed on carries none of the cache\'s working '
        'state', () async {
      // An error a screen keeps must not keep a stored body alive with it.
      await prime();
      pass(const Duration(days: 1));

      // A 404, with the stale entry kept for a conditional request.
      adapter.enqueue(ScriptedAnswer.json({'e': 'gone'}, status: 404));
      final gone = await _failureOf(dio.get<dynamic>('/m', options: _cached()));
      expect(gone.response?.statusCode, 404);
      _expectNoLeftoversOn(gone.requestOptions);

      // An outage whose stale entry the caller cannot decode.
      adapter.enqueue(_connectionError);
      final undecodable = await _failureOf(
        dio.get<String>(
          '/m',
          options: _cached().copyWith(
            responseDecoder: (bytes, options, body) =>
                throw const FormatException('cannot decode'),
          ),
        ),
      );
      expect(undecodable.type, DioExceptionType.connectionError);
      _expectNoLeftoversOn(undecodable.requestOptions);

      // An outage with nothing stored for the address.
      adapter.enqueue(_connectionError);
      final unknown = await _failureOf(
        dio.get<dynamic>('/other', options: _cached()),
      );
      expect(unknown.type, DioExceptionType.connectionError);
      _expectNoLeftoversOn(unknown.requestOptions);
    });

    test(
      'a stale answer is a copy of the entry, whatever the caller does to it',
      () async {
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(_connectionError);
        final r = await dio.get<List<int>>(
          '/m',
          options: _cached(responseType: ResponseType.bytes),
        );
        expect(r.extra[SkyNetExtra.cacheResult], 'stale');
        final bytes = r.data! as Uint8List;
        expect(bytes, _v1Bytes);
        bytes.fillRange(0, bytes.length, 0);
        r.headers.add('x-added', 'by the caller');
        expect(store.entries[_keyM]!.body, _v1Bytes);
        expect(store.entries[_keyM]!.headers.containsKey('x-added'), isFalse);
      },
    );
  });

  group('retry in front of stale-if-error', () {
    setUp(() => dio = buildClient(retry: true));

    test('a failure is retried before the stale entry is served', () async {
      await prime();
      pass(const Duration(days: 1));
      // A connection error and then a 200: the new body, no stale entry.
      adapter
        ..enqueue(_connectionError)
        ..enqueue(ScriptedAnswer.json({'v': 2}));
      final healed = await dio.get<dynamic>('/m', options: _cached());
      expect(healed.data, {'v': 2});
      expect(healed.extra[SkyNetExtra.cacheResult], 'stored');
      expect(adapter.calls, hasLength(3));
      expect(store.entries[_keyM]!.body, utf8.encode('{"v":2}'));

      // Three connection errors: the stale entry, but only once the second
      // retry has failed. The last attempt is held to see that.
      pass(const Duration(days: 1));
      final gate = Completer<ScriptedAnswer>();
      adapter
        ..enqueue(_connectionError)
        ..enqueue(_connectionError)
        ..enqueue(ScriptedAnswer.hold(gate));
      final outcome = _start(dio.get<dynamic>('/m', options: _cached()));
      await _until(() => adapter.calls.length == 6);
      await pumpEventQueue(times: 50);
      expect(adapter.calls, hasLength(6), reason: 'the send and two retries');
      expect(outcome.response, isNull, reason: 'the last retry is in flight');
      expect(outcome.failure, isNull);
      gate.complete(_connectionError);
      await _until(() => outcome.response != null || outcome.failure != null);
      final stale = outcome.response!;
      expect(stale.extra[SkyNetExtra.cacheResult], 'stale');
      expect(stale.data, {'v': 2});
      expect(adapter.calls, hasLength(6));
    });

    test(
      'a connection that breaks is retried before the stale entry is served',
      () async {
        // A pooled connection the server resets after the request went out:
        // dio reports it as `unknown`, with dart:io's HttpException inside.
        final raw = _RawFailureAdapter(adapter);
        dio = buildClient(over: raw, retry: true);
        await prime();
        pass(const Duration(days: 1));
        var sends = 0;
        raw.failureFor = (_) => sends++ == 0
            ? const HttpException('Connection reset by peer')
            : null;
        adapter.enqueue(ScriptedAnswer.json({'v': 2}));
        final healed = await dio.get<dynamic>('/m', options: _cached());
        expect(healed.data, {'v': 2}, reason: 'the retry\'s answer');
        expect(healed.extra[SkyNetExtra.cacheResult], 'stored');
        expect(sends, 2, reason: 'the send, and one retry');
        _expectNoLeftovers(healed);
      },
    );

    test('a 5xx is retried before the stale entry is served too', () async {
      await prime();
      pass(const Duration(days: 1));
      final unavailable = ScriptedAnswer.json({'e': 1}, status: 503);
      adapter
        ..enqueue(unavailable)
        ..enqueue(unavailable)
        ..enqueue(unavailable);
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls, hasLength(4));
      expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      expect(r.data, {'v': 1});
    });

    test(
      'a request that must not be retried is answered stale at once',
      () async {
        await prime();
        pass(const Duration(days: 1));
        adapter.enqueue(_connectionError);
        final r = await dio.get<dynamic>(
          '/m',
          options: _cached(extra: {SkyNetExtra.noRetry: true}),
        );
        expect(adapter.calls, hasLength(2));
        expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      },
    );

    test(
      'a retry asks conditionally too, and a 304 on it is revalidated',
      () async {
        await prime();
        pass(const Duration(hours: 7));
        adapter
          ..enqueue(ScriptedAnswer.json({'e': 1}, status: 503))
          ..enqueue(_notModified());
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(adapter.calls, hasLength(3));
        expect(adapter.calls[1].headers['if-none-match'], '"a"');
        expect(adapter.calls[2].headers['if-none-match'], '"a"');
        expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
        expect(r.data, {'v': 1});
        expect(store.entries[_keyM]!.storedAt, now);
        _expectNoLeftovers(r);
      },
    );

    test('a retry whose read finds nothing settles a 304 from the entry the '
        'first send kept', () async {
      await prime();
      pass(const Duration(hours: 7));
      // The send finds the stale entry and asks with its validators. The
      // retry's read finds nothing, as after a prune or a failed read, and
      // the retry still carries those validators.
      store.forgetAfter = store.reads.length + 1;
      adapter
        ..enqueue(ScriptedAnswer.json({'e': 1}, status: 503))
        ..enqueue(_notModified());
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(store.reads, hasLength(3), reason: 'prime, the send, the retry');
      expect(adapter.calls, hasLength(3));
      expect(adapter.calls[2].headers['if-none-match'], '"a"');
      expect(r.statusCode, 200);
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(r.data, {'v': 1});
      expect(store.entries[_keyM]!.storedAt, now, reason: 'kept again');
      _expectNoLeftovers(r);
    });

    test(
      'a retry that finds a fresh entry stored meanwhile is answered from it',
      () async {
        await prime();
        pass(const Duration(hours: 7));
        final gate = Completer<ScriptedAnswer>();
        adapter.enqueue(ScriptedAnswer.hold(gate));
        final outcome = _start(dio.get<dynamic>('/m', options: _cached()));
        await _until(() => adapter.calls.length == 2);
        expect(adapter.calls, hasLength(2), reason: 'the conditional request');
        // Another request has refreshed the entry while this one was out.
        store.entries[_keyM] = CachedResponse(
          statusCode: 200,
          headers: const {
            'content-type': ['application/json'],
          },
          body: Uint8List.fromList(utf8.encode('{"v":2}')),
          storedAt: now,
          expiresAt: now.add(const Duration(hours: 6)),
        );
        gate.complete(ScriptedAnswer.json({'e': 1}, status: 503));
        await _until(() => outcome.response != null || outcome.failure != null);
        final r = outcome.response!;
        expect(r.extra[SkyNetExtra.cacheResult], 'fresh');
        expect(r.data, {'v': 2});
        expect(adapter.calls, hasLength(2), reason: 'the retry never left');
        _expectNoLeftovers(r);
      },
    );

    test('a request cancelled while a retry waits is not answered stale', () {
      fakeAsync((async) {
        final scripted = ScriptedAdapter()
          ..enqueue(_connectionError)
          ..enqueue(_connectionError);
        final spy = _SpyStore()
          ..entries[_keyM] = CachedResponse(
            statusCode: 200,
            headers: const {
              'content-type': ['application/json'],
            },
            body: Uint8List.fromList(utf8.encode('{"v":1}')),
            storedAt: now.subtract(const Duration(days: 2)),
            expiresAt: now.subtract(const Duration(days: 1)),
          );
        final client = buildClient(
          over: scripted,
          cache: spy,
          retry: true,
          retryPolicy: const RetryPolicy(),
        );
        final token = CancelToken();
        final outcome = _start(
          client.get<dynamic>('/m', options: _cached(), cancelToken: token),
        );
        async.elapse(const Duration(milliseconds: 100));
        expect(scripted.calls, hasLength(1), reason: 'the retry is waiting');
        expect(outcome.response, isNull);
        token.cancel('no longer needed');
        async.elapse(const Duration(milliseconds: 10));
        expect(outcome.response, isNull, reason: 'no stale answer');
        final failure = outcome.failure;
        expect(failure, isA<DioException>());
        expect((failure! as DioException).type, DioExceptionType.cancel);
        async.elapse(const Duration(minutes: 1));
        expect(
          scripted.calls,
          hasLength(1),
          reason: 'nothing is sent after it',
        );
      });
    });

    test(
      'a retry that fails with a client error passes that error on',
      () async {
        await prime();
        pass(const Duration(days: 1));
        adapter
          ..enqueue(_connectionError)
          ..enqueue(ScriptedAnswer.json({'e': 'gone'}, status: 404));
        final error = await _failureOf(
          dio.get<dynamic>('/m', options: _cached()),
        );
        expect(error.response?.statusCode, 404);
        expect(adapter.calls, hasLength(3));
      },
    );
  });

  group('behind the coalescing interceptor', () {
    setUp(() => dio = buildClient(coalescing: true, retry: true));

    test('a fresh hit answers every caller, each decoded for itself', () async {
      await prime();
      final (map, text, bytes) = await (
        dio.get<Map<String, dynamic>>('/m', options: _cached()),
        dio.get<String>('/m', options: _cached()),
        dio.get<List<int>>(
          '/m',
          options: _cached(responseType: ResponseType.bytes),
        ),
      ).wait;
      expect(map.data, {'v': 1});
      expect(text.data, '{"v":1}');
      expect(bytes.data, _v1Bytes);
      for (final r in [map, text, bytes]) {
        expect(r.extra[SkyNetExtra.cacheResult], 'fresh');
      }
      expect(adapter.calls, hasLength(1), reason: 'only the first fetch');
    });

    test('one network call is stored once for every caller', () async {
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 1},
          headers: {
            'etag': ['"a"'],
          },
        ),
      );
      final (map, text) = await (
        dio.get<Map<String, dynamic>>('/m', options: _cached()),
        dio.get<String>('/m', options: _cached()),
      ).wait;
      expect(map.data, {'v': 1});
      expect(text.data, '{"v":1}');
      expect(map.extra[SkyNetExtra.cacheResult], 'stored');
      expect(text.extra[SkyNetExtra.cacheResult], 'stored');
      expect(adapter.calls, hasLength(1));
      expect(store.writes, [_keyM]);
    });

    test(
      'a 304 revalidates for every caller with one conditional request',
      () async {
        await prime();
        pass(const Duration(hours: 7));
        adapter.enqueue(_notModified());
        final (map, text) = await (
          dio.get<Map<String, dynamic>>('/m', options: _cached()),
          dio.get<String>('/m', options: _cached()),
        ).wait;
        expect(adapter.calls, hasLength(2));
        expect(adapter.calls[1].headers['if-none-match'], '"a"');
        expect(map.data, {'v': 1});
        expect(text.data, '{"v":1}');
        expect(map.extra[SkyNetExtra.cacheResult], 'revalidated');
        expect(text.extra[SkyNetExtra.cacheResult], 'revalidated');
        expect(store.entries[_keyM]!.storedAt, now);
      },
    );

    test(
      'a 304 that the first caller accepts as a response revalidates too',
      () async {
        await prime();
        pass(const Duration(hours: 7));
        adapter.enqueue(_notModified());
        final (lenient, strict) = await (
          dio.get<dynamic>(
            '/m',
            options: _cached(validateStatus: (s) => s != null && s < 500),
          ),
          dio.get<dynamic>('/m', options: _cached()),
        ).wait;
        expect(adapter.calls, hasLength(2));
        for (final r in [lenient, strict]) {
          expect(r.statusCode, 200);
          expect(r.data, {'v': 1});
          expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
        }
        expect(store.writes, [_keyM, _keyM]);
      },
    );

    test(
      'a failure answers every caller from the stale entry, after the retries',
      () async {
        await prime();
        pass(const Duration(days: 1));
        adapter
          ..enqueue(_connectionError)
          ..enqueue(_connectionError)
          ..enqueue(_connectionError);
        final (map, text) = await (
          dio.get<Map<String, dynamic>>('/m', options: _cached()),
          dio.get<String>('/m', options: _cached()),
        ).wait;
        expect(adapter.calls, hasLength(4));
        expect(map.data, {'v': 1});
        expect(text.data, '{"v":1}');
        expect(map.extra[SkyNetExtra.cacheResult], 'stale');
        expect(text.extra[SkyNetExtra.cacheResult], 'stale');
      },
    );

    test(
      'an empty fresh body answers a coalesced call with nothing to fail on',
      () async {
        adapter.enqueue(ScriptedAnswer.bytes(const []));
        await dio.get<dynamic>('/m', options: _cached());
        final (a, b) = await (
          dio.get<dynamic>('/m', options: _cached()),
          dio.get<dynamic>('/m', options: _cached()),
        ).wait;
        expect(a.data, '');
        expect(b.data, '');
        expect(a.extra[SkyNetExtra.cacheResult], 'fresh');
      },
    );
  });

  group('copies', () {
    /// Gives [r]'s bytes to the caller to scribble on, and checks that neither
    /// the store nor the next hit saw it.
    Future<void> expectCallerCannotReachTheStore(Response<List<int>> r) async {
      final bytes = r.data! as Uint8List;
      expect(bytes, _v1Bytes);
      bytes.fillRange(0, bytes.length, 0);
      expect(store.entries[_keyM]!.body, _v1Bytes);
    }

    Options asBytes() => _cached(responseType: ResponseType.bytes);

    test('a fresh hit hands out a copy of the body', () async {
      await prime();
      final first = await dio.get<List<int>>('/m', options: asBytes());
      expect(first.extra[SkyNetExtra.cacheResult], 'fresh');
      await expectCallerCannotReachTheStore(first);
      final second = await dio.get<List<int>>('/m', options: asBytes());
      expect(second.data, _v1Bytes);
    });

    test('a revalidated hit hands out a copy of the body', () async {
      await prime();
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      final r = await dio.get<List<int>>('/m', options: asBytes());
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      await expectCallerCannotReachTheStore(r);
    });

    test('a hit hands out its own headers', () async {
      await prime();
      final r = await dio.get<dynamic>('/m', options: _cached());
      r.headers.add('x-added', 'by the caller');
      r.headers['etag']!.add('"junk"');
      final entry = store.entries[_keyM]!;
      expect(entry.headers.containsKey('x-added'), isFalse);
      expect(entry.headers['etag'], ['"a"']);
    });

    test('a bytes response is stored as a copy of its data', () async {
      dio = buildClient(transformer: FusedTransformer());
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final r = await dio.get<List<int>>('/m', options: asBytes());
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      await expectCallerCannotReachTheStore(r);
    });

    test('a bytes response is stored as a copy of its raw body', () async {
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final r = await dio.get<List<int>>('/m', options: asBytes());
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      await expectCallerCannotReachTheStore(r);
    });

    test('the raw body is copied before it is stored', () async {
      final transformer = _CapturingTransformer();
      dio = buildClient(transformer: transformer);
      await prime();
      final chunk = transformer.captured!;
      expect(identical(store.entries[_keyM]!.body, chunk), isFalse);
      chunk.fillRange(0, chunk.length, 0);
      expect(store.entries[_keyM]!.body, _v1Bytes);
    });

    test(
      'the headers of a response are copied before they are stored',
      () async {
        final r = await prime();
        r.headers.add('x-added', 'by the caller');
        r.headers['etag']!.add('"junk"');
        final entry = store.entries[_keyM]!;
        expect(entry.headers.containsKey('x-added'), isFalse);
        expect(entry.headers['etag'], ['"a"']);
      },
    );
  });

  group('a bot-check page that the gate answers', () {
    test('a 200 check page on a cached request is never stored', () async {
      final gate = _FakeGate();
      dio = buildClient(between: [gate]);
      gate.dio = dio;
      adapter
        ..enqueue(_checkPage)
        ..enqueue(ScriptedAnswer.json({'v': 1}));
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.data, {'v': 1}, reason: 'the gate answered with the real page');
      expect(r.headers.value('x-check'), isNull);
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      expect(gate.resends, 1);
      expect(
        adapter.calls,
        hasLength(2),
        reason: 'the re-send went to the network: no check page was stored',
      );
      expect(store.writes, [_keyM], reason: 'one write, the real page\'s');
      expect(store.entries[_keyM]!.body, _v1Bytes);
      _expectNoLeftovers(r);
      final again = await dio.get<dynamic>('/m', options: _cached());
      expect(again.data, {'v': 1});
      expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(2));
    });

    test(
      'a raw body the first send left is not stored for the re-send',
      () async {
        final gate = _FakeGate();
        dio = buildClient(
          between: [gate],
          transformer: _ForgetfulTransformer(),
        );
        gate.dio = dio;
        adapter
          ..enqueue(_checkPage)
          ..enqueue(ScriptedAnswer.json({'v': 1}));
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.data, {'v': 1});
        expect(r.extra[SkyNetExtra.cacheResult], 'miss');
        expect(
          store.writes,
          isEmpty,
          reason: 'the bytes of the check page are not the real page\'s',
        );
      },
    );

    // 1H's Ruling 35 (a): a re-send carries the headers of the send before it,
    // the validators that send put on for its entry among them.
    test('a re-send after the store\'s entry changed its kind of validator '
        'asks with the new entry\'s alone', () async {
      const date = 'Wed, 21 Oct 2015 07:28:00 GMT';
      await prime(); // an entry with the ETag "a"
      pass(const Duration(hours: 7));
      final gate = _FakeGate(
        beforeResend: () => store.entries[_keyM] = CachedResponse(
          statusCode: 200,
          headers: const {
            'content-type': ['application/json'],
            'last-modified': [date],
          },
          body: _v1Bytes,
          storedAt: now,
          expiresAt: now.subtract(const Duration(hours: 1)),
          lastModified: date,
        ),
      );
      dio = buildClient(between: [gate]);
      gate.dio = dio;
      adapter
        ..enqueue(_checkPage)
        ..enqueue(_notModified());
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(gate.resends, 1);
      expect(adapter.calls[1].headers['if-none-match'], '"a"');
      final resent = adapter.calls[2].headers;
      expect(
        resent.containsKey('if-none-match'),
        isFalse,
        reason: 'the earlier entry\'s ETag is not asked with the new entry',
      );
      expect(resent['if-modified-since'], date);
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(r.data, {'v': 1});
    });

    test('a re-send whose entry is fresh but does not decode asks with no '
        'validator of the send before it', () async {
      await prime(); // an entry with the ETag "a"
      pass(const Duration(hours: 7));
      final gate = _FakeGate(
        beforeResend: () => store.entries[_keyM] = CachedResponse(
          statusCode: 200,
          headers: const {
            'content-type': ['application/json'],
          },
          body: Uint8List.fromList(utf8.encode('{broken')),
          storedAt: now,
          expiresAt: now.add(const Duration(hours: 1)),
          etag: '"b"',
        ),
      );
      dio = buildClient(between: [gate]);
      gate.dio = dio;
      adapter
        ..enqueue(_checkPage)
        ..enqueue(ScriptedAnswer.json({'v': 2}));
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls[1].headers['if-none-match'], '"a"');
      final resent = adapter.calls[2].headers;
      expect(resent.containsKey('if-none-match'), isFalse);
      expect(resent.containsKey('if-modified-since'), isFalse);
      expect(r.data, {'v': 2});
    });

    test('an unsolved check page the gate resolves is not stored', () async {
      final gate = _FakeGate(solves: false);
      dio = buildClient(between: [gate]);
      gate.dio = dio;
      adapter.enqueue(_checkPage);
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.statusCode, 200);
      expect(r.headers.value('x-check'), '1', reason: 'the page itself');
      expect(store.writes, isEmpty);
      expect(store.entries, isEmpty);
      // The next request is not answered with the check page.
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final next = await dio.get<dynamic>('/m', options: _cached());
      expect(next.data, {'v': 1});
      expect(next.extra[SkyNetExtra.cacheResult], 'stored');
      expect(adapter.calls, hasLength(2));
    });

    test('an unsolved check page leaves three of the cache\'s slots on its '
        'options: the key, the stale entry and its raw body', () async {
      // The gate answers with the page itself, which ends the response
      // handlers before the write step that clears these. They cannot go
      // sooner: a gate that solves the check sends the request again with a
      // copy of this extra, and that send needs the key and the entry. A change
      // to this list has to be deliberate.
      final gate = _FakeGate(solves: false);
      dio = buildClient(between: [gate]);
      gate.dio = dio;
      await prime();
      pass(const Duration(hours: 7));
      adapter.enqueue(_checkPage);
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.headers.value('x-check'), '1', reason: 'the page itself');
      final extra = r.requestOptions.extra;
      expect(
        extra.keys.where(
          (key) => key.startsWith('sky.cache.') || key == SkyNetExtra.rawBody,
        ),
        unorderedEquals(<String>[
          'sky.cache.key',
          'sky.cache.keptEntry',
          SkyNetExtra.rawBody,
        ]),
      );
      expect(extra['sky.cache.key'], _keyM);
      expect(
        extra['sky.cache.keptEntry'],
        isA<CachedResponse>().having((e) => e.body, 'body', _v1Bytes),
      );
      expect(
        extra[SkyNetExtra.rawBody],
        utf8.encode('<html>checking your browser</html>'),
      );
    });

    test(
      'a page the gate resolved by itself carries no cache result',
      () async {
        final gate = _FakeGate(solves: false);
        dio = buildClient(between: [gate]);
        gate.dio = dio;
        adapter.enqueue(_checkPage);
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(r.extra.containsKey(SkyNetExtra.cacheResult), isFalse);
      },
    );
  });

  group('the write step', () {
    test(
      'the cache alone stores nothing: storing is the write step\'s',
      () async {
        dio = buildClient(write: false);
        final r = await prime();
        expect(r.data, {'v': 1});
        expect(store.writes, isEmpty);
        expect(store.entries, isEmpty);
        expect(r.extra.containsKey(SkyNetExtra.cacheResult), isFalse);
      },
    );

    test(
      'on its own it stores a bytes response under the request\'s key',
      () async {
        final client = Dio(BaseOptions(baseUrl: _base))
          ..httpClientAdapter = adapter
          ..transformer = BackgroundJsonTransformer();
        client.interceptors.add(
          HttpCacheWriteInterceptor(store: store, clock: clockNow),
        );
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        final r = await client.get<List<int>>(
          '/m',
          options: _cached(language: 'hi', responseType: ResponseType.bytes),
        );
        expect(r.extra[SkyNetExtra.cacheResult], 'stored');
        expect(store.entries.keys, ['$_keyM\nhi']);
        expect(store.entries['$_keyM\nhi']!.body, _v1Bytes);
        // Nothing asked the transformer for the raw body of a JSON answer, so
        // there is nothing to store.
        adapter.enqueue(ScriptedAnswer.json({'v': 2}));
        final json = await client.get<dynamic>('/m', options: _cached());
        expect(json.extra[SkyNetExtra.cacheResult], 'miss');
        expect(store.entries.keys, ['$_keyM\nhi']);
      },
    );
  });

  group('an interceptor that moves the request', () {
    test('the answer is kept under the address the caller asked for', () async {
      dio = buildClient(between: [_Rewriter()]);
      final first = await prime();
      expect(first.requestOptions.path, '/moved');
      expect(first.extra[SkyNetExtra.cacheResult], 'stored');
      expect(store.entries.keys, [_keyM]);
      _expectNoLeftovers(first);
      final again = await dio.get<dynamic>('/m', options: _cached());
      expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(1));
    });

    test(
      'a revalidation that is retried keeps the entry it asks about',
      () async {
        dio = buildClient(between: [_Rewriter()], retry: true);
        await prime();
        pass(const Duration(hours: 7));
        adapter
          ..enqueue(ScriptedAnswer.json({'e': 1}, status: 503))
          ..enqueue(_notModified());
        final r = await dio.get<dynamic>('/m', options: _cached());
        expect(adapter.calls, hasLength(3));
        expect(adapter.calls[1].headers['if-none-match'], '"a"');
        expect(adapter.calls[2].headers['if-none-match'], '"a"');
        expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
        expect(r.data, {'v': 1});
        expect(store.entries.keys, [_keyM]);
        expect(store.entries[_keyM]!.storedAt, now);
        _expectNoLeftovers(r);
      },
    );

    test('a stale answer after a move and retries is still found', () async {
      dio = buildClient(between: [_Rewriter()], retry: true);
      await prime();
      pass(const Duration(days: 1));
      adapter
        ..enqueue(_connectionError)
        ..enqueue(_connectionError)
        ..enqueue(_connectionError);
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      expect(r.data, {'v': 1});
      _expectNoLeftovers(r);
    });
  });

  // Plan 3A's Ruling 3A-2: a caller whose address holds a secret, such as
  // TMDB's `api_key`, gives the cache a key without it.
  group('a request\'s own key (SkyNetExtra.cacheKey)', () {
    /// Options that opt a GET in to the cache under its own [key].
    Options own(Object? key, {String? language}) =>
        _cached(language: language, extra: {SkyNetExtra.cacheKey: key});

    test('an answer is stored under the request\'s own key, and a request to '
        'another address with the same key is answered from it, '
        'fresh', () async {
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final first = await dio.get<dynamic>('/a?api_key=1', options: own('k'));
      expect(first.data, {'v': 1});
      expect(first.extra[SkyNetExtra.cacheResult], 'stored');
      await pumpEventQueue();
      expect(store.writes, ['k']);
      expect(store.entries.keys, ['k']);
      final second = await dio.get<dynamic>('/a?api_key=2', options: own('k'));
      expect(second.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(second.data, {'v': 1});
      expect(adapter.calls, hasLength(1));
      expect(store.reads, ['k', 'k']);
      _expectNoLeftovers(second);
    });

    test('a stale entry under the own key is asked after with its ETag, and a '
        '304 refreshes it under the same key', () async {
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 1},
          headers: {
            'etag': ['"a"'],
          },
        ),
      );
      await dio.get<dynamic>('/a?api_key=1', options: own('k'));
      await pumpEventQueue();
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      final r = await dio.get<dynamic>('/a?api_key=2', options: own('k'));
      expect(adapter.calls, hasLength(2));
      expect(adapter.calls[1].headers['if-none-match'], '"a"');
      expect(r.statusCode, 200);
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      await pumpEventQueue();
      expect(store.writes, ['k', 'k'], reason: 'the answer, then the refresh');
      expect(store.entries.keys, ['k']);
      expect(store.entries['k']!.storedAt, now);
      expect(store.entries['k']!.expiresAt, now.add(const Duration(hours: 6)));
      _expectNoLeftovers(r);
    });

    // Plan 3A's final fix wave (item 1; 3A-1's review, M1): a 304 the request's
    // own validateStatus accepts is settled in onResponse, not onError.
    test('a 304 that the request\'s own validateStatus accepts refreshes the '
        'stale entry under the own key too', () async {
      Options lenient() => _cached(
        validateStatus: (status) => status != null && status < 500,
        extra: {SkyNetExtra.cacheKey: 'k'},
      );
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 1},
          headers: {
            'etag': ['"a"'],
          },
        ),
      );
      await dio.get<dynamic>('/a?api_key=1', options: lenient());
      await pumpEventQueue();
      pass(const Duration(hours: 7));
      adapter.enqueue(_notModified());
      final r = await dio.get<dynamic>('/a?api_key=2', options: lenient());
      expect(adapter.calls, hasLength(2));
      expect(adapter.calls[1].headers['if-none-match'], '"a"');
      expect(r.statusCode, 200);
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      await pumpEventQueue();
      expect(store.writes, ['k', 'k'], reason: 'the answer, then the refresh');
      expect(store.entries.keys, ['k']);
      expect(store.entries['k']!.storedAt, now);
      _expectNoLeftovers(r);
    });

    // Plan 3A's final fix wave (item 2; 3A-1's review, M2): the own key is the
    // whole key, as HttpCachePolicy's doc says, so keys that differ only in
    // case or in spaces are two entries, never one.
    test('the own key is taken whole: its case and its spaces are '
        'kept', () async {
      const mixed = 'GET http://x/A?b=C D';
      const lower = 'get http://x/a?b=c d';
      const padded = ' GET http://x/A?b=C D ';
      for (final (n, key) in [mixed, lower, padded].indexed) {
        adapter.enqueue(ScriptedAnswer.json({'v': n}));
        final r = await dio.get<dynamic>('/a', options: own(key));
        expect(r.extra[SkyNetExtra.cacheResult], 'stored', reason: key);
        await pumpEventQueue();
      }
      final again = await dio.get<dynamic>('/a', options: own(mixed));
      expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(again.data, {'v': 0});
      expect(adapter.calls, hasLength(3));
      expect(store.writes, [mixed, lower, padded]);
      expect(store.reads, [mixed, lower, padded, mixed]);
      expect(store.entries.keys.toSet(), {mixed, lower, padded});
    });

    test(
      'a failure is answered from the stale entry under the own key',
      () async {
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        await dio.get<dynamic>('/a?api_key=1', options: own('k'));
        await pumpEventQueue();
        pass(const Duration(days: 1));
        adapter.enqueue(ScriptedAnswer.json({'e': 503}, status: 503));
        final r = await dio.get<dynamic>('/a?api_key=2', options: own('k'));
        expect(r.extra[SkyNetExtra.cacheResult], 'stale');
        expect(r.statusCode, 200);
        expect(r.data, {'v': 1});
        expect(adapter.calls, hasLength(2));
        expect(store.reads, ['k', 'k']);
        _expectNoLeftovers(r);
      },
    );

    test('a retry keeps the own key', () async {
      dio = buildClient(retry: true);
      adapter
        ..enqueue(ScriptedAnswer.json({'e': 503}, status: 503))
        ..enqueue(ScriptedAnswer.json({'v': 1}));
      final r = await dio.get<dynamic>('/a?api_key=1', options: own('k'));
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      expect(adapter.calls, hasLength(2), reason: 'the send and one retry');
      await pumpEventQueue();
      expect(store.reads, ['k', 'k'], reason: 'the send and the retry');
      expect(store.writes, ['k']);
      expect(store.entries.keys, ['k']);
      _expectNoLeftovers(r);
    });

    test('two identical requests that coalesce store one entry, under the '
        'first one\'s key', () async {
      dio = buildClient(coalescing: true, retry: true);
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      // Coalescing compares the address and the headers, not the extra: the
      // shared call carries the first request's.
      final (first, second) = await (
        dio.get<dynamic>('/a?api_key=1', options: own('k1')),
        dio.get<dynamic>('/a?api_key=1', options: own('k2')),
      ).wait;
      expect(adapter.calls, hasLength(1));
      expect(second.extra[SkyNetExtra.coalesced], isTrue);
      for (final r in [first, second]) {
        expect(r.data, {'v': 1});
        expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      }
      await pumpEventQueue();
      expect(store.reads, ['k1']);
      expect(store.writes, ['k1']);
      expect(store.entries.keys, ['k1']);
    });

    test('without the key, or with an empty one or one that is no String, the '
        'key is GET and the address, as before', () async {
      const address = 'GET http://cache.test/a?api_key=1';
      for (final extra in <Map<String, Object?>>[
        const {},
        const {SkyNetExtra.cacheKey: null},
        const {SkyNetExtra.cacheKey: ''},
        const {SkyNetExtra.cacheKey: 6},
        const {
          SkyNetExtra.cacheKey: ['k'],
        },
      ]) {
        store = _SpyStore();
        dio = buildClient();
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        final r = await dio.get<dynamic>(
          '/a?api_key=1',
          options: _cached(extra: extra),
        );
        expect(r.extra[SkyNetExtra.cacheResult], 'stored', reason: '$extra');
        await pumpEventQueue();
        expect(store.reads, [address], reason: '$extra');
        expect(store.writes, [address], reason: '$extra');
      }
    });

    // The key's other reader: the write step takes the key the cache left on
    // the request, and works it out itself for a request the cache did not
    // see, as here.
    test(
      'the write step on its own stores under the request\'s own key',
      () async {
        final client = Dio(BaseOptions(baseUrl: _base))
          ..httpClientAdapter = adapter
          ..transformer = BackgroundJsonTransformer();
        client.interceptors.add(
          HttpCacheWriteInterceptor(store: store, clock: clockNow),
        );
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        final r = await client.get<List<int>>(
          '/a?api_key=1',
          options: _cached(
            responseType: ResponseType.bytes,
            extra: {SkyNetExtra.cacheKey: 'k'},
          ),
        );
        expect(r.extra[SkyNetExtra.cacheResult], 'stored');
        await pumpEventQueue();
        expect(store.writes, ['k']);
        expect(store.entries.keys, ['k']);
      },
    );

    test('Accept-Language adds nothing to a request\'s own key', () async {
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      await dio.get<dynamic>('/a?api_key=1', options: own('k', language: 'en'));
      await pumpEventQueue();
      expect(store.writes, ['k']);
      final r = await dio.get<dynamic>(
        '/a?api_key=1',
        options: own('k', language: 'hi'),
      );
      expect(r.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(1));
      expect(store.reads, ['k', 'k']);
    });
  });

  group('requests the cache leaves alone', () {
    test(
      'requests without a policy and non-GET requests are untouched',
      () async {
        const methods = ['POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS'];
        for (var i = 0; i < 2 + methods.length; i++) {
          adapter.enqueue(ScriptedAnswer.json({'n': i}));
        }
        await dio.get<dynamic>('/m');
        await dio.get<dynamic>('/m');
        for (final method in methods) {
          await dio.request<dynamic>(
            '/m',
            options: _cached().copyWith(method: method),
          );
        }
        expect(adapter.calls, hasLength(2 + methods.length));
        expect(store.reads, isEmpty);
        expect(store.writes, isEmpty);
        expect(store.entries, isEmpty);
        for (final call in adapter.calls) {
          expect(call.extra.containsKey(SkyNetExtra.keepRawBody), isFalse);
          expect(call.headers.containsKey('if-none-match'), isFalse);
        }
      },
    );

    test('a policy that is not a policy is ignored', () async {
      for (final notAPolicy in <Object>[true, 'yes', 6]) {
        adapter.enqueue(ScriptedAnswer.json({'v': 1}));
        final r = await dio.get<dynamic>(
          '/m',
          options: Options(extra: {SkyNetExtra.cache: notAPolicy}),
        );
        expect(r.extra.containsKey(SkyNetExtra.cacheResult), isFalse);
      }
      expect(store.reads, isEmpty);
      expect(store.writes, isEmpty);
    });

    test('a response no one cached says nothing about the cache', () async {
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final r = await dio.get<dynamic>('/m');
      expect(r.extra.containsKey(SkyNetExtra.cacheResult), isFalse);
    });

    test('a stream is left alone, even beside a fresh entry', () async {
      await prime();
      adapter.enqueue(ScriptedAnswer.json({'v': 2}));
      final r = await dio.get<ResponseBody>(
        '/m',
        options: _cached(responseType: ResponseType.stream),
      );
      await r.data!.stream.drain<void>();
      expect(adapter.calls, hasLength(2));
      expect(r.extra.containsKey(SkyNetExtra.cacheResult), isFalse);
      expect(
        adapter.calls[1].extra.containsKey(SkyNetExtra.keepRawBody),
        isFalse,
      );
      expect(store.reads, [_keyM], reason: 'only the first request read');
      expect(store.entries[_keyM]!.body, _v1Bytes);
    });

    test('a GET with a body is left alone', () async {
      await prime();
      adapter.enqueue(ScriptedAnswer.json({'v': 2}));
      final r = await dio.get<dynamic>(
        '/m',
        data: {'q': 'a body'},
        options: _cached(),
      );
      expect(r.data, {'v': 2});
      expect(adapter.calls, hasLength(2));
      expect(r.extra.containsKey(SkyNetExtra.cacheResult), isFalse);
      expect(store.entries[_keyM]!.body, _v1Bytes);
    });
  });

  group('time', () {
    // Plan 3A's final fix wave (the final review's M4): a device that booted
    // with its clock six months ahead stored an answer then; once the clock is
    // set right, that answer is asked after at once, not served fresh for six
    // months.
    test('an entry stored while the clock ran ahead is stale once the clock '
        'is set back: it is asked after, a 304 dates it again, and a failure '
        'meanwhile is answered from it', () async {
      final setRight = now;
      now = setRight.add(const Duration(days: 182));
      await prime();
      await pumpEventQueue();
      now = setRight;

      // A failure is answered from the entry, as from any stale one.
      adapter.enqueue(ScriptedAnswer.json({'e': 503}, status: 503));
      final failed = await dio.get<dynamic>('/m', options: _cached());
      expect(failed.extra[SkyNetExtra.cacheResult], 'stale');
      expect(failed.data, {'v': 1});

      adapter.enqueue(_notModified());
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(adapter.calls, hasLength(3), reason: 'the entry was asked after');
      expect(adapter.calls[2].headers['if-none-match'], '"a"');
      expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(r.data, {'v': 1});
      await pumpEventQueue();
      expect(store.entries[_keyM]!.storedAt, now);
      expect(
        store.entries[_keyM]!.expiresAt,
        now.add(const Duration(hours: 6)),
      );

      // Dated again, it is fresh for its age from now.
      final again = await dio.get<dynamic>('/m', options: _cached());
      expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(adapter.calls, hasLength(3));
      _expectNoLeftovers(again);
    });

    group('a policy with a moment', () {
      Options since(DateTime moment, {bool staleIfError = true}) => _cached(
        policy: HttpCachePolicy(
          ttl: const Duration(hours: 6),
          staleIfError: staleIfError,
          notBefore: moment,
        ),
      );

      test('an answer stored before the moment is asked after, though it is '
          'fresh by its age; the 304 dates it again, and the next request with '
          'the same moment is answered from the store', () async {
        await prime();
        await pumpEventQueue();
        pass(const Duration(minutes: 5));
        final moment = now;

        adapter.enqueue(_notModified());
        final r = await dio.get<dynamic>('/m', options: since(moment));
        expect(adapter.calls, hasLength(2));
        expect(adapter.calls[1].headers['if-none-match'], '"a"');
        expect(r.extra[SkyNetExtra.cacheResult], 'revalidated');
        expect(r.data, {'v': 1});
        _expectNoLeftovers(r);
        await pumpEventQueue();

        pass(const Duration(minutes: 1));
        final again = await dio.get<dynamic>('/m', options: since(moment));
        expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
        expect(adapter.calls, hasLength(2));
      });

      test('a new answer takes the old one\'s place, for a request without a '
          'moment too', () async {
        await prime();
        await pumpEventQueue();
        pass(const Duration(minutes: 5));
        adapter.enqueue(ScriptedAnswer.json({'v': 2}));
        final r = await dio.get<dynamic>('/m', options: since(now));
        expect(r.data, {'v': 2});
        await pumpEventQueue();
        final other = await dio.get<dynamic>('/m', options: _cached());
        expect(other.data, {'v': 2});
        expect(other.extra[SkyNetExtra.cacheResult], 'fresh');
        expect(adapter.calls, hasLength(2));
      });

      // drift keeps a time to the millisecond, so an answer that came just
      // after the moment can read as if it came just before.
      test('the moment counts in whole milliseconds', () async {
        pass(const Duration(microseconds: 300));
        await prime();
        await pumpEventQueue();
        final sameMillisecond = now.add(const Duration(microseconds: 400));
        final r = await dio.get<dynamic>('/m', options: since(sameMillisecond));
        expect(r.extra[SkyNetExtra.cacheResult], 'fresh');
        expect(adapter.calls, hasLength(1));
      });

      test('when the request fails, the older answer stands in, unless the '
          'policy has staleIfError off', () async {
        await prime();
        await pumpEventQueue();
        pass(const Duration(minutes: 5));
        adapter.enqueue(_connectionError);
        final r = await dio.get<dynamic>('/m', options: since(now));
        expect(r.extra[SkyNetExtra.cacheResult], 'stale');
        expect(r.data, {'v': 1});

        adapter.enqueue(_connectionError);
        final error = await _failureOf(
          dio.get<dynamic>('/m', options: since(now, staleIfError: false)),
        );
        expect(error.type, DioExceptionType.connectionError);
      });
    });

    test('time comes from package:clock unless a clock is given', () {
      fakeAsync((async) {
        final scripted = ScriptedAdapter();
        final spy = _SpyStore();
        final client = buildClient(over: scripted, cache: spy, ownClock: true);
        void settle() => async.elapse(const Duration(milliseconds: 10));

        scripted.enqueue(ScriptedAnswer.json({'v': 1}));
        final first = _start(client.get<dynamic>('/m', options: _cached()));
        settle();
        expect(first.response?.extra[SkyNetExtra.cacheResult], 'stored');

        async.elapse(const Duration(hours: 5));
        final second = _start(client.get<dynamic>('/m', options: _cached()));
        settle();
        expect(second.response?.extra[SkyNetExtra.cacheResult], 'fresh');
        expect(scripted.calls, hasLength(1));

        async.elapse(const Duration(hours: 2));
        scripted.enqueue(ScriptedAnswer.json({'v': 2}));
        final third = _start(client.get<dynamic>('/m', options: _cached()));
        settle();
        expect(third.response?.extra[SkyNetExtra.cacheResult], 'stored');
        expect(third.response?.data, {'v': 2});
        expect(scripted.calls, hasLength(2));

        async.elapse(const Duration(days: 3));
        scripted.enqueue(_connectionError);
        final fourth = _start(client.get<dynamic>('/m', options: _cached()));
        settle();
        expect(fourth.response?.extra[SkyNetExtra.cacheResult], 'stale');
      });
    });
  });

  group('over a real socket', () {
    late TestHttpServer server;
    late Dio client;

    setUp(() async {
      server = await TestHttpServer.start();
      client = Dio(BaseOptions(baseUrl: server.base.toString()))
        ..transformer = BackgroundJsonTransformer();
      client.interceptors.addAll([
        HttpCacheInterceptor(dio: client, store: store, clock: clockNow),
        HttpCacheWriteInterceptor(store: store, clock: clockNow),
        StaleIfErrorInterceptor(dio: client, clock: clockNow),
      ]);
    });

    tearDown(() async {
      client.close(force: true);
      await server.close();
    });

    /// Answers `/m` with `{"v":1}` and the ETag `"v1"`, or with a 304 to a
    /// request that holds that tag.
    void routeVersionOne() {
      server.route('/m', (request) async {
        final response = request.response;
        if (request.headers.value(HttpHeaders.ifNoneMatchHeader) == '"v1"') {
          response.statusCode = HttpStatus.notModified;
        } else {
          response.headers
            ..contentType = ContentType.json
            ..set(HttpHeaders.etagHeader, '"v1"');
          response.write(jsonEncode({'v': 1}));
        }
        await response.close();
      });
    }

    test('a stale entry is revalidated with a conditional request', () async {
      routeVersionOne();
      final first = await client.get<dynamic>('/m', options: _cached());
      expect(first.extra[SkyNetExtra.cacheResult], 'stored');
      final stored = store.entries['GET ${server.base}m']!;
      pass(const Duration(hours: 7));
      final second = await client.get<dynamic>('/m', options: _cached());
      expect(second.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(second.data, {'v': 1});
      expect(server.requests, hasLength(2));
      expect(server.requests[0].headers.containsKey('if-none-match'), isFalse);
      expect(server.requests[1].headers['if-none-match'], '"v1"');
      final refreshed = store.entries['GET ${server.base}m']!;
      expect(refreshed.storedAt, now);
      expect(
        refreshed.headers['content-length'],
        stored.headers['content-length'],
      );
      pass(const Duration(hours: 1));
      final third = await client.get<dynamic>('/m', options: _cached());
      expect(third.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(server.requests, hasLength(2));
    });

    test('a server that is gone is answered from the stale entry', () async {
      routeVersionOne();
      await client.get<dynamic>('/m', options: _cached());
      pass(const Duration(days: 1));
      await server.close();
      final r = await client.get<dynamic>('/m', options: _cached());
      expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      expect(r.data, {'v': 1});
    });

    test('a connection that breaks in the middle of the body is answered from the stale entry', () async {
      var breakIt = false;
      server.route('/m', (request) async {
        final response = request.response;
        response
          ..contentLength = 1000
          ..headers.contentType = ContentType.json;
        final socket = await response.detachSocket();
        socket.add(utf8.encode(breakIt ? '{"v":' : jsonEncode({'v': 1})));
        await socket.flush();
        if (breakIt) {
          socket.destroy();
        } else {
          // A body of 1000 bytes is promised; end the exchange the way a
          // short one would, so the first answer is a complete JSON text.
          socket.add(List<int>.filled(1000 - 7, 0x20));
          await socket.close();
        }
      });
      final first = await client.get<dynamic>('/m', options: _cached());
      expect(first.data, {'v': 1});
      pass(const Duration(days: 1));
      breakIt = true;
      final r = await client.get<dynamic>('/m', options: _cached());
      expect(r.extra[SkyNetExtra.cacheResult], 'stale');
      expect(r.data, {'v': 1});
    });
  });

  group('a policy that says what may be stored (storeIf)', () {
    /// Stores a body whose first byte opens a JSON object.
    bool objectsOnly(Uint8List body, Map<String, List<String>> headers) =>
        body.isNotEmpty && body.first == 0x7B;

    const html = '<html><body>a made-up page</body></html>';
    ScriptedAnswer page() => ScriptedAnswer.bytes(
      utf8.encode(html),
      headers: {
        'content-type': ['text/html'],
      },
    );

    test('a body storeIf refuses reaches the caller but is not stored, and '
        'the next request asks again', () async {
      final policy = HttpCachePolicy(
        ttl: const Duration(hours: 6),
        storeIf: objectsOnly,
      );
      adapter.enqueue(page());
      final refused = await dio.get<dynamic>(
        '/m',
        options: _cached(policy: policy),
      );
      expect(refused.data, html);
      expect(refused.extra[SkyNetExtra.cacheResult], 'miss');
      expect(store.writes, isEmpty);
      _expectNoLeftovers(refused);

      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final accepted = await dio.get<dynamic>(
        '/m',
        options: _cached(policy: policy),
      );
      expect(accepted.data, {'v': 1});
      expect(accepted.extra[SkyNetExtra.cacheResult], 'stored');
      expect(adapter.calls, hasLength(2));
      expect(store.writes, [_keyM]);
      expect(store.entries[_keyM]!.body, _v1Bytes);
    });

    test('storeIf is given the body as the server sent it, and the '
        'headers', () async {
      final seen = <(Uint8List, Map<String, List<String>>)>[];
      final policy = HttpCachePolicy(
        ttl: const Duration(hours: 6),
        storeIf: (body, headers) {
          seen.add((body, headers));
          return true;
        },
      );
      adapter.enqueue(
        ScriptedAnswer.json(
          {'v': 1},
          headers: {
            'etag': ['"a"'],
          },
        ),
      );
      await dio.get<dynamic>('/m', options: _cached(policy: policy));
      expect(seen, hasLength(1));
      final (body, headers) = seen.single;
      expect(body, _v1Bytes);
      expect(headers['etag'], ['"a"']);
      expect(headers['content-type'], [startsWith('application/json')]);
      expect(store.writes, [_keyM]);
    });

    test('with no storeIf, every answer is stored as before', () async {
      adapter.enqueue(page());
      final r = await dio.get<dynamic>('/m', options: _cached());
      expect(r.data, html);
      expect(r.extra[SkyNetExtra.cacheResult], 'stored');
      expect(store.writes, [_keyM]);
    });

    test('a storeIf that throws stores nothing, and the answer still '
        'comes', () async {
      final policy = HttpCachePolicy(
        ttl: const Duration(hours: 6),
        storeIf: (body, headers) => throw StateError('a made-up failure'),
      );
      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final r = await dio.get<dynamic>('/m', options: _cached(policy: policy));
      expect(r.data, {'v': 1});
      expect(r.extra[SkyNetExtra.cacheResult], 'miss');
      expect(store.writes, isEmpty);
    });

    test('a coalesced call honours storeIf', () async {
      dio = buildClient(coalescing: true, retry: true);
      final policy = HttpCachePolicy(
        ttl: const Duration(hours: 6),
        storeIf: objectsOnly,
      );
      adapter.enqueue(page());
      final (first, second) = await (
        dio.get<dynamic>('/m', options: _cached(policy: policy)),
        dio.get<String>('/m', options: _cached(policy: policy)),
      ).wait;
      expect(first.data, html);
      expect(second.data, html);
      expect(adapter.calls, hasLength(1), reason: 'one shared call');
      expect(store.writes, isEmpty);

      adapter.enqueue(ScriptedAnswer.json({'v': 1}));
      final (map, text) = await (
        dio.get<dynamic>('/m', options: _cached(policy: policy)),
        dio.get<String>('/m', options: _cached(policy: policy)),
      ).wait;
      expect(map.data, {'v': 1});
      expect(text.data, '{"v":1}');
      expect(adapter.calls, hasLength(2));
      expect(store.writes, [_keyM]);
    });
  });
}
