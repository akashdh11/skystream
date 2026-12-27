// Material and Cupertino come from package:material_ui and package:cupertino_ui
// (plan 2U, Task 2U-1). Flutter 3.50 deprecates the SDK's
// package:flutter/material.dart and package:flutter/cupertino.dart, and
// `flutter analyze` fails on every import of them. The packages' types are not
// the SDK's: a ThemeData, a ThemeExtension, a MaterialLocalizations or a
// MaterialPage from one is not the other's, so no value crosses between them
// (assessment §3). The whole tree moved at once, and no file goes back.
//
// The rule reads every Dart file in the repository, from its root (Ruling
// 2U-11), except (`dartFilesUnder`, support/dart_sources.dart):
// - in any folder whose name starts with a dot, which the analyzer never reads
//   either: .dart_tool/, .git/, a worktree under .claude/worktrees/ or
//   .worktrees/;
// - in any ephemeral/ folder;
// - in build output: a folder named build beside a pubspec.yaml (Flutter's) or
//   beside a Gradle script, build.gradle[.kts] or settings.gradle[.kts]
//   (Gradle's). A source folder that is only named build, such as a lib/build/,
//   is read;
// - in lib/l10n/generated/, which gen-l10n writes.
// It does not follow symbolic links, so the plugin links under ios/.symlinks/
// and ephemeral/.plugin_symlinks/, which point into the pub cache, are never
// read. That covers every package and example (Ruling 2U-6) and every folder
// their own analysis covers.
//
// It reads the import and export directives of a file, the choices of a
// conditional import included, and not its text. A comment or a string that
// says `import 'package:flutter/material.dart'` is no offender, and a line
// break, a prefix or a show list hides nothing.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// The SDK's two design libraries, and what replaces each.
const _replacements = {
  'package:flutter/material.dart': 'package:material_ui/material_ui.dart',
  'package:flutter/cupertino.dart': 'package:cupertino_ui/cupertino_ui.dart',
};

/// What gen-l10n writes. It is not ours to edit.
const _generated = 'lib/l10n/generated';

/// The findings of the rule in [file], in source order: one for each URI of a
/// directive that names one of the SDK's design libraries.
List<Violation> _scan(SourceFile file) => [
  for (final directive in directivesOf(file))
    if (_replacements[directive.uri] case final replacement?)
      Violation(
        rule: 'design-library-import',
        path: file.path,
        line: directive.line,
        detail:
            '${directive.isExport ? 'exports' : 'imports'} ${directive.uri}; '
            'use $replacement',
      ),
];

/// The findings of the rule in the source text [source] of the file at the repo
/// path [path], in source order.
List<Violation> scanSource(String path, String source) =>
    _scan(parseSource(path, source));

/// Every Dart file of the repository that the rule reads. Run this from the
/// repository root, as `flutter test` does.
List<String> scannedPaths() => dartFilesUnder(Directory.current);

/// The findings of the rule in the repository at [root], in path order.
List<Violation> findingsIn(Directory root) => [
  for (final path in dartFilesUnder(root))
    ..._scan(
      parseSource(path, File(p.join(root.path, path)).readAsStringSync()),
    ),
];

