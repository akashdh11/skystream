// `precacheArtwork` has one caller (plan 3C, Task 3C-10; Ruling 3C-24).
//
// Spec §5.8 allows no precaching of large images but the next hero slide. The
// hero precaches that slide's backdrop and logo through one call in a loop, in
// its own file, and `banned_api_rules.dart`'s `precache-artwork` rule bans the
// call in every other file of new code. This test counts the calls, so a
// second call in the hero's file, which the rule's exemption lets through,
// fails too.
//
// The files are the shipping new code CodeScope.newAppCodeFiles() gives, as
// the other guards read it: the Dart files under lib/ and under the lib/ of
// the runtime packages, minus the v2 files of legacy_paths.txt, minus generated
// files. The count reads the syntax tree, so a comment or a doc that names the
// function is no call, and nor is its declaration.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';

/// The hero's file, which holds the one call.
const String _hero = 'packages/nightfall/lib/src/kit/hero/nf_hero.dart';

/// Every call of a function or method named `precacheArtwork` in [file], an
/// import prefix or a target in front of it included, by its line.
List<int> _callsIn(SourceFile file) {
  final calls = _Calls();
  file.unit.accept(calls);
  return [for (final offset in calls.offsets) file.lineOf(offset)];
}

class _Calls extends RecursiveAstVisitor<void> {
  final List<int> offsets = [];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'precacheArtwork') {
      offsets.add(node.methodName.offset);
    }
    super.visitMethodInvocation(node);
  }
}

void main() {
  test('the count reads calls, and only calls', () {
    final calls = _callsIn(
      parseSource(
        'lib/app/a.dart',
        '/// Calls [precacheArtwork].\n'
            'Future<void> precacheArtwork() async {}\n'
            "final s = 'precacheArtwork(';\n"
            'void f(BuildContext c) {\n'
            '  precacheArtwork(c, url: u, kind: k, size: s);\n'
            '  kit.precacheArtwork(c, url: u, kind: k, size: s);\n'
            '  final g = precacheArtwork;\n'
            '}\n',
      ),
    );
    expect(calls, [5, 6]);
  });

  test("precacheArtwork is called exactly once in shipping code, in the hero's file", () {
    final files = loadSources(CodeScope(Directory.current).newAppCodeFiles());
    expect(files, isNotEmpty, reason: 'the scan found no app files at all');
    final calls = [
      for (final file in files)
        for (final line in _callsIn(file)) '${file.path}:$line',
    ];
    expect(calls, hasLength(1), reason: calls.join('\n'));
    expect(calls.single, startsWith('$_hero:'));
  });
}
