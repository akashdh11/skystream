// Talker's raw routes stay shut (plan 3H; Rulings 3H-31, 3H-44 and 3H-45; the
// final review's m3, and Task 3H-10's review's Minor 3).
//
// talker 5.2.0 hands each entry, as it was logged, to its observer and to its
// broadcast `stream` before the history cleans it (`RedactingTalkerHistory`,
// Ruling 3H-31), and an error's entry carries its object whole: a
// `DioException` whose request holds a bearer token, say. So no code under
// lib/ or under a package's lib/:
// - makes a talker observer, or hands a talker one: no class, mixin, enum or
//   alias extends, implements, mixes in or is `on` `TalkerObserver`, and no
//   `observer:` goes to `Talker(...)` or to a talker's `configure`;
// - reads a talker's `stream`, on which a listener hears every raw entry;
// - subclasses an entry, `TalkerLog`, `TalkerData`, `TalkerError` or
//   `TalkerException`: `sanitizeLogEntry` returns an entry with no object as
//   it is, so a subclass's own fields, a request's headers among them, would
//   reach the history and the log ring uncleaned;
// - imports or exports talker_flutter, whose widgets read a talker's stream
//   inside the package, or talker_dio_logger, which logs a request's headers:
//   a directive's URI, or a conditional one's, names either package.
//   talker_flutter stays a dev dependency, for the tests that use it.
//
// A crash reporter or a log view reads the cleaned history, or the log ring it
// feeds, instead.
//
// The scan reads every Dart file under lib/ and under each package's lib/, the
// v2 files and the player's included, as a route opened anywhere hears every
// entry. It reads the syntax tree, so a comment or a string that names these
// is no finding. Unresolved, a talker is known by its name: a target whose
// source holds "talker", in any case, as `talker`, `appTalker` or
// `ref.read(talkerProvider)` does.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/dart_sources.dart';

/// Why no route may open, for the failure's message.
const String _why =
    'talker 5.2.0 hands the raw entry to its observer and stream before the '
    'history cleans it (Ruling 3H-31), an error with its object whole, as a '
    "DioException whose request holds a bearer token; talker_flutter's "
    "widgets read that stream, and talker_dio_logger logs a request's "
    "headers; read talker's cleaned history, or the log ring it feeds, "
    'instead';

/// Each rule, by its id: what a finding of it is.
const Map<String, String> _rules = {
  'observer': 'a TalkerObserver, which talker hands every raw entry',
  'observer-argument': 'an observer handed to a talker',
  'stream': "a read of a talker's stream, which carries every raw entry",
  'entry':
      'an entry subclass, whose own fields sanitizeLogEntry passes on '
      'uncleaned, as it returns an entry with no object as it is',
  'talker_flutter':
      "an import or an export of talker_flutter, whose widgets read talker's "
      'stream inside the package',
  'talker_dio_logger':
      "an import or an export of talker_dio_logger, which logs a request's "
      'headers',
};

/// The packages no code imports or exports. Each is its own rule's id.
const Set<String> _packages = {'talker_flutter', 'talker_dio_logger'};

/// The package [uri] names, as `package:<name>/...` does, or null for a URI
/// of another kind, or none.
String? _packageOf(String? uri) {
  const scheme = 'package:';
  if (uri == null || !uri.startsWith(scheme)) return null;
  return uri.substring(scheme.length).split('/').first;
}

/// The entries no code subclasses.
const Set<String> _entries = {
  'TalkerLog',
  'TalkerData',
  'TalkerError',
  'TalkerException',
};

/// A route [rule] opens in the file at [path], at [line].
typedef _Finding = ({String path, int line, String rule});

/// Every route [file] opens, in source order.
List<_Finding> _findingsIn(SourceFile file) {
  final routes = _Routes(file);
  file.unit.accept(routes);
  return routes.found;
}

/// [finding] as the failure names it: its file and line, and its rule.
String _describe(_Finding finding) =>
    '${finding.path}:${finding.line}: ${_rules[finding.rule]}';

