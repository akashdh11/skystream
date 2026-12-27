// Plan 3T (Task 3T-6; Ruling 3T-12): carry 7, closed by design (TF§3.5; 1E
// Ruling 60). On a TV no page edits a field in place: a TV's field is
// read-only and asks an entry for its text, Search's field included, whose
// grid writes its controller; and the system keyboard opens only in
// `SystemImeEntry`'s overlay, on the root navigator over the shell. So the TV
// shell's `Scaffold` is never shortened for the keyboard
// (`resizeToAvoidBottomInset: false`), and nothing under the overlay is laid
// out again at each frame of it.
//
// A page that edited in place would need that resize back. So the guard
// fails, under lib/:
// - any `tvDirectEdit:` argument, whatever its value: a guard on the literal
//   `true` alone would miss `tvDirectEdit: isTv` (the pre-flight's M9). A
//   super parameter that forwards it, `super.tvDirectEdit`, counts too;
// - any `TvTextEntryScope`, named as a type, built, or torn off: a scope there
//   would change every TV field's entry below it. A field that wants the
//   grid opts in by its own parameter, `NfTextField(tvTextEntry: …)`, as 3S's
//   Explore search will (Ruling 3T-4).
// It also pins the shell's side: app_shell.dart passes
// `shortenForKeyboard: !formFactor.isTv`, and the shell's `Scaffold` takes it
// as its `resizeToAvoidBottomInset`.
//
// The rules read the syntax tree (support/dart_sources.dart), so a line
// break, a comment between the name and its value, or the code's formatting
// can neither hide a match nor fake one; a comment or a string that only
// mentions the names is no code. The files are the ones CodeScope gives under
// lib/ (tool/src/code_scope.dart), every hand-written file there. What the
// tree cannot see: a dot shorthand, `.new(…)`, whose class only its context
// names, which no file under lib/ writes for a scope.
import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';

/// The argument by which a TV's `NfTextField` is edited in place.
const _directEdit = 'tvDirectEdit';

/// The scope that hands the widgets below it another TV text entry.
const _scope = 'TvTextEntryScope';

/// The shell, which keeps its `Scaffold` whole on a TV.
const _shell = 'lib/app/shell/app_shell.dart';

/// What [file]'s code does that carry 7 rules out, each once, as
/// `<path>:<line>: <what>`, in source order: each `tvDirectEdit:` argument,
/// whatever its value, and each `super.tvDirectEdit` parameter; and each
/// place its code names `TvTextEntryScope`, as a type, a call or a tear-off.
List<String> _inPlaceEditsIn(SourceFile file) {
  final finder = _Finder(file);
  file.unit.accept(finder);
  return finder.found;
}

/// Walks a tree for what [_inPlaceEditsIn] reports.
class _Finder extends RecursiveAstVisitor<void> {
  _Finder(this.file);

  final SourceFile file;

  final found = <String>[];

  /// The offsets already reported: a name read both as a type and as an
  /// identifier counts once.
  final _seen = <int>{};

  void _note(AstNode node, String what) {
    if (!_seen.add(node.offset)) return;
    found.add('${file.path}:${file.lineOf(node.offset)}: $what');
  }

  // A comment names things and builds nothing: a doc's `[TvTextEntryScope]`
  // is no use of it.
  @override
  void visitComment(Comment node) {}

  @override
  void visitNamedArgument(NamedArgument node) {
    if (node.name.lexeme == _directEdit) {
      _note(node, '$_directEdit: ${node.argumentExpression.toSource()}');
    }
    super.visitNamedArgument(node);
  }

  @override
  void visitSuperFormalParameter(SuperFormalParameter node) {
    if (node.name.lexeme == _directEdit) _note(node, 'super.$_directEdit');
    super.visitSuperFormalParameter(node);
  }

  @override
  void visitNamedType(NamedType node) {
    if (node.name.lexeme == _scope) _note(node, _scope);
    super.visitNamedType(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == _scope) _note(node, _scope);
    super.visitSimpleIdentifier(node);
  }
}

/// What the guard finds in [code], a fragment parsed as a file under lib/.
List<String> _inFragment(String code) =>
    _inPlaceEditsIn(parseSource('lib/fragment.dart', code));

/// Every [NamedArgument] named [name] in [file], in source order.
List<NamedArgument> _argumentsNamed(SourceFile file, String name) {
  final arguments = <NamedArgument>[];
  file.unit.accept(_Arguments(name, arguments));
  return arguments;
}

class _Arguments extends RecursiveAstVisitor<void> {
  _Arguments(this.name, this.arguments);

