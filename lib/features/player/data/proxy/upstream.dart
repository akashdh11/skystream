/// Fetching from the source: one request, its redirects followed by hand, and
/// the address it ended at.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/written_uri.dart';
import 'proxy_addresses.dart';

/// An upstream answer, and the address it came from after redirects.
///
/// `response` is for the status and the headers. What gets read is `body`,
/// never `response` itself, which calls some bodies whole that broke off.
///
/// Whoever gets one listens to its body, if only to cancel it: the source's
/// connection is held until then, and closing the client may not end it.
typedef UpstreamAnswer = ({
  HttpClientResponse response,
  Stream<List<int>> body,
  Uri finalUri,
});

/// OkHttp's list: a browser's, and 300.
const Set<int> _redirects = {300, 301, 302, 303, 307, 308};

/// The headers that are for the asked origin alone: who is asking, and which
/// of a server's sites is meant.
const Set<String> forOneOrigin = {
  HttpHeaders.authorizationHeader,
  HttpHeaders.hostHeader,
};

/// Asks [uri] with [method], following up to [maxRedirects] redirects. One
/// that leads nowhere, to `intent:` say, is the answer itself.
///
/// A redirect's address goes out with its escapes as the site wrote them, and
/// so does [uri] when it was read by [parseAsWritten].
///
/// [headersFor] gives each hop's headers, and the site sees those and a
/// `Host`: dart:io's own agent and encoding never go out. Two pairs of one
/// name are two lines, in their order. A header dart:io can't write, because
/// of a letter outside ASCII, is left out, that one alone.
///
/// `Authorization` and `Host` are for the asked origin alone: once a redirect
/// has changed the scheme, the host or the port, no later hop gets them,
/// whatever [headersFor] gives, not even the first origin should a redirect
/// lead back there. All others belong to the source, whichever host serves it.
///
/// An address's user part signs in at that address, and goes on with every
/// redirect that stays at its origin: servers write a whole address without
/// it. An `Authorization` that [headersFor] gives counts more, where that goes.
/// [ignoreUserInfo] makes nothing of a user part.
///
/// A redirect is followed at once, however long its own body takes.
///
/// A `GET` or `HEAD` that fails before its answer goes out once more, at each
/// hop: a site may close an idle connection just as the next request goes out
/// over it. An answer below 200 is none, and fails.
///
/// [keepSpelling] sends the names as they are spelled, and `Host` as browsers
/// spell it; without it they go out in lower case, as dart:io has it.
///
/// [onSetCookie] gets every hop's `Set-Cookie` lines, the redirects' too, and
/// always before [headersFor] is asked for the next hop's headers.
///
/// With no answer [within] that time, all redirects and second tries included,
/// the request is ended and a [TimeoutException] thrown. (A connection that is
/// still being made has the client's own limit.) A body that falls silent later
/// is the caller's to end.
///
/// When [gone] completes before the answer is there, the request is ended too,
/// and throws. What completes later ends nothing.
Future<UpstreamAnswer> fetchUpstream(
  HttpClient client, {
  required String method,
  required Uri uri,
  required List<(String, String)> Function(Uri hop) headersFor,
  void Function(Uri hop, List<String> setCookies)? onSetCookie,
  int maxRedirects = 5,
  bool keepSpelling = false,
  bool ignoreUserInfo = false,
  Duration? within,
  Future<void>? gone,
}) async {
  HttpClientRequest? current;
  Exception? over;
  void giveUp(Exception why) {
    over ??= why;
    current?.abort(over);
  }

  Future<HttpClientResponse> ask(Uri hop, {required bool atOrigin}) async {
    final headers = headersFor(hop);
    for (var again = method == 'GET' || method == 'HEAD'; ; again = false) {
      final request = current = await client.openUrl(method, hop);
      if (over case final why?) giveUp(why);
      request.followRedirects = false;
      _write(
        headers,
        request.headers,
        userInfo: hop.userInfo,
        atOrigin: atOrigin,
        keepSpelling: keepSpelling,
        ignoreUserInfo: ignoreUserInfo,
      );
      try {
        return await request.close();
      } on IOException {
        // Time that ran out is none of these, nor is [gone].
        if (!again) rethrow;
      }
    }
  }

  final limit = within == null
      ? null
      : Timer(
          within,
          () => giveUp(TimeoutException('The source did not answer', within)),
        );
  gone?.then((_) => giveUp(const _NobodyWaits())).ignore();
  try {
    var hop = uri;
    var atOrigin = true;
    for (var redirects = 0; ; redirects++) {
      final response = await ask(hop, atOrigin: atOrigin);
      Stream<List<int>>? body;
      try {
        if (response.statusCode < HttpStatus.ok) {
          throw const UselessAnswer('The source gave an interim answer');
        }
        final cookies = response.headers[HttpHeaders.setCookieHeader];
        if (cookies != null) onSetCookie?.call(hop, cookies);
        var next = _redirectOf(response, hop);
        if (next == null) {
          body = await _bodyOf(response, method);
          return (response: response, body: body, finalUri: hop);
        }
        if (redirects >= maxRedirects) {
          throw const UselessAnswer('Too many redirects');
        }
        final stays = sameOrigin(hop, next);
        if (stays && next.userInfo.isEmpty && !ignoreUserInfo) {
          next = next.replace(userInfo: hop.userInfo);
        }
        atOrigin = atOrigin && stays;
        hop = next;
      } finally {
        if (body == null) await _end(response);
      }
    }
  } finally {
    limit?.cancel();
    // [gone] may hold on to [giveUp] for as long as a film is read.
    current = null;
  }
}

