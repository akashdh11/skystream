/// The main side of one Nuvio run (Rulings 2E-2 to 2E-5): the bridge slot of
/// a `nuvio` slot, which answers the run's `fetch` with v2's HTTP semantics
/// over the app's shared client, and its `Cloudflare.solve` over the app's
/// clearance, holding the run's clock while a check waits.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate' show TransferableTypedData;

import 'package:clock/clock.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, redactAndCut;
import 'package:sky_net/sky_net.dart'
    show
        ChallengeTriage,
        checkAddressOf,
        isWebAddress,
        kDefaultBrowserUserAgent,
        triageChallengeBody,
        triageChallengeHeaders,
        triageChallengePage;

import '../js/bridge/fetch_limiter.dart';
import '../js/bridge/forwarded_channels.dart';
import '../js/bridge/main_bridge.dart';
import '../js/bridge/page_check.dart';
import '../js/ports.dart';
import '../js/protocol.dart';
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../scheduler/call_scope.dart';

/// The bridge slot of one Nuvio run's slot (Rulings 2E-1 to 2E-5). It
/// answers the two calls a run forwards, as v2's `NuvioEngineHttp` answered
/// them (`nuvio_engine.dart:436-876`, facts-v2 §3.6 and §3.7).
///
/// **The run's flags** are read once, from the run's snapshot: `personWaiting`
/// and `mayStartChecks`, each true only as `'true'`; `checkSource`, else the
/// scraper's label (Ruling 2E-5); and `maxCheckWaitMs`, the cap on held time
/// in whole milliseconds, else 2 minutes. No other value of the snapshot is
/// kept: the TMDB key and the settings are in it too.
///
/// **`nuvio_fetch` `{id, url, method, headers, body, follow}`** goes through
/// the app's port, [ExtensionHttp] (Ruling 2E-4):
/// - **cookies:** a jar per run and per exact host, name to value, filled
///   from every hop's `set-cookie`; a request carries its host's cookies,
///   unless the scraper set its own `Cookie`, which then replaces them for
///   that request. The client's clearance interceptor puts a site's
///   clearance on every request, so nothing of the clearance is merged here,
///   and every request asks it for the check's cookies only, never a person's
///   sign-in beside them, as v2's runs took them (Ruling 2E-40);
/// - **redirects:** the client follows none; with `follow`, the slot follows
///   a 301, 302, 303, 307 or 308 that has a `location`, at most 5 hops, the
///   method and body kept even on a 303 (v2's); without it, the 3xx is the
///   answer;
/// - **the request:** the scraper's headers, but for its `Accept-Encoding`
///   (the client asks for gzip itself, and no `identity` is added), its
///   `Content-Length` (the client writes the true one) and any header the
///   client could not send (v2's dart:io client skipped those); the browser
///   agent and `accept: */*` when the scraper gives none; its body only when
///   not empty and the method is not GET, with no type the scraper didn't
///   name (Ruling 2E-37); a body past 8 MiB, or 1 MiB for media, cut and
///   answered; 30 s;
/// - **one retry,** 300 ms after a failure to reach the host, of any method,
///   which sends the whole fetch again; never after a timeout;
/// - **a 200 check page**, an answer of 200 with no type or HTML, goes to
///   [ClearanceAccess.clearPageCheck] once, with its head, unless the run may
///   start no check (Ruling 2E-36); when that clears it, the fetch goes once
///   more, marked retried;
/// - **the answer** is v2's `{ok, status, statusText, url, redirected,
///   headers, body}`: `ok` for 200 to 299, the status's own text, the address
///   the hops ended at, the headers lower-cased with their first value only,
///   and the body as bytes beside it, which the worker decodes as UTF-8 into
///   its place. A failure is `{__nuvioError: <label>}`, with no address in
///   the label, which the polyfill turns into v2's `{ok: false, status: 0}`;
/// - **in flight** (Ruling 2E-82): each fetch takes a place among the run's
///   fetches in flight before its first hop, at most 8, 4 to one host, keyed
///   by that hop's host ([FetchLimiter]). It keeps the place through its
///   redirects, its page check and its retry, and gives it back however it
///   ends. A fetch waiting for a place holds no hold of the run clock; the
///   slot's close fails it as cancelled;
/// - **failures told** (the final review's M3): the run's first three failed
///   fetches are warned of, each by its label; the rest are counted, and the
///   count is told in one line when the slot closes.
///
/// **`nuvio_cf_solve` `{id, url}`** asks [ClearanceAccess.solveSite] for the
/// site, and answers `{Cookie: 'k=v; …', 'User-Agent': …}`, its check cookies
/// only, the `Cookie` empty when it holds none (Ruling 2E-25). It is refused
/// at once with the error `Cloudflare check not cleared`, the form of fetch's
/// failures, when the address is no http(s) one with a host (the app's check
/// page would load it, Ruling 2E-38), when the run may start no check, when
/// the host answered this run with a block page, when no host that refused
/// the run (a 403, 429 or 503, or a check left standing, a 200 one included)
/// matches it by suffix either way round, or when the run's held time is
/// spent. A site cleared so is kept in the clearance's store, and the client
/// puts its check cookies on the run's later requests to the site.
///
/// **The run clock** (Ruling 2E-3). The slot holds the slot's run clock
/// while the run waits on a check: one the client works through for one of
/// the run's requests (the request's `onCheckWait`), a page check, and a
/// solve. A request's holds all end when its send returns or throws, so a
/// cancel during a solve never leaves the clock stopped. Held time counts
/// against the run's cap: once it is spent, every hold is let go, and none
/// is taken again, so the run's own budget bounds what is left, and a solve
/// or a page check is answered with its default at once.
///
/// **On close** the run's requests are cancelled, its fetches waiting for a
/// place fail, every hold is let go, the jar and the hosts are dropped, and
/// later calls are dropped.
///
/// It logs a channel and a kind, never an address, a header, a body or a
/// value of the snapshot.
final class NuvioBridgeSlot implements BridgeSlot {
  /// The bridge slot of a run of [owner], whose snapshot is [preferences].
  /// Each answer goes back through [reply]; [holdClock] holds the slot's run
  /// clock, or lets a hold go (Ruling 2E-3). Requests go through [http], and
  /// checks through [clearance].
  NuvioBridgeSlot(
    this.owner, {
    required this._http,
    required this._clearance,
    required Map<String, String> preferences,
    required this._reply,
    required this._holdClock,
    this._log,
  }) : _personWaiting = preferences[_personWaitingKey] == 'true',
       _mayStartChecks = preferences[_mayStartChecksKey] == 'true',
       _checkSource = switch (preferences[_checkSourceKey]) {
         final String source when source.isNotEmpty => source,
         _ => owner.label,
       },
       _maxCheckWait = _maxCheckWaitOf(preferences[_maxCheckWaitKey]);

