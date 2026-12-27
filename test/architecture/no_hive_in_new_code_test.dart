// The app never opens Hive (plan 1I, Ruling 14; plan 7E-3). v2 kept its data in
// five Hive boxes, and the new app keeps it in sky_data's database. The one
// place in shipping code that still reads Hive is sky_data's importer, which
// copies the boxes of an install of v2 in once and never writes them. So Hive
// can leave the app together with the importer.
//
// "Shipping" is what CodeScope.appCodeFiles() gives: every Dart file under lib/
// and under the lib/ of each package but sky_test, those of legacy_paths.txt,
// the player's engines and the kept packages included. Test support that writes
// v2's boxes is outside it on purpose, because it has to write them the way v2
// did: test/support/v2/, test/data/v2_fixtures.dart and sky_data's
// test/support/hive_fixtures.dart.
//
// The rule reads the import and export directives of a file, the choices of a
// conditional import included, and not its text. A comment or a string that
// says `import 'package:hive/hive.dart'` is no offender, and a line break, a
// prefix or a show list hides nothing.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import '../../tool/src/workspace.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// The folder of shipping code that may read Hive: sky_data's importer, which
/// holds `v2_box_reader.dart`. It ends in a `/`, so `import_old/` is not in it.
const _importer = 'packages/sky_data/lib/src/import/';

/// The folders the rule lets through.
const _allowed = [_importer];

/// A URI of Hive's two packages, `package:hive` and `package:hive_flutter`, as
/// a directive writes it. The URI has to start with the package and the name has
/// to end at the `/`, so `package:archive/` and `package:skystream/core/hive/`,
/// which have `hive` in them, are not Hive.
final _hive = RegExp(r'^package:hive(?:_flutter)?/');

/// The findings of [pattern] in the directives of [file], none when [file] is in
/// one of the [allow] folders. [pattern] is matched against the URI of each
/// import and export, and against each `if (...)` choice of a conditional
/// import.
List<Violation> _scan(SourceFile file, RegExp pattern, List<String> allow) {
  if (allow.any(file.path.startsWith)) return const [];
  return [
    for (final directive in directivesOf(file))
      if (pattern.hasMatch(directive.uri))
        Violation(
          rule: 'hive-import',
          path: file.path,
          line: directive.line,
          detail:
              '${directive.isExport ? 'exports' : 'imports'} ${directive.uri}; '
              'new code keeps its data in package:sky_data, and only $_importer '
              'reads Hive',
        ),
  ];
}

/// The findings of the rule in the source text [source] of the file at the repo
/// path [path], in source order.
List<Violation> scanSource(String path, String source) =>
    _scan(parseSource(path, source), _hive, _allowed);

/// The files the scan reads: every Dart file under `lib/` and under the `lib/`
/// of each package. Generated files, every test folder and `sky_test` are not in
/// it.
List<String> shippingPaths() =>
    CodeScope(Directory.current).appCodeFiles().toList();

/// The findings of [pattern] in every file of [shippingPaths], except those in
/// the [allow] folders.
List<Violation> scanShipping(RegExp pattern, {List<String> allow = const []}) =>
    [
      for (final file in loadSources(shippingPaths()))
        ..._scan(file, pattern, allow),
    ];

