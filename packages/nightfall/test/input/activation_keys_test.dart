import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/input/activation_keys.dart'
    show firingActivationKeysOnce;

/// Whether [a] and [b] are triggered by the same key and the same modifiers,
/// whatever each says about repeats.
bool _sameKeys(SingleActivator a, SingleActivator b) =>
    a.trigger == b.trigger &&
    a.control == b.control &&
    a.shift == b.shift &&
    a.alt == b.alt &&
    a.meta == b.meta &&
    a.numLock == b.numLock;

void main() {
  // 1D Ruling 13.
  testWidgets(
    'the app shortcuts are the defaults, with each activation key firing once',
    (tester) async {
      final defaults = WidgetsApp.defaultShortcuts;
      final ours = nfAppShortcuts();
      expect(ours, hasLength(defaults.length));

      final rewritten = <LogicalKeyboardKey>{};
      for (final MapEntry(key: activator, value: intent) in defaults.entries) {
        final name = activator is SingleActivator
            ? activator.debugDescribeKeys()
            : '$activator';
        if (activator is SingleActivator &&
            isActivationKey(activator.trigger)) {
          rewritten.add(activator.trigger);
          final copies = [
            for (final entry in ours.entries)
              if (entry.key case final SingleActivator copy
                  when _sameKeys(copy, activator))
                entry,
          ];
          expect(copies, hasLength(1), reason: name);
          final MapEntry(key: copy, value: copyIntent) = copies.single;
          expect(
            (copy as SingleActivator).includeRepeats,
            isFalse,
            reason: name,
          );
          expect(copyIntent, same(intent), reason: name);
        } else {
          expect(ours.containsKey(activator), isTrue, reason: name);
          expect(ours[activator], same(intent), reason: name);
        }
      }

      // The platform decides which keys the framework activates with: Select and
      // the game button A are Android's, not Apple's.
      expect(rewritten, switch (defaultTargetPlatform) {
        TargetPlatform.iOS || TargetPlatform.macOS => {
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.numpadEnter,
          LogicalKeyboardKey.space,
        },
        _ => {
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.numpadEnter,
          LogicalKeyboardKey.space,
          LogicalKeyboardKey.gameButtonA,
          LogicalKeyboardKey.select,
        },
      });
    },
    variant: TargetPlatformVariant.all(),
  );

  test(
    'every modifier is copied, and the choice is the key, not the intent',
    () {
      // The same shapes the web has: Space says "activate, or else scroll" and
      // Enter says "activate a button". An intent test would miss both.
      const everyModifier = SingleActivator(
        LogicalKeyboardKey.enter,
        control: true,
        shift: true,
        alt: true,
        meta: true,
        numLock: LockState.locked,
      );
      const space = SingleActivator(LogicalKeyboardKey.space);
      const prioritized = PrioritizedIntents(
        orderedIntents: <Intent>[
          ActivateIntent(),
          ScrollIntent(
            direction: AxisDirection.down,
            type: ScrollIncrementType.page,
          ),
        ],
      );
      // Not an activation key, whatever it says: it keeps repeating.
      const notActivation = SingleActivator(LogicalKeyboardKey.keyK);
      const tab = SingleActivator(LogicalKeyboardKey.tab, shift: true);
      const character = CharacterActivator('a');
      const buttonActivate = ButtonActivateIntent();
      final shortcuts = <ShortcutActivator, Intent>{
        everyModifier: buttonActivate,
        space: prioritized,
        notActivation: const ActivateIntent(),
        tab: const PreviousFocusIntent(),
        character: const DoNothingIntent(),
      };

      final once = firingActivationKeysOnce(shortcuts);

      expect(once, hasLength(shortcuts.length));
      expect(once.containsKey(everyModifier), isFalse);
      expect(once.containsKey(space), isFalse);
      SingleActivator copyOf(LogicalKeyboardKey trigger) => once.keys
          .whereType<SingleActivator>()
          .singleWhere((activator) => activator.trigger == trigger);
      final enter = copyOf(LogicalKeyboardKey.enter);
      expect(
        [
          enter.control,
          enter.shift,
          enter.alt,
          enter.meta,
          enter.numLock,
          enter.includeRepeats,
        ],
        [true, true, true, true, LockState.locked, false],
      );
      expect(once[enter], same(buttonActivate));
      final spaceCopy = copyOf(LogicalKeyboardKey.space);
      expect([spaceCopy.control, spaceCopy.includeRepeats], [false, false]);
      expect(once[spaceCopy], same(prioritized));
      // The others are the originals, and so are their intents.
      for (final other in [notActivation, tab, character]) {
        expect(once.containsKey(other), isTrue, reason: '$other');
        expect(once[other], same(shortcuts[other]), reason: '$other');
      }
      expect(notActivation.includeRepeats, isTrue);
    },
  );

  test('is built when asked: each call is a map of its own', () {
    expect(nfAppShortcuts(), isNot(same(nfAppShortcuts())));
  });

  group('in an app', () {
    Future<List<String>> pumpApp(WidgetTester tester) async {
      final log = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          shortcuts: nfAppShortcuts(),
          home: Column(
            children: [
              TextButton(
                autofocus: true,
                onPressed: () => log.add('first'),
                child: const Text('first'),
              ),
              TextButton(
                onPressed: () => log.add('second'),
                child: const Text('second'),
              ),
              TextButton(
                onPressed: () => log.add('third'),
                child: const Text('third'),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      return log;
    }

    testWidgets(
      'an activation key held down activates once, and again when pressed again',
      (tester) async {
        final log = await pumpApp(tester);
        for (final key in [
          LogicalKeyboardKey.select,
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.numpadEnter,
          LogicalKeyboardKey.space,
          LogicalKeyboardKey.gameButtonA,
        ]) {
          await tester.sendKeyDownEvent(key);
          for (var i = 0; i < 3; i++) {
            await tester.sendKeyRepeatEvent(key);
          }
          await tester.sendKeyUpEvent(key);
          expect(log, ['first'], reason: '${key.debugName} held');
          log.clear();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('a key that is not an activation key still repeats', (
      tester,
    ) async {
      final log = await pumpApp(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(log, ['third'], reason: 'two Downs reach the third button');
    });
  });
}
