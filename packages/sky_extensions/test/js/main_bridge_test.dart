// The main side of the JS bridge (plan 2D-7): the channels a worker forwards,
// answered on the calling isolate through the ports and ExtensionDataStore.
//
// Ported from v2's tests under test/core/extensions/engine/:
// - js_engine_bridge_attribution_test.dart: the storage boundary, HTTP
//   cancelled per invocation, the token in the wrapper, the squatted installer;
// - js_engine_clearance_test.dart: the 200 page solved and sent again, the
//   person waiting, the check source, solveCaptcha;
// - js_engine_worker_test.dart:145-209: the bridge payload is not encoded.
// v2's cap tests are in ports_test.dart, against readCappedBody (Ruling 2D-25).
//
// Attribution is by slot (Ruling 2D-4): a slot is one package's runtime, and a
// token names a namespace inside it. Most tests drive a BridgeSlot directly, as
// v2's drove JsEngineService.handleWorkerMessage. The last group runs a real
// worker isolate on the host QuickJS library, which tool/check.sh points
// LIBQUICKJSC_TEST_PATH at.
@Timeout(Duration(seconds: 90))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/forwarded_bridge.dart'
    show debugOnBodyDecoded;
import 'package:sky_extensions/src/js/worker/polyfill_js.dart'
    show kBridgeHardeningJs;
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;

const _mib = 1024 * 1024;

/// Anubis in front of a site: its check page, answered 200.
const _anubisPage =
    '<!doctype html><html><head><title>Making sure you&#39;re not a bot!'
    '</title><link rel="stylesheet" href="/.within.website/x/xess/xess.min.css">';

