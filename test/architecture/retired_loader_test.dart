// Nothing in the app plays through a downloader of the app's own: each engine
// reads its media itself, or through the local proxy. Nor does the app decrypt a
// film: each engine takes the keys. The names of the two parts that did, the
// loader and the proxy's decrypting route, come back in no code, build file or
// text.

import 'dart:convert' show utf8;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/extension_link_rules.dart' show trackedOrNewFiles;

/// Their names: classes, providers, settings, texts, files, and what the device
/// suites measured of them.
const _names = [
  'LoaderClient',
  'HttpLoaderClient',
  'LoaderCookieRules',
  'LoaderEndpoint',
  'LoaderEvent',
  'LoaderEventType',
  'LoaderException',
  'LoaderPlan',
  'LoaderRequest',
  'LoaderService',
  'LoaderStream',
  'TorrServerHelper',
  'helperPid',
  'startLoader',
  'StartLoader',
  'TorrServerStartLoader',
  'runLoader',
  'server/loader',
  'loaderClientProvider',
  'loaderServiceProvider',
  'loader_client',
  'loader_endpoint',
  'loader_provider',
  'loader_service',
  'torrserver_helper',
  'core/services/loader',
  'kLoaderPace',
  'LOADER_PACE',
  'DevUseLoader',
  'devUseLoader',
  'devUseLoaderProvider',
  'getDevUseLoader',
  'setDevUseLoader',
  _setting,
  'useLoaderRow',
  'developerUseLoader',
  'developerUseLoaderSubtitle',
  'QOE_LOADER',
  _killedRow,
  _memory,
  'loaderMemAtOpen',
  'restartAfterCut',
  'cencRoute',
  'getDecryptingDashUrl',
  'ProxyRouteHandler',
  'ProxyRouteContext',
  'extraRoutes',
  'inheritQuery',
  'core/media/cenc',
  'dash_manifest',
  'rewriteDashManifest',
  'iso_bmff',
  'parseInitSegment',
  'rewriteInitSegment',
  'decryptSegment',
  'fetchClearKey',
];

const _setting = 'dev_use_loader';
const _killedRow = 'loader-killed';
const _memory = 'loaderMem';

/// Who may say one of them still.
const _allowed = <String, Set<String>>{
  // The settings of v2.9.1: its store is read once, and this switch dropped.
  'packages/sky_data/lib/src/import/v2_settings_keys.dart': {_setting},
  'packages/sky_data/test/import/settings_import_plan_test.dart': {_setting},
  'test/data/v2_fixtures.dart': {_setting},
  'test/data/v2_fixtures_test.dart': {_setting},
  'test/data/v2_import_e2e_test.dart': {_setting},
  // The report reads the runs that were saved while there was a loader.
  'tool/qoe/report.py': {_killedRow, _memory, 'loaderMemAtOpen'},
  'tool/qoe/test_report.py': {_killedRow, _memory, 'loaderMemAtOpen'},
};

/// Not read: this file, which names them all.
bool _isRead(String path) =>
    path != 'test/architecture/retired_loader_test.dart' &&
    _text.hasMatch(path);

final _text = RegExp(
  r'\.(dart|go|kt|kts|java|gradle|swift|m|mm|h|c|cc|cpp|cmake|py|rb|sh|ps1|cmd|'
  r'yaml|yml|json|arb|xml|plist|xcprivacy|toml|properties|pro|txt|md)$',
);

/// Whole names alone: `fetchClearKey` isn't found in `fetchClearKeys`.
final _name = RegExp(
  '(?<![A-Za-z0-9_])(${_names.map(RegExp.escape).join('|')})(?![A-Za-z0-9_])',
);

/// Each place in [text], the file at [path], that has a name it may not have.
List<String> _findings(String path, String text) {
  final allowed = _allowed[path] ?? const {};
  return [
    if (_name.hasMatch(path)) '$path: its own name',
    for (final (index, line) in text.split('\n').indexed)
      for (final match in _name.allMatches(line))
        if (!allowed.contains(match[1])) '$path:${index + 1}: ${match[1]}',
  ];
}

void main() {
  test('no file names the loader or the decrypting route', () {
    final files = trackedOrNewFiles().where(_isRead).toList();
    expect(files, hasLength(greaterThan(2000)));
    expect([
      for (final path in files)
        ..._findings(
          path,
          utf8.decode(File(path).readAsBytesSync(), allowMalformed: true),
        ),
    ], isEmpty);
  });

  test('each file that may still name it does', () {
    for (final MapEntry(key: path, value: names) in _allowed.entries) {
      final text = File(path).readAsStringSync();
      final named = {for (final match in _name.allMatches(text)) match[1]};
      expect(named, names, reason: path);
    }
  });

  for (final (path, text, found) in const [
    ('lib/a.dart', "import 'package:a/core/services/loader/b.dart';", 1),
    ('lib/a.dart', 'ref.watch(loaderServiceProvider), LoaderService()', 2),
    ('lib/core/services/loader_service.dart', '', 1),
    ('lib/l10n/app_en.arb', '"developerUseLoader": "x",', 1),
    ('tool/qoe/run.sh', '--dart-define=QOE_LOADER=on', 1),
    ('tool/qoe/report.py', "'loader-killed'", 0),
    ('tool/qoe/run.sh', 'loader-killed,tls13-only', 1),
    ('test/data/v2_fixtures.dart', "'dev_use_loader', false", 0),
    ('test/data/v2_fixtures.dart', 'PrefKeys.devUseLoader', 1),
    ('lib/a.dart', "PrefKey('dev_use_loader')", 1),
    ('lib/a.dart', 'earlierLoaderFilesProvider, FontLoader, loaderMemory', 0),
    ('lib/a.dart', 'await fetchClearKeys(stream)', 0),
    ('lib/a.dart', 'await fetchClearKey(stream)', 1),
    ('lib/core/media/cenc.dart', '', 1),
    ('packages/a/go_src/b.go', 'import "server/loader"', 1),
    ('packages/a/go_src/b.go', 'go runLoader()', 1),
  ]) {
    test('"$text" in $path: $found', () {
      expect(_findings(path, text), hasLength(found));
    });
  }
}
