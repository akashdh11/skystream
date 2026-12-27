import 'dart:async' show unawaited;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

Widget _list(List<String> ids, {String? busy}) => InitialFocus(
  stopId: 'header',
  child: Column(
    children: [
      const TestStop('header', size: Size(40, 40)),
      FocusGroup(
        id: 'list',
        kind: FocusGroupKind.list,
        child: Column(
          children: [
            for (final (i, id) in ids.indexed)
              ExcludeFocus(
                excluding: id == busy,
                child: TestStop(
                  id,
                  key: ValueKey(id),
                  order: i,
                  size: const Size(200, 40),
                ),
              ),
          ],
        ),
      ),
    ],
  ),
);

void main() {
  testWidgets(
    'a removed row hands focus to the next, then the previous, then the screen',
    (tester) async {
      final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3']);
      addTearDown(ids.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<List<String>>(
          valueListenable: ids,
          builder: (_, v, _) => _list(v),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      await press(tester, 'DD');
      expectFocus('r2');
      ids.value = ['r1', 'r3'];
      await tester.pump();
      await tester.pump();
      expectFocus('r3');
      ids.value = ['r1'];
      await tester.pump();
      await tester.pump();
      expectFocus('r1');
      ids.value = [];
      await tester.pump();
      await tester.pump();
      expectFocus('header');
    },
  );
  testWidgets('a row that turns busy hands focus on as if it had gone', (
    tester,
  ) async {
    final busy = ValueNotifier<String?>(null);
    addTearDown(busy.dispose);
    await pumpNf(
      tester,
      ValueListenableBuilder<String?>(
        valueListenable: busy,
        builder: (_, b, _) => _list(const ['r1', 'r2'], busy: b),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    await press(tester, 'D');
    expectFocus('r1');
    busy.value = 'r1';
    await tester.pump();
    await tester.pump();
    expectFocus('r2');
  });
  testWidgets(
    'a route that goes away takes its focus with it and nothing is recovered there',
    (tester) async {
      final show = ValueNotifier<bool>(true);
      addTearDown(show.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: show,
          builder: (_, s, _) => Navigator(
            pages: [
              MaterialPage<void>(
                key: ValueKey(s),
                child: s ? _list(const ['r1']) : const SizedBox(),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      show.value = false;
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull);
    },
  );

  // Added: the timing of 1D Ruling 4, the reveal, the place a removed row
  // leaves, the route the recovery stays in, and each step of its order.

  group('when', () {
    testWidgets(
      'Flutter\'s own landing is replaced before the next frame (1D Ruling 4)',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3', 'r4']);
        final busy = ValueNotifier<String?>(null);
        addTearDown(ids.dispose);
        addTearDown(busy.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'header',
            child: Column(
              children: [
                const TestStop('header', size: Size(40, 40)),
                ValueListenableBuilder<List<String>>(
                  valueListenable: ids,
                  builder: (_, v, _) => ValueListenableBuilder<String?>(
                    valueListenable: busy,
                    builder: (_, b, _) => _rows(v, busy: b),
                  ),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'DDD');
        expectFocus('r3');
        // One frame: it drops r3, and the focus changes run right after it,
        // before any other frame. Flutter lands on r2 first.
        ids.value = ['r1', 'r2', 'r4'];
        await tester.pump();
        expectFocus('r4');
        // From the header to the last row, which turns busy: Flutter lands on
        // the header. There is no next row, so the previous one, not the
        // group's entry, which would be its first.
        await _focus(tester, 'header');
        await _focus(tester, 'r4');
        busy.value = 'r4';
        await tester.pump();
        expectFocus('r2');
      },
    );

    testWidgets('a key user off a TV is recovered too (1D Ruling 46)', (
      tester,
    ) async {
      final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3']);
      addTearDown(ids.dispose);
      await pumpNf(
        tester,
        ValueListenableBuilder<List<String>>(
          valueListenable: ids,
          builder: (_, v, _) => _rows(v),
        ),
        preset: FormFactorPreset.desktop,
      );
      // The keys show focus: from the route's own scope to r1, then r2.
      await press(tester, 'DD');
      expectFocus('r2');
      ids.value = ['r1', 'r3'];
      await tester.pump();
      expectFocus('r3');
    });

    testWidgets(
      'the watch follows focus while it is hidden, so a key that shows focus without moving it is enough (1D Ruling 46)',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          ValueListenableBuilder<List<String>>(
            valueListenable: ids,
            builder: (_, v, _) => _rows(v),
          ),
          preset: FormFactorPreset.desktop,
        );
        // Focus moves while it is hidden, as an autofocus or a route's
        // restored focus moves it.
        await _focus(tester, 'r1');
        await _focus(tester, 'r2');
        // OK shows focus, and r2 has no action for it: focus stays.
        await press(tester, 'O');
        expectFocus('r2');
        // Flutter lands on r1, the stop focused before r2.
        ids.value = ['r1', 'r3'];
        await tester.pump();
        expectFocus('r3');
      },
    );

    testWidgets(
      'a TV recovers from the first frame, before any key (1D Ruling 46)',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'r1',
            child: ValueListenableBuilder<List<String>>(
              valueListenable: ids,
              builder: (_, v, _) => _rows(v),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('r1');
        // Flutter lands on the route's own scope: nothing was focused before r1.
        ids.value = ['r2', 'r3'];
        await tester.pump();
        expectFocus('r2');
      },
    );

    testWidgets(
      'on a TV, after an air-mouse press, a loss is left to Flutter until the next key (1D Ruling 46)',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'r1',
            child: ValueListenableBuilder<List<String>>(
              valueListenable: ids,
              builder: (_, v, _) => _rows(v),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('r1');
        // A press of the air mouse, on nothing: focus no longer shows.
        await tester.tapAt(const Offset(900, 500));
        await tester.pump();
        ids.value = ['r2', 'r3'];
        await tester.pump();
        expect(focusedStopId(), isNull, reason: 'the route\'s own scope');
        // A key shows focus again: Down enters the route on r2, and the next
        // loss is recovered.
        await press(tester, 'D');
        expectFocus('r2');
        ids.value = ['r3'];
        await tester.pump();
        expectFocus('r3');
      },
    );

    testWidgets('the stop focus moves on to is revealed with a jump', (
      tester,
    ) async {
      final busy = ValueNotifier<String?>(null);
      final controller = ScrollController();
      addTearDown(busy.dispose);
      addTearDown(controller.dispose);
      await pumpNf(
        tester,
        InitialFocus(
          stopId: 'r0',
          child: SingleChildScrollView(
            controller: controller,
            child: ValueListenableBuilder<String?>(
              valueListenable: busy,
              builder: (_, b, _) =>
                  _rows([for (var i = 0; i < 10; i++) 'r$i'], busy: b),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DDDD');
      expectFocus('r4');
      expect(controller.offset, 0, reason: 'r4 spans 400 to 500, in view');
      busy.value = 'r4';
      await tester.pump();
      expectFocus('r5');
      // Row 5 spans 500 to 600, past the 540 dp view: centred at once.
      expect(controller.offset, 550 - 270);
      expect(controller.position.activity, isA<IdleScrollActivity>());
      expect(
        FocusEngine.of(tester.element(find.byKey(TestStop.boxKey('r0'))))
            .debugLastPress,
        const FocusPressStats(visited: 0, reveals: 1, jumped: true),
      );
    });

    testWidgets('a stop given another node keeps focus, on its new node', (
      tester,
    ) async {
      final second = ValueNotifier<bool>(false);
      addTearDown(second.dispose);
      await pumpNf(
        tester,
        InitialFocus(
          stopId: 'r1',
          child: FocusGroup(
            id: 'list',
            kind: FocusGroupKind.list,
            child: Column(
              children: [
                const TestStop('r1', order: 0, size: Size(200, 40)),
                ValueListenableBuilder<bool>(
                  valueListenable: second,
                  builder: (_, s, _) => _SwapStop('r2', second: s, order: 1),
                ),
                const TestStop('r3', order: 2, size: Size(200, 40)),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expectFocus('r2');
      final before = FocusManager.instance.primaryFocus;
      // The node that has focus leaves the tree: Flutter lands on r1.
      second.value = true;
      await tester.pump();
      expectFocus('r2');
      expect(FocusManager.instance.primaryFocus, isNot(same(before)));
    });

    testWidgets(
      'focus on a node inside a stop: a press off it is no loss, and the stop going is one',
      (tester) async {
        final show = ValueNotifier<bool>(true);
        addTearDown(show.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'list',
            kind: FocusGroupKind.list,
            child: ValueListenableBuilder<bool>(
              valueListenable: show,
              // Keyed, so r1 and r3 keep their elements when r2 goes.
              builder: (_, s, _) => Column(
                children: [
                  const TestStop(
                    'r1',
                    key: ValueKey('r1'),
                    order: 0,
                    size: Size(200, 40),
                  ),
                  if (s)
                    const _ContainerStop('r2', key: ValueKey('r2'), order: 1),
                  const TestStop(
                    'r3',
                    key: ValueKey('r3'),
                    order: 2,
                    size: Size(200, 40),
                  ),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        Future<void> focusInside() async {
          Focus.of(tester.element(find.byKey(_ContainerStop.innerKey)))
              .requestFocus();
          await tester.pump();
          expectFocus('r2');
        }

        await focusInside();
        // The node inside r2 is still there and can take focus, though r2's
        // own node never can: Up is a press, not a loss to recover from.
        await press(tester, 'U');
        expectFocus('r1');
        await focusInside();
        // r2 goes: Flutter lands on r1, and r3 is now in r2's place.
        show.value = false;
        await tester.pump();
        expectFocus('r3');
      },
    );

    for (final how in ['turns busy', 'goes']) {
      testWidgets(
        'focus on a node inside a stop moves on when that node $how, while the stop stays',
        (tester) async {
          final change = ValueNotifier<bool>(false);
          addTearDown(change.dispose);
          await pumpNf(
            tester,
            FocusGroup(
              id: 'list',
              kind: FocusGroupKind.list,
              child: Column(
                children: [
                  const TestStop(
                    'r1',
                    key: ValueKey('r1'),
                    order: 0,
                    size: Size(200, 40),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: change,
                    builder: (_, c, _) => how == 'goes'
                        ? _ContainerStop('r2', order: 1, inner: !c)
                        : ExcludeFocus(
                            excluding: c,
                            child: const _ContainerStop('r2', order: 1),
                          ),
                  ),
                  const TestStop(
                    'r3',
                    key: ValueKey('r3'),
                    order: 2,
                    size: Size(200, 40),
                  ),
                ],
              ),
            ),
            preset: FormFactorPreset.tv,
          );
          await _focus(tester, 'r1');
          Focus.of(tester.element(find.byKey(_ContainerStop.innerKey)))
              .requestFocus();
          await tester.pump();
          expectFocus('r2');
          // Flutter lands on r1. r2 stays, but its own node never takes focus.
          change.value = true;
          await tester.pump();
          expectFocus('r3');
        },
      );
    }
  });

  group('only while focus shows (1D Ruling 46)', () {
    testWidgets(
      'on touch, a field that turns disabled hands neither focus nor the keyboard to the next field',
      (tester) async {
        final enabled = ValueNotifier<bool>(true);
        final url = FocusNode();
        final name = FocusNode();
        addTearDown(enabled.dispose);
        addTearDown(url.dispose);
        addTearDown(name.dispose);
        await pumpNf(
          tester,
          Material(
            child: FocusGroup(
              id: 'form',
              kind: FocusGroupKind.list,
              child: Column(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: enabled,
                    builder: (_, e, _) =>
                        _field('url', url, order: 0, enabled: e),
                  ),
                  _field('name', name, order: 1),
                ],
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('field:url')));
        await tester.pump();
        expect(url.hasPrimaryFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        enabled.value = false;
        await tester.pump();
        expect(name.hasFocus, isFalse);
        expect(tester.testTextInput.isVisible, isFalse);
      },
    );

    testWidgets(
      'on touch, an emptied list gives the InitialFocus field neither focus nor the keyboard',
      (tester) async {
        final show = ValueNotifier<bool>(true);
        final search = FocusNode();
        final note = FocusNode();
        addTearDown(show.dispose);
        addTearDown(search.dispose);
        addTearDown(note.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'search',
            child: Material(
              child: Column(
                children: [
                  _field('search', search),
                  ValueListenableBuilder<bool>(
                    valueListenable: show,
                    builder: (_, s, _) => FocusGroup(
                      id: 'notes',
                      kind: FocusGroupKind.list,
                      child: Column(
                        children: [if (s) _field('note', note, order: 0)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('field:note')));
        await tester.pump();
        expect(note.hasPrimaryFocus, isTrue);
        show.value = false;
        await tester.pump();
        expect(search.hasFocus, isFalse);
        expect(tester.testTextInput.isVisible, isFalse);
      },
    );

    for (final isWheel in [true, false]) {
      testWidgets("a row that ${isWheel ? 'the wheel' : 'a trackpad'} scrolls "
          'away throws the page back to nowhere (Ruling 5A-R22)', (
        tester,
      ) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'list',
            kind: FocusGroupKind.list,
            child: ListView.builder(
              controller: controller,
              itemCount: 200,
              itemExtent: 100,
              itemBuilder: (_, i) => TestStop('r$i', order: i),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'DD');
        expectFocus('r1');

        final pointer = TestPointer(
          1,
          isWheel ? PointerDeviceKind.mouse : PointerDeviceKind.trackpad,
        );
        const middle = Offset(300, 300);
        if (isWheel) {
          await tester.sendEventToBinding(pointer.hover(middle));
        } else {
          await tester.sendEventToBinding(pointer.panZoomStart(middle));
        }
        var at = controller.offset;
        for (var i = 1; i <= 30; i++) {
          await tester.sendEventToBinding(
            isWheel
                ? pointer.scroll(const Offset(0, 100))
                : pointer.panZoomUpdate(middle, pan: Offset(0, -100.0 * i)),
          );
          await tester.pump();
          await tester.pump();
          expect(controller.offset, greaterThanOrEqualTo(at), reason: '$i');
          at = controller.offset;
        }
        if (!isWheel) await tester.sendEventToBinding(pointer.panZoomEnd());
        await tester.pumpAndSettle();
        expect(at, greaterThan(2500));
        expect(find.byKey(TestStop.boxKey('r1')), findsNothing);

        // A key has something to move all the same, and a row that is deleted
        // from then on hands focus on again.
        await press(tester, 'D');
        expect(focusedStopId(), isNotNull);
      });
    }

    testWidgets('on touch, a lost row scrolls nothing into view', (
      tester,
    ) async {
      final ids = ValueNotifier<List<String>>([
        for (var i = 0; i < 20; i++) 'r$i',
      ]);
      final controller = ScrollController();
      addTearDown(ids.dispose);
      addTearDown(controller.dispose);
      await pumpNf(
        tester,
        SingleChildScrollView(
          controller: controller,
          child: ValueListenableBuilder<List<String>>(
            valueListenable: ids,
            builder: (_, v, _) => _rows(v),
          ),
        ),
      );
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      // r8 spans 800 to 900 in the 844 dp view, half in view. It has focus as
      // an autofocus or a route's restored focus gives it, with no reveal.
      Focus.of(tester.element(find.byKey(TestStop.boxKey('r8'))))
          .requestFocus();
      await tester.pump();
      expectFocus('r8');
      ids.value = [...ids.value]..remove('r8');
      await tester.pump();
      expect(controller.offset, 0);
      expect(focusedStopId(), isNull, reason: 'the route\'s own scope');
    });
  });

  group('a list scrolled away from the stop with focus', () {
    for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.trackpad]) {
      testWidgets('by a ${kind.name}: focus moves on as rows are dropped, and '
          'the page stays, until a key goes down', (tester) async {
        final controller = await _pumpLazy(tester, FormFactorPreset.desktop);
        await press(tester, 'DD');
        expectFocus('r1');
        expect(controller.offset, 0);

        // Two scrolls with no key between them, each past what the list keeps
        // built above the view.
        final scroll = await _scrollerOf(tester, kind);
        for (final _ in [1, 2]) {
          final (from, before) = (focusedStopId()!, controller.offset);
          await scroll(600);
          final at = controller.offset;
          expect(at, greaterThan(before + 400));
          expect(findStop(from, skipOffstage: false), findsNothing);
          expect(focusedStopId(), isNot(from));
          expect(
            find.byKey(TestStop.boxKey(focusedStopId()!), skipOffstage: false),
            findsOneWidget,
            reason: 'focus is on a row the list still has',
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(controller.offset, at, reason: 'nothing scrolled by itself');
        }

        // A key goes down, and a loss after it is revealed as ever.
        await press(tester, 'D');
        final from = focusedStopId()!;
        final away = controller.offset + 1500;
        controller.jumpTo(away);
        await tester.pump();
        expect(focusedStopId(), isNot(from));
        await tester.pump();
        expect(controller.offset, isNot(away), reason: 'its row is shown');
        expect(_inView(tester, focusedStopId()!), isTrue);
      });
    }

    testWidgets('on a TV with no wheel: the row focus moves on to is shown', (
      tester,
    ) async {
      final controller = await _pumpLazy(tester, FormFactorPreset.tv);
      await press(tester, 'D');
      expectFocus('r1');
      controller.jumpTo(1500);
      await tester.pump();
      expect(focusedStopId(), isNot('r1'));
      await tester.pump();
      expect(controller.offset, isNot(1500));
      expect(_inView(tester, focusedStopId()!), isTrue);
    });
  });

  group('the next one', () {
    testWidgets(
      'the row now in a removed row\'s place takes focus, whenever it registered',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1', 'r2']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'header',
            child: Column(
              children: [
                const TestStop('header', size: Size(40, 40)),
                ValueListenableBuilder<List<String>>(
                  valueListenable: ids,
                  builder: (_, v, _) => _rows(v),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        // r0 mounts at the top after r1 and r2.
        ids.value = ['r0', 'r1', 'r2'];
        await tester.pump();
        await press(tester, 'D');
        expectFocus('r0');
        // r1 moves up to order 0: r0's place, though it registered first.
        ids.value = ['r1', 'r2'];
        await tester.pump();
        expectFocus('r1');
      },
    );

    testWidgets(
      'a lazily built list that loses its focused row hands focus to the row renumbered into its place',
      (tester) async {
        final items = ValueNotifier<List<int>>([
          for (var i = 0; i < 30; i++) i,
        ]);
        addTearDown(items.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'i0',
            child: ValueListenableBuilder<List<int>>(
              valueListenable: items,
              builder: (_, list, _) => FocusGroup(
                id: 'list',
                kind: FocusGroupKind.list,
                child: ListView.builder(
                  itemCount: list.length,
                  itemExtent: 60,
                  findChildIndexCallback: (key) {
                    final index = list.indexOf((key as ValueKey<int>).value);
                    return index < 0 ? null : index;
                  },
                  itemBuilder: (_, index) => TestStop(
                    'i${list[index]}',
                    key: ValueKey(list[index]),
                    order: index,
                    size: const Size(200, 60),
                  ),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'DDD');
        expectFocus('i3');
        items.value = [...items.value]..remove(3);
        await tester.pump();
        expectFocus('i4');
      },
    );

    testWidgets('a list rebuilt under focus keeps it on the row in its place', (
      tester,
    ) async {
      final generation = ValueNotifier<int>(0);
      addTearDown(generation.dispose);
      await pumpNf(
        tester,
        InitialFocus(
          stopId: 'r1',
          child: ValueListenableBuilder<int>(
            valueListenable: generation,
            // A new key: every row is built anew, with a new node.
            builder: (_, g, _) => KeyedSubtree(
              key: ValueKey(g),
              child: _rows(const ['r1', 'r2', 'r3']),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      expectFocus('r2');
      final before = FocusManager.instance.primaryFocus;
      generation.value = 1;
      await tester.pump();
      expectFocus('r2');
      expect(FocusManager.instance.primaryFocus, isNot(same(before)));
    });

    testWidgets(
      'rows with no order, rebuilt under focus, keep it on the row in its place',
      (tester) async {
        final generation = ValueNotifier<int>(0);
        addTearDown(generation.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'r1',
            child: ValueListenableBuilder<int>(
              valueListenable: generation,
              builder: (_, g, _) => FocusGroup(
                key: ValueKey(g),
                id: 'list',
                kind: FocusGroupKind.list,
                child: const Column(
                  children: [
                    TestStop('r1', size: Size(200, 40)),
                    TestStop('r2', size: Size(200, 40)),
                    TestStop('r3', size: Size(200, 40)),
                  ],
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('r2');
        // The new rows take their places after every old one, so only the id
        // tells where r2 went.
        generation.value = 1;
        await tester.pump();
        expectFocus('r2');
      },
    );

    testWidgets(
      'stops with no order come after the ordered ones, in the order they came',
      (tester) async {
        final show = ValueNotifier<bool>(true);
        addTearDown(show.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'r0',
            child: FocusGroup(
              id: 'list',
              kind: FocusGroupKind.list,
              child: ValueListenableBuilder<bool>(
                valueListenable: show,
                // Keyed, so the stops after r1 keep their elements when it goes.
                builder: (_, s, _) => Column(
                  children: [
                    const TestStop(
                      'r0',
                      key: ValueKey('r0'),
                      order: 0,
                      size: Size(200, 40),
                    ),
                    if (s)
                      const TestStop(
                        'r1',
                        key: ValueKey('r1'),
                        order: 1,
                        size: Size(200, 40),
                      ),
                    const TestStop(
                      'more',
                      key: ValueKey('more'),
                      size: Size(200, 40),
                    ),
                    const TestStop(
                      'clear',
                      key: ValueKey('clear'),
                      size: Size(200, 40),
                    ),
                  ],
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('r1');
        show.value = false;
        await tester.pump();
        expectFocus('more');
      },
    );

    testWidgets(
      'a loss is placed in the group of the stop that had focus, whatever else comes and goes in that frame',
      (tester) async {
        final a = ValueNotifier<List<String>>(['a1', 'a2', 'a3']);
        final b = ValueNotifier<List<String>>(['b1', 'b2', 'b3']);
        final busy = ValueNotifier<String?>(null);
        addTearDown(a.dispose);
        addTearDown(b.dispose);
        addTearDown(busy.dispose);
        Widget list(ValueNotifier<List<String>> ids, String id) =>
            ValueListenableBuilder<List<String>>(
              valueListenable: ids,
              builder: (_, v, _) => ValueListenableBuilder<String?>(
                valueListenable: busy,
                builder: (_, x, _) => _rows(v, busy: x, id: id),
              ),
            );
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              list(a, 'a'),
              // Deeper in the tree than a's rows: in a frame that drops a row
              // of each, b's goes first.
              Padding(
                padding: EdgeInsets.zero,
                child: Padding(padding: EdgeInsets.zero, child: list(b, 'b')),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await _focus(tester, 'a1');
        await _focus(tester, 'a2');
        // In the frame that drops a2, b3 goes before it, and a stop under a2's
        // id comes to b: neither is in a2's group.
        a.value = ['a1', 'a3'];
        b.value = ['b1', 'b2', 'a2'];
        await tester.pump();
        expectFocus('a3');
        // A later loss in b is placed in b, not where the last one was.
        await _focus(tester, 'b1');
        busy.value = 'b1';
        await tester.pump();
        expectFocus('b2');
      },
    );

    testWidgets(
      'a group now in the lost row\'s place is entered by its own rule',
      (tester) async {
        final show = ValueNotifier<bool>(true);
        addTearDown(show.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'r1',
            child: ValueListenableBuilder<bool>(
              valueListenable: show,
              builder: (_, s, _) => FocusGroup(
                id: 'list',
                kind: FocusGroupKind.list,
                // Keyed, so the members after r1 keep their elements when it
                // goes.
                child: Column(
                  children: [
                    if (s)
                      const TestStop(
                        'r1',
                        key: ValueKey('r1'),
                        order: 0,
                        size: Size(200, 40),
                      ),
                    const FocusGroup(
                      key: ValueKey('cards'),
                      id: 'cards',
                      kind: FocusGroupKind.row,
                      order: 1,
                      child: Row(
                        children: [
                          TestStop('c1', size: Size(60, 40)),
                          TestStop('c2', size: Size(60, 40)),
                        ],
                      ),
                    ),
                    const TestStop(
                      'r3',
                      key: ValueKey('r3'),
                      order: 2,
                      size: Size(200, 40),
                    ),
                  ],
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'DRU');
        expectFocus('r1');
        // Focus goes to r3 and back to r1: Flutter lands on r3, the stop
        // focused before r1, so c2 can come only from the recovery.
        await _focus(tester, 'r3');
        await _focus(tester, 'r1');
        show.value = false;
        await tester.pump();
        // The cards' row is entered where focus left it.
        expectFocus('c2');
      },
    );
  });

  group('the previous one', () {
    testWidgets(
      'the last row removed hands focus to the nearest row before it that can take focus',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3', 'r4']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'header',
            child: Column(
              children: [
                const TestStop('header', size: Size(40, 40)),
                ValueListenableBuilder<List<String>>(
                  valueListenable: ids,
                  builder: (_, v, _) => _rows(v, busy: 'r3'),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await _focus(tester, 'r4');
        // Flutter lands on the header. Every row comes before r4's place, r3
        // is busy, and the group's entry would be its first row.
        ids.value = ['r1', 'r2', 'r3'];
        await tester.pump();
        expectFocus('r2');
      },
    );
  });

  group('a group that has gone (1D Ruling 45)', () {
    testWidgets(
      'an emptied row that goes hands focus to the row renumbered into its place',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await _pumpPage(
          tester,
          state,
          (s) => [
            if (s == 0) _row('cw', ['cw1', 'cw2'], order: 1),
            _row('trending', ['t1', 't2'], order: s == 0 ? 2 : 1),
            _row('top10', ['p1', 'p2'], order: s == 0 ? 3 : 2),
          ],
        );
        await press(tester, 'DR');
        expectFocus('cw2');
        // The row group goes with its stops, and no group takes its id:
        // trending, now at order 1, is in cw's place on the page.
        state.value = 1;
        await tester.pump();
        expectFocus('t1');
      },
    );

    testWidgets('the last row that goes hands focus to the row before it', (
      tester,
    ) async {
      final state = ValueNotifier<int>(0);
      addTearDown(state.dispose);
      await _pumpPage(
        tester,
        state,
        (s) => [
          _row('trending', ['t1', 't2'], order: 1),
          if (s == 0) _row('cw', ['cw1', 'cw2'], order: 2),
        ],
      );
      await press(tester, 'DDR');
      expectFocus('cw2');
      // Focus goes to the hero and back to cw2: Flutter lands on the hero,
      // the stop focused before cw2, so t1 can come only from the recovery.
      await _focus(tester, 'hero');
      await _focus(tester, 'cw2');
      state.value = 1;
      await tester.pump();
      expectFocus('t1');
    });

    testWidgets('two levels that go hand focus on past both', (tester) async {
      final state = ValueNotifier<int>(0);
      addTearDown(state.dispose);
      await _pumpPage(
        tester,
        state,
        (s) => [
          if (s == 0)
            FocusGroup(
              key: const ValueKey('section'),
              id: 'section',
              kind: FocusGroupKind.list,
              order: 1,
              child: _row('cw', ['cw1', 'cw2'], order: 0),
            ),
          _row('trending', ['t1', 't2'], order: 2),
        ],
      );
      await press(tester, 'DR');
      expectFocus('cw2');
      // cw goes, and so does section around it.
      state.value = 1;
      await tester.pump();
      expectFocus('t1');
    });

    testWidgets(
      'a level rebuilt under its id is where the walk stops, though the level below went',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await _pumpPage(
          tester,
          state,
          (s) => [
            FocusGroup(
              // A new key: section is rebuilt under its id, other in cw's place.
              key: ValueKey('section$s'),
              id: 'section',
              kind: FocusGroupKind.list,
              order: 1,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _row('lead', ['l1'], order: 0),
                  if (s == 0)
                    _row('cw', ['cw1', 'cw2'], order: 1)
                  else
                    _row('other', ['o1', 'o2'], order: 1),
                ],
              ),
            ),
            _row('trending', ['t1', 't2'], order: 2),
          ],
        );
        await press(tester, 'DDR');
        expectFocus('cw2');
        // cw has gone, and no group takes its id; section is rebuilt, and
        // other is in cw's place there. Section's own entry would be lead.
        state.value = 1;
        await tester.pump();
        expectFocus('o1');
      },
    );

    testWidgets(
      'a group that goes from a route nested in another hands focus on within that route',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TestStop('rail', size: Size(80, 40)),
              Expanded(
                // The shell's content group holds filter in the shell's route,
                // and the branch's navigator.
                child: FocusGroup(
                  id: 'content',
                  kind: FocusGroupKind.panel,
                  child: Column(
                    children: [
                      const TestStop('filter', size: Size(80, 40)),
                      Expanded(
                        child: _navigator(
                          'branch',
                          ValueListenableBuilder<int>(
                            valueListenable: state,
                            builder: (_, s, _) => Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const TestStop(
                                  'top',
                                  key: ValueKey('top'),
                                  order: 0,
                                  size: Size(200, 40),
                                ),
                                if (s == 0)
                                  _row('cw', ['cw1', 'cw2'], order: 1),
                                const TestStop(
                                  'more',
                                  key: ValueKey('more'),
                                  order: 2,
                                  size: Size(200, 40),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await _focus(tester, 'top');
        await _focus(tester, 'cw2');
        // cw's nearest group is the shell's content, in another route: the
        // branch's route holds cw, so more is in its place, not filter.
        state.value = 1;
        await tester.pump();
        expectFocus('more');
      },
    );

    testWidgets(
      'sibling groups with no order: the group registered after the one that went takes its place',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'a1',
            child: FocusGroup(
              id: 'page',
              kind: FocusGroupKind.list,
              child: ValueListenableBuilder<int>(
                valueListenable: state,
                builder: (_, s, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _row('a', ['a1']),
                    if (s == 0) _row('b', ['b1', 'b2']),
                    _row('c', ['c1']),
                  ],
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'DR');
        expectFocus('b2');
        state.value = 1;
        await tester.pump();
        expectFocus('c1');
      },
    );
  });

  group('a level with nothing that can take focus (1D Ruling 48)', () {
    testWidgets(
      'an emptied row that stays mounted hands focus to the row after it',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await _pumpPage(
          tester,
          state,
          (s) => [
            // cw keeps its group, emptied.
            _row('cw', s == 0 ? ['cw1', 'cw2'] : [], order: 1),
            _row('trending', ['t1', 't2'], order: 2),
            _row('top10', ['p1', 'p2'], order: 3),
          ],
        );
        await press(tester, 'DR');
        expectFocus('cw2');
        state.value = 1;
        await tester.pump();
        expectFocus('t1');
      },
    );

    testWidgets(
      'an emptied last row that stays mounted hands focus to the row before it',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await _pumpPage(
          tester,
          state,
          (s) => [
            _row('trending', ['t1', 't2'], order: 1),
            _row('cw', s == 0 ? ['cw1', 'cw2'] : [], order: 2),
          ],
        );
        await press(tester, 'DDR');
        expectFocus('cw2');
        // Focus goes to the hero and back to cw2: Flutter lands on the hero,
        // the stop focused before cw2, so t1 can come only from the recovery.
        await _focus(tester, 'hero');
        await _focus(tester, 'cw2');
        state.value = 1;
        await tester.pump();
        expectFocus('t1');
      },
    );

    testWidgets(
      'a section whose rows all turn busy hands focus to the next section',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await _pumpPage(
          tester,
          state,
          (s) => [
            FocusGroup(
              key: const ValueKey('section1'),
              id: 'section1',
              kind: FocusGroupKind.list,
              order: 1,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, (id, stops)) in const [
                    ('a', ['a1', 'a2']),
                    ('b', ['b1']),
                  ].indexed)
                    ExcludeFocus(
                      key: ValueKey('busy:$id'),
                      excluding: s == 1,
                      child: _row(id, stops, order: i),
                    ),
                ],
              ),
            ),
            FocusGroup(
              key: const ValueKey('section2'),
              id: 'section2',
              kind: FocusGroupKind.list,
              order: 2,
              child: _row('c', ['c1'], order: 0),
            ),
          ],
        );
        await press(tester, 'DR');
        expectFocus('a2');
        // Every row of section1 turns busy, and Flutter lands on the hero.
        state.value = 1;
        await tester.pump();
        expectFocus('c1');
      },
    );

    testWidgets(
      'two mounted levels with nothing that can take focus hand focus on past both',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await _pumpPage(
          tester,
          state,
          (s) => [
            // section holds only cw, and both stay mounted.
            FocusGroup(
              key: const ValueKey('section'),
              id: 'section',
              kind: FocusGroupKind.list,
              order: 1,
              child: _row('cw', s == 0 ? ['cw1', 'cw2'] : [], order: 0),
            ),
            _row('trending', ['t1', 't2'], order: 2),
          ],
        );
        await press(tester, 'DR');
        expectFocus('cw2');
        state.value = 1;
        await tester.pump();
        expectFocus('t1');
      },
    );

    testWidgets(
      'the climb from an emptied group of a nested route stays in that route',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TestStop('rail', size: Size(80, 40)),
              Expanded(
                // The shell's content group holds filter in the shell's route,
                // and the branch's navigator.
                child: FocusGroup(
                  id: 'content',
                  kind: FocusGroupKind.panel,
                  child: Column(
                    children: [
                      const TestStop('filter', size: Size(80, 40)),
                      Expanded(
                        child: _navigator(
                          'branch',
                          ValueListenableBuilder<int>(
                            valueListenable: state,
                            builder: (_, s, _) => Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const TestStop(
                                  'top',
                                  key: ValueKey('top'),
                                  order: 0,
                                  size: Size(200, 40),
                                ),
                                // cw keeps its group, emptied.
                                _row(
                                  'cw',
                                  s == 0 ? ['cw1', 'cw2'] : [],
                                  order: 1,
                                ),
                                const TestStop(
                                  'more',
                                  key: ValueKey('more'),
                                  order: 2,
                                  size: Size(200, 40),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await _focus(tester, 'top');
        await _focus(tester, 'cw2');
        // cw's nearest group is the shell's content, in another route: cw's
        // own place is in the branch's route, where more comes after it.
        state.value = 1;
        await tester.pump();
        expectFocus('more');
      },
    );

    testWidgets(
      'a mounted level is placed at its own position, even among siblings tied at its order',
      (tester) async {
        final state = ValueNotifier<int>(0);
        addTearDown(state.dispose);
        await _pumpPage(
          tester,
          state,
          (s) => [
            _row('a', ['a1'], order: 1),
            // m comes after a, at the same order.
            _row('m', s == 0 ? ['m1', 'm2'] : [], order: 1),
            _row('b', ['b1'], order: 2),
          ],
        );
        await press(tester, 'DDR');
        expectFocus('m2');
        state.value = 1;
        await tester.pump();
        expectFocus('b1');
      },
    );
  });

  group('the route\'s root (1D Ruling 48)', () {
    testWidgets(
      'the climb takes the next stop of the route\'s root, not the InitialFocus stop',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'top',
            child: Column(
              children: [
                const TestStop('top', size: Size(40, 40)),
                ValueListenableBuilder<List<String>>(
                  valueListenable: ids,
                  builder: (_, v, _) => _rows(v),
                ),
                const TestStop('play', size: Size(40, 40)),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('top');
        await press(tester, 'D');
        expectFocus('r1');
        // Flutter lands on top, the stop focused before r1; the list stays,
        // emptied, and play comes after it.
        ids.value = [];
        await tester.pump();
        expectFocus('play');
      },
    );

    testWidgets(
      'the climb enters a tabs group of the route\'s root on its selected stop (1D Ruling 36)',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          Column(
            children: [
              const TestStop('mid', autofocus: true, size: Size(40, 40)),
              ValueListenableBuilder<List<String>>(
                valueListenable: ids,
                builder: (_, v, _) => _rows(v),
              ),
              const FocusGroup(
                id: 'tabs',
                kind: FocusGroupKind.tabs,
                selectedStopId: 't2',
                child: Row(
                  children: [
                    TestStop('t1', size: Size(40, 40)),
                    TestStop('t2', size: Size(40, 40)),
                  ],
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('mid');
        await press(tester, 'D');
        expectFocus('r1');
        // Flutter lands on mid, the stop focused before r1, which is also the
        // route's first stop.
        ids.value = [];
        await tester.pump();
        expectFocus('t2');
      },
    );
  });

  group('where', () {
    testWidgets(
      'focus that lands in another route in the same frame stays there',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3']);
        addTearDown(ids.dispose);
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _navigator(
                  'a',
                  ValueListenableBuilder<List<String>>(
                    valueListenable: ids,
                    builder: (_, v, _) => _rows(v),
                  ),
                ),
              ),
              Expanded(
                child: _navigator(
                  'b',
                  const Align(
                    alignment: Alignment.topLeft,
                    child: TestStop('b1', size: Size(40, 40)),
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await _focus(tester, 'r1');
        await _focus(tester, 'r2');
        final b1 = Focus.of(tester.element(find.byKey(TestStop.boxKey('b1'))));
        ids.value = ['r1', 'r3'];
        // In the frame that drops r2, Flutter only marks r1 for focus. The
        // app's request for b1, in the other navigator's route, replaces that
        // mark in a post-frame callback, before anything lands.
        WidgetsBinding.instance.addPostFrameCallback((_) => b1.requestFocus());
        await tester.pump();
        expectFocus('b1');
      },
    );

    testWidgets(
      'a rail item that goes hands focus to the next item, though Flutter lands in a navigator nested in the route (1D Ruling 47)',
      (tester) async {
        final rail = ValueNotifier<List<String>>([
          'home',
          'search',
          'settings',
        ]);
        addTearDown(rail.dispose);
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 100,
                child: ValueListenableBuilder<List<String>>(
                  valueListenable: rail,
                  builder: (_, v, _) => FocusGroup(
                    id: 'rail',
                    kind: FocusGroupKind.list,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, id) in v.indexed)
                          TestStop(
                            id,
                            key: ValueKey(id),
                            order: i,
                            size: const Size(80, 40),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _navigator(
                  'branch',
                  const Align(
                    alignment: Alignment.topLeft,
                    child: TestStop('c1', size: Size(80, 40)),
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await _focus(tester, 'c1');
        await _focus(tester, 'home');
        // Flutter lands on c1, in the branch's route, which is inside the
        // route that loses home.
        rail.value = ['search', 'settings'];
        await tester.pump();
        expectFocus('search');
      },
    );

    for (final nested in [false, true]) {
      testWidgets(
        'nothing is recovered behind a page that covers ${nested ? 'the route around the stop\'s navigator' : 'the stop\'s route'} (1D Ruling 41)',
        (tester) async {
          final ids = ValueNotifier<List<String>>(['r1', 'r2', 'r3']);
          addTearDown(ids.dispose);
          final screen = ValueListenableBuilder<List<String>>(
            valueListenable: ids,
            builder: (_, v, _) => _rows(v),
          );
          await pumpNf(
            tester,
            nested ? _navigator('tab', screen) : screen,
            preset: FormFactorPreset.tv,
          );
          await press(tester, 'DD');
          expectFocus('r2');
          // The page does not take focus: r2 keeps it, behind the page.
          unawaited(
            Navigator.of(
              tester.element(find.byKey(TestStop.boxKey('r1'))),
              rootNavigator: true,
            ).push(
              MaterialPageRoute<void>(
                requestFocus: false,
                builder: (_) => const SizedBox.expand(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expectFocus('r2');
          ids.value = ['r1', 'r3'];
          await tester.pump();
          await tester.pump();
          // Flutter's own landing stays.
          expectFocus('r1');
        },
      );
    }

    testWidgets(
      'a stop in no route, above the navigator, is left to Flutter\'s own landing',
      (tester) async {
        final ids = ValueNotifier<List<String>>(['t1', 't2', 't3']);
        addTearDown(ids.dispose);
        applyPreset(tester, FormFactorPreset.tv);
        await tester.pumpWidget(
          MaterialApp(
            home: const SizedBox.expand(),
            builder: (_, navigator) => InputModalityScope(
              television: true,
              child: FocusEngine(
                child: Column(
                  children: [
                    ValueListenableBuilder<List<String>>(
                      valueListenable: ids,
                      builder: (_, v, _) => _rows(v),
                    ),
                    Expanded(child: navigator!),
                  ],
                ),
              ),
            ),
          ),
        );
        await _focus(tester, 't3');
        await _focus(tester, 't1');
        await _focus(tester, 't2');
        // Flutter lands on t1, the stop focused before t2. The stop now in
        // t2's place would be t3.
        ids.value = ['t1', 't3'];
        await tester.pump();
        expectFocus('t1');
      },
    );
  });
}

/// Shows a list of a hundred rows of 100 dp, `r0` first, which builds those
/// near the view alone, as a page's list does, and gives its controller.
Future<ScrollController> _pumpLazy(
  WidgetTester tester,
  FormFactorPreset preset,
) async {
  final controller = ScrollController();
  addTearDown(controller.dispose);
  await pumpNf(
    tester,
    InitialFocus(
      stopId: 'r0',
      child: FocusGroup(
        id: 'list',
        kind: FocusGroupKind.list,
        child: ListView.builder(
          controller: controller,
          itemExtent: 100,
          itemCount: 100,
          itemBuilder: (_, i) => Align(
            alignment: Alignment.topLeft,
            child: TestStop('r$i', order: i, size: const Size(200, 100)),
          ),
        ),
      ),
    ),
    preset: preset,
  );
  await tester.pump();
  return controller;
}

/// How [kind], a mouse's wheel or a trackpad, scrolls the middle of the view
/// down by a distance, waiting for the list to rest.
Future<Future<void> Function(double)> _scrollerOf(
  WidgetTester tester,
  PointerDeviceKind kind,
) async {
  final centre =
      tester.view.physicalSize.center(Offset.zero) /
      tester.view.devicePixelRatio;
  if (kind == PointerDeviceKind.mouse) {
    final mouse = TestPointer(7, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(centre));
    return (double distance) async {
      await tester.sendEventToBinding(mouse.scroll(Offset(0, distance)));
      await tester.pumpAndSettle();
    };
  }
  final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
  return (double distance) async {
    await pad.panZoomStart(centre);
    for (var step = 1; step <= 6; step++) {
      await pad.panZoomUpdate(centre, pan: Offset(0, -distance * step / 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await pad.panZoomEnd();
    await tester.pumpAndSettle();
  };
}

/// Whether the whole row [id] is in the view.
bool _inView(WidgetTester tester, String id) {
  final row = tester.getRect(find.byKey(TestStop.boxKey(id)));
  final view =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  return row.top >= view.top && row.bottom <= view.bottom;
}

/// A list group [id] of rows, each in an [ExcludeFocus] that [busy] turns on.
/// The rows are keyed, so a row that stays keeps its element and only its
/// order changes.
Widget _rows(List<String> ids, {String? busy, String id = 'list'}) =>
    FocusGroup(
      id: id,
      kind: FocusGroupKind.list,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, id) in ids.indexed)
            ExcludeFocus(
              key: ValueKey(id),
              excluding: id == busy,
              child: TestStop(id, order: i, size: const Size(200, 100)),
            ),
        ],
      ),
    );

/// A row group [id] of the stops [ids], keyed by [id], so it keeps its element
/// while it stays, at [order] among the members around it.
Widget _row(String id, List<String> ids, {int? order}) => FocusGroup(
  key: ValueKey('group:$id'),
  id: id,
  kind: FocusGroupKind.row,
  order: order,
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final stop in ids) TestStop(stop, size: const Size(60, 40)),
    ],
  ),
);

/// Pumps a TV page of rows: `hero`, then the rows [rows] builds, in a list
/// group `page`, with `hero` as the route's `InitialFocus` stop. The rows
/// rebuild when [state] changes.
Future<void> _pumpPage(
  WidgetTester tester,
  ValueNotifier<int> state,
  List<Widget> Function(int state) rows,
) => pumpNf(
  tester,
  InitialFocus(
    stopId: 'hero',
    child: FocusGroup(
      id: 'page',
      kind: FocusGroupKind.list,
      child: ValueListenableBuilder<int>(
        valueListenable: state,
        builder: (_, s, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TestStop(
              'hero',
              key: ValueKey('hero'),
              order: 0,
              size: Size(200, 40),
            ),
            ...rows(s),
          ],
        ),
      ),
    ),
  ),
  preset: FormFactorPreset.tv,
);

/// A navigator with one page, keyed [key], that holds [page].
Widget _navigator(String key, Widget page) => Navigator(
  pages: [MaterialPage<void>(key: ValueKey(key), child: page)],
  onDidRemovePage: (_) {},
);

/// Focuses the stop [id] through the engine, as an entry, and pumps a frame.
Future<void> _focus(WidgetTester tester, String id) async {
  final context = tester.element(find.byKey(TestStop.boxKey(id)));
  expect(
    FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), id),
    isTrue,
  );
  await tester.pump();
  expectFocus(id);
}

/// A stop whose node is swapped for another when [second] turns true, as a
/// control that makes a new node does.
class _SwapStop extends StatefulWidget {
  const _SwapStop(this.id, {required this.second, required this.order});

  final String id;

  final bool second;

  final int order;

  @override
  State<_SwapStop> createState() => _SwapStopState();
}

class _SwapStopState extends State<_SwapStop> {
  final FocusNode _first = FocusNode();

  final FocusNode _second = FocusNode();

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.second ? _second : _first;
    return FocusStop(
      id: widget.id,
      focusNode: node,
      order: widget.order,
      child: Focus(
        focusNode: node,
        child: SizedBox(
          key: TestStop.boxKey(widget.id),
          width: 200,
          height: 40,
        ),
      ),
    );
  }
}

/// A field registered as a stop, as a form's fields are: the [TextField]
/// owns no node of its own, and is keyed `field:` and its id.
Widget _field(String id, FocusNode node, {int? order, bool enabled = true}) =>
    FocusStop(
      id: id,
      focusNode: node,
      order: order,
      child: SizedBox(
        width: 300,
        child: TextField(
          key: ValueKey('field:$id'),
          focusNode: node,
          enabled: enabled,
        ),
      ),
    );

/// A stop whose own node never takes focus, with a focusable node inside it
/// while [inner] is true.
class _ContainerStop extends StatefulWidget {
  const _ContainerStop(
    this.id, {
    super.key,
    required this.order,
    this.inner = true,
  });

  final String id;

  final int order;

  final bool inner;

  /// The key of the box of the node inside.
  static const Key innerKey = ValueKey<String>('inner');

  @override
  State<_ContainerStop> createState() => _ContainerStopState();
}

class _ContainerStopState extends State<_ContainerStop> {
  final FocusNode _outer = FocusNode(canRequestFocus: false);

  final FocusNode _inner = FocusNode();

  @override
  void dispose() {
    _outer.dispose();
    _inner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusStop(
    id: widget.id,
    focusNode: _outer,
    order: widget.order,
    child: Focus(
      focusNode: _outer,
      child: SizedBox(
        width: 200,
        height: 40,
        child: widget.inner
            ? Focus(
                focusNode: _inner,
                child: const SizedBox.expand(key: _ContainerStop.innerKey),
              )
            : null,
      ),
    ),
  );
}