// Paths and code for the cases below.
const _app = 'lib/app/x.dart';
const _reader = 'packages/sky_data/lib/src/import/v2_box_reader.dart';
const _import = "import 'package:hive/hive.dart';";
const _flutterImport = "import 'package:hive_flutter/hive_flutter.dart';";

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the rule: the path of a file, the code in it, how many findings
/// the scan gives, and the form, which names the test.
final _cases = <(String path, String code, int hits, String form)>[
  // Hive's two packages, in the forms a directive takes
  (_app, _import, 1, 'a package:hive import'),
  (_app, _flutterImport, 1, 'a package:hive_flutter import'),
  (_app, "export 'package:hive/hive.dart';", 1, 'an export of package:hive'),
  (_app, "export 'package:hive_flutter/hive_flutter.dart' show Box;", 1, 'an export of package:hive_flutter'),
  (_app, 'import "package:hive/hive.dart" as hive;', 1, 'double quotes and a prefix'),
  (_app, "import 'package:hive_flutter/hive_flutter.dart' show Box;", 1, 'a show list'),
  (_app, "import 'package:hive/hive.dart' hide Box;", 1, 'a hide list'),
  (_app, "import 'package:hive/src/box/box_impl.dart';", 1, 'a file inside the package'),
  (_app, "import\n    'package:hive/hive.dart'\n    as hive;", 1, 'broken over lines'),
  (_app, "import /* the boxes */ 'package:hive/hive.dart';", 1, 'a comment inside the directive'),
  (_app, "import 'src/stub.dart' if (dart.library.io) 'package:hive/hive.dart';", 1, 'a conditional import, Hive in the if'),
  (_app, "import 'package:hive/hive.dart' if (dart.library.js_interop) 'src/web.dart';", 1, 'a conditional import, Hive as the default'),
  (_app, "import 'src/stub.dart'\n    if (dart.library.io) 'src/io.dart'\n    if (dart.library.js_interop) 'package:hive_flutter/hive_flutter.dart';", 1, 'a conditional import over lines'),
  (_app, "import 'dart:io';\n$_import\nexport 'package:hive_flutter/hive_flutter.dart';\nimport 'package:hive/box.dart' as box;", 3, 'three directives, three findings'),

  // Not Hive
  (_app, "// $_import\n/// $_import\n/* $_import */", 0, 'in comments'),
  (_app, "import 'dart:io';\n// $_import\n// $_flutterImport", 0, 'commented-out code beside a real import'),
  (_app, 'const s = "$_import";', 0, 'in a string'),
  (_app, "const s = '''\n$_import\n''';", 0, 'in a multi-line string'),
  (_app, 'const s = r"""$_import""";', 0, 'in a raw string'),
  (_app, "import 'src/stub.dart' if (dart.library.io) 'src/io.dart';", 0, 'a conditional import of nothing from Hive'),
  (_app, "import 'package:archive/archive.dart';", 0, 'a package with hive inside its name'),
  (_app, "import 'package:skystream/core/hive/boxes.dart';", 0, 'a path of the app with hive in it'),
  (_app, "import 'hive/boxes.dart';\nimport '../hive_boxes.dart';", 0, 'relative paths with hive in them'),
  (_app, "import 'package:sky_data/sky_data.dart';", 0, 'sky_data, the replacement'),

  // The importer's folder, and the folders beside it
  (_reader, _import, 0, 'the importer'),
  ('packages/sky_data/lib/src/import/deeper/a.dart', _import, 0, 'a folder below the importer'),
  ('packages/sky_data/lib/src/stores/history_store.dart', _import, 1, 'another folder of sky_data'),
  ('packages/sky_data/lib/sky_data.dart', "export 'package:hive/hive.dart' show Box;", 1, 'the barrel of sky_data'),
  ('packages/sky_data/lib/src/import_old/a.dart', _import, 1, 'a folder whose name only starts like import'),
  ('packages/sky_data/lib/import/a.dart', _import, 1, 'an import folder outside src'),
  ('packages/sky_extensions/lib/src/import/a.dart', _import, 1, 'the import folder of another package'),
  ('packages/nightfall/lib/src/kit/a.dart', _import, 1, 'nightfall'),
  ('packages/sky_player_mpv/lib/src/a.dart', _import, 1, 'an engine'),
  ('packages/device_levels/lib/device_levels.dart', _import, 1, 'a kept package'),
  ('lib/features/home/presentation/a.dart', _flutterImport, 1, 'a feature'),
];

// dart format on

