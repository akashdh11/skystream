// Shipping code names no language but English. gen-l10n makes a class for each language, and a program that names
// them all holds every text of all of them in memory, which on a TV was a tenth
// of what the app needed at rest. Two members of the generated library lead to
// them all: `AppLocalizations.delegate`, which `localizationsDelegates` holds, and
// `lookupAppLocalizations`. One use in lib/ brings them all back, so there is
// none: the app reads the texts of its language from a file
// (lib/common/l10n/app_texts.dart), and only English's class is in the program.
// Nor does anything import the file of another language.
//
// `localizationsDelegates` was banned before for another reason (plan 2U,
// Rulings 2U-3 and 2U-9): until Flutter 3.50.3 it named the SDK's Material and
// Cupertino delegates, which package:material_ui's widgets never read.
//
// The rule reads every Dart file under the app's lib/ and each package's lib/,
// the player and the kept packages included, as the import guard's walk of the
// repository gives them (`dartFilesUnder`, support/dart_sources.dart): never
// what gen-l10n writes (lib/l10n/generated/), where they are declared, nor a
// file in a folder whose name starts with a dot, which the analyzer never reads.
// The kept packages are outside `CodeScope`, so the rule does not use it. Tests
// may use all of it: gen-l10n's classes are what the app's texts are checked
// against.
//
// It reads the syntax tree, not the text: a member of `AppLocalizations`, with or
// without an import prefix, the lookup by its name, and an import or an export
// are offenders wherever they stand; a comment or a string is not.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// What gen-l10n writes, where the constant is declared.
const _generated = 'lib/l10n/generated/';

/// What leads to every language, and what the app has in its place.
const _members = {
  'localizationsDelegates': 'appLocalizationsDelegates (lib/common/l10n/app_localizations_delegates.dart)',
  'delegate': 'appLocalizationsDelegates (lib/common/l10n/app_localizations_delegates.dart)',
};
const _lookup = 'lookupAppLocalizations';
const _lookupInstead = 'textsIn (lib/common/l10n/app_texts.dart)';

/// The file of a language that is not English.
final _otherLanguage = RegExp(
  r'l10n/generated/app_localizations_(?!en\.dart$)\w+\.dart$',
);

/// Collects what each use names, by its offset.
class _Uses extends RecursiveAstVisitor<void> {
  final found = <int, (String name, String instead)>{};

  static bool _isClass(Expression? target) => switch (target) {
    SimpleIdentifier(name: 'AppLocalizations') => true,
    PrefixedIdentifier(
      identifier: SimpleIdentifier(name: 'AppLocalizations'),
    ) =>
      true,
    _ => false,
  };

  void _member(Expression? target, String name, int offset) {
    if (_members[name] case final instead? when _isClass(target)) {
      found[offset] = ('AppLocalizations.$name', instead);
    }
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _member(node.prefix, node.identifier.name, node.offset);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _member(node.target, node.propertyName.name, node.offset);
    super.visitPropertyAccess(node);
  }

  /// A call, a tear-off, or a name that an import shows.
  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == _lookup) found[node.offset] = (_lookup, _lookupInstead);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitImportDirective(ImportDirective node) {
    _file(node);
    super.visitImportDirective(node);
  }

  @override
  void visitExportDirective(ExportDirective node) {
    _file(node);
    super.visitExportDirective(node);
  }

  void _file(NamespaceDirective node) {
    final uri = node.uri.stringValue ?? '';
    if (_otherLanguage.hasMatch(uri)) {
      found[node.offset] = (uri.split('/').last, _lookupInstead);
    }
  }
}

/// The findings of the rule in [file], in source order.
List<Violation> _scan(SourceFile file) {
  final uses = _Uses();
  file.unit.accept(uses);
  return [
    for (final MapEntry(key: offset, value: (name, instead))
        in uses.found.entries.toList()..sort((a, b) => a.key - b.key))
      Violation(
        rule: 'every-language',
        path: file.path,
        line: file.lineOf(offset),
        detail:
            'names $name, which brings the texts of every language into the '
            'program; use $instead',
      ),
  ];
}

/// The findings of the rule in the source text [source] of the file at the repo
/// path [path], in source order.
List<Violation> scanSource(String path, String source) =>
    _scan(parseSource(path, source));

/// The `lib/` folders the rule reads, relative to the repository at [root]:
/// the app's, then each package's under `packages/` (a folder that holds a
/// `pubspec.yaml`), sorted.
List<String> scannedFolders(Directory root) {
  final packages = Directory(p.join(root.path, 'packages'));
  return [
    'lib',
    if (packages.existsSync())
      for (final entity
          in packages.listSync()..sort((a, b) => a.path.compareTo(b.path)))
        if (entity is Directory &&
            File(p.join(entity.path, 'pubspec.yaml')).existsSync())
          'packages/${p.basename(entity.path)}/lib',
  ];
}

/// Every Dart file under [scannedFolders] of the repository at [root], sorted,
/// as a path relative to [root] with `/` separators, as [dartFilesUnder] walks
/// the repository: never what gen-l10n writes, nor a file in a folder whose
/// name starts with a dot.
List<String> scannedPaths(Directory root) {
  final folders = scannedFolders(root);
  return [
    for (final path in dartFilesUnder(root))
      if (folders.any((folder) => path.startsWith('$folder/'))) path,
  ];
}

/// The findings of the rule in the repository at [root], in path order.
List<Violation> findingsIn(Directory root) => [
  for (final path in scannedPaths(root))
    ..._scan(
      parseSource(path, File(p.join(root.path, path)).readAsStringSync()),
    ),
];

