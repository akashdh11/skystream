/// What the device suites' local HTTP shares (plan 2J, Ruling 2J-55): a test
/// server's JSON answer ([answerJson]), and the app's extension HTTP reaching
/// a test's own servers over http where a catalog asks for https
/// ([PlainOrigins]). `integration_test/core_loop/core_loop_test.dart`,
/// `integration_test/extensions/js_pool_test.dart`,
/// `integration_test/compat/compat_test.dart`, `plain_app.dart` and the
/// servers beside this file use them, and search60's files through
/// `plain_app.dart` and `synthetic_set.dart`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionHttp, ExtensionHttpRequest, ExtensionHttpResponse;

/// Answers [request] with [json], as `application/json`.
Future<void> answerJson(HttpRequest request, Object? json) async {
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(json));
  await request.response.close();
}

/// The app's extension HTTP, but for the origins a test serves over plain
/// http: CloudStream's catalog fetches over https alone, as v2's `_secure`
/// did (`cloudStreamFetchAddress`), and a test's own servers speak http.
///
/// A request over https to one of [origins] (`host:port`, as `Uri.authority`
/// gives it) goes over http, the rest of it as it was; every other request
/// goes as it is. [origins] is read at each request, so a suite may add a
/// server's origin once the server is up, after the app has started.
final class PlainOrigins implements ExtensionHttp {
  PlainOrigins(this._http, this.origins);

  final ExtensionHttp _http;

  /// The origins reached over http, as `host:port`.
  final Set<String> origins;

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) {
    final url = request.url;
    final plain = url.isScheme('https') && origins.contains(url.authority);
    return _http.send(
      plain ? request.copyWith(url: url.replace(scheme: 'http')) : request,
      scope: scope,
    );
  }
}
