// What the Stremio tests share (plan 2G-4; 2G-5 and 2G-6 build on it): a fake
// of the app's HTTP port that answers by address, a fake clearance, a
// scheduler that keeps every call it is given, a log that keeps its lines,
// and synthetic add-ons on `.invalid` hosts.
//
// The fake port reads every body with the real readCappedBody, as the app's
// port does, so its head, and its refusal past a request's cap, are the
// app's.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';

/// The headers of a JSON answer.
const jsonHeaders = {
  'content-type': ['application/json; charset=utf-8'],
};

/// The headers of an HTML page.
const htmlHeaders = {
  'content-type': ['text/html; charset=utf-8'],
};

/// The text the app's port fails a cancelled request with
/// (`AppExtensionHttp`), which the fake port uses too.
const cancelledText = 'the request was cancelled';

/// A rig of fakes, closed after the test ([StremioRig.close]). [laneLimit] is
/// the `http` lane's limit, 1 unless given; [limits] the fetcher's cache (a
/// high device's unless given); and [clock] what the fetcher reads the time
/// from (fake_async's `getClock`, say).
///
/// Teardown leaves no error after a test: the requests of [StremioRig.fetcher]
/// and the walks of [StremioRig.walk] that are still pending fail there as
/// cancelled, and the rig handles those failures. A test that stops early, at
/// a failed expectation say, leaves nothing behind it. A test's own futures
/// from elsewhere (a runtime's) are its to handle, or to hand to
/// [StremioRig.handleAtClose].
///
/// A fake_async test closes the rig inside its zone, with
/// [StremioRig.closeIn].
StremioRig stremioRig({
  int laneLimit = 1,
  StremioCacheLimits? limits,
  Clock? clock,
}) {
  final rig = StremioRig(laneLimit: laneLimit, limits: limits, clock: clock);
  addTearDown(rig.close);
  return rig;
}

/// The fakes a Stremio test runs over, and a fetcher over them.
///
/// A runtime test builds its own runtime over [scheduler], [http],
/// [clearance] and [log]; [fetcher] is made only when it is first read.
final class StremioRig {
  StremioRig({int laneLimit = 1, StremioCacheLimits? limits, this.clock})
    : scheduler = RecordingScheduler(laneLimit: laneLimit),
      limits = limits ?? StremioCacheLimits.forRamClass(RamClass.high);

  /// The scheduler, keeping every call it is given.
  final RecordingScheduler scheduler;

  /// The app's HTTP port, faked.
  final http = FakeStremioHttp();

  /// The shared clearance, faked.
  final clearance = FakeStremioClearance();

  /// The log the fetcher writes to.
  final log = RigLog();

  /// The fetcher's cache limits.
  final StremioCacheLimits limits;

  /// The fetcher's clock, or null for the real one.
  final Clock? clock;

  bool _fetcherMade = false;

  /// Every future handed to [handleAtClose], in order.
  final _handled = <Future<Object?>>[];

  /// A wrapper ([RigFetcher]) over a real fetcher on the fakes, made when
  /// first read: it hands each request to [handleAtClose]. The fetcher itself
  /// is `fetcher.real`, for wherever a [StremioFetcher] is wanted.
  late final RigFetcher fetcher = () {
    _fetcherMade = true;
    return RigFetcher._(
      StremioFetcher(
        scheduler: scheduler,
        http: http,
        clearance: clearance,
        limits: limits,
        log: log.call,
        clock: clock,
      ),
      this,
    );
  }();

  /// Hands [future] over to the rig, and gives it back: if it is still
  /// pending when the rig closes, the failure the close gives it is handled
  /// there, so no error follows the test. Whoever awaits [future] still gets
  /// its error: only the report of an error nobody listens to is dropped.
  ///
  /// It covers [future] alone, not a chain built on it: a `then` of it, or an
  /// `async` function that awaits it (a runtime method's own future, say), is
  /// another future, which must be handed over too.
  Future<T> handleAtClose<T>(Future<T> future) {
    _handled.add(future);
    return future;
  }

