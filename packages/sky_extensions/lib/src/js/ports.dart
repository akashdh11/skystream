/// What the app gives the JS runtime (plan 2D-7, overview §4.3): plugin HTTP,
/// the bot-check clearance, and the stream addresses. The runtime declares
/// them here, and `lib/common/extensions/` implements them (2D-13).
///
/// Nothing here builds an HTTP client. The app's [ExtensionHttp] sits over
/// sky_net's client, and reads its bodies with [readCappedBody].
library;

import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show publicHostOf;

import '../model/http_reason.dart';
import '../scheduler/call_scope.dart';

/// The most a plugin's HTTP answer may hold: 8 MiB, v2's
/// `kJsHttpMaxResponseBytes`. A scraper reads pages and JSON of a few hundred
/// KB at most, so a bigger body is a plugin that mistook a media address for a
/// page (audit W24).
const int kExtensionHttpMaxBytes = 8 * 1024 * 1024;

/// How much of a body's start is kept aside as its head, for the page check
/// on the main isolate (Ruling 2D-28): 16 KiB, as the clearance interceptor
/// reads a page's head, where a check's marks are.
const int kExtensionHttpHeadBytes = 16 * 1024;

/// A plugin's HTTP request, as the bridge hands it to [ExtensionHttp].
///
/// It is v2's request (`js_engine.dart:594-654`), with v2's defaults already
/// applied: the browser agent, `Accept-Encoding: identity`, the form type for a
/// POST or PUT that names none, and `application/json` for a map, text or
/// `List<Map>` body that still names none (dio's implied type, which v2's
/// client added), so the content type may already be set. `toString` gives the
/// method and the host only: a request's address, headers and body can carry a
/// credential.
///
/// [followRedirects], [cutAtCap], [mediaMaxBytes], [onCheckWait],
/// [checkCookiesOnly] and [impliedContentType] give a Nuvio scraper's `fetch`
/// v2's semantics (Rulings 2E-4, 2E-37 and 2E-40). Left at their defaults, as
/// SkyStream's bridge and Stremio's fetcher leave them, the request goes as
/// it did before them.
@immutable
final class ExtensionHttpRequest {
  ExtensionHttpRequest({
    required this.method,
    required this.url,
    required Map<String, String> headers,
    this.body,
    this.maxBytes = kExtensionHttpMaxBytes,
    this.personWaiting = false,
    this.checkSource,
    this.retried = false,
    this.timeout,
    this.followRedirects = true,
    this.cutAtCap = false,
    this.mediaMaxBytes,
    this.onCheckWait,
    this.checkCookiesOnly = false,
    this.impliedContentType = true,
  }) : headers = Map.unmodifiable(headers);

  /// The method, as the plugin gave it.
  final String method;
  final Uri url;
  final Map<String, String> headers;

  /// The body as text, or null for none.
  final String? body;

  /// The most of the answer's body to read ([readCappedBody]). Past it the
  /// request fails with [ExtensionHttpException], unless it is [cutAtCap].
  final int maxBytes;

  /// Whether a person is waiting on the request (v2's
  /// `ClearanceExtra.personWaiting`, Ruling 2D-24): the plugin is opening a
  /// title or its streams. A bot check the request meets may then ask them.
  final bool personWaiting;

  /// Which plugin's request this is, for a bot check it meets (v2's
  /// `ClearanceExtra.source`): `js:<namespace>`, or the package's own
  /// `js:<package base namespace>` for a call with no namespace.
  final String? checkSource;

  /// Whether this is the request sent once more after a solved page check
  /// (Ruling 2D-27), v2's `ClearanceExtra.retried`. A check it meets again
  /// then marks its site as one only the browser passes.
  final bool retried;

  /// How long the request may take to send, and an answer may stall: an
  /// extension call's own budget. Null is the implementation's default.
  /// SkyStream's plugins never set it (the JS bridge doesn't), so their
  /// requests keep the port's 15 s.
  final Duration? timeout;

  /// Whether redirects are followed, as v2's client followed them. False
  /// answers with the 3xx itself and its `location`, as v2's Nuvio `fetch`
  /// answered `redirect: 'manual'` (Ruling 2E-4).
  final bool followRedirects;

  /// Whether a body past the cap is cut there and answered, its first bytes up
  /// to the cap marked [ExtensionHttpResponse.truncated], as v2's Nuvio
  /// `fetch` answered one (Ruling 2E-4), where it would fail the request. A
  /// declared length past the cap is then read up to the cap.
  final bool cutAtCap;

