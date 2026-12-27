// Search's memory steps (integration_test/perf/support/search_steps.dart;
// plan 3G, Task 3G-16; Rulings 3G-23, 3G-24 and 3G-103), on the host: what
// the device round shows only by failing there, or by measuring the wrong
// thing.
// - start serves the synthetic set, SkyStream's packages, a Stremio add-on
//   and Nuvio's scrapers, on one TestHttpServer of its own, TMDB's stand-in
//   and a poster server, all on the loopback; its overrides put the app's
//   TMDB client on the stand-in with its made-up key, its art on the poster
//   server's TMDB route (tmdbClientOverrideOf).
// - Its five steps, each a method of SearchSteps, print the memory tour's
//   step lines in the suite's order, each once the app is idle, then dwell
//   6 s: bare, search-rest, search-results, search-walked, library (read from
//   the sources, since the steps drive a device's app).
// - Its recents are 10 made-up queries written through the store, newest
//   first, of which at least four hold "stand", lower-cased, so the panel
//   shows its full four for the typed "Stand" (Ruling 3G-103(1)).
// - On a TV search-rest types "stand" through U3's letter grid, and every
//   device's waits for the panel's text to be what it typed (plan 3T, Ruling
//   3T-16); confirmQuery, search-results' confirm and settle, prints no line,
//   for search_dpad_hold_test (Ruling 3T-17). The recent that suite plants
//   before its OKs, the query and five a's, is the panel's one row for each
//   text they make (Ruling 3T-53).
// - Its sections answer with posters of their own (Ruling 3G-109, as Ruling
//   3G-111 amends it): five packages and the add-on, no two of their cards
//   sharing a poster address, each one served by the poster server, which
//   holds at least 100, so the walk can overfill TV-low's cap.
// - Its readings' guards, read from the sources (the review's I2): `bare` no
//   sooner than 60 s after the start, its first wait the rest of `reclaimed`
//   from startApp's startedAt, unguarded; search-walked's presses, shaped as
//   home-walked's, 6 cards along; and search_kept_kb read without asking the
//   holder anything, which nothing in the steps listens to.
//
// The servers are real, on the loopback, and every socket is held to it
// (holdSocketsToLoopback). The TMDB client is the override's, over the app's
// own skyDioProvider, as metadataContainer builds it. The stand-in's key is
// made up and compared only as a truth value: nothing here reads or prints
// it. The store is the app's own, over a database in memory.
@Timeout(Duration(seconds: 60))
library;

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase;
import 'package:sky_extensions/sky_extensions.dart' show StremioAddress;
import 'package:sky_test/sky_test.dart' show letterGridPresses;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, searchHistoryStoreProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/search/search_history.dart'
    show kSearchHistoryTypingLimit, matchingSearchHistory;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../integration_test/perf/support/search_steps.dart';
import '../support/first_profile.dart';
import '../support/loopback_only.dart';
import '../support/metadata_container.dart';
import '../support/recording_clearance_hook.dart';

/// Where the steps live, and the suite that runs them.
const _steps = 'integration_test/perf/support/search_steps.dart';
const _suite = 'integration_test/perf/memory_search_test.dart';

/// SearchSteps' five steps, by method, with the step each prints, in the
/// suite's order (Ruling 3G-24).
const _stepsInOrder = {
  'bare': 'bare',
  'rest': 'search-rest',
  'results': 'search-results',
  'walked': 'search-walked',
  'library': 'library',
};

/// The status and the media type of a GET of [url].
Future<({int status, String? type})> _get(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    await response.drain<void>();
    return (
      status: response.statusCode,
      type: response.headers.contentType?.mimeType,
    );
  } finally {
    client.close(force: true);
  }
}

/// The JSON object a GET of [url] answers, once it is seen to be a 200.
Future<Map<String, Object?>> _json(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    final body = await response.transform(utf8.decoder).join();
    expect(response.statusCode, HttpStatus.ok, reason: url);
    return jsonDecode(body) as Map<String, Object?>;
  } finally {
    client.close(force: true);
  }
}

/// The syntax tree of the Dart file at [path].
CompilationUnit _unitOf(String path) =>
    parseString(content: File(path).readAsStringSync()).unit;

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

/// The function whose own code [node] is: the nearest closure, local
/// function, method or top-level function round it.
AstNode? _functionOf(AstNode node) {
  for (var at = node.parent; at != null; at = at.parent) {
    if (at is FunctionExpression || at is MethodDeclaration) return at;
  }
  return null;
}

/// The block that holds [node]: the nearest one round it.
Block _blockOf(AstNode node) {
  for (var at = node.parent; at != null; at = at.parent) {
    if (at is Block) return at;
  }
  throw StateError('${node.toSource()} is in no block');
}

/// What decides whether [node] runs, between it and [top]: each condition,
/// loop or switch round it, each try or catch it sits in, and the left side
/// of a `&&`, `||` or `??` whose right side it is in.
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
      CatchClause() => at,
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

