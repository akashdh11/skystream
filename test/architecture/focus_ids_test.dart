// The focus ids keep one convention (plan 3B, Ruling 3B-19). Phase 1's
// Integration Minor 8 asked for one rule (HO1:151), and this guard keeps it.
//
// An id is lowercase letters and digits in words joined by hyphens, in levels
// joined by dots. The app names its groups and stops in kebab-case (`grid`,
// `grid-back`); a part added to a caller's id follows a dot (`grid.12`,
// `perf-rail.end`); the kit's own ids are dotted levels (`shell.rail`,
// `rail.home`, `menu.0`). The one exception is the kit's `'<id>.viewAll'`,
// camel-cased by Phase 1's kit contract, which a rename would change (Ruling
// 3B-33, M17). So the guard reads the app's lib/ alone, never the kit's: the
// files of shipping new code that CodeScope.newAppCodeFiles() gives, as the
// other guards read it, that are under lib/. The shell's `shell-rail` round
// the kit's `shell.rail` is two groups by design, each named in its owner's
// convention, as the shell's focus paragraph says.
//
// What it reads, from the syntax tree, so a comment or a string that only
// mentions an id is none:
// - every argument named `stopId:`, `backStopId:` or `selectedStopId:`, of any
//   call, and `id:` of the kit's classes whose id is, starts or ends a focus
//   id: Ruling 3B-19's `FocusGroup`, `NfRail`, `NfPosterGrid`, `NfTabs` and
//   `NfHero`, and Ruling 3B-57's `FocusStop`, `NfTab`, `NfNavItem`,
//   `NfHeroAction` and `NfHeroQueue`, behind an import prefix or not, with
//   `const`, `new` or a named constructor;
// - every argument of the app's `GridPageIds`, which holds the ids a page gives
//   the grid it shows, and hands them on under names of its own (plan 3S, Task
//   3S-11);
// - in such an argument, every string literal, raw or multi-line, and adjacent
//   strings joined into one: the argument itself, the branches of a `?:`, the
//   sides of a `??`, the arms of a switch expression, what is inside
//   parentheses, and the literal of a top-level `const` or `final` of the same
//   file that the argument names, judged where it is declared. The tree is
//   not resolved, so the name is not followed where a member of a class round
//   it, or a parameter round it, declares the same name (Ruling 3B-57, M3). A
//   primary constructor's parameters count as members: an extension type's
//   representation field, and a class's declaring parameter (Ruling 3B-59,
//   N1). A local variable that does is not looked for, nor a catch clause's
//   parameter, and the constant is read in its place; the lints keep a
//   private name, as the constants have, off a local;
// - an interpolation as one word, `$`, so that the literal parts around it
//   must make an id with it: `'grid.$index'` reads as `grid.$`, and
//   `'$stop.more'` as `$.more`. A literal part before an interpolation may
//   end anywhere, as `'search-$id'` and `'tab$i'` do, but one after it
//   begins with a dot (Ruling 3G-3), which `'$group-line'` and `'${group}x'`
//   do not. A literal part that holds a capital, an underscore or a space
//   does not fit, and nor does one that leaves a level empty, as `'$stop.'`
//   does.
//
// So the clause "a part added to a caller's id follows a dot" is enforced
// where the caller's id is an interpolation. A literal before an
// interpolation is not judged by it: the tree cannot tell `'grid-$index'`, a
// part added to `grid`, from `'search-$id'`, one level named after a
// provider. Plan 3G dotted the seven 2J ids that joined a part with a hyphen
// (Rulings 3B-56 and 3G-3): Search's sections', in
// `search_section_view.dart`, which the guard reads, and those of Phase 2's
// sources panel, which plan 4A replaced. A case of its own keeps their old
// forms out of the string literals of test/ and integration_test/, the two
// device suites among them.
//
// What it does not see: an id that a call returns (`_stopOf(n.id)`), one held
// in a local variable, a parameter, a field or a class's constant, one from
// another file, a string joined with `+`, an `id:` passed to a dot shorthand,
// whose class only the context names, or to `super(id: ...)` in a subclass of
// one of the classes above, an id passed under another argument's name, and
// what an interpolation holds when the app runs, such as a provider's own id.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// The arguments of any call that name a stop.
const _stopArguments = {'stopId', 'backStopId', 'selectedStopId'};

/// The kit's classes whose `id:` is, starts or ends a focus id.
/// - Ruling 3B-19's five: `FocusGroup`, the kit's group, and `NfRail`,
///   `NfPosterGrid`, `NfTabs` and `NfHero`, groups of their own whose id
///   starts their stops' ids.
/// - Ruling 3B-57's five: `FocusStop`, whose id is the stop's; `NfTab`, the end
///   of its stop's id, `'<tabs id>.<id>'`; `NfNavItem`, the end of
///   `nav.<id>` and `rail.<id>`; `NfHeroAction`, the end of
///   `'<hero id>.<id>'`; and `NfHeroQueue`, the start of its thumbnails'
///   stops.
const _idOwners = {
  'FocusGroup',
  'NfRail',
  'NfPosterGrid',
  'NfTabs',
  'NfHero',
  'FocusStop',
  'NfTab',
  'NfNavItem',
  'NfHeroAction',
  'NfHeroQueue',
};