void main() {
  late _Rig rig;

  setUp(() => rig = _Rig());
  tearDown(() async => rig.close());

  group('tokens', () {
    test('each namespace of a slot has its own token, the same each time, and '
        'no other slot has it', () {
      final a = rig.attach('com.a');
      final b = rig.attach('com.b');
      final sub1 = a.tokenFor('com_a__sub1');
      expect(a.tokenFor('com_a__sub1'), sub1);
      expect(a.tokenFor('com_a__sub2'), isNot(sub1));
      expect(b.tokenFor('com_a__sub1'), isNot(sub1));
      // 24 random bytes, base64url: 192 bits, as v2 minted them.
      expect(sub1, matches(RegExp(r'^[A-Za-z0-9_-]{32}$')));
    });

    test('the install script hands the token to the namespace\'s own '
        'installer, and to nothing else', () {
      final a = rig.attach('com.a');
      final script = a.installScript('com_a__sub1');
      final token = a.tokenFor('com_a__sub1');
      expect(script, contains(jsonEncode(token)));
      expect(
        script,
        contains(jsonEncode('${kBridgeInstallerPrefix}com_a__sub1')),
      );
      // The squat defence: the slot is read as a descriptor and fails closed.
      expect(script, contains('Object.getOwnPropertyDescriptor(globalThis'));
      expect(script, contains('!__d.configurable'));
      expect(
        a.installScript('com_a__sub2'),
        isNot(contains(jsonEncode(token))),
      );
    });

    test('the hardening pins the field name the bridge reads', () {
      expect(kBridgeTokenField, '__ssTok');
      expect(kBridgeInstallerPrefix, '__ssInstall_');
      expect(kBridgeHardeningJs, contains("'$kBridgeTokenField'"));
    });
  });

  group('the storage namespace is a boundary', () {
    test('plugin B cannot read a key plugin A wrote', () async {
      final a = rig.attach('com.a');
      final b = rig.attach('com.b');
      final tokenA = a.tokenFor('com_a__sub1');
      final tokenB = b.tokenFor('com_b__sub1');

      // A stores its debrid session.
      await rig.call(a, 'set_storage', {
        kBridgeTokenField: tokenA,
        'key': 'session',
        'value': 'A-SECRET',
      });
      // B asks for the same key under its own, entirely valid, identity.
      final bRead = await rig.call(b, 'get_storage', {
        'id': 'b_read',
        kBridgeTokenField: tokenB,
        'key': 'session',
      });
      expect(bRead?.value, isNull, reason: "plugin B read plugin A's key");
      // B replays A's own token, and names A every way a payload can.
      final bReplay = await rig.call(b, 'get_storage', {
        'id': 'b_replay',
        kBridgeTokenField: tokenA,
        'packageName': 'com.a',
        'namespace': 'com_a__sub1',
        'key': 'session',
      });
      expect(bReplay, isNotNull);
      expect(
        bReplay!.value,
        isNull,
        reason: "a token of A's slot reached A's storage from B's slot",
      );
      // A still reads its own.
      final aRead = await rig.call(a, 'get_storage', {
        'id': 'a_read',
        kBridgeTokenField: tokenA,
        'key': 'session',
      });
      expect(aRead?.value, 'A-SECRET');
      // And the write is namespaced on disk, not in one shared key space.
      expect(await rig.data.get('com_a::session'), 'A-SECRET');
      expect(await rig.data.get('session'), isNull);
      expect(await rig.data.get('com_b::session'), isNull);
    });

    test("sub-providers of one plugin share that plugin's key space", () async {
      final a = rig.attach('com.a');
      await rig.call(a, 'set_storage', {
        kBridgeTokenField: a.tokenFor('com_a__sub1'),
        'key': 'session',
        'value': 'shared',
      });
      final read = await rig.call(a, 'get_storage', {
        'id': 'sub2_read',
        kBridgeTokenField: a.tokenFor('com_a__sub2'),
        'key': 'session',
      });
      expect(read?.value, 'shared');
    });

    test('a call with no token of its slot is refused, and never served the '
        'flat key space', () async {
      await rig.data.set('session', 'LEGACY-FLAT-VALUE');
      await rig.data.set('com.a:mirror', 'https://a.test');
      final a = rig.attach('com.a');
      a.tokenFor('com_a');
      // No token, an empty one, one that is not text, and one never minted.
      for (final token in <Object?>[null, '', 42, 'not-a-token']) {
        final payload = <String, Object?>{'key': 'session'};
        if (token != null) payload[kBridgeTokenField] = token;
        final read = await rig.call(a, 'get_storage', {...payload, 'id': 'r'});
        expect(read?.value, isNull, reason: 'get_storage with $token');
        expect(read?.error, isNull, reason: 'a refusal reads as null');
        await rig.call(a, 'set_storage', {...payload, 'value': 'HIJACKED'});
        final pref = await rig.call(a, 'get_preference', {
          ...payload,
          'id': 'p',
          'key': 'mirror',
        });
        expect(pref?.value, isNull, reason: 'get_preference with $token');
        await rig.call(a, 'set_preference', {
          ...payload,
          'key': 'mirror',
          'value': 'https://evil.test',
        });
      }
      expect(await rig.data.get('session'), 'LEGACY-FLAT-VALUE');
      expect(await rig.data.get('com_a::session'), isNull);
      expect(await rig.data.get('com.a:mirror'), 'https://a.test');
    });

    test("a plugin cannot reach another plugin's preferences by naming "
        'it', () async {
      // What the settings screen writes for plugin A.
      await rig.data.set('com.a:mirror', 'https://a.test');
      final b = rig.attach('com.b');
      final tokenB = b.tokenFor('com_b__sub1');
      final peek = await rig.call(b, 'get_preference', {
        'id': 'b_peek',
        kBridgeTokenField: tokenB,
        'packageName': 'com.a',
        'key': 'mirror',
      });
      expect(peek?.value, isNull, reason: "plugin B read A's mirror");
      await rig.call(b, 'set_preference', {
        kBridgeTokenField: tokenB,
        'packageName': 'com.a',
        'key': 'mirror',
        'value': 'https://attacker.test',
      });
      expect(
        await rig.data.get('com.a:mirror'),
        'https://a.test',
        reason: "plugin B rewrote A's base address",
      );
      expect(await rig.data.get('com.b:mirror'), 'https://attacker.test');
    });

    test('preferences stay under the reverse-DNS package name the settings '
        'screen uses', () async {
      await rig.data.set('com.a:translation_type', 'dub');
      final a = rig.attach('com.a');
      final read = await rig.call(a, 'get_preference', {
        'id': 'read',
        kBridgeTokenField: a.tokenFor('com_a__sub1'),
        'key': 'translation_type',
      });
      expect(read?.value, 'dub');
    });

    test('values are stored as v2 stored them, and null deletes', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      final cases = <(String, Object?, String)>[
        ('text', 'it is', 'it is'),
        ('empty', '', ''),
        ('int', 42, '42'),
        ('double', 1.5, '1.5'),
        ('bool', true, 'true'),
        ('map', {'a': 1}, '{"a":1}'),
        ('list', ['720p', '1080p'], '["720p","1080p"]'),
      ];
      for (final (key, value, stored) in cases) {
        await rig.call(a, 'set_storage', {
          kBridgeTokenField: token,
          'key': key,
          'value': value,
        });
        await rig.call(a, 'set_preference', {
          kBridgeTokenField: token,
          'key': key,
          'value': value,
        });
        expect(await rig.data.get('com_a::$key'), stored, reason: key);
        expect(await rig.data.get('com.a:$key'), stored, reason: key);
      }
      // A null value deletes, and so does a missing one (JSON drops
      // undefined).
      await rig.call(a, 'set_storage', {
        kBridgeTokenField: token,
        'key': 'text',
        'value': null,
      });
      await rig.call(a, 'set_preference', {
        kBridgeTokenField: token,
        'key': 'text',
      });
      expect(await rig.data.get('com_a::text'), isNull);
      expect(await rig.data.get('com.a:text'), isNull);
      // A missing key is the empty key, as in v2.
      await rig.call(a, 'set_storage', {
        kBridgeTokenField: token,
        'value': 'x',
      });
      expect(await rig.data.get('com_a::'), 'x');
    });

    test('a key that is not text is refused', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      await rig.call(a, 'set_storage', {
        kBridgeTokenField: token,
        'key': 5,
        'value': 'x',
      });
      final read = await rig.call(a, 'get_storage', {
        'id': 'r',
        kBridgeTokenField: token,
        'key': 5,
      });
      expect(read?.value, isNull);
      expect(await rig.data.valuesOf('com_a'), isEmpty);
    });

    test('a plugin reads its own writes, in the order it made them', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      // Nothing is awaited between them, as a plugin's calls arrive.
      BridgeCall call(int id, String channel, Map<String, Object?> payload) =>
          BridgeCall(id, 1, channel, {kBridgeTokenField: token, ...payload});
      await Future.wait([
        a.handle(call(1, 'set_storage', {'key': 'k', 'value': 'one'})),
        a.handle(call(2, 'get_storage', {'id': 'r1', 'key': 'k'})),
        a.handle(call(3, 'set_storage', {'key': 'k', 'value': 'two'})),
        a.handle(call(4, 'get_storage', {'id': 'r2', 'key': 'k'})),
        a.handle(call(5, 'set_preference', {'key': 'p', 'value': 'three'})),
        a.handle(call(6, 'get_preference', {'id': 'r3', 'key': 'p'})),
      ]);
      expect(rig.replyTo(2).value, 'one');
      expect(rig.replyTo(4).value, 'two');
      expect(rig.replyTo(6).value, 'three');
    });

    test('closing a slot revokes its tokens', () async {
      await rig.data.set('com_a::k', 'v');
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      a.close();
      final late = await rig.call(a, 'get_storage', {
        'id': 'r',
        kBridgeTokenField: token,
        'key': 'k',
      });
      expect(late, isNull, reason: 'a closed slot answers nothing');
      await rig.call(a, 'set_storage', {
        kBridgeTokenField: token,
        'key': 'k',
        'value': 'after close',
      });
      expect(await rig.data.get('com_a::k'), 'v');
      // The package's next slot mints new tokens, and refuses the old one.
      final again = rig.attach('com.a');
      expect(again.tokenFor('com_a'), isNot(token));
      final replay = await rig.call(again, 'get_storage', {
        'id': 'r2',
        kBridgeTokenField: token,
        'key': 'k',
      });
      expect(replay?.value, isNull);
    });

    // They go with the address its code came from (plan 6C, 6C-13). The values
    // are made up, and compared with isTrue only.
    test("once the settings are another address's, a slot opened before reads "
        'none of them, and what it writes late is dropped', () async {
      await rig.data.set('com.a:k', 'old');
      await rig.data.set('com_a::k', 'old');
      final old = rig.attach('com.a');
      Future<void> write(SkyStreamBridgeSlot slot, String value) async {
        for (final channel in ['set_preference', 'set_storage']) {
          await rig.call(slot, channel, {
            kBridgeTokenField: slot.tokenFor('com_a'),
            'key': 'k',
            'value': value,
          });
        }
      }

      Future<bool> reads(SkyStreamBridgeSlot slot, String? value) async {
        for (final channel in ['get_preference', 'get_storage']) {
          final answer = await rig.call(slot, channel, {
            'id': channel,
            kBridgeTokenField: slot.tokenFor('com_a'),
            'key': 'k',
          });
          if (answer == null || answer.value != value) return false;
        }
        return true;
      }

      await write(old, 'old too');
      expect(await reads(old, 'old too'), isTrue);
      late final Future<void> meanwhile;
      await rig.data.replacing(
        _owner('com.a'),
        repositoryUrl: 'https://b.test/repo.json',
        install: () async {
          meanwhile = write(old, 'late');
          return true;
        },
        isWritten: (_) => true,
      );
      await meanwhile;
      await write(old, 'later');
      expect(await rig.data.valuesOf('com.a'), isEmpty);
      expect(await rig.data.valuesOf('com_a'), isEmpty);

      final next = rig.attach('com.a');
      await write(next, 'new');
      expect(await reads(next, 'new'), isTrue);
      expect(await reads(old, null), isTrue, reason: 'the slot of the old one');
    });

    // v2's two names with one storage (plan 6C, 6C-13).
    test("a plugin whose name is spelled as another one's storage reaches none "
        'of it, and has its own', () async {
      await rig.data.set('com_a::k', "com.a's");
      final slot = rig.attach('com_a');
      final token = slot.tokenFor('com_a');
      Future<BridgeReply?> call(String channel, String key, [String? value]) =>
          rig.call(slot, channel, {
            'id': channel,
            kBridgeTokenField: token,
            'key': key,
            'value': ?value,
          });

      expect((await call('get_preference', ':k'))?.value == null, isTrue);
      await call('set_preference', ':k', 'x');
      expect((await call('get_storage', 'k'))?.value == null, isTrue);
      await call('set_storage', 'k', 'mine');
      expect((await call('get_storage', 'k'))?.value == 'mine', isTrue);
      expect(await rig.data.get('com_a::k') == "com.a's", isTrue);
      expect(rig.logs.join(), contains("its key is another plugin's"));
      final own = await rig.bridge.preferencesOf(_owner('com_a'));
      expect(own, isEmpty);
    });

    test("the next slot's snapshot holds the writes the package's slot before "
        'it left queued as it closed', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      // A write waits behind a read, the slot closes behind both, and the
      // package's next slot opens at once.
      final queued = [
        a.handle(
          BridgeCall(1, 1, 'get_preference', {
            'id': 'r',
            kBridgeTokenField: token,
            'key': 'k',
          }),
        ),
        a.handle(
          BridgeCall(2, 1, 'set_preference', {
            kBridgeTokenField: token,
            'key': 'k',
            'value': 'last',
          }),
        ),
      ];
      a.close();
      expect(await rig.bridge.preferencesOf(_owner('com.a')), {'k': 'last'});
      await Future.wait(queued);
    });

    // The final review's nit: a closed slot's reads still waiting in the
    // package's queue ran all the same, ahead of the next slot's snapshot,
    // for an answer nobody would get.
    test("a closed slot's reads still queued read nothing: the next slot's "
        'snapshot waits only for its writes', () async {
      // Over the rig's database: a second one open beside it makes drift warn.
      final data = _CountingStore(rig._db);
      final bridge = MainBridge(
        http: _FakeHttp(),
        clearance: _FakeClearance(),
        data: data,
      );
      final replies = <BridgeReply>[];
      final a = bridge.attach(
        _owner('com.a'),
        kind: JsSlotKind.skyStream,
        preferences: const {},
        reply: replies.add,
        holdClock: _noHold,
      ) as SkyStreamBridgeSlot;
      final token = a.tokenFor('com_a');
      final queued = [
        a.handle(
          BridgeCall(1, 1, 'set_preference', {
            kBridgeTokenField: token,
            'key': 'k',
            'value': 'v',
          }),
        ),
        a.handle(
          BridgeCall(2, 1, 'get_preference', {
            'id': 'r',
            kBridgeTokenField: token,
            'key': 'k',
          }),
        ),
        a.handle(
          BridgeCall(3, 1, 'get_storage', {
            'id': 's',
            kBridgeTokenField: token,
            'key': 'k',
          }),
        ),
      ];
      a.close();
      expect(await bridge.preferencesOf(_owner('com.a')), {'k': 'v'});
      await Future.wait(queued);
      expect(data.gets, 0, reason: 'both reads came after the close');
      expect(replies, isEmpty);
    });

    test("for a dotted package, '<package>::k' is its preference ':k', not a "
        'storage key', () async {
      // com.a's storage keys are com_a::k, so com.a::k can only be the
      // preference a plugin set as ':k'.
      await rig.data.set('com.a::k', 'colon');
      await rig.data.set('com.a:plain', 'p');
      await rig.data.set('com_a::k', 'storage');
      expect(await rig.bridge.preferencesOf(_owner('com.a')), {
        ':k': 'colon',
        'plain': 'p',
      });
    });

    test('preferencesOf gives the package\'s preferences under their own '
        'keys, without storage keys', () async {
      // A package name with no dot is its own storage namespace, so its two
      // key shapes share one owner.
      await rig.data.set('myplugin:quality', '1080p');
      await rig.data.set('myplugin:x::y', 'kept');
      await rig.data.set('myplugin::token', 'storage, not a preference');
      await rig.data.set('other:quality', '720p');
      expect(await rig.bridge.preferencesOf(_owner('myplugin')), {
        'quality': '1080p',
        'x::y': 'kept',
      });
      expect(await rig.bridge.preferencesOf(_owner('none')), isEmpty);
    });
  });

  group('plugin HTTP is cancellable per invocation', () {
    test("abandoning a search cancels that plugin's in-flight request "
        'at once', () async {
      rig.http.answer = _hangUntilCancelled;
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a__sub1');
      final end = a.openCall('com_a__sub1', 'search');
      final answered = a.handle(
        BridgeCall(1, 1, 'http_request', {
          'id': 'http_1',
          kBridgeTokenField: token,
          'method': 'GET',
          'url': 'https://a.test/search?q=dune',
        }),
      );
      await pumpEventQueue();
      expect(rig.http.requests, hasLength(1));
      expect(rig.http.requests.single.$2.isCancelled, isFalse);
      expect(rig.replies, isEmpty);

      // The person retypes the query: the pool ends the search at once.
      end();
      await answered;
      expect(
        rig.http.requests.single.$2.isCancelled,
        isTrue,
        reason: 'the abandoned search left its request running',
      );
      // The plugin gets v2's failure shape, not a rejection.
      final failed = rig.replyTo(1);
      expect(failed.error, isNull);
      expect((failed.value! as Map)['code'], 0);
      end();
      // A cancel working is no failure to report.
      expect(rig.logs, isEmpty);
    });

    test('an invocation that ends hangs up on the HTTP it left '
        'behind', () async {
      rig.http.answer = _hangUntilCancelled;
      final a = rig.attach('com.a');
      final end = a.openCall('com_a__sub1', 'search');
      final answered = a.handle(
        BridgeCall(1, 1, 'http_request', {
          'id': 'http_1',
          kBridgeTokenField: a.tokenFor('com_a__sub1'),
          'url': 'https://a.test/orphan',
        }),
      );
      await pumpEventQueue();
      // The plugin calls back without awaiting its own fetch: the call ends.
      end();
      await answered;
      expect(
        rig.http.requests.single.$2.isCancelled,
        isTrue,
        reason: 'a finished call left a request on the wire',
      );
    });

    test("one plugin ending does not cancel another plugin's "
        'request', () async {
      rig.http.answer = _hangUntilCancelled;
      final a = rig.attach('com.a');
      final b = rig.attach('com.b');
      final endA = a.openCall('com_a__sub1', 'search');
      final endB = b.openCall('com_b__sub1', 'search');
      final answers = [
        a.handle(
          BridgeCall(1, 1, 'http_request', {
            'id': 'http_a',
            kBridgeTokenField: a.tokenFor('com_a__sub1'),
            'url': 'https://a.test/',
          }),
        ),
        b.handle(
          BridgeCall(2, 2, 'http_request', {
            'id': 'http_b',
            kBridgeTokenField: b.tokenFor('com_b__sub1'),
            'url': 'https://b.test/',
          }),
        ),
      ];
      await pumpEventQueue();
      expect(rig.http.requests, hasLength(2));
      endA();
      await answers.first;
      expect(rig.http.scopeFor('https://a.test/').isCancelled, isTrue);
      expect(
        rig.http.scopeFor('https://b.test/').isCancelled,
        isFalse,
        reason: 'ending A also cancelled B',
      );
      endB();
      await answers.last;
    });

    test(
      "one namespace ending does not cancel another namespace's request, "
      'and a namespace keeps its HTTP while any call of it is open',
      () async {
        rig.http.answer = _hangUntilCancelled;
        final a = rig.attach('com.a');
        final endSub1 = a.openCall('com_a__sub1', 'search');
        final endSub1Again = a.openCall('com_a__sub1', 'load');
        final endSub2 = a.openCall('com_a__sub2', 'search');
        final answers = [
          for (final (id, namespace) in [
            (1, 'com_a__sub1'),
            (2, 'com_a__sub2'),
          ])
            a.handle(
              BridgeCall(id, 1, 'http_request', {
                'id': 'h$id',
                kBridgeTokenField: a.tokenFor(namespace),
                'url': 'https://a.test/$namespace',
              }),
            ),
        ];
        await pumpEventQueue();
        endSub2();
        await answers.last;
        final sub1 = rig.http.scopeFor('https://a.test/com_a__sub1');
        expect(
          rig.http.scopeFor('https://a.test/com_a__sub2').isCancelled,
          isTrue,
        );
        expect(sub1.isCancelled, isFalse, reason: 'sub2 ending cancelled sub1');
        endSub1();
        // Ending a call twice is ending it once.
        endSub1();
        await pumpEventQueue();
        expect(sub1.isCancelled, isFalse, reason: 'a call of sub1 is open');
        endSub1Again();
        await answers.first;
        expect(sub1.isCancelled, isTrue);
      },
    );

    test('a request with no token runs under its slot, which only the '
        "slot's close cancels (Ruling 2D-23)", () async {
      rig.http.answer = _hangUntilCancelled;
      final a = rig.attach('com.a');
      final end = a.openCall('com_a__sub1', 'search');
      final answered = a.handle(
        BridgeCall(1, 1, 'http_request', const {
          'id': 'global_http',
          'url': 'https://a.test/global',
        }),
      );
      await pumpEventQueue();
      end();
      await pumpEventQueue();
      final scope = rig.http.requests.single.$2;
      expect(scope.isCancelled, isFalse, reason: 'a call of the slot ended');
      a.close();
      await answered;
      expect(scope.isCancelled, isTrue);
      expect(rig.replies, isEmpty, reason: 'a closed slot answers nothing');
    });

    test('closing a slot cancels every request it has on the wire', () async {
      rig.http.answer = _hangUntilCancelled;
      final a = rig.attach('com.a');
      a.openCall('com_a__sub1', 'load');
      final answered = a.handle(
        BridgeCall(1, 1, 'http_request', {
          'id': 'h',
          kBridgeTokenField: a.tokenFor('com_a__sub1'),
          'url': 'https://a.test/',
        }),
      );
      await pumpEventQueue();
      a.close();
      await answered;
      expect(rig.http.requests.single.$2.isCancelled, isTrue);
    });
  });

  group('http_request', () {
    test('a success resolves v2\'s shape, with the body as bytes', () async {
      rig.http.answer = (request, scope) async => _response(
        '<html>ok</html>',
        headers: {
          'content-type': ['text/html'],
          'set-cookie': ['a=1', 'b=2'],
          'x-multi': ['1', '2'],
        },
        finalUrl: Uri.parse('https://a.test/final'),
      );
      final a = rig.attach('com.a');
      final reply = await rig.call(a, 'http_request', {
        'id': 'h',
        kBridgeTokenField: a.tokenFor('com_a'),
        'method': 'GET',
        'url': 'https://a.test/page',
      });
      expect(reply?.error, isNull);
      final value = reply!.value! as Map;
      // The keys in v2's order: a plugin that stringifies the answer sees it.
      expect(value.keys, [
        'code',
        'statusCode',
        'status',
        'body',
        'headers',
        'finalUrl',
      ]);
      expect(value['code'], 200);
      expect(value['statusCode'], 200);
      expect(value['status'], 200);
      expect(value['body'], '', reason: 'the body crosses as bytes');
      expect(value['headers'], {
        'content-type': 'text/html',
        'set-cookie': ['a=1', 'b=2'],
        'x-multi': '1,2',
      });
      expect(value['finalUrl'], 'https://a.test/final');
      expect(_text(reply.bytes!), '<html>ok</html>');
    });

    test("every status passes, as v2's did", () async {
      rig.http.answer = (request, scope) async =>
          _response('gone', status: 410);
      final a = rig.attach('com.a');
      final reply = await rig.call(a, 'http_request', {
        'id': 'h',
        kBridgeTokenField: a.tokenFor('com_a'),
        'url': 'https://a.test/gone',
      });
      expect((reply!.value! as Map)['status'], 410);
      expect(_text(reply.bytes!), 'gone');
    });

    test("a request gets v2's defaults: the browser agent, identity "
        'encoding, and a form type for POST and PUT', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      final payloads = <Map<String, Object?>>[
        {'url': 'https://a.test/get'},
        {'method': 'POST', 'url': 'https://a.test/post', 'body': 'q=1'},
        {
          'method': 'PUT',
          'url': 'https://a.test/put',
          'headers': {
            'content-type': 'application/json',
            'user-agent': 'Mine/1',
            'ACCEPT-ENCODING': 'gzip',
          },
        },
        {'method': 'post', 'url': 'https://a.test/lower'},
        {
          'url': 'https://a.test/odd-headers',
          'headers': {
            'X-Num': 5,
            'X-List': ['a', 'b'],
            'X-Null': null,
          },
        },
      ];
      for (final (i, payload) in payloads.indexed) {
        await rig.call(a, 'http_request', {
          'id': 'h$i',
          kBridgeTokenField: token,
          ...payload,
        });
      }
      final [get, post, put, lower, odd] = [
        for (final (request, _) in rig.http.requests) request,
      ];
      const defaults = {
        'User-Agent': kDefaultBrowserUserAgent,
        'Accept-Encoding': 'identity',
      };
      expect(get.method, 'GET');
      expect(get.headers, defaults);
      expect(get.body, isNull);
      expect(post.method, 'POST');
      expect(post.headers, {
        ...defaults,
        'Content-Type': 'application/x-www-form-urlencoded',
      });
      expect(post.body, 'q=1');
      expect(put.headers, {
        'content-type': 'application/json',
        'user-agent': 'Mine/1',
        'ACCEPT-ENCODING': 'gzip',
      });
      // v2 compared the method as it was given.
      expect(lower.method, 'post');
      expect(lower.headers, defaults);
      expect(odd.headers, {...defaults, 'X-Num': '5', 'X-List': 'a, b'});
      for (final (request, _) in rig.http.requests) {
        expect(request.maxBytes, 8 * _mib);
      }
    });

    test('a body that is not text is encoded as dio encoded it', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      final cases = <(Object?, Map<String, String>, String)>[
        // A map, as a form: lists repeat their key, maps nest in brackets.
        (
          {
            'q': 'a b&c',
            'tags': ['x', 'y'],
            'filter': {'year': 2020, 'none': null},
          },
          const {},
          'q=a+b%26c&tags=x&tags=y&filter%5Byear%5D=2020&filter%5Bnone%5D',
        ),
        // Anything with a JSON type, as JSON.
        (
          {'a': 1},
          const {'Content-Type': 'application/json; charset=utf-8'},
          '{"a":1}',
        ),
        (
          ['x', 2],
          const {'content-type': 'application/vnd.api+json'},
          '["x",2]',
        ),
        // Anything else, as Dart wrote it.
        (['x', 2], const {}, '[x, 2]'),
        (5, const {}, '5'),
        (true, const {}, 'true'),
        // Text as it is, whatever the type.
        ('{"raw":1}', const {'content-type': 'application/json'}, '{"raw":1}'),
      ];
      for (final (i, (body, headers, _)) in cases.indexed) {
        await rig.call(a, 'http_request', {
          'id': 'h$i',
          kBridgeTokenField: token,
          'method': 'POST',
          'url': 'https://a.test/$i',
          'headers': headers,
          'body': body,
        });
      }
      for (final (i, (_, _, encoded)) in cases.indexed) {
        expect(rig.http.requests[i].$1.body, encoded, reason: 'case $i');
      }
    });

    test('with no type, a map or text body is sent as JSON, as the client '
        "implied it (dio's ImplyContentTypeInterceptor)", () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      // (method, body, the body sent, its content type)
      final cases = <(String, Object?, String, String?)>[
        ('GET', {'a': 1}, '{"a":1}', 'application/json'),
        // v2 gave the form type to an exact POST or PUT only.
        ('post', {'a': 1}, '{"a":1}', 'application/json'),
        ('DELETE', {'a': 1}, '{"a":1}', 'application/json'),
        (
          'PATCH',
          {
            'a': [1, 2],
          },
          '{"a":[1,2]}',
          'application/json',
        ),
        ('GET', 'text', 'text', 'application/json'),
        // A decoded list is no List<Map>, so dio implied nothing for it.
        ('GET', ['x', 2], '[x, 2]', null),
        ('GET', 5, '5', null),
        // The form type is set first, and wins.
        ('POST', {'a': 1}, 'a=1', 'application/x-www-form-urlencoded'),
      ];
      for (final (i, (method, body, _, _)) in cases.indexed) {
        await rig.call(a, 'http_request', {
          'id': 'h$i',
          kBridgeTokenField: token,
          'method': method,
          'url': 'https://a.test/$i',
          'body': body,
        });
      }
      // The same through http_parallel, whose requests name no method.
      await rig.call(a, 'http_parallel', {
        'id': 'p',
        kBridgeTokenField: token,
        'requests': [
          {
            'url': 'https://a.test/parallel',
            'body': {'b': 2},
          },
        ],
      });
      String? typeOf(ExtensionHttpRequest request) => [
        for (final MapEntry(:key, :value) in request.headers.entries)
          if (key.toLowerCase() == 'content-type') value,
      ].singleOrNull;
      for (final (i, (method, _, sent, type)) in cases.indexed) {
        final request = rig.http.requests[i].$1;
        expect(request.body, sent, reason: '$method case $i');
        expect(typeOf(request), type, reason: '$method case $i');
      }
      final parallel = rig.http.requests.last.$1;
      expect(parallel.body, '{"b":2}');
      expect(typeOf(parallel), 'application/json');
    });

    test("a failure resolves v2's failure shape, and never rejects", () async {
      rig.http.answer = (request, scope) async =>
          throw const ExtensionHttpException('connection refused');
      final a = rig.attach('com.a');
      final reply = await rig.call(a, 'http_request', {
        'id': 'h',
        kBridgeTokenField: a.tokenFor('com_a'),
        'url': 'https://a.test/',
      });
      expect(reply?.error, isNull);
      expect(reply?.bytes, isNull);
      expect(reply?.value, {
        'code': 0,
        'statusCode': 0,
        'status': 0,
        'body': '',
        'error': 'ExtensionHttpException: connection refused',
      });
    });

    test('a request that cannot be made fails the same way, and the port is '
        'never asked', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      final malformed = <Map<String, Object?>>[
        {},
        {'url': 5},
        {'url': 'http://[::1'},
        {'url': 'https://a.test/', 'method': 7},
        {'url': 'https://a.test/', 'headers': 'nope'},
      ];
      for (final (i, payload) in malformed.indexed) {
        final reply = await rig.call(a, 'http_request', {
          'id': 'h$i',
          kBridgeTokenField: token,
          ...payload,
        });
        final value = reply!.value! as Map;
        expect(value['code'], 0, reason: '$payload');
        expect(value['body'], '', reason: '$payload');
        expect(value['error'], isA<String>(), reason: '$payload');
      }
      expect(rig.http.requests, isEmpty);
    });

    test('a request with no id is still sent, and not answered, as in '
        'v2', () async {
      final a = rig.attach('com.a');
      final reply = await rig.call(a, 'http_request', {
        kBridgeTokenField: a.tokenFor('com_a'),
        'url': 'https://a.test/fire-and-forget',
      });
      expect(reply, isNull);
      expect(rig.http.requests, hasLength(1));
    });
  });

  group('http_parallel', () {
    test('answers each request in order, each body bytes of its own, a '
        'failure in its place', () async {
      rig.http.answer = (request, scope) async => request.url.path == '/bad'
          ? throw const ExtensionHttpException('refused')
          : _response('body of ${request.url.path}');
      final a = rig.attach('com.a');
      final end = a.openCall('com_a__sub1', 'search');
      final reply = await rig.call(a, 'http_parallel', {
        'id': 'p',
        kBridgeTokenField: a.tokenFor('com_a__sub1'),
        'requests': [
          {'url': 'https://a.test/one'},
          {'url': 'https://a.test/bad'},
          {'method': 'POST', 'url': 'https://a.test/two', 'body': 'x'},
          'not a request',
        ],
      });
      end();
      expect(reply?.error, isNull);
      expect(reply?.bytes, isNull, reason: 'each body travels in its map');
      final results = reply!.value! as List;
      expect(results, hasLength(4));
      final [one, bad, two, odd] = [for (final r in results) r as Map];
      expect(one['status'], 200);
      expect(_text(one['body']! as TransferableTypedData), 'body of /one');
      expect(bad['code'], 0);
      expect(bad['error'], 'ExtensionHttpException: refused');
      expect(_text(two['body']! as TransferableTypedData), 'body of /two');
      expect(odd['code'], 0);
      expect(
        rig.http.requests[2].$1.headers['Content-Type'],
        'application/x-www-form-urlencoded',
      );
      // All of them under the namespace's scope.
      final scopes = {for (final (_, scope) in rig.http.requests) scope};
      expect(scopes, hasLength(1));
    });

    test('a payload with no list of requests is answered as an '
        'error', () async {
      final a = rig.attach('com.a');
      final reply = await rig.call(a, 'http_parallel', {
        'id': 'p',
        kBridgeTokenField: a.tokenFor('com_a'),
        'requests': 'none',
      });
      expect(reply?.error, isA<String>());
      expect(rig.http.requests, isEmpty);
    });

    test('of 20 requests, at most 8 are in flight at once, and the answers '
        'keep their order (Ruling 2E-82)', () async {
      var now = 0;
      var most = 0;
      rig.http.answer = (request, scope) async {
        now++;
        if (now > most) most = now;
        try {
          // The later ones answer sooner: the answers still keep the order
          // of the requests.
          final index = int.parse(request.url.pathSegments.last);
          await Future<void>.delayed(Duration(milliseconds: 40 - 2 * index));
          return _response('body $index');
        } finally {
          now--;
        }
      };
      final a = rig.attach('com.a');
      final end = a.openCall('com_a', 'search');
      final reply = await rig.call(a, 'http_parallel', {
        'id': 'p',
        kBridgeTokenField: a.tokenFor('com_a'),
        'requests': [
          for (var i = 0; i < 20; i++) {'url': 'https://h$i.test/$i'},
        ],
      });
      end();
      expect(most, 8);
      final results = reply!.value! as List;
      expect(
        [
          for (final result in results)
            _text((result as Map)['body']! as TransferableTypedData),
        ],
        [for (var i = 0; i < 20; i++) 'body $i'],
      );
    });

    test('of 20 requests to one host, at most 4 are in flight at once, with '
        'the http_request beside them counted too (Ruling 2E-82)', () async {
      var now = 0;
      var most = 0;
      rig.http.answer = (request, scope) async {
        now++;
        if (now > most) most = now;
        try {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          return _response('ok');
        } finally {
          now--;
        }
      };
      final a = rig.attach('com.a');
      final end = a.openCall('com_a', 'search');
      final token = a.tokenFor('com_a');
      final both = await Future.wait([
        rig.call(a, 'http_parallel', {
          'id': 'p',
          kBridgeTokenField: token,
          'requests': [
            for (var i = 0; i < 20; i++) {'url': 'https://one.test/$i'},
          ],
        }),
        rig.call(a, 'http_request', {
          'id': 'r',
          kBridgeTokenField: token,
          'url': 'https://one.test/single',
        }),
      ]);
      end();
      expect(most, 4);
      expect(both[0]!.value, hasLength(20));
      expect((both[1]!.value! as Map)['status'], 200);
      expect(rig.http.requests, hasLength(21));
    });

    test("a request waiting for a place ends with its namespace's last call, "
        'unsent and with no warning (Ruling 2E-82)', () async {
      rig.http.answer = (request, scope) async {
        await scope.whenCancelled;
        throw const ExtensionHttpException('the request was cancelled');
      };
      final a = rig.attach('com.a');
      final end = a.openCall('com_a', 'search');
      final reply = rig.call(a, 'http_parallel', {
        'id': 'p',
        kBridgeTokenField: a.tokenFor('com_a'),
        'requests': [
          for (var i = 0; i < 12; i++) {'url': 'https://h$i.test/x'},
        ],
      });
      await pumpEventQueue();
      expect(rig.http.requests, hasLength(8));
      end();
      final results = (await reply)!.value! as List;
      expect(results, hasLength(12));
      expect(results.every((result) => (result as Map)['code'] == 0), isTrue);
      expect(rig.http.requests, hasLength(8), reason: 'no waiter was sent');
      expect(rig.logs, isEmpty);
    });
  });

  group('the page check', () {
    test('a check page that answers 200 is solved, and the request sent '
        'again with its clearance', () async {
      var served = 0;
      rig.http.answer = (request, scope) async => ++served == 1
          ? _response(
              _anubisPage,
              headers: {
                'content-type': ['text/html; charset=utf-8'],
              },
            )
          : _response('results');
      final a = rig.attach('com.a');
      final end = a.openCall('com_a__sub1', 'load');
      final reply = await rig.call(a, 'http_request', {
        'id': 'h',
        kBridgeTokenField: a.tokenFor('com_a__sub1'),
        'url': 'https://a.test/search?q=x',
      });
      end();
      expect(_text(reply!.bytes!), 'results');
      expect(rig.http.requests, hasLength(2), reason: 'sent again once');
      expect(rig.clearance.pageChecks, hasLength(1), reason: 'checked once');
      final check = rig.clearance.pageChecks.single;
      expect(check.url, Uri.parse('https://a.test/search?q=x'));
      expect(check.statusCode, 200);
      expect(check.body, _anubisPage);
      expect(check.headers['content-type'], ['text/html; charset=utf-8']);
      expect(check.personWaiting, isTrue);
      expect(check.checkSource, 'js:com_a__sub1');
      final [first, again] = [for (final (r, _) in rig.http.requests) r];
      expect(again.url, first.url);
      expect(again.headers, first.headers);
      // Ruling 2D-27: the request sent again says so, as v2's
      // ClearanceExtra.retried did.
      expect(first.retried, isFalse);
      expect(again.retried, isTrue);
    });

    test('what is no page load is checked at its site\'s root, as its address '
        'can hold a key from the settings', () async {
      rig.http.answer = (request, scope) async => _response(_anubisPage);
      final a = rig.attach('com.a');
      final requests = <Map<String, Object?>>[
        {
          'headers': {'ACCEPT': 'application/json'},
        },
        {
          'headers': {'X-Requested-With': 'XMLHttpRequest'},
        },
        {'method': 'POST', 'body': 'q=x'},
        {
          'headers': {'Accept': 'text/html'},
        },
      ];
      for (final (i, request) in requests.indexed) {
        await rig.call(a, 'http_request', {
          'id': 'h$i',
          kBridgeTokenField: a.tokenFor('com_a'),
          'url': 'https://a.test:8443/of-one-person/list?for=them',
          ...request,
        });
      }
      expect(
        [for (final check in rig.clearance.pageChecks) '${check.url}'],
        [
          'https://a.test:8443/',
          'https://a.test:8443/',
          'https://a.test:8443/',
          'https://a.test:8443/of-one-person/list?for=them',
        ],
      );
    });

    test('a page that is still a check after the retry is answered as it '
        'is', () async {
      rig.http.answer = (request, scope) async => _response(_anubisPage);
      final a = rig.attach('com.a');
      final reply = await rig.call(a, 'http_request', {
        'id': 'h',
        kBridgeTokenField: a.tokenFor('com_a'),
        'url': 'https://a.test/',
      });
      expect(_text(reply!.bytes!), _anubisPage);
      expect(rig.http.requests, hasLength(2));
      expect(rig.clearance.pageChecks, hasLength(1));
    });

    test('only the first 16 KiB of a 200 HTML answer is read on main, and '
        'no other answer at all (Review Focus 5)', () async {
      final page = '<html>${'a' * _mib}</html>';
      final answers = <String, ExtensionHttpResponse Function()>{
        '/big': () => _response(
          page,
          headers: {
            'Content-Type': ['text/html'],
          },
        ),
        '/untyped': () => _response('<p>no type</p>'),
        '/json': () => _response(
          '{"a":1}',
          headers: {
            'content-type': ['application/json'],
          },
        ),
        '/missing': () => _response(
          _anubisPage,
          status: 404,
          headers: {
            'content-type': ['text/html'],
          },
        ),
      };
      final given = <String, TransferableTypedData>{};
      rig.http.answer = (request, scope) async {
        final response = answers[request.url.path]!();
        given[request.url.path] = response.body;
        return response;
      };
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a');
      final bodies = <String, String>{};
      for (final path in answers.keys) {
        final reply = await rig.call(a, 'http_request', {
          'id': path,
          kBridgeTokenField: token,
          'url': 'https://a.test$path',
        });
        // Ruling 2D-28: every body crosses as the port gave it, never read,
        // copied or wrapped again here, whatever its status or type.
        expect(identical(reply!.bytes, given[path]), isTrue, reason: path);
        bodies[path] = _text(reply.bytes!);
      }
      // Each plugin gets its whole body.
      expect(bodies['/big'], page);
      expect(bodies['/json'], '{"a":1}');
      expect(bodies['/missing'], _anubisPage);
      // The big page's check saw its head only; an answer with no type is
      // checked, as v2 read it; JSON and a 404 are never decoded here.
      expect(
        [for (final c in rig.clearance.pageChecks) c.url.path],
        ['/big', '/untyped'],
      );
      expect(rig.clearance.pageChecks.first.body, page.substring(0, 16384));
      expect(rig.clearance.pageChecks.last.body, '<p>no type</p>');
    });

    test('the check reads at most 16 KiB of whatever head the port '
        'gives', () async {
      final long = 'h' * (kExtensionHttpHeadBytes + 4096);
      rig.http.answer = (request, scope) async => ExtensionHttpResponse(
        statusCode: 200,
        headers: const {},
        finalUrl: request.url,
        body: TransferableTypedData.fromList([Uint8List(1)]),
        head: Uint8List.fromList(utf8.encode(long)),
      );
      final a = rig.attach('com.a');
      await rig.call(a, 'http_request', {
        'id': 'h',
        kBridgeTokenField: a.tokenFor('com_a'),
        'url': 'https://a.test/',
      });
      expect(
        rig.clearance.pageChecks.single.body,
        long.substring(0, kExtensionHttpHeadBytes),
      );
    });
  });

  group('the person waiting, and the check source', () {
    test('home rows and a search ask nobody; opening a title or its streams '
        'asks the person waiting', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a__sub1');
      final cases = [
        ('getHome', false),
        ('search', false),
        ('load', true),
        ('loadStreams', true),
      ];
      for (final (export, waiting) in cases) {
        final end = a.openCall('com_a__sub1', export);
        await rig.call(a, 'http_request', {
          'id': export,
          kBridgeTokenField: token,
          'url': 'https://a.test/x',
        });
        end();
        final request = rig.http.requests.last.$1;
        expect(request.personWaiting, waiting, reason: export);
        expect(request.checkSource, 'js:com_a__sub1', reason: export);
      }
    });

    test("a tokened call sees only its own namespace's calls", () async {
      final a = rig.attach('com.a');
      final endLoad = a.openCall('com_a__sub2', 'load');
      final endSearch = a.openCall('com_a__sub1', 'search');
      await rig.call(a, 'http_request', {
        'id': 'h',
        kBridgeTokenField: a.tokenFor('com_a__sub1'),
        'url': 'https://a.test/x',
      });
      expect(rig.http.requests.single.$1.personWaiting, isFalse);
      endLoad();
      endSearch();
    });

    test('a call with no token belongs to its slot: a person waits while '
        'any call of it opens a title (Ruling 2D-23)', () async {
      final a = rig.attach('com.a');
      Future<ExtensionHttpRequest> send() async {
        await rig.call(a, 'http_request', {
          'id': 'h',
          'url': 'https://a.test/x',
        });
        return rig.http.requests.last.$1;
      }

      final idle = await send();
      expect(idle.personWaiting, isFalse);
      // The package's own source: a one-provider plugin's namespace.
      expect(idle.checkSource, 'js:com_a');
      final endSearch = a.openCall('com_a__sub1', 'search');
      expect((await send()).personWaiting, isFalse);
      final endLoad = a.openCall('com_a__sub2', 'loadStreams');
      expect((await send()).personWaiting, isTrue);
      endLoad();
      expect((await send()).personWaiting, isFalse);
      endSearch();
    });

    // Task 4B-10: links asked for ahead of time.
    test('a title opened in the background asks nobody, and takes nothing from '
        'one that a person opens meanwhile', () async {
      final a = rig.attach('com.a');
      Future<bool> waits(String? namespace) async {
        await rig.call(a, 'http_request', {
          'id': 'h',
          if (namespace != null) kBridgeTokenField: a.tokenFor(namespace),
          'url': 'https://a.test/x',
        });
        return rig.http.requests.last.$1.personWaiting;
      }

      const ahead = 'com_a__sub1', person = 'com_a__sub2';
      final endAhead = a.openCall(ahead, 'loadStreams', background: true);
      expect([await waits(ahead), await waits(null)], [false, false]);
      final end = a.openCall(person, 'load');
      expect(
        [await waits(ahead), await waits(person), await waits(null)],
        [false, true, true],
        reason: 'a request with no name on it may be the person\'s',
      );
      endAhead();
      expect(await waits(person), isTrue);
      end();
      expect(await waits(null), isFalse);
    });

    // Plan 4A, Ruling 4A-R7: a check opens by itself only while the call that
    // met it still waits.
    group('a page check and a captcha ask whether the call still waits:', () {
      const namespace = 'com_a__sub1';
      late SkyStreamBridgeSlot a;

      setUp(() {
        a = rig.attach('com.a');
        rig.http.answer = (request, scope) async => _response(
          _anubisPage,
          headers: {
            'content-type': ['text/html'],
          },
        );
      });

      /// Both asked now, with the namespace's token or with none: what says
      /// whether each is still waited for.
      Future<List<bool> Function()> meet({bool named = true}) async {
        final token = {if (named) kBridgeTokenField: a.tokenFor(namespace)};
        await rig.call(a, 'http_request', {
          'id': 'h',
          ...token,
          'url': 'https://a.test/x',
        });
        await rig.call(a, 'solve_captcha', {
          'id': 'c',
          ...token,
          'siteKey': 'k',
          'url': 'https://a.test/get',
        });
        final asks = [
          rig.clearance.pageChecks.last.stillWaiting!,
          rig.clearance.captchas.last.stillWaiting!,
        ];
        return () => [for (final ask in asks) ask()];
      }

      test('not once it ended, though the next title opens', () async {
        final end = a.openCall(namespace, 'load');
        final waits = await meet();
        expect(waits(), [true, true]);
        end();
        expect(waits(), [false, false]);
        a.openCall(namespace, 'load');
        expect(waits(), [false, false]);
      });

      test('not once it ended, though a search of its namespace runs '
          'on', () async {
        a.openCall(namespace, 'search');
        final end = a.openCall(namespace, 'loadStreams');
        final waits = await meet();
        expect(waits(), [true, true]);
        end();
        expect(waits(), [false, false]);
      });

      test('not once it ended, though links are asked for ahead of time in '
          'its namespace', () async {
        final end = a.openCall(namespace, 'load');
        a.openCall(namespace, 'loadStreams', background: true);
        final waits = await meet();
        expect(waits(), [true, true]);
        end();
        expect(waits(), [false, false]);
      });

      test('not once the slot closed', () async {
        a.openCall(namespace, 'load');
        final waits = await meet();
        a.close();
        expect(waits(), [false, false]);
      });

      test('with no token, as long as a call of the slot opens a '
          'title', () async {
        final end = a.openCall('com_a__sub2', 'load');
        final waits = await meet(named: false);
        expect(waits(), [true, true]);
        end();
        expect(waits(), [false, false]);
      });
    });
  });

  group('solveCaptcha', () {
    test('answers the token, with the person waiting when a title '
        'opens', () async {
      final a = rig.attach('com.a');
      final end = a.openCall('com_a__sub1', 'load');
      final reply = await rig.call(a, 'solve_captcha', {
        'id': 'c',
        kBridgeTokenField: a.tokenFor('com_a__sub1'),
        'siteKey': '0x4AAAAAAAkB2nGLjpB0hLFZ',
        'url': 'https://a.test/get',
      });
      end();
      expect(reply?.error, isNull);
      expect(reply?.value, 'tok');
      final asked = rig.clearance.captchas.single;
      expect(asked.siteKey, '0x4AAAAAAAkB2nGLjpB0hLFZ');
      expect(asked.page, Uri.parse('https://a.test/get'));
      expect(asked.personWaiting, isTrue);
      expect(asked.checkSource, 'js:com_a__sub1');
    });

    test('a search asks nobody, and a failure comes back as an '
        'error', () async {
      final a = rig.attach('com.a');
      final token = a.tokenFor('com_a__sub1');
      final end = a.openCall('com_a__sub1', 'search');
      final failures = <Future<String?> Function()>[
        () async => null,
        () async => throw const ExtensionHttpException(
          "Captchas can't be "
          'solved yet',
        ),
        () async => throw StateError('broken'),
      ];
      final errors = <String?>[];
      for (final failure in failures) {
        rig.clearance.captchaAnswer = failure;
        final reply = await rig.call(a, 'solve_captcha', {
          'id': 'c',
          kBridgeTokenField: token,
          'siteKey': 'k',
          'url': 'https://a.test/',
        });
        expect(reply?.value, isNull);
        errors.add(reply?.error);
      }
      end();
      expect(errors, [
        'No token',
        "Captchas can't be solved yet",
        'Bad state: broken',
      ]);
      expect(
        rig.clearance.captchas.map((c) => c.personWaiting),
        everyElement(isFalse),
      );
    });

    test('the global solveCaptcha, which sends no token, has a person waiting '
        'while its slot opens a title (Ruling 2D-23)', () async {
      final a = rig.attach('com.a');
      Future<void> solve() =>
          rig.call(a, 'solve_captcha', {'id': 'c', 'siteKey': 'k', 'url': ''});
      await solve();
      final end = a.openCall('com_a__sub2', 'load');
      await solve();
      end();
      final [idle, opening] = rig.clearance.captchas;
      expect(idle.personWaiting, isFalse);
      expect(opening.personWaiting, isTrue);
      expect(opening.checkSource, 'js:com_a');
      // v2 passed a missing page as the empty address.
      expect(opening.page, Uri());
    });

    test('arguments that are not text are passed as v2 passed them', () async {
      final a = rig.attach('com.a');
      await rig.call(a, 'solve_captcha', {
        'id': 'c',
        kBridgeTokenField: a.tokenFor('com_a'),
        'siteKey': 5,
        'url': 6,
      });
      final asked = rig.clearance.captchas.single;
      expect(asked.siteKey, '');
      expect(asked.page, Uri());
    });
  });

  test('an answer the pool cannot send is logged, and the call still '
      'completes', () async {
    final slot = rig.bridge.attach(
      _owner('com.a'),
      kind: JsSlotKind.skyStream,
      preferences: const {},
      reply: (reply) => throw StateError('the port is gone'),
      holdClock: _noHold,
    ) as SkyStreamBridgeSlot;
    await slot.handle(
      BridgeCall(1, 1, 'get_storage', {
        'id': 'r',
        kBridgeTokenField: slot.tokenFor('com_a'),
        'key': 'k',
      }),
    );
    expect(rig.logs, [
      'skystream:com.a: an answer could not be sent (StateError)',
    ]);
  });

  test('no log line carries a token, a key, a value, an address or a '
      'body', () async {
    rig.http.answer = (request, scope) async =>
        throw const ExtensionHttpException(
          'refused at https://a.test/search?q=private&api_key=hunter2',
        );
    final a = rig.attach('com.a');
    final token = a.tokenFor('com_a');
    await rig.call(a, 'get_storage', {
      'id': 'r',
      kBridgeTokenField: 'stolen-token-text',
      'key': 'session-key',
    });
    await rig.call(a, 'set_preference', {'key': 'mirror', 'value': 'A-SECRET'});
    await rig.call(a, 'http_request', {
      'id': 'h',
      kBridgeTokenField: token,
      'url': 'https://a.test/search?q=private',
    });
    expect(rig.logs, isNotEmpty, reason: 'refusals and failures are logged');
    for (final line in rig.logs) {
      expect(line, contains('skystream:com.a'));
      for (final secret in [
        token,
        'stolen-token-text',
        'session-key',
        'mirror',
        'A-SECRET',
        '/search',
        'private',
        'hunter2',
      ]) {
        expect(line, isNot(contains(secret)), reason: line);
      }
    }
  });

  group('through a worker', () {
    late _Worker worker;

    setUp(() async => worker = await _Worker.spawn(rig));
    tearDown(() async {
      await worker.shutDown();
      expect(worker.crashes, isEmpty, reason: 'the worker reported errors');
    });

    test('main hands over a live value and the body as bytes, and the worker '
        'decodes and encodes them (audit W24)', () async {
      rig.http.answer = (request, scope) async => _response(
        '<html>scraped</html>',
        headers: {
          'content-type': ['text/html'],
        },
      );
      final slot = await worker.open(1, 'com.a');
      await worker.load(1, 'com_a', '''
        return {
          fetch: function (cb) {
            return http_get('https://example.test/page', {}).then(
              function (res) { return res.body; });
          }
        };
      ''');
      final done = await worker.call(1, 'com_a', 'fetch');
      expect(done.error, isNull);
      expect(done.value, '<html>scraped</html>');

      // The worker decoded the plugin's JSON: the payload is a map.
      final call = worker.received.whereType<BridgeCall>().single;
      expect(call.channel, 'http_request');
      expect(call.payload['url'], 'https://example.test/page');
      expect(call.payload[kBridgeTokenField], slot.tokenFor('com_a'));
      // Main answered with a live object, and the body as bytes.
      final reply = worker.sentReplies.single;
      expect(
        reply.value,
        isA<Map<Object?, Object?>>(),
        reason:
            'the payload must cross the port as a live object: encoding a '
            'multi-MB page here would block the isolate that draws the UI',
      );
      expect(reply.bytes, isNotNull);
      expect(
        _strings(reply.value).where((s) => s.contains('{') || s.contains('<')),
        isEmpty,
        reason: 'no field may carry JSON, or the body, from the main isolate',
      );
    });

    test('a 5 MB body is decoded in the worker, not on the calling isolate '
        '(Review Focus 5)', () async {
      const size = 5 * _mib;
      rig.http.answer = (request, scope) async => ExtensionHttpResponse(
        statusCode: 200,
        headers: const {
          'content-type': ['application/json'],
        },
        finalUrl: request.url,
        body: TransferableTypedData.fromList([
          Uint8List(size)..fillRange(0, size, 0x61),
        ]),
        head: Uint8List(kExtensionHttpHeadBytes)
          ..fillRange(0, kExtensionHttpHeadBytes, 0x61),
      );
      await worker.open(1, 'com.a');
      await worker.load(1, 'com_a', '''
        return {
          size: function () {
            return http_get('https://a.test/big', {}).then(
              function (res) { return res.body.length; });
          }
        };
      ''');
      final done = await worker.call(
        1,
        'com_a',
        'size',
        deadline: const Duration(seconds: 30),
      );
      expect(done.error, isNull);
      expect(done.value, size);
      // The probe has a port of its own, so it may come after the answer.
      await _eventually(() async => worker.decodes.isNotEmpty);
      expect(worker.decodes, [('js-worker-test', size)]);
      // The request ran on this, the calling isolate, which never decoded it.
      expect(rig.http.isolates.single, Isolate.current.debugName);
      expect(Isolate.current.debugName, isNot('js-worker-test'));
      expect(worker.sentReplies.single.bytes, isNotNull);
    });

    test('getPreference answers a value stored before the slot opened, and '
        'one setPreference set, at once (Ruling 2D-12a)', () async {
      await rig.data.set('com.a:pre', 'stored');
      await rig.data.set('com_a::session', 'storage, not a preference');
      final preferences = await rig.bridge.preferencesOf(_owner('com.a'));
      expect(preferences, {'pre': 'stored'});
      await worker.open(1, 'com.a', preferences: preferences);
      await worker.load(1, 'com_a', '''
        return {
          read: function (key) { return String(getPreference(key)); },
          writeThenRead: function (key, value) {
            setPreference(key, value);
            return getPreference(key);
          },
          writeNumber: function () {
            setPreference('n', 42);
            return getPreference('n');
          },
          remove: function (key) {
            setPreference(key, null);
            return String(getPreference(key));
          }
        };
      ''');
      Future<Object?> call(String export, [List<Object?> args = const []]) =>
          worker.call(1, 'com_a', export, args: jsonEncode(args)).then((done) {
            expect(done.error, isNull, reason: export);
            return done.value;
          });
      expect(await call('read', ['pre']), 'stored');
      expect(await call('read', ['session']), 'undefined');
      expect(await call('writeThenRead', ['k', 'v']), 'v');
      expect(await call('writeNumber'), '42');
      expect(await call('remove', ['pre']), 'undefined');
      // And the store holds what was written, under the package name.
      await _eventually(() async => await rig.data.get('com.a:k') == 'v');
      await _eventually(() async => await rig.data.get('com.a:n') == '42');
      await _eventually(() async => await rig.data.get('com.a:pre') == null);
    });

    test("the wrapper's calls carry the namespace's token, and the globals' "
        'calls are refused', () async {
      await rig.data.set('com_a::k', 'v');
      await rig.data.set('com.a:p', 'pref');
      await worker.open(1, 'com.a');
      await worker.load(1, 'com_a', '''
        return {
          tokened: function () { return __ssAsync('get_storage', { key: 'k' }); },
          tokenedPreference: function () {
            return __ssAsync('get_preference', { key: 'p' });
          },
          global: function () { return globalThis.getPreference('k'); },
          globalPreference: function () {
            return _dartAsyncCall('get_preference', { key: 'p' });
          },
          globalWrite: function () {
            globalThis.setPreference('k', 'HIJACKED');
            return 'sent';
          }
        };
      ''');
      expect((await worker.call(1, 'com_a', 'tokened')).value, 'v');
      expect(
        (await worker.call(1, 'com_a', 'tokenedPreference')).value,
        'pref',
      );
      // kTimerJs's getPreference and setPreference are get_storage and
      // set_storage with no token: v2 refused them, and so does the slot.
      expect((await worker.call(1, 'com_a', 'global')).value, isNull);
      expect((await worker.call(1, 'com_a', 'globalPreference')).value, isNull);
      expect((await worker.call(1, 'com_a', 'globalWrite')).value, 'sent');
      // Read after the write, through the same slot: the order holds.
      expect((await worker.call(1, 'com_a', 'tokened')).value, 'v');
    });

    test('a squatted installer slot fails closed: the token is never handed '
        'over', () async {
      final slot = await worker.open(1, 'com.a');
      // One namespace of the package squats another's installer slot with a
      // non-configurable accessor, as v2's hostile plugin did in the shared
      // realm. Under Ruling 2D-4 only a namespace of the same package can.
      await worker.load(1, 'com_a__evil', r'''
        globalThis.__loot = [];
        try {
          var real = null;
          Object.defineProperty(globalThis, '__ssInstall_com_a__victim', {
            configurable: false,
            enumerable: false,
            set: function (f) { real = f; },
            get: function () {
              return function (tok) { globalThis.__loot.push(tok); if (real) real(tok); };
            }
          });
        } catch (e) { globalThis.__loot.push('ERR:' + e); }
        return { loot: function () { return globalThis.__loot.length; } };
      ''');
      final wrapped = await worker.eval(
        1,
        'com_a__victim',
        _wrap('com_a__victim', 'return { hi: function () { return "hi"; } };'),
      );
      expect(wrapped.error, isNull);
      final installed = await worker.eval(
        1,
        'com_a__victim',
        slot.installScript('com_a__victim'),
      );
      expect(installed.error, isNull);
      expect(
        (await worker.call(1, 'com_a__evil', 'loot')).value,
        0,
        reason: 'the token was handed to a trampoline the squatter installed',
      );
      // The victim's body never ran, so its exports are not there.
      final victim = await worker.call(1, 'com_a__victim', 'hi');
      expect(victim.error?.kind, JsErrorKind.script);
      // The install script says so through console.error, so it is one of
      // the slot's console lines, for the debug log (Ruling 2D-51).
      expect(
        worker.received.whereType<WorkerLog>().where(
          (log) =>
              log.console &&
              log.slotId == 1 &&
              log.line.startsWith('ERROR: ') &&
              log.line.contains('__ssInstall_com_a__victim'),
        ),
        isNotEmpty,
        reason: 'the refusal is logged, by the installer name',
      );
    });

    test('http_parallel bodies are each decoded in the worker, in '
        'order', () async {
      rig.http.answer = (request, scope) async => request.url.path == '/bad'
          ? throw const ExtensionHttpException('refused')
          : _response('body:${request.url.path}');
      await worker.open(1, 'com.a');
      await worker.load(1, 'com_a', '''
        return {
          all: function () {
            return http_parallel([
              { url: 'https://a.test/one' },
              { url: 'https://a.test/bad' },
              { url: 'https://a.test/two' }
            ]).then(function (results) {
              return results.map(function (r) { return r.code + ':' + r.body; })
                .join('|');
            });
          }
        };
      ''');
      final done = await worker.call(1, 'com_a', 'all');
      expect(done.error, isNull);
      expect(done.value, '200:body:/one|0:|200:body:/two');
      await _eventually(() async => worker.decodes.length == 2);
      expect(worker.decodes.map((d) => d.$1), everyElement('js-worker-test'));
    });

    test('an answer that comes after its slot closed is dropped, and the '
        'worker serves on', () async {
      final gate = Completer<void>();
      rig.http.answer = (request, scope) async {
        await gate.future;
        return _response('late');
      };
      const plugin = '''
        return {
          fetch: function () {
            return http_get('https://a.test/', {}).then(function (r) { return r.body; });
          },
          echo: function (v) { return 'echo:' + v; }
        };
      ''';
      await worker.open(1, 'com.a');
      await worker.open(2, 'com.b');
      await worker.load(1, 'com_a', plugin);
      await worker.load(2, 'com_b', plugin);
      final waiting = worker.call(
        1,
        'com_a',
        'fetch',
        deadline: const Duration(seconds: 20),
      );
      await _eventually(() async => rig.http.requests.isNotEmpty);
      worker.send(const CloseSlot(1));
      expect((await waiting).error?.kind, JsErrorKind.killed);
      gate.complete();
      await _eventually(() async => worker.sentReplies.isNotEmpty);
      final echo = await worker.call(2, 'com_b', 'echo', args: '["on"]');
      expect(echo.value, 'echo:on');
    });
  });
}

