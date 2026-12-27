/// Fetching through an extension's interceptor. The CloudStream engine does it,
/// at an endpoint of its own on this device (`VideoEndpoint.kt`), and its
/// request leaves by the proxy's outlet.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/written_uri.dart';
import 'proxy_addresses.dart' show isProxyable;
import 'upstream.dart' show UpstreamAnswer;

/// Where the engine fetches a stream that has an interceptor. All of it are
/// plain values, which can go to another isolate.
final class ProxyInterceptorRoute {
  const ProxyInterceptorRoute({
    required this.port,
    required this.token,
    required this.handle,
  });

  final int port;

  /// What the endpoint asks for. Never logged.
  final String token;

  /// What the engine calls the interceptor.
  final String handle;
}

/// The engine isn't there, or doesn't know the interceptor any more. A new one
/// has another port and other handles, so only new links help.
final class InterceptorGone implements Exception {
  const InterceptorGone();
}

/// Asks for [uri] with [method] and [headers] at the endpoint of [route], which
/// sends the request through the interceptor, and what comes of it out by
/// [outlet]: the proxy's port and the outlet's token. It comes back there with
/// [session], the id of the session it is for. The answer is the site's,
/// with the address it came from in the end.
///
/// The endpoint refuses a request that has a letter outside ASCII in a header,
/// so such a header stays behind, that one alone.
///
/// When nobody is there, or the connection ends without an answer, it asks once
/// more after 300 ms: the endpoint hears only so many at once. Then it throws
/// [InterceptorGone], as it does when the endpoint doesn't know the handle. Any
/// other refusal of the endpoint's own is an [HttpException], and no answer
/// within [patience] a [TimeoutException].
Future<UpstreamAnswer> fetchIntercepted(
  HttpClient client, {
  required ProxyInterceptorRoute route,
  required String outlet,
  required String session,
  required String method,
  required Uri uri,
  required List<(String, String)> headers,
  required Duration patience,
}) async {
  final address = Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: route.port,
    path: '/v1/fetch',
    queryParameters: {
      'handle': route.handle,
      'url': '$uri',
      'h': base64Url.encode(
        utf8.encode(
          jsonEncode([
            for (final (name, value) in headers)
              if (_name.hasMatch(name) && _value.hasMatch(value)) [name, value],
          ]),
        ),
      ),
    },
  );

  HttpClientRequest? current;
  var tooLate = false;
  void giveUp() {
    tooLate = true;
    current?.abort(
      TimeoutException('The interceptor did not answer', patience),
    );
  }

  Future<HttpClientResponse> ask() async {
    for (var again = true; ; again = false) {
      try {
        final request = current = await client.openUrl(method, address);
        if (tooLate) giveUp();
        request.followRedirects = false;
        request.headers
          ..set('X-Sky-Token', route.token)
          ..set('X-Sky-Outlet', outlet)
          ..set('X-Sky-Session', session);
        return await request.close();
      } on IOException {
        if (!again) throw const InterceptorGone();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  final limit = Timer(patience, giveUp);
  try {
    final response = await ask();
    final from = response.headers.value('x-sky-final-url');
    if (from == null) {
      // The endpoint's own answer, and nothing in it.
      await response.listen(null).cancel();
      if (response.statusCode == HttpStatus.gone) throw const InterceptorGone();
      throw HttpException('The engine answers ${response.statusCode}');
    }
    final last = parseAsWritten(from);
    return (
      response: response,
      body: response,
      finalUri: last != null && isProxyable(last) ? last : uri,
    );
  } finally {
    limit.cancel();
  }
}

/// What OkHttp takes for a header's name, and for its value.
final RegExp _name = RegExp(r'^[\x21-\x7E]+$');
final RegExp _value = RegExp(r'^[\t\x20-\x7E]*$');
