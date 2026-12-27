import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io'
    show
        HandshakeException,
        HttpException,
        InternetAddress,
        RedirectException,
        SocketException,
        TlsException;
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CappedBody,
        ExtensionHttp,
        ExtensionHttpException,
        ExtensionHttpReason,
        ExtensionHttpRequest,
        ExtensionHttpResponse,
        readCappedBody;
import 'package:sky_net/sky_net.dart'
    show DohBlockedException, SkyNetExtra, isWebAddress, reachedAddressOf;

/// Plugin HTTP over the app's client (plan 2D-13, Ruling 2D-11): what the JS
/// bridge sends for a plugin's `http_get`, `http_post` and `http_parallel`,
/// with v2's behaviour (`js_engine.dart:594-691`, facts §3.5).
///
/// - **The client** is `skyDioProvider`'s, read at each request: a client
///   built again, once a provider it rests on changes, is the one used from
///   then on.
/// - **v2's options:** 15 s to send and 15 s to receive, every status an
///   answer, redirects followed. The request goes once: v2's client never
///   retried, and a plugin that wants another try makes one.
/// - **The body** is read as a stream under the request's cap, 8 MB unless it
///   says otherwise ([readCappedBody], Ruling 2D-25), as v2's
///   `fetchCappedPlainBody` read it: a declared length over it is refused
///   before a byte is read, and a body that passes it is cut off there. It is
///   handed back as bytes that cross to the JS worker untouched, with its
///   first 16 KiB kept aside for the page check (Ruling 2D-28).
/// - **The clearance context** goes in the request's `extra`, under the keys
///   v2's `ClearanceExtra` named, which the clearance interceptor reads: a
///   person waiting, the plugin that asks, and the mark of the request sent
///   again after a page check (Rulings 2D-24 and 2D-27).
/// - **A request to either of TMDB's API hosts,** `api.themoviedb.org` and
///   `api.tmdb.org`, by its address's host with any trailing dots dropped,
///   skips the clearance: its `extra` sets the clearance's switch to false
///   (Ruling 3A-27; the final fix wave, item 22). Nuvio's `/find` and a
///   scraper's own TMDB request hold the key in their addresses, and a check
///   met on one would hand the whole address to the solver. TMDB's JSON API
///   needs no clearance cookie, so a check page it answers is the plugin's
///   answer, as any other status is. Every other host goes as before, a
///   lookalike such as `api.themoviedb.org.evil.test` among them.
/// - **A person waiting** also marks the request `noCoalesce`: it is never
///   folded into another call for the same address, so what they wait on is
///   its own.
/// - **The request's own timeout**, when it has one, replaces the 15 s.
/// - **The call's scope** cancels the request, before it goes, while its
///   answer is awaited, or while its body comes in.
/// - **Plan 2E's options** (Ruling 2E-4), which a Nuvio scraper's `fetch`
///   sets and SkyStream's plugins never do:
///   - a request that follows no redirect is answered with the 3xx itself;
///   - a body cut at its cap is answered with its first bytes, marked
///     truncated, and the request is ended there, as a refused one is;
///   - a media cap applies to an answer of a media type (v2's list), the
///     smaller of it and the request's cap;
///   - a callback for the check waits goes in the request's `extra` too,
///     where the clearance interceptor calls it around each wait on its
///     solver or on a page (Ruling 2E-3);
///   - so does a request's ask for the check cookies only, which the
///     interceptor honours when it puts the site's clearance on
///     (Ruling 2E-40);
///   - a request that implies no content type sends its text body as its
///     UTF-8 bytes, which dio sends as they are, with no type of its own
///     (Ruling 2E-37).
/// - **Only a web address**, http or https with a host, is sent: any other
///   fails at once, with a fixed label (Ruling 2E-45). Over a client with a
///   connection factory, as the app's are, dart:io would send another scheme
///   as HTTP to its host, and the clearance interceptor would try a site's
///   page with it, which can't send it, and so marks the site as one to ask
///   nothing for a while.
/// - **A request dio fails before an answer** is cancelled through its token
///   too, the failure told as it came: dio's adapter may have opened it
///   already, as when dart:io refuses a header, and aborts an opened request,
///   which frees its pooled connection, only on a cancel (Ruling 2E-39).
///
/// A failure throws [ExtensionHttpException], whose text the plugin reads as
/// its answer's `error`, and the bridge logs. It is a label, never an address
/// or a value: for a failure on the network, the start of the text v2's
/// plugins read, dio's kind of failure, with the type of its cause
/// (`DioException [connection error]: SocketException`). It says whether the
/// host was never reached ([ExtensionHttpException.connectionFailed]): dio's
/// connection error, or a failure dio could not name of a socket or a TLS
/// handshake, a certificate the client refuses among them. For whoever tells a
/// person, it says why as well ([ExtensionHttpException.reason]). Nothing here
/// logs.
final class AppExtensionHttp implements ExtensionHttp {
  /// Plugin HTTP on the client [client] gives, asked once per request.
  AppExtensionHttp(this._client);

