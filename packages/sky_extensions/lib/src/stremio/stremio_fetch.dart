/// The one path every Stremio add-on request takes (plan 2G-4).
///
/// - **A request** is one call on the scheduler's `http` lane
///   ([StremioFetcher.call]). A stream is fetched only inside its walk's call,
///   taking no slot of its own ([StremioFetcher.inside], Ruling 2G-7).
/// - **Its answer** is read into a [StremioAnswer] or a typed
///   [ExtensionFailure] (Ruling 2G-5).
/// - **A body of 16 KiB or more** is decoded and parsed in one `Isolate.run`,
///   off the UI isolate; a shorter one, which the port's head holds whole, in
///   place (Ruling 2G-3), unless its request's parse builds what it stores
///   ([StremioRequest.parseInWorker]: a manifest's), which runs in the worker
///   whatever the size.
/// - **Answers** are kept in a [StremioAnswerCache], bounded by RAM class
///   (Ruling 2G-6).
/// - **Equal requests in flight** share one fetch, a flight. A request a
///   person waits on never shares one with a request nobody waits on (Ruling
///   2G-2), and a call never waits on a flight less urgent than itself
///   (Ruling 2G-22).
///
/// A manifest address can hold the person's key, and so can every address
/// built from it. Nothing here logs an address, or puts one in a failure's
/// text or a check source: an add-on is named by its `ExtensionId.label`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_net/sky_net.dart'
    show ChallengeTriage, siteRootOf, triageChallengePage;

import '../catalog/catalog_build_gate.dart';
import '../js/bridge/page_check.dart';
import '../js/ports.dart';
import '../logging/extension_log.dart';
import '../model/answer_shape.dart';
import '../model/extension_failure.dart';
import '../runtime/extension_worker.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lanes.dart';
import 'stremio_cache.dart';
import 'stremio_manifest.dart' show StremioParser;
import 'stremio_runtime.dart' show kStremioMalformedJson, kStremioNotJson;

/// One request to an add-on: what it asks for, where, how long it may take,
/// and how its answer is read.
///
/// [toString] gives the kind and the add-on's label only: [url] can hold the
/// person's key.
final class StremioRequest<T> {
  StremioRequest({
    required this.addon,
    required this.kind,
    required this.url,
    required this.timeout,
    required this.parse,
    this.personWaiting = false,
    this.waitsOutChecks = false,
    this.forceRefresh = false,
    this.maxBytes = kExtensionHttpMaxBytes,
    this.parseInWorker = false,
  });

  /// The add-on asked, which a failure names.
  final ExtensionId addon;

  /// What is asked for, which sets how long the answer is kept.
  final StremioAnswerKind kind;

  /// The address asked, its query included.
  final Uri url;

  /// How long the request may take: its call's timeout, and the port's.
  final Duration timeout;

  /// Reads the decoded answer. For a body of 16 KiB or more it runs in the
  /// parse worker, so it is a top-level function, or a closure that captures
  /// only plain values (Ruling 2G-3).
  final StremioParser<T> parse;

  /// Whether a person waits on the answer (Ruling 2G-2): a bot check the
  /// request meets may then ask them, and the request never shares a flight
  /// with one nobody waits on.
  final bool personWaiting;

  /// Whether the call's [timeout] stands still while a bot check that the
  /// request meets is worked on, by a hidden page or by the person
  /// ([CallContext.holdTimeout]): for an add, and for the last add-on that a
  /// title's details are asked of, which have nobody else to ask. The ones
  /// before it are left for the next instead.
  final bool waitsOutChecks;

  /// Whether to skip a kept answer. The request still joins an equal one in
  /// flight, as v2's did.
  final bool forceRefresh;

  /// The most of the answer's body to read: 1 MiB for a manifest
  /// (`kStremioManifestMaxBytes`), the port's 8 MiB otherwise (Ruling 2G-4).
  /// For every kind but a manifest, the fetcher reads no more than the RAM
  /// class allows either ([StremioCacheLimits.bodyBytes]: 4 MiB on a low
  /// device). The port refuses a longer body, and ends the request.
  final int maxBytes;

  /// Whether [parse] runs in the parse worker whatever the body's size: a
  /// parse that encodes what it read, as a manifest's listing does, writes
  /// it several times longer at most, so it never runs on the calling
  /// isolate (the construction rule, the final review's Stage 3), and it goes
  /// through the app's one gate for such builds ([catalogBuildGate]). A body
  /// whose head shows it is no JSON is still told so in place.
  final bool parseInWorker;

