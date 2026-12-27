import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent,
        LogicalKeyboardKey,
        PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

Widget _field(FocusNode node) => MaterialApp(
  home: Material(
    child: Column(
      children: [
        TextField(focusNode: node, autofocus: true),
        const Focus(child: SizedBox(key: Key('below'), width: 40, height: 40)),
      ],
    ),
  ),
);

/// A page of [children] read in [direction]. Every key event that the widgets
/// below the page leave alone reaches it and is added to [seen], as the kind of
/// the event and the name of the key.
Widget _page(
  List<Widget> children, {
  TextDirection direction = TextDirection.ltr,
  List<String>? seen,
}) => MaterialApp(
  home: Directionality(
    textDirection: direction,
    child: Material(
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) {
          seen?.add('${_kindOf(event)} ${event.logicalKey.debugName}');
          return KeyEventResult.ignored;
        },
        child: Column(children: children),
      ),
    ),
  ),
);

String _kindOf(KeyEvent event) => switch (event) {
  KeyDownEvent() => 'down',
  KeyRepeatEvent() => 'repeat',
  _ => 'up',
};

/// A focus stop that holds no content, to leave a field for.
Widget _stop(FocusNode node) =>
    Focus(focusNode: node, child: const SizedBox(width: 40, height: 40));

/// How many times the keyboard has been asked to show since the log was
/// cleared.
int _shows(WidgetTester tester) => tester.testTextInput.log
    .where((call) => call.method == 'TextInput.show')
    .length;

