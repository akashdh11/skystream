// The tags that keep the network out of the default run (plan 2K, Task 2K-5;
// Ruling 2K-8).
//
// `flutter test` at the root reads dart_test.yaml, which skips these three tags
// in the default run, on every platform:
// - `compat-live`: the compatibility suite's live host tests, which reach
//   third-party hosts. The compat workflow selects them by this tag (Ruling
//   2K-7);
// - `manual`: a test that reaches third-party hosts, run by hand only. No job
//   selects it, and it carries no other tag. It belongs in test/manual/ alone
//   (Ruling 2K-36, m2): anywhere else, a package's test among them, nothing
//   would skip it;
// - `golden`: layout pictures, drawn for review by eye.
//
// A fourth tag skips nothing: `alone` marks a file whose tests measure time and
// were seen to fail beside others on a busy computer. tool/check.sh finds such
// files by their first lines and runs them after the rest, one at a time.
//
// There is no `live` tag. Both live tests once carried it, so a job that ran
// `--tags live` would have opened the manual test's stream too. Now
// `--tags live` selects nothing.
//
// A file's tags are read from its syntax tree, as the test runner reads them:
// the `@Tags` on its first directive, a list of strings, and the `tags:` of
// each `test`, `testWidgets` and `group` call, a string or any iterable of
// strings, which the syntax tree shows as a list or a set (Ruling 2K-36, m1).
// A comment or a string that spells a tag out is no tag. Every Dart file of
// the repository is read, as `dartFilesUnder` lists them (test/architecture/
// support/dart_sources.dart): a package's own tests do not read the root's
// dart_test.yaml, so a tag in a package would not be skipped.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../architecture/support/dart_sources.dart'
    show dartFilesUnder, parseSource;

/// The files tagged `compat-live`, whose tests the compat workflow's host leg
/// runs (Ruling 2K-7): the live Stremio test and the live Nuvio row (Ruling
/// 2K-8).
const _compatLive = {
  'test/common/extensions/stremio_live_test.dart',
  'test/compat/nuvio_template_live_test.dart',
};

/// The test that asks the real metadata hosts (Ruling 3A-31).
const _manual = 'test/manual/metadata_live_test.dart';

/// The one folder whose files may be tagged `manual` (Ruling 2K-36, m2).
const _manualFolder = 'test/manual/';

/// The calls whose `tags:` tag the tests they declare.
const _testCalls = {'test', 'testWidgets', 'group'};

/// The strings [expression] names: itself as a string literal, or a list or
/// set literal's string elements. Any other expression names none that the
/// syntax tree shows.
List<String> _strings(Expression expression) => switch (expression) {
  StringLiteral(:final stringValue?) => [stringValue],
  ListLiteral(:final elements) || SetOrMapLiteral(:final elements) => [
    for (final element in elements)
      if (element case StringLiteral(:final stringValue?)) stringValue,
  ],
  _ => const [],
};

/// Gathers the tags that the `test`, `testWidgets` and `group` calls it visits
/// pass.
class _CallTags extends RecursiveAstVisitor<void> {
  final tags = <String>{};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_testCalls.contains(node.methodName.name)) {
      for (final argument in node.argumentList.arguments) {
        if (argument is NamedArgument && argument.name.lexeme == 'tags') {
          tags.addAll(_strings(argument.argumentExpression));
        }
      }
    }
    super.visitMethodInvocation(node);
  }
}

/// The tags [unit] gives its tests: the `@Tags` on its first directive, under
/// an import prefix or not, and the `tags:` of its test calls.
Set<String> _tagsOf(CompilationUnit unit) {
  final calls = _CallTags();
  unit.accept(calls);
  final tags = {...calls.tags};
  final first = unit.directives.firstOrNull;
  for (final annotation in first?.metadata ?? const <Annotation>[]) {
    final name = annotation.name;
    final named = name is PrefixedIdentifier ? name.identifier.name : name.name;
    final list = annotation.arguments?.arguments.firstOrNull;
    if (named == 'Tags' && list != null) {
      tags.addAll(_strings(list.argumentExpression));
    }
  }
  return tags;
}

/// The tags each Dart file of the repository gives its tests, by its
/// repo-relative path, for the files that give any. Run this from the
/// repository root, as `flutter test` does.
Map<String, Set<String>> _tagsByFile() {
  final root = Directory.current;
  final found = <String, Set<String>>{};
  for (final path in dartFilesUnder(root)) {
    final source = File(p.join(root.path, path)).readAsStringSync();
    final tags = _tagsOf(parseSource(path, source).unit);
    if (tags.isNotEmpty) found[path] = tags;
  }
  return found;
}

