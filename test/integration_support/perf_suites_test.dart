// The perf suites' sources, read on the host: what a device run could not show
// missing. A suite's trace that is on by default would still pass, only with
// slower numbers, and a copy of a shared step would still run.

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// The suites, by file name, with their code: the sources without their
/// comment lines, whose prose names what the code calls.
Map<String, String> _suites() => {
  for (final file in Directory('integration_test/perf').listSync())
    if (file is File && file.path.endsWith('_test.dart'))
      file.uri.pathSegments.last: [
        for (final line in file.readAsLinesSync())
          if (!line.trimLeft().startsWith('//')) line,
      ].join('\n'),
};

/// Every method call in [path]'s syntax tree, in the order they come.
List<MethodInvocation> _callsIn(String path) {
  final calls = _Calls();
  parseString(content: File(path).readAsStringSync()).unit.accept(calls);
  return calls.found;
}

/// Gathers every method call it visits.
class _Calls extends RecursiveAstVisitor<void> {
  final found = <MethodInvocation>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    found.add(node);
    super.visitMethodInvocation(node);
  }
}

/// Every node of type [T] in [root]'s tree, [root] among them, in the order
/// they come in the source.
List<T> _nodesIn<T extends AstNode>(AstNode root) {
  final nodes = _Nodes<T>();
  root.accept(nodes);
  return nodes.found;
}

/// Gathers every node of type [T] it visits.
class _Nodes<T extends AstNode> extends UnifyingAstVisitor<void> {
  final found = <T>[];

  @override
  void visitNode(AstNode node) {
    if (node is T) found.add(node);
    super.visitNode(node);
  }
}

/// The statements of [function]'s own block, or none for a function with an
/// expression body.
List<Statement> _statementsOf(FunctionExpression function) =>
    switch (function.body) {
      BlockFunctionBody(:final block) => block.statements,
      _ => const <Statement>[],
    };

/// The assignment [statement] makes, as `<target> = <value>` in its source,
/// or null when it is not an assignment of its own.
String? _assignmentIn(Statement statement) => switch (statement) {
  ExpressionStatement(
    expression: AssignmentExpression(:final leftHandSide, :final rightHandSide),
  ) =>
    '${leftHandSide.toSource()} = ${rightHandSide.toSource()}',
  _ => null,
};

/// The call [statement] makes, in its source, or null when it is not a call
/// of its own.
String? _callIn(Statement statement) => switch (statement) {
  ExpressionStatement(expression: final MethodInvocation call) =>
    call.toSource(),
  _ => null,
};

/// The block that holds [node]: the nearest one round it, whose statements
/// are [node]'s own statement and its neighbours.
Block _blockOf(AstNode node) {
  for (var at = node.parent; at != null; at = at.parent) {
    if (at is Block) return at;
  }
  throw StateError('${node.toSource()} is in no block');
}

/// The function whose own code [node] is: the nearest closure, local
/// function, method or top-level function round it.
AstNode? _functionOf(AstNode node) {
  for (var at = node.parent; at != null; at = at.parent) {
    if (at is FunctionExpression || at is MethodDeclaration) return at;
  }
  return null;
}

/// What decides whether [node] runs, between it and [top]: each condition,
/// loop or switch round it, and the left side of a `&&`, `||` or `??` whose
/// right side it is in.
List<AstNode> _guardsOf(AstNode node, AstNode top) {
  final guards = <AstNode>[];
  var child = node;
  for (var at = node.parent; at != null && at != top; at = at.parent) {
    final AstNode? guard = switch (at) {
      IfStatement(:final expression) when child != expression => expression,
      ConditionalExpression(:final condition) when child != condition =>
        condition,
      IfElement(:final expression) when child != expression => expression,
      WhileStatement(:final condition) => condition,
      DoStatement(:final condition) => condition,
      ForStatement(:final forLoopParts) when child != forLoopParts =>
        forLoopParts,
      SwitchStatement(:final expression) => expression,
      SwitchExpression(:final expression) => expression,
      BinaryExpression(:final leftOperand, :final operator)
          when child != leftOperand &&
              const {'&&', '||', '??'}.contains(operator.lexeme) =>
        leftOperand,
      _ => null,
    };
    if (guard != null) guards.add(guard);
    child = at;
  }
  return guards;
}

/// The `expect` calls in [calls] whose first argument is [name] alone: the
/// test's checks of that local.
List<MethodInvocation> _expectsOn(List<MethodInvocation> calls, String name) =>
    [
      for (final call in calls)
        if (call.methodName.name == 'expect' &&
            call.argumentList.arguments.first.toSource() == name)
          call,
    ];

/// The `pumpWidget` calls in [calls].
List<MethodInvocation> _pumpsIn(List<MethodInvocation> calls) => [
  for (final call in calls)
    if (call.methodName.name == 'pumpWidget') call,
];

/// The calls in [calls] that set the image cache's cap from [body]'s own
/// code, `ArtworkMemoryPolicy.configure`, and not from a tear-down's closure.
List<MethodInvocation> _configuresIn(
  List<MethodInvocation> calls,
  FunctionExpression body,
) => [
  for (final call in calls)
    if (call.methodName.name == 'configure' &&
        call.target?.toSource() == 'ArtworkMemoryPolicy' &&
        identical(_functionOf(call), body))
      call,
];

/// The suites that start the real app through bootstrap().
const _startUpSuites = [
  'explore_dpad_hold_test.dart',
  'explore_idle_test.dart',
  'extension_hub_test.dart',
  'home_cached_test.dart',
  'home_dpad_hold_test.dart',
  'home_idle_test.dart',
  'library_dpad_hold_test.dart',
  'library_idle_test.dart',
  'library_open_test.dart',
  'memory_explore_stremio_test.dart',
  'memory_explore_test.dart',
  'memory_home_test.dart',
  'memory_library_test.dart',
  'memory_search_test.dart',
  'memory_shelf_test.dart',
  'memory_titles_test.dart',
  'memory_tour_test.dart',
  'memory_trim_test.dart',
  'player_idle_test.dart',
  'search60_test.dart',
  'search_dpad_hold_test.dart',
  'settings_dpad_hold_test.dart',
  'shell_idle_test.dart',
  'startup_test.dart',
  'title_page_test.dart',
  'ui_isolate_test.dart',
];

/// Plan 3E's suites (Rulings 3E-18 and 3E-20): Home's hold, its idle and its
/// memory check, each over the real app with HomeSteps' provider.
const _plan3eSuites = [
  'home_dpad_hold_test.dart',
  'home_idle_test.dart',
  'memory_home_test.dart',
];

/// The one suite that installs HomeSteps and leaves its package installed
/// and chosen, for the cold launches that follow it (Ruling 3E-18, N6):
/// `tool/perf/home_cached.sh` clears the app's data at its end however it
/// ends. Task 3E-11b wrote it; the rule named it before the file existed.
const _keepsHomeSteps = 'home_cached_test.dart';

/// Plan 3B's suites (Rulings 3B-23 to 3B-25): the cap's measurement, the
/// calibration and the trim's proof.
const _plan3bSuites = [
  'cache_cap_test.dart',
  'memory_calibration_test.dart',
  'memory_trim_test.dart',
];

/// The memory suites that tool/perf/memory_tour.sh drives with --target, by
/// file name, with their steps in order: the calibration and the trim's proof
/// (plan 3B, Rulings 3B-24 and 3B-25), Home's memory check (plan 3E, Ruling
/// 3E-20), with the synced row's step since plan 3H (Ruling 3H-15), Search's
/// (plan 3G, Ruling 3G-24), Explore's (plan 3F, Ruling 3F-26), that of its
/// Stremio page (plan 3S, Task 3S-13), the title pages' (plan 4B, §6),
/// Library's (plan 5A, task 5A-11) and the extension shelf's (plan 6C, task
/// 6C-4). The tour's steps are budgeted, and the tests of memory_tour_test
/// hold it.
const _targetSuites = {
  'memory_calibration_test.dart': ['bare', 'art', 'freed'],
  'memory_explore_stremio_test.dart': [
    'bare',
    'stremio-rest',
    'stremio-walked',
    'library',
  ],
  'memory_explore_test.dart': [
    'bare',
    'explore-rest',
    'explore-walked',
    'explore-anime',
    'library',
  ],
  'memory_home_test.dart': [
    'bare',
    'home',
    'home-synced',
    'home-rotating',
    'home-walked',
    'library',
  ],
  'memory_library_test.dart': [
    'bare',
    'library-rest',
    'library-walked',
    'library-bookmarks',
    'home-again',
  ],
  'memory_search_test.dart': [
    'bare',
    'search-rest',
    'search-results',
    'search-walked',
    'library',
  ],
  'memory_shelf_test.dart': ['bare', 'shelf-open', 'shelf-freed'],
  'memory_titles_test.dart': [
    'titles-home',
    'title-1',
    'title-2',
    'title-3',
    'title-4',
    'title-5',
    'titles-closed',
  ],
  'memory_trim_test.dart': ['home', 'grid', 'library', 'home-again'],
};

/// The memory suites whose step lines their steps' class prints, each step
/// a method of it the suite calls in order: Search's memory check, whose five
/// steps are `SearchSteps`' (plan 3G, Ruling 3G-24). Those lines, their
/// order, their waits for idle and their dwells are read in
/// `search_steps_test.dart`; the suite prints the tour's two last lines
/// itself.
const _stepsPrintTheirLines = {'memory_search_test.dart'};

/// The glob that matches [path] among [globs], a shell `case` item's
/// patterns, each `*` any run of characters, a slash among them, as in a
/// `case`; or null when none does.
String? _globFor(String path, Iterable<String> globs) {
  for (final glob in globs) {
    final pattern = RegExp(
      '^${glob.split('*').map(RegExp.escape).join('.*')}\$',
    );
    if (pattern.hasMatch(path)) return glob;
  }
  return null;
}

/// The items of the first `case <subject> in` … `esac` of [script] after
/// [from], in order: each item's patterns, and its body up to its `;;`.
List<({List<String> globs, String body})> _caseItemsOf(
  String script,
  String subject, {
  int from = 0,
}) {
  final start = script.indexOf('case $subject in', from);
  expect(start, isNot(-1), reason: 'a case on $subject');
  final end = script.indexOf('esac', start);
  final block = script.substring(start + 'case $subject in'.length, end);
  return [
    for (final item in RegExp(
      r'^\s*([^)\n]+)\)(.*?);;',
      multiLine: true,
      dotAll: true,
    ).allMatches(block))
      (
        globs: [for (final glob in item[1]!.split('|')) glob.trim()],
        body: item[2]!,
      ),
  ];
}

/// Fails unless each of [suites], memory suites by file name, is among
/// tool/perf/memory_tour.sh's targets and out of tool/perf/run_android.sh's
/// drives, both read from the scripts as they stand: --target takes
/// `integration_test/perf/memory_<name>_test.dart`, its name of letters, digits
/// and underscores, a file of its own there; and run_android.sh's loop sees
/// every suite of integration_test/perf, the first item of its case that
/// takes a suite deciding, driven when that item adds it to the suites.
void _expectTourTargetsAlone(List<String> suites) {
  final tour = File('tool/perf/memory_tour.sh').readAsStringSync();
  final form = _caseItemsOf(tour, r'$target');
  expect(form.first.globs, ['integration_test/perf/memory_*_test.dart']);
  expect(
    form.first.body,
    allOf(
      contains(r'suite_name=${target#integration_test/perf/memory_}'),
      contains(r'suite_name=${suite_name%_test.dart}'),
    ),
    reason: 'the name between the form\'s two parts',
  );
  final named = _caseItemsOf(tour, r'$suite_name');
  expect(named.first.globs, ["''", '*[!A-Za-z0-9_]*']);
  expect(named.first.body, contains('usage'), reason: 'any other refused');
  expect(
    tour,
    allOf(
      contains(r'if [ -L "$root/$target" ]; then'),
      contains(r'elif [ ! -f "$root/$target" ]; then'),
    ),
    reason: 'and a link, or a file not there',
  );
  for (final file in suites) {
    final target = 'integration_test/perf/$file';
    expect(_globFor(target, form.first.globs), isNotNull, reason: target);
    final name = target.substring(
      'integration_test/perf/memory_'.length,
      target.length - '_test.dart'.length,
    );
    expect(name, matches(RegExp(r'^[A-Za-z0-9_]+$')), reason: target);
    expect(FileSystemEntity.isLinkSync(target), isFalse, reason: target);
    expect(File(target).existsSync(), isTrue, reason: target);
  }
  final run = File('tool/perf/run_android.sh').readAsStringSync();
  final loop = RegExp(r'for target in (\S+); do').firstMatch(run);
  expect(loop, isNotNull, reason: "run_android.sh's loop of suites");
  final items = _caseItemsOf(run, r'$target', from: loop!.end);
  bool driven(String target) {
    final item = items.firstWhere(
      (item) => _globFor(target, item.globs) != null,
      orElse: () => fail('no item of the loop takes $target'),
    );
    return item.body.contains('suites+=');
  }

  for (final file in suites) {
    final target = 'integration_test/perf/$file';
    expect(_globFor(target, [loop[1]!]), isNotNull, reason: target);
    expect(driven(target), isFalse, reason: '$target: memory_tour.sh\'s');
  }
  expect(
    driven('integration_test/perf/ui_isolate_test.dart'),
    isTrue,
    reason: 'the loop drives the other suites',
  );
}

/// The syntax tree of the Dart file at [path].
CompilationUnit _unitOf(String path) =>
    parseString(content: File(path).readAsStringSync()).unit;

/// The body of [unit]'s one test: each of plan 3B's suites has one, which its
/// drive runs from top to bottom.
FunctionExpression _testBodyOf(CompilationUnit unit, String path) {
  final tests = [
    for (final call in _nodesIn<MethodInvocation>(unit))
      if (call.methodName.name == 'testWidgets') call,
  ];
  expect(tests, hasLength(1), reason: '$path has one test');
  return tests.single.argumentList.arguments[1] as FunctionExpression;
}

/// What [call] prints: its plain string, or else its arguments' source.
String _printed(MethodInvocation call) => switch (call.argumentList.arguments) {
  [SimpleStringLiteral(:final value)] => value,
  final arguments => arguments.map((a) => a.toSource()).join(', '),
};

/// The `print` call in [calls] that prints [line] alone, or a failure.
MethodInvocation _printOf(List<MethodInvocation> calls, String line) =>
    calls.singleWhere(
      (call) => call.methodName.name == 'print' && _printed(call) == line,
      orElse: () => fail('no print gives "$line"'),
    );

/// What the `reportPerf` calls under [root] report under [name], metric by
/// metric: each map entry's value, as the code gives it.
Map<String, Expression> _reportedIn(AstNode root, String name) => {
  for (final call in _nodesIn<MethodInvocation>(root))
    if (call.methodName.name == 'reportPerf')
      if (call.argumentList.arguments
          case [
            _,
            SimpleStringLiteral(value: final reported),
            SetOrMapLiteral(:final elements),
          ]
          when reported == name)
        for (final element in elements)
          if (element case MapLiteralEntry(
            key: SimpleStringLiteral(:final value),
            value: final expression,
          ))
            value: expression,
};

/// The named arguments of [call], by name.
Map<String, Expression> _namedIn(MethodInvocation call) => {
  for (final argument in call.argumentList.arguments)
    if (argument case NamedArgument(:final name, :final argumentExpression))
      name.lexeme: argumentExpression,
};

/// The declaration under [scope] of the variable called [name], or a failure.
VariableDeclaration _declarationOf(String name, AstNode scope) =>
    _nodesIn<VariableDeclaration>(scope).singleWhere(
      (declaration) => declaration.name.lexeme == name,
      orElse: () => fail('no variable called $name'),
    );

/// The whole number [expression] gives: a literal, or a variable under
/// [scope] whose initializer is one. Null for anything else.
int? _wholeIn(Expression? expression, AstNode scope) => switch (expression) {
  IntegerLiteral(:final value) => value,
  SimpleIdentifier(:final name) => switch (_declarationOf(
    name,
    scope,
  ).initializer) {
    IntegerLiteral(:final value) => value,
    _ => null,
  },
  _ => null,
};

/// The code [from] is made of, as source: its own, then the initializer of
/// each variable and the body of each function of [unit] that it names, and
/// what those name in turn. Plain names are followed, so a name that two
/// declarations share is read as the last of them.
String _madeOf(AstNode from, CompilationUnit unit) {
  final declared = <String, AstNode>{
    for (final declaration in _nodesIn<VariableDeclaration>(unit))
      declaration.name.lexeme: ?declaration.initializer,
    for (final function in _nodesIn<FunctionDeclaration>(unit))
      function.name.lexeme: function.functionExpression,
  };
  final followed = <String>{};
  final parts = <String>[];
  void read(AstNode node) {
    parts.add(node.toSource());
    for (final name in _nodesIn<SimpleIdentifier>(node)) {
      final declaration = declared[name.name];
      if (declaration != null && followed.add(name.name)) read(declaration);
    }
  }

  read(from);
  return parts.join('\n');
}

/// Each place [root] reads a press's `jumped` itself, as its source: a
/// record's property, `press.jumped` or `….debugLastPress.jumped`, or a
/// pattern's field, `FocusPressStats(:final jumped)` (Ruling 3F-23).
List<String> _jumpedReadsIn(AstNode root) => [
  for (final node in _nodesIn<AstNode>(root))
    if (node
        case PrefixedIdentifier(identifier: SimpleIdentifier(name: 'jumped')) ||
            PropertyAccess(propertyName: SimpleIdentifier(name: 'jumped')))
      node.toSource()
    else if (node case PatternField() when node.effectiveName == 'jumped')
      node.toSource(),
];

/// Search's hold (plan 3T, Ruling 3T-17).
const _searchHold = 'integration_test/perf/search_dpad_hold_test.dart';

/// The steps Search's hold runs on, `SearchSteps`, and where its hold ends,
/// held apart from them, constants alone (Ruling 3T-54).
const _searchSteps = 'integration_test/perf/support/search_steps.dart';
const _searchHoldEnds = 'integration_test/perf/support/search_hold_ends.dart';

/// [_searchHold] read: its syntax tree, its one test's body, every call in
/// that body, its one traced action, and the name it starts `SearchSteps`
/// under, or a failure.
({
  CompilationUnit unit,
  FunctionExpression body,
  List<MethodInvocation> calls,
  MethodInvocation trace,
  String search,
})
_searchHoldRead() {
  final unit = _unitOf(_searchHold);
  final body = _testBodyOf(unit, _searchHold);
  final calls = _nodesIn<MethodInvocation>(body);
  final traces = [
    for (final call in calls)
      if (call.methodName.name == 'traceAction') call,
  ];
  expect(traces, hasLength(1), reason: '$_searchHold: one traced action');
  final served = _nodesIn<VariableDeclaration>(body).singleWhere(
    (declaration) =>
        declaration.initializer?.toSource() == 'await SearchSteps.start()',
    orElse: () => fail('$_searchHold starts no SearchSteps'),
  );
  return (
    unit: unit,
    body: body,
    calls: calls,
    trace: traces.single,
    search: served.name.lexeme,
  );
}

/// Explore's hold and its idle (plan 3F, Rulings 3F-24 and 3F-25).
const _exploreHold = 'integration_test/perf/explore_dpad_hold_test.dart';
const _exploreIdle = 'integration_test/perf/explore_idle_test.dart';

/// The steps Explore's suites run on, `ExploreSteps`, and where the hold
/// ends, held apart from them, constants alone (Ruling 3F-24).
const _exploreSteps = 'integration_test/perf/support/explore_steps.dart';
const _exploreHoldEnds = 'integration_test/perf/support/explore_hold_ends.dart';

/// Explore's memory check (plan 3F, Ruling 3F-26), and its walk on a TV and
/// its way to Anime mode, held apart from it, records alone, which import
/// nothing, so a host case walks the same presses (Task 3F-16b).
const _exploreMemory = 'integration_test/perf/memory_explore_test.dart';
const _exploreWalk = 'integration_test/perf/support/explore_walk.dart';

/// Explore's suite at [path] read: its syntax tree, its one test's body,
/// every call in that body, the name it serves `ExploreSteps` under and the
/// name of the app it starts, or a failure.
({
  CompilationUnit unit,
  FunctionExpression body,
  List<MethodInvocation> calls,
  String explore,
  String app,
})
_exploreSuiteRead(String path) {
  final unit = _unitOf(path);
  final body = _testBodyOf(unit, path);
  String declared(String made) =>
      _nodesIn<VariableDeclaration>(body)
          .singleWhere(
            (declaration) =>
                declaration.initializer?.toSource().contains(made) ?? false,
            orElse: () => fail('$path makes no $made'),
          )
          .name
          .lexeme;
  return (
    unit: unit,
    body: body,
    calls: _nodesIn<MethodInvocation>(body),
    explore: declared('ExploreSteps.serve('),
    app: declared('startApp('),
  );
}

/// The one traced action of [calls], Explore's hold's, or a failure.
MethodInvocation _traceOf(List<MethodInvocation> calls) {
  final traces = [
    for (final call in calls)
      if (call.methodName.name == 'traceAction') call,
  ];
  expect(traces, hasLength(1), reason: '$_exploreHold: one traced action');
  return traces.single;
}

/// Fails unless Home's, Explore's or Search's hold suite, whose test's body is
/// [body], gives each of [holds] the wait its device needs, and prints how many
/// presses waited as [hold] (plan 3F's final review, lens C's finding 1; plan
/// 3I, Task 3I-3).
///
/// - A TV keeps the key's own rate, `realDelay`: a wait there would slow the
///   presses just when frames fall behind, which is what its budget judges.
/// - Off a TV a Down that finds the next row not built yet moves nothing, so
///   each press waits past its delay for its own frame while that is still
///   due, `realDelayAndFrame`, and counts itself.
/// - The count is printed on every device, right after [trace] and before
///   anything is expected of where the presses led, so a hold that ends short
///   still says whether its rate was the key's.
void _checkHoldWaits(
  FunctionExpression body, {
  required String hold,
  required MethodInvocation trace,
  required List<MethodInvocation> holds,
}) {
  expect(
    [for (final held in holds) _namedIn(held)['wait']?.toSource()],
    ['wait', 'wait'],
    reason: "each hold takes the device's wait",
  );
  final wait = _declarationOf('wait', body);
  expect(
    wait.initializer?.toSource(),
    'tv ? realDelay : (Duration time) => '
    'realDelayAndFrame(time, onLate: () => waited++)',
    reason:
        "a TV keeps the key's own rate; off one a press waits for its own "
        'frame while that is due',
  );
  expect(wait.end, lessThan(trace.offset), reason: 'made before the trace');
  expect(
    _declarationOf('waited', body).initializer?.toSource(),
    '0',
    reason: 'none has waited before the hold',
  );
  final calls = _nodesIn<MethodInvocation>(body);
  final said = calls.singleWhere(
    (call) => call.methodName.name == 'printWaited',
    orElse: () => fail('$hold: the count of presses that waited is not said'),
  );
  expect(
    said.toSource(),
    "printWaited('$hold', waited: waited, "
    'presses: rightPresses.length + downPresses.length)',
    reason: "how many of both holds' presses waited",
  );
  expect(_guardsOf(said, body), isEmpty, reason: 'on every device');
  final judged = calls.firstWhere(
    (call) => call.methodName.name == 'expect' && call.offset > trace.end,
  );
  expect(
    said.offset > trace.end && said.end < judged.offset,
    isTrue,
    reason: 'once the trace is over, before anything is expected of the hold',
  );
}

/// Where Home's hold has to end, as the suite's source: in the tenth provider
/// row, on the stop that the first Down took in the first one. On a TV that is
/// its first card; off one its heading in a narrow window and its first card in a
/// wider one, and both are right (home_keys_test has each).
const _homeHoldEnd = "firstDown?.replaceFirst('home-row.0.', 'home-row.9.')";

/// What a constant [node] gives, read from its syntax: a record literal's
/// named fields by name, each read in turn; a whole number; a string; or
/// anything else as its source.
Object? _constantOf(AstNode? node) => switch (node) {
  RecordLiteral(:final fields) => {
    for (final field in fields)
      if (field case RecordLiteralNamedField(
        :final name,
        :final fieldExpression,
      ))
        name.lexeme: _constantOf(fieldExpression),
  },
  IntegerLiteral(:final value) => value,
  SimpleStringLiteral(:final value) => value,
  _ => node?.toSource(),
};

/// Fails unless [body], the one test of the suite at [path], leaves the
/// hero's slide changes out of its frame-request counts as the kit idle suite
/// does (plan 3C, Ruling 3C-25): `HeroChanges` installed once, and the
/// binding's predicate set to its changes by a statement of [body]'s own,
/// both before [first], the first thing the counts must not miss (the app's
/// start, or the first read of the requests); and one tear-down, registered
/// before [first] too, whose own statements take the hook and the predicate
/// off again, so a test that fails leaves neither to the next.
void _expectHeroChangesLeftOut(
  String path,
  FunctionExpression body,
  AstNode first,
) {
  final calls = _nodesIn<MethodInvocation>(body);
  final installs = [
    for (final call in calls)
      if (call.methodName.name == 'install' &&
          call.target?.toSource() == 'HeroChanges')
        call,
  ];
  expect(installs, hasLength(1), reason: '$path: the hook is installed once');
  expect(
    installs.single.end,
    lessThan(first.offset),
    reason: '$path: the hook hears every change the counts could see',
  );
  final sets = [
    for (final statement in _statementsOf(body))
      if (_assignmentIn(statement) ==
          'binding.excluding = () => changes.changing')
        statement,
  ];
  expect(
    sets,
    hasLength(1),
    reason:
        "$path: the test's own body sets the predicate to the changes, "
        'once',
  );
  expect(
    sets.single.offset > installs.single.end && sets.single.end < first.offset,
    isTrue,
    reason: '$path: after the hook is installed, and before the counts begin',
  );
  final tearDowns = [
    for (final call in calls)
      if (call.methodName.name == 'addTearDown' &&
          call.argumentList.toSource().contains('uninstall'))
        call,
  ];
  expect(
    tearDowns,
    hasLength(1),
    reason: '$path: one tear-down takes off the hook and the predicate',
  );
  expect(tearDowns.single.end, lessThan(first.offset));
  final tearDownBody = switch (tearDowns.single.argumentList.arguments) {
    [final FunctionExpression closure] => _statementsOf(closure),
    _ => const <Statement>[],
  };
  expect(
    [for (final statement in tearDownBody) _callIn(statement)],
    contains('changes.uninstall()'),
    reason: "$path: the tear-down's own body takes the hook off",
  );
  expect(
    [for (final statement in tearDownBody) _assignmentIn(statement)],
    contains('binding.excluding = null'),
    reason: "$path: the tear-down's own body clears the predicate",
  );
}

/// The `finally` rule over [source], the suite called [name] (M12 and N6;
/// Ruling 3E-57, M1): it fails, through `expect`, unless each install of a
/// `HomeSteps` the suite serves into a variable sits in the body of a try
/// whose `finally` holds `await <variable>.remove();` as a statement of its
/// own, so a suite that fails leaves no package installed and chosen for the
/// suites after it. `home_cached_test.dart`, which leaves the package in place
/// for the launches after its drive, is let off by that name alone. Gives
/// whether the suite serves `HomeSteps` at all.
bool _checkHomeStepsRemoved(String name, String source) {
  final unit = parseString(content: source).unit;
  final served = [
    for (final declaration in _nodesIn<VariableDeclaration>(unit))
      if (declaration.initializer?.toSource().contains('HomeSteps.serve(') ??
          false)
        declaration.name.lexeme,
  ];
  if (served.isEmpty) return false;
  if (name == _keepsHomeSteps) return true;
  for (final steps in served) {
    final installs = [
      for (final call in _nodesIn<MethodInvocation>(unit))
        if (call.methodName.name == 'install' &&
            call.target?.toSource() == steps)
          call,
    ];
    expect(installs, isNotEmpty, reason: '$name installs what it serves');
    for (final install in installs) {
      // Each try whose body holds the install, from the innermost.
      final tries = [
        for (AstNode? at = install.parent; at != null; at = at.parent)
          if (at is TryStatement &&
              install.offset >= at.body.offset &&
              install.end <= at.body.end)
            at,
      ];
      expect(
        [
          for (final attempt in tries)
            for (final statement
                in attempt.finallyBlock?.statements ?? const <Statement>[])
              statement.toSource(),
        ],
        contains('await $steps.remove();'),
        reason:
            "$name: ${install.toSource()} sits in a try whose finally's own "
            'statements remove the package, whatever the steps after it do '
            '(M12)',
      );
    }
  }
  return true;
}

/// The `finally` rule over `SyncedSteps` (plan 3H, Ruling 3H-15; M6), over
/// [source], the suite called [name]: it fails, through `expect`, unless each
/// `SyncedSteps` the suite serves into a variable is removed by a statement
/// of the `finally` of the try whose body holds `HomeSteps`' install, the
/// statement beginning `await <variable>.remove(` and passing the started
/// app's container, the app declared before that try: so a suite that fails
/// leaves no hint noted for the suites after it, and no server open. Gives
/// whether the suite serves `SyncedSteps` at all.
bool _checkSyncedStepsRemoved(String name, String source) {
  final unit = parseString(content: source).unit;
  List<String> servedBy(String call) => [
    for (final declaration in _nodesIn<VariableDeclaration>(unit))
      if (declaration.initializer?.toSource().contains(call) ?? false)
        declaration.name.lexeme,
  ];
  final served = servedBy('SyncedSteps.serve(');
  if (served.isEmpty) return false;
  final homes = servedBy('HomeSteps.serve(');
  final installs = [
    for (final call in _nodesIn<MethodInvocation>(unit))
      if (call.methodName.name == 'install' &&
          homes.contains(call.target?.toSource()))
        call,
  ];
  expect(
    installs,
    isNotEmpty,
    reason: "$name serves SyncedSteps over HomeSteps' install",
  );
  final apps = [
    for (final declaration in _nodesIn<VariableDeclaration>(unit))
      if (declaration.initializer?.toSource().contains('startApp(') ?? false)
        declaration,
  ];
  for (final steps in served) {
    for (final install in installs) {
      // Each try whose body holds the install, from the innermost.
      final tries = [
        for (AstNode? at = install.parent; at != null; at = at.parent)
          if (at is TryStatement &&
              install.offset >= at.body.offset &&
              install.end <= at.body.end)
            at,
      ];
      final removes = [
        for (final attempt in tries)
          for (final statement
              in attempt.finallyBlock?.statements ?? const <Statement>[])
            if (statement.toSource().startsWith('await $steps.remove('))
              (attempt, statement),
      ];
      expect(
        removes,
        isNotEmpty,
        reason:
            "$name: the finally of the try that holds ${install.toSource()} "
            'has a statement of its own beginning await $steps.remove(, '
            'whatever the steps after it do (M6)',
      );
      for (final (attempt, remove) in removes) {
        expect(
          [
            for (final app in apps)
              if (app.end < attempt.offset)
                'await $steps.remove(${app.name.lexeme}.container);',
          ],
          contains(remove.toSource()),
          reason:
              "$name: it passes the started app's container, the app "
              'declared before the try, so the hint is noted (M6)',
        );
      }
    }
  }
  return true;
}

/// Fails unless the shared rotating window (`rotatingWindow`, in
/// `integration_test/perf/support/rotating_window.dart`; Ruling 3E-57, M6)
/// measures as the kit idle suite's window did (plan 3C, Rulings 3C-30, 3C-65
/// and 3C-66): it counts the frame requests outside the hero's changes; asks
/// for a barrier frame once the window's end is read, and waits for it; and,
/// before it gives its counts, checks that a change started in it, that the
/// engine reported frames drawn in it and a change settled in it, that one
/// frame began between each change's fadeEnd and its settled, that no change
/// was open as it opened, and that every change that started in it settled.
/// The kit idle suite, Home's and Explore's each call it, so each one's
/// structural test runs this.
void _expectRotatingWindowChecks() {
  const path = 'integration_test/perf/support/rotating_window.dart';
  final unit = _unitOf(path);
  final declared = _nodesIn<FunctionDeclaration>(unit).singleWhere(
    (function) => function.name.lexeme == 'rotatingWindow',
    orElse: () => fail('$path declares no rotatingWindow'),
  );
  final body = declared.functionExpression;
  final calls = _nodesIn<MethodInvocation>(body);
  expect(
    _declarationOf('outside', body).initializer?.toSource(),
    allOf(
      contains('binding.requests.outside'),
      isNot(contains('binding.requests.total')),
    ),
    reason: "$path: its count is the requests outside the hero's changes",
  );
  // The barrier: asked for once the window's end is read, then waited for.
  final asked = calls.singleWhere(
    (call) => call.methodName.name == 'scheduleFrame',
    orElse: () => fail('$path asks for no barrier frame'),
  );
  expect(
    asked.offset,
    greaterThan(_declarationOf('windowEnd', body).end),
    reason: "$path: the barrier is asked for after the window's end is read",
  );
  expect(
    _declarationOf('barrier', body).initializer?.toSource(),
    startsWith('await firstFrameBuiltAfterIn('),
    reason: '$path: and waited for',
  );
  // Its checks, each before it gives its counts.
  final returns = [
    for (final statement in _nodesIn<ReturnStatement>(body))
      if (identical(_functionOf(statement), body)) statement,
  ];
  expect(returns, hasLength(1), reason: '$path: it gives its counts once');
  for (final (name, matcher, why) in [
    ('barrier', 'isNotNull', 'the barrier frame came'),
    (
      'transitions',
      'greaterThanOrEqualTo(1)',
      'a change started in the window, so it never measures a hero at rest',
    ),
    // Ruling 3E-60 (N3): the last two of its eight checks.
    (
      'drawn.length',
      'greaterThan(1)',
      'the engine reported frames drawn in the window, which its frame '
          'period is read from',
    ),
    (
      'settles',
      'isNotEmpty',
      'a change settled in the window, so a settle was checked',
    ),
    (
      'begun',
      '1',
      "one frame began between each change's fadeEnd and its settled",
    ),
    ('changingAtStart', 'isFalse', 'no change was open as the window opened'),
    (
      'settledSince',
      'transitions',
      'every change that started in the window settled',
    ),
  ]) {
    final checks = _expectsOn(calls, name);
    expect(
      [for (final check in checks) check.argumentList.arguments[1].toSource()],
      [matcher],
      reason: '$path checks it once: $why',
    );
    expect(
      checks.single.end,
      lessThan(returns.single.offset),
      reason: '$path: checked before it gives its counts ($why)',
    );
  }
  expect(
    [
      for (final guard in _guardsOf(_expectsOn(calls, 'begun').single, body))
        if (guard is ForEachParts) guard.iterable.toSource(),
    ],
    ['settles.indexed'],
    reason: "$path: each of the window's settles is checked",
  );
  final settledInWindow = [
    for (final call in calls)
      if (call.methodName.name == 'expect' &&
          call.argumentList.arguments.first.toSource().startsWith(
            'settledInWindow',
          ))
        call,
  ];
  expect(
    [
      for (final check in settledInWindow)
        check.argumentList.arguments[1].toSource(),
    ],
    ['transitions'],
    reason:
        '$path: every change settled in the window, or was the one open '
        'at its end',
  );
}