/// The app's classes that hold ids for another widget to use, each argument
/// one: `GridPageIds`, the ids a page gives its grid (`GridPageBody`).
const _idHolders = {'GridPageIds'};

/// One word of an id: lowercase letters and digits.
const _word = '[a-z0-9]+';

/// What an interpolation reads as: `$`, as Dart writes one ([_readingOf]).
const _interpolation = r'$';

/// [_interpolation] in a pattern.
final _anInterpolation = RegExp.escape(_interpolation);

/// The last word of a level: a word that interpolations may end, as in
/// `'tab$i'`, or interpolations alone, as in `'search-$id'`. So only a dot,
/// which starts the next level, or the id's end follows an interpolation
/// (Ruling 3G-3).
final _lastWord = '(?:$_word$_anInterpolation*|$_anInterpolation+)';

/// One level of an id: words joined by hyphens.
final _level = '(?:$_word-)*$_lastWord';

/// The convention: levels joined by dots.
final _convention = RegExp('^$_level(?:\\.$_level)*\$');

/// The convention, as a finding says it.
const _conventionText =
    'lowercase letters and digits in words joined by hyphens, in levels '
    'joined by dots, with each literal part after an interpolation beginning '
    'with a dot (Rulings 3B-19 and 3G-3)';

/// The kit's rail, which names the heading that opens it `'<id>.viewAll'`.
const _kitRail = 'packages/nightfall/lib/src/kit/cards/nf_rail.dart';

/// The files the guard reads in the repository [scope] covers: the shipping
/// new code under the app's lib/, and none of the members' lib/ folders, the
/// kit's included.
Iterable<String> _filesRead(CodeScope scope) =>
    scope.newAppCodeFiles().where((path) => path.startsWith('lib/'));

/// One string literal the guard read as an id.
final class _Read {
  _Read(this.argument, this.literal, this.constant);

  /// The argument that passes it: `stopId`, `backStopId`, `selectedStopId`,
  /// `id`, or one of an id holder's ([_idHolders]).
  final String argument;

  final StringLiteral literal;

  /// The name of the constant the argument passes it through, or null when
  /// the argument holds it.
  final String? constant;

  /// The literal as read: its text, with adjacent strings joined and each
  /// interpolation one word.
  String get reading => _readingOf(literal);

  bool get fits => _convention.hasMatch(reading);

  /// How the finding names it: as written, after its constant's name.
  String get written {
    final source = literal.toSource();
    final name = constant;
    return name == null ? source : '$name, $source,';
  }
}

/// [literal]'s text, adjacent strings joined into one and each interpolation
/// read as one word ([_interpolation]).
String _readingOf(StringLiteral literal) => switch (literal) {
  SimpleStringLiteral(:final value) => _textOf(value),
  StringInterpolation(:final elements) => [
    for (final element in elements)
      switch (element) {
        InterpolationString(:final value) => _textOf(value),
        InterpolationExpression() => _interpolation,
      },
  ].join(),
  AdjacentStrings(:final strings) => strings.map(_readingOf).join(),
};

/// A literal part's text as read: its own `$`, from a raw string or an
/// escape, reads as a space, which no id holds, so that only an
/// interpolation reads as [_interpolation].
String _textOf(String value) => value.replaceAll(_interpolation, ' ');

/// Every literal [file] passes as a focus id, in source order of the
/// arguments: one read for each argument that passes it.
List<_Read> _readsIn(SourceFile file) {
  final reader = _Reader(file);
  file.unit.accept(reader);
  return reader.reads;
}

/// The literals [file] passes as focus ids that do not fit the convention,
/// each once, at its own line, in source order.
List<Violation> _violationsIn(SourceFile file) {
  final seen = <int>{};
  final found = [
    for (final read in _readsIn(file))
      if (!read.fits && seen.add(read.literal.offset)) read,
  ]..sort((a, b) => a.literal.offset.compareTo(b.literal.offset));
  return [
    for (final read in found)
      Violation(
        rule: 'focus-id',
        path: file.path,
        line: file.lineOf(read.literal.offset),
        detail: '${read.argument}: ${read.written} is not $_conventionText',
      ),
  ];
}

