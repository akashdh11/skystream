// Tests find a tooltip with sky_test's `find.byMaterialTooltip`, never with
// flutter_test's `find.byTooltip` (plan 2U, Ruling 2U-10). flutter_test's finder
// reads its message from the SDK's own `Tooltip` of
// package:flutter/material.dart, at 3.50.0 too, and finds package:material_ui's
// `Tooltip` only through the semantics of the `RawTooltip` it builds. A
// Nightfall control keeps its tooltip out of semantics (1C Ruling 64), so
// `find.byTooltip` never finds one: `findsNothing` passes whatever is on screen,
// and a tap finds nothing to tap. `find.byMaterialTooltip` is the same finder on
// material_ui's `Tooltip`.
//
// The rule reads the Dart files of the app's test/, integration_test/ and
// test_driver/, of each workspace member's test/, and of sky_test's lib/, which
// is test support, as `CodeScope.dartFiles()` lists them
// (tool/src/code_scope.dart): never a generated file, nor a file in a folder
// whose name starts with a dot, which the analyzer never reads. The finder's
// own test, which shows the gap, may call `find.byTooltip`. The kept packages
// are not read: they do not depend on sky_test, and challenge_browser's one
// tooltip stays in semantics.
//
// It reads the syntax tree, not the text: a call or a tear-off of `find.byTooltip`,
// `find` imported with a prefix or not, is an offender; a comment or a string
// that names it is not.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../tool/src/code_scope.dart';
import '../../tool/src/workspace.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// The finder's own test, which shows what `find.byTooltip` misses.
const _finderTest = 'packages/sky_test/test/material_ui_finders_test.dart';

/// Collects the offsets of each call or tear-off of `find.byTooltip`.
class _Uses extends RecursiveAstVisitor<void> {
  final offsets = <int>[];

  static bool _isFind(Expression? target) => switch (target) {
    SimpleIdentifier(name: 'find') => true,
    PrefixedIdentifier(identifier: SimpleIdentifier(name: 'find')) => true,
    _ => false,
  };

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'byTooltip' && _isFind(node.target)) {
      offsets.add(node.offset);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.identifier.name == 'byTooltip' && _isFind(node.prefix)) {
      offsets.add(node.offset);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.propertyName.name == 'byTooltip' && _isFind(node.target)) {
      offsets.add(node.offset);
    }
    super.visitPropertyAccess(node);
  }
}

/// The findings of the rule in [file], in source order.
List<Violation> _scan(SourceFile file) {
  final uses = _Uses();
  file.unit.accept(uses);
  return [
    for (final offset in uses.offsets)
      Violation(
        rule: 'by-tooltip',
        path: file.path,
        line: file.lineOf(offset),
        detail:
            "calls find.byTooltip, which never finds a Nightfall control's "
            'tooltip; use find.byMaterialTooltip (sky_test)',
      ),
  ];
}

/// The findings of the rule in the source text [source] of the file at the repo
/// path [path], in source order.
List<Violation> scanSource(String path, String source) =>
    _scan(parseSource(path, source));

/// The folders the rule reads, whether or not each one exists.
List<String> scannedFolders() => [
  'test',
  'integration_test',
  'test_driver',
  for (final member in kWorkspacePackages) 'packages/$member/test',
  'packages/sky_test/lib',
];

