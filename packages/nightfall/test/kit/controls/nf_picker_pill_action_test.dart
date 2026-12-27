// The picker pill with an action in it, before its label (the owner, 28 December
// 2026): one pill to look at, and two controls to press, to hear and to go to.

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfArtGround,
        NfIcons,
        NfOverArt,
        NfPagePill,
        NfPickerPill,
        NfPillAction,
        NfPillPicker,
        NfSpinner,
        NfTopPillStyle;
import 'package:nightfall/src/kit/interaction/nf_interactive.dart'
    show NfInteractive;
import 'package:sky_test/sky_test.dart';

import '../../support/ink.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

/// What was pressed, in turn.
final _pressed = <String>[];

final _action = NfPillAction(
  icon: NfIcons.search,
  label: 'Search in: Nimbus',
  stopId: 'search',
  onPressed: () => _pressed.add('search'),
);

final Finder _pill = find.byType(NfPickerPill);
final Finder _ground = find.descendant(
  of: _pill,
  matching: find.byKey(const ValueKey('nf.surface')),
);

NfPickerPill _of(String label, {bool withAction = true}) => NfPickerPill(
  label: label,
  action: withAction ? _action : null,
  stopId: 'provider',
  order: 1,
  onPressed: () => _pressed.add('provider'),
);

Widget _page(Widget pill) => Center(
  child: FocusGroup(id: 'page', kind: FocusGroupKind.band, child: pill),
);

/// Where a control of the pill takes a press.
Rect _slot(WidgetTester tester, String id) => tester.getRect(
  find.byWidgetPredicate((w) => w is NfInteractive && w.stopId == id),
);

/// Where a control of the pill draws its layer and its ring.
Rect _faceOf(WidgetTester tester, String id) {
  final control = find.byWidgetPredicate(
    (w) => w is NfInteractive && w.stopId == id,
  );
  final slot = tester.getRect(control);
  return tester
      .widget<NfInteractive>(control)
      .shape
      .getOuterPath(
        Offset.zero & slot.size,
        textDirection: Directionality.of(tester.element(control)),
      )
      .getBounds()
      .shift(slot.topLeft);
}

const _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktopNarrow,
];