  /// The scraper the run is of.
  @override
  final ExtensionId owner;

  final ExtensionHttp _http;
  final ClearanceAccess _clearance;
  final void Function(BridgeReply reply) _reply;
  final void Function({required bool held}) _holdClock;
  final ExtensionLog? _log;

  /// Whether a person waits on the run (Ruling 2E-5): a check may then ask
  /// them, until the slot closes.
  final bool _personWaiting;

  /// Whether the run may ask for a check itself (`Cloudflare.solve`): never
  /// in a settings run.
  final bool _mayStartChecks;

  /// What the run's checks are filed under: the scraper's label.
  final String _checkSource;

  /// The most of the run's time the slot holds its clock.
  final Duration _maxCheckWait;

  /// The run's requests, cancelled when the slot closes.
  final _scope = CallScope();

  /// The run's fetches in flight (Ruling 2E-82).
  late final _inFlight = FetchLimiter(owner);

  /// How many of the run's fetches failed, the warned ones included.
  int _failedFetches = 0;

  /// The run's cookies, by exact host: each value by its name.
  final _jar = <String, Map<String, String>>{};

  /// The hosts that refused one of the run's requests.
  final _refused = <String>{};

  /// The hosts that answered the run with a block page.
  final _blocked = <String>{};

  /// The holds of the run clock taken and not yet let go.
  final _held = <_Hold>{};

  /// When the clock was last held after running.
  DateTime? _heldSince;

