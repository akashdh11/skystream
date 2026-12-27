import 'dart:async';
import 'dart:convert';
import 'dart:io' show InternetAddress, IOException;
import 'dart:typed_data';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:dio/dio.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_net/sky_net.dart'
    as sky_net
    show checkAddressOf, isCheckCookie, reachedAddressOf;

import '../../logger/app_logger.dart';
import 'challenge_triage.dart';
import 'clearance_solver.dart';
import 'clearance_store.dart';
import 'site_checks.dart';
import 'site_moves.dart';
import 'site_keys.dart';

/// Request `extra` keys the interceptor reads.
abstract final class ClearanceExtra {
  /// False: leave the request alone (it is a solve's own, or a probe).
  static const enabled = 'clearance.enabled';

  /// True: a person waits on this request (a title opening, playback), so a
  /// check that wants a person opens the check sheet, unless the request's
  /// `CancelToken` is cancelled by then.
  static const personWaiting = 'clearance.personWaiting';

  /// Set on the request sent again after a solve. It goes where the clearance
  /// holds, over https if some of it is for https alone.
  static const retried = 'clearance.retried';

  /// Set on the request sent again to where a redirect had taken it without
  /// that site's clearance, or over https because plain http kept some of the
  /// clearance back.
  static const sentOn = 'clearance.sentOn';

  /// Set on the request sent again after a solve at its own address
  /// ([ClearanceSolver.solveAt]).
  static const solvedThere = 'clearance.solvedThere';

  /// Whether [extra] is of a request that was sent again after a check.
  static bool sentAgain(Map<String, dynamic> extra) =>
      extra[retried] == true ||
      extra[sentOn] == true ||
      extra[solvedThere] == true;

  /// Which extension's request this is (`SkyStreamProvider.checkSource`), for
  /// the bot check it may meet.
  static const source = 'clearance.source';

  /// Set on a request sent to where its site moved: the address it had.
  static const movedFrom = 'clearance.movedFrom';

  /// Set beside [movedFrom]: the headers it had there. They go with it again
  /// when the new domain doesn't answer.
  static const movedHeaders = 'clearance.movedHeaders';

  /// A `void Function({required bool waiting})`, told `waiting: true` before
  /// the request waits on the solver or on a page of its site, and
  /// `waiting: false` once that wait is over: a Nuvio run's clock stops
  /// meanwhile (plan 2E, Ruling 2E-3). One that throws changes nothing.
  static const onWait = 'clearance.onWait';

  /// True: the request takes only a check's own cookies from its site's
  /// clearance (sky_net's `isCheckCookie`), never a person's sign-in beside
  /// them. A Nuvio scraper's request asks so, as v2's Nuvio runs took them
  /// (plan 2E, Ruling 2E-40).
  static const checkCookiesOnly = 'clearance.checkCookiesOnly';

  /// Set, true, on a [checkCookiesOnly] request that went without a cookie
  /// every other request to its address gets, a person's sign-in there: a
  /// refusal, or a page, can be for the want of it.
  static const cookiesLeftOut = 'clearance.cookiesLeftOut';

  /// True: the request keeps the user agent it names, at a cleared site too,
  /// as [keepUserAgentHeader] asks. That header names the app, and it goes out
  /// to the site while a client has no interceptor to strip it: until the
  /// clearances are loaded. So the app's own requests ask by this.
  static const keepUserAgent = 'clearance.keepUserAgent';

  /// True: the request only tests a link (4A-R11), and nobody waits on it. It
  /// goes with its site's clearance, as any other, and a check it meets is its
  /// answer as it came, unread: no page is opened, and nothing is solved or
  /// filed. It goes to the link's own address, also where the site there is known
  /// to have moved: the player does, and what the link sends to prove who asks is
  /// for that address alone.
  static const linkTest = 'clearance.linkTest';

  /// Set, true, on a response, not on a request: one of the site's own pages got
  /// it. A refusal among them is the site's answer, and no check.
  static const fromPage = 'clearance.fromPage';

  /// Set, true, on a request that a page was asked to send, and gave no answer
  /// to: the site may have it all the same.
  static const triedInPage = 'clearance.triedInPage';
}

/// Sends a request with the plugin's own user agent even to a cleared site.
/// Stripped before sending.
const keepUserAgentHeader = 'X-SkyStream-Keep-User-Agent';