// Paths and code for the cases below.
const _app = 'lib/app/x.dart';
const _use = 'final d = AppLocalizations.localizationsDelegates;';

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the rule: the path of a file, the code in it, how many findings
/// the scan gives, and the form, which names the test.
final _cases = <(String path, String code, int hits, String form)>[
  // The constant, in the forms an expression takes
  (_app, _use, 1, 'read into a variable'),
  (_app, 'final a = MaterialApp(localizationsDelegates: AppLocalizations.localizationsDelegates);', 1, 'as an argument'),
  (_app, 'final d = [...AppLocalizations.localizationsDelegates, other];', 1, 'spread into a list'),
  (_app, 'const d = AppLocalizations.localizationsDelegates;', 1, 'in a constant'),
  (_app, 'final d = l10n.AppLocalizations.localizationsDelegates;', 1, 'through an import prefix'),
  (_app, 'final n = AppLocalizations.localizationsDelegates.length;', 1, 'with a member read on it'),
  (_app, 'final d = AppLocalizations\n    .localizationsDelegates;', 1, 'broken over lines'),
  (_app, '$_use\nfinal e = AppLocalizations.localizationsDelegates;', 2, 'two uses, two findings'),

  // The other ways to every language
  (_app, 'final d = AppLocalizations.delegate;', 1, "gen-l10n's delegate"),
  (_app, 'final t = lookupAppLocalizations(locale);', 1, 'the lookup, called'),
  (_app, 'final t = l10n.lookupAppLocalizations(locale);', 1, 'the lookup, through an import prefix'),
  (_app, 'final f = lookupAppLocalizations;', 1, 'the lookup, torn off'),
  (_app, "import 'package:skystream/l10n/generated/app_localizations_hi.dart';", 1, 'the import of a language'),
  (_app, "export '../l10n/generated/app_localizations_zh.dart';", 1, 'the export of a language'),
  (_app, "import 'package:skystream/l10n/generated/app_localizations_en.dart';", 0, "English's"),
  (_app, "import 'package:skystream/l10n/generated/app_localizations.dart';", 0, 'the class they all are'),
  (_app, 'final l = AppLocalizations.supportedLocales;', 0, 'the list of the languages'),
  (_app, 'final t = AppLocalizations.of(context);', 0, 'the texts of a page'),
  (_app, 'final d = MyLocalizations.delegate;', 0, "another class's delegate"),
  (_app, 'final t = textsIn(locale);', 0, 'the lookup of the app'),

  // Not the constant
  (_app, '// $_use\n/// [AppLocalizations.localizationsDelegates]', 0, 'in comments'),
  (_app, "const s = 'AppLocalizations.localizationsDelegates';", 0, 'in a string'),
  (_app, 'final d = appLocalizationsDelegates;', 0, 'the list that replaces it'),
  (_app, 'final d = GlobalMaterialLocalizations.delegates;', 0, "material_ui's delegates"),
  (_app, 'final d = MyLocalizations.localizationsDelegates;', 0, 'another class of the same member'),
  (_app, 'final d = localizationsDelegates;', 0, 'a bare name of the same spelling'),

  // Every kind of folder the rule reads
  ('lib/features/player/presentation/x.dart', _use, 1, 'the player'),
  ('packages/nightfall/lib/src/x.dart', _use, 1, 'a workspace package'),
  ('packages/challenge_browser/lib/src/x.dart', _use, 1, 'a kept package'),
];

// dart format on

void main() {
  test('no shipping code names what leads to every language', () {
    final offenders = findingsIn(Directory.current);
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test("the scan reads the app's lib/ and every package's, and not what "
      'gen-l10n writes', () {
    final folders = scannedFolders(Directory.current);
    final scanned = scannedPaths(Directory.current);
    for (final folder in [
      'lib',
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
    ]) {
      expect(folders, contains(folder));
      expect(
        scanned.any((path) => path.startsWith('$folder/')),
        isTrue,
        reason: 'no file under $folder/ is scanned',
      );
    }
    // The two apps, which list the replacement, are read.
    expect(scanned, contains('lib/app/app.dart'));
    expect(scanned, contains('lib/app/bootstrap/startup_failure_app.dart'));
    // The generated file, which declares the constant, is not.
    expect(scanned.where((path) => path.startsWith(_generated)), isEmpty);
    expect(File('${_generated}app_localizations.dart').existsSync(), isTrue);
    expect(scanned.where((path) => !path.endsWith('.dart')), isEmpty);
  });

  test('a folder whose name starts with a dot is not read, as the analyzer '
      'reads none, and the same use under a plain folder is flagged', () {
    final root = Directory.systemTemp.createTempSync(
      'generated_delegates_dots',
    );
    addTearDown(() => root.deleteSync(recursive: true));
    File(p.join(root.path, 'packages/x/pubspec.yaml'))
        .createSync(recursive: true);
    for (final folder in [
      '.worktrees/wt/lib',
      'lib/.hidden',
      'lib/plain',
      'packages/x/lib/.cache',
      'packages/x/lib/src',
    ]) {
      File(p.join(root.path, folder, 'x.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(_use);
    }
    expect(
      [for (final v in findingsIn(root)) v.path],
      ['lib/plain/x.dart', 'packages/x/lib/src/x.dart'],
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

  test('a finding names its rule, file and line, and the replacement', () {
    final found = scanSource(
      _app,
      "import 'x.dart';\n\nfinal d = [\n  ...AppLocalizations.localizationsDelegates,\n];",
    ).single;
    expect(found.rule, 'every-language');
    expect(found.path, _app);
    expect(found.line, 4);
    expect(
      found.detail,
      allOf(
        contains('AppLocalizations.localizationsDelegates'),
        contains('appLocalizationsDelegates'),
        contains('lib/common/l10n/app_localizations_delegates.dart'),
      ),
    );
    expect(found.toString(), startsWith('every-language $_app:4  '));
  });
}