/// The memory tour's structural check over [source], a tour suite's code: it
/// fails, through `expect`, unless the tour prints `PERF_TOUR budget=done`
/// once, after its last budgeted step and before the developer page, and
/// every tab the budget counts prints its line or ends the tour.
///
/// memory_tour.sh keeps the peak once it has read the line, whatever ends the
/// tour after it, so the line comes once, after every step the budget counts
/// and before any it doesn't, the developer page the first of them (Ruling
/// 2K-22, 2J-61's carry). Nothing round a budgeted step may catch a tab's
/// throw and go on to the marker (Ruling 2K-47), and the tabs' loop holds no
/// try, continue or break at all (Ruling 2K-50), so the marker never comes
/// after part of the spec's tour.
///
/// Nor does the tabs' loop call `carryOn` (Ruling 3E-56), whose own catch
/// takes every throw of what it runs and goes on (`template_steps.dart`). The
/// tour calls it after the marker, which this allows. A catch inside a helper
/// is out of the loop's own code, so the check names each helper that takes a
/// throw: another helper that swallows one would need adding to that walk the
/// same way, by its name.
void _checkTourStructure(String source) {
  final unit = parseString(content: source).unit;
  final calls = _nodesIn<MethodInvocation>(unit);
  final tour = _nodesIn<FunctionExpression>(
    calls.singleWhere((call) => call.methodName.name == 'testWidgets'),
  ).first;
  final prints = [
    for (final call in calls)
      if (call.methodName.name == 'print') call,
  ];
  final lines = [
    for (final call in prints)
      if (call.argumentList.toSource().contains('PERF_TOUR budget=done')) call,
  ];
  expect(lines, hasLength(1), reason: 'one print gives the line');
  final line = lines.single;
  expect(
    identical(_functionOf(line), tour),
    isTrue,
    reason: "the tour's own code prints it, not a closure",
  );
  expect(
    [for (final guard in _guardsOf(line, tour)) guard.toSource()],
    isEmpty,
    reason:
        'it is printed once, whatever came before it: no loop, condition '
        'or switch decides it',
  );
  final steps = [
    for (final call in prints)
      if (call.argumentList.toSource().contains('PERF_TOUR step=')) call,
  ];
  bool budgeted(MethodInvocation step) {
    final text = step.argumentList.toSource();
    return !text.contains('budget=no') && !text.contains('action=background');
  }

  final counted = steps.where(budgeted).toList();
  expect(counted, isNotEmpty, reason: "the tabs are the budget's steps");
  for (final step in counted) {
    // The outermost loop round the step, which prints it on every pass. And
    // nothing between it and the tour that could catch a tab's throw and go
    // on to the marker, which would then come after part of the spec's tour
    // (Ruling 2K-47): no try whose body holds the step, and no function
    // but the tour.
    AstNode last = step;
    final catchers = <String>[];
    for (var at = step.parent; at != null && at != tour; at = at.parent) {
      if (at is ForStatement || at is WhileStatement || at is DoStatement) {
        last = at;
      }
      if (at is TryStatement &&
          step.offset >= at.body.offset &&
          step.end <= at.body.end) {
        catchers.add('a try');
      }
      if (at is FunctionExpression) catchers.add('a function but the tour');
    }
    expect(
      catchers,
      isEmpty,
      reason:
          '${step.argumentList.toSource()} runs in the tour\'s own code, '
          'outside any try, so a tab that throws ends the tour before the '
          'marker',
    );
    // And no try, continue or break anywhere in the tabs' loop, that
    // outermost loop (Ruling 2K-50): a try whose catch goes on, or a continue
    // or a break, would pass the walk above and still skip a tab, or sample
    // one that failed. Nor a call of carryOn, whose catch is its own (Ruling
    // 3E-56): a helper that swallows a throw is named here, by its name.
    expect(
      [
        if (last != step) ...[
          for (final statement in _nodesIn<Statement>(last))
            ?switch (statement) {
              TryStatement() => 'a try',
              ContinueStatement() => 'a continue',
              BreakStatement() => 'a break',
              _ => null,
            },
          for (final call in _nodesIn<MethodInvocation>(last))
            if (call.methodName.name == 'carryOn') 'a carryOn',
        ],
      ],
      isEmpty,
      reason:
          "the tabs' loop round ${step.argumentList.toSource()} holds no "
          'try, continue or break, nor a carryOn, which catches a throw, so a '
          'tab that throws ends the tour before the marker, and every tab '
          'prints its line (Ruling 2K-50; for a carryOn, Ruling 3E-56)',
    );
    expect(
      last.end,
      lessThan(line.offset),
      reason: '${step.argumentList.toSource()} comes before it, every pass',
    );
  }
  final developerPage = calls.singleWhere(
    (call) =>
        call.methodName.name == 'go' &&
        (call.target?.toSource().contains("page: 'developer'") ?? false),
    orElse: () => fail('the tour opens no developer page'),
  );
  expect(
    line.end,
    lessThan(developerPage.offset),
    reason: 'it comes before the developer page opens',
  );
  for (final step in steps.where((step) => !budgeted(step))) {
    expect(
      step.offset,
      greaterThan(line.end),
      reason: '${step.argumentList.toSource()} comes after it',
    );
  }
}

/// Fails unless the screen suite at [path] takes its opt-in steps for the
/// device round (Task 3F-18; Ruling 3F-95) under their defines alone:
/// - each constant of [defines] is a top-level const that reads its define,
///   false unless the build passes it;
/// - it is read in the run's own `run()` alone, which first checks the defines
///   against its form (`expectOptIn`), before it waits for anything; then,
///   right after [start], the start's last statement and so after every guard,
///   one chain of `if`s takes the defines in turn;
/// - the branch of each holds its [steps], each named there once and nowhere
///   else in the suite, and the chain's last `else` holds [flow], the steps of
///   a run with no define, each once too, and nothing else: one `switch`, each
///   of its cases one step;
/// - after the chain, whatever ran in it, come [end]'s statements alone.
void _expectOptInSteps(
  String path, {
  required Map<String, String> defines,
  required Map<String, List<String>> steps,
  required String start,
  required List<String> flow,
  required List<String> end,
}) {
  final unit = _unitOf(path);
  final run = _nodesIn<MethodDeclaration>(unit).singleWhere(
    (method) => method.name.lexeme == 'run',
    orElse: () => fail('$path declares no run'),
  );
  List<SimpleIdentifier> named(String name) => [
    for (final identifier in _nodesIn<SimpleIdentifier>(unit))
      if (identifier.name == name) identifier,
  ];
  for (final MapEntry(key: constant, value: define) in defines.entries) {
    final declaration = _declarationOf(constant, unit);
    final list = declaration.parent;
    expect(
      list is VariableDeclarationList &&
          list.isConst &&
          list.parent is TopLevelVariableDeclaration,
      isTrue,
      reason: '$constant is a const at the top of $path',
    );
    // With no defaultValue, bool.fromEnvironment is false unless defined.
    expect(
      declaration.initializer?.toSource(),
      "bool.fromEnvironment('$define')",
      reason: '$constant reads $define, by its spelling, off by default',
    );
    expect(
      named(constant).every((read) => identical(_functionOf(read), run)),
      isTrue,
      reason: '$constant is read in run() alone',
    );
  }
  final statements = (run.body as BlockFunctionBody).block.statements;
  expect(
    statements
        .takeWhile((one) => !one.toSource().contains('await '))
        .where((one) => one.toSource().startsWith('expectOptIn(')),
    hasLength(1),
    reason: 'run() checks the defines against its form before it waits',
  );
  final after = statements.indexWhere((one) => one.toSource() == start) + 1;
  expect(after, isPositive, reason: "run()'s start ends in `$start`");
  final branches = <String, AstNode>{};
  AstNode? next = after < statements.length ? statements[after] : null;
  while (next is IfStatement) {
    branches[next.expression.toSource()] = next.thenStatement;
    next = next.elseStatement;
  }
  expect(
    branches.keys,
    defines.keys,
    reason: 'one chain of ifs on the defines, right after the start',
  );
  expect(next, isNotNull, reason: "the chain's else, a run with no define");
  expect(
    [
      if (next case Block(statements: [SwitchStatement(:final members)]))
        for (final member in members)
          for (final one in member.statements) one.toSource(),
    ],
    [for (final step in flow) 'await $step();'],
    reason:
        "a run with no define takes its form's step and nothing else: the "
        "chain's else is one switch, each case its step alone",
  );
  expect(
    [for (final one in statements.skip(after + 1)) one.toSource()],
    end,
    reason: "run()'s end follows the chain, whatever ran in it",
  );
  for (final (branch, names) in [
    for (final MapEntry(key: constant, value: names) in steps.entries)
      (branches[constant]!, names),
    (next!, flow),
  ]) {
    for (final name in names) {
      final calls = named(name);
      expect(calls, hasLength(1), reason: '$path names $name once');
      final call = calls.single;
      expect(
        call.parent is MethodInvocation &&
            identical(_functionOf(call), run) &&
            call.offset > branch.offset &&
            call.end < branch.end,
        isTrue,
        reason: '$name is called in run(), in its own branch alone',
      );
    }
  }
}

