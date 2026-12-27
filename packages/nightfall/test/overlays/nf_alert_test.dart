import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/overlays/nf_confirm.dart' show NfConfirmContent;
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';
import '../support/probes.dart';

void _noop() {}

NfAlertAction _plain(String id, {String? label, VoidCallback? on = _noop}) =>
    NfAlertAction(id: id, label: label ?? id, onPressed: on);

NfAlertAction _main(
  String id, {
  String? label,
  VoidCallback? on = _noop,
  bool busy = false,
}) => NfAlertAction(
  id: id,
  label: label ?? id,
  role: NfAlertRole.main,
  busy: busy,
  onPressed: on,
);

NfAlertAction _danger(String id, {VoidCallback? on = _noop}) =>
    NfAlertAction(id: id, label: id, role: NfAlertRole.danger, onPressed: on);

/// The words of a long alert: [count] lines and more at any width.
String _long(int count) =>
    [for (var i = 0; i < count; i++) 'Line $i of what is to be read.']
        .join('\n');

/// What a screen reader reads, in the order it reads it.
List<String> reads(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

Finder _button(String label) => find.widgetWithText(NfButton, label);

/// Every size an alert has: 312 wide on a phone, 400 and 440, and 420 on a TV.
const _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

/// Opens [alert] by Enter on a control, and returns what changes it while it is
/// open, and what it closes with.
Future<(ValueNotifier<NfAlert>, List<Object?>)> _open(
  WidgetTester tester,
  NfAlert alert, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1.0,
  bool dismissible = true,
  bool reduceMotion = false,
}) async {
  final now = ValueNotifier(alert);
  addTearDown(now.dispose);
  final closed = <Object?>[];
  await pumpKit(
    tester,
    Builder(
      builder: (context) => NfButton(
        label: 'Open',
        stopId: 'opener',
        autofocus: true,
        onPressed: () => unawaited(
          showNfAlert<String>(
            context,
            dismissible: dismissible,
            builder: (_) => ValueListenableBuilder(
              valueListenable: now,
              builder: (_, alert, _) => alert,
            ),
          ).then(closed.add),
        ),
      ),
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
    reduceMotion: reduceMotion,
  );
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  // Not until all is still: a spinner never is.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return (now, closed);
}

void main() {
  group('its look', () {
    testWidgets('is that of confirmNf, line for line, on every device', (
      tester,
    ) async {
      const title = 'Clear all history?', body = 'This cannot be undone.';
      Map<String, Rect> places() => {
        for (final (name, finder) in [
          ('dialog', find.byType(NfDialogSurface)),
          ('title', find.text(title)),
          ('body', find.text(body)),
          ('cancel', _button('Cancel')),
          ('ok', _button('Clear all')),
        ])
          name: tester.getRect(finder),
      };
      for (final preset in _presets) {
        for (final danger in [false, true]) {
          await openWith(
            tester,
            (context) => confirmNf(
              context,
              title: title,
              body: body,
              confirmLabel: 'Clear all',
              danger: danger,
            ),
            preset: preset,
          );
          final confirm = places();
          final colour = surfaceColor(tester, _button('Clear all'));
          await _open(
            tester,
            NfAlert(
              title: title,
              body: body,
              actions: [
                _plain('Cancel'),
                danger ? _danger('Clear all') : _main('Clear all'),
              ],
            ),
            preset: preset,
          );
          final reason = '${preset.name}, danger: $danger';
          expect(places(), confirm, reason: reason);
          // Focus is on another button there, which on a TV is white.
          if (preset != FormFactorPreset.tv) {
            expect(
              surfaceColor(tester, _button('Clear all')),
              colour,
              reason: reason,
            );
          }
        }
      }
    });

    testWidgets('has what stands under the text where the text ends, and the '
        'title and the text may be left out', (tester) async {
      const box = SizedBox(key: ValueKey('box'), height: 4);
      for (final (preset, gap, above) in [
        (FormFactorPreset.phonePortrait, 16.0, 24.0),
        (FormFactorPreset.tv, 12.0, 20.0),
      ]) {
        await _open(
          tester,
          NfAlert(
            body: 'The Lighthouse',
            actions: [_plain('Close')],
            child: box,
          ),
          preset: preset,
        );
        final child = tester.getRect(find.byKey(const ValueKey('box')));
        final body = tester.getRect(find.text('The Lighthouse'));
        final dialog = tester.getRect(find.byType(NfDialogSurface));
        expect(child.top - body.bottom, gap);
        expect(tester.getRect(_button('Close')).top - child.bottom, above);
        // It keeps to the padding, which the buttons alone reach into.
        expect(child.left - dialog.left, dialog.right - child.right);
      }
    });

    testWidgets('waits with a spinner and its text in one row', (tester) async {
      for (final (preset, direction) in [
        (FormFactorPreset.phonePortrait, TextDirection.ltr),
        (FormFactorPreset.desktop, TextDirection.rtl),
        (FormFactorPreset.tv, TextDirection.ltr),
      ]) {
        final tv = preset == FormFactorPreset.tv;
        await _open(
          tester,
          NfAlert.waiting(text: 'Resolving…', action: _plain('Cancel')),
          preset: preset,
          direction: direction,
        );
        final spinner = tester.getRect(find.byType(NfSpinner));
        final text = tester.getRect(find.text('Resolving…'));
        expect(spinner.width, tv ? 24 : 32);
        expect(spinner.center.dy, moreOrLessEquals(text.center.dy));
        expect(
          direction == TextDirection.ltr
              ? text.left - spinner.right
              : spinner.left - text.right,
          tv ? 12 : 16,
        );
        expect(focusedStopId(), 'alert.Cancel');
      }
    });
  });

  group('its buttons', () {
    testWidgets('stand side by side, or each on a line of its own when they '
        'don\'t fit, in the same order and at the same edge', (tester) async {
      for (final (preset, apart) in [
        // Drawn 40 high in a tap target of 48, so 8 dp apart to the eye.
        (FormFactorPreset.phonePortrait, 0.0),
        (FormFactorPreset.desktop, 8.0),
        (FormFactorPreset.tv, 12.0),
      ]) {
        for (final direction in TextDirection.values) {
          for (final scale in [1.0, 2.0]) {
            var sawLine = false, sawColumn = false;
            // Up to a label that is as wide as a desktop's alert.
            for (var more = 0; more < 60; more += 6) {
              final labels = ['One', 'Two', 'Three${'e' * more}'];
              await _open(
                tester,
                NfAlert(
                  title: 'T',
                  actions: [for (final l in labels) _plain(l)],
                ),
                preset: preset,
                direction: direction,
                textScale: scale,
              );
              final reason = '${preset.name} $direction $scale $more';
              expect(tester.takeException(), isNull, reason: reason);
              final dialog = tester.getRect(find.byType(NfDialogSurface));
              final [one, two, three] = [
                for (final label in labels) tester.getRect(_button(label)),
              ];
              for (final button in [one, two, three]) {
                expect(button.left, greaterThanOrEqualTo(dialog.left));
                expect(button.right, lessThanOrEqualTo(dialog.right));
              }
              final ltr = direction == TextDirection.ltr;
              if (one.top == three.top) {
                expect(sawColumn, isFalse, reason: 'a longer label fits less');
                sawLine = true;
                expect(two.top, one.top, reason: reason);
                expect(ltr, one.left < two.left && two.left < three.left);
              } else {
                sawColumn = true;
                expect(two.top - one.bottom, apart, reason: reason);
                expect(three.top - two.bottom, apart, reason: reason);
                final atLeft = ltr == (preset == FormFactorPreset.tv);
                double edge(Rect button) => atLeft ? button.left : button.right;
                expect({edge(one), edge(two), edge(three)}, hasLength(1));
              }
            }
            expect(sawColumn, isTrue, reason: '${preset.name} $scale');
            if (scale == 1) expect(sawLine, isTrue, reason: preset.name);
          }
        }
      }
    });

    testWidgets('stay in sight under a text that scrolls, and scroll with it '
        'only where they could take half of the room', (tester) async {
      final three = [_plain('Cancel'), _danger('Delete'), _main('Play now')];
      for (final (preset, scale, actions, stay) in [
        (FormFactorPreset.phonePortrait, 2.0, three, true),
        (FormFactorPreset.phoneLandscape, 1.0, [_plain('Close')], true),
        (FormFactorPreset.phoneLandscape, 2.0, [_plain('Close')], true),
        (FormFactorPreset.phoneLandscape, 2.0, three, false),
        (FormFactorPreset.desktop, 2.0, three, true),
        (FormFactorPreset.tv, 1.0, three, true),
      ]) {
        final reason = '${preset.name} $scale ${actions.length}';
        await _open(
          tester,
          NfAlert(title: 'Read this', body: _long(60), actions: actions),
          preset: preset,
          textScale: scale,
        );
        expect(tester.takeException(), isNull, reason: reason);
        final window = Offset.zero & preset.logicalSize;
        final dialog = tester.getRect(find.byType(NfDialogSurface));
        Rect last() => tester.getRect(_button(actions.last.label));
        if (stay) {
          expect(last().bottom, lessThan(dialog.bottom), reason: reason);
          // And the alert is read from its start.
          expect(
            window.contains(tester.getRect(find.text('Read this')).topLeft),
            isTrue,
            reason: reason,
          );
        }
        final before = last();
        await tester.drag(
          find.descendant(
            of: find.byType(NfAlert),
            matching: find.byType(SingleChildScrollView),
          ),
          const Offset(0, -80),
        );
        await tester.pumpAndSettle();
        expect(last() == before, stay, reason: reason);
      }
    });

    testWidgets('keep what they were at when the room turns', (tester) async {
      final (_, _) = await _open(
        tester,
        NfAlert(
          title: 'Already downloaded',
          body: _long(4),
          actions: [_plain('Cancel'), _danger('Delete'), _main('Play now')],
        ),
        preset: FormFactorPreset.phoneLandscape,
      );
      final scrolling = find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: _button('Delete'),
      );
      await press(tester, 'L');
      expect(focusedStopId(), 'alert.Delete');
      expect(scrolling, findsOneWidget);
      tester.view.physicalSize =
          FormFactorPreset.phonePortrait.logicalSize *
          tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      expect(scrolling, findsNothing);
      expect(focusedStopId(), 'alert.Delete');
      expect(tester.takeException(), isNull);
    });
  });

  group('focus', () {
    testWidgets('starts on what the alert is about, else on the last button '
        'that destroys nothing', (tester) async {
      for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
        for (final (actions, first) in [
          ([_plain('a'), _danger('b'), _main('c')], 'c'),
          ([_main('a'), _plain('b')], 'a'),
          ([_danger('a'), _plain('b'), _plain('c')], 'c'),
          ([_plain('a'), _danger('b')], 'a'),
          ([_danger('a')], 'a'),
          ([_plain('a'), _main('b', on: null)], 'a'),
        ]) {
          await _open(tester, NfAlert(actions: actions), preset: preset);
          expect(focusedStopId(), 'alert.$first');
        }
      }
    });

    testWidgets('stays on its button whatever else of it changes', (
      tester,
    ) async {
      final (now, _) = await _open(
        tester,
        NfAlert(
          actions: [
            _plain('Cancel'),
            _main('go', label: 'Download now'),
          ],
        ),
      );
      for (final actions in [
        [_plain('Cancel'), _main('go', label: 'Checking…', busy: true)],
        [_plain('Cancel'), _main('go', label: 'Select another source')],
        [_main('go', label: 'Retry'), _plain('Cancel')],
        [_plain('go', label: 'Retry'), _main('Cancel')],
        [_plain('go', label: 'Retry')],
      ]) {
        now.value = NfAlert(actions: actions);
        await tester.pump();
        expect(focusedStopId(), 'alert.go');
      }
    });

    testWidgets('goes to where it would start when its button goes or is '
        'switched off, before the next frame, and never to what destroys', (
      tester,
    ) async {
      for (final (start, steps, before, after, first) in [
        // What the alert was about goes: its place is next to Delete's.
        (
          [_plain('a'), _danger('b'), _main('c')],
          '',
          'c',
          [_plain('a'), _danger('b')],
          'a',
        ),
        (
          [_plain('a'), _danger('b'), _main('c')],
          '',
          'c',
          [_plain('a'), _danger('b'), _main('c', on: null)],
          'a',
        ),
        // Another one takes its place.
        ([_plain('a'), _main('b')], '', 'b', [_plain('a'), _main('c')], 'c'),
        // One in the middle goes, with what destroys on its left.
        (
          [_danger('a'), _plain('b'), _plain('c')],
          'L',
          'b',
          [_danger('a'), _plain('c')],
          'c',
        ),
        // All of them go.
        ([_plain('a'), _main('b')], 'L', 'a', [_plain('c')], 'c'),
      ]) {
        final (now, _) = await _open(tester, NfAlert(actions: start));
        if (steps.isNotEmpty) await press(tester, steps);
        expect(focusedStopId(), 'alert.$before');
        now.value = NfAlert(actions: after);
        await tester.pump();
        expect(focusedStopId(), 'alert.$first');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'alert.$first');
      }
    });

    testWidgets('never goes to what stands under the text', (tester) async {
      await _open(
        tester,
        NfAlert(
          title: 'Downloading',
          actions: [_plain('Cancel')],
          child: const TestStop('under'),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'alert.Cancel');
    });

    testWidgets('is left alone when another button goes', (tester) async {
      final (now, _) = await _open(
        tester,
        NfAlert(actions: [_danger('a'), _plain('b'), _main('c')]),
      );
      await press(tester, 'L');
      now.value = NfAlert(actions: [_danger('a'), _plain('b')]);
      await tester.pump();
      expect(focusedStopId(), 'alert.b');
    });

    testWidgets('comes back to where it would start, when the one that opened '
        'a question over the alert has gone meanwhile', (tester) async {
      for (final (start, left) in [
        // What had focus before it is what destroys, and is no place to be.
        (
          [_plain('Pause'), _danger('Delete'), _plain('Close')],
          [_danger('Delete'), _plain('Close')],
        ),
        (
          [_danger('Delete'), _plain('Pause'), _plain('Close')],
          [_plain('Pause'), _plain('Close')],
        ),
      ]) {
        final (now, _) = await _open(tester, NfAlert(actions: start));
        await press(tester, 'L L');
        expect(focusedStopId(), 'alert.${start.first.id}');
        final context = tester.element(find.byType(NfAlert));
        final answer = confirmNf(context, title: 'Sure?', confirmLabel: 'Yes');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'confirm.cancel');
        for (final percent in ['41 %', '42 %']) {
          now.value = NfAlert(body: percent, actions: left);
          await tester.pump();
          expect(focusedStopId(), 'confirm.cancel', reason: 'still asked');
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(await answer, isFalse);
        expect(focusedStopId(), 'alert.Close');
      }
    });

    testWidgets('stays where it was when a question over the alert is '
        'answered, whatever else has changed meanwhile', (tester) async {
      final (now, _) = await _open(
        tester,
        NfAlert(actions: [_plain('Pause'), _danger('Delete'), _main('Play')]),
      );
      await press(tester, 'L');
      final context = tester.element(find.byType(NfAlert));
      unawaited(confirmNf(context, title: 'Sure?', confirmLabel: 'Yes'));
      await tester.pumpAndSettle();
      now.value = NfAlert(actions: [_danger('Delete'), _main('Play')]);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'alert.Delete');
    });

    testWidgets('comes back with the first button that can take it, when all '
        'of them were off', (tester) async {
      final (now, _) = await _open(
        tester,
        NfAlert(actions: [_plain('a'), _main('b')]),
      );
      now.value = NfAlert(
        actions: [_plain('a', on: null), _main('b', on: null)],
      );
      await tester.pumpAndSettle();
      now.value = NfAlert(actions: [_plain('a', on: null), _main('b')]);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'alert.b');
    });

    testWidgets('scrolls what is above the buttons with the arrows no button '
        'takes, and stays where it is', (tester) async {
      for (final reduceMotion in [false, true]) {
        await _open(
          tester,
          NfAlert(
            title: 'Read this',
            body: _long(80),
            actions: [_plain('Cancel'), _main('Play')],
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: reduceMotion,
        );
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position;
        expect(position.pixels, 0);
        await press(tester, 'U');
        expect(position.pixels, 0, reason: 'nothing is above it');
        var last = 0.0;
        for (var i = 0; i < 40 && position.extentAfter > 0; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
          if (reduceMotion) {
            expect(position.pixels, greaterThan(last), reason: 'at once');
          }
          await tester.pumpAndSettle();
          expect(
            position.pixels - last,
            inExclusiveRange(0, position.viewportDimension),
            reason: 'no line is skipped',
          );
          last = position.pixels;
        }
        expect(position.extentAfter, 0);
        expect(focusedStopId(), 'alert.Play');
        await press(tester, 'L U');
        expect(position.pixels, lessThan(last));
        expect(focusedStopId(), 'alert.Cancel');
      }
    });

    testWidgets('goes back to what opened the alert, however it closes', (
      tester,
    ) async {
      for (final dismissible in [true, false]) {
        for (final way in ['Esc', 'Back', 'outside', 'button']) {
          final (now, closed) = await _open(
            tester,
            NfAlert(actions: [_plain('Close')]),
            dismissible: dismissible,
          );
          switch (way) {
            case 'Esc':
              await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            case 'Back':
              await tester.binding.handlePopRoute();
            case 'outside':
              await tester.tapAt(const Offset(10, 10));
            default:
              now.value = NfAlert(
                actions: [
                  _plain(
                    'Close',
                    on: () => NfAlert.close(
                      tester.element(find.byType(NfAlert)),
                      'done',
                    ),
                  ),
                ],
              );
              await tester.pump();
              await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          }
          await tester.pumpAndSettle();
          final stays = way == 'outside' && !dismissible;
          expect(closed, stays ? isEmpty : [way == 'button' ? 'done' : null]);
          if (!stays) expect(focusedStopId(), 'opener');
        }
      }
    });

    testWidgets('that came with a held Enter presses nothing', (tester) async {
      var pressed = 0;
      final now = NfAlert(actions: [_main('Go', on: () => pressed++)]);
      await pumpKit(
        tester,
        Builder(
          builder: (context) => NfButton(
            label: 'Open',
            autofocus: true,
            onPressed: () =>
                unawaited(showNfAlert<void>(context, builder: (_) => now)),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'alert.Go');
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(pressed, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(pressed, 1);
    });
  });

  group('closing it', () {
    // The page is in a navigator inside the root one, as the app's tabs are, and
    // the alert is on the root one.
    testWidgets('closes nothing else, however late or from where it is asked', (
      tester,
    ) async {
      late BuildContext page;
      late BuildContext inside;
      final closed = <Object?>[];
      await pumpKit(
        tester,
        Navigator(
          onGenerateInitialRoutes: (_, _) => [
            for (final name in ['first', 'second'])
              PageRouteBuilder<void>(
                pageBuilder: (context, _, _) {
                  page = context;
                  return Text(name);
                },
              ),
          ],
        ),
      );
      Future<void> open() async {
        unawaited(
          showNfAlert<String>(
            page,
            builder: (context) {
              inside = context;
              return NfAlert(title: 'Alert', actions: [_plain('Close')]);
            },
          ).then(closed.add),
        );
        await tester.pumpAndSettle();
      }

      void expectStands({required bool alert}) {
        expect(find.text('second'), findsOneWidget);
        expect(find.text('Alert'), alert ? findsOneWidget : findsNothing);
      }

      await open();
      // From the page that opened it, which is a mistake.
      expect(() => NfAlert.close(page), throwsAssertionError);
      await tester.pumpAndSettle();
      expectStands(alert: true);

      // While something lies over it.
      unawaited(
        showNfAlert<void>(
          page,
          builder: (_) => NfAlert(title: 'Over', actions: [_plain('Yes')]),
        ),
      );
      await tester.pumpAndSettle();
      NfAlert.close(inside, 'too early');
      await tester.pumpAndSettle();
      expect(find.text('Over'), findsOneWidget);
      expectStands(alert: true);
      Navigator.of(inside).pop();
      await tester.pumpAndSettle();
      expect(closed, isEmpty);

      NfAlert.close(inside, 'done');
      // A second answer in the same frame, one while it fades out, and one once
      // it has gone.
      NfAlert.close(inside, 'late');
      await tester.pump(const Duration(milliseconds: 20));
      NfAlert.close(inside, 'late');
      await tester.pumpAndSettle();
      NfAlert.close(inside, 'late');
      await tester.pumpAndSettle();
      expect(closed, ['done']);
      expectStands(alert: false);

      // And after Back.
      await open();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 20));
      NfAlert.close(inside, 'late');
      await tester.pumpAndSettle();
      expect(closed, ['done', null]);
      expectStands(alert: false);
    });
  });

  group('a screen reader', () {
    testWidgets('hears the title, the text and the buttons in their order, and '
        'the alert is called by its title', (tester) async {
      await withSemantics(tester, () async {
        await _open(
          tester,
          NfAlert(
            title: 'Already downloaded',
            body: 'What would you like to do?',
            actions: [_plain('Cancel'), _danger('Delete'), _main('Play now')],
            child: const Text('1.4 GB'),
          ),
        );
        expect(reads(tester), [
          'Already downloaded',
          'What would you like to do?',
          '1.4 GB',
          'Cancel',
          'Delete',
          'Play now',
          'Dismiss',
        ]);
        expect(
          tester.getSemantics(find.text('Already downloaded')),
          isSemantics(isHeader: true, namesRoute: true),
        );
        expect(
          tester.getSemantics(find.text('What would you like to do?')),
          isSemantics(isLiveRegion: false, namesRoute: false),
        );
      });
    });

    testWidgets('hears a text that changes while the alert is open, and no '
        'percent under it', (tester) async {
      await withSemantics(tester, () async {
        final (now, _) = await _open(
          tester,
          NfAlert.waiting(text: 'Resolving…', action: _plain('Cancel')),
        );
        expect(
          tester.getSemantics(find.text('Resolving…')),
          isSemantics(namesRoute: true, isLiveRegion: false),
        );
        now.value = NfAlert.waiting(
          text: 'Preparing torrent…',
          action: _plain('Cancel'),
        );
        await tester.pump();
        expect(
          tester.getSemantics(find.text('Preparing torrent…')),
          isSemantics(isLiveRegion: true),
        );
        now.value = NfAlert(
          title: 'Downloading',
          body: 'No links.',
          actions: [_plain('Cancel')],
          child: const Text('43%'),
        );
        await tester.pump();
        expect(
          tester.getSemantics(find.text('No links.')),
          isSemantics(isLiveRegion: true),
        );
        expect(
          tester.getSemantics(find.text('43%')),
          isSemantics(isLiveRegion: false),
        );
      });
    });

    testWidgets('hears a title that changes over the same text, and not the '
        'text again', (tester) async {
      await withSemantics(tester, () async {
        NfAlert alert(String title) => NfAlert(
          title: title,
          body: 'The Lighthouse',
          actions: [_plain('Cancel')],
        );
        final (now, _) = await _open(tester, alert('Downloading'));
        expect(
          tester.getSemantics(find.text('Downloading')),
          isSemantics(isLiveRegion: false),
        );
        now.value = alert('Download paused');
        await tester.pump();
        expect(
          tester.getSemantics(find.text('Download paused')),
          isSemantics(isLiveRegion: true, isHeader: true),
        );
        expect(
          tester.getSemantics(find.text('The Lighthouse')),
          isSemantics(isLiveRegion: false),
        );
      });
    });

    testWidgets('hears an alert without a title called by its text', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        await _open(
          tester,
          NfAlert(body: 'No links.', actions: [_plain('Close')]),
        );
        expect(
          tester.getSemantics(find.text('No links.')),
          isSemantics(namesRoute: true),
        );
      });
    });
  });

  testWidgets('an alert at rest asks for no frame', (tester) async {
    await _open(
      tester,
      NfAlert(title: 'T', body: _long(80), actions: [_main('Go')]),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('an alert without a button, with four, with two of one id or two '
      'main ones is a mistake, caught in debug builds, and so is a button that '
      'is busy and off', (tester) async {
    expect(() => _main('a', on: null, busy: true), throwsAssertionError);
    for (final actions in [
      const <NfAlertAction>[],
      [for (final id in 'abcd'.split('')) _plain(id)],
      [_plain('a'), _plain('a')],
      [_main('a'), _main('b')],
    ]) {
      await pumpKit(tester, NfAlert(actions: actions));
      expect(tester.takeException(), isAssertionError);
    }
  });

  kitGolden('nf_alert', () => const _AlertSpecimen()); // Alerts with content of their own: three buttons each on its line, a danger one, a busy one, the waiting form
}

/// Four alerts as an open route holds them, without its scrim.
class _AlertSpecimen extends StatelessWidget {
  const _AlertSpecimen();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    Widget alert(NfAlert content) => Padding(
      padding: EdgeInsets.all(tokens.spacing.s16),
      child: NfDialogSurface(
        width: tokens.sizes.alertWidth,
        padding: tokens.sizes.alertPadding,
        bleed: NfConfirmContent.bleedOf(tokens),
        scrollable: false,
        child: content,
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 2 * (tokens.sizes.alertWidth + 2 * tokens.spacing.s16),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            alert(
              const NfAlert(
                title: 'Already downloaded',
                body: 'What would you like to do with The Lighthouse?',
                actions: [
                  NfAlertAction(id: 'no', label: 'Cancel', onPressed: _noop),
                  NfAlertAction(
                    id: 'delete',
                    label: 'Delete this copy',
                    icon: NfIcons.trash,
                    role: NfAlertRole.danger,
                    onPressed: _noop,
                  ),
                  NfAlertAction(
                    id: 'play',
                    label: 'Play the saved copy now',
                    icon: NfIcons.play,
                    role: NfAlertRole.main,
                    onPressed: _noop,
                  ),
                ],
              ),
            ),
            alert(
              const NfAlert(
                title: 'Downloading',
                body: 'The Lighthouse',
                actions: [
                  NfAlertAction(
                    id: 'delete',
                    label: 'Cancel',
                    role: NfAlertRole.danger,
                    onPressed: _noop,
                  ),
                  NfAlertAction(
                    id: 'pause',
                    label: 'Pause',
                    icon: NfIcons.pause,
                    onPressed: _noop,
                  ),
                  NfAlertAction(id: 'close', label: 'Close', onPressed: _noop),
                ],
                child: NfProgressBar(value: 0.43),
              ),
            ),
            alert(
              const NfAlert(
                title: 'Download',
                body: 'Kestrel · 1080p',
                actions: [
                  NfAlertAction(id: 'no', label: 'Cancel', onPressed: _noop),
                  NfAlertAction(
                    id: 'go',
                    label: 'Checking…',
                    role: NfAlertRole.main,
                    busy: true,
                    onPressed: _noop,
                  ),
                ],
              ),
            ),
            alert(
              NfAlert.waiting(
                text: 'Resolving…',
                action: const NfAlertAction(
                  id: 'no',
                  label: 'Cancel',
                  onPressed: _noop,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