void main() {
  setUp(_pressed.clear);

  testWidgets(
    'its action turns a spinner in its glyph\'s place while it is busy, '
    'and takes no press',
    (tester) async {
      for (final preset in _presets) {
        await pumpKit(tester, _page(_of('Nimbus')), preset: preset);
        final glyph = tester.getCenter(find.byIcon(NfIcons.search));
        final pill = tester.getRect(_pill);
        await pumpKit(
          tester,
          _page(
            NfPickerPill(
              label: 'Nimbus',
              action: NfPillAction(
                icon: _action.icon,
                label: _action.label,
                stopId: _action.stopId,
                onPressed: _action.onPressed,
                busy: true,
              ),
              stopId: 'provider',
              order: 1,
              onPressed: () => _pressed.add('provider'),
            ),
          ),
          preset: preset,
        );
        expect(find.byIcon(NfIcons.search), findsNothing, reason: preset.name);
        expect(tester.getCenter(find.byType(NfSpinner)), glyph);
        expect(tester.getRect(_pill), pill);
        await tester.tapAt(glyph);
        await tester.pump();
        expect(_pressed, isEmpty, reason: preset.name);
      }
    },
  );

  testWidgets('it looks as one pill: the ground, the line, the height and the '
      'corners that it has without the action, on a picture too', (
    tester,
  ) async {
    for (final preset in _presets) {
      for (final onArt in [false, true]) {
        final why = '${preset.name}, on a picture: $onArt';
        final looks = <(Color?, BoxBorder?, double, double)>[];
        for (final withAction in [false, true]) {
          final pill = _of('Nimbus', withAction: withAction);
          await pumpKit(
            tester,
            _page(
              onArt ? NfArtGround(color: NfOverArt.control, child: pill) : pill,
            ),
            preset: preset,
          );
          expect(_ground, findsOneWidget, reason: why);
          looks.add((
            surfaceColor(tester, _pill),
            surfaceBorder(tester, _pill),
            tester.getSize(_ground).height,
            tester.getSize(_pill).height,
          ));
        }
        expect(looks.last, looks.first, reason: why);
        expect(looks.last.$2, onArt ? isNull : isNotNull, reason: why);
      }
    }
  });

  testWidgets(
    "its sign is as large as in a page's labelled pill, and its sign, "
    'its label and its chevron look as even: 16 dp apart, and as far from '
    'both its ends',
    (tester) async {
      for (final direction in TextDirection.values) {
        for (final preset in _presets) {
          for (final label in ['Nimbus', 'Harbor Films']) {
            final why = '${preset.name} ${direction.name} $label';
            await pumpKit(
              tester,
              _page(_of(label)),
              preset: preset,
              direction: direction,
            );
            final (:gap, :end) = await expectEven(
              tester,
              _ground,
              count: 3,
              reason: why,
            );
            expect(gap, closeTo(16, 1), reason: why);
            expect(end, closeTo(18.5, 1), reason: why);
          }
        }
      }
      await pumpKit(
        tester,
        Column(
          children: [
            _of('Nimbus'),
            NfPagePill(
              style: NfTopPillStyle.labelled,
              most: 600,
              actions: [_action],
              picker: NfPillPicker(
                label: 'Nimbus',
                icon: NfIcons.puzzle,
                onPressed: (_) {},
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.desktop,
      );
      Size sizeIn(Finder pill) => tester.getSize(
        find.descendant(of: pill, matching: find.byIcon(NfIcons.search)),
      );
      expect(sizeIn(_pill), sizeIn(find.byType(NfPagePill)));
    },
  );

  testWidgets('its two halves lie edge to edge over the whole pill, a tap '
      'target each on a phone and a tablet, and no press opens the other', (
    tester,
  ) async {
    for (final preset in _presets) {
      for (final direction in TextDirection.values) {
        for (final label in ['TV', 'Nimbus', 'A provider with a long name']) {
          final why = '${preset.name} ${direction.name} $label';
          await pumpKit(
            tester,
            _page(_of(label)),
            preset: preset,
            direction: direction,
          );
          final pill = tester.getRect(_ground);
          final sign = _slot(tester, 'search');
          final box = _slot(tester, 'provider');
          final ltr = direction == TextDirection.ltr;
          // The label's box reaches back under the sign's, which takes the presses there.
          final under = ltr ? sign.right - box.left : box.right - sign.left;
          expect(under, closeTo(6, .01), reason: why);
          final name = ltr
              ? Rect.fromLTRB(sign.right, box.top, box.right, box.bottom)
              : Rect.fromLTRB(box.left, box.top, sign.left, box.bottom);
          final (left, right) = ltr ? (sign, name) : (name, sign);
          expect(left.left, closeTo(pill.left, .01), reason: why);
          expect(right.right, closeTo(pill.right, .01), reason: why);
          for (final slot in [sign, name]) {
            expect(slot.height, tester.getSize(_pill).height, reason: why);
            if (preset != FormFactorPreset.desktopNarrow) {
              expect(slot.width, greaterThanOrEqualTo(48), reason: why);
              expect(slot.height, greaterThanOrEqualTo(48), reason: why);
            }
          }
          // At the corners of each, and a hair to either side of where they meet.
          final meet = left.right;
          for (final y in [sign.top + 1, sign.center.dy, sign.bottom - 1]) {
            for (final (x, what) in [
              (left.left + 1, ltr ? 'search' : 'provider'),
              (meet - .5, ltr ? 'search' : 'provider'),
              (meet + .5, ltr ? 'provider' : 'search'),
              (right.right - 1, ltr ? 'provider' : 'search'),
            ]) {
              _pressed.clear();
              await tester.tapAt(Offset(x, y));
              expect(_pressed, [what], reason: '$why: at $x, $y');
            }
          }
          // What a press or the focus draws stays in its own half, inside the pill.
          final signFace = _faceOf(tester, 'search');
          final nameFace = _faceOf(tester, 'provider');
          expect(
            signFace.deflate(.01).overlaps(nameFace),
            isFalse,
            reason: why,
          );
          for (final face in [signFace, nameFace]) {
            expect(face.top - pill.top, closeTo(4, .01), reason: why);
            expect(pill.bottom - face.bottom, closeTo(4, .01), reason: why);
          }
          final (start, end) = ltr
              ? (signFace.left - pill.left, pill.right - nameFace.right)
              : (pill.right - signFace.right, nameFace.left - pill.left);
          expect(start, closeTo(10, .01), reason: why);
          expect(end, closeTo(4, .01), reason: why);
          final glyph = find.descendant(
            of: _pill,
            matching: find.byIcon(NfIcons.search),
          );
          expect(
            (signFace.center - tester.getCenter(glyph)).distance,
            closeTo(0, .01),
            reason: why,
          );
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    }
  });

  testWidgets(
    'widthOf is the width it lays out to, 33 dp more than without the '
    'action',
    (tester) async {
      for (final preset in _presets) {
        for (final scale in [1.0, 1.5, 2.0]) {
          for (final label in [
            'TV',
            'Nimbus',
            'A provider whose name is far longer than any pill shows',
          ]) {
            final why = '${preset.name} ×$scale $label';
            await pumpKit(
              tester,
              Center(child: _of(label)),
              preset: preset,
              textScale: scale,
            );
            final context = tester.element(_pill);
            final width = NfPickerPill.widthOf(
              context,
              label,
              withAction: true,
            );
            expect(
              tester.getSize(_pill).width,
              closeTo(width, .01),
              reason: why,
            );
            expect(
              width - NfPickerPill.widthOf(context, label),
              closeTo(33, .01),
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets('in less room its label gives way and its sign stands', (
    tester,
  ) async {
    const label = 'A provider with a long name';
    await pumpKit(
      tester,
      Center(
        child: SizedBox(width: 160, child: Center(child: _of(label))),
      ),
      preset: FormFactorPreset.phonePortrait,
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(_pill).width, 160);
    expect(_slot(tester, 'search').width, 48);
    expect(
      tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          )
          .didExceedMaxLines,
      isTrue,
    );
  });

  testWidgets('a screen reader hears two buttons, each large enough', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpKit(
      tester,
      _page(_of('Nimbus')),
      preset: FormFactorPreset.phonePortrait,
    );
    for (final (id, label) in [
      ('search', 'Search in: Nimbus'),
      ('provider', 'Nimbus'),
    ]) {
      expect(
        tester.getSemantics(
          find.byWidgetPredicate((w) => w is NfInteractive && w.stopId == id),
        ),
        isSemantics(
          label: label,
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
        reason: id,
      );
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('an arrow on a page with no focus lands on the label; the arrows '
      'and Tab walk the two as they lie', (tester) async {
    for (final direction in TextDirection.values) {
      final (back, on) = direction == TextDirection.ltr
          ? (LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight)
          : (LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowLeft);
      await pumpKit(
        tester,
        _page(_of('Nimbus')),
        preset: FormFactorPreset.desktopNarrow,
        direction: direction,
      );
      for (final (key, stop) in [
        (LogicalKeyboardKey.arrowDown, 'provider'),
        (back, 'search'),
        (on, 'provider'),
        (back, 'search'),
        (LogicalKeyboardKey.tab, 'provider'),
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(focusedStopId(), stop, reason: '${direction.name} $key');
      }
      _pressed.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(back);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(_pressed, ['provider', 'search'], reason: direction.name);
    }
  });

  testWidgets('focus stays on the label as the action comes and goes', (
    tester,
  ) async {
    final has = ValueNotifier<bool>(false);
    addTearDown(has.dispose);
    await pumpKit(
      tester,
      ValueListenableBuilder<bool>(
        valueListenable: has,
        builder: (_, has, _) => _page(_of('Nimbus', withAction: has)),
      ),
      preset: FormFactorPreset.desktopNarrow,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focusedStopId(), 'provider');
    for (final next in [true, false, true]) {
      has.value = next;
      await tester.pump();
      await tester.pump();
      expect(focusedStopId(), 'provider', reason: '$next');
    }
  });
}
