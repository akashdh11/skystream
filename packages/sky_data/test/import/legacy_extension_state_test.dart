import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';

/// A source over a map that records every key asked for.
class _FakePrefs implements LegacyPrefsSource {
  _FakePrefs([Map<String, Object?> values = const {}])
    : values = Map.of(values);
  final Map<String, Object?> values;
  final List<String> asked = [];

  @override
  Future<Object?> get(String key) async {
    asked.add(key);
    return values[key];
  }
}

class _FailingPrefs extends _FakePrefs {
  _FailingPrefs({required this.fails});
  final bool Function(String key) fails;

  @override
  Future<Object?> get(String key) =>
      fails(key) ? Future.error(StateError('made up')) : super.get(key);
}

void main() {
  late Directory root;
  late Directory support;

  setUp(() {
    root = Directory.systemTemp.createTempSync('legacy_ext_state_');
    support = Directory(p.join(root.path, 'support'))..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<LegacyExtensionState> read(
    Map<String, Object?> values, {
    _FakePrefs? source,
  }) => readLegacyExtensionState(
    prefs: source ?? _FakePrefs(values),
    support: support,
  );

  File write(String relative, String text) {
    final file = File(p.join(support.path, relative));
    file.parent.createSync(recursive: true);
    return file..writeAsStringSync(text);
  }

  String csRoot(String rest) => p.join('extensions', 'cloudstream', rest);

  String info({String internal = 'Alpha', String? url}) => jsonEncode({
    'internalName': internal,
    'name': 'Alpha plugin',
    'url': url ?? 'https://plugins.test/alpha.cs3',
    'version': 4,
    'iconUrl': 'https://icons.test/%size%.png',
  });

  String nuvioEntry({
    String url = 'https://nuvio.test/manifest.json',
    Object? manifest,
    Object? disabled,
    Object? overrides,
    String? addedAt,
  }) => jsonEncode({
    'manifestUrl': url,
    'addedAt': ?addedAt,
    'manifest': ?manifest,
    'disabled': ?disabled,
    'enabledOverrides': ?overrides,
    'lastCheckedAt': '2024-02-03T04:05:06+02:00',
    'lastUpdatedAt': 'not a time',
  });

  group('defaults', () {
    test('an empty support folder with no keys is empty', () async {
      final state = await read({});
      expect(state.isEmpty, isTrue);
      expect(state.cloudStream.enabled, isTrue);
      expect(state.nuvio.enabled, isTrue);
    });

    test('a missing support folder gives the empty state', () async {
      final state = await readLegacyExtensionState(
        prefs: _FakePrefs(),
        support: Directory(p.join(root.path, 'absent')),
      );
      expect(state.isEmpty, isTrue);
    });

    test('only cloudstream_enabled_v1 = false is not empty', () async {
      final state = await read({'cloudstream_enabled_v1': false});
      expect(state.cloudStream.enabled, isFalse);
      expect(state.isEmpty, isFalse);
    });
  });

  group('a source that fails', () {
    setUp(
      () => write(
        'extensions/plugin/a/meta.json',
        jsonEncode({'packageName': 'a'}),
      ),
    );

    test('for every key leaves the folders to speak alone', () async {
      final state = await read({}, source: _FailingPrefs(fails: (_) => true));
      expect(state.areKeysUnread, isTrue);
      expect(state.skyStream.plugins.single.packageName, 'a');
      expect((await read({})).areKeysUnread, isFalse);
    });

    for (final failing in ['extension_repo_urls', 'stremio_addons_v2']) {
      test('for $failing alone fails the read', () async {
        await expectLater(
          read({}, source: _FailingPrefs(fails: (key) => key == failing)),
          throwsStateError,
        );
      });
    }
  });

  group('keys at a sample value', () {
    test('SkyStream keys', () async {
      final state = await read({
        'extension_repo_urls': ['https://a.test/r', 'https://b.test/r'],
        'extension_removed_repo_urls': ['https://c.test/r'],
        'extension_collections': jsonEncode({
          'https://col.test/c': ['https://a.test/r', 7, 'https://b.test/r'],
          'https://bad.test/c': 'not a list',
        }),
        'extension_seen_plugins': jsonEncode({
          'https://a.test/r': ['pkg.one', 'pkg.two', null],
        }),
      });
      final s = state.skyStream;
      expect(s.repositories, ['https://a.test/r', 'https://b.test/r']);
      expect(s.removedRepositories, ['https://c.test/r']);
      expect(s.collections, {
        'https://col.test/c': ['https://a.test/r', 'https://b.test/r'],
      });
      expect(s.seenPackages, {
        'https://a.test/r': ['pkg.one', 'pkg.two'],
      });
      expect(() => s.repositories.add('x'), throwsUnsupportedError);
      expect(() => s.collections['x'] = [], throwsUnsupportedError);
      expect(
        () => s.collections['https://col.test/c']!.add('x'),
        throwsUnsupportedError,
      );
    });

    test('CloudStream keys', () async {
      final state = await read({
        'cloudstream_enabled_v1': false,
        'cloudstream_home_provider_v1': 'cs3:abc/Alpha/Alpha',
        'cloudstream_removed_repos_v1': ['https://gone.test/r'],
      });
      final c = state.cloudStream;
      expect(c.enabled, isFalse);
      expect(c.homeProvider, 'cs3:abc/Alpha/Alpha');
      expect(c.removedRepositories, ['https://gone.test/r']);
    });

    test('Nuvio keys, with times in UTC and scraper settings', () async {
      final state = await read({
        'nuvio_enabled_v1': false,
        'nuvio_tmdb_api_key': 'key-1',
        'nuvio_repos_v1': [
          nuvioEntry(
            addedAt: '2024-01-02T03:04:05Z',
            manifest: {
              'name': 'N',
              'scrapers': [
                {'id': 's1'},
                {'id': 's2'},
                'junk',
              ],
            },
            disabled: [' s3 ', '', 4],
            overrides: ['s4'],
          ),
        ],
        'nuvio_scraper_settings_s1': '{"a":1}',
        'nuvio_scraper_settings_s3': '{"b":true}',
      });
      final n = state.nuvio;
      expect(n.enabled, isFalse);
      expect(n.tmdbApiKey, 'key-1');
      final repo = n.repositories.single;
      expect(repo.manifestUrl, 'https://nuvio.test/manifest.json');
      expect(repo.addedAt, DateTime.utc(2024, 1, 2, 3, 4, 5));
      expect(repo.addedAt!.isUtc, isTrue);
      expect(repo.lastCheckedAt, DateTime.utc(2024, 2, 3, 2, 5, 6));
      expect(repo.lastUpdatedAt, isNull);
      expect(jsonDecode(repo.manifestJson!)['name'], 'N');
      expect(repo.disabled, ['s3']);
      expect(repo.enabledOverrides, ['s4']);
      expect(n.scraperSettings, {'s1': '{"a":1}', 's3': '{"b":true}'});
    });

    test('Stremio add-ons keep their order', () async {
      final state = await read({
        'stremio_addons_v2': [
          jsonEncode({
            'manifestUrl': 'https://one.test/manifest.json',
            'enabled': false,
            'addedAt': '2024-05-06T07:08:09Z',
            'manifest': {'id': 'one'},
          }),
          jsonEncode({'manifestUrl': 'https://two.test/manifest.json'}),
          'not json',
          jsonEncode({'manifestUrl': '  '}),
        ],
      });
      final a = state.stremio.addons;
      expect(a.map((e) => e.manifestUrl), [
        'https://one.test/manifest.json',
        'https://two.test/manifest.json',
      ]);
      expect(a[0].enabled, isFalse);
      expect(a[0].addedAt, DateTime.utc(2024, 5, 6, 7, 8, 9));
      expect(a[0].manifestJson, '{"id":"one"}');
      expect(a[1].enabled, isTrue);
      expect(a[1].addedAt, isNull);
      expect(a[1].manifestJson, isNull);
    });
  });

  group('messy keys', () {
    test('wrong-typed keys read as missing', () async {
      final state = await read({
        'extension_repo_urls': 'a string',
        'extension_removed_repo_urls': 5,
        'extension_collections': 12,
        'extension_seen_plugins': ['x'],
        'cloudstream_enabled_v1': 'false',
        'cloudstream_home_provider_v1': 3,
        'cloudstream_removed_repos_v1': {'a': 1},
        'cloudstream_repos_v1': 'x',
        'nuvio_enabled_v1': 0,
        'nuvio_tmdb_api_key': true,
        'nuvio_repos_v1': 'x',
        'stremio_addons_v2': 1,
      });
      expect(state.isEmpty, isTrue);
    });

    test(
      'list items that are not text are dropped; bad JSON maps are {}',
      () async {
        final state = await read({
          'extension_repo_urls': ['https://a.test', 1, null, '   '],
          'extension_collections': 'not json',
          'extension_seen_plugins': '[1,2]',
        });
        expect(state.skyStream.repositories, ['https://a.test']);
        expect(state.skyStream.collections, isEmpty);
        expect(state.skyStream.seenPackages, isEmpty);
      },
    );

    test('one URL in both lists is kept in both, as stored', () async {
      final state = await read({
        'extension_repo_urls': ['https://both.test/r'],
        'extension_removed_repo_urls': ['https://both.test/r'],
      });
      expect(state.skyStream.repositories, ['https://both.test/r']);
      expect(state.skyStream.removedRepositories, ['https://both.test/r']);
    });

    test('values are not trimmed or normalised', () async {
      final state = await read({
        'extension_repo_urls': [' https://A.test/r/ '],
      });
      expect(state.skyStream.repositories, [' https://A.test/r/ ']);
    });
  });

  group('SkyStream plugin folders', () {
    String meta(Map<String, Object?> extra) =>
        jsonEncode({'packageName': 'p', ...extra});

    test('reads meta.json, sorted by package name', () async {
      final text = jsonEncode({
        'packageName': 'pkg.b',
        'name': 'B',
        'version': 3,
        'repositoryUrl': 'https://repo.test/r',
      });
      write('extensions/plugin/pkg.b/meta.json', text);
      write(
        'extensions/plugin/pkg.a/meta.json',
        jsonEncode({'packageName': 'pkg.a', 'name': 7, 'repositoryUrl': 5}),
      );
      final plugins = (await read({})).skyStream.plugins;
      expect(plugins.map((e) => e.packageName), ['pkg.a', 'pkg.b']);
      expect(plugins[0].name, isNull);
      expect(plugins[0].version, 1);
      expect(plugins[0].repositoryUrl, isNull);
      expect(plugins[1].name, 'B');
      expect(plugins[1].version, 3);
      expect(plugins[1].repositoryUrl, 'https://repo.test/r');
      expect(plugins[1].detailsJson, text);
    });

    test('a meta.json without packageName is skipped', () async {
      write('extensions/plugin/x/meta.json', '{"name":"x"}');
      write('extensions/plugin/y/meta.json', '{"packageName":""}');
      write('extensions/plugin/z/meta.json', '[1]');
      write('extensions/plugin/w/meta.json', 'not json');
      final state = await read({});
      expect(state.skyStream.plugins, isEmpty);
      expect(
        state.passedOver,
        unorderedEquals([
          for (final name in ['x', 'y', 'z', 'w']) ExtensionIds.skyStream(name),
        ]),
      );
      expect(state.passedOverFor, {'a plugin whose record does not read': 4});
      expect(state.isListUnread, isFalse);
    });

    // A folder that the system refuses isn't one that v2 left empty (7A-R6).
    group('that the system refuses', () {
      /// Takes every right from [path], and says whether that did anything.
      bool refuse(String path) {
        final dir = Directory(p.join(support.path, path));
        Process.runSync('chmod', ['000', dir.path]);
        addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
        try {
          dir.listSync();
        } on FileSystemException {
          return true;
        }
        markTestSkipped('the folder lists despite chmod 000 (root?)');
        return false;
      }

      test('one plugin is passed over, and named', () async {
        write('extensions/plugin/a/meta.json', meta({'packageName': 'a'}));
        write('extensions/plugin/b/meta.json', meta({'packageName': 'b'}));
        if (!refuse('extensions/plugin/b')) return;
        final state = await read({});
        expect(state.skyStream.plugins.map((e) => e.packageName), ['a']);
        expect(state.passedOver, [ExtensionIds.skyStream('b')]);
        expect(state.passedOverFor, {
          'a plugin whose folder can not be read': 1,
        });
        expect(state.isListUnread, isFalse);
      });

      for (final folder in ['extensions/plugin', 'extensions']) {
        test('$folder leaves what the keys say, and nobody says that there '
            'was nothing', () async {
          write('extensions/plugin/a/meta.json', meta({}));
          write(csRoot('installed.json'), '[]');
          if (!refuse(folder)) return;
          final state = await read({
            'extension_repo_urls': ['https://repo.test/r'],
          });
          expect(state.skyStream.plugins, isEmpty);
          expect(state.skyStream.repositories, ['https://repo.test/r']);
          expect(state.passedOver, isEmpty);
          expect(state.isListUnread, isTrue);
        });
      }
    }, skip: Platform.isWindows ? 'chmod has no effect on Windows' : false);

    test('no folder at all is nothing to tell of', () async {
      expect((await read({})).isListUnread, isFalse);
    });

    test('a non-integer version skips the folder', () async {
      write('extensions/plugin/a/meta.json', meta({'version': '1.0'}));
      write('extensions/plugin/b/meta.json', meta({'version': 1.5}));
      write('extensions/plugin/c/meta.json', meta({'version': 1.0}));
      expect((await read({})).skyStream.plugins, isEmpty);
    });

    test('a plugin.json-only folder reads and is not written to', () async {
      final text = jsonEncode({
        'packageName': 'only.plugin',
        'name': 'Only',
        'version': 2,
        'repositoryUrl': 'https://ignored.test/r',
      });
      write('extensions/plugin/only/plugin.json', text);
      final plugins = (await read({})).skyStream.plugins;
      expect(plugins.single.packageName, 'only.plugin');
      expect(plugins.single.detailsJson, text);
      expect(plugins.single.repositoryUrl, isNull);
      expect(
        File(p.join(support.path, 'extensions/plugin/only/meta.json'))
            .existsSync(),
        isFalse,
      );
    });

    test('staging folders, temporaries and loose files are skipped', () async {
      write('extensions/plugin/.tmp-install-p-1/meta.json', meta({}));
      write('extensions/plugin/loose.json', meta({}));
      write('extensions/plugin/q/meta.json.tmp', meta({}));
      write('extensions/plugin/q/plugin.js', 'x');
      final state = await read({});
      expect(state.skyStream.plugins, isEmpty);
      expect(state.passedOver, isEmpty, reason: 'none was a plugin to v2');
      write('extensions/plugin/ok/meta.json', meta({}));
      write('extensions/plugin/ok/meta.json.tmp', '{"packageName":"tmp"}');
      final plugins = (await read({})).skyStream.plugins;
      expect(plugins.map((e) => e.packageName), ['p']);
    });
  });

  group('CloudStream files', () {
    test('keys win over repositories.json when any entry reads', () async {
      write(
        csRoot('repositories.json'),
        jsonEncode([
          {'url': 'https://file.test/r'},
        ]),
      );
      final state = await read({
        'cloudstream_repos_v1': [
          jsonEncode({
            'url': 'https://key.test/r',
            'name': 'Key repo',
            'plugins': [jsonDecode(info())],
          }),
          'garbage',
        ],
      });
      final repo = state.cloudStream.repositories.single;
      expect(repo.url, 'https://key.test/r');
      expect(repo.name, 'Key repo');
      expect(jsonDecode(repo.listingJson)['plugins'], hasLength(1));
    });

    test(
      'repositories.json is read when the key is missing or unreadable',
      () async {
        write(
          csRoot('repositories.json'),
          jsonEncode([
            {'url': 'https://file.test/r', 'name': 'F'},
            {'name': 'no url'},
            'junk',
            {
              'url': 'https://file2.test/r',
              'plugins': [
                {'name': 'n'},
              ],
            },
          ]),
        );
        final fromFile = (await read({})).cloudStream.repositories;
        expect(fromFile.map((e) => e.url), ['https://file.test/r']);
        final withBadKey = await read({
          'cloudstream_repos_v1': ['nope', '{"name":"x"}'],
        });
        expect(withBadKey.cloudStream.repositories.map((e) => e.url), [
          'https://file.test/r',
        ]);
      },
    );

    test('repositories.json.tmp is never read', () async {
      write(
        csRoot('repositories.json.tmp'),
        jsonEncode([
          {'url': 'https://tmp.test/r'},
        ]),
      );
      expect((await read({})).cloudStream.repositories, isEmpty);
    });

    test('installed plugins: relative, absolute and missing files', () async {
      write(csRoot('plugins/abc/Alpha.cs3'), 'x');
      write(csRoot('plugins/abc/Beta.cs3'), 'x');
      write(csRoot('plugins/abc/Gamma.cs3.part'), 'x');
      write(
        csRoot('installed.json'),
        jsonEncode([
          {
            'info': jsonDecode(info()),
            'repositoryUrl': 'https://r.test/r',
            'file': 'plugins/abc/Alpha.cs3',
            'providers': [
              {
                'name': 'Prov',
                'types': ['Movie'],
              },
            ],
            'extractors': 2,
            'loadError': 'boom at /secret/path',
            'loadErrorVersion': '2.9.0',
            'hasSettings': true,
          },
          {
            'info': jsonDecode(info(internal: 'Beta')),
            'repositoryUrl': 'https://r.test/r',
            'filePath':
                '/old/container/extensions/cloudstream/plugins/abc/Beta.cs3',
          },
          {
            'info': jsonDecode(info(internal: 'Gone')),
            'repositoryUrl': 'https://r.test/r',
            'file': 'plugins/abc/Gone.cs3',
          },
          {
            'info': jsonDecode(info(internal: 'Gamma')),
            'repositoryUrl': 'https://r.test/r',
            'file': 'plugins/abc/Gamma.cs3.part',
          },
          {'info': 'bad'},
          {
            'info': jsonDecode(info(internal: 'NoFile')),
            'repositoryUrl': 'https://r.test/r',
          },
        ]),
      );
      final state = await read({});
      final plugins = state.cloudStream.plugins;
      expect(plugins.map((e) => e.internalName), ['Alpha', 'Beta']);
      expect(state.passedOver, [
        ExtensionIds.cloudStream('https://r.test/r', 'Gone'),
        ExtensionIds.cloudStream('https://r.test/r', 'Gamma'),
        null, // no info
        null, // no file
      ]);
      final a = plugins[0];
      expect(a.repositoryUrl, 'https://r.test/r');
      expect(a.name, 'Alpha plugin');
      expect(a.version, 4);
      expect(a.loadError, 'boom at /secret/path');
      expect(a.loadErrorVersion, '2.9.0');
      final details = jsonDecode(a.detailsJson) as Map;
      expect(details.keys.toSet(), {
        'info',
        'repositoryUrl',
        'file',
        'providers',
        'extractors',
        'hasSettings',
      });
      expect(details['file'], 'plugins/abc/Alpha.cs3');
      expect(details['extractors'], 2);
      expect(details['hasSettings'], true);
      expect((details['info'] as Map)['iconUrl'], 'https://icons.test/128.png');
      expect(((details['providers'] as List).single as Map)['mainUrl'], '');
      final b = jsonDecode(plugins[1].detailsJson) as Map;
      expect(b['file'], 'plugins/abc/Beta.cs3');
    });

    test('no load error text appears in any detailsJson', () async {
      write(csRoot('plugins/a/A.cs3'), 'x');
      write(
        csRoot('installed.json'),
        jsonEncode([
          {
            'info': jsonDecode(info()),
            'repositoryUrl': 'https://r.test/r',
            'file': 'plugins/a/A.cs3',
            'loadError': 'SECRET-ERROR-TEXT',
            'loadErrorVersion': 'SECRET-VERSION',
          },
        ]),
      );
      final plugin = (await read({})).cloudStream.plugins.single;
      expect(plugin.loadError, 'SECRET-ERROR-TEXT');
      expect(plugin.detailsJson, isNot(contains('SECRET')));
      expect(plugin.detailsJson, isNot(contains('loadError')));
    });
  });

  group('Nuvio and Stremio entries', () {
    test('no manifest, or a manifest that is not an object', () async {
      final state = await read({
        'nuvio_repos_v1': [
          nuvioEntry(url: 'https://a.test/manifest.json'),
          nuvioEntry(url: 'https://b.test/manifest.json', manifest: 'text'),
          nuvioEntry(url: 'https://c.test/manifest.json', manifest: [1]),
          jsonEncode({'manifestUrl': ''}),
          jsonEncode({'manifest': <String, Object?>{}}),
          '[]',
          'oops',
        ],
        'stremio_addons_v2': [
          jsonEncode({'manifestUrl': 'https://s.test/m', 'manifest': 5}),
          jsonEncode({'manifestUrl': 'https://t.test/m', 'enabled': 'no'}),
        ],
      });
      final repos = state.nuvio.repositories;
      expect(repos.map((r) => r.manifestUrl), [
        'https://a.test/manifest.json',
        'https://b.test/manifest.json',
        'https://c.test/manifest.json',
      ]);
      expect(repos.every((r) => r.manifestJson == null), isTrue);
      expect(state.stremio.addons.every((a) => a.manifestJson == null), isTrue);
      expect(state.stremio.addons[1].enabled, isTrue);
    });
  });

  group('scraper settings', () {
    test('empty, invalid and non-object values are left out', () async {
      final source = _FakePrefs({
        'nuvio_repos_v1': [
          nuvioEntry(overrides: ['e', 'i', 'o', 'n', 't', 'k']),
        ],
        'nuvio_scraper_settings_e': '',
        'nuvio_scraper_settings_i': '{not json',
        'nuvio_scraper_settings_o': '[1]',
        'nuvio_scraper_settings_n': '{}',
        'nuvio_scraper_settings_t': 5,
        'nuvio_scraper_settings_k': ' {"x": 1} ',
      });
      final state = await read({}, source: source);
      expect(state.nuvio.scraperSettings, {'k': ' {"x": 1} '});
    });
  });

  group('keys asked for', () {
    test('exactly the fixed keys and the named scraper settings', () async {
      final source = _FakePrefs({
        'nuvio_auto_update_v1': false,
        'nuvio_code_https://x#s@1': 'code',
        'nuvio_scraper_settings_unnamed': '{"a":1}',
        'nuvio_repos_v1': [
          nuvioEntry(
            manifest: {
              'scrapers': [
                {'id': 'm1'},
                {'id': 'dup'},
              ],
            },
            disabled: ['d1', 'dup'],
            overrides: ['o1'],
          ),
        ],
      });
      final state = await read({}, source: source);
      expect(state.nuvio.scraperSettings, isEmpty);
      expect(source.asked.toSet(), {
        'extension_repo_urls',
        'extension_collections',
        'extension_removed_repo_urls',
        'extension_seen_plugins',
        'cloudstream_enabled_v1',
        'cloudstream_home_provider_v1',
        'cloudstream_removed_repos_v1',
        'cloudstream_repos_v1',
        'nuvio_repos_v1',
        'nuvio_enabled_v1',
        'nuvio_tmdb_api_key',
        'stremio_addons_v2',
        'nuvio_scraper_settings_m1',
        'nuvio_scraper_settings_dup',
        'nuvio_scraper_settings_d1',
        'nuvio_scraper_settings_o1',
      });
      expect(source.asked.length, source.asked.toSet().length);
      expect(source.asked, isNot(contains('nuvio_auto_update_v1')));
      expect(source.asked.any((k) => k.startsWith('nuvio_code_')), isFalse);
    });
  });

  group('read-only', () {
    test('a full read leaves the support folder as it was', () async {
      write('extensions/plugin/a/plugin.json', '{"packageName":"a"}');
      write('extensions/plugin/b/meta.json', '{"packageName":"b"}');
      write('extensions/plugin/b/meta.json.tmp', 'x');
      write(csRoot('plugins/x/A.cs3'), 'x');
      write(csRoot('repositories.json'), '[{"url":"https://r.test/r"}]');
      write(
        csRoot('installed.json'),
        jsonEncode([
          {
            'info': jsonDecode(info()),
            'repositoryUrl': 'https://r.test/r',
            'file': 'plugins/x/A.cs3',
          },
        ]),
      );
      final before = await fingerprint(support);
      final state = await read({
        'nuvio_repos_v1': [
          nuvioEntry(disabled: ['s']),
        ],
        'nuvio_scraper_settings_s': '{"a":1}',
      });
      expect(state.skyStream.plugins, hasLength(2));
      expect(state.cloudStream.plugins, hasLength(1));
      expect(state.nuvio.scraperSettings, hasLength(1));
      expect(await fingerprint(support), before);
    });

    test('the CloudStream folder is not created when absent', () async {
      await read({
        'cloudstream_repos_v1': ['{"url":"https://r.test/r"}'],
      });
      expect(
        Directory(p.join(support.path, 'extensions')).existsSync(),
        isFalse,
      );
    });
  });

  group('fix round 1', () {
    test('a plugin file that is not UTF-8 skips its folder only', () async {
      File(p.join(support.path, 'extensions/plugin/bad/meta.json'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([0xff, 0xfe]);
      File(p.join(support.path, 'extensions/plugin/bad2/plugin.json'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([0xff, 0xfe]);
      write('extensions/plugin/good/meta.json', '{"packageName":"good"}');
      final plugins = (await read({})).skyStream.plugins;
      expect(plugins.map((e) => e.packageName), ['good']);
    });

    test(
      'installed.json and repositories.json that are not UTF-8 read empty',
      () async {
        File(p.join(support.path, csRoot('installed.json')))
          ..createSync(recursive: true)
          ..writeAsBytesSync([0xff, 0xfe]);
        File(p.join(support.path, csRoot('repositories.json')))
            .writeAsBytesSync([0xff, 0xfe]);
        final state = await read({});
        expect(state.cloudStream.plugins, isEmpty);
        expect(state.cloudStream.repositories, isEmpty);
        expect(state.isListUnread, isTrue);
      },
    );

    for (final (what, text) in [
      ('is torn', '[{"info":{"internalName"'),
      ('is empty, as after a cut', ''),
      ('is no list', '{}'),
    ]) {
      test('an installed.json that $what is not taken for one without '
          'extensions', () async {
        write(csRoot('installed.json'), text);
        final state = await read({});
        expect(state.cloudStream.plugins, isEmpty);
        expect(state.passedOver, isEmpty);
        expect(state.isListUnread, isTrue);
      });
    }

    test('an old repositories.json that is torn counts only where the key has '
        'no repository', () async {
      write(csRoot('repositories.json'), '[{');
      expect((await read({})).isListUnread, isTrue);
      final state = await read({
        'cloudstream_repos_v1': ['{"url":"https://r.test/r"}'],
      });
      expect(state.isListUnread, isFalse);
      expect(state.cloudStream.repositories, hasLength(1));
    });

    test(
      'an empty or unreadable cloudstream_repos_v1 falls back to the file',
      () async {
        write(
          csRoot('repositories.json'),
          jsonEncode([
            {'url': 'https://file.test/r'},
          ]),
        );
        for (final key in [
          <String>[],
          ['nope', '{"name":"x"}', '{"url":"  "}'],
        ]) {
          final state = await read({'cloudstream_repos_v1': key});
          expect(state.cloudStream.repositories.map((e) => e.url), [
            'https://file.test/r',
          ]);
        }
      },
    );

    test('a CloudStream repository with a blank url is skipped', () async {
      write(
        csRoot('repositories.json'),
        jsonEncode([
          {'url': '   '},
          {'url': 'https://ok.test/r'},
        ]),
      );
      final repos = (await read({})).cloudStream.repositories;
      expect(repos.map((e) => e.url), ['https://ok.test/r']);
    });

    test(
      'a .tmp target is a missing file; absolute file entries resolve',
      () async {
        write(csRoot('plugins/a/T.cs3.tmp'), 'x');
        final abs = write(csRoot('plugins/a/Abs.cs3'), 'x');
        final absPath = abs.absolute.path;
        final outside = write('outside/Out.cs3', 'x').absolute.path;
        Map<String, Object?> entry(String internal, String file) => {
          'info': jsonDecode(info(internal: internal)),
          'repositoryUrl': 'https://r.test/r',
          'file': file,
        };
        write(
          csRoot('installed.json'),
          jsonEncode([
            entry('Tmp', 'plugins/a/T.cs3.tmp'),
            entry('Abs', absPath),
            entry('Out', outside),
            entry('Missing', '/nowhere.invalid/x.cs3'),
          ]),
        );
        final plugins = (await read({})).cloudStream.plugins;
        expect(plugins.map((e) => e.internalName), ['Abs', 'Out']);
        Object? fileOf(int i) =>
            (jsonDecode(plugins[i].detailsJson) as Map)['file'];
        // v2's toJson makes a path inside the CloudStream folder relative.
        expect(fileOf(0), 'plugins/a/Abs.cs3');
        expect(fileOf(1), outside.replaceAll('\\', '/'));
      },
    );

    test('version is 0 when the info has none', () async {
      write(csRoot('plugins/a/V.cs3'), 'x');
      write(
        csRoot('installed.json'),
        jsonEncode([
          {
            'info': {'name': 'V', 'url': 'https://p.test/v.cs3'},
            'repositoryUrl': 'https://r.test/r',
            'file': 'plugins/a/V.cs3',
          },
        ]),
      );
      final plugin = (await read({})).cloudStream.plugins.single;
      expect(plugin.version, 0);
      expect(plugin.internalName, 'V');
    });

    test('an empty TMDB key reads as null', () async {
      final state = await read({'nuvio_tmdb_api_key': ''});
      expect(state.nuvio.tmdbApiKey, isNull);
      expect(state.isEmpty, isTrue);
    });

    test('each part alone makes the state not empty', () async {
      expect(
        (await read({
          'nuvio_repos_v1': [nuvioEntry()],
        })).isEmpty,
        isFalse,
      );
      expect(
        (await read({
          'stremio_addons_v2': ['{"manifestUrl":"https://s.test/m"}'],
        })).isEmpty,
        isFalse,
      );
      expect(
        (await read({
          'cloudstream_repos_v1': ['{"url":"https://r.test/r"}'],
        })).isEmpty,
        isFalse,
      );
      write('extensions/plugin/a/meta.json', '{"packageName":"a"}');
      expect((await read({})).isEmpty, isFalse);
    });

    test(
      'CloudStream, Nuvio and Stremio collections are unmodifiable',
      () async {
        write(csRoot('plugins/a/A.cs3'), 'x');
        write(
          csRoot('installed.json'),
          jsonEncode([
            {
              'info': jsonDecode(info()),
              'repositoryUrl': 'https://r.test/r',
              'file': 'plugins/a/A.cs3',
            },
          ]),
        );
        final state = await read({
          'cloudstream_removed_repos_v1': ['https://x.test'],
          'cloudstream_repos_v1': ['{"url":"https://r.test/r"}'],
          'nuvio_repos_v1': [
            nuvioEntry(disabled: ['a'], overrides: ['b']),
          ],
          'stremio_addons_v2': ['{"manifestUrl":"https://s.test/m"}'],
        });
        final c = state.cloudStream;
        expect(() => c.removedRepositories.add('x'), throwsUnsupportedError);
        expect(() => c.repositories.clear(), throwsUnsupportedError);
        expect(() => c.plugins.clear(), throwsUnsupportedError);
        final n = state.nuvio;
        expect(() => n.repositories.clear(), throwsUnsupportedError);
        expect(() => n.scraperSettings['x'] = 'y', throwsUnsupportedError);
        expect(
          () => n.repositories.single.disabled.add('x'),
          throwsUnsupportedError,
        );
        expect(
          () => n.repositories.single.enabledOverrides.add('x'),
          throwsUnsupportedError,
        );
        expect(() => state.stremio.addons.clear(), throwsUnsupportedError);
      },
    );
  });
}