  /// How long the clock was held, over every hold already let go.
  Duration _heldFor = Duration.zero;

  /// Lets every hold go when the held time is spent.
  Timer? _cap;

  /// Whether the held time is spent: no hold is taken again.
  bool _spent = false;

  bool _closed = false;

  /// Calls the scraper's installer, `__nvInstall_<namespace>`, with no
  /// argument, after taking it off `globalThis`, but only when it is a plain,
  /// configurable function: an accessor squatting the name, or a function
  /// that cannot be deleted, is left as it is and never called. With no
  /// installer it does nothing. It is evaluated as text, never cached.
  @override
  String installScript(String namespace) {
    final key = jsonEncode('$kNuvioInstallerPrefix$namespace');
    return '(function(){'
        'var __d = Object.getOwnPropertyDescriptor(globalThis, $key);'
        'if (!__d || typeof __d.value !== "function" || !__d.configurable) '
        'return;'
        'delete globalThis[$key];'
        '__d.value();'
        '})();';
  }

  /// A run is one call in one slot, which closes after it: the requests end
  /// with the slot ([close]).
  @override
  void Function() openCall(
    String namespace,
    String export, {
    bool background = false,
  }) => _nothing;

  /// Answers [call]. The future completes when it is answered, or dropped,
  /// and never with an error. A call with no `id`, which nobody waits for,
  /// is never made, as in v2.
  @override
  Future<void> handle(BridgeCall call) async {
    if (_closed || call.payload['id'] is! String) return;
    Map<String, Object?> value;
    TransferableTypedData? body;
    try {
      switch (call.channel) {
        case kNuvioFetchChannel:
          (value, body) = await _fetch(call.payload);
        case kNuvioCfSolveChannel:
          value = await _solve(call.payload);
        default:
          _warn('a call on ${call.channel}, which a nuvio slot has not');
          value = _failure(_bridgeFailed);
      }
    } on Object catch (error) {
      // The slot's own failure: each call catches the scraper's and the
      // network's.
      _warn('${call.channel} failed (${error.runtimeType})');
      (value, body) = (_failure(_bridgeFailed), null);
    }
    _send(BridgeReply(call.bridgeId, value: value, bytes: body));
  }

