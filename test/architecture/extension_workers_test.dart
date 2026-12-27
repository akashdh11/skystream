// Every worker sky_extensions starts goes through one helper,
// `runExtensionWorker` (Ruling 2H-81), which counts it in
// `debugExtensionWorkersOut`: a test that drives the package on fake time
// holds its clock while one is out, whether a pass set it off directly or
// through a runtime or a join. So no file of the package's `lib/` calls
// `Isolate.run` itself, but the helper's.
//
// Nor does any file of it call Flutter's `compute` (Ruling 2H-83): the package
// can import Flutter, and `compute` starts a worker the helper never counts.
// The helper uses `Isolate.run`, so `compute` has no allowed place.
//
// The rule reads the syntax tree, not the text: a comment or a string that
// says `Isolate.run(` or `compute(` is no offender, and an import prefix or a
// tear-off hides nothing. `Isolate.spawn`, the JS pool's long-lived workers, is
// another thing: those workers stay up, so no fake-time driver could wait for
// them.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// The package's `lib/`, from the repository root.
const _lib = 'packages/sky_extensions/lib';

/// The one file that may call `Isolate.run`: the helper's.
const _helper = '$_lib/src/runtime/extension_worker.dart';

/// Whether [node], the target of a `.run`, names `Isolate`: bare, or behind an
/// import prefix.
bool _isIsolate(Expression? node) => switch (node) {
  SimpleIdentifier(:final name) => name == 'Isolate',
  PrefixedIdentifier(:final identifier) => identifier.name == 'Isolate',
  _ => false,
};

/// Finds each `Isolate.run`, called or torn off. A doc comment's reference,
/// `[Isolate.run]`, is no call.
final class _IsolateRuns extends RecursiveAstVisitor<void> {
  final offsets = <int>[];

  @override
  void visitCommentReference(CommentReference node) {}

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'run' && _isIsolate(node.target)) {
      offsets.add(node.offset);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.identifier.name == 'run' && node.prefix.name == 'Isolate') {
      offsets.add(node.offset);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.propertyName.name == 'run' && _isIsolate(node.target)) {
      offsets.add(node.offset);
    }
    super.visitPropertyAccess(node);
  }
}

/// Finds each use of Flutter's `compute`, the top-level function: called or
/// torn off, bare or behind one of [prefixes], the file's import prefixes. A
/// method or a named argument of that name is not it, and neither is a doc
/// comment's reference, a declaration, or an import's show or hide list.
final class _Computes extends RecursiveAstVisitor<void> {
  _Computes(this.prefixes);

  final Set<String> prefixes;
  final offsets = <int>[];

  bool _isPrefix(Expression? node) =>
      node is SimpleIdentifier && prefixes.contains(node.name);

  @override
  void visitCommentReference(CommentReference node) {}

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'compute' &&
        !node.isCascaded &&
        (node.target == null || _isPrefix(node.target))) {
      offsets.add(node.offset);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.identifier.name == 'compute' && _isPrefix(node.prefix)) {
      offsets.add(node.offset);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final parent = node.parent;
    final elsewhere = switch (parent) {
      MethodInvocation(:final methodName) => identical(methodName, node),
      PropertyAccess(:final propertyName) => identical(propertyName, node),
      PrefixedIdentifier() || Label() || Combinator() => true,
      _ => false,
    };
    if (node.name == 'compute' && !node.inDeclarationContext() && !elsewhere) {
      offsets.add(node.offset);
    }
    super.visitSimpleIdentifier(node);
  }
}

/// The findings of the rule in [file]: each `Isolate.run` but in the
/// helper's own file, and each `compute` wherever it is.
List<Violation> _scan(SourceFile file) {
  final runs = _IsolateRuns();
  if (file.path != _helper) file.unit.accept(runs);
  final computes = _Computes({
    for (final directive in file.unit.directives.whereType<ImportDirective>())
      ?directive.prefix?.name,
  });
  file.unit.accept(computes);
  return [
    for (final offset in runs.offsets)
      Violation(
        rule: 'isolate-run',
        path: file.path,
        line: file.lineOf(offset),
        detail:
            'starts a worker with Isolate.run; start it with '
            'runExtensionWorker ($_helper), which counts it',
      ),
    for (final offset in computes.offsets)
      Violation(
        rule: 'compute',
        path: file.path,
        line: file.lineOf(offset),
        detail:
            "starts a worker with Flutter's compute; start it with "
            'runExtensionWorker ($_helper), which counts it',
      ),
  ]..sort((a, b) => a.line.compareTo(b.line));
}

// Paths and code for the cases below.
const _catalog = '$_lib/src/catalog/a.dart';
const _runtime = '$_lib/src/runtime/a.dart';
const _foundation = "import 'package:flutter/foundation.dart'";

// The table is data, one case to a line. `dart format` would break every case
// into four lines.
// dart format off

