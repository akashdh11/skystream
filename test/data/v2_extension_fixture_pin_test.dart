/// What the v2 import's extension fixture writes, pinned (plan 2I, Ruling
/// 2I-14).
///
/// Recorded from one run of `V2ExtensionFixture` on 2J's tree (`4be1d309`),
/// where v2's own classes wrote the state: v2's installer the SkyStream plugin
/// folders, v2's models' `toJson` the CloudStream files and the first Nuvio and
/// Stremio lists, and v2's Nuvio, TMDB and Stremio notifiers what they stored.
/// The import reads that state until v3.1, after v2's classes are gone, so the
/// fixture writes it by hand, and this test holds it to the record: every
/// SharedPreferences key and its value, and every file under the support
/// folder and its text.
///
/// One value is v2's clock: each `meta.json`'s `installSha256At`, which v2's
/// installer stamped with `DateTime.now().toIso8601String()`, a local time.
/// It is held to that shape, and the record has [_clock] in its place. The
/// second write finds any other value that changes from one write to the
/// next.
///
/// Every value is synthetic: the TMDB key is the fixture's stand-in, and so
/// are the key in the first add-on's address and the token in the load error.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'v2_fixtures.dart';

void main() {
  late Directory support;

  setUp(() {
    support = Directory.systemTemp.createTempSync('v2_extension_pin_');
  });

  tearDown(() {
    if (support.existsSync()) support.deleteSync(recursive: true);
  });

  test(
    "V2ExtensionFixture writes v2's stored formats: every SharedPreferences "
    'key and its value, and every file under the support folder and its text',
    () async {
      await V2ExtensionFixture.write(support);

      expect(await V2ExtensionFixture.snapshot(), _prefs);
      expect(_filesUnder(support), _files);
    },
  );

  test('a second write gives the same keys, values and files', () async {
    await V2ExtensionFixture.write(support);
    final prefs = await V2ExtensionFixture.snapshot();
    final files = _filesUnder(support);
    final again = Directory.systemTemp.createTempSync('v2_extension_pin_');
    addTearDown(() => again.deleteSync(recursive: true));
    // A second apart, so that a value stamped to the second differs too.
    await Future<void>.delayed(const Duration(seconds: 1));

    await V2ExtensionFixture.write(again);

    expect(await V2ExtensionFixture.snapshot(), prefs);
    expect(_filesUnder(again), files);
  });
}

/// What stands in [_files] for the time in a `meta.json`.
const String _clock = '<an ISO-8601 local time>';

/// A `meta.json`'s install time as v2's installer wrote it, with
/// `DateTime.now().toIso8601String()`: a local time, with milliseconds, and
/// with microseconds where the clock has them.
final RegExp _installedAt = RegExp(
  r'"installSha256At":"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}(?:\d{3})?)"',
);

/// Every file under [support], by its path below it with `/` between the
/// parts, and its bytes read as UTF-8 text. A `meta.json` holds one install
/// time, in v2's shape, and [_clock] takes its place.
Map<String, String> _filesUnder(Directory support) => {
  for (final entity in support.listSync(recursive: true, followLinks: false))
    if (entity is File)
      p.split(p.relative(entity.path, from: support.path)).join('/'):
          _unclocked(entity),
};

String _unclocked(File file) {
  final text = utf8.decode(file.readAsBytesSync());
  if (p.basename(file.path) != 'meta.json') return text;
  final stamps = _installedAt.allMatches(text).toList();
  expect(
    stamps,
    hasLength(1),
    reason: '${file.path} holds one install time, as v2 wrote it',
  );
  final stamp = stamps.single;
  expect(
    DateTime.tryParse(stamp[1]!),
    isNotNull,
    reason: '${file.path} holds an install time that reads as one',
  );
  return text.replaceRange(
    stamp.start,
    stamp.end,
    '"installSha256At":"$_clock"',
  );
}

