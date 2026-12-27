import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/focus/focus_engine.dart' show focusRegistryOf;
import 'package:nightfall/src/focus/focus_registry.dart';
import 'package:sky_test/sky_test.dart';

void main() {
  testWidgets('a stop registers its node under its id and draws nothing', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: FocusStop(
            id: 'play',
            focusNode: node,
            child: Focus(
              focusNode: node,
              child: const SizedBox(width: 100, height: 40),
            ),
          ),
        ),
      ),
    );
    expect(FocusStop.idOf(node), 'play');
    expect(node.debugLabel, 'play');
    await tester.pumpWidget(const SizedBox());
    expect(FocusStop.idOf(node), isNull);
  });
  testWidgets(
    'a scale below the stop\'s Focus leaves the measured box unscaled',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(
            child: TestStop('play', focusedScale: 1.1, size: Size(100, 40)),
          ),
        ),
      );
      final node = Focus.of(
        tester.element(find.byKey(TestStop.boxKey('play'))),
      );
      final before = node.rect;
      node.requestFocus();
      await tester.pumpAndSettle();
      expect(node.rect, before);
    },
  );

  // The tests below pin what the brief states in prose and the two above leave
  // open.

  test('idOf is null for no node, and for a node no stop holds', () {
    final node = FocusNode();
    addTearDown(node.dispose);
    expect(FocusStop.idOf(null), isNull);
    expect(FocusStop.idOf(node), isNull);
  });

  testWidgets('a stop builds the child it is given and nothing around it', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    final child = Focus(
      focusNode: node,
      child: const SizedBox(width: 100, height: 40),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: FocusStop(id: 'play', focusNode: node, child: child),
        ),
      ),
    );
    final built = <Widget>[];
    tester
        .element(find.byType(FocusStop))
        .visitChildren((element) => built.add(element.widget));
    expect(built, [same(child)]);
  });

  testWidgets('a stop that is given another id is registered under it', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    Widget app(String id) => MaterialApp(
      home: FocusStop(
        id: id,
        focusNode: node,
        child: Focus(focusNode: node, child: const SizedBox()),
      ),
    );
    await tester.pumpWidget(app('play'));
    await tester.pumpWidget(app('pause'));
    expect(FocusStop.idOf(node), 'pause');
    expect(node.debugLabel, 'pause');
  });

  testWidgets('a stop that is given another node moves its registration', (
    tester,
  ) async {
    final first = FocusNode(), second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    Widget app(FocusNode node) => MaterialApp(
      home: FocusStop(
        id: 'play',
        focusNode: node,
        child: Focus(focusNode: node, child: const SizedBox()),
      ),
    );
    await tester.pumpWidget(app(first));
    await tester.pumpWidget(app(second));
    expect(FocusStop.idOf(first), isNull);
    expect(FocusStop.idOf(second), 'play');
    expect(second.debugLabel, 'play');
  });

  testWidgets('a stop keeps its registration when it is rebuilt unchanged', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    Widget app() => MaterialApp(
      home: FocusStop(
        id: 'play',
        focusNode: node,
        child: Focus(focusNode: node, child: const SizedBox()),
      ),
    );
    await tester.pumpWidget(app());
    await tester.pumpWidget(app());
    expect(FocusStop.idOf(node), 'play');
  });

  testWidgets('a node handed from one stop to a new one keeps its id', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    // A new key makes a new stop. Flutter builds the new one before it lets the
    // old one go, so the old stop is disposed while the new one holds the node.
    Widget app(Key key) => MaterialApp(
      home: FocusStop(
        key: key,
        id: 'play',
        focusNode: node,
        child: Focus(focusNode: node, child: const SizedBox()),
      ),
    );
    await tester.pumpWidget(app(const ValueKey('before')));
    await tester.pumpWidget(app(const ValueKey('after')));
    expect(FocusStop.idOf(node), 'play');
    expect(node.debugLabel, 'play');
    await tester.pumpWidget(const SizedBox());
    expect(FocusStop.idOf(node), isNull);
  });

  testWidgets('stops on one screen are told apart by their nodes', (
    tester,
  ) async {
    final nodes = [FocusNode(), FocusNode()];
    for (final node in nodes) {
      addTearDown(node.dispose);
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            for (final (i, id) in ['back', 'play'].indexed)
              FocusStop(
                id: id,
                focusNode: nodes[i],
                child: Focus(focusNode: nodes[i], child: const SizedBox()),
              ),
          ],
        ),
      ),
    );
    expect([for (final node in nodes) FocusStop.idOf(node)], ['back', 'play']);
  });

  // Below a focus engine (1D-8): the stop registers with the engine's root for
  // its route. The registry is internal, so these read it directly.

  testWidgets(
    'below an engine, each stop registers in the root of its own route, in the order the stops were built',
    (tester) async {
      await pumpNf(
        tester,
        const Column(children: [TestStop('a'), TestStop('b'), TestStop('c')]),
        preset: FormFactorPreset.tv,
      );
      final page = tester.element(find.byKey(TestStop.boxKey('a')));
      final registry = focusRegistryOf(page)!;
      final pageRoot = registry.rootOf(ModalRoute.of(page));
      expect(_ids(pageRoot), ['a', 'b', 'c']);
      expect(
        pageRoot!.stopWithId('b')!.node,
        same(Focus.of(tester.element(find.byKey(TestStop.boxKey('b'))))),
      );
      expect(registry.rootWithScope(FocusScope.of(page)), same(pageRoot));
      final entries = [...pageRoot.stops];

      unawaited(
        Navigator.of(page).push(
          RawDialogRoute<void>(
            pageBuilder: (_, _, _) => const Center(child: TestStop('ok')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final dialog = tester.element(find.byKey(TestStop.boxKey('ok')));
      expect(_ids(registry.rootOf(ModalRoute.of(dialog))), ['ok']);
      // The page's route is no longer the current one, which its stops hear
      // of. They stay registered as they were.
      expect(pageRoot.stops.toList(), [for (final e in entries) same(e)]);
    },
  );

  testWidgets(
    'below an engine, a stop moved into another route moves to that route\'s root',
    (tester) async {
      final roamer = GlobalKey();
      final moved = ValueNotifier<bool>(false);
      addTearDown(moved.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: moved,
          builder: (_, isMoved, _) => Column(
            children: [
              const TestStop('a'),
              if (!isMoved) TestStop('roamer', key: roamer),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final page = tester.element(find.byKey(TestStop.boxKey('a')));
      unawaited(
        Navigator.of(page).push(
          RawDialogRoute<void>(
            pageBuilder: (_, _, _) => Center(
              child: ValueListenableBuilder<bool>(
                valueListenable: moved,
                builder: (_, isMoved, _) => isMoved
                    ? TestStop('roamer', key: roamer)
                    : const SizedBox(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final registry = focusRegistryOf(page)!;
      final pageRoot = registry.rootOf(ModalRoute.of(page))!;
      expect(_ids(pageRoot), ['a', 'roamer']);
      final node = pageRoot.stopWithId('roamer')!.node;

      // The global key carries the stop, its node and all, into the dialog.
      moved.value = true;
      await tester.pump();
      final dialog = tester.element(find.byKey(TestStop.boxKey('roamer')));
      final dialogRoot = registry.rootOf(ModalRoute.of(dialog));
      expect(dialogRoot, isNot(same(pageRoot)));
      expect(_ids(pageRoot), ['a']);
      expect(_ids(dialogRoot), ['roamer']);
      expect(registry.stopOf(node)!.root, same(dialogRoot));
    },
  );

  testWidgets(
    'below an engine, a stop given another id keeps its place, and its old id leaves the index',
    (tester) async {
      final id = ValueNotifier<String>('b');
      addTearDown(id.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('a'),
            ValueListenableBuilder<String>(
              valueListenable: id,
              builder: (_, value, _) => TestStop(value),
            ),
            const TestStop('c'),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final root = _rootOf(tester, 'a')!;
      final stop = root.stopWithId('b');
      id.value = 'B';
      await tester.pump();
      expect(_ids(root), ['a', 'B', 'c']);
      expect(root.stopWithId('b'), isNull);
      expect(root.stopWithId('B'), same(stop));
    },
  );

  testWidgets(
    'below an engine, a stop given another node moves its entry to that node, in its place, and lets the old one go',
    (tester) async {
      final first = FocusNode(), second = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final useSecond = ValueNotifier<bool>(false);
      addTearDown(useSecond.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('a'),
            ValueListenableBuilder<bool>(
              valueListenable: useSecond,
              builder: (_, swapped, _) {
                final node = swapped ? second : first;
                return FocusStop(
                  id: 'b',
                  focusNode: node,
                  child: Focus(
                    focusNode: node,
                    child: const SizedBox(width: 100, height: 40),
                  ),
                );
              },
            ),
            const TestStop('c'),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final page = tester.element(find.byKey(TestStop.boxKey('a')));
      final registry = focusRegistryOf(page)!;
      final entry = registry.stopOf(first);
      expect(entry?.id, 'b');
      useSecond.value = true;
      await tester.pump();
      expect(registry.stopOf(first), isNull);
      expect(registry.stopOf(second), same(entry), reason: 're-keyed in place');
      final root = registry.rootOf(ModalRoute.of(page))!;
      expect(root.stopWithId('b')!.node, same(second));
      expect(_ids(root), ['a', 'b', 'c']);
    },
  );

  testWidgets(
    'below an engine, a stop given another node and another id at once keeps its place under the new id',
    (tester) async {
      final first = FocusNode(), second = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final swapped = ValueNotifier<bool>(false);
      addTearDown(swapped.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('a'),
            ValueListenableBuilder<bool>(
              valueListenable: swapped,
              builder: (_, isSwapped, _) {
                final node = isSwapped ? second : first;
                return FocusStop(
                  id: isSwapped ? 'B' : 'b',
                  focusNode: node,
                  child: Focus(
                    focusNode: node,
                    child: const SizedBox(width: 100, height: 40),
                  ),
                );
              },
            ),
            const TestStop('c'),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final root = _rootOf(tester, 'a')!;
      final entry = root.stopWithId('b');
      swapped.value = true;
      await tester.pump();
      expect(_ids(root), ['a', 'B', 'c']);
      expect(root.stopWithId('b'), isNull);
      expect(root.stopWithId('B'), same(entry));
      expect(entry!.node, same(second));
    },
  );

  testWidgets(
    'below an engine, a node handed to a new stop keeps its place, and the old stop\'s dispose leaves it registered',
    (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      // A new key makes a new stop, which Flutter builds before it lets the
      // old one go.
      final key = ValueNotifier<Key>(const ValueKey('before'));
      addTearDown(key.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('a', autofocus: true, size: Size(100, 40)),
            ValueListenableBuilder<Key>(
              valueListenable: key,
              builder: (_, k, _) => FocusStop(
                key: k,
                id: 'b',
                focusNode: node,
                child: Focus(
                  focusNode: node,
                  child: const SizedBox(width: 100, height: 40),
                ),
              ),
            ),
            const TestStop('c', size: Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final page = tester.element(find.byKey(TestStop.boxKey('a')));
      final registry = focusRegistryOf(page)!;
      final before = registry.stopOf(node);
      key.value = const ValueKey('after');
      await tester.pump();
      expect(registry.stopOf(node), same(before));
      expect(_ids(registry.rootOf(ModalRoute.of(page))), ['a', 'b', 'c']);
      await press(tester, 'D');
      expect(node.hasPrimaryFocus, isTrue);
    },
  );

  testWidgets(
    'below an engine, a new stop that replaces one of the same id takes its place and is the one the id names',
    (tester) async {
      // A test stop owns its node, so the new stop brings a node of its own.
      final key = ValueNotifier<Key>(const ValueKey('before'));
      addTearDown(key.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            const TestStop('a'),
            ValueListenableBuilder<Key>(
              valueListenable: key,
              builder: (_, k, _) => TestStop('b', key: k),
            ),
            const TestStop('c'),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final root = _rootOf(tester, 'a')!;
      key.value = const ValueKey('after');
      await tester.pump();
      expect(_ids(root), ['a', 'b', 'c']);
      expect(
        root.stopWithId('b')!.node,
        same(Focus.of(tester.element(find.byKey(TestStop.boxKey('b'))))),
      );
    },
  );

  testWidgets(
    'below an engine, a route\'s first stop replaced under a new key is still its first stop',
    (tester) async {
      final key = ValueNotifier<Key>(const ValueKey('before'));
      addTearDown(key.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            ValueListenableBuilder<Key>(
              valueListenable: key,
              builder: (_, k, _) =>
                  TestStop('hero', key: k, size: const Size(100, 40)),
            ),
            const TestStop('next', size: Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final root = _rootOf(tester, 'next')!;
      expect(root.first?.id, 'hero');
      // A hero card that reloads under a new key: the new stop mounts before
      // the old one is disposed.
      key.value = const ValueKey('after');
      await tester.pump();
      expect(_ids(root), ['hero', 'next']);
      expect(
        root.first?.node,
        same(Focus.of(tester.element(find.byKey(TestStop.boxKey('hero'))))),
      );
      // Entering the route still lands on it.
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
      await press(tester, 'D');
      expectFocus('hero');
    },
  );

  testWidgets(
    'below an engine, a stop moved into another route with a new node in the same frame leaves that route\'s scope index whole',
    (tester) async {
      final roamerKey = GlobalKey();
      final moved = ValueNotifier<bool>(false);
      addTearDown(moved.dispose);
      final first = FocusNode(), second = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      Widget roamer(FocusNode node) => FocusStop(
        key: roamerKey,
        id: 'roamer',
        focusNode: node,
        child: Focus(
          focusNode: node,
          child: const SizedBox(width: 100, height: 40),
        ),
      );
      await pumpNf(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: moved,
          builder: (_, isMoved, _) => isMoved
              ? const SizedBox(key: ValueKey('page'))
              : Column(key: const ValueKey('page'), children: [roamer(first)]),
        ),
        preset: FormFactorPreset.tv,
      );
      final page = tester.element(find.byKey(const ValueKey('page')));
      unawaited(
        Navigator.of(page).push(
          RawDialogRoute<void>(
            pageBuilder: (_, _, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TestStop('d1', size: Size(100, 40)),
                  ValueListenableBuilder<bool>(
                    valueListenable: moved,
                    builder: (_, isMoved, _) =>
                        isMoved ? roamer(second) : const SizedBox(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final d1 = tester.element(find.byKey(TestStop.boxKey('d1')));
      final registry = focusRegistryOf(d1)!;
      final dialogRoute = ModalRoute.of(d1);
      final dialogScope = FocusScope.of(d1);
      final dialogRoot = registry.rootOf(dialogRoute);
      expect(registry.rootWithScope(dialogScope), same(dialogRoot));
      final pageRoute = ModalRoute.of(page);

      // The stop updates to its new node before it hears of its new route.
      moved.value = true;
      await tester.pump();
      expect(registry.rootOf(dialogRoute), same(dialogRoot));
      expect(dialogRoot!.stopWithId('roamer')?.node, same(second));
      expect(registry.rootWithScope(dialogScope), same(dialogRoot));
      expect(registry.rootOf(pageRoute), isNull);
    },
  );

  testWidgets('a stop lets go of an engine that is taken away from above it', (
    tester,
  ) async {
    final kept = GlobalKey();
    final withEngine = ValueNotifier<bool>(true);
    addTearDown(withEngine.dispose);
    const column = Column(
      children: [
        TestStop('a', autofocus: true, size: Size(100, 40)),
        TestStop('b', size: Size(100, 40)),
      ],
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder<bool>(
          valueListenable: withEngine,
          builder: (_, on, _) => on
              ? FocusEngine(
                  child: KeyedSubtree(key: kept, child: column),
                )
              : KeyedSubtree(key: kept, child: column),
        ),
      ),
    );
    await tester.pump();
    final registry = focusRegistryOf(
      tester.element(find.byKey(TestStop.boxKey('a'))),
    )!;
    expect(_ids(registry.rootOf(null)), ['a', 'b']);
    withEngine.value = false;
    await tester.pump();
    expect(registry.rootOf(null), isNull, reason: 'both let go of the old one');
    expect(
      focusRegistryOf(tester.element(find.byKey(TestStop.boxKey('a')))),
      isNull,
    );
    expect(
      FocusStop.idOf(
        Focus.of(tester.element(find.byKey(TestStop.boxKey('b')))),
      ),
      'b',
      reason: 'with no engine, a stop keeps its id',
    );
  });

  testWidgets('below an engine, a route\'s root goes with its last stop', (
    tester,
  ) async {
    final show = ValueNotifier<bool>(true);
    addTearDown(show.dispose);
    await pumpNf(
      tester,
      ValueListenableBuilder<bool>(
        key: const ValueKey('page'),
        valueListenable: show,
        builder: (_, shown, _) =>
            shown ? const TestStop('only') : const SizedBox(),
      ),
      preset: FormFactorPreset.tv,
    );
    final page = tester.element(find.byKey(const ValueKey('page')));
    final registry = focusRegistryOf(page)!;
    final route = ModalRoute.of(page);
    final scope = FocusScope.of(page);
    final root = registry.rootOf(route);
    expect(_ids(root), ['only']);
    expect(registry.rootWithScope(scope), same(root));
    show.value = false;
    await tester.pump();
    expect(registry.rootOf(route), isNull);
    expect(registry.rootWithScope(scope), isNull);
    show.value = true;
    await tester.pump();
    expect(_ids(registry.rootOf(route)), ['only']);
    expect(registry.rootOf(route), isNot(same(root)));
  });
}

/// The root of the route that the test stop [id] is in.
RouteRoot? _rootOf(WidgetTester tester, String id) {
  final context = tester.element(find.byKey(TestStop.boxKey(id)));
  return focusRegistryOf(context)!.rootOf(ModalRoute.of(context));
}

/// The ids of [root]'s stops, in the order they registered.
List<String> _ids(RouteRoot? root) => [
  for (final stop in root?.stops ?? const <StopEntry>[]) stop.id,
];
