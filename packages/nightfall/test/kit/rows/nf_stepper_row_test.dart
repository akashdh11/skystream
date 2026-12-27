import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show GestureBinding, PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show nodesWhere, withSemantics;

const FormFactorPreset _tv = FormFactorPreset.tv;

/// How wide the rows of a TV's page are, beside the list of the sections.
const double _width = 588;

/// Who a stepper belongs to: it holds the place in [values], and what it was
/// told.
class _Owner {
  _Owner(this.values, {int at = 0, this.round = false})
    : at = ValueNotifier<int>(at) {
    addTearDown(this.at.dispose);
  }

  final List<String> values;

  /// Whether the values go round, as the colours do.
  final bool round;
  final ValueNotifier<int> at;
  final List<(int, bool)> told = [];
  int opened = 0;

  String? _said(int index) => round
      ? values[index % values.length]
      : index < 0 || index >= values.length
      ? null
      : values[index];

  Widget row({
    String title = 'Text size',
    String? line,
    IconData? icon = NfIcons.settings,
    Color? Function(int at)? swatch,
    String stop = 'row',
    int? order,
    NfRowDress? dress,
  }) => ValueListenableBuilder(
    valueListenable: at,
    builder: (_, now, _) => NfStepperRow(
      title: title,
      line: line,
      icon: icon,
      value: values[now],
      swatch: swatch?.call(now),
      expected: values,
      increased: _said(now + 1),
      decreased: _said(now - 1),
      onStep: (direction, {required held}) {
        told.add((direction, held));
        final next = now + direction;
        at.value = round
            ? next % values.length
            : next.clamp(0, values.length - 1);
      },
      onOpen: () => opened++,
      atStart: !round && now == 0,
      atEnd: !round && now == values.length - 1,
      stopId: stop,
      order: order,
      dress: dress,
    ),
  );
}

/// A page's rows, [rows], one under the other.
Widget _page(List<Widget> rows, {double width = _width}) => Center(
  child: SizedBox(
    width: width,
    child: Column(mainAxisSize: MainAxisSize.min, children: rows),
  ),
);

Finder _part(String name, [String stop = 'row']) =>
    find.byKey(ValueKey<String>('$stop.$name'));

final Finder _row = find.byType(NfStepperRow);

Color _colorOf(WidgetTester tester, String part) =>
    switch (tester.widget(_part(part))) {
      Icon(:final color) => color!,
      Text(:final style) => style!.color!,
      final other => fail('$other has no colour'),
    };

/// Fails unless all of the text [part] is drawn: no line of it is cut, and none
/// is wider than its box.
void _expectWhole(WidgetTester tester, String part, String reason) {
  final box = tester.renderObject<RenderBox>(
    find.descendant(of: _part(part), matching: find.byType(RichText)),
  );
  expect(
    box.size.height,
    moreOrLessEquals(box.getMaxIntrinsicHeight(box.size.width), epsilon: .01),
    reason: reason,
  );
  final row = tester.getRect(_row);
  final text = tester.getRect(_part(part));
  expect(text.expandToInclude(row), row, reason: reason);
}