class _Reader extends RecursiveAstVisitor<void> {
  _Reader(SourceFile file)
    : _constants = {
        for (final declaration
            in file.unit.declarations.whereType<TopLevelVariableDeclaration>())
          if (declaration.variables.isConst || declaration.variables.isFinal)
            for (final variable in declaration.variables.variables)
              if (variable.initializer case final StringLiteral literal)
                variable.name.lexeme: literal,
      };

  /// The file's top-level `const` and `final` variables whose value is a
  /// string literal, by name.
  final Map<String, StringLiteral> _constants;

  final reads = <_Read>[];

  @override
  void visitNamedArgument(NamedArgument node) {
    final name = node.name.lexeme;
    if (_stopArguments.contains(name) ||
        (name == 'id' && _passedToOneOf(_idOwners, node)) ||
        _passedToOneOf(_idHolders, node)) {
      for (final (literal, constant) in _literalsOf(node.argumentExpression)) {
        reads.add(_Read(name, literal, constant));
      }
    }
    super.visitNamedArgument(node);
  }

  /// The literals [expression] passes, each with the name of the constant it
  /// comes through, or null.
  Iterable<(StringLiteral, String?)> _literalsOf(Expression expression) sync* {
    switch (expression) {
      case StringLiteral():
        yield (expression, null);
      case ParenthesizedExpression(expression: final inner):
        yield* _literalsOf(inner);
      case ConditionalExpression(:final thenExpression, :final elseExpression):
        yield* _literalsOf(thenExpression);
        yield* _literalsOf(elseExpression);
      case BinaryExpression(
            :final operator,
            :final leftOperand,
            :final rightOperand,
          )
          when operator.lexeme == '??':
        yield* _literalsOf(leftOperand);
        yield* _literalsOf(rightOperand);
      case SwitchExpression(:final cases):
        for (final arm in cases) {
          yield* _literalsOf(arm.expression);
        }
      case SimpleIdentifier(:final name)
          when _constants.containsKey(name) && !_shadowed(expression, name):
        yield (_constants[name]!, name);
      default:
      // A call, a field, a parameter or a local: out of the guard's sight.
    }
  }

  /// Whether something declared nearer than the file's top level takes
  /// [name] where [at] reads it: a member of a class, a mixin, an enum, an
  /// extension or an extension type round it, or a parameter of a function, a
  /// method or a constructor round it (Ruling 3B-57, M3). A primary
  /// constructor's parameters are members of its class: an extension type's
  /// representation field, and a class's declaring parameter (Ruling 3B-59,
  /// N1). A local variable is not looked for. An inherited member never takes
  /// the name: Dart finds a top-level declaration before it.
  static bool _shadowed(AstNode at, String name) {
    for (var node = at.parent; node != null; node = node.parent) {
      final declared = switch (node) {
        ClassDeclaration(:final body, :final namePart) ||
        ExtensionTypeDeclaration(
          :final body,
          :final namePart,
        ) => {..._memberNames(body.members), ..._primaryNames(namePart)},
        MixinDeclaration(:final body) ||
        ExtensionDeclaration(:final body) => _memberNames(body.members),
        EnumDeclaration(:final body) => _memberNames(body.members),
        FunctionExpression(:final parameters) ||
        MethodDeclaration(:final parameters) => _parameterNames(parameters),
        ConstructorDeclaration(:final parameters) => _parameterNames(
          parameters,
        ),
        _ => const <String>{},
      };
      if (declared.contains(name)) return true;
    }
    return false;
  }

  /// The names [members] declare: their fields', methods', getters' and
  /// setters'.
  static Set<String> _memberNames(Iterable<ClassMember> members) => {
    for (final member in members)
      if (member is FieldDeclaration)
        for (final variable in member.fields.variables) variable.name.lexeme
      else if (member is MethodDeclaration)
        member.name.lexeme,
  };

  /// The names of the parameters of [namePart] when it is a primary
  /// constructor, the members it declares: an extension type's representation
  /// field, or a class's declaring parameters. A class named with no primary
  /// constructor declares none here.
  static Set<String> _primaryNames(ClassNamePart namePart) =>
      switch (namePart) {
        PrimaryConstructorDeclaration(:final formalParameters) =>
          _parameterNames(formalParameters),
        _ => const <String>{},
      };

  /// The names of the parameters in [parameters].
  static Set<String> _parameterNames(FormalParameterList? parameters) => {
    for (final parameter in parameters?.parameters ?? <FormalParameter>[])
      ?parameter.name?.lexeme,
  };

  /// Whether [argument] is passed to one of [classes]: as the last name the
  /// call spells out, `FocusGroup(...)` or `nf.FocusGroup(...)`, or the one
  /// before it, for a named constructor, `.new` included. A dot shorthand
  /// spells out no class, and nor does `super(...)`.
  static bool _passedToOneOf(Set<String> classes, NamedArgument argument) {
    final names = switch (argument.parent?.parent) {
      final MethodInvocation call => callPath(call) ?? const <String>[],
      final InstanceCreationExpression creation => creationPath(creation),
      _ => const <String>[],
    };
    return names.isNotEmpty &&
        (classes.contains(names.last) ||
            (names.length > 1 && classes.contains(names[names.length - 2])));
  }
}

