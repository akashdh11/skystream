// The registry of SkyStream plugins over the pool (plan 2D-12): lazy
// registration (Ruling 2D-14), one slot per package shared by its namespaces
// (Rulings 2D-4 and 2D-44), the preference snapshot (Ruling 2D-12a),
// `preferencesChanged` (Ruling 2D-26), and the providers list with its cache
// (Rulings 2D-14, 2D-43 and 2D-44). Each test runs real worker isolates on the
// host QuickJS library.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import '../support/registry_reader.dart';
import 'skystream_rig.dart';

/// Reports what its wrapper gave it: the manifest's base URL and provider id,
/// and a preference by its key.
const _reporting = '''
function search(key, cb) {
  if (key === 'manifest') {
    cb(ok([item(manifest.baseUrl + '|' + manifest.providerId)]));
  } else {
    cb(ok([item(String(getPreference(key)))]));
  }
}
function load(url, cb) { return new Promise(function () {}); }
''';

/// A dynamic plugin (`"providers": []`) whose list is [providers].
String _dynamic(List<Map<String, Object?>> providers) =>
    '''
$_reporting
function getProviders(cb) { cb(ok(${jsonEncode(providers)})); }
''';

/// A plugin whose search answers [title] once its fetch has an answer: it is
/// held while the rig's HTTP holds.
String _heldSearch(String title) =>
    '''
function search(q, cb) {
  http_get('https://site.test/held', {}).then(function () {
    cb(ok([item('$title')]));
  });
}
''';

/// A manifest value that counts each time `jsonEncode` writes it.
final class _EncodeSpy {
  int encodes = 0;

  Object? toJson() {
    encodes++;
    return 'spy';
  }
}