void main() {
  testWidgets(
    'with the keyboard put away, Down leaves the field and OK or game A reopen it',
    (tester) async {
      final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
      addTearDown(node.dispose);
      await tester.pumpWidget(_field(node));
      await tester.pump();
      tester.testTextInput.log.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(
        tester.testTextInput.log.map((c) => c.method),
        contains('TextInput.show'),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(node.hasFocus, isFalse);
    },
  );
  testWidgets(
    'with the Android keyboard up, every arrow stays with the keyboard',
    (tester) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.reset);
      final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
      addTearDown(node.dispose);
      await tester.pumpWidget(_field(node));
      await tester.pump();
      for (final k in [
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowUp,
      ]) {
        await tester.sendKeyEvent(k);
        expect(node.hasPrimaryFocus, isTrue, reason: k.debugName);
      }
      expect(deferToSoftKeyboard(node), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets('off Android a field never defers to a keyboard', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
    final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
    addTearDown(node.dispose);
    await tester.pumpWidget(_field(node));
    expect(deferToSoftKeyboard(node), isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  // The tests below pin what the brief and the file's own doc state in prose
  // and the three above leave open.

  group('with the keyboard put away', () {
    // One tree for each key: after a move down, the framework reads an Up from
    // the same field as the undoing of it.
    for (final direction in TextDirection.values) {
      for (final (key, towards) in [
        (LogicalKeyboardKey.arrowDown, 'below'),
        (LogicalKeyboardKey.arrowUp, 'above'),
      ]) {
        testWidgets(
          '${key.debugName} leaves the field for the next stop and no further, '
          'and Left and Right stay in it (${direction.name})',
          (tester) async {
            final nodes = {
              for (final name in ['aboveFar', 'above', 'below', 'belowFar'])
                name: FocusNode(debugLabel: name),
            };
            final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
            addTearDown(() {
              for (final n in [...nodes.values, node]) {
                n.dispose();
              }
            });
            await tester.pumpWidget(
              _page([
                _stop(nodes['aboveFar']!),
                _stop(nodes['above']!),
                TextField(focusNode: node, autofocus: true),
                _stop(nodes['below']!),
                _stop(nodes['belowFar']!),
              ], direction: direction),
            );
            await tester.pump();

            // The caret's keys are the field's, whichever way the text reads.
            for (final caretKey in [
              LogicalKeyboardKey.arrowLeft,
              LogicalKeyboardKey.arrowRight,
            ]) {
              await tester.sendKeyEvent(caretKey);
              expect(node.hasPrimaryFocus, isTrue, reason: caretKey.debugName);
            }
            await tester.sendKeyEvent(key);
            expect(nodes[towards]!.hasPrimaryFocus, isTrue);
          },
          variant: TargetPlatformVariant.only(TargetPlatform.android),
        );
      }
    }

    testWidgets('a held Down walks on through a column of fields', (
      tester,
    ) async {
      final top = FocusNode(debugLabel: 'top');
      final bottom = FocusNode(debugLabel: 'bottom');
      final first = FocusNode(onKeyEvent: remoteTextFieldKeys);
      final second = FocusNode(onKeyEvent: remoteTextFieldKeys);
      addTearDown(() {
        for (final n in [top, bottom, first, second]) {
          n.dispose();
        }
      });
      await tester.pumpWidget(
        _page([
          Focus(
            focusNode: top,
            autofocus: true,
            child: const SizedBox(width: 40, height: 40),
          ),
          TextField(focusNode: first),
          TextField(focusNode: second),
          _stop(bottom),
        ]),
      );
      await tester.pump();

      // The press lands on the first field. Its repeats are the field's to
      // take, or the walk would stop there: a field stands down for the
      // framework's own arrows.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      expect(first.hasPrimaryFocus, isTrue);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      expect(second.hasPrimaryFocus, isTrue);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      expect(bottom.hasPrimaryFocus, isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    for (final key in [
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.gameButtonA,
    ]) {
      testWidgets(
        '${key.debugName} reopens the keyboard on the press, and not on its '
        'repeats or its release',
        (tester) async {
          final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
          addTearDown(node.dispose);
          await tester.pumpWidget(_field(node));
          await tester.pump();
          tester.testTextInput.log.clear();

          await tester.sendKeyDownEvent(key);
          expect(_shows(tester), 1);
          await tester.sendKeyRepeatEvent(key);
          await tester.sendKeyRepeatEvent(key);
          await tester.sendKeyUpEvent(key);
          expect(_shows(tester), 1);
          expect(node.hasPrimaryFocus, isTrue);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );
    }

    testWidgets(
      'it takes Up, Down, OK and game A as they go down, and Left and Right at '
      'the ends of the text; it leaves every release, every repeat of all but Up '
      'and Down, and every other key',
      (tester) async {
        final seen = <String>[];
        // Nothing above or below: Up and Down are taken all the same, and the
        // field keeps focus for the rest.
        final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
        addTearDown(node.dispose);
        await tester.pumpWidget(
          _page([TextField(focusNode: node, autofocus: true)], seen: seen),
        );
        await tester.pump();
        tester.testTextInput.log.clear();

        Future<void> hold(LogicalKeyboardKey key) async {
          await tester.sendKeyDownEvent(key);
          await tester.sendKeyRepeatEvent(key);
          await tester.sendKeyUpEvent(key);
        }

        await hold(LogicalKeyboardKey.arrowDown);
        await hold(LogicalKeyboardKey.arrowUp);
        await hold(LogicalKeyboardKey.select);
        await hold(LogicalKeyboardKey.gameButtonA);
        expect(seen, [
          'up Arrow Down',
          'up Arrow Up',
          'repeat Select',
          'up Select',
          'repeat Game Button A',
          'up Game Button A',
        ]);
        expect(_shows(tester), 2, reason: 'OK, then game A');

        // Enter submits the field, and the rest are the field's to type with.
        seen.clear();
        tester.testTextInput.log.clear();
        for (final key in [
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.keyA,
        ]) {
          await hold(key);
        }
        expect(seen, [
          'down Enter',
          'repeat Enter',
          'up Enter',
          // The press is taken where the text ends, as Up and Down are; here at once.
          'repeat Arrow Left',
          'up Arrow Left',
          'down Key A',
          'repeat Key A',
          'up Key A',
        ]);
        expect(_shows(tester), 0);
        expect(node.hasPrimaryFocus, isTrue);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });

  group('with the Android keyboard up', () {
    testWidgets(
      'OK and game A are the keyboard\'s: nothing is reopened and the keys go '
      'on to it',
      (tester) async {
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.reset);
        final seen = <String>[];
        final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
        addTearDown(node.dispose);
        await tester.pumpWidget(
          _page([TextField(focusNode: node, autofocus: true)], seen: seen),
        );
        await tester.pump();
        tester.testTextInput.log.clear();

        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        expect(_shows(tester), 0);
        expect(seen, [
          'down Select',
          'up Select',
          'down Game Button A',
          'up Game Button A',
          'down Arrow Down',
          'up Arrow Down',
        ]);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'a field in a Scaffold or a dialog sees the keyboard those take out of '
      'MediaQuery',
      (tester) async {
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.reset);
        final inScaffold = FocusNode();
        final inDialog = FocusNode();
        addTearDown(inScaffold.dispose);
        addTearDown(inDialog.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: TextField(focusNode: inScaffold)),
          ),
        );
        unawaited(
          showDialog<void>(
            context: tester.element(find.byType(Scaffold)),
            builder: (_) =>
                AlertDialog(content: TextField(focusNode: inDialog)),
          ),
        );
        await tester.pumpAndSettle();

        // The premise: below each, MediaQuery says there is no keyboard.
        for (final node in [inScaffold, inDialog]) {
          expect(MediaQuery.viewInsetsOf(node.context!).bottom, 0);
          expect(deferToSoftKeyboard(node), isTrue);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });

  group('reopenTextFieldKeyboard, as the node\'s only handler', () {
    for (final up in [false, true]) {
      testWidgets(
        'it reopens a put-away keyboard and leaves a keyboard that is up '
        'alone (keyboard up: $up)',
        (tester) async {
          if (up) tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          addTearDown(tester.view.reset);
          final seen = <String>[];
          final node = FocusNode(onKeyEvent: reopenTextFieldKeyboard);
          addTearDown(node.dispose);
          await tester.pumpWidget(
            _page([TextField(focusNode: node, autofocus: true)], seen: seen),
          );
          await tester.pump();
          tester.testTextInput.log.clear();

          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          expect(_shows(tester), up ? 0 : 1);
          // On its own it takes nothing but OK and game A: the arrows are not
          // its to take, and the focus stays where it was.
          expect(node.hasPrimaryFocus, isTrue);
          expect(seen, [
            if (up) ...['down Select', 'up Select'] else 'up Select',
            'down Arrow Down',
            'up Arrow Down',
          ]);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );
    }
  });

  group('without a field to speak for', () {
    testWidgets('a node that is not in the tree defers to no keyboard', (
      tester,
    ) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.reset);
      final node = FocusNode();
      addTearDown(node.dispose);
      expect(node.context, isNull);
      expect(deferToSoftKeyboard(node), isFalse);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    // A node outlives the field that used it, and keeps the context of the
    // element that has gone.
    for (final up in [true, false]) {
      testWidgets(
        'a node whose field has left the tree has no keyboard to defer to or '
        'reopen (keyboard up: $up)',
        (tester) async {
          if (up) tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          addTearDown(tester.view.reset);
          final node = FocusNode();
          addTearDown(node.dispose);
          await tester.pumpWidget(
            MaterialApp(
              home: Material(child: TextField(focusNode: node)),
            ),
          );
          await tester.pumpWidget(
            const MaterialApp(home: Material(child: SizedBox())),
          );
          expect(node.context?.mounted, isFalse, reason: 'the premise');

          expect(deferToSoftKeyboard(node), isFalse);
          expect(
            reopenTextFieldKeyboard(
              node,
              const KeyDownEvent(
                physicalKey: PhysicalKeyboardKey.select,
                logicalKey: LogicalKeyboardKey.select,
                timeStamp: Duration.zero,
              ),
            ),
            KeyEventResult.ignored,
          );
        },
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );
    }

    testWidgets(
      'a node that is not a text field\'s has no keyboard to reopen, and OK '
      'goes on past it',
      (tester) async {
        final seen = <String>[];
        final node = FocusNode(onKeyEvent: remoteTextFieldKeys);
        addTearDown(node.dispose);
        await tester.pumpWidget(
          _page([
            Focus(
              focusNode: node,
              autofocus: true,
              child: const SizedBox(width: 40, height: 40),
            ),
          ], seen: seen),
        );
        await tester.pump();
        tester.testTextInput.log.clear();

        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        expect(_shows(tester), 0);
        expect(seen, ['down Select', 'up Select']);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });

  group('Left and Right', () {
    /// A field of [text] between two stops, in a row.
    Future<({FocusNode before, FocusNode field, FocusNode after})> pump(
      WidgetTester tester,
      TextEditingController text, {
      TextDirection direction = TextDirection.ltr,
    }) async {
      final before = FocusNode(), after = FocusNode();
      final field = FocusNode(onKeyEvent: remoteTextFieldKeys);
      addTearDown(() {
        for (final node in [before, field, after]) {
          node.dispose();
        }
      });
      await tester.pumpWidget(
        _page([
          Row(
            children: [
              _stop(before),
              Expanded(
                child: TextField(focusNode: field, controller: text),
              ),
              _stop(after),
            ],
          ),
        ], direction: direction),
      );
      field.requestFocus();
      await tester.pump();
      return (before: before, field: field, after: after);
    }

    // Flutter's caret goes to the text's start with Left and to its end with Right,
    // whichever way the text reads.
    for (final direction in TextDirection.values) {
      testWidgets('walk the text, and leave the field at its ends '
          '(${direction.name})', (tester) async {
        final text = TextEditingController(text: 'ab');
        addTearDown(text.dispose);
        final at = await pump(tester, text, direction: direction);
        final (left, right) = direction == TextDirection.ltr
            ? (at.before, at.after)
            : (at.after, at.before);
        for (final (key, end, beside) in [
          (LogicalKeyboardKey.arrowRight, 2, right),
          (LogicalKeyboardKey.arrowLeft, 0, left),
        ]) {
          at.field.requestFocus();
          await tester.pump();
          text.selection = const TextSelection.collapsed(offset: 1);
          await tester.pump();
          await tester.sendKeyEvent(key);
          await tester.pump();
          expect(at.field.hasPrimaryFocus, isTrue, reason: key.debugName);
          expect(text.selection.extentOffset, end, reason: key.debugName);
          await tester.sendKeyEvent(key);
          await tester.pump();
          expect(beside.hasPrimaryFocus, isTrue, reason: key.debugName);
        }
      });
    }

    testWidgets('leave an empty field at once', (tester) async {
      final text = TextEditingController();
      addTearDown(text.dispose);
      final at = await pump(tester, text);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(at.after.hasPrimaryFocus, isTrue);
    });

    testWidgets(
      'stay in it while they are held, with Shift, and while a part of '
      'the text is selected or a word is being made',
      (tester) async {
        final text = TextEditingController(text: 'ab');
        addTearDown(text.dispose);
        final at = await pump(tester, text);
        const right = LogicalKeyboardKey.arrowRight;
        void put(
          TextSelection caret, {
          TextRange composing = TextRange.empty,
        }) => text.value = text.value.copyWith(
          selection: caret,
          composing: composing,
        );

        put(const TextSelection.collapsed(offset: 1));
        await tester.pump();
        await tester.sendKeyDownEvent(right);
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyRepeatEvent(right);
        }
        await tester.sendKeyUpEvent(right);
        await tester.pump();
        expect(at.field.hasPrimaryFocus, isTrue, reason: 'held');

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(right);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(at.field.hasPrimaryFocus, isTrue, reason: 'with Shift');

        put(const TextSelection(baseOffset: 0, extentOffset: 2));
        await tester.pump();
        await tester.sendKeyEvent(right);
        await tester.pump();
        expect(at.field.hasPrimaryFocus, isTrue, reason: 'selected');
        expect(text.selection, const TextSelection.collapsed(offset: 2));

        put(
          const TextSelection.collapsed(offset: 2),
          composing: const TextRange(start: 0, end: 2),
        );
        await tester.pump();
        await tester.sendKeyEvent(right);
        await tester.pump();
        expect(
          at.field.hasPrimaryFocus,
          isTrue,
          reason: 'a word in the making',
        );
      },
    );

    testWidgets('are the keyboard\'s while an Android one is up', (
      tester,
    ) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.reset);
      final text = TextEditingController();
      addTearDown(text.dispose);
      final at = await pump(tester, text);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(at.field.hasPrimaryFocus, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