/// Whether [target] names a talker: its source holds "talker", in any case.
bool _isTalker(Expression? target) =>
    target != null && target.toSource().toLowerCase().contains('talker');

class _Routes extends RecursiveAstVisitor<void> {
  _Routes(this.file);

  final SourceFile file;
  final List<_Finding> found = [];

  void _report(AstNode at, String rule) =>
      found.add((path: file.path, line: file.lineOf(at.offset), rule: rule));

  @override
  void visitImportDirective(ImportDirective node) {
    _packageIn(node);
    super.visitImportDirective(node);
  }

  @override
  void visitExportDirective(ExportDirective node) {
    _packageIn(node);
    super.visitExportDirective(node);
  }

  /// An import or an export whose URI names a package of [_packages], or,
  /// for a conditional one, any of whose configurations' URIs does.
  void _packageIn(NamespaceDirective node) {
    for (final uri in [node.uri, for (final c in node.configurations) c.uri]) {
      final package = _packageOf(uri.stringValue);
      if (package != null && _packages.contains(package)) _report(uri, package);
    }
  }

  /// A supertype: after `extends`, `implements`, `with` or `on`, or the
  /// superclass of a class alias.
  @override
  void visitNamedType(NamedType node) {
    final parent = node.parent;
    if (parent is ExtendsClause ||
        parent is ImplementsClause ||
        parent is WithClause ||
        parent is MixinOnClause ||
        parent is ClassTypeAlias) {
      final name = node.name.lexeme;
      if (name == 'TalkerObserver') _report(node, 'observer');
      if (_entries.contains(name)) _report(node, 'entry');
    }
    super.visitNamedType(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.identifier.name == 'stream' && _isTalker(node.prefix)) {
      _report(node, 'stream');
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.propertyName.name == 'stream' && _isTalker(node.realTarget)) {
      _report(node, 'stream');
    }
    super.visitPropertyAccess(node);
  }

  /// `Talker(...)`, an import prefix before it or none, which the tree reads
  /// as a call when no `new` or `const` comes first; or a talker's
  /// `configure`.
  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    final target = node.realTarget;
    if ((name == 'Talker' && (target == null || target is SimpleIdentifier)) ||
        (name == 'configure' && _isTalker(target))) {
      _observerIn(node.argumentList);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.type.name.lexeme == 'Talker') {
      _observerIn(node.argumentList);
    }
    super.visitInstanceCreationExpression(node);
  }

  void _observerIn(ArgumentList arguments) {
    for (final argument in arguments.arguments) {
      if (argument is NamedArgument && argument.name.lexeme == 'observer') {
        _report(argument, 'observer-argument');
      }
    }
  }
}

/// Every Dart file under lib/ and under each package's lib/, as a repo path
/// with `/` separators, sorted.
List<String> _scanned() {
  final roots = [
    'lib',
    for (final package in Directory('packages').listSync())
      if (package is Directory &&
          Directory(p.join(package.path, 'lib')).existsSync())
        'packages/${p.basename(package.path)}/lib',
  ];
  return [
    for (final root in roots)
      for (final path in dartFilesUnder(Directory(root))) '$root/$path',
  ]..sort();
}