/// The tests and device suites whose literals the old-form case reads: the
/// new code under test/ and integration_test/, as the other guards read it,
/// so no v2 file.
Iterable<String> _suitesRead(CodeScope scope) => scope.newCodeFiles().where(
  (path) => path.startsWith('test/') || path.startsWith('integration_test/'),
);

/// The old forms of the ids that Ruling 3G-3 dotted, at the start of a
/// literal as read ([_readingOf]):
/// - Search's: `search-`, an interpolation, then a hyphen, as in
///   `'search-$id-$index'`; and Nuvio's section's fixed id written out, then
///   a hyphen, as in `'search-nuvio:tmdb-0'` (Ruling 3G-35), which nothing
///   legal follows with a hyphen. Another provider's id written out is out
///   of its sight: a provider's own id may end in a hyphen and a number;
/// - the sources panel's (Ruling 3G-34): `sources-`, a word or an
///   interpolation and a hyphen, then a digit, an interpolation, `retry`,
///   `line` or the literal's end, as in `'sources-provider-0'`,
///   `'sources-nuvio-retry'`, `'sources-$group-$index'` and the prefix
///   `'sources-nuvio-'`. The panel's own prefix, `'sources-'`, is none.
final _oldForms = [
  RegExp('^search-$_anInterpolation+-'),
  RegExp('^search-nuvio:tmdb-'),
  RegExp(
    '^sources-(?:$_word|$_anInterpolation+)-'
    '(?:[0-9]|$_anInterpolation|retry|line|\$)',
  ),
];

/// The string literals of [file] that hold an old form ([_oldForms]), each
/// at its own line, in source order. Every literal is read, wherever it is,
/// since a test hands an id to finders and helpers of every kind; adjacent
/// strings are one literal.
List<Violation> _oldFormsIn(SourceFile file) {
  final literals = <StringLiteral>[];
  file.unit.accept(_Literals(literals));
  return [
    for (final literal in literals)
      if (_oldForms.any((form) => form.hasMatch(_readingOf(literal))))
        Violation(
          rule: 'focus-id',
          path: file.path,
          line: file.lineOf(literal.offset),
          detail:
              '${literal.toSource()} is an old form of an id that Ruling '
              '3G-3 dotted',
        ),
  ];
}

/// Collects every string literal of a tree into [literals], adjacent strings
/// as one, in source order.
class _Literals extends RecursiveAstVisitor<void> {
  _Literals(this.literals);

  final List<StringLiteral> literals;

  @override
  void visitAdjacentStrings(AdjacentStrings node) {
    literals.add(node);
    super.visitAdjacentStrings(node);
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (node.parent is! AdjacentStrings) literals.add(node);
    super.visitSimpleStringLiteral(node);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    if (node.parent is! AdjacentStrings) literals.add(node);
    super.visitStringInterpolation(node);
  }
}

/// The forms of an `id:` of [owner], each passing `'Bad'`: plain, `const`,
/// `new`, behind an import prefix, and through its `.new` constructor.
List<(String form, String code)> _idForms(String owner) => [
  ('id of $owner', "final w = $owner(id: 'Bad');"),
  ('id of a const $owner', "final w = const $owner(id: 'Bad');"),
  ('id of a new $owner', "final w = new $owner(id: 'Bad');"),
  ('id of a prefixed $owner', "final w = nf.$owner(id: 'Bad');"),
  ('id of $owner.new', "final w = $owner.new(id: 'Bad');"),
  ('id of a prefixed $owner.new', "final w = nf.$owner.new(id: 'Bad');"),
  (
    'id of a const prefixed $owner.new',
    "final w = const nf.$owner.new(id: 'Bad');",
  ),
];

/// Checks that the guard gives one finding for each of [forms], naming its
/// id, `'Bad'`.
void _expectEachRead(List<(String form, String code)> forms) {
  for (final (form, code) in forms) {
    final found = _violationsIn(parseSource(_screen, code));
    expect(found, hasLength(1), reason: form);
    expect(found.single.detail, contains("'Bad'"), reason: form);
  }
}

// The cases below. A screen's path; the guard reads every path it is given.
const _screen = 'lib/features/home/presentation/a.dart';

/// A screen whose button passes [id], Dart source, as its stop.
String _stop(String id) => 'Widget f() => NfButton(label: l, stopId: $id);';

// A device suite's path, for the old-form case's own cases.
const _suite = 'integration_test/a/a_test.dart';

/// A suite that hands [literal], Dart source, to a finder of its stops.
String _suiteWith(String literal) => 'Finder f() => _stops($literal);';