  @override
  String toString() => 'StremioRequest(${kind.name}, ${addon.label})';
}

/// Turns Stremio requests into answers: the network edge every add-on call
/// goes through.
///
/// **Flights.** Equal requests in flight share one fetch. A flight's key is
/// its kind, its address and whether a person waits on it, and for a call,
/// its priority; its answer is kept under its kind and address alone, so a
/// person-waiting request reads an answer that a background one fetched, but
/// never waits on its fetch.
/// - A call joins a flight of its own priority or a more urgent one
///   (onScreen, then sources, then background), never a less urgent one: a
///   person's request never waits behind background calls, or while the
///   scheduler is paused (Ruling 2G-22). A walk's request joins its flight
///   whatever the priority: it takes no slot.
/// - Every caller of a flight, the one that started it included, is a joiner,
///   and holds no slot of its own. A joiner's scope ends its own wait, at
///   once, as [ExtensionCancelled].
/// - When the last joiner has gone, the flight's own scope is cancelled, and
///   with it the request.
/// - A flight that ends with an answer keeps it, absent ones included, except
///   a manifest, which is never kept (every fetch of one is a fresh one, so a
///   kept one would never be read), an absent directory, which is the
///   caller's failure, and no streams for a request nobody waited on. A
///   failure is never kept.
///
/// **Bodies** are read up to the request's cap, and for every kind but a
/// manifest no further than the RAM class allows
/// ([StremioCacheLimits.bodyBytes]).
///
/// **Failures** are typed ([ExtensionFailure]) and logged once per flight, as
/// `<label>: <kind> failed (<failure kind>)`, with the error's type after
/// the kind when the answer could not be read or could not reach its parse
/// worker. A cancel or an absent answer is not logged.
///
/// **Closing** ends every flight as [ExtensionCancelled], empties the cache,
/// and refuses every later request the same way.
final class StremioFetcher {
  /// A fetcher whose calls run on [scheduler], over the app's [http] and
  /// [clearance]. Its cache is bounded by [limits], and reads the time from
  /// [clock], the real one unless given. Failures go to [log], when given.
  StremioFetcher({
    required this._scheduler,
    required this._http,
    required this._clearance,
    required StremioCacheLimits limits,
    this._log,
    Clock? clock,
  }) : _cache = StremioAnswerCache(limits: limits, clock: clock),
       _bodyBytes = limits.bodyBytes;

  final ExtensionScheduler _scheduler;
  final ExtensionHttp _http;
  final ClearanceAccess _clearance;
  final ExtensionLog? _log;
  final StremioAnswerCache _cache;

  /// The most of any answer's body but a manifest's read, for the RAM class
  /// (the final review's M3).
  final int _bodyBytes;

  /// The flights in progress: a walk's by `<kind>:<address>:<personWaiting>`,
  /// a call's by that and `:<priority>`.
  final Map<String, _Flight> _flights = {};
  bool _closed = false;

  /// [request]'s answer.
  ///
  /// - A fresh kept answer answers at once, with no call, unless the request
  ///   forces a refresh.
  /// - A flight with the request's key, of [priority] or a more urgent one,
  ///   is joined, holding no slot (Ruling 2G-22).
  /// - Otherwise one call on the `http` lane fetches it, at [priority], with
  ///   the request's timeout, held during a check where the request
  ///   [StremioRequest.waitsOutChecks]. [scope] ends this request's wait, and
  ///   the call with it when no other request waits on it.
  ///
  /// A failure throws its [ExtensionFailure]. A stream is refused with an
  /// [ArgumentError]: it is fetched only inside its walk ([inside]).
  Future<StremioAnswer<T>> call<T>(
    StremioRequest<T> request, {
    required CallScope scope,
    required CallPriority priority,
  }) async {
    if (request.kind == StremioAnswerKind.stream) {
      throw ArgumentError.value(
        request.kind,
        'request.kind',
        'a stream is fetched only inside its walk (inside)',
      );
    }
    return _ask(
      request,
      scope,
      priority,
      (flight) => _scheduler.run(
        ExtensionCall<_Fetched>(
          extension: request.addon,
          lane: ExtensionLane.http,
          priority: priority,
          timeout: request.timeout,
          scope: flight.scope,
          run: (context) => _fetch(
            request,
            context.scope,
            flight,
            hold: request.waitsOutChecks ? context.holdTimeout : null,
          ),
        ),
      ),
    );
  }

