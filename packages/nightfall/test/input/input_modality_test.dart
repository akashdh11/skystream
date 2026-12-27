import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        kLongPressTimeout;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

Future<BuildContext> _pump(
  WidgetTester tester, {
  bool television = false,
  Duration? longPress,
}) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      home: InputModalityScope(
        television: television,
        longPressTimeout: longPress,
        child: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox.expand();
          },
        ),
      ),
    ),
  );
  return ctx;
}

void main() {
  testWidgets('phone: hidden until a steering key, hidden again by a tap', (
    tester,
  ) async {
    final ctx = await _pump(tester);
    expect(InputModality.of(ctx).focusVisible, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(
      InputModality.of(ctx).focusVisible,
      isFalse,
      reason: 'typing never reveals focus',
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(
      InputModality.of(ctx).focusVisible,
      isFalse,
      reason: 'a shortcut never reveals focus',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(InputModality.of(ctx).focusVisible, isTrue);
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTraditional,
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    expect(InputModality.of(ctx).focusVisible, isFalse);
    expect(
      FocusManager.instance.highlightStrategy,
      FocusHighlightStrategy.alwaysTouch,
    );
  });

  testWidgets(
    'TV: visible from the first frame, also when learnt late; an air-mouse press hides it until the next D-pad key',
    (tester) async {
      await _pump(tester);
      // The device profile arrived after the first frame.
      final ctx = await _pump(tester, television: true);
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isTrue);
      expect(InputModality.of(ctx).television, isTrue);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(const Offset(10, 10));
      await mouse.up();
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isTrue);
    },
  );

  testWidgets(
    'reapplyHighlightStrategy undoes another scope resetting the strategy',
    (tester) async {
      await _pump(tester, television: true);
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;
      InputModalityScope.reapplyHighlightStrategy();
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
    },
  );

  testWidgets('the long-press time defaults per platform; a given value wins', (
    tester,
  ) async {
    expect(
      InputModality.of(await _pump(tester)).longPressTimeout,
      switch (defaultTargetPlatform) {
        TargetPlatform.android => const Duration(milliseconds: 400),
        TargetPlatform.iOS => const Duration(milliseconds: 500),
        _ => kLongPressTimeout,
      },
    );
    expect(
      InputModality.of(
        await _pump(tester, longPress: const Duration(milliseconds: 600)),
      ).longPressTimeout,
      const Duration(milliseconds: 600),
    );
  }, variant: TargetPlatformVariant.all());

  // The tests below pin behaviour the brief and the plan state in prose and
  // the four above leave open.

  group('which keys show focus', () {
    // Arrows, Tab, Enter, numpad Enter, Space, Select, PgUp, PgDn, Home, End and
    // the game buttons A, X, Y, Select and Start.
    final steering = <LogicalKeyboardKey>[
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.pageUp,
      LogicalKeyboardKey.pageDown,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.end,
      LogicalKeyboardKey.gameButtonA,
      LogicalKeyboardKey.gameButtonX,
      LogicalKeyboardKey.gameButtonY,
      LogicalKeyboardKey.gameButtonSelect,
      LogicalKeyboardKey.gameButtonStart,
    ];
    // Typing, Back, the volume and media keys, the Menu key, game button B and
    // a lone modifier or function key.
    final others = <LogicalKeyboardKey>[
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.audioVolumeUp,
      LogicalKeyboardKey.audioVolumeDown,
      LogicalKeyboardKey.audioVolumeMute,
      LogicalKeyboardKey.mediaPlayPause,
      LogicalKeyboardKey.mediaPlay,
      LogicalKeyboardKey.contextMenu,
      LogicalKeyboardKey.gameButtonB,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.f10,
    ];

    testWidgets('each steering key shows it, and a tap hides it again', (
      tester,
    ) async {
      final ctx = await _pump(tester);
      for (final key in steering) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(
          InputModality.of(ctx).focusVisible,
          isTrue,
          reason: '${key.debugName} shows focus',
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        expect(
          InputModality.of(ctx).focusVisible,
          isFalse,
          reason: 'a tap after ${key.debugName}',
        );
      }
    });

    testWidgets('no other key changes it, hidden or shown', (tester) async {
      final ctx = await _pump(tester);
      for (final key in others) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(
          InputModality.of(ctx).focusVisible,
          isFalse,
          reason: '${key.debugName} while hidden',
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      for (final key in others) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(
          InputModality.of(ctx).focusVisible,
          isTrue,
          reason: '${key.debugName} while shown',
        );
      }
    });

    testWidgets(
      'Ctrl, Alt or Meta held makes a steering key a shortcut; Shift does not',
      (tester) async {
        final ctx = await _pump(tester);
        for (final modifier in [
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.controlRight,
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.altRight,
          LogicalKeyboardKey.metaLeft,
          LogicalKeyboardKey.metaRight,
        ]) {
          await tester.sendKeyDownEvent(modifier);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.sendKeyUpEvent(modifier);
          await tester.pump();
          expect(
            InputModality.of(ctx).focusVisible,
            isFalse,
            reason: '${modifier.debugName} + Down',
          );
        }
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(
          InputModality.of(ctx).focusVisible,
          isTrue,
          reason: 'Shift + Tab steers',
        );
      },
    );

    testWidgets('only a key going down counts, not one coming up', (
      tester,
    ) async {
      final ctx = await _pump(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      // A shortcut, which shows nothing.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      // Ctrl is up by now, so only a key going down could show focus.
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isFalse);
    });

    testWidgets('a key is never handled, so the platform still gets it', (
      tester,
    ) async {
      await _pump(tester);
      // A handler that returned true would tell Android that Flutter had used
      // the key, and the system would not see it: no volume, no media keys.
      for (final key in [
        LogicalKeyboardKey.gameButtonStart,
        LogicalKeyboardKey.audioVolumeUp,
      ]) {
        expect(
          await tester.sendKeyDownEvent(key),
          isFalse,
          reason: key.debugName,
        );
        await tester.sendKeyUpEvent(key);
      }
    });
  });

  group('which presses hide focus', () {
    testWidgets('a mouse moving or its wheel turning does not', (tester) async {
      final ctx = await _pump(tester, television: true);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(5, 5));
      await mouse.moveTo(const Offset(40, 40));
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(40, 40),
          scrollDelta: Offset(0, 50),
        ),
      );
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isTrue);
    });

    testWidgets('a press does as it goes down, not when it is released', (
      tester,
    ) async {
      final ctx = await _pump(tester, television: true);
      final touch = await tester.startGesture(const Offset(10, 10));
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isFalse);
      await touch.up();
    });

    testWidgets('a press that a modal barrier takes still does', (
      tester,
    ) async {
      final ctx = await _pump(tester, television: true);
      unawaited(
        Navigator.of(ctx).push<void>(
          PageRouteBuilder<void>(
            opaque: false,
            barrierDismissible: true,
            barrierColor: Colors.black54,
            pageBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(InputModality.of(ctx).focusVisible, isTrue);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(InputModality.of(ctx).focusVisible, isFalse);
    });
  });

  group('television', () {
    // The form factor above the scope, when there is one, and what the first
    // build under the scope and every later one saw.
    Widget app({
      required bool? formFactorIsTv,
      bool? television,
      required List<InputModality> seen,
    }) {
      final scope = InputModalityScope(
        television: television,
        child: Builder(
          builder: (c) {
            seen.add(InputModality.of(c));
            return const SizedBox.expand();
          },
        ),
      );
      return MaterialApp(
        home: formFactorIsTv == null
            ? scope
            : FormFactorScope(
                isTv: formFactorIsTv,
                isDesktopOs: false,
                child: scope,
              ),
      );
    }

    testWidgets('shows focus in the very first frame it is built', (
      tester,
    ) async {
      final seen = <InputModality>[];
      await tester.pumpWidget(
        app(formFactorIsTv: null, television: true, seen: seen),
      );
      expect(seen.single.focusVisible, isTrue);
      expect(seen.single.television, isTrue);
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
    });

    testWidgets(
      'when not given, follows the form factor above, and is false without one',
      (tester) async {
        for (final (isTv, expected) in [
          (true, true),
          (false, false),
          (null, false),
        ]) {
          final seen = <InputModality>[];
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(app(formFactorIsTv: isTv, seen: seen));
          expect(
            seen.first.television,
            expected,
            reason: 'television, form factor isTv: $isTv',
          );
          expect(
            seen.first.focusVisible,
            expected,
            reason: 'in the first frame, form factor isTv: $isTv',
          );
        }
      },
    );

    testWidgets('when given, wins over the form factor', (tester) async {
      final seen = <InputModality>[];
      await tester.pumpWidget(
        app(formFactorIsTv: true, television: false, seen: seen),
      );
      expect((seen.last.television, seen.last.focusVisible), (false, false));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        app(formFactorIsTv: false, television: true, seen: seen),
      );
      expect((seen.last.television, seen.last.focusVisible), (true, true));
    });

    testWidgets(
      'learnt late from the form factor, shows focus once the frame is done',
      (tester) async {
        final seen = <InputModality>[];
        await tester.pumpWidget(app(formFactorIsTv: false, seen: seen));
        expect(seen.last.focusVisible, isFalse);
        await tester.pumpWidget(app(formFactorIsTv: true, seen: seen));
        await tester.pump();
        expect((seen.last.television, seen.last.focusVisible), (true, true));
        expect(
          FocusManager.instance.highlightStrategy,
          FocusHighlightStrategy.alwaysTraditional,
        );
      },
    );

    testWidgets('one that stops being a television leaves focus as it was', (
      tester,
    ) async {
      final seen = <InputModality>[];
      await tester.pumpWidget(app(formFactorIsTv: true, seen: seen));
      await tester.pumpWidget(app(formFactorIsTv: false, seen: seen));
      await tester.pump();
      expect((seen.last.television, seen.last.focusVisible), (false, true));
    });

    testWidgets(
      'learnt late, flips without telling the focus manager in the middle of a build',
      (tester) async {
        // A widget outside the rebuilt subtree that redraws when the highlight
        // mode changes, as Material's ink does. Telling it in the middle of the
        // rebuild below would be an error.
        late StateSetter rebuild;
        var television = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Column(
              children: [
                const _HighlightListener(),
                StatefulBuilder(
                  builder: (context, setState) {
                    rebuild = setState;
                    return InputModalityScope(
                      television: television,
                      child: const SizedBox(),
                    );
                  },
                ),
              ],
            ),
          ),
        );
        expect(_HighlightListener.notified, 0);
        rebuild(() => television = true);
        await tester.pump();
        await tester.pump();
        expect(
          FocusManager.instance.highlightStrategy,
          FocusHighlightStrategy.alwaysTraditional,
        );
        expect(_HighlightListener.notified, 1);
      },
    );
  });

  group('the highlight strategy', () {
    testWidgets('is set when the scope mounts and handed back when it leaves', (
      tester,
    ) async {
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.automatic,
      );
      await _pump(tester);
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTouch,
      );
      await tester.pumpWidget(const SizedBox());
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.automatic,
      );
      await _pump(tester, television: true);
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
      await tester.pumpWidget(const SizedBox());
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.automatic,
      );
    });

    testWidgets('is not reset by a scope that another has replaced', (
      tester,
    ) async {
      Widget app(String key, {required bool television}) => MaterialApp(
        home: InputModalityScope(
          key: ValueKey(key),
          television: television,
          child: const SizedBox(),
        ),
      );
      await tester.pumpWidget(app('first', television: false));
      // The second scope mounts, then the first is disposed.
      await tester.pumpWidget(app('second', television: true));
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;
      InputModalityScope.reapplyHighlightStrategy();
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
        reason: 'the second scope is the active one',
      );
    });

    testWidgets(
      'reapplyHighlightStrategy gives the active scope its strategy, shown or hidden',
      (tester) async {
        await _pump(tester);
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic;
        InputModalityScope.reapplyHighlightStrategy();
        expect(
          FocusManager.instance.highlightStrategy,
          FocusHighlightStrategy.alwaysTouch,
        );
      },
    );

    testWidgets('reapplyHighlightStrategy does nothing with no scope mounted', (
      tester,
    ) async {
      await _pump(tester);
      await tester.pumpWidget(const SizedBox());
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      InputModalityScope.reapplyHighlightStrategy();
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
    });
  });

  group('without a scope', () {
    testWidgets(
      'focus shows unless the framework is in touch mode, and it is not a television',
      (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (c) {
                ctx = c;
                return const SizedBox();
              },
            ),
          ),
        );
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        expect(InputModality.of(ctx).focusVisible, isTrue);
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTouch;
        expect(InputModality.of(ctx).focusVisible, isFalse);
        expect(InputModality.of(ctx).television, isFalse);
      },
    );

    testWidgets('the long-press time is the platform default', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(
        InputModality.of(ctx).longPressTimeout,
        switch (defaultTargetPlatform) {
          TargetPlatform.android => const Duration(milliseconds: 400),
          TargetPlatform.iOS => const Duration(milliseconds: 500),
          _ => kLongPressTimeout,
        },
      );
    }, variant: TargetPlatformVariant.all());
  });

  group('the value', () {
    setUp(() => _Probe.builds = 0);

    testWidgets('reaches dependents when it changes, and only then', (
      tester,
    ) async {
      Widget app({bool television = false, Duration? longPress}) => MaterialApp(
        home: InputModalityScope(
          television: television,
          longPressTimeout: longPress,
          child: const _Probe(),
        ),
      );
      await tester.pumpWidget(app());
      expect(_Probe.builds, 1);
      await tester.pumpWidget(app());
      expect(_Probe.builds, 1, reason: 'the scope rebuilt with the same value');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_Probe.builds, 2, reason: 'focus shown');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_Probe.builds, 2, reason: 'already shown');

      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(_Probe.builds, 3, reason: 'focus hidden');
      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      expect(_Probe.builds, 3, reason: 'already hidden');

      await tester.pumpWidget(
        app(longPress: const Duration(milliseconds: 700)),
      );
      expect(_Probe.builds, 4, reason: 'a new long-press time');
      await tester.pumpWidget(
        app(longPress: const Duration(milliseconds: 700)),
      );
      expect(_Probe.builds, 4, reason: 'the same long-press time');

      await tester.pumpWidget(
        app(television: true, longPress: const Duration(milliseconds: 700)),
      );
      expect(_Probe.builds, 5, reason: 'a television is known at once');
      await tester.pump();
      expect(_Probe.builds, 6, reason: 'and focus is shown after the frame');
    });

    test('is equal to another with the same three fields', () {
      const base = InputModality(
        focusVisible: true,
        television: false,
        longPressTimeout: Duration(milliseconds: 400),
      );
      const same = InputModality(
        focusVisible: true,
        television: false,
        longPressTimeout: Duration(milliseconds: 400),
      );
      expect(base, same);
      expect(base.hashCode, same.hashCode);
      expect(
        base,
        isNot(
          const InputModality(
            focusVisible: false,
            television: false,
            longPressTimeout: Duration(milliseconds: 400),
          ),
        ),
      );
      expect(
        base,
        isNot(
          const InputModality(
            focusVisible: true,
            television: true,
            longPressTimeout: Duration(milliseconds: 400),
          ),
        ),
      );
      expect(
        base,
        isNot(
          const InputModality(
            focusVisible: true,
            television: false,
            longPressTimeout: Duration(milliseconds: 500),
          ),
        ),
      );
    });
  });

  // c19 (plan 3C, Ruling 3C-13): a widget that needs one part of the modality
  // depends on that part alone.
  group('one part of the modality', () {
    testWidgets(
      "televisionOf rebuilds its dependent once when the scope's television turns from false to true, and not when focus visibility flips; of rebuilds for both",
      (tester) async {
        var television = 0;
        var whole = 0;
        // Built once, so the scope hands down the same children and a probe
        // rebuilds only when what it depends on changes.
        final probes = Column(
          children: [
            Builder(
              builder: (context) {
                television++;
                InputModality.televisionOf(context);
                return const SizedBox();
              },
            ),
            Builder(
              builder: (context) {
                whole++;
                InputModality.of(context);
                return const SizedBox();
              },
            ),
          ],
        );
        Widget app({required bool tv}) => MaterialApp(
          home: InputModalityScope(television: tv, child: probes),
        );
        await tester.pumpWidget(app(tv: false));
        expect((television, whole), (1, 1));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        expect(
          (television, whole),
          (1, 3),
          reason: 'focus shown, then hidden: [televisionOf, of]',
        );
        await tester.pumpWidget(app(tv: true));
        // A TV learnt late shows focus once the frame is done.
        await tester.pump();
        expect(television, 2, reason: 'a TV, once');
        expect(whole, 5, reason: 'a TV, then focus shown');
      },
    );

    testWidgets(
      'focusVisibleOf follows a steering key and a pointer press, and rebuilds nothing on a change of television alone',
      (tester) async {
        var builds = 0;
        late bool shown;
        final probe = Builder(
          builder: (context) {
            builds++;
            shown = InputModality.focusVisibleOf(context);
            return const SizedBox.expand();
          },
        );
        Widget app({required bool tv}) => MaterialApp(
          home: InputModalityScope(television: tv, child: probe),
        );
        await tester.pumpWidget(app(tv: false));
        expect((builds, shown), (1, false));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect((builds, shown), (2, true), reason: 'a steering key');
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        expect((builds, shown), (3, false), reason: 'a pointer press');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect((builds, shown), (4, true));
        // Focus shows already, so the device turning out to be a TV, and then
        // not one, changes the television alone.
        await tester.pumpWidget(app(tv: true));
        await tester.pump();
        expect((builds, shown), (4, true), reason: 'a TV');
        await tester.pumpWidget(app(tv: false));
        await tester.pump();
        expect((builds, shown), (4, true), reason: 'no longer a TV');
      },
    );

    testWidgets(
      'with no scope, televisionOf is false and focusVisibleOf follows the highlight mode',
      (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (c) {
                ctx = c;
                return const SizedBox();
              },
            ),
          ),
        );
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        expect(InputModality.televisionOf(ctx), isFalse);
        expect(InputModality.focusVisibleOf(ctx), isTrue);
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTouch;
        expect(InputModality.televisionOf(ctx), isFalse);
        expect(InputModality.focusVisibleOf(ctx), isFalse);
      },
    );
  });

  group('a scope that leaves the tree', () {
    testWidgets('stops listening to presses', (tester) async {
      final router = GestureBinding.instance.pointerRouter;
      final before = router.debugGlobalRouteCount;
      await _pump(tester, television: true);
      expect(router.debugGlobalRouteCount, before + 1);
      await tester.pumpWidget(const SizedBox());
      expect(router.debugGlobalRouteCount, before);
      // A scope that still listened would call setState after dispose.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
    });

    testWidgets('stops listening to keys', (tester) async {
      await _pump(tester);
      await tester.pumpWidget(const SizedBox());
      // A scope that still listened would call setState after dispose.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    });
  });

  // revealFocus (1C Ruling 126): a keyboard action the scope cannot see as one
  // shows focus, as a steering key does.
  group('revealFocus', () {
    testWidgets(
      'makes focus visible, and the framework follows; a press hides it again',
      (tester) async {
        final ctx = await _pump(tester);
        expect(InputModality.of(ctx).focusVisible, isFalse);
        expect(
          FocusManager.instance.highlightStrategy,
          FocusHighlightStrategy.alwaysTouch,
        );
        InputModalityScope.revealFocus(ctx);
        await tester.pump();
        expect(InputModality.of(ctx).focusVisible, isTrue);
        expect(
          FocusManager.instance.highlightStrategy,
          FocusHighlightStrategy.alwaysTraditional,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        expect(InputModality.of(ctx).focusVisible, isFalse);
      },
    );

    testWidgets(
      'does nothing when focus is visible already: nothing rebuilds',
      (tester) async {
        _Probe.builds = 0;
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            home: InputModalityScope(
              child: Builder(
                builder: (c) {
                  ctx = c;
                  return const _Probe();
                },
              ),
            ),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(InputModality.of(ctx).focusVisible, isTrue);
        final builds = _Probe.builds;
        InputModalityScope.revealFocus(ctx);
        await tester.pump();
        expect(_Probe.builds, builds);
      },
    );

    testWidgets('reaches the nearest scope, and no other', (tester) async {
      late BuildContext outer;
      late BuildContext inner;
      await tester.pumpWidget(
        MaterialApp(
          home: InputModalityScope(
            child: Builder(
              builder: (c) {
                outer = c;
                return InputModalityScope(
                  child: Builder(
                    builder: (c) {
                      inner = c;
                      return const SizedBox();
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );
      InputModalityScope.revealFocus(inner);
      await tester.pump();
      expect(InputModality.of(inner).focusVisible, isTrue);
      expect(InputModality.of(outer).focusVisible, isFalse);
    });

    testWidgets('does nothing with no scope above', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      InputModalityScope.revealFocus(ctx);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a TV it shows focus again after a pointer has hidden it', (
      tester,
    ) async {
      final ctx = await _pump(tester, television: true);
      expect(InputModality.of(ctx).focusVisible, isTrue);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isFalse);
      InputModalityScope.revealFocus(ctx);
      await tester.pump();
      expect(InputModality.of(ctx).focusVisible, isTrue);
    });
  });

  // hideFocus: a touch the scope cannot see as one, as a tap on iOS's status
  // bar, hides focus, as the press of a pointer does.
  group('hideFocus', () {
    testWidgets(
      'hides focus, and the framework follows; a steering key shows it again',
      (tester) async {
        final ctx = await _pump(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(InputModality.of(ctx).focusVisible, isTrue);
        InputModalityScope.hideFocus(ctx);
        await tester.pump();
        expect(InputModality.of(ctx).focusVisible, isFalse);
        expect(
          FocusManager.instance.highlightStrategy,
          FocusHighlightStrategy.alwaysTouch,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(InputModality.of(ctx).focusVisible, isTrue);
      },
    );

    testWidgets('does nothing with no scope above', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      InputModalityScope.hideFocus(ctx);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}

/// A widget that counts its builds and asks for the modality in each.
class _Probe extends StatelessWidget {
  const _Probe();

  static int builds = 0;

  @override
  Widget build(BuildContext context) {
    builds++;
    InputModality.of(context);
    return const SizedBox.expand();
  }
}

/// A widget that redraws whenever the framework's highlight mode changes, as
/// Material's ink does.
class _HighlightListener extends StatefulWidget {
  const _HighlightListener();

  static int notified = 0;

  @override
  State<_HighlightListener> createState() => _HighlightListenerState();
}

class _HighlightListenerState extends State<_HighlightListener> {
  @override
  void initState() {
    super.initState();
    _HighlightListener.notified = 0;
    FocusManager.instance.addHighlightModeListener(_onMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onMode);
    super.dispose();
  }

  void _onMode(FocusHighlightMode mode) =>
      setState(() => _HighlightListener.notified++);

  @override
  Widget build(BuildContext context) => const SizedBox();
}
