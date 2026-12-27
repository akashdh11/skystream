// A heading says its level: `Semantics(header: true)` has a `headingLevel`. And
// it is a node of its own: it has `container: true`.
//
// Android and iOS read a node as a heading by its level alone. In Flutter
// 3.50.3 Android's bridge calls `setHeading(node.headingLevel > 0)` and iOS
// sets the header trait by the level; both leave `header: true` without a level
// unsaid, so a person can't go from heading to heading there. Linux reads the
// flag. So a heading has both: level 1 for the title of a page or of an
// overlay, level 2 for a section in it.
//
// Without a node of its own a heading melts into the one round it, and then its
// box is that one's: a whole row of posters, say. TalkBack on a TV goes by the
// boxes, and from such a heading no arrow led anywhere (plan 7C, the walk on the
// TV). Bare `SemanticsProperties` have no such argument and are asked for the
// level only.
//
// The rule reads the Dart files of the app's lib/ and of each workspace
// member's lib/, as `CodeScope.dartFiles()` lists them
// (tool/src/code_scope.dart). It reads the syntax tree, not the text, and asks
// only for the two arguments' presence: `header: false`, a value that isn't known
// here and a comment are no offenders.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import '../../tool/src/workspace.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// Collects each argument list with `header: true` that lacks a `headingLevel` or,
/// if the heading is a `Semantics`, `container: true`.
class _Headings extends RecursiveAstVisitor<void> {
  final found = <({int offset, bool levelled, bool boxed})>[];

  static bool _isSemantics(AstNode? call) => switch (call) {
    MethodInvocation(target: null, :final methodName) =>
      methodName.name == 'Semantics',
    InstanceCreationExpression(
      constructorName: ConstructorName(name: null, :final type),
    ) =>
      type.name.lexeme == 'Semantics',
    _ => false,
  };

  @override
  void visitArgumentList(ArgumentList node) {
    NamedArgument? header;
    var levelled = false;
    var boxed = !_isSemantics(node.parent);
    for (final argument in node.arguments.whereType<NamedArgument>()) {
      switch (argument.name.lexeme) {
        case 'header':
          header = argument;
        case 'headingLevel':
          levelled = true;
        case 'container':
          if (argument.argumentExpression case BooleanLiteral(value: true)) {
            boxed = true;
          }
      }
    }
    if (header?.argumentExpression case BooleanLiteral(value: true)
        when !levelled || !boxed) {
      found.add((offset: header!.offset, levelled: levelled, boxed: boxed));
    }
    super.visitArgumentList(node);
  }
}

/// The findings of the rule in the source text [source] of the file at the repo
/// path [path], in source order.
List<Violation> scanSource(String path, String source) {
  final file = parseSource(path, source);
  final headings = _Headings();
  file.unit.accept(headings);
  return [
    for (final (:offset, :levelled, :boxed) in headings.found)
      Violation(
        rule: 'heading-level',
        path: file.path,
        line: file.lineOf(offset),
        detail: [
          if (!levelled)
            'is no heading on Android and iOS: add a headingLevel, 1 for the '
                "title of a page or an overlay, 2 for a section's",
          if (!boxed)
            'takes the box of what stands round it, where TalkBack on a TV is '
                'caught: add container: true',
        ].join('; '),
      ),
  ];
}

/// Every Dart file the rule reads in the repository at [root], sorted, as a
/// path relative to [root] with `/` separators.
List<String> scannedPaths(Directory root) {
  final folders = [
    'lib/',
    for (final member in kWorkspacePackages) 'packages/$member/lib/',
  ];
  return [
    for (final path in CodeScope(root).dartFiles())
      if (folders.any(path.startsWith)) path,
  ];
}

const _file = 'lib/features/x.dart';

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the rule: the code of a file, how many findings the scan gives,
/// and the form, which names the test.
final _cases = <(String code, int hits, String form)>[
  ('final w = Semantics(header: true, child: x);', 1, 'a heading without a level'),
  ('final w = Semantics(\n  container: true,\n  header: true,\n  child: x,\n);', 1, 'broken over lines'),
  ('final w = const Semantics(header: true);', 1, 'a constant one'),
  ('final w = a ? Semantics(header: true, child: x) : Semantics(header: true, child: y);', 2, 'two of them, two findings'),
  ('final w = Semantics(header: true, child: Semantics(headingLevel: 2, child: x));', 1, 'the level of another node'),
  ('final p = SemanticsProperties(header: true);', 1, 'as properties'),

  ('final w = Semantics(header: true, headingLevel: 1, child: x);', 1, 'one that is no node of its own'),
  ('final w = const Semantics(header: true, headingLevel: 1);', 1, 'a constant one that is none'),
  ('final w = Semantics(container: false, header: true, headingLevel: 1, child: x);', 1, 'one that is said to be none'),
  ('final w = Semantics(container: true, child: Semantics(header: true, headingLevel: 1, child: x));', 1, 'the node of another'),

  ('final w = Semantics(container: true, header: true, headingLevel: 1, child: x);', 0, 'with both'),
  ('final w = Semantics(headingLevel: 2, header: true, container: true, child: x);', 0, 'in another order'),
  ('final p = SemanticsProperties(header: true, headingLevel: 1);', 0, 'properties, which make no node'),
  ('final w = Semantics(header: false, child: x);', 0, 'said to be none'),
  ('final w = Semantics(button: true, child: x);', 0, 'a node that is no heading'),
  ("// Semantics(header: true)\nconst s = 'Semantics(header: true)';", 0, 'in a comment and in a string'),
];

// dart format on

void main() {
  test('every heading says its level and is a node of its own', () {
    final offenders = [
      for (final path in scannedPaths(Directory.current))
        ...scanSource(path, File(path).readAsStringSync()),
    ];
    expect(
      offenders,
      isEmpty,
      reason: '${offenders.length} headings:\n${offenders.join('\n')}',
    );
  });

  test("the rule reads the app's lib/ and every member's", () {
    final scanned = scannedPaths(Directory.current);
    for (final folder in [
      'lib/features/',
      'lib/features/player/',
      'lib/common/',
      'lib/app/',
      'packages/nightfall/lib/',
      'packages/sky_core/lib/',
    ]) {
      expect(
        scanned.any((path) => path.startsWith(folder)),
        isTrue,
        reason: 'no file under $folder is read',
      );
    }
    expect(scanned.where((path) => path.contains('/test/')), isEmpty);
  });

  group('the rule finds', () {
    for (final (code, hits, form) in _cases) {
      test('$hits: $form', () {
        expect(scanSource(_file, code), hasLength(hits));
      });
    }
  });
}