/// Every Dart file in [scannedFolders] of the repository at [root], sorted, as
/// a path relative to [root] with `/` separators, as `CodeScope.dartFiles()`
/// lists them, so never a generated file: all but a file in a folder whose
/// name starts with a dot, and the finder's own test.
List<String> scannedPaths(Directory root) {
  final folders = scannedFolders();
  return [
    for (final path in CodeScope(root).dartFiles())
      if (folders.any((folder) => path.startsWith('$folder/')) &&
          !path.split('/').any((part) => part.startsWith('.')) &&
          path != _finderTest)
        path,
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
const _test = 'test/features/x_test.dart';
const _call = "final f = find.byTooltip('Back');";

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the rule: the path of a file, the code in it, how many findings
/// the scan gives, and the form, which names the test.
final _cases = <(String path, String code, int hits, String form)>[
  // flutter_test's finder, in the forms a test writes it
  (_test, _call, 1, 'a call'),
  (_test, 'void t() => expect(find.byTooltip(l10n.options), findsOneWidget);', 1, 'in an expect, with a message from the strings'),
  (_test, "Future<void> t(WidgetTester tester) => tester.tap(find.byTooltip('Volume'));", 1, 'in a tap'),
  (_test, "final f = find.byTooltip('a0').hitTestable();", 1, 'with a finder chained on it'),
  (_test, "final f = find.byTooltip(RegExp('Back'), skipOffstage: false);", 1, 'with a pattern and skipOffstage'),
  (_test, "final f = ft.find.byTooltip('Back');", 1, 'through an import prefix'),
  (_test, 'final f = find.byTooltip;', 1, 'a tear-off'),
  (_test, 'final f = ft.find.byTooltip;', 1, 'a tear-off through an import prefix'),
  (_test, "final f = find\n    .byTooltip(\n      'Back',\n    );", 1, 'broken over lines'),
  (_test, "$_call\nfinal g = find.byTooltip('Close');", 2, 'two calls, two findings'),

  // Not flutter_test's finder
  (_test, "// $_call\n/// [find.byTooltip]", 0, 'in comments'),
  (_test, 'const s = "$_call";', 0, 'in a string'),
  (_test, "final f = find.byMaterialTooltip('Back');", 0, "sky_test's finder"),
  (_test, 'final f = find.byType(Tooltip);', 0, 'another finder of find'),
  (_test, "final f = other.byTooltip('Back');", 0, 'a method of the same name on something else'),
  (_test, 'Future<void> t(WidgetTester tester) => tester.pageBack();', 0, "flutter_test's own pageBack"),

  // Every kind of folder the rule reads
  ('integration_test/player/x_test.dart', _call, 1, 'an integration test'),
  ('test_driver/x.dart', _call, 1, 'a driver'),
  ('packages/nightfall/test/x_test.dart', _call, 1, "a member's test"),
  ('packages/sky_test/lib/src/x.dart', _call, 1, "sky_test's lib"),
];

// dart format on

void main() {
  test('no test calls find.byTooltip', () {
    final offenders = findingsIn(Directory.current);
    expect(
      offenders,
      isEmpty,
      reason: '${offenders.length} calls:\n${offenders.join('\n')}',
    );
  });

  test("the scan reads the app's tests, every member's and sky_test's lib/, "
      "and not the finder's own test", () {
    final folders = scannedFolders();
    final scanned = scannedPaths(Directory.current);
    for (final folder in [
      'test',
      'integration_test',
      'test_driver',
      for (final member in kWorkspacePackages) 'packages/$member/test',
      'packages/sky_test/lib',
    ]) {
      expect(
        scanned.any((path) => path.startsWith('$folder/')),
        isTrue,
        reason: 'no file under $folder/ is scanned',
      );
    }
    expect(kWorkspacePackages, contains('nightfall'));
    expect(File(_finderTest).existsSync(), isTrue);
    expect(scanned, isNot(contains(_finderTest)));
    expect(
      scanned.where(
        (path) => !folders.any((folder) => path.startsWith('$folder/')),
      ),
      isEmpty,
    );
    // The kept packages are not read.
    expect(
      scanned.where((path) => path.startsWith('packages/challenge_browser/')),
      isEmpty,
    );
  });

  test('a folder whose name starts with a dot is not read, as the analyzer '
      'reads none, and the same call under a plain folder is flagged', () {
    final root = Directory.systemTemp.createTempSync('by_tooltip_dots');
    addTearDown(() => root.deleteSync(recursive: true));
    for (final folder in [
      '.worktrees/wt/test',
      'test/.hidden',
      'test/plain',
      'packages/nightfall/test/.cache',
      'packages/nightfall/test/src',
    ]) {
      File(p.join(root.path, folder, 'x_test.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(_call);
    }
    expect(
      [for (final v in findingsIn(root)) v.path],
      ['packages/nightfall/test/src/x_test.dart', 'test/plain/x_test.dart'],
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
      _test,
      "import 'x.dart';\n\nvoid t() {\n  find.byTooltip('Back');\n}",
    ).single;
    expect(found.rule, 'by-tooltip');
    expect(found.path, _test);
    expect(found.line, 4);
    expect(found.detail, contains('find.byMaterialTooltip'));
    expect(found.toString(), startsWith('by-tooltip $_test:4  '));
  });
}
