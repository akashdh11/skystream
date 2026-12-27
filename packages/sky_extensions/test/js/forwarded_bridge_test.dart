// The worker side of the channels a slot forwards to the main isolate (plan
// 2D-7), driven through a real slot on the test isolate. The test plays the
// main side: it reads each BridgeCall the slot emits and answers it with a
// BridgeReply. main_bridge_test.dart runs the two sides together on a real
// worker isolate. Needs LIBQUICKJSC_TEST_PATH, which tool/check.sh sets.
@Timeout(Duration(seconds: 60))
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_js_ng/quickjs/ffi.dart' show runtimeOpaques;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/forwarded_bridge.dart'
    show debugOnBodyDecoded;
import 'package:sky_extensions/src/js/worker/js_slot.dart';

/// `send` sends a payload on a channel with `sendMessage` and gives back what
/// it answered at once, as JSON text; `ask` waits for an answer through
/// `_dartAsyncCall`, `{ok: …}` or `{error: …}`. The token in a payload is
/// whatever the test puts there: the slot cannot check it (Ruling 2D-22).
const _plugin = r'''
globalThis.p = {
  send: function (channel, payload) {
    return String(JSON.stringify(sendMessage(channel, JSON.stringify(payload))));
  },
  ask: function (channel, params) {
    return _dartAsyncCall(channel, params).then(
      function (v) { return JSON.stringify({ ok: v }); },
      function (e) { return JSON.stringify({ error: String(e) }); });
  },
  raw: function (channel, text) {
    return String(JSON.stringify(sendMessage(channel, text)));
  },
  fetch: function () {
    return http_get('https://a.test/page', { 'X-A': '1' }).then(function (r) {
      return JSON.stringify(r);
    });
  },
  fetchAll: function () {
    return http_parallel([{ url: 'https://a.test/1' }, { url: 'https://a.test/2' }])
      .then(function (rs) { return JSON.stringify(rs); });
  },
  captcha: function () {
    return solveCaptcha('site-key', 'https://a.test/page');
  }
};
''';

const _token = 'the-slot-cannot-check-this';

