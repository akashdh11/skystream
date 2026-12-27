import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kLongPressTimeout, kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

const _card = Key('card');
const _box = SizedBox(key: _card, width: 100, height: 100);

/// A region around [child] that says what it was asked for: `options` for a
/// key, `options at x,y` for a pointer.
Widget _region(
  List<String> calls, {
  Widget child = _box,
  VoidCallback? onActivate,
  ValueChanged<bool>? onHeldChanged,
}) => OptionsRegion(
  onOptions: (at) => calls.add(
    at == null ? 'options' : 'options at ${at.dx.round()},${at.dy.round()}',
  ),
  onActivate: onActivate,
  onHeldChanged: onHeldChanged,
  child: child,
);

/// A region on a screen whose system long-press time is 400 ms.
Widget _app(List<String> calls, {required bool television}) => MaterialApp(
  home: InputModalityScope(
    television: television,
    longPressTimeout: const Duration(milliseconds: 400),
    child: Center(child: _region(calls)),
  ),
);

String _optionsAt(Offset spot) =>
    'options at ${spot.dx.round()},${spot.dy.round()}';

/// A focus target that is neither the card nor a region.
Widget _stop(FocusNode node, {bool autofocus = false}) => Focus(
  focusNode: node,
  autofocus: autofocus,
  child: const SizedBox(width: 100, height: 100),
);

/// Records the haptics the platform is asked for, until the test ends.
List<String> _recordHaptics(WidgetTester tester) {
  final haptics = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method.startsWith('HapticFeedback')) haptics.add(call.method);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return haptics;
}

