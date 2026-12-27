import 'dart:convert';
import 'dart:io';

// The test origin, `tool/qoe/server.py`. `tool/accept.sh` starts it, and tells
// the device its port: one build of the tests runs beside any origin. An
// emulator reaches the Mac it runs on at 10.0.2.2. A real phone is told another
// address, where `adb reverse` leads to the origin.
final _host = deviceProperty('debug.sky.host');
final _origin =
    '${_host.isEmpty ? '10.0.2.2' : _host}:${deviceProperty('debug.sky.port')}';

/// Whether this is somebody's own phone. With its screen off it locks, and no
/// test can unlock it.
final isRealPhone = _host.isNotEmpty;

/// What `tool/accept.sh` has told the device, or empty.
String deviceProperty(String name) =>
    '${Process.runSync('getprop', [name]).stdout}'.trim();

/// [path] on the origin, at an address only [tag] has: what one test left in a
/// cache is no answer for another.
Uri mediaUri(String tag, String path) =>
    Uri.parse('http://$_origin/r/$tag/$path');

/// Has the origin do [command]. The head of `server.py` lists them all.
Future<Map<String, Object?>> tellOrigin(
  String command, [
  Map<String, String> query = const {},
]) async {
  final answer = await _ask(command, query) as Map<String, Object?>;
  if (answer['ok'] != true) {
    throw StateError("The origin didn't do $command: ${answer['why']}");
  }
  return answer;
}

/// Ends all that [tellOrigin] started. Answers the origin's time, for
/// [requestsSince].
Future<int> resetOrigin() async {
  // The origin's own reset leaves a live feed running.
  await tellOrigin('live-stop');
  return (await tellOrigin('reset'))['epochMs']! as int;
}

/// What the origin has at [uri], or null while there is nothing.
Future<String?> fetchText(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final response = await (await client.getUrl(uri)).close();
    final text = await utf8.decodeStream(response);
    return response.statusCode == HttpStatus.ok ? text : null;
  } finally {
    client.close(force: true);
  }
}

/// What was asked of the origin since [epochMs], the oldest first.
Future<List<OriginRequest>> requestsSince(int epochMs) async => [
  for (final request
      in await _ask('requests', {'since': '$epochMs'}) as List<Object?>)
    OriginRequest._(request! as Map<String, Object?>),
];

/// One line of the origin's log. Its [path] is without the tag of [mediaUri].
extension type OriginRequest._(Map<String, Object?> _line) {
  String get method => _line['method']! as String;
  String get path => _line['path']! as String;
  int get status => _line['status']! as int;

  /// The `Range` header, or empty.
  String get range => _line['range']! as String;
  String? get userAgent => _line['ua'] as String?;

  /// The connection it came over, by the port at its other end.
  int get connection => _line['port']! as int;

  /// The names of the cookies it carried.
  List<String> get cookies => (_line['cookies']! as List<Object?>).cast();

  /// Why the origin refused it, or null.
  String? get why => _line['why'] as String?;
}

Future<Object?> _ask(String command, Map<String, String> query) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(
      Uri.http(_origin, '/_control/$command', query),
    );
    final response = await request.close();
    return jsonDecode(await response.transform(utf8.decoder).join());
  } finally {
    client.close(force: true);
  }
}