// The table is data, one case to a line. `dart format` would break every case
// into five lines.
// dart format off

/// The forms of an id: the code of a file, how many findings the guard gives,
/// and the form, which names the test.
final _cases = <(String code, int hits, String form)>[
  // What fits.
  (_stop("'grid-back'"), 0, 'words joined by hyphens'),
  (_stop("'grid'"), 0, 'one word'),
  (_stop("'grid.12'"), 0, 'a part added after a dot'),
  (_stop("'perf-rail.end'"), 0, 'a kebab-case level, then a dotted one'),
  (_stop("'nf.hero.slot.0'"), 0, "the kit's dotted levels"),
  (_stop("'cs.page-dialog.ok'"), 0, "CloudStream's dialog, renamed"),
  (_stop('"grid-back"'), 0, 'in double quotes'),
  (_stop("r'grid-back'"), 0, 'a raw string'),
  (_stop("'''grid-back'''"), 0, 'a multi-line string'),
  (_stop("'grid' '-back'"), 0, 'adjacent strings, joined'),
  (_stop(r"'grid.$index'"), 0, 'a literal part that ends at a dot'),
  (_stop(r"'$stop.more'"), 0, 'a literal part that begins at a dot'),
  (_stop(r"'cs.group.${n.id}'"), 0, 'two levels, then an interpolation'),
  (_stop(r"'${_stopOf(n.id)}.less'"), 0, 'a call in the interpolation'),
  (_stop(r"'$a.$b'"), 0, 'one dot between two interpolations'),
  (_stop(r"'grid.' '$i'"), 0, 'adjacent strings with an interpolation'),
  (_stop("c ? 'grid-back' : 'grid-retry'"), 0, 'both branches of a ?:'),
  (_stop("s ?? 'grid-back'"), 0, 'the side of a ??'),
  (_stop("switch (k) { 0 => 'grid-back', _ => 'grid-retry' }"), 0, 'the arms of a switch expression'),
  (_stop("('grid-back')"), 0, 'in parentheses'),
  ("const String _back = 'grid-back';\n${_stop('_back')}", 0, 'a constant of the file'),

  // What does not fit.
  (_stop("'cs.pageDialog.ok'"), 1, "a camel-cased level, CloudStream's old dialog"),
  (_stop("'gridBack'"), 1, 'a camel-cased id'),
  (_stop("'Grid'"), 1, 'a capital'),
  (_stop("'grid_back'"), 1, 'an underscore'),
  (_stop("'grid back'"), 1, 'a space'),
  (_stop("'grid-'"), 1, 'a hyphen at the end'),
  (_stop("'-grid'"), 1, 'a hyphen at the start'),
  (_stop("'grid.'"), 1, 'a dot at the end'),
  (_stop("'.grid'"), 1, 'a dot at the start'),
  (_stop("'grid..back'"), 1, 'an empty level'),
  (_stop("'grid--back'"), 1, 'an empty word'),
  (_stop("''"), 1, 'nothing at all'),
  (_stop("'grid/back'"), 1, 'another sign'),
  (_stop("'grïd'"), 1, 'a letter outside a to z'),
  (_stop(r"'Grid.$i'"), 1, "a capital in an interpolation's literal part"),
  (_stop(r"'$id.viewAll'"), 1, "the kit's camel-cased View all, in the app"),
  (_stop(r"'grid_$i'"), 1, "an underscore in an interpolation's literal part"),
  (_stop(r"'grid $i'"), 1, "a space in an interpolation's literal part"),
  (_stop(r"'$stop.'"), 1, 'a level left empty after an interpolation'),
  (_stop(r"'.$stop'"), 1, 'a level left empty before an interpolation'),
  (_stop(r"'$a..$b'"), 1, 'a level left empty between two interpolations'),
  (_stop(r"'$a-'"), 1, 'a hyphen after an interpolation, at the end'),
  (_stop("r'Grid-back'"), 1, 'a raw string with a capital'),
  (_stop("'grid' 'Back'"), 1, 'adjacent strings, joined'),
  (_stop("c ? 'grid-back' : 'gridBack'"), 1, 'one branch of a ?:'),
  (_stop("c ? 'Bad' : 'Worse'"), 2, 'both branches of a ?:'),
  (_stop("s ?? 'gridBack'"), 1, 'the side of a ??'),
  (_stop("switch (k) { 0 => 'grid-back', _ => 'gridRetry' }"), 1, 'an arm of a switch expression'),
  (_stop("('gridBack')"), 1, 'in parentheses'),
  ("const _back = 'gridBack';\n${_stop('_back')}", 1, 'a constant of the file'),
  ("final _back = 'gridBack';\n${_stop('_back')}", 1, 'a final of the file'),
  ("const _back = 'gridBack';\n${_stop("c ? _back : 'grid-retry'")}", 1, 'a constant in a branch'),
  ("const _back = 'gridBack';\nfinal a = NfButton(stopId: _back);\nfinal b = NfChip(stopId: _back);", 1, 'a constant passed twice is one finding'),
  ("const _back = 'gridBack';\nclass _S { static const _other = 'x'; Widget f() => NfButton(stopId: _back); }", 1, 'a constant read in a class that declares another name'),

  // A nearer declaration of the constant's name takes it, and the constant is
  // not read: the member of a class round the use, or a parameter round it
  // (Ruling 3B-57, M3). The member's own literal is a class's constant, out
  // of sight.
  ("const _back = 'gridBack';\nclass _S { static const _back = 'grid-back'; Widget f() => NfButton(stopId: _back); }", 0, "a class's static constant of the same name"),
  ("const _back = 'gridBack';\nclass _S { final _back = 'grid-back'; Widget f() => NfButton(stopId: _back); }", 0, "a class's field of the same name"),
  ("const _back = 'gridBack';\nclass _S { String get _back => k; Widget f() => NfButton(stopId: _back); }", 0, "a class's getter of the same name"),
  ("const _back = 'gridBack';\nmixin _M { String get _back => k; Widget f() => NfButton(stopId: _back); }", 0, "a mixin's member of the same name"),
  ("const _back = 'gridBack';\nenum _E { a; String get _back => k; Widget f() => NfButton(stopId: _back); }", 0, "an enum's member of the same name"),
  ("const _back = 'gridBack';\nextension _X on W { String get _back => k; Widget f() => NfButton(stopId: _back); }", 0, "an extension's member of the same name"),
  ("const back = 'gridBack';\nWidget f(String back) => NfButton(stopId: back);", 0, "a function's parameter of the same name"),
  ("const back = 'gridBack';\nclass W { Widget f({required String back}) => NfButton(stopId: back); }", 0, "a method's named parameter of the same name"),
  ("const back = 'gridBack';\nclass W { W(String back) { NfButton(stopId: back); } }", 0, "a constructor's parameter of the same name"),
  ("const back = 'gridBack';\nfinal f = (String back) => NfButton(stopId: back);", 0, "a closure's parameter of the same name"),
  ("const back = 'gridBack';\nWidget f(String other) => NfButton(stopId: back);", 1, 'a parameter of another name leaves the constant read'),
  // A primary constructor's parameters are members too: an extension type's
  // representation field, and a class's declaring parameter (the 3B-8
  // re-review's N1; Ruling 3B-59).
  ("const _back = 'gridBack';\nextension type _E(String _back) { Widget f() => NfButton(stopId: _back); }", 0, "an extension type's representation field of the same name"),
  ("const _back = 'gridBack';\nclass _C(final String _back) { Widget f() => NfButton(stopId: _back); }", 0, "a class's primary constructor's parameter of the same name"),
  ("const _back = 'gridBack';\nextension type _E(String other) { Widget f() => NfButton(stopId: _back); }", 1, "an extension type's representation field of another name leaves the constant read"),

  // What is no id, or out of the guard's sight.
  ("Widget f() => NfButton(label: 'Not An Id', stopId: 'grid-back');", 0, 'another argument'),
  ("final p = ExternalPlayer(id: 'mx_player');", 0, "another class's id"),
  ("// stopId: 'gridBack'\nconst s = \"stopId: 'gridBack'\";", 0, 'in a comment and a string'),
  ("void f(FocusEngine e) => e.focusStop(k, 'gridBack');", 0, 'a positional argument'),
  ("const _back = 'gridBack';\nfinal t = Text(_back);", 0, 'a constant that no id argument names'),
  (_stop("_stopOf('Not An Id')"), 0, 'a call, whose own argument is no id'),
  ("var _back = 'gridBack';\n${_stop('_back')}", 0, 'a var, which may change, is not followed'),
  ("Widget f() { final s = 'gridBack'; return NfButton(stopId: s); }", 0, 'a local, out of sight'),
  ("final FocusGroup g = .new(id: 'gridBack', child: c);", 0, "a dot shorthand's id, whose class only the context names"),
];