  /// Runs [run] as a walk runs (2G-6): one call on the `http` lane for
  /// [addon] (the rig's add-on unless given), at [priority], with [timeout]
  /// (a walk's 55 s), under [scope]. Its [CallContext] is what
  /// [StremioFetcher.inside] takes. The walk is handed to [handleAtClose].
  ///
  /// A walk takes a slot on the lane, as 2G-6's do: on the default
  /// `laneLimit` of 1, two walks run one after the other.
  Future<T> walk<T>(
    Future<T> Function(CallContext context) run, {
    ExtensionId? addon,
    CallScope? scope,
    CallPriority priority = CallPriority.sources,
    Duration timeout = const Duration(seconds: 55),
  }) => handleAtClose(
    scheduler.run(
      ExtensionCall<T>(
        extension: addon ?? rigAddon.id,
        lane: ExtensionLane.http,
        priority: priority,
        timeout: timeout,
        scope: scope ?? CallScope(),
        run: run,
      ),
    ),
  );

  /// Closes the fetcher, when one was made, and the scheduler, once every
  /// future handed to [handleAtClose] is handled. Closing again does no harm.
  Future<void> close() async {
    for (final future in _handled) {
      future.ignore();
    }
    if (_fetcherMade) fetcher.close();
    await scheduler.close();
  }

  /// Closes the rig inside [async]'s fake time, and lets what the close sets
  /// off run there, so that nothing it cancels runs on in real time.
  void closeIn(FakeAsync async) {
    unawaited(close());
    async.flushMicrotasks();
  }
}

/// The rig's fetcher: a wrapper over a real [StremioFetcher], which is
/// [real], that hands every request to [StremioRig.handleAtClose]. It is no
/// [StremioFetcher] itself: pass [real] where one is wanted. Each member is
/// the fetcher's own.
final class RigFetcher {
  RigFetcher._(this.real, this._rig);

  /// The fetcher underneath.
  final StremioFetcher real;

  final StremioRig _rig;

  /// [StremioFetcher.call].
  Future<StremioAnswer<T>> call<T>(
    StremioRequest<T> request, {
    required CallScope scope,
    required CallPriority priority,
  }) =>
      _rig.handleAtClose(real.call(request, scope: scope, priority: priority));

  /// [StremioFetcher.inside], from inside a walk ([StremioRig.walk]), its
  /// wait under [scope] when one is given.
  Future<StremioAnswer<T>> inside<T>(
    StremioRequest<T> request, {
    required CallContext context,
    CallScope? scope,
  }) =>
      _rig.handleAtClose(real.inside(request, context: context, scope: scope));

  /// [StremioFetcher.invalidate].
  void invalidate(String manifestUrl) => real.invalidate(manifestUrl);

  /// [StremioFetcher.clear].
  void clear() => real.clear();

  /// [StremioFetcher.close].
  void close() => real.close();

  /// [StremioFetcher.debugEntryCount].
  int get debugEntryCount => real.debugEntryCount;
}

/// What [FakeStremioHttp] answers one request with: a status, headers and a
/// body.
final class FakeStremioAnswer {
  /// An answer of [status] with [headers] and the bytes [body].
  FakeStremioAnswer({
    this.status = 200,
    this.headers = const {},
    List<int> body = const [],
    this.finalUrl,
    this.declaredLength,
  }) : body = body is Uint8List ? body : Uint8List.fromList(body);

  /// [json] encoded as JSON, with a JSON content type unless [headers] say
  /// otherwise.
  factory FakeStremioAnswer.json(
    Object? json, {
    int status = 200,
    Map<String, List<String>> headers = jsonHeaders,
    Uri? finalUrl,
  }) => FakeStremioAnswer.text(
    jsonEncode(json),
    status: status,
    headers: headers,
    finalUrl: finalUrl,
  );

  /// [text] as UTF-8, with [headers] as given: none by default.
  factory FakeStremioAnswer.text(
    String text, {
    int status = 200,
    Map<String, List<String>> headers = const {},
    Uri? finalUrl,
  }) => FakeStremioAnswer(
    status: status,
    headers: headers,
    body: utf8.encode(text),
    finalUrl: finalUrl,
  );