  /// A cap for an answer whose content type is a media type: `video/*`,
  /// `audio/*`, `application/octet-stream`, `application/x-matroska` or
  /// `application/zip` (v2's list). The cap is then the smaller of this and
  /// [maxBytes], cut or refused as [cutAtCap] says. Null is none.
  final int? mediaMaxBytes;

  /// Told `waiting: true` when the request starts to wait on a bot check the
  /// app's clearance works through for it, a solve or a request sent from a
  /// page of the site, and `waiting: false` when that wait is over: a Nuvio
  /// run's clock stops meanwhile (Ruling 2E-3). One that throws changes
  /// nothing.
  final void Function({required bool waiting})? onCheckWait;

  /// Whether the request takes only a bot check's own cookies from its site's
  /// clearance, never the site's other cookies, such as a person's sign-in:
  /// a Nuvio scraper's, as v2's Nuvio runs took them (Ruling 2E-40). The
  /// app's clearance interceptor honours it.
  final bool checkCookiesOnly;

  /// Whether the client may give a text body that names no content type one
  /// of its own, as dio gives it `application/json`, and as v2's SkyStream
  /// client did. False sends the body with no type, as v2's Nuvio client did
  /// (Ruling 2E-37).
  final bool impliedContentType;

  /// This request with each field given changed and every other kept, as the
  /// bridge's retry after a page check is made. A field added to the request
  /// is added here too, so that no copy drops it.
  ExtensionHttpRequest copyWith({
    String? method,
    Uri? url,
    Map<String, String>? headers,
    String? body,
    int? maxBytes,
    bool? personWaiting,
    String? checkSource,
    bool? retried,
    Duration? timeout,
    bool? followRedirects,
    bool? cutAtCap,
    int? mediaMaxBytes,
    void Function({required bool waiting})? onCheckWait,
    bool? checkCookiesOnly,
    bool? impliedContentType,
  }) => ExtensionHttpRequest(
    method: method ?? this.method,
    url: url ?? this.url,
    headers: headers ?? this.headers,
    body: body ?? this.body,
    maxBytes: maxBytes ?? this.maxBytes,
    personWaiting: personWaiting ?? this.personWaiting,
    checkSource: checkSource ?? this.checkSource,
    retried: retried ?? this.retried,
    timeout: timeout ?? this.timeout,
    followRedirects: followRedirects ?? this.followRedirects,
    cutAtCap: cutAtCap ?? this.cutAtCap,
    mediaMaxBytes: mediaMaxBytes ?? this.mediaMaxBytes,
    onCheckWait: onCheckWait ?? this.onCheckWait,
    checkCookiesOnly: checkCookiesOnly ?? this.checkCookiesOnly,
    impliedContentType: impliedContentType ?? this.impliedContentType,
  );

  @override
  String toString() =>
      'ExtensionHttpRequest($method '
      '${url.scheme}://${publicHostOf(url.host)})';
}

/// The answer to an [ExtensionHttpRequest]: any status, with the body as bytes
/// that cross to the JS worker without a copy (Ruling 2D-11), and the body's
/// first bytes kept aside as its [head] (Ruling 2D-28).
final class ExtensionHttpResponse {
  ExtensionHttpResponse({
    required this.statusCode,
    required Map<String, List<String>> headers,
    required this.finalUrl,
    required this.body,
    required this.head,
    this.truncated = false,
  }) : headers = Map.unmodifiable({
         for (final MapEntry(:key, :value) in headers.entries)
           key: List<String>.unmodifiable(value),
       });

  final int statusCode;

  /// Every value of each header, by name as the client gives it.
  final Map<String, List<String>> headers;

  /// Where the request ended, after its redirects.
  final Uri finalUrl;

  /// The body, read once by the side that decodes it: the JS worker.
  final TransferableTypedData body;

  /// The body's first [kExtensionHttpHeadBytes] bytes, or all of a shorter
  /// one, as [readCappedBody] keeps them: what the page check reads on the
  /// main isolate, so the body itself is never read or copied there.
  final Uint8List head;

  /// Whether [body] was cut at the request's cap
  /// ([ExtensionHttpRequest.cutAtCap]): the answer held more.
  final bool truncated;

  @override
  String toString() =>
      'ExtensionHttpResponse($statusCode, '
      '${finalUrl.scheme}://${publicHostOf(finalUrl.host)})';
}