/// The source has answered, and with nothing that leads to the film. It hasn't
/// hung up.
final class UselessAnswer extends HttpException {
  const UselessAnswer(super.message);
}

/// The server takes one request at a time, and has the one that counts. It isn't
/// asked for this one, and whoever wants it hears what the server would say.
final class OneAtATime extends Replaced {
  const OneAtATime() : super('The server takes one request at a time');
}

/// Whoever asked wants something else by now, or has to wait: the server has said
/// nothing about this request.
final class Replaced extends HttpException {
  const Replaced(super.message);
}

/// The server lets the source in under no name, and says so with a page instead
/// of a refusal.
final class StillRefused extends HttpException {
  const StillRefused() : super('The server refuses the source');
}

/// Whoever asked has left.
final class _NobodyWaits implements Exception {
  const _NobodyWaits();
}

/// What [response]'s header [name] says, in lower case; empty when there is
/// none. dart:io's `value` throws when it comes twice.
String headerOf(HttpClientResponse response, String name) =>
    response.headers[name]?.join(',').trim().toLowerCase() ?? '';

/// Makes [to], a new request's headers, say what [headers] do. They are
/// *added*, so what dart:io has put there by itself goes first.
void _write(
  List<(String, String)> headers,
  HttpHeaders to, {
  required String userInfo,
  required bool atOrigin,
  required bool keepSpelling,
  required bool ignoreUserInfo,
}) {
  to
    ..removeAll(HttpHeaders.userAgentHeader)
    ..removeAll(HttpHeaders.acceptEncodingHeader);
  final given =
      atOrigin &&
      headers.any(
        (pair) => pair.$1.toLowerCase() == HttpHeaders.authorizationHeader,
      );
  // dart:io makes one of its own from the address's user part.
  if (ignoreUserInfo || userInfo.isEmpty || given) {
    to.removeAll(HttpHeaders.authorizationHeader);
  } else {
    to.set(HttpHeaders.authorizationHeader, _basicOf(userInfo));
  }
  if (keepSpelling) {
    final host = to.value(HttpHeaders.hostHeader)!;
    to.set('Host', host, preserveHeaderCase: true);
  }
  for (final (name, value) in headers) {
    if (!atOrigin && forOneOrigin.contains(name.toLowerCase())) continue;
    try {
      to
        ..noFolding(name)
        ..add(name, value, preserveHeaderCase: keepSpelling);
    } on Exception {
      // Not logged: the exception's text holds the value.
    }
  }
}