  /// The status the answer comes with.
  final int status;

  /// Every value of each header, by name.
  final Map<String, List<String>> headers;

  /// The body's bytes, all of them: the port reads them under the request's
  /// cap.
  final Uint8List body;

  /// Where the request ended, after its redirects: the request's own address
  /// when null.
  final Uri? finalUrl;

  /// The body's length as the answer declares it (`Content-Length`), or null
  /// for none. One over the request's cap is refused before a byte is read,
  /// as the app's port refuses it.
  final int? declaredLength;
}

/// One request [FakeStremioHttp] was sent, and what became of it.
final class FakeStremioSent {
  FakeStremioSent(this.request, this.scope);

  /// The request as the code under test sent it.
  final ExtensionHttpRequest request;

  /// The scope it was sent with.
  final CallScope scope;

  /// Whether its scope was cancelled while it waited for its answer: held on
  /// a completer, delayed, or sent already cancelled.
  bool cancelledWhileHeld = false;

  /// Whether the port ended it itself: on its scope's cancel, or at its cap,
  /// where the app's port cancels its dio token.
  bool ended = false;

  /// Whether it was answered with a response.
  bool answered = false;
}

/// How [FakeStremioHttp] answers a request to one address: at once, or with a
/// future (held, or delayed). A throw is the port's failure.
typedef FakeStremioRoute = FutureOr<FakeStremioAnswer> Function(
  ExtensionHttpRequest request,
);

/// The app's HTTP port, faked.
///
/// - It answers by a request's full address, query included. An address with
///   no route answers 404 with no body.
/// - It reads each body with the real [readCappedBody], under the request's
///   `maxBytes`: the head is the app's, and a body past the cap fails with
///   the app's [ExtensionHttpException], the request ended.
/// - A request whose scope is cancelled before its answer comes fails as the
///   app's does on its cancel ([cancelledText]), and is marked
///   [FakeStremioSent.cancelledWhileHeld].
/// - It keeps every request it is sent ([sent]).
final class FakeStremioHttp implements ExtensionHttp {
  /// Every request sent, in order.
  final sent = <FakeStremioSent>[];

  final _routes = <String, FakeStremioRoute>{};

  /// The requests sent, in order.
  List<ExtensionHttpRequest> get requests => [
    for (final one in sent) one.request,
  ];

  /// The requests sent to [url], in order.
  List<FakeStremioSent> sentTo(Uri url) => [
    for (final one in sent)
      if (one.request.url == url) one,
  ];

  /// Answers every request to [url] with what [route] gives it, replacing
  /// any route [url] had.
  void route(Uri url, FakeStremioRoute route) => _routes['$url'] = route;

  /// Answers every request to [url] with [answer], after [delay] when one is
  /// given (fake time, under fake_async).
  void answer(
    Uri url,
    FakeStremioAnswer answer, {
    Duration delay = Duration.zero,
  }) => route(
    url,
    (_) => delay == Duration.zero
        ? answer
        : Future<FakeStremioAnswer>.delayed(delay, () => answer),
  );

  /// Answers every request to [url] with [json] (see
  /// [FakeStremioAnswer.json]), after [delay] when one is given.
  void json(
    Uri url,
    Object? json, {
    int status = 200,
    Map<String, List<String>> headers = jsonHeaders,
    Duration delay = Duration.zero,
  }) => answer(
    url,
    FakeStremioAnswer.json(json, status: status, headers: headers),
    delay: delay,
  );

  /// Answers every request to [url] with [text] (see
  /// [FakeStremioAnswer.text]), after [delay] when one is given.
  void text(
    Uri url,
    String text, {
    int status = 200,
    Map<String, List<String>> headers = const {},
    Duration delay = Duration.zero,
  }) => answer(
    url,
    FakeStremioAnswer.text(text, status: status, headers: headers),
    delay: delay,
  );

  /// Fails every request to [url] with `ExtensionHttpException(message)`, as
  /// the app's port fails one that finds no connection.
  void fail(
    Uri url, [
    String message = 'DioException [connection error]: SocketException',
  ]) => route(url, (_) => throw ExtensionHttpException(message));

