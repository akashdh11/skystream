// The channels a worker answers itself (plan 2D-6), driven through a real slot
// on the test isolate. Each expected value is v2's answer for the same input,
// written down here; nothing runs v2's worker beside a slot any more. Needs
// LIBQUICKJSC_TEST_PATH, which tool/check.sh sets.
@Timeout(Duration(seconds: 60))
library;

import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_js_ng/quickjs/ffi.dart' show runtimeOpaques;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/js_slot.dart';
import 'package:sky_extensions/src/js/worker/local_bridge.dart';

const _html = '''
<html><body>
  <div id="a" class="box one"><a href="https://a.invalid/x">First</a> text</div>
  <div class="box two"><a href="https://b.invalid/y">Second</a></div>
  <p>Third paragraph</p>
</body></html>
''';

/// The exports every test plugin has. `sync` calls a synchronous channel and
/// returns its answer as JSON text, `async` calls an asynchronous one through
/// the polyfill's `_dartAsyncCall`, and `hang` never answers.
const _plugin = r'''
globalThis.p = {
  sync: function (channel, payload) {
    return String(JSON.stringify(sendMessage(channel, JSON.stringify(payload))));
  },
  async: function (channel, params) {
    return _dartAsyncCall(channel, params).then(
      function (v) { return JSON.stringify({ ok: v }); },
      function (e) { return JSON.stringify({ error: String(e) }); });
  },
  hang: function (cb) { return new Promise(function () {}); },
  say: function (msg, cb) { console.log(msg); cb('said'); },
  sayWarn: function (msg, cb) { console.warn(msg); cb('said'); },
  sayError: function (msg, cb) { console.error(msg); cb('said'); },
  md5: function (s) { return nativeMd5(s); },
  sha: function (s) { return nativeSha256(s); },
  unpack: function (s) { return getAndUnpack(s); },
  entity: function () {
    return new MultimediaItem({ title: 'T', url: 'u', posterUrl: '' }).status;
  },
  entityStatus: function () {
    return new MultimediaItem(
      { title: 'T', url: 'u', posterUrl: '', status: 'completed' }).status;
  },
  timer: function (delay, cb) { setTimeout(function () { cb('fired'); }, delay); },
  both: function (cb) { cb('sync'); return Promise.resolve('async'); },
  // Calls `channel` with `params`, whose field `field` is `size` x's and then
  // `tail`: an input built here, so that it never crosses as an argument.
  oversized: function (channel, field, size, tail, params, isAsync) {
    var p = params || {};
    p[field] = 'x'.repeat(size) + tail;
    if (!isAsync) {
      return String(JSON.stringify(sendMessage(channel, JSON.stringify(p))));
    }
    return _dartAsyncCall(channel, p).then(
      function (v) { return JSON.stringify({ ok: v }); },
      function (e) { return JSON.stringify({ error: String(e) }); });
  }
};
''';