  /// [request]'s answer, for a stream, from inside the running walk whose
  /// [context] it is given (Rulings 2G-7 and 2G-25): with the cache and
  /// flights of [call], but no slot of its own, so a walk never waits on a
  /// call queued behind it.
  ///
  /// **The wait** hangs on [scope] when it is given, else on the walk's own
  /// scope, `context.scope`. A given [scope] must be one made under
  /// `context.scope`, such as an alias race's or a budget's, so that the
  /// walk's cancel, or its timeout, still reaches it; cancelling it ends only
  /// the requests that wait under it. Nothing can check that ancestry: it is
  /// the caller's to keep. A cancelled walk's requests are refused, whatever
  /// [scope].
  ///
  /// **What [context] guarantees,** and no more: the scheduler hands one only
  /// to a running call, so a caller holds one only inside its walk. One kept
  /// after its walk has ended must not be used: the scheduler then only
  /// detaches its scope, so a request would go with no call running. And
  /// [CallContext] is an interface, which other code could implement.
  ///
  /// The flight times itself: at the request's timeout it is cancelled, and
  /// every joiner fails with [ExtensionTimedOut]. A walk that stops waiting
  /// on a request before it returns cancels it, through the scope it waits
  /// under.
  ///
  /// Every other kind is refused with an [ArgumentError].
  Future<StremioAnswer<T>> inside<T>(
    StremioRequest<T> request, {
    required CallContext context,
    CallScope? scope,
  }) async {
    if (request.kind != StremioAnswerKind.stream) {
      throw ArgumentError.value(
        request.kind,
        'request.kind',
        'only a stream is fetched inside a walk',
      );
    }
    if (context.isCancelled) throw ExtensionCancelled(request.addon);
    return _ask(request, scope ?? context.scope, null, (flight) {
      flight.timer = Timer(request.timeout, () {
        // The request is ended first, so that nothing the failure sets off
        // can keep it going.
        flight.scope.cancel();
        _fail(flight, ExtensionTimedOut(request.addon, request.timeout));
      });
      return _fetch(request, flight.scope, flight);
    });
  }

  /// Drops the kept catalogs, meta, streams and subtitles of the add-on at
  /// [manifestUrl] ([StremioAnswerCache.invalidate]).
  void invalidate(String manifestUrl) => _cache.invalidate(manifestUrl);

  /// Drops every kept answer. Flights in progress keep theirs when they end.
  void clear() => _cache.clear();

  /// Ends every flight, its joiners failing [ExtensionCancelled] and its
  /// request cancelled, and empties the cache. Every later request is refused
  /// as [ExtensionCancelled]. Closing again does nothing.
  void close() {
    if (_closed) return;
    _closed = true;
    final flights = [..._flights.values];
    _flights.clear();
    for (final flight in flights) {
      flight
        ..ended = true
        ..timer?.cancel();
      for (final joiner in flight.takeJoiners()) {
        joiner.fail(ExtensionCancelled(joiner.addon));
      }
      flight.scope.cancel();
    }
    _cache.clear();
  }

  /// How many answers are kept. For tests.
  int get debugEntryCount => _cache.length;

  /// [request]'s answer: kept, joined, or from a flight [fetch] starts. A
  /// call has its [priority]; a walk's request has none.
  Future<StremioAnswer<T>> _ask<T>(
    StremioRequest<T> request,
    CallScope scope,
    CallPriority? priority,
    Future<_Fetched> Function(_Flight flight) fetch,
  ) {
    if (_closed || scope.isCancelled) throw ExtensionCancelled(request.addon);
    if (!request.forceRefresh) {
      final kept = _cache.read(request.kind, request.url);
      final typed = kept == null ? null : _typed<T>(kept);
      if (typed != null) return Future.value(typed);
    }
    final key = '${request.kind.name}:${request.url}:${request.personWaiting}';
    final flight =
        _joinable(key, priority) ??
        _start(
          priority == null ? key : '$key:${priority.name}',
          request,
          fetch,
        );
    return _join<T>(flight, request.addon, scope);
  }