void main() {
  late List<JsEvent> events;
  late List<String> printed;
  late JsSlot slot;
  var lastId = 0;
  var lastBridgeId = 0;

  setUp(() {
    events = [];
    printed = [];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => printed.add('$message');
    addTearDown(() => debugPrint = original);
  });

  /// Opens a slot with [preferences] and the plugin loaded, and closes it
  /// after the test.
  JsSlot opened({Map<String, String> preferences = const {}}) {
    final opened = JsSlot.open(
      OpenSlot(
        7,
        JsSlotKind.skyStream,
        memoryMb: 64,
        stackBytes: JsStackPolicy.maxStackBytes(),
        preferences: preferences,
      ),
      emit: events.add,
      nextBridgeId: () => ++lastBridgeId,
    );
    expect(opened, isNotNull);
    addTearDown(() => opened!.close('the test is over'));
    final id = ++lastId;
    opened!.eval(
      EvalSource(id, 7, 'p', _plugin, deadlineNs: jsDeadlineIn(kLoadDeadline)),
    );
    expect(
      events.whereType<EvalDone>().singleWhere((e) => e.requestId == id).error,
      isNull,
    );
    return opened;
  }

  /// Starts export [name] with [args]; [answered] pumps it to its answer.
  int start(String name, [List<Object?> args = const []]) {
    final id = ++lastId;
    slot.invoke(
      InvokeExport(
        id,
        7,
        'p',
        name,
        jsonEncode(args),
        deadlineNs: jsDeadlineIn(const Duration(seconds: 10)),
      ),
    );
    return id;
  }

  Future<CallDone> answered(int callId) async {
    final stop = Stopwatch()..start();
    while (stop.elapsed < const Duration(seconds: 12)) {
      for (final done in events.whereType<CallDone>()) {
        if (done.callId == callId) return done;
      }
      slot.pump(8);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('call $callId never answered');
  }

  Future<Object?> call(String name, [List<Object?> args = const []]) async {
    final done = await answered(start(name, args));
    expect(done.error, isNull, reason: '$name failed: ${done.error?.message}');
    return done.value;
  }

  List<BridgeCall> calls() => events.whereType<BridgeCall>().toList();

  BridgeCall lastCall() => calls().last;

  /// A synchronous channel's answer, decoded.
  Future<Object?> send(String channel, Map<String, Object?> payload) async {
    final text = await call('send', [channel, payload]) as String?;
    return text == null || text == 'undefined' ? null : jsonDecode(text);
  }

  group('forwarding', () {
    test('each channel goes to the main side as a BridgeCall of its slot, '
        'with the payload as the plugin sent it', () async {
      slot = opened();
      final payloads = <String, Map<String, Object?>>{
        'http_request': {'id': 'a1', 'url': 'https://a.test/', 'n': 1},
        'http_parallel': {'id': 'a2', 'requests': <Object?>[]},
        'get_storage': {'id': 'a3', 'key': 'k', kBridgeTokenField: _token},
        'set_storage': {'key': 'k', 'value': 'v', kBridgeTokenField: _token},
        'set_preference': {'key': 'k', 'value': 'v'},
        'get_preference': {'id': 'a6', 'key': 'k', kBridgeTokenField: _token},
        'solve_captcha': {'id': 'a7', 'siteKey': 's', 'url': ''},
      };
      for (final MapEntry(key: channel, :value) in payloads.entries) {
        expect(await send(channel, value), isNull, reason: channel);
        final call = lastCall();
        expect(call.channel, channel);
        expect(call.slotId, 7);
        expect(call.payload, value, reason: channel);
      }
      // Ids are the worker's, one per call.
      expect(calls().map((c) => c.bridgeId).toSet(), hasLength(7));
      expect(printed, isEmpty);
    });

    test('the polyfill and its helpers reach the main side with their '
        "payloads, v2's shapes", () async {
      slot = opened();
      start('fetch');
      start('fetchAll');
      start('captcha');
      final [fetch, all, captcha] = calls();
      expect(fetch.channel, 'http_request');
      expect(fetch.payload, {
        'id': isA<String>(),
        'method': 'GET',
        'url': 'https://a.test/page',
        'headers': {'X-A': '1'},
        'body': null,
      });
      expect(all.channel, 'http_parallel');
      expect(all.payload['requests'], [
        {'url': 'https://a.test/1'},
        {'url': 'https://a.test/2'},
      ]);
      expect(captcha.channel, 'solve_captcha');
      expect(captcha.payload, {
        'id': isA<String>(),
        'siteKey': 'site-key',
        'url': 'https://a.test/page',
      });
    });

    test('a payload that is not an object is dropped, and nothing is '
        'printed', () async {
      slot = opened();
      expect(await call('raw', ['http_request', '"just text"']), 'undefined');
      expect(await call('raw', ['get_preference', '[1, 2]']), 'undefined');
      expect(calls(), isEmpty);
      expect(printed, isEmpty);
    });
  });

  group('answers', () {
    test('a reply resolves the plugin\'s promise with its value', () async {
      slot = opened();
      final id = start('ask', [
        'get_storage',
        {'key': 'k', kBridgeTokenField: _token},
      ]);
      expect(
        slot.reply(BridgeReply(lastCall().bridgeId, value: 'stored')),
        isTrue,
      );
      expect(jsonDecode((await answered(id)).value! as String), {
        'ok': 'stored',
      });
    });

    test('a reply with an error rejects it', () async {
      slot = opened();
      final id = start('ask', [
        'solve_captcha',
        {'siteKey': 's', 'url': ''},
      ]);
      slot.reply(BridgeReply(lastCall().bridgeId, error: 'No token'));
      expect(jsonDecode((await answered(id)).value! as String), {
        'error': 'No token',
      });
    });

    test("an http_request's body comes as bytes, is decoded here as v2 decoded "
        "it, and lands where v2's body was", () async {
      slot = opened();
      final id = start('fetch');
      final bridgeId = lastCall().bridgeId;
      // A malformed byte becomes U+FFFD, as dio's plain transform did.
      final bytes = [...utf8.encode('café — '), 0xFF, ...utf8.encode('ok')];
      final reply = BridgeReply(
        bridgeId,
        value: const {
          'code': 200,
          'statusCode': 200,
          'status': 200,
          'body': '',
          'headers': {'content-type': 'text/html'},
          'finalUrl': 'https://a.test/page',
        },
        bytes: TransferableTypedData.fromList([Uint8List.fromList(bytes)]),
      );
      final sizes = <int>[];
      debugOnBodyDecoded = sizes.add;
      addTearDown(() => debugOnBodyDecoded = null);
      expect(slot.reply(reply), isTrue);
      final text = (await answered(id)).value! as String;
      // Key order is part of what the plugin sees: it is v2's.
      expect(
        text,
        startsWith('{"code":200,"statusCode":200,"status":200,"body"'),
      );
      expect(jsonDecode(text), {
        'code': 200,
        'statusCode': 200,
        'status': 200,
        'body': 'café — �ok',
        'headers': {'content-type': 'text/html'},
        'finalUrl': 'https://a.test/page',
      });
      expect(sizes, [bytes.length]);
    });

    test('a failed http_request resolves as given, with no bytes', () async {
      slot = opened();
      final id = start('fetch');
      final failure = {
        'code': 0,
        'statusCode': 0,
        'status': 0,
        'body': '',
        'error': 'ExtensionHttpException: refused',
      };
      slot.reply(BridgeReply(lastCall().bridgeId, value: failure));
      expect(jsonDecode((await answered(id)).value! as String), failure);
    });

    test("http_parallel's bodies are each decoded in place", () async {
      slot = opened();
      final id = start('fetchAll');
      TransferableTypedData bytesOf(String text) =>
          TransferableTypedData.fromList([
            Uint8List.fromList(utf8.encode(text)),
          ]);
      slot.reply(
        BridgeReply(
          lastCall().bridgeId,
          value: [
            {'code': 200, 'body': bytesOf('one'), 'finalUrl': 'u1'},
            const {'code': 0, 'body': '', 'error': 'refused'},
          ],
        ),
      );
      expect(jsonDecode((await answered(id)).value! as String), [
        {'code': 200, 'body': 'one', 'finalUrl': 'u1'},
        {'code': 0, 'body': '', 'error': 'refused'},
      ]);
    });

    test('a reply is claimed once, and only by the slot that is '
        'waiting for it', () async {
      slot = opened();
      final id = start('ask', [
        'get_storage',
        {'key': 'k', kBridgeTokenField: _token},
      ]);
      final bridgeId = lastCall().bridgeId;
      expect(slot.reply(const BridgeReply(999, value: 'x')), isFalse);
      expect(slot.reply(BridgeReply(bridgeId, value: 'first')), isTrue);
      expect(slot.reply(BridgeReply(bridgeId, value: 'second')), isFalse);
      expect(jsonDecode((await answered(id)).value! as String), {
        'ok': 'first',
      });
      // A write waits for nothing, so no reply is ever claimed for it.
      await send('set_storage', {'key': 'k', 'value': 'v', 'id': 'w'});
      expect(slot.reply(BridgeReply(lastCall().bridgeId)), isFalse);
    });

    test('once the slot closes, a reply is dropped, and no runtime is built '
        'for it', () async {
      slot = opened();
      start('ask', [
        'get_storage',
        {'key': 'k', kBridgeTokenField: _token},
      ]);
      final bridgeId = lastCall().bridgeId;
      final before = runtimeOpaques.length;
      slot.close('the slot was closed');
      expect(slot.reply(BridgeReply(bridgeId, value: 'late')), isFalse);
      expect(runtimeOpaques.length, lessThanOrEqualTo(before));
      expect(printed, isEmpty);
    });
  });

  group('preferences (Rulings 2D-12a and 2D-22)', () {
    test('getPreference answers from the snapshot at once, with a '
        'token', () async {
      slot = opened(preferences: {'quality': '1080p'});
      expect(
        await send('get_preference', {
          'key': 'quality',
          kBridgeTokenField: _token,
        }),
        '1080p',
      );
      expect(
        await send('get_preference', {
          'key': 'missing',
          kBridgeTokenField: _token,
        }),
        isNull,
      );
      // Answered here: nothing goes to the main side.
      expect(calls(), isEmpty);
    });

    test('without a token, or with an empty one or one that is not text, it '
        'answers nothing', () async {
      slot = opened(preferences: {'quality': '1080p'});
      for (final token in <Object?>[null, '', 5]) {
        final payload = <String, Object?>{'key': 'quality'};
        if (token != null) payload[kBridgeTokenField] = token;
        expect(await send('get_preference', payload), isNull, reason: '$token');
      }
      expect(
        await send('get_preference', {'key': 5, kBridgeTokenField: _token}),
        isNull,
        reason: 'a key that is not text',
      );
    });

    test(
      'the async form is forwarded, and answered by the main side',
      () async {
        slot = opened(preferences: {'quality': 'from the snapshot'});
        final id = start('ask', [
          'get_preference',
          {'key': 'quality', kBridgeTokenField: _token},
        ]);
        expect(lastCall().channel, 'get_preference');
        slot.reply(BridgeReply(lastCall().bridgeId, value: 'from the store'));
        expect(jsonDecode((await answered(id)).value! as String), {
          'ok': 'from the store',
        });
      },
    );

    test('setPreference with a token changes the snapshot at once, as v2 '
        'stored values, and is forwarded', () async {
      slot = opened(preferences: {'gone': 'x'});
      final cases = <(Object?, String?)>[
        ('text', 'text'),
        (42, '42'),
        (true, 'true'),
        ({'a': 1}, '{"a":1}'),
        (['b'], '["b"]'),
        (null, null),
      ];
      for (final (value, stored) in cases) {
        await send('set_preference', {
          'key': 'k',
          'value': value,
          kBridgeTokenField: _token,
        });
        expect(lastCall().channel, 'set_preference');
        expect(lastCall().payload['value'], value);
        expect(slot.preferences['k'], stored, reason: '$value');
        expect(
          await send('get_preference', {'key': 'k', kBridgeTokenField: _token}),
          stored,
        );
      }
      await send('set_preference', {'key': 'gone', kBridgeTokenField: _token});
      expect(slot.preferences.containsKey('gone'), isFalse);
    });

    test('setPreference without a token leaves the snapshot, and is still '
        'forwarded for the main side to refuse', () async {
      slot = opened(preferences: {'k': 'kept'});
      await send('set_preference', {'key': 'k', 'value': 'changed'});
      expect(slot.preferences['k'], 'kept');
      expect(lastCall().channel, 'set_preference');
      await send('set_preference', {
        'key': 5,
        'value': 'v',
        kBridgeTokenField: _token,
      });
      expect(slot.preferences, {'k': 'kept'});
    });
  });
}