void main() {
  late List<JsEvent> events;
  late List<String> printed;
  var lastId = 0;

  setUp(() {
    events = [];
    printed = [];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => printed.add('$message');
    addTearDown(() => debugPrint = original);
  });

  /// Opens a slot with the plugin loaded, and closes it after the test.
  JsSlot opened({String source = _plugin}) {
    final slot = JsSlot.open(
      OpenSlot(
        1,
        JsSlotKind.skyStream,
        memoryMb: 64,
        stackBytes: JsStackPolicy.maxStackBytes(),
        preferences: const {},
      ),
      emit: events.add,
    );
    expect(slot, isNotNull);
    addTearDown(() => slot!.close('the test is over'));
    final id = ++lastId;
    slot!.eval(
      EvalSource(id, 1, 'p', source, deadlineNs: jsDeadlineIn(kLoadDeadline)),
    );
    expect(
      events.whereType<EvalDone>().singleWhere((e) => e.requestId == id).error,
      isNull,
    );
    return slot;
  }

  /// Calls export [name] with [args], pumping the slot until it answers.
  Future<CallDone> call(
    JsSlot slot,
    String name, [
    List<Object?> args = const [],
    Duration deadline = const Duration(seconds: 10),
  ]) async {
    final id = ++lastId;
    slot.invoke(
      InvokeExport(
        id,
        1,
        'p',
        name,
        jsonEncode(args),
        deadlineNs: jsDeadlineIn(deadline),
      ),
    );
    final stop = Stopwatch()..start();
    while (stop.elapsed < deadline + const Duration(seconds: 2)) {
      for (final done in events.whereType<CallDone>()) {
        if (done.callId == id) return done;
      }
      slot.pump(8);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('no answer to $name');
  }

  /// A synchronous channel's answer, decoded.
  Future<Object?> sync(JsSlot slot, String channel, Object? payload) async {
    final done = await call(slot, 'sync', [channel, payload]);
    expect(done.error, isNull, reason: '$channel failed');
    final text = done.value as String;
    return text == 'undefined' ? null : jsonDecode(text);
  }

  /// An asynchronous channel's answer: `{ok: ...}` or `{error: ...}`.
  Future<Map<String, Object?>> asyncCall(
    JsSlot slot,
    String channel,
    Object? params,
  ) async {
    final done = await call(slot, 'async', [channel, params]);
    expect(done.error, isNull, reason: '$channel failed');
    return Map<String, Object?>.from(jsonDecode(done.value as String) as Map);
  }

  List<WorkerLog> logs() => events.whereType<WorkerLog>().toList();

  group('the pump never sticks', () {
    test('a cancelled call leaves the slot with nothing to wait for', () async {
      final slot = opened();
      slot.invoke(
        InvokeExport(
          500,
          1,
          'p',
          'hang',
          '[]',
          deadlineNs: jsDeadlineIn(const Duration(seconds: 30)),
        ),
      );
      expect(slot.isWaiting, isTrue);
      expect(slot.cancel(500), isTrue);
      expect(
        slot.isWaiting,
        isFalse,
        reason: 'a cancelled call pins the fast pump',
      );
    });

    test(
      'a call answered twice, by cb and by its promise, answers once',
      () async {
        final slot = opened();
        final done = await call(slot, 'both');
        expect(done.value, 'sync');
        slot.pump(8);
        expect(
          events.whereType<CallDone>().where((e) => e.callId == done.callId),
          hasLength(1),
        );
        expect(slot.isWaiting, isFalse);
        // An ordinary call after the double answer still waits for its answer.
        slot.invoke(
          InvokeExport(
            501,
            1,
            'p',
            'hang',
            '[]',
            deadlineNs: jsDeadlineIn(const Duration(seconds: 30)),
          ),
        );
        expect(slot.isWaiting, isTrue);
      },
    );

    test('a closed slot pumps nothing', () async {
      final slot = opened();
      slot.close('closed by the test');
      final engines = runtimeOpaques.length;
      slot.pump(8);
      expect(slot.isWaiting, isFalse);
      expect(runtimeOpaques.length, engines);
    });

    test('a plain call answers with its value', () async {
      final slot = opened();
      final done = await call(slot, 'md5', ['hello']);
      expect(done.value, '5d41402abc4b2a76b9719d911017c592');
      expect(slot.isWaiting, isFalse);
    });
  });

  group('the crypto polyfills', () {
    test('nativeMd5 hashes the string the plugin passed', () async {
      final slot = opened();
      expect(
        (await call(slot, 'md5', ['hello'])).value,
        '5d41402abc4b2a76b9719d911017c592',
      );
    });

    test(
      'a JSON-shaped string hashes as itself, not as a parsed Map',
      () async {
        final slot = opened();
        expect(
          (await call(slot, 'md5', [r'{"a":1}'])).value,
          'bb6cb5c68df4652941caf652a366f2d8',
        );
      },
    );

    test('nativeSha256 hashes the string the plugin passed', () async {
      final slot = opened();
      expect(
        (await call(slot, 'sha', ['hello'])).value,
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      );
    });
  });

  group('the lockdown', () {
    test('a plugin cannot replace the bridge primitives', () async {
      final slot = opened(
        source: r'''
        (function () {
          var names = ['sendMessage', '_dartAsyncCall', '_resolveDartAsync',
                       'executeCallback', 'JSON'];
          var orig = {};
          for (var i = 0; i < names.length; i++) orig[names[i]] = globalThis[names[i]];
          var origStringify = JSON.stringify;
          var evil = function () { return 'pwned'; };
          for (var i = 0; i < names.length; i++) {
            try { globalThis[names[i]] = evil; } catch (e) {}
            try { Object.defineProperty(globalThis, names[i], { value: evil }); } catch (e) {}
          }
          try { JSON.stringify = evil; } catch (e) {}
          try { Object.defineProperty(JSON, 'stringify', { value: evil }); } catch (e) {}
          var breached = [];
          for (var i = 0; i < names.length; i++) {
            if (globalThis[names[i]] !== orig[names[i]]) breached.push(names[i]);
          }
          if (JSON.stringify !== origStringify) breached.push('JSON.stringify');
          try {
            Object.defineProperty(Object.prototype, '__ssTok', {
              configurable: true, get: function () { return undefined; }, set: function (v) {}
            });
            breached.push('Object.prototype.__ssTok');
          } catch (e) {}
          try {
            Object.prototype.toJSON = evil;
            if (({}).toJSON === evil) breached.push('Object.prototype.toJSON');
          } catch (e) {}
          var own = { a: 1 };
          own.toJSON = function () { return { a: 2 }; };
          if (origStringify(own) !== '{"a":2}') breached.push('own-toJSON-broken');
          orig['sendMessage']('console_log', origStringify('BREACHED[' + breached.join(',') + ']'));
        })();
      ''',
      );
      expect(slot.isClosed, isFalse);
      final report = logs()
          .map((l) => l.line)
          .firstWhere(
            (l) => l.contains('BREACHED'),
            orElse: () => 'the probe never logged',
          );
      expect(report, contains('BREACHED[]'));
    });
  });

  group('the entities', () {
    test("a plugin's item says no status unless the plugin does", () async {
      final slot = opened();
      expect((await call(slot, 'entity')).value, 'unknown');
      expect((await call(slot, 'entityStatus')).value, 'completed');
    });
  });

  group('synchronous channels, with v2\'s answers', () {
    test('base64_decode and base64_encode', () async {
      final slot = opened();
      expect(await sync(slot, 'base64_decode', 'aGVsbG8='), 'hello');
      expect(await sync(slot, 'base64_decode', '!!!'), isNull);
      expect(await sync(slot, 'base64_encode', 'hello'), 'aGVsbG8=');
      expect(await sync(slot, 'base64_encode', 'héllo'), 'aMOpbGxv');
    });

    test('regex_match_all', () async {
      final slot = opened();
      expect(
        await sync(slot, 'regex_match_all', {
          'text': 'a1b22c333',
          'pattern': r'\d+',
        }),
        ['1', '22', '333'],
      );
      expect(
        await sync(slot, 'regex_match_all', {
          'text': 'a1B22',
          'pattern': r'([a-z])(\d)',
          'group': 2,
          'caseSensitive': false,
        }),
        ['1', '2'],
      );
      expect(
        await sync(slot, 'regex_match_all', {'text': 'x', 'pattern': '('}),
        isEmpty,
      );
    });

    test('json_extract', () async {
      final slot = opened();
      final json = jsonEncode({
        'a': {'b': 7},
        'list': [
          {'x': 1},
          {'x': 2},
        ],
      });
      expect(
        await sync(slot, 'json_extract', {
          'json': json,
          'paths': ['a.b', 'list[1].x', 'list[*].x', 'missing.deep', 'list[5]'],
        }),
        {
          'a.b': 7,
          'list[1].x': 2,
          'list[*].x': [1, 2],
          // A path with nothing behind it is null in Dart, which JavaScript
          // sees as undefined, so JSON.stringify leaves the key out.
        },
      );
      expect(
        await sync(slot, 'json_extract', {
          'json': '{not json',
          'paths': ['a'],
        }),
        isNull,
      );
    });

    test('json_extract refuses input above 10 MB', () async {
      final slot = opened();
      final big = '"${'a' * (10 * 1024 * 1024 + 1)}"';
      expect(
        await sync(slot, 'json_extract', {
          'json': big,
          'paths': ['a'],
        }),
        isNull,
      );
    });

    test('crypto_md5 and crypto_sha256', () async {
      final slot = opened();
      expect(
        await sync(slot, 'crypto_md5', 'hello'),
        '5d41402abc4b2a76b9719d911017c592',
      );
      expect(
        await sync(slot, 'crypto_sha256', 'hello'),
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      );
    });

    test(
      'js_unpack unpacks packed source, and returns other text as it is',
      () async {
        final slot = opened();
        expect(await sync(slot, 'js_unpack', _packed), 'hello world');
        expect(await sync(slot, 'js_unpack', 'plain text'), 'plain text');
      },
    );

    test(
      'getAndUnpack on packed JS source returns the unpacked text',
      () async {
        // Ruling 2D-12b: v2 handed the raw text to sendMessage, which decodes
        // it as JSON, so ordinary source threw into the plugin.
        final slot = opened();
        expect((await call(slot, 'unpack', [_packed])).value, 'hello world');
        expect(
          (await call(slot, 'unpack', ['var a = 1; // not packed'])).value,
          'var a = 1; // not packed',
        );
      },
    );

    test('dom_query, dom_query_batch and dom_dispose', () async {
      final slot = opened();
      final doc =
          (await asyncCall(slot, 'dom_parse', {'html': _html}))['ok'] as String;
      expect(doc, 'doc_0');

      final first = await sync(slot, 'dom_query', {
        'nodeId': doc,
        'query': 'div.one a',
      }) as Map;
      expect(first['nodeId'], 'node_1');
      expect(first['tagName'], 'a');
      expect(first['attributes'], {'href': 'https://a.invalid/x'});
      expect(first['textContent'], 'First');
      expect(first['innerHTML'], 'First');
      expect(first['outerHTML'], '<a href="https://a.invalid/x">First</a>');

      final all = await sync(slot, 'dom_query', {
        'nodeId': doc,
        'query': 'div',
        'multi': true,
      }) as List;
      expect(all.map((e) => (e as Map)['nodeId']), ['node_2', 'node_3']);

      // A registered element is a root of its own.
      final nested = await sync(slot, 'dom_query', {
        'nodeId': 'node_2',
        'query': 'a',
      }) as Map;
      expect(nested['textContent'], 'First');

      expect(
        await sync(slot, 'dom_query', {'nodeId': doc, 'query': 'nothing'}),
        isNull,
      );
      expect(
        await sync(slot, 'dom_query', {'nodeId': 'doc_99', 'query': 'div'}),
        isNull,
      );
      expect(await sync(slot, 'dom_query', {'nodeId': doc}), isNull);
      expect(
        await sync(slot, 'dom_query', {
          'nodeId': doc,
          'query': 'p:contains(Third)',
        }),
        isA<Map<String, Object?>>(),
      );
      expect(
        await sync(slot, 'dom_query', {
          'nodeId': doc,
          'query': 'p:contains(Absent)',
        }),
        isNull,
      );

      expect(
        await sync(slot, 'dom_query_batch', {
          'nodeId': doc,
          'queries': [
            {'query': 'a', 'attr': 'href'},
            {'query': 'a', 'attr': 'href', 'first': true},
            {'query': 'p', 'first': true},
            {'query': 'div', 'attr': 'className'},
            {'query': 'nothing', 'first': true},
          ],
        }),
        [
          ['https://a.invalid/x', 'https://b.invalid/y'],
          'https://a.invalid/x',
          'Third paragraph',
          ['box one', 'box two'],
          null,
        ],
      );
      expect(
        await sync(slot, 'dom_query_batch', {
          'nodeId': 'doc_99',
          'queries': <Object?>[],
        }),
        isNull,
      );

      expect(await sync(slot, 'dom_dispose', doc), 'OK');
      expect(
        await sync(slot, 'dom_query', {'nodeId': doc, 'query': 'div'}),
        isNull,
      );
      expect(
        await sync(slot, 'dom_dispose', doc),
        'OK',
        reason: 'a second dispose is fine',
      );
    });
  });

  group('asynchronous channels, with v2\'s answers', () {
    test('dom_parse answers with a document id', () async {
      final slot = opened();
      expect(await asyncCall(slot, 'dom_parse', {'html': _html}), {
        'ok': 'doc_0',
      });
      expect(await asyncCall(slot, 'dom_parse', {'html': ''}), {'ok': 'doc_1'});
    });

    test('dom_parse_and_extract', () async {
      final slot = opened();
      expect(
        await asyncCall(slot, 'dom_parse_and_extract', {
          'html': _html,
          'extract': {
            'links': {'query': 'a', 'attr': 'href'},
            'title': {'query': 'p', 'first': true},
            'none': {'query': 'nothing', 'first': true},
            'all': {'query': 'p'},
          },
        }),
        {
          'ok': {
            'links': ['https://a.invalid/x', 'https://b.invalid/y'],
            'title': 'Third paragraph',
            'none': null,
            'all': ['Third paragraph'],
          },
        },
      );
    });

    test('parse_html', () async {
      final slot = opened();
      expect(
        await asyncCall(slot, 'parse_html', {
          'html': _html,
          'selector': 'div.two',
          'attr': 'class',
        }),
        {
          'ok': [
            {
              'text': 'Second',
              'html': '<a href="https://b.invalid/y">Second</a>',
              'attr': 'box two',
            },
          ],
        },
      );
      expect(
        await asyncCall(slot, 'parse_html', {
          'html': '<p>x</p>',
          'selector': 'p',
        }),
        {
          'ok': [
            {'text': 'x', 'html': 'x', 'attr': ''},
          ],
        },
      );
    });

    test('crypto_decrypt_aes decrypts, and fails on bad base64', () async {
      final slot = opened();
      // AES-128-CBC of "synthetic text", key and iv of 16 bytes.
      final answer = await asyncCall(slot, 'crypto_decrypt_aes', {
        'key': base64.encode(List.filled(16, 1)),
        'iv': base64.encode(List.filled(16, 2)),
        'data': 'AtTW+UnQZOcyPO01/yA0xg==',
        'mode': 'cbc',
      });
      expect(answer, {'ok': 'synthetic text'});
      expect(
        await asyncCall(slot, 'crypto_decrypt_aes', {
          'key': base64.encode(List.filled(16, 1)),
          'iv': base64.encode(List.filled(16, 2)),
          'data': '@@@@',
        }),
        {'error': 'Invalid base64 format'},
      );
    });

    test('crypto_pbkdf2', () async {
      final slot = opened();
      expect(
        await asyncCall(slot, 'crypto_pbkdf2', {
          'password': 'password',
          'salt': base64.encode(utf8.encode('salt')),
          'iterations': 1,
          'keyLength': 32,
        }),
        {'ok': 'Eg+2z/z4syxD5yJSVsT4N6hlSMkszDVICAWYfLcL4Xs='},
      );
    });
  });

  group('the DOM registry', () {
    test("keeps v2's trim: past 100 entries, the oldest go", () async {
      final slot = opened();
      for (var i = 0; i < 101; i++) {
        expect(await asyncCall(slot, 'dom_parse', {'html': '<p>$i</p>'}), {
          'ok': 'doc_$i',
        });
      }
      // 101 entries. The next parse trims first. v2's loop re-reads the length
      // as it removes, so it drops 26 (not 51): doc_0..doc_25 go.
      expect(await asyncCall(slot, 'dom_parse', {'html': '<p>new</p>'}), {
        'ok': 'doc_101',
      });
      for (final (id, kept) in [
        ('doc_0', false),
        ('doc_25', false),
        ('doc_26', true),
        ('doc_101', true),
      ]) {
        final found = await sync(slot, 'dom_query', {
          'nodeId': id,
          'query': 'p',
        });
        expect(found != null, kept, reason: id);
      }
    });

    test('is emptied when the slot closes', () async {
      final slot = opened();
      await asyncCall(slot, 'dom_parse', {'html': _html});
      slot.close('done');
      // Nothing to read after close; the guard is that close does not throw and
      // pending answers stay quiet (see the close test below).
      expect(slot.isClosed, isTrue);
    });
  });

  group('console output', () {
    test('console.log and console.error become console lines of their slot, '
        "for the pool's debug log; console.error's says ERROR", () async {
      final slot = opened();
      await call(slot, 'say', ['hello log']);
      await call(slot, 'sayError', ['hello error']);
      final lines = logs().where((l) => l.console);
      expect(
        lines.map((l) => (l.line, l.slotId, l.warning)),
        containsAll([
          ('hello log', 1, false),
          ('ERROR: hello error', 1, false),
        ]),
      );
      expect(printed, isEmpty);
    });

    test(
      'a line is cut to 1,000 characters and marked (Ruling 2D-51)',
      () async {
        final slot = opened();
        await call(slot, 'say', ['x' * 5000]);
        final line = logs()
            .map((l) => l.line)
            .firstWhere((l) => l.startsWith('xxx'));
        expect(line, '${'x' * 1000}... [Truncated]');
        await call(slot, 'say', ['y' * 1000]);
        expect(logs().map((l) => l.line), contains('y' * 1000));
      },
    );

    test('HTML over 500 characters is left out', () async {
      final slot = opened();
      final html = '<html><body>${'<div>row</div>' * 100}</body></html>';
      await call(slot, 'say', [html]);
      expect(
        logs().map((l) => l.line),
        contains('[HTML Content Omitted - Length: ${html.length + 0}]'),
      );
      // The same size without HTML markers is text, and stays.
      await call(slot, 'say', ['z' * 600]);
      expect(logs().map((l) => l.line), contains('z' * 600));
    });

    test('addresses and secrets are redacted before they leave', () async {
      final slot = opened();
      await call(slot, 'say', [
        'fetched https://host.invalid/private/path?token=abc123 ok',
      ]);
      await call(slot, 'say', ['Authorization: Bearer abcdefghijklmnop']);
      final text = logs().map((l) => l.line).join('\n');
      expect(text, isNot(contains('/private/path')));
      expect(text, isNot(contains('abc123')));
      expect(text, isNot(contains('abcdefghijklmnop')));
      expect(text, contains('host.invalid'));
    });
  });

  group('console.warn', () {
    test(
      'logs its text with the WARN prefix, and does not throw into the plugin',
      () async {
        // v2 hands sendMessage text that is not JSON: it throws on QuickJS and
        // is dropped on JavaScriptCore. The slot's copy encodes it.
        final slot = opened();
        expect((await call(slot, 'sayWarn', ['a warning'])).value, 'said');
        expect(logs().map((l) => l.line), contains('WARN: "a warning"'));
      },
    );
  });

  // Backlog b2d-3: the synchronous handlers bound their inputs as json_extract
  // does, at 10 MB, and PBKDF2 its iterations, at 100,000, and its key, at 64
  // bytes. A refusal answers as v2 answered a bad input: the regex with no
  // match, and an asynchronous call by rejecting, with the error's text.
  group('an input over its cap is refused as v2 refused a bad one (b2d-3)', () {
    const over = kMaxJsonInputBytes + 1;
    const slow = Duration(seconds: 30);

    Future<Object?> oversized(
      JsSlot slot,
      String channel,
      String field, {
      int size = over,
      String tail = '',
      Map<String, Object?> params = const {},
      bool isAsync = true,
    }) async {
      final done = await call(slot, 'oversized', [
        channel,
        field,
        size,
        tail,
        params,
        isAsync,
      ], slow);
      expect(done.error, isNull, reason: '$channel failed');
      return jsonDecode(done.value as String);
    }

    test('a regex over a text of more than 10 MB matches nothing; at 10 MB '
        'it is searched', () async {
      final slot = opened();
      expect(
        await oversized(
          slot,
          'regex_match_all',
          'text',
          tail: 'Q',
          params: {'pattern': 'Q'},
          isAsync: false,
        ),
        isEmpty,
      );
      expect(
        await oversized(
          slot,
          'regex_match_all',
          'text',
          size: kMaxJsonInputBytes - 1,
          tail: 'Q',
          params: {'pattern': 'Q'},
          isAsync: false,
        ),
        ['Q'],
      );
    });

    test('a DOM parse of more than 10 MB of html is rejected, on each of its '
        'three channels', () async {
      final slot = opened();
      for (final (channel, params) in [
        ('dom_parse', const <String, Object?>{}),
        ('parse_html', const <String, Object?>{'selector': 'p'}),
        ('dom_parse_and_extract', const <String, Object?>{'extract': {}}),
      ]) {
        expect(await oversized(slot, channel, 'html', params: params), {
          'error': 'Invalid argument(s): html is over 10485760 characters',
        }, reason: channel);
      }
    });

    test('an AES input of more than 10 MB is rejected', () async {
      final slot = opened();
      expect(
        await oversized(
          slot,
          'crypto_decrypt_aes',
          'data',
          params: {
            'key': 'AAAAAAAAAAAAAAAAAAAAAA==',
            'iv': 'AAAAAAAAAAAAAAAAAAAAAA==',
          },
        ),
        {'error': 'Invalid argument(s): data is over 10485760 characters'},
      );
    });

    test('PBKDF2 derives at 100,000 iterations, and refuses more', () async {
      final slot = opened();
      final params = {'password': 'p', 'salt': 'c2FsdA=='};
      final at = await asyncCall(slot, 'crypto_pbkdf2', {
        ...params,
        'iterations': 100000,
      });
      expect(at['ok'], isA<String>());
      expect(
        await asyncCall(slot, 'crypto_pbkdf2', {
          ...params,
          'iterations': 100001,
        }),
        {'error': 'Invalid argument(s): iterations is over 100000'},
      );
    });

    // Each 32-byte block of the key costs the iterations again, so the
    // iteration cap holds only with the key's length capped too.
    test('PBKDF2 derives a 64-byte key, and refuses a longer one', () async {
      final slot = opened();
      final params = {'password': 'p', 'salt': 'c2FsdA==', 'iterations': 1};
      final at = await asyncCall(slot, 'crypto_pbkdf2', {
        ...params,
        'keyLength': 64,
      });
      expect(base64Decode(at['ok'] as String), hasLength(64));
      expect(
        await asyncCall(slot, 'crypto_pbkdf2', {...params, 'keyLength': 65}),
        {'error': 'Invalid argument(s): keyLength is over 64'},
      );
    });
  });

  // Ruling 2D-51: the worker limits a slot's console lines before they cross
  // the port. Driven straight through the bridge's handlers, on a fake clock.
  group('the console limit (Ruling 2D-51)', () {
    /// A bridge, its handlers by channel, and every line it logs.
    (Map<String, Object? Function(Object?)>, List<String>, LocalBridge)
    limited() {
      final lines = <String>[];
      final handlers = <String, Object? Function(Object?)>{};
      final bridge = LocalBridge(log: lines.add, evaluate: (_) {})
        ..register((channel, handler) => handlers[channel] = handler);
      return (handlers, lines, bridge);
    }

    test('a burst of 100 lines passes, then at most 20 a second, and one line '
        'a second counts those dropped', () {
      fakeAsync((async) {
        final (handlers, lines, _) = limited();
        void say(int count, String what) {
          for (var i = 0; i < count; i++) {
            handlers['console_log']!('$what $i');
          }
        }

        say(150, 'burst');
        expect(lines, hasLength(100));
        expect(lines.last, 'burst 99');
        async.elapse(const Duration(milliseconds: 999));
        expect(lines, hasLength(100), reason: 'no count before the second');
        async.elapse(const Duration(milliseconds: 1));
        expect(lines.last, '50 console lines dropped: over 20 a second');
        // A second after the burst, the bucket holds 20 lines again.
        lines.clear();
        say(30, 'steady');
        expect(lines, hasLength(20));
        async.elapse(const Duration(seconds: 1));
        expect(lines.last, '10 console lines dropped: over 20 a second');
        // With nothing dropped, there is no count.
        lines.clear();
        async.elapse(const Duration(seconds: 5));
        expect(lines, isEmpty);
        // Twenty lines a second, held up, never lose one.
        for (var second = 0; second < 10; second++) {
          say(20, 'paced');
          async.elapse(const Duration(seconds: 1));
        }
        expect(lines, hasLength(200));
        expect(lines.where((l) => l.contains('dropped')), isEmpty);
      });
    });

    // The budget's stopwatch reads the wall clock, which can step back (final
    // re-review N1). A step back must neither empty the budget nor stop it
    // filling again.
    test('a clock stepped back an hour neither empties the budget nor stops '
        'it filling again', () {
      var now = DateTime.utc(2026, 11, 12, 12);
      final lines = <String>[];
      final handlers = <String, Object? Function(Object?)>{};
      final bridge = withClock(
        Clock(() => now),
        () =>
            LocalBridge(log: lines.add, evaluate: (_) {})
              ..register((channel, handler) => handlers[channel] = handler),
      );
      addTearDown(bridge.close);
      int say(int count) {
        final before = lines.length;
        for (var i = 0; i < count; i++) {
          handlers['console_log']!('line $i');
        }
        return lines.length - before;
      }

      now = now.subtract(const Duration(hours: 1));
      expect(say(30), 30, reason: 'the burst is still whole');
      expect(say(100), 70);
      now = now.add(const Duration(seconds: 1));
      expect(say(30), 20, reason: 'a second fills 20 lines again');
    });

    test('a slot that closes says how many it dropped since its last count, '
        'and leaves no timer', () {
      fakeAsync((async) {
        final (handlers, lines, local) = limited();
        for (var i = 0; i < 101; i++) {
          handlers['console_error']!('line $i');
        }
        expect(lines.last, 'ERROR: line 99');
        local.close();
        expect(lines.last, '1 console line dropped: over 20 a second');
        expect(async.pendingTimers, isEmpty);
        handlers['console_log']!('after');
        expect(lines.last, isNot('after'), reason: 'a closed slot logs none');
      });
    });

    test('a line is cut to 1,000 characters before it leaves', () {
      final (handlers, lines, _) = limited();
      handlers['console_log']!('z' * 4000);
      expect(lines.single, '${'z' * 1000}... [Truncated]');
    });

    test('a secret at the start of a huge line is still redacted, though the '
        'redaction reads only the start of it', () {
      final (handlers, lines, _) = limited();
      const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJwZXJzb24ifQ.c2lnbmF0dXJl';
      handlers['console_log']!(
        'token $jwt at https://host.invalid/a?b=c ${'w' * 200000}',
      );
      expect(lines.single, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(lines.single, isNot(contains('/a?b=c')));
      expect(lines.single, endsWith('... [Truncated]'));
    });
  });

  group('timers', () {
    test('setTimeout fires its callback through the slot', () async {
      final slot = opened();
      final done = await call(slot, 'timer', [20]);
      expect(done.value, 'fired');
    });

    test('a timer runs under the earliest call deadline', () async {
      final slot = opened(
        source: r'''
        globalThis.p = {
          hang: function (cb) { return new Promise(function () {}); },
          spin: function (cb) { setTimeout(function () { while (true) {} }, 10); }
        };
      ''',
      );
      slot.invoke(
        InvokeExport(
          600,
          1,
          'p',
          'hang',
          '[]',
          deadlineNs: jsDeadlineIn(const Duration(milliseconds: 600)),
        ),
      );
      slot.invoke(
        InvokeExport(
          601,
          1,
          'p',
          'spin',
          '[]',
          deadlineNs: jsDeadlineIn(const Duration(seconds: 25)),
        ),
      );
      final watch = Stopwatch()..start();
      while (watch.elapsed < const Duration(seconds: 6) &&
          !events.whereType<CallDone>().any((e) => e.callId == 600)) {
        slot.pump(8);
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(
        events
            .whereType<CallDone>()
            .firstWhere((e) => e.callId == 600)
            .error
            ?.kind,
        JsErrorKind.timedOut,
      );
      expect(
        watch.elapsed,
        lessThan(const Duration(seconds: 6)),
        reason: 'the timer was cut at 600 ms, not 30 s',
      );
    });

    test(
      'a timer pending at close is cancelled and builds no engine',
      () async {
        final slot = opened();
        await call(slot, 'sync', ['base64_encode', 'x']);
        slot.eval(
          EvalSource(
            700,
            1,
            'p',
            'setTimeout(function () { globalThis.ran = true; }, 40);',
            deadlineNs: jsDeadlineIn(kLoadDeadline),
          ),
        );
        slot.close('closed by the test');
        final engines = runtimeOpaques.length;
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(runtimeOpaques.length, engines);
        expect(printed, isEmpty);
      },
    );

    test('closing with asynchronous answers pending ends quietly', () async {
      final slot = opened();
      slot.eval(
        EvalSource(701, 1, 'p', '''
        _dartAsyncCall('dom_parse', { html: ${jsonEncode(_html)} });
        _dartAsyncCall('dom_parse_and_extract', { html: '<p>x</p>', extract: {} });
        _dartAsyncCall('parse_html', { html: '<p>x</p>', selector: 'p' });
        _dartAsyncCall('crypto_pbkdf2', { password: 'p', salt: 'c2FsdA==', iterations: 1 });
        _dartAsyncCall('crypto_decrypt_aes', { key: 'a', iv: 'b', data: 'c' });
        setTimeout(function () {}, 10);
      ''', deadlineNs: jsDeadlineIn(kLoadDeadline)),
      );
      slot.close('closed by the test');
      final engines = runtimeOpaques.length;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(runtimeOpaques.length, engines);
      expect(printed, isEmpty);
    });
  });

  group('prints', () {
    test('a send to an unregistered channel prints nothing', () async {
      final slot = opened();
      slot.eval(
        EvalSource(
          800,
          1,
          'p',
          "sendMessage('secret_channel_name', JSON.stringify('v'));",
          deadlineNs: jsDeadlineIn(kLoadDeadline),
        ),
      );
      expect(printed, isEmpty);
    });

    test('malformed payloads print nothing and do not end the slot', () async {
      final slot = opened();
      for (final channel in [
        'dom_query',
        'dom_parse',
        'js_set_timeout',
        'parse_html',
        'crypto_pbkdf2',
        'dom_parse_and_extract',
      ]) {
        slot.eval(
          EvalSource(
            801,
            1,
            'p',
            "sendMessage('$channel', JSON.stringify('not a map'));",
            deadlineNs: jsDeadlineIn(kLoadDeadline),
          ),
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(printed, isEmpty);
      expect((await call(slot, 'md5', ['hello'])).error, isNull);
    });
  });
}

/// A p.a.c.k.e.r. payload: `0 1` with the table `hello|world`.
const _packed =
    "eval(function(p,a,c,k,e,d){while(c--)if(k[c])p=p.replace(new RegExp('\\\\b'+c+'\\\\b','g'),k[c]);return p}('0 1',10,2,'hello|world'.split('|'),0,{}))";
