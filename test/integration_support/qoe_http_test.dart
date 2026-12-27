import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/player/qoe_http.dart';

/// How long a call here waits for an answer: long enough for one on this
/// machine, short enough that the unanswered ones keep the test quick.
const _wait = Duration(milliseconds: 400);

/// A scenario server on a free local port. It answers the n-th request (from
/// 1) with [body] when [answers] says so, and holds the others unanswered;
/// [seen] lists every path it was asked for.
Future<({HttpServer server, List<String> seen})> _server(
  bool Function(int n) answers, {
  Object body = const {'ok': true, 'epochMs': 1760000000000},
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final seen = <String>[];
  server.listen((request) {
    seen.add(request.uri.path);
    if (!answers(seen.length)) return;
    request.response
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    unawaited(request.response.close());
  });
  addTearDown(() => server.close(force: true));
  return (server: server, seen: seen);
}

Uri _at(HttpServer server, String path) =>
    Uri.parse('http://127.0.0.1:${server.port}/$path');

void main() {
  group('reads', () {
    test('one never answered comes back empty instead of throwing', () async {
      final s = await _server((_) => false);
      expect(
        await fetchText(_at(s.server, 'live/index.m3u8'), timeout: _wait),
        '',
      );
      expect(
        await fetchJson(_at(s.server, '_control/requests'), timeout: _wait),
        isNull,
      );
      expect(s.seen, ['/live/index.m3u8', '/_control/requests']);
    });

    test('one from a server that is gone comes back empty', () async {
      final gone = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final uri = _at(gone, 'live/index.m3u8');
      await gone.close(force: true);
      expect(await fetchText(uri, timeout: _wait), '');
      expect(await getOrNull(uri, timeout: _wait), isNull);
    });

    test('JSON comes back decoded, anything else as nothing', () async {
      final list = await _server(
        (_) => true,
        body: [
          {'t': 1, 'path': '/hls/master.m3u8'},
        ],
      );
      expect(
        await fetchJson(_at(list.server, '_control/requests'), timeout: _wait),
        [
          {'t': 1, 'path': '/hls/master.m3u8'},
        ],
      );
      final text = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => text.close(force: true));
      text.listen((request) {
        request.response.write('#EXTM3U');
        unawaited(request.response.close());
      });
      expect(
        await fetchText(_at(text, 'live/index.m3u8'), timeout: _wait),
        '#EXTM3U',
      );
      expect(
        await fetchJson(_at(text, 'live/index.m3u8'), timeout: _wait),
        isNull,
      );
    });
  });

  group('control commands', () {
    test('one that changes nothing when sent twice is sent again', () async {
      final s = await _server((n) => n == 3);
      final answer = await sendControl(
        _at(s.server, '_control/reset?kbps=0'),
        timeout: _wait,
      );
      expect(answer?.body, {'ok': true, 'epochMs': 1760000000000});
      expect(s.seen, ['/_control/reset', '/_control/reset', '/_control/reset']);
    });

    test("a row's host settings are sent again as reset is", () async {
      for (final command in ['host', 'require', 'cookie']) {
        final s = await _server((n) => n == 3);
        await sendControl(
          _at(s.server, '_control/$command?x=1'),
          timeout: _wait,
        );
        expect(s.seen, List.filled(3, '/_control/$command'), reason: command);
      }
    });

    test('and given up on after three tries', () async {
      final s = await _server((_) => false);
      expect(
        await sendControl(
          _at(s.server, '_control/requests?since=0'),
          timeout: _wait,
        ),
        isNull,
      );
      expect(s.seen, hasLength(3));
    });

    test('one that appends a window is sent once', () async {
      // A lost answer may mean the server applied it: a second drop would
      // make the outage longer than the row says.
      for (final command in [
        'stall',
        'drop',
        'status',
        'offline',
        'live',
        'trigger',
      ]) {
        final s = await _server((n) => n == 2);
        expect(
          await sendControl(
            _at(s.server, '_control/$command?secs=20'),
            timeout: _wait,
          ),
          isNull,
          reason: command,
        );
        expect(s.seen, ['/_control/$command'], reason: command);
      }
    });

    test("the answer keeps this device's clock either side of it", () async {
      final s = await _server((_) => true);
      final ticks = [1000, 1300].iterator;
      final answer = await sendControl(
        _at(s.server, '_control/rate?kbps=8000'),
        timeout: _wait,
        now: () => (ticks..moveNext()).current,
      );
      expect(answer?.sentMs, 1000);
      expect(answer?.backMs, 1300);
    });
  });

  group('the trigger log', () {
    // As the scenario server logs a Home and back on the phone emulator.
    final answer = {
      'steps': [
        {
          'trigger': 'home',
          'step': 'state',
          'atMs': 1760000000995,
          'detail': {'label': 'before', 'pid': 14415},
        },
        {
          'trigger': 'home',
          'step': 'leave',
          'atMs': 1760000002000,
          'detail': {
            'cmd': 'adb -s emulator-5554 shell input keyevent KEYCODE_HOME',
            'rc': 0,
            'out': '',
            'ms': 180,
          },
        },
        {
          'trigger': 'home',
          'step': 'state',
          'atMs': 1760000004300,
          'detail': {'label': 'away', 'pid': 14415, 'pinned': false},
        },
        {
          'trigger': 'home',
          'step': 'return',
          'atMs': 1760000022000,
          'detail': {
            'cmd': 'adb -s emulator-5554 shell am start -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity',
            'rc': 0,
            'out':
                'Starting: Intent { cmp=dev.akash.skystream.preview/dev.akash.skystream.MainActivity }\n'
                'Warning: Activity not started, its current task has been brought to the front',
            'ms': 240,
          },
        },
        {
          'trigger': 'home',
          'step': 'done',
          'atMs': 1760000026000,
          'detail': {'ok': true},
        },
      ],
    };

    test('its steps, as the server listed them', () {
      final steps = triggerStepsOf(answer);
      expect(
        [for (final s in steps) s.step],
        ['state', 'leave', 'state', 'return', 'done'],
      );
      expect(steps.first.trigger, 'home');
      expect(steps[2].atMs, 1760000004300);
      expect(steps[2].detail, {'label': 'away', 'pid': 14415, 'pinned': false});
    });

    test('anything else has none', () {
      expect(triggerStepsOf(null), isEmpty);
      expect(triggerStepsOf(const [1, 2]), isEmpty);
      expect(
        triggerStepsOf(const {
          'steps': [
            {'step': 3, 'atMs': 1},
            {'step': 'leave'},
          ],
        }),
        isEmpty,
      );
    });

    TriggerStep step(String name, Object? detail) =>
        (trigger: 'home', step: name, atMs: 1, detail: detail);

    test('it came back when the return answered 0, or the app made it', () {
      expect(triggerReturned(triggerStepsOf(answer)), isTrue);
      expect(
        triggerReturned([
          step('return', {'by': 'app'}),
        ]),
        isTrue,
      );
      expect(
        triggerReturned([
          step('return', {'rc': 1, 'out': 'Error: Activity not started'}),
          step('done', {'ok': false, 'why': 'return …: Error'}),
        ]),
        isFalse,
      );
      expect(
        triggerReturned([
          step('return', {'rc': null, 'out': 'TimeoutExpired: …'}),
        ]),
        isFalse,
      );
      expect(
        triggerReturned([
          step('leave', {'rc': 0, 'out': ''}),
          step('done', {'ok': true}),
        ]),
        isFalse,
      );
    });

    test("a trigger's own drop of the server says when and how long", () {
      final steps = triggerStepsOf({
        'steps': [
          {
            'trigger': 'pip-drop',
            'step': 'leave',
            'atMs': 1000,
            'detail': {'by': 'app'},
          },
          {
            'trigger': 'pip-drop',
            'step': 'drop',
            'atMs': 1004,
            'detail': {'secs': 90.0},
          },
        ],
      });
      expect(triggerDrop(steps), (atMs: 1004, ms: 90000));
      expect(triggerDrop(triggerStepsOf(answer)), isNull);
    });

    test('what the device said, on one line', () {
      expect(
        describeSteps([
          step('leave', {
            'cmd': 'adb shell input keyevent KEYCODE_HOME',
            'rc': 0,
            'out': '',
          }),
          step('state', {'label': 'away', 'pid': 14415}),
          step('return', {
            'cmd': 'adb shell am start -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity',
            'rc': 1,
            'out': 'Error: Activity not started\nunable to resolve Intent',
          }),
          step('done', {
            'ok': false,
            'why': 'return adb …: Error: Activity not started',
          }),
        ]),
        'leave: exit 0; state: {"label":"away","pid":14415}; '
        'return: exit 1: Error: Activity not started / unable to resolve Intent; '
        'done: return adb …: Error: Activity not started',
      );
      expect(
        describeSteps([
          step('done', {'ok': true}),
        ]),
        'done: ok',
      );
      expect(
        describeSteps([step('return', 'x' * 500)]),
        'return: ${'x' * 200}…',
      );
      expect(describeSteps(const []), 'no steps');
    });
  });
}
