// A held activation key fires once (plan 1D, Ruling 13).
//
// The framework's shortcuts activate on a key going down and again on every
// repeat of it. A remote's OK held to open options would then go on to activate
// whatever takes focus next, a menu item or a dialog's button, through the
// repeats that follow. So new code never writes an activator for Select, Enter,
// numpad Enter, Space or the game button A that repeats: it passes
// `includeRepeats: false`, or takes its shortcuts from `nfAppShortcuts()`,
// which does so for the app's own.
//
// The files are the shipping new code CodeScope.newAppCodeFiles() gives: the
// Dart files under lib/ and under the lib/ of the runtime packages, minus the
// v2 files of legacy_paths.txt, minus generated files. Tests and test support
// are outside it. The rule reads the syntax tree (plan 3C, Ruling 3C-15), so a
// line break or a call among the arguments hides nothing.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart'
    show
        Argument,
        ArgumentList,
        AstNode,
        BooleanLiteral,
        DotShorthandPropertyAccess,
        InstanceCreationExpression,
        MethodInvocation,
        NamedArgument,
        PrefixedIdentifier,
        PropertyAccess,
        SimpleIdentifier;
import 'package:analyzer/dart/ast/visitor.dart' show RecursiveAstVisitor;
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart' show SourceFile, parseSource;
import 'support/layering_rules.dart' show Violation;

/// The activation keys, by the name of their `LogicalKeyboardKey` constant.
const _activationKeys = {
  'select',
  'enter',
  'numpadEnter',
  'space',
  'gameButtonA',
};

/// What makes an activator fire once.
const _once = 'includeRepeats: false';

/// The findings of the rule in the source text [source] of the file at the repo
/// path [path], in source order.
///
/// It parses the file and reads each `SingleActivator(…)`, which the parser
/// takes for a call, and each `const` or `new SingleActivator(…)`, an instance
/// creation. One whose trigger, its first positional argument, is an
/// activation key is a finding unless a named argument `includeRepeats` is the
/// literal `false`. The trigger is read as `LogicalKeyboardKey.enter`, the same
/// behind an import prefix, or the dot shorthand `.enter`, whose type is the
/// trigger's (Ruling 3C-41). A comment is not in the tree.
List<Violation> scanSource(String path, String source) {
  final scan = _ActivatorScan(parseSource(path, source));
  scan.file.unit.accept(scan);
  return scan.found;
}

/// One pass over a file's syntax tree, collecting [found].
class _ActivatorScan extends RecursiveAstVisitor<void> {
  _ActivatorScan(this.file);

  final SourceFile file;

  final found = <Violation>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'SingleActivator') {
      _read(node, node.argumentList);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.type.name.lexeme == 'SingleActivator') {
      _read(node, node.argumentList);
    }
    super.visitInstanceCreationExpression(node);
  }

  void _read(AstNode activator, ArgumentList arguments) {
    final trigger = arguments.arguments
        .where((argument) => argument is! NamedArgument)
        .firstOrNull;
    final key = switch (trigger) {
      // LogicalKeyboardKey.enter
      PrefixedIdentifier(
        prefix: SimpleIdentifier(name: 'LogicalKeyboardKey'),
        identifier: SimpleIdentifier(:final name),
      ) =>
        name,
      // services.LogicalKeyboardKey.enter, behind an import prefix
      PropertyAccess(
        target: PrefixedIdentifier(
          identifier: SimpleIdentifier(name: 'LogicalKeyboardKey'),
        ),
        propertyName: SimpleIdentifier(:final name),
      ) =>
        name,
      // .enter, a dot shorthand
      DotShorthandPropertyAccess(propertyName: SimpleIdentifier(:final name)) =>
        name,
      _ => null,
    };
    if (!_activationKeys.contains(key) || arguments.arguments.any(_firesOnce)) {
      return;
    }
    found.add(
      Violation(
        rule: 'activation-repeats',
        path: file.path,
        line: file.lineOf(activator.offset),
        detail:
            'an activator for $key repeats, so a held key would activate '
            'again and again; pass `$_once`, or take the app shortcuts from '
            'nfAppShortcuts()',
      ),
    );
  }
}