// Paths and code for the cases below.
const _app = 'lib/app/x.dart';
const _material = "import 'package:flutter/material.dart';";
const _cupertino = "import 'package:flutter/cupertino.dart';";

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the rule: the path of a file, the code in it, how many findings
/// the scan gives, and the form, which names the test.
final _cases = <(String path, String code, int hits, String form)>[
  // The SDK's two libraries, in the forms a directive takes
  (_app, _material, 1, 'an import of material.dart'),
  (_app, _cupertino, 1, 'an import of cupertino.dart'),
  (_app, "export 'package:flutter/material.dart';", 1, 'an export of material.dart'),
  (_app, "export 'package:flutter/cupertino.dart' show CupertinoIcons;", 1, 'an export of cupertino.dart'),
  (_app, 'import "package:flutter/material.dart" as m;', 1, 'double quotes and a prefix'),
  (_app, "import 'package:flutter/material.dart' show MaterialApp, Theme;", 1, 'a show list'),
  (_app, "import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;", 1, 'a show list from cupertino.dart'),
  (_app, "import 'package:flutter/material.dart' hide Icons;", 1, 'a hide list'),
  (_app, "import\n    'package:flutter/material.dart'\n    show MaterialPage;", 1, 'broken over lines'),
  (_app, "import /* the kit */ 'package:flutter/material.dart';", 1, 'a comment inside the directive'),
  (_app, "import 'src/stub.dart' if (dart.library.ui) 'package:flutter/material.dart';", 1, 'a conditional import, material.dart in the if'),
  (_app, "import 'package:flutter/cupertino.dart' if (dart.library.js_interop) 'src/web.dart';", 1, 'a conditional import, cupertino.dart as the default'),
  (_app, "import 'dart:io';\n$_material\n$_cupertino\nexport 'package:flutter/material.dart' show Colors;", 3, 'three directives, three findings'),

  // Not the SDK's design libraries
  (_app, "// $_material\n/// $_cupertino\n/* $_material */", 0, 'in comments'),
  (_app, "import 'package:flutter/widgets.dart';\n// $_material", 0, 'commented-out code beside a real import'),
  (_app, 'const s = "$_material";', 0, 'in a string'),
  (_app, "const s = '''\n$_cupertino\n''';", 0, 'in a multi-line string'),
  (_app, "import 'package:material_ui/material_ui.dart';", 0, 'material_ui, the replacement'),
  (_app, "import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;", 0, 'cupertino_ui, the replacement'),
  (_app, "import 'package:flutter/widgets.dart';\nimport 'package:flutter/services.dart';", 0, "the SDK's other libraries"),
  (_app, "import 'package:flutter_localizations/flutter_localizations.dart';", 0, 'flutter_localizations'),
  (_app, "import 'material.dart';\nimport '../cupertino.dart';", 0, 'files of our own with the same names'),
  (_app, "import 'package:skystream/flutter/material.dart';", 0, 'a path of the app that ends the same'),
  (_app, "import 'src/stub.dart' if (dart.library.ui) 'src/ui.dart';", 0, 'a conditional import of neither'),

  // Every kind of folder the rule reads
  ('test/app/x_test.dart', _material, 1, "the app's tests"),
  ('integration_test/x_test.dart', _material, 1, "the app's integration tests"),
  ('test_driver/x.dart', _material, 1, "the app's drivers"),
  ('packages/nightfall/lib/src/x.dart', _cupertino, 1, 'a workspace package'),
  ('packages/device_levels/test/x_test.dart', _material, 1, 'a kept package'),
  ('packages/challenge_browser/example/integration_test/x_test.dart', _material, 1, "a package's example"),
];

// dart format on

