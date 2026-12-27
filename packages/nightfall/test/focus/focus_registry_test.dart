import 'dart:async';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEntry, FocusGroup, FocusGroupKind, FocusStop;
import 'package:nightfall/src/focus/focus_engine.dart' show focusRegistryOf;
import 'package:nightfall/src/focus/focus_registry.dart';
import 'package:sky_test/sky_test.dart';

void main() {
  testWidgets(
    'a press measures a box once, and the next press measures it again',
    (tester) async {
      final top = ValueNotifier<double>(0);
      addTearDown(top.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<double>(
          valueListenable: top,
          builder: (_, t, _) => Padding(
            padding: EdgeInsets.only(top: t),
            child: const Align(
              alignment: Alignment.topLeft,
              child: TestStop('a', size: Size(100, 40)),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('a')));
      final registry = focusRegistryOf(context)!;
      final stop = registry.rootOf(ModalRoute.of(context))!.stopWithId('a')!;

      registry.beginPress();
      expect(registry.visited, 0);
      expect(registry.boxOf(stop), const Rect.fromLTWH(0, 0, 100, 40));
      top.value = 30;
      await tester.pump();
      expect(
        registry.boxOf(stop),
        const Rect.fromLTWH(0, 0, 100, 40),
        reason: 'measured once for the press',
      );
      expect(registry.visited, 1);

      registry.beginPress();
      expect(registry.visited, 0);
      expect(registry.boxOf(stop), const Rect.fromLTWH(0, 30, 100, 40));
      expect(registry.visited, 1);
    },
  );

  testWidgets(
    'a stop with no laid-out control gives no box, and is not counted',
    (tester) async {
      final (:page, dialog: _) = await _twoRoutes(tester);
      final registry = FocusRegistry();
      final node = FocusNode();
      addTearDown(node.dispose);
      registry.register(
        node: node,
        id: 'x',
        route: ModalRoute.of(page),
        context: page,
        holder: Object(),
      );
      registry.beginPress();
      expect(registry.boxOf(registry.stopOf(node)!), isNull);
      expect(registry.visited, 0);
    },
  );

  testWidgets(
    'a node registered again for another route moves to that root, under its new id',
    (tester) async {
      final (:page, :dialog) = await _twoRoutes(tester);
      final registry = FocusRegistry();
      final node = FocusNode();
      addTearDown(node.dispose);
      final holder = Object();
      registry.register(
        node: node,
        id: 'x',
        route: ModalRoute.of(page),
        context: page,
        holder: holder,
      );
      final stop = registry.stopOf(node)!;
      registry.register(
        node: node,
        id: 'y',
        route: ModalRoute.of(dialog),
        context: dialog,
        holder: holder,
      );
      final dialogRoot = registry.rootOf(ModalRoute.of(dialog));
      expect(registry.stopOf(node), same(stop));
      expect(stop.root, same(dialogRoot));
      expect([for (final s in dialogRoot!.stops) s.id], ['y']);
      expect(dialogRoot.stopWithId('y'), same(stop));
      expect(
        registry.rootOf(ModalRoute.of(page)),
        isNull,
        reason: 'the page\'s root went with its only stop',
      );
    },
  );

  test('a press timed before the last, as when the system clock is set back, starts a new run', () {
    final registry = FocusRegistry();
    final noon = DateTime(2026, 10, 28, 12);
    void pressAt(DateTime time) =>
        withClock(Clock.fixed(time), registry.beginPress);
    pressAt(noon);
    expect(registry.pressRepeating, isFalse);
    pressAt(noon.add(const Duration(milliseconds: 100)));
    expect(registry.pressRepeating, isTrue);
    pressAt(noon);
    expect(registry.pressRepeating, isFalse);
  });

  testWidgets(
    'the stops in no route share one root, which goes with the last of them',
    (tester) async {
      await tester.pumpWidget(const SizedBox(key: ValueKey('bare')));
      final context = tester.element(find.byKey(const ValueKey('bare')));
      final registry = FocusRegistry();
      final a = FocusNode(), b = FocusNode();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final holder = Object();
      for (final (node, id) in [(a, 'a'), (b, 'b')]) {
        registry.register(
          node: node,
          id: id,
          route: null,
          context: context,
          holder: holder,
        );
      }
      final root = registry.rootOf(null)!;
      expect([for (final s in root.stops) s.id], ['a', 'b']);
      expect(root.route, isNull);
      expect(root.scope, isNull);
      registry.release(a, holder);
      expect(registry.rootOf(null), same(root));
      registry.release(b, holder);
      expect(registry.rootOf(null), isNull);
    },
  );

  testWidgets(
    'a root made from a context in another route never takes that route\'s scope index',
    (tester) async {
      final (:page, :dialog) = await _twoRoutes(tester);
      final registry = FocusRegistry();
      final inDialog = FocusNode(), strayed = FocusNode();
      addTearDown(inDialog.dispose);
      addTearDown(strayed.dispose);
      final holder = Object();
      registry.register(
        node: inDialog,
        id: 'd',
        route: ModalRoute.of(dialog),
        context: dialog,
        holder: holder,
      );
      final dialogScope = FocusScope.of(dialog);
      final dialogRoot = registry.rootOf(ModalRoute.of(dialog));
      expect(registry.rootWithScope(dialogScope), same(dialogRoot));

      // A stop that has just been moved into the dialog names the page's route
      // until it hears of its new one, so the page's root is made from a
      // context in the dialog.
      registry.register(
        node: strayed,
        id: 's',
        route: ModalRoute.of(page),
        context: dialog,
        holder: holder,
      );
      expect(registry.rootWithScope(dialogScope), same(dialogRoot));
      registry.release(strayed, holder);
      expect(registry.rootOf(ModalRoute.of(page)), isNull);
      expect(registry.rootWithScope(dialogScope), same(dialogRoot));
    },
  );

  testWidgets(
    'a stop moved onto a node another stop holds takes that registration over, and lets its own go',
    (tester) async {
      final (:page, dialog: _) = await _twoRoutes(tester);
      final route = ModalRoute.of(page);
      final registry = FocusRegistry();
      final own = FocusNode(), taken = FocusNode();
      addTearDown(own.dispose);
      addTearDown(taken.dispose);
      final mover = Object(), other = Object();
      registry.register(
        node: own,
        id: 'm',
        route: route,
        context: page,
        holder: mover,
      );
      registry.register(
        node: taken,
        id: 'o',
        route: route,
        context: page,
        holder: other,
      );
      final takenEntry = registry.stopOf(taken);
      registry.rekey(
        from: own,
        to: taken,
        id: 'm',
        route: route,
        context: page,
        holder: mover,
      );
      expect(registry.stopOf(own), isNull);
      expect(registry.stopOf(taken), same(takenEntry));
      expect([for (final s in registry.rootOf(route)!.stops) s.id], ['m']);
      // The other stop, disposed later, leaves it to the mover.
      registry.release(taken, other);
      expect(registry.stopOf(taken)?.id, 'm');
      registry.release(taken, mover);
      expect(registry.rootOf(route), isNull);
    },
  );

  testWidgets('only the stop that holds a registration can release it', (
    tester,
  ) async {
    final (:page, dialog: _) = await _twoRoutes(tester);
    final route = ModalRoute.of(page);
    final registry = FocusRegistry();
    final node = FocusNode();
    addTearDown(node.dispose);
    final old = Object(), replacement = Object();
    registry.register(
      node: node,
      id: 'x',
      route: route,
      context: page,
      holder: old,
    );
    registry.register(
      node: node,
      id: 'x',
      route: route,
      context: page,
      holder: replacement,
    );
    registry.release(node, old);
    expect(registry.stopOf(node)?.id, 'x');
    expect(registry.rootOf(route)!.stopWithId('x'), isNotNull);
    registry.release(node, replacement);
    expect(registry.stopOf(node), isNull);
    expect(registry.rootOf(route), isNull);
  });

  // rekey's fallback (Ruling 3B-28; 1D's d9).

  testWidgets(
    'rekey\'s fallback registers the new node before it releases the old, so the route\'s root is the same object before and after',
    (tester) async {
      // The case where the order matters: the new node is registered already,
      // in the dialog's root, and the old one is alone in the page's. Let go
      // of first, the old node would take the page's root with it, and the
      // new one would make the root again.
      final (:page, :dialog) = await _twoRoutes(tester);
      final pageRoute = ModalRoute.of(page);
      final dialogRoute = ModalRoute.of(dialog);
      final registry = FocusRegistry();
      final from = FocusNode(), to = FocusNode();
      addTearDown(from.dispose);
      addTearDown(to.dispose);
      final mover = Object(), other = Object();
      registry.register(
        node: from,
        id: 'm',
        route: pageRoute,
        context: page,
        holder: mover,
      );
      registry.register(
        node: to,
        id: 'o',
        route: dialogRoute,
        context: dialog,
        holder: other,
      );
      final pageRoot = registry.rootOf(pageRoute)!;
      final pageScope = FocusScope.of(page);
      expect(registry.rootWithScope(pageScope), same(pageRoot));
      final moved = registry.stopOf(to)!;

      registry.rekey(
        from: from,
        to: to,
        id: 'm',
        route: pageRoute,
        context: page,
        holder: mover,
      );
      expect(registry.rootOf(pageRoute), same(pageRoot));
      expect(registry.rootWithScope(pageScope), same(pageRoot));
      expect(registry.rootWithKey(pageRoot.key), same(pageRoot));
      expect(registry.stopOf(from), isNull);
      expect(registry.stopOf(to), same(moved));
      expect(moved.root, same(pageRoot));
      expect(moved.container, same(pageRoot));
      expect([for (final s in pageRoot.stops) s.id], ['m']);
      expect(pageRoot.stopWithId('m'), same(moved));
      expect(
        registry.rootOf(dialogRoute),
        isNull,
        reason: 'the dialog\'s root went with its only stop',
      );
      // The mover holds it now: its release takes the page's root away.
      registry.release(to, mover);
      expect(registry.rootOf(pageRoute), isNull);
    },
  );

  testWidgets(
    'rekey with no stop for the old node registers the new one in its route\'s root',
    (tester) async {
      final (:page, dialog: _) = await _twoRoutes(tester);
      final route = ModalRoute.of(page);
      final registry = FocusRegistry();
      final from = FocusNode(), to = FocusNode(), there = FocusNode();
      addTearDown(from.dispose);
      addTearDown(to.dispose);
      addTearDown(there.dispose);
      registry.register(
        node: there,
        id: 'a',
        route: route,
        context: page,
        holder: Object(),
      );
      final holder = Object();
      registry.rekey(
        from: from,
        to: to,
        id: 'b',
        route: route,
        context: page,
        holder: holder,
      );
      final root = registry.rootOf(route)!;
      final stop = registry.stopOf(to);
      expect(stop, isNotNull);
      expect(stop!.id, 'b');
      expect(stop.root, same(root));
      expect(root.stopWithId('b'), same(stop));
      expect([for (final s in root.stops) s.id], ['a', 'b']);
      expect(registry.stopOf(from), isNull);
      // The registration is the holder's.
      registry.release(to, holder);
      expect(registry.stopOf(to), isNull);
      expect([for (final s in root.stops) s.id], ['a']);
    },
  );

  testWidgets(
    'rekey when another holder holds the old node leaves that holder\'s stop and registers the new one',
    (tester) async {
      final (:page, dialog: _) = await _twoRoutes(tester);
      final route = ModalRoute.of(page);
      final registry = FocusRegistry();
      final from = FocusNode(), to = FocusNode();
      addTearDown(from.dispose);
      addTearDown(to.dispose);
      final mover = Object(), other = Object();
      registry.register(
        node: from,
        id: 'o',
        route: route,
        context: page,
        holder: other,
      );
      final held = registry.stopOf(from)!;
      registry.rekey(
        from: from,
        to: to,
        id: 'm',
        route: route,
        context: page,
        holder: mover,
      );
      expect(registry.stopOf(from), same(held));
      expect(held.id, 'o');
      expect(held.node, same(from));
      final stop = registry.stopOf(to)!;
      expect(stop, isNot(same(held)));
      expect(stop.id, 'm');
      final root = registry.rootOf(route)!;
      expect([for (final s in root.stops) s.id], ['o', 'm']);
      expect(root.stopWithId('o'), same(held));
      // Each stays its own holder's.
      registry.release(from, mover);
      expect(registry.stopOf(from), same(held));
      registry.release(to, mover);
      expect(registry.stopOf(to), isNull);
      expect([for (final s in root.stops) s.id], ['o']);
    },
  );

  testWidgets(
    'RR-1: a stop moved by its GlobalKey from a dialog\'s route to the page\'s, with a new node, keeps its id in the page\'s root',
    (tester) async {
      // The other order of the move that 1D Ruling 24 fixed: the page has no
      // stop of its own, so the move makes the page's root, and the dialog's
      // root goes with its only stop.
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
          builder: (_, isMoved, _) => Column(
            key: const ValueKey('page'),
            mainAxisSize: MainAxisSize.min,
            children: [if (isMoved) roamer(second)],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final page = tester.element(find.byKey(const ValueKey('page')));
      unawaited(
        Navigator.of(page).push(
          RawDialogRoute<void>(
            pageBuilder: (_, _, _) => Center(
              child: ValueListenableBuilder<bool>(
                valueListenable: moved,
                builder: (_, isMoved, _) =>
                    isMoved ? const SizedBox() : roamer(first),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final registry = focusRegistryOf(page)!;
      final pageRoute = ModalRoute.of(page);
      final pageScope = FocusScope.of(page);
      final dialogRoute = ModalRoute.of(tester.element(find.byKey(roamerKey)));
      final entry = registry.stopOf(first)!;
      expect(entry.root, same(registry.rootOf(dialogRoute)));
      expect(registry.rootOf(pageRoute), isNull);

      // The stop updates to its new node before it hears of its new route.
      moved.value = true;
      await tester.pump();
      final pageRoot = registry.rootOf(pageRoute);
      expect(pageRoot, isNotNull);
      expect(pageRoot!.stopWithId('roamer'), same(entry));
      expect([for (final s in pageRoot.stops) s.id], ['roamer']);
      expect(entry.node, same(second));
      expect(registry.stopOf(second), same(entry));
      expect(registry.stopOf(first), isNull);
      expect(registry.rootWithScope(pageScope), same(pageRoot));
      expect(registry.rootOf(dialogRoute), isNull);
    },
  );

  // Groups (1D-9).

  testWidgets(
    'a root lives while it has a group, with no stop or after its last one goes',
    (tester) async {
      final group = ValueNotifier<bool>(true);
      final stop = ValueNotifier<bool>(false);
      addTearDown(group.dispose);
      addTearDown(stop.dispose);
      await pumpNf(
        tester,
        ListenableBuilder(
          key: const ValueKey('page'),
          listenable: Listenable.merge([group, stop]),
          builder: (_, _) => group.value
              ? FocusGroup(
                  id: 'g',
                  kind: FocusGroupKind.list,
                  child: stop.value
                      ? const TestStop('s', size: Size(100, 40))
                      : const SizedBox(),
                )
              : const SizedBox(),
        ),
        preset: FormFactorPreset.tv,
      );
      final page = tester.element(find.byKey(const ValueKey('page')));
      final registry = focusRegistryOf(page)!;
      final route = ModalRoute.of(page);
      final scope = FocusScope.of(page);
      final root = registry.rootOf(route);
      expect(root, isNotNull);
      expect(root!.stops, isEmpty);
      expect(root.groupWithId('g'), isNotNull);
      expect(registry.rootWithScope(scope), same(root));
      expect(registry.rootWithKey(root.key), same(root));

      stop.value = true;
      await tester.pump();
      expect(_childIds(root.groupWithId('g')!), ['s']);
      stop.value = false;
      await tester.pump();
      expect(registry.rootOf(route), same(root), reason: 'the group remains');

      group.value = false;
      await tester.pump();
      expect(registry.rootOf(route), isNull);
      expect(registry.rootWithScope(scope), isNull);
      expect(registry.rootWithKey(root.key), isNull);
    },
  );

  testWidgets(
    'children keep their order: those with an order by it, then the rest in the order they registered',
    (tester) async {
      await pumpNf(
        tester,
        const Column(
          children: [
            TestStop('u', size: Size(100, 20)),
            FocusGroup(
              id: 'g',
              kind: FocusGroupKind.row,
              order: 1,
              child: Row(
                children: [
                  TestStop('g1', order: 1, size: Size(40, 20)),
                  TestStop('g0', order: 0, size: Size(40, 20)),
                ],
              ),
            ),
            TestStop('s0', order: 0, size: Size(100, 20)),
            TestStop('v', size: Size(100, 20)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final root = _rootOf(tester, 'u')!;
      expect(_childIds(root), ['s0', 'g', 'u', 'v']);
      expect(_childIds(root.groupWithId('g')!), ['g0', 'g1']);
      // The stops of the route, in the order they registered.
      expect([for (final s in root.stops) s.id], ['u', 'g1', 'g0', 's0', 'v']);
    },
  );

  testWidgets(
    'a group given another order moves among its siblings, and one given another id is indexed under it',
    (tester) async {
      final second = ValueNotifier<({String id, int order})>((
        id: 'b',
        order: 1,
      ));
      addTearDown(second.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<({String id, int order})>(
          valueListenable: second,
          builder: (_, b, _) => Column(
            children: [
              const FocusGroup(
                id: 'a',
                kind: FocusGroupKind.row,
                order: 0,
                child: TestStop('a0', size: Size(100, 40)),
              ),
              FocusGroup(
                id: b.id,
                kind: FocusGroupKind.row,
                order: b.order,
                child: const TestStop('b0', size: Size(100, 40)),
              ),
              const FocusGroup(
                id: 'c',
                kind: FocusGroupKind.row,
                order: 2,
                child: TestStop('c0', size: Size(100, 40)),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final root = _rootOf(tester, 'a0')!;
      final entry = root.groupWithId('b');
      expect(_childIds(root), ['a', 'b', 'c']);
      second.value = (id: 'b', order: 3);
      await tester.pump();
      expect(_childIds(root), ['a', 'c', 'b']);
      second.value = (id: 'B', order: 3);
      await tester.pump();
      expect(_childIds(root), ['a', 'c', 'B']);
      expect(root.groupWithId('b'), isNull);
      expect(root.groupWithId('B'), same(entry));
    },
  );

  testWidgets(
    'a group replaced under a new key takes its predecessor\'s place among its siblings',
    (tester) async {
      final key = ValueNotifier<Key>(const ValueKey('before'));
      addTearDown(key.dispose);
      await pumpNf(
        tester,
        Column(
          children: [
            const FocusGroup(
              id: 'g1',
              kind: FocusGroupKind.row,
              child: TestStop('s1', size: Size(100, 40)),
            ),
            ValueListenableBuilder<Key>(
              valueListenable: key,
              builder: (_, k, _) => FocusGroup(
                key: k,
                id: 'g2',
                kind: FocusGroupKind.row,
                child: const TestStop('s2', size: Size(100, 40)),
              ),
            ),
            const FocusGroup(
              id: 'g3',
              kind: FocusGroupKind.row,
              child: TestStop('s3', size: Size(100, 40)),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final root = _rootOf(tester, 's1')!;
      final before = root.groupWithId('g2');
      key.value = const ValueKey('after');
      await tester.pump();
      expect(_childIds(root), ['g1', 'g2', 'g3']);
      final after = root.groupWithId('g2')!;
      expect(after, isNot(same(before)));
      expect(_childIds(after), ['s2']);
      expect(
        after.firstChild,
        same(root.stopWithId('s2')),
        reason: 'the new group holds the new stop',
      );
    },
  );

  testWidgets(
    'a group moved into another route by a global key takes its stops with it',
    (tester) async {
      final roamer = GlobalKey();
      final moved = ValueNotifier<bool>(false);
      addTearDown(moved.dispose);
      Widget group() => FocusGroup(
        key: roamer,
        id: 'g',
        kind: FocusGroupKind.row,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TestStop('g0', order: 0, size: Size(40, 40)),
            TestStop('g1', order: 1, size: Size(40, 40)),
          ],
        ),
      );
      await pumpNf(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: moved,
          builder: (_, isMoved, _) =>
              Column(children: [const TestStop('a'), if (!isMoved) group()]),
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
                builder: (_, isMoved, _) =>
                    isMoved ? group() : const SizedBox(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final registry = focusRegistryOf(page)!;
      final pageRoot = registry.rootOf(ModalRoute.of(page))!;
      final entry = pageRoot.groupWithId('g')!;
      expect(_childIds(pageRoot), ['a', 'g']);

      moved.value = true;
      await tester.pump();
      final dialog = tester.element(find.byKey(TestStop.boxKey('g0')));
      final dialogRoot = registry.rootOf(ModalRoute.of(dialog))!;
      expect(dialogRoot, isNot(same(pageRoot)));
      expect(dialogRoot.groupWithId('g'), same(entry));
      expect(entry.root, same(dialogRoot));
      expect(_childIds(dialogRoot), ['g']);
      expect(_childIds(entry), ['g0', 'g1']);
      expect([for (final s in dialogRoot.stops) s.id], ['g0', 'g1']);
      expect(_childIds(pageRoot), ['a']);
      expect(pageRoot.groupWithId('g'), isNull);
      expect([for (final s in pageRoot.stops) s.id], ['a']);
    },
  );

  testWidgets(
    'a group released while members are still in it hands them to the group around it',
    (tester) async {
      final (:page, dialog: _) = await _twoRoutes(tester);
      final route = ModalRoute.of(page);
      final registry = FocusRegistry();
      GroupEntry group(String id) => GroupEntry(
        id: id,
        kind: FocusGroupKind.row,
        entry: FocusEntry.remembered,
        order: null,
        onEdge: null,
        selectedStopId: null,
        reveal: null,
        bandReveal: null,
      );
      final outer = group('outer'), inner = group('inner');
      registry.registerGroup(outer, route: route, context: page, parent: null);
      registry.registerGroup(inner, route: route, context: page, parent: outer);
      final node = FocusNode();
      addTearDown(node.dispose);
      final holder = Object();
      registry.register(
        node: node,
        id: 's',
        route: route,
        context: page,
        holder: holder,
        group: inner,
      );
      final stop = registry.stopOf(node)!;
      expect(stop.container, same(inner));
      registry.releaseGroup(inner);
      expect(stop.container, same(outer));
      expect(stop.group, same(outer));
      expect(_childIds(outer), ['s']);
      expect(registry.rootOf(route)!.groupWithId('inner'), isNull);
      registry.releaseGroup(outer);
      expect(stop.container, same(registry.rootOf(route)));
      expect(stop.group, isNull);
      registry.release(node, holder);
      expect(registry.rootOf(route), isNull);
    },
  );

  // A gone member's index (Ruling 3B-29; 1D's d15).

  testWidgets(
    'a gone unordered group, under a parent rebuilt under its id in the same frame, is placed at its index among the new unordered children',
    (tester) async {
      // Three hand-built groups with no order, under a parent rebuilt under a
      // new key with new keys and ids for its children, so no group takes the
      // gone one's id and every new child takes its place after every old
      // one. The old children leave their parent first to last, as Flutter
      // unmounts a subtree, so the middle one leaves after the first.
      final generation = ValueNotifier<int>(0);
      addTearDown(generation.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<int>(
          valueListenable: generation,
          builder: (_, g, _) => FocusGroup(
            key: ValueKey('parent$g'),
            id: 'parent',
            kind: FocusGroupKind.list,
            child: _threeGroups(g),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('s0-1')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final before = root.groupWithId('parent')!;
      final middle = root.groupWithId('g0-1')!;
      expect(_childIds(before), ['g0-0', 'g0-1', 'g0-2']);
      expect(focusedStopId(), 's0-1');

      generation.value = 1;
      await tester.pump();
      final parent = root.groupWithId('parent')!;
      expect(parent, isNot(same(before)));
      expect(_childIds(parent), ['g1-0', 'g1-1', 'g1-2']);
      expect(registry.placeOf(parent, middle), same(root.groupWithId('g1-1')));
      // So the recovery, which places the gone group there, lands on it.
      expect(focusedStopId(), 's1-1');
    },
  );

  testWidgets(
    'a gone unordered group, under a parent that stays, is placed at its index among the new unordered children',
    (tester) async {
      // Beyond the brief: the parent keeps its element, and only its children
      // are rebuilt, with new keys and ids. Flutter unmounts the old children
      // last to first, so the middle one leaves while the first is still
      // there.
      final generation = ValueNotifier<int>(0);
      addTearDown(generation.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<int>(
          valueListenable: generation,
          builder: (_, g, _) => FocusGroup(
            key: const ValueKey('parent'),
            id: 'parent',
            kind: FocusGroupKind.list,
            child: _threeGroups(g),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('s0-1')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final parent = root.groupWithId('parent')!;
      final middle = root.groupWithId('g0-1')!;
      expect(focusedStopId(), 's0-1');

      generation.value = 1;
      await tester.pump();
      expect(root.groupWithId('parent'), same(parent));
      expect(_childIds(parent), ['g1-0', 'g1-1', 'g1-2']);
      expect(registry.placeOf(parent, middle), same(root.groupWithId('g1-1')));
      expect(focusedStopId(), 's1-1');
    },
  );

  testWidgets(
    'a gone unordered stop, in a group rebuilt under its id in the same frame, is placed at its index among the new stops',
    (tester) async {
      // Beyond the brief: 1D-12's concern 3 as it was first put. A group of
      // rows with no order is rebuilt under a new key in the frame that drops
      // the focused row: the new rows take their places after every old one,
      // and none takes r1's id.
      final generation = ValueNotifier<int>(0);
      addTearDown(generation.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<int>(
          valueListenable: generation,
          builder: (_, g, _) => FocusGroup(
            key: ValueKey('list$g'),
            id: 'list',
            kind: FocusGroupKind.list,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in g == 0 ? ['r0', 'r1', 'r2'] : ['r0', 'r2'])
                  TestStop(
                    id,
                    autofocus: g == 0 && id == 'r1',
                    size: const Size(100, 40),
                  ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('r1')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final r1 = root.stopWithId('r1')!;
      expect(focusedStopId(), 'r1');

      generation.value = 1;
      await tester.pump();
      final list = root.groupWithId('list')!;
      expect(_childIds(list), ['r0', 'r2']);
      expect(registry.placeOf(list, r1), same(root.stopWithId('r2')));
      expect(focusedStopId(), 'r2');
    },
  );

  testWidgets(
    'a gone unordered group is placed by its index only when every unordered sibling took its place after it, and the index is clamped to the last',
    (tester) async {
      // Beyond the brief: the two limits of Ruling 3B-29, under a parent that
      // stays, its children keyed by their ids. Focus is in the group that
      // goes, as the loss the recovery places names it.
      for (final (before, after, gone, place) in const [
        // A sibling before it stays: the next one by the places, not the one
        // at its index.
        (['a', 'b', 'c', 'd'], ['a', 'c', 'd'], 'b', 'c'),
        // A sibling before it stays, and those after it are new: still the
        // next one by the places.
        (['a', 'b', 'c', 'd'], ['a', 'x', 'y'], 'b', 'x'),
        // Every child new, and fewer of them than its index: the last.
        (['x0', 'x1', 'x2'], ['y0', 'y1'], 'x2', 'y1'),
      ]) {
        final ids = ValueNotifier<List<String>>(before);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          ValueListenableBuilder<List<String>>(
            valueListenable: ids,
            builder: (_, children, _) => FocusGroup(
              key: const ValueKey('parent'),
              id: 'parent',
              kind: FocusGroupKind.list,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final id in children)
                    FocusGroup(
                      key: ValueKey(id),
                      id: id,
                      kind: FocusGroupKind.row,
                      child: TestStop(
                        '$id.s',
                        autofocus: id == gone,
                        size: const Size(100, 40),
                      ),
                    ),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(
          find.byKey(TestStop.boxKey('${before.first}.s')),
        );
        final registry = focusRegistryOf(context)!;
        final root = registry.rootOf(ModalRoute.of(context))!;
        final parent = root.groupWithId('parent')!;
        final member = root.groupWithId(gone)!;
        expect(focusedStopId(), '$gone.s');
        ids.value = after;
        await tester.pump();
        expect(_childIds(parent), after, reason: '$before to $after');
        expect(
          registry.placeOf(parent, member),
          same(root.groupWithId(place)),
          reason: '$before to $after',
        );
        expect(focusedStopId(), '$place.s', reason: '$before to $after');
      }
    },
  );

  testWidgets(
    'a gone unordered group whose next sibling stays is placed at that sibling, though the one before it went in the same frame',
    (tester) async {
      // Ruling 3B-36 (I1). b and a go together and c and d stay: nothing new
      // took b's place, so c, which was there before the frame, is its place,
      // not the child at b's index.
      final ids = ValueNotifier<List<String>>(['a', 'b', 'c', 'd']);
      addTearDown(ids.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<List<String>>(
          valueListenable: ids,
          builder: (_, children, _) => _keyedGroups(children, focused: 'b'),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('a.s')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final parent = root.groupWithId('parent')!;
      final b = root.groupWithId('b')!;
      expect(focusedStopId(), 'b.s');

      ids.value = ['c', 'd'];
      await tester.pump();
      expect(_childIds(parent), ['c', 'd']);
      expect(registry.placeOf(parent, b), same(root.groupWithId('c')));
      expect(focusedStopId(), 'c.s');
    },
  );

  testWidgets(
    'a gone unordered group is placed at a sibling that took its place in an earlier frame and stays',
    (tester) async {
      // Beyond the review (Ruling 3B-36): c and d come a frame after a and b,
      // and stay when a and b go. They were there before the frame b left in,
      // so c is its place. The place counter is brought up to date after every
      // frame that places a member with no order, not after the first alone.
      final ids = ValueNotifier<List<String>>(['a', 'b']);
      addTearDown(ids.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<List<String>>(
          valueListenable: ids,
          builder: (_, children, _) => _keyedGroups(children, focused: 'b'),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('a.s')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final parent = root.groupWithId('parent')!;
      final b = root.groupWithId('b')!;
      expect(focusedStopId(), 'b.s');

      ids.value = ['a', 'b', 'c', 'd'];
      await tester.pump();
      expect(focusedStopId(), 'b.s');

      ids.value = ['c', 'd'];
      await tester.pump();
      expect(_childIds(parent), ['c', 'd']);
      expect(registry.placeOf(parent, b), same(root.groupWithId('c')));
      expect(focusedStopId(), 'c.s');
    },
  );

  testWidgets(
    'a gone unordered stop whose next stop stays is placed at that stop, though the one before it went in the same frame',
    (tester) async {
      // Ruling 3B-36 (I1), for the rows of a list group that stays.
      final ids = ValueNotifier<List<String>>(['a', 'b', 'c', 'd']);
      addTearDown(ids.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<List<String>>(
          valueListenable: ids,
          builder: (_, children, _) => FocusGroup(
            key: const ValueKey('list'),
            id: 'list',
            kind: FocusGroupKind.list,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in children)
                  TestStop(
                    id,
                    key: ValueKey(id),
                    autofocus: id == 'b',
                    size: const Size(100, 40),
                  ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('a')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final list = root.groupWithId('list')!;
      final b = root.stopWithId('b')!;
      expect(focusedStopId(), 'b');

      ids.value = ['c', 'd'];
      await tester.pump();
      expect(_childIds(list), ['c', 'd']);
      expect(registry.placeOf(list, b), same(root.stopWithId('c')));
      expect(focusedStopId(), 'c');
    },
  );

  testWidgets(
    'a gone unordered group\'s index counts no sibling that left in an earlier frame',
    (tester) async {
      // Ruling 3B-36 (M1). a goes in one frame while c keeps focus, and every
      // child is replaced in the next. c's index is 1, for b alone: the notes
      // of a's frame are gone with it.
      final ids = ValueNotifier<List<String>>(['a', 'b', 'c', 'd']);
      addTearDown(ids.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<List<String>>(
          valueListenable: ids,
          builder: (_, children, _) => _keyedGroups(children, focused: 'c'),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('a.s')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final parent = root.groupWithId('parent')!;
      final c = root.groupWithId('c')!;
      expect(focusedStopId(), 'c.s');

      ids.value = ['b', 'c', 'd'];
      await tester.pump();
      expect(focusedStopId(), 'c.s');

      ids.value = ['x', 'y', 'z'];
      await tester.pump();
      expect(_childIds(parent), ['x', 'y', 'z']);
      expect(registry.placeOf(parent, c), same(root.groupWithId('y')));
      expect(focusedStopId(), 'y.s');
    },
  );

  testWidgets(
    'a gone unordered group among ordered siblings is placed by its index among the unordered ones',
    (tester) async {
      // Ruling 3B-36 (M2). Two rows with an order, then three hand-built
      // groups with none, all three replaced with focus in the middle one.
      // Children with an order come first, and the index counts only those
      // with none, from the first of them.
      final generation = ValueNotifier<int>(0);
      addTearDown(generation.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<int>(
          valueListenable: generation,
          builder: (_, g, _) => FocusGroup(
            key: const ValueKey('parent'),
            id: 'parent',
            kind: FocusGroupKind.list,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 2; i++)
                  FocusGroup(
                    key: ValueKey('o$i'),
                    id: 'o$i',
                    kind: FocusGroupKind.row,
                    order: i,
                    child: TestStop('o$i.s', size: const Size(100, 40)),
                  ),
                for (var i = 0; i < 3; i++)
                  FocusGroup(
                    key: ValueKey('u$g-$i'),
                    id: 'u$g-$i',
                    kind: FocusGroupKind.row,
                    child: TestStop(
                      'u$g-$i.s',
                      autofocus: g == 0 && i == 1,
                      size: const Size(100, 40),
                    ),
                  ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byKey(TestStop.boxKey('o0.s')));
      final registry = focusRegistryOf(context)!;
      final root = registry.rootOf(ModalRoute.of(context))!;
      final parent = root.groupWithId('parent')!;
      final middle = root.groupWithId('u0-1')!;
      expect(focusedStopId(), 'u0-1.s');

      generation.value = 1;
      await tester.pump();
      expect(_childIds(parent), ['o0', 'o1', 'u1-0', 'u1-1', 'u1-2']);
      expect(registry.placeOf(parent, middle), same(root.groupWithId('u1-1')));
      expect(focusedStopId(), 'u1-1.s');
    },
  );

  // The 3B-2 re-review's N1 (probe P5; Ruling 3B-40): the survivor check's
  // boundary. The place counter is the last place taken as the frame began,
  // so a survivor that took exactly that place was there before the frame
  // and counts (`first._placed <= member._survivorsTo`): read as new (`<`),
  // the gone stop would be placed at its index, on the new stop.
  testWidgets(
    'a gone unordered stop is placed at the survivor that took the last place before its frame, not at the stop new in the frame',
    (tester) async {
      final (:page, dialog: _) = await _twoRoutes(tester);
      final route = ModalRoute.of(page);
      final registry = FocusRegistry();
      final a = FocusNode(), b = FocusNode(), c = FocusNode(), x = FocusNode();
      for (final node in [a, b, c, x]) {
        addTearDown(node.dispose);
      }
      final holder = Object();
      // a, b and c with no order, c placed last of all.
      for (final (node, id) in [(a, 'a'), (b, 'b'), (c, 'c')]) {
        registry.register(
          node: node,
          id: id,
          route: route,
          context: page,
          holder: holder,
        );
      }
      // A frame, as the app's registrations always have, which brings the
      // counter up to c's place: the test binding draws one only when a frame
      // is scheduled, and the counter's post-frame callback schedules none.
      tester.binding.scheduleFrame();
      await tester.pump();
      final root = registry.rootOf(route)!;
      registry.watchFocus(b);
      final gone = registry.stopOf(b)!;
      // In one frame a and b go, and x comes after c.
      registry
        ..release(a, holder)
        ..release(b, holder)
        ..register(
          node: x,
          id: 'x',
          route: route,
          context: page,
          holder: holder,
        );
      expect(_childIds(root), ['c', 'x']);
      expect(registry.placeOf(root, gone)?.id, 'c');
      await tester.pump();
    },
  );

  testWidgets(
    'a root is found by its route\'s key while it lives: the page key, else the route',
    (tester) async {
      await pumpNf(
        tester,
        Navigator(
          pages: const [
            MaterialPage<void>(
              key: ValueKey('/a'),
              child: TestStop('a', size: Size(100, 40)),
            ),
          ],
          onDidRemovePage: (_) {},
        ),
        preset: FormFactorPreset.tv,
      );
      final a = tester.element(find.byKey(TestStop.boxKey('a')));
      final registry = focusRegistryOf(a)!;
      final pageRoot = registry.rootOf(ModalRoute.of(a))!;
      expect(pageRoot.key, const ValueKey('/a'));
      expect(registry.rootWithKey(const ValueKey('/a')), same(pageRoot));

      unawaited(
        Navigator.of(a).push(
          MaterialPageRoute<void>(
            builder: (_) => const TestStop('b', size: Size(100, 40)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final b = tester.element(find.byKey(TestStop.boxKey('b')));
      final route = ModalRoute.of(b)!;
      expect(registry.rootWithKey(route), same(registry.rootOf(route)));
      Navigator.of(b).pop();
      await tester.pumpAndSettle();
      expect(registry.rootWithKey(route), isNull);
      expect(registry.rootWithKey(const ValueKey('/a')), same(pageRoot));
    },
  );

  testWidgets(
    'boxes are measured in the space of their route\'s own focus scope',
    (tester) async {
      // A nested navigator, and so its route, starts 100 dp in and 50 down.
      await pumpNf(
        tester,
        Padding(
          padding: const EdgeInsets.only(left: 100, top: 50),
          child: Navigator(
            pages: const [
              MaterialPage<void>(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: FocusGroup(
                    id: 'row',
                    kind: FocusGroupKind.row,
                    child: Padding(
                      padding: EdgeInsets.only(left: 20),
                      child: TestStop('a', size: Size(80, 40)),
                    ),
                  ),
                ),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final a = tester.element(find.byKey(TestStop.boxKey('a')));
      expect(
        tester.getRect(find.byKey(TestStop.boxKey('a'))).topLeft,
        const Offset(120, 50),
      );
      final registry = focusRegistryOf(a)!;
      final root = registry.rootOf(ModalRoute.of(a))!;
      registry.beginPress();
      expect(
        registry.boxOf(root.stopWithId('a')!),
        const Rect.fromLTWH(20, 0, 80, 40),
      );
      expect(
        registry.boxOf(root.groupWithId('row')!),
        const Rect.fromLTWH(0, 0, 100, 40),
      );
      expect(registry.visited, 2);
    },
  );

  testWidgets(
    'a group around a sliver measures where the sliver paints, else what of it is laid out in the cache, and has no box beyond, in each scroll direction',
    (tester) async {
      // 1D Ruling 34. With 100 dp of cache and a spacer of 500 dp (900 across
      // the 960 dp of a horizontal view), a is painted in part, b is laid out
      // in the cache in part, and c is past the cache.
      Widget group(String id) => FocusGroup(
        id: id,
        kind: FocusGroupKind.panel,
        child: SliverToBoxAdapter(
          child: TestStop('${id}0', size: const Size(100, 100)),
        ),
      );
      for (final (axis, reverse, a, b) in const [
        (
          Axis.vertical,
          false,
          Rect.fromLTRB(0, 500, 960, 540),
          Rect.fromLTRB(0, 600, 960, 640),
        ),
        (
          Axis.vertical,
          true,
          Rect.fromLTRB(0, 0, 960, 40),
          Rect.fromLTRB(0, -100, 960, -60),
        ),
        (
          Axis.horizontal,
          false,
          Rect.fromLTRB(900, 0, 960, 540),
          Rect.fromLTRB(1000, 0, 1060, 540),
        ),
        (
          Axis.horizontal,
          true,
          Rect.fromLTRB(0, 0, 60, 540),
          Rect.fromLTRB(-100, 0, -40, 540),
        ),
      ]) {
        final why = '$axis${reverse ? ', reversed' : ''}';
        await pumpNf(
          tester,
          CustomScrollView(
            scrollDirection: axis,
            reverse: reverse,
            scrollCacheExtent: const ScrollCacheExtent.pixels(100),
            slivers: [
              SliverToBoxAdapter(
                child: axis == Axis.vertical
                    ? const SizedBox(height: 500)
                    : const SizedBox(width: 900),
              ),
              group('a'),
              group('b'),
              group('c'),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(find.byType(CustomScrollView));
        final registry = focusRegistryOf(context)!;
        final root = registry.rootOf(ModalRoute.of(context))!;
        registry.beginPress();
        expect(registry.boxOf(root.groupWithId('a')!), a, reason: why);
        expect(registry.boxOf(root.groupWithId('b')!), b, reason: why);
        expect(registry.boxOf(root.groupWithId('c')!), isNull, reason: why);
        expect(registry.visited, 2, reason: why);
      }
    },
  );

  testWidgets(
    'a group around a sliver before a scroll view\'s center, which grows the other way, is measured where it lies',
    (tester) async {
      // 1D Ruling 34, m1 of fix round 2. The center sliver starts at the top of
      // the view, so the two slivers before it lie above the view, growing
      // upward from it: near from -100 to 0 and far from -200 to -100. With
      // 100 dp of cache, near is laid out in it and far is past it; with 300,
      // both are laid out in it.
      Widget group(String id) => FocusGroup(
        id: id,
        kind: FocusGroupKind.panel,
        child: SliverToBoxAdapter(
          child: TestStop('${id}0', size: const Size(100, 100)),
        ),
      );
      for (final (cache, far) in const [
        (100.0, null),
        (300.0, Rect.fromLTRB(0, -200, 960, -100)),
      ]) {
        await pumpNf(
          tester,
          CustomScrollView(
            center: const ValueKey('center'),
            scrollCacheExtent: ScrollCacheExtent.pixels(cache),
            slivers: [
              group('far'),
              group('near'),
              const SliverToBoxAdapter(
                key: ValueKey('center'),
                child: SizedBox(height: 600),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(find.byType(CustomScrollView));
        final registry = focusRegistryOf(context)!;
        final root = registry.rootOf(ModalRoute.of(context))!;
        registry.beginPress();
        expect(
          registry.boxOf(root.groupWithId('near')!),
          const Rect.fromLTRB(0, -100, 960, 0),
          reason: '$cache dp of cache',
        );
        expect(
          registry.boxOf(root.groupWithId('far')!),
          far,
          reason: '$cache dp of cache',
        );
      }
    },
  );

  testWidgets(
    'a stop drawn in an overlay, outside its route\'s subtree, is measured in the same space',
    (tester) async {
      final portal = OverlayPortalController();
      await pumpNf(
        tester,
        Padding(
          padding: const EdgeInsets.only(left: 100, top: 50),
          child: Navigator(
            pages: [
              MaterialPage<void>(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: OverlayPortal(
                    controller: portal,
                    overlayChildBuilder: (_) => const Positioned(
                      left: 30,
                      top: 200,
                      child: TestStop('floating', size: Size(80, 40)),
                    ),
                    child: const TestStop(
                      'anchor',
                      autofocus: true,
                      size: Size(80, 40),
                    ),
                  ),
                ),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      portal.show();
      await tester.pump();
      final floating = tester.element(find.byKey(TestStop.boxKey('floating')));
      expect(
        tester.getRect(find.byKey(TestStop.boxKey('floating'))),
        const Rect.fromLTWH(130, 250, 80, 40),
      );
      final registry = focusRegistryOf(floating)!;
      final root = registry.rootOf(ModalRoute.of(floating))!;
      registry.beginPress();
      expect(
        registry.boxOf(root.stopWithId('floating')!),
        const Rect.fromLTWH(30, 200, 80, 40),
      );
      // And a press compares it with the stops drawn in the route.
      await press(tester, 'D');
      expectFocus('floating');
    },
  );
}

/// The ids of [parent]'s children, in their order.
List<String> _childIds(FocusContainer parent) => [
  for (final child in parent.children) child.id,
];

/// Row groups with no order under a list group `parent` that keeps its
/// element: each keyed and named by its id in [ids], and holding the stop
/// `<id>.s`. The stop of [focused] takes focus.
Widget _keyedGroups(List<String> ids, {required String focused}) => FocusGroup(
  key: const ValueKey('parent'),
  id: 'parent',
  kind: FocusGroupKind.list,
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final id in ids)
        FocusGroup(
          key: ValueKey(id),
          id: id,
          kind: FocusGroupKind.row,
          child: TestStop(
            '$id.s',
            autofocus: id == focused,
            size: const Size(100, 40),
          ),
        ),
    ],
  ),
);

/// Three row groups with no order, built by hand, keyed and named by
/// [generation] and their index: `g<generation>-<i>`, each holding the stop
/// `s<generation>-<i>`. The middle stop of generation 0 takes focus.
Widget _threeGroups(int generation) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 0; i < 3; i++)
      FocusGroup(
        key: ValueKey('g$generation-$i'),
        id: 'g$generation-$i',
        kind: FocusGroupKind.row,
        child: TestStop(
          's$generation-$i',
          autofocus: generation == 0 && i == 1,
          size: const Size(100, 40),
        ),
      ),
  ],
);

/// The root of the route that the test stop [id] is in.
RouteRoot? _rootOf(WidgetTester tester, String id) {
  final context = tester.element(find.byKey(TestStop.boxKey(id)));
  return focusRegistryOf(context)!.rootOf(ModalRoute.of(context));
}

/// Pumps a page with a dialog over it, and returns a context in each.
Future<({BuildContext page, BuildContext dialog})> _twoRoutes(
  WidgetTester tester,
) async {
  await pumpNf(
    tester,
    const SizedBox.expand(key: ValueKey('page')),
    preset: FormFactorPreset.tv,
  );
  final page = tester.element(find.byKey(const ValueKey('page')));
  unawaited(
    Navigator.of(page).push(
      RawDialogRoute<void>(
        pageBuilder: (_, _, _) =>
            const SizedBox(key: ValueKey('dialog'), width: 10, height: 10),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (
    page: page,
    dialog: tester.element(find.byKey(const ValueKey('dialog'))),
  );
}