/// Whether [argument] is `includeRepeats: false`, the literal.
bool _firesOnce(Argument argument) =>
    argument is NamedArgument &&
    argument.name.lexeme == 'includeRepeats' &&
    switch (argument.argumentExpression) {
      BooleanLiteral(value: false) => true,
      _ => false,
    };

/// The files the scan reads: the shipping new code, as the other guards read it.
List<String> newCodePaths() =>
    CodeScope(Directory.current).newAppCodeFiles().toList();

/// The findings of the rule in every file of [newCodePaths].
List<Violation> scanNewCode() => [
  for (final path in newCodePaths())
    ...scanSource(path, File(path).readAsStringSync()),
];

const _file = 'packages/nightfall/lib/src/x.dart';

// The table is data, one case to a line. `dart format` would break every case
// into several lines.
// dart format off

/// The cases of the rule: the code of a file, a whole compilation unit, how
/// many findings the scan gives, and the form, which names the test.
final _cases = <(String code, int hits, String form)>[
  // An activation key that repeats
  ('final x = SingleActivator(LogicalKeyboardKey.enter);', 1, 'Enter'),
  ('final m = {SingleActivator(LogicalKeyboardKey.select): ActivateIntent()};', 1, 'Select, as a map entry'),
  ('final x = SingleActivator(LogicalKeyboardKey.numpadEnter);', 1, 'numpad Enter'),
  ('final x = SingleActivator(LogicalKeyboardKey.space);', 1, 'Space'),
  ('final x = SingleActivator(LogicalKeyboardKey.gameButtonA);', 1, 'the game button A'),
  ('final x = SingleActivator(LogicalKeyboardKey.enter, includeRepeats: true);', 1, 'repeats said out loud'),
  ('final x = SingleActivator(LogicalKeyboardKey.enter, includeRepeats: kNo);', 1, 'not literally false'),
  ('final x = SingleActivator(LogicalKeyboardKey.enter, shift: true);', 1, 'with a modifier'),
  ('final x = SingleActivator(control: true, LogicalKeyboardKey.enter);', 1, 'the key after a named argument'),
  ('final x = SingleActivator(.enter);', 1, 'a dot shorthand'),
  ('final x = SingleActivator(services.LogicalKeyboardKey.enter);', 1, 'the key behind an import prefix'),
  ('final x = SingleActivator(\n  LogicalKeyboardKey.space,\n  control: true,\n);', 1, 'over lines'),
  ('final x = SingleActivator(\n    LogicalKeyboardKey.select,\n  );', 1, 'a line break after the parenthesis'),
  ('final x = const SingleActivator(LogicalKeyboardKey.space);', 1, 'the InstanceCreationExpression shape'),
  ('final m = {\n  SingleActivator(LogicalKeyboardKey.enter): A(),\n  SingleActivator(LogicalKeyboardKey.space): B(),\n};', 2, 'two of them'),
  ('final m = {\n  SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false): A(),\n  SingleActivator(LogicalKeyboardKey.space): B(),\n};', 1, 'one that repeats beside one that does not'),

  // Fires once
  ('final x = SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false);', 0, 'Enter, once'),
  ('final m = {SingleActivator(LogicalKeyboardKey.select, includeRepeats: false): ActivateIntent()};', 0, 'Select, once, as a map entry'),
  ('final x = SingleActivator(\n  LogicalKeyboardKey.space,\n  control: true,\n  includeRepeats: false,\n);', 0, 'once, over lines'),
  ('final x = SingleActivator(LogicalKeyboardKey.gameButtonA, numLock: LockState.locked, includeRepeats: false);', 0, 'once, after other arguments'),
  ('final x = SingleActivator(LogicalKeyboardKey.enter, control: f(x), includeRepeats: false);', 0, 'a nested parenthesis'),

  // Not an activation key, or not this activator
  ('// SingleActivator(LogicalKeyboardKey.enter)', 0, 'in a comment, which the tree leaves out'),
  ('final x = SingleActivator(LogicalKeyboardKey.tab);', 0, 'Tab'),
  ('final x = SingleActivator(LogicalKeyboardKey.arrowDown, control: true);', 0, 'an arrow'),
  ('final x = SingleActivator(LogicalKeyboardKey.escape);', 0, 'Escape'),
  ('final x = SingleActivator(LogicalKeyboardKey.keyK);', 0, 'a letter'),
  ('final x = SingleActivator(LogicalKeyboardKey.enterX);', 0, 'a name that only starts like Enter'),
  ('final x = SingleActivator(.escape);', 0, 'a dot shorthand for another key'),
  ('final x = SingleActivator(services.LogicalKeyboardKey.tab);', 0, 'another key behind an import prefix'),
  ('final x = SingleActivator(trigger);', 0, 'a trigger in a variable'),
  ("final x = CharacterActivator(' ');", 0, 'a character activator'),
  ('final x = LogicalKeySet(LogicalKeyboardKey.enter);', 0, 'a key set'),
  ('final shortcuts = nfAppShortcuts();', 0, 'the app shortcuts'),
  ('final k = LogicalKeyboardKey.enter;', 0, 'the key on its own'),
];

