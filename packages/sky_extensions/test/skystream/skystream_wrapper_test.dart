// SkyStream's plugin wrapper (plan 2D-12): v2's `_buildIife`, version 4. Its
// text is v2's, fixed, and nothing compares it with v2's any more; these pin
// what each input puts in it.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

const _script = 'function search(query, cb) { cb([]); }';

void main() {
  test('the installer publishes under its namespace, binds every bridge call '
      'to the token, and carries the manifest with the custom base URL in '
      'place of its own', () {
    final text = buildSkyStreamWrapper(
      _script,
      namespace: 'com_test_a',
      manifest: {'packageName': 'com.test.a', 'baseUrl': 'https://site.test'},
      customBaseUrl: 'https://mirror.test',
    );
    expect(
      text,
      contains('globalThis["__ssInstall_com_test_a"] = function(__ssTok)'),
    );
    expect(text, contains('params.__ssTok = __ssTok;'));
    expect(
      text,
      contains(
        'const manifest = '
        '${jsonEncode({'packageName': 'com.test.a', 'baseUrl': 'https://mirror.test'})};',
      ),
    );
    expect(text, contains(_script));
    expect(text, contains("globalThis['com_test_a'] = exports;"));
    expect(text, isNot(contains('manifest.providerId')));
  });

  test('a base URL the manifest lacks is added at its end; an empty custom '
      'one changes nothing; an empty manifest stays empty, as in v2', () {
    String manifestOf(Map<String, Object?> manifest, String? custom) {
      final text = buildSkyStreamWrapper(
        _script,
        namespace: 'n',
        manifest: manifest,
        customBaseUrl: custom,
      );
      final line = text
          .split('\n')
          .firstWhere((l) => l.contains('const manifest = '));
      return line.trim().substring('const manifest = '.length);
    }

    expect(
      manifestOf({'name': 'x'}, 'https://mirror.test'),
      '{"name":"x","baseUrl":"https://mirror.test"};',
    );
    expect(
      manifestOf({'baseUrl': 'https://site.test'}, ''),
      '{"baseUrl":"https://site.test"};',
    );
    expect(manifestOf(const {}, 'https://mirror.test'), '{};');
  });

  test('a sub-provider with no base URL gets manifest.providerId', () {
    final text = buildSkyStreamWrapper(
      _script,
      namespace: 'com_test_a__one',
      manifest: {'baseUrl': 'https://site.test'},
      providerId: 'one',
    );
    expect(text, contains('manifest.providerId = "one";'));
  });

  test('the search lines of Ruling 2D-12c sit once, after the exports are '
      'gathered and before they are published', () {
    final text = buildSkyStreamWrapper(
      _script,
      namespace: 'n',
      manifest: const {},
    );
    expect(kSkyStreamSearchArityLines.allMatches(text), hasLength(1));
    final at = text.indexOf(kSkyStreamSearchArityLines);
    expect(at, greaterThan(text.indexOf('})();')));
    expect(at, lessThan(text.indexOf("globalThis['n'] = exports;")));
    expect(kSkyStreamSearchArityLines, contains('exports.search.length >= 3'));
  });

  test('the lines of Ruling 2D-48 sit once, after those of 2D-12c and before '
      'the exports are published, and give each optional export the plugin '
      'does not define one that answers []', () {
    final text = buildSkyStreamWrapper(
      _script,
      namespace: 'n',
      manifest: const {},
    );
    expect(kSkyStreamOptionalExportLines.allMatches(text), hasLength(1));
    final at = text.indexOf(kSkyStreamOptionalExportLines);
    expect(at, greaterThan(text.indexOf(kSkyStreamSearchArityLines)));
    expect(at, lessThan(text.indexOf("globalThis['n'] = exports;")));
    for (final export in ['search', 'getSettings', 'getProviders']) {
      expect(
        kSkyStreamOptionalExportLines,
        contains("if (typeof exports.$export === 'undefined')"),
        reason: export,
      );
    }
    for (final export in ['getHome', 'load', 'loadStreams']) {
      expect(
        kSkyStreamOptionalExportLines,
        isNot(contains('exports.$export ')),
        reason: '$export has no stand-in: a plugin without it is broken',
      );
    }
  });

  test('the same inputs give the same text, which holds no token', () {
    String build() => buildSkyStreamWrapper(
      _script,
      namespace: 'n',
      manifest: const {'baseUrl': 'https://site.test'},
    );
    expect(build(), build());
    expect(build(), isNot(contains('__ssTok("')));
  });
}