/// Applies sites' clearances to the shared client's requests: plain HTTP
/// first, with the site's cookies and the agent they hold under; a check is
/// solved in a hidden page and the request sent again; a site that still
/// refuses goes browser-only, and its requests go through a page.
class ClearanceInterceptor extends Interceptor {
  ClearanceInterceptor({
    required this.dio,
    required this.store,
    required this.solver,
    required this.siteKeys,
    required this.checks,
  });

  final Dio dio;
  final ClearanceStore store;
  final ClearanceSolver solver;
  final SiteKeys siteKeys;

  /// Where each check met is filed, with the extension that met it.
  final SiteChecks checks;

  /// Bodies read to tell a challenge from a block; bigger ones are neither.
  static const _peekLimit = 512 * 1024;

  /// How much of a 200 HTML answer is read for Anubis' or HostAdmin's check:
  /// their marks are in the page's head.
  static const _pageHead = 16 * 1024;

  /// Whether [host] is this device: `localhost` or a loopback address.
  static bool _isLoopback(String host) =>
      host == 'localhost' ||
      (InternetAddress.tryParse(host)?.isLoopback ?? false);

  /// Whether an answer of [type] may be a check page: one with no type, or HTML.
  static bool _mayBeCheckPage(String? type) =>
      type == null || type.toLowerCase().contains('html');

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final keepAgent =
        _removeHeader(options.headers, keepUserAgentHeader) != null ||
        options.extra[ClearanceExtra.keepUserAgent] == true;
    if (options.extra[ClearanceExtra.enabled] == false ||
        _isLoopback(options.uri.host)) {
      return handler.next(options);
    }
    if (options.extra[ClearanceExtra.linkTest] != true) _followMove(options);
    final site = siteKeys.siteOf(options.uri.host);
    final entry = store[site];
    if (entry != null && ClearanceExtra.sentAgain(options.extra)) {
      final there = entry.whereItHolds(options.uri);
      if (there != options.uri) {
        options.path = '$there';
        options.queryParameters = <String, dynamic>{};
      }
    }
    _keepOffHttp(options);
    if (entry != null) {
      if (entry.hasClearance) _apply(options, entry, keepAgent: keepAgent);
      if (entry.browserOnly &&
          options.extra[ClearanceExtra.linkTest] != true &&
          store.isFresh(site) &&
          !solver.isIneffective(site)) {
        final fromPage = await _waitingOn(
          options,
          () => _sendFromPage(options),
        );
        if (fromPage != null) return handler.resolve(fromPage, true);
        options.extra[ClearanceExtra.triedInPage] = true;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final settled = await _settle(response);
    if (settled == null) return handler.next(response);
    handler.resolve(settled);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final from = err.requestOptions.extra[ClearanceExtra.movedFrom] as String?;
    if (from != null && _unreachable(err)) {
      // The site's new domain stopped answering: its own address says where
      // it is now. Once: the request sent there isn't rewritten again.
      store.forgetMove(Uri.parse(from).host);
      // With what it had there. What it has now is the new domain's: a
      // clearance that the old one must not see.
      final again = err.requestOptions.copyWith(
        path: from,
        queryParameters: <String, dynamic>{},
        headers:
            err.requestOptions.extra[ClearanceExtra.movedHeaders]
                as Map<String, dynamic>?,
      );
      again.extra
        ..remove(ClearanceExtra.movedFrom)
        ..remove(ClearanceExtra.movedHeaders);
      try {
        return handler.resolve(await dio.fetch<dynamic>(again));
      } on DioException catch (e) {
        return handler.next(e);
      }
    }
    final response = err.response;
    if (err.type != DioExceptionType.badResponse || response == null) {
      return handler.next(err);
    }
    final settled = await _settle(response);
    if (settled == null) return handler.next(err);
    handler.resolve(settled);
  }

  /// What to answer instead of [response]: null to let it through as it is.
  Future<Response<dynamic>?> _settle(Response<dynamic> response) async {
    final options = response.requestOptions;
    if (options.extra[ClearanceExtra.enabled] == false ||
        options.extra[ClearanceExtra.linkTest] == true) {
      return null;
    }
    // This device's own servers, as the local proxy, pass a source's answers
    // on: they are no site to check (P2 Part 1, R16).
    if (_isLoopback(options.uri.host)) return null;
    // The site is the one the request ended on, after any redirect.
    final requested = options.uri;
    final uri = sky_net.reachedAddressOf(response);
    // Sent on to TMDB's API, as an extension's server can send a request: the
    // address holds the key, which a check met here would hand to the solver.
    // TMDB's JSON API needs no clearance, so its answer is neither judged nor
    // filed (plan 3A's final fix wave; Ruling 3A-57).
    if (TmdbConfig.isApiHost(uri.host)) return null;
    final site = siteKeys.siteOf(uri.host);
    final moved = movedOrigin(
      requested: requested,
      reached: uri,
      codes: response.redirects.map((r) => r.statusCode),
      keys: siteKeys,
    );
    final from = options.extra[ClearanceExtra.movedFrom] as String?;
    // The address the extension asked for: a request sent where its site
    // moved, and moved on from there, moved for good from that address.
    final original = from == null ? requested : Uri.parse(from);
    final movedFrom = moved != null || from != null
        ? siteKeys.siteOf(original.host)
        : null;
    // Back where the extension asked: the move is no more.
    if (moved != null && siteKeys.siteOf(moved.host) == movedFrom) {
      store.forgetMove(original.host);
    }
    final status = response.statusCode ?? 0;

    var triage = triageHeaders(status, response.headers.value);
    var replacement = response;
    if (triage == Triage.unsure) {
      final peeked = await _peek(response);
      replacement = peeked.response;
      final body = peeked.body;
      triage = body == null ? Triage.none : triageBody(body);
      // A site that lets only the browser through may refuse with none of a
      // check's marks ("Access Denied"), as the engine knows too.
      if (triage == Triage.none &&
          body != null &&
          response.extra[ClearanceExtra.fromPage] != true &&
          isPlainRefusal(status, response.headers.value) &&
          _mayMeanCheck(options, site)) {
        triage = Triage.challenge;
      }
    } else if (triage == Triage.none &&
        status == 200 &&
        _mayBeCheckPage(response.headers['content-type']?.join(','))) {
      // Anubis and HostAdmin answer 200 with their check: seen only in a body
      // already read, an HTML one, in its head (as the engine reads it). A
      // streamed one is the caller's to read.
      final data = response.data;
      final body = data is String
          ? (data.length > _pageHead ? data.substring(0, _pageHead) : data)
          : data is List<int>
          ? utf8.decode(
              data.length > _pageHead ? data.sublist(0, _pageHead) : data,
              allowMalformed: true,
            )
          : null;
      if (body != null) {
        triage = triagePage(
          status,
          (name) => response.headers[name]?.join('\n'),
          body,
        );
      }
    }
    // Over plain http it went without some of the clearance's cookies, and
    // what it met says nothing of the clearance.
    final keptBack = store[site]?.keepsBackFrom(uri) ?? false;
    if (triage != Triage.challenge) {
      if (status < 400 && !keptBack) store.recordAccepted(site);
      return identical(replacement, response) ? null : replacement;
    }

    // Read now: whatever happens next, the challenge may be the answer, and
    // a streamed body can be read only once.
    if (identical(replacement, response)) {
      replacement = (await _peek(response)).response;
    }
    // A move is followed only for a site behind a check, where it matters: its
    // clearance is on the new domain. Other hosts send addresses elsewhere for
    // good for their own reasons (GitHub's raw host to github.com).
    if (moved != null && siteKeys.siteOf(moved.host) != movedFrom) {
      store.recordMove(original.host, moved);
    }
    final retried = options.extra[ClearanceExtra.retried] == true;
    final sentAgain = ClearanceExtra.sentAgain(options.extra);
    // There is no https for it: the check is its answer.
    if (keptBack && (sentAgain || store[site]!.whereItHolds(uri) == uri)) {
      return replacement;
    }
    // Sent on to another site, whose clearance it didn't carry, or from http
    // to https, which has cookies of its own: it goes there with them, before
    // anything counts as a check. So does one that plain http kept cookies
    // back from: over https, where they count.
    final arrivedWithout =
        siteKeys.siteOf(requested.host) != site ||
        (uri.isScheme('https') && !requested.isScheme('https'));
    if (!sentAgain && (keptBack || (arrivedWithout && store.isFresh(site)))) {
      try {
        return await dio.fetch<dynamic>(
          _sentOn(options, uri, mark: ClearanceExtra.sentOn),
        );
      } on DioException catch (e) {
        return e.response ?? replacement;
      }
    }
    // Its clearance holds, and this host has no page to go through: solving
    // again changes neither, and there is no check to wait for.
    if (store.isFresh(site) &&
        !solver.isIneffective(site) &&
        solver.hasNoPage(uri)) {
      return replacement;
    }
    checks.met(
      site,
      source: options.extra[ClearanceExtra.source] as String?,
      movedFrom: movedFrom,
    );
    if (solver.isIneffective(site)) {
      // Solving again wouldn't help yet, which the solver's row says.
      await _waitingOn(options, () => solver.solve(_checkUrl(options, uri)));
      return replacement;
    }
    if (retried || solver.isJustSolved(site)) {
      // What cleared the root may not have met the check: it can stand before
      // this address alone.
      if (_mayBeOpened(options)) {
        final there = await _waitingOn(
          options,
          () => solver.solveAt(
            uri,
            root: _checkUrl(options, uri),
            personWaiting: options.extra[ClearanceExtra.personWaiting] == true,
            stillWaiting: () => !(options.cancelToken?.isCancelled ?? false),
          ),
        );
        if (there != null) {
          return there.result == SolveResult.cleared
              ? await _sentAgain(
                  options,
                  uri,
                  replacement,
                  mark: ClearanceExtra.solvedThere,
                )
              : replacement;
        }
      }
      // A fresh clearance refused: the site lets only the browser through.
      talker.debug('[Clearance] $site refuses requests outside the browser');
      store.markBrowserOnly(site);
      solver.heardFrom(site);
      final there = _sentOn(options, uri, mark: ClearanceExtra.sentOn);
      return await _waitingOn(options, () => _sendFromPage(there)) ??
          replacement;
    }

    final at = _checkUrl(options, uri);
    store.recordCheck(site, at.toString());
    final outcome = await _waitingOn(
      options,
      () => solver.solve(
        at,
        personWaiting: options.extra[ClearanceExtra.personWaiting] == true,
        stillWaiting: () => !(options.cancelToken?.isCancelled ?? false),
      ),
    );
    if (outcome.result != SolveResult.cleared) return replacement;

    return _sentAgain(options, uri, replacement, mark: ClearanceExtra.retried);
  }

  /// What [options] gets once its check is cleared, or [otherwise]. Sent where
  /// the request ended: a moved site's new domain holds the clearance, and a
  /// cookie set for it wouldn't follow a redirect there.
  Future<Response<dynamic>> _sentAgain(
    RequestOptions options,
    Uri uri,
    Response<dynamic> otherwise, {
    required String mark,
  }) async {
    try {
      return await dio.fetch<dynamic>(_sentOn(options, uri, mark: mark));
    } on DioException catch (e) {
      return e.response ?? otherwise;
    }
  }

  /// Whether a page may be opened at the address of [options] itself, a request
  /// that is no page load, and that wasn't solved there yet: one of an
  /// extension's, not of a Stremio add-on, whose address holds the person's
  /// settings and keys, nor of the app's own.
  static bool _mayBeOpened(RequestOptions options) {
    final source = options.extra[ClearanceExtra.source];
    return options.extra[ClearanceExtra.solvedThere] != true &&
        source is String &&
        !source.startsWith('stremio:');
  }

  /// Whether [site]'s refusal of [options], which names no check, is one all the
  /// same: the site lets only the browser through, and its clearance has run out,
  /// or its page is to have its second try. With a clearance that holds the page
  /// was asked first, and the refusal is this request's own; so is that of one
  /// which no page can send, or may send twice.
  bool _mayMeanCheck(RequestOptions options, String site) =>
      (store[site]?.browserOnly ?? false) &&
      (!store.isFresh(site) || solver.awaitsAnswer(site)) &&
      _textOf(options) != '' &&
      (options.extra[ClearanceExtra.triedInPage] != true ||
          const {'GET', 'HEAD'}.contains(options.method.toUpperCase()));

  /// Waits on [wait], the solver or a page working for [options], with the
  /// request's [ClearanceExtra.onWait] told before and after.
  Future<T> _waitingOn<T>(
    RequestOptions options,
    Future<T> Function() wait,
  ) async {
    _tellWaiting(options, waiting: true);
    try {
      return await wait();
    } finally {
      _tellWaiting(options, waiting: false);
    }
  }

  /// Calls [options]' [ClearanceExtra.onWait], if it has one.
  static void _tellWaiting(RequestOptions options, {required bool waiting}) {
    final onWait = options.extra[ClearanceExtra.onWait];
    if (onWait is! void Function({required bool waiting})) return;
    try {
      onWait(waiting: waiting);
    } on Object {
      // The sender's own failure: the wait and the request go on as they
      // would without it.
    }
  }

  /// [options] sent again to [uri], where it ended. Sent on to another site,
  /// it leaves its own cookies behind, as a browser would: the clearance is
  /// all it carries there. What signs in to the first site stays there too,
  /// and off plain http when that was https. [mark], one of [ClearanceExtra],
  /// says why it goes again.
  RequestOptions _sentOn(
    RequestOptions options,
    Uri uri, {
    required String mark,
  }) {
    final again = options.copyWith(
      path: uri.toString(),
      queryParameters: <String, dynamic>{},
      headers: {...options.headers},
      extra: {...options.extra, mark: true},
    );
    final site = siteKeys.siteOf(uri.host);
    final elsewhere = siteKeys.siteOf(options.uri.host) != site;
    if (elsewhere) _removeHeader(again.headers, 'cookie');
    // Where [onRequest] sends it: back over https, if the site's clearance is
    // for that alone.
    final there = store[site]?.whereItHolds(uri) ?? uri;
    if (elsewhere ||
        (options.uri.isScheme('https') && !there.isScheme('https'))) {
      _removeHeader(again.headers, 'authorization');
    }
    return again;
  }

  /// Sends [options] to where its host moved, path and query kept, noting the
  /// address and the headers it had. Its cookies, its `Authorization` and a name
  /// and password in its address, which dart:io makes one of, were the old
  /// site's, and stay behind.
  void _followMove(RequestOptions options) {
    if (options.extra[ClearanceExtra.movedFrom] != null) return;
    final uri = options.uri;
    final to = store.movedTo(uri.host);
    if (to == null) return;
    options.extra[ClearanceExtra.movedHeaders] = {...options.headers};
    _removeHeader(options.headers, 'cookie');
    _removeHeader(options.headers, 'authorization');
    options.extra[ClearanceExtra.movedFrom] = uri.toString();
    options.path = Uri(
      scheme: to.scheme,
      host: to.host,
      port: to.hasPort ? to.port : null,
      path: uri.path,
      query: uri.hasQuery ? uri.query : null,
    ).toString();
    options.queryParameters = <String, dynamic>{};
  }

  /// Whether the host didn't answer at all: no connection, or no TLS
  /// handshake (a parked domain's certificate is another's).
  static bool _unreachable(DioException err) =>
      err.type == DioExceptionType.connectionError ||
      err.type == DioExceptionType.connectionTimeout ||
      err.type == DioExceptionType.badCertificate ||
      err.error is IOException;

  /// The page to clear the check on (`checkAddressOf`), which is also filed for
  /// Verify, without its query.
  Uri _checkUrl(RequestOptions options, Uri uri) => sky_net.checkAddressOf(
    uri,
    method: options.method,
    header: (name) => _header(options.headers, name),
  );

  /// Takes the cookies that a site check gave for https alone out of a request
  /// over plain http. An extension that was handed one sends it as its own, to
  /// whichever host it likes, so other sites' secrets count too.
  void _keepOffHttp(RequestOptions options) {
    if (options.uri.isScheme('https')) return;
    final own = _pairs(_header(options.headers, 'cookie'));
    final kept = store.httpsOnlyAmong(
      own.toSet(),
      to: siteKeys.siteOf(options.uri.host),
    );
    if (kept.isEmpty) return;
    _removeHeader(options.headers, 'cookie');
    final rest = [
      for (final (name, value) in own)
        if (!kept.contains((name, value))) '$name=$value',
    ];
    if (rest.isNotEmpty) options.headers['Cookie'] = rest.join('; ');
  }

  /// The cookies of a `Cookie` header.
  static List<(String, String)> _pairs(String? header) => [
    for (final pair in header?.split(';') ?? const <String>[])
      if (pair.indexOf('=') case final at when at > 0)
        (pair.substring(0, at).trim(), pair.substring(at + 1).trim()),
  ];

  void _apply(
    RequestOptions options,
    SiteClearance entry, {
    required bool keepAgent,
  }) {
    final uri = options.uri;
    final checkOnly = options.extra[ClearanceExtra.checkCookiesOnly] == true;
    final cookies = <String, String>{};
    for (final (name, value) in _pairs(_header(options.headers, 'cookie'))) {
      cookies[name] = value;
    }
    for (final cookie in entry.cookies) {
      if (!cookie.matches(uri)) continue;
      if (checkOnly && !sky_net.isCheckCookie(cookie.name)) {
        options.extra[ClearanceExtra.cookiesLeftOut] = true;
      } else {
        cookies[cookie.name] = cookie.value;
      }
    }
    _removeHeader(options.headers, 'cookie');
    if (cookies.isNotEmpty) {
      options.headers['Cookie'] = [
        for (final e in cookies.entries) '${e.key}=${e.value}',
      ].join('; ');
    }
    if (!keepAgent) {
      _removeHeader(options.headers, 'user-agent');
      options.headers['User-Agent'] = entry.agent;
    }
  }

  /// Sends [options] from inside a page on its origin, or null when it can't
  /// be (a body that isn't text), the site refused the page too, or its
  /// clearance has lapsed.
  Future<Response<dynamic>?> _sendFromPage(RequestOptions options) async {
    final target = options.uri;
    final body = _textOf(options);
    if (body == '') return null;
    final reply = await solver.sendFromPage(
      target,
      InPageRequest(
        target.toString(),
        method: options.method,
        headers: {
          for (final e in options.headers.entries) e.key: e.value.toString(),
        },
        body: body,
      ),
    );
    return reply == null ? null : _response(options, reply);
  }

  /// The body of [options] as a page can send it: null for none, and empty for
  /// one that it can't.
  static String? _textOf(RequestOptions options) => switch (options.data) {
    null => null,
    final String text => text,
    final Map<String, dynamic> map
        when (options.contentType ?? '').contains('json') =>
      jsonEncode(map),
    final Map<String, dynamic> map => Transformer.urlEncodeMap(map),
    // A text body sent as its bytes, as a Nuvio request that implies no
    // type sends it (plan 2E, Ruling 2E-44): its text, when it is UTF-8.
    final List<int> bytes => _utf8Text(bytes) ?? '',
    _ => '',
  };

  /// [bytes] as text, or null when they are no UTF-8.
  static String? _utf8Text(List<int> bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      return null;
    }
  }

