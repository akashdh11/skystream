// The package background_downloader is known to three files of the app.
//
// `v2_tasks.dart` knows it as v2's downloader, and asks one thing of it: to end
// a task (plan 5A, Task 5A-4). Anything else would be too much. `start`,
// `trackTasks`, `resumeFromBackground` and `rescheduleKilledTasks` run again
// what the system had stopped, beside the app's own downloads and into the same
// files. `reset` and what it calls a clean-up delete what the import may not
// have read yet, and with it what is left of a person's downloads.
//
// `package_downloader.dart` downloads with it on iOS (plan 5B, R21): Apple lets
// only a session of its own go on while the app sleeps, and the package has one.
// It hears what has ended meanwhile (`resumeFromBackground`), but it starts
// nothing by the package's own mind either: what goes on is what a row says.
//
// The report of a TV uses the package too, for the two things that need no task:
// to ask whether the app may write files, and to move one into the device's
// Download folder (plan 6F, R4).
//
// The test reads the code and not the text: a comment can name what it likes.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';

const _owner = 'lib/common/downloads/v2_tasks.dart';
const _files = 'lib/common/files/user_files.dart';
const _onIos = 'lib/common/downloads/package_downloader.dart';

bool _importsIt(SourceFile file) =>
    directivesOf(file)
        .any((it) => it.uri.startsWith('package:background_downloader/'));

/// What [file] does with the package, as it is written: everything called on
/// its `FileDownloader`, and any other use of that name.
List<String> _usesIn(SourceFile file) {
  final uses = _Uses();
  file.unit.accept(uses);
  return uses.found;
}

class _Uses extends RecursiveAstVisitor<void> {
  final found = <String>[];

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == 'FileDownloader' &&
        node.thisOrAncestorOfType<ImportDirective>() == null) {
      _add(node.parent);
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitNamedType(NamedType node) {
    if (node.name.lexeme == 'FileDownloader') _add(node.parent?.parent);
    super.visitNamedType(node);
  }

  /// [made] is where the downloader is made, `FileDownloader()`.
  void _add(AstNode? made) => found.add(switch (made?.parent) {
    MethodInvocation(:final target, :final methodName)
        when identical(target, made) =>
      methodName.name,
    PropertyAccess(:final target, :final propertyName)
        when identical(target, made) =>
      propertyName.name,
    final other => 'elsewhere: $other',
  });
}

/// Each place that makes a downloader.
class _Made extends RecursiveAstVisitor<void> {
  final found = <String>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'FileDownloader') found.add('$node');
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if ('${node.constructorName}' == 'FileDownloader') found.add('$node');
    super.visitInstanceCreationExpression(node);
  }
}

/// The names of all that is called.
class _Calls extends RecursiveAstVisitor<void> {
  final found = <String>{};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    found.add(node.methodName.name);
    super.visitMethodInvocation(node);
  }
}

void main() {
  test('three files of the app know the package', () {
    final libraries = [
      for (final path in CodeScope(Directory.current).dartFiles())
        if (path.startsWith('lib/') || path.contains('/lib/')) path,
    ];
    expect(libraries, containsAll([_owner, _onIos, _files]));
    expect([
      for (final file in loadSources(libraries))
        if (_importsIt(file)) file.path,
    ], unorderedEquals([_owner, _onIos, _files]));
  });

  test('the one on iOS has one downloader, with our storage in front', () {
    final file = loadSources([_onIos]).single;
    final made = _Made();
    file.unit.accept(made);
    expect(made.found, ['FileDownloader(persistentStorage: _kept)']);
    final calls = _Calls();
    file.unit.accept(calls);
    expect(calls.found, contains('enqueue'));
    expect(
      calls.found.intersection(const {
        'start',
        'trackTasks',
        'trackTasksInGroup',
        'rescheduleKilledTasks',
        'reset',
      }),
      isEmpty,
    );
  });

  // Its Swift half can't be tried here. 9.8.1 kept the parts of paused films to
  // itself, and every pause on an iPhone began the film again.
  test('it stays at the version that was tried on a device', () {
    expect(
      File('pubspec.yaml').readAsLinesSync(),
      contains('  background_downloader: 9.6.6'),
      reason:
          'Run integration_test/library/ios_downloads_test.dart on a simulator '
          'with the new version first, pause a film in the app and let it go '
          'on, and then write the new version here.',
    );
  });

  test("the one for v2's only ends tasks", () {
    expect(_usesIn(loadSources([_owner]).single), ['cancelTasksWithIds']);
  });

  test('and the other only asks for leave and moves a file', () {
    expect(_usesIn(loadSources([_files]).single), [
      'permissions',
      'moveFileToSharedStorage',
    ]);
  });

  test('any other use is found', () {
    for (final (code, uses) in [
      ('FileDownloader().trackTasks()', ['trackTasks']),
      ('FileDownloader()..start()', [startsWith('elsewhere')]),
      ('final it = FileDownloader();', [startsWith('elsewhere')]),
      ('// FileDownloader().start()', isEmpty),
    ]) {
      final file = parseSource('lib/a.dart', 'void f() { $code; }');
      expect(_usesIn(file), uses, reason: code);
    }
  });
}