/// A plugin request that failed: no connection, a timeout, a cancel, or a body
/// over its [ExtensionHttpRequest.maxBytes]. The plugin sees `toString()` as
/// its answer's `error`, as it saw v2's exception.
final class ExtensionHttpException implements Exception {
  const ExtensionHttpException(
    this.message, {
    this.connectionFailed = false,
    this.reason = ExtensionHttpReason.other,
    this.limitBytes,
    this.host,
  });

  final String message;

  /// Why, for whoever tells a person; no plugin is given it.
  final ExtensionHttpReason reason;

  /// The host that failed, after a redirect another than the one asked; null
  /// where the network doesn't say. In no text: it may hold a person's key.
  final String? host;

  /// The cap the body ran over, in bytes; null for any other failure.
  final int? limitBytes;

  /// Whether the request never reached its host: no connection, or a socket
  /// or a TLS handshake that failed. A certificate the client refuses fails
  /// the handshake, so it counts too. Never a timeout or a cancel. Ruling
  /// 2E-4 sends such a request once more, as v2 sent one that met a
  /// `SocketException` or a `HandshakeException`, a refused certificate's
  /// included (Ruling 2E-26).
  final bool connectionFailed;

  @override
  String toString() => 'ExtensionHttpException: $message';
}

/// Plugin HTTP, which the app implements over sky_net's client (2D-13).
abstract interface class ExtensionHttp {
  /// Sends [request] and reads its answer, whatever its status, following
  /// redirects unless it says not to. [scope] cancels it. A failure throws
  /// [ExtensionHttpException].
  ///
  /// An implementation reads the body with [readCappedBody], and ends the
  /// request itself when that read fails, a refusal at the cap included, or
  /// cuts the body at the cap: cancelling the body's subscription may not
  /// reach the socket, and the rest of the body would then still come in, to
  /// be dropped. The app's `AppExtensionHttp` cancels its dio `CancelToken`.
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  });
}

/// What a site's clearance gives a plugin that asked for it itself, a Nuvio
/// scraper's `Cloudflare.solve` (Ruling 2E-5): the check's cookies, by name,
/// and the agent they were issued to, which a request carrying them must
/// send. `toString` names no cookie's value: each is a credential to the site.
@immutable
final class SiteClearance {
  const SiteClearance({required this.cookies, this.userAgent});

  final Map<String, String> cookies;
  final String? userAgent;

  @override
  String toString() => 'SiteClearance(${cookies.keys.join(', ')})';
}

/// The shared bot-check clearance, as the runtime needs it.
///
/// With `personWaiting`, a check that wants a person may open by itself, but
/// only while the call that met it still waits, which `stillWaiting` says
/// (plan 4A, Ruling 4A-R7). It is asked right before the check would open,
/// perhaps minutes after the call met it; with none, the call counts as
/// waiting.
abstract interface class ClearanceAccess {
  /// [headers] with the cookies and the user agent [url]'s site's clearance
  /// holds.
  Map<String, String> withClearance(Uri url, Map<String, String> headers);

  /// Whether the answer to [url] (status [statusCode], [headers], and [body],
  /// the start of its text) was a check page answering 200 that is now solved,
  /// so the request should be sent once more (facts §3.5). A 200 check, such as
  /// Anubis' or HostAdmin's, is in the body, which the client never reads
  /// while it streams. [personWaiting] and [checkSource] are as on the request
  /// (Ruling 2D-24).
  ///
  /// The check is opened at [url], and [url] is kept in clear but for its query,
  /// for the person to open again. So the caller gives the request's own address
  /// only for a page load, and the site's root otherwise (`checkAddressOf`, or
  /// always the root).
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  });

  /// A captcha token for [siteKey] on [page], or null when none came. A
  /// failure with a reason throws: the plugin is refused with
  /// [ExtensionHttpException.message], or with any other error's text. Only
  /// with [personWaiting] may a captcha nothing passes alone be shown.
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  });

  /// [url]'s site cleared for a plugin that asks itself, a Nuvio scraper's
  /// `Cloudflare.solve` (Ruling 2E-5): a fresh clearance as it is, else the
  /// check solved first, in a hidden page or, with [personWaiting], by the
  /// person, and filed under [checkSource].
  ///
  /// The answer holds the clearance's check cookies for [url] only, never a
  /// site's other cookies, such as a person's sign-in. Null when the site
  /// holds no clearance after, or before the clearance is set up.
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  });
}