  /// The flight under [key] a request of [priority] joins: for a call, the
  /// most urgent one of its priority or a more urgent one (Ruling 2G-22);
  /// for a walk's request, with no priority, the one there is.
  _Flight? _joinable(String key, CallPriority? priority) {
    if (priority == null) return _flights[key];
    for (final urgency in CallPriority.values) {
      if (urgency.index > priority.index) break;
      final flight = _flights['$key:${urgency.name}'];
      if (flight != null) return flight;
    }
    return null;
  }

  /// A flight for [request] under [key], whose fetch [fetch] starts.
  _Flight _start(
    String key,
    StremioRequest<Object?> request,
    Future<_Fetched> Function(_Flight flight) fetch,
  ) {
    final flight = _Flight(key, request);
    _flights[key] = flight;
    unawaited(
      Future.sync(() => fetch(flight)).then(
        (fetched) => _land(flight, fetched),
        onError: (Object error) =>
            _fail(flight, _failureOf(error, request.addon)),
      ),
    );
    return flight;
  }

  /// Joins [flight] for a request from [addon], which [scope] ends.
  Future<StremioAnswer<T>> _join<T>(
    _Flight flight,
    ExtensionId addon,
    CallScope scope,
  ) {
    // The joiner's own scope, detached once it is answered, so that [scope]
    // keeps nothing of a flight that is over.
    final joiner = _Joiner(addon, CallScope(parent: scope));
    flight.joiners.add(joiner);
    unawaited(joiner.scope.whenCancelled.then((_) => _leave(flight, joiner)));
    return joiner.done.future.then(
      (answer) =>
          _typed<T>(answer) ??
          (throw ExtensionFailed(
            addon,
            '$_unread (${_typeOf(answer)}, not $T)',
            isOurs: true,
          )),
    );
  }

  /// Ends [joiner]'s wait as cancelled. The last joiner to go cancels the
  /// flight, and its request.
  void _leave(_Flight flight, _Joiner joiner) {
    if (!flight.joiners.remove(joiner)) return;
    joiner.fail(ExtensionCancelled(joiner.addon));
    if (flight.joiners.isEmpty && !flight.ended) {
      _end(flight);
      flight.scope.cancel();
    }
  }

  /// Ends [flight] with [fetched]: kept, then given to every joiner.
  void _land(_Flight flight, _Fetched fetched) {
    if (flight.ended) return;
    _end(flight);
    final request = flight.request;
    if (_keeps(request.kind) &&
        (fetched.answer is StremioFound || _keepsAbsent(request.kind)) &&
        !_mayFindMore(request, fetched.answer)) {
      _cache.write(
        request.kind,
        request.url,
        fetched.answer,
        weight: fetched.weight,
      );
    }
    for (final joiner in flight.takeJoiners()) {
      // A joiner cancelled after the flight's answer came, but before its
      // leave ran, is cancelled all the same. No test reaches this branch: it
      // needs a cancel that falls between the fetch's end and this landing
      // (Ruling 2G-24).
      if (joiner.scope.isCancelled) {
        joiner.fail(ExtensionCancelled(joiner.addon));
      } else {
        joiner.answer(fetched.answer);
      }
    }
  }

  /// Ends [flight] with [failure], given to every joiner, then logged.
  void _fail(_Flight flight, ExtensionFailure failure) {
    if (flight.ended) return;
    _end(flight);
    for (final joiner in flight.takeJoiners()) {
      joiner.fail(
        joiner.scope.isCancelled ? ExtensionCancelled(joiner.addon) : failure,
      );
    }
    if (failure is ExtensionCancelled) return;
    final request = flight.request;
    final cause = flight.causeOf(failure);
    final kind = cause == null ? failure.kind : '${failure.kind}: $cause';
    try {
      _log?.call(
        '${request.addon.label}: ${request.kind.name} failed ($kind)',
        warning: true,
      );
    } catch (_) {
      // A log that throws does no harm: the flight has ended, and its
      // joiners have their failure (as the scheduler guards its own log).
    }
  }

  /// Marks [flight] ended and takes it out of the flights, before any joiner
  /// is answered: a request made from then on starts a flight of its own.
  void _end(_Flight flight) {
    flight
      ..ended = true
      ..timer?.cancel();
    if (identical(_flights[flight.key], flight)) _flights.remove(flight.key);
  }