/// Every SharedPreferences key the fixture wrote, and its value.
const Map<String, Object> _prefs = {
  // SkyStream: the repositories, the removed ones, a collection and the
  // plugins each repository was seen to list.
  'extension_repo_urls': [
    'https://repo-one.example.test/repo.json',
    'https://repo-two.example.test/repo.json',
    'https://both.example.test/repo.json',
  ],
  'extension_removed_repo_urls': [
    'https://gone.example.test/repo.json',
    'https://both.example.test/repo.json',
  ],
  'extension_collections':
      '{"https://collection.example.test/list.json":'
      '["https://repo-one.example.test/repo.json",'
      '"https://repo-two.example.test/repo.json"]}',
  'extension_seen_plugins':
      '{"https://repo-one.example.test/repo.json":["com.example.alpha",'
      '"com.example.seen"],'
      '"https://repo-two.example.test/repo.json":["com.example.beta",'
      '"com.example.seen"]}',

  // CloudStream: its switch, Home's provider and a removed repository.
  'cloudstream_enabled_v1': false,
  'cloudstream_home_provider_v1': 'cs3:0123456789/SamplePlugin/Sample Provider',
  'cloudstream_removed_repos_v1': ['https://cs-gone.example.test/repo.json'],

  // Nuvio: the repositories once a scraper of each was switched off, a code
  // key of the dev builds, the two switches, three scrapers' settings and
  // the TMDB key.
  'nuvio_repos_v1': [
    '{"manifestUrl":"https://nuvio-one.example.test/manifest.json",'
        '"addedAt":"2025-03-01T09:00:00.000Z",'
        '"manifest":{"name":"Nuvio One","version":"1.2.0",'
        '"description":"","author":null,"scrapers":[{"id":"s-alpha",'
        '"name":"Scraper s-alpha","version":"1.0.0",'
        '"filename":"scrapers/s-alpha.js","description":"","author":"",'
        '"supportedTypes":["movie","tv"],"enabled":true,"logo":null,'
        '"contentLanguage":[],"hasSettings":true,"formats":[],'
        '"limited":false,"supportedPlatforms":[],"disabledPlatforms":[]},'
        '{"id":"s-beta","name":"Scraper s-beta","version":"1.0.0",'
        '"filename":"scrapers/s-beta.js","description":"","author":"",'
        '"supportedTypes":["movie","tv"],"enabled":false,"logo":null,'
        '"contentLanguage":[],"hasSettings":true,"formats":[],'
        '"limited":false,"supportedPlatforms":[],"disabledPlatforms":[]},'
        '{"id":"s-shared","name":"Scraper s-shared","version":"1.0.0",'
        '"filename":"scrapers/s-shared.js","description":"","author":"",'
        '"supportedTypes":["movie","tv"],"enabled":true,"logo":null,'
        '"contentLanguage":[],"hasSettings":true,"formats":[],'
        '"limited":false,"supportedPlatforms":[],'
        '"disabledPlatforms":[]}]},"disabled":["s-alpha"],'
        '"enabledOverrides":["s-beta"],'
        '"lastCheckedAt":"2025-03-02T10:00:00.000Z",'
        '"lastUpdatedAt":"2025-03-02T08:00:00.000Z"}',
    '{"manifestUrl":"https://nuvio-two.example.test/manifest.json",'
        '"addedAt":"2025-03-05T09:00:00.000Z",'
        '"manifest":{"name":"Nuvio Two","version":"0.4.0",'
        '"description":"","author":null,"scrapers":[{"id":"s-shared",'
        '"name":"Scraper s-shared","version":"1.0.0",'
        '"filename":"scrapers/s-shared.js","description":"","author":"",'
        '"supportedTypes":["movie","tv"],"enabled":true,"logo":null,'
        '"contentLanguage":[],"hasSettings":true,"formats":[],'
        '"limited":false,"supportedPlatforms":[],'
        '"disabledPlatforms":[]}]},"disabled":["s-shared"],'
        '"enabledOverrides":[],"lastCheckedAt":null,"lastUpdatedAt":null}',
  ],
  'nuvio_code_https://nuvio-one.example.test/manifest.json#s-alpha@1.0.0':
      '// cached',
  'nuvio_enabled_v1': false,
  'nuvio_auto_update_v1': false,
  'nuvio_scraper_settings_s-alpha': '{"region":"xx","quality":2}',
  'nuvio_scraper_settings_s-shared':
      '{"verbose":true,"label":"shared by two repositories"}',
  'nuvio_scraper_settings_s-orphan': '{"left":"over"}',
  'nuvio_tmdb_api_key': 'fixture-tmdb-key-0123456789',

  // Stremio: the add-ons once the second was switched off.
  'stremio_addons_v2': [
    '{"manifestUrl":'
        '"https://addon-one.example.test/fixture-addon-key-9f3a1c/manifest.json",'
        '"manifest":{"id":"org.example.one","name":"Add-on One",'
        '"version":"1.0.0","description":"A synthetic add-on.",'
        '"logo":null,"resources":[{"name":"stream","types":["movie"],'
        '"idPrefixes":["tt"]}],"types":["movie"],"idPrefixes":["tt"],'
        '"catalogs":[{"type":"movie","id":"top","name":"Top",'
        '"extra":[{"name":"skip","isRequired":false,"options":[]}]}],'
        '"behaviorHints":{"configurable":false,'
        '"configurationRequired":false,"adult":false,"p2p":false}},'
        '"enabled":true,"addedAt":"2025-04-01T12:00:00.000Z"}',
    '{"manifestUrl":'
        '"https://addon-two.example.test/manifest.json?lang=xx",'
        '"manifest":{"id":"org.example.two","name":"Add-on Two",'
        '"version":"1.0.0","description":"A synthetic add-on.",'
        '"logo":null,"resources":[{"name":"stream","types":["movie"],'
        '"idPrefixes":["tt"]}],"types":["movie"],"idPrefixes":["tt"],'
        '"catalogs":[{"type":"movie","id":"top","name":"Top",'
        '"extra":[{"name":"skip","isRequired":false,"options":[]}]}],'
        '"behaviorHints":{"configurable":false,'
        '"configurationRequired":false,"adult":false,"p2p":false}},'
        '"enabled":false,"addedAt":"2025-04-02T12:00:00.000Z"}',
  ],
};