/// How the stream proxy treats a source's cookies and mirrors (v2's
/// `ProxyOptions`, `local_proxy_service.dart:44-66`).
@immutable
final class ProxyRules {
  const ProxyRules({
    this.mirrorHosts = const [],
    this.keepCookies = const [],
    this.referer,
  });

  /// Hosts whose answers count as the source's own.
  final List<String> mirrorHosts;

  /// The names of the cookies to keep, as v2's `keepCookies` names them (`hd`,
  /// for one).
  final List<String> keepCookies;

  final String? referer;
}

/// The local stream addresses, `LocalProxyService` as the runtime needs it
/// (facts §4.6). Each method starts the server first, so no address carries
/// port 0. The app keeps the address format unchanged.
abstract interface class StreamAddresses {
  /// An address on this device that serves [url] with [headers], under
  /// [rules], carrying the clearance cookies named in [clearanceCookies].
  Future<String> proxy(
    String url, {
    Map<String, String> headers = const {},
    ProxyRules? rules,
    List<String> clearanceCookies = const [],
  });

  /// An address on this device that serves the playlist [m3u8].
  Future<String> servePlaylist(String m3u8);
}

/// A body [readCappedBody] read: all of it, or as much as its cap let in, to
/// cross to the JS worker; its first [kExtensionHttpHeadBytes] bytes, kept
/// aside for the page check; and whether it was cut at the cap.
typedef CappedBody = ({
  TransferableTypedData body,
  Uint8List head,
  bool truncated,
});

/// Reads [body] into bytes that cross to another isolate without a copy,
/// refusing more than [maxBytes] (v2's `fetchCappedPlainBody`, audit W24;
/// Ruling 2D-25):
/// - a [declaredLength] over the cap is refused before a byte is read: the
///   stream is listened to and cancelled at once;
/// - a stream that passes the cap is cancelled there, so no more of it is
///   kept;
/// - a body exactly at the cap is delivered.
///
/// With [cut], a body past the cap is cut there instead, as v2's Nuvio
/// `fetch` cut one (Ruling 2E-4): its first [maxBytes] bytes are kept, the
/// stream is cancelled, and the answer says it is `truncated`. A
/// [declaredLength] over the cap is then read up to the cap.
///
/// **Cancelling [body]'s subscription may not reach the socket.** Over dio
/// 5.11.1 it does not: the response stream dio hands out has no `onCancel`,
/// so the connection goes on receiving the rest of the body, which is
/// dropped. So when this throws, or cuts a body, the caller ends the request
/// itself, as an [ExtensionHttp] does: the app's `AppExtensionHttp` cancels
/// its dio `CancelToken`, which hangs up.
///
/// The first [kExtensionHttpHeadBytes] bytes are also kept aside as the
/// body's head (Ruling 2D-28), for [ExtensionHttpResponse.head].
///
/// A refusal throws [ExtensionHttpException]. An error of the stream is
/// passed on as it is.
Future<CappedBody> readCappedBody(
  Stream<List<int>> body, {
  required int maxBytes,
  int? declaredLength,
  bool cut = false,
}) async {
  if (!cut && declaredLength != null && declaredLength > maxBytes) {
    await body.listen(null).cancel();
    throw ExtensionHttpException(
      'the response is over the $maxBytes-byte limit '
      '(Content-Length: $declaredLength)',
      limitBytes: maxBytes,
    );
  }
  final chunks = <Uint8List>[];
  final head = Uint8List(kExtensionHttpHeadBytes);
  var headLength = 0;
  var length = 0;
  var truncated = false;
  // Leaving the loop, by a throw or a cut, cancels the subscription. That may
  // not reach the socket, so the caller ends the request (see above).
  await for (final chunk in body) {
    final room = maxBytes - length;
    if (chunk.length > room && !cut) {
      throw ExtensionHttpException(
        'the response is over the $maxBytes-byte limit',
        limitBytes: maxBytes,
      );
    }
    final whole = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    final bytes = whole.length > room
        ? Uint8List.sublistView(whole, 0, room)
        : whole;
    if (headLength < head.length) {
      final taken = min(head.length - headLength, bytes.length);
      head.setRange(headLength, headLength + taken, bytes);
      headLength += taken;
    }
    chunks.add(bytes);
    length += bytes.length;
    if (bytes.length < whole.length) {
      truncated = true;
      break;
    }
  }
  return (
    body: TransferableTypedData.fromList(chunks),
    head: head.sublist(0, headLength),
    truncated: truncated,
  );
}