  /// Closes the bridge: the run's requests are cancelled, its fetches
  /// waiting for a place fail, every hold of the run clock is let go, the
  /// jar and the hosts are dropped, and later calls are dropped. The failed
  /// fetches past the three warned of are told in one line.
  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _inFlight.close();
    _scope.cancel();
    for (final hold in [..._held]) {
      _letGo(hold);
    }
    _jar.clear();
    _refused.clear();
    _blocked.clear();
    final untold = _failedFetches - _fetchFailuresWarned;
    if (untold > 0) {
      _warn(
        '$untold more nuvio_fetch failure${untold == 1 ? '' : 's'}, '
        'not logged one by one',
      );
    }
  }

  // -- fetch ------------------------------------------------------------------

  /// The scraper's request [payload], answered as v2's engine answered it:
  /// the answer, with the body's bytes beside it, or a failure. It never
  /// throws. It runs once it has a place among the run's fetches in flight,
  /// keyed by its first hop's host, which it keeps to its end.
  Future<(Map<String, Object?>, TransferableTypedData?)> _fetch(
    Map<String, Object?> payload,
  ) async {
    try {
      final asked = _Asked.of(payload);
      return await _inFlight.run(asked.url.host, _scope, () async {
        var reached = await _sendWithRetry(asked, retried: false);
        if (mayBeCheckPage(reached.response) &&
            await _pageCheckCleared(asked, reached)) {
          // Solved: sent once more, with its clearance, marked as the retry
          // (Ruling 2D-27, v2's `ClearanceExtra.retried`), and answered as it
          // is.
          reached = await _sendWithRetry(asked, retried: true);
        }
        return (_answerOf(reached), reached.response.body);
      });
    } on Object catch (error) {
      final label = _labelOf(error);
      // A request its run stopped waiting for fails as cancelled: the cancel
      // working, not a failure to report.
      if (!_closed) _fetchFailed(label);
      return (_failure(label), null);
    }
  }

  /// Warns of a failed fetch by its [label], while the run has warned of
  /// fewer than three; the rest are only counted (the final review's M3).
  void _fetchFailed(String label) {
    if (_failedFetches++ < _fetchFailuresWarned) {
      _warn('nuvio_fetch failed: $label');
    }
  }

  /// [asked] sent, its redirects followed, and sent once more 300 ms on when
  /// it never reached its host, as v2 sent its whole fetch once more after a
  /// socket or handshake failure. A timeout, which may have reached the site,
  /// is not.
  Future<_Reached> _sendWithRetry(_Asked asked, {required bool retried}) async {
    try {
      return await _follow(asked, retried: retried);
    } on ExtensionHttpException catch (error) {
      if (!error.connectionFailed || _closed) rethrow;
    }
    await Future<void>.delayed(_retryAfter);
    if (_closed) throw const ExtensionHttpException(_cancelled);
    return _follow(asked, retried: retried);
  }

  /// [asked] sent hop by hop: every hop with the client following none, its
  /// cookies kept, and a redirect followed while [_Asked.follow] lets it, up
  /// to [_maxHops]. The last answer says which host refused the run.
  Future<_Reached> _follow(_Asked asked, {required bool retried}) async {
    var url = asked.url;
    var hops = 0;
    while (true) {
      final response = await _sendHop(asked, url, retried: retried);
      _keepCookies(url, response);
      final location = _first(response.headers, 'location');
      if (asked.follow &&
          hops < _maxHops &&
          location != null &&
          _redirects.contains(response.statusCode)) {
        url = _hopTo(url, location);
        hops++;
        continue;
      }
      _note(url, response);
      return (url: url, response: response, hops: hops);
    }
  }

  /// One hop of [asked], to [url], through the port. The holds its check
  /// waits take of the run clock end when it does, whatever the client says
  /// after.
  Future<ExtensionHttpResponse> _sendHop(
    _Asked asked,
    Uri url, {
    required bool retried,
  }) async {
    final cookies = asked.ownCookie ? asked.cookie : _cookieOf(_jar[url.host]);
    final holds = _Holds();
    try {
      return await _http.send(
        ExtensionHttpRequest(
          method: asked.method,
          url: url,
          headers: {...asked.headers, 'Cookie': ?cookies},
          body: asked.body,
          personWaiting: _personWaiting,
          checkSource: _checkSource,
          retried: retried,
          timeout: _timeout,
          followRedirects: false,
          cutAtCap: true,
          mediaMaxBytes: _mediaMaxBytes,
          onCheckWait: ({required bool waiting}) =>
              _checkWait(holds, waiting: waiting),
          checkCookiesOnly: true,
          impliedContentType: false,
        ),
        scope: _scope,
      );
    } finally {
      holds.ended = true;
      for (final hold in holds.taken) {
        _letGo(hold);
      }
    }
  }

  /// Whether the page [asked] ended at, [reached], was a check that is now
  /// cleared, asked with the run clock held, at the site's root for a request
  /// that is no page load (`checkAddressOf`): a scraper's address can hold a key
  /// from its settings. A run that may start no check, a settings run, asks none
  /// (Ruling 2E-36); past the run's held time, or closed, none is asked either.
  /// The page is then answered as it is.
  Future<bool> _pageCheckCleared(_Asked asked, _Reached reached) async {
    if (!_mayStartChecks) return false;
    final hold = _hold();
    if (hold == null) return false;
    try {
      return await _clearance.clearPageCheck(
        checkAddressOf(reached.url, method: asked.method, header: asked.header),
        reached.response.statusCode,
        headTextOf(reached.response),
        headers: reached.response.headers,
        personWaiting: _personWaiting,
        stillWaiting: () => !_closed,
        checkSource: _checkSource,
      );
    } on Object catch (error) {
      _warn('the page check failed (${error.runtimeType})');
      return false;
    } finally {
      _letGo(hold);
    }
  }

  /// Keeps every cookie [response] sets, `name=value` before the first `;`,
  /// under [url]'s host, as v2's jar kept them: domain, path and expiry are
  /// not read. A cookie the client could not send is not kept.
  void _keepCookies(Uri url, ExtensionHttpResponse response) {
    for (final MapEntry(:key, :value) in response.headers.entries) {
      if (key.toLowerCase() != 'set-cookie') continue;
      for (final line in value) {
        final end = line.indexOf(';');
        final pair = end < 0 ? line : line.substring(0, end);
        final at = pair.indexOf('=');
        if (at <= 0) continue;
        final name = pair.substring(0, at).trim();
        final cookie = pair.substring(at + 1).trim();
        if (!_isToken(name) || !_isValue(cookie)) continue;
        (_jar[url.host] ??= {})[name] = cookie;
      }
    }
  }

  /// Notes the host that answered [url] with [response]: refused by a 403, a
  /// 429 or a 503, or a check left standing; blocked by a block page, as
  /// sky_net's triage reads one (v2's `_triage`, `nuvio_engine.dart:620-649`).
  /// A 200 the headers say nothing of may be a check all the same, Anubis' or
  /// HostAdmin's, read from its head.
  void _note(Uri url, ExtensionHttpResponse response) {
    final status = response.statusCode;
    String? header(String name) => _first(response.headers, name);
    var triage = triageChallengeHeaders(status, header);
    if (triage == ChallengeTriage.unsure) {
      triage = triageChallengeBody(headTextOf(response));
    } else if (triage == ChallengeTriage.none && mayBeCheckPage(response)) {
      triage = triageChallengePage(status, header, headTextOf(response));
    }
    if (triage == ChallengeTriage.block) _blocked.add(url.host);
    if (triage == ChallengeTriage.challenge ||
        status == 403 ||
        status == 429 ||
        status == 503) {
      _refused.add(url.host);
    }
  }

  // -- Cloudflare.solve -------------------------------------------------------

  /// The scraper's `Cloudflare.solve(url)` [payload]: the headers that pass
  /// its site's check, or the error. It never throws.
  Future<Map<String, Object?>> _solve(Map<String, Object?> payload) async {
    final url = Uri.tryParse('${payload['url'] ?? ''}');
    final host = url?.host ?? '';
    // The app's check page loads the address, and the challenge browser's
    // native loaders take any scheme (Ruling 2E-38).
    if (url == null ||
        !isWebAddress(url) ||
        !_mayStartChecks ||
        _blocked.contains(host) ||
        !_refused.any(
          (refused) =>
              refused == host ||
              refused.endsWith('.$host') ||
              host.endsWith('.$refused'),
        )) {
      return _failure(_notCleared);
    }
    final hold = _hold();
    if (hold == null) return _failure(_notCleared);
    try {
      final cleared = await _clearance.solveSite(
        url,
        personWaiting: _personWaiting,
        stillWaiting: () => !_closed,
        checkSource: _checkSource,
      );
      if (cleared == null) return _failure(_notCleared);
      return {
        'Cookie': _cookieOf(cleared.cookies) ?? '',
        'User-Agent': cleared.userAgent ?? kDefaultBrowserUserAgent,
      };
    } on Object catch (error) {
      _warn('nuvio_cf_solve failed (${error.runtimeType})');
      return _failure(_notCleared);
    } finally {
      _letGo(hold);
    }
  }

  // -- The run clock ----------------------------------------------------------

  /// A wait on a check that the client works through for one request,
  /// [holds]'s: its start takes a hold, and its end lets the request's last
  /// hold go. Once the request has ended, it changes nothing.
  void _checkWait(_Holds holds, {required bool waiting}) {
    if (holds.ended) return;
    if (waiting) {
      final hold = _hold();
      if (hold != null) holds.taken.add(hold);
      return;
    }
    final last = holds.taken.reversed.where(_held.contains).firstOrNull;
    if (last != null) _letGo(last);
  }

  /// Takes a hold of the run clock: null once the run's held time is spent,
  /// or the slot closed. The first hold starts the cap's timer for what is
  /// left of the held time.
  _Hold? _hold() {
    if (_closed || _spent) return null;
    final hold = _Hold();
    if (_held.isEmpty) {
      _heldSince = clock.now();
      _cap = Timer(_maxCheckWait - _heldFor, _spend);
    }
    _held.add(hold);
    _tellClock(held: true);
    return hold;
  }

  /// Lets [hold] go, if it is held. The last one adds its span to the held
  /// time.
  void _letGo(_Hold hold) {
    if (!_held.remove(hold)) return;
    _tellClock(held: false);
    if (_held.isNotEmpty) return;
    _cap?.cancel();
    _cap = null;
    final span = clock.now().difference(_heldSince!);
    // A wall clock set back reads as no time held, never as time given back.
    if (span > Duration.zero) _heldFor += span;
    if (_heldFor >= _maxCheckWait) _spent = true;
  }

  /// The held time is spent: every hold is let go, and none is taken again.
  void _spend() {
    _cap = null;
    _spent = true;
    for (final hold in [..._held]) {
      _letGo(hold);
    }
  }

  void _tellClock({required bool held}) {
    try {
      _holdClock(held: held);
    } on Object catch (error) {
      _warn('the run clock could not be told (${error.runtimeType})');
    }
  }

  // -- Answers and logs -------------------------------------------------------

  /// Sends [reply] to the slot's worker, unless the slot is closed. The
  /// pool's callback failing is logged, so [handle] never fails for it.
  void _send(BridgeReply reply) {
    if (_closed) return;
    try {
      _reply(reply);
    } on Object catch (error) {
      _warn('an answer could not be sent (${error.runtimeType})');
    }
  }

  /// Logs [line] under the scraper's label.
  void _warn(String line) => _log?.call('${owner.label}: $line', warning: true);

  static void _nothing() {}

  static const _personWaitingKey = 'personWaiting';
  static const _mayStartChecksKey = 'mayStartChecks';
  static const _checkSourceKey = 'checkSource';
  static const _maxCheckWaitKey = 'maxCheckWaitMs';

  /// The cap on a run's held time when its snapshot gives none: v2's.
  static const _defaultMaxCheckWait = Duration(minutes: 2);

  static const _timeout = Duration(seconds: 30);
  static const _retryAfter = Duration(milliseconds: 300);
  static const _mediaMaxBytes = 1024 * 1024;
  static const _maxHops = 5;
  static const _redirects = {301, 302, 303, 307, 308};

  /// How many of a run's failed fetches are warned of one by one.
  static const _fetchFailuresWarned = 3;

  static const _notCleared = 'Cloudflare check not cleared';
  static const _bridgeFailed = 'the bridge failed';
  static const _cancelled = 'the request was cancelled';

  /// The cap [text] gives, in whole milliseconds, or v2's 2 minutes for one
  /// absent, unreadable or not positive.
  static Duration _maxCheckWaitOf(String? text) {
    final ms = text == null ? null : int.tryParse(text);
    return ms == null || ms <= 0
        ? _defaultMaxCheckWait
        : Duration(milliseconds: ms);
  }

  /// v2's failure: the polyfill resolves the scraper's fetch with
  /// `{ok: false, status: 0}` and [label] as its status text, and rejects
  /// its `Cloudflare.solve`.
  static Map<String, Object?> _failure(String label) => {'__nuvioError': label};

  /// What a failed fetch tells the scraper: the port's label, which holds no
  /// address, or the slot's own.
  static String _labelOf(Object error) => switch (error) {
    _Refusal(:final label) => label,
    ExtensionHttpException() => redactAndCut('$error', max: 300),
    // Its wait for a place ended with the run.
    ExtensionCancelled() => _cancelled,
    _ => 'the request failed (${error.runtimeType})',
  };

  /// v2's answer to a page (`nuvio_engine.dart:751-765`), its keys in v2's
  /// order. The body crosses as bytes beside it, and the worker puts its text
  /// in the body's place.
  static Map<String, Object?> _answerOf(_Reached reached) {
    final response = reached.response;
    final status = response.statusCode;
    return {
      'ok': status >= 200 && status < 300,
      'status': status,
      'statusText': _reasonPhrases[status] ?? '',
      'url': '${reached.url}',
      'redirected': reached.hops > 0,
      'headers': {
        for (final MapEntry(:key, :value) in response.headers.entries)
          if (value.isNotEmpty) key.toLowerCase(): value.first,
      },
      'body': '',
    };
  }

  /// The address a redirect from [url] to [location] leads to. One that is
  /// no web address fails the fetch, as v2's client failed it.
  static Uri _hopTo(Uri url, String location) {
    final Uri next;
    try {
      next = url.resolve(location);
    } on FormatException {
      throw const _Refusal(_noRedirect);
    }
    if (!isWebAddress(next)) throw const _Refusal(_noRedirect);
    return next;
  }

  /// The first value of header [name] in [headers], whatever its case, or
  /// null.
  static String? _first(Map<String, List<String>> headers, String name) {
    for (final MapEntry(:key, :value) in headers.entries) {
      if (key.toLowerCase() == name && value.isNotEmpty) return value.first;
    }
    return null;
  }

  /// [cookies] as one `Cookie` header, or null for none.
  static String? _cookieOf(Map<String, String>? cookies) {
    if (cookies == null || cookies.isEmpty) return null;
    return [for (final MapEntry(:key, :value) in cookies.entries) '$key=$value']
        .join('; ');
  }

  /// Whether dart:io sends [name] as a header's name: a token, every unit a
  /// visible ASCII character but a separator.
  static bool _isToken(String name) {
    if (name.isEmpty) return false;
    for (final unit in name.codeUnits) {
      if (unit <= 32 || unit >= 128 || _separators.contains(unit)) {
        return false;
      }
    }
    return true;
  }

  /// Whether dart:io sends [value] as a header's value: printable ASCII or
  /// tabs only.
  static bool _isValue(String value) {
    for (final unit in value.codeUnits) {
      if ((unit < 32 && unit != 9) || unit >= 128) return false;
    }
    return true;
  }

  /// The characters a header's name may not hold (dart:io's separators).
  static final _separators = '()<>@,;:\\"/[]?={}'.codeUnits.toSet();

  static const _noRedirect = 'a redirect led to no web address';

  /// Each status's own text, as servers send it: what v2's `reasonPhrase`
  /// read. The port carries no server's text, so a status of its own reads
  /// as none, and the polyfill shows the number.
  static const _reasonPhrases = {
    100: 'Continue',
    101: 'Switching Protocols',
    102: 'Processing',
    103: 'Early Hints',
    200: 'OK',
    201: 'Created',
    202: 'Accepted',
    203: 'Non-Authoritative Information',
    204: 'No Content',
    205: 'Reset Content',
    206: 'Partial Content',
    207: 'Multi-Status',
    208: 'Already Reported',
    226: 'IM Used',
    300: 'Multiple Choices',
    301: 'Moved Permanently',
    302: 'Found',
    303: 'See Other',
    304: 'Not Modified',
    305: 'Use Proxy',
    307: 'Temporary Redirect',
    308: 'Permanent Redirect',
    400: 'Bad Request',
    401: 'Unauthorized',
    402: 'Payment Required',
    403: 'Forbidden',
    404: 'Not Found',
    405: 'Method Not Allowed',
    406: 'Not Acceptable',
    407: 'Proxy Authentication Required',
    408: 'Request Timeout',
    409: 'Conflict',
    410: 'Gone',
    411: 'Length Required',
    412: 'Precondition Failed',
    413: 'Payload Too Large',
    414: 'URI Too Long',
    415: 'Unsupported Media Type',
    416: 'Range Not Satisfiable',
    417: 'Expectation Failed',
    418: "I'm a teapot",
    421: 'Misdirected Request',
    422: 'Unprocessable Entity',
    423: 'Locked',
    424: 'Failed Dependency',
    425: 'Too Early',
    426: 'Upgrade Required',
    428: 'Precondition Required',
    429: 'Too Many Requests',
    431: 'Request Header Fields Too Large',
    451: 'Unavailable For Legal Reasons',
    500: 'Internal Server Error',
    501: 'Not Implemented',
    502: 'Bad Gateway',
    503: 'Service Unavailable',
    504: 'Gateway Timeout',
    505: 'HTTP Version Not Supported',
    506: 'Variant Also Negotiates',
    507: 'Insufficient Storage',
    508: 'Loop Detected',
    510: 'Not Extended',
    511: 'Network Authentication Required',
  };
}