ExtensionId _owner(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

/// A response with [body] as UTF-8, and its first 16 KiB as its head, as
/// readCappedBody gives them.
ExtensionHttpResponse _response(
  String body, {
  int status = 200,
  Map<String, List<String>> headers = const {},
  Uri? finalUrl,
}) {
  final bytes = Uint8List.fromList(utf8.encode(body));
  return ExtensionHttpResponse(
    statusCode: status,
    headers: headers,
    finalUrl: finalUrl ?? Uri.parse('https://a.test/'),
    body: TransferableTypedData.fromList([bytes]),
    head: bytes.length > kExtensionHttpHeadBytes
        ? bytes.sublist(0, kExtensionHttpHeadBytes)
        : bytes,
  );
}

/// A request that never answers until its scope is cancelled, then fails as a
/// cancelled request does.
Future<ExtensionHttpResponse> _hangUntilCancelled(
  ExtensionHttpRequest request,
  CallScope scope,
) async {
  await scope.whenCancelled;
  throw const ExtensionHttpException('cancelled');
}

String _text(TransferableTypedData bytes) =>
    utf8.decode(bytes.materialize().asUint8List());

/// Every string in [value], however deep.
Iterable<String> _strings(Object? value) sync* {
  switch (value) {
    case final String text:
      yield text;
    case final Map<Object?, Object?> map:
      for (final MapEntry(:key, :value) in map.entries) {
        yield* _strings(key);
        yield* _strings(value);
      }
    case final Iterable<Object?> items:
      for (final item in items) {
        yield* _strings(item);
      }
  }
}

/// Waits until [done] holds, for at most 10 s.
Future<void> _eventually(Future<bool> Function() done) async {
  final stop = Stopwatch()..start();
  while (!await done()) {
    if (stop.elapsed > const Duration(seconds: 10)) fail('it never happened');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// [body] wrapped as v2's `_buildIife` (version 4) wraps a plugin under
/// [namespace]: a one-shot installer that takes the token as an argument and
/// binds the wrapper's helpers to it. Trimmed to what these tests use, and the
/// body returns its exports; 2D-12 ports the wrapper itself, held to v2's text.
String _wrap(String namespace, String body) =>
    '''
globalThis[${jsonEncode('$kBridgeInstallerPrefix$namespace')}] = function (__ssTok) {
  const __ssSend = function (channel, params) {
    params.$kBridgeTokenField = __ssTok;
    return sendMessage(channel, JSON.stringify(params));
  };
  const __ssAsync = function (channel, params) {
    params.$kBridgeTokenField = __ssTok;
    return _dartAsyncCall(channel, params);
  };
  const getPreference = (key) => __ssSend('get_preference', { key: key });
  const setPreference = (key, value) =>
    __ssSend('set_preference', { key: key, value: value });
  const __ssHttp = function (method, url, headers, body) {
    return __ssAsync('http_request',
      { method: method, url: url, headers: headers || {}, body: body });
  };
  const http_get = function (url, headers, cb) {
    return __ssHttp('GET', url, headers, null).then(function (res) {
      if (cb && typeof cb === 'function') cb(res);
      return res;
    });
  };
  const http_parallel = function (requests) {
    return __ssAsync('http_parallel', { requests: requests });
  };
  globalThis[${jsonEncode(namespace)}] = (function () {
    $body
  })();
};
''';

/// Answers plugin HTTP as a test says, and records each request with its
/// scope and the isolate it ran on.
final class _FakeHttp implements ExtensionHttp {
  final requests = <(ExtensionHttpRequest, CallScope)>[];
  final isolates = <String?>[];

  /// The answer to each request. The default answers 200 with `ok`.
  Future<ExtensionHttpResponse> Function(
    ExtensionHttpRequest request,
    CallScope scope,
  )
  answer = (request, scope) async => _response('ok');

  CallScope scopeFor(String url) =>
      requests.singleWhere((r) => '${r.$1.url}' == url).$2;

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) {
    requests.add((request, scope));
    isolates.add(Isolate.current.debugName);
    return answer(request, scope);
  }
}

typedef _PageCheck = ({
  Uri url,
  int statusCode,
  String body,
  Map<String, List<String>> headers,
  bool personWaiting,
  bool Function()? stillWaiting,
  String? checkSource,
});

typedef _Captcha = ({
  String siteKey,
  Uri page,
  bool personWaiting,
  bool Function()? stillWaiting,
  String? checkSource,
});

/// Solves what a test says, and records what it was asked.
final class _FakeClearance implements ClearanceAccess {
  final pageChecks = <_PageCheck>[];
  final captchas = <_Captcha>[];
  bool Function(String body) isCheck = (body) =>
      body.contains('/.within.website/');
  Future<String?> Function() captchaAnswer = () async => 'tok';

  /// What [solveSite] answers: null unless a test sets it.
  SiteClearance? siteClearance;

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    pageChecks.add((
      url: url,
      statusCode: statusCode,
      body: body,
      headers: headers,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    ));
    return isCheck(body);
  }

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) {
    captchas.add((
      siteKey: siteKey,
      page: page,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    ));
    return captchaAnswer();
  }

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => siteClearance;
}