void main() {
  test('only the importer reads Hive', () {
    final offenders = scanShipping(_hive, allow: _allowed);
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('the scan reads the shipping code of the app and the packages', () {
    final scanned = shippingPaths();
    // The packages as they lie on the disk, not as the tool lists them.
    final packages = {
      for (final folder in Directory('packages').listSync())
        if (Directory('${folder.path}/lib').existsSync())
          folder.uri.pathSegments.lastWhere((name) => name.isNotEmpty),
    }..remove('sky_test');
    expect(packages, containsAll([...kPlayerEnginePackages, ...kKeptPackages]));
    for (final folder in [
      'lib/',
      for (final package in packages) 'packages/$package/lib/',
    ]) {
      expect(
        scanned.any((path) => path.startsWith(folder)),
        isTrue,
        reason: 'no file under $folder is scanned',
      );
    }
    // The allowance is for a file the scan really reads.
    expect(scanned, contains(_reader));
    // Only the libraries: no test folder and no sky_test (test support).
    final libraries = RegExp('^(lib|packages/(${packages.join('|')})/lib)/');
    expect(scanned.where((path) => !libraries.hasMatch(path)), isEmpty);
    // The files that the new-code rules skip are read here.
    final legacy = CodeScope(Directory.current).legacyPaths;
    expect(
      scanned,
      containsAll(legacy.where((path) => path.startsWith('lib/'))),
    );
    // What writes and reads boxes the way v2 did is test support.
    for (final skipped in [
      'test/support/v2/v2_storage_service.dart',
      'test/data/v2_fixtures.dart',
      'packages/sky_data/test/support/hive_fixtures.dart',
    ]) {
      expect(scanned.contains(skipped), isFalse, reason: '$skipped is scanned');
    }
  });

  test(
    'without the allowance, the importer reads Hive and nothing else does',
    () {
      final readers = {for (final v in scanShipping(_hive)) v.path};
      expect(readers, contains(_reader));
      expect(readers.where((path) => !path.startsWith(_importer)), isEmpty);
    },
  );

  test('the scanner catches a planted offender', () {
    for (final (path, code) in [
      (_app, _import),
      (_app, _flutterImport),
      (_app, "export 'package:hive/hive.dart';"),
    ]) {
      expect(scanSource(path, code).map((v) => v.rule), [
        'hive-import',
      ], reason: code);
    }
    for (final code in ["// $_import", 'const s = "$_flutterImport";']) {
      expect(scanSource(_app, code), isEmpty, reason: code);
    }
  });

  group('the rule', () {
    for (final (path, code, hits, form) in _cases) {
      test(
        '$hits, $form',
        () => expect(scanSource(path, code), hasLength(hits), reason: path),
      );
    }
  });

  group('a finding', () {
    test('names its rule, file and line, and what to do', () {
      final source = [
        '// header',
        "import 'dart:io';",
        '',
        "import 'package:hive_flutter/hive_flutter.dart' show Box;",
      ].join('\n');
      final found = scanSource(_app, source).single;
      expect(found.rule, 'hive-import');
      expect(found.path, _app);
      expect(found.line, 4);
      expect(
        found.detail,
        allOf(
          contains('imports package:hive_flutter/hive_flutter.dart'),
          contains('package:sky_data'),
          contains(_importer),
        ),
      );
      expect(found.toString(), startsWith('hive-import $_app:4  '));
    });

    test('is on the line of the URI, and says import or export', () {
      final found = scanSource(
        _app,
        "import 'a.dart'\n    if (dart.library.io) 'package:hive/hive.dart';\n"
        "export\n    'package:hive_flutter/hive_flutter.dart';\n",
      );
      expect(
        [for (final v in found) (v.line, v.detail.split(';').first)],
        [
          (2, 'imports package:hive/hive.dart'),
          (4, 'exports package:hive_flutter/hive_flutter.dart'),
        ],
      );
    });
  });
}
