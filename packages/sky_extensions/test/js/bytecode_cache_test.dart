// The bytecode cache and the pool's one load per namespace (plan 2D-9,
// Ruling 2D-10). Each pool test runs real worker isolates on the host QuickJS
// library, which tool/check.sh points LIBQUICKJSC_TEST_PATH at. A worker's own
// counters (compiles, bytecode evaluations) reach the test through a channel.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async' show Completer, unawaited;
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart'
    show QuickJsRuntime2;
import 'package:flutter_test/flutter_test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show JsSlot, debugExtraChannels;
import 'package:sky_extensions/src/js/worker/polyfill_js.dart'
    show kSkyStreamScripts;

void main() {
  group('JsBytecodeCache', () {
    late Directory dir;
    late JsBytecodeCache cache;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('sky_bytecode_cache_test');
      cache = JsBytecodeCache(Directory('${dir.path}/cache/js'));
      addTearDown(() => dir.deleteSync(recursive: true));
    });

    String keyFor(
      String source, {
      String ns = 'p',
      int engine = 28,
      int w = 1,
      String build = 'quickjs-ng 0.17.0',
    }) => JsBytecodeCache.keyOf(
      source: source,
      wrapperVersion: w,
      namespace: ns,
      engineVersion: engine,
      engineBuild: build,
    );

    test('a key is the hex sha256 of its four parts, and each part counts', () {
      final key = keyFor('a');
      expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(key, keyFor('a'));
      expect(keyFor('b'), isNot(key));
      expect(keyFor('a', ns: 'q'), isNot(key));
      expect(keyFor('a', engine: 29), isNot(key));
      expect(keyFor('a', w: 2), isNot(key));
      // Ruling 2D-37: the engine's own version string counts too.
      expect(keyFor('a', build: 'quickjs-ng 0.18.0'), isNot(key));
      // Pinned: sha256 of the parts joined by NULs, in this order.
      expect(
        key,
        '1ced1a3ae9d21fae1a11aff0a6cf1159fb50146376107dcba5b86afbc2d13d2a',
      );
      // A pair that would collide with no separators: x1+2 and x+12.
      expect(keyFor('x1', w: 2), isNot(keyFor('x', w: 12)));
      // The parts are joined by NULs, so they cannot slide into each other.
      expect(keyFor('a', ns: 'bc'), isNot(keyFor('ab', ns: 'c')));
    });

    test('a write is read back, goes through .tmp, and leaves none', () async {
      final key = keyFor('a');
      final bytes = Uint8List.fromList([28, 1, 2, 3]);
      expect(await cache.read(key), isNull);
      await cache.write(key, bytes);
      expect(await cache.read(key), bytes);
      final names = cache.dir.listSync().map((e) => e.uri.pathSegments.last);
      expect(names, ['$key.qbc']);
    });

    test(
      'a missing, short, mismatched or random file reads as a miss',
      () async {
        final key = keyFor('a');
        final other = keyFor('b');
        await cache.write(other, Uint8List.fromList([28, 9, 9]));
        final file = File('${cache.dir.path}/$key.qbc');
        // Another key's whole file under this key's name.
        File('${cache.dir.path}/$other.qbc').copySync(file.path);
        expect(await cache.read(key), isNull);
        // Truncated: shorter than the header, and exactly the header.
        file.writeAsBytesSync(utf8.encode(key).sublist(0, 10));
        expect(await cache.read(key), isNull);
        file.writeAsBytesSync(utf8.encode(key));
        expect(await cache.read(key), isNull);
        // Random bytes.
        final random = Random(7);
        file.writeAsBytesSync([
          for (var i = 0; i < 300; i++) random.nextInt(256),
        ]);
        expect(await cache.read(key), isNull);
        // Empty.
        file.writeAsBytesSync(const []);
        expect(await cache.read(key), isNull);
      },
    );

    test('remove deletes the file, and a missing one is no error', () async {
      final key = keyFor('a');
      await cache.write(key, Uint8List.fromList([28, 1]));
      await cache.remove(key);
      expect(await cache.read(key), isNull);
      await cache.remove(key);
    });

    test('totalBytes counts the cache\'s own files, and clear deletes them '
        'and nothing else', () async {
      expect(await cache.totalBytes(), 0);
      await cache.clear();
      await cache.write(keyFor('a'), Uint8List(100));
      await cache.write(keyFor('b'), Uint8List(50));
      File('${cache.dir.path}/${keyFor('c')}.qbc.tmp').writeAsBytesSync([1]);
      File('${cache.dir.path}/note.txt').writeAsBytesSync([1, 2]);
      Directory('${cache.dir.path}/folder.qbc').createSync();
      expect(await cache.totalBytes(), 64 + 100 + 64 + 50 + 1);

      await cache.clear();

      expect(await cache.totalBytes(), 0);
      expect(cache.dir.listSync().map((e) => e.path.split('/').last).toSet(), {
        'note.txt',
        'folder.qbc',
      });
      expect(await cache.read(keyFor('a')), isNull);
      await cache.write(keyFor('a'), Uint8List.fromList([28, 1]));
      expect(await cache.read(keyFor('a')), [28, 1]);
    });

    test('a file that cannot be deleted does not keep the others, and is '
        'told', () async {
      await cache.write(keyFor('a'), Uint8List(1));
      await cache.write(keyFor('b'), Uint8List(1));
      await cache.write(keyFor('c'), Uint8List(1));
      final held = '${cache.dir.path}/${keyFor('b')}.qbc';
      Process.runSync('chflags', ['uchg', held]);
      addTearDown(() => Process.runSync('chflags', ['nouchg', held]));
      await expectLater(cache.clear(), throwsA(isA<FileSystemException>()));
      expect(cache.dir.listSync().map((e) => e.path), [held]);
    }, skip: Platform.isMacOS ? false : 'only macOS locks one file for good');

    test('a key that is not a digest never names a path', () async {
      expect(() => cache.read('../x'), throwsArgumentError);
      expect(() => cache.remove('a/b'), throwsArgumentError);
    });
  });

  group('the pool with a cache (Ruling 2D-10)', () {
    test('a second open of the same plugin text evaluates from bytes: no '
        'compile, no text parse', () async {
      final dir = _tempDir();
      final first = _rig(dir);
      final a = await first.load('com.a');
      expect(await first.call(a, 'echo', args: ['1']), 'com_a:1');
      expect(await first.counters(a, 'com_a'), {
        'compiles': 1,
        'textEvals': 0,
        'bytecodeEvals': 1,
        'polyfillCompiles': kSkyStreamScripts.length,
        'polyfillTextEvals': 0,
        'polyfillBytecodeEvals': kSkyStreamScripts.length,
      });
      await first.eventually(() => _files(dir).length == 1);
      await first.close();

      final second = _rig(dir);
      final b = await second.load('com.a');
      expect(await second.call(b, 'echo', args: ['2']), 'com_a:2');
      final seen = await second.counters(b, 'com_a');
      expect(seen['compiles'], 0, reason: 'a hit parses nothing');
      expect(seen['textEvals'], 0);
      expect(seen['bytecodeEvals'], 1);
      expect(_files(dir), hasLength(1));
    });

    test('a changed base URL inside the text, or a changed namespace, misses '
        '(Review Focus 4) and runs the new text', () async {
      final dir = _tempDir();
      Future<(Object?, Map<String, int>)> run(String ns, String url) async {
        final rig = _rig(dir);
        final slot = await rig.pool.openSlot(
          _id('com.a'),
          JsSlotKind.skyStream,
          preferences: const {},
        );
        await rig.pool.evalIn(slot, ns, _plugin(ns, url));
        final answer = await rig.pool.invoke(
          slot,
          ns,
          'base',
          const [],
          priority: CallPriority.onScreen,
          scope: CallScope(),
        );
        final counters = await rig.counters(slot, ns);
        await rig.close();
        return (answer, counters);
      }

      final (one, firstCounters) = await run('ns', 'https://one.test');
      expect(one, 'https://one.test');
      expect(firstCounters['compiles'], 1);
      final (again, hit) = await run('ns', 'https://one.test');
      expect(again, 'https://one.test');
      expect(hit['compiles'], 0);
      final (two, changedUrl) = await run('ns', 'https://two.test');
      expect(two, 'https://two.test', reason: 'today\'s stale base URL, fixed');
      expect(changedUrl['compiles'], 1);
      final (_, changedNamespace) = await run('other', 'https://one.test');
      expect(changedNamespace['compiles'], 1);
      await _eventually(() => _files(dir).length == 3);
      expect(_files(dir), hasLength(3));
    });

    group('a file the cache cannot use falls back and is rewritten', () {
      for (final damage in [
        'another key\'s header',
        'a truncated file',
        'random bytes',
        'its own header over a body of the wrong version',
        'its own header, one byte flipped mid-body',
        'its own header, body cut short',
      ]) {
        test(damage, () async {
          final dir = _tempDir();
          final seed = _rig(dir);
          await seed.load('com.a');
          await seed.eventually(() => _onlyQbc(dir) != null);
          final engine = await _engineVersionOf(dir);
          await seed.close();
          final key = _keyOf('com.a', engine);
          final file = File('${dir.path}/$key.qbc');
          final good = file.readAsBytesSync();
          expect(good.length, greaterThan(64 + 40), reason: 'a real seed');
          final random = Random(3);
          file.writeAsBytesSync(switch (damage) {
            'another key\'s header' => [
              ...ascii.encode('0' * 64),
              ...good.sublist(64),
            ],
            'a truncated file' => good.sublist(0, 30),
            'random bytes' => [
              for (var i = 0; i < 400; i++) random.nextInt(256),
            ],
            'its own header, one byte flipped mid-body' => [
              ...good,
            ]..[64 + (good.length - 64) ~/ 2] ^= 0x10,
            'its own header, body cut short' => good.sublist(
              0,
              good.length - 40,
            ),
            _ => [...good.sublist(0, 64), 99, 1, 2, 3, 4, 5, 6, 7, 8],
          });

          final rig = _rig(dir);
          final again = await rig.load('com.a');
          expect(await rig.call(again, 'echo', args: ['x']), 'com_a:x');
          final seen = await rig.counters(again, 'com_a');
          expect(seen['compiles'], 1, reason: 'it ran the new compile');
          expect(
            seen['bytecodeEvals'],
            damage.startsWith('its own') ? 2 : 1,
            reason: 'a rejected body is tried, then replaced',
          );
          // Rewritten (the pool's write is not awaited): a third open is a
          // hit.
          await rig.eventually(() => _same(file.readAsBytesSync(), good));
          await rig.close();
          final third = _rig(dir);
          final c = await third.load('com.a');
          expect(await third.call(c, 'echo', args: ['y']), 'com_a:y');
          expect((await third.counters(c, 'com_a'))['compiles'], 0);
        });
      }
    });

    test('the calling isolate never compiles (Review Focus 5)', () async {
      final dir = _tempDir();
      final rig = _rig(dir);
      final before = JsSlot.debugCompiles;
      final slot = await rig.load('com.a');
      expect(await rig.call(slot, 'where'), startsWith('js-worker-'));
      expect(Isolate.current.debugName, isNot(startsWith('js-worker-')));
      expect(JsSlot.debugCompiles, before);
      expect(JsSlot.debugPolyfillCompiles, 0);
      expect(
        (await rig.counters(slot, 'com_a'))['compiles'],
        1,
        reason: 'the worker did',
      );
    });

    test('the polyfill compiles once per worker, however many slots', () async {
      final dir = _tempDir();
      final rig = _rig(dir, jsConcurrency: 1);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final c = await rig.load('com.c');
      expect(rig.pool.stats.slotsPerWorker, [3]);
      final seen = await rig.counters(c, 'com_c');
      expect(seen['polyfillCompiles'], kSkyStreamScripts.length);
      // Item 8c: no slot ran a polyfill as text; each ran its compiled copy.
      expect(seen['polyfillTextEvals'], 0);
      expect(seen['polyfillBytecodeEvals'], 3 * kSkyStreamScripts.length);
      expect(await rig.call(a, 'echo', args: ['a']), 'com_a:a');
      expect(await rig.call(b, 'echo', args: ['b']), 'com_b:b');
    });

    test('a pool with no cache evaluates text, as before', () async {
      final rig = _rig(null);
      final slot = await rig.load('com.a');
      expect(await rig.call(slot, 'echo', args: ['t']), 'com_a:t');
      final seen = await rig.counters(slot, 'com_a');
      expect(seen['compiles'], 0);
      expect(seen['bytecodeEvals'], 0);
    });
  });

  group('one load per namespace', () {
    test('a call sent while its namespace loads waits for the load, and two '
        'concurrent first loads evaluate the source once', () async {
      final dir = _tempDir();
      final rig = _rig(dir);
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      final source = _plugin('com_a', 'https://a.test');
      final one = rig.pool.evalIn(slot, 'com_a', source);
      final two = rig.pool.evalIn(slot, 'com_a', source);
      expect(identical(one, two), isTrue, reason: 'one future per namespace');
      // Sent before the load ends: it must not reach the worker between the
      // source and the install script.
      final call = rig.call(slot, 'echo', args: ['early']);
      expect(await call, 'com_a:early');
      await Future.wait([one, two]);
      // A third, after it ended, loads nothing either.
      await rig.pool.evalIn(slot, 'com_a', source);
      expect((await rig.counters(slot, 'com_a'))['compiles'], 1);
      await rig.eventually(() => _files(dir).length == 1);
    });

    test('a failed load leaves no entry, its waiting call fails with the '
        'load, and a corrected load then works', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      final broken = rig.pool.evalIn(slot, 'com_a', 'this is not (javascript');
      final call = rig.call(slot, 'echo', args: ['x']);
      await expectLater(broken, throwsA(isA<ExtensionFailed>()));
      await expectLater(call, throwsA(isA<ExtensionFailed>()));
      await rig.pool.evalIn(slot, 'com_a', _plugin('com_a', 'https://a.test'));
      expect(await rig.call(slot, 'echo', args: ['ok']), 'com_a:ok');
    });

    test('a reopen replays the kept source from bytes', () async {
      final dir = _tempDir();
      final rig = _rig(dir, jsConcurrency: 1);
      final slot = await rig.load('com.a');
      expect(await rig.call(slot, 'echo', args: ['1']), 'com_a:1');
      await rig.killWorker();
      expect(await rig.call(slot, 'echo', args: ['2']), 'com_a:2');
      // A new worker has new counters: the replay compiled nothing.
      final seen = await rig.counters(slot, 'com_a');
      expect(seen['compiles'], 0);
      expect(seen['bytecodeEvals'], 1);
    });
  });
  group('fix round 1', () {
    test('a cached load that runs out of memory keeps its file: only '
        'rejected bytes are removed (item 1)', () async {
      final dir = _tempDir();
      const source =
          'globalThis.big = new Uint8Array(512 * 1024 * 1024).length;';
      final file = _seed(dir, source, 'com_a');
      final before = file.readAsBytesSync();
      final rig = _rig(dir);
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      // It climbs 64, 128 and 256 MB from its cached bytes, and still does
      // not fit (Ruling 2D-39).
      await expectLater(
        rig.pool.evalIn(slot, 'com_a', source),
        throwsA(isA<ExtensionTooLarge>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(file.existsSync(), isTrue, reason: 'an OOM is no bad cache');
      expect(file.readAsBytesSync(), before);
    });

    // The removal guard's other half: only a script error from cached bytes
    // says they are bad. A cached load that is killed, or times out, keeps its
    // file.
    test('a cached load whose slot is killed keeps its file', () async {
      final dir = _tempDir();
      final source = _plugin('com_a', 'https://a.test');
      final file = _seed(dir, source, 'com_a');
      final before = file.readAsBytesSync();
      final rig = _rig(dir);
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      QuickJsRuntime2.killAt(slot.debugKillFlagAddress!);
      await expectLater(
        rig.pool.evalIn(slot, 'com_a', source),
        throwsA(
          isA<ExtensionCrashed>().having(
            (failure) => failure.message,
            'message',
            endsWith(': killed'),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(file.existsSync(), isTrue, reason: 'a kill is no bad cache');
      expect(file.readAsBytesSync(), before);
    });

    test('a call that waited for a load that a worker death replaced '
        'answers from the new worker (item 2)', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.load('com.a');
      final first = rig.pool.evalIn(slot, 'nsb', _slow('nsb', 800));
      unawaited(first.then<void>((_) {}, onError: (Object _) {}));
      final call = rig.pool.invoke(
        slot,
        'nsb',
        'echo',
        const ['x'],
        priority: CallPriority.onScreen,
        scope: CallScope(),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      rig.kill();
      final second = rig.pool.evalIn(
        slot,
        'nsb',
        _plugin('nsb', 'https://b.test'),
      );
      expect(await call, 'nsb:x');
      await second;
      expect(rig.spawned, ['js-worker-0', 'js-worker-0']);
    });

    test('a call waiting for a long load holds no lane slot: another '
        "plugin's call starts at once (Ruling 2D-35)", () async {
      final rig = _rig(_tempDir(), jsConcurrency: 2, lane: 1);
      final a = await rig.load('com.a');
      final b = await rig.pool.openSlot(
        _id('com.b'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      expect(rig.pool.stats.slotsPerWorker, [1, 1]);
      final load = rig.pool.evalIn(b, 'com_b', _slow('com_b', 1500));
      final waiting = rig.call(b, 'echo', args: ['b']);
      final watch = Stopwatch()..start();
      expect(await rig.call(a, 'echo', args: ['a']), 'com_a:a');
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 1000)),
        reason: 'the lane\'s one slot was free',
      );
      await load;
      expect(await waiting, 'com_b:b');
    });

    test('a failed load leaves no entry: a retry compiles again, and a call '
        'with no new load fails "not found", not with the load\'s text '
        '(item 8a)', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.load('com.a');
      const broken = 'this is not (javascript';
      await expectLater(
        rig.pool.evalIn(slot, 'nsb', broken),
        throwsA(isA<ExtensionFailed>()),
      );
      await expectLater(
        rig.pool.evalIn(slot, 'nsb', broken),
        throwsA(isA<ExtensionFailed>()),
      );
      await expectLater(
        rig.pool.invoke(
          slot,
          'nsb',
          'echo',
          const ['x'],
          priority: CallPriority.onScreen,
          scope: CallScope(),
        ),
        throwsA(
          isA<ExtensionFailed>().having(
            (f) => f.message,
            'message',
            contains('not found'),
          ),
        ),
      );
      // com_a's own load compiled once; each broken attempt compiled again.
      expect((await rig.counters(slot, 'com_a'))['compiles'], 3);
    });
    test('two writers of one key start one write, and leave one good file and '
        'no .tmp (item 4)', () async {
      final dir = _tempDir();
      final gate = Completer<void>();
      final rig = _rig(dir, jsConcurrency: 2, holdWrites: gate.future);
      // After the rig, so it runs first: close() waits for writes in flight.
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });
      final source = _plugin('ns', 'https://a.test');
      final slots = [
        for (final name in ['com.a', 'com.b'])
          await rig.pool.openSlot(
            _id(name),
            JsSlotKind.skyStream,
            preferences: const {},
          ),
      ];
      expect(rig.pool.stats.slotsPerWorker, [1, 1]);
      await Future.wait([
        for (final slot in slots) rig.pool.evalIn(slot, 'ns', source),
      ]);
      expect(rig.pool.debugCacheWritesStarted, 1);
      gate.complete();
      await rig.eventually(() => _onlyQbc(dir) != null);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(_files(dir), hasLength(1), reason: 'one .qbc and no .tmp');
      expect(_files(dir).single, endsWith('.qbc'));
      expect(rig.pool.debugCacheWritesStarted, 1);
    });

    test('a reopen computes no key, and a first load and call do not wait '
        'for the cache write (Ruling 2D-36)', () async {
      final dir = _tempDir();
      final gate = Completer<void>();
      final rig = _rig(dir, holdWrites: gate.future);
      // After the rig, so it runs first: close() waits for writes in flight.
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });
      final slot = await rig.load('com.a');
      expect(await rig.call(slot, 'echo', args: ['1']), 'com_a:1');
      expect(
        _files(dir),
        isEmpty,
        reason: 'the write is held, and nothing waited for it',
      );
      expect(rig.pool.debugKeysComputed, 1);
      await rig.killWorker();
      expect(await rig.call(slot, 'echo', args: ['2']), 'com_a:2');
      expect(rig.pool.debugKeysComputed, 1, reason: 'the kept key was reused');
    });

    // Ruling 2D-53: a key hashes the whole wrapped text, 11.8 ms a MB on an
    // M1, so it is never hashed on the calling isolate.
    test('a first load hashes its key off the calling isolate', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.load('com.a');
      expect(await rig.call(slot, 'echo', args: ['1']), 'com_a:1');
      expect(rig.pool.debugKeysComputed, 1);
      expect(rig.pool.debugKeyIsolate, isNotNull);
      expect(rig.pool.debugKeyIsolate, isNot(Isolate.current.debugName));
    });

    test('another engine version string misses, and the old file is left '
        '(Ruling 2D-37)', () async {
      final dir = _tempDir();
      Future<Map<String, int>> run(void Function(SendPort) entry) async {
        final rig = _rig(dir, entry: entry);
        final slot = await rig.load('com.a');
        final seen = await rig.counters(slot, 'com_a');
        await rig.eventually(() => _files(dir).any((n) => n.endsWith('.qbc')));
        await rig.close();
        return seen;
      }

      expect((await run(_workerMain))['compiles'], 1);
      expect((await run(_otherBuildWorkerMain))['compiles'], 1);
      expect((await run(_workerMain))['compiles'], 0, reason: 'its own hit');
      await _eventually(() => _files(dir).length == 2);
      expect(_files(dir), hasLength(2));
    });
  });

  group('fix round 3', () {
    test('close() finishes within its bound when a cache write never does, '
        'and says how many it left (round 3)', () async {
      final dir = _tempDir();
      final never = Completer<void>();
      final rig = _rig(
        dir,
        holdWrites: never.future,
        drain: const Duration(milliseconds: 300),
      );
      final slot = await rig.load('com.a');
      expect(await rig.call(slot, 'echo', args: ['1']), 'com_a:1');
      expect(rig.pool.debugCacheWritesStarted, 1);
      final watch = Stopwatch()..start();
      await rig.close().timeout(
        const Duration(seconds: 5),
        onTimeout: () => fail('close() hung on a write that never ends'),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(
        rig.logs.where((line) => line.contains('1 cache write')),
        isNotEmpty,
        reason: 'the warning counts the writes left, and names nothing else',
      );
      // The close started no write of its own. This does not reach the pool's
      // refusal of a write after close: a load starts its write in the same
      // continuation as its install script's answer, so no close can come
      // between them.
      expect(rig.pool.debugCacheWritesStarted, 1);
    });
  });

  group('fix round 2', () {
    test('after the first load, a call leaves nothing on its caller\'s scope: '
        'no race, no listener (round 2, Important)', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.load('com.a');
      final longLived = CallScope();
      final waits = rig.pool.debugLoadWaits;
      for (var i = 0; i < 50; i++) {
        await rig.pool.invoke(
          slot,
          'com_a',
          'echo',
          ['x'],
          priority: CallPriority.onScreen,
          scope: longLived,
        );
      }
      expect(rig.pool.debugLoadWaits, waits, reason: 'a done load is no wait');
      expect(longLived.debugChildCount, 0);
    });

    test('a call waiting on a running load waits through a child scope that '
        'is detached after (round 2)', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      final load = rig.pool.evalIn(slot, 'com_a', _slow('com_a', 600));
      final longLived = CallScope();
      final call = rig.pool.invoke(
        slot,
        'com_a',
        'echo',
        ['x'],
        priority: CallPriority.onScreen,
        scope: longLived,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(longLived.debugChildCount, 1, reason: 'the wait\'s child scope');
      await load;
      expect(await call, 'com_a:x');
      expect(longLived.debugChildCount, 0);
    });

    test('a call waiting on a slow load ends ExtensionCancelled at once when '
        'its scope is cancelled (round 2, Minor 2)', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      final load = rig.pool.evalIn(slot, 'com_a', _slow('com_a', 1500));
      final scope = CallScope();
      final call = rig.pool.invoke(
        slot,
        'com_a',
        'echo',
        ['x'],
        priority: CallPriority.onScreen,
        scope: scope,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final watch = Stopwatch()..start();
      scope.cancel();
      await expectLater(call, throwsA(isA<ExtensionCancelled>()));
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
      await load;
    });

    test('a call waiting on a slow load ends ExtensionCancelled at once when '
        'its slot is closed (round 2, Minor 2)', () async {
      final rig = _rig(_tempDir());
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      final load = rig.pool.evalIn(slot, 'com_a', _slow('com_a', 1500));
      unawaited(load.then<void>((_) {}, onError: (Object _) {}));
      final call = rig.pool.invoke(
        slot,
        'com_a',
        'echo',
        ['x'],
        priority: CallPriority.onScreen,
        scope: CallScope(),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final watch = Stopwatch()..start();
      final ended = expectLater(call, throwsA(isA<ExtensionCancelled>()));
      await rig.pool.closeSlot(slot);
      await ended;
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
    });

    test('a worker whose polyfill compiles all fail still reads the engine '
        'version, so its loads are cached (round 2, Minor 1)', () async {
      final dir = _tempDir();
      final rig = _rig(dir, entry: _failingPolyfillWorkerMain);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      expect(await rig.call(a, 'echo', args: ['a']), 'com_a:a');
      expect(await rig.call(b, 'echo', args: ['b']), 'com_b:b');
      final seen = await rig.counters(b, 'com_b');
      expect(seen['polyfillTextEvals'], kSkyStreamScripts.length * 2);
      await rig.eventually(
        () => _files(dir).where((n) => n.endsWith('.qbc')).length == 2,
      );
    });
  });
}