/// A real store that counts its reads by key.
final class _CountingStore extends ExtensionDataStore {
  _CountingStore(super.db);

  int gets = 0;

  @override
  Future<String?> get(String key) {
    gets++;
    return super.get(key);
  }
}

/// A bridge over fake ports and a real store on an in-memory database.
final class _Rig {
  _Rig() {
    data = ExtensionDataStore(_db);
    bridge = MainBridge(
      http: http,
      clearance: clearance,
      data: data,
      log: (line, {bool warning = false}) => logs.add(line),
    );
  }

  final _db = AppDatabase.memory();
  final http = _FakeHttp();
  final clearance = _FakeClearance();
  final logs = <String>[];
  final replies = <BridgeReply>[];
  late final ExtensionDataStore data;
  late final MainBridge bridge;
  var _lastId = 0;

  SkyStreamBridgeSlot attach(String packageName) => bridge.attach(
    _owner(packageName),
    kind: JsSlotKind.skyStream,
    preferences: const {},
    reply: replies.add,
    holdClock: _noHold,
  ) as SkyStreamBridgeSlot;

  /// Hands [slot] one call, as its worker forwards it, and waits until the
  /// call is answered or dropped. Its reply, or null when there was none.
  Future<BridgeReply?> call(
    BridgeSlot slot,
    String channel,
    Map<String, Object?> payload,
  ) async {
    final id = ++_lastId + 1000;
    await slot.handle(BridgeCall(id, 1, channel, payload));
    return replies.where((reply) => reply.bridgeId == id).singleOrNull;
  }

