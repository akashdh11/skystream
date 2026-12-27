import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
// The analyzer has its own `Directive`; this library's one is the import or
// export the guards read.
import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:path/path.dart' as p;

import '../../../tool/src/workspace.dart';

/// A Dart source parsed to a syntax tree, so a guard reads the code and not its
/// text: a comment, a string or a line break cannot hide or fake a match.
class SourceFile {
  SourceFile(this.path, this.text, this.unit);

  /// The repo-relative path, with `/` separators.
  final String path;

  final String text;

  final CompilationUnit unit;

  /// The 1-based line that holds [offset].
  int lineOf(int offset) => unit.lineInfo.getLocation(offset).lineNumber;
}

/// Parses [text] as the Dart source at the repo-relative [path].
///
/// A syntax error does not throw. The guards' self-tests parse fragments that
/// are not whole files, and a real file with a syntax error fails
/// `flutter analyze` anyway.
SourceFile parseSource(String path, String text) => SourceFile(
  path,
  text,
  parseString(content: text, path: path, throwIfDiagnostics: false).unit,
);

/// Reads and parses each of [paths], in order. The paths are repo-relative, so
/// run this from the repository root, as `flutter test` does.
List<SourceFile> loadSources(Iterable<String> paths) => [
  for (final path in paths) parseSource(path, File(path).readAsStringSync()),
];

/// The files that mark a folder named `build` beside them as build output:
/// Flutter's pubspec, and Gradle's scripts.
const _buildMarkers = [
  'pubspec.yaml',
  'build.gradle',
  'build.gradle.kts',
  'settings.gradle',
  'settings.gradle.kts',
];

/// What gen-l10n writes into the app.
const _generatedLocalizations = 'lib/l10n/generated';

/// Every Dart file under [root], sorted, as a path relative to [root] with `/`
/// separators, except:
/// - in a folder whose name starts with a dot, which the analyzer never reads
///   either: `.dart_tool/`, `.git/`, a worktree under `.claude/worktrees/` or
///   `.worktrees/`;
/// - in an `ephemeral/` folder;
/// - in build output: a folder named `build` beside a `pubspec.yaml`
///   (Flutter's) or beside a Gradle script, `build.gradle[.kts]` or
///   `settings.gradle[.kts]` (Gradle's). A source folder that is only named
///   build, such as a `lib/build/`, is read;
/// - in `lib/l10n/generated/`, which gen-l10n writes.
///
/// A symbolic link is never followed, so the plugin links under
/// `ios/.symlinks/` and `ephemeral/.plugin_symlinks/`, which point into the pub
/// cache, are not read.
List<String> dartFilesUnder(Directory root) {
  final found = <String>[];
  void walk(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      final path = p.posix.joinAll(
        p.split(p.relative(entity.path, from: root.path)),
      );
      final name = p.posix.basename(path);
      if (entity is Directory) {
        final buildOutput =
            name == 'build' &&
            _buildMarkers.any(
              (marker) => File(p.join(dir.path, marker)).existsSync(),
            );
        if (name.startsWith('.') ||
            name == 'ephemeral' ||
            buildOutput ||
            path == _generatedLocalizations) {
          continue;
        }
        walk(entity);
      } else if (entity is File && name.endsWith('.dart')) {
        found.add(path);
      }
    }
  }

  walk(root);
  return found..sort();
}

/// One URI of an `import` or `export`.
///
/// A conditional directive, `import 'a.dart' if (cond) 'b.dart';`, gives one
/// [Directive] per URI. They share the prefix and the combinators, which apply
/// to whichever library the build picks.
class Directive {
  const Directive({
    required this.from,
    required this.uri,
    required this.target,
    required this.isExport,
    required this.prefix,
    required this.show,
    required this.hide,
    required this.line,
  });

  /// The repo path of the file that holds the directive.
  final String from;

  /// The URI as written.
  final String uri;

  /// What [uri] points at, as [resolveUri] reads it.
  final String? target;

  final bool isExport;

  /// The name after `as`, or `null` without one.
  final String? prefix;

  /// The names after `show`, or `null` without a `show` combinator.
  final List<String>? show;

  /// The names after `hide`, empty without a `hide` combinator.
  final List<String> hide;

  /// The 1-based line of the URI.
  final int line;
}

