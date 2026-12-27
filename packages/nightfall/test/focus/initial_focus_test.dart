import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/focus/focus_engine.dart' show focusRegistryOf;
import 'package:nightfall/src/focus/initial_focus.dart'
    show yieldingInitialFocus;
import 'package:sky_test/sky_test.dart';

void main() {
  testWidgets(
    'TV focuses the screen\'s initial stop on entry; phone and desktop do not',
    (tester) async {
      for (final (preset, expected) in [
        (FormFactorPreset.tv, 'play'),
        (FormFactorPreset.desktop, null),
        (FormFactorPreset.phonePortrait, null),
      ]) {
        await pumpNf(
          tester,
          const InitialFocus(
            stopId: 'play',
            child: Column(
              children: [
                TestStop('back', size: Size(40, 40)),
                TestStop('play', size: Size(40, 40)),
              ],
            ),
          ),
          preset: preset,
        );
        await tester.pump();
        expect(focusedStopId(), expected, reason: preset.name);
      }
    },
  );
  testWidgets('a late stop takes focus only while the viewer has not moved', (
    tester,
  ) async {
    Future<void> run({required bool move}) async {
      final ready = Future<void>.delayed(
        const Duration(milliseconds: 500),
      ); // created once, not in build
      await pumpNf(
        tester,
        InitialFocus(
          stopId: 'play',
          child: Column(
            children: [
              const TestStop('top', autofocus: true, size: Size(40, 40)),
              FutureBuilder<void>(
                future: ready,
                builder: (_, s) => s.connectionState == ConnectionState.done
                    ? const TestStop('play', size: Size(40, 40))
                    : const SizedBox(),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      if (move) await press(tester, 'D');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
    }

    await run(move: false);
    expectFocus('play');
    await run(move: true);
    expectFocus('top');
  });
  testWidgets(
    'never steals focus from a stop in another current route; requestEntry moves it in',
    (tester) async {
      await pumpNf(
        tester,
        Row(
          children: [
            const TestStop('rail', autofocus: true, size: Size(40, 40)),
            Expanded(
              child: FocusGroup(
                id: 'content',
                kind: FocusGroupKind.panel,
                child: Navigator(
                  requestFocus: false, // a nested navigator otherwise takes focus itself when its route mounts (1D Ruling 40)
                  pages: const [
                    MaterialPage<void>(
                      key: ValueKey('/tab'),
                      child: InitialFocus(
                        stopId: 'card',
                        child: TestStop('card', size: Size(80, 80)),
                      ),
                    ),
                  ],
                  onDidRemovePage: (_) {},
                ),
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expectFocus('rail');
      expect(
        FocusEngine.of(tester.element(find.byType(Navigator).last))
            .requestEntry('content'),
        isTrue,
      );
      await tester.pump();
      expectFocus('card');
    },
  );
  testWidgets('a pending entry is dropped by a steering key', (tester) async {
    final show = ValueNotifier<bool>(false);
    addTearDown(show.dispose);
    await pumpNf(
      tester,
      Row(
        children: [
          const TestStop('rail', autofocus: true, size: Size(40, 40)),
          Expanded(
            child: FocusGroup(
              id: 'content',
              kind: FocusGroupKind.panel,
              child: ValueListenableBuilder<bool>(
                valueListenable: show,
                builder: (_, s, _) => s
                    ? const TestStop('card', size: Size(80, 80))
                    : const SizedBox(),
              ),
            ),
          ),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    final engine = FocusEngine.of(tester.element(find.byType(Row)));
    expect(engine.requestEntry('content'), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp, platform: 'android');
    show.value = true;
    await tester.pump();
    expectFocus('rail');
  });

  // The tests below pin what the brief states in prose and the four above
  // leave open: InitialFocus on its own route's autofocus, within the frame,
  // on a route built anew, a route that stops being current, a focus left on
  // a covered route, a focus given after the frame, its jump and its
  // registration, a route covered by an outer navigator's page (1D Ruling
  // 41), keys going down (1D Ruling 42), the tabs landing of the stop focused
  // last (1D Ruling 43) and a change of canPop; each way requestEntry finds
  // its stop, and which keys drop a request that waits; and the pace of a
  // request, which jumps on its own and keeps a press's pace inside one.

  group('InitialFocus', () {
    testWidgets(
      'a stop autofocused on the screen\'s own route gives way to the initial stop',
      (tester) async {
        await pumpNf(
          tester,
          const InitialFocus(
            stopId: 'play',
            child: Column(
              children: [
                TestStop('top', autofocus: true, size: Size(40, 40)),
                TestStop('play', size: Size(40, 40)),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('play');
      },
    );

    testWidgets(
      'a mounted initial stop takes focus in the frame that enters the route',
      (tester) async {
        applyPreset(tester, FormFactorPreset.tv);
        // pumpNf's app, without the frame pumpNf adds after it.
        await tester.pumpWidget(
          MaterialApp(
            shortcuts: nfAppShortcuts(),
            home: const InitialFocus(
              stopId: 'play',
              child: Column(
                children: [
                  TestStop('back', size: Size(40, 40)),
                  TestStop('play', size: Size(40, 40)),
                ],
              ),
            ),
            builder: (_, navigator) => InputModalityScope(
              television: true,
              child: FocusEngine(child: navigator!),
            ),
          ),
        );
        expectFocus('play');
      },
    );

    testWidgets(
      'a route built anew under its page key goes back to the stop focused last there, else to the initial stop',
      (tester) async {
        final onTab = ValueNotifier<bool>(true);
        final rows = ValueNotifier<int>(3);
        addTearDown(onTab.dispose);
        addTearDown(rows.dispose);
        await pumpNf(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([onTab, rows]),
            builder: (_, _) => Navigator(
              pages: [
                MaterialPage<void>(
                  key: ValueKey(onTab.value ? '/tab' : '/other'),
                  child: onTab.value
                      ? InitialFocus(
                          stopId: 'a1',
                          child: _column([
                            for (var i = 0; i < rows.value; i++) 'a$i',
                          ]),
                        )
                      : const TestStop('other', size: Size(40, 40)),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('a1');
        await press(tester, 'D');
        expectFocus('a2');
        Future<void> awayAndBack({int? rowsMeanwhile}) async {
          onTab.value = false;
          await tester.pumpAndSettle();
          if (rowsMeanwhile != null) rows.value = rowsMeanwhile;
          onTab.value = true; // a new route object under the same page key
          await tester.pumpAndSettle();
        }

        await awayAndBack();
        expectFocus('a2');
        await awayAndBack(rowsMeanwhile: 2);
        expectFocus('a1');
      },
    );

    // Plan 3E, Ruling 3E-64(a): the memory told, while the route was away,
    // that the stop focused last there has another id now, as a list
    // reordered under ids by index tells it.
    testWidgets(
      'a route built anew under its page key goes to the stop the memory replaced the one focused last there with',
      (tester) async {
        final onTab = ValueNotifier<bool>(true);
        addTearDown(onTab.dispose);
        late BuildContext inTab;
        await pumpNf(
          tester,
          ListenableBuilder(
            listenable: onTab,
            builder: (_, _) => Navigator(
              pages: [
                MaterialPage<void>(
                  key: ValueKey(onTab.value ? '/tab' : '/other'),
                  child: onTab.value
                      ? InitialFocus(
                          stopId: 'a0',
                          child: Builder(
                            builder: (context) {
                              inTab = context;
                              return _column(['a0', 'a1', 'a2']);
                            },
                          ),
                        )
                      : const TestStop('other', size: Size(40, 40)),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'DD');
        expectFocus('a2');
        final memory = FocusMemory.of(inTab);
        onTab.value = false;
        await tester.pumpAndSettle();
        // While the route is away, its rows move: the child a2 had is a1's.
        memory.replaceStop(const ValueKey('/tab'), 'a2', 'a1');
        onTab.value = true; // a new route object under the same page key
        await tester.pumpAndSettle();
        expectFocus('a1');
      },
    );

    testWidgets(
      'a route that stops being current waits for nothing, and is entered again when it turns current',
      (tester) async {
        final ready = Completer<void>();
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'play',
            child: Column(
              children: [
                const TestStop('top', size: Size(40, 40)),
                FutureBuilder<void>(
                  future: ready.future,
                  builder: (_, s) => s.connectionState == ConnectionState.done
                      ? const TestStop('play', size: Size(40, 40))
                      : const SizedBox(),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(focusedStopId(), isNull, reason: 'play has not mounted');
        unawaited(
          Navigator.of(tester.element(find.byKey(TestStop.boxKey('top')))).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  const TestStop('other', autofocus: true, size: Size(40, 40)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expectFocus('other');
        ready.complete();
        await tester.pump();
        await tester.pump();
        expectFocus('other');
        Navigator.of(tester.element(find.byKey(TestStop.boxKey('other'))))
            .pop();
        await tester.pumpAndSettle();
        expectFocus('play');
      },
    );

    testWidgets(
      'a stop on a route that is no longer current keeps no focus from the route that covers it',
      (tester) async {
        final both = ValueNotifier<bool>(false);
        addTearDown(both.dispose);
        await pumpNf(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: both,
            builder: (_, b, _) => Navigator(
              // Nothing but InitialFocus moves focus off a0 when /b comes.
              requestFocus: false,
              pages: [
                const MaterialPage<void>(
                  key: ValueKey('/a'),
                  child: TestStop('a0', autofocus: true, size: Size(40, 40)),
                ),
                if (b)
                  const MaterialPage<void>(
                    key: ValueKey('/b'),
                    child: InitialFocus(
                      stopId: 'b0',
                      child: TestStop('b0', size: Size(40, 40)),
                    ),
                  ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('a0');
        both.value = true; // /b covers /a, whose a0 still has focus
        await tester.pumpAndSettle();
        expectFocus('b0');
      },
    );

    testWidgets(
      'a focus given after the frame, as by a post-frame callback, is applied before it decides',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FocusGroup(
                  id: 'content',
                  kind: FocusGroupKind.panel,
                  child: _tab(
                    InitialFocus(
                      stopId: 'card',
                      child: SingleChildScrollView(
                        controller: controller,
                        child: const Column(
                          children: [
                            SizedBox(height: 1000),
                            TestStop('card', size: Size(80, 80)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Built after the content, so its callback runs after the
              // screen's: a shell that focuses its rail after the frame.
              const _FocusedAfterFrame('rail'),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('rail');
        expect(controller.offset, 0, reason: 'card was never revealed');
      },
    );

    testWidgets('it reveals its stop with a jump', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpNf(
        tester,
        InitialFocus(
          stopId: 'r12',
          child: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                for (var i = 0; i < 20; i++)
                  TestStop('r$i', size: const Size(400, 100)),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expectFocus('r12');
      // Row 12 spans 1200 to 1300, centred in the 540 dp view.
      expect(controller.offset, 1250 - 270);
      expect(controller.position.activity, isA<IdleScrollActivity>());
      expect(
        FocusEngine.of(tester.element(find.byKey(TestStop.boxKey('r0'))))
            .debugLastPress,
        const FocusPressStats(visited: 0, reveals: 1, jumped: true),
      );
    });

    testWidgets(
      'it registers its stop with the engine for its route while it is mounted',
      (tester) async {
        final stopId = ValueNotifier<String?>('a');
        addTearDown(stopId.dispose);
        const column = Column(
          children: [
            TestStop('a', size: Size(40, 40)),
            TestStop('b', size: Size(40, 40)),
          ],
        );
        await pumpNf(
          tester,
          ValueListenableBuilder<String?>(
            valueListenable: stopId,
            builder: (_, id, _) => id == null
                ? column
                : InitialFocus(
                    key: ValueKey(id == 'c' ? 'new' : 'old'),
                    stopId: id,
                    child: column,
                  ),
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(find.byKey(TestStop.boxKey('a')));
        final registry = focusRegistryOf(context)!;
        final route = ModalRoute.of(context);
        expect(registry.initialStopOf(route), 'a');
        stopId.value = 'b';
        await tester.pump();
        expect(registry.initialStopOf(route), 'b');
        // A new InitialFocus mounts before the one it replaces goes.
        stopId.value = 'c';
        await tester.pump();
        expect(registry.initialStopOf(route), 'c');
        stopId.value = null;
        await tester.pump();
        expect(registry.initialStopOf(route), isNull);
      },
    );

    // 1C Ruling 160: a route keeps one initial stop per InitialFocus, so a
    // nested one that goes gives the route back the one around it, and one
    // that yields, an empty state's, never takes the screen's place.
    testWidgets(
      'a nested InitialFocus that goes gives its route back the stop of the one around it, and a yielding one never takes it (1C Ruling 160)',
      (tester) async {
        final inner = ValueNotifier<Widget?>(
          const InitialFocus(
            stopId: 'b',
            child: TestStop('b', size: Size(40, 40)),
          ),
        );
        addTearDown(inner.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'a',
            child: ValueListenableBuilder<Widget?>(
              valueListenable: inner,
              builder: (_, nested, _) => Column(
                children: [
                  const TestStop('a', size: Size(40, 40)),
                  ?nested,
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(find.byKey(TestStop.boxKey('a')));
        final registry = focusRegistryOf(context)!;
        final route = ModalRoute.of(context);
        // The nested one mounted last: it is the route's.
        expect(registry.initialStopOf(route), 'b');
        inner.value = null;
        await tester.pump();
        // It went: the route has the one around it again, and not none.
        expect(registry.initialStopOf(route), 'a');
        inner.value = yieldingInitialFocus(
          stopId: 'b',
          child: const TestStop('b', size: Size(40, 40)),
        );
        await tester.pump();
        expect(registry.initialStopOf(route), 'a');
        inner.value = null;
        await tester.pump();
        expect(registry.initialStopOf(route), 'a');
      },
    );

    // 1C Ruling 164: a yielding InitialFocus gives way only to a stop that is
    // there, read as it decides and as it offers.
    testWidgets(
      'a yielding InitialFocus that waits for its stop gives way as it offers, once the stop the route\'s own names has mounted (1C Ruling 164)',
      (tester) async {
        final on = ValueNotifier<bool>(false);
        addTearDown(on.dispose);
        await pumpNf(
          tester,
          InitialFocus(
            stopId: 'tab',
            child: ValueListenableBuilder<bool>(
              valueListenable: on,
              builder: (_, mounted, _) => Column(
                children: [
                  const TestStop('other', size: Size(40, 40)),
                  yieldingInitialFocus(
                    stopId: 'y',
                    child: mounted
                        ? const TestStop('y', size: Size(40, 40))
                        : const SizedBox(width: 40, height: 40),
                  ),
                  if (mounted) const TestStop('tab', size: Size(40, 40)),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        // Neither stop is there yet: both wait.
        expect(focusedStopId(), isNull);
        // Both mount in one frame: the route's own takes focus, and the
        // yielding one, offering after it, gives way.
        on.value = true;
        await tester.pumpAndSettle();
        expectFocus('tab');
      },
    );

    // Fix round 1: routes of an outer navigator (1D Ruling 41), keys going
    // down (1D Ruling 42), the tabs landing of the stop focused last (1D
    // Ruling 43), and a change of canPop.

    for (final (name, cover, focused) in <(String, Widget, String?)>[
      (
        'the player, which has no stop',
        const Focus(
          autofocus: true,
          debugLabel: 'player',
          child: SizedBox.expand(),
        ),
        null,
      ),
      (
        'a dialog',
        const Center(
          child: TestStop('ok', autofocus: true, size: Size(60, 40)),
        ),
        'ok',
      ),
    ]) {
      testWidgets(
        'a late stop never takes focus from $name, on a route of an outer navigator (1D Ruling 41)',
        (tester) async {
          final ready = Completer<void>();
          await pumpNf(
            tester,
            // The shell is a page of a navigator of its own, as in the app:
            // the tab's route is two navigators in from the app's.
            Navigator(
              pages: [
                MaterialPage<void>(
                  key: const ValueKey('/shell'),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const TestStop('rail', size: Size(40, 40)),
                      Expanded(
                        child: FocusGroup(
                          id: 'content',
                          kind: FocusGroupKind.panel,
                          child: _tab(
                            InitialFocus(
                              stopId: 'hero',
                              child: Column(
                                children: [
                                  const TestStop(
                                    'filter',
                                    autofocus: true,
                                    size: Size(40, 40),
                                  ),
                                  FutureBuilder<void>(
                                    future: ready.future,
                                    builder: (_, s) =>
                                        s.connectionState ==
                                            ConnectionState.done
                                        ? const TestStop(
                                            'hero',
                                            size: Size(40, 40),
                                          )
                                        : const SizedBox(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
            preset: FormFactorPreset.tv,
          );
          expectFocus('filter');
          // The page goes on the app's navigator, over the route that holds
          // the shell's navigator: the tab's route stays current in its own,
          // and so does the shell's.
          unawaited(
            Navigator.of(
              tester.element(find.byKey(TestStop.boxKey('rail'))),
              rootNavigator: true,
            ).push(MaterialPageRoute<void>(builder: (_) => cover)),
          );
          await tester.pumpAndSettle();
          ready.complete();
          await tester.pump();
          await tester.pump();
          expect(focusedStopId(), focused, reason: 'hero mounted behind it');
          if (focused == null) {
            expect(FocusManager.instance.primaryFocus?.debugLabel, 'player');
          }
        },
      );
    }

    testWidgets(
      'a shell restored under a root-level page leaves it its focus, and is entered when the page goes (1D Ruling 41)',
      (tester) async {
        final player = ValueNotifier<bool>(true);
        addTearDown(player.dispose);
        await pumpNf(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: player,
            builder: (_, p, _) => Navigator(
              pages: [
                MaterialPage<void>(
                  key: const ValueKey('/shell'),
                  child: Row(
                    children: [
                      const TestStop('rail', size: Size(40, 40)),
                      Expanded(
                        child: FocusGroup(
                          id: 'content',
                          kind: FocusGroupKind.panel,
                          child: Navigator(
                            requestFocus: false,
                            pages: const [
                              MaterialPage<void>(
                                key: ValueKey('/settings'),
                                child: InitialFocus(
                                  stopId: 'dev',
                                  child: TestStop('dev', size: Size(40, 40)),
                                ),
                              ),
                            ],
                            onDidRemovePage: (_) {},
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (p)
                  const MaterialPage<void>(
                    key: ValueKey('/player'),
                    child: Focus(
                      autofocus: true,
                      debugLabel: 'player',
                      child: SizedBox.expand(),
                    ),
                  ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pump();
        expect(focusedStopId(), isNull, reason: 'dev is behind the player');
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'player');
        player.value = false; // the player goes, and the shell turns current
        await tester.pumpAndSettle();
        expectFocus('dev');
      },
    );

    testWidgets(
      'a page that takes no focus, pushed over a shell whose tab has focus, is entered on its initial stop (1D Ruling 41)',
      (tester) async {
        await pumpNf(
          tester,
          Row(
            children: [
              const TestStop('rail', size: Size(40, 40)),
              Expanded(
                child: FocusGroup(
                  id: 'content',
                  kind: FocusGroupKind.panel,
                  child: _tab(
                    const TestStop(
                      'filter',
                      autofocus: true,
                      size: Size(40, 40),
                    ),
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('filter');
        // The page goes on the app's navigator and takes no focus itself.
        // filter keeps it, on the tab's route, which is still current in its
        // own navigator but no longer shown: it is no stop of another current
        // route, and the page takes focus.
        unawaited(
          Navigator.of(
            tester.element(find.byKey(TestStop.boxKey('rail'))),
            rootNavigator: true,
          ).push(
            MaterialPageRoute<void>(
              requestFocus: false,
              builder: (_) => const InitialFocus(
                stopId: 'play',
                child: Center(child: TestStop('play', size: Size(60, 40))),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expectFocus('play');
      },
    );

    testWidgets('Back drops a late offer (1D Ruling 42)', (tester) async {
      final ready = Completer<void>();
      await pumpNf(
        tester,
        InitialFocus(
          stopId: 'play',
          child: Column(
            children: [
              const TestStop('top', autofocus: true, size: Size(40, 40)),
              FutureBuilder<void>(
                future: ready.future,
                builder: (_, s) => s.connectionState == ConnectionState.done
                    ? const TestStop('play', size: Size(40, 40))
                    : const SizedBox(),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expectFocus('top');
      await tester.sendKeyEvent(
        LogicalKeyboardKey.goBack,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.escape,
      );
      ready.complete();
      await tester.pump();
      await tester.pump();
      expectFocus('top');
    });

    for (final (name, key) in _volumeKeys) {
      testWidgets(
        '$name going down leaves a late offer waiting (1D Ruling 52)',
        (tester) async {
          final show = ValueNotifier<bool>(false);
          addTearDown(show.dispose);
          await pumpNf(
            tester,
            InitialFocus(
              stopId: 'play',
              child: ValueListenableBuilder<bool>(
                valueListenable: show,
                builder: (_, s, _) => Column(
                  children: [
                    if (s) const TestStop('back', size: Size(40, 40)),
                    if (s) const TestStop('play', size: Size(40, 40)),
                  ],
                ),
              ),
            ),
            preset: FormFactorPreset.tv,
          );
          expect(focusedStopId(), isNull, reason: 'the screen is loading');
          await tester.sendKeyEvent(key, platform: 'android');
          show.value = true;
          await tester.pump();
          await tester.pump();
          expectFocus('play');
        },
      );
    }

    testWidgets(
      'the stop focused last gives way to the selected stop of its tabs group; the initial stop never does (1D Ruling 43)',
      (tester) async {
        final onTab = ValueNotifier<bool>(true);
        addTearDown(onTab.dispose);
        await pumpNf(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: onTab,
            builder: (_, tab, _) => Navigator(
              pages: [
                MaterialPage<void>(
                  key: ValueKey(tab ? '/tab' : '/other'),
                  child: tab
                      ? InitialFocus(
                          stopId: 't1',
                          child: FocusGroup(
                            id: 'tabs',
                            kind: FocusGroupKind.tabs,
                            selectedStopId: 't2',
                            child: Row(
                              children: [
                                for (var i = 1; i <= 3; i++)
                                  TestStop(
                                    't$i',
                                    order: i,
                                    size: const Size(60, 40),
                                  ),
                              ],
                            ),
                          ),
                        )
                      : const TestStop('other', size: Size(40, 40)),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('t1');
        onTab.value = false;
        await tester.pumpAndSettle();
        onTab.value =
            true; // a new route under the same page key: t1 is remembered
        await tester.pumpAndSettle();
        expectFocus('t2');
      },
    );

    testWidgets(
      'a late offer outlives a change to its route\'s canPop, which is no entry',
      (tester) async {
        final below = ValueNotifier<bool>(true);
        addTearDown(below.dispose);
        final ready = Completer<void>();
        await pumpNf(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: below,
            builder: (_, b, _) => Navigator(
              pages: [
                if (b)
                  const MaterialPage<void>(
                    key: ValueKey('/below'),
                    child: SizedBox(),
                  ),
                MaterialPage<void>(
                  key: const ValueKey('/top'),
                  child: InitialFocus(
                    stopId: 'play',
                    child: Column(
                      children: [
                        const TestStop(
                          'top',
                          autofocus: true,
                          size: Size(40, 40),
                        ),
                        FutureBuilder<void>(
                          future: ready.future,
                          builder: (_, s) =>
                              s.connectionState == ConnectionState.done
                              ? const TestStop('play', size: Size(40, 40))
                              : const SizedBox(),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('top');
        below.value = false; // the page below goes: /top can no longer pop
        await tester.pumpAndSettle();
        ready.complete();
        await tester.pump();
        await tester.pump();
        expectFocus('play');
      },
    );

    // The fix wave: a row lost in the frame that enters its page again (1D
    // Ruling 51). The page turns current as its menu closes, and the stop
    // focused last there, r3, is read as remembered; the recovery moves focus
    // from r3 to r4 in that frame, before the entry decides.

    testWidgets(
      'a row removed as its menu closes keeps the focus the recovery gives the next row (1D Ruling 51)',
      (tester) async {
        final rows = ValueNotifier<List<String>>(_sixRows);
        addTearDown(rows.dispose);
        await pumpNf(
          tester,
          _listPage(
            rows,
            onOk: (context, id) => unawaited(
              _openMenu(context, 'remove', (menu) {
                // The menu pops, and the row goes in the same frame.
                Navigator.of(menu).pop();
                rows.value = [...rows.value]..remove(id);
              }),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await _chooseOnR3(tester, 'remove');
        expectFocus('r4');
      },
    );

    testWidgets(
      'a row removed once its menu\'s answer is awaited keeps the focus the recovery gives the next row (1D Ruling 51)',
      (tester) async {
        final rows = ValueNotifier<List<String>>(_sixRows);
        addTearDown(rows.dispose);
        await pumpNf(
          tester,
          _listPage(
            rows,
            // As `final remove = await showNfMenu(...)`, then the removal.
            onOk: (context, id) async {
              final remove = await _openMenu(
                context,
                'remove',
                (menu) => Navigator.of(menu).pop(true),
              );
              if (remove ?? false) rows.value = [...rows.value]..remove(id);
            },
          ),
          preset: FormFactorPreset.tv,
        );
        await _chooseOnR3(tester, 'remove');
        expectFocus('r4');
      },
    );

    testWidgets(
      'a row turned busy as its menu closes keeps the focus the recovery gives the next row (1D Ruling 51)',
      (tester) async {
        final rows = ValueNotifier<List<String>>(_sixRows);
        final busy = ValueNotifier<String?>(null);
        addTearDown(rows.dispose);
        addTearDown(busy.dispose);
        await pumpNf(
          tester,
          _listPage(
            rows,
            busy: busy,
            onOk: (context, id) => unawaited(
              _openMenu(context, 'download', (menu) {
                // The menu pops, and the row turns busy in the same frame.
                Navigator.of(menu).pop();
                busy.value = id;
              }),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await _chooseOnR3(tester, 'download');
        expectFocus('r4');
      },
    );

    testWidgets(
      'on the first entry nothing is remembered, so a row autofocused on the page still gives way to the initial stop (1D Ruling 51)',
      (tester) async {
        final rows = ValueNotifier<List<String>>(_sixRows);
        addTearDown(rows.dispose);
        await pumpNf(
          tester,
          _listPage(rows, autofocus: 'r2'),
          preset: FormFactorPreset.tv,
        );
        expectFocus('header');
      },
    );

    testWidgets(
      'a route built anew under its page key goes back to the stop focused last there, though a stop of its own is autofocused (1D Ruling 51)',
      (tester) async {
        final onTab = ValueNotifier<bool>(true);
        addTearDown(onTab.dispose);
        await pumpNf(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: onTab,
            builder: (_, tab, _) => Navigator(
              pages: [
                MaterialPage<void>(
                  key: ValueKey(tab ? '/tab' : '/other'),
                  child: tab
                      ? const InitialFocus(
                          stopId: 'a1',
                          child: Column(
                            children: [
                              TestStop(
                                'a0',
                                autofocus: true,
                                size: Size(100, 40),
                              ),
                              TestStop('a1', size: Size(100, 40)),
                              TestStop('a2', size: Size(100, 40)),
                            ],
                          ),
                        )
                      : const TestStop('other', size: Size(40, 40)),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('a1');
        await press(tester, 'D');
        expectFocus('a2');
        onTab.value = false;
        await tester.pumpAndSettle();
        // A new route under the same page key: a0 takes focus as it mounts,
        // and a2, focused last there, is mounted.
        onTab.value = true;
        await tester.pumpAndSettle();
        expectFocus('a2');
      },
    );

    testWidgets(
      'a page whose stop focused last is gone, entered while focus is left on a route that is not shown, takes its initial stop (1D Ruling 51)',
      (tester) async {
        final details = ValueNotifier<List<String>?>(null);
        addTearDown(details.dispose);
        await pumpNf(
          tester,
          ValueListenableBuilder<List<String>?>(
            valueListenable: details,
            builder: (_, d, _) => Navigator(
              requestFocus: false, // a page takes no focus itself
              pages: [
                MaterialPage<void>(
                  key: const ValueKey('/shell'),
                  child: Row(
                    children: [
                      const TestStop('rail', size: Size(40, 40)),
                      Expanded(
                        child: FocusGroup(
                          id: 'content',
                          kind: FocusGroupKind.panel,
                          child: _tab(
                            const TestStop(
                              'filter',
                              autofocus: true,
                              size: Size(40, 40),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (d != null)
                  MaterialPage<void>(
                    key: const ValueKey('/details'),
                    child: InitialFocus(
                      stopId: 'play',
                      child: Column(
                        children: [
                          for (final id in d)
                            TestStop(id, size: const Size(60, 40)),
                        ],
                      ),
                    ),
                  ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('filter');
        details.value = ['play', 'more'];
        await tester.pumpAndSettle();
        expectFocus('play');
        await press(tester, 'D');
        expectFocus('more');
        details.value = null;
        await tester.pumpAndSettle();
        expectFocus('filter');
        // The page comes back under its key without more, the stop focused
        // last there. filter keeps focus behind it, on a route not shown.
        details.value = ['play'];
        await tester.pumpAndSettle();
        expectFocus('play');
      },
    );
  });

  group('requestEntry', () {
    testWidgets(
      'with a navigator in the group, it enters its current route on the stop focused last there, else its initial stop, else its first',
      (tester) async {
        for (final initial in [null, 'c2']) {
          final page = _column(['c0', 'c1', 'c2']);
          final engine = await _shell(
            tester,
            _tab(
              initial == null
                  ? page
                  : InitialFocus(stopId: initial, child: page),
            ),
          );
          expect(engine.requestEntry('content'), isTrue);
          await tester.pump();
          expectFocus(initial ?? 'c0');
          await press(tester, initial == null ? 'D' : 'U');
          expectFocus('c1');
          await _backToRail(tester, engine);
          expect(engine.requestEntry('content'), isTrue);
          await tester.pump();
          expectFocus('c1');
        }
      },
    );

    testWidgets('a stop that cannot take focus is passed over', (tester) async {
      final engine = await _shell(
        tester,
        _tab(
          InitialFocus(
            stopId: 'c1',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in ['c0', 'c1', 'c2'])
                  ExcludeFocus(
                    excluding: id != 'c2',
                    child: TestStop(id, size: const Size(100, 40)),
                  ),
              ],
            ),
          ),
        ),
      );
      expect(engine.requestEntry('content'), isTrue);
      await tester.pump();
      expectFocus('c2');
    });

    testWidgets(
      'of the navigator in the group, only its current route is entered',
      (tester) async {
        final engine = await _shell(
          tester,
          Navigator(
            requestFocus: false,
            pages: [
              MaterialPage<void>(
                key: const ValueKey('/a'),
                child: _column(['a0']),
              ),
              MaterialPage<void>(
                key: const ValueKey('/b'),
                child: _column(['b0']),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
        );
        expect(engine.requestEntry('content'), isTrue);
        await tester.pump();
        expectFocus('b0');
      },
    );

    testWidgets(
      'of navigators nested in one another, the route of the outermost is entered',
      (tester) async {
        final ready = ValueNotifier<bool>(false);
        addTearDown(ready.dispose);
        final engine = await _shell(
          tester,
          _tab(
            Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: ready,
                  builder: (_, r, _) => r
                      ? const TestStop('a0', size: Size(100, 40))
                      : const SizedBox(),
                ),
                Expanded(
                  child: Navigator(
                    requestFocus: false,
                    pages: [
                      MaterialPage<void>(
                        key: const ValueKey('/inner'),
                        child: _column(['b0']),
                      ),
                    ],
                    onDidRemovePage: (_) {},
                  ),
                ),
              ],
            ),
          ),
          railFocused: false,
        );
        // The inner route's stop registered before the outer route had any.
        // (The inner navigator's own autofocus took focus from the rail, as
        // a navigator does in a route where nothing has focus.)
        ready.value = true;
        await tester.pump();
        expect(engine.requestEntry('content'), isTrue);
        await tester.pump();
        expectFocus('a0');
      },
    );

    testWidgets(
      'of groups that share the id on current routes, the one on the outermost route is entered',
      (tester) async {
        final ready = ValueNotifier<bool>(false);
        addTearDown(ready.dispose);
        await pumpNf(
          tester,
          Column(
            children: [
              SizedBox(
                height: 200,
                child: Navigator(
                  requestFocus: false,
                  pages: [
                    MaterialPage<void>(
                      key: const ValueKey('/inner'),
                      child: FocusGroup(
                        id: 'content',
                        kind: FocusGroupKind.panel,
                        child: _column(['x0']),
                      ),
                    ),
                  ],
                  onDidRemovePage: (_) {},
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: ready,
                builder: (_, r, _) => r
                    ? FocusGroup(
                        id: 'content',
                        kind: FocusGroupKind.panel,
                        child: _column(['g0']),
                      )
                    : const SizedBox(),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        // The inner route's group registered before the outer route had any.
        ready.value = true;
        await tester.pump();
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('g0'))),
        );
        expect(engine.requestEntry('content'), isTrue);
        await tester.pump();
        expectFocus('g0');
      },
    );

    testWidgets(
      'without a navigator, it enters the group by its own entry: its remembered stop, else its first',
      (tester) async {
        final engine = await _shell(tester, _column(['g0', 'g1', 'g2']));
        expect(engine.requestEntry('content'), isTrue);
        await tester.pump();
        expectFocus('g0');
        await press(tester, 'DD');
        expectFocus('g2');
        await _backToRail(tester, engine);
        expect(engine.requestEntry('content'), isTrue);
        await tester.pump();
        expectFocus('g2');
      },
    );

    testWidgets(
      'a stop it lands on in a tabs group gives way to the selected stop, in the group or on the route of its navigator',
      (tester) async {
        final tabs = FocusGroup(
          id: 'tabs',
          kind: FocusGroupKind.tabs,
          selectedStopId: 't2',
          child: Row(
            children: [
              for (var i = 1; i <= 3; i++)
                TestStop('t$i', order: i, size: const Size(60, 40)),
            ],
          ),
        );
        for (final content in [tabs, _tab(tabs)]) {
          final engine = await _shell(tester, content);
          expect(engine.requestEntry('content'), isTrue);
          await tester.pump();
          expectFocus('t2');
        }
      },
    );

    testWidgets(
      'it never enters a group that is not on a current route, or that is not there',
      (tester) async {
        final engine = await _shell(tester, _column(['g0']));
        expect(engine.requestEntry('nowhere'), isFalse);
        unawaited(
          Navigator.of(tester.element(find.byKey(TestStop.boxKey('rail'))))
              .push(
                RawDialogRoute<void>(
                  pageBuilder: (_, _, _) => const Center(
                    child: TestStop('ok', autofocus: true, size: Size(60, 40)),
                  ),
                ),
              ),
        );
        await tester.pumpAndSettle();
        expectFocus('ok');
        expect(engine.requestEntry('content'), isFalse);
        await tester.pump();
        await tester.pump();
        expectFocus('ok');
      },
    );

    testWidgets(
      'it never enters a group on a route that a page of an outer navigator covers (1D Ruling 41)',
      (tester) async {
        final engine = await _shell(
          tester,
          _tab(
            FocusGroup(
              id: 'inner',
              kind: FocusGroupKind.panel,
              child: _column(['i0']),
            ),
          ),
        );
        unawaited(
          Navigator.of(
            tester.element(find.byKey(TestStop.boxKey('rail'))),
            rootNavigator: true,
          ).push(
            MaterialPageRoute<void>(
              builder: (_) => const Focus(
                autofocus: true,
                debugLabel: 'player',
                child: SizedBox.expand(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // The tab's route is still current in its own navigator.
        expect(engine.requestEntry('inner'), isFalse);
        await tester.pump();
        await tester.pump();
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'player');
      },
    );

    testWidgets(
      'Back drops a waiting request, so a focus the app gives after the frame stands (1D Ruling 42)',
      (tester) async {
        final show = ValueNotifier<bool>(false);
        addTearDown(show.dispose);
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Column(
                children: [
                  TestStop('railA', autofocus: true, size: Size(40, 40)),
                  TestStop('railB', size: Size(40, 40)),
                ],
              ),
              Expanded(
                child: FocusGroup(
                  id: 'content',
                  kind: FocusGroupKind.panel,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: show,
                    builder: (_, s, _) => s
                        ? const TestStop('card', size: Size(80, 80))
                        : const SizedBox(),
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('railA');
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('railA'))),
        );
        expect(engine.requestEntry('content'), isFalse);
        await tester.sendKeyEvent(
          LogicalKeyboardKey.goBack,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.escape,
        );
        // Back on the rail, as 1E's shell answers it: the default tab's
        // content mounts, and its rail item is focused after the frame.
        final railB = Focus.of(
          tester.element(find.byKey(TestStop.boxKey('railB'))),
        );
        show.value = true;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => railB.requestFocus(),
        );
        await tester.pump();
        await tester.pump();
        expectFocus('railB');
      },
    );

    // What becomes of a request that waits, between the request and the frame
    // that mounts a stop in the group. The keys go to the rail, which none of
    // them moves.
    for (final (name, before, between, focused)
        in <
          (
            String,
            Future<void> Function(WidgetTester)?,
            Future<void> Function(WidgetTester, FocusEngineController),
            String,
          )
        >[
          (
            'frames go by, and the stop is entered once it mounts',
            null,
            (t, _) async {
              for (var i = 0; i < 2; i++) {
                t.binding.scheduleFrame(); // a frame with nothing new in it
                await t.pump();
              }
            },
            'card',
          ),
          for (final (key, logical) in [
            ('a letter', LogicalKeyboardKey.keyA),
            ('Shift', LogicalKeyboardKey.shiftLeft),
            ('Back', LogicalKeyboardKey.goBack),
            ('Menu', LogicalKeyboardKey.contextMenu),
            ('OK', LogicalKeyboardKey.select),
          ])
            (
              '$key going down drops it (1D Ruling 42)',
              null,
              (t, _) => t.sendKeyEvent(
                logical,
                platform: 'android',
                // The test keyboard has no physical key for Go Back.
                physicalKey: logical == LogicalKeyboardKey.goBack
                    ? PhysicalKeyboardKey.escape
                    : null,
              ),
              'rail',
            ),
          for (final (key, logical) in _volumeKeys)
            (
              '$key going down keeps it (1D Ruling 52)',
              null,
              (t, _) => t.sendKeyEvent(logical, platform: 'android'),
              'card',
            ),
          for (final (key, logical) in [
            ('an arrow', LogicalKeyboardKey.arrowUp),
            ('OK', LogicalKeyboardKey.select),
          ])
            (
              '$key held from before keeps it: its repeats never count',
              (t) => t.sendKeyDownEvent(logical, platform: 'android'),
              (t, _) async {
                await t.sendKeyRepeatEvent(logical, platform: 'android');
                await t.sendKeyUpEvent(logical, platform: 'android');
              },
              'card',
            ),
          (
            'a later request that waits takes its place',
            null,
            (_, engine) async =>
                expect(engine.requestEntry('nowhere'), isFalse),
            'rail',
          ),
          (
            'a later request that enters at once takes its place',
            null,
            (t, engine) async {
              expect(engine.requestEntry('side'), isTrue);
              await t.pump();
            },
            'side',
          ),
          (
            'cancelEntry drops it (1D Ruling 55)',
            null,
            (t, engine) async {
              await t.pump(); // a frame while it waits
              engine.cancelEntry();
            },
            'rail',
          ),
        ]) {
      testWidgets('a request that waits: $name', (tester) async {
        final show = ValueNotifier<bool>(false);
        addTearDown(show.dispose);
        await pumpNf(
          tester,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TestStop('rail', autofocus: true, size: Size(40, 40)),
              Expanded(
                child: FocusGroup(
                  id: 'content',
                  kind: FocusGroupKind.panel,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: show,
                    builder: (_, s, _) => s
                        ? const TestStop('card', size: Size(80, 80))
                        : const SizedBox(),
                  ),
                ),
              ),
              const FocusGroup(
                id: 'side',
                kind: FocusGroupKind.panel,
                child: TestStop('side', size: Size(40, 40)),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        expectFocus('rail');
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('rail'))),
        );
        await before?.call(tester);
        expect(engine.requestEntry('content'), isFalse);
        await between(tester, engine);
        show.value = true;
        await tester.pump();
        expectFocus(focused);
      });
    }

    testWidgets(
      'cancelEntry with nothing waiting does nothing (1D Ruling 55)',
      (tester) async {
        final engine = await _shell(tester, _column(['g0', 'g1']));
        engine.cancelEntry(); // nothing was asked for
        await tester.pump();
        expectFocus('rail');
        expect(engine.requestEntry('content'), isTrue);
        engine.cancelEntry(); // the request entered at once
        await tester.pump();
        expectFocus('g0');
      },
    );

    testWidgets(
      'a request made after cancelEntry waits, and is entered once its stop mounts (1D Ruling 55)',
      (tester) async {
        final show = ValueNotifier<bool>(false);
        addTearDown(show.dispose);
        final engine = await _shell(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (_, s, _) => s
                ? const TestStop('card', size: Size(80, 80))
                : const SizedBox(),
          ),
        );
        expect(engine.requestEntry('content'), isFalse);
        await tester.pump(); // a frame while it waits
        engine.cancelEntry();
        await tester.pump(); // a frame with nothing waiting
        expect(engine.requestEntry('content'), isFalse);
        show.value = true;
        await tester.pump();
        expectFocus('card');
      },
    );
  });

  group('the pace of a request', () {
    testWidgets(
      'a request outside a press jumps, counts as a press of its own, and the next press is timed against the press before it',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                for (var i = 0; i < 20; i++)
                  TestStop(
                    'r$i',
                    autofocus: i == 1,
                    size: const Size(400, 200),
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(find.byKey(TestStop.boxKey('r0')));
        final engine = FocusEngine.of(context);
        final routeKey = FocusMemory.routeKeyOf(context);
        // r2 (400 to 600) is clipped: one press glides it to the centre.
        await press(tester, 'D', between: const Duration(milliseconds: 400));
        expectFocus('r2');
        expect(controller.offset, 500 - 270);
        expect(engine.debugLastPress.visited, greaterThan(0));
        expect(engine.debugLastPress.reveals, 1);
        expect(engine.focusStop(routeKey, 'r12'), isTrue);
        await tester.pump();
        expectFocus('r12');
        // r12 (2400 to 2600) is jumped to the centre, counted on its own.
        expect(controller.offset, 2500 - 270);
        expect(controller.position.activity, isA<IdleScrollActivity>());
        expect(
          engine.debugLastPress,
          const FocusPressStats(visited: 0, reveals: 1, jumped: true),
        );
        expect(engine.isRepeating, isFalse, reason: 'a request is not a move');
        // 50 ms after the request, 450 ms after the press before it: a single
        // press, which glides r13 (2600 to 2800) to the centre.
        await tester.pump(const Duration(milliseconds: 50));
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowDown,
          platform: 'android',
        );
        await tester.pump();
        expectFocus('r13');
        expect(engine.isRepeating, isFalse);
        expect(engine.debugLastPress.jumped, isFalse);
        expect(controller.position.activity, isNot(isA<IdleScrollActivity>()));
        await tester.pumpAndSettle();
        expect(controller.offset, 2700 - 270);
        // A run jumps; a request for the stop it ended on scrolls nothing and
        // counts nothing of the run's.
        await hold(tester, 'D', repeats: 2);
        expectFocus('r16');
        expect(engine.debugLastPress.jumped, isTrue);
        expect(engine.focusStop(routeKey, 'r16'), isTrue);
        await tester.pump();
        expect(
          engine.debugLastPress,
          const FocusPressStats(visited: 0, reveals: 0, jumped: false),
        );
      },
    );

    testWidgets(
      'a request made during a press is part of it, and keeps its pace',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        late final FocusEngineController engine;
        late final Object routeKey;
        await pumpNf(
          tester,
          Column(
            children: [
              FocusGroup(
                id: 'bar',
                kind: FocusGroupKind.row,
                onEdge: (d) =>
                    d == TraversalDirection.left &&
                    engine.focusStop(routeKey, 'r12'),
                child: const Row(
                  children: [
                    TestStop('bar', autofocus: true, size: Size(100, 40)),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: controller,
                  child: Column(
                    children: [
                      for (var i = 0; i < 20; i++)
                        TestStop('r$i', size: const Size(400, 100)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final context = tester.element(find.byKey(TestStop.boxKey('bar')));
        engine = FocusEngine.of(context);
        routeKey = FocusMemory.routeKeyOf(context);
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowLeft,
          platform: 'android',
        );
        await tester.pump();
        expectFocus('r12');
        expect(
          engine.debugLastPress.jumped,
          isFalse,
          reason: 'one press glides',
        );
        expect(controller.position.activity, isNot(isA<IdleScrollActivity>()));
        await tester.pumpAndSettle();
        // Row 12 spans 1200 to 1300, centred in the 500 dp view below the bar.
        expect(controller.offset, 1250 - 250);
      },
    );

    testWidgets(
      'a move made inside a press, as an onEdge may make, is part of that press',
      (tester) async {
        await pumpNf(
          tester,
          Column(
            children: [
              FocusGroup(
                id: 'bar',
                kind: FocusGroupKind.row,
                onEdge: (d) =>
                    d == TraversalDirection.left &&
                    FocusManager.instance.primaryFocus!.focusInDirection(
                      TraversalDirection.down,
                    ),
                child: const Row(
                  children: [
                    TestStop('bar', autofocus: true, size: Size(100, 40)),
                  ],
                ),
              ),
              const TestStop('below', size: Size(100, 40)),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('bar'))),
        );
        await press(tester, 'L');
        expectFocus('below');
        expect(
          engine.isRepeating,
          isFalse,
          reason: 'one press, not a second one 0 ms after the first',
        );
      },
    );

    testWidgets('a key repeat of Tab is part of a run, as one of an arrow is', (
      tester,
    ) async {
      await pumpNf(
        tester,
        Column(
          children: [
            for (var i = 0; i < 4; i++)
              TestStop('t$i', autofocus: i == 0, size: const Size(100, 40)),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      final engine = FocusEngine.of(
        tester.element(find.byKey(TestStop.boxKey('t0'))),
      );
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.tab,
        platform: 'android',
      );
      await tester.pump(const Duration(milliseconds: 400));
      expectFocus('t1');
      expect(engine.isRepeating, isFalse, reason: 'Tab going down');
      await tester.sendKeyRepeatEvent(
        LogicalKeyboardKey.tab,
        platform: 'android',
      );
      await tester.pump(const Duration(milliseconds: 400));
      expectFocus('t2');
      expect(
        engine.isRepeating,
        isTrue,
        reason: 'a key repeat of Tab, however long after the last move',
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.tab, platform: 'android');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'android');
      expectFocus('t3');
      expect(engine.isRepeating, isFalse, reason: 'Tab pressed again');
    });
  });
}

/// A column of stops of 100 × 40, one for each of [ids].
Widget _column(List<String> ids) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [for (final id in ids) TestStop(id, size: const Size(100, 40))],
);

/// A navigator of one page, keyed `/tab`, that takes no focus for its route
/// by itself, as a shell's does (1D Ruling 40).
Widget _tab(Widget page) => Navigator(
  requestFocus: false,
  pages: [MaterialPage<void>(key: const ValueKey('/tab'), child: page)],
  onDidRemovePage: (_) {},
);

/// Pumps a shell on a TV: the autofocused stop `rail` at the start, and
/// [content] beside it in the group `content`. Returns the engine, with the
/// rail focused unless [railFocused] says otherwise.
Future<FocusEngineController> _shell(
  WidgetTester tester,
  Widget content, {
  bool railFocused = true,
}) async {
  await pumpNf(
    tester,
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const TestStop('rail', autofocus: true, size: Size(40, 40)),
        Expanded(
          child: FocusGroup(
            id: 'content',
            kind: FocusGroupKind.panel,
            child: content,
          ),
        ),
      ],
    ),
    preset: FormFactorPreset.tv,
  );
  if (railFocused) expectFocus('rail');
  return FocusEngine.of(tester.element(find.byKey(TestStop.boxKey('rail'))));
}

/// Puts focus back on the rail.
Future<void> _backToRail(
  WidgetTester tester,
  FocusEngineController engine,
) async {
  final rail = tester.element(find.byKey(TestStop.boxKey('rail')));
  expect(engine.focusStop(FocusMemory.routeKeyOf(rail), 'rail'), isTrue);
  await tester.pump();
  expectFocus('rail');
}

/// The keys that set the device, not the screen: they end no wait (1D Ruling
/// 52).
const List<(String, LogicalKeyboardKey)> _volumeKeys = [
  ('Volume up', LogicalKeyboardKey.audioVolumeUp),
  ('Volume down', LogicalKeyboardKey.audioVolumeDown),
  ('Mute', LogicalKeyboardKey.audioVolumeMute),
];

/// The rows of a [_listPage] as it opens.
const List<String> _sixRows = ['r0', 'r1', 'r2', 'r3', 'r4', 'r5'];

/// A TV list page under `InitialFocus(stopId: 'header')`: `header`, then the
/// rows [rows] holds, in the list group `list`. Each row is keyed and
/// ordered, kept out of focus while [busy] names it and autofocused when
/// [autofocus] names it. OK on a row calls [onOk] with a context on the
/// page's route and the row's id.
Widget _listPage(
  ValueNotifier<List<String>> rows, {
  ValueNotifier<String?>? busy,
  String? autofocus,
  void Function(BuildContext context, String id)? onOk,
}) => InitialFocus(
  stopId: 'header',
  child: Column(
    children: [
      const TestStop('header', size: Size(40, 40)),
      ListenableBuilder(
        listenable: Listenable.merge([rows, busy]),
        builder: (context, _) => FocusGroup(
          id: 'list',
          kind: FocusGroupKind.list,
          child: Column(
            children: [
              for (final (i, id) in rows.value.indexed)
                ExcludeFocus(
                  key: ValueKey(id),
                  excluding: id == busy?.value,
                  child: TestStop(
                    id,
                    order: i,
                    autofocus: id == autofocus,
                    size: const Size(200, 40),
                    onActivate: onOk == null ? null : () => onOk(context, id),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  ),
);

/// Opens a menu over the route of [context], as an options menu opens: a
/// dialog route whose one stop, `menu.<action>`, takes focus, and whose OK
/// calls [onOk] with a context on the menu's route. It completes with what
/// the menu pops with.
Future<bool?> _openMenu(
  BuildContext context,
  String action,
  void Function(BuildContext menu) onOk,
) => Navigator.of(context).push<bool>(
  RawDialogRoute<bool>(
    pageBuilder: (menu, _, _) => Center(
      child: TestStop(
        'menu.$action',
        autofocus: true,
        size: const Size(80, 40),
        onActivate: () => onOk(menu),
      ),
    ),
  ),
);

/// On a [_listPage] entered on its header: moves down to r3, opens its menu
/// with OK and chooses the menu's `menu.<action>` with OK, then lets the menu
/// close.
Future<void> _chooseOnR3(WidgetTester tester, String action) async {
  expectFocus('header');
  await press(tester, 'DDDD');
  expectFocus('r3');
  await press(tester, 'O');
  await tester.pumpAndSettle();
  expectFocus('menu.$action');
  await press(tester, 'O');
  await tester.pumpAndSettle();
}

/// A stop that asks for focus once its first frame is done, as a shell
/// focuses its rail after a frame.
class _FocusedAfterFrame extends StatefulWidget {
  const _FocusedAfterFrame(this.id);

  final String id;

  @override
  State<_FocusedAfterFrame> createState() => _FocusedAfterFrameState();
}

class _FocusedAfterFrameState extends State<_FocusedAfterFrame> {
  final FocusNode _node = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _node.requestFocus());
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusStop(
    id: widget.id,
    focusNode: _node,
    child: Focus(
      focusNode: _node,
      child: const SizedBox(width: 40, height: 40),
    ),
  );
}