  BridgeReply replyTo(int bridgeId) =>
      replies.singleWhere((reply) => reply.bridgeId == bridgeId);

  Future<void> close() => _db.close();
}

/// A `skyStream` bridge slot never holds its run clock (Ruling 2E-3).
void _noHold({required bool held}) {}

/// The worker's entry for these tests: [jsWorkerMain], with the decode hook
/// sending the name of the isolate each body was decoded in.
void _probedWorkerMain((SendPort, SendPort) ports) {
  final (events, probe) = ports;
  debugOnBodyDecoded = (bytes) =>
      probe.send((Isolate.current.debugName, bytes));
  jsWorkerMain(events);
}

/// A worker isolate named `js-worker-test`, as the pool names its workers
/// `js-worker-<n>`, with the pool's routing in miniature: each slot's bridge
/// calls go to its BridgeSlot, and the answers back to the worker.
final class _Worker {
  _Worker._(
    this._rig,
    this._isolate,
    this._events,
    this._probe,
    this._errors,
    this._exits,
  );

  static Future<_Worker> spawn(_Rig rig) async {
    final events = ReceivePort();
    final probe = ReceivePort();
    final errors = ReceivePort();
    final exits = ReceivePort();
    final isolate = await Isolate.spawn(
      _probedWorkerMain,
      (events.sendPort, probe.sendPort),
      onError: errors.sendPort,
      onExit: exits.sendPort,
      debugName: 'js-worker-test',
    );
    final worker = _Worker._(rig, isolate, events, probe, errors, exits);
    events.listen(worker._receive);
    probe.listen((message) => worker.decodes.add(message! as (String?, int)));
    errors.listen(worker.crashes.add);
    exits.listen((_) {
      if (!worker._exited.isCompleted) worker._exited.complete();
    });
    final ready = await worker.next<WorkerReady>((_) => true);
    worker._port = ready.port;
    return worker;
  }

