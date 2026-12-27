// A small server of a test's own, for files that no origin has: broken ones, and
// some that a test makes up.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final class Shelf {
  Shelf._(this._server) {
    _server.listen((request) => unawaited(_answer(request)));
    addTearDown(() => _server.close(force: true));
  }

  static Future<Shelf> open() async =>
      Shelf._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final _files = <String, List<int>>{};
  final _types = <String, ContentType>{};

  /// How often each was asked for.
  final asked = <String, int>{};

  /// The address of [name], which has [text] in it, or [bytes], and says it is a
  /// [type]. With neither of the two there is no such file.
  Uri put(String name, {String? text, List<int>? bytes, ContentType? type}) {
    final file = bytes ?? (text == null ? null : utf8.encode(text));
    if (file != null) _files[name] = file;
    if (type != null) _types[name] = type;
    return Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: _server.port,
      path: '/$name',
    );
  }

  Future<void> _answer(HttpRequest request) async {
    final name = request.uri.pathSegments.last;
    asked[name] = (asked[name] ?? 0) + 1;
    final file = _files[name];
    final response = request.response;
    if (file == null) response.statusCode = HttpStatus.notFound;
    if (_types[name] case final type?) response.headers.contentType = type;
    try {
      response.add(file ?? const []);
      await response.close();
    } on Exception {
      // The player has gone away in the middle, which it may.
    }
  }
}