/// The cases of the rule: the path of a file, the code in it, how many findings
/// the scan gives, and the form, which names the test.
const _cases = <(String path, String code, int hits, String form)>[
  (_catalog, 'final f = Isolate.run(() => 1);', 1, 'a call'),
  (_catalog, "final f = Isolate.run<int>(() => 1, debugName: 'w');", 1, 'a call with a type argument'),
  (_catalog, "import 'dart:isolate' as iso;\nfinal f = iso.Isolate.run(() => 1);", 1, 'behind an import prefix'),
  (_catalog, 'final f = Isolate.run;', 1, 'torn off'),
  (_catalog, "import 'dart:isolate' as iso;\nfinal f = iso.Isolate.run;", 1, 'torn off behind a prefix'),
  (_catalog, 'Future<int> f() async => await Isolate.run(() => 1);', 1, 'awaited'),
  (_catalog, 'final a = Isolate.run(() => 1);\nfinal b = Isolate.run(() => 2);', 2, 'two calls, two findings'),
  (_catalog, "// Isolate.run(() => 1)\n/// [Isolate.run]\nconst s = 'Isolate.run(';", 0, 'in comments and a string'),
  (_catalog, 'final f = Isolate.spawn(entry, 1);', 0, 'a long-lived worker'),
  (_catalog, "final f = runExtensionWorker(() => 1, debugName: 'w');", 0, 'the helper'),
  (_catalog, 'final f = pool.run(() => 1);', 0, 'another run'),
  (_runtime, 'final f = Isolate.run(() => 1);', 1, "a file beside the helper's"),
  (_helper, 'final f = Isolate.run(() => 1);', 0, "the helper's own file"),

  // Flutter's compute, which has no allowed place (Ruling 2H-83).
  (_catalog, '$_foundation;\nfinal f = compute(work, 1);', 1, 'compute called'),
  (_catalog, '$_foundation;\nfinal f = compute<int, int>(work, 1);', 1, 'compute called with type arguments'),
  (_catalog, '$_foundation as foundation;\nfinal f = foundation.compute(work, 1);', 1, 'compute behind an import prefix'),
  (_catalog, '$_foundation;\nfinal f = compute;', 1, 'compute torn off'),
  (_catalog, '$_foundation as foundation;\nfinal f = foundation.compute;', 1, 'compute torn off behind a prefix'),
  (_catalog, '$_foundation;\nfinal f = run(compute);', 1, 'compute handed on'),
  (_catalog, '$_foundation;\nFuture<int> f() async => await compute(work, 1);', 1, 'compute awaited'),
  (_catalog, "// compute(work, 1)\n/// [compute]\nconst s = 'compute(';", 0, 'compute in comments and a string'),
  (_catalog, '$_foundation show compute;\n$_foundation hide compute;', 0, "compute in an import's show and hide lists"),
  (_catalog, 'final f = pool.compute(work);\nvoid g() => pool..compute();', 0, "another object's compute"),
  (_catalog, 'final f = g(compute: 1);\nint compute(int x) => x;', 0, 'a named argument and a declaration of that name'),
  (_helper, '$_foundation;\nfinal f = compute(work, 1);', 1, "compute in the helper's own file"),
];

// dart format on

void main() {
  for (final (path, code, hits, form) in _cases) {
    test('$form: ${hits == 1 ? 'one finding' : '$hits findings'}', () {
      expect(_scan(parseSource(path, code)), hasLength(hits));
    });
  }

  test('a finding names its rule, file, line and what to do', () {
    final [finding] = _scan(
      parseSource(
        _catalog,
        "import 'dart:isolate';\n\nfinal f = Isolate.run(() => 1);",
      ),
    );
    expect(
      '$finding',
      'isolate-run $_catalog:3  starts a worker with Isolate.run; start it '
          'with runExtensionWorker ($_helper), which counts it',
    );
  });

  test("a compute finding names its rule, file, line and what to do", () {
    final [finding] = _scan(
      parseSource(_catalog, '$_foundation;\n\nfinal f = compute(work, 1);'),
    );
    expect(
      '$finding',
      "compute $_catalog:3  starts a worker with Flutter's compute; start it "
          'with runExtensionWorker ($_helper), which counts it',
    );
  });

  test('sky_extensions starts every worker through runExtensionWorker', () {
    expect(
      Directory(_lib).existsSync(),
      isTrue,
      reason: 'run this from the repository root so $_lib/ resolves',
    );
    final files = loadSources([
      for (final path in dartFilesUnder(Directory(_lib))) '$_lib/$path',
    ]);
    expect(files.map((file) => file.path), contains(_helper));
    final offenders = [for (final file in files) ..._scan(file)];
    expect(offenders, isEmpty, reason: offenders.join('\n'));
    // The helper does start its workers with Isolate.run: the exemption is
    // the one it needs.
    final helper = _IsolateRuns();
    files.singleWhere((file) => file.path == _helper).unit.accept(helper);
    expect(helper.offsets, hasLength(1));
  });
}