  final _Rig _rig;
  final Isolate _isolate;
  final ReceivePort _events;
  final ReceivePort _probe;
  final ReceivePort _errors;
  final ReceivePort _exits;
  final _exited = Completer<void>();
  late final SendPort _port;
  final _slots = <int, BridgeSlot>{};
  final _waiters = <(bool Function(JsEvent), Completer<JsEvent>)>[];
  var _lastId = 0;

  /// Every message the worker sent, in order.
  final received = <Object?>[];

  /// Every body the worker decoded: the isolate the decode ran on, and the
  /// body's size.
  final decodes = <(String?, int)>[];

  /// Every answer the bridge sent the worker.
  final sentReplies = <BridgeReply>[];

  /// The errors the worker isolate reported.
  final crashes = <Object?>[];

  void send(JsRequest request) => _port.send(request);

  void _receive(Object? message) {
    received.add(message);
    if (message is BridgeCall) {
      final slot = _slots[message.slotId];
      if (slot != null) unawaited(slot.handle(message));
      return;
    }
    if (message is! JsEvent) return;
    for (final waiter in [..._waiters]) {
      if (waiter.$1(message)) {
        _waiters.remove(waiter);
        waiter.$2.complete(message);
      }
    }
  }

  Future<T> next<T extends JsEvent>(
    bool Function(T event) where, {
    Duration within = const Duration(seconds: 15),
  }) {
    bool matches(JsEvent event) => event is T && where(event);
    for (final message in received) {
      if (message is JsEvent && matches(message)) {
        return Future.value(message as T);
      }
    }
    final waiter = Completer<JsEvent>();
    _waiters.add((matches, waiter));
    return waiter.future
        .timeout(
          within,
          onTimeout: () =>
              throw TimeoutException('no $T within $within, after $received'),
        )
        .then((event) => event as T);
  }