/// What [call] prints: its plain string, or else its arguments' source.
String _printed(MethodInvocation call) => switch (call.argumentList.arguments) {
  [SimpleStringLiteral(:final value)] => value,
  final arguments => arguments.map((a) => a.toSource()).join(', '),
};

/// The `print` calls under [root] whose arguments name the memory tour's
/// lines, `PERF_TOUR`.
List<MethodInvocation> _tourLinesIn(AstNode root) => [
  for (final call in _nodesIn<MethodInvocation>(root))
    if (call.methodName.name == 'print' &&
        call.argumentList.toSource().contains('PERF_TOUR'))
      call,
];

/// SearchSteps' declaration in [unit], or a failure.
ClassDeclaration _classOf(CompilationUnit unit) =>
    _nodesIn<ClassDeclaration>(unit).singleWhere(
      (declaration) => declaration.namePart.typeName.lexeme == 'SearchSteps',
      orElse: () => fail('$_steps declares no SearchSteps'),
    );

/// SearchSteps' method [name] in [unit], or a failure.
MethodDeclaration _methodOf(CompilationUnit unit, String name) =>
    _nodesIn<MethodDeclaration>(_classOf(unit)).singleWhere(
      (method) => method.name.lexeme == name,
      orElse: () => fail('SearchSteps has no method $name'),
    );

/// The variable [name] declared under [root], or a failure.
VariableDeclaration _variableOf(AstNode root, String name) =>
    _nodesIn<VariableDeclaration>(root).singleWhere(
      (declaration) => declaration.name.lexeme == name,
      orElse: () => fail('no variable $name is declared there'),
    );

/// The sources of what decides whether [node] runs, between it and [top]
/// ([_guardsOf]), the nearest first.
List<String> _guardSourcesOf(AstNode node, AstNode top) => [
  for (final guard in _guardsOf(node, top)) guard.toSource(),
];

/// The body of the suite's one test, which its drive runs from top to
/// bottom.
FunctionExpression _testBodyOf(CompilationUnit unit) {
  final tests = [
    for (final call in _nodesIn<MethodInvocation>(unit))
      if (call.methodName.name == 'testWidgets') call,
  ];
  expect(tests, hasLength(1), reason: '$_suite has one test');
  return tests.single.argumentList.arguments[1] as FunctionExpression;
}