void main() {
  testWidgets(
    'right click reports the pointer; a touch held for the system time asks once, with a haptic',
    (tester) async {
      final calls = <String>[];
      final haptics = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method.startsWith('HapticFeedback')) {
            haptics.add(call.method);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: InputModalityScope(
            longPressTimeout: const Duration(milliseconds: 400),
            child: Center(
              child: OptionsRegion(
                onOptions: (at) => calls.add(
                  at == null
                      ? 'options'
                      : 'at ${at.dx.round()},${at.dy.round()}',
                ),
                child: const SizedBox(
                  key: Key('card'),
                  width: 100,
                  height: 100,
                ),
              ),
            ),
          ),
        ),
      );
      final centre = tester.getCenter(find.byKey(const Key('card')));
      final at = 'at ${centre.dx.round()},${centre.dy.round()}';
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await mouse.down(centre);
      await mouse.up();
      final touch = await tester.startGesture(centre);
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, [at], reason: 'not before the system time');
      await tester.pump(const Duration(milliseconds: 150));
      await touch.up();
      expect(calls, [at, at]);
      expect(haptics, contains('HapticFeedback.vibrate'));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  // The tests below pin what the brief and the plan state in prose and the
  // test above leaves open.

  group('the pointer', () {
    testWidgets(
      'a right click reports where the pointer is, not the centre, and is no tap for what is inside',
      (tester) async {
        final calls = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: _region(
                calls,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => calls.add('tap'),
                  child: _box,
                ),
              ),
            ),
          ),
        );
        final spot =
            tester.getTopLeft(find.byKey(_card)) + const Offset(10, 20);
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await mouse.down(spot);
        await mouse.up();
        expect(calls, [_optionsAt(spot)]);
      },
    );

    testWidgets(
      'a touch released before the system time is a tap and asks nothing; one held past it asks, where it landed, and is no tap',
      (tester) async {
        final calls = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: InputModalityScope(
              longPressTimeout: const Duration(milliseconds: 400),
              child: Center(
                child: _region(
                  calls,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => calls.add('tap'),
                    child: _box,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byType(OptionsRegion));
        expect(calls, ['tap']);
        calls.clear();
        final spot =
            tester.getTopLeft(find.byKey(_card)) + const Offset(10, 20);
        await tester.longPressAt(spot);
        expect(calls, [_optionsAt(spot)]);
        calls.clear();
        // One that doesn't say what it is comes from an app that helps the person,
        // as Voice Access does.
        await tester.longPressAt(spot, kind: PointerDeviceKind.unknown);
        expect(calls, [_optionsAt(spot)]);
      },
    );

    testWidgets(
      'the long-press haptic plays once for a long press and not for a right click',
      (tester) async {
        final haptics = _recordHaptics(tester);
        await tester.pumpWidget(
          MaterialApp(home: Center(child: _region(<String>[]))),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await mouse.down(tester.getCenter(find.byKey(_card)));
        await mouse.up();
        expect(haptics, isEmpty);
        await tester.longPress(find.byType(OptionsRegion));
        expect(haptics, ['HapticFeedback.vibrate']);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('with no scope above, the platform default time decides', (
      tester,
    ) async {
      final calls = <String>[];
      await tester.pumpWidget(MaterialApp(home: Center(child: _region(calls))));
      final time = switch (defaultTargetPlatform) {
        TargetPlatform.android => const Duration(milliseconds: 400),
        TargetPlatform.iOS => const Duration(milliseconds: 500),
        _ => kLongPressTimeout,
      };
      const margin = Duration(milliseconds: 50);
      final touch = await tester.startGesture(
        tester.getCenter(find.byKey(_card)),
      );
      await tester.pump(time - margin);
      expect(calls, isEmpty);
      await tester.pump(margin * 2);
      expect(calls, hasLength(1));
      await touch.up();
    }, variant: TargetPlatformVariant.all());

    testWidgets('a new system time reaches a region that is already built', (
      tester,
    ) async {
      final calls = <String>[];
      Widget app(Duration time) => MaterialApp(
        home: InputModalityScope(
          longPressTimeout: time,
          child: Center(child: _region(calls)),
        ),
      );
      await tester.pumpWidget(app(const Duration(milliseconds: 400)));
      final built = tester.state(find.byType(OptionsRegion));
      await tester.pumpWidget(app(const Duration(milliseconds: 1000)));
      expect(
        tester.state(find.byType(OptionsRegion)),
        same(built),
        reason: 'the same region, updated and not built again',
      );
      final touch = await tester.startGesture(
        tester.getCenter(find.byKey(_card)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls, isEmpty, reason: 'the old 400 ms no longer applies');
      await tester.pump(const Duration(milliseconds: 500));
      expect(calls, hasLength(1), reason: 'the new 1000 ms');
      await touch.up();
    });

    // 1D Ruling 14: a touch and a stylus everywhere, a mouse button on a TV only.
    testWidgets(
      'on a TV a held mouse button asks for options; on a desktop it does not',
      (tester) async {
        for (final television in [true, false]) {
          final calls = <String>[];
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(_app(calls, television: television));
          final centre = tester.getCenter(find.byKey(_card));
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          await mouse.down(centre);
          await tester.pump(const Duration(milliseconds: 350));
          expect(calls, isEmpty, reason: 'not before the system time');
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            calls,
            television ? [_optionsAt(centre)] : isEmpty,
            reason: television ? 'on a TV' : 'on a desktop',
          );
          // However long the click is held.
          await tester.pump(const Duration(seconds: 3));
          await mouse.up();
          expect(calls, television ? hasLength(1) : isEmpty);
        }
      },
    );

    testWidgets(
      'a TV that is learnt after the card was built lets the mouse in',
      (tester) async {
        final calls = <String>[];
        await tester.pumpWidget(_app(calls, television: false));
        await tester.pumpWidget(_app(calls, television: true));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.down(tester.getCenter(find.byKey(_card)));
        await tester.pump(const Duration(milliseconds: 450));
        expect(calls, hasLength(1));
        await mouse.up();
      },
    );

    for (final television in [false, true]) {
      for (final kind in [
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      ]) {
        testWidgets(
          'a ${kind.name} held for the time asks ${television ? 'on a TV' : 'off a TV'}, where it landed',
          (tester) async {
            final calls = <String>[];
            await tester.pumpWidget(_app(calls, television: television));
            final spot =
                tester.getTopLeft(find.byKey(_card)) + const Offset(10, 20);
            final pointer = await tester.createGesture(kind: kind);
            await pointer.down(spot);
            await tester.pump(const Duration(milliseconds: 350));
            expect(calls, isEmpty);
            await tester.pump(const Duration(milliseconds: 100));
            expect(calls, [_optionsAt(spot)]);
            await pointer.up();
          },
        );
      }
    }

    testWidgets('right to left: the position is still the pointer', (
      tester,
    ) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _region(calls),
            ),
          ),
        ),
      );
      final centre = tester.getCenter(find.byKey(_card));
      expect(
        centre.dx,
        greaterThan(tester.getSize(find.byType(MaterialApp)).width / 2),
        reason: 'the start of a right-to-left line is the right',
      );
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await mouse.down(centre);
      await mouse.up();
      expect(calls, [_optionsAt(centre)]);
    });
  });

  group('the keys', () {
    testWidgets(
      'a short OK calls onActivate on release; held to the first repeat it asks for options with no position and never activates',
      (tester) async {
        final calls = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: _region(
                calls,
                onActivate: () => calls.add('activate'),
                child: const Focus(autofocus: true, child: _box),
              ),
            ),
          ),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        expect(calls, isEmpty, reason: 'nothing happens as the key goes down');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect(calls, ['activate']);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect(calls, ['activate', 'options']);
      },
    );

    testWidgets(
      'with no onActivate, the release activates the control that has focus',
      (tester) async {
        final calls = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: _region(
                calls,
                child: TextButton(
                  autofocus: true,
                  onPressed: () => calls.add('pressed'),
                  child: const Text('card'),
                ),
              ),
            ),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(calls, ['pressed']);
      },
    );

    testWidgets('the Menu key and Shift+F10 ask for options with no position', (
      tester,
    ) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: _region(
              calls,
              child: const Focus(autofocus: true, child: _box),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(calls, ['options', 'options']);
    });

    testWidgets(
      'onHeldChanged says true as OK goes down, and false when it comes up, when options were asked for, and when focus leaves',
      (tester) async {
        final calls = <String>[];
        final held = <bool>[];
        final inside = FocusNode(debugLabel: 'inside');
        final outside = FocusNode(debugLabel: 'outside');
        addTearDown(inside.dispose);
        addTearDown(outside.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Column(
              children: [
                _region(
                  calls,
                  onActivate: () => calls.add('activate'),
                  onHeldChanged: held.add,
                  child: _stop(inside, autofocus: true),
                ),
                _stop(outside),
              ],
            ),
          ),
        );
        expect(held, isEmpty);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        expect(held, [true]);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect(held, [true, false]);
        held.clear();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        expect(held, [true, false], reason: 'spent by the first repeat');
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect(held, [true, false], reason: 'and said once');
        held.clear();
        calls.clear();

        // The key goes down on the card, focus moves away with it still down,
        // and the card gets focus back. What the key does next belongs to no
        // press the card knows of.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        outside.requestFocus();
        await tester.pump();
        expect(held, [true, false], reason: 'focus left');
        inside.requestFocus();
        await tester.pump();
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect(calls, isEmpty);
        expect(held, [true, false]);
      },
    );
  });

  // 1D Ruling 12: Ctrl, Alt and Meta make an activation key a shortcut.
  // They reach the shortcuts outside, the key going down and its repeat, and
  // the region calls nothing.
  testWidgets('Ctrl, Alt and Meta with an activation key are shortcuts', (
    tester,
  ) async {
    final outside = <String>[];
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: CallbackShortcuts(
          bindings: {
            const SingleActivator(
              LogicalKeyboardKey.enter,
              control: true,
            ): () =>
                outside.add('ctrl'),
            const SingleActivator(LogicalKeyboardKey.enter, alt: true): () =>
                outside.add('alt'),
            const SingleActivator(LogicalKeyboardKey.enter, meta: true): () =>
                outside.add('meta'),
          },
          child: Center(
            child: _region(
              calls,
              onActivate: () => calls.add('activate'),
              onHeldChanged: (held) => calls.add('held $held'),
              child: const Focus(autofocus: true, child: _box),
            ),
          ),
        ),
      ),
    );
    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.metaLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(modifier);
    }
    // The key going down and its repeat both reach them.
    expect(outside, ['ctrl', 'ctrl', 'alt', 'alt', 'meta', 'meta']);
    expect(calls, isEmpty);
  });

  testWidgets('a modifier pressed mid-hold does not cancel the press', (
    tester,
  ) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: _region(
            calls,
            onActivate: () => calls.add('activate'),
            onHeldChanged: (held) => calls.add('held $held'),
            child: const Focus(autofocus: true, child: _box),
          ),
        ),
      ),
    );
    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.metaLeft,
    ]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.sendKeyUpEvent(modifier);
      expect(calls, [
        'held true',
        'activate',
        'held false',
      ], reason: '$modifier');
      calls.clear();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.sendKeyUpEvent(modifier);
      expect(calls, [
        'held true',
        'options',
        'held false',
      ], reason: '$modifier');
      calls.clear();
    }
  });

  // 1D Ruling 13: the app's shortcuts fire an activation key once.
  testWidgets(
    'a held OK opens options once and never activates what takes focus next',
    (tester) async {
      final log = <String>[];
      await pumpNf(
        tester,
        Builder(
          builder: (context) => Center(
            child: OptionsRegion(
              onOptions: (_) {
                log.add('options');
                unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Center(
                        child: TextButton(
                          autofocus: true,
                          onPressed: () => log.add('menu item'),
                          child: const Text('item'),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: TextButton(
                autofocus: true,
                onPressed: () => log.add('card'),
                child: const Text('card'),
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(
        Focus.of(tester.element(find.text('item'))).hasFocus,
        isTrue,
        reason: 'the menu item has taken focus while the key is still down',
      );
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(log, ['options']);
    },
  );

  group('the region', () {
    testWidgets('calls the callbacks of the latest build', (tester) async {
      final calls = <String>[];
      Widget app(String build) => MaterialApp(
        home: Center(
          child: OptionsRegion(
            onOptions: (at) =>
                calls.add(at == null ? '$build key' : '$build pointer'),
            onActivate: () => calls.add('$build activate'),
            onHeldChanged: (held) => calls.add('$build held $held'),
            child: const Focus(autofocus: true, child: _box),
          ),
        ),
      );
      await tester.pumpWidget(app('first'));
      await tester.pumpWidget(app('second'));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await mouse.down(tester.getCenter(find.byKey(_card)));
      await mouse.up();
      expect(calls.where((call) => call.startsWith('first')), isEmpty);
      expect(calls, [
        'second held true',
        'second activate',
        'second held false',
        'second key',
        'second pointer',
      ]);
    });

    testWidgets('adds no semantics of its own', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: Semantics(
              container: true,
              label: 'card',
              child: _region(<String>[]),
            ),
          ),
        ),
      );
      // No tap that does nothing, no long press, nothing focusable.
      expect(
        tester.getSemantics(find.bySemanticsLabel('card')),
        matchesSemantics(label: 'card'),
      );
      handle.dispose();
    });

    testWidgets('adds no focus stop of its own, and is not focusable', (
      tester,
    ) async {
      final nodes = [for (var i = 0; i < 3; i++) FocusNode(debugLabel: '$i')];
      for (final node in nodes) {
        addTearDown(node.dispose);
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              _stop(nodes[0], autofocus: true),
              _region(<String>[], child: _stop(nodes[1])),
              _stop(nodes[2]),
            ],
          ),
        ),
      );
      expect(nodes[0].hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(nodes[1].hasPrimaryFocus, isTrue, reason: 'Tab goes into it');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(nodes[2].hasPrimaryFocus, isTrue, reason: 'and on, past it');

      final own = tester.widget<Focus>(
        find
            .descendant(
              of: find.byType(OptionsRegion),
              matching: find.byType(Focus),
            )
            .first,
      );
      expect(own.canRequestFocus, isFalse);
      expect(own.skipTraversal, isTrue);
    });
  });

  // 1C Ruling 60: a disabled control neither buzzes nor takes the long press
  // of the widgets around it.
  group('disabled', () {
    testWidgets(
      'asks for nothing: no long press, no right click, no keys and no haptic',
      (tester) async {
        final calls = <String>[];
        final haptics = _recordHaptics(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: InputModalityScope(
              longPressTimeout: const Duration(milliseconds: 400),
              child: Center(
                child: OptionsRegion(
                  enabled: false,
                  onOptions: (at) => calls.add('options'),
                  onActivate: () => calls.add('activate'),
                  onHeldChanged: (held) => calls.add('held $held'),
                  child: const Focus(autofocus: true, child: _box),
                ),
              ),
            ),
          ),
        );
        // A touch held well past the system time, at the card's middle: the
        // card is a box with nothing in it, which is never hit itself.
        final centre = tester.getCenter(find.byKey(_card));
        final touch = await tester.startGesture(centre);
        await tester.pump(const Duration(milliseconds: 600));
        await touch.up();
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await mouse.down(centre);
        await mouse.up();
        await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect(calls, isEmpty);
        expect(haptics, isEmpty);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'a long press reaches the widgets around it, and an activation key acts as it would with no region',
      (tester) async {
        var around = 0;
        final calls = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: InputModalityScope(
              longPressTimeout: const Duration(milliseconds: 400),
              child: Center(
                child: GestureDetector(
                  onLongPress: () => around++,
                  child: OptionsRegion(
                    enabled: false,
                    onOptions: (at) => calls.add('options'),
                    child: TextButton(
                      autofocus: true,
                      onPressed: () => calls.add('pressed'),
                      child: const Text('card'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.longPress(find.text('card'));
        expect([around, ...calls], [1]);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        expect(calls, ['pressed'], reason: 'as the key goes down');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        expect(calls, ['pressed']);
      },
    );

    testWidgets(
      'turning disabled ends a press of OK under way: held turns false after the frame and the release activates nothing; turned back, it asks again',
      (tester) async {
        final calls = <String>[];
        final enabled = ValueNotifier(true);
        addTearDown(enabled.dispose);
        await tester.pumpWidget(
          MaterialApp(
            // The look of OK held lives above the region, as in a control, and
            // the callback rebuilds it.
            home: StatefulBuilder(
              builder: (context, setLook) => Center(
                child: ValueListenableBuilder<bool>(
                  valueListenable: enabled,
                  builder: (context, on, _) => OptionsRegion(
                    enabled: on,
                    onOptions: (at) => calls.add('options'),
                    onActivate: () => calls.add('activate'),
                    onHeldChanged: (held) =>
                        setLook(() => calls.add('held $held')),
                    child: const Focus(autofocus: true, child: _box),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        expect(calls, ['held true']);
        enabled.value = false;
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(calls, ['held true', 'held false']);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect(calls, ['held true', 'held false']);
        enabled.value = true;
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        expect(calls, [
          'held true',
          'held false',
          'options',
          'held true',
          'activate',
          'held false',
        ]);
      },
    );

    testWidgets('turning it off and on keeps what is inside', (tester) async {
      var built = 0;
      final enabled = ValueNotifier(true);
      addTearDown(enabled.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: enabled,
              builder: (context, on, _) => OptionsRegion(
                enabled: on,
                onOptions: (at) {},
                child: _Counted(onInit: () => built++),
              ),
            ),
          ),
        ),
      );
      enabled.value = false;
      await tester.pump();
      enabled.value = true;
      await tester.pump();
      expect(built, 1);
    });
  });
}

/// Counts each time it is built anew.
class _Counted extends StatefulWidget {
  const _Counted({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => _box;
}