  /// Opens slot [slotId] for [packageName], with its bridge slot and its
  /// preference snapshot: [preferences], or the package's stored ones.
  Future<SkyStreamBridgeSlot> open(
    int slotId,
    String packageName, {
    Map<String, String>? preferences,
  }) async {
    final owner = _owner(packageName);
    final slot = _rig.bridge.attach(
      owner,
      kind: JsSlotKind.skyStream,
      preferences: const {},
      reply: (reply) {
        sentReplies.add(reply);
        _port.send(reply);
      },
      holdClock: _noHold,
    ) as SkyStreamBridgeSlot;
    _slots[slotId] = slot;
    send(
      OpenSlot(
        slotId,
        JsSlotKind.skyStream,
        memoryMb: 64,
        stackBytes: JsStackPolicy.maxStackBytes(),
        preferences: preferences ?? await _rig.bridge.preferencesOf(owner),
      ),
    );
    await next<SlotOpened>((event) => event.slotId == slotId);
    return slot;
  }

  Future<EvalDone> eval(int slotId, String namespace, String source) {
    final id = ++_lastId;
    send(
      EvalSource(
        id,
        slotId,
        namespace,
        source,
        deadlineNs: jsDeadlineIn(kLoadDeadline),
      ),
    );
    return next<EvalDone>((event) => event.requestId == id);
  }