  Response<dynamic> _response(RequestOptions options, InPageResponse reply) {
    final headers = Headers.fromMap({
      for (final e in reply.headers.entries) e.key: [e.value],
    });
    final type = reply.headers['content-type'] ?? '';
    final Object? data = switch (options.responseType) {
      ResponseType.stream => ResponseBody.fromString(
        reply.body,
        reply.status,
        headers: headers.map,
      ),
      ResponseType.bytes => utf8.encode(reply.body),
      ResponseType.json when type.contains('json') => _json(reply.body),
      _ => reply.body,
    };
    return Response<dynamic>(
      requestOptions: options,
      statusCode: reply.status,
      data: data,
      headers: headers,
      redirects: const [],
      extra: {ClearanceExtra.fromPage: true},
    );
  }

  static Object? _json(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }

  /// Reads a small body to triage it, and puts it back for the caller.
  Future<({Response<dynamic> response, String? body})> _peek(
    Response<dynamic> response,
  ) async {
    final data = response.data;
    if (data is String) return (response: response, body: data);
    if (data is List<int>) {
      return (
        response: response,
        body: utf8.decode(data, allowMalformed: true),
      );
    }
    if (data is! ResponseBody) return (response: response, body: null);
    final declared = int.tryParse(
      response.headers.value(Headers.contentLengthHeader) ?? '',
    );
    if (declared != null && declared > _peekLimit) {
      return (response: response, body: null);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in data.stream) {
      bytes.add(chunk);
      if (bytes.length > _peekLimit) break;
    }
    final read = bytes.takeBytes();
    final copy = Response<dynamic>(
      requestOptions: response.requestOptions,
      statusCode: response.statusCode,
      statusMessage: response.statusMessage,
      headers: response.headers,
      isRedirect: response.isRedirect,
      redirects: response.redirects,
      extra: response.extra,
      data: ResponseBody.fromBytes(
        read,
        response.statusCode ?? 0,
        headers: response.headers.map,
        statusMessage: response.statusMessage,
        isRedirect: response.isRedirect,
      ),
    );
    return (response: copy, body: utf8.decode(read, allowMalformed: true));
  }

  static String? _header(Map<String, dynamic> headers, String name) {
    for (final e in headers.entries) {
      if (e.key.toLowerCase() == name) return e.value?.toString();
    }
    return null;
  }

  static Object? _removeHeader(Map<String, dynamic> headers, String name) {
    final lower = name.toLowerCase();
    final key = headers.keys.where((k) => k.toLowerCase() == lower).firstOrNull;
    return key == null ? null : headers.remove(key);
  }
}
