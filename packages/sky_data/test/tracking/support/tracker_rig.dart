// What the trackers' clients' tests share (plan 6E, tasks 6E-4a and 4b): the app's HTTP
// client over a scripted network, what each request said in one text, and
// made-up secrets that no text of a test holds.
//
// Every secret here is a stand-in, and yet none is ever printed: a text goes
// through [plain] first, which puts each one's name in its place. So a request
// is compared by the names (`authorization: Bearer <access>`), and a failing
// test shows no value.
import 'dart:convert' show jsonEncode, utf8;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart' show skipClearanceExtra;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;

import '../../metadata/support/metadata_rig.dart';

const String appId = 'stand-in-app-4417';
const String oldAppId = 'stand-in-old-app-4418';
const String appSecret = 'stand-in-app-word-5523';
const String access = 'stand-in-access-6631';
const String refresh = 'stand-in-refresh-7742';
const String deviceWord = 'stand-in-device-8853';
const String userCode = 'STANDIN9';

/// The secrets by their names, the longer first where one is in another.
const Map<String, String> _names = {
  oldAppId: '<old app>',
  appId: '<app>',
  appSecret: '<app secret>',
  access: '<access>',
  refresh: '<refresh>',
  deviceWord: '<device>',
  userCode: '<code>',
};

/// [text] with each secret's name in its place.
String plain(Object? text) {
  var said = '$text';
  _names.forEach((secret, name) => said = said.replaceAll(secret, name));
  return said;
}

/// Fails when [text], read as [what], holds a secret or what a person watches.
/// It prints the secret's name alone.
void expectSaysNothing(String what, Object? text) {
  final said = '$text';
  for (final MapEntry(key: secret, value: name) in {
    ..._names,
    'Bearer': 'a bearer',
    'tt0900001': 'an IMDb id',
    'https://': 'an address',
  }.entries) {
    expect(said.contains(secret), isFalse, reason: '$what holds $name');
  }
}

/// A network that plays what is queued, under the app's own HTTP client.
final class TrackerRig {
  final ScriptedAdapter network = ScriptedAdapter();
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, adapter: network);

  /// Queues an answer of [body] as JSON.
  void answer(
    Object body, {
    int status = 200,
    Map<String, List<String>> headers = const {},
  }) => network.enqueue(
    ScriptedAnswer.json(body, status: status, headers: headers),
  );

  /// Queues an answer of [text], labelled as [type] when there is one.
  void answerText(
    String text, {
    int status = 200,
    String? type,
    Map<String, List<String>> headers = const {},
  }) => network.enqueue(
    ScriptedAnswer.bytes(
      utf8.encode(text),
      status: status,
      headers: {
        if (type != null) 'content-type': [type],
        ...headers,
      },
    ),
  );

  /// What each request said, in order.
  List<String> get said => [for (final call in network.calls) _said(call)];

  /// Every request passed the clearance's opt-out, followed no redirect and
  /// asked for no cache, each of the calls in [once] as one that isn't sent
  /// again; the log's lines are [lines], and hold no secret.
  void expectQuiet({List<String> lines = const []}) {
    for (final call in network.calls) {
      for (final MapEntry(:key, :value) in skipClearanceExtra.entries) {
        expect(call.extra, containsPair(key, value));
      }
      expect(call.extra.containsKey(SkyNetExtra.cache), isFalse);
      expect(call.followRedirects, isFalse);
      expect(
        call.extra[SkyNetExtra.noRetry] == true,
        const {'POST', 'PATCH'}.contains(call.method),
        reason: '${call.method} ${call.uri.path}',
      );
    }
    expect(store.writes, isEmpty);
    for (final line in log.lines) {
      expectSaysNothing('a log line', line);
    }
    expect(log.entries, [for (final line in lines) (LogLevel.warning, line)]);
  }
}

/// The headers that a client sets, or that say what a body is.
const _headers = [
  'authorization',
  'content-type',
  'simkl-api-key',
  'trakt-api-key',
  'trakt-api-version',
];

/// [call] in words: its method and address, each header that counts in a line
/// of its own, its body last. A secret in any other header fails the test.
String _said(RequestOptions call) {
  final headers = {
    for (final MapEntry(:key, :value) in call.headers.entries)
      key.toLowerCase(): '$value',
  };
  final agent = headers['user-agent'];
  headers.forEach((name, value) {
    if (!_headers.contains(name)) expect(plain(value), value, reason: name);
  });
  return [
    '${call.method} ${plain(Uri.decodeFull('${call.uri}'))}',
    for (final name in _headers)
      if (headers[name] case final value?) '$name: ${plain(value)}',
    if (agent != null && agent.startsWith('SkyStream/')) 'user-agent: $agent',
    if (call.data != null) plain(jsonEncode(call.data)),
  ].join('\n');
}
