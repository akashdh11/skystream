// tool/goldens.sh, which compares and draws the golden pictures, and what it
// counts on in the tests it runs.
//
// The script keeps no list. It finds the test files by their text, runs the
// tests with `golden:` in their names, and trusts those to skip where goldens
// do not run and the package's flutter_test_config.dart to put the comparator
// in place. The first group holds the tree to that, read from the syntax tree.
// The second runs the script against a fake `flutter`, on the shared script rig
// (support/script_rig.dart).
@TestOn('!windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../architecture/support/dart_sources.dart'
    show SourceFile, dartFilesUnder, loadSources, parseSource;
import 'support/script_rig.dart';

const _script = 'tool/goldens.sh';

/// The functions that take a golden picture: flutter_test's, and the kit's
/// own, which declares the tests that call it. This file never writes either
/// with its bracket: the script would take it for a golden test.
const _flutters = 'matchesGoldenFile', _kits = 'kitGolden';

/// The one file that takes pictures for the tests of others.
const _kitHarness = 'packages/nightfall/test/support/kit_harness.dart';

/// Every call in [file] of a function of [names].
List<MethodInvocation> _calls(SourceFile file, Set<String> names) {
  final calls = _Calls(names);
  file.unit.accept(calls);
  return calls.found;
}

class _Calls extends RecursiveAstVisitor<void> {
  _Calls(this.names);

  final Set<String> names;
  final found = <MethodInvocation>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (names.contains(node.methodName.name)) found.add(node);
    super.visitMethodInvocation(node);
  }
}

/// Whether [file] is tagged `golden`: pictures drawn for review by eye.
bool _forReview(SourceFile file) =>
    file.unit.directives.firstOrNull?.metadata.any(
      (annotation) => annotation.toSource().contains("'golden'"),
    ) ??
    false;

/// What keeps the script from running a golden test of [file], or keeps the
/// test from skipping where goldens do not run.
List<String> _problems(SourceFile file) => [
  for (final call in _calls(file, {_flutters}))
    if (_enclosingTest(call) case final test?) ...[
      if (!_named(test.argumentList.arguments.first))
        '${file.path}:${file.lineOf(test.offset)}: no `golden:` in its name',
      if (!test.argumentList.toSource().contains('skip: skipGoldens'))
        '${file.path}:${file.lineOf(test.offset)}: no `skip: skipGoldens`',
    ] else
      '${file.path}:${file.lineOf(call.offset)}: not inside a testWidgets call',
];

MethodInvocation? _enclosingTest(AstNode node) =>
    node.thisOrAncestorMatching<MethodInvocation>(
      (node) =>
          node is MethodInvocation && node.methodName.name == 'testWidgets',
    );

/// Whether the test's [name] holds `golden:`. The variable of a loop over
/// written-out rows does when every row holds it.
bool _named(AstNode name) {
  bool holds(AstNode node) => node.toSource().contains('golden:');
  if (holds(name)) return true;
  final parts = name.thisOrAncestorOfType<ForStatement>()?.forLoopParts;
  if (name is! SimpleIdentifier || parts is! ForEachParts) return false;
  final rows = parts.iterable;
  return rows is ListLiteral &&
      rows.elements.isNotEmpty &&
      rows.elements.every(holds);
}