void main() {
  test('there are 33 suites, 26 of which start the app', () {
    final suites = _suites();
    expect(suites.keys, hasLength(33));
    expect(
      [
        for (final MapEntry(key: name, value: source) in suites.entries)
          if (source.contains('startApp(')) name,
      ],
      unorderedEquals(_startUpSuites),
      reason:
          'the 26 start the real app through startApp, and the seven '
          'others start none',
    );
  });

  test('ui_isolate_test traces its after-start window only when the drive '
      'passes --dart-define=PERF_TRACE_UI=true', () {
    final source = _suites()['ui_isolate_test.dart']!;
    // With no defaultValue, bool.fromEnvironment is false unless defined.
    final define = RegExp(
      r"const (\w+) = bool\.fromEnvironment\('PERF_TRACE_UI'\);",
    ).firstMatch(source);
    expect(define, isNotNull, reason: 'the switch is off by default');
    expect(
      RegExp(r'traceAction\(').allMatches(source),
      hasLength(1),
      reason: 'one trace',
    );
    expect(
      source,
      matches(
        RegExp(
          'if \\(${define![1]}\\) \\{\\s*await binding\\.traceAction\\(\\s*'
          r"afterStart,\s*streams: const \['Dart', 'Embedder', 'GC'\],\s*"
          r"reportKey: 'ui_after_start',",
        ),
      ),
      reason:
          'the trace runs under the switch, over the after-start window, with '
          'the streams of Ruling F5, under the key the README names',
    );
  });

  test('a traced run reports under ui_traced, with the window and its worst '
      "gap on the trace's clock, and never under the judged ui", () {
    final source = _suites()['ui_isolate_test.dart']!;
    final define = RegExp(
      r"const (\w+) = bool\.fromEnvironment\('PERF_TRACE_UI'\);",
    ).firstMatch(source)![1];
    expect(
      source,
      matches(
        RegExp("reportPerf\\(\\s*binding,\\s*$define \\? 'ui_traced' : 'ui',"),
      ),
      reason:
          'the define off reports ui, which Judging reads, and on '
          "ui_traced, so a traced run's slower numbers never replace it",
    );
    expect(
      source,
      matches(
        RegExp(
          'if \\($define\\) \\.\\.\\.\\{\\s*'
          r"'after_start_window_at_trace_us': afterStartAt,\s*"
          r"'after_start_worst_gap_at_trace_us':\s*"
          r'afterStartAt \+ worstGapStart\.inMicroseconds,',
        ),
      ),
      reason:
          "only a traced run gives the window's start and its worst gap's on "
          "the trace's clock, which the README checks the trace's first event "
          'against',
    );
    for (final list in ['android', 'desktop', 'tour']) {
      expect(
        File('tool/perf/require/$list.txt').readAsLinesSync(),
        everyElement(isNot(startsWith('ui_traced.'))),
        reason: "a traced run's numbers are reported only ($list.txt)",
      );
    }
  });

  test(
    "ui_isolate_test reports every ui metric android.txt requires before "
    "the steps over 2J's screens, and their gaps apart, after them, so a "
    'step that fails loses none of what the budget judges (Ruling 2J-57)',
    () {
      final source = _suites()['ui_isolate_test.dart']!;
      final steps = source.indexOf('TemplateSteps.serve(');
      expect(steps, isPositive, reason: 'the suite serves the template');
      final reports = [
        for (final report in RegExp(r'reportPerf\(').allMatches(source))
          report.start,
      ];
      expect(
        reports,
        hasLength(3),
        reason:
            "two reports before the steps, the start's gaps and the "
            "switches', and one after them",
      );
      expect(reports[1], lessThan(steps));
      expect(reports.last, greaterThan(steps));
      final before = source.substring(reports.first, steps);
      final after = source.substring(reports.last);
      // The start's gaps are reported before HomeSteps' install, so a package
      // that never turns ready loses none of them, and the switches' gap once
      // the five are measured (Ruling 3E-57, M5). reportPerf merges each
      // report into the one name.
      const path = 'integration_test/perf/ui_isolate_test.dart';
      final body = _testBodyOf(_unitOf(path), path);
      final calls = _nodesIn<MethodInvocation>(body);
      List<String> keysOf(MethodInvocation report) => [
        if (report.argumentList.arguments[2] case SetOrMapLiteral(
          :final elements,
        ))
          for (final element in elements)
            if (element case MapLiteralEntry(
              key: SimpleStringLiteral(:final value),
            ))
              value,
      ];
      final reported = [
        for (final call in calls)
          if (call.methodName.name == 'reportPerf') call,
      ];
      final install = calls.singleWhere(
        (call) =>
            call.methodName.name == 'install' &&
            call.target?.toSource() == 'home',
        orElse: () => fail("it installs no HomeSteps' package"),
      );
      final switches = _nodesIn<ForStatement>(body)
          .singleWhere((loop) => loop.body.toSource().contains('goTab('));
      final start = reported.singleWhere(
        (call) => keysOf(call).contains('after_start_max_gap_ms'),
      );
      expect(
        keysOf(start),
        containsAll([
          'to_shell_max_gap_ms',
          'after_start_max_gap_ms',
          'after_start_worst_gap_at_ms',
        ]),
        reason: "the start's gaps, reported together",
      );
      expect(
        start.end,
        lessThan(install.offset),
        reason:
            "the start's gaps are reported before HomeSteps' install, which "
            'can fail',
      );
      final switched = reported.singleWhere(
        (call) => keysOf(call).contains('tab_switch_max_gap_ms'),
      );
      expect(keysOf(switched), ['tab_switch_max_gap_ms']);
      expect(
        switched.offset,
        greaterThan(switches.end),
        reason: "the switches' gap once the five are measured",
      );
      final required = [
        for (final line in File(
          'tool/perf/require/android.txt',
        ).readAsLinesSync())
          if (line.startsWith('ui.')) line.substring('ui.'.length),
      ];
      expect(required, isNotEmpty);
      for (final metric in required) {
        expect(
          before,
          contains("'$metric'"),
          reason: '$metric is reported before a step can fail',
        );
      }
      for (final metric in [
        'extensions_max_gap_ms',
        'search_results_max_gap_ms',
        'search_return_max_gap_ms',
        'title_max_gap_ms',
      ]) {
        expect(after, contains("'$metric'"), reason: metric);
        expect(before, isNot(contains("'$metric'")), reason: metric);
      }
    },
  );

  test("memory_tour_test carries on past a failed step over 2J's screens, "
      'to the player and the background, and fails with it only after '
      'PERF_TOUR done, so the peak and the samples after them are still '
      'taken (Ruling 2J-57)', () {
    final calls = _callsIn('integration_test/perf/memory_tour_test.dart');
    MethodInvocation printOf(String line) => calls.singleWhere(
      (call) =>
          call.methodName.name == 'print' &&
          call.argumentList.toSource().contains(line),
    );
    final stepLines = [
      for (final step in [
        'extensions',
        'search-template',
        'title-template',
        'play-template',
      ])
        printOf('PERF_TOUR step=$step budget=no'),
    ];
    final carried = calls.where((call) => call.methodName.name == 'carryOn');
    expect(carried, isNotEmpty, reason: "the steps run under carryOn");
    final steps = carried.singleWhere(
      (call) =>
          call.offset < stepLines.first.offset &&
          stepLines.first.end < call.end,
      orElse: () => fail("no carryOn runs the steps over 2J's screens"),
    );
    for (final line in stepLines) {
      expect(
        line.offset > steps.offset && line.end < steps.end,
        isTrue,
        reason: '${line.argumentList.toSource()} runs under the one carryOn',
      );
    }
    for (final line in [
      printOf('PERF_TOUR step=player budget=no'),
      printOf('PERF_TOUR step=background action=background'),
      printOf('PERF_TOUR done'),
    ]) {
      expect(
        line.offset,
        greaterThan(steps.end),
        reason:
            '${line.argumentList.toSource()} comes after the steps, and runs '
            'whatever came of them',
      );
    }
    final thrown = calls.singleWhere(
      (call) => call.methodName.name == 'throwAgain',
      orElse: () => fail('the kept failure is never thrown'),
    );
    expect(
      thrown.offset,
      greaterThan(printOf('PERF_TOUR done').end),
      reason: 'the tour fails with the step only after done',
    );
  });

  // Ruling 2J-61: the test above checks where the lines are, and a tour that
  // left after its steps failed would pass it. This one checks that the tour
  // reaches them whatever came of the steps.
  test('memory_tour_test reaches the player, the background and PERF_TOUR '
      'done whatever came of its steps over 2J\'s screens: no return of its '
      'own before done, and no check of the kept failure round those lines '
      '(Ruling 2J-61)', () {
    final unit = parseString(
      content: File('integration_test/perf/memory_tour_test.dart')
          .readAsStringSync(),
    ).unit;
    final calls = _nodesIn<MethodInvocation>(unit);
    final tour = _nodesIn<FunctionExpression>(
      calls.singleWhere((call) => call.methodName.name == 'testWidgets'),
    ).first;
    MethodInvocation printOf(String line) => calls.singleWhere(
      (call) =>
          call.methodName.name == 'print' &&
          call.argumentList.toSource().contains(line),
    );
    final done = printOf('PERF_TOUR done');
    expect(
      [
        for (final ret in _nodesIn<ReturnStatement>(tour.body))
          if (identical(_functionOf(ret), tour) && ret.offset < done.offset)
            ret.toSource(),
      ],
      isEmpty,
      reason: 'a return before done would leave the samples untaken',
    );
    // The kept failure: what the carryOn round the steps gives.
    final steps = calls.firstWhere(
      (call) =>
          call.methodName.name == 'carryOn' &&
          call.argumentList.toSource().contains(
            'PERF_TOUR step=extensions budget=no',
          ),
      orElse: () => fail("no carryOn runs the steps over 2J's screens"),
    );
    AstNode? at = steps;
    while (at != null && at is! VariableDeclaration) {
      at = at.parent;
    }
    final kept = (at as VariableDeclaration?)?.name.lexeme;
    expect(kept, isNotNull, reason: 'the kept failure is held in a variable');
    final mentions = RegExp('\\b$kept\\b');
    for (final line in [
      printOf('PERF_TOUR step=player budget=no'),
      printOf('PERF_TOUR step=background action=background'),
      done,
    ]) {
      expect(identical(_functionOf(line), tour), isTrue);
      for (final guard in _guardsOf(line, tour)) {
        expect(
          guard.toSource(),
          isNot(contains(mentions)),
          reason:
              '${line.argumentList.toSource()} runs whatever came of the '
              'steps',
        );
      }
    }
  });

  // Rulings 2K-22, 2K-47 and 2K-50, over the tour: _checkTourStructure.
  test('the tour prints PERF_TOUR budget=done once, after its last budgeted '
      'step and before the developer page', () {
    _checkTourStructure(
      File('integration_test/perf/memory_tour_test.dart').readAsStringSync(),
    );
  });

  // Ruling 2K-50 (T5c, task-2K-11-review.md): tours planted from the real one,
  // each in its tabs' loop at the two lines that open a tab, run through the
  // check above. A try there whose catch goes on, or a continue or a break,
  // skips a tab with no line and no sample, or samples one that failed, and
  // the marker then comes after part of the spec's tour. So does a carryOn
  // round the tab's open, whose catch is the helper's (Ruling 3E-56).
  test("a try, a continue or a break inside the tour's tabs' loop fails the "
      'structural check', () {
    final source = File('integration_test/perf/memory_tour_test.dart')
        .readAsStringSync();
    // The tour as it is passes, so each failure below is its plant's.
    _checkTourStructure(source);
    const open =
        '      container.read(appNavigatorProvider).goTab(destination);\n'
        '      await waitForIdle(binding);\n';
    expect(
      open.allMatches(source),
      hasLength(1),
      reason:
          "the tabs' loop opens a tab with these two lines, and nothing "
          'else does',
    );
    final planted = {
      // T5c: a try round goTab and waitForIdle whose catch continues.
      'T5c': (
        '      try {\n'
            '        container.read(appNavigatorProvider).goTab(destination);\n'
            '        await waitForIdle(binding);\n'
            '      } on Object catch (_) {\n'
            '        continue;\n'
            '      }\n',
        ['a try', 'a continue'],
      ),
      // The same try, its catch going on to the tab's line.
      'a try whose catch goes on': (
        '      try {\n'
            '        container.read(appNavigatorProvider).goTab(destination);\n'
            '        await waitForIdle(binding);\n'
            '      } on Object catch (_) {}\n',
        ['a try'],
      ),
      'a continue': (
        '      if (destination == AppDestination.explore) continue;\n$open',
        ['a continue'],
      ),
      'a break': (
        '      if (destination == AppDestination.library) break;\n$open',
        ['a break'],
      ),
      // A carryOn round the tab's open (Ruling 3E-56): it catches the tab's
      // throw, prints it and goes on, as a try's catch would.
      'a carryOn': (
        "      await carryOn('the tab', () async {\n"
            '        container.read(appNavigatorProvider).goTab(destination);\n'
            '        await waitForIdle(binding);\n'
            '      });\n',
        ['a carryOn'],
      ),
    };
    for (final MapEntry(key: name, value: (code, found)) in planted.entries) {
      expect(
        () => _checkTourStructure(source.replaceFirst(open, code)),
        throwsA(
          isA<TestFailure>().having(
            (e) => e.message,
            'message',
            allOf(
              contains("Actual: [${found.map((f) => "'$f'").join(', ')}]"),
              contains('Ruling 2K-50'),
            ),
          ),
        ),
        reason: name,
      );
    }
  });

  // memory_tour.sh names a sample by its step line and counts it into the budget
  // unless the line says `budget=no`, so each tab's line is its name alone.
  test('one loop walks the tabs, Home twice, and prints one line a tab, its '
      'name alone', () {
    final unit = parseString(
      content: File('integration_test/perf/memory_tour_test.dart')
          .readAsStringSync(),
    ).unit;
    final tour = _nodesIn<FunctionExpression>(
      _nodesIn<MethodInvocation>(unit)
          .singleWhere((call) => call.methodName.name == 'testWidgets'),
    ).first;
    final loops = [
      for (final loop in _nodesIn<ForStatement>(tour.body))
        if (loop.forLoopParts
            case ForEachPartsWithDeclaration(
              :final loopVariable,
              :final iterable,
            )
            when iterable.toSource().contains('AppDestination.home'))
          (loop, loopVariable.name.lexeme, iterable),
    ];
    expect(loops, hasLength(1), reason: 'one loop walks the tabs');
    final (loop, tab, tabs) = loops.single;
    expect(
      RegExp(r'AppDestination\.home\b').allMatches(tabs.toSource()),
      hasLength(2),
      reason: 'Home comes twice',
    );
    final lines = [
      for (final call in _nodesIn<MethodInvocation>(loop.body))
        if (call.methodName.name == 'print' &&
            call.argumentList.toSource().contains('PERF_TOUR step='))
          call,
    ];
    expect(lines, hasLength(1), reason: "one line a tab, Home's among them");
    expect(
      lines.single.argumentList.arguments.single.toSource(),
      "'PERF_TOUR step=\${$tab.name}'",
    );
  });

  // Rulings 2I-25 and 2I-26 (the 2I-1 review's Minor 2, and its re-review's
  // Minor 5): play-template asks for the WAV before the player step opens its
  // own player, so the player step's wait for its request counts from the
  // count read after every earlier step and before that open (Ruling 2I-12).
  // A wait for the count to be above 0, or past a read taken before
  // play-template, would be met at once, and the player's sample, D16's,
  // could come before its media plays. The suite runs on a device only, so
  // this reads its syntax tree, as the cases above do.
  test("memory_tour_test's player step waits for the WAV's request count to "
      'pass a read of it taken after the steps before it and before its own '
      'openPlayer, not for it to be above 0, which play-template has already '
      'made true (Rulings 2I-25 and 2I-26)', () {
    final unit = parseString(
      content: File('integration_test/perf/memory_tour_test.dart')
          .readAsStringSync(),
    ).unit;
    final calls = _nodesIn<MethodInvocation>(unit);
    final line = calls.singleWhere(
      (call) =>
          call.methodName.name == 'print' &&
          call.argumentList.toSource().contains(
            'PERF_TOUR step=player budget=no',
          ),
    );
    final open = calls.lastWhere(
      (call) => call.methodName.name == 'openPlayer' && call.end < line.offset,
      orElse: () => fail("no openPlayer comes before the player step's line"),
    );
    final waits = [
      for (final call in calls)
        if (call.methodName.name == 'pollUntil' &&
            call.offset > open.end &&
            call.end < line.offset &&
            call.argumentList.toSource().contains('silenceRequests'))
          call,
    ];
    expect(
      waits,
      hasLength(1),
      reason: "one wait, after the open, for the player step's WAV request",
    );
    final comparison = _nodesIn<BinaryExpression>(waits.single).singleWhere(
      (expression) =>
          expression.leftOperand.toSource().endsWith('.silenceRequests'),
      orElse: () => fail('the wait compares no request count'),
    );
    expect(comparison.operator.lexeme, '>');
    final against = comparison.rightOperand;
    expect(
      against,
      isA<SimpleIdentifier>(),
      reason:
          'the count is compared with a read of it, not with '
          '${against.toSource()}',
    );
    final name = (against as SimpleIdentifier).name;
    final reads = [
      for (final declaration in _nodesIn<VariableDeclaration>(unit))
        if (declaration.name.lexeme == name &&
            declaration.end < open.offset &&
            identical(_functionOf(declaration), _functionOf(open)))
          declaration,
    ];
    expect(
      reads,
      isNotEmpty,
      reason: '$name is read in the tour before its openPlayer',
    );
    final read = reads.last;
    expect(
      read.initializer?.toSource(),
      endsWith('.silenceRequests'),
      reason: '$name is the request count as it stood before the open',
    );
    // Ruling 2I-26 (the re-review's Minor 5): a read taken before an earlier
    // step, such as one at the test's top, would count play-template's
    // requests, and the wait would be met at once. So no step's line lies
    // between the read and the open.
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'print' &&
              call.argumentList.toSource().contains('PERF_TOUR step=') &&
              call.offset > read.end &&
              call.end < open.offset)
            call.argumentList.toSource(),
      ],
      isEmpty,
      reason:
          '$name is read after every earlier step, so that no other '
          "step's request counts toward the player step's wait",
    );
  });

  // Ruling 2J-61, and Ruling 2J-57's M2: the title wait looks for the page
  // until it is there, then asks only its load, so a probe round the
  // wait measures the page, not the harness. Its helper is tested on its own
  // (template_steps_test.dart); this checks that the step uses it.
  test('TemplateSteps.openFirstTitle waits through untilFoundAndLoaded: the '
      "widget tree is walked only in that wait's find, its loaded asks the "
      'page\'s own load, and nothing else polls (Ruling 2J-61)', () {
    final unit = parseString(
      content: File('integration_test/perf/support/template_steps.dart')
          .readAsStringSync(),
    ).unit;
    final method = _nodesIn<MethodDeclaration>(unit)
        .singleWhere((method) => method.name.lexeme == 'openFirstTitle');
    final calls = _nodesIn<MethodInvocation>(method.body);
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'pollUntil') call.toSource(),
      ],
      isEmpty,
      reason: 'it polls through the helper alone',
    );
    final wait = calls.singleWhere(
      (call) => call.methodName.name == 'untilFoundAndLoaded',
      orElse: () => fail('openFirstTitle does not wait through the helper'),
    );
    final arguments = wait.argumentList.arguments;
    final find = arguments.singleWhere(
      (argument) => argument.toSource().startsWith('find:'),
    );
    final loaded = arguments.singleWhere(
      (argument) => argument.toSource().startsWith('loaded:'),
    );
    final walks = [
      for (final name in _nodesIn<SimpleIdentifier>(method.body))
        if (name.name == '_titlePages') name,
    ];
    expect(walks, isNotEmpty, reason: 'the page is looked for in the tree');
    for (final walk in walks) {
      expect(
        walk.offset >= find.offset && walk.end <= find.end,
        isTrue,
        reason: 'the tree is walked in the wait\'s find alone',
      );
    }
    expect(loaded.toSource(), contains('_container.read(page.load)'));
  });

  test('the 26 start-up suites start the app through startApp, and '
      'none repeats a step of it', () {
    final suites = _suites();
    expect(suites.keys, containsAll(_startUpSuites), reason: 'all 23 are');
    for (final name in _startUpSuites) {
      final source = suites[name]!;
      expect(
        source,
        matches(RegExp(r'await startApp\(\s*tester,\s*binding')),
        reason: name,
      );
      expect(source, contains('app.restore();'), reason: name);
      for (final step in [
        'expectPreviewApp(',
        'expectTestApp(',
        'bootstrap(',
        'ErrorWidget.builder',
        'debugPrint',
        "what: 'the shell'",
        "what: 'first idle'",
        'ProviderScope.containerOf',
        'startupTimelineProvider',
      ]) {
        expect(
          source,
          isNot(contains(step)),
          reason: '$name repeats "$step", which startApp does',
        );
      }
    }
  });

  // M13 (Ruling 3E-18): every suite that starts the real app writes the app's
  // own data, the four that install a package among them, so startApp checks
  // that the build isn't the production app, before anything of the start: the
  // preview app or a test's own, on every system.
  test("startApp checks first that it runs as the preview app or a test's "
      'own', () {
    const path = 'integration_test/perf/support/start_app.dart';
    final unit = _unitOf(path);
    final startApp = _nodesIn<FunctionDeclaration>(unit).singleWhere(
      (function) => function.name.lexeme == 'startApp',
      orElse: () => fail('$path declares no startApp'),
    );
    final statements = _statementsOf(startApp.functionExpression);
    expect(statements, isNotEmpty, reason: 'startApp has a body of its own');
    expect(
      statements.first.toSource(),
      'await expectTestApp();',
      reason:
          "its first statement, before it notes the error capture's hooks or "
          'calls bootstrap(): a suite on any other app would write that '
          "app's data",
    );
    expect(
      [
        for (final call in _nodesIn<MethodInvocation>(startApp))
          if (call.methodName.name == 'expectTestApp') call.toSource(),
      ],
      hasLength(1),
      reason: 'once',
    );
  });

  // M12 and N6 (Ruling 3E-18): a suite that installs HomeSteps' package and
  // then fails would leave it installed and chosen for the suites after it,
  // the nightly's among them, so every install sits in a try whose finally
  // removes it. home_cached_test alone leaves it in place, for the launches
  // after its drive, and its script clears the app's data at its end. The
  // rule names it whether or not its file exists yet (Task 3E-11b), and holds
  // every other suite to it either way. It runs over planted suites too, so
  // its exception can't widen past that one name unseen (Ruling 3E-57, M1).
  test('every suite that installs HomeSteps removes it in a finally, but '
      'home_cached_test, named as the one exception', () {
    final installers = <String>[];
    for (final file in Directory('integration_test/perf').listSync()) {
      if (file is! File || !file.path.endsWith('_test.dart')) continue;
      final name = file.uri.pathSegments.last;
      if (_checkHomeStepsRemoved(name, file.readAsStringSync())) {
        installers.add(name);
      }
    }
    expect(
      installers,
      containsAll([
        'home_dpad_hold_test.dart',
        'home_idle_test.dart',
        'memory_home_test.dart',
        'ui_isolate_test.dart',
      ]),
      reason: "the four suites over Home's real provider install it",
    );
    // Planted suites, each installing outside any try, and removing after.
    const outside = """
void main() {
  testWidgets('a suite', (tester) async {
    final home = await HomeSteps.serve();
    await home.install(app.container);
    await home.choose();
    await home.remove();
  });
}
""";
    expect(
      _checkHomeStepsRemoved(_keepsHomeSteps, outside),
      isTrue,
      reason: 'home_cached_test, the one exception, may leave it installed',
    );
    for (final name in [
      'other_cached_test.dart',
      'home_cached_test_two.dart',
      'memory_home_test.dart',
    ]) {
      expect(
        () => _checkHomeStepsRemoved(name, outside),
        throwsA(
          isA<TestFailure>().having(
            (failure) => failure.message,
            'message',
            contains('await home.remove();'),
          ),
        ),
        reason: '$name is no exception: the rule names one suite alone',
      );
    }
    // And one that removes in a finally passes, whatever its name.
    const inFinally = """
void main() {
  testWidgets('a suite', (tester) async {
    final home = await HomeSteps.serve();
    try {
      await home.install(app.container);
    } finally {
      await home.remove();
    }
  });
}
""";
    expect(_checkHomeStepsRemoved('other_cached_test.dart', inFinally), isTrue);
  });

  // Plan 3H (Ruling 3H-15; M6): the finally rule covers SyncedSteps. Its
  // remove notes Home's synced-row hint false through the app's container, so
  // the next suite starts with no reserved slot, then closes its servers; so
  // it sits in the finally that removes HomeSteps' package, whose try holds
  // the install, the app started before it. Each suite serves its steps
  // before the app starts, closes them in a tear-down registered at once, and
  // starts the app on their overrides.
  test('every suite that serves SyncedSteps removes it in the finally of the '
      "try that holds HomeSteps' install, the statement beginning await "
      '<steps>.remove(', () {
    final servers = <String>[];
    for (final file in Directory('integration_test/perf').listSync()) {
      if (file is! File || !file.path.endsWith('_test.dart')) continue;
      final name = file.uri.pathSegments.last;
      if (_checkSyncedStepsRemoved(name, file.readAsStringSync())) {
        servers.add(name);
      }
    }
    expect(
      servers,
      unorderedEquals(_plan3eSuites),
      reason: "Home's idle, hold and memory check serve the synced row",
    );
    for (final name in servers) {
      final path = 'integration_test/perf/$name';
      final unit = _unitOf(path);
      final body = _testBodyOf(unit, path);
      final statements = _statementsOf(body);
      final served = statements.indexWhere(
        (statement) => statement.toSource().contains('SyncedSteps.serve('),
      );
      expect(served, isNot(-1), reason: "$name serves it in the test's body");
      final steps = (statements[served] as VariableDeclarationStatement)
          .variables
          .variables
          .single
          .name
          .lexeme;
      expect(
        statements[served + 1].toSource(),
        'addTearDown($steps.close);',
        reason: '$name closes its servers in a tear-down registered at once',
      );
      final start = statements.indexWhere(
        (statement) =>
            statement.toSource().startsWith('final app = await startApp('),
      );
      expect(start, greaterThan(served), reason: '$name serves, then starts');
      final startApp = _nodesIn<MethodInvocation>(statements[start])
          .firstWhere((call) => call.methodName.name == 'startApp');
      expect(
        _namedIn(startApp)['overrides']?.toSource(),
        '$steps.overrides',
        reason: '$name starts the app on its overrides',
      );
    }
    // Planted suites: one that never removes it, one that removes it after
    // the try, one that removes it in another try's finally, and one that
    // passes no container, so no hint is noted.
    String suite(String steps) =>
        """
void main() {
  testWidgets('a suite', (tester) async {
    final home = await HomeSteps.serve();
    addTearDown(home.close);
    final synced = await SyncedSteps.serve();
    addTearDown(synced.close);
    final app = await startApp(tester, binding, overrides: synced.overrides);
$steps
  });
}
""";
    for (final (what, steps) in [
      (
        'never removes it',
        '''
    try {
      await home.install(app.container);
    } finally {
      await home.remove();
    }''',
      ),
      (
        'removes it after the try',
        '''
    try {
      await home.install(app.container);
    } finally {
      await home.remove();
    }
    await synced.remove(app.container);''',
      ),
      (
        "removes it in another try's finally",
        '''
    try {
      await home.install(app.container);
    } finally {
      await home.remove();
    }
    try {
      await home.choose();
    } finally {
      await synced.remove(app.container);
    }''',
      ),
      (
        'passes no container',
        '''
    try {
      await home.install(app.container);
    } finally {
      await home.remove();
      await synced.remove(null);
    }''',
      ),
    ]) {
      expect(
        () => _checkSyncedStepsRemoved('planted_test.dart', suite(steps)),
        throwsA(
          isA<TestFailure>().having(
            (failure) => failure.message,
            'message',
            contains('await synced.remove('),
          ),
        ),
        reason: 'a suite that $what',
      );
    }
    // And one that removes it in the install's finally passes.
    expect(
      _checkSyncedStepsRemoved(
        'planted_test.dart',
        suite('''
    try {
      await home.install(app.container);
      await home.choose();
    } finally {
      await home.remove();
      await synced.remove(app.container);
    }'''),
      ),
      isTrue,
    );
  });

  // Ruling 3E-64(b) (the final review's I2): HOME-SCREEN writes two history
  // rows, and the exit's round drives the perf suites on the same install
  // after it, where a Continue watching rail would move Home's first
  // provider row down. So its finally takes both rows back, whatever the run
  // found, beside HomeSteps' own clean-up: the keys it removes are the keys
  // its start writes, from one list.
  test("HOME-SCREEN's finally removes the two history rows its start wrote, "
      'whatever the run found, beside HomeSteps.remove', () {
    const path = 'integration_test/home/home_screen_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    // The try whose finally prints the line: what runs however the run ends.
    final ends = [
      for (final attempt in _nodesIn<TryStatement>(body))
        if (attempt.finallyBlock?.toSource().contains("print('HOME-SCREEN ") ??
            false)
          attempt,
    ];
    expect(ends, hasLength(1), reason: 'one try ends the run');
    expect(
      [
        for (final statement in ends.single.finallyBlock!.statements)
          statement.toSource(),
      ],
      containsAllInOrder([
        "print('HOME-SCREEN \${jsonEncode(line)}');",
        'await _removeHistory(app, steps);',
        'await steps?.remove();',
      ]),
      reason:
          "the finally's own statements take the rows back after the line, "
          "beside HomeSteps' package",
    );
    expect(
      [
        for (final assignment in _nodesIn<AssignmentExpression>(body))
          if (assignment.leftHandSide.toSource() == 'app')
            assignment.rightHandSide.toSource(),
      ],
      ['await _startApp(tester, served.plainOrigins)'],
      reason: 'app is the app the run started, set as it starts',
    );
    // The removal: each key of the one list, through the app's history store.
    final removal = _nodesIn<FunctionDeclaration>(unit).singleWhere(
      (function) => function.name.lexeme == '_removeHistory',
      orElse: () => fail('$path declares no _removeHistory'),
    );
    final loops = _nodesIn<ForStatement>(removal);
    expect(loops, hasLength(1), reason: 'one loop over the keys');
    final parts = loops.single.forLoopParts;
    expect(
      parts is ForEachParts ? parts.iterable.toSource() : null,
      '_historyKeys(steps)',
      reason: 'every key the start writes',
    );
    final removes = [
      for (final call in _nodesIn<MethodInvocation>(loops.single.body))
        if (call.methodName.name == 'remove') call,
    ];
    expect(
      [
        for (final call in removes)
          (call.target?.toSource(), call.argumentList.toSource()),
      ],
      [('container.read(historyStoreProvider)', '(key)')],
      reason: "each removed through the app's history store",
    );
    // The start writes its rows under those keys and no others: the two
    // keys of the list, one for each of its two saves.
    final keys = _nodesIn<FunctionDeclaration>(unit).singleWhere(
      (function) => function.name.lexeme == '_historyKeys',
      orElse: () => fail('$path declares no _historyKeys'),
    );
    final listed = _nodesIn<ListLiteral>(keys);
    expect(listed, hasLength(1), reason: 'one list of keys');
    expect(listed.single.elements, hasLength(2), reason: 'two rows');
    final start = _nodesIn<MethodDeclaration>(unit).singleWhere(
      (method) => method.name.lexeme == '_history',
      orElse: () => fail('$path declares no _history'),
    );
    final bound = _nodesIn<PatternVariableDeclaration>(start);
    expect(
      [for (final declaration in bound) declaration.expression.toSource()],
      ['_historyKeys(steps)'],
      reason: 'the start reads its keys from the same list',
    );
    final names = [
      for (final variable in _nodesIn<DeclaredVariablePattern>(bound.single))
        variable.name.lexeme,
    ];
    final saved = [
      for (final call in _nodesIn<MethodInvocation>(start))
        if (call.methodName.name == 'saveProgress')
          for (final argument in _nodesIn<NamedArgument>(call))
            if (argument.name.lexeme == 'titleUrl')
              argument.argumentExpression.toSource(),
    ];
    expect(saved, names, reason: 'each save under a key of the list, in turn');
    expect(names, hasLength(2));
  });

  // Ruling 3F-28, as Ruling 3E-64(b) pins HOME-SCREEN's: EXPLORE-SCREEN's
  // end, in the finally of the one try round its run, whatever the run
  // found. key_files is counted first, before anything is taken back:
  // filesHolding over the app's support folder for TMDB's stand-in's made-up
  // key, every file read, executables included (Ruling 3F-30), in a try of
  // its own whose failure prints an EXPLORE_SCREEN line by its type and gives
  // null. Then the line prints; then ExploreSteps writes Explore's mode,
  // language and title language back (reset), so no later suite on the same
  // install starts in Anime mode and asks the real AniList, and stops its
  // servers (close), neither of which throws. Nothing else runs before them
  // that could throw past them. The perf suites' rule case reads
  // integration_test/perf alone, so this is the suite's own pin.
  test("EXPLORE-SCREEN's finally counts key_files, prints its line, then "
      "resets Explore's preferences and closes ExploreSteps, whatever the run "
      'found', () {
    const path = 'integration_test/explore/explore_screen_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    // The try whose finally prints the line: what runs however the run ends.
    final ends = [
      for (final attempt in _nodesIn<TryStatement>(body))
        if (attempt.finallyBlock?.toSource().contains(
              "print('EXPLORE-SCREEN ",
            ) ??
            false)
          attempt,
    ];
    expect(ends, hasLength(1), reason: 'one try ends the run');
    final end = ends.single;
    expect(
      end.catchClauses,
      isEmpty,
      reason: 'what the run found fails it, once the finally has run',
    );
    expect(
      [
        for (final statement in end.finallyBlock!.statements)
          statement.toSource(),
      ],
      [
        "line['key_files'] = _keyFilesOf(app, steps);",
        "print('EXPLORE-SCREEN \${jsonEncode(line)}');",
        'if (app != null) await steps?.reset(app);',
        'await steps?.close();',
        'ErrorWidget.builder = errorWidgetBuilder;',
        'debugPrint = debugPrintBefore;',
      ],
      reason:
          "the count, the line, ExploreSteps' reset, then its close, with "
          'nothing before them that could throw past them; then what '
          'bootstrap() replaced put back',
    );
    // The run starts by refusing any app but the preview one, and runs
    // inside the try, so the finally follows whatever it found.
    expect(
      end.body.statements.first.toSource(),
      'await expectPreviewApp();',
      reason: "the preview app's data alone, before anything is written",
    );
    expect(
      [
        for (final call in _nodesIn<MethodInvocation>(end.body))
          if (call.methodName.name == 'run') call.toSource(),
      ],
      hasLength(1),
      reason: 'the run inside the try',
    );
    // app is the app the run started, set as it starts; steps the
    // ExploreSteps it served, set as they are served.
    List<String> assigned(String name) => [
      for (final assignment in _nodesIn<AssignmentExpression>(body))
        if (assignment.leftHandSide.toSource() == name)
          assignment.rightHandSide.toSource(),
    ];
    expect(assigned('app'), [
      'await startRealApp(tester, served.overrides)',
    ], reason: "app is the app the run started over ExploreSteps' overrides");
    expect(assigned('steps'), [
      'await ExploreSteps.serve()',
    ], reason: 'steps are the ExploreSteps the run served');
    // The count: the app's support folder, for the stand-in's made-up key,
    // every file read, executables included; never a throw.
    final count = _nodesIn<FunctionDeclaration>(unit).singleWhere(
      (function) => function.name.lexeme == '_keyFilesOf',
      orElse: () => fail('$path declares no _keyFilesOf'),
    );
    final scans = [
      for (final call in _nodesIn<MethodInvocation>(count))
        if (call.methodName.name == 'filesHolding') call,
    ];
    expect(
      [for (final scan in scans) scan.argumentList.toSource()],
      ['(app.read(appSupportDirectoryProvider), steps.debugTmdb.key)'],
      reason:
          "the app's support folder, for TMDB's stand-in's made-up key, every "
          "file read, executables included: filesHolding's default (Ruling "
          '3F-30)',
    );
    final attempts = _nodesIn<TryStatement>(count);
    expect(attempts, hasLength(1), reason: 'the count in a try');
    final attempt = attempts.single;
    expect(
      scans.single.offset > attempt.body.offset &&
          scans.single.end < attempt.body.end,
      isTrue,
      reason: 'the scan inside it',
    );
    expect(
      [
        for (final clause in attempt.catchClauses)
          clause.exceptionType?.toSource(),
      ],
      ['Object'],
      reason: 'every failure caught',
    );
    final caught = attempt.catchClauses.single.body;
    expect(
      [
        ..._nodesIn<RethrowExpression>(caught),
        ..._nodesIn<ThrowExpression>(caught),
      ],
      isEmpty,
      reason: 'and none thrown on',
    );
    expect(
      caught.toSource(),
      contains(r"print('$_undo could not count"),
      reason: 'a count that fails is printed, and gives null',
    );
    expect(
      _declarationOf('_undo', unit).initializer?.toSource(),
      "'EXPLORE_SCREEN'",
      reason: 'as an EXPLORE_SCREEN line',
    );
    // Its timeout: 15 minutes.
    final run = _nodesIn<MethodInvocation>(unit)
        .singleWhere((call) => call.methodName.name == 'testWidgets');
    expect(
      _namedIn(run)['timeout']?.toSource(),
      'const Timeout(Duration(minutes: 15))',
      reason: 'its timeout is 15 minutes (Ruling 3F-28)',
    );
  });

  // Rulings 3F-95 and 3F-96: the device round's opt-in steps, which wait on
  // the round's own trim and rotations and print a line for each of its
  // screenshots. A step a plain run took would wait 120 s for a trim nobody
  // sends, and one the round's define didn't reach would leave its carries
  // unseen. What the test body does, and its finally, the two cases above pin.
  test('HOME-SCREEN takes the covered drop and the capture only when the build '
      'passes --dart-define=HOME_SCREEN_COVERED_DROP=true or '
      'HOME_SCREEN_CAPTURE=true, in its run, after the start', () {
    _expectOptInSteps(
      'integration_test/home/home_screen_test.dart',
      defines: const {
        '_coveredDrop': 'HOME_SCREEN_COVERED_DROP',
        '_capture': 'HOME_SCREEN_CAPTURE',
      },
      steps: const {
        '_coveredDrop': ['_tvCoveredDrop', '_phoneCoveredDrop'],
        '_capture': ['_tvCapture'],
      },
      start: 'await _firstFocus(target);',
      flow: const ['_tv', '_touch', '_macos'],
      end: const [],
    );
  });

  test('EXPLORE-SCREEN takes the covered drop and the capture only when the '
      'build passes --dart-define=EXPLORE_SCREEN_COVERED_DROP=true or '
      'EXPLORE_SCREEN_CAPTURE=true, in its run, after the start', () {
    _expectOptInSteps(
      'integration_test/explore/explore_screen_test.dart',
      defines: const {
        '_coveredDrop': 'EXPLORE_SCREEN_COVERED_DROP',
        '_capture': 'EXPLORE_SCREEN_CAPTURE',
      },
      steps: const {
        '_coveredDrop': ['_tvCoveredDrop', '_phoneCoveredDrop'],
        '_capture': ['_tvCapture'],
      },
      start: 'await openExplore();',
      flow: const ['_tv', '_touch', '_macos'],
      end: const ['_expectKeyInNoFile();'],
    );
  });

  // Ruling 3E-64(b) (the final review's I2): a row of history left on the
  // install, by HOME-SCREEN or anything else, would put Continue watching
  // above Home's first provider row, which Home's suites measure as row 1:
  // on a TV home_idle_test would then time out with no metric. So each
  // checks first, right after the start and before its first step, and a
  // leak fails as itself (the check's behaviour: home_steps_test.dart).
  test("Home's three suites check, right after startApp and before their "
      'first step, that Continue watching is empty', () {
    for (final name in _plan3eSuites) {
      final path = 'integration_test/perf/$name';
      final unit = _unitOf(path);
      final body = _testBodyOf(unit, path);
      final statements = _statementsOf(body);
      final start = statements.indexWhere(
        (statement) =>
            statement.toSource().startsWith('final app = await startApp('),
      );
      expect(start, isNot(-1), reason: '$name starts the app in its own body');
      final check = start + 1 < statements.length
          ? statements[start + 1]
          : null;
      expect(
        check?.toSource(),
        'await expectContinueWatchingEmpty(app.container);',
        reason: "$name checks it as the start's next statement",
      );
      final served = _nodesIn<VariableDeclaration>(body).singleWhere(
        (declaration) =>
            declaration.initializer?.toSource().contains('HomeSteps.serve(') ??
            false,
        orElse: () => fail('$name serves no HomeSteps'),
      );
      final steps = [
        for (final call in _nodesIn<MethodInvocation>(body))
          if (call.target?.toSource() == served.name.lexeme &&
              const {
                'install',
                'warm',
                'choose',
                'untilLoaded',
              }.contains(call.methodName.name))
            call,
      ];
      expect(steps, isNotEmpty, reason: '$name runs HomeSteps');
      expect(
        check!.end,
        lessThan(
          steps.map((step) => step.offset).reduce((a, b) => a < b ? a : b),
        ),
        reason: '$name checks it before its first step',
      );
    }
  });

  // Ruling 3E-22 and N6 (Ruling 3E-18): home_cached_test is the drive that
  // tool/perf/home_cached.sh's cold launches start from. It installs
  // HomeSteps' package, chooses it for Home and loads Home's feed, then reads
  // back the snapshot the feed saves of that home, and leaves all of it in
  // place: no remove, and no try round its steps. It is the finally rule's
  // one exception, by its name, and its script clears the app's data at its
  // end however it ends.
  test("home_cached_test installs, chooses and loads HomeSteps' package, "
      'checks its snapshot is saved, and leaves them in place, the finally '
      "rule's named exception", () {
    const path = 'integration_test/perf/$_keepsHomeSteps';
    final source = File(path).readAsStringSync();
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final served = [
      for (final declaration in _nodesIn<VariableDeclaration>(body))
        if (declaration.initializer?.toSource().contains('HomeSteps.serve(') ??
            false)
          declaration.name.lexeme,
    ];
    expect(served, hasLength(1), reason: 'it serves one HomeSteps');
    final steps = [
      for (final call in calls)
        if (call.target?.toSource() == served.single) call,
    ];
    expect(
      [for (final step in steps) step.methodName.name],
      ['install', 'choose', 'untilLoaded'],
      reason: 'installed, chosen and loaded, in that order, and never removed',
    );
    for (final step in steps) {
      expect(
        step.parent,
        isA<AwaitExpression>(),
        reason: '${step.toSource()} is awaited',
      );
      expect(
        _guardsOf(step, body),
        isEmpty,
        reason: '${step.toSource()} runs whatever the device',
      );
    }
    expect(
      _nodesIn<TryStatement>(body),
      isEmpty,
      reason: 'no try round its steps, and no finally taking them back',
    );
    expect(
      _checkHomeStepsRemoved(_keepsHomeSteps, source),
      isTrue,
      reason: "the finally rule's one exception, by its name",
    );
    // The snapshot, read back from Home's snapshot store once the feed has
    // loaded, by the chosen provider's id, and its sections checked.
    final loaded = steps.last;
    final reads = [
      for (final call in calls)
        if (call.offset > loaded.end &&
            _madeOf(call, unit).contains('homeSnapshotStoreProvider'))
          call,
    ];
    expect(reads, isNotEmpty, reason: 'it reads the snapshot after the load');
    final read = reads.first;
    expect(read.parent, isA<AwaitExpression>(), reason: 'and waits for it');
    expect(
      _madeOf(read, unit),
      allOf(contains('.read(providerId)'), contains('Stopwatch()')),
      reason:
          "the store read by the provider's id, until the feed's save is "
          'in, within a bound',
    );
    expect(
      read.argumentList.arguments.map((a) => a.toSource()),
      contains('provider.id'),
      reason: "the chosen provider's snapshot",
    );
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'expect' && call.offset > read.end)
            call.argumentList.arguments.first.toSource(),
      ],
      [contains('snapshot.sections')],
      reason: 'and its sections checked',
    );
    // Its servers stop as the test ends, and the drive is home_cached.sh's.
    expect(
      source,
      contains('addTearDown(${served.single}.close)'),
      reason: "HomeSteps' servers stop at its end",
    );
    final header = File(path)
        .readAsLinesSync()
        .takeWhile((line) => line.startsWith('//'))
        .join(' ');
    expect(
      header,
      allOf(
        contains('tool/perf/home_cached.sh'),
        contains('--keep-app-running'),
      ),
      reason: 'its header names its driver, and the flag its one drive takes',
    );
  });

  // Plan 3B (Rulings 3B-24 to 3B-26): the calibration and the trim's proof are
  // sampled by memory_tour.sh --target, which reads the tour's lines (F§5.1):
  // a step line once the app is idle, sampled 1.5 s on inside a 6 s dwell,
  // then `PERF_TOUR budget=done` and `PERF_TOUR done`. No budget judges them,
  // so every step says budget=no. They run on a device only, so their syntax
  // trees are read here. Plan 3E's memory check (Ruling 3E-20) prints the same
  // lines, from inside the try whose finally removes HomeSteps (M12): each
  // line is followed by its dwell in the block that holds it.
  test('the memory suites print step lines with budget=no, then budget=done '
      'and done', () {
    expect(
      [
        for (final name in _suites().keys)
          if (name.startsWith('memory_') && name != 'memory_tour_test.dart')
            name,
      ],
      unorderedEquals(_targetSuites.keys),
      reason: 'every memory suite but the tour is driven with --target',
    );
    for (final MapEntry(key: file, value: listed) in _targetSuites.entries) {
      final path = 'integration_test/perf/$file';
      final body = _testBodyOf(_unitOf(path), path);
      final calls = _nodesIn<MethodInvocation>(body);
      // The steps whose lines the suite prints itself: none when its steps'
      // class prints them.
      final steps = _stepsPrintTheirLines.contains(file)
          ? const <String>[]
          : listed;
      final lines = [
        for (final call in calls)
          if (call.methodName.name == 'print' &&
              call.argumentList.toSource().contains('PERF_TOUR'))
            call,
      ];
      expect(
        [for (final line in lines) _printed(line)],
        [
          for (final step in steps) 'PERF_TOUR step=$step budget=no',
          'PERF_TOUR budget=done',
          'PERF_TOUR done',
        ],
        reason:
            "$file: its steps in order, each outside any budget, then the "
            "tour's two last lines",
      );
      for (final (i, line) in lines.indexed) {
        final printed = _printed(line);
        expect(
          identical(_functionOf(line), body),
          isTrue,
          reason: "$file: the test's own code prints $printed",
        );
        expect(
          [for (final guard in _guardsOf(line, body)) guard.toSource()],
          isEmpty,
          reason: '$file: $printed is printed whatever came before it',
        );
        if (i >= steps.length) continue;
        // Once idle: a wait for idle since the line before, and nothing
        // awaited between it and the line, so the sample is the app at rest.
        final since = i == 0 ? body.offset : lines[i - 1].end;
        final idle = calls.lastWhere(
          (call) =>
              call.methodName.name == 'waitForIdle' &&
              call.offset > since &&
              call.end < line.offset,
          orElse: () => fail('$file: no wait for idle comes before $printed'),
        );
        expect(
          [
            for (final wait in _nodesIn<AwaitExpression>(body))
              if (wait.offset > idle.end && wait.end < line.offset)
                wait.toSource(),
          ],
          isEmpty,
          reason: '$file: nothing is awaited between the wait and $printed',
        );
        // Then the dwell, at once: the script samples 1.5 s after the line,
        // and its poll and its dump take seconds more. It is the statement
        // after the line's own, in the block that holds the line.
        final statements = _blockOf(line).statements;
        final at = statements.indexWhere(
          (statement) =>
              statement.offset <= line.offset && line.end <= statement.end,
        );
        expect(
          at >= 0 && at + 1 < statements.length
              ? statements[at + 1].toSource()
              : null,
          'await realDelay(const Duration(seconds: 6));',
          reason: '$file: $printed is followed by its 6 s dwell',
        );
      }
      // The command that drives it, in its header: the lines it prints are
      // that script's to read.
      final header = File(path)
          .readAsLinesSync()
          .takeWhile((line) => line.startsWith('//'))
          .map((line) => line.replaceFirst(RegExp(r'^//\s?'), ''))
          .join('\n')
          .replaceAll(RegExp(r'\s*\\\n\s*'), ' ');
      expect(
        header,
        contains(
          'bash tool/perf/memory_tour.sh --serial SERIAL '
          '--target integration_test/perf/$file',
        ),
        reason: "$file: its header gives memory_tour.sh's command for it",
      );
    }
  });

  // Plan 3G (Task 3G-16; Ruling 3G-24): Search's memory check is a memory
  // suite as Home's is, driven by memory_tour.sh --target alone, so the
  // script's target rule takes it, as it takes Home's, and run_android.sh's
  // loop leaves it out by the same glob. Both are read from the scripts as
  // they stand, and applied to the two suites' files.
  test("memory_search_test.dart is among memory_tour.sh's targets and out of "
      "run_android.sh's drives, as memory_home_test.dart is", () {
    _expectTourTargetsAlone([
      'memory_home_test.dart',
      'memory_search_test.dart',
    ]);
  });

  // Plan 3F (Task 3F-16b; Ruling 3F-26): Explore's memory check is a memory
  // suite as Search's is, driven by memory_tour.sh --target alone, so the
  // script's target rule takes it by its name, and run_android.sh's loop
  // leaves it out by the same glob; neither script names it. Both are read
  // from the scripts as they stand, and applied to the two suites' files.
  test("memory_explore_test.dart is among memory_tour.sh's targets and out of "
      "run_android.sh's drives, as memory_search_test.dart is", () {
    _expectTourTargetsAlone([
      'memory_search_test.dart',
      'memory_explore_test.dart',
      'memory_explore_stremio_test.dart',
    ]);
    for (final script in ['memory_tour.sh', 'run_android.sh']) {
      expect(
        File('tool/perf/$script').readAsStringSync(),
        isNot(contains('memory_explore')),
        reason: '$script takes it by the form alone, with no edit of its own',
      );
    }
  });

  // Ruling 3G-23: search60 lists Nuvio's entry, TMDB's section, so it starts
  // the app on TMDB's stand-in, with its made-up key and its posters on the
  // poster server's TMDB route, through tmdbClientOverrideOf; Search's memory
  // check starts it on SearchSteps' overrides, which are that override's
  // (search_steps_test.dart). No perf drive passes a TMDB key define, so a
  // keyed build's real key never reaches a run.
  // Ruling 3F-26: Explore's suites, its hold, its idle and its memory check,
  // start it on ExploreSteps' overrides, the app's TMDB client on TMDB's
  // stand-in, its art on the poster server's, and AniList's endpoints on
  // AniList's stand-in (aniListClientOverrideOf), on which the app's own
  // AniList client is built. The UI-isolate suite starts it on them alone for
  // its switch to Explore (Ruling 3F-88).
  test("search60, Search's memory check and Explore's suites start the app "
      "on TMDB's stand-in through tmdbClientOverrideOf, Explore's on "
      "AniList's through aniListClientOverrideOf, and no perf drive passes a "
      'TMDB key', () {
    const search60 = 'integration_test/perf/search60_test.dart';
    final body = _testBodyOf(_unitOf(search60), search60);
    final calls = _nodesIn<MethodInvocation>(body);
    String declared(String made) =>
        _nodesIn<VariableDeclaration>(body)
            .singleWhere(
              (declaration) =>
                  declaration.initializer?.toSource().contains(made) ?? false,
              orElse: () => fail('$search60 makes no $made'),
            )
            .name
            .lexeme;
    final tmdb = declared('TmdbStandIn.start(');
    final posters = declared('PosterServer.start(');
    final start = calls.singleWhere(
      (call) => call.methodName.name == 'startApp',
      orElse: () => fail('$search60 starts no app'),
    );
    expect(
      _namedIn(start)['overrides']?.toSource(),
      '[tmdbClientOverrideOf($tmdb, art: $posters)]',
      reason: "the app's TMDB client on the stand-in, its art on the posters'",
    );
    final started = _declarationOf(tmdb, body);
    expect(started.end, lessThan(start.offset), reason: 'up before the app');
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'addTearDown') call.toSource(),
      ],
      contains('addTearDown($tmdb.close)'),
      reason: 'and closed once the test ends',
    );
    const memory = 'integration_test/perf/memory_search_test.dart';
    final memoryBody = _testBodyOf(_unitOf(memory), memory);
    final served = _nodesIn<VariableDeclaration>(memoryBody).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('SearchSteps.start(') ??
          false,
      orElse: () => fail('$memory starts no SearchSteps'),
    );
    final search = served.name.lexeme;
    final memoryStart = _nodesIn<MethodInvocation>(memoryBody).singleWhere(
      (call) => call.methodName.name == 'startApp',
      orElse: () => fail('$memory starts no app'),
    );
    expect(
      _namedIn(memoryStart)['overrides']?.toSource(),
      '$search.orderedOverrides',
    );
    expect(
      _namedIn(memoryStart)['plainOrigins']?.toSource(),
      '$search.plainOrigins',
    );
    expect(served.end, lessThan(memoryStart.offset), reason: 'served first');
    // Explore's suites, and the UI-isolate suite for its switch to Explore
    // (Ruling 3F-88), start it on ExploreSteps' overrides alone: the app's
    // TMDB client on TMDB's stand-in, its art on the poster server's, and
    // AniList's endpoints on AniList's stand-in, each started by serve.
    final stepsUnit = _unitOf(_exploreSteps);
    expect(
      _declarationOf('overrides', stepsUnit).initializer?.toSource(),
      allOf(
        contains('tmdbClientOverrideOf(_tmdb, art: _posters)'),
        contains('aniListClientOverrideOf(_aniList)'),
      ),
      reason:
          "ExploreSteps' overrides: TMDB's stand-in with the poster server's "
          "art, and AniList's stand-in",
    );
    final serve = _nodesIn<MethodDeclaration>(stepsUnit).singleWhere(
      (method) => method.name.lexeme == 'serve',
      orElse: () => fail('ExploreSteps has no serve'),
    );
    expect(
      serve.body.toSource(),
      allOf(
        contains('TmdbStandIn.start('),
        contains('PosterServer.start('),
        contains('AniListStandIn.start('),
      ),
      reason: 'serve starts the three',
    );
    for (final path in [
      _exploreHold,
      _exploreIdle,
      _exploreMemory,
      'integration_test/perf/ui_isolate_test.dart',
    ]) {
      final (calls: suiteCalls, :explore, body: _, unit: _, app: _) =
          _exploreSuiteRead(path);
      final suiteStart = suiteCalls.singleWhere(
        (call) => call.methodName.name == 'startApp',
        orElse: () => fail('$path starts no app'),
      );
      expect(
        _namedIn(suiteStart)['overrides']?.toSource(),
        '$explore.overrides',
        reason: "$path: the app on ExploreSteps' overrides",
      );
    }
    // No drive passes the define: the suites, their support, the perf
    // scripts and the nightly's workflow, their code lines read.
    final drives = [
      for (final entity in Directory(
        'integration_test/perf',
      ).listSync(recursive: true))
        if (entity is File && entity.path.endsWith('.dart')) entity,
      for (final entity in Directory('tool/perf').listSync())
        if (entity is File && entity.path.endsWith('.sh')) entity,
      File('.github/workflows/perf.yml'),
    ];
    expect(drives, isNotEmpty);
    for (final file in drives) {
      final code = [
        for (final line in file.readAsLinesSync())
          if (!line.trimLeft().startsWith('//') &&
              !line.trimLeft().startsWith('#'))
            line,
      ];
      expect(
        code.where((line) => line.contains('TMDB_API_KEY')),
        isEmpty,
        reason: '${file.path} passes no TMDB key define',
      );
    }
  });

  // Ruling 3G-25: the UI isolate's return to Search, from the tab's press to
  // Search's list built from the kept sections, once the template's search
  // has settled and Home has shown, before the title page opens; reported
  // with 2J's three, with no budget.
  test("ui_isolate_test measures the return to Search: a search settled, "
      "Home, then Search, from the tab's press to the list built from the "
      'kept sections', () {
    const path = 'integration_test/perf/ui_isolate_test.dart';
    final body = _testBodyOf(_unitOf(path), path);
    final calls = _nodesIn<MethodInvocation>(body);
    MethodInvocation only(
      bool Function(MethodInvocation call) test,
      String what,
    ) => calls.singleWhere(test, orElse: () => fail('$path: no $what'));
    final searched = only(
      (call) =>
          call.methodName.name == 'search' &&
          call.target?.toSource() == 'template',
      "template's search",
    );
    final opened = only(
      (call) => call.methodName.name == 'openFirstTitle',
      "template's title",
    );
    bool goTab(MethodInvocation call, String destination) =>
        call.methodName.name == 'goTab' &&
        call.argumentList.toSource() == '(AppDestination.$destination)' &&
        call.offset > searched.end &&
        call.end < opened.offset;
    final home = only((call) => goTab(call, 'home'), 'switch to Home');
    final back = only((call) => goTab(call, 'search'), 'return to Search');
    final returned = only(
      (call) => call.methodName.name == '_untilKeptListBuilt',
      'wait for the list built from the kept sections',
    );
    final idle = calls.where(
      (call) =>
          call.methodName.name == 'waitForIdle' &&
          call.offset > home.end &&
          call.end < back.offset,
    );
    expect(idle, hasLength(1), reason: 'Home shows, idle, before the return');
    // The probe: started between Home's idle and the press, stopped at the
    // list, with nothing awaited between the press and the wait.
    final starts = calls.where(
      (call) =>
          call.methodName.name == 'start' &&
          call.target?.toSource() == 'MaxGapProbe' &&
          call.offset > idle.single.end &&
          call.end < back.offset,
    );
    expect(starts, hasLength(1), reason: "a probe from the tab's press");
    expect(
      [
        for (final wait in _nodesIn<AwaitExpression>(body))
          if (wait.offset > back.end && wait.end < returned.offset)
            wait.toSource(),
      ],
      isEmpty,
      reason: 'nothing awaited between the press and the wait',
    );
    final stop = only(
      (call) =>
          call.methodName.name == 'stop' &&
          call.offset > returned.end &&
          call.end < opened.offset,
      'probe stopped after the return',
    );
    final assigned = stop.thisOrAncestorOfType<AssignmentExpression>();
    expect(assigned, isNotNull, reason: 'the gap kept');
    final gap = assigned!.leftHandSide.toSource();
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'reportPerf')
            if (call.argumentList.arguments case [
              _,
              _,
              SetOrMapLiteral(:final elements),
            ])
              for (final element in elements)
                if (element case MapLiteralEntry(
                  key: SimpleStringLiteral(value: 'search_return_max_gap_ms'),
                  :final value,
                ))
                  (call.argumentList.arguments[1].toSource(), value.toSource()),
      ],
      [("_traceAfterStart ? 'ui_traced' : 'ui'", '$gap.inMicroseconds / 1000')],
      reason: 'reported once, as ui.search_return_max_gap_ms, in milliseconds',
    );
  });

  // Ruling 3B-25: the trim's proof starts the real app with one more root
  // override, so that Home has a tab with art: every grid is PerfGridSource's,
  // over the test's PosterServer (F§5.5). startApp's overrides have no host
  // test of their own, since it runs bootstrap(), so the suite checks on the
  // device that the grid's posters are that server's.
  test('memory_trim_test starts the app through startApp with an override of '
      'gridSourceProvider', () {
    const path = 'integration_test/perf/memory_trim_test.dart';
    final body = _testBodyOf(_unitOf(path), path);
    final calls = _nodesIn<MethodInvocation>(body);
    final starts = [
      for (final call in calls)
        if (call.methodName.name == 'startApp') call,
    ];
    expect(starts, hasLength(1), reason: 'the app starts once');
    final overrides = _namedIn(starts.single)['overrides'];
    expect(
      overrides,
      isA<ListLiteral>(),
      reason: "startApp is handed the suite's own overrides",
    );
    final elements = (overrides! as ListLiteral).elements;
    expect(elements, hasLength(1), reason: 'one override: the grid source');
    final override = elements.single;
    expect(
      override,
      isA<MethodInvocation>()
          .having(
            (call) => call.target?.toSource(),
            'target',
            'gridSourceProvider',
          )
          .having((call) => call.methodName.name, 'method', 'overrideWith'),
    );
    final builder = (override as MethodInvocation).argumentList.arguments;
    expect(builder, [
      isA<FunctionExpression>(),
    ], reason: 'it gives each target its source');
    final function = builder.single as FunctionExpression;
    final target = function.parameters?.parameters.last.name?.lexeme;
    expect(
      [
        for (final name in _nodesIn<SimpleIdentifier>(function.body))
          if (name.name == target) name.name,
      ],
      isEmpty,
      reason: 'every target gets the same source, whatever it names',
    );
    // That source: one PerfGridSource over the test's PosterServer, its 40
    // posters on one page.
    final given = switch (function.body) {
      ExpressionFunctionBody(expression: SimpleIdentifier(:final name)) =>
        _declarationOf(name, body).initializer,
      ExpressionFunctionBody(:final expression) => expression,
      _ => null,
    };
    expect(
      given,
      isA<MethodInvocation>().having(
        (call) => call.methodName.name,
        'class',
        'PerfGridSource',
      ),
      reason: "every grid is PerfGridSource's",
    );
    final source = given! as MethodInvocation;
    final base = source.argumentList.arguments.first;
    expect(
      base,
      isA<PrefixedIdentifier>().having(
        (url) => url.identifier.name,
        'property',
        'baseUrl',
      ),
      reason: "its posters are a server's",
    );
    final server = (base as PrefixedIdentifier).prefix.name;
    expect(
      _declarationOf(server, body).initializer?.toSource(),
      'await PosterServer.start(count: 40)',
      reason: "the test's server, of 40 posters",
    );
    expect(
      _wholeIn(_namedIn(source)['count'], body) ?? 40,
      40,
      reason: 'the source has 40 posters, its default',
    );
    // The device run shows the override took: every one of the grid's loads
    // that the suite counts is a poster of that server, and all 40 came.
    final loaded = [
      for (final declaration in _nodesIn<VariableDeclaration>(body))
        if (declaration.initializer?.toSource() case final code?
            when code.contains('.loadsByLabel') &&
                code.contains('$server.baseUrl') &&
                code.contains('/poster/'))
          declaration.name.lexeme,
    ];
    expect(
      loaded,
      hasLength(1),
      reason: "the suite reads which of the server's posters were loaded",
    );
    final posterChecks = _expectsOn(calls, loaded.single);
    expect(
      [
        for (final check in posterChecks)
          check.argumentList.arguments[1].toSource(),
      ],
      [startsWith('hasLength(')],
      reason: 'it expects every poster of the source to have been loaded',
    );
    // Checked whatever came before: the device's proof that the override took
    // rests on it, beside the grid's first card (the 3B-12b review's M3).
    expect(
      _guardsOf(posterChecks.single, body),
      isEmpty,
      reason: 'the 40 posters are checked unconditionally',
    );
  });

  // Ruling 3B-25, amended by Ruling 3B-34 (N3): the trim's proof reads the
  // image cache at the grid step, once idle, and again once Library is
  // chosen. Its posters are the first to come through the app's own artwork
  // client, and with nothing decoded both after figures would read 0 anyway,
  // so the grid's figures above 0 keep such a run from passing.
  test('memory_trim_test expects trim.grid_cache_mb and trim.grid_live above '
      '0 at the grid step, and both after figures at 0', () {
    const path = 'integration_test/perf/memory_trim_test.dart';
    final body = _testBodyOf(_unitOf(path), path);
    final calls = _nodesIn<MethodInvocation>(body);
    final figures = _reportedIn(body, 'trim');
    expect(
      figures.keys,
      unorderedEquals([
        'grid_cache_mb',
        'grid_live',
        'after_cache_mb',
        'after_live',
      ]),
      reason: "the trim's four figures",
    );
    final opened = calls.singleWhere(
      (call) => call.methodName.name == 'openGrid',
      orElse: () => fail('the suite opens no grid'),
    );
    final library = calls.singleWhere(
      (call) =>
          call.methodName.name == 'goTab' &&
          call.argumentList.toSource() == '(AppDestination.library)',
      orElse: () => fail('the suite never chooses Library'),
    );
    final gridLine = _printOf(calls, 'PERF_TOUR step=grid budget=no');
    final libraryLine = _printOf(calls, 'PERF_TOUR step=library budget=no');
    for (final (metric, step, line, reads, matcher) in [
      (
        'grid_cache_mb',
        opened,
        gridLine,
        '.currentSizeBytes',
        'greaterThan(0)',
      ),
      ('grid_live', opened, gridLine, '.liveImageCount', 'greaterThan(0)'),
      ('after_cache_mb', library, libraryLine, '.currentSizeBytes', '0'),
      ('after_live', library, libraryLine, '.liveImageCount', '0'),
    ]) {
      final value = figures[metric];
      expect(
        value,
        isA<SimpleIdentifier>(),
        reason: '$metric is reported from the local that the test checks',
      );
      final name = (value! as SimpleIdentifier).name;
      final declaration = _declarationOf(name, body);
      expect(
        declaration.initializer?.toSource(),
        contains(reads),
        reason: "$metric reads the image cache's ${reads.substring(1)}",
      );
      // At its step, once idle: after the step's last wait for idle, which
      // comes after the step's action, and before its line.
      final idle = calls.lastWhere(
        (call) =>
            call.methodName.name == 'waitForIdle' && call.end < line.offset,
        orElse: () => fail("no wait for idle comes before $metric's line"),
      );
      expect(
        idle.offset,
        greaterThan(step.end),
        reason: "$metric's step waits for idle after its own action",
      );
      expect(
        declaration.offset > idle.end && declaration.end < line.offset,
        isTrue,
        reason: '$metric is read once idle at its step, before its line',
      );
      final checks = _expectsOn(calls, name);
      expect(checks, hasLength(1), reason: 'the test checks $metric once');
      expect(
        checks.single.argumentList.arguments[1].toSource(),
        matcher,
        reason: metric,
      );
      expect(
        _guardsOf(checks.single, body),
        isEmpty,
        reason: '$metric is checked whatever came before',
      );
    }
  });

  // Ruling 3B-23, amended by Ruling 3B-33 (I4 and M18): the cap's
  // measurement. A drive names its cap with a define, and without one the
  // suite holds the cap the low class gets at the view's size. A poster's
  // re-decode is told from a backdrop's planned re-precache by the loaded
  // image's label, since a cache key can't tell them apart (F§5.5). With a
  // define it only reports, so that a cap below the floor can be read.
  test('cache_cap_test reads PERF_IMAGE_CACHE_MB, holds a three-slide hero, '
      "counts poster re-decodes over loadsByLabel's /poster/ labels, and "
      'expects no re-decode and no miss without it', () {
    const path = 'integration_test/perf/cache_cap_test.dart';
    const define = "String.fromEnvironment('PERF_IMAGE_CACHE_MB')";
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    // The cap, set before the screen is pumped.
    final pumps = _pumpsIn(calls);
    expect(pumps, hasLength(1), reason: 'one screen');
    final configures = _configuresIn(calls, body);
    expect(
      configures,
      hasLength(1),
      reason: "the test's own code sets the cap once",
    );
    expect(
      configures.single.offset,
      lessThan(pumps.single.offset),
      reason: 'before the pump',
    );
    final cap = _madeOf(_namedIn(configures.single)['maxBytes']!, unit);
    expect(cap, contains(define), reason: 'the cap follows the define');
    expect(cap, contains('int.tryParse('), reason: 'read as a whole number');
    expect(cap, contains('> 0'), reason: 'above 0, else none');
    expect(
      cap,
      contains(
        'lowClassImageCacheBytes(kTvLowImageCacheMb, '
        'tester.view.physicalSize, ceilingMb: 96)',
      ),
      reason:
          "without it, TV-low's cap at the view's size (plan 3E's lever 2, "
          'below), whose bound never acts at 1080p',
    );
    // The define's figure is in MiB (the 3B-12b review's M2): read as bytes,
    // every candidate's walk would decode everything again, and only
    // cache_cap.mb would tell.
    final chosen = switch (_namedIn(configures.single)['maxBytes']) {
      SimpleIdentifier(:final name) => _declarationOf(name, body).initializer,
      final other => other,
    };
    expect(
      chosen,
      isA<ConditionalExpression>(),
      reason: "the define's cap, else the low class's",
    );
    final choice = chosen! as ConditionalExpression;
    expect(choice.condition.toSource(), endsWith(' != null'));
    expect(
      choice.thenExpression.toSource(),
      endsWith(' << 20'),
      reason: "the define's figure, in MiB",
    );
    expect(
      choice.elseExpression.toSource(),
      startsWith('lowClassImageCacheBytes('),
    );
    // The screen: the kit's hero of three slides over its 20 posters.
    final screen = pumps.single.argumentList.arguments.single;
    expect(
      screen,
      isA<MethodInvocation>().having(
        (call) => call.methodName.name,
        'widget',
        'KitHeroRailsPerfScreen',
      ),
    );
    final named = _namedIn(screen as MethodInvocation);
    expect(
      _wholeIn(named['slides'], body),
      3,
      reason:
          'three slides, so the next backdrop is held by the cache alone '
          'until its change',
    );
    expect(_wholeIn(named['posters'], body), 20);
    expect(
      named['focus']?.toSource() ?? 'KitHeroRailsFocus.rail',
      'KitHeroRailsFocus.rail',
      reason: 'the rail focused, so the hero rotates through the walk',
    );
    // What it reports, which every Android run requires: run_android.sh
    // drives it with no define.
    final figures = _reportedIn(body, 'cache_cap');
    expect(
      figures.keys,
      unorderedEquals(['mb', 'changes', 'poster_redecodes', 'backdrop_misses']),
    );
    expect(
      File('tool/perf/require/android.txt')
          .readAsLinesSync()
          .where((metric) => metric.startsWith('cache_cap.')),
      unorderedEquals([for (final metric in figures.keys) 'cache_cap.$metric']),
      reason: 'android.txt requires the four',
    );
    final redecodes = _madeOf(figures['poster_redecodes']!, unit);
    expect(
      redecodes,
      contains('.loadsByLabel'),
      reason: "counted by the loaded image's label",
    );
    expect(
      redecodes,
      isNot(contains(RegExp(r'\.loads\b'))),
      reason: "not by key, which can't tell a poster from a backdrop",
    );
    expect(
      redecodes,
      contains("'/poster/'"),
      reason: 'the labels of posters alone',
    );
    expect(redecodes, contains('- 1'), reason: 'the misses beyond the first');
    // A backdrop missed: a change of the walk that adds no backdrop record to
    // the decode audit between its start and its settled, the audit's length
    // taken at each start through HeroChanges' onPhase (M18).
    final misses = figures['backdrop_misses'];
    expect(misses, isA<SimpleIdentifier>());
    final installs = [
      for (final call in calls)
        if (call.methodName.name == 'install' &&
            call.target?.toSource() == 'HeroChanges')
          call,
    ];
    expect(installs, hasLength(1), reason: 'one hook, from the first frame');
    expect(installs.single.offset, lessThan(pumps.single.offset));
    final heard = _namedIn(installs.single)['onPhase'];
    expect(heard, isNotNull, reason: 'the hook tells each phase as it comes');
    // What the hook does at each phase, by its switch's cases.
    final cases = <String, String>{
      for (final member in _nodesIn<SwitchMember>(heard!))
        if (member case SwitchPatternCase(:final guardedPattern))
          guardedPattern.pattern.toSource(): [
            for (final statement in member.statements) statement.toSource(),
          ].join('\n'),
    };
    expect(
      cases['NfHeroTransitionPhase.start'],
      contains('ArtworkDecodeAudit.records.length'),
      reason: "a change's start takes the audit's length",
    );
    final settled = cases['NfHeroTransitionPhase.settled'];
    expect(
      settled,
      contains("'/backdrop/'"),
      reason: 'its settled looks for a backdrop record added since',
    );
    expect(
      settled,
      contains('${(misses! as SimpleIdentifier).name}++'),
      reason: 'and counts a miss when there is none',
    );
    // The walk's links (the 3B-12b review's M1). Where it counts and what it
    // reads are a device's facts, which the round checks; these pins keep the
    // code that gives them meaning as it is. A change's start notes the
    // audit's length while the walk runs, and its settled looks past that
    // length alone.
    final start = cases['NfHeroTransitionPhase.start']!;
    expect(start, contains('if (walking)'), reason: 'only within the walk');
    final noted = RegExp(r'(\w+) = ArtworkDecodeAudit\.records\.length')
        .firstMatch(start)?[1];
    expect(noted, isNotNull, reason: 'the start notes the length');
    final from = RegExp('final (\\w+) = $noted;').firstMatch(settled!)?[1];
    expect(from, isNotNull, reason: "the settled takes the start's length");
    expect(
      settled,
      contains('.skip($from)'),
      reason: 'and looks at the records added since, alone',
    );
    // The walk is marked, and its changes' count taken, after the first
    // change has settled and before the first hold; it ends after the last
    // hold; a change still open then is waited for before anything is
    // reported. Each is a statement of the test's own body, which no
    // condition can skip.
    final statements = _statementsOf(body);
    int statementWhere(bool Function(String code) test, String what) {
      final index = statements.indexWhere((s) => test(s.toSource()));
      expect(index, isNot(-1), reason: what);
      return index;
    }

    final firstSettled = statementWhere(
      (code) => code.startsWith('await changes.untilSettled('),
      'the first change is waited for',
    );
    final countedFrom = statementWhere(
      (code) => code.startsWith('final startedBefore = changes.started;'),
      "the changes' count, taken as the walk starts",
    );
    final marked = statementWhere(
      (code) => code == 'walking = true;',
      'the walk marked as it starts',
    );
    final firstHold = statementWhere(
      (code) => code.startsWith('await hold('),
      'the first hold',
    );
    final lastHold = statements.lastIndexWhere(
      (s) => s.toSource().startsWith('await hold('),
    );
    final unmarked = statementWhere(
      (code) => code == 'walking = false;',
      'the walk marked as it ends',
    );
    final waitedOut = statementWhere(
      (code) =>
          code.startsWith('if (changes.changing)') &&
          code.contains('changes.untilSettled('),
      'a change still open as the walk ends is waited for',
    );
    final reported = statementWhere(
      (code) => code.startsWith('reportPerf('),
      'the report',
    );
    expect(
      [
        firstSettled < countedFrom && countedFrom < firstHold,
        firstSettled < marked && marked < firstHold,
        lastHold < unmarked && unmarked < waitedOut,
        waitedOut < reported,
      ],
      everyElement(isTrue),
      reason:
          'the first change, then the count and the mark, then the holds, '
          'then the walk ended, the open change waited for, and the report',
    );
    // A walk with no change in it held no backdrop: the test fails then,
    // before it reports, so that such a run reads as missing.
    final walked = figures['changes'];
    expect(walked, isA<SimpleIdentifier>());
    final walkChecks = _expectsOn(calls, (walked! as SimpleIdentifier).name);
    expect(walkChecks, hasLength(1), reason: 'the test checks changes once');
    expect(
      walkChecks.single.argumentList.arguments[1].toSource(),
      'greaterThan(0)',
      reason: 'it fails at 0',
    );
    expect(
      walkChecks.single.offset,
      lessThan(
        calls
            .singleWhere((call) => call.methodName.name == 'reportPerf')
            .offset,
      ),
      reason: 'before it reports',
    );
    expect(
      _guardsOf(walkChecks.single, body),
      isEmpty,
      reason: 'with a define or with none',
    );
    // Both counts at 0, with no define alone.
    for (final metric in ['poster_redecodes', 'backdrop_misses']) {
      final value = figures[metric];
      expect(
        value,
        isA<SimpleIdentifier>(),
        reason: '$metric is reported from the local that the test checks',
      );
      final name = (value! as SimpleIdentifier).name;
      final checks = _expectsOn(calls, name);
      expect(checks, hasLength(1), reason: 'the test checks $metric once');
      expect(
        checks.single.argumentList.arguments[1].toSource(),
        '0',
        reason: metric,
      );
      final guards = _guardsOf(checks.single, body);
      expect(
        guards,
        hasLength(1),
        reason: '$metric is checked only when no cap was defined',
      );
      expect(guards.single.toSource(), endsWith(' == null'));
      expect(
        _madeOf(guards.single, unit),
        contains(define),
        reason: 'the define decides it',
      );
    }
  });

  // Plan 3E's lever 2 (Task 3E-13; Rulings 3E-24 and 3E-28, N9): the cap the
  // suite measures is TV-low's own, with its hero's backdrops decoded at
  // TV-low's ¾ as Home's are there, so its candidates' floors are met with
  // the backdrops TV-low shows. A define names a candidate as before.
  test("cache_cap_test's hero decodes its backdrops at TV-low's scale, and "
      "its cap is TV-low's unless a define names one", () {
    const path = 'integration_test/perf/cache_cap_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final screen = _pumpsIn(calls).single.argumentList.arguments.single;
    expect(
      screen,
      isA<MethodInvocation>().having(
        (call) => call.methodName.name,
        'widget',
        'KitHeroRailsPerfScreen',
      ),
    );
    expect(
      _namedIn(screen as MethodInvocation)['backdropDecodeScale']?.toSource(),
      'kTvLowBackdropDecodeScale',
      reason: "the hero's backdrops at TV-low's ¾",
    );
    final chosen = switch (_namedIn(
      _configuresIn(calls, body).single,
    )['maxBytes']) {
      SimpleIdentifier(:final name) => _declarationOf(name, body).initializer,
      final other => other,
    };
    expect(chosen, isA<ConditionalExpression>());
    final choice = chosen! as ConditionalExpression;
    expect(
      _madeOf(choice.condition, unit),
      contains("String.fromEnvironment('PERF_IMAGE_CACHE_MB')"),
      reason: 'a define names a cap',
    );
    expect(
      choice.elseExpression.toSource(),
      'lowClassImageCacheBytes(kTvLowImageCacheMb, tester.view.physicalSize, '
      'ceilingMb: 96)',
      reason: "with none, TV-low's cap at the view's size",
    );
    final header = File(path)
        .readAsLinesSync()
        .takeWhile((line) => line.startsWith('//'))
        .join(' ');
    expect(
      header,
      allOf(
        contains('kTvLowImageCacheMb'),
        contains('kTvLowBackdropDecodeScale'),
      ),
      reason: 'its header says whose cap it measures, and with which backdrops',
    );
  });

  // Ruling 3B-24: the calibration, which says whether the emulator's PSS
  // counts decoded images (OV3 D7). The cache keeps everything the screen
  // decodes, and a two-slide hero precaches nothing (Ruling 3C-29), so no
  // decode the audit hasn't seen can skew a reading.
  test('memory_calibration_test sets the image cache to 96 MiB before its '
      'first pump, samples a two-slide hero at art and a trimmed empty home '
      "at freed, and reports memcal's three figures at art", () {
    const path = 'integration_test/perf/memory_calibration_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final pumps = _pumpsIn(calls);
    expect(
      [
        for (final pump in pumps)
          switch (pump.argumentList.arguments.single) {
            MethodInvocation(:final methodName) => methodName.name,
            final other => other.toSource(),
          },
      ],
      ['kitPerfApp', 'KitHeroRailsPerfScreen', 'kitPerfApp'],
      reason: 'bare and freed pump the empty home, and art the screen',
    );
    final configures = _configuresIn(calls, body);
    expect(
      configures,
      hasLength(1),
      reason: "the test's own code sets the cap once",
    );
    final configure = configures.single;
    expect(
      configure.argumentList.toSource(),
      '(maxBytes: 96 << 20)',
      reason: '96 MiB, so nothing the screen decodes is evicted',
    );
    expect(configure.offset, lessThan(pumps.first.offset), reason: 'first');
    final screen = _namedIn(
      pumps[1].argumentList.arguments.single as MethodInvocation,
    );
    expect(
      _wholeIn(screen['slides'], body),
      2,
      reason: 'two slides, which precache nothing',
    );
    expect(_wholeIn(screen['posters'], body), 20);
    expect(
      screen['focus']?.toSource() ?? 'KitHeroRailsFocus.rail',
      'KitHeroRailsFocus.rail',
      reason: 'the rail focused, so the hero changes slide',
    );
    final art = _printOf(calls, 'PERF_TOUR step=art budget=no');
    final freed = _printOf(calls, 'PERF_TOUR step=freed budget=no');
    final trims = [
      for (final call in calls)
        if (call.methodName.name == 'trimUnshown') call,
    ];
    expect(trims, hasLength(1), reason: 'one trim, at freed');
    expect(
      trims.single.offset > pumps[2].end && trims.single.end < freed.offset,
      isTrue,
      reason: 'after the empty home is pumped again, and before its line',
    );
    final reports = [
      for (final call in calls)
        if (call.methodName.name == 'reportPerf') call,
    ];
    expect(reports, hasLength(1), reason: 'one report, at art');
    expect(
      reports.single.offset > pumps[1].end && reports.single.end < art.offset,
      isTrue,
      reason: "the figures are read at art, before art's line",
    );
    final figures = _reportedIn(body, 'memcal');
    expect(
      figures.keys,
      unorderedEquals(['decoded_mb', 'cache_mb', 'live_images']),
    );
    expect(
      _madeOf(figures['decoded_mb']!, unit),
      contains('ArtworkDecodeAudit.records'),
      reason: 'as decode_hero_rails.decoded_mb is made',
    );
    expect(_madeOf(figures['cache_mb']!, unit), contains('.currentSizeBytes'));
    expect(_madeOf(figures['live_images']!, unit), contains('.liveImageCount'));
    // The reading counts every picture the screen shows: the audit saw all
    // 22, the 20 posters and the two backdrops, checked once every sample is
    // taken, whatever came before (the 3B-12b review's M3), so a short
    // decoded_mb fails the run rather than skew the calibration's 80 % rule.
    final shown = _expectsOn(calls, 'latest.length');
    expect(shown, hasLength(1), reason: 'the test checks the audit once');
    final pictures = shown.single.argumentList.arguments[1];
    expect(pictures.toSource(), 'cards + slides');
    expect(
      [
        _wholeIn((pictures as BinaryExpression).leftOperand, body),
        _wholeIn(pictures.rightOperand, body),
      ],
      [20, 2],
      reason: '22 pictures',
    );
    expect(
      _guardsOf(shown.single, body),
      isEmpty,
      reason: 'checked unconditionally',
    );
    expect(
      shown.single.offset,
      greaterThan(_printOf(calls, 'PERF_TOUR done').end),
      reason: 'once every sample is taken',
    );
  });

  // Plan 3C (Ruling 3C-25; M16): the kit's hero-and-rails screen runs in two
  // tests of the kit idle suite and one of the decode suite. Each hears the
  // hero's changes from the screen's first frame, and takes the hook off, and
  // the binding's predicate with it, in a tear-down registered before the
  // pump, so a test that fails leaves neither to the next. The idle tests
  // leave the changes out from that first frame too, by setting the predicate
  // before the pump. The set and the tear-down's two steps are statements of
  // their function's own body, so no condition can skip them (Ruling 3C-65).
  test('kit_idle_test and decode_audit_test each pump KitHeroRailsPerfScreen, '
      'and install and uninstall HeroChanges around it', () {
    for (final (file, count) in const [
      ('kit_idle_test.dart', 2),
      ('decode_audit_test.dart', 1),
    ]) {
      final unit = parseString(
        content: File('integration_test/perf/$file').readAsStringSync(),
      ).unit;
      final bodies = [
        for (final call in _nodesIn<MethodInvocation>(unit))
          if (call.methodName.name == 'testWidgets')
            call.argumentList.arguments[1] as FunctionExpression,
      ];
      bool pumpsTheScreen(MethodInvocation call) =>
          call.methodName.name == 'pumpWidget' &&
          call.argumentList.toSource().contains('KitHeroRailsPerfScreen(');
      final screens = [
        for (final body in bodies)
          if (_nodesIn<MethodInvocation>(body).any(pumpsTheScreen)) body,
      ];
      expect(screens, hasLength(count), reason: file);
      // The idle suite's tests leave the hero's changes out of their counts.
      final idle = file == 'kit_idle_test.dart';
      for (final body in screens) {
        final calls = _nodesIn<MethodInvocation>(body);
        final pump = calls.singleWhere(pumpsTheScreen);
        if (idle) {
          final sets = [
            for (final statement in _statementsOf(body))
              if (_assignmentIn(statement) ==
                  'binding.excluding = () => changes.changing')
                statement,
          ];
          expect(
            sets,
            hasLength(1),
            reason:
                "$file: the test's own body sets the predicate to the "
                'changes, once',
          );
          expect(
            sets.single.offset,
            lessThan(pump.offset),
            reason:
                "$file: before the pump, so the changes' requests are left "
                'out from the first frame',
          );
        }
        final installs = [
          for (final call in calls)
            if (call.methodName.name == 'install' &&
                call.target?.toSource() == 'HeroChanges')
              call,
        ];
        expect(installs, hasLength(1), reason: '$file: one install a test');
        expect(
          installs.single.offset,
          lessThan(pump.offset),
          reason: '$file: the hook hears the screen from its first frame',
        );
        final tearDowns = [
          for (final call in calls)
            if (call.methodName.name == 'addTearDown' &&
                call.argumentList.toSource().contains('uninstall'))
              call.argumentList.toSource(),
        ];
        expect(tearDowns, [
          allOf(contains('uninstall'), contains('excluding = null')),
        ], reason: '$file: one tear-down takes off the hook and the predicate');
        final tearDown = calls.firstWhere(
          (call) =>
              call.methodName.name == 'addTearDown' &&
              call.argumentList.toSource().contains('uninstall'),
        );
        expect(
          tearDown.offset,
          lessThan(pump.offset),
          reason: '$file: registered before the pump, which can fail',
        );
        final tearDownBody = switch (tearDown.argumentList.arguments) {
          [final FunctionExpression closure] => _statementsOf(closure),
          _ => const <Statement>[],
        };
        expect(
          [for (final statement in tearDownBody) _callIn(statement)],
          contains('changes.uninstall()'),
          reason:
              "$file: the tear-down's own body takes the hook off, behind no "
              'condition',
        );
        if (idle) {
          expect(
            [for (final statement in tearDownBody) _assignmentIn(statement)],
            contains('binding.excluding = null'),
            reason:
                "$file: the tear-down's own body clears the predicate the "
                'test set, behind no condition',
          );
        }
      }
    }
  });

  // Ruling 3E-18: Home's hold, on the real app over HomeSteps' provider,
  // chosen and loaded, from the first provider row's first card. Right along
  // that row, then Down through the rows, under one traced action, whose
  // timeline compare.dart reads into home_hold.* (Task 3E-10a); then ten
  // single presses, as the rail suite times its own. A hold that crosses
  // rows builds rails, as a person's hold on Home does. Since plan 3F
  // (Ruling 3F-23) each hold goes through holdReadingPresses, which reads
  // every press, and expectRepeatsJumped judges each hold's presses: each
  // repeat that revealed jumped, the key-down's press not judged.
  test('home_dpad_hold_test holds Right then Down under one traced action '
      'keyed home_hold_timeline through holdReadingPresses, judges each hold '
      'with expectRepeatsJumped, then times ten single presses', () {
    const path = 'integration_test/perf/home_dpad_hold_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final traces = [
      for (final call in calls)
        if (call.methodName.name == 'traceAction') call,
    ];
    expect(traces, hasLength(1), reason: 'one traced action');
    final trace = traces.single;
    final named = _namedIn(trace);
    expect(
      named['reportKey']?.toSource(),
      "'home_hold_timeline'",
      reason: 'the timeline compare.dart reads into home_hold.*',
    );
    expect(
      named['streams']?.toSource(),
      "const ['Dart', 'Embedder', 'GC']",
      reason:
          "the streams the summary reads, so the hold's timeline stays "
          'whole (Ruling F5)',
    );
    final action = trace.argumentList.arguments.first;
    expect(action, isA<FunctionExpression>(), reason: 'the holds are its own');
    // Every hold reads its presses (Ruling 3F-23): no plain hold is left.
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'hold') call.toSource(),
      ],
      isEmpty,
      reason: 'each hold goes through holdReadingPresses',
    );
    final holds = [
      for (final call in calls)
        if (call.methodName.name == 'holdReadingPresses') call,
    ];
    expect(
      [
        for (final hold in holds)
          (
            hold.argumentList.arguments[1].toSource(),
            _namedIn(hold)['repeats']?.toSource(),
            hold.offset > action.offset && hold.end < action.end,
          ),
      ],
      [("'R'", '19', true), ("'D'", 'downRepeats', true)],
      reason:
          "Right held 19 repeats along the synced row, then Down by the device's "
          'count through the provider rows, each inside the one traced action '
          '(Ruling 3H-15), each through holdReadingPresses (Ruling 3F-23)',
    );
    // Down's count to the tenth provider row, read before the hold: a row a
    // press on a TV, and off one its heading and its first card, whatever the
    // window's width. home_keys_test holds Down by the count off a TV and pins
    // every stop.
    final count = _declarationOf('downRepeats', body);
    expect(count.initializer?.toSource(), 'tv ? 9 : 18');
    expect(count.end, lessThan(trace.offset), reason: 'read before the hold');
    // In real time, so the frames drawn are the app's own, by the device.
    _checkHoldWaits(body, hold: 'home_hold', trace: trace, holds: holds);
    for (final hold in holds) {
      final held = _namedIn(hold);
      expect(
        held['initialDelay']?.toSource(),
        'const Duration(milliseconds: 400)',
        reason: "a remote's cadence: its first repeat after 400 ms",
      );
      expect(held['interval'], isNull, reason: "the remote's 50 ms");
      // Each press read from Home's focus engine, found before the trace,
      // so that no read walks the tree inside it.
      final read = held['lastPress'];
      if (hold == holds.last) {
        // Down's also keeps the stop that its first press took, read once.
        expect(read?.toSource(), 'lastDown');
        expect(
          [
            for (final function in _nodesIn<FunctionDeclaration>(body))
              if (function.name.lexeme == 'lastDown')
                function.functionExpression.body.toSource(),
          ],
          ['{firstDown ??= focusedStopId(); return engine.debugLastPress;}'],
        );
        continue;
      }
      expect(
        read,
        isA<FunctionExpression>().having(
          (function) => function.body,
          'body',
          isA<ExpressionFunctionBody>().having(
            (body) => body.expression,
            'expression',
            isA<PrefixedIdentifier>().having(
              (record) => record.identifier.name,
              'identifier',
              'debugLastPress',
            ),
          ),
        ),
        reason: '<the engine>.debugLastPress, read at each press',
      );
      final engine =
          ((read! as FunctionExpression).body as ExpressionFunctionBody)
                  .expression
              as PrefixedIdentifier;
      final found = _declarationOf(engine.prefix.name, body);
      expect(
        found.initializer?.toSource(),
        'FocusEngine.of(tester.element(find.byType(HomeScreen)))',
        reason: "Home's focus engine",
      );
      expect(found.end, lessThan(trace.offset), reason: 'found before it');
    }
    // The single presses, each timed to its first frame, after the hold.
    final presses = [
      for (final loop in _nodesIn<ForStatement>(body))
        if (loop.body.toSource().contains('sendKeyEvent(')) loop,
    ];
    expect(presses, hasLength(1), reason: 'one loop of single presses');
    final loop = presses.single;
    // Focus on the synced row's first card before the hold (Ruling 3H-15),
    // and on a provider row's first card before the single presses, so each
    // Right moves a card, whatever stop the hold ended on (Ruling 3E-57(b)).
    final starts = [
      for (final call in calls)
        if (call.methodName.name == 'focusOnHome') call,
    ];
    expect(
      [for (final start in starts) start.argumentList.arguments[1].toSource()],
      ["'home-synced.0'", "'home-row.9.0'"],
      reason:
          "from the synced row's first card, then a provider row's first "
          'card for the single presses',
    );
    expect(starts.first.end, lessThan(trace.offset));
    // Then the app idle, on every device, the one wait before the trace, so
    // no frame of the card's reveal falls inside it (Ruling 3T-54, as Search's
    // hold).
    expect(
      [
        for (final wait in _nodesIn<AwaitExpression>(body))
          if (wait.offset > starts.first.end && wait.end < trace.offset)
            (wait.toSource(), _guardsOf(wait, body).isEmpty),
      ],
      [('await waitForIdle(binding)', true)],
      reason:
          "the app idle between the synced row's first card's focus and the "
          'trace, and nothing else awaited there',
    );
    expect(
      starts.last.offset > trace.end && starts.last.end < loop.offset,
      isTrue,
      reason: 'between the hold and the single presses',
    );
    // Where the presses lead: along the synced row, which has no end tile, its
    // last card on every device; down the provider rows, the first one's first
    // card, or off a TV its heading, and then the same stop of the tenth, and
    // nothing else (Rulings 3E-18 and 3H-15).
    final alongs = [
      for (final call in calls)
        if (call.methodName.name == 'expect' &&
            call.offset > trace.end &&
            call.argumentList.arguments.first.toSource() == 'afterRight')
          call.argumentList.arguments[1].toSource(),
    ];
    expect(alongs, [
      "'home-synced.19'",
    ], reason: "the synced row's last card, the 20th, whatever the device");
    final ends = [
      for (final call in calls)
        if (call.methodName.name == 'expect' &&
            call.offset > trace.end &&
            const {
              'firstDown',
              'focusedStopId()',
            }.contains(call.argumentList.arguments.first.toSource()))
          call.argumentList.arguments[1].toSource(),
    ];
    expect(ends, [
      "isIn([if (!tv) 'home-row.0.viewAll', 'home-row.0.0'])",
      _homeHoldEnd,
    ], reason: 'what the first Down took, and the same of the tenth row');
    // Which device takes which count (Ruling 3E-60, N1): `tv` is the device's
    // facts' isTv. A `tv` turned round fails here.
    expect(
      _declarationOf('tv', body).initializer?.toSource(),
      'app.container.read(deviceFactsProvider).isTv',
      reason: 'tv is whether the device is a TV',
    );
    // Each hold judged once the trace is over, by expectRepeatsJumped over
    // the presses it read, the key-down's press not judged (Ruling 3F-23):
    // each hold's presses kept as it returns them, then judged in the holds'
    // order, on every device.
    final kept = [
      for (final hold in holds)
        if (hold.parent case AwaitExpression(
          parent: AssignmentExpression(:final leftHandSide),
        ))
          leftHandSide.toSource(),
    ];
    expect(kept, hasLength(holds.length), reason: "each hold's presses kept");
    final judged = [
      for (final call in calls)
        if (call.methodName.name == 'expectRepeatsJumped') call,
    ];
    expect(
      [
        for (final judge in judged)
          judge.argumentList.arguments.first.toSource(),
      ],
      kept,
      reason: "each hold's presses judged, once, in the holds' order",
    );
    for (final judge in judged) {
      expect(judge.offset, greaterThan(trace.end), reason: 'after the hold');
      expect(_guardsOf(judge, body), isEmpty, reason: 'on every device');
      expect(_namedIn(judge)['reason'], isNotNull);
    }
    // And no press's jumped read by the suite itself: the helper judges each
    // (Ruling 3F-23).
    expect(_jumpedReadsIn(unit), isEmpty, reason: 'it reads no jumped itself');
    // The recorder's cross-check of the traced frames, as the rail's.
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'reportPerf' &&
              call.argumentList.arguments[1].toSource() == "'home_hold_frames'")
            call.argumentList.arguments[2].toSource(),
      ],
      [allOf(startsWith('FrameStats.of('), endsWith('.toMetrics()'))],
      reason: "home_hold_frames: the recorder's frames of the hold",
    );
    // Then ten single presses, each timed to its first frame.
    expect(loop.forLoopParts.toSource(), 'var i = 0; i < 10; i++');
    expect(loop.body.toSource(), contains('firstFrameBuiltAfter('));
    expect(loop.offset, greaterThan(trace.end), reason: 'after the hold');
    expect(
      _reportedIn(body, 'home_key_to_focus').keys,
      unorderedEquals(['p90_ms', 'max_ms']),
    );
    final timed = calls.singleWhere(
      (call) =>
          call.methodName.name == 'reportPerf' &&
          call.argumentList.arguments[1].toSource() == "'home_key_to_focus'",
    );
    expect(timed.offset, greaterThan(loop.end));
  });

  // Plan 3H (Ruling 3H-15; M5): the hold starts on the synced row, signed in,
  // so it waits for the row to land first, bounded: a focus on its first
  // card before then would find no card, or a row that moves the rails down
  // under the hold. From the synced row, Down held 9 repeats on a TV is ten
  // moves, through the provider rows to the tenth's first card. Off a TV the
  // hold ends in that row too.
  test('the hold waits untilShown before it focuses home-synced.0, and ends in '
      'the tenth provider row', () {
    const path = 'integration_test/perf/home_dpad_hold_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final served = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('SyncedSteps.serve(') ??
          false,
      orElse: () => fail('it serves no SyncedSteps'),
    );
    expect(
      served.initializer?.toSource(),
      'await SyncedSteps.serve()',
      reason: 'signed in, with the default list of 23 titles',
    );
    final steps = served.name.lexeme;
    final waits = [
      for (final call in calls)
        if (call.methodName.name == 'untilShown' &&
            call.target?.toSource() == steps)
          call,
    ];
    expect(waits, hasLength(1), reason: 'it waits for the row once');
    final wait = waits.single;
    expect(wait.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(wait.argumentList.toSource(), '(app.container)');
    expect(_guardsOf(wait, body), isEmpty, reason: 'on every device');
    final loaded = calls.singleWhere(
      (call) => call.methodName.name == 'untilLoaded',
      orElse: () => fail("it never waits for Home's feed"),
    );
    final focus = calls.singleWhere(
      (call) =>
          call.methodName.name == 'focusOnHome' &&
          call.argumentList.arguments[1].toSource() == "'home-synced.0'",
      orElse: () => fail("it never focuses the synced row's first card"),
    );
    final trace = calls.singleWhere(
      (call) => call.methodName.name == 'traceAction',
    );
    expect(
      [loaded.end < wait.offset, wait.end < focus.offset],
      [true, true],
      reason:
          "Home's feed loaded, then the synced row shown, then its first "
          'card focused (M5)',
    );
    expect(focus.end, lessThan(trace.offset), reason: 'before the hold');
    // Down's count, from the synced row: 9 repeats on a TV, ten moves, a
    // provider row each.
    final down = calls.singleWhere(
      (call) =>
          call.methodName.name == 'holdReadingPresses' &&
          call.argumentList.arguments[1].toSource() == "'D'",
      orElse: () => fail('it never holds Down'),
    );
    expect(_namedIn(down)['repeats']?.toSource(), 'downRepeats');
    final count = _declarationOf('downRepeats', body).initializer;
    expect(count, isA<ConditionalExpression>(), reason: 'by the device');
    expect(
      (
        (count! as ConditionalExpression).condition.toSource(),
        _wholeIn((count as ConditionalExpression).thenExpression, unit),
      ),
      ('tv', 9),
    );
    final end = calls.singleWhere(
      (call) =>
          call.methodName.name == 'expect' &&
          call.offset > trace.end &&
          call.argumentList.arguments.first.toSource() == 'focusedStopId()',
      orElse: () => fail('it never reads where the hold ended'),
    );
    expect(
      end.argumentList.arguments[1].toSource(),
      _homeHoldEnd,
      reason: 'the hold ends in the tenth provider row',
    );
  });

  // Ruling 3F-23 (plan 3I, Task 3I-3, which ends the two reads Ruling 3F-33,
  // I6, kept): a hold's presses are each judged where they moved, by
  // expectRepeatsJumped over what holdReadingPresses read. So no suite holds a
  // key by itself, and no suite reads a press's jumped itself. Each read is its
  // source: a record's property, or a pattern's field.
  test("no suite reads a press's jumped itself, and no hold suite holds a key: "
      'each hold goes through holdReadingPresses and is judged by '
      'expectRepeatsJumped', () {
    final held = <String, (int, int)>{};
    for (final file in Directory('integration_test/perf').listSync()) {
      if (file is! File || !file.path.endsWith('_test.dart')) continue;
      final name = file.uri.pathSegments.last;
      final unit = _unitOf(file.path);
      expect(_jumpedReadsIn(unit), isEmpty, reason: '$name reads no jumped');
      if (!name.endsWith('_hold_test.dart')) continue;
      final calls = [
        for (final call in _nodesIn<MethodInvocation>(unit))
          call.methodName.name,
      ];
      expect(
        calls,
        isNot(contains('hold')),
        reason: '$name holds by the helper',
      );
      held[name] = (
        calls.where((call) => call == 'holdReadingPresses').length,
        calls.where((call) => call == 'expectRepeatsJumped').length,
      );
    }
    expect(held, {
      'rail_dpad_hold_test.dart': (1, 1),
      'home_dpad_hold_test.dart': (2, 2),
      'search_dpad_hold_test.dart': (2, 2),
      'explore_dpad_hold_test.dart': (2, 2),
      // One function of its own reads both ways.
      'library_dpad_hold_test.dart': (1, 2),
      // The list's hold and the page's are judged as one: the list may be
      // short enough to stand still.
      'settings_dpad_hold_test.dart': (2, 1),
      // Both looks in one loop.
      'sources_dpad_hold_test.dart': (1, 1),
    }, reason: 'each hold read, and each judged');
  });

  // Plan 1J's rail hold, on the kit's own screen: Right held 42 repeats from
  // the first card at the key's own rate on every device, since the screen
  // draws every card it moves to, under the one traced action compare.dart
  // reads into rail_hold.*. Each press is read from the rail's focus engine,
  // found before the trace, and judged once it is over (plan 3I, Task 3I-3).
  test('rail_dpad_hold_test holds Right 42 repeats under one traced action, '
      "each press read from the rail's engine and judged after it", () {
    const path = 'integration_test/perf/rail_dpad_hold_test.dart';
    final unit = _unitOf(path);
    final calls = _nodesIn<MethodInvocation>(unit);
    MethodInvocation one(String name) => calls.singleWhere(
      (call) => call.methodName.name == name,
      orElse: () => fail('$path: not one $name'),
    );
    final trace = one('traceAction');
    final hold = one('holdReadingPresses');
    expect(
      hold.offset > trace.offset && hold.end < trace.end,
      isTrue,
      reason: 'held inside the traced action',
    );
    expect(hold.argumentList.arguments[1].toSource(), "'R'");
    final named = _namedIn(hold);
    expect(
      {for (final entry in named.entries) entry.key: entry.value.toSource()},
      {
        'repeats': '42',
        'initialDelay': 'const Duration(milliseconds: 400)',
        'wait': 'realDelay',
        'lastPress': '() => engine.debugLastPress',
      },
      reason: "a remote's cadence, in real time",
    );
    final engine = _nodesIn<VariableDeclaration>(unit)
        .singleWhere((declaration) => declaration.name.lexeme == 'engine');
    expect(
      engine.initializer?.toSource(),
      'FocusEngine.of(tester.element(find.byType(NfRail)))',
    );
    expect(engine.end, lessThan(trace.offset), reason: 'found before it');
    expect(
      hold.parent?.parent?.toSource(),
      startsWith('presses = await holdReadingPresses('),
      reason: "the hold's presses kept",
    );
    final judged = one('expectRepeatsJumped');
    expect(judged.argumentList.arguments.first.toSource(), 'presses');
    expect(judged.offset, greaterThan(trace.end), reason: 'after the hold');
    expect(_guardsOf(judged, unit), isEmpty, reason: 'on every device');
  });

  // Rulings 3T-17 and 3T-51: Search's hold over SearchSteps' set, whose seven
  // sections with hits the suite reads in the order Search shows them.
  // `holdEnds` names each end stop by its section's place and its kind, the
  // stop's last part, beside the repeats Down is held to reach it, and the
  // suite reads them on its sections, by the device. On a TV every section
  // with hits ends in its View all tile, `end`, and Down enters each section
  // on its first card, `0`, by the entry rule: 5 repeats, six moves, a
  // section each. Off a TV the twentieth Right moves nothing, so Right ends
  // on the twentieth card, `19`. On a phone Down walks each section in two
  // presses, its heading and then its row's first card: 10 repeats, eleven
  // moves, ending on the seventh section's heading, `viewAll`. In a window of
  // 600 dp or more the second section's heading lies too far to the side of the
  // twentieth card, so Down enters that section on its first card, and the same
  // 10 repeats end on the seventh's first card, `0`.
  // A stop, a count or a branch turned round fails here; the host cases in
  // search_tv_test.dart and search_screen_test.dart hold Down by the same
  // counts and pin where the engine lands. `holdEnds` sits in a file of
  // constants alone, which imports nothing, so those host cases read it
  // without the perf harness's support (Ruling 3T-54).
  test('search_dpad_hold_test expects its end stops: on a TV the first '
      "section's View all tile after Right and the seventh section's first "
      "card after Down; off a TV the first section's twentieth card, and on "
      "a phone the seventh section's heading, in a wider window its "
      'first card', () {
    final stepsUnit = _unitOf(_searchSteps);
    final endsUnit = _unitOf(_searchHoldEnds);
    expect(
      [
        for (final directive in endsUnit.directives)
          if (directive is UriBasedDirective) directive.toSource(),
      ],
      isEmpty,
      reason: '$_searchHoldEnds imports nothing, and has no part',
    );
    expect(
      [
        for (final declaration in endsUnit.declarations)
          if (declaration case TopLevelVariableDeclaration(:final variables)
              when variables.isConst)
            for (final variable in variables.variables) variable.name.lexeme,
      ],
      ['holdEnds', 'holdWideFrom'],
      reason: 'it declares two constants, and nothing else',
    );
    expect(endsUnit.declarations, hasLength(2));
    expect(
      _declarationOf('holdWideFrom', endsUnit).initializer?.toSource(),
      '600.0',
      reason: 'the width a wider window begins at, held by its host cases',
    );
    // Search's two host cases read it, and nothing else of the perf
    // harness's support.
    for (final path in const [
      'test/features/search/search_tv_test.dart',
      'test/features/search/search_screen_test.dart',
    ]) {
      expect(
        [
          for (final directive in _unitOf(path).directives)
            if (directive case ImportDirective(:final uri)
                when uri.stringValue?.contains('integration_test/') ?? false)
              uri.stringValue,
        ],
        ['../../../integration_test/perf/support/search_hold_ends.dart'],
        reason: path,
      );
    }
    // A stop, by device and press, as its record gives it: its section's
    // place and its kind.
    Object? read(AstNode? node) => switch (node) {
      RecordLiteral(:final fields) => {
        for (final field in fields)
          if (field case RecordLiteralNamedField(
            :final name,
            :final fieldExpression,
          ))
            name.lexeme: read(fieldExpression),
      },
      IntegerLiteral(:final value) => value,
      SimpleStringLiteral(:final value) => value,
      _ => node?.toSource(),
    };
    expect(
      read(_declarationOf('holdEnds', endsUnit).initializer),
      {
        'tv': {
          'right': {'section': 0, 'kind': 'end'},
          'down': {'section': 6, 'kind': '0'},
          'downRepeats': 5,
        },
        'phone': {
          'right': {'section': 0, 'kind': '19'},
          'down': {'section': 6, 'kind': 'viewAll'},
          'downRepeats': 10,
        },
        'wide': {
          'right': {'section': 0, 'kind': '19'},
          'down': {'section': 6, 'kind': '0'},
          'downRepeats': 10,
        },
      },
      reason:
          "the first section's View all tile and the seventh's first card on "
          "a TV, Down held 5 repeats; the first section's twentieth card and "
          "the seventh's heading on a phone, Down held 10, two presses a "
          "section (Ruling 3T-51); the twentieth card and the seventh's first "
          'card in a wider window, Down held 10 too',
    );
    expect(
      _wholeIn(_declarationOf('searchItems', stepsUnit).initializer, stepsUnit),
      20,
      reason: "19 is the twentieth card of a package's section",
    );
    MethodDeclaration member(String name) =>
        _nodesIn<MethodDeclaration>(stepsUnit).singleWhere(
          (method) => method.name.lexeme == name,
          orElse: () => fail('SearchSteps has no $name'),
        );
    // A stop's id: the section at its place among the sections Search shows,
    // in their order, each by its rail's group.
    expect(
      member('stopOf').body.toSource(),
      r"=> '${sections[end.section].group}.${end.kind}';",
    );
    final sections = member('sections');
    expect(sections.isGetter, isTrue, reason: 'sections is a getter');
    expect(
      sections.body.toSource(),
      allOf(
        contains('_installed.read(searchScreenControllerProvider).shown'),
        contains('(group: _groupOf(section), cards: section.hits.length)'),
      ),
      reason: 'the sections Search shows, in their order',
    );
    // The suite reads them by the device, once the hold is over: `tv` the
    // device's facts' isTv, a TV's stops in the then branch.
    final (:body, :calls, :trace, :search, unit: _) = _searchHoldRead();
    expect(
      _declarationOf('tv', body).initializer?.toSource(),
      'app.container.read(deviceFactsProvider).isTv',
      reason: 'tv is whether the device is a TV',
    );
    expect(
      _declarationOf('ends', body).initializer?.toSource(),
      'tv ? holdEnds.tv : width < holdWideFrom ? holdEnds.phone : holdEnds.wide',
      reason: "a TV's stops on a TV, and the others by the window's width",
    );
    expect(
      _declarationOf('width', body).initializer?.toSource(),
      'tester.view.physicalSize.width / tester.view.devicePixelRatio',
      reason: "the window's width in dp",
    );
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'expect' &&
              call.offset > trace.end &&
              call.argumentList.arguments.length > 1 &&
              call.argumentList.arguments[1].toSource().contains('.stopOf('))
            (
              call.argumentList.arguments[0].toSource(),
              call.argumentList.arguments[1].toSource(),
            ),
      ],
      [
        ('afterRight', '$search.stopOf(ends.right)'),
        ('focusedStopId()', '$search.stopOf(ends.down)'),
      ],
      reason: 'where Right ended, then where Down did, each read on its stop',
    );
  });

  // Plan 3I (Task 3I-3; Ruling 3F-23): each press of both of Search's holds is
  // read from Search's focus engine, found before the trace, and judged once
  // the trace is over, on every device. Until then the suite read Down's last
  // press alone, on a TV alone, so a repeat that glided along the first
  // section, or into any but the seventh, went unseen.
  test(
    "search_dpad_hold_test reads every press of both its holds from Search's "
    'focus engine, and judges each hold after the trace',
    () {
      final (:body, :calls, :trace, unit: _, search: _) = _searchHoldRead();
      final holds = [
        for (final call in calls)
          if (call.methodName.name == 'holdReadingPresses') call,
      ];
      expect(holds, hasLength(2), reason: 'Right, then Down');
      for (final hold in holds) {
        expect(
          _namedIn(hold)['lastPress']?.toSource(),
          '() => engine.debugLastPress',
        );
      }
      final engine = _declarationOf('engine', body);
      expect(
        engine.initializer?.toSource(),
        'FocusEngine.of(tester.element(find.byType(SearchScreen)))',
        reason: "Search's focus engine",
      );
      expect(engine.end, lessThan(trace.offset), reason: 'found before it');
      // The device's wait for each, and the count of presses that waited.
      _checkHoldWaits(body, hold: 'search_hold', trace: trace, holds: holds);
      final kept = [
        for (final hold in holds)
          if (hold.parent case AwaitExpression(
            parent: AssignmentExpression(:final leftHandSide),
          ))
            leftHandSide.toSource(),
      ];
      expect(kept, ['rightPresses', 'downPresses'], reason: 'kept as returned');
      final judged = [
        for (final call in calls)
          if (call.methodName.name == 'expectRepeatsJumped') call,
      ];
      expect(
        [
          for (final judge in judged)
            (
              judge.argumentList.arguments.first.toSource(),
              _namedIn(judge)['reason'] != null,
              judge.offset > trace.end,
              _guardsOf(judge, body).isEmpty,
            ),
        ],
        [for (final presses in kept) (presses, true, true, true)],
        reason:
            "each hold's presses judged once, after the trace, on every device",
      );
    },
  );

  // Ruling 3T-17: Search's hold, on every device, under one traced action,
  // whose timeline compare.dart reads into search_hold.*: from the first
  // section's first card, Right held 19 repeats, then Down by the device's
  // count, 5 repeats on a TV and 10 off one (Ruling 3T-51), read from
  // SearchSteps beside its end stops before the hold, at a remote's cadence
  // in real time. Then, on a TV only, U3 being a TV's, from the
  // grid's a, ten single presses along its top row, five Right and five
  // Left, each timed to the first frame built after its key, the frame that
  // shows its focus; and ten OKs, five on a and five on Backspace, each timed
  // so, the frame whose field shows the change. Each press must find its
  // frame, so the suite fails unless it measured all twenty.
  test('search_dpad_hold_test holds Right then Down under one traced action '
      'keyed search_hold_timeline, then on a TV times ten single presses on '
      'the grid and ten OKs', () {
    final (:body, :calls, :trace, :search, unit: _) = _searchHoldRead();
    final named = _namedIn(trace);
    expect(
      named['reportKey']?.toSource(),
      "'search_hold_timeline'",
      reason: 'the timeline compare.dart reads into search_hold.*',
    );
    expect(
      named['streams']?.toSource(),
      "const ['Dart', 'Embedder', 'GC']",
      reason:
          "the streams the summary reads, so the hold's timeline stays whole "
          '(Ruling F5)',
    );
    final action = trace.argumentList.arguments.first;
    expect(action, isA<FunctionExpression>(), reason: 'the holds are its own');
    final holds = [
      for (final call in calls)
        if (call.methodName.name == 'holdReadingPresses') call,
    ];
    expect(
      [
        for (final hold in holds)
          (
            hold.argumentList.arguments[1].toSource(),
            _namedIn(hold)['repeats']?.toSource(),
            hold.offset > action.offset && hold.end < action.end,
          ),
      ],
      [("'R'", '19', true), ("'D'", 'ends.downRepeats', true)],
      reason:
          'Right held 19 repeats along the first section, twenty moves, then '
          "Down through the sections by the device's count, each inside the "
          'traced action',
    );
    // Down's count is the device's, beside its end stops (Ruling 3T-51), read
    // before the hold.
    expect(
      _declarationOf('ends', body).end,
      lessThan(trace.offset),
      reason: "the device's end stops and Down's count, read before the hold",
    );
    for (final hold in holds) {
      final held = _namedIn(hold);
      expect(
        held['initialDelay']?.toSource(),
        'const Duration(milliseconds: 400)',
        reason: "a remote's cadence: its first repeat after 400 ms",
      );
      expect(held['interval'], isNull, reason: "the remote's 50 ms");
    }
    // Where Right ended, read between the holds.
    expect(
      [
        for (final assignment in _nodesIn<AssignmentExpression>(body))
          if (assignment.offset > holds.first.end &&
              assignment.end < holds.last.offset)
            assignment.toSource(),
      ],
      ['afterRight = focusedStopId()'],
    );
    // From the first section's first card, put there as code outside the
    // engine asks (focusStop), before the hold; the sections SearchSteps'.
    final focuses = [
      for (final call in calls)
        if (call.methodName.name == 'focusOn' &&
            call.target?.toSource() == 'SearchSteps')
          call,
    ];
    expect(
      [for (final focus in focuses) focus.argumentList.arguments[1].toSource()],
      [r"'${sections.first.group}.0'", "'search-grid.a'"],
      reason:
          "the first section's first card, then the grid's a for the single "
          'presses',
    );
    expect(focuses.first.end, lessThan(trace.offset), reason: 'before');
    // Then the app idle, on every device, the one wait before the trace, so
    // no frame of the card's reveal falls inside it (the review's Minor 3).
    expect(
      [
        for (final wait in _nodesIn<AwaitExpression>(body))
          if (wait.offset > focuses.first.end && wait.end < trace.offset)
            (wait.toSource(), _guardsOf(wait, body).isEmpty),
      ],
      [('await waitForIdle(binding)', true)],
      reason:
          "the app idle between the first card's focus and the trace, and "
          'nothing else awaited there',
    );
    expect(
      _declarationOf('sections', body).initializer?.toSource(),
      '$search.sections',
      reason: "SearchSteps' sections, in the order Search shows them",
    );
    // Then, on a TV, the single presses and the OKs, each timed to its
    // first frame.
    final loops = [
      for (final loop in _nodesIn<ForStatement>(body))
        if (loop.body.toSource().contains('sendKeyEvent(')) loop,
    ];
    expect(loops, hasLength(2), reason: 'the single presses, then the OKs');
    final [moves, oks] = loops;
    for (final loop in loops) {
      expect(loop.forLoopParts.toSource(), 'var i = 0; i < 10; i++');
      expect(loop.body.toSource(), contains('firstFrameBuiltAfter('));
      expect(loop.offset, greaterThan(trace.end), reason: 'after the hold');
      expect(
        [for (final guard in _guardsOf(loop, body)) guard.toSource()],
        ['tv'],
        reason: "on a TV alone: U3 is a TV's",
      );
      expect(
        [
          for (final call in _nodesIn<MethodInvocation>(loop.body))
            if (call.methodName.name == 'expect' &&
                call.argumentList.arguments.length > 1 &&
                call.argumentList.arguments[1].toSource() == 'isNotNull')
              call.argumentList.arguments.first.toSource(),
        ],
        ['frame'],
        reason: 'each press finds its frame, or the suite fails',
      );
    }
    expect(
      focuses.last.offset > trace.end && focuses.last.end < moves.offset,
      isTrue,
      reason: "the grid's a, between the hold and the single presses",
    );
    expect(
      [for (final guard in _guardsOf(focuses.last, body)) guard.toSource()],
      ['tv'],
    );
    expect(
      moves.body.toSource(),
      allOf(
        contains('LogicalKeyboardKey.arrowRight'),
        contains('LogicalKeyboardKey.arrowLeft'),
        contains('i < 5'),
      ),
      reason: 'five Right along the top row, then five Left back',
    );
    expect(oks.offset, greaterThan(moves.end), reason: 'then the OKs');
    expect(
      oks.body.toSource(),
      contains('LogicalKeyboardKey.select'),
      reason: 'OK, Select',
    );
    // Five OKs on a, then Backspace reached, untimed, and five on it.
    final backspace = _nodesIn<MethodInvocation>(oks.body).singleWhere(
      (call) =>
          call.methodName.name == 'press' &&
          call.argumentList.arguments[1].toSource() ==
              "letterGridPath('a', 'backspace')",
      orElse: () => fail('the OKs never reach Backspace'),
    );
    expect(_guardsOf(backspace, oks).first.toSource(), 'i == 5');
    // The OKs' two flips checked on the device (Ruling 3T-58, A1), each once
    // the app is idle after its OK's time is recorded, so outside the timed
    // window: OK 1's panel, the planted recent its row, over the results
    // offstage and built still; Backspace 5's end of it, the results
    // onstage again.
    final recorded = _nodesIn<MethodInvocation>(oks.body).singleWhere(
      (call) =>
          call.methodName.name == 'add' && call.target?.toSource() == 'typeMs',
    );
    final idle = _nodesIn<AwaitExpression>(oks.body).firstWhere(
      (wait) =>
          wait.offset > recorded.end &&
          wait.expression.toSource() == 'waitForIdle(binding)',
      orElse: () => fail('the OKs wait for no idle app after their record'),
    );
    final flips = <String, List<(String, String)>>{};
    for (final check in _nodesIn<MethodInvocation>(oks.body)) {
      if (check.methodName.name != 'expect') continue;
      final guards = [
        for (final guard in _guardsOf(check, oks.body)) guard.toSource(),
      ];
      if (guards case [final flip] when flip == 'i == 0' || flip == 'i == 9') {
        expect(
          check.offset,
          greaterThan(idle.end),
          reason: '$flip: read once the app is idle, after the OK is timed',
        );
        final [actual, matcher, ...] = check.argumentList.arguments;
        (flips[flip] ??= []).add((actual.toSource(), matcher.toSource()));
      }
    }
    expect(flips, {
      'i == 0': [
        (
          "find.descendant(of: findStop('search-panel.recent.0'), "
              'matching: find.text(SearchSteps.planted))',
          'findsOneWidget',
        ),
        (
          "find.byKey(const ValueKey<String>('search-sections'))",
          'findsNothing',
        ),
        (
          "find.byKey(const ValueKey<String>('search-sections'), "
              'skipOffstage: false)',
          'findsOneWidget',
        ),
      ],
      'i == 9': [
        ("findStop('search-panel.recent.0')", 'findsNothing'),
        (
          "find.byKey(const ValueKey<String>('search-sections'))",
          'findsOneWidget',
        ),
      ],
    }, reason: "OK 1's panel and Backspace 5's end of it, each checked");
    for (final (name, loop, list) in [
      ('search_key_to_focus', moves, 'toFocusMs'),
      ('search_type', oks, 'typeMs'),
    ]) {
      expect(
        _reportedIn(body, name).keys,
        unorderedEquals(['p90_ms', 'max_ms']),
        reason: name,
      );
      // The loop's one add, to the list the report reads, under no condition
      // of its own in the loop (the review's Minor 4). A statement beside it
      // that skips a press, as a `continue` before it would, is the count's
      // to catch, below (Ruling 3T-57).
      expect(
        [
          for (final call in _nodesIn<MethodInvocation>(loop.body))
            if (call.methodName.name == 'add')
              (call.target?.toSource(), _guardsOf(call, loop).isEmpty),
        ],
        [(list, true)],
        reason: '$name: the loop adds to $list once, under no condition in it',
      );
      // The suite checks the list's count, ten, after its loop and before it
      // sorts it, on a TV: a press dropped unseen fails the device's run
      // (Ruling 3T-57).
      final sorts = [
        for (final call in calls)
          if (call.methodName.name == 'sort' && call.target?.toSource() == list)
            call,
      ];
      expect(sorts, hasLength(1), reason: '$name: $list sorted once');
      final counts = [
        for (final check in _expectsOn(calls, list))
          if (check.argumentList.arguments[1].toSource() == 'hasLength(10)')
            check,
      ];
      expect(counts, hasLength(1), reason: '$name: $list counted once');
      expect(
        (
          counts.single.offset > loop.end,
          counts.single.end < sorts.single.offset,
        ),
        (true, true),
        reason: '$name: $list counted after its loop and before its sort',
      );
      expect(
        [for (final guard in _guardsOf(counts.single, body)) guard.toSource()],
        ['tv'],
        reason: "$name: a TV's count",
      );
      expect(_reportedIn(body, name)['max_ms']?.toSource(), '$list.last');
      final report = calls.singleWhere(
        (call) =>
            call.methodName.name == 'reportPerf' &&
            call.argumentList.arguments[1].toSource() == "'$name'",
      );
      expect(report.offset, greaterThan(loop.end), reason: name);
      expect(
        [for (final guard in _guardsOf(report, body)) guard.toSource()],
        ['tv'],
        reason: '$name: a TV\'s alone',
      );
    }
  });

  // Ruling 3T-53: on a TV the suite's OKs time the latch's two flips. After
  // its traced hold and before its timed presses, it writes one made-up
  // recent, SearchSteps.planted, the query and five a's, which each text the
  // OKs make holds (search_steps_test.dart matches them), and waits until
  // the app's history holds it, then for the app to be idle. So the first
  // OK's frame starts the edit's panel over the held results, and the fifth
  // Backspace's ends it (search_tv_test.dart pins both frames). SearchSteps'
  // remove takes it off in the suite's finally, with the rows the steps
  // wrote before it.
  test('on a TV search_dpad_hold_test writes the planted recent after its '
      'traced hold and before its timed presses, and SearchSteps.remove '
      'takes it off', () {
    final (:body, :calls, :trace, :search, unit: _) = _searchHoldRead();
    final writes = [
      for (final call in calls)
        if (call.methodName.name == 'plant') call,
    ];
    expect(
      [for (final write in writes) write.toSource()],
      ['$search.plant()'],
      reason: "one write, SearchSteps'",
    );
    final write = writes.single;
    expect(write.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(
      [for (final guard in _guardsOf(write, body)) guard.toSource()],
      ['tv'],
      reason: 'on a TV alone, where the OKs are',
    );
    final loops = [
      for (final loop in _nodesIn<ForStatement>(body))
        if (loop.body.toSource().contains('sendKeyEvent(')) loop,
    ];
    expect(loops, hasLength(2), reason: 'the single presses, then the OKs');
    expect(
      [write.offset > trace.end, write.end < loops.first.offset],
      [true, true],
      reason: 'after the traced hold, and before the first timed press',
    );
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'waitForIdle' &&
              call.offset > write.end &&
              call.end < loops.first.offset)
            call.parent is AwaitExpression,
      ],
      [true],
      reason: 'then the app idle, before the first timed press',
    );
    // SearchSteps: the recent is the query and five a's. plant notes it,
    // writes it through the history as the recents are written, then waits
    // until the history holds it; remove takes it back behind that note.
    final stepsUnit = _unitOf(_searchSteps);
    expect(
      _declarationOf('planted', stepsUnit).initializer?.toSource(),
      r"'${query}aaaaa'",
      reason: "the query and five a's",
    );
    MethodDeclaration member(String name) =>
        _nodesIn<MethodDeclaration>(stepsUnit).singleWhere(
          (method) => method.name.lexeme == name,
          orElse: () => fail('SearchSteps has no $name'),
        );
    final plant = member('plant');
    final noted = [
      for (final assignment in _nodesIn<AssignmentExpression>(plant))
        if (assignment.toSource() == '_planted = true') assignment,
    ];
    final added = [
      for (final call in _nodesIn<MethodInvocation>(plant))
        if (call.methodName.name == 'add') call,
    ];
    final held = [
      for (final call in _nodesIn<MethodInvocation>(plant))
        if (call.methodName.name == 'pollUntil') call,
    ];
    expect(
      [
        for (final call in added)
          (call.target?.toSource(), call.argumentList.toSource()),
      ],
      [('container.read(searchHistoryProvider.notifier)', '(planted)')],
      reason: "written through the history, as remember's recents are",
    );
    expect(
      [noted.length, held.length],
      [1, 1],
      reason: 'noted once, and waited for once',
    );
    expect(
      [
        noted.single.end < added.single.offset,
        added.single.end < held.single.offset,
      ],
      [true, true],
      reason:
          'noted before the write, so remove takes it back however the '
          "write ended; then the wait for the app's history to hold it",
    );
    expect(
      held.single.argumentList.arguments.first.toSource(),
      contains('.contains(planted)'),
      reason: "the history's list holds it",
    );
    expect(
      _declarationOf('written', member('remove')).initializer?.toSource(),
      '[if (_remembered) ...recents, if (_planted) planted, '
      'if (_submitted) query]',
      reason: 'the rows the steps wrote, the planted recent among them',
    );
  });

  // SearchSteps' history rows come off whatever came of their writes. rest
  // notes the recents before remember writes them, as plant notes its
  // recent (Ruling 3T-56), so remove takes back the rows a write that timed
  // out partway left; the store removes a row never written quietly
  // (search_history_store_test.dart, "remove matches the trimmed,
  // lower-cased query"). And remove takes each row back in its own try, so a
  // row that fails leaves none after it, printing the failure by its type
  // alone, never the row's text (Ruling 3T-58, A4). A timeout ends the walk:
  // the store writes one at a time, so a hung write holds every row after
  // it, which would each wait out its own bound (Ruling 3T-61).
  test('SearchSteps notes the recents before it writes them, and remove '
      'takes each history row back in a try of its own, naming no row, '
      'until one times out', () {
    final stepsUnit = _unitOf(_searchSteps);
    MethodDeclaration member(String name) =>
        _nodesIn<MethodDeclaration>(stepsUnit).singleWhere(
          (method) => method.name.lexeme == name,
          orElse: () => fail('SearchSteps has no $name'),
        );
    final rest = member('rest');
    final noted = [
      for (final assignment in _nodesIn<AssignmentExpression>(rest))
        if (assignment.toSource() == '_remembered = true') assignment,
    ];
    final writes = [
      for (final call in _nodesIn<MethodInvocation>(rest))
        if (call.methodName.name == 'remember') call,
    ];
    expect(
      [noted.length, writes.length],
      [1, 1],
      reason: 'rest notes the recents once, and writes them once',
    );
    expect(
      noted.single.end,
      lessThan(writes.single.offset),
      reason:
          'noted before the writes, so remove takes the recents back however '
          'the writes ended',
    );

    final remove = member('remove');
    final loops = [
      for (final loop in _nodesIn<ForStatement>(remove))
        if (loop.forLoopParts case ForEachParts(:final iterable)
            when const {
              'written',
              'written.indexed',
            }.contains(iterable.toSource()))
          loop,
    ];
    expect(loops, hasLength(1), reason: 'remove walks the rows written once');
    final loop = loops.single;
    expect(
      [
        for (final at in _nodesIn<TryStatement>(remove))
          if (at.offset < loop.offset && at.end > loop.end) at,
      ],
      isEmpty,
      reason: 'no try round the whole walk, which one failure would end',
    );
    final takes = [
      for (final call in _nodesIn<MethodInvocation>(loop.body))
        if (call.methodName.name == 'remove') call,
    ];
    expect(
      [for (final take in takes) take.argumentList.toSource()],
      ['(row)'],
      reason: "the walk takes each row back through the store's remove",
    );
    final tries = _nodesIn<TryStatement>(loop.body);
    expect(
      [
        for (final at in tries)
          (
            at.body.offset < takes.single.offset &&
                at.body.end > takes.single.end,
            [
              for (final clause in at.catchClauses)
                clause.exceptionType?.toSource(),
            ].join(', '),
          ),
      ],
      [(true, 'TimeoutException, Object')],
      reason:
          'each row taken back in a try of its own, a timeout caught first, '
          'then any other failure',
    );
    final [timedOut, failed] = tries.single.catchClauses;
    String ends(CatchClause clause) => [
      for (final _ in _nodesIn<BreakStatement>(clause.body)) 'break',
      for (final _ in _nodesIn<ReturnStatement>(clause.body)) 'return',
    ].join(', ');
    expect(
      (ends(timedOut), ends(failed)),
      ('break', ''),
      reason:
          'a timeout ends the walk, its hung write holding the rows after '
          'it, and any other failure goes on to the next row',
    );
    // Each failure named by its type alone, the error only ever the target
    // of .runtimeType: a SqliteException's text can carry the statement's
    // parameters, the row's text (Ruling 3T-61). A timeout names, too, how
    // many rows it left.
    for (final (clause, names) in [
      (timedOut, ['_undo', 'error', 'runtimeType', 'left']),
      (failed, ['_undo', 'error', 'runtimeType']),
    ]) {
      final what = clause.exceptionType?.toSource();
      final printed = [
        for (final call in _nodesIn<MethodInvocation>(clause.body))
          if (call.methodName.name == 'print')
            call.argumentList.arguments.single,
      ];
      expect(printed, hasLength(1), reason: '$what: printed once');
      final identifiers = _nodesIn<SimpleIdentifier>(printed.single);
      expect(
        [for (final name in identifiers) name.name],
        unorderedEquals(names),
        reason: "$what: named by its type alone, never by the row's text",
      );
      expect(
        [
          for (final name in identifiers)
            if (name.name == 'error')
              switch (name.parent) {
                PrefixedIdentifier(:final prefix, :final identifier)
                    when identical(prefix, name) =>
                  identifier.name,
                PropertyAccess(:final target, :final propertyName)
                    when identical(target, name) =>
                  propertyName.name,
                final parent => '${parent.runtimeType}',
              },
        ],
        ['runtimeType'],
        reason:
            "$what: the error only as .runtimeType's target, never its text, "
            "which can hold the row's",
      );
    }
  });

  // The recorder's cross-check of the hold's traced frames, as the rail's and
  // Home's, on every device: read on the stick as theirs are
  // (tool/perf/README.md, "The suites").
  test("search_hold_frames: the recorder's frames of the hold", () {
    final (:body, :calls, :trace, unit: _, search: _) = _searchHoldRead();
    final reports = [
      for (final call in calls)
        if (call.methodName.name == 'reportPerf' &&
            call.argumentList.arguments[1].toSource() == "'search_hold_frames'")
          call,
    ];
    expect(
      [
        for (final report in reports)
          report.argumentList.arguments[2].toSource(),
      ],
      ['FrameStats.of(frames).toMetrics()'],
      reason: "search_hold_frames: the recorder's frames of the hold",
    );
    final report = reports.single;
    expect(report.offset, greaterThan(trace.end), reason: 'once it is over');
    expect(_guardsOf(report, body), isEmpty, reason: 'on every device');
    final recorder = _declarationOf('recorder', body);
    expect(recorder.initializer?.toSource(), 'FrameRecorder()..start()');
    expect(recorder.end, lessThan(trace.offset), reason: 'started before');
    final frames = _declarationOf('frames', body);
    expect(frames.initializer?.toSource(), 'await recorder.stop()');
    expect(frames.offset, greaterThan(trace.end), reason: 'stopped after');
    expect(
      _nodesIn<MethodInvocation>(body).where(
        (call) =>
            call.methodName.name == 'expect' &&
            call.argumentList.toSource() == '(frames, isNotEmpty)',
      ),
      hasLength(1),
      reason: 'a hold drew frames',
    );
  });

  // Ruling 3T-17: the hold starts as Search's memory check starts it:
  // SearchSteps served before the app and closed in a tear-down registered at
  // once (M6), and the app started on its overrides, TMDB's client on the
  // stand-in, and its plain origins; the extension state checked fresh; then
  // the set installed, warmed, Search shown and the query confirmed, each in
  // the body of a try whose finally takes the set off the app (M12), whatever
  // the test found.
  test("search_dpad_hold_test starts the app on SearchSteps' overrides and "
      'plain origins, and removes its set in a finally', () {
    final (:body, :calls, :search, unit: _, trace: _) = _searchHoldRead();
    final served = _declarationOf(search, body);
    final start = calls.singleWhere(
      (call) => call.methodName.name == 'startApp',
      orElse: () => fail('$_searchHold starts no app'),
    );
    expect(served.end, lessThan(start.offset), reason: 'served first');
    final closes = [
      for (final call in calls)
        if (call.methodName.name == 'addTearDown' &&
            call.argumentList.toSource() == '($search.close)')
          call,
    ];
    expect(closes, hasLength(1), reason: 'its servers stopped at the end');
    expect(
      closes.single.offset > served.end && closes.single.end < start.offset,
      isTrue,
      reason: 'registered as soon as they are up (M6)',
    );
    expect(
      _namedIn(start)['overrides']?.toSource(),
      '$search.orderedOverrides',
    );
    expect(_namedIn(start)['plainOrigins']?.toSource(), '$search.plainOrigins');
    final app = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('startApp(') ?? false,
    );
    final fresh = calls.singleWhere(
      (call) => call.methodName.name == 'expectFreshExtensionState',
      orElse: () => fail('$_searchHold never checks the extension state'),
    );
    expect(
      fresh.toSource(),
      'expectFreshExtensionState(${app.name.lexeme}.container)',
    );
    expect(fresh.parent, isA<AwaitExpression>());
    final install = calls.singleWhere(
      (call) =>
          call.methodName.name == 'install' &&
          call.target?.toSource() == search,
      orElse: () => fail('$_searchHold installs no set'),
    );
    expect(
      [fresh.offset > start.end, fresh.end < install.offset],
      [true, true],
      reason: 'the state checked fresh after the start, before the install',
    );
    // The try whose body holds the install, and its finally.
    final tries = [
      for (AstNode? at = install.parent; at != null; at = at.parent)
        if (at is TryStatement &&
            install.offset >= at.body.offset &&
            install.end <= at.body.end)
          at,
    ];
    expect(tries, hasLength(1), reason: 'the install sits in a try');
    final attempt = tries.single;
    expect(
      [
        for (final statement
            in attempt.finallyBlock?.statements ?? const <Statement>[])
          statement.toSource(),
      ],
      ['await $search.remove();'],
      reason:
          "the finally's own statement takes the set off, whatever the "
          'steps after it do (M12)',
    );
    // In the try's body, in order: the install, the warm-up, Search shown,
    // then the query confirmed.
    expect(
      [
        for (final statement in attempt.body.statements.take(4))
          statement.toSource(),
      ],
      [
        'await $search.install(${app.name.lexeme}.container);',
        'await $search.warm();',
        '${app.name.lexeme}.container.read(appNavigatorProvider).goTab('
            'AppDestination.search);',
        'await $search.confirmQuery();',
      ],
    );
    final restore = calls.singleWhere(
      (call) => call.toSource() == '${app.name.lexeme}.restore()',
      orElse: () => fail('$_searchHold never restores the app'),
    );
    expect(restore.offset, greaterThan(attempt.end), reason: 'after the try');
  });

  // Ruling 3T-17: run_android.sh drives it, CI's pixel_6 included, with an
  // endless trace buffer since it calls traceAction(, and memory_tour.sh,
  // which takes memory suites alone, never does. Both are read from the
  // scripts as they stand.
  test("search_dpad_hold_test is among run_android.sh's suites and out of the "
      "memory tour's", () {
    expect(File(_searchHold).existsSync(), isTrue, reason: _searchHold);
    expect(FileSystemEntity.isLinkSync(_searchHold), isFalse);
    // run_android.sh: its loop sees every suite of integration_test/perf, and
    // the first item of its case that takes a suite decides.
    final run = File('tool/perf/run_android.sh').readAsStringSync();
    final loop = RegExp(r'for target in (\S+); do').firstMatch(run);
    expect(loop, isNotNull, reason: "run_android.sh's loop of suites");
    expect(_globFor(_searchHold, [loop![1]!]), isNotNull);
    final items = _caseItemsOf(run, r'$target', from: loop.end);
    final item = items.firstWhere(
      (item) => _globFor(_searchHold, item.globs) != null,
      orElse: () => fail('no item of the loop takes $_searchHold'),
    );
    expect(item.body, contains('suites+='), reason: 'run_android.sh drives it');
    // Its code calls traceAction(, so its drive gets an endless trace buffer.
    expect(
      run,
      contains(
        r"""if grep -v '^[[:space:]]*//' "$target" | grep -F 'traceAction(' > /dev/null; then""",
      ),
    );
    expect(
      [
        for (final line in File(_searchHold).readAsLinesSync())
          if (!line.trimLeft().startsWith('//') &&
              line.contains('traceAction('))
            line,
      ],
      isNotEmpty,
      reason: 'a code line calls traceAction(',
    );
    // memory_tour.sh: --target takes integration_test/perf/memory_<name>_test.dart
    // alone, and the tour's own suite is memory_tour_test.dart.
    final tour = File('tool/perf/memory_tour.sh').readAsStringSync();
    final form = _caseItemsOf(tour, r'$target');
    expect(form.first.globs, ['integration_test/perf/memory_*_test.dart']);
    expect(
      _globFor(_searchHold, form.first.globs),
      isNull,
      reason: 'memory_tour.sh --target refuses it',
    );
    expect(
      tour,
      contains('tour_test=integration_test/perf/memory_tour_test.dart'),
    );
    expect(_targetSuites.keys, isNot(contains('search_dpad_hold_test.dart')));
  });

  // Ruling 3F-24: Explore's hold, on every device, under one traced action,
  // whose timeline compare.dart reads into explore_hold.*: from row 1's first
  // card, Right held 19 repeats, then Down by the device's count, read beside
  // its end stops before the hold, at a remote's cadence in real time. Each
  // hold goes through holdReadingPresses, which reads every press from
  // Explore's focus engine, found before the trace, and once the trace is
  // over expectRepeatsJumped judges each hold's presses (Ruling 3F-23), as
  // Home's hold does. Then ten single presses, each timed to its first frame,
  // as Home's are, which every Android run makes, a phone's included.
  test('explore_dpad_hold_test holds Right then Down under one traced action '
      'keyed explore_hold_timeline through holdReadingPresses, judges each '
      'hold with expectRepeatsJumped, then times ten single presses', () {
    final (:unit, :body, :calls, explore: _, app: _) = _exploreSuiteRead(
      _exploreHold,
    );
    final trace = _traceOf(calls);
    final named = _namedIn(trace);
    expect(
      named['reportKey']?.toSource(),
      "'explore_hold_timeline'",
      reason: 'the timeline compare.dart reads into explore_hold.*',
    );
    expect(
      named['streams']?.toSource(),
      "const ['Dart', 'Embedder', 'GC']",
      reason:
          "the streams the summary reads, so the hold's timeline stays "
          'whole (Ruling F5)',
    );
    final action = trace.argumentList.arguments.first;
    expect(action, isA<FunctionExpression>(), reason: 'the holds are its own');
    // Every hold reads its presses (Ruling 3F-23): no plain hold.
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'hold') call.toSource(),
      ],
      isEmpty,
      reason: 'each hold goes through holdReadingPresses',
    );
    final holds = [
      for (final call in calls)
        if (call.methodName.name == 'holdReadingPresses') call,
    ];
    expect(
      [
        for (final hold in holds)
          (
            hold.argumentList.arguments[1].toSource(),
            _namedIn(hold)['repeats']?.toSource(),
            hold.offset > action.offset && hold.end < action.end,
          ),
      ],
      [("'R'", '19', true), ("'D'", 'ends.downRepeats', true)],
      reason:
          "Right held 19 repeats along row 1, then Down by the device's "
          'count, each inside the one traced action',
    );
    // In real time, so the frames drawn are the app's own, by the device.
    _checkHoldWaits(body, hold: 'explore_hold', trace: trace, holds: holds);
    for (final hold in holds) {
      final held = _namedIn(hold);
      expect(
        held['initialDelay']?.toSource(),
        'const Duration(milliseconds: 400)',
        reason: "a remote's cadence: its first repeat after 400 ms",
      );
      expect(held['interval'], isNull, reason: "the remote's 50 ms");
      // Each press read from Explore's focus engine, found before the
      // trace, so that no read walks the tree inside it.
      final read = held['lastPress'];
      expect(
        read,
        isA<FunctionExpression>().having(
          (function) => function.body,
          'body',
          isA<ExpressionFunctionBody>().having(
            (body) => body.expression,
            'expression',
            isA<PrefixedIdentifier>().having(
              (record) => record.identifier.name,
              'identifier',
              'debugLastPress',
            ),
          ),
        ),
        reason: '<the engine>.debugLastPress, read at each press',
      );
      final engine =
          ((read! as FunctionExpression).body as ExpressionFunctionBody)
                  .expression
              as PrefixedIdentifier;
      final found = _declarationOf(engine.prefix.name, body);
      expect(
        found.initializer?.toSource(),
        'FocusEngine.of(tester.element(find.byType(ExploreScreen)))',
        reason: "Explore's focus engine",
      );
      expect(found.end, lessThan(trace.offset), reason: 'found before it');
    }
    // Where Right ended, read between the holds.
    expect(
      [
        for (final assignment in _nodesIn<AssignmentExpression>(body))
          if (assignment.offset > holds.first.end &&
              assignment.end < holds.last.offset)
            assignment.toSource(),
      ],
      ['afterRight = focusedStopId()'],
    );
    // Each hold judged once the trace is over, by expectRepeatsJumped over
    // the presses it read: each hold's presses kept as it returns them, then
    // judged in the holds' order, on every device.
    final kept = [
      for (final hold in holds)
        if (hold.parent case AwaitExpression(
          parent: AssignmentExpression(:final leftHandSide),
        ))
          leftHandSide.toSource(),
    ];
    expect(kept, hasLength(holds.length), reason: "each hold's presses kept");
    final judged = [
      for (final call in calls)
        if (call.methodName.name == 'expectRepeatsJumped') call,
    ];
    expect(
      [
        for (final judge in judged)
          judge.argumentList.arguments.first.toSource(),
      ],
      kept,
      reason: "each hold's presses judged, once, in the holds' order",
    );
    for (final judge in judged) {
      expect(judge.offset, greaterThan(trace.end), reason: 'after the hold');
      expect(_guardsOf(judge, body), isEmpty, reason: 'on every device');
      expect(_namedIn(judge)['reason'], isNotNull);
    }
    // No press's jumped read by the suite, nor by its support on its behalf:
    // the helper judges each (Ruling 3F-23).
    for (final (path, source) in [
      (_exploreHold, unit),
      (_exploreSteps, _unitOf(_exploreSteps)),
      (_exploreHoldEnds, _unitOf(_exploreHoldEnds)),
    ]) {
      expect(_jumpedReadsIn(source), isEmpty, reason: '$path reads no jumped');
    }
    // Then ten single presses, each timed to its first frame, after the hold.
    final presses = [
      for (final loop in _nodesIn<ForStatement>(body))
        if (loop.body.toSource().contains('sendKeyEvent(')) loop,
    ];
    expect(presses, hasLength(1), reason: 'one loop of single presses');
    final loop = presses.single;
    expect(loop.forLoopParts.toSource(), 'var i = 0; i < 10; i++');
    expect(loop.body.toSource(), contains('firstFrameBuiltAfter('));
    expect(loop.offset, greaterThan(trace.end), reason: 'after the hold');
    final timedNames = _reportedIn(body, 'explore_key_to_focus').keys;
    expect(timedNames, unorderedEquals(['p90_ms', 'max_ms']));
    final timed = calls.singleWhere(
      (call) =>
          call.methodName.name == 'reportPerf' &&
          call.argumentList.arguments[1].toSource() == "'explore_key_to_focus'",
    );
    expect(timed.offset, greaterThan(loop.end));
    // Every Android run makes them, a phone's included, as Home's.
    expect(
      File('tool/perf/require/android.txt')
          .readAsLinesSync()
          .where((metric) => metric.startsWith('explore_key_to_focus.')),
      unorderedEquals([
        for (final metric in timedNames) 'explore_key_to_focus.$metric',
      ]),
      reason: 'android.txt requires the two',
    );
  });

  // Ruling 3F-33, I4 and M20: the hold shows Explore, then lands TMDB mode's
  // rows with ExploreSteps.landRows, once, before anything is focused or
  // traced, so where it ends never waits on an answer, and the frames
  // landRows pumps fall in no measured window. Its ten single presses are
  // Rights along row 8 from its first card, explore-tmdb.7.0, focus put
  // there first, as Home's go along its tenth row. Both focuses are
  // ExploreSteps.focusOn's, on every device, since off a TV first focus is
  // nothing, and each is followed by the app idle and nothing else.
  test("explore_dpad_hold_test lands TMDB mode's rows with landRows before "
      'its holds, and times ten Rights along row 8 from explore-tmdb.7.0, '
      'focus put there first', () {
    final (:body, :calls, :app, unit: _, explore: _) = _exploreSuiteRead(
      _exploreHold,
    );
    final trace = _traceOf(calls);
    final shown = calls.singleWhere(
      (call) =>
          call.toSource() ==
          '$app.container.read(appNavigatorProvider)'
              '.goTab(AppDestination.explore)',
      orElse: () => fail('$_exploreHold never shows Explore'),
    );
    final lands = [
      for (final call in calls)
        if (call.methodName.name == 'landRows') call,
    ];
    expect(
      [for (final land in lands) land.toSource()],
      ['ExploreSteps.landRows(tester, $app.container, ExploreMode.tmdb)'],
      reason: "TMDB mode's rows landed once, on the started app",
    );
    final land = lands.single;
    expect(land.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(_guardsOf(land, body), isEmpty, reason: 'on every device');
    expect(land.offset, greaterThan(shown.end), reason: 'once Explore shows');
    final focuses = [
      for (final call in calls)
        if (call.methodName.name == 'focusOn' &&
            call.target?.toSource() == 'ExploreSteps')
          call,
    ];
    expect(
      [for (final focus in focuses) focus.argumentList.arguments[1].toSource()],
      ["'explore-tmdb.0.0'", "'explore-tmdb.7.0'"],
      reason:
          "row 1's first card for the hold, then row 8's for the single "
          'presses',
    );
    for (final focus in focuses) {
      expect(focus.parent, isA<AwaitExpression>(), reason: 'awaited');
      expect(
        _guardsOf(focus, body),
        isEmpty,
        reason: 'on every device: off a TV first focus is nothing',
      );
    }
    final [start, row8] = focuses;
    expect(land.end, lessThan(start.offset), reason: 'landed before focus');
    // Nothing awaited between the landing and row 1's focus: on TV-low row 2
    // isn't built at the page's top, so the hold's start waits for no row 2
    // (Ruling 3F-33, I4; Ruling 3F-88).
    expect(
      [
        for (final wait in _nodesIn<AwaitExpression>(body))
          if (wait.offset > land.end && wait.end < start.offset)
            wait.toSource(),
      ],
      isEmpty,
      reason: "nothing awaited between the landing and row 1's focus",
    );
    expect(start.end, lessThan(trace.offset), reason: 'focused before it');
    // Then the app idle, the one wait between row 1's focus and the trace, so
    // no frame of the card's reveal falls inside it.
    expect(
      [
        for (final wait in _nodesIn<AwaitExpression>(body))
          if (wait.offset > start.end && wait.end < trace.offset)
            (wait.toSource(), _guardsOf(wait, body).isEmpty),
      ],
      [('await waitForIdle(binding)', true)],
      reason:
          "the app idle between row 1's first card's focus and the trace, "
          'and nothing else awaited there',
    );
    // The single presses: one loop of ten Rights, after row 8's focus and
    // the app idle.
    final loops = [
      for (final loop in _nodesIn<ForStatement>(body))
        if (loop.body.toSource().contains('sendKeyEvent(')) loop,
    ];
    expect(loops, hasLength(1), reason: 'one loop of single presses');
    final loop = loops.single;
    expect(loop.forLoopParts.toSource(), 'var i = 0; i < 10; i++');
    expect(
      [
        for (final call in _nodesIn<MethodInvocation>(loop.body))
          if (call.methodName.name == 'sendKeyEvent')
            (
              call.argumentList.arguments.first.toSource(),
              _namedIn(call)['physicalKey']?.toSource(),
            ),
      ],
      [('LogicalKeyboardKey.arrowRight', 'PhysicalKeyboardKey.arrowRight')],
      reason: 'each press a Right, along row 8',
    );
    expect(
      row8.offset > trace.end && row8.end < loop.offset,
      isTrue,
      reason: "row 8's first card focused between the hold and the presses",
    );
    expect(
      [
        for (final wait in _nodesIn<AwaitExpression>(body))
          if (wait.offset > row8.end && wait.end < loop.offset) wait.toSource(),
      ],
      ['await waitForIdle(binding)'],
      reason: 'then the app idle, and nothing else awaited before them',
    );
  });

  // Ruling 3F-24: where the hold ends, by the device. `exploreHoldEnds`
  // names each end stop by its row and its kind, the stop's last part,
  // beside the repeats Down is held to reach it, and the suite reads them by
  // the device's facts before the hold. On a TV Right ends on row 1's View
  // all tile, `end`, and Down, 6 repeats, seven moves, enters each row on its
  // first card, `0`, ending on row 8's. Off a TV the twentieth Right moves
  // nothing, so Right ends on the twentieth card, `19`, and Down, 13
  // repeats, walks each row's heading and then its first card, ending on row 8's
  // first card too. A
  // stop, a count or a branch turned round fails here; explore_tv_test.dart
  // and explore_screen_test.dart hold Right and Down by the same counts and
  // pin where the engine lands, reading `exploreHoldEnds` from a file of
  // constants alone, which imports nothing.
  test('explore_dpad_hold_test expects the ends exploreHoldEnds gives, by '
      "the device's facts", () {
    final endsUnit = _unitOf(_exploreHoldEnds);
    expect(
      [
        for (final directive in endsUnit.directives)
          if (directive is UriBasedDirective) directive.toSource(),
      ],
      isEmpty,
      reason: '$_exploreHoldEnds imports nothing, and has no part',
    );
    expect(
      [
        for (final declaration in endsUnit.declarations)
          if (declaration case TopLevelVariableDeclaration(:final variables)
              when variables.isConst)
            for (final variable in variables.variables) variable.name.lexeme,
      ],
      ['exploreHoldEnds'],
      reason: 'it declares one constant, exploreHoldEnds, and nothing else',
    );
    expect(endsUnit.declarations, hasLength(1));
    // Explore's two host cases read it, and nothing else of the perf
    // harness's support but, on a TV, the memory check's walk, a file of
    // records alone too (Task 3F-16b).
    for (final (path, read) in const [
      (
        'test/features/explore/explore_tv_test.dart',
        [
          '../../../integration_test/perf/support/explore_hold_ends.dart',
          '../../../integration_test/perf/support/explore_walk.dart',
        ],
      ),
      (
        'test/features/explore/explore_screen_test.dart',
        ['../../../integration_test/perf/support/explore_hold_ends.dart'],
      ),
    ]) {
      expect(
        [
          for (final directive in _unitOf(path).directives)
            if (directive case ImportDirective(:final uri)
                when uri.stringValue?.contains('integration_test/') ?? false)
              uri.stringValue,
        ],
        read,
        reason: path,
      );
    }
    expect(
      _constantOf(_declarationOf('exploreHoldEnds', endsUnit).initializer),
      {
        'tv': {
          'right': {'row': 0, 'kind': 'end'},
          'down': {'row': 7, 'kind': '0'},
          'downRepeats': 6,
        },
        'offTv': {
          'right': {'row': 0, 'kind': '19'},
          'down': {'row': 7, 'kind': '0'},
          'downRepeats': 13,
        },
      },
      reason:
          "row 1's View all tile and row 8's first card on a TV, Down held 6 "
          "repeats; row 1's twentieth card and row 8's first card off one, Down "
          'held 13, two presses a row',
    );
    final (:body, :calls, :app, unit: _, explore: _) = _exploreSuiteRead(
      _exploreHold,
    );
    final trace = _traceOf(calls);
    expect(
      _declarationOf('tv', body).initializer?.toSource(),
      '$app.container.read(deviceFactsProvider).isTv',
      reason: 'tv is whether the device is a TV',
    );
    final ends = _declarationOf('ends', body);
    expect(
      ends.initializer?.toSource(),
      'tv ? exploreHoldEnds.tv : exploreHoldEnds.offTv',
      reason: "a TV's stops on a TV, and the others off one",
    );
    expect(
      ends.end,
      lessThan(trace.offset),
      reason: "the device's end stops and Down's count, read before the hold",
    );
    // Where Right ended, then where Down did, each read on its stop once the
    // hold is over, and nothing else expected of either.
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'expect' &&
              call.offset > trace.end &&
              const {
                'afterRight',
                'focusedStopId()',
              }.contains(call.argumentList.arguments.first.toSource()))
            (
              call.argumentList.arguments[0].toSource(),
              call.argumentList.arguments[1].toSource(),
            ),
      ],
      [
        ('afterRight', r"'explore-tmdb.${ends.right.row}.${ends.right.kind}'"),
        (
          'focusedStopId()',
          r"'explore-tmdb.${ends.down.row}.${ends.down.kind}'",
        ),
      ],
      reason: 'where Right ended, then where Down did, each by exploreHoldEnds',
    );
  });

  // The recorder's cross-check of the hold's traced frames, as Home's and
  // Search's, on every device: read on the stick as theirs are
  // (tool/perf/README.md, "The suites").
  test("explore_hold_frames: the recorder's frames of the hold", () {
    final (:body, :calls, unit: _, explore: _, app: _) = _exploreSuiteRead(
      _exploreHold,
    );
    final trace = _traceOf(calls);
    final reports = [
      for (final call in calls)
        if (call.methodName.name == 'reportPerf' &&
            call.argumentList.arguments[1].toSource() ==
                "'explore_hold_frames'")
          call,
    ];
    expect(
      [
        for (final report in reports)
          report.argumentList.arguments[2].toSource(),
      ],
      ['FrameStats.of(frames).toMetrics()'],
      reason: "explore_hold_frames: the recorder's frames of the hold",
    );
    final report = reports.single;
    expect(report.offset, greaterThan(trace.end), reason: 'once it is over');
    expect(_guardsOf(report, body), isEmpty, reason: 'on every device');
    final recorder = _declarationOf('recorder', body);
    expect(recorder.initializer?.toSource(), 'FrameRecorder()..start()');
    expect(recorder.end, lessThan(trace.offset), reason: 'started before');
    final frames = _declarationOf('frames', body);
    expect(frames.initializer?.toSource(), 'await recorder.stop()');
    expect(frames.offset, greaterThan(trace.end), reason: 'stopped after');
    expect(
      calls.where(
        (call) =>
            call.methodName.name == 'expect' &&
            call.argumentList.toSource() == '(frames, isNotEmpty)',
      ),
      hasLength(1),
      reason: 'a hold drew frames',
    );
  });

  // Ruling 3F-25: Explore's idle, as Home's (Ruling 3E-18 and I6), rotating
  // and then paused, on the real app over ExploreSteps in TMDB mode. On
  // macOS the window is set below large first, where the hero shows no queue
  // whose thumbnails fade in after each change, and a frame at that size is
  // waited for. The rotating window is the shared one, which leaves the
  // hero's changes out and checks itself (a change in it, each settle in the
  // frame after its fade's last, every change settled); the fade's length is
  // the suite's own reading, each of the window's changes timed; and the
  // reports come only after every check. Every Android run and the desktop
  // run make its four metrics.
  test('explore_idle_test sets the window below 1,200 dp on macOS before it '
      "measures, leaves the hero's changes out of its count, and checks a "
      'change in its window', () {
    final (:unit, :body, :calls, explore: _, app: _) = _exploreSuiteRead(
      _exploreIdle,
    );
    // The rotating window, measured through the shared helper, awaited, so
    // its checks end before the suite goes on.
    final windows = [
      for (final call in calls)
        if (call.methodName.name == 'rotatingWindow') call,
    ];
    expect(windows, hasLength(1), reason: 'one window, the shared one');
    final window = windows.single;
    expect(window.parent, isA<AwaitExpression>(), reason: 'awaited');
    // What it measures first: the window, or a read of the requests.
    final reads = [
      for (final read in _nodesIn<PrefixedIdentifier>(body))
        if (read.toSource() == 'binding.requests') read,
    ];
    final firstMeasure = <AstNode>[
      window,
      ...reads,
    ].reduce((a, b) => a.offset <= b.offset ? a : b);
    // The window, on macOS alone.
    final sizes = [
      for (final call in calls)
        if (call.methodName.name == 'setSize' &&
            call.target?.toSource() == 'windowManager')
          call,
    ];
    expect(sizes, hasLength(1), reason: 'the window is set once');
    final size = sizes.single;
    final macWindow = RegExp(r'Size\((\d+), (\d+)\)')
        .firstMatch(_madeOf(size.argumentList.arguments.first, unit));
    expect(macWindow, isNotNull, reason: 'a size of whole numbers');
    final (width, height) = (
      int.parse(macWindow![1]!),
      int.parse(macWindow[2]!),
    );
    expect((width, height), (1024, 720), reason: "1,024 × 720, as Home's");
    expect(width, lessThan(1200), reason: 'below large, 1,200 dp');
    expect(
      [for (final guard in _guardsOf(size, body)) guard.toSource()],
      ['defaultTargetPlatform == TargetPlatform.macOS'],
      reason: "on macOS alone: elsewhere the window is the device's",
    );
    final around = _blockOf(size).statements;
    final at = around.indexWhere(
      (statement) =>
          statement.offset <= size.offset && size.end <= statement.end,
    );
    expect(
      at + 1 < around.length ? around[at + 1].toSource() : null,
      allOf(startsWith('await pollUntil('), contains('getSize(')),
      reason: 'then a frame laid out at that size, waited for',
    );
    expect(
      size.end,
      lessThan(firstMeasure.offset),
      reason:
          'before it measures: before its window and its first read of '
          'the requests',
    );
    final header = File(_exploreIdle)
        .readAsLinesSync()
        .takeWhile((line) => line.startsWith('//'))
        .join(' ');
    expect(
      header,
      allOf(contains('1,024 × 720'), contains('macOS')),
      reason: 'its header says so',
    );
    // The hero's changes left out of both counts: the window counts the
    // requests outside them, and the paused count reads them itself.
    _expectHeroChangesLeftOut(_exploreIdle, body, firstMeasure);
    expect(
      _madeOf(_reportedIn(body, 'idle_explore')['requests_5s']!, unit),
      allOf(contains('rotatingWindow('), contains('.outside')),
      reason:
          "idle_explore.requests_5s is the window's count outside the "
          'changes',
    );
    expect(
      _madeOf(_reportedIn(body, 'idle_explore_paused')['requests_5s']!, unit),
      allOf(
        contains('binding.requests.outside'),
        isNot(contains('binding.requests.total')),
      ),
      reason:
          'idle_explore_paused.requests_5s counts the requests outside the '
          "hero's changes",
    );
    // A change in the window, each settle, and every change settled: the
    // shared window checks them before it gives its counts.
    _expectRotatingWindowChecks();
    // Paused: a press first, which shows focus, then focus on the hero's
    // art, on every device, once the window is over.
    final art = calls.singleWhere(
      (call) =>
          call.methodName.name == 'focusOn' &&
          call.target?.toSource() == 'ExploreSteps' &&
          call.argumentList.arguments[1].toSource() == "'explore-hero.art'",
      orElse: () => fail("it never focuses the hero's art"),
    );
    expect(_guardsOf(art, body), isEmpty, reason: 'on every device');
    final shows = [
      for (final call in calls)
        if (call.methodName.name == 'sendKeyEvent') call,
    ];
    expect(shows, hasLength(1), reason: 'one press, which shows focus');
    expect(
      shows.single.offset > window.end && shows.single.end < art.offset,
      isTrue,
      reason: "after the window, then the art's focus",
    );
    // Each of the window's changes faded in and was timed: the suite's own
    // check, beside the window's. Both reports come after every check.
    final fades = _expectsOn(calls, 'fadeMs');
    expect(fades, hasLength(1), reason: 'the fades are checked once');
    expect(
      fades.single.argumentList.arguments[1].toSource(),
      startsWith('hasLength('),
      reason: "one fade timed for each of the window's changes",
    );
    final lastCheck = [
      window,
      ...fades,
    ].map((check) => check.end).reduce((a, b) => a > b ? a : b);
    for (final name in ['idle_explore', 'explore_hero']) {
      final report = calls.singleWhere(
        (call) =>
            call.methodName.name == 'reportPerf' &&
            call.argumentList.arguments[1].toSource() == "'$name'",
        orElse: () => fail('it reports no $name'),
      );
      expect(
        report.offset,
        greaterThan(lastCheck),
        reason: '$name is reported only once the window passed its checks',
      );
    }
    // The fade's length: the window's largest start to fadeEnd, timed as
    // each phase is heard (Ruling 3E-21).
    final heard = _namedIn(
      calls.singleWhere(
        (call) =>
            call.methodName.name == 'install' &&
            call.target?.toSource() == 'HeroChanges',
      ),
    )['onPhase'];
    expect(
      heard?.toSource(),
      allOf(
        contains('Timeline.now'),
        contains('NfHeroTransitionPhase.start'),
        contains('NfHeroTransitionPhase.fadeEnd'),
      ),
      reason: "each change's start and fadeEnd, on the timeline's clock",
    );
    // Its four metrics, which every Android run and the desktop run make.
    final metrics = [
      for (final name in const [
        'idle_explore',
        'explore_hero',
        'idle_explore_paused',
      ])
        for (final metric in _reportedIn(body, name).keys) '$name.$metric',
    ];
    expect(
      metrics,
      unorderedEquals(const [
        'idle_explore.requests_5s',
        'explore_hero.transitions_per_5s',
        'explore_hero.transition_max_ms',
        'idle_explore_paused.requests_5s',
      ]),
    );
    for (final list in const ['android', 'desktop']) {
      expect(
        File('tool/perf/require/$list.txt').readAsLinesSync(),
        containsAll(metrics),
        reason: '$list.txt requires its four',
      );
    }
  });

  // Ruling 3F-25: Explore's idle opens its rotating window as Home's does
  // (Ruling 3E-69), once Explore shows and TMDB mode's rows have landed: the
  // first change settled, then Explore at rest, no frame asked for over a
  // settle span, bounded and naming what it waits for, then the next
  // change's settled, just after which the window opens. On a TV focus goes
  // first onto row 1's first card, explore-tmdb.0.0, which keeps the page at
  // its top with the hero in view; off a TV it stays where the start left
  // it, hidden, the hero in full view.
  test('explore_idle_test opens its rotating window on an idle Explore, focus '
      'on explore-tmdb.0.0 on a TV', () {
    final (:unit, :body, :calls, :app, explore: _) = _exploreSuiteRead(
      _exploreIdle,
    );
    final window = calls.singleWhere(
      (call) => call.methodName.name == 'rotatingWindow',
    );
    // The statements round the window, in their order, and those before it.
    final statements = _blockOf(window).statements;
    final opens = statements.indexWhere(
      (statement) =>
          statement.offset <= window.offset && window.end <= statement.end,
    );
    final before = statements.take(opens).toList();
    int at(String source) =>
        before.indexWhere((statement) => statement.toSource() == source);
    bool settles(Statement statement) =>
        statement.toSource().startsWith('await changes.untilSettled(');
    final shown = at(
      '$app.container.read(appNavigatorProvider)'
      '.goTab(AppDestination.explore);',
    );
    final landed = at(
      'await ExploreSteps.landRows(tester, $app.container, ExploreMode.tmdb);',
    );
    final first = before.indexWhere(settles);
    final rest = before.indexWhere(
      (statement) =>
          statement.toSource().startsWith('await waitForIdle(binding,'),
    );
    final next = before.lastIndexWhere(settles);
    expect(
      [shown, landed, first, rest],
      everyElement(isNot(-1)),
      reason:
          'Explore shown, its rows landed, the first change and Explore at '
          'rest, each before the window',
    );
    expect(
      [
        shown < landed,
        landed < first,
        first < rest,
        rest < next,
        next + 1 == opens,
      ],
      everyElement(isTrue),
      reason:
          'Explore shown, its rows landed, the first change settled, then '
          "Explore at rest, then the next change's settled, and the window "
          'opens just after it',
    );
    // The wait: a span with no frame request, bounded, naming Explore.
    final idle = _nodesIn<MethodInvocation>(before[rest])
        .singleWhere((call) => call.methodName.name == 'waitForIdle');
    final named = _namedIn(idle);
    expect(
      named.keys,
      containsAll(['quiet', 'timeout', 'what']),
      reason: 'a settle span, a bound, and what it waits for',
    );
    expect(
      _madeOf(named['what']!, unit),
      allOf(contains('Explore'), contains('rotating window')),
    );
    // On a TV, focus onto row 1's first card, once the rows landed and
    // before the first change is waited for; off a TV focus stays where the
    // start left it.
    final rotate = [
      for (final call in calls)
        if (call.methodName.name == 'focusOn' &&
            call.target?.toSource() == 'ExploreSteps' &&
            call.argumentList.arguments[1].toSource() == "'explore-tmdb.0.0'")
          call,
    ];
    expect(rotate, hasLength(1), reason: "row 1's first card, focused once");
    final branch = _guardsOf(rotate.single, body);
    expect(branch, hasLength(1), reason: 'on a TV alone');
    // Which way it points: the focus is the then branch of an if whose
    // condition is the device's facts' isTv itself, with no else, and no
    // other focus comes before the window.
    expect(
      branch.single.toSource(),
      '$app.container.read(deviceFactsProvider).isTv',
      reason: "the device's facts say it is a TV",
    );
    final decision = branch.single.parent;
    expect(decision, isA<IfStatement>(), reason: 'an if decides it');
    final tvOnly = decision! as IfStatement;
    expect(
      rotate.single.offset >= tvOnly.thenStatement.offset &&
          rotate.single.end <= tvOnly.thenStatement.end,
      isTrue,
      reason: 'in its then branch: on a TV',
    );
    expect(tvOnly.elseStatement, isNull, reason: 'and nothing off a TV');
    expect(
      [
        for (final call in calls)
          if (const {
                'focusOn',
                'focusStop',
                'requestFocus',
                'sendKeyEvent',
              }.contains(call.methodName.name) &&
              call.end < window.offset)
            call,
      ],
      [same(rotate.single)],
      reason: 'nothing else moves focus before the window, on any device',
    );
    expect(
      tvOnly.offset > before[landed].end && tvOnly.end < before[first].offset,
      isTrue,
      reason: 'once the rows landed, before the first change is waited for',
    );
  });

  // Ruling 3F-26: every suite that shows Explore serves ExploreSteps, starts
  // the app on its overrides, and writes Explore's three preferences back and
  // stops its servers in the finally of the try that shows Explore, the
  // started app's container passed, whatever the run found: so no later
  // suite on the same install starts in Anime mode and asks the real AniList
  // (EF§6). Its servers are stopped in a tear-down registered as soon as they
  // are up too (M6). Plan 3F's hold, idle and memory check serve it, and the
  // UI-isolate suite does for its tab switches, which show Explore from a
  // loop over a const list of the tabs (Task 3F-16b; Ruling 3F-88); a suite
  // that serves it later is held to the same.
  test('every suite that serves ExploreSteps passes its overrides to '
      'startApp, and resets and closes it in a finally, whatever the run '
      'found', () {
    final serving = <String>[];
    for (final file in Directory('integration_test/perf').listSync()) {
      if (file is! File || !file.path.endsWith('_test.dart')) continue;
      final name = file.uri.pathSegments.last;
      final unit = _unitOf(file.path);
      final served = [
        for (final declaration in _nodesIn<VariableDeclaration>(unit))
          if (declaration.initializer?.toSource().contains(
                'ExploreSteps.serve(',
              ) ??
              false)
            declaration,
      ];
      if (served.isEmpty) continue;
      serving.add(name);
      expect(served, hasLength(1), reason: '$name serves ExploreSteps once');
      final steps = served.single.name.lexeme;
      final calls = _nodesIn<MethodInvocation>(unit);
      final starts = [
        for (final call in calls)
          if (call.methodName.name == 'startApp') call,
      ];
      expect(starts, hasLength(1), reason: '$name starts the app once');
      final start = starts.single;
      expect(
        served.single.end,
        lessThan(start.offset),
        reason: '$name: served before the app',
      );
      final overrides = _namedIn(start)['overrides']?.toSource();
      expect(
        overrides == '$steps.overrides' ||
            (overrides?.contains('...$steps.overrides') ?? false),
        isTrue,
        reason: "$name passes ExploreSteps' overrides to startApp: $overrides",
      );
      expect(
        [
          for (final call in calls)
            if (call.methodName.name == 'addTearDown')
              call.argumentList.toSource(),
        ],
        contains('($steps.close)'),
        reason: '$name: its servers stopped once the test ends (M6)',
      );
      final app = _nodesIn<VariableDeclaration>(unit)
          .singleWhere(
            (declaration) =>
                declaration.initializer?.toSource().contains('startApp(') ??
                false,
          )
          .name
          .lexeme;
      // Each try whose body shows Explore writes its preferences back, then
      // stops its servers, in its finally. Explore shows by its tab:
      // goTab(AppDestination.explore), or goTab of a for-in's variable over a
      // const list that holds AppDestination.explore, as the UI-isolate
      // suite's switches are (Ruling 3F-88).
      bool showsExplore(MethodInvocation call) {
        if (call.methodName.name != 'goTab') return false;
        final tab = call.argumentList.arguments.singleOrNull?.toSource();
        if (tab == 'AppDestination.explore') return true;
        for (AstNode? at = call.parent; at != null; at = at.parent) {
          if (at
              case ForStatement(
                forLoopParts: ForEachPartsWithDeclaration(
                  :final loopVariable,
                  :final iterable,
                ),
              )
              when loopVariable.name.lexeme == tab) {
            return iterable is ListLiteral &&
                iterable.isConst &&
                iterable.elements.any(
                  (element) => element.toSource() == 'AppDestination.explore',
                );
          }
        }
        return false;
      }

      final shows = [
        for (final call in calls)
          if (showsExplore(call)) call,
      ];
      expect(shows, isNotEmpty, reason: '$name shows Explore');
      for (final show in shows) {
        final tries = [
          for (AstNode? at = show.parent; at != null; at = at.parent)
            if (at is TryStatement &&
                show.offset >= at.body.offset &&
                show.end <= at.body.end)
              at,
        ];
        expect(
          [
            for (final attempt in tries)
              for (final statement
                  in attempt.finallyBlock?.statements ?? const <Statement>[])
                statement.toSource(),
          ],
          containsAllInOrder([
            'await $steps.reset($app.container);',
            'await $steps.close();',
          ]),
          reason:
              "$name: the finally of the try that shows Explore writes its "
              "preferences back on the started app's container, then stops "
              'the servers, whatever the run found (Ruling 3F-26)',
        );
      }
    }
    expect(
      serving,
      containsAll([
        'explore_dpad_hold_test.dart',
        'explore_idle_test.dart',
        'memory_explore_stremio_test.dart',
        'memory_explore_test.dart',
        'ui_isolate_test.dart',
      ]),
      reason:
          "plan 3F's hold, idle and memory check serve it, and the UI-isolate "
          "suite's tab switches",
    );
  });

  // Rulings 3F-24 and 3F-25: run_android.sh drives both, CI's pixel_6
  // included, the hold with an endless trace buffer since it calls
  // traceAction(, and memory_tour.sh, which takes memory suites alone, never
  // does. The README names both among the suites, and its Desktop run takes
  // the idle beside Home's; perf.yml's comment names both in the run its
  // limits cover (Ruling 3F-27). Each is read as it stands.
  test('explore_dpad_hold_test and explore_idle_test are among '
      "run_android.sh's suites and out of the memory tour's", () {
    // run_android.sh: its loop sees every suite of integration_test/perf, and
    // the first item of its case that takes a suite decides.
    final script = File('tool/perf/run_android.sh').readAsStringSync();
    final loop = RegExp(r'for target in (\S+); do').firstMatch(script);
    expect(loop, isNotNull, reason: "run_android.sh's loop of suites");
    final items = _caseItemsOf(script, r'$target', from: loop!.end);
    // memory_tour.sh: --target takes integration_test/perf/memory_<name>_test.dart
    // alone, and the tour's own suite is memory_tour_test.dart.
    final tour = File('tool/perf/memory_tour.sh').readAsStringSync();
    final form = _caseItemsOf(tour, r'$target');
    expect(form.first.globs, ['integration_test/perf/memory_*_test.dart']);
    expect(
      tour,
      contains('tour_test=integration_test/perf/memory_tour_test.dart'),
    );
    for (final path in [_exploreHold, _exploreIdle]) {
      expect(File(path).existsSync(), isTrue, reason: path);
      expect(FileSystemEntity.isLinkSync(path), isFalse, reason: path);
      expect(_globFor(path, [loop[1]!]), isNotNull, reason: path);
      final item = items.firstWhere(
        (item) => _globFor(path, item.globs) != null,
        orElse: () => fail('no item of the loop takes $path'),
      );
      expect(item.body, contains('suites+='), reason: '$path: driven');
      expect(
        _globFor(path, form.first.globs),
        isNull,
        reason: '$path: memory_tour.sh --target refuses it',
      );
      expect(
        _targetSuites.keys,
        isNot(contains(path.split('/').last)),
        reason: path,
      );
    }
    // The hold's code calls traceAction(, so its drive gets an endless trace
    // buffer.
    expect(
      script,
      contains(
        r"""if grep -v '^[[:space:]]*//' "$target" | grep -F 'traceAction(' > /dev/null; then""",
      ),
    );
    expect(
      [
        for (final line in File(_exploreHold).readAsLinesSync())
          if (!line.trimLeft().startsWith('//') &&
              line.contains('traceAction('))
            line,
      ],
      isNotEmpty,
      reason: 'a code line of the hold calls traceAction(',
    );
    // The README: "The suites" names both, and the Desktop run takes the
    // idle beside Home's.
    final readme = File('tool/perf/README.md').readAsStringSync();
    String section(String heading) {
      final start = readme.indexOf('\n## $heading\n');
      expect(start, isNot(-1), reason: 'the README\'s "$heading"');
      final end = readme.indexOf('\n## ', start + 1);
      return readme.substring(start, end == -1 ? readme.length : end);
    }

    expect(
      section('The suites'),
      allOf(
        contains('`explore_dpad_hold_test.dart`'),
        contains('`explore_idle_test.dart`'),
      ),
      reason: 'the README\'s "The suites" names both',
    );
    final desktop = section('Desktop');
    final from = desktop.indexOf('- Run the start-up, idle and decode suites');
    expect(from, isNot(-1), reason: "the Desktop run's suites");
    expect(
      desktop.substring(from, desktop.indexOf('```', from)),
      allOf(
        contains('`home_idle_test.dart`'),
        contains('`explore_idle_test.dart`'),
      ),
      reason: "the Desktop run takes Explore's idle beside Home's",
    );
    // perf.yml: the comment above the suites step names both in the run its
    // limits cover.
    final workflow = File('.github/workflows/perf.yml').readAsLinesSync();
    final step = workflow.indexWhere(
      (line) => line.trim() == '- name: Run the Perf Suites',
    );
    expect(step, isNot(-1), reason: "perf.yml's suites step");
    final comment = [
      for (final line
          in workflow
              .take(step)
              .toList()
              .reversed
              .takeWhile((line) => line.trimLeft().startsWith('#')))
        line.trimLeft().substring(1).trim(),
    ].reversed.join(' ');
    expect(
      comment,
      allOf(contains('explore_dpad_hold_test'), contains('explore_idle_test')),
      reason: "perf.yml's comment names both in the run it covers",
    );
  });

  // Without its line in a list, a metric that was never measured reads "not
  // measured", and passes. What a warm Search's return costs is budgeted for a
  // run that asks for it alone.
  test('every metric with a budget is one that some run must measure', () {
    final required = {
      for (final list in Directory('tool/perf/require').listSync())
        if (list is File) ...list.readAsLinesSync(),
    };
    final budgeted = {
      for (final line in File('tool/perf/budgets.yaml').readAsLinesSync())
        if (RegExp(r'^  (\w+\.\w+): \{').firstMatch(line) case final metric?)
          metric[1]!,
    };
    expect(budgeted, hasLength(greaterThan(80)));
    expect(budgeted.difference(required), {'ui.search_return_max_gap_ms'});
  });

  // Plan 6A, §9: Settings' suite runs on every Android run, with an endless
  // trace buffer since it calls traceAction(, and reports what android.txt
  // asks for. The page beside the list is a TV's and a tablet's: a phone has
  // none, so android.txt doesn't ask for settings_preview.
  test("settings_dpad_hold_test is among run_android.sh's suites, reports what "
      'android.txt asks for, and is in the README', () {
    const path = 'integration_test/perf/settings_dpad_hold_test.dart';
    final script = File('tool/perf/run_android.sh').readAsStringSync();
    final loop = RegExp(r'for target in (\S+); do').firstMatch(script);
    expect(loop, isNotNull, reason: "run_android.sh's loop of suites");
    final item = _caseItemsOf(
      script,
      r'$target',
      from: loop!.end,
    ).firstWhere((item) => _globFor(path, item.globs) != null);
    expect(item.body, contains('suites+='), reason: 'driven');
    final source = File(path).readAsStringSync();
    expect(source, contains("reportKey: 'settings_hold_timeline'"));
    final reported = [
      for (final report in RegExp(
        r"reportPerf\(\s*binding,\s*'(\w+)'",
      ).allMatches(source))
        report[1]!,
    ];
    final asked = {
      for (final metric in File(
        'tool/perf/require/android.txt',
      ).readAsLinesSync())
        if (metric.split('.').first case final name
            when name.contains('settings') && name != 'settings_hold')
          name,
    };
    expect(reported, [
      'settings_page',
      'settings_key_to_focus',
      'settings_preview',
      'settings_hold_frames',
      'idle_settings',
    ]);
    expect(asked, reported.toSet()..remove('settings_preview'));
    expect(
      File('tool/perf/README.md').readAsStringSync(),
      contains('`settings_dpad_hold_test.dart`'),
    );
  });

  test('player_idle_test reports its three stretches, and Android\'s list '
      'alone requires them', () {
    final source = _suites()['player_idle_test.dart']!;
    final reported = [
      for (final report in RegExp(
        r"reportPerf\(\s*binding,\s*'(\w+)',\s*\{\s*'(\w+)'",
      ).allMatches(source))
        '${report[1]}.${report[2]}',
    ];
    expect(reported, [
      'player_idle.hidden_requests_30s',
      'player_idle.paused_requests_30s',
      'player_idle.bars_requests_30s',
    ]);
    final budgets = File('tool/perf/budgets.yaml').readAsStringSync();
    for (final metric in reported) {
      expect(budgets, contains('  $metric: {max: {all: '));
    }
    for (final list in Directory('tool/perf/require').listSync()) {
      expect(
        File(list.path)
            .readAsLinesSync()
            .where((metric) => metric.startsWith('player_idle')),
        list.path.endsWith('/android.txt')
            ? unorderedEquals(reported)
            : isEmpty,
        reason: list.path,
      );
    }
    expect(
      File('tool/perf/README.md').readAsStringSync(),
      contains('`player_idle_test.dart`'),
    );
  });

  // Ruling 3F-26: Explore's memory check, shaped as Search's (Ruling 3G-24),
  // its five steps' lines printed by the suite itself, as Home's are. bare is
  // sampled no sooner than 60 s after the start, the shell at rest on Home
  // with nothing of Explore built: Explore is chosen once, after bare's line,
  // for explore-rest, and Library after explore-anime's line, for library.
  // At each step it reports memexplore's five figures, read once the app is
  // idle on it: heldImagesOf's four, as Home's check reports them, and
  // explore_kept_kb, what Explore's feed keeps, read without asking anything:
  // exploreFeedBytesOf of the state the suite's one weak listen of the feed
  // last heard, a listen that neither builds the feed nor keeps it active,
  // made before Explore shows, so it hears the feed's first build, and bare's
  // is 0. A read of the feed would build it at bare, as Search's form does
  // (`exists` is true from the start, the shell's own weak listen making the
  // feed's element). Once every sample is taken it expects library's cache
  // and live at 0, the trim, and nothing else of its figures.
  test('memory_explore_test reports memexplore at its five steps, and expects '
      "library's cache and live at 0", () {
    final (:unit, :body, :calls, :app, explore: _) = _exploreSuiteRead(
      _exploreMemory,
    );
    final steps = _targetSuites['memory_explore_test.dart']!;
    expect(steps, [
      'bare',
      'explore-rest',
      'explore-walked',
      'explore-anime',
      'library',
    ], reason: "Ruling 3F-26's five steps, in order");
    final line = {
      for (final step in steps)
        step: _printOf(calls, 'PERF_TOUR step=$step budget=no'),
    };
    // bare: no sooner than 60 s after the start, counted from startApp's
    // startedAt.
    final reclaim = calls.lastWhere(
      (call) =>
          call.methodName.name == 'realDelay' &&
          call.end < line['bare']!.offset,
      orElse: () => fail("no wait comes before bare's line"),
    );
    final waited = _madeOf(reclaim.argumentList.arguments.single, unit);
    final seconds = RegExp(r'Duration\(seconds: (\d+)\)').firstMatch(waited);
    expect(seconds, isNotNull, reason: 'a wait of whole seconds');
    expect(
      int.parse(seconds![1]!),
      greaterThanOrEqualTo(60),
      reason:
          "bare no sooner than 60 s after the start (I8): the first Home's "
          'start-up mapping is reclaimed by then',
    );
    expect(
      waited,
      allOf(contains('.startedAt'), contains('Timeline.now')),
      reason: "counted from the start, startApp's startedAt, as it stands now",
    );
    expect(_guardsOf(reclaim, body), isEmpty, reason: 'waited for always');
    // Explore chosen once, after bare's line; Library after explore-anime's.
    MethodInvocation chosen(String tab) => calls.singleWhere(
      (call) =>
          call.methodName.name == 'goTab' &&
          call.argumentList.toSource() == '(AppDestination.$tab)',
      orElse: () => fail('it never chooses $tab, or chooses it twice'),
    );
    final explore = chosen('explore');
    final library = chosen('library');
    expect(
      [
        line['bare']!.end < explore.offset,
        explore.end < line['explore-rest']!.offset,
        line['explore-anime']!.end < library.offset,
        library.end < line['library']!.offset,
      ],
      everyElement(isTrue),
      reason:
          "nothing of Explore built at bare: Explore chosen after bare's "
          "line, for explore-rest; Library after explore-anime's, for library",
    );
    // What it reports: memexplore's five figures at each step, its name with
    // underscores in the key.
    final figures = _reportedIn(body, 'memexplore');
    final names = [for (final step in steps) step.replaceAll('-', '_')];
    expect(
      figures.keys,
      unorderedEquals([
        for (final name in names)
          for (final figure in [
            'decoded_mb',
            'cache_mb',
            'kept_mb',
            'live',
            'explore_kept_kb',
          ])
            '${name}_$figure',
      ]),
      reason:
          'decoded_mb, cache_mb, kept_mb, live and explore_kept_kb at each of '
          'the five steps, keyed with underscores',
    );
    // Each step's figures are heldImagesOf's, over the app's counting cache
    // and the decode audit's records, read once, once the app is idle on the
    // step and before its line, and reported in one report of the step's own.
    for (final (i, step) in steps.indexed) {
      final name = names[i];
      final figure = figures['${name}_decoded_mb'];
      expect(figure, isA<PrefixedIdentifier>(), reason: "$step's reading");
      final reading = (figure! as PrefixedIdentifier).prefix.name;
      for (final (metric, field) in const [
        ('cache_mb', 'cacheMb'),
        ('kept_mb', 'keptMb'),
        ('live', 'live'),
      ]) {
        expect(
          figures['${name}_$metric']?.toSource(),
          '$reading.$field',
          reason: "$step's $metric is its reading's",
        );
      }
      final given = [
        ?_declarationOf(reading, body).initializer,
        for (final assignment in _nodesIn<AssignmentExpression>(body))
          if (assignment.leftHandSide.toSource() == reading)
            assignment.rightHandSide,
      ];
      expect(given, hasLength(1), reason: '$step is read once');
      expect(
        _madeOf(given.single, unit),
        allOf(
          contains('heldImagesOf('),
          contains('.imageLoads'),
          contains('ArtworkDecodeAudit.records'),
        ),
        reason: "$step's figures are heldImagesOf's",
      );
      final idle = calls.lastWhere(
        (call) =>
            call.methodName.name == 'waitForIdle' &&
            call.end < line[step]!.offset,
        orElse: () => fail('no wait for idle comes before $step'),
      );
      final reports = [
        for (final call in calls)
          if (call.methodName.name == 'reportPerf' &&
              call.argumentList.toSource().contains("'${name}_decoded_mb'"))
            call,
      ];
      expect(reports, hasLength(1), reason: '$step is reported once');
      expect(
        [
          idle.end < given.single.offset,
          given.single.end < reports.single.offset,
          reports.single.end < line[step]!.offset,
          i == 0 || line[steps[i - 1]]!.end < idle.offset,
        ],
        everyElement(isTrue),
        reason:
            "$step read once the app is idle on it, and reported, before its "
            'line and after the line before',
      );
    }
    // explore_kept_kb: exploreFeedBytesOf of the state the one weak listen of
    // the feed last heard, made on the started app's container before
    // Explore shows; the listen's callback alone gives that state.
    final listens = [
      for (final call in calls)
        if (call.methodName.name == 'listen' &&
            call.argumentList.arguments.first.toSource() ==
                'exploreFeedProvider')
          call,
    ];
    expect(listens, hasLength(1), reason: 'one listen of the feed');
    final listen = listens.single;
    expect(
      listen.target?.toSource(),
      '$app.container',
      reason: "on the started app's container",
    );
    expect(
      _namedIn(listen)['weak']?.toSource(),
      'true',
      reason:
          'a weak listen, which neither builds the feed nor keeps it active',
    );
    expect(
      listen.end,
      lessThan(explore.offset),
      reason: "made before Explore shows, so it hears the feed's first build",
    );
    expect(_guardsOf(listen, body), isEmpty, reason: 'whatever the device');
    final notes = _nodesIn<AssignmentExpression>(listen.argumentList);
    expect(notes, hasLength(1), reason: 'its callback notes what it hears');
    final heard = notes.single.leftHandSide.toSource();
    expect(
      [
        for (final assignment in _nodesIn<AssignmentExpression>(unit))
          if (assignment.leftHandSide.toSource() == heard) assignment,
      ],
      [same(notes.single)],
      reason: '$heard is given by the listen alone',
    );
    for (final (i, step) in steps.indexed) {
      final kept = figures['${names[i]}_explore_kept_kb']!;
      expect(
        [for (final name in _nodesIn<SimpleIdentifier>(kept)) name.name],
        contains(heard),
        reason: "$step's explore_kept_kb reads what the listen heard",
      );
      final made = _madeOf(kept, unit);
      expect(
        made,
        contains('exploreFeedBytesOf('),
        reason: "$step's explore_kept_kb is exploreFeedBytesOf's",
      );
      for (final asking in [
        '.read(',
        '.watch(',
        '.exists(',
        '.listen(',
        'exploreFeedProvider',
      ]) {
        expect(
          made,
          isNot(contains(asking)),
          reason:
              "$step's explore_kept_kb is read without asking anything: "
              '$asking',
        );
      }
    }
    // The trim's zeros at library, checked once every sample is taken,
    // whatever came before, and nothing else expected then.
    final done = _printOf(calls, 'PERF_TOUR done');
    for (final metric in ['library_cache_mb', 'library_live']) {
      final checks = _expectsOn(calls, figures[metric]!.toSource());
      expect(checks, hasLength(1), reason: 'the test checks $metric once');
      expect(
        checks.single.argumentList.arguments[1].toSource(),
        '0',
        reason: metric,
      );
      expect(
        checks.single.offset,
        greaterThan(done.end),
        reason: '$metric is checked once PERF_TOUR done is out',
      );
      expect(
        _guardsOf(checks.single, body),
        isEmpty,
        reason: '$metric is checked whatever came before',
      );
    }
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'expect' && call.offset > done.end)
            call.argumentList.arguments.first.toSource(),
      ],
      [
        figures['library_cache_mb']!.toSource(),
        figures['library_live']!.toSource(),
      ],
      reason: "library's cache and live, and nothing else",
    );
  });

  // Ruling 3F-33, I4 (Ruling 3F-26): the memory check lands TMDB mode's rows
  // with ExploreSteps.landRows once, after explore-rest's line and before the
  // walk, so explore-rest reads Explore as a person first sees it and no
  // press of the walk waits on an answer. Once Explore shows it expects the
  // feed in TMDB mode, as the hold and the idle do, so an install an earlier
  // run left in Anime mode fails, saying so. At explore-rest and at
  // explore-anime it waits, before the app idle, for the mode's page shown:
  // row 1 shown, each row whose slot the page has built shown, row 2 where
  // the page builds it, and the hero on a slide, read from the state the
  // weak listen heard and the page's slots, so nothing asks. The walk starts
  // from row 1's first card, put there by ExploreSteps.focusOn, and presses
  // exploreWalk's keys; the way to Anime mode presses exploreToAnime's, then
  // exploreChooseKey. Each press goes through _press, sky_test's press with
  // frames pumped until focus lands on the press's stop, never a wall-clock
  // sleep. Both lists are records of a file that imports nothing, which
  // explore_tv_test.dart walks press by press on TV-low.
  test("memory_explore_test lands TMDB mode's rows with landRows before "
      'explore-walked, and waits at explore-rest and explore-anime for row 1 '
      'shown', () {
    final (:unit, :body, :calls, :app, explore: _) = _exploreSuiteRead(
      _exploreMemory,
    );
    final line = {
      for (final step in _targetSuites['memory_explore_test.dart']!)
        step: _printOf(calls, 'PERF_TOUR step=$step budget=no'),
    };
    final shown = calls.singleWhere(
      (call) =>
          call.methodName.name == 'goTab' &&
          call.argumentList.toSource() == '(AppDestination.explore)',
      orElse: () => fail('$_exploreMemory never shows Explore'),
    );
    // TMDB mode, expected once Explore shows, before explore-rest's line.
    final modes = [
      for (final call in calls)
        if (call.methodName.name == 'expect' &&
            call.argumentList.arguments[1].toSource().contains(
              'isA<ExploreFeedLive>()',
            ))
          call,
    ];
    expect(modes, hasLength(1), reason: "the feed's mode expected once");
    final mode = modes.single;
    expect(
      mode.argumentList.arguments[1].toSource(),
      contains('ExploreMode.tmdb'),
      reason: 'TMDB mode, where every suite that shows Explore leaves it',
    );
    expect(
      mode.offset > shown.end && mode.end < line['explore-rest']!.offset,
      isTrue,
      reason: 'once Explore shows, before explore-rest',
    );
    expect(_guardsOf(mode, body), isEmpty, reason: 'whatever the device');
    // The landing: once, awaited, whatever the device.
    final lands = [
      for (final call in calls)
        if (call.methodName.name == 'landRows') call,
    ];
    expect(
      [for (final land in lands) land.toSource()],
      ['ExploreSteps.landRows(tester, $app.container, ExploreMode.tmdb)'],
      reason: "TMDB mode's rows landed once, on the started app",
    );
    final land = lands.single;
    expect(land.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(_guardsOf(land, body), isEmpty, reason: 'whatever the device');
    // The walk and the way to Anime mode: one loop over each list, each press
    // through _press to the press's stop, whatever the device.
    ForStatement loopOver(String records) =>
        _nodesIn<ForStatement>(body).singleWhere(
          (loop) => switch (loop.forLoopParts) {
            ForEachPartsWithDeclaration(:final iterable) =>
              iterable.toSource() == records,
            _ => false,
          },
          orElse: () => fail('no one loop over $records'),
        );
    final walk = loopOver('exploreWalk');
    final toAnime = loopOver('exploreToAnime');
    for (final loop in [walk, toAnime]) {
      final variable = (loop.forLoopParts as ForEachPartsWithDeclaration)
          .loopVariable
          .name
          .lexeme;
      final presses = [
        for (final call in _nodesIn<MethodInvocation>(loop.body))
          if (call.methodName.name == '_press') call,
      ];
      expect(
        [for (final press in presses) press.toSource()],
        ['_press(tester, $variable.key, $variable.stop)'],
        reason: 'each press of ${loop.forLoopParts.toSource()} to its stop',
      );
      expect(presses.single.parent, isA<AwaitExpression>(), reason: 'awaited');
      expect(_guardsOf(loop, body), isEmpty, reason: 'whatever the device');
      final made = _madeOf(presses.single, unit);
      expect(
        made,
        allOf(
          contains('await press(tester, '),
          contains('await tester.pump()'),
          contains('focusedStopId()'),
        ),
        reason:
            "sky_test's press, then frames pumped until focus lands on the "
            "press's stop",
      );
      expect(
        made,
        isNot(anyOf(contains('realDelay('), contains('Future<void>.delayed('))),
        reason: 'never a wall-clock sleep',
      );
    }
    final choose = calls.singleWhere(
      (call) =>
          call.methodName.name == 'press' &&
          call.argumentList.toSource() == '(tester, exploreChooseKey)',
      orElse: () => fail('it never chooses Anime mode with OK'),
    );
    expect(choose.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(_guardsOf(choose, body), isEmpty, reason: 'whatever the device');
    // Those are the body's only presses (Ruling 3F-91): the walk's _press,
    // the way to Anime mode's and OK on the Anime segment. A press outside
    // the records would move where a step is read.
    MethodInvocation pressOf(ForStatement loop) =>
        _nodesIn<MethodInvocation>(loop.body)
            .singleWhere((call) => call.methodName.name == '_press');
    expect(
      [
        for (final call in calls)
          if (const {'press', '_press', 'hold'}.contains(call.methodName.name))
            call.offset,
      ],
      [pressOf(walk).offset, pressOf(toAnime).offset, choose.offset],
      reason:
          "the walk's press, the way to Anime mode's and OK on the Anime "
          "segment are the body's only presses",
    );
    // Row 1's first card focused at rest, and again where the walk starts.
    final focuses = [
      for (final call in calls)
        if (call.methodName.name == 'focusOn' &&
            call.target?.toSource() == 'ExploreSteps')
          call,
    ];
    expect(
      [for (final focus in focuses) focus.argumentList.arguments[1].toSource()],
      ["'explore-tmdb.0.0'", "'explore-tmdb.0.0'"],
      reason: "row 1's first card at rest, and where the walk starts",
    );
    final [rest, start] = focuses;
    // The waits for the mode's page shown: TMDB mode's at explore-rest, and
    // Anime mode's at explore-anime.
    final waits = [
      for (final call in calls)
        if (call.methodName.name == '_untilShown') call,
    ];
    expect(
      [for (final wait in waits) wait.argumentList.arguments.last.toSource()],
      ['ExploreMode.tmdb', 'ExploreMode.anime'],
      reason: "TMDB mode's page at explore-rest, then Anime mode's",
    );
    final [restWait, animeWait] = waits;
    expect(
      [
        shown.end < mode.offset,
        mode.end < restWait.offset,
        restWait.end < rest.offset,
        rest.end < line['explore-rest']!.offset,
        line['explore-rest']!.end < land.offset,
        land.end < start.offset,
        start.end < walk.offset,
        walk.end < line['explore-walked']!.offset,
        line['explore-walked']!.end < toAnime.offset,
        toAnime.end < choose.offset,
        choose.end < animeWait.offset,
        animeWait.end < line['explore-anime']!.offset,
      ],
      everyElement(isTrue),
      reason:
          'Explore shown in TMDB mode and its page waited for, focus on row '
          "1's first card, then explore-rest's line; the rows landed, row 1's "
          "first card focused and the walk, then explore-walked's line; the "
          "way to Anime mode, OK and its page waited for, then "
          "explore-anime's line",
    );
    // Nothing awaited between the landing and row 1's focus, as in the hold:
    // on TV-low row 2 isn't built at the page's top, so the walk's start
    // waits for no row 2 (Ruling 3F-33, I4; Ruling 3F-88).
    expect(
      [
        for (final wait in _nodesIn<AwaitExpression>(body))
          if (wait.offset > land.end && wait.end < start.offset)
            wait.toSource(),
      ],
      isEmpty,
      reason: "nothing awaited between the landing and row 1's focus",
    );
    for (final focus in focuses) {
      expect(focus.parent, isA<AwaitExpression>(), reason: 'awaited');
      expect(_guardsOf(focus, body), isEmpty, reason: 'whatever the device');
    }
    for (final wait in waits) {
      expect(wait.parent, isA<AwaitExpression>(), reason: 'awaited');
      expect(_guardsOf(wait, body), isEmpty, reason: 'whatever the device');
      final made = _madeOf(wait, unit);
      expect(
        made,
        allOf(
          contains('.rows.first is ExploreRowShown'),
          contains('ExploreRowSlot'),
          contains('is ExploreHeroShown'),
        ),
        reason:
            "row 1 shown, each row whose slot the page built shown, and the "
            'hero on a slide',
      );
      for (final asking in [
        '.read(',
        '.watch(',
        '.listen(',
        'exploreFeedProvider',
        'tester.pump',
      ]) {
        expect(
          made,
          isNot(contains(asking)),
          reason:
              'it reads what the weak listen heard, asks nothing and '
              'never pumps: $asking',
        );
      }
    }
    // The walk and the way to Anime mode are records of a file that imports
    // nothing, read by explore_tv_test.dart's host cases too.
    final walkUnit = _unitOf(_exploreWalk);
    expect(
      [
        for (final directive in walkUnit.directives)
          if (directive is UriBasedDirective) directive.toSource(),
      ],
      isEmpty,
      reason: '$_exploreWalk imports nothing, and has no part',
    );
    expect(
      _constantOf(_declarationOf('exploreChooseKey', walkUnit).initializer),
      'O',
      reason: 'OK chooses the focused segment',
    );
    expect(
      [
        for (final directive in unit.directives)
          if (directive case ImportDirective(:final uri)
              when uri.stringValue == 'support/explore_walk.dart')
            uri.stringValue,
      ],
      hasLength(1),
      reason: '$_exploreMemory reads its walk from $_exploreWalk',
    );
  });

  // Rulings 3F-89 and 3F-91 (Ruling 3F-26): the memory check is a TV-low
  // walk, left to right. Its walk and its way to Anime mode are a TV's D-pad
  // paths, walked press by press on TV-low alone by explore_tv_test.dart,
  // and its lines are TV-low's; sky_test's arrows are the screen's sides
  // in right-to-left too, so a right-to-left app fails the walk's first
  // Right. memory_tour.sh takes the suite on any device, where it would fail
  // partway, after its figures were taken. So it fails at once anywhere
  // else, before any step and before any figure: one expect in the test's
  // own code, whatever the device, after startApp, whose container gives
  // the device's facts, and before the weak listen, bare's wait, its report
  // and its line, and landRows. It admits the started app's TV-low fact and
  // the shown app's text direction, left to right, both, and its reason
  // names the rule. Nothing is written by then, and the tear-down stops the
  // servers.
  test('memory_explore_test fails at once unless it runs on TV-low, left to '
      "right: before the weak listen, bare's wait and report, and landRows, "
      'its reason naming Ruling 3F-26', () {
    final (unit: _, :body, :calls, :app, explore: _) = _exploreSuiteRead(
      _exploreMemory,
    );
    final guards = [
      for (final call in calls)
        if (call.methodName.name == 'expect' &&
            call.argumentList.arguments.first.toSource().contains(
              'deviceFactsProvider',
            ))
          call,
    ];
    expect(guards, hasLength(1), reason: "the device's facts checked once");
    final guard = guards.single;
    final [admitted, matcher, ...] = guard.argumentList.arguments;
    expect(matcher.toSource(), 'isTrue', reason: 'a failure unless admitted');
    expect(
      admitted,
      isA<BinaryExpression>().having(
        (both) => both.operator.lexeme,
        'operator',
        '&&',
      ),
      reason: 'both: TV-low, and left to right',
    );
    // TV-low alone, the class Ruling 3F-26 judges, by the started app's
    // facts: no other fact of the device's admits it.
    expect(
      [
        for (final read in _nodesIn<PropertyAccess>(admitted))
          if (read.target?.toSource() ==
              '$app.container.read(deviceFactsProvider)')
            read.propertyName.name,
      ],
      ['isTvLow'],
      reason: "TV-low alone, by the started app's facts (DeviceFacts.isTvLow)",
    );
    // Left to right, read from the shown app.
    final directions = [
      for (final comparison in _nodesIn<BinaryExpression>(admitted))
        if (comparison.operator.lexeme == '==' &&
            comparison.leftOperand.toSource() ==
                'Directionality.of(tester.element(find.byType(AppShell)))' &&
            comparison.rightOperand.toSource() == 'TextDirection.ltr')
          comparison,
    ];
    expect(
      directions,
      hasLength(1),
      reason:
          "the shown app's text direction, left to right: sky_test's arrows "
          "are the screen's sides in right-to-left too",
    );
    expect(
      (_namedIn(guard)['reason'] as StringLiteral?)?.stringValue,
      allOf(contains('Ruling 3F-26'), contains('a TV-low walk, left to right')),
      reason: 'its reason names the rule',
    );
    expect(
      identical(_functionOf(guard), body),
      isTrue,
      reason: "in the test's own code",
    );
    expect(_guardsOf(guard, body), isEmpty, reason: 'whatever the device');
    // At once: after startApp, and before the weak listen, bare's wait, its
    // report and its line, and landRows.
    final start = calls.singleWhere(
      (call) => call.methodName.name == 'startApp',
      orElse: () => fail('$_exploreMemory starts no app'),
    );
    final listen = calls.singleWhere(
      (call) =>
          call.methodName.name == 'listen' &&
          call.argumentList.arguments.first.toSource() == 'exploreFeedProvider',
      orElse: () => fail("$_exploreMemory makes no one listen of the feed"),
    );
    final wait = calls.firstWhere(
      (call) => call.methodName.name == 'realDelay',
      orElse: () => fail("$_exploreMemory waits for no bare"),
    );
    final report = calls.singleWhere(
      (call) =>
          call.methodName.name == 'reportPerf' &&
          call.argumentList.toSource().contains("'bare_decoded_mb'"),
      orElse: () => fail("$_exploreMemory reports no bare"),
    );
    final line = _printOf(calls, 'PERF_TOUR step=bare budget=no');
    final lands = [
      for (final call in calls)
        if (call.methodName.name == 'landRows') call,
    ];
    expect(lands, isNotEmpty, reason: 'it lands rows');
    expect(
      [
        start.end < guard.offset,
        guard.end < listen.offset,
        guard.end < wait.offset,
        guard.end < report.offset,
        guard.end < line.offset,
        for (final land in lands) guard.end < land.offset,
      ],
      everyElement(isTrue),
      reason:
          "after startApp, and before the weak listen, bare's wait, its "
          'report and its line, and landRows: before any step and any figure',
    );
  });

  // Ruling 3E-18 and I6: Home's idle, rotating and then paused on the real
  // app. On macOS the window is set below large first, where the hero shows
  // no queue whose thumbnails fade in after each change, and a frame at that
  // size is waited for. The rotating window is the shared one (Ruling 3E-57,
  // M6), which leaves the hero's changes out (Ruling 3C-25's way) and checks
  // itself as kit_idle_test's does (a change in it, each settle in the frame
  // after its fade's last, every change settled). On a TV, focus first goes
  // off the hero's art onto row 1's first card; off a TV it stays where the
  // start left it, hidden, the hero in full view (Ruling 3E-57(a)). The
  // fade's length is the suite's own reading, from each change's start to its
  // fadeEnd on the timeline's clock (Ruling 3E-21), each of the window's
  // changes timed, and both reports come only after every check (M4).
  test('home_idle_test sets the window below 1,200 dp on macOS before it '
      "measures, leaves the hero's changes out of its count, checks a change "
      'in its window and each settle, and reports only after its checks', () {
    const path = 'integration_test/perf/home_idle_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    // The rotating window, measured through the shared helper, awaited, so
    // its checks end before the suite goes on.
    final windows = [
      for (final call in calls)
        if (call.methodName.name == 'rotatingWindow') call,
    ];
    expect(windows, hasLength(1), reason: 'one window, the shared one');
    final window = windows.single;
    expect(window.parent, isA<AwaitExpression>(), reason: 'awaited');
    // What it measures first: the window, or a read of the requests.
    final reads = [
      for (final read in _nodesIn<PrefixedIdentifier>(body))
        if (read.toSource() == 'binding.requests') read,
    ];
    final firstMeasure = <AstNode>[
      window,
      ...reads,
    ].reduce((a, b) => a.offset <= b.offset ? a : b);
    // The window, on macOS alone.
    final sizes = [
      for (final call in calls)
        if (call.methodName.name == 'setSize' &&
            call.target?.toSource() == 'windowManager')
          call,
    ];
    expect(sizes, hasLength(1), reason: 'the window is set once');
    final size = sizes.single;
    final macWindow = RegExp(r'Size\((\d+), (\d+)\)')
        .firstMatch(_madeOf(size.argumentList.arguments.first, unit));
    expect(macWindow, isNotNull, reason: 'a size of whole numbers');
    final (width, height) = (
      int.parse(macWindow![1]!),
      int.parse(macWindow[2]!),
    );
    expect((width, height), (1024, 720), reason: '1,024 × 720 (I6)');
    expect(width, lessThan(1200), reason: 'below large, 1,200 dp');
    expect(
      [for (final guard in _guardsOf(size, body)) guard.toSource()],
      ['defaultTargetPlatform == TargetPlatform.macOS'],
      reason: "on macOS alone: elsewhere the window is the device's",
    );
    final around = _blockOf(size).statements;
    final at = around.indexWhere(
      (statement) =>
          statement.offset <= size.offset && size.end <= statement.end,
    );
    expect(
      at + 1 < around.length ? around[at + 1].toSource() : null,
      allOf(startsWith('await pollUntil('), contains('getSize(')),
      reason: 'then a frame laid out at that size, waited for',
    );
    expect(
      size.end,
      lessThan(firstMeasure.offset),
      reason:
          'before it measures: before its window and its first read of '
          'the requests',
    );
    final header = File(path)
        .readAsLinesSync()
        .takeWhile((line) => line.startsWith('//'))
        .join(' ');
    expect(
      header,
      allOf(contains('1,024 × 720'), contains('macOS')),
      reason: 'its header says so',
    );
    // The hero's changes left out of both counts: the window counts on the
    // requests outside them (the helper's own check, below), and the paused
    // count reads them itself.
    _expectHeroChangesLeftOut(path, body, firstMeasure);
    expect(
      _madeOf(_reportedIn(body, 'idle_home')['requests_5s']!, unit),
      allOf(contains('rotatingWindow('), contains('.outside')),
      reason: "idle_home.requests_5s is the window's count outside the changes",
    );
    expect(
      _madeOf(_reportedIn(body, 'idle_home_paused')['requests_5s']!, unit),
      allOf(
        contains('binding.requests.outside'),
        isNot(contains('binding.requests.total')),
      ),
      reason:
          "idle_home_paused.requests_5s counts the requests outside the "
          "hero's changes",
    );
    // A change in the window, each settle, and every change settled: the
    // shared window checks them before it gives its counts.
    _expectRotatingWindowChecks();
    // On a TV, focus off the art onto row 1's first card before the window,
    // the synced row's since plan 3H (Ruling 3H-15); off a TV, focus left as
    // the start left it (Ruling 3E-57(a)).
    final rotate = [
      for (final call in calls)
        if (call.methodName.name == 'focusOnHome' &&
            call.argumentList.arguments[1].toSource() == "'home-synced.0'")
          call,
    ];
    expect(rotate, hasLength(1), reason: "row 1's first card, focused once");
    final branch = _guardsOf(rotate.single, body);
    expect(branch, hasLength(1), reason: 'on a TV alone');
    // Which way it points (Ruling 3E-60, N1): the focus is the then branch
    // of an if whose condition is the device's facts' isTv itself, with no
    // else, and no other focus comes before the window, so off a TV focus
    // stays where the start left it. A guard turned round, or the focus
    // moved to its else, fails here.
    expect(
      branch.single.toSource(),
      'app.container.read(deviceFactsProvider).isTv',
      reason: "the device's facts say it is a TV",
    );
    final decision = branch.single.parent;
    expect(decision, isA<IfStatement>(), reason: 'an if decides it');
    final tvOnly = decision! as IfStatement;
    expect(
      rotate.single.offset >= tvOnly.thenStatement.offset &&
          rotate.single.end <= tvOnly.thenStatement.end,
      isTrue,
      reason: 'in its then branch: on a TV',
    );
    expect(tvOnly.elseStatement, isNull, reason: 'and nothing off a TV');
    expect(
      [
        for (final call in calls)
          if (const {
                'focusOnHome',
                'focusStop',
                'requestFocus',
                'sendKeyEvent',
              }.contains(call.methodName.name) &&
              call.end < window.offset)
            call,
      ],
      [same(rotate.single)],
      reason: 'nothing else moves focus before the window, on any device',
    );
    expect(rotate.single.end, lessThan(window.offset), reason: 'before it');
    // Paused: a key first, then focus on the art, whatever the device.
    final art = calls.singleWhere(
      (call) =>
          call.methodName.name == 'focusOnHome' &&
          call.argumentList.arguments[1].toSource() == "'home-hero.art'",
      orElse: () => fail('it never focuses the hero\'s art'),
    );
    expect(_guardsOf(art, body), isEmpty, reason: 'on every device');
    final key = calls.lastWhere(
      (call) => call.methodName.name == 'sendKeyEvent' && call.end < art.offset,
      orElse: () => fail('no key shows focus before the art takes it'),
    );
    expect(key.offset, greaterThan(window.end), reason: 'after the window');
    // Each of the window's changes faded in and was timed: the suite's own
    // check, beside the window's. Both reports come after every check (M4).
    final fades = _expectsOn(calls, 'fadeMs');
    expect(fades, hasLength(1), reason: 'the fades are checked once');
    expect(
      fades.single.argumentList.arguments[1].toSource(),
      startsWith('hasLength('),
      reason: "one fade timed for each of the window's changes",
    );
    final lastCheck = [
      window,
      ...fades,
    ].map((check) => check.end).reduce((a, b) => a > b ? a : b);
    for (final name in ['idle_home', 'hero']) {
      final report = calls.singleWhere(
        (call) =>
            call.methodName.name == 'reportPerf' &&
            call.argumentList.arguments[1].toSource() == "'$name'",
        orElse: () => fail('it reports no $name'),
      );
      expect(
        report.offset,
        greaterThan(lastCheck),
        reason: '$name is reported only once the window passed its checks',
      );
    }
    // The fade's length: the window's largest start to fadeEnd, timed as each
    // phase is heard (Ruling 3E-21).
    final heard = _namedIn(
      calls.singleWhere(
        (call) =>
            call.methodName.name == 'install' &&
            call.target?.toSource() == 'HeroChanges',
      ),
    )['onPhase'];
    expect(
      heard?.toSource(),
      allOf(
        contains('Timeline.now'),
        contains('NfHeroTransitionPhase.start'),
        contains('NfHeroTransitionPhase.fadeEnd'),
      ),
      reason: "each change's start and fadeEnd, on the timeline's clock",
    );
    expect(
      _reportedIn(body, 'hero').keys,
      unorderedEquals(['transitions_per_5s', 'transition_max_ms']),
    );
  });

  // Ruling 3E-69 (the exit's round): on the TV, started from Home's saved
  // snapshot, the first change the suite waited for was Home's own first
  // showing, whose rails' reveal ran past the hero's settled, so the window
  // counted its frames. The suite waits for Home at rest first, no frame
  // asked for over a settle span, the wait bounded and naming what it waits
  // for; then for the next change's settled; and opens the window there. The
  // shared window is unchanged, and the kit's suite keeps its own start.
  test("home_idle_test opens its rotating window on an idle Home: no frame "
      "request over a settle span, bounded and named, then the next change's "
      'settled', () {
    const path = 'integration_test/perf/home_idle_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final window = _nodesIn<MethodInvocation>(body)
        .singleWhere((call) => call.methodName.name == 'rotatingWindow');
    // The statements round the window, in their order, and those before it.
    final statements = _blockOf(window).statements;
    final opens = statements.indexWhere(
      (statement) =>
          statement.offset <= window.offset && window.end <= statement.end,
    );
    final before = statements.take(opens).toList();
    bool settles(Statement statement) =>
        statement.toSource().startsWith('await changes.untilSettled(');
    final first = before.indexWhere(settles);
    final rest = before.indexWhere(
      (statement) =>
          statement.toSource().startsWith('await waitForIdle(binding,'),
    );
    final next = before.lastIndexWhere(settles);
    expect(first, isNot(-1), reason: 'the first change is waited for');
    expect(
      rest,
      isNot(-1),
      reason: 'Home at rest is waited for before the window',
    );
    expect(
      [first < rest, rest < next, next + 1 == opens],
      everyElement(isTrue),
      reason:
          'the first change settled, then Home at rest, then the next '
          "change's settled, and the window opens just after it",
    );
    // The wait: a span with no frame request, bounded, naming Home.
    final idle = _nodesIn<MethodInvocation>(statements[rest])
        .singleWhere((call) => call.methodName.name == 'waitForIdle');
    final named = _namedIn(idle);
    expect(
      named.keys,
      containsAll(['quiet', 'timeout', 'what']),
      reason: 'a settle span, a bound, and what it waits for',
    );
    expect(
      _madeOf(named['what']!, unit),
      allOf(contains('Home'), contains('rotating window')),
    );
    // The kit's suite opens its window as it did, just after its first
    // change's settled.
    final kitBodies = [
      for (final call in _nodesIn<MethodInvocation>(
        _unitOf('integration_test/perf/kit_idle_test.dart'),
      ))
        if (call.methodName.name == 'testWidgets')
          call.argumentList.arguments[1] as FunctionExpression,
    ];
    final kitWindow = [
      for (final kitBody in kitBodies)
        ..._nodesIn<MethodInvocation>(kitBody)
            .where((call) => call.methodName.name == 'rotatingWindow'),
    ].single;
    final kit = _blockOf(kitWindow).statements;
    final kitOpens = kit.indexWhere(
      (statement) =>
          statement.offset <= kitWindow.offset &&
          kitWindow.end <= statement.end,
    );
    expect(
      kit.take(kitOpens).where(settles),
      hasLength(1),
      reason: 'the kit suite waits for its first change alone',
    );
    expect(
      kit[kitOpens - 1].toSource(),
      startsWith('await changes.untilSettled('),
    );
  });

  // Ruling 3E-57 (M6): the kit idle suite's rotating hero and Home's share one
  // window (support/rotating_window.dart), so a fix to its barrier or its
  // checks (Rulings 3C-65 and 3C-66) is made once. The kit suite's behaviour
  // and names stay as they were: it reports idle_kit_hero once the window has
  // passed its checks.
  test(
    'kit_idle_test measures its rotating hero through rotatingWindow, the '
    'window home_idle_test shares, and reports idle_kit_hero only after it',
    () {
      const path = 'integration_test/perf/kit_idle_test.dart';
      final unit = _unitOf(path);
      final bodies = [
        for (final call in _nodesIn<MethodInvocation>(unit))
          if (call.methodName.name == 'testWidgets')
            call.argumentList.arguments[1] as FunctionExpression,
      ];
      final measuring = [
        for (final body in bodies)
          if (_nodesIn<MethodInvocation>(body)
              .any((call) => call.methodName.name == 'rotatingWindow'))
            body,
      ];
      expect(measuring, hasLength(1), reason: 'its rotating test alone');
      final body = measuring.single;
      final calls = _nodesIn<MethodInvocation>(body);
      final window = calls.singleWhere(
        (call) => call.methodName.name == 'rotatingWindow',
      );
      expect(window.parent, isA<AwaitExpression>(), reason: 'awaited');
      final report = calls.singleWhere(
        (call) =>
            call.methodName.name == 'reportPerf' &&
            call.argumentList.arguments[1].toSource() == "'idle_kit_hero'",
        orElse: () => fail('it reports no idle_kit_hero'),
      );
      expect(
        report.offset,
        greaterThan(window.end),
        reason: 'reported once the window has passed its checks',
      );
      expect(
        _reportedIn(body, 'idle_kit_hero').keys,
        unorderedEquals(['requests_5s', 'transitions_per_5s']),
        reason: 'the names it always reported',
      );
      for (final metric in ['requests_5s', 'transitions_per_5s']) {
        expect(
          _madeOf(_reportedIn(body, 'idle_kit_hero')[metric]!, unit),
          contains('rotatingWindow('),
          reason: "$metric is the window's",
        );
      }
      _expectRotatingWindowChecks();
      // No copy of the window's code is left in either suite.
      for (final suite in ['kit_idle_test.dart', 'home_idle_test.dart']) {
        final source = _suites()[suite]!;
        expect(source, contains('rotatingWindow('), reason: '$suite uses it');
        for (final copy in ['_framePeriodMs', 'firstFrameBuiltAfterIn(']) {
          expect(source, isNot(contains(copy)), reason: '$suite copies $copy');
        }
      }
    },
  );

  // Ruling 3E-18: the shell's idle starts on Home, which over a provider
  // shows the hero, whose slide changes spec §7 allows. So it leaves them out
  // of its count, as Home's own idle does.
  test("shell_idle_test leaves the hero's changes out of its count", () {
    const path = 'integration_test/perf/shell_idle_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final start = calls.singleWhere(
      (call) => call.methodName.name == 'startApp',
      orElse: () => fail('it starts no app'),
    );
    _expectHeroChangesLeftOut(path, body, start);
    final made = _madeOf(_reportedIn(body, 'idle_shell')['requests_5s']!, unit);
    expect(
      made,
      allOf(
        contains('binding.requests.outside'),
        isNot(contains('binding.requests.total')),
      ),
      reason:
          "idle_shell.requests_5s counts the requests outside the hero's "
          'changes',
    );
    final checks = _expectsOn(calls, 'requests');
    expect(checks, hasLength(1), reason: 'the count is checked once');
    expect(
      (_namedIn(checks.single)['reason'] as StringLiteral?)?.stringValue,
      "the chrome and Home are static but for the hero's slide changes "
      '(spec §7, idle screen)',
    );
  });

  // M12 (Ruling 3E-18): the UI-isolate suite measures the switch to the real
  // Home, built from its kept feed, so HomeSteps' provider is chosen and its
  // feed loaded after the after-start window and before the five switches.
  // It is removed after them, before 2J's three screens, whose readings it
  // would otherwise change: its package would answer the Search tab's search.
  test("ui_isolate_test chooses HomeSteps' provider before its five switches "
      "and removes it after them, before 2J's screens", () {
    const path = 'integration_test/perf/ui_isolate_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final served = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('HomeSteps.serve(') ??
          false,
      orElse: () => fail('it serves no HomeSteps'),
    );
    final steps = served.name.lexeme;
    final start = calls.singleWhere(
      (call) => call.methodName.name == 'startApp',
    );
    expect(
      served.end,
      lessThan(start.offset),
      reason: 'served before the app starts, which takes its plain origins',
    );
    expect(_namedIn(start)['plainOrigins']?.toSource(), '$steps.plainOrigins');
    MethodInvocation step(String method) => calls.singleWhere(
      (call) =>
          call.methodName.name == method && call.target?.toSource() == steps,
      orElse: () => fail('it calls no $steps.$method'),
    );
    final install = step('install');
    final choose = step('choose');
    final loaded = step('untilLoaded');
    final remove = step('remove');
    final switches = _nodesIn<ForStatement>(body).singleWhere(
      (loop) => loop.body.toSource().contains('goTab('),
      orElse: () => fail('it has no loop of tab switches'),
    );
    final template = calls.singleWhere(
      (call) =>
          call.methodName.name == 'serve' &&
          call.target?.toSource() == 'TemplateSteps',
    );
    expect(
      [
        start.end < install.offset,
        install.end < choose.offset,
        choose.end < loaded.offset,
        loaded.end < switches.offset,
        switches.end < remove.offset,
        remove.end < template.offset,
      ],
      everyElement(isTrue),
      reason:
          'the after-start window, then the package installed, chosen and '
          "loaded, then the five switches, then the package removed, and only "
          "then 2J's screens",
    );
    final attempt = [
      for (AstNode? at = install.parent; at != null; at = at.parent)
        if (at is TryStatement &&
            install.offset >= at.body.offset &&
            install.end <= at.body.end)
          at,
    ].firstOrNull;
    expect(attempt, isNotNull, reason: 'the install sits in a try');
    expect(
      switches.offset > attempt!.body.offset && switches.end < attempt.body.end,
      isTrue,
      reason: 'and the switches with it',
    );
    expect(
      [
        for (final statement
            in attempt.finallyBlock?.statements ?? const <Statement>[])
          statement.toSource(),
      ],
      contains('await $steps.remove();'),
      reason: "whose finally removes the package (M12)",
    );
    expect(
      attempt.end,
      lessThan(template.offset),
      reason: "the try ends before 2J's screens",
    );
    // The switch to Explore measures Explore's own first build, so nothing
    // lands its rows (Ruling 3F-91): a landing's pumps and its eight rows'
    // asks would fall inside the switch's probe, and
    // ui.tab_switch_max_gap_ms would measure them.
    expect(
      [
        for (final call in _nodesIn<MethodInvocation>(unit))
          if (call.methodName.name == 'landRows') call.toSource(),
      ],
      isEmpty,
      reason: "$path lands no rows, anywhere: Explore's switch is its own",
    );
  });

  // Ruling 3E-20 and I8: Home's memory check, at rule 13's steps. Its base,
  // bare, is sampled no sooner than 60 s after the start, so the first Home's
  // start-up mapping is reclaimed from every step; each step's figures are
  // its decoded bytes, held or shown, beside the cache's and its live images;
  // and once every sample is taken it expects the trim's zeros at library and
  // a walk that filled the cache. Since plan 3H (Ruling 3H-15) home-synced
  // comes between home and home-rotating, the synced row row 1, and the walk
  // starts and ends on it.
  test('memory_home_test samples bare no sooner than 60 s after start, then '
      'home, home-synced, home-rotating, home-walked and library, and '
      "expects library's cache and live at 0", () {
    const path = 'integration_test/perf/memory_home_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final line = {
      for (final step in _targetSuites['memory_home_test.dart']!)
        step: _printOf(calls, 'PERF_TOUR step=$step budget=no'),
    };
    final served = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('HomeSteps.serve(') ??
          false,
      orElse: () => fail('it serves no HomeSteps'),
    );
    MethodInvocation step(String method) => calls.singleWhere(
      (call) =>
          call.methodName.name == method &&
          call.target?.toSource() == served.name.lexeme,
      orElse: () => fail('it calls no ${served.name.lexeme}.$method'),
    );
    final start = calls.singleWhere(
      (call) => call.methodName.name == 'startApp',
    );
    // bare: installed and warmed, nothing chosen, and no sooner than 60 s
    // after the start, counted from startApp's startedAt.
    final install = step('install');
    final warm = step('warm');
    final reclaim = calls.lastWhere(
      (call) =>
          call.methodName.name == 'realDelay' &&
          call.end < line['bare']!.offset,
      orElse: () => fail("no wait comes before bare's line"),
    );
    final waited = _madeOf(reclaim.argumentList.arguments.single, unit);
    final seconds = RegExp(r'Duration\(seconds: (\d+)\)').firstMatch(waited);
    expect(seconds, isNotNull, reason: 'a wait of whole seconds');
    expect(
      int.parse(seconds![1]!),
      greaterThanOrEqualTo(60),
      reason:
          "bare no sooner than 60 s after the start (I8): the first "
          "Home's start-up mapping is reclaimed by then",
    );
    expect(
      waited,
      allOf(contains('.startedAt'), contains('Timeline.now')),
      reason: "counted from the start, startApp's startedAt, as it stands now",
    );
    expect(_guardsOf(reclaim, body), isEmpty, reason: 'waited for always');
    final choose = step('choose');
    final loaded = step('untilLoaded');
    expect(
      [
        start.end < install.offset,
        install.end < warm.offset,
        warm.end < reclaim.offset,
        line['bare']!.end < choose.offset,
        choose.end < loaded.offset,
        loaded.end < line['home']!.offset,
      ],
      everyElement(isTrue),
      reason:
          'bare with the package installed and warmed, nothing chosen; home '
          'once it is chosen and its feed loaded',
    );
    // home-rotating: the synced row's first card focused, row 1's (Ruling
    // 3H-15), so the hero rotates, once a change has settled.
    final rotate = calls.singleWhere(
      (call) =>
          call.methodName.name == 'focusOnHome' &&
          call.argumentList.arguments[1].toSource() == "'home-synced.0'",
      orElse: () => fail("it never focuses the synced row's first card"),
    );
    final settled = calls.singleWhere(
      (call) => call.methodName.name == 'untilSettled',
      orElse: () => fail('it waits for no change to settle'),
    );
    expect(
      [
        line['home-synced']!.end < rotate.offset,
        rotate.end < settled.offset,
        settled.end < line['home-rotating']!.offset,
      ],
      everyElement(isTrue),
      reason:
          'home-rotating once a change has settled, with focus off the '
          'hero',
    );
    // home-walked: the rows walked, between its line and the one before; and
    // library, Library chosen.
    final holds = [
      for (final call in calls)
        if (call.methodName.name == 'hold') call,
    ];
    expect(holds, isNotEmpty, reason: 'the rows are walked by held keys');
    expect(
      holds.every(
        (hold) =>
            hold.offset > line['home-rotating']!.end &&
            hold.end < line['home-walked']!.offset,
      ),
      isTrue,
      reason: 'the walk is home-walked\'s',
    );
    // The walk (Ruling 3H-15): the synced row first, from its first card to
    // the walk's length and back; then each provider row from its first
    // card; then Up, back to the synced row's first card.
    final focuses = [
      for (final call in calls)
        if (call.methodName.name == 'expectFocus' &&
            call.offset > line['home-rotating']!.end &&
            call.end < line['home-walked']!.offset)
          call.argumentList.arguments.first.toSource(),
    ];
    expect(
      [...focuses.take(3), focuses.last],
      [
        "'home-synced.0'",
        "'home-synced.\$_walk'",
        "'home-synced.0'",
        "'home-synced.0'",
      ],
      reason: 'the synced row walked first, and the walk ends on it',
    );
    expect(
      focuses,
      containsAll([r"'home-row.$row.0'", r"'home-row.$row.$_walk'"]),
      reason: 'then each provider row',
    );
    final up = holds.lastWhere(
      (hold) => hold.argumentList.arguments[1].toSource() == "'U'",
      orElse: () => fail('the walk never goes back up'),
    );
    expect(
      _namedIn(up)['repeats']?.toSource(),
      'rows - 1',
      reason: 'from the last provider row up past the first, to the synced row',
    );
    final library = calls.singleWhere(
      (call) =>
          call.methodName.name == 'goTab' &&
          call.argumentList.toSource() == '(AppDestination.library)',
      orElse: () => fail('it never chooses Library'),
    );
    expect(
      library.offset > line['home-walked']!.end &&
          library.end < line['library']!.offset,
      isTrue,
      reason: 'library: Library chosen, then idle',
    );
    // What it reports: memhome's four figures at each step, kept_mb since
    // Ruling 3H-43.
    final figures = _reportedIn(body, 'memhome');
    expect(
      figures.keys,
      unorderedEquals([
        for (final step in [
          'bare',
          'home',
          'home_synced',
          'home_rotating',
          'home_walked',
          'library',
        ])
          for (final figure in ['decoded_mb', 'cache_mb', 'kept_mb', 'live'])
            '${step}_$figure',
      ]),
      reason:
          'decoded_mb, cache_mb, kept_mb and live at each step, keyed with '
          'underscores',
    );
    // Each step's figures are heldImagesOf's, over the app's counting cache
    // and the decode audit's records: the cache's own bytes, and each live
    // image it let go at its latest decode's size, which its host test pins
    // (counting_image_cache_test.dart; Ruling 3E-57, M2).
    for (final step in [
      'bare',
      'home',
      'home_synced',
      'home_rotating',
      'home_walked',
      'library',
    ]) {
      // A field of the step's reading, which its declaration or its one
      // assignment gives (two of them are assigned in the try, and checked
      // after it).
      final figure = figures['${step}_decoded_mb'];
      expect(figure, isA<PrefixedIdentifier>(), reason: "$step's reading");
      final reading = (figure! as PrefixedIdentifier).prefix.name;
      // Its kept bytes are the same reading's (Ruling 3H-43): the images the
      // cache keeps that nothing shows, which 3H's share is read less.
      expect(
        figures['${step}_kept_mb']?.toSource(),
        '$reading.keptMb',
        reason: "$step's kept_mb is its reading's",
      );
      final given = [
        ?_declarationOf(reading, body).initializer,
        for (final assignment in _nodesIn<AssignmentExpression>(body))
          if (assignment.leftHandSide.toSource() == reading)
            assignment.rightHandSide,
      ];
      expect(given, hasLength(1), reason: '$step is read once');
      expect(
        _madeOf(given.single, unit),
        allOf(
          contains('heldImagesOf('),
          contains('.imageLoads'),
          contains('ArtworkDecodeAudit.records'),
        ),
        reason: "$step's figures are heldImagesOf's",
      );
    }
    // The trim's zeros at library, and a walk that filled the cache: checked
    // once every sample is taken, whatever came before.
    final done = _printOf(calls, 'PERF_TOUR done');
    for (final (metric, matcher) in [
      ('library_cache_mb', '0'),
      ('library_live', '0'),
      ('home_walked_cache_mb', 'greaterThan(0)'),
    ]) {
      final checks = _expectsOn(calls, figures[metric]!.toSource());
      expect(checks, hasLength(1), reason: 'the test checks $metric once');
      expect(
        checks.single.argumentList.arguments[1].toSource(),
        matcher,
        reason: metric,
      );
      expect(
        checks.single.offset,
        greaterThan(done.end),
        reason: '$metric is checked once PERF_TOUR done is out',
      );
      expect(
        _guardsOf(checks.single, body),
        isEmpty,
        reason: '$metric is checked whatever came before',
      );
    }
  });

  // Plan 3H (Ruling 3H-15; M21): on a TV with no Continue watching the synced
  // row is row 1, so the rotating window's focus, row 1's first card, is the
  // synced row's: the page stays at its top with the hero in view. A focus on
  // the first provider row, row 2 now, would scroll the hero half out and
  // pause it. The idle focuses it on a TV alone; the memory check runs on the
  // TV emulator alone, through memory_tour.sh.
  test('the idle and the memory check focus home-synced.0 for their rotating '
      'window on a TV', () {
    for (final (name, window) in [
      ('home_idle_test.dart', 'rotatingWindow'),
      ('memory_home_test.dart', 'untilSettled'),
    ]) {
      final path = 'integration_test/perf/$name';
      final unit = _unitOf(path);
      final body = _testBodyOf(unit, path);
      final calls = _nodesIn<MethodInvocation>(body);
      final opens = [
        for (final call in calls)
          if (call.methodName.name == window) call,
      ];
      expect(opens, isNotEmpty, reason: '$name has a rotating window');
      final opened = opens.first;
      final focuses = [
        for (final call in calls)
          if (call.methodName.name == 'focusOnHome' && call.end < opened.offset)
            call.argumentList.arguments[1].toSource(),
      ];
      expect(
        focuses.last,
        "'home-synced.0'",
        reason: "$name: the synced row's first card, row 1's, for the window",
      );
      expect(
        [
          for (final call in calls)
            if (call.methodName.name == 'focusOnHome')
              call.argumentList.arguments[1].toSource(),
        ],
        isNot(contains("'home-row.0.0'")),
        reason: '$name: never the first provider row, row 2 now',
      );
      final rotate = calls.lastWhere(
        (call) =>
            call.methodName.name == 'focusOnHome' && call.end < opened.offset,
      );
      expect(
        [for (final guard in _guardsOf(rotate, body)) guard.toSource()],
        name == 'home_idle_test.dart'
            ? ['app.container.read(deviceFactsProvider).isTv']
            : isEmpty,
        reason: name == 'home_idle_test.dart'
            ? 'on a TV alone: off a TV focus stays where the start left it'
            : 'it runs on the TV emulator alone',
      );
    }
  });

  // Plan 3H (Rulings 3H-15 and 3H-16): the memory check's base and Home's
  // step must come before the row, or the row would be subtracted from every
  // step and 3E's line read on a Home it never measured. So it serves the
  // synced row signed out: bare and home as 3E's; then it signs in, waits for
  // the row, and samples home-synced at rest, a TV's focus on the hero's art
  // as at home, for 3H's share, home-synced less home inside one run.
  test('the memory check reports home signed out, then signs in and reports '
      'home-synced', () {
    const path = 'integration_test/perf/memory_home_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final served = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('SyncedSteps.serve(') ??
          false,
      orElse: () => fail('it serves no SyncedSteps'),
    );
    expect(
      served.initializer?.toSource(),
      'await SyncedSteps.serve(signedIn: false)',
      reason: 'signed out until home is sampled',
    );
    final steps = served.name.lexeme;
    MethodInvocation step(String method) {
      final found = [
        for (final call in calls)
          if (call.methodName.name == method &&
              call.target?.toSource() == steps)
            call,
      ];
      expect(found, hasLength(1), reason: 'it calls $steps.$method once');
      final call = found.single;
      expect(call.parent, isA<AwaitExpression>(), reason: '$method, awaited');
      expect(call.argumentList.toSource(), '(app.container)');
      expect(_guardsOf(call, body), isEmpty, reason: '$method, always');
      return call;
    }

    final signIn = step('signIn');
    final shown = step('untilShown');
    final home = _printOf(calls, 'PERF_TOUR step=home budget=no');
    final synced = _printOf(calls, 'PERF_TOUR step=home-synced budget=no');
    final art = [
      for (final call in calls)
        if (call.methodName.name == 'focusOnHome' &&
            call.argumentList.arguments[1].toSource() == "'home-hero.art'")
          call,
    ];
    expect(
      [
        home.end < signIn.offset,
        signIn.end < shown.offset,
        shown.end < synced.offset,
      ],
      everyElement(isTrue),
      reason: 'home signed out; then signed in, the row shown, home-synced',
    );
    expect(
      art.where((call) => call.offset > shown.end && call.end < synced.offset),
      hasLength(1),
      reason: "home-synced at rest, a TV's focus on the hero's art as at home",
    );
    expect(
      art.where((call) => call.end < home.offset),
      hasLength(1),
      reason: "home with the hero's art focused, as 3E's",
    );
    // Its figures, under home_synced, from the step's own reading, taken
    // between the row's landing and its line.
    final figures = _reportedIn(body, 'memhome');
    final reading = figures['home_synced_decoded_mb'];
    expect(reading, isA<PrefixedIdentifier>(), reason: "home-synced's reading");
    final declared = _declarationOf(
      (reading! as PrefixedIdentifier).prefix.name,
      body,
    );
    expect(
      declared.offset > shown.end && declared.end < synced.offset,
      isTrue,
      reason: 'read once the row has landed, before its line',
    );
  });

  // Plan 3H (Ruling 3H-15): the idle suite serves the synced row signed in,
  // and waits for it, bounded, before anything it measures: the row's landing
  // and its reveal are frames the windows must not count.
  test('the idle waits for the synced row before its window', () {
    const path = 'integration_test/perf/home_idle_test.dart';
    final unit = _unitOf(path);
    final body = _testBodyOf(unit, path);
    final calls = _nodesIn<MethodInvocation>(body);
    final served = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('SyncedSteps.serve(') ??
          false,
      orElse: () => fail('it serves no SyncedSteps'),
    );
    expect(
      served.initializer?.toSource(),
      'await SyncedSteps.serve()',
      reason: 'signed in, with the default list',
    );
    final waits = [
      for (final call in calls)
        if (call.methodName.name == 'untilShown' &&
            call.target?.toSource() == served.name.lexeme)
          call,
    ];
    expect(waits, hasLength(1), reason: 'it waits for the row once');
    final wait = waits.single;
    expect(wait.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(wait.argumentList.toSource(), '(app.container)');
    expect(_guardsOf(wait, body), isEmpty, reason: 'on every device');
    final loaded = calls.singleWhere(
      (call) => call.methodName.name == 'untilLoaded',
      orElse: () => fail("it never waits for Home's feed"),
    );
    final window = calls.singleWhere(
      (call) => call.methodName.name == 'rotatingWindow',
    );
    // Before the rotating focus, the first change's settle, the wait for
    // Home at rest and the window: everything that measures, or that the
    // window's start waits on.
    final after = [
      for (final call in calls)
        if (const {
              'focusOnHome',
              'untilSettled',
              'waitForIdle',
              'rotatingWindow',
            }.contains(call.methodName.name) &&
            call.offset > loaded.end &&
            call.end <= window.end)
          call,
    ];
    expect(after, isNotEmpty);
    expect(
      [
        loaded.end < wait.offset,
        ...after.map((call) => wait.end < call.offset),
      ],
      everyElement(isTrue),
      reason:
          "Home's feed loaded, then the synced row shown, then the rotating "
          'focus, the settles, the rest and the window',
    );
    final reads = [
      for (final read in _nodesIn<PrefixedIdentifier>(body))
        if (read.toSource() == 'binding.requests') read,
    ];
    expect(
      reads.every((read) => read.offset > wait.end),
      isTrue,
      reason: 'and before any read of the requests',
    );
  });

  // Every suite measures with animations on, and says so through the one
  // check, plan 3B's three and plan 3E's three among them.
  test('every suite still calls expectAnimationsOn', () {
    final suites = _suites();
    expect(
      suites.keys,
      containsAll(_plan3bSuites),
      reason: "plan 3B's three suites check it, as every other does",
    );
    expect(
      suites.keys,
      containsAll(_plan3eSuites),
      reason: "plan 3E's three suites check it, as every other does",
    );
    for (final MapEntry(key: name, value: source) in suites.entries) {
      expect(source, contains('expectAnimationsOn('), reason: name);
      expect(
        source,
        isNot(contains('disableAnimationsOf')),
        reason: '$name copies the check',
      );
    }
  });
}