  /// Sends [request] under [scope], and reads its answer (Ruling 2G-5):
  /// 1. the port's failure is the network's;
  /// 2. 404 is absent;
  /// 3. a 2xx body that is empty, or only whitespace, is absent;
  /// 4. a 2xx body that opens with `{` or `[`, past whitespace and
  ///    byte-order marks, is decoded and parsed; malformed JSON or UTF-8 is a
  ///    failure, and the parser's null is absent. A parser that throws, and a
  ///    parse that cannot cross to or from its worker, are failures that name
  ///    the error's type;
  /// 5. any other 2xx body is not JSON. Answering 200 with no type, or HTML,
  ///    it is a page the clearance is asked once to clear, given the site's
  ///    root rather than the address asked: cleared, the request goes once
  ///    more, to the address asked, marked retried, and that answer is read
  ///    by these same steps. Not cleared, or still such a page after that
  ///    resend, it is a check that needs the person when sky_net reads its
  ///    head as one, naming the host it ended on, and not JSON otherwise
  ///    (Ruling 2H-29);
  /// 6. any other status is triaged: a check needs the person, a block is
  ///    the network's, anything else is the status.
  ///
  /// [hold] is told of each check that is worked on meanwhile, by the port or
  /// in step 5, and when it is over.
  Future<_Fetched> _fetch<T>(
    StremioRequest<T> request,
    CallScope scope,
    _Flight flight, {
    void Function({required bool held})? hold,
  }) async {
    final addon = request.addon;
    final sent = ExtensionHttpRequest(
      method: 'GET',
      url: request.url,
      headers: const {'Accept': 'application/json'},
      maxBytes: request.kind == StremioAnswerKind.manifest
          ? request.maxBytes
          : min(request.maxBytes, _bodyBytes),
      personWaiting: request.personWaiting,
      checkSource: addon.label,
      timeout: request.timeout,
      onCheckWait: hold == null
          ? null
          : ({required waiting}) => hold(held: waiting),
    );
    var response = await _send(sent, scope, addon);
    var checked = false;
    while (true) {
      final status = response.statusCode;
      if (status == 404) return _notFound;
      if (status < 200 || status > 299) throw _refusal(response, addon);
      final read = await _read(
        response,
        request.parse,
        inWorker: request.parseInWorker,
      );
      if (scope.isCancelled) throw ExtensionCancelled(addon);
      switch (read.reading) {
        case _Reading.found:
          return (
            answer: StremioFound<T>(read.value as T),
            // What its objects weigh: its body, times its kind's measure
            // (the final review's M1).
            weight: read.weight * request.kind.weightPerByte,
          );
        case _Reading.absent:
          return answerShapeOf(response.head) == ExtensionAnswerShape.empty
              ? _nothing
              : _absent;
        case _Reading.malformed:
          throw ExtensionFailed(
            addon,
            kStremioMalformedJson,
            answered: answerShapeOf(response.head),
            isOurs: true,
          );
        case _Reading.unreadable:
          // The parser threw: the answer is the add-on's.
          throw flight.blame(
            ExtensionFailed(addon, "$_unread (${read.cause})", isOurs: true),
            read.cause,
          );
        case _Reading.unsent:
          // The parse never ran off the isolate, or its value could not come
          // back: the fault is the parser's, not the add-on's.
          throw flight.blame(
            ExtensionFailed(
              addon,
              'the answer could not cross to or from its parse worker '
              '(${read.cause})',
              isOurs: true,
            ),
            read.cause,
          );
        case _Reading.notJson:
          break;
      }
      if (checked || status != 200 || !mayBeCheckPage(response)) {
        throw checked
            ? _pageFailure(response, addon)
            : _notJson(response, addon);
      }
      checked = true;
      final bool cleared;
      hold?.call(held: true);
      try {
        cleared = await _clearance.clearPageCheck(
          siteRootOf(request.url),
          status,
          headTextOf(response),
          headers: response.headers,
          personWaiting: request.personWaiting,
          stillWaiting: () => !scope.isCancelled,
          checkSource: addon.label,
        );
      } finally {
        hold?.call(held: false);
      }
      if (!cleared) throw _pageFailure(response, addon);
      if (scope.isCancelled) throw ExtensionCancelled(addon);
      response = await _send(sent.copyWith(retried: true), scope, addon);
    }
  }