/// The scraper's request, read as v2's engine read it
/// (`nuvio_engine.dart:677-725`), ready to send to any hop.
final class _Asked {
  _Asked._({
    required this.method,
    required this.url,
    required this.headers,
    required this.ownCookie,
    required this.cookie,
    required this.body,
    required this.follow,
  });

  /// [payload] read: the method upper-cased (GET when none), the address,
  /// which must be a web address, the headers to send, the scraper's own
  /// `Cookie`, the body, and whether to follow redirects. Throws a
  /// [_Refusal] for an address that is none.
  factory _Asked.of(Map<String, Object?> payload) {
    final url = Uri.tryParse('${payload['url'] ?? ''}');
    if (url == null || !isWebAddress(url)) {
      throw const _Refusal(_noAddress);
    }
    final method = switch (payload['method']) {
      null || '' => 'GET',
      final Object method => '$method'.toUpperCase(),
    };
    final headers = <String, String>{};
    var ownCookie = false;
    String? cookie;
    var agent = false;
    var accept = false;
    if (payload['headers'] case final Map<Object?, Object?> given) {
      for (final MapEntry(:key, :value) in given.entries) {
        if (key is! String || value == null) continue;
        final text = '$value';
        final name = key.toLowerCase();
        // The client asks for gzip and unpacks it itself. A browser's own
        // `Accept-Encoding`, `br` among them, would get Brotli back from
        // Cloudflare, which it cannot unpack (v2's).
        if (name == 'accept-encoding') continue;
        // The client writes the true length when it sends a body, and dart:io
        // 0 when it sends none, so the scraper's is never needed; one that is
        // not digits, dart:io refuses, failing the request (Ruling 2E-39).
        if (name == 'content-length') continue;
        // The scraper's own, the first named so, replaces the jar's cookies
        // for this request (v2's).
        if (name == 'cookie') {
          if (!ownCookie && NuvioBridgeSlot._isValue(text)) cookie = text;
          ownCookie = true;
          continue;
        }
        // dart:io refuses such a header, and v2's client went on without it.
        if (!NuvioBridgeSlot._isToken(key) || !NuvioBridgeSlot._isValue(text)) {
          continue;
        }
        if (name == 'user-agent') agent = true;
        if (name == 'accept') accept = true;
        headers[key] = text;
      }
    }
    // The agent playback will use: a CDN can tie a signed address to the
    // agent that resolved it (http_defaults.dart). v2's default was the same.
    if (!agent) headers['User-Agent'] = kDefaultBrowserUserAgent;
    if (!accept) headers['accept'] = '*/*';
    final body = switch (payload['body']) {
      null => null,
      final Object body => '$body',
    };
    return _Asked._(
      method: method,
      url: url,
      headers: headers,
      ownCookie: ownCookie,
      cookie: cookie,
      body: body == null || body.isEmpty || method == 'GET' ? null : body,
      follow: payload['follow'] != false,
    );
  }

  final String method;
  final Uri url;

  /// Every header to send but the `Cookie`.
  final Map<String, String> headers;

  /// Whether the scraper set its own `Cookie`, which replaces the jar's.
  final bool ownCookie;

  /// The scraper's own `Cookie`, as it gave it: null when it set none, or one
  /// the client could not send.
  final String? cookie;
  final String? body;
  final bool follow;

  /// The header [name], given in lower case, that the scraper set, or null.
  String? header(String name) {
    for (final MapEntry(:key, :value) in headers.entries) {
      if (key.toLowerCase() == name) return value;
    }
    return null;
  }

  static const _noAddress = 'the address is missing, or is no web address';
}

/// Where a fetch's hops ended: the last address, its answer, and how many
/// redirects led there.
typedef _Reached = ({Uri url, ExtensionHttpResponse response, int hops});

/// A fetch the slot refuses itself, with the label the scraper is told.
final class _Refusal implements Exception {
  const _Refusal(this.label);

  final String label;

  @override
  String toString() => label;
}

/// One hold of the run clock.
final class _Hold {}

/// The holds one request's check waits took, and whether the request has
/// ended.
final class _Holds {
  final taken = <_Hold>[];
  bool ended = false;
}