  /// Holds every request to [url] until the completer this returns completes:
  /// its answer then answers them all. One that never completes holds them
  /// until their scopes are cancelled.
  Completer<FakeStremioAnswer> hold(Uri url) {
    final release = Completer<FakeStremioAnswer>();
    route(url, (_) => release.future);
    return release;
  }

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    final one = FakeStremioSent(request, scope);
    sent.add(one);
    if (scope.isCancelled) {
      one
        ..cancelledWhileHeld = true
        ..ended = true;
      throw const ExtensionHttpException(cancelledText);
    }
    final route = _routes['${request.url}'];
    final pending = Future<FakeStremioAnswer>.sync(
      () => route == null ? FakeStremioAnswer(status: 404) : route(request),
    );
    // A scope for this request alone, as the app's port makes one, so the
    // caller's scope keeps nothing of it once it is over.
    final watch = CallScope(parent: scope);
    final FakeStremioAnswer? answer;
    try {
      answer = await Future.any<FakeStremioAnswer?>([
        pending,
        watch.whenCancelled.then((_) => null),
      ]);
    } finally {
      watch.detach();
    }
    if (answer == null || scope.isCancelled) {
      one
        ..cancelledWhileHeld = true
        ..ended = true;
      throw const ExtensionHttpException(cancelledText);
    }
    const chunk = 64 * 1024;
    final body = answer.body;
    final CappedBody capped;
    try {
      capped = await readCappedBody(
        Stream.fromIterable([
          for (var at = 0; at < body.length; at += chunk)
            Uint8List.sublistView(body, at, min(at + chunk, body.length)),
        ]),
        maxBytes: request.maxBytes,
        declaredLength: answer.declaredLength,
      );
    } on ExtensionHttpException {
      // Where the app's port cancels its dio token.
      one.ended = true;
      rethrow;
    }
    one.answered = true;
    return ExtensionHttpResponse(
      statusCode: answer.status,
      headers: answer.headers,
      finalUrl: answer.finalUrl ?? request.url,
      body: capped.body,
      head: capped.head,
    );
  }
}

/// One page check [FakeStremioClearance] was asked.
typedef FakeStremioPageCheck = ({
  Uri url,
  int statusCode,
  String body,
  Map<String, List<String>> headers,
  bool personWaiting,
  bool Function()? stillWaiting,
  String? checkSource,
});

/// The shared clearance, faked: it holds no cookies, solves no captcha, and
/// answers each page check with [clears], or, while [hold] is set, when the
/// test completes it.
final class FakeStremioClearance implements ClearanceAccess {
  /// What [clearPageCheck] answers: whether the page was a check that is now
  /// solved. False unless a test sets it.
  bool clears = false;

  /// When set, [clearPageCheck] answers what this completes with.
  Completer<bool>? hold;

  /// What [solveSite] answers: null unless a test sets it.
  SiteClearance? siteClearance;

  /// Every page check asked, in order.
  final pageChecks = <FakeStremioPageCheck>[];

  final Completer<void> _asked = Completer<void>();

  /// Completes when the first page check is asked.
  Future<void> get asked => _asked.future;

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    pageChecks.add((
      url: url,
      statusCode: statusCode,
      body: body,
      headers: headers,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    ));
    if (!_asked.isCompleted) _asked.complete();
    final hold = this.hold;
    return hold == null ? clears : hold.future;
  }

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => siteClearance;
}

/// A [LaneScheduler] that keeps every call it is given, each with its lane,
/// priority and timeout. Its `http` lane runs [laneLimit] calls at once (1
/// unless a test says otherwise); the other lanes, 1.
final class RecordingScheduler implements ExtensionScheduler {
  RecordingScheduler({int laneLimit = 1})
    : _inner = LaneScheduler(
        limits: LaneLimits(js: 1, cloudstream: 1, http: laneLimit),
      );

  final LaneScheduler _inner;

  /// Every call given, in order.
  final calls = <ExtensionCall<Object?>>[];