  final Dio Function() _client;

  /// How long a request may take to send, and an answer may stall: v2's.
  static const timeout = Duration(seconds: 15);

  /// v2's `ClearanceExtra.personWaiting`: a person waits on the request, so a
  /// check that wants one may ask them.
  static const _personWaitingKey = 'clearance.personWaiting';

  /// v2's `ClearanceExtra.source`: the plugin that met the check, which it is
  /// filed under.
  static const _sourceKey = 'clearance.source';

  /// v2's `ClearanceExtra.retried`: the request sent again after a solve.
  static const _retriedKey = 'clearance.retried';

  /// The clearance interceptor's `ClearanceExtra.onWait`: told when the
  /// request starts to wait on the solver or a page of its site, and when
  /// that wait is over.
  static const _onWaitKey = 'clearance.onWait';

  /// The clearance interceptor's `ClearanceExtra.checkCookiesOnly`: the
  /// request takes only a check's own cookies from its site's clearance.
  static const _checkCookiesOnlyKey = 'clearance.checkCookiesOnly';

  /// The clearance interceptor's opt-out, v2's `ClearanceExtra.enabled`
  /// (`lib/core/network/clearance/clearance_interceptor.dart`), which a
  /// request carries set to false. Spelled here, as the keys above are and as
  /// `debrid_service.dart` spells it: new code may not import v2's
  /// `lib/core/network/`.
  static const _clearanceEnabledKey = 'clearance.enabled';

  static const _cancelled = 'the request was cancelled';

