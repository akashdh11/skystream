/// The QoE suite's calls to the scenario server (research A 3.8). None of them
/// throws: a read that times out or meets a socket or client error comes back
/// empty and its caller polls again, and a control command that changes
/// nothing when sent twice is sent again. Plain futures, so
/// `test/integration_support/qoe_http_test.dart` pins them against a local
/// server; the suite runs them inside `tester.runAsync`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// The control commands sent again when their answer is lost: a second
/// sending changes nothing the first did not. The others append a window (a
/// stall, a drop, a status, the device offline, a live feed, a trigger), and
/// a lost answer may mean the server applied it, so they go once.
const Set<String> idempotentControls = {
  'reset',
  'host',
  'require',
  'doh',
  'cookie',
  'rate',
  'schedule',
  'live-stop',
  'requests',
  'triggerlog',
  'smoke',
};

/// What a request for one of the server's controls carries: the word of the
/// run (`--dart-define=QOE_WORD=…`), where the server asks for one. On a real
/// phone it does, for every app there reaches it.
const Map<String, String> controlHeaders = {
  if (_word != '') 'X-Qoe-Word': _word,
};
const _word = String.fromEnvironment('QOE_WORD');

/// A control command's answer, with this device's clock (epoch ms) when the
/// command went and when the answer came back.
typedef ControlAnswer = ({Map<String, Object?> body, int sentMs, int backMs});

/// One step of a trigger the scenario server ran (`/_control/triggerlog`):
/// the trigger, the step's name, its time on the server's clock (epoch ms),
/// and what the device said.
typedef TriggerStep = ({String trigger, String step, int atMs, Object? detail});

/// One GET of [uri] within [timeout]; null on a timeout, a socket or client
/// error. Its connection is closed either way, so an answer that never comes
/// leaves nothing open.
Future<http.Response?> getOrNull(
  Uri uri, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final client = http.Client();
  try {
    return await client
        .get(
          uri,
          headers: uri.path.startsWith('/_control/') ? controlHeaders : null,
        )
        .timeout(timeout);
  } on Exception {
    return null;
  } finally {
    client.close();
  }
}

/// [uri]'s text when it answered 200, else empty.
Future<String> fetchText(
  Uri uri, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final response = await getOrNull(uri, timeout: timeout);
  return response != null && response.statusCode == 200 ? response.body : '';
}

/// [uri]'s JSON when it answered 200 with JSON, else null.
Future<Object?> fetchJson(
  Uri uri, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final text = await fetchText(uri, timeout: timeout);
  if (text.isEmpty) return null;
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

/// The scenario server's answer to the control command [uri] names
/// (`…/_control/<command>?…`), or null when none came. A command in
/// [idempotentControls] is sent up to [tries] times; any other once. [now] is
/// this device's clock, in epoch ms.
Future<ControlAnswer?> sendControl(
  Uri uri, {
  int tries = 3,
  Duration timeout = const Duration(seconds: 5),
  int Function()? now,
}) async {
  final clock = now ?? () => DateTime.now().millisecondsSinceEpoch;
  final command = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
  final sends = idempotentControls.contains(command) ? tries : 1;
  for (var i = 0; i < sends; i++) {
    final sentMs = clock();
    final response = await getOrNull(uri, timeout: timeout);
    final backMs = clock();
    if (response == null) continue;
    Object? body;
    try {
      body = jsonDecode(response.body);
    } on FormatException {
      body = null;
    }
    return (
      body: body is Map<String, Object?> ? body : <String, Object?>{},
      sentMs: sentMs,
      backMs: backMs,
    );
  }
  return null;
}

/// The steps of a `/_control/triggerlog` answer (`{"steps": [{"trigger",
/// "step", "atMs", "detail"}…]}`), in the server's order. A step without a
/// name or a time is left out; anything else has none.
List<TriggerStep> triggerStepsOf(Object? body) {
  final steps = body is Map ? body['steps'] : null;
  if (steps is! List) return const [];
  return [
    for (final s in steps)
      if (s is Map && s['step'] is String && s['atMs'] is num)
        (
          trigger: '${s['trigger'] ?? ''}',
          step: s['step'] as String,
          atMs: (s['atMs'] as num).round(),
          detail: s['detail'],
        ),
  ];
}

/// Whether [steps] brought the app or the network back: a `return` step whose
/// command answered 0 (`detail.rc`), or one the app made itself.
bool triggerReturned(List<TriggerStep> steps) {
  for (final s in steps) {
    if (s.step != 'return') continue;
    if (s.detail case {'rc': final Object? rc} when rc != 0) return false;
    return true;
  }
  return false;
}

/// When a trigger's own drop of the source's server began, on the server's
/// clock, and how long it lasted: its `drop` step (`detail.secs`). Null for
/// a trigger without one.
({int atMs, int ms})? triggerDrop(List<TriggerStep> steps) {
  for (final s in steps) {
    if (s.detail case {'secs': final num secs} when s.step == 'drop') {
      return (atMs: s.atMs, ms: (secs * 1000).round());
    }
  }
  return null;
}

/// What the device said through [steps], on one line for a failure: each
/// step's name and what it carried, a command's as its exit code and output,
/// a failed run's as why, with its lines joined and cut at 200 characters.
String describeSteps(List<TriggerStep> steps) {
  if (steps.isEmpty) return 'no steps';
  String said(Object? detail) {
    final text = switch (detail) {
      final String text => text,
      {'rc': final Object? rc, 'out': final Object? out} =>
        '$out'.trim().isEmpty ? 'exit $rc' : 'exit $rc: $out',
      {'ok': false, 'why': final Object? why} => '$why',
      {'ok': true} => 'ok',
      _ => jsonEncode(detail),
    };
    final line = text
        .trim()
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .join(' / ');
    return line.length > 200 ? '${line.substring(0, 200)}…' : line;
  }

  return [
    for (final s in steps)
      switch (s.detail == null ? '' : said(s.detail)) {
        '' => s.step,
        final text => '${s.step}: $text',
      },
  ].join('; ');
}
