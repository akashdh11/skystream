// A list that is built as it scrolls says no place in it: it has
// `semanticChildCount: kNoListCount`.
//
// Android's bridge of Flutter counts a child's place among the children that
// are built just now, so TalkBack said "3 of 20" of the eighth film (plan 7C,
// T2). A list that is always built whole may give its own count: anything
// said on purpose passes. `ListView.separated` can't say it and gives its item
// count by itself, so it is only for what no reader hears, under an
// `ExcludeSemantics`; `ListView.builder` with a padding does the same.
//
// The rule reads the Dart files of the app's lib/ and of each workspace
// member's lib/, but not the player's, whose lists the player lanes keep.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import '../../tool/src/workspace.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

const _lists = {'ListView', 'GridView', 'ReorderableListView'};

/// Collects the offset of each list that says nothing of a count.
class _Lists extends RecursiveAstVisitor<void> {
  final offsets = <int>[];

  void _look(String type, ArgumentList arguments, AstNode node) {
    if (!_lists.contains(type)) return;
    final says = arguments.arguments.whereType<NamedArgument>().any(
      (argument) => argument.name.lexeme == 'semanticChildCount',
    );
    if (!says && !_isUnheard(node)) offsets.add(node.offset);
  }

  /// Whether a widget above [node], in the same code, keeps it from readers.
  static bool _isUnheard(AstNode node) =>
      node.thisOrAncestorMatching(
        (above) => switch (above) {
          MethodInvocation(:final methodName) =>
            methodName.name == 'ExcludeSemantics',
          InstanceCreationExpression(:final constructorName) =>
            constructorName.type.name.lexeme == 'ExcludeSemantics',
          _ => false,
        },
      ) !=
      null;

  // Without types a call of a constructor is parsed as a method's.
  @override
  void visitMethodInvocation(MethodInvocation node) {
    final type = switch (node.target) {
      null => node.methodName.name,
      final SimpleIdentifier target => target.name,
      _ => '',
    };
    _look(type, node.argumentList, node);
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final NamedType(:name, :importPrefix) = node.constructorName.type;
    _look(importPrefix?.name.lexeme ?? name.lexeme, node.argumentList, node);
    super.visitInstanceCreationExpression(node);
  }
}

/// The findings of the rule in the source text [source] of the file at the repo
/// path [path], in source order.
List<Violation> scanSource(String path, String source) {
  final file = parseSource(path, source);
  final lists = _Lists();
  file.unit.accept(lists);
  return [
    for (final offset in lists.offsets)
      Violation(
        rule: 'list-places',
        path: file.path,
        line: file.lineOf(offset),
        detail:
            'gives a screen reader wrong places on Android: add '
            'semanticChildCount: kNoListCount',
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
      if (folders.any(path.startsWith) &&
          !path.startsWith('lib/features/player/') &&
          !path.startsWith('packages/sky_player_'))
        path,
  ];
}

const _file = 'lib/features/x.dart';

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the rule: the code of a file, how many findings the scan gives,
/// and the form, which names the test.
final _cases = <(String code, int hits, String form)>[
  ('final w = ListView(children: x);', 1, 'a list'),
  ('final w = ListView.builder(itemBuilder: x);', 1, 'one with a builder'),
  ('final w = const ListView();', 1, 'a constant one'),
  ('final w = GridView.count(crossAxisCount: 2);', 1, 'a grid'),
  ('final w = ListView.separated(itemBuilder: x, separatorBuilder: y);', 1, 'one that can not say it'),
  ('final w = ListView(children: [CustomScrollView(semanticChildCount: 0)]);', 1, 'the count of another view'),

  ('final w = ListView(semanticChildCount: kNoListCount, children: x);', 0, 'with none'),
  ('final w = ListView.builder(semanticChildCount: 3, itemBuilder: x);', 0, 'with its own'),
  ('final w = ExcludeSemantics(child: ListView.separated(itemBuilder: x));', 0, 'one no reader hears'),
  ('final w = const ExcludeSemantics(child: ListView());', 0, 'a constant one no reader hears'),
  ('final w = CustomScrollView(slivers: x);', 0, 'slivers, which give none'),
  ("// ListView()\nconst s = 'ListView()';", 0, 'in a comment and in a string'),
];

// dart format on

void main() {
  test('no list gives places by itself', () {
    final offenders = [
      for (final path in scannedPaths(Directory.current))
        ...scanSource(path, File(path).readAsStringSync()),
    ];
    expect(
      offenders,
      isEmpty,
      reason: '${offenders.length} lists:\n${offenders.join('\n')}',
    );
  });

  test("the rule reads the app's lib/ and every member's", () {
    final scanned = scannedPaths(Directory.current);
    for (final folder in [
      'lib/features/',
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
    expect(
      scanned.where(
        (path) =>
            path.contains('/test/') ||
            path.startsWith('lib/features/player/') ||
            path.startsWith('packages/sky_player_'),
      ),
      isEmpty,
    );
  });

  group('the rule finds', () {
    for (final (code, hits, form) in _cases) {
      test('$hits: $form', () {
        expect(scanSource(_file, code), hasLength(hits));
      });
    }
  });
}