/// The files of [tags] that give their tests [tag].
Set<String> _taggedWith(Map<String, Set<String>> tags, String tag) => {
  for (final MapEntry(key: path, value: given) in tags.entries)
    if (given.contains(tag)) path,
};

void main() {
  test('dart_test.yaml skips compat-live, manual and golden by default, and '
      'has no live tag', () {
    final config =
        loadYaml(File('dart_test.yaml').readAsStringSync()) as YamlMap;
    final tags = config['tags'] as YamlMap;
    expect(tags.keys, isNot(contains('live')));
    expect(
      config['run_skipped'],
      isNot(true),
      reason: 'the default run would run every skipped test',
    );
    for (final tag in ['compat-live', 'manual', 'golden']) {
      expect(
        (tags[tag] as YamlMap?)?['skip'],
        isA<String>().having((reason) => reason.trim(), 'reason', isNotEmpty),
        reason: '$tag is skipped on every platform, saying why',
      );
    }
    expect(
      (tags['manual'] as YamlMap)['skip'],
      'reaches third-party hosts; run by hand only',
    );
    expect(
      (tags['compat-live'] as YamlMap)['skip'],
      endsWith('run with --run-skipped --tags compat-live'),
    );
  });

  test('no test file is tagged live; the live Stremio and Nuvio tests are '
      'compat-live, metadata_live_test.dart is manual, and no file outside '
      'test/manual/ is', () {
    final tags = _tagsByFile();
    expect(_taggedWith(tags, 'live'), isEmpty);
    expect(_taggedWith(tags, 'compat-live'), _compatLive);
    expect(tags[_manual], {'manual'});
    expect(
      {
        for (final path in _taggedWith(tags, 'manual'))
          if (!path.startsWith(_manualFolder)) path,
      },
      isEmpty,
      reason:
          'manual belongs in test/manual/ alone: anywhere else, a package '
          "test among them, nothing skips it, and check.sh would run it",
    );
  });

  test("a file's tags are read as the runner reads them: its first "
      "directive's @Tags, and the tags: of its test, testWidgets and group "
      'calls', () {
    Set<String> tagsOf(String source) =>
        _tagsOf(parseSource('test/x_test.dart', source).unit);

    expect(tagsOf("@Tags(['a', 'b'])\nlibrary;"), {'a', 'b'});
    expect(
      tagsOf(
        "@t.Tags(['a'])\nlibrary;\n\nimport 'package:test/test.dart' as t;",
      ),
      {'a'},
    );
    expect(
      tagsOf(
        "void main() {\n  test('x', () {}, tags: 'a');\n  group('g', () {\n"
        "    testWidgets('y', (t) async {}, tags: ['b', 'c']);\n  });\n}",
      ),
      {'a', 'b', 'c'},
    );
    // A call's tags: take any iterable, a set as a list (Ruling 2K-36, m1).
    expect(tagsOf("void main() => test('x', () {}, tags: {'a', 'b'});"), {
      'a',
      'b',
    });
    // The runner reads the first directive's annotations alone.
    expect(
      tagsOf("import 'a.dart';\n\n@Tags(['a'])\nimport 'b.dart';"),
      <String>{},
    );
    // A comment, a string and another call's tags: are no tags.
    expect(
      tagsOf(
        "// @Tags(['a'])\nlibrary;\n\nconst s = \"@Tags(['b'])\";\n"
        "final item = Item(tags: ['c']);\n"
        "void main() => test('x', () {} /* tags: 'd' */);",
      ),
      <String>{},
    );
  });

  test('every file that has to run alone is found by tool/check.sh, and its '
      'package knows the tag', () {
    final alone = _taggedWith(_tagsByFile(), 'alone');
    expect(alone, contains('test/tooling/memory_tour_script_test.dart'));
    final check = File('tool/check.sh').readAsStringSync();
    expect(check, contains(r"""grep -rl "^@Tags(\['alone'\])" test"""));
    expect('run_tests flutter test'.allMatches(check), hasLength(2));
    expect(check, contains('run_tests dart test'));
    for (final path in alone) {
      expect(
        File(path).readAsLinesSync(),
        contains("@Tags(['alone'])"),
        reason:
            '$path: the whole file is tagged, in the way check.sh looks for',
      );
      final package = path.substring(0, path.indexOf('test/'));
      final config = File('${package}dart_test.yaml');
      expect(config.existsSync(), isTrue, reason: '$package has no such file');
      final tags = (loadYaml(config.readAsStringSync()) as YamlMap)['tags'];
      expect((tags as YamlMap).keys, contains('alone'), reason: config.path);
    }
  });
}
