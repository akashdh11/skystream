import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

Future<List<String>> _pump(WidgetTester tester) async {
  final calls = <String>[];
  final handler = OptionsKeyHandler(
    onOptions: (t) => calls.add('options:${t.name}'),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Focus(
        onKeyEvent: handler.handle,
        child: TextButton(
          autofocus: true,
          onPressed: () => calls.add('activate'),
          child: const Text('card'),
        ),
      ),
    ),
  );
  await tester.pump();
  return calls;
}

/// A handler on a bare focus, so that only it can handle a key.
Future<({OptionsKeyHandler handler, List<String> calls})> _pumpHandler(
  WidgetTester tester,
) async {
  final calls = <String>[];
  final handler = OptionsKeyHandler(
    onOptions: (t) => calls.add('options:${t.name}'),
    onActivate: () => calls.add('onActivate'),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Focus(
        autofocus: true,
        onKeyEvent: handler.handle,
        child: const SizedBox(),
      ),
    ),
  );
  return (handler: handler, calls: calls);
}

void main() {
  test('the activation set', () {
    for (final k in [
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.gameButtonA,
    ]) {
      expect(isActivationKey(k), isTrue, reason: k.debugName);
    }
    expect(isActivationKey(LogicalKeyboardKey.keyK), isFalse);
  });
  testWidgets(
    'a short OK activates on release; OK held to the first repeat asks for options once',
    (tester) async {
      final calls = await _pump(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      expect(calls, isEmpty);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(calls, ['activate', 'options:keyHold']);
    },
  );
  testWidgets(
    'Shift+F10 and the Menu key ask for options; F10 alone does nothing',
    (tester) async {
      final calls = await _pump(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      expect(calls, ['options:shiftF10', 'options:menuKey']);
    },
  );

  // The tests below pin what the brief and the plan state in prose and the
  // three above leave open.

  group('the activation keys', () {
    const activationKeys = [
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.gameButtonA,
    ];

    test('are these five and no other key', () {
      final five = <LogicalKeyboardKey>{...activationKeys};
      for (final key in LogicalKeyboardKey.knownLogicalKeys) {
        expect(isActivationKey(key), five.contains(key), reason: key.debugName);
      }
    });

    testWidgets(
      'each one activates on release and asks for options when held',
      (tester) async {
        final calls = await _pump(tester);
        for (final key in activationKeys) {
          await tester.sendKeyDownEvent(key);
          await tester.sendKeyUpEvent(key);
          expect(calls, ['activate'], reason: '${key.debugName} pressed');
          calls.clear();
          await tester.sendKeyDownEvent(key);
          await tester.sendKeyRepeatEvent(key);
          await tester.sendKeyUpEvent(key);
          expect(calls, ['options:keyHold'], reason: '${key.debugName} held');
          calls.clear();
        }
      },
    );

    testWidgets('are handled whatever the event, so the default shortcut never '
        'activates a second time', (tester) async {
      await _pump(tester);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.enter), isTrue);
      expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter), isTrue);
      expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.enter), isTrue);
    });

    testWidgets('a key that is no activation key is left to the others', (
      tester,
    ) async {
      final calls = await _pump(tester);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK), isFalse);
      expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK), isFalse);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.f10), isFalse);
      expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.f10), isFalse);
      expect(calls, isEmpty);
    });
  });

  group('a release', () {
    testWidgets('calls onActivate instead of activating the focused control', (
      tester,
    ) async {
      final calls = <String>[];
      final handler = OptionsKeyHandler(
        onOptions: (t) => calls.add('options:${t.name}'),
        onActivate: () => calls.add('onActivate'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Focus(
            onKeyEvent: handler.handle,
            child: TextButton(
              autofocus: true,
              onPressed: () => calls.add('pressed'),
              child: const Text('card'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(calls, ['onActivate']);
    });

    testWidgets('after options were asked for, activates nothing', (
      tester,
    ) async {
      final calls = <String>[];
      final handler = OptionsKeyHandler(
        onOptions: (t) => calls.add('options:${t.name}'),
        onActivate: () => calls.add('onActivate'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Focus(
            autofocus: true,
            onKeyEvent: handler.handle,
            child: const SizedBox(),
          ),
        ),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(calls, ['options:keyHold']);
    });

    testWidgets(
      'with nothing under focus to activate, does nothing and does not '
      'throw',
      (tester) async {
        final calls = <String>[];
        final handler = OptionsKeyHandler(
          onOptions: (t) => calls.add('options:${t.name}'),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Focus(
              autofocus: true,
              onKeyEvent: handler.handle,
              child: const SizedBox(),
            ),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        expect(calls, isEmpty);
      },
    );
  });

  group('the press in progress', () {
    testWidgets('is held from the key going down to the first repeat or the '
        'release', (tester) async {
      final handler = OptionsKeyHandler(onOptions: (_) {});
      await tester.pumpWidget(
        MaterialApp(
          home: Focus(
            autofocus: true,
            onKeyEvent: handler.handle,
            child: const SizedBox(),
          ),
        ),
      );
      expect(handler.isHeld, isFalse);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      expect(handler.isHeld, isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(handler.isHeld, isFalse);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      expect(handler.isHeld, isFalse, reason: 'options were asked for');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(handler.isHeld, isFalse);
    });

    testWidgets(
      'is forgotten by reset: the release that follows, and a repeat, '
      'ask for nothing',
      (tester) async {
        final calls = <String>[];
        final handler = OptionsKeyHandler(
          onOptions: (t) => calls.add('options:${t.name}'),
          onActivate: () => calls.add('onActivate'),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Focus(
              autofocus: true,
              onKeyEvent: handler.handle,
              child: const SizedBox(),
            ),
          ),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        handler.reset();
        expect(handler.isHeld, isFalse);
        // A repeat of a press nobody is tracking is swallowed, so the default
        // shortcut cannot activate on it, and asks for nothing.
        expect(
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select),
          isTrue,
        );
        // A release of one nobody is tracking is left to the others.
        expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.select), isFalse);
        expect(calls, isEmpty);
        // The next press starts clean.
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        expect(calls, ['onActivate']);
        calls.clear();
        // One that has asked for options is forgotten the same way.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        handler.reset();
        expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.select), isFalse);
        expect(calls, ['options:keyHold']);
      },
    );
  });

  group('a press', () {
    testWidgets(
      'starts when a key goes down, whatever was there before, so one that never saw its release holds up nothing',
      (tester) async {
        final calls = <String>[];
        final handler = OptionsKeyHandler(
          onOptions: (t) => calls.add('options:${t.name}'),
          onActivate: () => calls.add('onActivate'),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Focus(
              autofocus: true,
              onKeyEvent: handler.handle,
              child: const SizedBox(),
            ),
          ),
        );
        // Enter is held to its repeat, and Space goes down before it comes up.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        expect(handler.isHeld, isTrue);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        expect(calls, ['options:keyHold', 'onActivate']);
      },
    );

    // d4 (plan 3C, Ruling 3C-15): a press is its key's alone.
    testWidgets(
      "a press belongs to the key that began it: another activation key's release activates nothing",
      (tester) async {
        final (:handler, :calls) = await _pumpHandler(tester);
        // Space goes down first, and Enter going down takes the press.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        expect(
          await tester.sendKeyUpEvent(LogicalKeyboardKey.space),
          isFalse,
          reason: "Space's release is left to the others",
        );
        expect(calls, isEmpty);
        expect(handler.isHeld, isTrue, reason: 'the Enter press is still on');
        expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.enter), isTrue);
        expect(calls, ['onActivate']);
      },
    );

    testWidgets(
      'Enter held to its repeat, then Space released, asks once and activates nothing',
      (tester) async {
        final (:handler, :calls) = await _pumpHandler(tester);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        expect(calls, ['options:keyHold']);
        expect(
          await tester.sendKeyUpEvent(LogicalKeyboardKey.space),
          isFalse,
          reason: "Space's release is left to the others",
        );
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        expect(
          await tester.sendKeyUpEvent(LogicalKeyboardKey.enter),
          isTrue,
          reason: "the end of the spent press is still the handler's",
        );
        expect(calls, ['options:keyHold']);
        expect(handler.isHeld, isFalse);
      },
    );

    testWidgets(
      'a second activation key going down with no modifier still starts its own press',
      (tester) async {
        final (:handler, :calls) = await _pumpHandler(tester);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        expect(handler.isHeld, isTrue);
        expect(
          await tester.sendKeyUpEvent(LogicalKeyboardKey.enter),
          isFalse,
          reason: "the press is Space's now",
        );
        expect(calls, isEmpty);
        expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.space), isTrue);
        expect(calls, ['onActivate']);
      },
    );

    // Ruling 3C-41 (I-1): only the press's own key's repeat counts. Another
    // key's repeat is a shortcut's while Ctrl, Alt or Meta is held, and is
    // otherwise taken, so the shortcuts never activate on it.
    testWidgets(
      "another activation key's repeat during a press asks nothing: ignored with Ctrl held, taken without",
      (tester) async {
        final (:handler, :calls) = await _pumpHandler(tester);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        expect(
          await tester.sendKeyDownEvent(LogicalKeyboardKey.space),
          isFalse,
        );
        expect(
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space),
          isFalse,
          reason: "Ctrl+Space's repeat is the shortcut's",
        );
        expect(calls, isEmpty, reason: 'no keyHold from Space');
        expect(handler.isHeld, isTrue, reason: 'the Enter press is still held');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space),
          isTrue,
          reason: "Space's repeat with no modifier is taken",
        );
        expect(calls, isEmpty);
        expect(handler.isHeld, isTrue);
        expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.space), isFalse);
        expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.enter), isTrue);
        expect(calls, ['onActivate']);
      },
    );
  });

  group('the Menu key and Shift+F10', () {
    testWidgets('ask once however long they are held, and are handled', (
      tester,
    ) async {
      final calls = await _pump(tester);
      expect(
        await tester.sendKeyDownEvent(LogicalKeyboardKey.contextMenu),
        isTrue,
      );
      expect(calls, ['options:menuKey'], reason: 'as the key goes down');
      expect(
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.contextMenu),
        isTrue,
      );
      expect(
        await tester.sendKeyUpEvent(LogicalKeyboardKey.contextMenu),
        isFalse,
        reason: 'the release is left to the others',
      );
      expect(calls, ['options:menuKey'], reason: 'and not again');
      calls.clear();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.f10), isTrue);
      expect(calls, ['options:shiftF10'], reason: 'as the key goes down');
      expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.f10), isTrue);
      expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.f10), isFalse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(calls, ['options:shiftF10'], reason: 'and not again');
    });

    testWidgets('Shift alone asks for nothing, and either Shift will do', (
      tester,
    ) async {
      final calls = await _pump(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(calls, isEmpty);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftRight);
      expect(calls, ['options:shiftF10']);
    });
  });

  // 1D Ruling 12: Ctrl, Alt and Meta make an activation key a shortcut.
  group('Ctrl, Alt and Meta', () {
    const modifiers = [
      ('Ctrl', LogicalKeyboardKey.controlLeft),
      ('Right Ctrl', LogicalKeyboardKey.controlRight),
      ('Alt', LogicalKeyboardKey.altLeft),
      ('Right Alt', LogicalKeyboardKey.altRight),
      ('Meta', LogicalKeyboardKey.metaLeft),
      ('Right Meta', LogicalKeyboardKey.metaRight),
    ];

    testWidgets(
      'with an activation key make a shortcut, and the handler ignores every event of it',
      (tester) async {
        final (:handler, :calls) = await _pumpHandler(tester);
        for (final (name, modifier) in modifiers) {
          await tester.sendKeyDownEvent(modifier);
          expect(
            await tester.sendKeyDownEvent(LogicalKeyboardKey.enter),
            isFalse,
            reason: '$name+Enter going down',
          );
          expect(
            handler.isHeld,
            isFalse,
            reason: '$name+Enter starts no press',
          );
          expect(
            await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter),
            isFalse,
            reason: '$name+Enter repeating',
          );
          expect(
            await tester.sendKeyUpEvent(LogicalKeyboardKey.enter),
            isFalse,
            reason: '$name+Enter coming up',
          );
          await tester.sendKeyUpEvent(modifier);
        }
        expect(calls, isEmpty);
      },
    );

    testWidgets('make a shortcut of the other activation keys too', (
      tester,
    ) async {
      final (:handler, :calls) = await _pumpHandler(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      for (final key in [
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.gameButtonA,
      ]) {
        expect(
          await tester.sendKeyDownEvent(key),
          isFalse,
          reason: 'Ctrl+${key.debugName}',
        );
        await tester.sendKeyUpEvent(key);
      }
      expect(handler.isHeld, isFalse);
      expect(calls, isEmpty);
    });

    testWidgets(
      'leave nothing behind: the plain press after Ctrl+Select is a clean one',
      (tester) async {
        final (:handler, :calls) = await _pumpHandler(tester);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        expect(calls, ['onActivate']);
        expect(handler.isHeld, isFalse);
      },
    );

    testWidgets('Shift is not one: Shift+Enter is still an activation', (
      tester,
    ) async {
      final (:handler, :calls) = await _pumpHandler(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.enter), isTrue);
      expect(handler.isHeld, isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(calls, ['onActivate']);
    });

    testWidgets('a modifier pressed mid-hold does not cancel the press', (
      tester,
    ) async {
      final (:handler, :calls) = await _pumpHandler(tester);
      for (final (name, modifier) in modifiers) {
        // Released with the modifier down: the press finishes as an activation.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.sendKeyDownEvent(modifier);
        expect(handler.isHeld, isTrue, reason: '$name pressed mid-hold');
        expect(
          await tester.sendKeyUpEvent(LogicalKeyboardKey.select),
          isTrue,
          reason: '$name down at the release',
        );
        await tester.sendKeyUpEvent(modifier);
        expect(calls, ['onActivate'], reason: '$name, released');
        calls.clear();

        // Held to the repeat with the modifier down: it asks, and then ends.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.sendKeyDownEvent(modifier);
        expect(
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select),
          isTrue,
          reason: '$name down at the repeat',
        );
        expect(
          await tester.sendKeyUpEvent(LogicalKeyboardKey.select),
          isTrue,
          reason: '$name down at the end of a spent press',
        );
        await tester.sendKeyUpEvent(modifier);
        expect(calls, ['options:keyHold'], reason: '$name, held');
        calls.clear();
      }
    });

    testWidgets(
      'pressed mid-hold make a second key a shortcut, and leave the press in progress alone',
      (tester) async {
        final (:handler, :calls) = await _pumpHandler(tester);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        expect(
          await tester.sendKeyDownEvent(LogicalKeyboardKey.space),
          isFalse,
        );
        expect(handler.isHeld, isTrue, reason: 'the Enter press is still on');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        expect(calls, isEmpty, reason: "Space's release is not the press's");
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        expect(calls, ['onActivate'], reason: "Enter's release");
      },
    );
  });
}