  static const _noWebAddress = 'the address is no web address';

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    if (scope.isCancelled) throw const ExtensionHttpException(_cancelled);
    // Only http and https with a host, sky_net's one rule (Ruling 2E-47).
    if (!isWebAddress(request.url)) {
      throw const ExtensionHttpException(_noWebAddress);
    }
    final cancel = CancelToken();
    // A scope for this request alone, detached once it ends: [scope] can cover
    // a whole search, and keeps nothing of a request that is over.
    final watch = CallScope(parent: scope);
    unawaited(
      watch.whenCancelled.then((_) {
        if (!cancel.isCancelled) cancel.cancel();
      }),
    );
    try {
      final Response<ResponseBody> response;
      try {
        response = await _client().request<ResponseBody>(
          request.url.toString(),
          data: _bodyOf(request),
          cancelToken: cancel,
          options: Options(
            method: request.method,
            headers: request.headers,
            responseType: ResponseType.stream,
            validateStatus: _everyStatus,
            followRedirects: request.followRedirects,
            sendTimeout: request.timeout ?? timeout,
            receiveTimeout: request.timeout ?? timeout,
            extra: {
              _personWaitingKey: request.personWaiting,
              _sourceKey: ?request.checkSource,
              if (request.retried) _retriedKey: true,
              _onWaitKey: ?request.onCheckWait,
              if (request.checkCookiesOnly) _checkCookiesOnlyKey: true,
              if (TmdbConfig.isApiHost(request.url.host))
                _clearanceEnabledKey: false,
              SkyNetExtra.noRetry: true,
              if (request.personWaiting) SkyNetExtra.noCoalesce: true,
            },
          ),
        );
      } on Object {
        // No answer. dio's adapter may have opened the request already: it
        // sets the headers after `openUrl`, so one dart:io refuses throws
        // there, and it aborts an opened request, giving its pooled
        // connection back, only when the token is cancelled
        // (dio-5.11.1 io_adapter.dart:80-111). The failure is told as it came.
        if (!cancel.isCancelled) cancel.cancel();
        rethrow;
      }
      final media = request.mediaMaxBytes;
      final cap =
          media != null && _isMedia(response.headers[Headers.contentTypeHeader])
          ? min(request.maxBytes, media)
          : request.maxBytes;
      final CappedBody body;
      try {
        body = await readCappedBody(
          response.data?.stream ?? const Stream<Uint8List>.empty(),
          maxBytes: cap,
          declaredLength: _declaredLength(response.headers),
          cut: request.cutAtCap,
        );
      } on Object {
        // Hangs up. The body's subscription is dio's own copy of the socket's,
        // and cancelling it, as a refusal at the cap does, stops nothing
        // below: the rest of the body would still come in, and be dropped.
        // Only the token cancels the socket's subscription.
        if (!cancel.isCancelled) cancel.cancel();
        rethrow;
      }
      // A body cut at its cap was left there unread: it hangs up, as above.
      if (body.truncated && !cancel.isCancelled) cancel.cancel();
      return ExtensionHttpResponse(
        statusCode: response.statusCode ?? 0,
        headers: response.headers.map,
        finalUrl: reachedAddressOf(response),
        body: body.body,
        head: body.head,
        truncated: body.truncated,
      );
    } on ExtensionHttpException {
      rethrow;
    } on DioException catch (error) {
      throw ExtensionHttpException(
        error.type == DioExceptionType.cancel ? _cancelled : _labelOf(error),
        connectionFailed: _connectionFailed(error),
        reason: _reasonOf(error),
        host: _hostIn(error.error),
      );
    } on Object catch (error, stack) {
      // Not a failure dio tells of, but the code's, or a connection that
      // broke in the middle of the body: its label goes to the plugin, and its
      // own stack along with it, to whoever reports it.
      Error.throwWithStackTrace(
        ExtensionHttpException(
          'the request failed (${error.runtimeType})',
          reason: _reasonIn(error),
          host: _hostIn(error),
        ),
        stack,
      );
    } finally {
      watch.detach();
    }
  }

  static bool _everyStatus(int? status) => true;

  /// [request]'s body as dio is given it: its text, which dio gives a content
  /// type of its own when the request names none, or, for a request that
  /// implies none, the text's UTF-8 bytes, which dio sends as they are
  /// (Ruling 2E-37).
  static Object? _bodyOf(ExtensionHttpRequest request) {
    final body = request.body;
    if (body == null || request.impliedContentType) return body;
    return utf8.encode(body);
  }

  /// [error] as a label: dio's own words for its kind, and its cause's type.
  /// dio's text after them can hold an address, a host or a port.
  static String _labelOf(DioException error) {
    final kind = switch (error.type) {
      DioExceptionType.connectionTimeout => 'connection timeout',
      DioExceptionType.sendTimeout => 'send timeout',
      DioExceptionType.receiveTimeout => 'receive timeout',
      DioExceptionType.transformTimeout => 'transform timeout',
      DioExceptionType.badCertificate => 'bad certificate',
      DioExceptionType.badResponse => 'bad response',
      DioExceptionType.cancel => 'request cancelled',
      DioExceptionType.connectionError => 'connection error',
      DioExceptionType.unknown => 'unknown',
    };
    final cause = error.error;
    return 'DioException [$kind]${cause == null ? '' : ': ${cause.runtimeType}'}';
  }

  /// Whether [error] says the request never reached its host (Ruling 2E-4):
  /// dio's connection error, or a failure it could not name of a socket or a
  /// TLS handshake, the two v2's Nuvio `fetch` sent again.
  ///
  /// A certificate the client refuses is such a handshake failure, and counts
  /// (Ruling 2E-26), as v2 sent any `HandshakeException` again. The app's
  /// client sets no `validateCertificate`, so dio never raises its own
  /// `badCertificate` there: dart:io's `HandshakeException` comes through as
  /// `unknown`. Never a timeout, which may have reached the site, or a
  /// cancel.
  static bool _connectionFailed(DioException error) => switch (error.type) {
    DioExceptionType.connectionError => true,
    DioExceptionType.unknown =>
      error.error is SocketException || error.error is HandshakeException,
    _ => false,
  };

  /// Why [error] left the request without an answer (plan 6C-R5): dio's own
  /// kind first, since the client's time-outs are [SocketException]s that dio
  /// has read already, then the error inside it.
  static ExtensionHttpReason _reasonOf(DioException error) =>
      switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.transformTimeout => ExtensionHttpReason.timeout,
        DioExceptionType.badCertificate => ExtensionHttpReason.insecure,
        DioExceptionType.connectionError ||
        DioExceptionType.unknown => _reasonIn(error.error),
        DioExceptionType.badResponse ||
        DioExceptionType.cancel => ExtensionHttpReason.other,
      };

  /// Why the network's error [cause] ended the request.
  /// - dart:io looks a name up itself and says so in the same words on every
  ///   system; the DNS service the person chose blocks one by saying it has
  ///   no such name.
  /// - Any other socket's error is a connection that didn't come about or
  ///   broke, but for a time-out: the system's own, or dart:io's, which dio
  ///   reads for the first address alone, so after a redirect it comes here.
  /// - A handshake the other side hung up on is such a connection too: a
  ///   network that blocks a site often ends it there. Any other failed
  ///   handshake had an answer that can't be trusted.
  static ExtensionHttpReason _reasonIn(Object? cause) => switch (cause) {
    DohBlockedException() => ExtensionHttpReason.noHost,
    SocketException(:final message)
        when message.startsWith('Failed host lookup') =>
      ExtensionHttpReason.noHost,
    SocketException(:final osError?)
        when _timedOut.contains(osError.errorCode) =>
      ExtensionHttpReason.timeout,
    SocketException(:final message)
        when message.startsWith('HTTP connection timed out') =>
      ExtensionHttpReason.timeout,
    SocketException() => ExtensionHttpReason.refused,
    HandshakeException(:final message)
        when message.startsWith('Connection terminated') =>
      ExtensionHttpReason.refused,
    TlsException() => ExtensionHttpReason.insecure,
    RedirectException() => ExtensionHttpReason.other,
    HttpException() => ExtensionHttpReason.refused,
    _ => ExtensionHttpReason.other,
  };

  /// The host the network's error [cause] ended at, which after a redirect is
  /// not the one asked; null where it doesn't say, as a handshake doesn't.
  /// - dart:io names it in a failed lookup's text and in its own time-out's.
  /// - Any other socket's error has the address, with the name it was looked
  ///   up by. Over DNS over HTTPS that is a number, which says nothing.
  /// - HTTP's own error has the address of the page.
  static String? _hostIn(Object? cause) => switch (cause) {
    SocketException(:final message, :final address) =>
      _named.firstMatch(message)?[1] ??
          switch (address?.host) {
            final host? when InternetAddress.tryParse(host) == null => host,
            _ => null,
          },
    // It names its last hop, and throws when it has none.
    RedirectException() => null,
    HttpException(:final uri?) when uri.host.isNotEmpty => uri.host,
    _ => null,
  };

  static final _named = RegExp(r"(?:Failed host lookup: '|\bhost: )([^\s',]+)");

  /// The system's own time-out for a connection: `ETIMEDOUT`, 60 on Apple's
  /// systems and 110 on Linux and Android; on Windows `ERROR_SEM_TIMEOUT`,
  /// 121, or `WSAETIMEDOUT`, 10060.
  static const _timedOut = {60, 110, 121, 10060};

  /// Whether [types], an answer's content type, names a media type, as v2's
  /// Nuvio `fetch` read one (`nuvio_engine.dart:832-841`): `video/*`,
  /// `audio/*`, `application/octet-stream`, `application/x-matroska` or
  /// `application/zip`, whatever its case and parameters.
  static bool _isMedia(List<String>? types) {
    final type = types?.firstOrNull?.split(';').first.trim().toLowerCase();
    if (type == null) return false;
    return type.startsWith('video/') ||
        type.startsWith('audio/') ||
        type == 'application/octet-stream' ||
        type == 'application/x-matroska' ||
        type == 'application/zip';
  }

  /// The length [headers] declare for the body, or null when they declare
  /// none, or more than one.
  static int? _declaredLength(Headers headers) {
    final values = headers[Headers.contentLengthHeader];
    if (values == null || values.length != 1) return null;
    return int.tryParse(values.single);
  }
}