/// Each route the self-test's source opens, and each it doesn't, a case to a
/// line: the source, and the rule it opens, or null.
// dart format off
const _cases = <(String source, String? rule)>[
  // The directives, first, as in a file.
  ("import 'package:talker_flutter/talker_flutter.dart';", 'talker_flutter'),
  ("import 'package:talker_flutter/a.dart' as t show A;", 'talker_flutter'),
  ("export 'package:talker_flutter/talker_flutter.dart' hide A;", 'talker_flutter'),
  ("import 'a.dart' if (dart.library.io) 'package:talker_flutter/a.dart';", 'talker_flutter'),
  ("import 'package:talker_dio_logger/talker_dio_logger.dart';", 'talker_dio_logger'),
  ("import 'package:talker_dio_logger/a.dart' deferred as d;", 'talker_dio_logger'),
  ("export 'package:talker_dio_logger/talker_dio_logger.dart';", 'talker_dio_logger'),
  ("export 'a.dart' if (dart.library.io) 'package:talker_dio_logger/a.dart';", 'talker_dio_logger'),
  ("import 'package:talker/talker.dart';", null),
  ("import 'package:talker_flutter_extra/a.dart';", null),
  ("export 'package:a/talker_dio_logger.dart';", null),
  ("import 'src/talker_flutter.dart' as talker_flutter;", null),
  ("import 'a.dart' if (dart.library.io) 'package:talker/talker.dart';", null),
  ("// import 'package:talker_dio_logger/talker_dio_logger.dart';", null),
  // The declarations.
  ('class A extends TalkerObserver {}', 'observer'),
  ('class A implements TalkerObserver {}', 'observer'),
  ('class A extends Object with TalkerObserver {}', 'observer'),
  ('mixin A on TalkerObserver {}', 'observer'),
  ('enum A implements TalkerObserver { a }', 'observer'),
  ('class A = TalkerObserver with B;', 'observer'),
  ('class A extends t.TalkerObserver {}', 'observer'),
  ('final t = Talker(observer: o);', 'observer-argument'),
  ('final t = log.Talker(observer: o);', 'observer-argument'),
  ('final t = new Talker(observer: o);', 'observer-argument'),
  ('void f() => talker.configure(observer: o);', 'observer-argument'),
  ('void f() => talker.stream.listen(print);', 'stream'),
  ('final s = appTalker.stream;', 'stream'),
  ('final s = widget.talker?.stream;', 'stream'),
  ('final s = ref.read(talkerProvider).stream;', 'stream'),
  ('final w = StreamBuilder(stream: talker.stream, builder: b);', 'stream'),
  ('class A extends TalkerLog {}', 'entry'),
  ('class A implements TalkerData {}', 'entry'),
  ('class A extends t.TalkerError {}', 'entry'),
  ('class A extends TalkerException {}', 'entry'),
  ('class A = TalkerLog with B;', 'entry'),
  // None.
  ('// class A extends TalkerObserver {}, talker.stream', null),
  ("const s = 'class A extends TalkerLog {} talker.stream';", null),
  ('final t = Talker(logger: l, settings: s, history: h);', null),
  ('final e = TalkerLog(message, key: k);', null),
  ('TalkerData clean(TalkerData data) => data;', null),
  ('class A implements TalkerHistory {}', null),
  ('class A implements Comparable<TalkerLog> {}', null),
  ('final l = talker.history;', null),
  ('void f() => controller.stream.listen(print);', null),
  ('void f() => appLogRing.entries.listen(print);', null),
  ('void f() => downloader.configure(observer: o);', null),
  ('final t = Other(observer: o);', null),
  ("const u = 'package:talker_flutter/talker_flutter.dart';", null),
];
// dart format on

void main() {
  test('the scan finds each route, by its file and line, and nothing else', () {
    final source = [for (final (source, _) in _cases) source].join('\n');
    final found = _findingsIn(parseSource('lib/a.dart', source));
    expect(
      [for (final finding in found) (finding.line, finding.rule)],
      [
        for (final (i, (_, rule)) in _cases.indexed)
          if (rule != null) (i + 1, rule),
      ],
    );
    expect(
      _describe(found.first),
      'lib/a.dart:1: an import or an export of talker_flutter, whose widgets '
      "read talker's stream inside the package",
    );
  });

  test("no code under lib/ or a package's lib/ opens a route to talker's raw "
      'entries', () {
    final paths = _scanned();
    expect(
      paths,
      contains('lib/core/logger/app_logger.dart'),
      reason: 'the scan reads lib/',
    );
    expect(
      paths,
      contains('packages/sky_core/lib/src/diagnostics/log_ring.dart'),
      reason: "the scan reads the packages' lib/",
    );
    final found = [for (final file in loadSources(paths)) ..._findingsIn(file)];
    expect(
      [for (final finding in found) _describe(finding)],
      isEmpty,
      reason: _why,
    );
  });
}