/// Every file under the support folder, by its path below it, and its text.
const Map<String, String> _files = {
  // CloudStream's folder: the installed plugins, each plugin's file, and the
  // repositories with the plugins they list.
  'extensions/cloudstream/installed.json':
      '[{"info":{"internalName":"SamplePlugin","name":"Sample Plugin",'
      '"url":'
      '"https://cs-one.example.test/repo.json/../SamplePlugin.cs3",'
      '"version":5,"status":1,"authors":["A. Author"],'
      '"description":"A synthetic plugin.","tvTypes":["Movie"],'
      '"language":"xx","iconUrl":null,"fileSize":1024},'
      '"repositoryUrl":"https://cs-one.example.test/repo.json",'
      '"file":"plugins/2fb0314193/SamplePlugin.cs3",'
      '"providers":[{"name":"Sample Provider",'
      '"mainUrl":"https://cs-provider.example.test","lang":"xx",'
      '"types":["Movie"],"hasMainPage":true,"sections":["Latest"]}],'
      '"extractors":1,"loadError":"Could not load '
      'https://cs-one.example.test/plugins/SamplePlugin.cs3?token=fixture-load-token-77b2: '
      'the engine refused the file","loadErrorVersion":"2.9.1",'
      '"hasSettings":false},{"info":{"internalName":"SamplePlugin",'
      '"name":"Sample Plugin","url":'
      '"https://cs-two.example.test/repo.json/../SamplePlugin.cs3",'
      '"version":7,"status":1,"authors":["A. Author"],'
      '"description":"A synthetic plugin.","tvTypes":["Movie"],'
      '"language":"xx","iconUrl":null,"fileSize":1024},'
      '"repositoryUrl":"https://cs-two.example.test/repo.json",'
      '"file":"plugins/42fd5d8ac9/SamplePlugin.cs3",'
      '"providers":[{"name":"Sample Provider",'
      '"mainUrl":"https://cs-provider.example.test","lang":"xx",'
      '"types":["Movie"],"hasMainPage":true,"sections":["Latest"]}],'
      '"extractors":1,"loadError":null,"loadErrorVersion":null,'
      '"hasSettings":false}]',
  'extensions/cloudstream/plugins/2fb0314193/SamplePlugin.cs3':
      'synthetic bytes, not a plugin',
  'extensions/cloudstream/plugins/42fd5d8ac9/SamplePlugin.cs3':
      'synthetic bytes, not a plugin',
  'extensions/cloudstream/repositories.json':
      '[{"url":"https://cs-one.example.test/repo.json",'
      '"name":"Repository One","description":"A synthetic repository.",'
      '"iconUrl":null,"plugins":[{"internalName":"SamplePlugin",'
      '"name":"Sample Plugin","url":'
      '"https://cs-one.example.test/repo.json/../SamplePlugin.cs3",'
      '"version":5,"status":1,"authors":["A. Author"],'
      '"description":"A synthetic plugin.","tvTypes":["Movie"],'
      '"language":"xx","iconUrl":null,"fileSize":1024}]},'
      '{"url":"https://cs-two.example.test/repo.json",'
      '"name":"Repository Two","description":null,"iconUrl":null,'
      '"plugins":[{"internalName":"SamplePlugin",'
      '"name":"Sample Plugin","url":'
      '"https://cs-two.example.test/repo.json/../SamplePlugin.cs3",'
      '"version":7,"status":1,"authors":["A. Author"],'
      '"description":"A synthetic plugin.","tvTypes":["Movie"],'
      '"language":"xx","iconUrl":null,"fileSize":1024}]}]',

  // SkyStream's plugin folders: each plugin's manifest and script, and the
  // record v2's installer kept beside them.
  'extensions/plugin/com.example.alpha/meta.json':
      '{"packageName":"com.example.alpha","name":"Alpha Sample",'
      '"version":3,"description":"A synthetic plugin.",'
      '"repositoryId":"repo-id-alpha",'
      '"repositoryUrl":"https://repo-one.example.test/repo.json",'
      '"installSha256":'
      '"fffc81587d0e1eaecbee4acab8355d8ffb87ded9bd648a7674af859a126867ae",'
      '"installSha256At":"$_clock"}',
  'extensions/plugin/com.example.alpha/plugin.js':
      '// synthetic plugin for com.example.alpha\n',
  'extensions/plugin/com.example.alpha/plugin.json':
      '{"packageName":"com.example.alpha","name":"Alpha Sample",'
      '"version":3,"description":"A synthetic plugin."}',
  'extensions/plugin/com.example.beta/meta.json':
      '{"packageName":"com.example.beta","name":"Beta Sample",'
      '"version":2,"description":"A synthetic plugin.",'
      '"repositoryId":"repo-id-beta",'
      '"repositoryUrl":"https://repo-two.example.test/repo.json",'
      '"installSha256":'
      '"f54739eb3816135edd4da68966d3d293b6ecf48fba750c4ff91d4cc5a310bc84",'
      '"installSha256At":"$_clock"}',
  'extensions/plugin/com.example.beta/plugin.js':
      '// synthetic plugin for com.example.beta\n',
  'extensions/plugin/com.example.beta/plugin.json':
      '{"packageName":"com.example.beta","name":"Beta Sample",'
      '"version":2,"description":"A synthetic plugin."}',
  'extensions/plugin/com.example.delta/meta.json':
      '{"packageName":"com.example.delta","name":"Delta Sample",'
      '"version":1,"description":"A synthetic plugin.",'
      '"repositoryId":null,"repositoryUrl":null,"installSha256":'
      '"a0e5e6e8a53ae2c87b21e0d011945a0af4898524b27418b82c5cbfd13bab901c",'
      '"installSha256At":"$_clock"}',
  'extensions/plugin/com.example.delta/plugin.js':
      '// synthetic plugin for com.example.delta\n',
  'extensions/plugin/com.example.delta/plugin.json':
      '{"packageName":"com.example.delta","name":"Delta Sample",'
      '"version":1,"description":"A synthetic plugin."}',
};