  /// What a 200 page that is not JSON stands for once its one check is past,
  /// not cleared or still standing after its resend (Ruling 2H-29): a check
  /// only the person can pass, when sky_net reads its head as one
  /// (`triageChallengePage`), at the host it ended on; any other page is not
  /// JSON, which is no add-on's answer.
  static ExtensionFailure _pageFailure(
    ExtensionHttpResponse response,
    ExtensionId addon,
  ) =>
      triageChallengePage(
            response.statusCode,
            (name) => headerOf(response.headers, name),
            headTextOf(response),
          ) ==
          ChallengeTriage.challenge
      ? ExtensionNeedsPerson(addon, response.finalUrl.host)
      : _notJson(response, addon);

  /// The failure a body that is not JSON is, with what it is instead.
  static ExtensionFailed _notJson(
    ExtensionHttpResponse response,
    ExtensionId addon,
  ) => ExtensionFailed(
    addon,
    kStremioNotJson,
    answered: answerShapeOf(response.head),
    isOurs: true,
  );

  /// [request]'s response, its port's failure the network's.
  Future<ExtensionHttpResponse> _send(
    ExtensionHttpRequest request,
    CallScope scope,
    ExtensionId addon,
  ) async {
    final ExtensionHttpResponse response;
    try {
      response = await _http.send(request, scope: scope);
    } on ExtensionHttpException catch (error) {
      throw ExtensionNetworkFailed(
        addon,
        error.message,
        reason: error.reason,
        limitBytes: error.limitBytes,
        failedHost: error.host,
      );
    }
    // Nobody waits on it any more: it is read no further.
    if (scope.isCancelled) throw ExtensionCancelled(addon);
    return response;
  }

  /// The failure a refused [response] stands for: a bot check, a block, or
  /// its status, from the host it ended on (Ruling 2G-5), as
  /// [triageRefusal] reads it.
  static ExtensionFailure _refusal(
    ExtensionHttpResponse response,
    ExtensionId addon,
  ) {
    final status = response.statusCode;
    final host = response.finalUrl.host;
    return switch (triageRefusal(response)) {
      ChallengeTriage.challenge => ExtensionNeedsPerson(addon, host),
      ChallengeTriage.block => ExtensionBlocked(addon, host),
      ChallengeTriage.none ||
      ChallengeTriage.unsure => ExtensionHttpFailed(addon, status, host),
    };
  }

  /// Reads [response]'s body with [parse]: in place when its head is the
  /// whole of it, else in the parse worker (Ruling 2G-3); in the worker
  /// whatever its size [inWorker].
  static Future<_BodyRead> _read(
    ExtensionHttpResponse response,
    StremioParser<Object?> parse, {
    required bool inWorker,
  }) async {
    final head = response.head;
    if (!inWorker && head.length < kExtensionHttpHeadBytes) {
      return _readBody(head, parse);
    }
    // A longer body: its head shows how it opens, unless it is all skipped,
    // or the character there may be cut in two at the head's end. A body
    // that is not JSON need not cross to a worker to be told so.
    final start = _jsonStart(head);
    if (start + 3 <= head.length && !_opensJson(head[start])) {
      return const _BodyRead(_Reading.notJson);
    }
    try {
      if (!inWorker) return await _readAway(response.body, parse);
      // It builds what is stored: one build at a time, whatever the system.
      return await catalogBuildGate.run(() => _readAway(response.body, parse));
    } on Object catch (error) {
      // The parser, or the value it made, could not cross to or from the
      // worker. _readBody never throws, so nothing else ends up here.
      return _BodyRead(_Reading.unsent, cause: '${error.runtimeType}');
    }
  }

  /// Whether an answer of [kind] is kept at all. A manifest never is: every
  /// fetch of one forces a refresh (`StremioRuntime.fetchManifest`), so a
  /// kept one would never be read, and 2H's update pass would push out
  /// answers that are (the final review's M2).
  static bool _keeps(StremioAnswerKind kind) =>
      kind != StremioAnswerKind.manifest;

  /// Whether an absent answer of [kind] is kept. An absent manifest, or
  /// directory, is the caller's failure, so the next ask goes to the network
  /// again (v2 asked the directory again at once after junk).
  static bool _keepsAbsent(StremioAnswerKind kind) =>
      kind != StremioAnswerKind.manifest && kind != StremioAnswerKind.directory;

  /// Whether [answer] has no streams for a [request] nobody waited on: a
  /// person who asks next may get some. Many an add-on begins to look only as
  /// it is asked. Nuvio's cache does the same.
  static bool _mayFindMore(
    StremioRequest<Object?> request,
    StremioAnswer<Object?> answer,
  ) =>
      request.kind == StremioAnswerKind.stream &&
      !request.personWaiting &&
      switch (answer) {
        StremioFound(:final value) => value is Iterable && value.isEmpty,
        StremioAbsent() => true,
      };