/// The forms of the clause that a literal part after an interpolation begins
/// with a dot (Ruling 3G-3), in [_cases]' shape. The first two, which fit
/// until plan 3G, and `'$a$b'` were rows of [_cases].
final _afterInterpolation = <(String code, int hits, String form)>[
  (_stop(r"'$group-$index'"), 1, 'two interpolations joined by a hyphen'),
  // A literal part's own `$`, raw or escaped, is no interpolation: it reads as
  // a space, which no id holds (`_textOf`; Ruling 3G-35).
  (_stop(r"r'search-$.0'"), 1, 'a raw dollar sign, which is no interpolation'),
  (_stop(r"'search-\$.0'"), 1, 'an escaped dollar sign, no interpolation either'),
  (_stop(r"'$group-line'"), 1, 'a literal part that begins at a hyphen'),
  (_stop(r"'$group.line'"), 0, "a part added to a caller's id after a dot"),
  (_stop(r"'search-${id}'"), 0, 'a literal part before the interpolation'),
  (_stop(r"'$a$b'"), 0, 'no literal part'),
  (_stop(r"'${group}x'"), 1, 'a letter right after an interpolation'),
];

/// The old forms a test's or a device suite's literal may not keep (Ruling
/// 3G-3): the code of a suite, how many literals the case finds, and the form.
final _oldFormCases = <(String code, int hits, String form)>[
  (_suiteWith("'sources-nuvio-'"), 1, "the core loop's prefix of Nuvio's sources"),
  (_suiteWith("'sources-nuvio.'"), 0, 'that prefix, dotted'),
  (_suiteWith("'sources-'"), 0, "the panel's own prefix"),
  (_suiteWith("'sources-provider-0'"), 1, "a provider title's first source"),
  (_suiteWith("'sources-nuvio-retry'"), 1, "a group's Retry"),
  (_suiteWith("'sources-nuvio-line'"), 1, "a group's line"),
  (_suiteWith("'sources-nuvio.retry'"), 0, 'that Retry, dotted'),
  (_suiteWith(r"'sources-$group-$index'"), 1, 'a source of an interpolated group'),
  (_suiteWith(r"'sources-$group.$index'"), 0, 'that source, dotted'),
  (_suiteWith(r"'search-$id-$index'"), 1, 'a card of a Search section'),
  (_suiteWith(r"'search-$id.$index'"), 0, 'that card, dotted'),
  (_suiteWith("'search-nuvio:tmdb-0'"), 1, "a card of Nuvio's section, written out"),
  (_suiteWith("'search-nuvio:tmdb.0'"), 0, 'that card, dotted'),
];