void main() {
  test("no Dart file imports the SDK's Material or Cupertino", () {
    final offenders = findingsIn(Directory.current);
    expect(
      offenders,
      isEmpty,
      reason:
          '${{for (final v in offenders) v.path}.length} files:\n'
          '${offenders.join('\n')}',
    );
  });

  test('the scan reads every Dart file of the repository but build output, '
      "the tools' caches, ephemeral folders and what gen-l10n writes", () {
    final scanned = scannedPaths();
    // Each of these folders holds Dart files today, and every one is read: the
    // app's and every package's, the examples', and the four that a list of
    // folders once left out (tool/, a driver, pigeons/, cs3_engine's tool/).
    for (final folder in [
      'lib',
      'test',
      'integration_test',
      'test_driver',
      'tool',
      for (final package in [
        'nightfall',
        'sky_core',
        'sky_net',
        'sky_data',
        'sky_extensions',
        'sky_downloads',
        'sky_player_platform_interface',
        'sky_test',
        'flutter_torrent_server',
        'cs3_engine',
        'flutter_js_ng',
        'challenge_browser',
        'device_levels',
      ])
        'packages/$package/lib',
      'packages/nightfall/test',
      'packages/sky_test/test',
      'packages/challenge_browser/test',
      'packages/device_levels/test',
      'packages/flutter_torrent_server/test',
      'packages/challenge_browser/example/lib',
      'packages/challenge_browser/example/integration_test',
      'packages/challenge_browser/pigeons',
      'packages/cs3_engine/tool',
      'packages/flutter_torrent_server/example/lib',
      'packages/flutter_torrent_server/example/test',
      'packages/flutter_torrent_server/example/integration_test',
    ]) {
      expect(
        scanned.any((path) => path.startsWith('$folder/')),
        isTrue,
        reason: 'no file under $folder/ is scanned',
      );
    }
    // What gen-l10n writes is on disk, and not read.
    expect(Directory(_generated).existsSync(), isTrue);
    expect(scanned.where((path) => path.startsWith('$_generated/')), isEmpty);
    // Nothing under a .dart_tool/, an ephemeral/ or a build/ folder, nor
    // behind a link: no source folder of the repository has those names.
    expect(
      scanned.where(
        (path) => path
            .split('/')
            .any(
              (part) =>
                  const {'.dart_tool', 'ephemeral', 'build'}.contains(part) ||
                  part == '.symlinks' ||
                  part == '.plugin_symlinks',
            ),
      ),
      isEmpty,
    );
    expect(scanned.where((path) => !path.endsWith('.dart')), isEmpty);
  });

  test('on a planted tree, the walk leaves out build output, the caches, '
      'ephemeral folders, the generated localizations and links', () {
    final root = Directory.systemTemp.createTempSync('design_library_tree');
    final outside = Directory.systemTemp.createTempSync('design_library_link');
    addTearDown(() {
      root.deleteSync(recursive: true);
      outside.deleteSync(recursive: true);
    });
    void plant(String path) =>
        File(p.join(root.path, path)).createSync(recursive: true);
    for (final path in [
      'pubspec.yaml',
      'lib/a.dart',
      'lib/build/b.dart', // a source folder that is only named build
      'lib/l10n/c.dart',
      'lib/l10n/generated/d.dart', // gen-l10n's
      'build/e.dart', // Flutter's, beside the pubspec
      '.dart_tool/f.dart',
      'linux/flutter/ephemeral/g.dart',
      'android/build.gradle.kts',
      'android/build/h.dart', // Gradle's, beside its script
      'engine/settings.gradle',
      'engine/build/i.dart',
      'tool/build/j.dart', // nothing marks it as output
      'packages/x/pubspec.yaml',
      'packages/x/build/k.dart',
      'packages/x/example/pubspec.yaml',
      'packages/x/example/build/l.dart',
      'packages/x/lib/l10n/generated/m.dart', // only the app's is gen-l10n's
      'packages/x/test/n.txt',
    ]) {
      plant(path);
    }
    // A link into the pub cache, as ios/.symlinks/ and .plugin_symlinks/ hold,
    // and a link to a Dart file: neither is followed. Windows makes a link only
    // with a privilege, so there the links are not planted.
    File(p.join(outside.path, 'o.dart')).createSync();
    if (!Platform.isWindows) {
      Link(p.join(root.path, 'ios/.symlinks/plugins/x'))
          .createSync(outside.path, recursive: true);
      Link(p.join(root.path, 'lib/p.dart'))
          .createSync(p.join(outside.path, 'o.dart'));
    }
    expect(dartFilesUnder(root), [
      'lib/a.dart',
      'lib/build/b.dart',
      'lib/l10n/c.dart',
      'packages/x/lib/l10n/generated/m.dart',
      'tool/build/j.dart',
    ]);
  });

  test('a folder whose name starts with a dot is not read, as the analyzer '
      'reads none, and the same file under a plain folder is flagged', () {
    final root = Directory.systemTemp.createTempSync('design_library_dots');
    addTearDown(() => root.deleteSync(recursive: true));
    for (final folder in [
      '.worktrees/wt',
      '.claude/worktrees/wt',
      'lib/.hidden',
      'worktrees/wt',
    ]) {
      File(p.join(root.path, folder, 'lib/a.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(_material);
    }
    expect(
      [for (final v in findingsIn(root)) v.path],
      ['worktrees/wt/lib/a.dart'],
    );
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
    test('names its rule, file and line, and the replacement', () {
      final source = [
        '// header',
        "import 'dart:io';",
        '',
        "import 'package:flutter/material.dart' show Theme;",
      ].join('\n');
      final found = scanSource(_app, source).single;
      expect(found.rule, 'design-library-import');
      expect(found.path, _app);
      expect(found.line, 4);
      expect(
        found.detail,
        'imports package:flutter/material.dart; '
        'use package:material_ui/material_ui.dart',
      );
      expect(found.toString(), startsWith('design-library-import $_app:4  '));
    });

    test('is on the line of the URI, says import or export, and names '
        "cupertino_ui for Cupertino", () {
      final found = scanSource(
        _app,
        "import 'a.dart'\n    if (dart.library.ui) 'package:flutter/material.dart';\n"
        "export\n    'package:flutter/cupertino.dart';\n",
      );
      expect(
        [for (final v in found) (v.line, v.detail)],
        [
          (
            2,
            'imports package:flutter/material.dart; '
                'use package:material_ui/material_ui.dart',
          ),
          (
            4,
            'exports package:flutter/cupertino.dart; '
                'use package:cupertino_ui/cupertino_ui.dart',
          ),
        ],
      );
    });
  });
}