  /// [error] as a failure: itself when it is one, else its text, as the
  /// scheduler turns a call's other errors into one.
  ///
  /// Its twin is the scheduler's `_Pending._toFailure`
  /// (`lib/src/scheduler/lane_scheduler.dart`), private to that library: the
  /// two must turn an error into a failure alike (Ruling 2G-24).
  static ExtensionFailure _failureOf(Object error, ExtensionId addon) {
    if (error is ExtensionFailure) return error;
    String text;
    try {
      text = '$error';
    } on Object {
      text = Error.safeToString(error);
    }
    return ExtensionFailed(addon, text, isOurs: true);
  }
}

const _unread = "the add-on's answer could not be read";

/// What an absent answer weighs in the cache.
const _absentWeight = 64;

/// What a flight ends with: its answer, and what it weighs in the cache.
typedef _Fetched = ({StremioAnswer<Object?> answer, int weight});

const _Fetched _absent = (
  answer: StremioAbsent<Never>(),
  weight: _absentWeight,
);

const _Fetched _nothing = (
  answer: StremioAbsent<Never>(empty: true),
  weight: _absentWeight,
);

const _Fetched _notFound = (
  answer: StremioAbsent<Never>(notFound: true),
  weight: _absentWeight,
);

/// [answer] as an answer of [T]; null when its value is no [T], as when a
/// request's parser gives another type than its flight's, or than a kept
/// answer's.
StremioAnswer<T>? _typed<T>(StremioAnswer<Object?> answer) {
  // An absent answer is a StremioAbsent<Never>, an answer of every type.
  if (answer is StremioAnswer<T>) return answer;
  return switch (answer) {
    StremioFound(:final value) => value is T ? StremioFound<T>(value) : null,
    StremioAbsent(:final notFound, :final empty) => StremioAbsent<T>(
      notFound: notFound,
      empty: empty,
    ),
  };
}

/// The type of the value [answer] holds, for a message.
String _typeOf(StremioAnswer<Object?> answer) => switch (answer) {
  StremioFound(:final value) => '${value.runtimeType}',
  StremioAbsent() => 'nothing',
};

/// One shared fetch, and the requests waiting on it.
final class _Flight {
  _Flight(this.key, this.request);

  final String key;

  /// The request that started it, whose kind, address and add-on it fetches.
  final StremioRequest<Object?> request;

  /// The flight's own scope, never a caller's: cancelled when its last
  /// joiner goes, at an inside flight's timeout, or on close.
  final CallScope scope = CallScope();

  final Set<_Joiner> joiners = {};

  /// An inside flight's timeout.
  Timer? timer;

  bool ended = false;

  /// The failure the flight's fetch ended with when its answer could not be
  /// read, or could not reach its parse worker, and the error's type, which
  /// the log line names beside it.
  ({ExtensionFailure failure, String type})? _cause;

  /// [failure], noted as the one whose error's type is [type].
  ExtensionFailure blame(ExtensionFailure failure, String? type) {
    if (type != null) _cause = (failure: failure, type: type);
    return failure;
  }

  /// The error's type [blame] noted for [failure], or null.
  String? causeOf(ExtensionFailure failure) {
    final cause = _cause;
    return cause != null && identical(cause.failure, failure)
        ? cause.type
        : null;
  }

  /// Every joiner, taken out of the flight.
  List<_Joiner> takeJoiners() {
    final all = [...joiners];
    joiners.clear();
    return all;
  }
}

/// One request waiting on a flight.
final class _Joiner {
  _Joiner(this.addon, this.scope);

  final ExtensionId addon;

  /// The joiner's own scope, a child of its caller's.
  final CallScope scope;

  final Completer<StremioAnswer<Object?>> done = Completer();

  void answer(StremioAnswer<Object?> answer) {
    scope.detach();
    if (!done.isCompleted) done.complete(answer);
  }

  void fail(ExtensionFailure failure) {
    scope.detach();
    if (!done.isCompleted) done.completeError(failure);
  }
}

/// How a body read: [unreadable] when its parser threw, [unsent] when the
/// parse could not cross to or from its worker.
enum _Reading { found, absent, notJson, malformed, unreadable, unsent }