void main() {
  test("the runtime takes its bridge from its pool: the pool's own, which "
      "also takes the snapshot of the pool's reopen (Ruling 2D-49)", () {
    final rig = skyRig();
    expect(rig.pool.bridge, same(rig.bridge));
  });

  group('registration (Ruling 2D-14)', () {
    test('register evaluates nothing: no worker starts, no slot opens, no call '
        'is made', () async {
      final rig = skyRig();
      await rig.runtime.register(rig.source(_reporting));
      await rig.runtime.register(
        rig.source(
          _dynamic([
            {'id': 'one'},
          ]),
          manifest: {'providers': <Object?>[]},
        ),
      );
      expect(rig.pool.stats.workers, 0);
      expect(rig.pool.stats.slotsPerWorker, [0]);
      expect(rig.scheduler.calls, isEmpty);
    });

    test(
      "a one-provider plugin's namespaces are its own and its settings', "
      "with the custom base URL; a static list's are its sub-providers', "
      'each with its base URL or provider id; an unknown one is null',
      () async {
        final rig = skyRig();
        final single = rig.source(
          _reporting,
          customBaseUrl: 'https://mirror.test',
        );
        await rig.runtime.register(single);
        final base = SkyStreamRuntime.baseNamespaceOf(single.packageName);
        Future<String> manifestOf(String namespace) async =>
            (await rig.runtime
                    .provider(namespace)!
                    .search('manifest', scope: CallScope()))
                .single
                .title;
        expect(await manifestOf(base), 'https://mirror.test|undefined');
        expect(
          await manifestOf(
            SkyStreamRuntime.settingsNamespaceOf(single.packageName),
          ),
          'https://mirror.test|undefined',
        );

        final static = rig.source(
          _reporting,
          customBaseUrl: 'https://mirror.test',
          manifest: {
            'providers': [
              {'id': 'alpha', 'name': 'Alpha', 'baseUrl': 'https://alpha.test'},
              {'id': 'beta.two', 'name': 'Beta'},
              {'name': 'no id'},
            ],
          },
        );
        await rig.runtime.register(static);
        final staticBase = SkyStreamRuntime.baseNamespaceOf(static.packageName);
        expect(rig.runtime.provider(staticBase), isNull);
        expect(
          await manifestOf('${staticBase}__alpha'),
          'https://alpha.test|undefined',
        );
        expect(
          await manifestOf('${staticBase}__beta_two'),
          'https://site.test|beta.two',
          reason:
              "v2 gives a sub-provider its own base URL, or its id, and "
              "never the person's custom one",
        );
        expect(
          await manifestOf(
            SkyStreamRuntime.settingsNamespaceOf(static.packageName),
          ),
          'https://mirror.test|undefined',
        );
        expect(rig.runtime.provider('no_such_namespace'), isNull);
      },
    );
  });

  group('the package slot (Rulings 2D-4 and 2D-44)', () {
    test('two namespaces of a package share one slot, and two concurrent first '
        'calls open one', () async {
      final rig = skyRig();
      final source = rig.source(_reporting);
      await rig.runtime.register(source);
      final base = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(source.packageName),
      )!;
      final settings = rig.runtime.provider(
        SkyStreamRuntime.settingsNamespaceOf(source.packageName),
      )!;
      await Future.wait([
        base.search('manifest', scope: CallScope()),
        settings.search('manifest', scope: CallScope()),
        base.search('manifest', scope: CallScope()),
      ]);
      expect(rig.pool.stats.slotsPerWorker, [1]);
    });

    test("the snapshot holds the package's preferences by their own keys, and "
        'leaves out its storage keys and the providers cache, at the first '
        'open and after a reopen', () async {
      final rig = skyRig();
      // Its name is its storage namespace, so its storage keys share its owner.
      const package = 'plainpkg';
      await rig.data.set('$package:mode', 'night');
      await rig.data.set('$package::token', 'stored');
      await rig.data.set('$package:$kSkyStreamProvidersKey', '{"version":1}');
      final provider = await rig.provider(_reporting, packageName: package);
      Future<String> read(String key) async =>
          (await provider.search(key, scope: CallScope())).single.title;
      Future<void> expectSnapshot() async {
        expect(await read('mode'), 'night');
        expect(await read(':token'), 'undefined');
        expect(await read(kSkyStreamProvidersKey), 'undefined');
      }

      await expectSnapshot();
      // Critical pressure unloads the idle slot; the next call reopens it.
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(rig.pool.stats.positions.single.loaded, 0);
      await expectSnapshot();
      expect(rig.pool.stats.positions.single.loaded, 1);
    });

    test('preferencesChanged closes the slot: a running call ends '
        'ExtensionCancelled, and the next call opens a fresh slot with a fresh '
        'snapshot (Ruling 2D-26)', () async {
      final rig = skyRig();
      final source = rig.source(_reporting);
      await rig.data.set('${source.packageName}:mode', 'a');
      await rig.runtime.register(source);
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(source.packageName),
      )!;
      Future<String> mode() async =>
          (await provider.search('mode', scope: CallScope())).single.title;
      expect(await mode(), 'a');
      final running = provider.load('u', scope: CallScope());
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.data.set('${source.packageName}:mode', 'b');
      rig.runtime.preferencesChanged(source.packageName);
      expect(await failureOf(running), isA<ExtensionCancelled>());
      expect(await mode(), 'b');
      expect(rig.pool.stats.slotsPerWorker, [1], reason: 'the old one is gone');
    });

    test('preferencesChanged during the open: the call waiting for it ends '
        'ExtensionCancelled, and its old snapshot is not kept', () async {
      final rig = skyRig();
      final source = rig.source(_reporting);
      await rig.data.set('${source.packageName}:mode', 'a');
      await rig.runtime.register(source);
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(source.packageName),
      )!;
      // The open reads its snapshot first, before this write lands.
      final first = expectLater(
        provider.search('mode', scope: CallScope()),
        throwsA(isA<ExtensionCancelled>()),
      );
      final write = rig.data.set('${source.packageName}:mode', 'b');
      rig.runtime.preferencesChanged(source.packageName);
      await write;
      await first;
      expect(
        (await provider.search('mode', scope: CallScope())).single.title,
        'b',
      );
      expect(rig.pool.stats.slotsPerWorker, [1]);
    });

    test(
      'preferencesChanged while the pool opens the slot: the slot that opens '
      'holds the old snapshot, so it is closed, and the call waiting for it '
      'ends ExtensionCancelled',
      () async {
        final rig = skyRig();
        final source = rig.source(_reporting);
        await rig.data.set('${source.packageName}:mode', 'a');
        await rig.runtime.register(source);
        final provider = rig.runtime.provider(
          SkyStreamRuntime.baseNamespaceOf(source.packageName),
        )!;
        final gate = rig.spawnGate = Completer<void>();
        final first = expectLater(
          provider.search('mode', scope: CallScope()),
          throwsA(isA<ExtensionCancelled>()),
        );
        // Placed, with its snapshot read: its worker has not started yet.
        await rig.eventually(() => rig.pool.stats.slotsPerWorker.first == 1);
        await rig.data.set('${source.packageName}:mode', 'b');
        rig.runtime.preferencesChanged(source.packageName);
        gate.complete();
        await first;
        expect(
          (await provider.search('mode', scope: CallScope())).single.title,
          'b',
        );
        expect(rig.pool.stats.slotsPerWorker, [
          1,
        ], reason: 'the stale one went');
      },
    );

    test('unregister closes the slot: a running call ends ExtensionCancelled, '
        'its namespaces go, and a provider held on to is refused', () async {
      final rig = skyRig();
      final source = rig.source(_reporting);
      await rig.runtime.register(source);
      final namespace = SkyStreamRuntime.baseNamespaceOf(source.packageName);
      final provider = rig.runtime.provider(namespace)!;
      final running = provider.load('u', scope: CallScope());
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.runtime.unregister(source.packageName);
      expect(await failureOf(running), isA<ExtensionCancelled>());
      expect(rig.runtime.provider(namespace), isNull);
      expect(
        rig.runtime.provider(
          SkyStreamRuntime.settingsNamespaceOf(source.packageName),
        ),
        isNull,
      );
      expect(
        await failureOf(provider.search('mode', scope: CallScope())),
        isA<ExtensionCancelled>(),
      );
      expect(rig.pool.stats.slotsPerWorker, [0]);
    });

    test(
      'a load that fails ExtensionFailed is remembered: later calls of its '
      'namespace fail at once with the same failure, and no load reaches a '
      'worker; after preferencesChanged it loads again (Ruling 2D-46)',
      () async {
        final rig = skyRig();
        // A syntax error: the wrapped text does not compile.
        final provider = await rig.provider(
          'function search(q, cb) { cb(ok([]); }',
        );
        final first = await failureOf(provider.search('q', scope: CallScope()));
        expect(first, failedWith(contains('SyntaxError')));
        final loads = rig.loadsSent;
        expect(loads, greaterThan(0));
        final second = await failureOf(
          provider.search('q', scope: CallScope()),
        );
        expect(second, failedWith(first.message));
        expect(rig.loadsSent, loads, reason: 'nothing reached a worker');
        expect(rig.scheduler.calls, isEmpty, reason: 'no call was made');
        rig.runtime.preferencesChanged(provider.owner.id);
        final third = await failureOf(provider.search('q', scope: CallScope()));
        expect(third, failedWith(first.message));
        expect(rig.loadsSent, greaterThan(loads), reason: 'it loaded again');
      },
    );

    test('an update that fixes a plugin whose load failed loads it', () async {
      final rig = skyRig();
      final broken = rig.source('function search(q, cb) { cb(ok([]); }');
      await rig.runtime.register(broken);
      final namespace = SkyStreamRuntime.baseNamespaceOf(broken.packageName);
      await failureOf(
        rig.runtime.provider(namespace)!.search('q', scope: CallScope()),
      );
      await rig.runtime.register(
        rig.source(
          "function search(q, cb) { cb(ok([item('fixed')])); }",
          packageName: broken.packageName,
          version: 2,
        ),
      );
      expect(
        (await rig.runtime.provider(namespace)!.search('q', scope: CallScope()))
            .single
            .title,
        'fixed',
      );
    });

    test('registering an unchanged source again keeps its registration and '
        'slot: a running call goes on, the providers stay, and nothing loads '
        'again', () async {
      final rig = skyRig();
      final source = rig.source(
        _reporting,
        customBaseUrl: 'https://mirror.test',
      );
      await rig.runtime.register(source);
      final namespace = SkyStreamRuntime.baseNamespaceOf(source.packageName);
      final provider = rig.runtime.provider(namespace)!;
      await provider.search('manifest', scope: CallScope());
      // A call of the package's settings namespace, in the same slot: one of
      // the namespace searched below would hold that namespace's turn.
      final scope = CallScope();
      final running = rig.runtime
          .provider(SkyStreamRuntime.settingsNamespaceOf(source.packageName))!
          .load('u', scope: scope);
      final ends = expectLater(running, throwsA(isA<ExtensionCancelled>()));
      var ended = false;
      unawaited(
        running
            .then<void>((_) {}, onError: (Object _) {})
            .whenComplete(() => ended = true),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      final loads = rig.loadsSent;
      // The same plugin, read again: equal, though not the same objects.
      await rig.runtime.register(
        rig.source(
          _reporting,
          packageName: source.packageName,
          customBaseUrl: 'https://mirror.test',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(ended, isFalse, reason: 'the running call goes on');
      expect(rig.runtime.provider(namespace), same(provider));
      expect(
        (await provider.search('manifest', scope: CallScope())).single.title,
        'https://mirror.test|undefined',
      );
      expect(rig.loadsSent, loads, reason: 'nothing loaded again');
      expect(rig.pool.stats.slotsPerWorker, [1]);
      scope.cancel();
      await ends;
    });

    // The final review's M1: a source registered again is told unchanged by
    // its manifest's key, made where the manifest was decoded, never by
    // encoding both manifests here, on the calling isolate.
    test('a source registered again with its manifest key unchanged encodes '
        'neither manifest on the calling isolate, and keeps its '
        'registration; another key replaces it', () async {
      final rig = skyRig();
      final spy = _EncodeSpy();
      const name = 'com.test.keyed';
      SkyStreamPluginSource keyed(String key) => SkyStreamPluginSource(
        packageName: name,
        version: 1,
        manifest: {'packageName': name, 'version': 1, 'spy': spy},
        script: '$skyPrelude\n$_reporting',
        manifestKey: key,
      );
      await rig.runtime.register(keyed('the key its worker made'));
      final namespace = SkyStreamRuntime.baseNamespaceOf(name);
      final provider = rig.runtime.provider(namespace)!;

      await rig.runtime.register(keyed('the key its worker made'));

      expect(rig.runtime.provider(namespace), same(provider));
      expect(spy.encodes, 0, reason: 'nothing encoded on this isolate');

      await rig.runtime.register(keyed('another key'));

      expect(rig.runtime.provider(namespace), isNot(same(provider)));
      expect(spy.encodes, 0);
    });

    test(
      'a source changed only in its custom base URL replaces it: a running '
      'call ends ExtensionCancelled, and the new URL is in its manifest',
      () async {
        final rig = skyRig();
        final source = rig.source(_reporting);
        await rig.runtime.register(source);
        final namespace = SkyStreamRuntime.baseNamespaceOf(source.packageName);
        final running = rig.runtime
            .provider(namespace)!
            .load('u', scope: CallScope());
        final ends = expectLater(running, throwsA(isA<ExtensionCancelled>()));
        await rig.eventually(() => rig.pool.stats.openCalls == 1);
        await rig.runtime.register(
          rig.source(
            _reporting,
            packageName: source.packageName,
            customBaseUrl: 'https://mirror.test',
          ),
        );
        await ends;
        expect(
          (await rig.runtime
                  .provider(namespace)!
                  .search('manifest', scope: CallScope()))
              .single
              .title,
          'https://mirror.test|undefined',
        );
      },
    );

    test('registering a package again replaces it: its slot closes, and the '
        'new text runs', () async {
      final rig = skyRig();
      final first = rig.source(
        "function search(q, cb) { cb(ok([item('v1')])); }",
      );
      await rig.runtime.register(first);
      final namespace = SkyStreamRuntime.baseNamespaceOf(first.packageName);
      expect(
        (await rig.runtime.provider(namespace)!.search('q', scope: CallScope()))
            .single
            .title,
        'v1',
      );
      await rig.runtime.register(
        rig.source(
          "function search(q, cb) { cb(ok([item('v2')])); }",
          packageName: first.packageName,
          version: 2,
        ),
      );
      expect(
        (await rig.runtime.provider(namespace)!.search('q', scope: CallScope()))
            .single
            .title,
        'v2',
      );
      expect(rig.pool.stats.slotsPerWorker, [1]);
    });
  });

  group('the drain (plan 2H-5, Ruling 2H-17)', () {
    /// Holds the rig's HTTP until the test ends, unless it lets go first.
    Completer<void> holdHttp(SkyRig rig) {
      final hold = rig.http.hold = Completer<void>();
      addTearDown(() {
        if (!hold.isCompleted) hold.complete();
      });
      return hold;
    }

    test('an update answers the call in flight with the old code', () async {
      final rig = skyRig();
      final hold = holdHttp(rig);
      final v1 = rig.source(_heldSearch('v1'));
      await rig.runtime.register(v1);
      final namespace = SkyStreamRuntime.baseNamespaceOf(v1.packageName);
      final held = rig.runtime
          .provider(namespace)!
          .search('q', scope: CallScope());
      await rig.eventually(() => rig.http.requests.length == 1);
      // It returns with the call in flight: it waits for no close.
      await rig.runtime
          .register(
            rig.source(
              "function search(q, cb) { cb(ok([item('v2')])); }",
              packageName: v1.packageName,
              version: 2,
            ),
          )
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => fail('register waited for the call in flight'),
          );
      final next = rig.runtime
          .provider(namespace)!
          .search('q', scope: CallScope());
      // The new slot opens beside the old, which its call keeps open.
      await rig.eventually(() => rig.pool.stats.slotsPerWorker.single == 2);
      hold.complete();
      expect(
        (await held).single.title,
        'v1',
        reason: 'the call in flight answers with the old code',
      );
      expect((await next).single.title, 'v2', reason: 'the next runs the new');
      await rig.eventually(() => rig.pool.stats.slotsPerWorker.single == 1);
      expect(
        (await rig.runtime.provider(namespace)!.search('q', scope: CallScope()))
            .single
            .title,
        'v2',
      );
      expect(rig.pool.stats.slotsPerWorker, [1]);
    });

    test("an update cancels the old registration's providers-list ask, and "
        'its slot then closes', () async {
      final rig = skyRig();
      final source = rig.source(
        'function getProviders(cb) { return new Promise(function () {}); }',
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(source);
      final ask = failureOf(rig.runtime.providersOf(source.packageName));
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.runtime.register(
        rig.source(
          'function getProviders(cb) { cb(ok([])); }',
          packageName: source.packageName,
          version: 2,
          manifest: {'providers': <Object?>[]},
        ),
      );
      expect(await ask, isA<ExtensionCancelled>());
      await rig.eventually(() => rig.pool.stats.slotsPerWorker.single == 0);
    });

    // The 2H-5 review's M2: a call is in flight from its start, its first
    // read of plugin.js included.
    test(
      'an update that lands while a call still reads plugin.js lets that call '
      'answer with the old code',
      () async {
        final rig = skyRig();
        final dir = Directory.systemTemp.createTempSync('skystream_drain_read');
        addTearDown(() => dir.deleteSync(recursive: true));
        // A FIFO for plugin.js: the call's read opens it and waits there
        // until the test has written it and closed it.
        final fifo = '${dir.path}/plugin.js';
        expect(Process.runSync('mkfifo', [fifo]).exitCode, 0);
        const name = 'com.test.reading';
        await rig.runtime.register(
          SkyStreamPluginSource.inFolder(
            packageName: name,
            version: 1,
            manifest: const {
              'packageName': name,
              'version': 1,
              'baseUrl': 'https://site.test',
            },
            folder: dir,
          ),
        );
        final namespace = SkyStreamRuntime.baseNamespaceOf(name);
        final reading = rig.runtime
            .provider(namespace)!
            .search('q', scope: CallScope());
        // The write end opens once the call's read has opened the file.
        final opening = File(fifo).open(mode: FileMode.writeOnly);
        var written = false;
        addTearDown(() async {
          if (written) return;
          // A read still waiting ends, so its worker goes.
          await (await opening.timeout(const Duration(seconds: 5))).close();
        });
        final writer = await opening;
        await rig.runtime
            .register(
              rig.source(
                "function search(q, cb) { cb(ok([item('v2')])); }",
                packageName: name,
                version: 2,
              ),
            )
            .timeout(
              const Duration(seconds: 10),
              onTimeout: () => fail('register waited for the call in flight'),
            );
        await writer.writeString(
          "$skyPrelude\nfunction search(q, cb) { cb(ok([item('v1')])); }",
        );
        await writer.close();
        written = true;
        expect(
          (await reading).single.title,
          'v1',
          reason: 'the call that was reading answers with the old code',
        );
        expect(
          (await rig.runtime
                  .provider(namespace)!
                  .search('q', scope: CallScope()))
              .single
              .title,
          'v2',
        );
        await rig.eventually(() => rig.pool.stats.slotsPerWorker.single == 1);
      },
      skip: Platform.isWindows ? 'a FIFO needs a POSIX host' : false,
    );

    // Its settings go with the address its code came from (plan 6C, 6C-13),
    // and the old code and the new one have the same folder.
    test('once its settings changed hands, a call reads the folder anew, and '
        'runs without the old ones', () async {
      final rig = skyRig();
      final dir = Directory.systemTemp.createTempSync('skystream_hands');
      addTearDown(() => dir.deleteSync(recursive: true));
      final code = File('${dir.path}/plugin.js');
      void write(String who) => code.writeAsStringSync(
        '$skyPrelude\nfunction search(q, cb) { '
        "cb(ok([item('$who ' + String(getPreference('k')))])); }",
      );
      write('old');
      const name = 'com.test.hands';
      await rig.data.set('$name:k', 'kept');
      await rig.runtime.register(
        SkyStreamPluginSource.inFolder(
          packageName: name,
          version: 1,
          manifest: const {
            'packageName': name,
            'version': 1,
            'baseUrl': 'https://site.test',
          },
          folder: dir,
        ),
      );
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(name),
      )!;
      Future<String> asked() async =>
          (await provider.search('q', scope: CallScope())).single.title;
      expect(await asked() == 'old kept', isTrue);

      await rig.data.replacing(
        skyId(name),
        repositoryUrl: 'https://b.test/repo.json',
        install: () async {
          write('new');
          return true;
        },
        isWritten: (_) => true,
      );
      final answer = await asked();
      expect(
        answer.startsWith('new '),
        isTrue,
        reason: 'the code that is there',
      );
      expect(answer.contains('kept'), isFalse, reason: 'and not its settings');
    });

    // Until the join has followed the swap, the provider is the old code's yet,
    // with the website address the person gave that one.
    test('once its settings changed hands, the website address that went with '
        'them is not given to the code that came', () async {
      final rig = skyRig();
      final dir = Directory.systemTemp.createTempSync('skystream_address');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/plugin.js').writeAsStringSync(
        '$skyPrelude\nfunction search(q, cb) { cb(ok([item(manifest.baseUrl)])); }',
      );
      const name = 'com.test.address';
      Future<void> register({String? customBaseUrl}) => rig.runtime.register(
        SkyStreamPluginSource.inFolder(
          packageName: name,
          version: 1,
          manifest: const {
            'packageName': name,
            'version': 1,
            'baseUrl': 'https://site.test',
          },
          folder: dir,
          customBaseUrl: customBaseUrl,
        ),
      );
      Future<String> asked() async =>
          (await rig.runtime
                  .provider(SkyStreamRuntime.baseNamespaceOf(name))!
                  .search('q', scope: CallScope()))
              .single
              .title;
      await register(customBaseUrl: 'https://mirror.test');
      expect(await asked(), 'https://mirror.test');

      await rig.data.replacing(
        skyId(name),
        repositoryUrl: 'https://b.test/repo.json',
        install: () async => true,
        isWritten: (_) => true,
      );
      await expectLater(asked(), throwsA(isA<ExtensionCancelled>()));
      await register();
      expect(await asked(), 'https://site.test');
    });

    test('a folder source is the same plugin by its folder: registered again '
        'from that folder it keeps its registration, and from another it is '
        'replaced', () async {
      final rig = skyRig();
      final first = Directory.systemTemp.createTempSync('skystream_drain_a');
      final second = Directory.systemTemp.createTempSync('skystream_drain_b');
      addTearDown(() {
        first.deleteSync(recursive: true);
        second.deleteSync(recursive: true);
      });
      const name = 'com.test.folder';
      SkyStreamPluginSource inFolder(Directory folder) =>
          SkyStreamPluginSource.inFolder(
            packageName: name,
            version: 3,
            manifest: const {'packageName': name, 'version': 3},
            folder: folder,
          );
      final namespace = SkyStreamRuntime.baseNamespaceOf(name);
      await rig.runtime.register(inFolder(first));
      final kept = rig.runtime.provider(namespace);
      await rig.runtime.register(inFolder(Directory(first.path)));
      expect(rig.runtime.provider(namespace), same(kept));
      await rig.runtime.register(inFolder(second));
      final replaced = rig.runtime.provider(namespace);
      expect(replaced, isNot(same(kept)));
      expect(replaced!.source.folder?.path, second.path);
    });

    test('close closes a draining slot', () async {
      final rig = skyRig();
      holdHttp(rig);
      final v1 = rig.source(_heldSearch('v1'));
      await rig.runtime.register(v1);
      final held = failureOf(
        rig.runtime
            .provider(SkyStreamRuntime.baseNamespaceOf(v1.packageName))!
            .search('q', scope: CallScope()),
      );
      await rig.eventually(() => rig.http.requests.length == 1);
      await rig.runtime.register(
        rig.source(_heldSearch('v2'), packageName: v1.packageName, version: 2),
      );
      expect(rig.pool.stats.slotsPerWorker, [1], reason: 'it drains');
      await rig.runtime.close();
      expect(rig.pool.stats.slotsPerWorker, [0]);
      expect(await held, isA<ExtensionCancelled>());
    });

    test('unregister still cancels its calls: those of its registration, and '
        'those of a slot that drains', () async {
      final rig = skyRig();
      holdHttp(rig);
      final v1 = rig.source(_heldSearch('v1'));
      await rig.runtime.register(v1);
      final namespace = SkyStreamRuntime.baseNamespaceOf(v1.packageName);
      final draining = failureOf(
        rig.runtime.provider(namespace)!.search('q', scope: CallScope()),
      );
      await rig.eventually(() => rig.http.requests.length == 1);
      final loadsOfV1 = rig.loadsSent;
      await rig.runtime.register(
        rig.source(_heldSearch('v2'), packageName: v1.packageName, version: 2),
      );
      final current = failureOf(
        rig.runtime.provider(namespace)!.search('q', scope: CallScope()),
      );
      // The second version loads, so its slot is open. The count alone doesn't
      // say so: the pool counts a slot from the moment it starts to open.
      await rig.eventually(() => rig.loadsSent > loadsOfV1);
      expect(rig.pool.stats.slotsPerWorker, [2]);
      await rig.runtime.unregister(v1.packageName);
      expect(rig.pool.stats.slotsPerWorker, [0], reason: 'both closed at once');
      expect(await draining, isA<ExtensionCancelled>());
      expect(await current, isA<ExtensionCancelled>());
      expect(rig.runtime.provider(namespace), isNull);
    });

    test('preferencesChanged, and a change of the custom base URL alone, end '
        'the calls of a slot that drains too (2D\'s cancel)', () async {
      final rig = skyRig();
      holdHttp(rig);

      /// How [name]'s call in flight ends, once an update drains its slot.
      Future<Future<ExtensionFailure>> drainingCall(String name) async {
        await rig.runtime.register(
          rig.source(_heldSearch('v1'), packageName: name),
        );
        final calls = rig.http.requests.length;
        final call = failureOf(
          rig.runtime
              .provider(SkyStreamRuntime.baseNamespaceOf(name))!
              .search('q', scope: CallScope()),
        );
        await rig.eventually(() => rig.http.requests.length == calls + 1);
        await rig.runtime.register(
          rig.source(_heldSearch('v2'), packageName: name, version: 2),
        );
        return call;
      }

      final changed = await drainingCall('com.test.prefs');
      expect(rig.pool.stats.slotsPerWorker, [1]);
      rig.runtime.preferencesChanged('com.test.prefs');
      expect(rig.pool.stats.slotsPerWorker, [0], reason: 'closed at once');
      expect(await changed, isA<ExtensionCancelled>());

      final moved = await drainingCall('com.test.base');
      expect(rig.pool.stats.slotsPerWorker, [1]);
      await rig.runtime.register(
        rig.source(
          _heldSearch('v2'),
          packageName: 'com.test.base',
          version: 2,
          customBaseUrl: 'https://mirror.test',
        ),
      );
      expect(rig.pool.stats.slotsPerWorker, [0]);
      expect(await moved, isA<ExtensionCancelled>());
    });
  });

  group('providersOf (Rulings 2D-14, 2D-43 and 2D-44)', () {
    final list = [
      {'id': 'one', 'name': 'One'},
      {'id': 'two', 'name': 'Two', 'baseUrl': 'https://two.test'},
    ];

    test('a dynamic plugin asks its bootstrap namespace once, at background '
        'with 20 s, and caches the list with its version; the next ask, and '
        "another runtime's, read the cache and run nothing", () async {
      final rig = skyRig();
      final source = rig.source(
        _dynamic(list),
        version: 3,
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(source);
      final subs = await rig.runtime.providersOf(source.packageName);
      expect(subs.map((s) => (s.id, s.name, s.baseUrl)), [
        ('one', 'One', null),
        ('two', 'Two', 'https://two.test'),
      ]);
      final ask = rig.scheduler.calls.single;
      expect(ask.priority, CallPriority.background);
      expect(ask.timeout, SkyStreamProvider.backgroundTimeout);
      expect(ask.exclusiveKey, (
        source.id,
        SkyStreamRuntime.bootstrapNamespaceOf(source.packageName),
      ));
      final cached = jsonDecode(
        (await rig.data.get('${source.packageName}:$kSkyStreamProvidersKey'))!,
      );
      expect(cached, {
        'version': 3,
        'providers': [
          {'id': 'one', 'name': 'One', 'baseUrl': null},
          {'id': 'two', 'name': 'Two', 'baseUrl': 'https://two.test'},
        ],
      });

      // Its sub-providers' namespaces are known now.
      final base = SkyStreamRuntime.baseNamespaceOf(source.packageName);
      Future<String> manifestOf(String namespace) async =>
          (await rig.runtime
                  .provider(namespace)!
                  .search('manifest', scope: CallScope()))
              .single
              .title;
      expect(await manifestOf('${base}__one'), 'https://site.test|one');
      expect(await manifestOf('${base}__two'), 'https://two.test|undefined');

      final calls = rig.scheduler.calls.length;
      expect(
        (await rig.runtime.providersOf(source.packageName)).map((s) => s.id),
        ['one', 'two'],
      );
      final other = SkyStreamRuntime(
        pool: rig.pool,
        data: rig.data,
        addresses: rig.addresses,
        clearance: rig.clearance,
      );
      addTearDown(other.close);
      await other.register(source);
      expect((await other.providersOf(source.packageName)).map((s) => s.id), [
        'one',
        'two',
      ]);
      expect(other.provider('${base}__two'), isNotNull);
      expect(rig.scheduler.calls, hasLength(calls), reason: 'from the cache');
    });

    test('the list read or asked for is kept for the registration: a later '
        'call reads no store; a new version, or registering after an '
        'unregister, reads again', () async {
      final rig = skyRig(dataOf: _CountingReads.new);
      final data = rig.data as _CountingReads;
      final cachedOne = rig.source(
        _dynamic(list),
        version: 5,
        manifest: {'providers': <Object?>[]},
      );
      await rig.data.set(
        '${cachedOne.packageName}:$kSkyStreamProvidersKey',
        jsonEncode({
          'version': 5,
          'providers': [
            {'id': 'kept', 'name': 'Kept'},
          ],
        }),
      );
      await rig.runtime.register(cachedOne);
      Future<List<String>> ids(String packageName) async => [
        for (final sub in await rig.runtime.providersOf(packageName)) sub.id,
      ];
      expect(await ids(cachedOne.packageName), ['kept']);
      expect(data.providerReads, 1);
      expect(await ids(cachedOne.packageName), ['kept']);
      expect(data.providerReads, 1, reason: 'kept, not read again');

      final asked = rig.source(
        _dynamic(list),
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(asked);
      expect(await ids(asked.packageName), ['one', 'two']);
      expect(data.providerReads, 2, reason: 'the miss was read');
      expect(await ids(asked.packageName), ['one', 'two']);
      expect(data.providerReads, 2, reason: 'what it asked for is kept');
      expect(rig.scheduler.calls, hasLength(1));

      await rig.runtime.register(
        rig.source(
          _dynamic(list),
          packageName: cachedOne.packageName,
          version: 6,
          manifest: {'providers': <Object?>[]},
        ),
      );
      expect(await ids(cachedOne.packageName), ['one', 'two']);
      expect(data.providerReads, 3, reason: 'a new version reads again');

      await rig.runtime.unregister(asked.packageName);
      await rig.runtime.register(asked);
      expect(await ids(asked.packageName), ['one', 'two']);
      expect(data.providerReads, 4, reason: 'a new registration reads again');
    });

    test('two concurrent asks for one package share one call', () async {
      final rig = skyRig();
      final source = rig.source(
        _dynamic(list),
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(source);
      final both = await Future.wait([
        rig.runtime.providersOf(source.packageName),
        rig.runtime.providersOf(source.packageName),
      ]);
      expect(both.map((subs) => subs.length), [2, 2]);
      expect(rig.scheduler.calls, hasLength(1));
    });

    test(
      'a list cached for another version asks again, and is replaced',
      () async {
        final rig = skyRig();
        final source = rig.source(
          _dynamic(list),
          version: 2,
          manifest: {'providers': <Object?>[]},
        );
        final key = '${source.packageName}:$kSkyStreamProvidersKey';
        await rig.data.set(
          key,
          jsonEncode({
            'version': 1,
            'providers': [
              {'id': 'old', 'name': 'Old'},
            ],
          }),
        );
        await rig.runtime.register(source);
        expect(
          (await rig.runtime.providersOf(source.packageName)).map((s) => s.id),
          ['one', 'two'],
        );
        expect(rig.scheduler.calls, hasLength(1));
        expect((jsonDecode((await rig.data.get(key))!) as Map)['version'], 2);
      },
    );

    test("a static list is the manifest's own, and a one-provider plugin has "
        'none: neither runs anything', () async {
      final rig = skyRig();
      final static = rig.source(
        _reporting,
        manifest: {
          'providers': [
            {'id': 'alpha', 'name': 'Alpha'},
            {'id': ''},
          ],
        },
      );
      final single = rig.source(_reporting);
      await rig.runtime.register(static);
      await rig.runtime.register(single);
      expect(
        (await rig.runtime.providersOf(static.packageName)).map((s) => s.id),
        ['alpha'],
      );
      expect(await rig.runtime.providersOf(single.packageName), isEmpty);
      expect(rig.scheduler.calls, isEmpty);
      expect(rig.pool.stats.workers, 0);
    });

    test('an empty answer, or a failed ask, is not cached: the next ask runs '
        'again', () async {
      final rig = skyRig();
      final empty = rig.source(
        _dynamic(const []),
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(empty);
      expect(await rig.runtime.providersOf(empty.packageName), isEmpty);
      expect(await rig.runtime.providersOf(empty.packageName), isEmpty);
      expect(rig.scheduler.calls, hasLength(2));
      expect(
        await rig.data.get('${empty.packageName}:$kSkyStreamProvidersKey'),
        isNull,
      );

      final failing = rig.source(
        '''
function getProviders(cb) {
  cb({ success: false, errorCode: 'E', message: 'the list is down' });
}
''',
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(failing);
      expect(
        await failureOf(rig.runtime.providersOf(failing.packageName)),
        failedWith('the list is down'),
      );
      expect(
        await rig.data.get('${failing.packageName}:$kSkyStreamProvidersKey'),
        isNull,
      );
    });

    test('unregister cancels an ask that runs', () async {
      final rig = skyRig();
      final source = rig.source(
        'function getProviders(cb) { return new Promise(function () {}); }',
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(source);
      final ask = rig.runtime.providersOf(source.packageName);
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.runtime.unregister(source.packageName);
      expect(await failureOf(ask), isA<ExtensionCancelled>());
    });

    // The final review's M3 (parked P1): a source whose list cannot be read
    // used to leave register half-done, and providersOf then threw where it
    // should fail.
    test('a source whose providers list cannot be read is refused before '
        'anything changes: the registration before it stays whole', () async {
      final rig = skyRig();
      final good = rig.source(
        _reporting,
        manifest: {
          'providers': [
            {'id': 'alpha'},
          ],
        },
      );
      await rig.runtime.register(good);
      final alpha = SkyStreamRuntime.subNamespaceOf(good.packageName, 'alpha');
      final provider = rig.runtime.provider(alpha);
      expect(provider, isNotNull);
      final broken = rig.source(
        _reporting,
        packageName: good.packageName,
        version: 2,
        manifest: {
          'providers': [
            {'id': 7},
          ],
        },
      );
      await expectLater(
        rig.runtime.register(broken),
        throwsA(isA<FormatException>()),
      );
      expect(rig.runtime.provider(alpha), same(provider));
      expect(
        (await rig.runtime.providersOf(good.packageName)).map((s) => s.id),
        ['alpha'],
      );
    });

    // The final review's P2: every caller of providersOf shares one list.
    test('the list it gives cannot be changed by a caller', () async {
      final rig = skyRig();
      final static = rig.source(
        _reporting,
        manifest: {
          'providers': [
            {'id': 'alpha'},
          ],
        },
      );
      await rig.runtime.register(static);
      final declared = await rig.runtime.providersOf(static.packageName);
      expect(() => declared.add(declared.first), throwsUnsupportedError);
      final dynamic = rig.source(
        _dynamic([
          {'id': 'one'},
        ]),
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(dynamic);
      final asked = await rig.runtime.providersOf(dynamic.packageName);
      expect(asked.removeLast, throwsUnsupportedError);
      final kept = await rig.runtime.providersOf(dynamic.packageName);
      expect(kept.map((s) => s.id), ['one']);
      expect(rig.scheduler.calls, hasLength(1), reason: 'the kept list');
    });

    test('a package that is not registered has no providers to ask', () async {
      final rig = skyRig();
      await expectLater(
        rig.runtime.providersOf('com.test.unknown'),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('usedBytesOf (Ruling 2D-50)', () {
    test("a package reads its runtime's own bytes once a call has opened its "
        'slot; it reads null before, after unregister, and when not '
        'registered, and the read opens nothing', () async {
      final rig = skyRig();
      final provider = await rig.provider(
        'function getHome(cb) { cb(ok({})); }',
      );
      final packageName = provider.source.packageName;
      expect(await rig.runtime.usedBytesOf(packageName), isNull);
      expect(rig.pool.stats.workers, 0, reason: 'the read opened nothing');
      await provider.getHome(scope: CallScope());
      expect(await rig.runtime.usedBytesOf(packageName), greaterThan(0));
      expect(await rig.runtime.usedBytesOf('com.test.unknown'), isNull);
      await rig.runtime.unregister(packageName);
      expect(await rig.runtime.usedBytesOf(packageName), isNull);
    });
  });

  group('the registry and its change signal (Ruling 2J-4)', () {
    /// A reader of [rig]'s signal that reads, at each event, how many
    /// providers each registered package serves: null while unread.
    RegistryReader<Map<String, int?>> readerOf(SkyRig rig) =>
        RegistryReader(rig.runtime.registryChanged, () {
          return {
            for (final plugin in rig.runtime.registered)
              plugin.plugin.id: plugin.providers?.length,
          };
        });

    /// The entry of [of]'s sub-provider [id], named [name].
    SkyStreamServed sub(SkyStreamPluginSource of, String id, String name) =>
        SkyStreamServed(
          namespace: SkyStreamRuntime.subNamespaceOf(of.packageName, id),
          name: name,
          subId: id,
        );

    test("registryChanged fires on register and unregister, not on an "
        "unchanged register, and on a dynamic list's arrival", () async {
      final rig = skyRig();
      final reader = readerOf(rig);
      final source = rig.source(
        _reporting,
        customBaseUrl: 'https://mirror.test',
      );
      final name = source.packageName;

      await rig.runtime.register(source);
      expect(await reader.news(), [
        {name: 1},
      ]);

      // The same plugin, read again: equal, though not the same objects.
      await rig.runtime.register(
        rig.source(
          _reporting,
          packageName: name,
          customBaseUrl: 'https://mirror.test',
        ),
      );
      expect(await reader.news(), isEmpty, reason: 'an unchanged register');

      await rig.runtime.register(
        rig.source(
          _reporting,
          packageName: name,
          version: 2,
          customBaseUrl: 'https://mirror.test',
        ),
      );
      expect(await reader.news(), hasLength(1), reason: 'a new version');
      await rig.runtime.register(
        rig.source(_reporting, packageName: name, version: 2),
      );
      expect(
        await reader.news(),
        hasLength(1),
        reason: 'its custom base URL alone',
      );

      await expectLater(
        rig.runtime.register(
          rig.source(
            _reporting,
            packageName: name,
            version: 3,
            manifest: {
              'providers': [
                {'id': 7},
              ],
            },
          ),
        ),
        throwsA(isA<FormatException>()),
      );
      expect(await reader.news(), isEmpty, reason: 'a refused register');
      rig.runtime.preferencesChanged(name);
      expect(
        await reader.news(),
        hasLength(1),
        reason: 'a save of its settings (plan 6D, 6D-R3)',
      );

      await rig.runtime.unregister(name);
      await rig.runtime.unregister(name);
      expect(await reader.news(), [
        <String, int?>{},
      ], reason: 'once: the second had nothing to take out');

      // A dynamic plugin: registered unread, then its list arrives once. The
      // list kept is given again with no change.
      final listed = rig.source(
        _dynamic([
          {'id': 'one'},
          {'id': 'two'},
        ]),
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(listed);
      expect(await reader.news(), [
        {listed.packageName: null},
      ]);
      await rig.runtime.providersOf(listed.packageName);
      await rig.runtime.providersOf(listed.packageName);
      expect(await reader.news(), [
        {listed.packageName: 2},
      ]);

      // Registered anew, as every launch after the first registers it, the
      // list is unread again, and the one the ask kept in the store arrives
      // from there: it fires, and the plugin is asked nothing.
      final asked = rig.scheduler.calls.length;
      await rig.runtime.unregister(listed.packageName);
      await rig.runtime.register(listed);
      expect(await reader.news(), [
        <String, int?>{},
        {listed.packageName: null},
      ]);
      await rig.runtime.providersOf(listed.packageName);
      expect(await reader.news(), [
        {listed.packageName: 2},
      ], reason: "the list from the store's cache");
      expect(rig.scheduler.calls, hasLength(asked), reason: 'no new ask');

      // An empty answer is a list too, which arrives once: asked again, the
      // same answer changes nothing.
      final empty = rig.source(
        _dynamic(const []),
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(empty);
      expect(await reader.news(), hasLength(1));
      await rig.runtime.providersOf(empty.packageName);
      await rig.runtime.providersOf(empty.packageName);
      expect(await reader.news(), [
        {listed.packageName: 2, empty.packageName: 0},
      ]);
      expect(
        rig.scheduler.calls,
        hasLength(3),
        reason: 'the empty list was asked for twice, the other once',
      );

      // A failed ask gives no list.
      final failing = rig.source(
        '''
function getProviders(cb) {
  cb({ success: false, errorCode: 'E', message: 'the list is down' });
}
''',
        manifest: {'providers': <Object?>[]},
      );
      await rig.runtime.register(failing);
      expect(await reader.news(), hasLength(1));
      await failureOf(rig.runtime.providersOf(failing.packageName));
      expect(await reader.news(), isEmpty, reason: 'a failed ask');
    });

    test('registered lists base, declared and dynamic providers', () async {
      final rig = skyRig();
      final single = rig.source(_reporting, manifest: {'name': 'Single'});
      final declared = rig.source(
        _reporting,
        manifest: {
          'name': 'Declared',
          'providers': [
            {'id': 'alpha', 'name': 'Alpha', 'baseUrl': 'https://alpha.test'},
            {'id': 'beta.two', 'name': 'Beta'},
          ],
        },
      );
      // A blank name in its manifest is none: its package name stands for
      // it, as it does below for a manifest with no name.
      final listed = rig.source(
        _dynamic([
          {'id': 'one', 'name': 'One'},
          {'id': 'two'},
        ]),
        manifest: {'name': ' ', 'providers': <Object?>[]},
      );
      for (final source in [single, declared, listed]) {
        await rig.runtime.register(source);
      }
      final base = SkyStreamRegistered(
        plugin: skyId(single.packageName),
        name: 'Single',
        registration: 1,
        providers: [
          SkyStreamServed(
            namespace: SkyStreamRuntime.baseNamespaceOf(single.packageName),
            name: 'Single',
          ),
        ],
      );
      final subs = SkyStreamRegistered(
        plugin: skyId(declared.packageName),
        name: 'Declared',
        registration: 1,
        providers: [
          sub(declared, 'alpha', 'Alpha'),
          sub(declared, 'beta.two', 'Beta'),
        ],
      );
      expect(rig.runtime.registered, [
        base,
        subs,
        SkyStreamRegistered(
          plugin: skyId(listed.packageName),
          name: listed.packageName,
          registration: 1,
          providers: null,
        ),
      ]);
      expect(rig.scheduler.calls, isEmpty, reason: 'listing runs nothing');

      await rig.runtime.providersOf(listed.packageName);
      final dynamic = SkyStreamRegistered(
        plugin: skyId(listed.packageName),
        name: listed.packageName,
        registration: 1,
        providers: [sub(listed, 'one', 'One'), sub(listed, 'two', 'two')],
      );
      expect(rig.runtime.registered, [base, subs, dynamic]);
      // Each provider listed is one the runtime serves.
      for (final plugin in rig.runtime.registered) {
        for (final served in plugin.providers!) {
          expect(
            rig.runtime.provider(served.namespace),
            isNotNull,
            reason: served.namespace,
          );
        }
      }
      // The lists are shared: no caller can change them, the base
      // provider's, the declared and the dynamic.
      final registered = rig.runtime.registered;
      expect(registered.removeLast, throwsUnsupportedError);
      for (final plugin in registered) {
        expect(
          plugin.providers!.clear,
          throwsUnsupportedError,
          reason: plugin.plugin.id,
        );
      }

      // An update keeps its place; one registered after an unregister comes
      // last; a new registration of a dynamic plugin is unread again. Each
      // is its package's second registration.
      await rig.runtime.register(
        rig.source(
          _reporting,
          packageName: single.packageName,
          version: 2,
          manifest: {'name': 'Single'},
        ),
      );
      await rig.runtime.unregister(declared.packageName);
      await rig.runtime.register(declared);
      await rig.runtime.register(
        rig.source(
          _dynamic([
            {'id': 'one', 'name': 'One'},
          ]),
          packageName: listed.packageName,
          version: 2,
          manifest: {'name': null, 'providers': <Object?>[]},
        ),
      );
      expect(rig.runtime.registered, [
        SkyStreamRegistered(
          plugin: base.plugin,
          name: base.name,
          registration: 2,
          providers: base.providers,
        ),
        SkyStreamRegistered(
          plugin: skyId(listed.packageName),
          name: listed.packageName,
          registration: 2,
          providers: null,
        ),
        SkyStreamRegistered(
          plugin: subs.plugin,
          name: subs.name,
          registration: 2,
          providers: subs.providers,
        ),
      ]);
    });

    // Ruling 2J-39 (3): Task 2J-5's view asks a dynamic plugin's list once
    // per registration, told apart by this number.
    test('registered numbers each registration of a package: one registered '
        'again unchanged, or refused, keeps its number; a changed source, or a '
        'register after an unregister, takes the next', () async {
      final rig = skyRig();
      final a = rig.source(_reporting);
      final b = rig.source(_reporting);
      int? numberOf(SkyStreamPluginSource source) => [
        for (final plugin in rig.runtime.registered)
          if (plugin.plugin == source.id) plugin.registration,
      ].singleOrNull;

      await rig.runtime.register(a);
      await rig.runtime.register(b);
      expect([numberOf(a), numberOf(b)], [1, 1]);
      await rig.runtime.register(a);
      expect(numberOf(a), 1, reason: 'unchanged: the same registration');

      await rig.runtime.register(
        rig.source(_reporting, packageName: a.packageName, version: 2),
      );
      expect(numberOf(a), 2, reason: 'a changed source');
      await expectLater(
        rig.runtime.register(
          rig.source(
            _reporting,
            packageName: a.packageName,
            version: 3,
            manifest: {
              'providers': [
                {'id': 7},
              ],
            },
          ),
        ),
        throwsA(isA<FormatException>()),
      );
      expect(numberOf(a), 2, reason: 'a refused source changes nothing');

      await rig.runtime.unregister(a.packageName);
      expect(numberOf(a), isNull);
      await rig.runtime.register(a);
      expect(numberOf(a), 3, reason: 'registered again after an unregister');
      expect(numberOf(b), 1, reason: "another package's are its own");
    });

    // Ruling 2J-35 (1) and (2), from the review's probes P2 and P3, as
    // Ruling 2J-38 (1)-(3) settles them: Task 2J-5 keys a section by its
    // provider, so no namespace may be listed twice; the entry is the
    // provider called; search never calls an internal namespace.
    test(
      'registered lists each namespace once, as the last sub-provider to '
      'give it, the one the registry built; leaves out the internal '
      "namespaces; and names a blank-named sub-provider by its plugin's name",
      () async {
        final rig = skyRig();
        // Seven entries over three namespaces listed: an id repeated, two
        // ids alike but for what a namespace makes `_`, a blank name, and
        // two ids that make the settings and bootstrap namespaces' names.
        final declared = rig.source(
          _reporting,
          manifest: {
            'providers': [
              {'id': 'a', 'name': 'A'},
              {'id': 'a', 'name': 'A again'},
              {'id': 'b.c', 'name': 'Dot'},
              {'id': 'settings', 'name': 'Settings'},
              {'id': 'b_c', 'name': 'Under'},
              {'id': 'blank', 'name': '  '},
              {'id': 'bootstrap', 'name': 'Boot'},
            ],
          },
        );
        // A dynamic list that repeats an id, and has an empty name and a
        // white-space id with a blank name.
        final listed = rig.source(
          _dynamic([
            {'id': 'one', 'name': 'One'},
            {'id': 'one', 'name': 'One again'},
            {'id': 'two', 'name': ''},
            {'id': ' ', 'name': ' '},
          ]),
          manifest: {'providers': <Object?>[]},
        );
        await rig.runtime.register(declared);
        await rig.runtime.register(listed);
        await rig.runtime.providersOf(listed.packageName);

        // Each listed where its namespace first comes; 'Test plugin' is the
        // rig's manifests' name.
        expect(
          [for (final plugin in rig.runtime.registered) plugin.providers],
          [
            [
              sub(declared, 'a', 'A again'),
              sub(declared, 'b_c', 'Under'),
              sub(declared, 'blank', 'Test plugin'),
            ],
            [
              sub(listed, 'one', 'One again'),
              sub(listed, 'two', 'Test plugin'),
              sub(listed, ' ', 'Test plugin'),
            ],
          ],
        );
        for (final plugin in rig.runtime.registered) {
          final namespaces = [
            for (final served in plugin.providers!) served.namespace,
          ];
          expect(namespaces.toSet(), hasLength(namespaces.length));
          for (final served in plugin.providers!) {
            // The provider the registry built for the namespace is the
            // entry's: its sub-provider id is the one each has.
            expect(
              rig.runtime.provider(served.namespace)?.providerId,
              served.subId,
              reason: served.namespace,
            );
          }
        }
        // The internal namespaces stay the runtime's own.
        final settings = SkyStreamRuntime.settingsNamespaceOf(
          declared.packageName,
        );
        expect(rig.runtime.provider(settings)?.providerId, isNull);
      },
    );

    // Ruling 2J-35 (4): the review's probe P4.
    test(
      'an event comes after the call that fired it, never inside it',
      () async {
        final rig = skyRig();
        final reader = readerOf(rig);
        final source = rig.source(_reporting);
        final registering = rig.runtime.register(source);
        expect(reader.heard, 0, reason: 'nothing inside register');
        await registering;
        expect(await reader.news(), hasLength(1));
        final unregistering = rig.runtime.unregister(source.packageName);
        expect(reader.heard, 1, reason: 'nothing inside unregister');
        await unregistering;
        expect(await reader.news(), hasLength(1));
      },
    );

    test('the signal closes with the runtime', () async {
      final rig = skyRig();
      final reader = readerOf(rig);
      final source = rig.source(_reporting);
      await rig.runtime.register(source);
      expect(await reader.news(), hasLength(1));

      await rig.runtime.close();
      await pumpEventQueue();
      expect(reader.ended, isTrue);
      await rig.runtime.unregister(source.packageName);
      await expectLater(
        rig.runtime.register(rig.source(_reporting)),
        throwsA(isA<ExtensionCancelled>()),
      );
      expect(await reader.news(), isEmpty, reason: 'nothing fires after');
      expect(rig.runtime.registered, isEmpty);
      final late = readerOf(rig);
      await pumpEventQueue();
      expect(late.ended, isTrue, reason: 'a reader after it hears the end');
    });
  });
}

/// A store that counts the reads of a providers list.
final class _CountingReads extends ExtensionDataStore {
  _CountingReads(super.db);

  int providerReads = 0;

  @override
  Future<String?> get(String key) {
    if (key.endsWith(':$kSkyStreamProvidersKey')) providerReads++;
    return super.get(key);
  }
}