/// How an address's user part signs in, as in browsers. dart:io's own sends the
/// escapes as they are, and a name with an `@` can be written in no other way;
/// and it leaves out the colon where there is no password.
String _basicOf(String userInfo) {
  var user = userInfo;
  try {
    user = Uri.decodeComponent(userInfo);
  } on FormatException {
    // Not text: as it is written.
  }
  if (!user.contains(':')) user += ':';
  return 'Basic ${base64.encode(utf8.encode(user))}';
}

/// The body of [response], the answer to a [method].
///
/// One that has neither a length nor chunks ends with its connection, and
/// dart:io takes a connection that broke for one that was closed. So such a
/// body is read from the connection itself, which tells one from the other.
Future<Stream<List<int>>> _bodyOf(
  HttpClientResponse response,
  String method,
) async {
  final status = response.statusCode;
  if (method == 'HEAD' ||
      status == HttpStatus.noContent ||
      status == HttpStatus.notModified ||
      response.contentLength >= 0 ||
      // Whatever it says: dart:io reads chunks in any spelling, and its own
      // `chunkedTransferEncoding` knows only one.
      response.headers[HttpHeaders.transferEncodingHeader] != null) {
    return response;
  }
  final socket = await response.detachSocket();
  final body = StreamController<List<int>>(sync: true);
  body.onListen = () {
    final reading = socket.listen(
      body.add,
      // As dart:io says it of the other bodies. Its own error here is none
      // that a reader of an answer looks for, and names the address.
      onError: (Object _) => body.addError(
        const HttpException('Connection closed while receiving data'),
      ),
      onDone: body.close,
    );
    body
      ..onPause = reading.pause
      ..onResume = reading.resume
      // At the body's end too. The site hears of nothing less.
      ..onCancel = socket.destroy;
  };
  // The client does this for the bodies it reads itself.
  return response.compressionState ==
          HttpClientResponseCompressionState.decompressed
      ? body.stream.transform(gzip.decoder)
      : body.stream;
}

/// Ends [response], whose body nobody reads. One that came along with its head
/// leaves the connection to the next request, any other ends with it. So does
/// an interim answer: the real one is still to come there.
Future<void> _end(HttpClientResponse response) async {
  if (response.statusCode < HttpStatus.ok) {
    (await response.detachSocket()).destroy();
  } else {
    await response.listen(null).cancel();
  }
}

/// Ends the connection that [answer], read to its end, has left to [client]'s
/// next request.
///
/// dart:io has no word for that. But a request that is given up before it has
/// said anything ends the connection it got, and it gets the idle one. Where
/// that has gone already it would wait for a new one: nobody waits for that.
Future<void> endIdle(HttpClient client, UpstreamAnswer answer) async {
  final response = answer.response;
  final isLeft =
      response.persistentConnection &&
      (response.contentLength >= 0 ||
          // Without either its end was the connection's ([_bodyOf]).
          response.headers[HttpHeaders.transferEncodingHeader] != null);
  if (!isLeft) return;
  final ended = client.openUrl('GET', answer.finalUri).then((request) {
    request
      ..done.ignore()
      ..abort();
  });
  try {
    await ended.timeout(const Duration(seconds: 1));
  } on Exception {
    // The server takes no other, or not now.
  }
}

/// Where [response] sends whoever asked [from]; null when it is no redirect,
/// or none that can be followed.
Uri? _redirectOf(HttpClientResponse response, Uri from) {
  if (!_redirects.contains(response.statusCode)) return null;
  final location = response.headers[HttpHeaders.locationHeader]?.last;
  if (location == null) return null;
  // dart:io reads every byte as a letter of Latin-1. Escaped, they are the
  // bytes the site sent, in UTF-8 or whatever it writes its addresses in.
  final escaped = location.replaceAllMapped(
    RegExp('[\x80-\xff]'),
    (byte) => '%${byte[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
  );
  return resolveProxyable(from, escaped);
}

/// Whether [a] and [b] are of one server: one scheme, host and port.
bool sameOrigin(Uri a, Uri b) =>
    a.scheme == b.scheme && a.host == b.host && a.port == b.port;