/// Fails unless the step [method] prints the line of [step] once, in its own
/// code, whatever came before it, once the app is idle, then dwells 6 s: a
/// wait for idle before the line with nothing awaited between, and the 6 s
/// dwell the statement after the line's own (the memory tour's protocol,
/// Ruling 3B-65).
void _expectStepLine(MethodDeclaration method, String step) {
  final name = method.name.lexeme;
  final lines = _tourLinesIn(method);
  expect(
    [for (final line in lines) _printed(line)],
    ['PERF_TOUR step=$step budget=no'],
    reason: '$name prints its step line once, outside any budget',
  );
  final line = lines.single;
  expect(
    identical(_functionOf(line), method),
    isTrue,
    reason: "$name's own code prints it",
  );
  expect(
    [for (final guard in _guardsOf(line, method)) guard.toSource()],
    isEmpty,
    reason: '$name prints it whatever came before it',
  );
  final calls = _nodesIn<MethodInvocation>(method);
  final idle = calls.lastWhere(
    (call) => call.methodName.name == 'waitForIdle' && call.end < line.offset,
    orElse: () => fail('$name waits for no idle before its line'),
  );
  expect(
    [
      for (final wait in _nodesIn<AwaitExpression>(method))
        if (wait.offset > idle.end && wait.end < line.offset) wait.toSource(),
    ],
    isEmpty,
    reason: '$name awaits nothing between the wait for idle and its line',
  );
  final statements = _blockOf(line).statements;
  final at = statements.indexWhere(
    (statement) => statement.offset <= line.offset && line.end <= statement.end,
  );
  expect(
    at >= 0 && at + 1 < statements.length
        ? statements[at + 1].toSource()
        : null,
    'await realDelay(const Duration(seconds: 6));',
    reason: '$name follows its line with its 6 s dwell',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // A failure the clients log goes to talker, which prints through
    // debugPrint: kept out of the test's output.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
  });

  test("SearchSteps serves its synthetic set, TMDB's stand-in and the "
      "posters on the loopback, and its overrides put the app's TMDB client "
      'on the stand-in with its made-up key', () async {
    holdSocketsToLoopback();
    final steps = await SearchSteps.start();
    addTearDown(steps.close);
    final sky = steps.debugSkyStream;
    final stremio = steps.debugStremio;
    final nuvio = steps.debugNuvio;
    final tmdb = steps.debugTmdb;
    final art = steps.debugArt;
    // Ruling 3G-24's set: SkyStream's packages, a Stremio add-on and Nuvio's
    // scrapers, on one site, the app's one plain origin.
    expect(sky.packages, hasLength(SearchSteps.skyStream));
    expect(stremio.addons, hasLength(1), reason: 'a Stremio add-on');
    expect(nuvio.scrapers, isNotEmpty, reason: "Nuvio's scrapers");
    final site = Uri.parse(sky.repositoryUrl);
    expect(steps.plainOrigins, {site.authority});
    // Every address on the loopback, in the suite's own process.
    for (final address in [
      sky.repositoryUrl,
      ...stremio.addons,
      nuvio.manifestUrl,
      '${tmdb.api}',
      '${tmdb.images}',
      art.baseUrl,
      art.tmdbImages,
    ]) {
      final uri = Uri.parse(address);
      expect((uri.scheme, uri.host), ('http', '127.0.0.1'), reason: address);
    }
    // The set answers what the catalogs add.
    for (final address in [
      sky.repositoryUrl,
      stremio.addons.single,
      nuvio.manifestUrl,
    ]) {
      expect((await _get(address)).status, HttpStatus.ok, reason: address);
    }
    // One override: the app's TMDB client, which no root override names.
    expect(
      {for (final override in steps.overrides) override.origin},
      {tmdbClientProvider},
    );
    expect(steps.overrides, hasLength(1));
    // The client: on the stand-in, with its made-up key, which the stand-in
    // alone takes (any other is answered 401), compared as a truth value.
    final container = metadataContainer(
      hook: RecordingClearanceHook(),
      overrides: steps.overrides,
    );
    final client = container.read(tmdbClientProvider);
    expect(client.hasKey, isTrue, reason: 'a key, the stand-in\'s');
    final found = await client.search(SearchSteps.query);
    expect(found.items, isNotEmpty, reason: 'the query finds stand-in titles');
    expect(
      [for (final item in found.items) item.title.startsWith('Stand-in')],
      everyElement(isTrue),
      reason: "the stand-in's titles alone",
    );
    final suggested = await client.suggestions(SearchSteps.typed);
    expect(suggested, isNotEmpty, reason: 'the typed text has suggestions');
    final asked = [
      for (final request in tmdb.requests)
        if (request.path == '/3/search/multi') request.status,
    ];
    expect(asked, hasLength(2), reason: 'the search and the suggestions');
    expect(
      asked,
      everyElement(HttpStatus.ok),
      reason: "answered: each bore the stand-in's own key",
    );
    // The art: on the poster server's TMDB route, which serves it.
    final poster = Uri.parse(found.items.first.posterUrl!);
    expect(
      (poster.scheme, poster.host, poster.port),
      ('http', '127.0.0.1', Uri.parse(art.baseUrl).port),
    );
    expect(poster.path, startsWith('/tmdb/'));
    expect(await _get('$poster'), (status: HttpStatus.ok, type: 'image/png'));
  });

  test('its steps print PERF_TOUR step=<name> budget=no in order: bare, '
      'search-rest, search-results, search-walked, library', () {
    // Each step is SearchSteps' own, and prints its line once the app is
    // idle on it, then dwells; no other code of the steps prints the tour's
    // lines.
    final steps = _unitOf(_steps);
    for (final MapEntry(key: method, value: step) in _stepsInOrder.entries) {
      _expectStepLine(_methodOf(steps, method), step);
    }
    expect(
      [for (final line in _tourLinesIn(steps)) _printed(line)],
      [
        for (final step in _stepsInOrder.values)
          'PERF_TOUR step=$step budget=no',
      ],
      reason: "the steps' lines alone, each in its own step",
    );
    // The suite calls the five in order, each once, awaited, whatever came
    // before it, in the test's own code, then prints the tour's last two
    // lines, and no step line of its own.
    final unit = _unitOf(_suite);
    final body = _testBodyOf(unit);
    final served = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('SearchSteps.start(') ??
          false,
      orElse: () => fail('$_suite starts no SearchSteps'),
    );
    final search = served.name.lexeme;
    final calls = [
      for (final call in _nodesIn<MethodInvocation>(body))
        if (call.target?.toSource() == search &&
            _stepsInOrder.containsKey(call.methodName.name))
          call,
    ];
    expect(
      [for (final call in calls) call.methodName.name],
      _stepsInOrder.keys,
      reason: 'the five steps, each once, in order',
    );
    for (final call in calls) {
      final name = call.methodName.name;
      expect(call.parent, isA<AwaitExpression>(), reason: '$name awaited');
      expect(
        identical(_functionOf(call), body),
        isTrue,
        reason: "the test's own code calls $name",
      );
      expect(
        [for (final guard in _guardsOf(call, body)) guard.toSource()],
        isEmpty,
        reason: '$name is called whatever came before it',
      );
    }
    final lines = _tourLinesIn(body);
    expect(
      [for (final line in lines) _printed(line)],
      ['PERF_TOUR budget=done', 'PERF_TOUR done'],
      reason: "the suite prints the tour's two last lines alone",
    );
    for (final line in lines) {
      expect(
        line.offset,
        greaterThan(calls.last.end),
        reason: '${_printed(line)} comes after the last step',
      );
      expect(
        [for (final guard in _guardsOf(line, body)) guard.toSource()],
        isEmpty,
        reason: '${_printed(line)} is printed whatever came before it',
      );
    }
  });

  test('its recents are 10 made-up queries in the store', () async {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWith((ref) {
          final db = AppDatabase.memory();
          ref.onDispose(db.close);
          return db;
        }),
        firstProfileOpen,
      ],
    );
    addTearDown(container.dispose);

    await SearchSteps.remember(container);

    final stored = await container.read(searchHistoryStoreProvider).recent();
    expect(stored, hasLength(10), reason: 'ten recents in the store');
    expect(stored, SearchSteps.recents, reason: 'newest first, as listed');
    expect(
      {for (final query in stored) query.toLowerCase()},
      hasLength(10),
      reason: 'none folds into another',
    );
    expect(
      stored,
      isNot(contains(SearchSteps.query)),
      reason: 'the submitted query writes a row of its own',
    );
    // Ruling 3G-103(1): at least four hold "stand", lower-cased, so the
    // panel shows its full four for the typed text.
    expect(SearchSteps.typed.toLowerCase(), 'stand');
    expect(
      stored.where((query) => query.toLowerCase().contains('stand')),
      hasLength(greaterThanOrEqualTo(kSearchHistoryTypingLimit)),
      reason: 'at least four hold "stand"',
    );
    expect(
      matchingSearchHistory(
        stored,
        SearchSteps.typed,
        limit: kSearchHistoryTypingLimit,
      ),
      hasLength(kSearchHistoryTypingLimit),
      reason: 'the panel shows its full four for the typed text',
    );
    // search-rest writes them before its line: the recents are in the store
    // at the step.
    final rest = _methodOf(_unitOf(_steps), 'rest');
    final remember = _nodesIn<MethodInvocation>(rest)
        .where((call) => call.methodName.name == 'remember');
    expect(remember, hasLength(1), reason: 'search-rest writes the recents');
    expect(
      remember.single.end,
      lessThan(_tourLinesIn(rest).single.offset),
      reason: 'before its line',
    );
  });

  // Plan 3T (Ruling 3T-53): on a TV search_dpad_hold_test writes one more
  // made-up recent before its OKs (SearchSteps.plant), the query and five
  // a's. Each text the OKs make, the query and one to five a's, holds it, and
  // it alone of the rows the steps write, so the panel holds a row from the
  // first OK on: OK 1 starts the edit's panel over the held results, and the
  // fifth Backspace, the query's text again, ends it.
  test("the planted recent is the panel's one row for each text the hold's "
      'OKs make', () {
    expect(SearchSteps.planted, '${SearchSteps.query}aaaaa');
    expect(SearchSteps.recents, isNot(contains(SearchSteps.planted)));
    final history = [
      SearchSteps.planted,
      SearchSteps.query,
      ...SearchSteps.recents,
    ];
    for (var k = 1; k <= 5; k++) {
      final text = '${SearchSteps.query}${'a' * k}';
      expect(
        matchingSearchHistory(history, text, limit: kSearchHistoryTypingLimit),
        [SearchSteps.planted],
        reason: text,
      );
    }
  });

  // Plan 3T (Ruling 3T-16): on a TV Search's memory check rests on typed
  // text, typed as a person types it there, through U3's letter grid with
  // the D-pad: Down from the field onto the grid's a, then letterGridPresses,
  // each key and its OK. The grid has lower case alone, so a TV types "stand".
  // Off a TV it still types in place, as 3G's step did.
  test('rest on a TV types typed lower-cased through the grid: Down from the '
      'field, then letterGridPresses; off a TV it types in place', () {
    final unit = _unitOf(_steps);
    final rest = _methodOf(unit, 'rest');
    expect(
      rest.parameters?.toSource(),
      '(WidgetTester tester, PerfBinding binding)',
      reason: 'the tester, for the D-pad',
    );
    expect(
      _variableOf(rest, 'tv').initializer?.toSource(),
      'container.read(deviceFactsProvider).isTv',
      reason: 'tv is whether the device is a TV',
    );
    expect(
      _variableOf(rest, 'text').initializer?.toSource(),
      'tv ? typed.toLowerCase() : typed',
      reason: 'typed, lower-cased on a TV: the grid has no capitals',
    );
    final typing = _nodesIn<IfStatement>(rest).singleWhere(
      (statement) => statement.expression.toSource() == 'tv',
      orElse: () => fail('rest types the same way on every device'),
    );
    List<String> statementsOf(Statement? branch) => switch (branch) {
      Block(:final statements) => [
        for (final statement in statements) statement.toSource(),
      ],
      null => const [],
      final statement => [statement.toSource()],
    };
    expect(
      statementsOf(typing.thenStatement),
      [
        'await focusOn(tester, _fieldStop);',
        r"await _press(tester, 'D', '$_gridGroup.a');",
        'await press(tester, letterGridPresses(text));',
      ],
      reason:
          "on a TV: the field focused, Down onto the grid's a, then the "
          "grid's presses, from a",
    );
    expect(statementsOf(typing.elseStatement), [
      '_type(field, text);',
    ], reason: 'off a TV: in place');
    final calls = _nodesIn<MethodInvocation>(rest);
    for (final name in ['_type', 'letterGridPresses']) {
      expect(
        calls.where((call) => call.methodName.name == name),
        hasLength(1),
        reason: '$name in its own branch alone',
      );
    }
    // The grid's keys are search-grid.<key>, the group the screen gives it.
    expect(
      _variableOf(unit, '_gridGroup').initializer?.toSource(),
      "'search-grid'",
    );
    expect(
      _variableOf(
        _unitOf('lib/features/search/presentation/search_screen.dart'),
        '_gridGroup',
      ).initializer?.toSource(),
      "'search-grid'",
      reason: "the screen's grid's group",
    );
    // The typed text, lower-cased, is the grid's to type; as given it isn't.
    expect(
      letterGridPresses(SearchSteps.typed.toLowerCase()),
      'DDDOROUUULODDROUURRO',
      reason: '"stand", from a',
    );
    expect(() => letterGridPresses(SearchSteps.typed), throwsArgumentError);
    // The memory check hands it the tester.
    final step = _nodesIn<MethodInvocation>(_testBodyOf(_unitOf(_suite)))
        .singleWhere((call) => call.methodName.name == 'rest');
    expect(step.argumentList.toSource(), '(tester, binding)');
  });

  // Ruling 3T-16: whichever way it typed, the step waits, with Search's
  // controller listened to, for the panel's text in the screen's state to be
  // the text it typed, "stand" on a TV and "Stand" off one, with its four
  // recents and the stand-in's suggestions, their rows mounted, before its
  // line: never a count of frames.
  test("rest waits for the panel's text to be the text it typed", () {
    final rest = _methodOf(_unitOf(_steps), 'rest');
    final line = _tourLinesIn(rest).single;
    final typing = _nodesIn<IfStatement>(rest).singleWhere(
      (statement) => statement.expression.toSource() == 'tv',
      orElse: () => fail('rest types the same way on every device'),
    );
    final waits = [
      for (final call in _nodesIn<MethodInvocation>(rest))
        if (call.methodName.name == 'pollUntil') call,
    ];
    expect(waits, hasLength(1), reason: 'one wait for the panel');
    final wait = waits.single;
    expect(wait.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(
      [wait.offset > typing.end, wait.end < line.offset],
      [true, true],
      reason: 'after the typing, before the line',
    );
    final done = wait.argumentList.arguments.first;
    expect(done, isA<FunctionExpression>(), reason: 'a check of the state');
    expect(
      _variableOf(done, 'panel').initializer?.toSource(),
      'tab.read().panel',
      reason: "the panel in the screen's state",
    );
    expect(
      _variableOf(rest, 'tab').initializer?.toSource(),
      'container.listen(searchScreenControllerProvider, (_, _) {})',
      reason: "Search's controller, listened to",
    );
    final compared = [
      for (final comparison in _nodesIn<BinaryExpression>(done))
        if (comparison.operator.lexeme == '==') comparison.toSource(),
    ];
    expect(
      compared,
      contains('panel.text == text'),
      reason: "the panel's text is the text it typed",
    );
    expect(compared, isNot(contains('panel.text == typed')));
    expect(
      done.toSource(),
      allOf(
        contains('panel.recents.length == kSearchHistoryTypingLimit'),
        contains('panel.suggestions.isNotEmpty'),
        contains(
          r"_mounted('search-panel.recent.${kSearchHistoryTypingLimit - 1}')",
        ),
        contains("_mounted('search-panel.suggestion.0')"),
      ),
      reason:
          "its four recents and the stand-in's suggestions, their rows "
          'mounted',
    );
  });

  // Ruling 3T-17: search_dpad_hold_test confirms the query as search-results
  // does, through the field's own path, and settles it, its list built, with
  // no step line printed: a PERF_TOUR line from it would be a step of no
  // memory suite's.
  test('confirmQuery prints no step line and waits for the list', () {
    final confirm = _methodOf(_unitOf(_steps), 'confirmQuery');
    expect(confirm.returnType?.toSource(), 'Future<void>');
    expect(confirm.parameters?.toSource(), '()');
    final calls = _nodesIn<MethodInvocation>(confirm);
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == 'print') _printed(call),
      ],
      isEmpty,
      reason: 'no step line, and no other',
    );
    // The query confirmed as a TV's entry confirms a text, into Search's
    // field once it shows.
    final field = calls.singleWhere(
      (call) => call.methodName.name == '_untilField',
      orElse: () => fail('confirmQuery never waits for the field'),
    );
    final confirmed = calls.singleWhere(
      (call) => call.methodName.name == '_confirm',
      orElse: () => fail('confirmQuery confirms nothing'),
    );
    expect(confirmed.argumentList.toSource(), '(field, query)');
    expect(field.end, lessThan(confirmed.offset));
    // Then the wait for the list: the query's search settled, its sections
    // shown and the first section's first card mounted.
    final wait = calls.singleWhere(
      (call) => call.methodName.name == 'pollUntil',
      orElse: () => fail('confirmQuery never waits for the list'),
    );
    expect(wait.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(wait.offset, greaterThan(confirmed.end));
    expect(_guardSourcesOf(wait, confirm), isEmpty, reason: 'always');
    expect(
      wait.argumentList.arguments.first.toSource(),
      allOf(
        contains('now.query == query'),
        contains('now.settled'),
        contains('now.shown.isNotEmpty'),
        contains(r"_mounted('${_groupOf(now.shown.first)}.0')"),
      ),
    );
    final every = calls.singleWhere(
      (call) => call.methodName.name == '_expectEveryResult',
      orElse: () => fail('confirmQuery never checks every section'),
    );
    expect(every.offset, greaterThan(wait.end), reason: 'every section stands');
    // No sample, no dwell, and no tab of its own: the step or the suite
    // around it does each.
    expect([
      for (final call in calls)
        if (const {
          '_sample',
          'realDelay',
          'waitForIdle',
          'goTab',
        }.contains(call.methodName.name))
          call.toSource(),
    ], isEmpty);
  });

  test('results prints its line after confirmQuery, as before', () {
    final results = _methodOf(_unitOf(_steps), 'results');
    final line = _tourLinesIn(results).single;
    final calls = _nodesIn<MethodInvocation>(results);
    final confirms = [
      for (final call in calls)
        if (call.methodName.name == 'confirmQuery') call,
    ];
    expect(confirms, hasLength(1), reason: 'results confirms through it');
    final confirm = confirms.single;
    expect(confirm.parent, isA<AwaitExpression>(), reason: 'awaited');
    expect(identical(_functionOf(confirm), results), isTrue);
    expect(_guardSourcesOf(confirm, results), isEmpty, reason: 'always');
    final idle = calls.lastWhere(
      (call) => call.methodName.name == 'waitForIdle',
      orElse: () => fail('results waits for no idle'),
    );
    expect(
      [confirm.end < idle.offset, idle.end < line.offset],
      [true, true],
      reason: 'the query confirmed and settled, then idle, then the line',
    );
    _expectStepLine(results, 'search-results');
    expect(
      [
        for (final call in calls)
          if (const {
            '_confirm',
            '_untilField',
            'pollUntil',
          }.contains(call.methodName.name))
            call.toSource(),
      ],
      isEmpty,
      reason: "the confirm and its wait are confirmQuery's alone",
    );
  });

  // Ruling 3G-109, as Ruling 3G-111 amends it: shared posters can't fill
  // TV-low's 16 MiB cap, so search-walked's line would pass by construction.
  // One TV poster decodes to 224×336 px at DPR 2, 0.287 MiB, and 55 fill the
  // cap; a Right-6 walk builds about 13 cards a rail; five packages give
  // about 83 distinct posters, about 23.8 MiB, some 1.5 times the cap.
  test("SearchSteps' sections answer with posters of their own: five "
      'packages and the add-on, no two of their cards sharing a poster, each '
      'served by a poster server of at least 100', () async {
    holdSocketsToLoopback();
    final steps = await SearchSteps.start();
    addTearDown(steps.close);
    final sky = steps.debugSkyStream;
    final stremio = steps.debugStremio;
    final art = steps.debugArt;
    expect(SearchSteps.skyStream, 5, reason: 'five packages (Ruling 3G-111)');
    expect(sky.packages, hasLength(SearchSteps.skyStream));
    // What each section answers the query with: each package's site, as its
    // manifest names it and its plugin asks it, and the add-on's search
    // catalog, as Stremio's runtime asks it.
    final cards = <String, List<Object?>>{};
    for (final (k, package) in sky.packages.indexed) {
      final site = sky.source(k).manifest['baseUrl'];
      final query = Uri.encodeQueryComponent(SearchSteps.query);
      final answer = await _json('$site/api/search?q=$query');
      cards[package] = [
        for (final entry in answer['results']! as List<Object?>)
          (entry! as Map<String, Object?>)['poster'],
      ];
    }
    final catalog = StremioAddress.resourceUrl(
      stremio.addons.single,
      resource: 'catalog',
      type: 'movie',
      id: 'search',
      extra: const {'search': SearchSteps.query},
    );
    cards['the add-on'] = [
      for (final meta in (await _json('$catalog'))['metas']! as List<Object?>)
        (meta! as Map<String, Object?>)['poster'],
    ];
    expect(
      {for (final MapEntry(:key, :value) in cards.entries) key: value.length},
      {
        for (final package in sky.packages) package: SearchSteps.searchItems,
        'the add-on': SearchSteps.stremioItems,
      },
      reason: 'each section with every title it answers',
    );
    // A Right-6 walk builds about 13 cards of a rail: every card a section
    // answers is checked, which holds the walk's.
    final every = [for (final posters in cards.values) ...posters];
    final seen = <Object?>{};
    expect(
      [
        for (final poster in every)
          if (!seen.add(poster)) poster,
      ],
      isEmpty,
      reason:
          'no two cards share a poster address, across the packages and the '
          'add-on, so each decodes on its own',
    );
    // Each on the poster server, under its count: nothing wraps, and nothing
    // is a 404.
    for (final poster in every) {
      expect(poster, startsWith('${art.baseUrl}/poster/'));
      expect(await _get('$poster'), (
        status: HttpStatus.ok,
        type: 'image/png',
      ), reason: '$poster served');
    }
    expect(
      SearchSteps.posters,
      greaterThanOrEqualTo(100),
      reason: 'the poster server draws at least 100 (Ruling 3G-111)',
    );
    expect(await _get('${art.baseUrl}/poster/99.png'), (
      status: HttpStatus.ok,
      type: 'image/png',
    ), reason: 'the poster server holds at least 100 (Ruling 3G-111)');
  });

  // The review's I2, as Home's check pins its own (perf_suites_test.dart's
  // memory_home_test case): bare's wait, the walk's shape and
  // search_kept_kb's read, which the device round, reading numbers alone,
  // can't see.
  test('bare is sampled no sooner than 60 s after the start: its first wait '
      "is the rest of reclaimed, counted from startApp's startedAt, "
      'whatever came before it', () {
    expect(
      SearchSteps.reclaimed,
      greaterThanOrEqualTo(const Duration(seconds: 60)),
      reason:
          "bare no sooner than 60 s after the start (I8): the first Home's "
          'start-up mapping is reclaimed by then',
    );
    final bare = _methodOf(_unitOf(_steps), 'bare');
    final first = _nodesIn<AwaitExpression>(bare).first;
    final wait = first.expression;
    expect(wait, isA<MethodInvocation>(), reason: "bare's first await");
    wait as MethodInvocation;
    expect(wait.methodName.name, 'realDelay', reason: 'a wait in real time');
    expect(
      wait.argumentList.arguments.single.toSource(),
      'reclaimed - Duration(microseconds: Timeline.now - startedAt)',
      reason: 'the rest of reclaimed after the start, as it stands now',
    );
    expect(identical(_functionOf(first), bare), isTrue, reason: "bare's own");
    expect(_guardSourcesOf(first, bare), isEmpty, reason: 'waited for always');
    expect(
      first.end,
      lessThan(_tourLinesIn(bare).single.offset),
      reason: 'before the line',
    );
    // The start the suite gives it is startApp's.
    final body = _testBodyOf(_unitOf(_suite));
    final app = _nodesIn<VariableDeclaration>(body).singleWhere(
      (declaration) =>
          declaration.initializer?.toSource().contains('startApp(') ?? false,
      orElse: () => fail('$_suite starts no app'),
    );
    final call = _nodesIn<MethodInvocation>(body).singleWhere(
      (call) => call.methodName.name == 'bare',
      orElse: () => fail('$_suite takes no bare'),
    );
    expect(
      [
        for (final argument in call.argumentList.arguments)
          if (argument
              case NamedArgument(:final name, :final argumentExpression)
              when name.lexeme == 'startedAt')
            argumentExpression.toSource(),
      ],
      ['${app.name.lexeme}.startedAt'],
      reason: "counted from the start, startApp's startedAt",
    );
  });

  test("search-walked walks as home-walked does: from the first section's "
      "first card, Right 6 cards, or to a short section's end tile, and "
      "back, Down to the next, then Up to the first section's first card", () {
    final unit = _unitOf(_steps);
    final walked = _methodOf(unit, 'walked');
    final line = _tourLinesIn(walked).single;
    final calls = _nodesIn<MethodInvocation>(walked);
    // The sections are those Search's controller shows, each by its rail's
    // group and its count of cards: SearchSteps' own `sections`, which
    // search_dpad_hold_test reads too (the review's Minor 2).
    expect(
      _variableOf(walked, 'sections').initializer?.toSource(),
      'this.sections',
    );
    final shown = _methodOf(unit, 'sections');
    expect(shown.isGetter, isTrue, reason: 'sections is a getter');
    expect(
      shown.body.toSource(),
      allOf(
        contains('_installed.read(searchScreenControllerProvider).shown'),
        contains('(group: _groupOf(section), cards: section.hits.length)'),
      ),
    );
    // The first section's first card focused first, then the presses, one
    // of each key, each where the walk expects focus to land.
    final focus = calls.singleWhere(
      (call) => call.methodName.name == 'focusOn',
      orElse: () => fail('the walk focuses no first card'),
    );
    expect(
      focus.argumentList.arguments[1].toSource(),
      r"'${sections.first.group}.0'",
      reason: "the first section's first card",
    );
    final presses = {
      for (final call in calls)
        if (call.methodName.name == '_press')
          call.argumentList.arguments[1].toSource(): call,
    };
    expect(
      {
        for (final MapEntry(:key, :value) in presses.entries)
          key: value.argumentList.arguments[2].toSource(),
      },
      {
        "'R'": r"j < section.cards ? '$group.$j' : '$group.end'",
        "'L'": r"'$group.$j'",
        "'D'": r"'$group.0'",
        "'U'": r"'${sections[k].group}.0'",
      },
      reason:
          'Right card by card, to the end tile past the last; Left back card '
          "by card; Down to the next section's first card; Up to each first "
          'card',
    );
    expect(
      [
        for (final call in calls)
          if (call.methodName.name == '_press') call,
      ],
      hasLength(4),
      reason: 'a press of each key, and no other',
    );
    // Their loops: each section in turn, Right to `along` and Left back to
    // the first card, Down from the second section on; then Up from the last
    // section to the first.
    const sectionByTurn = 'final (k, section) in sections.indexed';
    expect(_guardSourcesOf(presses["'R'"]!, walked), [
      'var j = 1; j <= along; j++',
      sectionByTurn,
    ]);
    expect(_guardSourcesOf(presses["'L'"]!, walked), [
      'var j = along - 1; j >= 0; j--',
      sectionByTurn,
    ]);
    expect(_guardSourcesOf(presses["'D'"]!, walked), ['k > 0', sectionByTurn]);
    expect(_guardSourcesOf(presses["'U'"]!, walked), [
      'var k = sections.length - 2; k >= 0; k--',
    ]);
    expect(
      _variableOf(walked, 'along').initializer?.toSource(),
      'section.cards > _walk ? _walk : section.cards',
      reason: '6 cards along, or to the end tile of a section of fewer',
    );
    expect(
      _variableOf(_classOf(unit), '_walk').initializer?.toSource(),
      '6',
      reason: "6 cards along, as Home's walk goes",
    );
    // In order, all before the line: the focus, the sections' presses, then
    // the presses Up.
    expect(
      [
        focus.end < presses["'R'"]!.offset,
        presses["'D'"]!.end < presses["'R'"]!.offset,
        presses["'R'"]!.end < presses["'L'"]!.offset,
        presses["'L'"]!.end < presses["'U'"]!.offset,
        presses["'U'"]!.end < line.offset,
      ],
      everyElement(isTrue),
      reason: "the walk is search-walked's, before its line",
    );
  });

  test('_sample reads search_kept_kb without asking the holder anything, '
      'and nothing in the steps listens to the holder', () {
    final unit = _unitOf(_steps);
    final sample = _methodOf(unit, '_sample');
    final kept = _nodesIn<MapLiteralEntry>(sample).singleWhere(
      (entry) => entry.key.toSource() == r"'${step}_search_kept_kb'",
      orElse: () => fail('_sample reports no search_kept_kb'),
    );
    expect(
      kept.value.toSource(),
      'container.read(searchResultsProvider.exists) ? '
      'searchResultsBytesOf(container.read(searchResultsProvider)) / 1024 : 0',
      reason:
          'exists, then a read of the holder as it stands: nothing builds it '
          'at bare, and nothing keeps it active after',
    );
    expect(
      _variableOf(sample, 'container').initializer?.toSource(),
      '_installed',
      reason: 'the app the steps drive',
    );
    expect(
      [
        for (final call in _nodesIn<MethodInvocation>(unit))
          if (const {
                'listen',
                'listenManual',
                'watch',
              }.contains(call.methodName.name) &&
              call.argumentList.toSource().contains('searchResultsProvider'))
            call.toSource(),
      ],
      isEmpty,
      reason:
          'a listen would build the holder at bare and keep it past Search, '
          'its fan-out and its listen to the host checks running behind '
          "library's sample",
    );
    final named = [
      for (final name in _nodesIn<SimpleIdentifier>(unit))
        if (name.name == 'searchResultsProvider' &&
            name.thisOrAncestorOfType<ImportDirective>() == null)
          name,
    ];
    expect(
      [
        for (final name in named)
          name.offset >= kept.offset && name.end <= kept.end,
      ],
      [true, true],
      reason: "the holder is named in search_kept_kb's read alone",
    );
  });
}
