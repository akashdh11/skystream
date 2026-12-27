import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart'
    show SemanticsHintOverrides, SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/media_rows.dart';

const phone = FormFactorPreset.phonePortrait;
const tablet = FormFactorPreset.tabletPortrait;
const desktop = FormFactorPreset.desktop;
const tv = FormFactorPreset.tv;

void main() {
  /// Row [i] of a list, with [actions].
  NfMediaRow row(
    int i,
    List<NfMediaRowAction> actions, {
    bool? expanded,
    void Function(Offset? at)? onOptions,
    VoidCallback? onTap,
    NfCheckValue? check,
    String? checkLabel,
  }) => NfMediaRow(
    art: rowArt,
    title: 'Row $i',
    status: done,
    actions: actions,
    expanded: expanded,
    onExpand: expanded == null ? null : () {},
    expandLabel: expanded == null ? null : 'Open',
    check: check,
    checkLabel: checkLabel,
    onTap: onTap ?? () {},
    onOptions: onOptions,
    stopId: 'r$i',
    order: i,
    autofocus: i == 0,
  );
  Widget list(List<Widget> rows, {FormFactorPreset preset = tv}) => FocusGroup(
    id: 'rows',
    kind: FocusGroupKind.list,
    child: rowPage(preset, rows),
  );

  group('keys', () {
    testWidgets(
      'the end direction walks from the row to its actions and the chevron, and the start comes back; at the row it is the edge rule\'s',
      (tester) async {
        for (final direction in TextDirection.values) {
          final (end, start) = direction == TextDirection.ltr
              ? ('R', 'L')
              : ('L', 'R');
          final edges = <TraversalDirection>[];
          await pumpKit(
            tester,
            FocusGroup(
              id: 'page',
              kind: FocusGroupKind.panel,
              onEdge: (direction) {
                edges.add(direction);
                return false;
              },
              child: list([
                row(0, [playAction(), moreAction()], expanded: false),
              ], preset: desktop),
            ),
            preset: desktop,
            direction: direction,
          );
          expectFocus('r0');
          for (final stop in ['r0.play', 'r0.more', 'r0.expand', 'r0.expand']) {
            await press(tester, end);
            expectFocus(stop);
          }
          expect(edges, isEmpty);
          for (final stop in ['r0.more', 'r0.play', 'r0']) {
            await press(tester, start);
            expectFocus(stop);
          }
          expect(edges, isEmpty);
          await press(tester, start);
          expectFocus('r0');
          expect(edges, [
            direction == TextDirection.ltr
                ? TraversalDirection.left
                : TraversalDirection.right,
          ]);
        }
      },
    );

    testWidgets(
      'Up and Down go to the same action in the next row, else to its last, and from row to row; a show between them, its chevron no stop on a TV',
      (tester) async {
        await pumpKit(
          tester,
          list([
            row(0, [playAction(), deleteAction()]),
            row(1, [deleteAction()]),
            row(2, const []),
            row(3, [deleteAction()], expanded: false),
            row(4, [playAction(), deleteAction()]),
          ]),
          preset: tv,
        );
        Future<void> walk(String keys, List<String> stops) async {
          for (final (i, key) in keys.split('').indexed) {
            await press(tester, key);
            expectFocus(stops[i]);
          }
        }

        await walk('DDDDUUUU', [
          'r1',
          'r2',
          'r3',
          'r4',
          'r3',
          'r2',
          'r1',
          'r0',
        ]);
        // Play, which the next has not: its last, Delete, and on by that name.
        await walk('RD', ['r0.play', 'r1.delete']);
        await walk('U', ['r0.delete']);
        // Through a row with no action the way goes on from the row.
        await walk('DDD', ['r1.delete', 'r2', 'r3']);
        await walk('RR', ['r3.delete', 'r3.delete']);
        await walk('DU', ['r4.delete', 'r3.delete']);
      },
    );

    testWidgets(
      'Down from the toolbar over the rows is the first row itself, whichever button it comes from and however the list is entered',
      (tester) async {
        for (final entry in [
          FocusEntry.first,
          FocusEntry.remembered,
          FocusEntry.sameOrder,
        ]) {
          for (final id in ['pause', 'select']) {
            await pumpKit(
              tester,
              FocusGroup(
                id: 'page',
                kind: FocusGroupKind.panel,
                child: Column(
                  children: [
                    NfToolbar(
                      id: 'queue',
                      icon: NfIcons.library,
                      title: 'Download queue',
                      actions: [
                        for (final id in ['pause', 'select'])
                          NfToolbarAction(
                            id: id,
                            icon: NfIcons.pause,
                            label: id,
                            onPressed: () {},
                          ),
                      ],
                    ),
                    FocusGroup(
                      id: 'rows',
                      kind: FocusGroupKind.list,
                      entry: entry,
                      child: Column(
                        children: [
                          for (var i = 0; i < 4; i++)
                            row(i, [playAction(), deleteAction()]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              preset: tv,
            );
            // Nothing in the list remembered but its first row.
            expectFocus('r0');
            stopNode('queue.$id')!.requestFocus();
            await tester.pump();
            await press(tester, 'D');
            expectFocus('r0');
          }
        }
      },
    );

    testWidgets(
      'a held Down and Up run through a lazy list of 60 rows on the same action, one row a repeat',
      (tester) async {
        await pumpKit(
          tester,
          FocusGroup(
            id: 'rows',
            kind: FocusGroupKind.list,
            child: ListView.builder(
              itemCount: 60,
              itemBuilder: (_, i) =>
                  row(i, [if (i % 3 != 1) playAction(), deleteAction()]),
            ),
          ),
          preset: tv,
        );
        await press(tester, 'RR');
        expectFocus('r0.delete');
        await hold(tester, 'D', repeats: 58);
        await tester.pumpAndSettle();
        expectFocus('r59.delete');
        await hold(tester, 'U', repeats: 58);
        await tester.pumpAndSettle();
        expectFocus('r0.delete');
        // On the rows themselves too.
        await press(tester, 'LL');
        expectFocus('r0');
        await hold(tester, 'D', repeats: 58);
        await tester.pumpAndSettle();
        expectFocus('r59');
      },
    );

    testWidgets(
      'the discs lie in the same places in the row that has focus and in the others, 12 dp apart',
      (tester) async {
        await pumpKit(
          tester,
          list([
            for (var i = 0; i < 3; i++) row(i, [playAction(), deleteAction()]),
          ]),
          preset: tv,
        );
        List<List<double>> places() => [
          for (var i = 0; i < 3; i++)
            [
              for (final id in ['play', 'delete'])
                tester.getRect(findStop('r$i.$id')).left,
            ],
        ];
        final rest = places();
        expect(rest.toSet().map((r) => r.join()).toSet(), hasLength(1));
        expect(rest[0][1] - rest[0][0], 30 + 12);
        for (final keys in ['D', 'R', 'R', 'D']) {
          await press(tester, keys);
          await tester.pumpAndSettle();
          expect(places(), rest, reason: keys);
        }
      },
    );

    testWidgets('Tab goes through the row, its actions and the next row', (
      tester,
    ) async {
      await pumpKit(
        tester,
        list([
          row(0, [playAction(), moreAction()], expanded: true),
          row(1, [moreAction()]),
        ], preset: desktop),
        preset: desktop,
      );
      for (final stop in ['r0.play', 'r0.more', 'r0.expand', 'r1', 'r1.more']) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expectFocus(stop);
      }
    });

    testWidgets(
      'focus on an action that goes, as selecting begins, lands on its row',
      (tester) async {
        final check = ValueNotifier<NfCheckValue?>(null);
        addTearDown(check.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder(
            valueListenable: check,
            builder: (_, check, _) => list([
              for (var i = 0; i < 3; i++)
                row(i, [playAction(), deleteAction()], check: check),
            ]),
          ),
          preset: tv,
        );
        await press(tester, 'DRR');
        expectFocus('r1.delete');
        check.value = NfCheckValue.off;
        await tester.pumpAndSettle();
        expectFocus('r1');
      },
    );

    testWidgets(
      'a press that turns Pause into Resume leaves focus on the button in its place, and a row that comes later is walked where it stands',
      (tester) async {
        final paused = ValueNotifier(false), more = ValueNotifier(false);
        addTearDown(paused.dispose);
        addTearDown(more.dispose);
        NfMediaRowAction toggle(bool resume) => NfMediaRowAction(
          id: resume ? 'resume' : 'pause',
          order: 10,
          icon: resume ? NfIcons.play : NfIcons.pause,
          label: resume ? 'Resume' : 'Pause',
          onPressed: () => paused.value = !paused.value,
        );
        await pumpKit(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([paused, more]),
            builder: (_, _) => list([
              KeyedSubtree(
                key: const ValueKey(0),
                child: row(0, [toggle(paused.value), deleteAction()]),
              ),
              if (more.value)
                KeyedSubtree(
                  key: const ValueKey(1),
                  child: row(1, [deleteAction()]),
                ),
              KeyedSubtree(
                key: const ValueKey(2),
                child: row(2, [deleteAction()]),
              ),
            ]),
          ),
          preset: tv,
        );
        await press(tester, 'R');
        expectFocus('r0.pause');
        for (final stop in ['r0.resume', 'r0.pause']) {
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expectFocus(stop);
        }
        more.value = true;
        await tester.pumpAndSettle();
        await press(tester, 'R');
        for (final (key, stop) in [
          ('D', 'r1.delete'),
          ('D', 'r2.delete'),
          ('U', 'r1.delete'),
          ('U', 'r0.delete'),
        ]) {
          await press(tester, key);
          expectFocus(stop);
        }
      },
    );
  });

  group('options', () {
    testWidgets(
      'long press, right click, the Menu key, Shift+F10 and OK held ask for the row\'s, by the pointer or by the row',
      (tester) async {
        final asked = <Offset?>[];
        var taps = 0;
        await pumpKit(
          tester,
          list([
            row(0, [playAction()], onOptions: asked.add, onTap: () => taps++),
          ]),
          preset: tv,
        );
        await press(tester, 'M');
        expect(asked, [null]);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expect(asked, [null, null]);
        await hold(tester, 'O', repeats: 3);
        expect(asked, [null, null, null]);
        expect(taps, 0);
        await press(tester, 'O');
        expect(taps, 1);
        final middle = tester.getCenter(rowLines());
        await tester.longPressAt(middle);
        await tester.tapAt(middle, buttons: kSecondaryMouseButton);
        expect(asked.skip(3), [middle, middle]);
        expect(taps, 1);
      },
    );

    testWidgets(
      'on an action and on the chevron the Menu key and Shift+F10 open the row\'s, a right click too, and OK acts at once',
      (tester) async {
        final asked = <Offset?>[];
        var played = 0, taps = 0;
        await pumpKit(
          tester,
          list([
            row(
              0,
              [playAction(() => played++), moreAction()],
              expanded: false,
              onOptions: asked.add,
              onTap: () => taps++,
            ),
          ], preset: desktop),
          preset: desktop,
        );
        for (final stop in ['r0.play', 'r0.more', 'r0.expand']) {
          asked.clear();
          await press(tester, 'R');
          expectFocus(stop);
          await press(tester, 'M');
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.f10);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          expect(asked, [null, null], reason: stop);
          // The menu opens by what has focus, so focus stays on the action.
          expectFocus(stop);
          final middle = tester.getCenter(findStop(stop));
          await tester.tapAt(middle, buttons: kSecondaryMouseButton);
          expect(asked.last, middle, reason: stop);
        }
        await press(tester, 'LL');
        expectFocus('r0.play');
        asked.clear();
        // As the key goes down, and held it asks for nothing.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        expect(played, 1);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        expect([played, asked, taps], [1, isEmpty, 0]);
      },
    );

    testWidgets(
      'the ⋯ asks for the row\'s, and has focus by then, for a click, a tap and a key, and the row is not pressed',
      (tester) async {
        for (final preset in [phone, tablet, desktop, tv]) {
          final asked = <(Offset?, String?)>[];
          var taps = 0;
          await pumpKit(
            tester,
            list([
              row(
                0,
                const [NfMediaRowAction.more(order: 20, label: 'More options')],
                onOptions: (at) => asked.add((
                  at,
                  FocusStop.idOf(FocusManager.instance.primaryFocus),
                )),
                onTap: () => taps++,
              ),
            ], preset: preset),
            preset: preset,
          );
          final more = find.byType(NfIconButton);
          expect(tester.widget<NfIconButton>(more).icon, NfIcons.more);
          expectFocus('r0');
          await tester.tapAt(
            tester.getCenter(more),
            kind: PointerDeviceKind.mouse,
          );
          stopNode('r0')!.requestFocus();
          await tester.pump();
          await tester.tap(more);
          await tester.pump();
          await press(tester, 'O');
          expect(asked, List.filled(3, (null, 'r0.more')), reason: preset.name);
          expect(taps, 0, reason: preset.name);
        }
      },
    );

    testWidgets(
      'so the menu opens under the ⋯, their ends on one line, or over it at the foot of the window, and gives focus back to it',
      (tester) async {
        for (final preset in [tablet, desktop]) {
          for (final direction in TextDirection.values) {
            for (final foot in [false, true]) {
              final reason = '${preset.name} ${direction.name} $foot';
              await pumpKit(
                tester,
                Align(
                  alignment: foot
                      ? Alignment.bottomCenter
                      : Alignment.topCenter,
                  child: SizedBox(
                    width: rowWidth(preset),
                    child: Builder(
                      builder: (page) => row(
                        0,
                        const [
                          NfMediaRowAction.more(
                            order: 20,
                            label: 'More options',
                          ),
                        ],
                        onOptions: (at) => showNfMenu<int>(
                          page,
                          at: at,
                          actions: const [
                            NfMenuAction(label: 'Play', value: 0),
                            NfMenuAction(label: 'Delete', value: 1),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                preset: preset,
                direction: direction,
              );
              final more = find.byType(NfIconButton);
              await tester.tap(more);
              await tester.pumpAndSettle();
              final box = tester.getRect(more);
              final menu = tester.getRect(find.byType(NfPopoverSurface));
              expect(
                direction == TextDirection.ltr
                    ? [menu.right, foot ? menu.bottom : menu.top]
                    : [menu.left, foot ? menu.bottom : menu.top],
                direction == TextDirection.ltr
                    ? [box.right, foot ? box.top : box.bottom]
                    : [box.left, foot ? box.top : box.bottom],
                reason: reason,
              );
              await tester.sendKeyEvent(LogicalKeyboardKey.escape);
              await tester.pumpAndSettle();
              expect(find.byType(NfPopoverSurface), findsNothing);
              expectFocus('r0.more');
            }
          }
        }
      },
    );

    testWidgets('a ⋯ in a row without options is a mistake', (tester) async {
      await pumpKit(
        tester,
        list([
          row(0, const [
            NfMediaRowAction.more(order: 20, label: 'More options'),
          ]),
        ]),
        preset: tv,
      );
      expect(tester.takeException(), isAssertionError);
    });
  });

  group('a tick', () {
    testWidgets(
      'builds and paints the slot alone: neither the art nor the lines again, a label among the actions or none, beside the text or under it',
      (tester) async {
        for (final (name, scale, compact, actions) in [
          ('discs', 1.0, false, [playAction()]),
          ('a label', 1.0, false, [retryAction(), moreAction()]),
          ('a label under the text', 2.0, false, [retryAction()]),
          ('an episode', 1.0, true, [retryAction()]),
        ]) {
          final value = ValueNotifier<double>(.1);
          addTearDown(value.dispose);
          var paints = 0, artPaints = 0;
          final progress = ValueListenableBuilder(
            valueListenable: value,
            builder: (_, value, _) => NfMediaRowProgress(
              value: value,
              caption: '${(value * 1.9).toStringAsFixed(1)} of 1.9 GB',
              percent: '${(value * 100).round()}%',
            ),
          );
          await pumpKit(
            tester,
            rowPage(phone, [
              RepaintBoundary(
                // In the layer the row's lines are painted in.
                child: CustomPaint(
                  painter: _PaintCount(() => paints++),
                  child: compact
                      ? NfMediaRow.compact(
                          title: 'S2 E4: Lantern Hill',
                          status: failed,
                          progress: progress,
                          actions: actions,
                          onTap: () {},
                          stopId: name,
                        )
                      : NfMediaRow(
                          art: CustomPaint(
                            painter: _PaintCount(() => artPaints++),
                          ),
                          title: 'Midnight Ferry',
                          status: running,
                          progress: progress,
                          actions: actions,
                          onTap: () {},
                          stopId: name,
                        ),
                ),
              ),
            ]),
            textScale: scale,
          );
          await tester.pumpAndSettle();
          final before = [1, if (compact) 0 else 1];
          expect([paints, artPaints], before, reason: name);
          final built = <Element>[];
          debugOnRebuildDirtyWidget = (e, _) => built.add(e);
          addTearDown(() => debugOnRebuildDirtyWidget = null);
          final slot = tester.element(rowSlot());
          for (var i = 1; i < 10; i++) {
            value.value = i / 10;
            await tester.pump();
            expect(tester.binding.hasScheduledFrame, isFalse, reason: name);
          }
          debugOnRebuildDirtyWidget = null;
          expect(find.text('90%'), findsOneWidget, reason: name);
          expect([paints, artPaints], before, reason: name);
          expect(built, isNotEmpty, reason: name);
          for (final e in built) {
            var inside = false;
            e.visitAncestorElements((a) => !(inside = identical(a, slot)));
            expect(inside, isTrue, reason: '$name: $e was built');
          }
        }
      },
    );

    testWidgets(
      'the slot has its height whatever it holds, and it is what the bar, the gap and the caption take, on each device at 100, 150 and 200 %',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final scale in [1.0, 1.5, 2.0]) {
            final reason = '${preset.name} $scale';
            Future<double> height(Widget progress) async {
              await pumpKit(
                tester,
                rowPage(preset, [
                  NfMediaRow(
                    art: rowArt,
                    title: 'Midnight Ferry',
                    progress: progress,
                    onTap: () {},
                    stopId: 'film',
                  ),
                ]),
                preset: preset,
                textScale: scale,
              );
              return tester.getSize(rowSlot()).height;
            }

            final slot = await height(const SizedBox.shrink());
            const progress = NfMediaRowProgress(
              value: .4,
              caption: '0.8 of 1.9 GB',
              percent: '42%',
            );
            expect(await height(progress), slot, reason: reason);
            // The token is what the row adds up before a bar is built.
            expect(
              tester.getSize(find.byType(NfProgressBar)).height,
              NfTokens.forDevice(preset.device).sizes.progressBar,
              reason: reason,
            );
            await pumpKit(
              tester,
              const Center(child: SizedBox(width: 200, child: progress)),
              preset: preset,
              textScale: scale,
            );
            expect(
              tester.getSize(find.byType(NfMediaRowProgress)).height,
              slot,
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'nothing yet is an empty bar, and no known end is the bar\'s dashes',
      (tester) async {
        for (final value in [0.0, null]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 200,
                child: NfMediaRowProgress(value: value, caption: '0.8 GB'),
              ),
            ),
          );
          final bar = find.byType(NfProgressBar);
          expect(tester.widget<NfProgressBar>(bar).value, value);
          expect(
            bar,
            paintsExactlyCountTimes(#drawPoints, value == null ? 1 : 0),
          );
          expect(tester.binding.hasScheduledFrame, isFalse);
        }
      },
    );
  });

  group('a screen reader', () {
    SemanticsNode body(WidgetTester tester) =>
        tester.getSemantics(find.byType(NfInteractive).first);

    testWidgets(
      'hears one button with title, second line, status with its detail, note and progress, then each action by its label',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [phone, desktop, tv]) {
          await pumpKit(
            tester,
            rowPage(preset, [
              NfMediaRow(
                art: Semantics(label: 'the art', child: rowArt),
                title: 'Tidewater',
                subtitle: 'S1 E5: Slack Water',
                status: const NfMediaRowStatus(
                  text: 'Paused',
                  detail: 'No network',
                ),
                note: '4.1 GB',
                progress: const NfMediaRowProgress(
                  value: .63,
                  caption: '1.1 of 1.8 GB',
                  percent: '63%',
                ),
                actions: [playAction(), moreAction()],
                onTap: () {},
                onOptions: (_) {},
                stopId: 'film',
              ),
            ]),
            preset: preset,
          );
          expect(
            body(tester),
            isSemantics(
              label:
                  'Tidewater\nS1 E5: Slack Water\nPaused · No network\n4.1 GB\n'
                  '1.1 of 1.8 GB\n63%',
              isButton: true,
              isEnabled: true,
              hasTapAction: true,
              hasLongPressAction: true,
              hasCheckedState: false,
              hasExpandedState: false,
            ),
            reason: preset.name,
          );
          // In the order they are read.
          final order = tester.semantics
              .simulatedAccessibilityTraversal()
              .map((n) => n.label.split('\n').first)
              .toList();
          expect(order, ['Tidewater', 'Play', 'More options']);
        }
        handle.dispose();
      },
    );

    testWidgets(
      'an episode, a show open and closed, and a check box while selecting: ticked, not ticked, partly',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          rowPage(phone, [
            NfMediaRow.compact(
              title: 'S2 E4: Lantern Hill',
              status: done,
              onTap: () {},
              stopId: 'episode',
            ),
          ]),
        );
        expect(
          body(tester),
          isSemantics(
            label: 'S2 E4: Lantern Hill\nCompleted · 1.9 GB',
            isButton: true,
            hasLongPressAction: false,
          ),
        );
        for (final expanded in [false, true]) {
          await pumpKit(
            tester,
            rowPage(phone, [row(0, const [], expanded: expanded)]),
          );
          expect(
            body(tester),
            isSemantics(
              label: 'Row 0\nCompleted · 1.9 GB',
              isButton: true,
              hasExpandedState: true,
              isExpanded: expanded,
            ),
          );
          expect(
            tester.semantics.simulatedAccessibilityTraversal().map(
              (n) => n.label.split('\n').first,
            ),
            ['Row 0', 'Open'],
          );
        }
        for (final value in NfCheckValue.values) {
          final partly = value == NfCheckValue.mixed;
          await pumpKit(
            tester,
            rowPage(phone, [
              row(
                0,
                const [],
                check: value,
                checkLabel: partly ? '2 of 8 selected' : null,
              ),
            ]),
          );
          expect(
            body(tester),
            isSemantics(
              label:
                  '${partly ? '2 of 8 selected\n' : ''}Row 0\nCompleted · 1.9 GB',
              isButton: false,
              hasCheckedState: true,
              isChecked: value == NfCheckValue.on,
              isCheckStateMixed: value == NfCheckValue.mixed,
            ),
            reason: value.name,
          );
          expect(
            body(tester).getSemanticsData().flagsCollection.isExpanded,
            Tristate.none,
          );
        }
        handle.dispose();
      },
    );
  });

  testWidgets(
    'on a TV, where a show\'s chevron is a picture, a screen reader hears what a press on the row does, and nothing of it while selecting',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (preset, check, hint) in [
        (tv, null, 'Open'),
        (tv, NfCheckValue.off, null),
        (phone, null, null),
      ]) {
        await pumpKit(
          tester,
          rowPage(preset, [row(0, const [], expanded: false, check: check)]),
          preset: preset,
        );
        expect(
          tester.getSemantics(find.byType(NfInteractive).first).hintOverrides,
          hint == null ? isNull : SemanticsHintOverrides(onTapHint: hint),
          reason: '${preset.name} $check',
        );
      }
      handle.dispose();
    },
  );

  testWidgets('a row at rest asks for no frame', (tester) async {
    for (final preset in FormFactorPreset.values) {
      await pumpKit(
        tester,
        list([
          row(0, [playAction(), moreAction()]),
          row(1, [moreAction()], expanded: true),
          row(2, const [], check: NfCheckValue.mixed),
        ], preset: preset),
        preset: preset,
      );
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse, reason: preset.name);
      expect(tester.binding.transientCallbackCount, 0, reason: preset.name);
    }
  });
}

class _PaintCount extends CustomPainter {
  _PaintCount(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_PaintCount oldDelegate) => false;
}
