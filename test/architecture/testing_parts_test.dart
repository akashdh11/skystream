// What a package keeps for tests never ships. A package may have a second
// library, `testing.dart`, with stand-ins that other packages' tests need:
// sky_downloads has a film server there, with a made-up certificate and its
// key. Nothing under lib/ or packages/*/lib/ may import it, so none of it
// reaches the app.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';

/// Whether the file at [path] is itself such a part.
bool _isTestingPart(String path) =>
    RegExp(r'^packages/[^/]+/lib/(testing\.dart$|src/testing/)').hasMatch(path);

/// Whether [uri], as a directive writes it, names such a part, by its package or
/// from beside it.
bool _namesTestingPart(String uri) => RegExp(
  r'^package:[^/]+/(testing\.dart$|src/testing/)|^(\.\./)*(src/)?testing/|'
  r'^(\.\./)*testing\.dart$',
).hasMatch(uri);

/// The directives of [file] that bring a testing part into shipping code.
List<String> _findings(SourceFile file) => [
  if (!_isTestingPart(file.path))
    for (final directive in directivesOf(file))
      if (_namesTestingPart(directive.uri))
        '${file.path}:${directive.line} names ${directive.uri}, which is for '
            'tests alone',
];

List<String> _scan(String path, String code) =>
    _findings(parseSource(path, code));

void main() {
  test('nothing that ships imports what a package keeps for tests', () {
    final shipping = CodeScope(Directory.current).newAppCodeFiles().toList();
    // The rule reads the package it was written for, and the app.
    expect(shipping, contains('packages/sky_downloads/lib/testing.dart'));
    expect(shipping.any((path) => path.startsWith('lib/')), isTrue);

    final found = [
      for (final file in loadSources(shipping)) ..._findings(file),
    ];
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('the rule sees every way to name one, and nothing else', () {
    const app = 'lib/common/x.dart';
    const barrel = 'packages/sky_downloads/lib/sky_downloads.dart';
    for (final (path, uri) in [
      (app, 'package:sky_downloads/testing.dart'),
      (app, 'package:sky_downloads/src/testing/film_server.dart'),
      (barrel, 'src/testing/film_server.dart'),
      (barrel, 'testing.dart'),
      ('packages/sky_downloads/lib/src/files/a.dart', '../testing/valve.dart'),
      ('packages/sky_downloads/lib/src/files/a.dart', '../../testing.dart'),
    ]) {
      expect(_scan(path, "import '$uri';"), hasLength(1), reason: uri);
      expect(_scan(path, "export '$uri';"), hasLength(1), reason: uri);
    }
    for (final (path, uri) in [
      (app, 'package:sky_downloads/sky_downloads.dart'),
      (app, 'package:skystream/common/testing_ground.dart'),
      ('packages/sky_downloads/lib/testing.dart', 'src/testing/valve.dart'),
      ('packages/sky_downloads/lib/src/testing/film_server.dart', 'valve.dart'),
    ]) {
      expect(_scan(path, "import '$uri';"), isEmpty, reason: '$path: $uri');
    }
  });
}