/// The kit's stepper (plan 6B §5, Ruling 6B-R5; the TV's settings boards).
void main() {
  group('how it looks (plan 6B §5)', () {
    testWidgets('on a TV: the value in its slot, the chevrons beside it with '
        'the focus alone, and nothing moves', (tester) async {
      final owner = _Owner(const ['22', '23'], at: 0);
      await pumpKit(
        tester,
        _page([const TestStop('above', size: Size(9, 9)), owner.row()]),
        preset: _tv,
      );
      stopNode('above')!.requestFocus();
      await tester.pumpAndSettle();
      expect(tester.getSize(_row), const Size(_width, 48));
      final value = tester.getRect(_part('value'));
      final title = tester.getRect(_part('title'));
      expect(_part('less'), findsNothing);
      expect(_part('more'), findsNothing);
      final style = tester.widget<Text>(_part('value')).style!;
      expect(style.fontSize, 12);
      expect(style.height! * 12, moreOrLessEquals(16));
      expect(style.fontWeight, FontWeight.w700);
      expect(style.fontFeatures, const [FontFeature.tabularFigures()]);
      expect(style.color, const Color(0xFFF5F5F5));

      await press(tester, 'D');
      expectFocus('row');
      await tester.pumpAndSettle();
      expect(tester.getRect(_part('value')), value);
      expect(tester.getRect(_part('title')), title);
      expect(tester.getSize(_row), const Size(_width, 48));
      final less = tester.getRect(_part('less'));
      final more = tester.getRect(_part('more'));
      expect(less.size, const Size.square(18));
      expect(more.size, const Size.square(18));
      // A slot of 76 and 6 at each side of it, which ends where a row's end
      // does, 18 in.
      expect(more.left - less.right, 76 + 2 * 6);
      expect(more.right, tester.getRect(_row).right - 18);
      expect(value.center.dx, (less.right + more.left) / 2);
      expect(_colorOf(tester, 'value'), const Color(0xFF000000));
      expect(_colorOf(tester, 'more'), const Color(0xFF000000));
    });

    testWidgets('the chevron at an end is dimmed, and the other is not', (
      tester,
    ) async {
      final owner = _Owner(const ['10', '11', '12']);
      await pumpKit(tester, _page([owner.row()]), preset: _tv);
      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      const black = Color(0xFF000000);
      final dim = black.withValues(alpha: .38);
      for (final (at, less, more) in [
        (0, dim, black),
        (1, black, black),
        (2, black, dim),
      ]) {
        owner.at.value = at;
        await tester.pump();
        expect(_colorOf(tester, 'less'), less, reason: '$at');
        expect(_colorOf(tester, 'more'), more, reason: '$at');
      }
    });

    testWidgets('its swatch stands before the value, with a rim for the '
        'ground it is on', (tester) async {
      final owner = _Owner(const ['White', 'Black'], round: true);
      await pumpKit(
        tester,
        _page([
          const TestStop('above', size: Size(9, 9)),
          owner.row(
            title: 'Text colour',
            swatch: (at) =>
                at == 0 ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
          ),
        ]),
        preset: _tv,
      );
      stopNode('above')!.requestFocus();
      await tester.pumpAndSettle();
      BoxDecoration disc() =>
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: _part('swatch'),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(tester.getSize(_part('swatch')), const Size.square(12));
      expect(
        tester.getRect(_part('value')).left -
            tester.getRect(_part('swatch')).right,
        6,
      );
      expect(disc().color, const Color(0xFFFFFFFF));
      expect((disc().border! as Border).top.color, const Color(0x52FFFFFF));
      await press(tester, 'D R');
      expect(disc().color, const Color(0xFF000000));
      expect((disc().border! as Border).top.color, const Color(0x47000000));
    });

    testWidgets('it is tinted while its panel is open', (tester) async {
      await pumpKit(
        tester,
        _page([
          for (final open in [false, true])
            NfStepperRow(
              title: 'Text size',
              value: '22',
              increased: '23',
              decreased: '21',
              onStep: (_, {required held}) {},
              onOpen: () {},
              open: open,
              stopId: open ? 'open' : 'row',
            ),
        ]),
        preset: _tv,
      );
      Color? fill(String stop) =>
          (tester.widget<DecoratedBox>(_part('fill', stop)).decoration
                  as BoxDecoration)
              .color;
      expect(fill('open'), isNot(fill('row')));
    });
  });

  group('its arrows (Ruling 6B-R5)', () {
    testWidgets('change the value and never leave the row, at its ends '
        'neither', (tester) async {
      final owner = _Owner(const ['10', '11', '12'], at: 1);
      await pumpKit(
        tester,
        Row(
          children: [
            const TestStop('before'),
            Expanded(child: owner.row()),
            const TestStop('after'),
          ],
        ),
        preset: _tv,
      );
      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      await press(tester, 'R R R');
      expectFocus('row');
      expect(owner.values[owner.at.value], '12');
      expect(owner.told, [(1, false)], reason: 'nothing comes after the last');
      owner.told.clear();
      await press(tester, 'L L L L');
      expectFocus('row');
      expect(owner.values[owner.at.value], '10');
      expect(owner.told, [(-1, false), (-1, false)]);
      owner.told.clear();
      await hold(tester, 'L', repeats: 3);
      expectFocus('row');
      expect(owner.told, isEmpty);
    });

    testWidgets('of a list that goes round have no end', (tester) async {
      final owner = _Owner(const ['White', 'Yellow', 'Cyan'], round: true);
      await pumpKit(tester, _page([owner.row()]), preset: _tv);
      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      await press(tester, 'L');
      expect(find.text('Cyan'), findsOneWidget);
      await press(tester, 'R R');
      expect(find.text('Yellow'), findsOneWidget);
    });

    testWidgets('held say so at each repeat, but the first, and no more than '
        'once a frame', (tester) async {
      final owner = _Owner([for (var i = 10; i <= 80; i++) '$i']);
      await pumpKit(tester, _page([owner.row()]), preset: _tv);
      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      await hold(tester, 'R', repeats: 3);
      expect(owner.told, [(1, false), (1, true), (1, true), (1, true)]);
      owner.told.clear();
      const right = LogicalKeyboardKey.arrowRight;
      await tester.sendKeyDownEvent(right);
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyRepeatEvent(right);
      }
      expect(owner.told, [(1, false), (1, true)]);
      await tester.pump();
      await tester.sendKeyRepeatEvent(right);
      expect(owner.told, [(1, false), (1, true), (1, true)]);
      await tester.sendKeyUpEvent(right);
      // Presses are never dropped, however fast they come.
      owner.told.clear();
      await tester.sendKeyEvent(right);
      await tester.sendKeyEvent(right);
      expect(owner.told, [(1, false), (1, false)]);
    });

    testWidgets('that were held to get here change nothing until they go down '
        'again', (tester) async {
      final owner = _Owner([for (var i = 10; i <= 80; i++) '$i'], at: 12);
      await pumpKit(
        tester,
        Row(
          children: [
            const TestStop('before'),
            Expanded(child: owner.row()),
          ],
        ),
        preset: _tv,
      );
      stopNode('before')!.requestFocus();
      await tester.pumpAndSettle();
      await hold(tester, 'R', repeats: 3);
      expectFocus('row');
      expect(owner.told, isEmpty);
      await press(tester, 'R');
      expect(owner.told, [(1, false)]);
    });

    testWidgets('are heard at each repeat when the owner changes nothing', (
      tester,
    ) async {
      final told = <int>[];
      await pumpKit(
        tester,
        _page([
          NfStepperRow(
            title: 'Text size',
            value: '22',
            increased: '23',
            decreased: '21',
            onStep: (direction, {required held}) => told.add(direction),
            onOpen: null,
            stopId: 'row',
          ),
        ]),
        preset: _tv,
      );
      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      await hold(tester, 'R', repeats: 3);
      expect(told, [1, 1, 1, 1]);
      await tester.binding.delayed(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('are mirrored right to left', (tester) async {
      final owner = _Owner(const ['10', '11', '12'], at: 1);
      await pumpKit(
        tester,
        _page([owner.row()]),
        preset: _tv,
        direction: TextDirection.rtl,
      );
      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(_part('more')).dx,
        lessThan(tester.getCenter(_part('less')).dx),
      );
      expect(
        tester.getCenter(_part('value')).dx,
        lessThan(tester.getCenter(_part('title')).dx),
      );
      await press(tester, 'L');
      expect(owner.told, [(1, false)]);
      await press(tester, 'R');
      expect(owner.told, [(1, false), (-1, false)]);
    });

    testWidgets('and the value itself is read as it is written: a number has '
        'its sign in front in both directions', (tester) async {
      for (final direction in TextDirection.values) {
        final owner = _Owner(const [
          '-0.3 s',
          '\u0645\u062A\u0648\u0633\u0637 3',
        ]);
        await pumpKit(
          tester,
          _page([owner.row()]),
          preset: _tv,
          direction: direction,
        );
        double left(int from) => tester
            .renderObject<RenderParagraph>(
              find.descendant(
                of: _part('value'),
                matching: find.byType(RichText),
              ),
            )
            .getBoxesForSelection(
              TextSelection(baseOffset: from, extentOffset: from + 1),
            )
            .single
            .left;
        expect(left(0), lessThan(left(1)), reason: '${direction.name}: - 0');
        expect(left(3), lessThan(left(5)), reason: '${direction.name}: 3 s');
        owner.at.value = 1;
        await tester.pump();
        expect(left(6), lessThan(left(0)), reason: '${direction.name}: Arabic');
      }
    });

    testWidgets('up and down leave the row, and Back its page', (tester) async {
      final owner = _Owner(const ['10', '11', '12'], at: 1);
      await pumpKit(
        tester,
        Builder(
          builder: (context) => TestStop(
            'home',
            autofocus: true,
            onActivate: () => unawaited(
              Navigator.of(context).push(
                PageRouteBuilder<void>(
                  pageBuilder: (_, _, _) => _page([
                    const TestStop('above', size: Size(9, 9)),
                    owner.row(),
                    const TestStop('below', size: Size(9, 9)),
                  ]),
                ),
              ),
            ),
          ),
        ),
        preset: _tv,
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      for (final (key, to) in [('U', 'above'), ('D', 'below')]) {
        stopNode('row')!.requestFocus();
        await tester.pump();
        await press(tester, key);
        expectFocus(to);
      }
      stopNode('row')!.requestFocus();
      await tester.pump();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(_row, findsNothing);
      expect(owner.told, isEmpty);
    });
  });

  testWidgets('OK opens once, however long it is held, and a row that opens '
      'nothing keeps its focus', (tester) async {
    final owner = _Owner(const ['10', '11'], at: 0);
    await pumpKit(
      tester,
      _page([
        owner.row(order: 0),
        NfStepperRow(
          title: 'Position',
          value: 'Bottom',
          increased: '+5%',
          atStart: true,
          onStep: (_, {required held}) {},
          onOpen: null,
          stopId: 'closed',
          order: 1,
        ),
      ]),
      preset: _tv,
    );
    stopNode('row')!.requestFocus();
    await tester.pumpAndSettle();
    await hold(tester, 'O', repeats: 4);
    expect(owner.opened, 1);
    expect(owner.told, isEmpty);
    await press(tester, 'D O');
    expectFocus('closed');
    expect(owner.opened, 1);
  });

  group('a value that grows', () {
    testWidgets('moves neither the title nor the chevrons', (tester) async {
      for (final values in const [
        ['9', '100', '1000'],
        ['Auto', 'Central European', 'Greek'],
      ]) {
        final owner = _Owner(values);
        await pumpKit(
          tester,
          _page([
            owner.row(
              title:
                  'The code page of subtitle files that name none of '
                  'their own, and of those that name a wrong one',
            ),
          ]),
          preset: _tv,
        );
        stopNode('row')!.requestFocus();
        await tester.pumpAndSettle();
        List<Rect> places() => [
          for (final part in ['title', 'less', 'more'])
            tester.getRect(_part(part)),
          tester.getRect(_row),
        ];
        final before = places();
        // The long title wraps, as in any row.
        expect(before.first.height, greaterThan(2 * 12 * 1.3));
        for (var i = 1; i < values.length; i++) {
          owner.at.value = i;
          await tester.pump();
          expect(places(), before, reason: values[i]);
          _expectWhole(tester, 'value', values[i]);
        }
      }
    });

    testWidgets('one that was not expected is still whole', (tester) async {
      await pumpKit(
        tester,
        _page([
          NfStepperRow(
            title: 'Encoding',
            value: 'Something stored long ago',
            expected: const ['Auto', 'Greek'],
            increased: 'Auto',
            decreased: 'Greek',
            onStep: (_, {required held}) {},
            onOpen: null,
            stopId: 'row',
          ),
        ]),
        preset: _tv,
      );
      _expectWhole(tester, 'value', 'one line');
      expect(tester.getSize(_part('value')).height, 16);
    });

    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      _tv,
    ]) {
      for (final direction in TextDirection.values) {
        testWidgets('at 200 % text nothing is cut and nothing moves: '
            '${preset.name}, ${direction.name}', (tester) async {
          final owner = _Owner(const [
            'Auto',
            'Central European and one more word',
            'Donaudampfschifffahrtsgesellschaft',
          ]);
          await pumpKit(
            tester,
            _page([
              owner.row(
                title: 'Encoding of subtitles',
                line: 'For files that do not say it',
                swatch: (_) => const Color(0xFFFFEB3B),
              ),
            ], width: 288),
            preset: preset,
            direction: direction,
            textScale: 2,
          );
          final row = tester.getRect(_row);
          final title = tester.getRect(_part('title'));
          for (var i = 0; i < 3; i++) {
            owner.at.value = i;
            await tester.pump();
            for (final part in ['title', 'line', 'value']) {
              _expectWhole(tester, part, '$part, $i');
            }
            expect(tester.getRect(_row), row, reason: '$i');
            expect(tester.getRect(_part('title')), title, reason: '$i');
            expect(
              title.overlaps(tester.getRect(_part('value'))),
              isFalse,
              reason: '$i',
            );
          }
        });
      }
    }
  });

  testWidgets('a screen reader hears one that is adjusted, and no button: the '
      'title, the value and those beside it', (tester) async {
    await withSemantics(tester, () async {
      final owner = _Owner(const ['White', 'Yellow', 'Cyan'], at: 1);
      await pumpKit(
        tester,
        _page([
          owner.row(
            title: 'Text colour',
            line: 'Of every subtitle',
            swatch: (_) => const Color(0xFFFFEB3B),
          ),
        ]),
        preset: _tv,
      );
      final node = tester.getSemantics(find.text('Text colour'));
      expect(
        node,
        isSemantics(
          label: 'Text colour\nOf every subtitle',
          value: 'Yellow',
          increasedValue: 'Cyan',
          decreasedValue: 'White',
          isSlider: true,
          isButton: false,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      expect(nodesWhere(tester, (said) => said.contains('Yellow')), 0);
      final owned = tester.binding.renderViews.first.owner!.semanticsOwner!;
      owned.performAction(node.id, SemanticsAction.tap);
      expect(owner.opened, 1);
      owned.performAction(node.id, SemanticsAction.increase);
      await tester.pump();
      expect(owner.told, [(1, false)]);
      // Cyan is the last: there is no way on.
      expect(
        tester.getSemantics(find.text('Text colour')),
        isSemantics(
          value: 'Cyan',
          decreasedValue: 'Yellow',
          isSlider: true,
          hasIncreaseAction: false,
          hasDecreaseAction: true,
        ),
      );
    });
  });

  testWidgets('a step is drawn in one frame, and at rest it asks for none', (
    tester,
  ) async {
    final owner = _Owner(const ['10', '11', '12']);
    await pumpKit(tester, _page([owner.row()]), preset: _tv);
    stopNode('row')!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('11'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.binding.delayed(const Duration(seconds: 5));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('off a TV a tap opens it, and the arrows work', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      final owner = _Owner(const ['10', '11', '12']);
      await pumpKit(tester, _page([owner.row()], width: 358), preset: preset);
      await tester.tap(_row);
      await tester.pump();
      expect(owner.opened, 1, reason: preset.name);
      stopNode('row')!.requestFocus();
      await tester.pump();
      await press(tester, 'R');
      expect(owner.told, [(1, false)], reason: preset.name);
      expect(_part('more'), findsOneWidget, reason: preset.name);
      await tester.pumpAndSettle();
    }
  });

  kitGolden(
    'nf_stepper_row',
    () => const _StepperSheet(),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      _tv,
    ],
  );

  testWidgets(
    'in a place with a look of its own it has that one, and no ground '
    'until it has the focus',
    (tester) async {
      const dress = NfRowDress(
        title: TextStyle(fontSize: 14.5, height: 1.25),
        line: TextStyle(fontSize: 13, height: 1.3),
        padding: EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
        least: 42,
        lineGap: 2,
        radius: 7,
      );
      final owner = _Owner(['Small', 'Medium']);
      await pumpKit(
        tester,
        _page([owner.row(icon: null, dress: dress)], width: 340),
        preset: _tv,
      );
      BoxDecoration? ground() => tester
          .widgetList<DecoratedBox>(
            find.descendant(of: _row, matching: find.byType(DecoratedBox)),
          )
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .where((box) => box.color != null)
          .firstOrNull;
      expect(ground(), isNull);
      expect(tester.getSize(_row).height, 42);
      final title = tester.widget<Text>(find.text('Text size'));
      expect(title.style!.fontSize, 14.5);
      expect(
        tester.getTopLeft(find.text('Text size')).dx -
            tester.getTopLeft(_row).dx,
        10,
      );

      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      expect(ground()!.color, const Color(0xFFF5F5F5));
      expect(ground()!.borderRadius, BorderRadius.circular(7));
    },
  );
}

/// The golden's sheet: a row at rest and one with a swatch at rest, black on
/// the dark card; then, on a TV, three that show the focus, two of them under a
/// mouse of the sheet's own: one between its ends, with a swatch, white on
/// white, one at its first value and one at its last; and one whose panel is
/// open.
class _StepperSheet extends StatefulWidget {
  const _StepperSheet();

  @override
  State<_StepperSheet> createState() => _StepperSheetState();
}

class _StepperSheetState extends State<_StepperSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _drive());
  }

  void _drive() {
    if (!mounted) return;
    final pointers = GestureBinding.instance;
    for (final (device, stop) in [(903, 'first'), (904, 'last')]) {
      final over = stopNode(stop)!.rect.center;
      final mouse = TestPointer(device, PointerDeviceKind.mouse, device);
      pointers
        ..handlePointerEvent(mouse.addPointer(location: over))
        ..handlePointerEvent(mouse.hover(over));
      addTearDown(() => pointers.handlePointerEvent(mouse.removePointer()));
    }
    InputModalityScope.revealFocus(context);
    stopNode('focused')!.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: SizedBox(
        width: tokens.device == DeviceClass.phone ? 358 : 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            for (final (stop, title, value, swatch, icon) in const [
              ('rest', 'Text size', '22', null, NfIcons.settings),
              (
                'swatch',
                'Text colour',
                'Black',
                Color(0xFF000000),
                NfIcons.settings,
              ),
              (
                'focused',
                'Text colour',
                'White',
                Color(0xFFFFFFFF),
                NfIcons.settings,
              ),
              ('first', 'Position', 'Bottom', null, NfIcons.settings),
              ('last', 'Maximum volume', '200%', null, NfIcons.settings),
              ('open', 'Encoding', 'Central European', null, null),
            ])
              NfStepperRow(
                title: title,
                line: stop == 'last' ? '200% · louder than the original' : null,
                icon: icon,
                value: value,
                swatch: swatch,
                increased: stop == 'last' ? null : 'more',
                decreased: stop == 'first' ? null : 'less',
                onStep: (_, {required held}) {},
                onOpen: () {},
                atStart: stop == 'first',
                atEnd: stop == 'last',
                open: stop == 'open',
                stopId: stop,
              ),
          ],
        ),
      ),
    );
  }
}