  final String name;
  final List<NamedArgument> arguments;

  @override
  void visitNamedArgument(NamedArgument node) {
    if (node.name.lexeme == name) arguments.add(node);
    super.visitNamedArgument(node);
  }
}

void main() {
  test('no file under lib/ passes a tvDirectEdit: argument, whatever its '
      'value, or builds a TvTextEntryScope', () {
    final files = [
      for (final path in CodeScope(Directory.current).dartFiles())
        if (path.startsWith('lib/')) path,
    ];
    expect(files, contains(_shell), reason: 'the guard reads lib/');
    expect(
      files,
      contains('lib/features/search/presentation/search_screen.dart'),
    );
    expect([
      for (final file in loadSources(files)) ..._inPlaceEditsIn(file),
    ], isEmpty);

    // The matcher, on the two values carry 7 names: the literal, and the one
    // a guard on the literal would miss.
    expect(
      _inFragment('final f = NfTextField(controller: c, tvDirectEdit: true);'),
      ['lib/fragment.dart:1: tvDirectEdit: true'],
    );
    expect(
      _inFragment('final f = NfTextField(controller: c, tvDirectEdit: isTv);'),
      ['lib/fragment.dart:1: tvDirectEdit: isTv'],
    );
    // Whatever its value, and however it is written: a line break after the
    // colon, a comment between, behind an import prefix, through a
    // constructor's `const`, or forwarded by a super parameter.
    for (final (form, code) in [
      ('false', 'final f = NfTextField(tvDirectEdit: false);'),
      (
        'a line break',
        'final f = NfTextField(\n  tvDirectEdit:\n      true,\n);',
      ),
      ('a comment', 'final f = NfTextField(tvDirectEdit: /* TV */ isTv);'),
      ('a prefix', 'final f = nf.NfTextField(tvDirectEdit: device.isTv);'),
      ('const', 'const f = NfTextField(tvDirectEdit: kTv);'),
      ('any call', 'void f() => build(tvDirectEdit: true);'),
      (
        'a super parameter',
        'class F extends NfTextField {\n'
            '  const F({required super.controller, super.tvDirectEdit});\n'
            '}',
      ),
    ]) {
      expect(_inFragment(code), hasLength(1), reason: form);
    }
    // A scope, however it is built or named.
    for (final (form, code) in [
      ('a call', 'Widget f(Widget c) => TvTextEntryScope(entry: e, child: c);'),
      ('const', 'const w = TvTextEntryScope(entry: e, child: c);'),
      ('new', 'final w = new TvTextEntryScope(entry: e, child: c);'),
      ('a prefix', 'final w = nf.TvTextEntryScope(entry: e, child: c);'),
      ('a tear-off', 'final make = TvTextEntryScope.new;'),
      ('a type', 'TvTextEntryScope? scope;'),
    ]) {
      expect(_inFragment(code), hasLength(1), reason: form);
    }
    // A comment or a string that only mentions them is no code.
    expect(
      _inFragment(
        '/// Not a [TvTextEntryScope], nor `tvDirectEdit: true`.\n'
        '// NfTextField(tvDirectEdit: isTv)\n'
        "final s = 'tvDirectEdit: true, TvTextEntryScope(child: c)';\n"
        'final f = NfTextField(tvTextEntry: entry);',
      ),
      isEmpty,
    );
  });

  test("the TV shell's Scaffold is not shortened for the keyboard: "
      'app_shell.dart keeps shortenForKeyboard: !formFactor.isTv', () {
    final [shell] = loadSources([_shell]);
    final passed = _argumentsNamed(shell, 'shortenForKeyboard');
    expect(passed, hasLength(1), reason: 'one shortenForKeyboard: argument');
    final value = passed.single.argumentExpression;
    expect(
      value,
      isA<PrefixExpression>()
          .having((not) => not.operator.lexeme, 'operator', '!')
          .having(
            (not) => not.operand.toSource(),
            'operand',
            'formFactor.isTv',
          ),
    );
    // The value is what the shell's Scaffold takes as its resize.
    final resize = _argumentsNamed(shell, 'resizeToAvoidBottomInset');
    expect(resize, hasLength(1));
    expect(resize.single.argumentExpression.toSource(), 'shortenForKeyboard');
    final scaffold = resize.single.parent?.parent;
    expect(
      switch (scaffold) {
        final MethodInvocation call => callPath(call),
        final InstanceCreationExpression creation => creationPath(creation),
        _ => null,
      },
      ['Scaffold'],
    );
  });
}
