import 'dart:convert';
import 'dart:io';

/// A DNS over HTTPS service on this device that knows only the names a test
/// gives it. No other name server knows a name such as `films.invalid`, so
/// whoever gets there has asked this one.
///
/// It speaks plain http, which nobody but a test would ask it in.
final class NameServer {
  NameServer._(this._server, this._addresses) {
    _server.listen(_answer);
  }

  /// Starts one that knows [addresses], IPv4 ones by their names.
  static Future<NameServer> start(Map<String, String> addresses) async =>
      NameServer._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        addresses,
      );

  final HttpServer _server;
  final Map<String, String> _addresses;

  /// The names that it was asked for, in the order in which it was.
  final List<String> asked = [];

  /// What a person would type in as a resolver of their own.
  String get address => 'http://127.0.0.1:${_server.port}/dns-query';

  /// Ends it.
  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final question = base64Url.decode(
      base64Url.normalize(request.uri.queryParameters['dns'] ?? ''),
    );
    final name = _nameIn(question);
    asked.add(name);
    final address = _addresses[name];
    request.response
      ..headers.contentType = ContentType('application', 'dns-message')
      ..add([
        // An answer: no error, or "no such name".
        ...[0, 0, 0x81, if (address == null) 0x83 else 0x80],
        // One question, one record or none.
        ...[0, 1, 0, if (address == null) 0 else 1, 0, 0, 0, 0],
        ...question.skip(12),
        if (address != null) ...[
          // The name above, an IPv4 address, good for a minute.
          ...[0xc0, 12, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4],
          ...InternetAddress(address).rawAddress,
        ],
      ]);
    await request.response.close();
  }

  /// The name that the DNS message [question] asks for.
  static String _nameIn(List<int> question) {
    final labels = <String>[];
    for (var at = 12; question[at] != 0; at += question[at] + 1) {
      labels.add(ascii.decode(question.sublist(at + 1, at + 1 + question[at])));
    }
    return labels.join('.');
  }
}
