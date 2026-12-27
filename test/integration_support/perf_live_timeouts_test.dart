// The perf harness's tests that install PerfBinding run under the live
// integration binding, whose default test timeout is Timeout.none
// (integration_test.dart:435): its host tests in test/, and its device suites
// in integration_test/perf/. A frame that never comes would then hang the root
// suite until CI kills the job, or a drive until integrationDriver's 20
// minutes run out and no result is written, so every testWidgets in them
// passes a timeout of its own. This guard reads their syntax trees, so a
// `timeout:` inside a test's body, in a comment or in a string can't pass for
// the test's, and only a Timeout made in place counts: a name for one can
// stand for Timeout.none.

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// The `testWidgets` calls in [source], and the lines of those that pass no
/// timeout of their own: no `timeout:`, or one that is not a `Timeout(…)` or
/// `Timeout.factor(…)` made in place.
({int calls, List<int> untimed}) testWidgetsTimeouts(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final calls = _Calls();
  unit.accept(calls);
  return (
    calls: calls.testWidgets.length,
    untimed: [
      for (final call in calls.testWidgets)
        if (!_hasOwnTimeout(call))
          unit.lineInfo.getLocation(call.offset).lineNumber,
    ],
  );
}

/// Whether [call] passes a `timeout:` of its own, made in place.
bool _hasOwnTimeout(MethodInvocation call) => call.argumentList.arguments.any(
  (argument) =>
      argument is NamedArgument &&
      argument.name.lexeme == 'timeout' &&
      _isInlineTimeout(argument.argumentExpression),
);

/// Whether [timeout] is a `Timeout(…)` or `Timeout.factor(…)` made in place,
/// const or not, with or without an import prefix, and not of `null`.
///
/// Anything else can stand for no timeout at all: `null`, `Timeout.none` under
/// any prefix, a name given to it, or `binding.defaultTestTimeout`, which is
/// Timeout.none under the live binding. The syntax tree is not resolved, so a
/// constructor call reads by its dotted name: `const Timeout.factor(2)` parses
/// as the type `factor` of the prefix `Timeout`, and `Timeout(…)` with no
/// `const` as a method call.
bool _isInlineTimeout(Expression timeout) {
  final String name;
  final NodeList<Argument> arguments;
  switch (timeout) {
    case InstanceCreationExpression(
      :final constructorName,
      :final argumentList,
    ):
      final type = constructorName.type;
      name = [
        ?type.importPrefix?.name.lexeme,
        type.name.lexeme,
        ?constructorName.name?.name,
      ].join('.');
      arguments = argumentList.arguments;
    case MethodInvocation(
      :final target,
      :final methodName,
      :final argumentList,
    ):
      name = [?target?.toSource(), methodName.name].join('.');
      arguments = argumentList.arguments;
    default:
      return false;
  }
  return RegExp(r'^(\w+\.)?Timeout(\.factor)?$').hasMatch(name) &&
      arguments.firstOrNull?.argumentExpression is! NullLiteral;
}

/// The `testWidgets` calls of a syntax tree, and whether it installs
/// PerfBinding.
class _Calls extends RecursiveAstVisitor<void> {
  final testWidgets = <MethodInvocation>[];
  var installsPerfBinding = false;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    final name = node.methodName.name;
    if (target == null && name == 'testWidgets') {
      testWidgets.add(node);
    } else if (target is SimpleIdentifier &&
        target.name == 'PerfBinding' &&
        name == 'ensureInitialized') {
      installsPerfBinding = true;
    }
    super.visitMethodInvocation(node);
  }
}

