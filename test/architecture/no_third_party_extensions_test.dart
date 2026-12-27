import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/extension_link_rules.dart';

// The tables below are data, one case to a line. `dart format` would break
// every case into several lines.
// dart format off

const _links = <(String path, String text, int hits)>[
  ('lib/x.dart', "const u = 'https://addons.some-host.com/manifest.json';", 1),
  ('lib/x.dart', "const u = 'https://v3-cinemeta.strem.io/manifest.json';", 0),
  ('lib/x.dart', "const u = 'https://opensubtitles-v3.strem.io/manifest.json';", 0),
  ('lib/x.dart', "const u = 'https://api.strem.io/addonscollection.json';", 0),
  ('lib/x.dart', "const u = 'https://some-addon.strem.fun/manifest.json';", 1),
  ('test/x_test.dart', "const u = 'https://addon.test/manifest.json';", 0),
  ('test/x_test.dart', "const u = 'https://raw.githubusercontent.com/owner/repo/main/repo.json';", 0),
  ('test/x_test.dart', "const u = 'https://raw.githubusercontent.com/someone/their-repo/builds/plugins.json';", 1),
  ('integration_test/x.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 0),
  ('lib/x.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 1),
  ('lib/x.dart', "const u = 'https://cs.repo/?raw.githubusercontent.com/a/b/repo.json';", 0),
  ('lib/x.dart', r"final u = 'https://cutt.ly/$code';", 0),
  ('integration_test/x/flow.yaml', '- inputText: https://gitlab.com/someone/repo/-/raw/main/Thing.cs3', 1),
  ('README.md', 'See https://github.com/akashdh11/skystream-tools/tree/main/cli', 0),
];

const _lib = 'lib/x.dart';
const _doc = 'README.md';

/// The forms the cases above leave out, a rule and a direction at a time: each
/// way a link is shaped like an extension, each allowance, and the ways a link
/// sits in text. The last column names the form for the test report.
const _moreLinks = <(String path, String text, int hits, String form)>[
  // Shaped like an extension or a repository: the last path segment.
  (_lib, "const u = 'https://files.some-host.com/dl/Thing.cs3';", 1, 'a .cs3 file on any host'),
  (_lib, "const u = 'https://files.some-host.com/dl/Thing.sky';", 1, 'a .sky file on any host'),
  (_lib, "const u = 'https://files.some-host.com/dl/THING.CS3';", 1, 'an upper-case extension'),
  (_lib, "const u = 'https://some-host.com/x/repo';", 1, 'a last segment of repo'),
  (_lib, "const u = 'https://some-host.com/x/repo.json';", 1, 'repo.json'),
  (_lib, "const u = 'https://some-host.com/x/plugins';", 1, 'plugins'),
  (_lib, "const u = 'https://some-host.com/x/providers.json';", 1, 'providers.json'),
  (_lib, "const u = 'https://some-host.com/x/repository';", 1, 'repository'),
  (_lib, "const u = 'https://some-host.com/x/repositories.json';", 1, 'repositories.json'),
  (_lib, "const u = 'https://some-host.com/x/manifest.json?v=2#top';", 1, 'a query and a fragment after the name'),
  (_lib, "const u = 'https://some-host.com/x/repo.json#top';", 1, 'a fragment after the name'),
  (_lib, "const u = 'https://some-host.com/x/repo.json/';", 1, 'a trailing slash after the name'),
  (_lib, "const u = 'https://some-host.com:8443/x/repo.json';", 1, 'a port after the host'),
  (_lib, "const u = 'https://user:pass@raw.githubusercontent.com/someone/thing/main/x.json';", 1, 'a user and password before the host'),
  (_lib, "const u = 'https://some-host.com/x/my-repo.json';", 0, 'a longer name'),
  (_lib, "const u = 'https://some-host.com/plugins/list';", 0, 'plugins as a folder'),
  (_lib, "const u = 'https://some-host.com/x/repo.html';", 0, 'another file type'),
  (_lib, "const u = 'https://some-host.com/x/manifest';", 0, 'manifest without .json'),
  (_lib, "const u = 'https://some-host.com/x';", 0, 'an ordinary link'),

  // Shaped like an extension or a repository: the host.
  (_lib, "const u = 'https://some-addon.strem.io/';", 1, 'a strem.io host that is not one of the three'),
  (_lib, "const u = 'https://some-addon.strem.fun/';", 1, 'a strem.fun host with no file'),
  (_lib, "const u = 'https://abc123-addon.baby-beamup.club';", 1, 'a beamup host'),
  (_lib, "const u = 'https://addon.beamup.dev/';", 1, 'beamup.dev'),
  (_lib, "const u = 'https://v3-cinemeta.strem.io/catalog/movie/top.json';", 0, 'Cinemeta, any path'),
  (_lib, "const u = 'https://opensubtitles-v3.strem.io/subtitles/movie/tt0111161.json';", 0, 'OpenSubtitles, any path'),
  (_lib, "const u = 'https://api.strem.io/api/addonCollectionGet';", 0, "api.strem.io, any path"),
  (_lib, "const u = 'https://example.strem.io/manifest.json';", 0, "the example. host the add-on field's hint uses"),
  (_lib, "const u = 'https://V3-Cinemeta.Strem.IO/manifest.json';", 0, 'an official host in upper case'),
  (_lib, "const u = 'https://user@v3-cinemeta.strem.io/manifest.json';", 0, 'a user before an official host'),
  (_lib, "const u = 'https://v3-cinemeta.strem.io:443/manifest.json';", 0, 'a port after an official host'),

  // Shaped like an extension or a repository: a script or JSON on a code host.
  (_lib, "const u = 'https://raw.githubusercontent.com/someone/thing/main/data.json';", 1, 'JSON on raw.githubusercontent.com'),
  (_lib, "const u = 'https://raw.githubusercontent.com/someone/thing/main/run.js';", 1, 'JS on raw.githubusercontent.com'),
  (_lib, "const u = 'https://cdn.jsdelivr.net/gh/someone/thing@main/run.js';", 1, 'JS on cdn.jsdelivr.net'),
  (_lib, "const u = 'https://gitlab.com/someone/thing/-/raw/main/data.json';", 1, 'JSON on gitlab.com'),
  (_lib, "const u = 'https://codeberg.org/someone/thing/raw/branch/main/run.js';", 1, 'JS on codeberg.org'),
  (_lib, "const u = 'https://raw.githubusercontent.com/simple-icons/simple-icons/11.10.0/icons/github.svg';", 0, 'an image on a code host'),
  (_lib, "const u = 'https://raw.githubusercontent.com/someone/thing/main/install.sh';", 0, 'a shell script on a code host'),
  (_lib, "const u = 'https://gitlab.com/users/sign_in';", 0, 'a page on a code host'),
  (_lib, "const u = 'https://api.some-host.com/data.json';", 0, 'JSON on a host that is not a code host'),

  // Synthetic hosts point nowhere, so a link to one is not a link to anything.
  (_lib, "const u = 'https://addon.test/manifest.json';", 0, 'a .test host in app code'),
  (_lib, "const u = 'https://addon.test:8443/manifest.json';", 0, 'a .test host with a port'),
  (_lib, "const u = 'https://addon.example/manifest.json';", 0, 'a .example host'),
  (_lib, "const u = 'https://addon.invalid/manifest.json';", 0, 'a .invalid host'),
  (_lib, "const u = 'https://addon.localhost/manifest.json';", 0, 'a .localhost host'),
  (_lib, "const u = 'https://example.com/manifest.json';", 0, 'example.com'),
  (_lib, "const u = 'http://localhost:7000/manifest.json';", 0, 'localhost with a port'),
  (_lib, "const u = 'http://127.0.0.1:7000/manifest.json';", 0, '127.0.0.1'),
  (_lib, "const u = 'http://10.0.2.2:7000/manifest.json';", 0, '10.0.2.2, the emulator host'),
  ('tool/qoe/vm/x.py', "FIXTURE = 'http://10.211.55.2:8765/SkyStreamTest.cs3'", 0, '10.211.55.2, the Parallels host the VM rounds serve the fixture from'),
  (_lib, "const u = 'http://10.211.55.3:8765/Thing.cs3';", 1, 'another address on the Parallels network'),
  (_lib, "const u = 'http://0.0.0.0:7000/manifest.json';", 0, '0.0.0.0'),
  (_lib, "const u = 'http://addons/manifest.json';", 0, 'a host with no dot'),
  (_lib, r"const u = 'https://$host/manifest.json';", 0, 'an interpolated host'),
  (_lib, r"const u = 'https://${host}/repo.json';", 0, 'an interpolated host in braces'),
  (_lib, r"const u = 'https://addon.$domain/manifest.json';", 0, 'a host with an interpolated tail'),
  (_lib, "const u = 'https://example-addons.com/manifest.json';", 1, 'a host that only starts with example'),
  (_lib, "const u = 'https://addon.test.some-host.com/manifest.json';", 1, 'a host with .test inside'),
  (_lib, "const u = 'https://localhost.some-host.com/manifest.json';", 1, 'a host that starts with localhost'),

  // Placeholder repositories and SkyStream's own.
  (_lib, "const u = 'https://raw.githubusercontent.com/u/r/main/x.json';", 0, 'u/r'),
  (_lib, "const u = 'https://raw.githubusercontent.com/a/b/main/manifest.json';", 0, 'a/b'),
  (_lib, "const u = 'https://raw.githubusercontent.com/Owner/Repo/main/manifest.json';", 0, 'Owner/Repo'),
  (_lib, "const u = 'https://raw.githubusercontent.com/user/repo/main/repo.json';", 0, 'user/repo'),
  (_lib, "const u = 'https://github.com/user/repo/raw/main/repo.json';", 0, 'a placeholder on github.com'),
  (_lib, "const u = 'https://cdn.jsdelivr.net/gh/owner/repo@main/run.js';", 0, 'a placeholder on jsDelivr'),
  (_lib, "const u = 'https://raw.githubusercontent.com/akashdh11/skystream/main/plugins.json';", 0, "SkyStream's own repository"),
  (_lib, "const u = 'https://github.com/akashdh11/skystream-tools/raw/main/repo.json';", 0, "SkyStream's tools repository"),
  (_lib, "const u = 'https://raw.githubusercontent.com/owner/repository/main/repo.json';", 1, 'a repository that only starts like the placeholder'),
  (_lib, "const u = 'https://raw.githubusercontent.com/akashdh11/other/main/repo.json';", 1, "another repository of SkyStream's owner"),

  // The spec section 11 compatibility repositories: test-side files only.
  ('test/x_test.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 0, 'recloudstream/extensions in test/'),
  ('tool/x.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 0, 'recloudstream/extensions in tool/'),
  ('.github/workflows/x.yml', 'url: https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json', 0, 'recloudstream/extensions in .github/'),
  ('packages/sky_core/test/x_test.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 0, 'recloudstream/extensions in a package test/'),
  ('test/x_test.dart', "const u = 'https://raw.githubusercontent.com/yoruix/nuvio-providers/main/manifest.json';", 0, 'yoruix/nuvio-providers in test/'),
  ('packages/sky_core/lib/x.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 1, 'recloudstream/extensions in a package lib/'),
  ('lib/x.dart', "const u = 'https://raw.githubusercontent.com/yoruix/nuvio-providers/main/manifest.json';", 1, 'yoruix/nuvio-providers in lib/'),
  ('docs/x.md', 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json', 1, 'recloudstream/extensions in docs/'),
  ('README.md', 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json', 1, 'recloudstream/extensions in the README'),
  ('testing/x.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 1, 'a folder that only starts with test'),
  ('lib/test/x.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 1, 'a test folder below lib/'),
  ('packages/sky_core/lib/test/x.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 1, 'a test folder below a package lib/'),
  ('test/x_test.dart', "const u = 'https://raw.githubusercontent.com/recloudstream/other/master/repo.json';", 1, 'another repository of the same owner'),

  // CloudStream's repository shortcut: the embedded link is the one judged.
  (_lib, "const u = 'https://cs.repo/?raw.githubusercontent.com/someone/thing/main/repo.json';", 1, 'cs.repo, an embedded link with no scheme'),
  (_lib, "const u = 'https://cs.repo/?https://raw.githubusercontent.com/someone/thing/main/repo.json';", 1, 'cs.repo, an embedded link with a scheme'),
  (_lib, "const u = 'https://cs.repo?raw.githubusercontent.com/someone/thing/main/repo.json';", 1, 'cs.repo with no slash before the ?'),
  (_lib, "const u = 'https://cs.repo?raw.githubusercontent.com/a/b/repo.json';", 0, 'cs.repo with no slash before the ?, to a placeholder'),
  (_lib, "const u = 'https://cs.repo/someone/repo.json';", 1, 'cs.repo with no embedded link is an ordinary link'),
  (_lib, "const u = 'https://cs.repo/?terrarepo';", 0, 'cs.repo with a shortcode'),
  ('test/x_test.dart', "const u = 'https://cs.repo/?raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 0, 'cs.repo to a compatibility repository in test/'),
  (_lib, "const u = 'https://cs.repo/?raw.githubusercontent.com/recloudstream/extensions/master/repo.json';", 1, 'cs.repo to a compatibility repository in lib/'),

  // The two install-link schemes.
  (_lib, "const u = 'stremio://some-addon.strem.fun/manifest.json';", 1, 'a stremio:// link'),
  (_lib, "const u = 'stremio://v3-cinemeta.strem.io/manifest.json';", 0, 'a stremio:// link to Cinemeta'),
  (_lib, "const u = 'cloudstreamrepo://raw.githubusercontent.com/someone/thing/main/repo.json';", 1, 'a cloudstreamrepo:// link'),
  (_lib, "const u = 'cloudstreamrepo://raw.githubusercontent.com/a/b/repo.json';", 0, 'a cloudstreamrepo:// link to a placeholder'),

  // How a link sits in text.
  (_doc, 'Add https://some-host.com/x/repo.json, then restart.', 1, 'a comma after the link'),
  (_doc, 'Add https://some-host.com/x/repo.json.', 1, 'a full stop after the link'),
  (_doc, '[the list](https://some-host.com/x/repo.json)', 1, 'a markdown link'),
  (_doc, '**https://some-host.com/x/repo.json**', 1, 'markdown bold'),
  (_doc, '<https://some-host.com/x/repo.json>', 1, 'an autolink'),
  (_doc, '| `https://some-host.com/x/repo.json` |', 1, 'a table cell'),
  (_lib, r"const u = 'https://some-host.com/${base}/repo.json';", 1, 'a Dart interpolation in the path'),
  ('assets/x.json', r'{"url":"https:\/\/some-host.com\/x\/repo.json"}', 1, 'slashes escaped for JSON'),
  (_lib, "const a = 'https://some-host.com/a/repo.json', b = 'https://other-host.com/b/plugins.json';", 2, 'two links on one line'),
  (_lib, "// see https://some-host.com/x/repo.json\nconst u = 'https://other-host.com/y/plugins.json';", 2, 'a comment and a string'),
  (_lib, "const u = 'HTTPS://Some-Host.com/x/Repo.JSON';", 1, 'upper case'),
  (_lib, 'https://', 0, 'a scheme alone'),
  (_lib, '', 0, 'an empty file'),
];

/// One file for [bundleViolations]: its path, its text, whether it is flagged,
/// and the form for the test report.
const _bundles = <(String path, String text, bool flagged, String form)>[
  ('test/fixtures/Other.sky', '', true, 'a .sky file'),
  ('test/fixtures/OTHER.CS3', '', true, 'an upper-case .cs3'),
  ('assets/plugins/x.cs3', '', false, "the app's own template folder"),
  ('packages/cs3_engine/test_extension/x.cs3', '', false, "the engine's test extension folder"),
  ('packages/cs3_engine/engine/test-fixtures/x.cs3', '', false, "the engine's fixtures folder"),
  ('assets/plugins-extra/x.cs3', '', true, 'a folder that only starts like an allowed one'),
  ('docs/assets/plugins/x.cs3', '', true, 'an allowed folder name below another folder'),
  ('packages/cs3_engine/engine/test-fixtures-old/x.cs3', '', true, 'a fixtures folder with a longer name'),
  ('test/f/a.json', '{"scrapers": [{"id": "x"}]}', true, 'a Nuvio manifest'),
  ('test/f/a.json', '{"scrapers": []}', true, 'an empty scrapers list'),
  ('test/f/a.json', '{"scrapers": "x"}', false, 'scrapers that is not a list'),
  ('test/f/a.json', '{"data": {"scrapers": [{"id": "x"}]}}', false, 'scrapers below the top level'),
  ('test/f/a.json', '[{"scrapers": []}]', false, 'a list at the top'),
  ('test/f/a.json', '{"name": "r", "pluginLists": ["https://repo.test/plugins.json"]}', true, 'a CloudStream repository'),
  ('test/f/a.json', '{"id": "a.b", "resources": ["stream"], "types": ["movie"], "name": "n"}', true, 'a Stremio manifest'),
  ('test/f/a.json', '{"id": "a.b", "resources": ["stream"]}', false, 'a manifest without types'),
  ('test/f/a.json', '{"resources": ["stream"], "types": ["movie"]}', false, 'a manifest without an id'),
  ('test/f/a.json', 'not json', false, 'text that is not JSON'),
  ('test/f/a.json', '', false, 'an empty JSON file'),
  ('test/f/a.json', '{}', false, 'an empty object'),
  ('assets/plugins/plugin.json', '{"scrapers": [{"id": "x"}]}', false, 'a manifest in the template folder'),
  ('test/f/a.js', 'async function getStreams(id) { return []; }', true, 'a function declaration'),
  ('test/f/a.js', 'const getStreams = async (id) => [];', true, 'an arrow function'),
  ('test/f/a.js', 'exports.getStreams = function (id) {};', true, 'an exports assignment'),
  ('test/f/a.js', 'module.exports = { getStreams: async (id) => [] };', true, 'an object property'),
  ('test/f/a.js', 'class P {\n  async getStreams(id) { return []; }\n}', true, 'a method'),
  ('test/f/a.mjs', 'export async function getStreams(id) { return []; }', true, 'a module script'),
  ('test/f/a.js', 'const gs = module.exports.getStreams || globalThis.getStreams;', false, 'a script that only looks the function up'),
  ('test/f/a.js', 'if (typeof getStreams === "function") { getStreams(1); }', false, 'a comparison and a call'),
  ('test/f/a.js', 'function getStreamsCount() {}', false, 'a longer name'),
  ('test/f/a.txt', 'function getStreams() {}', false, 'a file that is not a script'),
  ('assets/plugins/plugin.js', 'async function getStreams(id) { return []; }', false, 'a script in the template folder'),
  ('lib/a.dart', 'void getStreams() {}', false, 'Dart source, which the link rule covers'),
];

const _device = 'integration_test/x_test.dart';

/// One file for [siteListViolations]: its path, its text, whether it holds a
/// list of real sites, and the form for the test report.
const _siteLists = <(String path, String text, bool isList, String form)>[
  (_device, "const s = ['https://one.com/', 'https://two.com/'];", true, "two sites in the app's device tests"),
  ('packages/x/example/integration_test/x_test.dart', "const s = [\n  'https://one.com/',\n  'https://two.com/',\n];", true, "two sites in a package's example, a line to each"),
  ('packages/x/integration_test/x_test.dart', "const s = ['https://one.com/', 'https://two.com/'];", true, "two sites in a package's device tests"),
  (_device, "const s = 'https://one.com/,https://two.com/';", true, 'two sites in one string'),
  (_device, "const s = 'https://one.com/;https://two.com/';", true, 'two sites in one string, a semicolon between them'),
  (_device, "const s = 'https://one.com/%2Chttps://two.com/';", true, 'two sites in one string, the comma escaped'),
  ('integration_test/sites.env', 'SITES=https://one.com/,https://two.com/', true, 'two sites in a file of definitions'),
  ('integration_test/sites.txt', 'https://one.com/\nhttps://two.com/', true, 'two sites in a text file'),
  (_device, "const s = {'a': 'https://one.com/', 'b': 'http://two.com:8080/x'};", true, 'two sites in a map'),
  (_device, '// https://one.com/ and https://two.com/', true, 'two sites in a comment'),
  ('integration_test/sites.json', r'["https:\/\/one.com\/", "https:\/\/two.com\/"]', true, 'two sites in a JSON file, slashes escaped'),
  (_device, "const s = ['https://one.com/a', 'https://ONE.com/b'];", false, 'two pages of one site'),
  (_device, "const s = ['https://a.example/', 'https://b.test/', 'http://10.0.2.2:80/'];", false, 'made-up sites'),
  (_device, "const s = ['https://test-streams.mux.dev/x', 'https://devstreaming-cdn.apple.com/y', 'https://one.com/'];", false, 'public test films and one site'),
  ('packages/x/example/windows/CMakeLists.txt', 'https://one.com/ https://two.com/', false, "a runner's build script"),
  ('packages/x/example/pubspec.yaml', '# https://dart.dev/x\n# https://flutter.dev/y', false, 'the comments that flutter create writes'),
  ('test/x_test.dart', "const s = ['https://one.com/', 'https://two.com/'];", false, 'a host test, which visits nothing'),
  ('packages/x/example/test/x_test.dart', "const s = ['https://one.com/', 'https://two.com/'];", false, "a host test of a package's example"),
];

// dart format on

/// UTF-8 where a stray byte is a replacement character, not an exception, so a
/// text file in another encoding cannot stop the scan.
const _lenientUtf8 = Utf8Codec(allowMalformed: true);

String _read(String path) =>
    File(path).readAsStringSync(encoding: _lenientUtf8);

const _maxTextBytes = 3 * 1024 * 1024;
const _nulWindow = 8 * 1024;

/// Whether [path] is a file the link scan reads: under 3 MB, with no NUL byte in
/// its first 8 KB.
bool _isScannableText(String path) {
  final file = File(path);
  if (file.lengthSync() >= _maxTextBytes) return false;
  final handle = file.openSync();
  try {
    return !handle.readSync(_nulWindow).contains(0);
  } finally {
    handle.closeSync();
  }
}

const _thisTest = 'test/architecture/no_third_party_extensions_test.dart';
const _theRules = 'test/architecture/support/extension_link_rules.dart';

void main() {
  for (final (path, text, hits) in _links) {
    test(
      'extension-link: $hits in $path, $text',
      () => expect(extensionLinkViolations(path, text), hasLength(hits)),
    );
  }
  test('bundles are flagged outside the allowed places', () {
    final v = bundleViolations(
      [
        'assets/plugins/plugin.json',
        'packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3',
        'test/fixtures/Other.cs3',
        'tool/scraper.js',
        'test/fixtures/manifest.json',
      ],
      (p) => switch (p) {
        'tool/scraper.js' => 'async function getStreams(id) { return []; }',
        'test/fixtures/manifest.json' => '{"scrapers": [{"id": "x"}]}',
        _ => '{}',
      },
    );
    expect(v.map((x) => x.path), [
      'test/fixtures/Other.cs3',
      'tool/scraper.js',
      'test/fixtures/manifest.json',
    ]);
  });
  for (final (path, text, isList, form) in _siteLists) {
    test(
      'site-list: ${isList ? 'flags' : 'passes'} $form',
      () => expect(siteListViolations(path, text), hasLength(isList ? 1 : 0)),
    );
  }
  test('a list of sites is reported once, at its second site', () {
    final v = siteListViolations(
      'integration_test/x_test.dart',
      "const a = [\n  'https://one.com/',\n  'https://two.com/',\n  'https://three.com/',\n];",
    ).single;
    expect(v.rule, 'site-list');
    expect(v.line, 3);
    expect(v.detail, contains('one.com, two.com'));
  });
  test('the repository holds no third-party extension, bundle or link, '
      'and no list of sites', () {
    final files = trackedOrNewFiles()
        .where((f) => f != _thisTest && f != _theRules)
        .toList();
    final v = [
      ...bundleViolations(files, _read),
      for (final f in files.where(_isScannableText))
        ...extensionLinkViolations(f, _read(f)),
      for (final f in files.where(_isScannableText))
        ...siteListViolations(f, _read(f)),
    ];
    expect(v, isEmpty, reason: v.join('\n'));
  });

  group('more link forms', () {
    for (final (path, text, hits, form) in _moreLinks) {
      test(
        'extension-link: $hits, $form',
        () => expect(extensionLinkViolations(path, text), hasLength(hits)),
      );
    }
    test('a link violation names its rule, file, line and what to do', () {
      final v = extensionLinkViolations(
        _lib,
        "final a = 1;\n\nconst u = 'https://some-host.com/x/repo.json';\n",
      ).single;
      expect(v.rule, 'extension-link');
      expect(v.path, _lib);
      expect(v.line, 3);
      expect(
        v.detail,
        allOf(
          contains('https://some-host.com/x/repo.json'),
          contains('owner/repo'),
        ),
      );
      expect(v.toString(), startsWith('extension-link lib/x.dart:3  '));
    });
    test('violations come back in source order, one to a link', () {
      final v = extensionLinkViolations(
        _lib,
        "const a = 'https://one.some-host.com/repo.json';\nconst ok = 'https://addon.test/manifest.json';\n"
        "const b = 'https://two.some-host.com/plugins.json', c = 'https://three.some-host.com/x.cs3';\n",
      );
      expect([for (final x in v) x.line], [1, 3, 3]);
      expect(
        [for (final x in v) x.detail.contains('three.some-host.com')],
        [false, false, true],
      );
    });
    test('a CRLF file keeps its line numbers and its links whole', () {
      final v = extensionLinkViolations(
        _lib,
        'a\r\n// https://some-host.com/x/repo.json\r\nb\r\n',
      ).single;
      expect(v.line, 2);
      expect(
        v.detail,
        startsWith(
          'a repository list or manifest: https://some-host.com/x/repo.json. ',
        ),
      );
    });
  });

  group('more bundle forms', () {
    for (final (path, text, flagged, form) in _bundles) {
      test('${flagged ? 'flags' : 'passes'} $path: $form', () {
        final v = bundleViolations([path], (_) => text);
        expect(v.map((x) => x.path), flagged ? [path] : isEmpty);
      });
    }
    test('a JSON file saved with a byte order mark still parses', () {
      final v = bundleViolations([
        'test/f/a.json',
      ], (_) => '\u{FEFF}{"scrapers": [{"id": "x"}]}');
      expect(v.map((x) => x.path), ['test/f/a.json']);
    });
    test(
      'a bundle violation names its rule and file, and a script its line',
      () {
        final v = bundleViolations([
          'test/fixtures/Other.cs3',
          'tool/a.js',
        ], (_) => 'var a = 1;\n\nfunction getStreams() {}\n');
        expect(
          [for (final x in v) x.rule],
          ['extension-bundle', 'extension-bundle'],
        );
        expect([for (final x in v) x.line], [0, 3]);
        expect(
          v.first.toString(),
          startsWith('extension-bundle test/fixtures/Other.cs3  '),
        );
        expect(v.last.toString(), startsWith('extension-bundle tool/a.js:3  '));
      },
    );
    test(
      'only the JSON and script files outside the allowed folders are read',
      () {
        final read = <String>[];
        bundleViolations(
          [
            'lib/a.dart',
            'assets/logo.png',
            'test/x.json',
            'tool/y.js',
            'assets/plugins/z.json',
            'q/Other.cs3',
            'README.md',
          ],
          (p) {
            read.add(p);
            return '';
          },
        );
        expect(read, ['test/x.json', 'tool/y.js']);
      },
    );
  });

  group('trackedOrNewFiles', () {
    late List<String> files;
    setUpAll(() => files = trackedOrNewFiles());

    test('lists tracked and new files, repo-relative, sorted, once each', () {
      expect(files, contains('pubspec.yaml'));
      expect(files, contains(_thisTest));
      expect(files, orderedEquals([...files]..sort()));
      expect(files.toSet(), hasLength(files.length));
    });
    test('leaves out what .gitignore ignores', () {
      expect(
        files.where(
          (f) =>
              f.startsWith('build/') ||
              f.startsWith('.dart_tool/') ||
              f.startsWith('.git/'),
        ),
        isEmpty,
      );
    });
    test('lists files only: nothing deleted, linked or a folder', () {
      final notFiles = files.where(
        (f) =>
            FileSystemEntity.typeSync(f, followLinks: false) !=
            FileSystemEntityType.file,
      );
      expect(notFiles, isEmpty);
    });
  });

  group('_isScannableText', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('scannable_text'));
    tearDown(() => dir.deleteSync(recursive: true));

    String write(String name, List<int> bytes) {
      final file = File('${dir.path}/$name')..writeAsBytesSync(bytes);
      return file.path;
    }

    test(
      'text is scannable',
      () => expect(
        _isScannableText(write('a.txt', utf8.encode('hello'))),
        isTrue,
      ),
    );
    test(
      'an empty file is scannable',
      () => expect(_isScannableText(write('a.txt', const [])), isTrue),
    );
    test('a NUL byte in the first 8 KB makes a file binary', () {
      expect(
        _isScannableText(write('a.bin', [...utf8.encode('PNG'), 0, 1, 2])),
        isFalse,
      );
      expect(
        _isScannableText(
          write('b.bin', [...List.filled(_nulWindow - 1, 65), 0]),
        ),
        isFalse,
      );
    });
    test('a NUL byte after the first 8 KB does not', () {
      expect(
        _isScannableText(write('a.txt', [...List.filled(_nulWindow, 65), 0])),
        isTrue,
      );
    });
    test('3 MB and over is too big, just under is not', () {
      expect(
        _isScannableText(write('big.txt', List.filled(_maxTextBytes, 65))),
        isFalse,
      );
      expect(
        _isScannableText(write('fits.txt', List.filled(_maxTextBytes - 1, 65))),
        isTrue,
      );
    });
  });
}