void main() {
  group('the tree', () {
    late final List<SourceFile> taking;
    late final Set<String> listed;

    setUpAll(() {
      taking = [
        for (final file in loadSources(
          dartFilesUnder(Directory.current).where((path) {
            final text = File(path).readAsStringSync();
            return text.contains(_flutters) || text.contains(_kits);
          }),
        ))
          if (_calls(file, {_flutters, _kits}).isNotEmpty && !_forReview(file))
            file,
      ];
      final run = Process.runSync('bash', [_script, '--list']);
      expect(run.exitCode, 0, reason: '${run.stderr}');
      listed = const LineSplitter().convert(run.stdout as String).toSet();
    });

    test('the script finds every test file that takes a golden picture, but '
        'those drawn for review by eye', () {
      expect(listed, isNotEmpty);
      expect(
        {for (final file in taking) file.path}..remove(_kitHarness),
        listed,
        reason:
            'The script looks for $_flutters and $_kits in *_test.dart. '
            'Another function that takes pictures has to be named in it',
      );
    });

    test('every golden test has `golden:` in its name, which the script runs '
        'it by, and skips where goldens do not run', () {
      expect([for (final file in taking) ..._problems(file)], isEmpty);
    });

    // `flutter test` runs one config around a test file, the nearest above it.
    test('the config around each golden test file puts the comparator in '
        'place', () {
      expect({
        for (final path in listed) _nearestConfig(path),
      }, everyElement(isNotNull));
      for (final config in {for (final path in listed) _nearestConfig(path)!}) {
        final file = parseSource(config, File(config).readAsStringSync());
        expect(
          _calls(file, {'useNearGoldenComparator'}),
          isNotEmpty,
          reason: config,
        );
      }
    });

    test('a golden test that would be missed is told', () {
      List<String> problems(String body) =>
          _problems(parseSource('test/x_test.dart', 'void main() {\n$body\n}'));
      const shot = "await expectLater(page, $_flutters('goldens/x.png'));";
      const skip = 'skip: skipGoldens';

      expect(
        problems("testWidgets('golden: a', (t) async { $shot }, $skip);"),
        isEmpty,
      );
      expect(problems("testWidgets('a', (t) async { $shot }, $skip);"), [
        'test/x_test.dart:2: no `golden:` in its name',
      ]);
      expect(problems("testWidgets('golden: a', (t) async { $shot });"), [
        'test/x_test.dart:2: no `skip: skipGoldens`',
      ]);
      expect(problems('Future<void> shoot() async { $shot }'), [
        'test/x_test.dart:2: not inside a testWidgets call',
      ]);

      String loop(String rows) =>
          'for (final (name, size) in const [$rows]) {\n'
          'testWidgets(name, (t) async { $shot }, $skip);\n}';
      expect(problems(loop("('golden: a', 1), ('golden: b', 2)")), isEmpty);
      expect(problems(loop("('golden: a', 1), ('b', 2)")), hasLength(1));
      expect(problems(loop('')), hasLength(1));
    });
  });

  group('the script', () {
    late ScriptRig rig;
    late File folders;

    /// Puts the fakes in place: a `uname` that says the machine is [system] on
    /// [processor], and a `flutter` that notes the folder it runs in and ends
    /// its first run with [firstExit].
    void fakes({
      String system = 'Linux',
      String processor = 'aarch64',
      int firstExit = 0,
    }) {
      rig.fakeCommand('uname', [
        FakeCall(const ['-s'], stdout: '$system\n'),
        FakeCall(const ['-m'], stdout: '$processor\n'),
      ]);
      final note = 'pwd -P >> ${shellQuoted(folders.path)}';
      rig.fakeCommand('flutter', [
        FakeCall(const ['*'], count: 1, exitCode: firstExit, sideEffect: note),
        FakeCall(const ['*'], sideEffect: note),
      ]);
    }

    setUp(() async {
      rig = await ScriptRig.create();
      folders = File('${rig.root.path}/folders')..createSync();
      void write(String path, String text) => File('${rig.root.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      Directory('${rig.root.path}/tool').createSync();
      File(_script).copySync('${rig.root.path}/$_script');
      const shot = "$_flutters('goldens/x.png');\n";
      write('test/home/b_test.dart', shot);
      write('test/home/a_test.dart', shot);
      write('test/home/no_goldens_test.dart', '// $_flutters\n');
      write('test/player/chrome_test.dart', "@Tags(['golden'])\n$shot");
      write(
        'test/player/panel_test.dart',
        "@Tags(['player-layout', 'golden'])\n$shot",
      );
      write('test/support/helper.dart', shot);
      write('packages/kit/test/card_test.dart', "$_kits('card', () => card);");
      write('packages/bare/test/plain_test.dart', '');
      write('packages/native/README.md', '');
      fakes();
    });

    /// Runs the script with [arguments], and gives its exit code, its output
    /// and the runs of `flutter` it made, each after its folder.
    Future<({int exitCode, String stdout, String stderr, List<String> runs})>
    run([List<String> arguments = const []]) async {
      final run = await rig.run(['${rig.root.path}/$_script', ...arguments]);
      final exitCode = await run.exitCode;
      final root = rig.root.resolveSymbolicLinksSync();
      final at = folders.readAsLinesSync();
      final calls = rig.log.where((call) => call.name == 'flutter');
      return (
        exitCode: exitCode,
        stdout: run.stdout,
        stderr: run.stderr,
        runs: [
          for (final (i, call) in calls.indexed)
            '${p.relative(at[i], from: root)}: $call',
        ],
      );
    }

    test('it compares the goldens of the app and of each package, each in its '
        'own folder', () async {
      final done = await run();
      expect(done.exitCode, 0, reason: done.stderr);
      expect(done.runs, [
        '.: flutter test --plain-name golden: '
            'test/home/a_test.dart test/home/b_test.dart',
        'packages/kit: flutter test --plain-name golden: test/card_test.dart',
      ]);
    });

    test('--update-goldens draws them', () async {
      final done = await run(['--update-goldens']);
      expect(done.exitCode, 0, reason: done.stderr);
      expect(done.runs, [
        '.: flutter test --update-goldens --plain-name golden: '
            'test/home/a_test.dart test/home/b_test.dart',
        'packages/kit: flutter test --update-goldens --plain-name golden: '
            'test/card_test.dart',
      ]);
    });

    test('a golden that differs fails the run, after every package had its '
        'own', () async {
      fakes(firstExit: 1);
      final done = await run();
      expect(done.exitCode, 1);
      expect(done.runs, hasLength(2));
    });

    test('--list names the files, from the repository root, on any machine, '
        'and runs nothing', () async {
      fakes(system: 'Darwin', processor: 'arm64');
      final done = await run(['--list']);
      expect(done.exitCode, 0, reason: done.stderr);
      expect(const LineSplitter().convert(done.stdout), [
        'test/home/a_test.dart',
        'test/home/b_test.dart',
        'packages/kit/test/card_test.dart',
      ]);
      expect(done.runs, isEmpty);
    });

    // There every golden test skips, and a run that compared nothing would
    // look like one that passed.
    test('it refuses to run anywhere but on ARM Linux', () async {
      for (final (system, processor) in const [
        ('Darwin', 'arm64'),
        ('Linux', 'x86_64'),
      ]) {
        fakes(system: system, processor: processor);
        for (final arguments in const [
          <String>[],
          ['--update-goldens'],
        ]) {
          final done = await run(arguments);
          expect(done.exitCode, 2, reason: '$system $processor $arguments');
          expect(done.stderr, contains('this is $system $processor'));
          expect(done.runs, isEmpty);
        }
      }
    });

    test('it refuses an argument it does not know', () async {
      final done = await run(['--update']);
      expect(done.exitCode, 2);
      expect(done.stderr, contains('unknown argument --update'));
      expect(done.runs, isEmpty);
    });

    test('finding no golden test is no pass', () async {
      for (final folder in ['test', 'packages']) {
        Directory('${rig.root.path}/$folder').deleteSync(recursive: true);
      }
      final done = await run();
      expect(done.exitCode, 2);
      expect(done.stderr, contains('found no golden tests'));
    });
  });
}

/// The `flutter_test_config.dart` that `flutter test` runs around the test file
/// at [path], or null when its package has none above it.
String? _nearestConfig(String path) {
  var folder = p.posix.dirname(path);
  while (true) {
    final config = p.posix.join(folder, 'flutter_test_config.dart');
    if (File(config).existsSync()) return config;
    if (File(p.posix.join(folder, 'pubspec.yaml')).existsSync()) return null;
    folder = p.posix.dirname(folder);
  }
}
