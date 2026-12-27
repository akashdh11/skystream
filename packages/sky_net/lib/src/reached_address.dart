import 'package:dio/dio.dart';

/// The address [response] came from, after every redirect.
///
/// dio's `Response.realUri` is the last `Location` as the site wrote it. Many
/// sites write only a path there, and such an address has no host: nothing on it
/// could be told apart by its site, opened, or resolved against.
///
/// Over HTTP/2 (`DohAdapter`), where a redirect leads on to a host that speaks
/// only HTTP/1.1, dio leaves out the redirects before it.
Uri reachedAddressOf(Response<Object?> response) => response.redirects.fold(
  response.requestOptions.uri,
  (at, redirect) => at.resolveUri(redirect.location),
);