// dart format on

void main() {
  test('activation shortcuts in new code never repeat', () {
    final offenders = scanNewCode();
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('the scan reads the shipping code of the app and its packages', () {
    final scanned = newCodePaths();
    for (final folder in [
      'lib/',
      'packages/nightfall/lib/',
      'packages/sky_core/lib/',
      'packages/sky_data/lib/',
    ]) {
      expect(
        scanned.any((path) => path.startsWith(folder)),
        isTrue,
        reason: 'no file under $folder is scanned',
      );
    }
    // Where activators are written is read: the file of nfAppShortcuts itself.
    expect(
      scanned,
      contains('packages/nightfall/lib/src/input/activation_keys.dart'),
    );
    // The generated files and every test folder are not shipping code. The v2
    // files are the next test's.
    expect(scanned.where(CodeScope.isGenerated), isEmpty);
    expect(
      scanned.where(
        (path) =>
            path.startsWith('test/') ||
            path.startsWith('integration_test/') ||
            path.startsWith('packages/sky_test/') ||
            path.contains('/test/'),
      ),
      isEmpty,
    );
  });

  test('no path of legacy_paths.txt that exists on disk is scanned', () {
    // The v2 files are legacy, so they are not read, however many of them are
    // still listed and on disk (plan 3C, Ruling 3C-15).
    final scanned = newCodePaths().toSet();
    final onDisk = CodeScope(Directory.current).legacyPaths
        .where((path) => File(path).existsSync());
    expect(onDisk.where(scanned.contains), isEmpty);
  });

  test('the scanner catches a planted offender', () {
    final found = scanSource(
      _file,
      'final a = 1;\nconst b = SingleActivator(LogicalKeyboardKey.enter);\n',
    );
    expect(found.map((v) => v.rule), ['activation-repeats']);
    expect(found.single.path, _file);
    expect(found.single.line, 2);
    expect(found.single.detail, contains('enter'));
    expect(found.single.detail, contains('includeRepeats: false'));
    expect(found.single.detail, contains('nfAppShortcuts()'));
    expect(
      found.single.toString(),
      startsWith('activation-repeats $_file:2  '),
    );
  });

  group('the rule', () {
    for (final (code, hits, form) in _cases) {
      test(
        '$hits, $form',
        () => expect(scanSource(_file, code), hasLength(hits), reason: code),
      );
    }
  });
}