/// The test files under `test/` and `integration_test/perf/` that install
/// PerfBinding, by repo path, with their sources. Each suite's first statement
/// installs it, as each host test's does.
Map<String, String> _liveTestFiles() {
  final found = <String, String>{};
  for (final root in ['test', 'integration_test/perf']) {
    for (final file in Directory(root).listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('_test.dart')) continue;
      final source = file.readAsStringSync();
      if (!source.contains('PerfBinding')) continue;
      final calls = _Calls();
      parseString(
        content: source,
        throwIfDiagnostics: false,
      ).unit.accept(calls);
      if (calls.installsPerfBinding) {
        found[file.path.replaceAll(r'\', '/')] = source;
      }
    }
  }
  return found;
}

void main() {
  group('testWidgetsTimeouts', () {
    // dart format off
    const cases = <(String, String, int, List<int>)>[
      ('a timeout of its own', "void main() {\n  testWidgets('a', (t) async {}, timeout: const Timeout(Duration(seconds: 30)));\n}", 1, []),
      ('no timeout', "void main() {\n  testWidgets('a', (t) async {});\n}", 1, [2]),
      ('a timeout only in its body', "void main() {\n  testWidgets('a', (t) async {\n    await waitForIdle(b, timeout: d);\n  });\n}", 1, [2]),
      ('Timeout.none', "void main() {\n  testWidgets('a', (t) async {}, timeout: Timeout.none);\n}", 1, [2]),
      ('in a group, the second without', "void main() {\n  group('g', () {\n    testWidgets('a', (t) async {}, timeout: const Timeout.factor(2));\n    testWidgets('b', (t) async {});\n  });\n}", 2, [4]),
      ('a comment or a string is no call', "// testWidgets('c', (t) async {});\nconst s = 'testWidgets(';", 0, []),
      // Made in place, each counts: const or not, a factor, an import prefix.
      ('Timeout(...) with no const', "void main() {\n  testWidgets('a', (t) async {}, timeout: Timeout(Duration(minutes: 2)));\n}", 1, []),
      ('Timeout.factor(...), const or not', "void main() {\n  testWidgets('a', (t) async {}, timeout: const Timeout.factor(2));\n  testWidgets('b', (t) async {}, timeout: Timeout.factor(2));\n}", 2, []),
      ('Timeout(...) under an import prefix', "void main() {\n  testWidgets('a', (t) async {}, timeout: const ft.Timeout(Duration(seconds: 5)));\n  testWidgets('b', (t) async {}, timeout: ft.Timeout.factor(2));\n}", 2, []),
      // Each of these can stand for no timeout at all.
      ('timeout: null', "void main() {\n  testWidgets('a', (t) async {}, timeout: null);\n}", 1, [2]),
      ('a name given to Timeout.none', "const none = Timeout.none;\nvoid main() {\n  testWidgets('a', (t) async {}, timeout: none);\n}", 1, [3]),
      ('Timeout.none under an import prefix', "void main() {\n  testWidgets('a', (t) async {}, timeout: ft.Timeout.none);\n}", 1, [2]),
      ("the binding's default, Timeout.none when live", "void main() {\n  testWidgets('a', (t) async {}, timeout: binding.defaultTestTimeout);\n}", 1, [2]),
      ('a Timeout of null', "void main() {\n  testWidgets('a', (t) async {}, timeout: Timeout(null));\n}", 1, [2]),
    ];
    // dart format on
    for (final (name, source, calls, untimed) in cases) {
      test(name, () {
        final found = testWidgetsTimeouts(source);
        expect(found.calls, calls);
        expect(found.untimed, untimed);
      });
    }
  });

  test('every testWidgets under PerfBinding passes a timeout of its own', () {
    final files = _liveTestFiles();
    expect(
      files.keys,
      containsAll([
        'test/integration_support/perf_binding_test.dart',
        'test/integration_support/perf_report_test.dart',
        for (final suite in [
          'decode_audit',
          'kit_idle',
          'memory_tour',
          'rail_dpad_hold',
          'shell_idle',
          'startup',
          'ui_isolate',
        ])
          'integration_test/perf/${suite}_test.dart',
      ]),
    );
    final found = {
      for (final MapEntry(:key, :value) in files.entries)
        key: testWidgetsTimeouts(value),
    };
    expect(
      found.values.fold(0, (sum, file) => sum + file.calls),
      greaterThan(0),
      reason: 'the files hold live tests, so none found means none read',
    );
    expect([
      for (final MapEntry(:key, :value) in found.entries)
        for (final line in value.untimed) '$key:$line',
    ], isEmpty);
  });
}