// dart format on

void main() {
  test('every literal focus id in new app code is lowercase words joined by '
      'hyphens, in levels joined by dots', () {
    final files = loadSources(_filesRead(CodeScope(Directory.current)));
    expect(files, isNotEmpty, reason: 'the scan found no app files at all');
    final found = [for (final file in files) ..._violationsIn(file)];
    expect(found, isEmpty, reason: found.join('\n'));
    // It read the app's ids, through each of their forms: a literal, an
    // interpolation's literal parts and a constant of the file, and those a
    // page names for its grid (`GridPageIds`). The plain
    // page frame's Back is read at its screen, through `backStopId:` (Ruling
    // 3B-57, M2), and that of Settings' frame through it too, by its page's
    // group (plan 6A).
    final read = {
      for (final file in files)
        for (final r in _readsIn(file)) r.literal.toSource(),
    };
    expect(
      read,
      containsAll(<String>[
        "'shell-rail'",
        "'cs.page-dialog.ok'",
        r"'$_railId.$i'",
        "'grid-back'",
        "'grid-more-retry'",
        r"'${settingsGroupOf(place)}.back'",
        "'title-back'",
      ]),
    );
  });

  test('a literal part after an interpolation begins with a dot', () {
    final wrong = [
      for (final (code, hits, form) in _afterInterpolation)
        if (_violationsIn(parseSource(_screen, code)) case final found
            when found.length != hits)
          '$form: ${found.length} findings, not $hits',
    ];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
    // Over lib/: Search's sections take the dot form, as the guard reads
    // them: a card's id, a section's one stop the guard sees, its View all
    // the kit's (plan 3G, Task 3G-12b: no line and no Retry of its own). The
    // sources panel's ids come from functions, out of its sight; the tests'
    // literals show them (the case below).
    final files = loadSources(_filesRead(CodeScope(Directory.current)));
    final found = [for (final file in files) ..._violationsIn(file)];
    expect(found, isEmpty, reason: found.join('\n'));
    final read = {
      for (final file in files)
        for (final r in _readsIn(file)) r.literal.toSource(),
    };
    expect(read, contains(r"'$group.$index'"));
  });

  test('no test or device suite keeps an old-form id', () {
    final wrong = [
      for (final (code, hits, form) in _oldFormCases)
        if (_oldFormsIn(parseSource(_suite, code)) case final found
            when found.length != hits)
          '$form: ${found.length} findings, not $hits',
    ];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
    // Over test/ and integration_test/. The device suites run only at a
    // plan's exit, so here is where a literal they keep shows first.
    final paths = _suitesRead(CodeScope(Directory.current)).toList();
    expect(
      paths,
      containsAll(<String>[
        'integration_test/core_loop/core_loop_test.dart',
        'integration_test/titles/title_kinds_test.dart',
      ]),
    );
    final found = [for (final file in loadSources(paths)) ..._oldFormsIn(file)];
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test(
    "the guard finds a camel-cased id, an underscore, a space and a capital in "
    "an interpolation's literal part",
    () {
      final found = _violationsIn(
        parseSource(
          _screen,
          '${_stop("'cs.pageDialog.ok'")}\n'
          '${_stop("'grid_back'")}\n'
          '${_stop("'grid back'")}\n'
          '${_stop(r"'Grid.$index'")}\n'
          '${_stop(r"'grid.$index'")}\n',
        ),
      );
      expect([for (final v in found) v.line], [1, 2, 3, 4]);
      expect(found.map((v) => v.rule).toSet(), {'focus-id'});
      expect(found.map((v) => v.path).toSet(), {_screen});
      expect(found[0].detail, startsWith("stopId: 'cs.pageDialog.ok' is not "));
      expect(found[1].detail, contains("'grid_back'"));
      expect(found[2].detail, contains("'grid back'"));
      expect(found[3].detail, contains(r"'Grid.$index'"));
      expect(found[0].toString(), startsWith('focus-id $_screen:1  stopId: '));
      expect(found[0].detail, endsWith(_conventionText));
    },
  );

  // Each widget is written out in the two tests below, and never read from the
  // guard's own list, so a widget the list drops or misspells fails its cases
  // (Ruling 3B-57, I1). The first test is the brief's, for Ruling 3B-19's five;
  // the second is for Ruling 3B-57's five (the 3B-8 re-review's N2).
  test('it reads stopId, backStopId, selectedStopId, and id of FocusGroup, '
      'NfRail, NfPosterGrid, NfTabs and NfHero', () {
    _expectEachRead([
      ('stopId', "final w = NfButton(label: l, stopId: 'Bad');"),
      ('stopId of a function', "final w = initialFocus(stopId: 'Bad');"),
      ('stopId of a dot shorthand', "final NfButton w = .new(stopId: 'Bad');"),
      ('backStopId', "final w = NfPageHeader(title: t, backStopId: 'Bad');"),
      (
        'selectedStopId',
        "final w = FocusGroup(id: 'tabs', selectedStopId: 'Bad');",
      ),
      for (final owner in [
        'FocusGroup',
        'NfRail',
        'NfPosterGrid',
        'NfTabs',
        'NfHero',
      ])
        ..._idForms(owner),
    ]);
    // `id:` of any other call names no focus id.
    for (final code in [
      "final w = NfButton(id: 'Bad');",
      "final w = FocusGroupish(id: 'Bad');",
      "final w = MyNfRail(id: 'Bad');",
      "final t = RecurringIdleTask(id: 'net.http_cache');",
    ]) {
      expect(_violationsIn(parseSource(_screen, code)), isEmpty, reason: code);
    }
  });

  test('it reads each id a page names for its grid, in GridPageIds', () {
    _expectEachRead([
      for (final name in [
        'cards',
        'filters',
        'retry',
        'verify',
        'moreRetry',
        'moreVerify',
        'addons',
      ])
        (name, "const ids = GridPageIds($name: 'Bad');"),
    ]);
  });

  test('it reads id of FocusStop, NfTab, NfNavItem, NfHeroAction and '
      "NfHeroQueue, the kit's five whose id is, starts or ends a focus id", () {
    _expectEachRead([
      for (final owner in [
        'FocusStop',
        'NfTab',
        'NfNavItem',
        'NfHeroAction',
        'NfHeroQueue',
      ])
        ..._idForms(owner),
    ]);
  });

  test(
    "it reads the app's lib/ alone, so the kit's '<id>.viewAll' is not its to "
    'judge',
    () {
      final scope = CodeScope(Directory.current);
      final read = _filesRead(scope).toList();
      expect(read, isNotEmpty, reason: 'the scan found no app files at all');
      expect([
        for (final path in read)
          if (!path.startsWith('lib/')) path,
      ], isEmpty);
      expect(
        read,
        containsAll(<String>[
          'lib/app/shell/app_shell.dart',
          'lib/common/browse/grid_page_body.dart',
          'lib/features/extensions/presentation/cloudstream_page_dialog.dart',
        ]),
      );
      // The kit's rail is shipping new code, and it names '<id>.viewAll',
      // which the convention would judge: the scope is what leaves it alone.
      expect(scope.newAppCodeFiles(), contains(_kitRail));
      expect(read, isNot(contains(_kitRail)));
      expect(
        _violationsIn(loadSources([_kitRail]).single).map((v) => v.detail),
        contains(contains(r"'$id.viewAll'")),
      );
    },
  );

  group('more forms', () {
    for (final (code, hits, form) in _cases) {
      test(
        '$hits, $form',
        () =>
            expect(_violationsIn(parseSource(_screen, code)), hasLength(hits)),
      );
    }
  });
}