  @override
  Future<T> run<T>(ExtensionCall<T> call) {
    calls.add(call);
    return _inner.run(call);
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) {
    final all = calls.toList();
    this.calls.addAll(all);
    return _inner.runAll(all);
  }

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  SchedulerStats get stats => _inner.stats;

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  /// Closes the scheduler underneath: queued calls are refused as cancelled.
  /// Closing again does no harm.
  Future<void> close() => _inner.close();
}

/// A log that keeps its lines. Hand [call] to the code under test as its
/// `ExtensionLog`.
final class RigLog {
  /// Every line, in order, with whether it was a warning.
  final lines = <({String line, bool warning})>[];

  /// The warnings' lines, in order.
  List<String> get warnings => [
    for (final entry in lines)
      if (entry.warning) entry.line,
  ];

  /// Keeps [line].
  void call(String line, {bool warning = false}) =>
      lines.add((line: line, warning: warning));
}

/// A synthetic add-on: its manifest's address, and the manifest as a Dart
/// map ([manifest]) and as the text an add-on serves ([manifestText]).
final class RigAddon {
  const RigAddon(this.manifestUrl, this.manifest);

  /// The manifest's address, normalised.
  final String manifestUrl;

  /// The manifest, as `jsonDecode` would give it.
  final Map<String, Object?> manifest;

  /// The manifest as JSON text.
  String get manifestText => jsonEncode(manifest);

  /// The add-on's id: `ExtensionIds.stremio(manifestUrl)`.
  ExtensionId get id => ExtensionIds.stremio(manifestUrl);

  /// The address of [resource] for [type] and [id], with [extra].
  Uri resource(
    String resource,
    String type,
    String id, {
    Map<String, String> extra = const {},
  }) => StremioAddress.resourceUrl(
    manifestUrl,
    resource: resource,
    type: type,
    id: id,
    extra: extra,
  );
}

/// The manifest every synthetic add-on below serves, under its own id.
Map<String, Object?> _manifest(String id, String name) => {
  'id': id,
  'name': name,
  'version': '1.0.0',
  'resources': ['catalog', 'meta', 'stream'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
  'catalogs': [
    {
      'type': 'movie',
      'id': 'top',
      'name': 'Top',
      'extra': [
        {'name': 'search'},
        {'name': 'skip'},
      ],
    },
  ],
};

/// An add-on with a catalog, meta and streams, for films and shows.
final rigAddon = RigAddon(
  'https://addon.invalid/manifest.json',
  _manifest('invalid.rig.addon', 'Rig Add-on'),
);

/// The key in [rigKeyedAddon]'s address: no log line, failure message or
/// check source may hold it (Review Focus 4).
const rigKey = 'c2VjcmV0';

/// An add-on installed with the person's key in its address's path.
final rigKeyedAddon = RigAddon(
  'https://keyed.invalid/$rigKey/manifest.json',
  _manifest('invalid.rig.keyed', 'Keyed Add-on'),
);

/// A subtitles add-on.
const rigSubtitlesAddon = RigAddon('https://subs.invalid/manifest.json', {
  'id': 'invalid.rig.subtitles',
  'name': 'Rig Subtitles',
  'version': '1.0.0',
  'resources': [
    {
      'name': 'subtitles',
      'types': ['movie', 'series'],
      'idPrefixes': ['tt'],
    },
  ],
  'types': ['movie', 'series'],
  'catalogs': <Object?>[],
});

/// A catalog answer of [count] films, `tt<n>` named `Film <n>`.
Map<String, Object?> catalogBody(int count) => {
  'metas': [
    for (var i = 0; i < count; i++)
      {'id': 'tt${1000000 + i}', 'type': 'movie', 'name': 'Film $i'},
  ],
};

/// What [call] failed with. A call that answers fails the test.
Future<ExtensionFailure> failureOf(Future<Object?> call) async {
  try {
    await call;
  } on ExtensionFailure catch (failure) {
    return failure;
  }
  fail('it answered');
}

/// An [ExtensionFailed] whose message is [message].
Matcher failedWith(Object? message) => isA<ExtensionFailed>().having(
  (failure) => failure.message,
  'message',
  message,
);
