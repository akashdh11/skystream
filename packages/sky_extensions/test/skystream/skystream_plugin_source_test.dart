// A SkyStream plugin's source as the runtime reads it from its folder
// (plan 2D-12): `plugin.js`, and `meta.json` when there is one, else
// `plugin.json` (Ruling 2D-45), read as bytes and decoded off the calling
// isolate (Review Focus 5). And the sources the join builds from rows
// (plan 2H-5, Ruling 2H-2): each names its folder, and reads its `plugin.js`
// off the UI isolate only when the pool first loads it. The tests that call a
// plugin run real worker isolates on the host QuickJS library.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionPluginRecord;
import 'package:sky_extensions/sky_extensions.dart';

import 'skystream_rig.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('skystream_source_test');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
  });

  void write({Object? manifest, String script = 'function getHome(cb) {}'}) {
    File('${dir.path}/plugin.js').writeAsStringSync(script);
    if (manifest != null) {
      File(
        '${dir.path}/plugin.json',
      ).writeAsStringSync(manifest is String ? manifest : jsonEncode(manifest));
    }
  }

  test('reads the package name, version, manifest and script, and keeps the '
      'custom base URL it is given', () async {
    final manifest = {
      'packageName': 'com.test.reader',
      'name': 'Reader',
      'version': 7,
      'baseUrl': 'https://site.test',
      'languages': ['en', 'hi'],
    };
    write(manifest: manifest, script: '// ಕನ್ನಡ ✓\nfunction getHome(cb) {}');
    final source = await SkyStreamPluginSource.read(
      dir,
      customBaseUrl: 'https://mirror.test',
    );
    expect(source, isNotNull);
    expect(source!.packageName, 'com.test.reader');
    expect(
      source.id,
      const ExtensionId(ExtensionSystem.skystream, 'com.test.reader'),
    );
    expect(source.version, 7);
    expect(source.manifest, manifest);
    expect(source.script, '// ಕನ್ನಡ ✓\nfunction getHome(cb) {}');
    expect(source.customBaseUrl, 'https://mirror.test');
  });

  test('decodes off the calling isolate', () async {
    write(manifest: {'packageName': 'com.test.where'});
    await SkyStreamPluginSource.read(dir);
    expect(SkyStreamPluginSource.debugLastDecodedOn, isNotNull);
    expect(
      SkyStreamPluginSource.debugLastDecodedOn,
      isNot(Isolate.current.debugName),
    );
  });

  test('a missing plugin.js, or no manifest at all, gives null', () async {
    expect(await SkyStreamPluginSource.read(dir), isNull);
    write();
    expect(
      await SkyStreamPluginSource.read(dir),
      isNull,
      reason: 'no meta.json and no plugin.json',
    );
    File('${dir.path}/plugin.js').deleteSync();
    File('${dir.path}/plugin.json').writeAsStringSync('{"packageName":"a"}');
    File('${dir.path}/meta.json').writeAsStringSync('{"packageName":"a"}');
    expect(await SkyStreamPluginSource.read(dir), isNull, reason: 'no js');
  });

  group("the manifest, in v2's listing order (Ruling 2D-45)", () {
    /// What v2's install wrote: the plugin's manifest, and the install's own
    /// fields (`plugin_storage_service.dart:181-190`).
    const meta = {
      'packageName': 'com.test.meta',
      'name': 'Installed',
      'version': 4,
      'baseUrl': 'https://site.test',
      'repositoryId': 'com.test.repo',
      'repositoryUrl': 'https://repo.test/listing',
      'installSha256': 'ab12',
      'installSha256At': '2026-01-02T03:04:05.000',
    };

    test('meta.json, when the folder has one, ahead of plugin.json: the '
        'install fields v2 gave the plugin are in it', () async {
      write(
        manifest: {
          'packageName': 'com.test.meta',
          'version': 2,
          'baseUrl': 'https://plugin-json.test',
        },
      );
      File('${dir.path}/meta.json').writeAsStringSync(jsonEncode(meta));
      final source = (await SkyStreamPluginSource.read(dir))!;
      expect(source.manifest, meta);
      expect(source.version, 4);
      expect(source.packageName, 'com.test.meta');
    });

    test('plugin.json, when there is no meta.json', () async {
      write(manifest: {'packageName': 'com.test.plain', 'version': 2});
      final source = (await SkyStreamPluginSource.read(dir))!;
      expect(source.manifest, {'packageName': 'com.test.plain', 'version': 2});
      expect(source.manifest.containsKey('repositoryId'), isFalse);
    });

    test('meta.json alone, with no plugin.json', () async {
      write();
      File('${dir.path}/meta.json').writeAsStringSync(jsonEncode(meta));
      final source = (await SkyStreamPluginSource.read(dir))!;
      expect(source.manifest, meta);
    });

    test('a meta.json v2 could not read is refused by name, quoting nothing, '
        'and plugin.json is not tried instead', () async {
      write(manifest: {'packageName': 'com.test.fine'});
      File('${dir.path}/meta.json').writeAsStringSync('{"secret-value": ');
      await expectLater(
        SkyStreamPluginSource.read(dir),
        throwsA(
          isA<FormatException>()
              .having((e) => e.message, 'message', contains('meta.json'))
              .having((e) => '$e', 'text', isNot(contains('secret-value'))),
        ),
      );
    });
  });

  test("a manifest with no version is version 1, as v2 read it", () async {
    write(manifest: {'packageName': 'com.test.v'});
    expect((await SkyStreamPluginSource.read(dir))!.version, 1);
  });

  test('a manifest v2 could not read is refused with a FormatException that '
      'quotes nothing of the file', () async {
    for (final manifest in <Object>[
      '{not json: "secret-value"',
      '["secret-value"]',
      {'name': 'secret-value'},
      {'packageName': 42},
      {'packageName': 'com.test.x', 'version': '1.0-secret-value'},
      {'packageName': 'com.test.x', 'providers': 'secret-value'},
    ]) {
      write(manifest: manifest);
      await expectLater(
        SkyStreamPluginSource.read(dir),
        throwsA(
          isA<FormatException>().having(
            (e) => '$e',
            'text',
            isNot(contains('secret-value')),
          ),
        ),
        reason: '$manifest',
      );
    }
  });

  test('a manifest that takes a name the player uses itself is refused, and '
      'the refusal says so', () async {
    for (final name in kPlayerProviderNames) {
      write(manifest: {'packageName': name});
      await expectLater(
        SkyStreamPluginSource.read(dir),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('a name the app uses itself'),
          ),
        ),
        reason: '"$name"',
      );
    }
  });

  test('a plugin.js that is not UTF-8 is refused', () async {
    write(manifest: {'packageName': 'com.test.bytes'});
    File('${dir.path}/plugin.js').writeAsBytesSync([0x66, 0xff, 0xfe, 0x00]);
    await expectLater(
      SkyStreamPluginSource.read(dir),
      throwsA(isA<FormatException>()),
    );
  });

  test("its declared providers: none without a list, a static list's own, and "
      'an empty list for a dynamic one', () {
    SkyStreamPluginSource source(Map<String, Object?> manifest) =>
        SkyStreamPluginSource(
          packageName: 'com.test.p',
          version: 1,
          manifest: manifest,
          script: '',
        );
    expect(source(const {}).declaredProviders, isNull);
    expect(source(const {'providers': <Object?>[]}).declaredProviders, isEmpty);
    expect(
      source(const {
        'providers': [
          {'id': 'one', 'name': 'One', 'baseUrl': ''},
          {'name': 'no id'},
          'text',
        ],
      }).declaredProviders!.map((p) => (p.id, p.name, p.baseUrl)),
      [('one', 'One', null)],
    );
  });

  group('a source in its folder (plan 2H-5, Ruling 2H-2)', () {
    /// The manifest of the package [name], as an install's `meta.json`.
    Map<String, Object?> manifestOf(String name, {int version = 1}) => {
      'packageName': name,
      'name': 'Folder plugin',
      'version': version,
      'baseUrl': 'https://site.test',
    };

    test('a folder source reads plugin.js only at the first load, off the UI '
        'isolate', () async {
      final rig = skyRig();
      const name = 'com.test.lazy';
      File('${dir.path}/plugin.js').writeAsStringSync(
        "$skyPrelude\nfunction search(q, cb) { cb(ok([item('first')])); }",
      );
      final source = SkyStreamPluginSource.inFolder(
        packageName: name,
        version: 1,
        manifest: manifestOf(name),
        folder: dir,
      );
      expect(source.folder?.path, dir.path);
      expect(source.script, isNull, reason: 'it holds none of the code');
      SkyStreamPluginSource.debugLastDecodedOn = null;
      await rig.runtime.register(source);
      expect(
        SkyStreamPluginSource.debugLastDecodedOn,
        isNull,
        reason: 'no read at register',
      );
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(name),
      )!;
      Future<String> title() async =>
          (await provider.search('q', scope: CallScope())).single.title;
      expect(await title(), 'first');
      expect(SkyStreamPluginSource.debugLastDecodedOn, 'skystream-script');
      expect(source.script, isNull, reason: 'the source kept nothing');

      SkyStreamPluginSource.debugLastDecodedOn = null;
      File('${dir.path}/plugin.js').writeAsStringSync(
        "$skyPrelude\nfunction search(q, cb) { cb(ok([item('second')])); }",
      );
      expect(await title(), 'first', reason: 'the wrapper built at the first');
      expect(
        SkyStreamPluginSource.debugLastDecodedOn,
        isNull,
        reason: 'the second call read nothing',
      );
    });

    test('a missing plugin.js fails the call typed', () async {
      final rig = skyRig();
      const name = 'com.test.missing';
      await rig.runtime.register(
        SkyStreamPluginSource.inFolder(
          packageName: name,
          version: 1,
          manifest: manifestOf(name),
          folder: dir,
        ),
      );
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(name),
      )!;
      final failure = await failureOf(provider.search('q', scope: CallScope()));
      expect(failure, failedWith('plugin.js is missing'));
      expect((failure as ExtensionFailed).ownWords, isNull, reason: 'ours');
      expect(failure.extension, skyId(name));
      expect('$failure', isNot(contains(dir.path)), reason: 'no local path');
      expect(rig.pool.stats.workers, 0, reason: 'nothing opened');
      expect(rig.loadsSent, 0);

      // A failed read is not kept: once the file is there, the next call
      // reads it.
      File('${dir.path}/plugin.js').writeAsStringSync(
        "$skyPrelude\nfunction search(q, cb) { cb(ok([item('back')])); }",
      );
      expect(
        (await provider.search('q', scope: CallScope())).single.title,
        'back',
      );
    });

    test('readAll builds sources from rows, and skips a row whose details name '
        'another package', () async {
      ExtensionPluginRecord record(String name, {String? customBaseUrl}) =>
          ExtensionPluginRecord(
            id: ExtensionId(ExtensionSystem.skystream, name),
            name: 'Name of $name',
            repositoryUrl: 'https://repo.invalid/listing',
            installedVersion: '9',
            customBaseUrl: customBaseUrl,
          );
      final alpha = {
        ...manifestOf('com.test.alpha', version: 4),
        'repositoryId': 'com.test.repo',
        'repositoryUrl': 'https://repo.invalid/listing',
        'providers': [
          {'id': 'one', 'name': 'One'},
        ],
      };
      final beta = {'packageName': 'com.test.beta'};
      final lines = <(String, bool)>[];
      SkyStreamPluginSource.debugLastDecodedOn = null;
      final sources = await SkyStreamPluginSource.readAll(
        [
          (record('com.test.alpha'), jsonEncode(alpha)),
          (
            record('com.test.other'),
            jsonEncode({'packageName': 'com.test.secret-value'}),
          ),
          (
            record('com.test.beta', customBaseUrl: 'https://mirror.test'),
            jsonEncode(beta),
          ),
          (record('com.test.broken'), '{"secret-value": '),
          (record('com.test.none'), null),
          (
            record('com.test.bad'),
            jsonEncode({'packageName': 'com.test.bad', 'version': '2'}),
          ),
        ],
        pluginRoot: '/data/plugins',
        log: (line, {bool warning = false}) => lines.add((line, warning)),
      );
      expect(SkyStreamPluginSource.debugLastDecodedOn, isNotNull);
      expect(
        SkyStreamPluginSource.debugLastDecodedOn,
        isNot(Isolate.current.debugName),
        reason: 'decoded off the UI isolate',
      );
      expect(sources.map((s) => s.packageName), [
        'com.test.alpha',
        'com.test.beta',
      ]);
      final (a, b) = (sources.first, sources.last);
      expect(
        a.id,
        const ExtensionId(ExtensionSystem.skystream, 'com.test.alpha'),
      );
      expect(a.version, 4, reason: "the manifest's, as read reads it");
      expect(a.manifest, alpha);
      expect(a.folder?.path, '/data/plugins/com.test.alpha');
      expect(a.script, isNull);
      expect(a.customBaseUrl, isNull);
      expect(a.declaredProviders!.single.id, 'one');
      expect(b.version, 1, reason: 'none in the manifest');
      expect(b.manifest, beta);
      expect(b.folder?.path, '/data/plugins/com.test.beta');
      expect(b.customBaseUrl, 'https://mirror.test', reason: "the row's");
      expect(lines, hasLength(4));
      expect(lines.every((line) => line.$2), isTrue, reason: 'warnings');
      for (final (name, line) in [
        ('com.test.other', lines[0].$1),
        ('com.test.broken', lines[1].$1),
        ('com.test.none', lines[2].$1),
        ('com.test.bad', lines[3].$1),
      ]) {
        expect(line, contains('skystream:$name'), reason: 'its label');
        expect(line, isNot(contains('secret-value')), reason: 'no details');
      }
      expect(
        await SkyStreamPluginSource.readAll(const [], pluginRoot: '/data'),
        isEmpty,
      );
    });

    // The final review's M1: readAll makes each manifest's key on its
    // worker, so the runtime compares keys and encodes nothing on the
    // calling isolate at an emission.
    test("readAll makes each manifest's key on its worker: equal details give "
        'one key, other details another, and none is made on the calling '
        'isolate', () async {
      ExtensionPluginRecord record(String name) => ExtensionPluginRecord(
        id: ExtensionId(ExtensionSystem.skystream, name),
        installedVersion: '1',
      );
      final alpha = jsonEncode(manifestOf('com.test.alpha'));
      final moved = jsonEncode({
        ...manifestOf('com.test.alpha'),
        'repositoryUrl': 'https://repo.invalid/elsewhere',
      });
      Future<SkyStreamPluginSource> read(String details) async =>
          (await SkyStreamPluginSource.readAll([
            (record('com.test.alpha'), details),
          ], pluginRoot: '/data/plugins')).single;
      SkyStreamPluginSource.debugManifestKeysMadeHere = 0;

      final first = await read(alpha);
      final again = await read(alpha);
      final other = await read(moved);

      expect(again.manifestKey, first.manifestKey);
      expect(other.manifestKey, isNot(first.manifestKey));
      expect(first.manifestKey, hasLength(64), reason: 'a SHA-256 in hex');
      expect(SkyStreamPluginSource.debugManifestKeysMadeHere, 0);

      // A source given its manifest and no key makes it here, when asked:
      // the same key for the same manifest.
      final given = SkyStreamPluginSource.inFolder(
        packageName: 'com.test.alpha',
        version: 1,
        manifest: manifestOf('com.test.alpha'),
        folder: Directory('/data/plugins/com.test.alpha'),
      );
      expect(given.manifestKey, first.manifestKey);
      expect(SkyStreamPluginSource.debugManifestKeysMadeHere, 1);
    });

    // The 2H-5 review's M1, as Ruling 2H-37 rules it: a row's package name
    // names its folder, so one that names no folder inside the plugin root
    // runs nothing; but reading takes v2's containment rule alone, never its
    // install-time name rule, so a plugin already on disk keeps working
    // whatever its name looks like.
    test('readAll leaves out an installed plugin that has a name the player '
        'uses itself, and says why', () async {
      ExtensionPluginRecord record(String name) => ExtensionPluginRecord(
        id: ExtensionId(ExtensionSystem.skystream, name),
        name: 'Name of $name',
        installedVersion: '1',
      );
      final lines = <String>[];
      final sources = await SkyStreamPluginSource.readAll(
        [
          for (final name in ['Remote', 'local', 'com.test.remote', 'Local'])
            (record(name), jsonEncode({'packageName': name})),
        ],
        pluginRoot: '/data/plugins',
        log: (line, {bool warning = false}) => lines.add(line),
      );
      // The player goes by the exact name: `local` does no harm, and somebody
      // may have it.
      expect(sources.map((s) => s.packageName), ['local', 'com.test.remote']);
      expect(lines, [
        'SkyStream plugin skystream:Remote has a name the app uses itself; '
            'skipped',
        'SkyStream plugin skystream:Local has a name the app uses itself; '
            'skipped',
      ]);
    });

    test('readAll reads by containment alone: a name that names no folder '
        'inside the plugin root is left out, and a contained odd name is '
        'read', () async {
      ExtensionPluginRecord record(String name) => ExtensionPluginRecord(
        id: ExtensionId(ExtensionSystem.skystream, name),
        installedVersion: '1',
      );
      (ExtensionPluginRecord, String?) row(String name) =>
          (record(name), jsonEncode({'packageName': name}));
      const refused = ['../x', '..', '.', '', '/abs', r'a\..\..\x', r'C:\x'];
      final lines = <String>[];
      final sources = await SkyStreamPluginSource.readAll(
        [
          for (final name in refused) row(name),
          row('com.test.kept'),
          row('a/b'),
          row('my plugin'),
        ],
        pluginRoot: '/data/plugins',
        log: (line, {bool warning = false}) => lines.add(line),
      );
      expect(sources.map((s) => (s.packageName, s.folder?.path)), [
        ('com.test.kept', '/data/plugins/com.test.kept'),
        ('a/b', '/data/plugins/a/b'),
        ('my plugin', '/data/plugins/my plugin'),
      ]);
      expect(lines, [
        for (final name in refused)
          'SkyStream plugin skystream:$name names no folder inside the plugin '
              'root; skipped',
      ]);
    });

    test('a contained odd name, as an imported v2 install may have, is read '
        'and runs', () async {
      final rig = skyRig();
      const name = 'my plugin';
      Directory('${dir.path}/$name').createSync();
      File('${dir.path}/$name/plugin.js').writeAsStringSync(
        "$skyPrelude\nfunction search(q, cb) { cb(ok([item('odd')])); }",
      );
      final source = (await SkyStreamPluginSource.readAll([
        (
          const ExtensionPluginRecord(
            id: ExtensionId(ExtensionSystem.skystream, name),
            installedVersion: '1',
          ),
          jsonEncode(manifestOf(name)),
        ),
      ], pluginRoot: dir.path)).single;
      expect(source.folder?.path, '${dir.path}/$name');
      await rig.runtime.register(source);
      expect(
        (await rig.runtime
                .provider(SkyStreamRuntime.baseNamespaceOf(name))!
                .search('q', scope: CallScope()))
            .single
            .title,
        'odd',
      );
    });
  });
}