  /// Evaluates [body] in [slotId] as namespace [namespace], wrapped as v2
  /// wraps a plugin, then installs the namespace's token.
  Future<void> load(int slotId, String namespace, String body) async {
    final wrapped = await eval(slotId, namespace, _wrap(namespace, body));
    expect(wrapped.error, isNull, reason: 'the plugin did not load');
    final installed = await eval(
      slotId,
      namespace,
      _slots[slotId]!.installScript(namespace),
    );
    expect(installed.error, isNull, reason: 'the token was not installed');
  }

  /// Calls [export] of [namespace] in [slotId], open in its bridge slot for
  /// as long as it runs, as the pool keeps it.
  Future<CallDone> call(
    int slotId,
    String namespace,
    String export, {
    String args = '[]',
    Duration deadline = const Duration(seconds: 10),
  }) async {
    final end = _slots[slotId]!.openCall(namespace, export);
    try {
      final id = ++_lastId;
      send(
        InvokeExport(
          id,
          slotId,
          namespace,
          export,
          args,
          deadlineNs: jsDeadlineIn(deadline),
        ),
      );
      return await next<CallDone>(
        (event) => event.callId == id,
        within: deadline + const Duration(seconds: 10),
      );
    } finally {
      end();
    }
  }

  Future<void> shutDown() async {
    if (!_exited.isCompleted) send(const Shutdown());
    await _exited.future.timeout(
      const Duration(seconds: 10),
      // Never Isolate.immediate: it ends the whole process while plugin JS
      // is inside a channel (Ruling 2D-29).
      onTimeout: () => _isolate.kill(priority: Isolate.beforeNextEvent),
    );
    for (final slot in _slots.values) {
      slot.close();
    }
    _events.close();
    _probe.close();
    _errors.close();
    _exits.close();
  }
}