/// Every `import` and `export` in [file], in source order, with one
/// [Directive] per URI.
///
/// `library`, `part` and `part of` are not directives here, and an import in a
/// comment is not in the tree at all. A URI that is not a plain string, which
/// Dart rejects, is left out.
List<Directive> directivesOf(SourceFile file) {
  final found = <Directive>[];
  for (final node in file.unit.directives) {
    if (node is! NamespaceDirective) continue;
    final shown = node.combinators.whereType<ShowCombinator>();
    final show = shown.isEmpty
        ? null
        : [
            for (final combinator in shown)
              for (final name in combinator.shownNames) name.name,
          ];
    final hide = [
      for (final combinator in node.combinators.whereType<HideCombinator>())
        for (final name in combinator.hiddenNames) name.name,
    ];
    final isExport = node is ExportDirective;
    final prefix = node is ImportDirective ? node.prefix?.name : null;
    final literals = [
      node.uri,
      for (final configuration in node.configurations) configuration.uri,
    ];
    for (final literal in literals) {
      final uri = literal.stringValue;
      if (uri == null) continue;
      found.add(
        Directive(
          from: file.path,
          uri: uri,
          target: resolveUri(file.path, uri),
          isExport: isExport,
          prefix: prefix,
          show: show,
          hide: hide,
          line: file.lineOf(literal.offset),
        ),
      );
    }
  }
  return found;
}

/// Where [uri], written in the file at [fromPath], points. The result is:
/// - `null` for `dart:` and any other scheme, which is no file in the repo;
/// - `lib/…` for `package:skystream/…`;
/// - `packages/<name>/lib/…` for a workspace member;
/// - `package:<name>` for any other package;
/// - a repo path for a relative URI.
///
/// A relative URI resolves the way the compiler resolves it. In a file under
/// `lib/` or `packages/<name>/lib/`, whose identity is a `package:` URI, a
/// `..` that would climb above that `lib/` stops there, as a package root does.
/// Everywhere else (`test/`, `integration_test/`, `tool/`) the URI is a plain
/// path, and `..` may climb up to the repo root.
String? resolveUri(String fromPath, String uri) =>
    switch (Uri.tryParse(uri)?.scheme ?? '') {
      '' => _resolveRelative(fromPath, uri),
      'package' => _resolvePackage(uri.substring('package:'.length)),
      _ => null,
    };

/// The `lib/` folders that are a package's root: the app's, and each package's.
final _libRoot = RegExp(r'^(lib|packages/[^/]+/lib)/');

String _resolvePackage(String nameAndPath) {
  final slash = nameAndPath.indexOf('/');
  final name = slash < 0 ? nameAndPath : nameAndPath.substring(0, slash);
  final path = slash < 0 ? '' : nameAndPath.substring(slash + 1);
  if (name == 'skystream') return _under('lib', path);
  if (kWorkspacePackages.contains(name)) {
    return _under('packages/$name/lib', path);
  }
  return 'package:$name';
}

String _resolveRelative(String fromPath, String uri) {
  final root = _libRoot.firstMatch(fromPath)?.group(1);
  if (root == null) {
    return p.posix.normalize(p.posix.join(p.posix.dirname(fromPath), uri));
  }
  final inside = fromPath.substring(root.length + 1);
  return _under(root, p.posix.join(p.posix.dirname(inside), uri));
}

/// [relative] below [root], where `..` stops at [root].
String _under(String root, String relative) {
  // Normalising as an absolute path drops any `..` that would climb above it.
  final clamped = p.posix.normalize('/$relative');
  return clamped == '/' ? root : '$root$clamped';
}

// The names a guard reads off a tree that is not resolved, where an import
// prefix, a class and a constructor are all plain names in a row. The
// banned-API guard and the focus-id guard share them.

/// The names in a chain of plain identifiers: `[ui, ImageFilter, blur]` for
/// `ui.ImageFilter.blur`. `null` when the chain holds anything else, such as a
/// call.
List<String>? identifierChain(Expression? expression) {
  if (expression is SimpleIdentifier) return [expression.name];
  if (expression is PrefixedIdentifier) {
    return [expression.prefix.name, expression.identifier.name];
  }
  if (expression is PropertyAccess) {
    final head = identifierChain(expression.target);
    return head == null ? null : [...head, expression.propertyName.name];
  }
  return null;
}

/// The names a call spells out, its target first, or `null` when the target
/// is not a chain of identifiers, as in `ScaffoldMessenger.of(c).showSnackBar`.
/// Unresolved, a constructor called with neither `new` nor `const` is a call:
/// `nf.FocusGroup.new(...)` gives `[nf, FocusGroup, new]`.
List<String>? callPath(MethodInvocation call) {
  final target = call.target;
  if (target == null) return [call.methodName.name];
  final head = identifierChain(target);
  return head == null ? null : [...head, call.methodName.name];
}

/// The names a `new` or `const` expression spells out: its import prefix, its
/// class and its constructor's name, each when it has one.
List<String> creationPath(InstanceCreationExpression creation) {
  final constructor = creation.constructorName;
  final type = constructor.type;
  return [
    ?type.importPrefix?.name.lexeme,
    type.name.lexeme,
    ?constructor.name?.name,
  ];
}