// -- Rig ----------------------------------------------------------------------

Directory _tempDir() {
  final dir = Directory.systemTemp.createTempSync('sky_bytecode_pool_test');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

Future<void> _eventually(bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 10)) fail('it never happened');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

bool _same(List<int> a, List<int> b) =>
    a.length == b.length &&
    Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

/// The one `.qbc` file name in [dir], once there is one.
String? _onlyQbc(Directory dir) {
  final names = _files(dir).where((n) => n.endsWith('.qbc'));
  return names.length == 1 ? names.single : null;
}

List<String> _files(Directory dir) => [
  for (final entry in dir.listSync())
    if (entry is File) entry.uri.pathSegments.last,
];

ExtensionId _id(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

String _nsOf(String packageName) => packageName.replaceAll('.', '_');

/// The engine's bytecode version: the first byte after the header of the one
/// file in [dir].
Future<int> _engineVersionOf(Directory dir) async {
  final file = dir.listSync().whereType<File>().single;
  return file.readAsBytesSync()[64];
}

String _keyOf(String packageName, int engine) {
  final ns = _nsOf(packageName);
  return JsBytecodeCache.keyOf(
    source: _plugin(ns, 'https://a.test'),
    wrapperVersion: kJsWrapperVersion,
    namespace: ns,
    engineVersion: engine,
    engineBuild: QuickJsRuntime2.engineVersion(),
  );
}

/// [_plugin] behind a top level that spins for [ms]: a long load.
String _slow(String namespace, int ms) =>
    'var t0 = Date.now(); while (Date.now() - t0 < $ms) {}\n'
    '${_plugin(namespace, 'https://slow.test')}';

/// Writes the cache file a first load of [source] under [namespace] would:
/// compiled here, in the test isolate, which is a test's own business.
File _seed(Directory dir, String source, String namespace) {
  final runtime = QuickJsRuntime2();
  final Uint8List bytes;
  try {
    bytes = runtime.compileToBytes(source)!;
  } finally {
    runtime.dispose();
  }
  final key = JsBytecodeCache.keyOf(
    source: source,
    wrapperVersion: kJsWrapperVersion,
    namespace: namespace,
    engineVersion: bytes.first,
    engineBuild: QuickJsRuntime2.engineVersion(),
  );
  final file = File('${dir.path}/$key.qbc')
    ..writeAsBytesSync([...ascii.encode(key), ...bytes]);
  return file;
}

/// A plugin whose text holds [base], as the wrapper holds the custom base URL.
String _plugin(String namespace, String base) =>
    '''
globalThis[${jsonEncode(namespace)}] = {
  echo: function (value, cb) { cb(${jsonEncode('$namespace:')} + value); },
  base: function (cb) { cb(${jsonEncode(base)}); },
  where: function (cb) { cb(sendMessage('test_isolate', JSON.stringify({}))); },
  counters: function (cb) {
    cb(sendMessage('test_counters', JSON.stringify({})));
  }
};
''';

Map<String, Object? Function(Object? args)> _channels() => {
  'test_isolate': (_) => Isolate.current.debugName,
  'test_counters': (_) => jsonEncode({
    'compiles': JsSlot.debugCompiles,
    'textEvals': JsSlot.debugTextEvals,
    'bytecodeEvals': JsSlot.debugBytecodeEvals,
    'polyfillCompiles': JsSlot.debugPolyfillCompiles,
    'polyfillTextEvals': JsSlot.debugPolyfillTextEvals,
    'polyfillBytecodeEvals': JsSlot.debugPolyfillBytecodeEvals,
  }),
};

/// A worker whose engine reports another version string (Ruling 2D-37).
void _otherBuildWorkerMain(SendPort events) {
  JsSlot.debugEngineBuild = 'another-engine 9.9';
  _workerMain(events);
}

/// A worker whose first polyfill compiles all fail (round 2, Minor 1).
void _failingPolyfillWorkerMain(SendPort events) {
  JsSlot.debugFailPolyfillCompiles = kSkyStreamScripts.length;
  _workerMain(events);
}

void _workerMain(SendPort events) {
  debugExtraChannels = _channels();
  jsWorkerMain(events);
}

Future<Isolate> _spawn(
  void Function(SendPort) entry,
  SendPort events, {
  required SendPort onExit,
  required SendPort onError,
  required String debugName,
}) => Isolate.spawn(
  entry,
  events,
  onExit: onExit,
  onError: onError,
  errorsAreFatal: true,
  debugName: debugName,
);

_Rig _rig(
  Directory? dir, {
  int jsConcurrency = 1,
  int lane = 4,
  Future<void>? holdWrites,
  Duration? drain,
  void Function(SendPort) entry = _workerMain,
}) {
  final rig = _Rig(dir, jsConcurrency, lane, holdWrites, drain, entry);
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig(
    Directory? dir,
    int jsConcurrency,
    int lane,
    Future<void>? holdWrites,
    Duration? drain,
    void Function(SendPort) entry,
  ) : scheduler = LaneScheduler(
        limits: LaneLimits(js: lane, cloudstream: 1, http: 4),
      ) {
    bridge = MainBridge(
      http: _NoHttp(),
      clearance: _NoClearance(),
      data: ExtensionDataStore(_db),
      log: (line, {bool warning = false}) => logs.add(line),
    );
    pool = JsPool(
      scheduler: scheduler,
      limits: RuntimeLimits(
        jsConcurrency: jsConcurrency,
        cs3Concurrency: 1,
        jsHeapStartMb: 64,
        jsHeapSafeMaxMb: 256,
        botCheckPages: 1,
        imageMemoryCacheMb: 32,
      ),
      bridge: bridge,
      failures: ExtensionFailureStore(_db),
      reportError: (worker, error, stack) {},
      log: (line, {bool warning = false}) => logs.add(line),
      cache: dir == null ? null : JsBytecodeCache(dir),
      holdCacheWrites: holdWrites,
      cacheDrainTimeout: drain ?? const Duration(seconds: 2),
      spawnWorker:
          (events, {required onExit, required onError, required debugName}) {
            return _spawn(
              entry,
              events,
              onExit: onExit,
              onError: onError,
              debugName: debugName,
            ).then((isolate) {
              _isolates[debugName] = isolate;
              spawned.add(debugName);
              return isolate;
            });
          },
    );
  }

  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final MainBridge bridge;
  late final JsPool pool;
  final _isolates = <String, Isolate>{};
  final spawned = <String>[];
  final logs = <String>[];
  bool _closed = false;

  Future<JsSlotRef> load(String packageName) async {
    final slot = await pool.openSlot(
      _id(packageName),
      JsSlotKind.skyStream,
      preferences: const {},
    );
    final ns = _nsOf(packageName);
    await pool.evalIn(slot, ns, _plugin(ns, 'https://a.test'));
    return slot;
  }

  Future<Object?> call(
    JsSlotRef slot,
    String export, {
    List<Object?> args = const [],
  }) => pool.invoke(
    slot,
    _nsOf(slot.owner.id),
    export,
    args,
    priority: CallPriority.onScreen,
    scope: CallScope(),
  );

  /// The worker's counters, as [namespace]'s plugin reads them there.
  Future<Map<String, int>> counters(JsSlotRef slot, String namespace) async {
    final answer = await pool.invoke(
      slot,
      namespace,
      'counters',
      const [],
      priority: CallPriority.onScreen,
      scope: CallScope(),
    );
    return (jsonDecode(answer! as String) as Map<String, Object?>)
        .cast<String, int>();
  }

  Future<void> eventually(bool Function() done) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed > const Duration(seconds: 10)) {
        fail('it never happened');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// Kills the worker at the default priority: it ends at its next event.
  void kill() => _isolates['js-worker-0']!.kill();

  Future<void> killWorker() async {
    _isolates['js-worker-0']!.kill();
    final watch = Stopwatch()..start();
    while (pool.stats.positions.first.running) {
      if (watch.elapsed > const Duration(seconds: 10)) fail('it never died');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await pool.close();
    await scheduler.close();
    await _db.close();
  }
}

final class _NoHttp implements ExtensionHttp {
  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async => throw const ExtensionHttpException('no network in this test');
}

final class _NoClearance implements ClearanceAccess {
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
  }) async => false;

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;
}