/// What [_readBody] made of a body. It crosses back from the parse worker,
/// so it holds plain values only.
final class _BodyRead {
  const _BodyRead(
    this.reading, {
    this.value,
    this.weight = _absentWeight,
    this.cause,
  });

  final _Reading reading;

  /// The parsed value, for [_Reading.found].
  final Object? value;

  /// The body's length when found, which the answer's weight in the cache
  /// is worked out from.
  final int weight;

  /// The error's type, for [_Reading.unreadable] and [_Reading.unsent]: a
  /// type's name, never its text, which can hold an address.
  final String? cause;
}

/// UTF-8 straight to JSON in one pass, as sky_net decodes. Malformed UTF-8
/// is an error.
final Converter<List<int>, Object?> _utf8Json = const Utf8Decoder().fuse(
  const JsonDecoder(),
);

/// Reads [body] with [parse] in a worker isolate, `stremio parse` (Ruling
/// 2G-3).
///
/// The body crosses as the port gave it, without a copy, and the answer comes
/// back by `Isolate.exit`, without one either. The closure captures only the
/// body and the parser: one made inside a method can share its context with
/// that method's other closures, and then cannot be sent.
Future<_BodyRead> _readAway(
  TransferableTypedData body,
  StremioParser<Object?> parse,
) => runExtensionWorker(
  () => _readBody(body.materialize().asUint8List(), parse),
  debugName: 'stremio parse',
);

/// Reads [bytes], a whole body, with [parse] (Ruling 2G-5's steps 3 and 4).
/// It never throws.
_BodyRead _readBody(Uint8List bytes, StremioParser<Object?> parse) {
  final start = _jsonStart(bytes);
  if (start == bytes.length) return const _BodyRead(_Reading.absent);
  if (!_opensJson(bytes[start])) return const _BodyRead(_Reading.notJson);
  final Object? json;
  try {
    json = _utf8Json.convert(Uint8List.sublistView(bytes, start));
  } on Object {
    return const _BodyRead(_Reading.malformed);
  }
  final Object? value;
  try {
    value = parse(json);
  } on Object catch (error) {
    return _BodyRead(_Reading.unreadable, cause: '${error.runtimeType}');
  }
  return value == null
      ? const _BodyRead(_Reading.absent)
      : _BodyRead(_Reading.found, value: value, weight: bytes.length);
}

bool _opensJson(int byte) => byte == 0x7B || byte == 0x5B; // { or [

/// Where [bytes] start past every character `String.trimLeft` skips: the
/// Unicode White_Space characters and the byte-order mark, as v2 skipped them
/// before its `{` or `[` check. [bytes]' length when every byte is skipped.
///
/// A byte that starts no well-formed UTF-8 character stops the skip, as the
/// U+FFFD it was to v2 did.
int _jsonStart(Uint8List bytes) {
  var at = 0;
  while (at < bytes.length) {
    final lead = bytes[at];
    if (lead < 0x80) {
      if (lead != 0x20 && (lead < 0x09 || lead > 0x0D)) return at;
      at++;
      continue;
    }
    // Every other character skipped takes two bytes or three.
    final int length;
    var unit = 0;
    if (lead >= 0xC2 && lead <= 0xDF) {
      length = 2;
      unit = lead & 0x1F;
    } else if (lead >= 0xE0 && lead <= 0xEF) {
      length = 3;
      unit = lead & 0x0F;
    } else {
      return at;
    }
    if (at + length > bytes.length) return at;
    for (var i = 1; i < length; i++) {
      final next = bytes[at + i];
      if ((next & 0xC0) != 0x80) return at;
      unit = (unit << 6) | (next & 0x3F);
    }
    // An overlong form is no character.
    if (length == 3 && unit < 0x800) return at;
    if (!_isWideSpace(unit)) return at;
    at += length;
  }
  return at;
}

/// Whether [unit], past ASCII, is one of the characters `String.trimLeft`
/// skips (the VM's `_isTwoByteWhitespace`).
bool _isWideSpace(int unit) =>
    unit == 0x85 ||
    unit == 0xA0 ||
    unit == 0x1680 ||
    (unit >= 0x2000 && unit <= 0x200A) ||
    unit == 0x2028 ||
    unit == 0x2029 ||
    unit == 0x202F ||
    unit == 0x205F ||
    unit == 0x3000 ||
    unit == 0xFEFF;
