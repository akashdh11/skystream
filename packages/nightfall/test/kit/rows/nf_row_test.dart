import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/gestures.dart' show GestureBinding, PointerDeviceKind;
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyUpEvent,
        LogicalKeyboardKey,
        PhysicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show nodesWhere, withSemantics;
import '../../support/probes.dart';

/// What a row measures on one device, as plan 6A §4 gives it: numbers of its
/// own, so that a token that moves away from the plan fails here.
typedef _Spec = ({
  // The least height of a row, and the height of one with a title and a line.
  double least,
  double tall,
  // The room beside its content, between its parts, and round it in the card.
  double side,
  double gap,
  double rim,
  double tile,
  double tileRadius,
  double glyph,
  double end,
  double title,
  FontWeight weight,
  double line,
  double lineGap,
  Size toggle,
});

const Map<FormFactorPreset, _Spec> _specs = {
  FormFactorPreset.phonePortrait: (
    least: 64,
    tall: 64,
    side: 12,
    gap: 14,
    rim: 5,
    tile: 36,
    tileRadius: 10,
    glyph: 20,
    end: 18,
    title: 15,
    weight: FontWeight.w500,
    line: 13,
    lineGap: 2,
    toggle: Size(52, 32),
  ),
  FormFactorPreset.tabletLandscape: (
    least: 64,
    tall: 64,
    side: 12,
    gap: 14,
    rim: 5,
    tile: 36,
    tileRadius: 10,
    glyph: 20,
    end: 18,
    title: 16,
    weight: FontWeight.w500,
    line: 14,
    lineGap: 2,
    toggle: Size(52, 32),
  ),
  FormFactorPreset.desktop: (
    least: 60,
    // Its two lines, 21 and 20, with the 2 between them and the 10 round them.
    tall: 63,
    side: 12,
    gap: 14,
    rim: 5,
    tile: 36,
    tileRadius: 10,
    glyph: 20,
    end: 18,
    title: 16,
    weight: FontWeight.w500,
    line: 14,
    lineGap: 2,
    toggle: Size(52, 32),
  ),
  FormFactorPreset.tv: (
    least: 48,
    tall: 48,
    side: 18,
    gap: 12,
    rim: 0,
    tile: 27,
    tileRadius: 7.5,
    glyph: 14,
    end: 13.5,
    title: 12,
    weight: FontWeight.w600,
    line: 11,
    lineGap: 1.5,
    toggle: Size(39, 24),
  ),
};

/// A phone's page inside its margins.
const double _width = 358;

/// The same on the smallest phone, 320 dp wide: the least room a row gets.
const double _narrow = 288;

/// A page's list of [rows], one laid under the other as the page lays them.
Widget _list(List<Widget> rows, {double width = _width}) => Align(
  alignment: Alignment.topCenter,
  child: SizedBox(
    width: width,
    child: ListView(padding: EdgeInsets.zero, children: rows),
  ),
);

/// A part of the row whose stop is [stop], by the key the row gives it.
Finder _part(String name, [String stop = 'row']) =>
    find.byKey(ValueKey<String>('$stop.$name'));

/// The ink of the row whose stop is [stop]: the row's own box, which takes its
/// presses and shows its focus.
Finder _ink([String stop = 'row']) =>
    find.descendant(of: findStop(stop), matching: find.byType(InkWell));

Rect _box(WidgetTester tester, [String stop = 'row']) =>
    tester.getRect(_ink(stop));

BoxDecoration _decoration(WidgetTester tester, Finder part) =>
    tester.widget<DecoratedBox>(part).decoration as BoxDecoration;

Color _textColor(WidgetTester tester, String name, [String stop = 'row']) =>
    tester.widget<Text>(_part(name, stop)).style!.color!;

Color _glyphColor(WidgetTester tester, String name, [String stop = 'row']) =>
    tester.widget<Icon>(_part(name, stop)).color!;

NfSwitch _switch(WidgetTester tester, [String stop = 'row']) =>
    tester.widget<NfSwitch>(_part('state', stop));

/// A toggle that keeps its own value, as a page does, and writes down each
/// value it is given.
class _Toggle {
  _Toggle({bool on = false}) : on = ValueNotifier<bool>(on) {
    addTearDown(this.on.dispose);
  }

  final ValueNotifier<bool> on;
  final List<bool> given = [];

  Widget row({String stop = 'row', int order = 0}) => ValueListenableBuilder(
    valueListenable: on,
    builder: (_, value, _) => NfRow.toggle(
      title: 'Check for updates',
      line: 'When the app starts',
      icon: NfIcons.refresh,
      value: value,
      onChanged: (next) {
        given.add(next);
        on.value = next;
      },
      stopId: stop,
      order: order,
    ),
  );
}

/// What the boundary [key] has drawn, [ratio] pixels to a dp, as RGBA bytes.
Future<_Picture> _shoot(
  WidgetTester tester,
  GlobalKey key, {
  double ratio = 1,
}) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final picture = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final shot = _Picture(image.width, image.height, data.buffer.asUint8List());
    image.dispose();
    return shot;
  });
  return picture!;
}

class _Picture {
  const _Picture(this.width, this.height, this.bytes);

  final int width;
  final int height;
  final Uint8List bytes;

  /// The red of the pixel at [x], [y], which in a grey is the grey.
  int grey(int x, int y) => bytes[(y * width + x) * 4];

  /// How far the farthest channel of any pixel is from its twin in [other],
  /// but for the [margin] lines of pixels at the top and at the bottom.
  int farthest(_Picture other, {int margin = 0}) {
    expect((width, height), (other.width, other.height));
    final skipped = margin * width * 4;
    var most = 0;
    for (var i = skipped; i < bytes.length - skipped; i++) {
      most = math.max(most, (bytes[i] - other.bytes[i]).abs());
    }
    return most;
  }
}

/// A group's card drawn in one piece, as the boards have it: what [heights] of
/// rows with nothing in them must look like when they are laid one under the
/// other.
Widget _card(List<double> heights) => Container(
  decoration: BoxDecoration(
    color: const Color(0xFF0D0D0D),
    border: Border.all(color: const Color(0x14FFFFFF)),
    borderRadius: BorderRadius.circular(16),
  ),
  padding: const EdgeInsets.all(4),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, height) in heights.indexed) ...[
        if (i > 0)
          Container(
            height: 1,
            margin: const EdgeInsetsDirectional.only(start: 16, end: 4),
            color: const Color(0x0FFFFFFF),
          ),
        SizedBox(height: height),
      ],
    ],
  ),
);

/// The places of a group of [count] rows, from its first to its last.
List<NfRowPlace> _places(int count) => [
  for (var i = 0; i < count; i++)
    count == 1
        ? NfRowPlace.only
        : i == 0
        ? NfRowPlace.first
        : i == count - 1
        ? NfRowPlace.last
        : NfRowPlace.middle,
];

/// Lets five seconds pass, in which nothing may ask for a frame, as the kit's
/// gate does.
Future<void> _expectAtRest(WidgetTester tester, String what) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 10),
  );
  await tester.binding.delayed(const Duration(seconds: 5));
  expect(tester.binding.hasScheduledFrame, isFalse, reason: what);
}

/// The settings row (plan 6A, R7 and R8; KC-SETTINGS).
void main() {
  group('its sizes (plan 6A §4)', () {
    for (final MapEntry(key: preset, value: spec) in _specs.entries) {
      testWidgets('${preset.name}: tile, title, line and end', (tester) async {
        await pumpKit(
          tester,
          _list([
            NfRow(
              title: 'Language',
              line: 'English',
              icon: NfIcons.globe,
              end: NfRowEnd.chevron,
              onTap: () {},
              stopId: 'row',
              order: 0,
            ),
          ]),
          preset: preset,
        );
        final box = _box(tester);
        expect(box, tester.getRect(_part('fill')).deflate(spec.rim));
        expect(box.width, _width - 2 * spec.rim);
        expect(box.height, spec.tall);

        final tile = tester.getRect(_part('tile'));
        expect(tile.size, Size.square(spec.tile));
        expect(tile.left, box.left + spec.side);
        expect(tile.center.dy, box.center.dy);
        expect(
          _decoration(tester, _part('tile')).borderRadius,
          BorderRadius.circular(spec.tileRadius),
        );
        expect(tester.getSize(_part('glyph')), Size.square(spec.glyph));
        expect(tester.getCenter(_part('glyph')), tile.center);

        final title = tester.getRect(_part('title'));
        final line = tester.getRect(_part('line'));
        expect(title.left, tile.right + spec.gap);
        expect(line.left, title.left);
        expect(line.top, title.bottom + spec.lineGap);
        expect((title.top + line.bottom) / 2, box.center.dy);
        final titleStyle = tester.widget<Text>(_part('title')).style!;
        expect(titleStyle.fontSize, spec.title);
        expect(titleStyle.fontWeight, spec.weight);
        final lineStyle = tester.widget<Text>(_part('line')).style!;
        expect(lineStyle.fontSize, spec.line);
        expect(lineStyle.fontWeight, FontWeight.w400);

        final end = tester.getRect(_part('end'));
        expect(end.size, Size.square(spec.end));
        expect(end.right, box.right - spec.side);
        expect(end.center.dy, box.center.dy);
        expect(tester.widget<Icon>(_part('end')).icon, NfIcons.chevronForward);
      });

      testWidgets('${preset.name}: a title alone, no tile, a toggle, a fact', (
        tester,
      ) async {
        await pumpKit(
          tester,
          _list([
            NfRow(
              title: 'Website',
              end: NfRowEnd.external,
              onTap: () {},
              stopId: 'bare',
              order: 0,
            ),
            _Toggle(on: true).row(order: 1),
            const NfRow.fact(title: 'Version', value: '3.0.0'),
          ]),
          preset: preset,
        );
        // At least so high, with the title in its middle.
        final bare = _box(tester, 'bare');
        expect(bare.height, spec.least);
        expect(tester.getCenter(_part('title', 'bare')).dy, bare.center.dy);
        expect(
          tester.getTopLeft(_part('title', 'bare')).dx,
          bare.left + spec.side,
        );
        expect(
          tester.widget<Icon>(_part('end', 'bare')).icon,
          NfIcons.external,
        );

        final toggle = _box(tester);
        final state = tester.getRect(_part('state'));
        expect(state.size, spec.toggle);
        expect(state.right, toggle.right - spec.side);
        expect(state.center.dy, toggle.center.dy);

        // A fact is a row like the others, with its value under its title (R7).
        final title = tester.getRect(find.text('Version'));
        final value = tester.getRect(find.text('3.0.0'));
        expect(value.left, title.left);
        expect(value.top, title.bottom + spec.lineGap);
        expect(
          tester.getSize(find.byType(NfRow).last).height,
          spec.tall + 2 * spec.rim,
        );
      });
    }
  });

  group('a press', () {
    for (final preset in _specs.keys) {
      testWidgets('${preset.name}: on any part flips a toggle once', (
        tester,
      ) async {
        final toggle = _Toggle();
        await pumpKit(tester, _list([toggle.row()]), preset: preset);
        final box = _box(tester);
        final places = {
          'its tile': tester.getCenter(_part('tile')),
          'its title': tester.getCenter(_part('title')),
          'its line': tester.getCenter(_part('line')),
          'its switch': tester.getCenter(_part('state')),
          'its start': box.centerLeft + const Offset(1, 0),
          'its end': box.centerRight - const Offset(1, 0),
          'its top': box.topCenter + const Offset(0, 1),
          'its bottom': box.bottomCenter - const Offset(0, 1),
        };
        var on = false;
        for (final MapEntry(key: place, value: at) in places.entries) {
          await tester.tapAt(at);
          await tester.pumpAndSettle();
          on = !on;
          expect(toggle.given, [on], reason: place);
          expect(_switch(tester).value, on, reason: place);
          toggle.given.clear();
        }
      });
    }

    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets(
        "${preset.name}: Enter, Space, OK and a controller's A each flip a toggle once, and OK held flips it once",
        (tester) async {
          final toggle = _Toggle();
          await pumpKit(tester, _list([toggle.row()]), preset: preset);
          await press(tester, 'D');
          expectFocus('row');
          var on = false;
          for (final key in [
            LogicalKeyboardKey.enter,
            LogicalKeyboardKey.space,
            LogicalKeyboardKey.select,
            LogicalKeyboardKey.gameButtonA,
          ]) {
            await tester.sendKeyEvent(key);
            await tester.pumpAndSettle();
            on = !on;
            expect(toggle.given, [on], reason: key.keyLabel);
            toggle.given.clear();
          }
          await hold(tester, 'O', repeats: 12);
          await tester.pumpAndSettle();
          expect(toggle.given, [!on]);
          expectFocus('row');
        },
      );
    }

    testWidgets(
      'gives the other value, and the row shows what its owner says',
      (tester) async {
        final given = <bool>[];
        await pumpKit(
          tester,
          _list([
            // An owner that keeps its value: the row flips nothing by itself.
            NfRow.toggle(
              title: 'Hardware decoding',
              value: true,
              onChanged: given.add,
              stopId: 'row',
            ),
          ]),
        );
        await tester.tap(_ink());
        await tester.pumpAndSettle();
        expect(given, [false]);
        expect(_switch(tester).value, isTrue);
      },
    );

    testWidgets('ticks a check, which is heard as one and is no switch', (
      tester,
    ) async {
      final given = <bool>[];
      Widget row({required bool on, bool enabled = true}) => _list([
        NfRow.check(
          title: 'Bookmarks',
          line: '32 titles',
          value: on,
          enabled: enabled,
          onChanged: given.add,
          stopId: 'row',
        ),
      ]);
      NfCheckValue shown() =>
          tester.widget<NfCheck>(_part('state', 'row')).value;
      SemanticsNode heard() => tester.getSemantics(find.text('Bookmarks'));

      await pumpKit(tester, row(on: false));
      expect(shown(), NfCheckValue.off);
      expect(find.byType(NfSwitch), findsNothing);
      expect(
        heard(),
        isSemantics(
          label: 'Bookmarks\n32 titles',
          hasCheckedState: true,
          isChecked: false,
          hasToggledState: false,
          hasTapAction: true,
        ),
      );
      await tester.tap(_ink());
      expect(given, [true]);

      await pumpKit(tester, row(on: true));
      expect(shown(), NfCheckValue.on);
      expect(heard(), isSemantics(hasCheckedState: true, isChecked: true));
      await tester.tap(_ink());
      expect(given, [true, false]);

      await pumpKit(tester, row(on: true, enabled: false));
      await tester.tap(_ink(), warnIfMissed: false);
      expect(given, hasLength(2));
    });

    testWidgets('on a plain row does what the row does, once', (tester) async {
      final done = <NfRowEnd>[];
      await pumpKit(
        tester,
        _list([
          for (final end in [
            NfRowEnd.none,
            NfRowEnd.chevron,
            NfRowEnd.external,
          ])
            NfRow(
              title: end.name,
              end: end,
              onTap: () => done.add(end),
              stopId: end.name,
            ),
        ]),
      );
      for (final stop in ['none', 'chevron', 'external']) {
        await tester.tap(_ink(stop));
        await tester.pumpAndSettle();
      }
      expect(done, [NfRowEnd.none, NfRowEnd.chevron, NfRowEnd.external]);
      expect(_part('end', 'none'), findsNothing);
    });

    testWidgets(
      'on a row with nothing to do does nothing, and it keeps focus',
      (tester) async {
        final live = ValueNotifier<bool>(true);
        addTearDown(live.dispose);
        var taps = 0;
        await pumpKit(
          tester,
          ValueListenableBuilder(
            valueListenable: live,
            builder: (_, live, _) => _list([
              NfRow(
                title: 'Theme colour',
                onTap: live ? () => taps++ : null,
                stopId: 'row',
                order: 0,
              ),
              NfRow.toggle(
                title: 'Full screen',
                value: false,
                onChanged: live ? (_) => taps++ : null,
                stopId: 'toggle',
                order: 1,
              ),
            ]),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('row');
        live.value = false;
        await tester.pump();
        await press(tester, 'O');
        expectFocus('row');
        await press(tester, 'D O');
        expectFocus('toggle');
        await tester.tap(_ink());
        await tester.tap(_ink('toggle'));
        await tester.pump();
        expect(taps, 0);
      },
    );
  });

  group('busy', () {
    testWidgets(
      "a row that turns busy keeps its focus, turns the kit's spinner in its end's place, and takes no press until it is done",
      (tester) async {
        final end = ValueNotifier<NfRowEnd>(NfRowEnd.chevron);
        addTearDown(end.dispose);
        var taps = 0;
        await pumpKit(
          tester,
          ValueListenableBuilder(
            valueListenable: end,
            builder: (_, end, _) => _list([
              NfRow(
                title: 'Clear the cache',
                line: '120 MB',
                icon: NfIcons.trash,
                end: end,
                onTap: () => taps++,
                stopId: 'row',
              ),
            ]),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D O');
        expectFocus('row');
        expect(taps, 1);
        final before = _box(tester);

        end.value = NfRowEnd.busy;
        await tester.pump();
        expectFocus('row');
        expect(_box(tester), before);
        final spinner = tester.widget<NfSpinner>(_part('end'));
        expect(spinner.size, NfSpinnerSize.s);
        expect(spinner.onWhite, isTrue, reason: 'the row has focus on a TV');
        expect(tester.binding.hasScheduledFrame, isTrue, reason: 'it turns');
        await press(tester, 'O');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.tap(_ink());
        await tester.pump(const Duration(milliseconds: 100));
        expect(taps, 1);
        expectFocus('row');

        end.value = NfRowEnd.chevron;
        await tester.pumpAndSettle();
        await press(tester, 'O');
        expect(taps, 2);
        expectFocus('row');
      },
    );

    // So a row that only waits is busy, and not disabled.
    testWidgets(
      'a row that is disabled instead gives its focus to a neighbour, and does not get it back',
      (tester) async {
        final enabled = ValueNotifier<bool>(true);
        addTearDown(enabled.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder(
            valueListenable: enabled,
            builder: (_, enabled, _) => _list([
              NfRow(
                title: 'Clear the cache',
                enabled: enabled,
                onTap: () {},
                stopId: 'row',
                order: 0,
              ),
              NfRow(
                title: 'Factory reset',
                onTap: () {},
                stopId: 'below',
                order: 1,
              ),
            ]),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('row');
        enabled.value = false;
        await tester.pumpAndSettle();
        expectFocus('below');
        enabled.value = true;
        await tester.pumpAndSettle();
        expectFocus('below');
      },
    );

    testWidgets('on a weak TV the spinner is drawn and holds still', (
      tester,
    ) async {
      await pumpKit(
        tester,
        _list([
          NfRow(
            title: 'Clear the cache',
            end: NfRowEnd.busy,
            stillSpinner: true,
            onTap: () {},
            stopId: 'row',
          ),
        ]),
        preset: FormFactorPreset.tv,
      );
      expect(tester.getSize(_part('end')), const Size.square(15));
      await _expectAtRest(tester, 'a still spinner');
    });
  });

  testWidgets(
    'a disabled row takes no press and no focus, and is drawn at 38 %, with no layer',
    (tester) async {
      var taps = 0;
      NfRow row(String stop, int order, {bool enabled = true}) => NfRow(
        title: 'Theme colour',
        line: 'White',
        icon: NfIcons.poster,
        end: NfRowEnd.chevron,
        enabled: enabled,
        onTap: () => taps++,
        stopId: stop,
        order: order,
      );
      await pumpKit(
        tester,
        _list([
          row('above', 0),
          row('row', 1, enabled: false),
          NfRow.toggle(
            title: 'Full screen',
            value: true,
            enabled: false,
            onChanged: (_) => taps++,
            stopId: 'toggle',
            order: 2,
          ),
          row('below', 3),
        ]),
        preset: FormFactorPreset.desktop,
      );
      await tester.tap(_ink());
      await tester.tap(_ink('toggle'));
      await tester.pumpAndSettle();
      expect(taps, 0);
      await press(tester, 'D');
      expectFocus('above');
      await press(tester, 'D');
      expectFocus('below');

      const faded = 0x61F5F5F5; // text-1 at 38 %
      expectColor(_textColor(tester, 'title'), faded);
      expectColor(_textColor(tester, 'line'), faded);
      expectColor(_glyphColor(tester, 'glyph'), faded);
      expectColor(_glyphColor(tester, 'end'), faded);
      expectColor(_textColor(tester, 'title', 'toggle'), faded);
      expect(_switch(tester, 'toggle').enabled, isFalse);
      final colors = tester.element(_part('tile')).nf.colors;
      expect(
        _decoration(tester, _part('tile')).color!.a,
        moreOrLessEquals(colors.accentTint.a * .38, epsilon: .001),
      );
      // The row itself, and nothing of the page's own.
      expect(
        find.descendant(
          of: find.byType(NfRow),
          matching: find.byWidgetPredicate(
            (w) => w is Opacity || w is AnimatedOpacity || w is FadeTransition,
          ),
        ),
        findsNothing,
      );
    },
  );

  group('a screen reader', () {
    testWidgets('hears a row as one button: its title, then its line', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        await pumpKit(
          tester,
          _list([
            NfRow(
              title: 'Language',
              line: 'English',
              icon: NfIcons.globe,
              end: NfRowEnd.chevron,
              onTap: () {},
              stopId: 'row',
            ),
          ]),
        );
        expect(
          tester.getSemantics(find.text('Language')),
          isSemantics(
            label: 'Language\nEnglish',
            isButton: true,
            hasTapAction: true,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasToggledState: false,
          ),
        );
        expect(nodesWhere(tester, (label) => label.contains('Language')), 1);
        expect(nodesWhere(tester, (label) => label.contains('English')), 1);
      });
    });

    testWidgets(
      'hears a toggle as one switch, on or off, and its line unless that only says its state',
      (tester) async {
        await withSemantics(tester, () async {
          Future<void> pumpToggle({
            required bool value,
            required bool lineIsState,
            bool enabled = true,
          }) => pumpKit(
            tester,
            _list([
              NfRow.toggle(
                title: 'Check for updates',
                line: value ? 'Enabled' : 'Disabled',
                lineIsState: lineIsState,
                icon: NfIcons.refresh,
                value: value,
                enabled: enabled,
                onChanged: (_) {},
                stopId: 'row',
              ),
            ]),
          );
          for (final value in [true, false]) {
            await pumpToggle(value: value, lineIsState: true);
            final line = value ? 'Enabled' : 'Disabled';
            expect(find.text(line), findsOneWidget, reason: 'it is seen');
            expect(
              tester.getSemantics(find.text('Check for updates')),
              isSemantics(
                label: 'Check for updates',
                // A switch, and so no button: macOS and Windows read a control
                // that is both as a button alone, and leave out whether it is
                // on.
                isButton: false,
                hasTapAction: true,
                hasToggledState: true,
                isToggled: value,
              ),
            );
            expect(
              nodesWhere(tester, (label) => label.contains('Check for')),
              1,
            );
            expect(nodesWhere(tester, (label) => label.contains(line)), 0);
          }
          await pumpToggle(value: true, lineIsState: false);
          expect(
            tester.getSemantics(find.text('Check for updates')),
            isSemantics(
              label: 'Check for updates\nEnabled',
              hasToggledState: true,
              isToggled: true,
            ),
          );
          await pumpToggle(value: true, lineIsState: true, enabled: false);
          expect(
            tester.getSemantics(find.text('Check for updates')),
            isSemantics(
              label: 'Check for updates',
              hasToggledState: true,
              isToggled: true,
              hasEnabledState: true,
              isEnabled: false,
              hasTapAction: false,
            ),
          );
        });
      },
    );

    testWidgets('hears a fact in one go: no button, and no stop on the way', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        await pumpKit(
          tester,
          _list([
            NfRow(title: 'Above', onTap: () {}, stopId: 'above', order: 0),
            const NfRow.fact(
              title: 'Version',
              value: '3.0.0',
              icon: NfIcons.info,
            ),
            NfRow(title: 'Below', onTap: () {}, stopId: 'below', order: 1),
          ]),
          preset: FormFactorPreset.tv,
        );
        expect(
          tester.getSemantics(find.text('Version')),
          isSemantics(
            label: 'Version\n3.0.0',
            isButton: false,
            hasTapAction: false,
            isFocusable: false,
            hasToggledState: false,
          ),
        );
        expect(nodesWhere(tester, (label) => label.contains('3.0.0')), 1);
        await press(tester, 'D');
        expectFocus('above');
        await press(tester, 'D');
        expectFocus('below');
      });
    });

    testWidgets(
      "a fact's value stands at its end where there is room, and else "
      'under its title',
      (tester) async {
        const row = NfRow.fact(
          title: 'Living room TV',
          value: '2 minutes ago',
          icon: NfIcons.info,
          valueAtEnd: true,
        );
        for (final direction in TextDirection.values) {
          for (final preset in [
            FormFactorPreset.phonePortrait,
            FormFactorPreset.tv,
          ]) {
            await pumpKit(
              tester,
              _list([row]),
              preset: preset,
              direction: direction,
            );
            final title = tester.getRect(find.text('Living room TV'));
            final value = tester.getRect(find.text('2 minutes ago'));
            final whole = tester.getRect(find.byType(NfRow));
            expect(value.center.dy, closeTo(title.center.dy, 1));
            final (room, start) = direction == TextDirection.ltr
                ? (whole.right - value.right, title.left - whole.left)
                : (value.left - whole.left, whole.right - title.right);
            expect(room, lessThan(20), reason: '${preset.name} $direction');
            expect(start, greaterThan(room));
          }
          await pumpKit(
            tester,
            _list([row], width: _narrow),
            direction: direction,
            textScale: 2,
          );
          final title = tester.getRect(find.text('Living room TV'));
          final value = tester.getRect(find.text('2 minutes ago'));
          expect(value.top, greaterThanOrEqualTo(title.bottom));
          expect(
            direction == TextDirection.ltr ? value.left : value.right,
            direction == TextDirection.ltr ? title.left : title.right,
          );
        }
      },
    );

    testWidgets('hears each fact by itself, in one parent too', (tester) async {
      await withSemantics(tester, () async {
        // A lazy list keeps its items apart, and this parent joins the texts in
        // it.
        await pumpKit(
          tester,
          Center(
            child: Semantics(
              container: true,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfRow.fact(title: 'Version', value: '3.0.0'),
                  NfRow.fact(title: 'Build', value: '45'),
                ],
              ),
            ),
          ),
        );
        expect(nodesWhere(tester, (label) => label == 'Version\n3.0.0'), 1);
        expect(nodesWhere(tester, (label) => label == 'Build\n45'), 1);
      });
    });

    testWidgets(
      'is told as a row turns busy: its line is a live region for as long',
      (tester) async {
        await withSemantics(tester, () async {
          final busy = ValueNotifier<bool>(false);
          addTearDown(busy.dispose);
          await pumpKit(
            tester,
            ValueListenableBuilder(
              valueListenable: busy,
              builder: (_, busy, _) => _list([
                NfRow(
                  title: 'Clear the cache',
                  line: busy ? 'Clearing' : '120 MB',
                  end: busy ? NfRowEnd.busy : NfRowEnd.none,
                  onTap: () {},
                  stopId: 'row',
                ),
              ]),
            ),
          );
          final node = tester.getSemantics(find.text('Clear the cache'));
          expect(
            node,
            isSemantics(label: 'Clear the cache\n120 MB', isLiveRegion: false),
          );

          busy.value = true;
          await tester.pump();
          final waiting = tester.getSemantics(find.text('Clear the cache'));
          expect(
            waiting,
            isSemantics(label: 'Clear the cache\nClearing', isLiveRegion: true),
          );
          // Android tells of new words in a node that it knows.
          expect(waiting.id, node.id);

          busy.value = false;
          await tester.pump();
          expect(
            tester.getSemantics(find.text('Clear the cache')),
            isSemantics(label: 'Clear the cache\n120 MB', isLiveRegion: false),
          );
        });
      },
    );

    testWidgets('hears that a busy row can not be pressed', (tester) async {
      await withSemantics(tester, () async {
        await pumpKit(
          tester,
          _list([
            NfRow(
              title: 'Clear the cache',
              line: 'Clearing',
              end: NfRowEnd.busy,
              onTap: () {},
              stopId: 'row',
            ),
          ]),
        );
        expect(
          tester.getSemantics(find.text('Clear the cache')),
          isSemantics(
            label: 'Clear the cache\nClearing',
            isButton: true,
            hasTapAction: false,
            isFocusable: true,
          ),
        );
      });
    });
  });

  // R7: a title and its line wrap and are never cut, up to 200 % text.
  group('at 200 % text', () {
    const word =
        'Rindfleischetikettierungsüberwachungsaufgabenübertragungsgesetz';

    /// Fails unless every letter of [part] is drawn inside the text's own box.
    /// A space at the end of a line hangs out of it, and shows nothing.
    void expectWhole(WidgetTester tester, Finder part, String what) {
      final text = tester.renderObject<RenderParagraph>(part);
      expect(text.maxLines, isNull, reason: what);
      expect(text.didExceedMaxLines, isFalse, reason: what);
      final box = (Offset.zero & text.size).inflate(.5);
      final said = text.text.toPlainText();
      for (var i = 0; i < said.length; i++) {
        if (said[i] == ' ') continue;
        final drawn = text.getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + 1),
        );
        expect(drawn, isNotEmpty, reason: '$what, letter $i');
        for (final letter in drawn) {
          final rect = letter.toRect();
          expect(
            rect.expandToInclude(box),
            box,
            reason: '$what, letter $i (${said[i]}) at $rect',
          );
        }
      }
    }

    final rows = <String, NfRow Function()>{
      'a chevron': () => NfRow(
        title: 'Theme $word',
        line: '$word and some words more',
        icon: NfIcons.poster,
        end: NfRowEnd.chevron,
        onTap: () {},
        stopId: 'row',
      ),
      'a toggle': () => NfRow.toggle(
        title: word,
        line: 'Enabled $word',
        icon: NfIcons.refresh,
        value: true,
        onChanged: (_) {},
        stopId: 'row',
      ),
      'a spinner and no tile': () => NfRow(
        title: '$word $word',
        line: 'Clearing',
        end: NfRowEnd.busy,
        stillSpinner: true,
        onTap: () {},
        stopId: 'row',
      ),
    };

    for (final MapEntry(key: preset, value: spec) in _specs.entries) {
      for (final direction in TextDirection.values) {
        testWidgets(
          '${preset.name}, ${direction.name}: title and line are whole, one very long word among them',
          (tester) async {
            for (final MapEntry(key: what, value: row) in rows.entries) {
              await pumpKit(
                tester,
                _list([row()], width: _narrow),
                preset: preset,
                direction: direction,
                textScale: 2,
              );
              final box = _box(tester);
              final end = tester.getRect(
                _part(what == 'a toggle' ? 'state' : 'end'),
              );
              expect(end.expandToInclude(box), box, reason: what);
              for (final name in ['title', 'line']) {
                final reason = '$what: $name';
                expectWhole(tester, _part(name), reason);
                final text = tester.getRect(_part(name));
                expect(text.expandToInclude(box), box, reason: reason);
                expect(
                  text.overlaps(end.inflate(spec.gap - .01)),
                  isFalse,
                  reason: '$reason, and what stands at the end',
                );
              }
              // The word is wider than its room: it is broken, and not cut.
              expect(
                tester.getSize(_part('title')).height,
                greaterThan(2 * spec.title),
                reason: what,
              );
              expect(box.height, greaterThan(spec.tall), reason: what);
              // What is no text keeps its size.
              expect(end.size, switch (what) {
                'a toggle' => spec.toggle,
                'a chevron' => Size.square(spec.end),
                _ => Size.square(preset == FormFactorPreset.tv ? 15 : 20),
              }, reason: what);
              if (what != 'a spinner and no tile') {
                expect(tester.getSize(_part('tile')), Size.square(spec.tile));
              }
            }

            // A fact has no stop to name its parts by, so its texts do.
            await pumpKit(
              tester,
              _list([
                const NfRow.fact(title: 'Build $word', value: word),
              ], width: _narrow),
              preset: preset,
              direction: direction,
              textScale: 2,
            );
            final fact = tester.getRect(find.byType(NfRow));
            for (final said in ['Build $word', word]) {
              expectWhole(tester, find.text(said), 'a fact: $said');
              final text = tester.getRect(find.text(said));
              expect(text.expandToInclude(fact), fact, reason: said);
            }
          },
        );
      }
    }

    // Plan 7C, R5: one that would fit at 140 % and more isn't broken.
    testWidgets(
      'a word that is a little wider than its room is set smaller, not broken, and the row beside it keeps its size',
      (tester) async {
        for (final (scale, long, set) in [
          (1.0, 'Unterbrechungsfrei', 1.0),
          (1.4, 'Unterbrechungsfrei', 1.4),
          (2.0, 'Unterbrechungsfrei', null),
          // At 140 % it still has no room: it is better read large.
          (2.0, 'Unterbrechungsfreiunterbrechung', 2.0),
          (2.0, 'Short', 2.0),
        ]) {
          await pumpKit(
            tester,
            _list([
              NfRow.toggle(
                title: '$long play',
                line: 'It is on',
                icon: NfIcons.refresh,
                value: true,
                onChanged: (_) {},
                stopId: 'row',
              ),
              const NfRow.fact(title: 'Build', value: '7'),
            ], width: 360),
            textScale: scale,
          );
          final reason = '"$long" x$scale';
          expect(tester.takeException(), isNull, reason: reason);
          final title = tester.renderObject<RenderParagraph>(_part('title'));
          final size = title.textScaler.scale(10) / 10;
          expect(
            size,
            set == null ? inExclusiveRange(1.4, scale) : closeTo(set, .001),
            reason: reason,
          );
          // The line under it goes with it, so that the title stays the larger.
          expect(
            tester
                .renderObject<RenderParagraph>(_part('line'))
                .textScaler
                .scale(10),
            closeTo(10 * size, .001),
            reason: reason,
          );
          if (set == null) {
            // Its longest word is as wide as the line, and whole.
            expect(
              title.getMinIntrinsicWidth(double.infinity),
              inInclusiveRange(
                title.constraints.maxWidth - 3,
                title.constraints.maxWidth,
              ),
              reason: reason,
            );
          }
          expect(
            tester
                .renderObject<RenderParagraph>(find.text('Build'))
                .textScaler
                .scale(10),
            closeTo(10 * scale, .001),
            reason: reason,
          );
        }
      },
    );

    // A TV has no text size of its own; every other device follows the system.
    testWidgets('a word is drawn twice as large, but on a TV', (tester) async {
      for (final preset in _specs.keys) {
        await pumpKit(
          tester,
          _list([rows['a toggle']!()]),
          preset: preset,
          textScale: 2,
        );
        final title = tester.renderObject<RenderParagraph>(_part('title'));
        expect(
          title.textScaler.scale(10),
          preset == FormFactorPreset.tv ? 10 : 20,
          reason: preset.name,
        );
      }
    });
  });

  // R8: a row draws its own part of its group's card.
  group('the four places', () {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
    ]) {
      testWidgets(
        '${preset.name}: one, two and four rows laid one under the other look like one card',
        (tester) async {
          for (final count in [1, 2, 4]) {
            final rows = GlobalKey();
            final card = GlobalKey();
            await pumpKit(
              tester,
              _list([
                RepaintBoundary(
                  key: rows,
                  child: ColoredBox(
                    color: const Color(0xFF000000),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final place in _places(count))
                          NfRow(title: '', place: place, onTap: () {}),
                      ],
                    ),
                  ),
                ),
                RepaintBoundary(
                  key: card,
                  child: ColoredBox(
                    color: const Color(0xFF000000),
                    child: _card(List.filled(count, _specs[preset]!.least)),
                  ),
                ),
              ]),
              preset: preset,
            );
            for (final ratio in [1.0, 2.0, 3.0]) {
              final drawn = await _shoot(tester, rows, ratio: ratio);
              final wanted = await _shoot(tester, card, ratio: ratio);
              final what = '$count rows at $ratio pixels to a dp';
              expect(
                drawn.farthest(wanted, margin: (17 * ratio).toInt()),
                0,
                reason: '$what, between the corners',
              );
              // Flutter smooths the round corners of a card in another way when
              // its sides differ. The faintest part of a card, the line between
              // two rows, is 14 of 255 lighter than the card, so nothing here
              // is missing, drawn twice or in another place.
              expect(
                drawn.farthest(wanted),
                lessThanOrEqualTo(8),
                reason: '$what, with the corners',
              );
              // And there is a card to compare with: its hairline, its fill,
              // and the page past its round corner.
              final middle = drawn.width ~/ 2;
              expect(wanted.grey(middle, 0), 32, reason: what);
              expect(wanted.grey(middle, 3 * ratio.toInt()), 13, reason: what);
              expect(wanted.grey(0, 0), 0, reason: what);
            }
            // At an uneven density two rows meet inside a pixel, which shows a
            // little of the page: 3 of 255, and no gap.
            for (final ratio in [1.25, 1.5, 2.625]) {
              final drawn = await _shoot(tester, rows, ratio: ratio);
              final corner = (17 * ratio).ceil();
              for (var y = corner; y < drawn.height - corner; y++) {
                expect(
                  drawn.grey((3 * ratio).round(), y),
                  inInclusiveRange(10, 13),
                  reason: '$count rows at $ratio pixels to a dp, line $y',
                );
              }
            }
          }
        },
      );
    }

    testWidgets(
      'the line between two rows starts where their text does, 66 in from the row, and mirrors',
      (tester) async {
        for (final direction in TextDirection.values) {
          final frame = GlobalKey();
          await pumpKit(
            tester,
            _list([
              RepaintBoundary(
                key: frame,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final place in _places(2))
                      NfRow(
                        title: '',
                        icon: NfIcons.globe,
                        place: place,
                        onTap: () {},
                      ),
                  ],
                ),
              ),
            ]),
            direction: direction,
          );
          final drawn = await _shoot(tester, frame);
          // White at 6 % over the card's #0D0D0D is #1B1B1B. The first row is
          // 5 of the card's edge and 64 of its own high.
          final lit = [
            for (var x = 0; x < drawn.width; x++)
              if (drawn.grey(x, 69) == 0x1B) x,
          ];
          expect(
            (lit.first, lit.last, lit.length),
            direction == TextDirection.ltr
                ? (5 + 66, 358 - 5 - 4 - 1, 358 - 66 - 4 - 10)
                : (5 + 4, 358 - 5 - 66 - 1, 358 - 66 - 4 - 10),
            reason: direction.name,
          );
        }
      },
    );

    testWidgets(
      'a caller can ask where the text of a row starts, to open something there',
      (tester) async {
        for (final preset in _specs.keys) {
          for (final direction in TextDirection.values) {
            late BuildContext page;
            await pumpKit(
              tester,
              Builder(
                builder: (context) {
                  page = context;
                  return _list([
                    NfRow(
                      title: 'Language',
                      icon: NfIcons.globe,
                      onTap: () {},
                      stopId: 'row',
                    ),
                    NfRow(title: 'Language', onTap: () {}, stopId: 'bare'),
                  ]);
                },
              ),
              preset: preset,
              direction: direction,
            );
            for (final (stop, tiled) in const [
              ('row', true),
              ('bare', false),
            ]) {
              final row = tester.getRect(
                find.ancestor(
                  of: _part('title', stop),
                  matching: find.byType(NfRow),
                ),
              );
              final title = tester.getRect(_part('title', stop));
              expect(
                direction == TextDirection.ltr
                    ? title.left - row.left
                    : row.right - title.right,
                NfRow.textStartOf(page, tiled: tiled),
                reason: '${preset.name} ${direction.name} $stop',
              );
            }
          }
        }
      },
    );

    testWidgets(
      'a TV draws each row as a card of its own, whatever its place',
      (tester) async {
        for (final place in NfRowPlace.values) {
          final frame = GlobalKey();
          await pumpKit(
            tester,
            _list([
              RepaintBoundary(
                key: frame,
                child: NfRow(
                  title: '',
                  place: place,
                  onTap: () {},
                  stopId: 'row',
                ),
              ),
            ]),
            preset: FormFactorPreset.tv,
          );
          final box = tester.getRect(find.byType(NfRow));
          expect(box.size, const Size(_width, 48), reason: place.name);
          expect(_box(tester), box, reason: place.name);
          final card = _decoration(tester, _part('fill'));
          expectColor(card.color!, 0xFF0D0D0D);
          expect(card.border, isNull);
          expect(card.borderRadius, BorderRadius.circular(12));
          // And nothing else: no hairline and no line under it.
          final drawn = await _shoot(tester, frame);
          expect(
            {
              for (var y = 0; y < drawn.height; y++)
                drawn.grey(drawn.width ~/ 2, y),
            },
            {13},
            reason: place.name,
          );
        }
      },
    );

    testWidgets('a row whose place changes keeps its focus and its state', (
      tester,
    ) async {
      final count = ValueNotifier<int>(1);
      addTearDown(count.dispose);
      final toggle = _Toggle(on: true);
      await pumpKit(
        tester,
        ValueListenableBuilder(
          valueListenable: count,
          builder: (_, count, _) => _list([
            for (final (i, place) in _places(count).indexed)
              NfRow.toggle(
                key: ValueKey(i),
                title: 'Row $i',
                value: toggle.on.value,
                onChanged: toggle.given.add,
                place: place,
                stopId: 'row$i',
                order: i,
              ),
          ]),
        ),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'D');
      expectFocus('row0');
      final ink = tester.element(_ink('row0'));
      final drawing = tester.element(_part('state', 'row0'));
      for (final next in [2, 3, 1]) {
        count.value = next;
        await tester.pump();
        expectFocus('row0');
        expect(tester.element(_ink('row0')), same(ink));
        expect(tester.element(_part('state', 'row0')), same(drawing));
      }
    });

    for (final (preset, keyed) in const [
      (FormFactorPreset.desktop, true),
      (FormFactorPreset.tv, true),
      (FormFactorPreset.tv, false),
    ]) {
      testWidgets(
        '${preset.name}: when a row above comes or goes, ${keyed ? 'a row with a key keeps its focus' : 'the focus of a row with no key moves to a neighbour'}',
        (tester) async {
          final stops = ValueNotifier<List<String>>(['b', 'c', 'd']);
          addTearDown(stops.dispose);
          await pumpKit(
            tester,
            ValueListenableBuilder(
              valueListenable: stops,
              builder: (_, stops, _) => _list([
                for (final (i, place) in _places(stops.length).indexed)
                  NfRow(
                    key: keyed ? ValueKey(stops[i]) : null,
                    title: stops[i],
                    place: place,
                    onTap: () {},
                    stopId: stops[i],
                    order: i,
                  ),
              ]),
            ),
            preset: preset,
          );
          await press(tester, 'D D');
          expectFocus('c');
          stops.value = ['a', 'b', 'c', 'd'];
          await tester.pumpAndSettle();
          expectFocus(keyed ? 'c' : 'b');
          if (!keyed) await press(tester, 'D');
          expectFocus('c');
          stops.value = ['b', 'c', 'd'];
          await tester.pumpAndSettle();
          expectFocus(keyed ? 'c' : 'd');
        },
      );
    }
  });

  group('its colours', () {
    testWidgets(
      'at rest: an accent glyph on its tint, and a red one for danger',
      (tester) async {
        const blue = Color(0xFF8AB4F8);
        await pumpKit(
          tester,
          Builder(
            builder: (context) => Theme(
              data: Theme.of(context).copyWith(
                extensions: [
                  context.nf.copyWith(colors: const NfColors(accent: blue)),
                ],
              ),
              child: _list([
                NfRow(
                  title: 'Language',
                  line: 'English',
                  icon: NfIcons.globe,
                  end: NfRowEnd.chevron,
                  onTap: () {},
                  stopId: 'row',
                ),
                NfRow(
                  title: 'Factory reset',
                  line: 'Everything goes',
                  icon: NfIcons.trash,
                  danger: true,
                  onTap: () {},
                  stopId: 'danger',
                ),
                const NfRow.fact(title: 'Version', value: '3.0.0'),
              ]),
            ),
          ),
        );
        expect(
          _decoration(tester, _part('tile')).color,
          const NfColors(accent: blue).accentTint,
        );
        expectColor(_glyphColor(tester, 'glyph'), 0xFF8AB4F8);
        expectColor(_textColor(tester, 'title'), 0xFFF5F5F5);
        expectColor(_textColor(tester, 'line'), 0xFFABABAB);
        expectColor(_glyphColor(tester, 'end'), 0xFF808080);

        expectColor(
          _decoration(tester, _part('tile', 'danger')).color!,
          0x24FF5D5D,
        );
        expectColor(_glyphColor(tester, 'glyph', 'danger'), 0xFFFF8A8A);
        expectColor(_textColor(tester, 'title', 'danger'), 0xFFFF8A8A);
        expectColor(_textColor(tester, 'line', 'danger'), 0xFFABABAB);
        // And so is the layer a pointer lays over it.
        Color under(String stop) => tester
            .widget<InkWell>(_ink(stop))
            .overlayColor!
            .resolve({WidgetState.hovered})!;
        expectColor(under('danger'), 0x14FF8A8A);
        expectColor(under('row'), 0x14F5F5F5);

        Color said(String text) =>
            tester.widget<Text>(find.text(text)).style!.color!;
        expectColor(said('Version'), 0xFFF5F5F5);
        expectColor(said('3.0.0'), 0xFFABABAB);
      },
    );

    testWidgets(
      'a TV row that has focus is white with black on it, dark red for danger, and does not grow',
      (tester) async {
        await pumpKit(
          tester,
          _list([
            NfRow(
              title: 'Language',
              line: 'English',
              icon: NfIcons.globe,
              end: NfRowEnd.chevron,
              onTap: () {},
              stopId: 'row',
              order: 0,
            ),
            NfRow(
              title: 'Factory reset',
              icon: NfIcons.trash,
              danger: true,
              onTap: () {},
              stopId: 'danger',
              order: 1,
            ),
            _Toggle(on: true).row(stop: 'toggle', order: 2),
          ]),
          preset: FormFactorPreset.tv,
        );
        Color fill(String stop) =>
            _decoration(tester, _part('fill', stop)).color!;
        final before = _box(tester);
        await press(tester, 'D');
        expectFocus('row');
        expectColor(fill('row'), 0xFFF5F5F5);
        expectColor(_decoration(tester, _part('tile')).color!, 0x14000000);
        expectColor(_glyphColor(tester, 'glyph'), 0xFF000000);
        expectColor(_textColor(tester, 'title'), 0xFF000000);
        expectColor(_textColor(tester, 'line'), 0xFF3D3D3D);
        expectColor(_glyphColor(tester, 'end'), 0xFF000000);
        expect(_box(tester), before);
        expect(visualScale(tester, _part('fill')), 1);
        expect(ringVisible(tester, find.byType(NfRow).first), isFalse);
        expectColor(fill('danger'), 0xFF0D0D0D);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump();
        expectColor(fill('row'), 0xFFDDDDDD, reason: 'OK is held');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expectColor(fill('row'), 0xFFF5F5F5);

        await press(tester, 'D');
        expectFocus('danger');
        expectColor(fill('row'), 0xFF0D0D0D);
        expectColor(fill('danger'), 0xFFF5F5F5);
        expectColor(
          _decoration(tester, _part('tile', 'danger')).color!,
          0x14000000,
        );
        expectColor(_glyphColor(tester, 'glyph', 'danger'), 0xFFB3261E);
        expectColor(_textColor(tester, 'title', 'danger'), 0xFFB3261E);

        expect(_switch(tester, 'toggle').onWhite, isFalse);
        await press(tester, 'D');
        expect(_switch(tester, 'toggle').onWhite, isTrue);

        // An air mouse over a row shows the same look.
        await hover(tester, find.byType(NfRow).first);
        expectColor(fill('row'), 0xFFE1E1E1);
        expectColor(_textColor(tester, 'title'), 0xFF000000);
      },
    );

    testWidgets(
      'a row is tinted while what it opened is open, and a screen reader hears nothing of it',
      (tester) async {
        final open = ValueNotifier<bool>(false);
        addTearDown(open.dispose);
        await withSemantics(tester, () async {
          for (final preset in _specs.keys) {
            open.value = false;
            await pumpKit(
              tester,
              _list([
                ValueListenableBuilder(
                  valueListenable: open,
                  builder: (_, value, _) => NfRow(
                    title: 'Language',
                    line: 'English',
                    icon: NfIcons.globe,
                    end: NfRowEnd.chevron,
                    open: value,
                    onTap: () {},
                    stopId: 'row',
                  ),
                ),
              ]),
              preset: preset,
            );
            final tv = preset == FormFactorPreset.tv;
            // On a TV the row is its own card, whose fill it is.
            final fill = _part(tv ? 'fill' : 'tint');
            final card = _decoration(tester, _part('fill')).color!;
            expectColor(card, 0xFF0D0D0D);
            expect(
              _decoration(tester, fill).color,
              tv ? card : isNull,
              reason: preset.name,
            );
            final heard = tester.getSemantics(find.text('Language')).toString();
            final title = tester.element(_part('title'));

            open.value = true;
            await tester.pump();
            // The accent, #E6E6E6, at 8 % over the card's #0D0D0D.
            expectColor(
              Color.alphaBlend(_decoration(tester, fill).color!, card),
              0xFF1E1E1E,
            );
            expect(tester.getRect(fill), _box(tester), reason: preset.name);
            expect(
              _decoration(tester, fill).borderRadius,
              const BorderRadius.all(Radius.circular(12)),
            );
            expect(
              tester.getSemantics(find.text('Language')).toString(),
              heard,
              reason: preset.name,
            );
            expect(tester.element(_part('title')), same(title));

            // Focus on a TV wins over it.
            if (tv) {
              await press(tester, 'D');
              expectColor(_decoration(tester, fill).color!, 0xFFF5F5F5);
              expectColor(_textColor(tester, 'title'), 0xFF000000);
            }
          }
        });
      },
    );

    testWidgets(
      "off a TV focus is a ring inside the row's own box, and a pointer's layer fills that box",
      (tester) async {
        await pumpKit(
          tester,
          _list([
            NfRow(
              title: 'Language',
              icon: NfIcons.globe,
              onTap: () {},
              stopId: 'row',
            ),
          ]),
          preset: FormFactorPreset.desktop,
        );
        const shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        );
        final card = tester.getRect(_part('fill'));
        expect(tester.widget<InkWell>(_ink()).customBorder, shape);
        expect(_box(tester), card.deflate(5));
        expect(ringVisible(tester, find.byType(NfRow)), isFalse);
        await press(tester, 'D');
        expect(ringVisible(tester, find.byType(NfRow)), isTrue);
        final ring = find.byType(NfFocusRing);
        expect(tester.widget<NfFocusRing>(ring).shape, shape);
        expect(
          tester.widget<NfFocusRing>(ring).placement,
          NfRingPlacement.inset,
        );
        expect(tester.getRect(ring), card.deflate(5));
        // The card stays as it is, and so do the row's colours.
        expectColor(_decoration(tester, _part('fill')).color!, 0xFF0D0D0D);
        expectColor(_textColor(tester, 'title'), 0xFFF5F5F5);
      },
    );
  });

  // Plan 6B §5: what a row says of a colour, for the eye.
  group('a swatch', () {
    BoxDecoration disc(WidgetTester tester, [String stop = 'row']) =>
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: _part('swatch', stop),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration;

    for (final MapEntry(key: preset, value: spec) in _specs.entries) {
      testWidgets('${preset.name}: stands where the chevron would', (
        tester,
      ) async {
        await pumpKit(
          tester,
          _list([
            NfRow(
              title: 'Text colour',
              line: 'Yellow',
              end: NfRowEnd.chevron,
              swatch: const Color(0xFFFFEB3B),
              onTap: () {},
              stopId: 'row',
            ),
          ]),
          preset: preset,
        );
        final swatch = tester.getRect(_part('swatch'));
        expect(
          swatch.size,
          Size.square(preset == FormFactorPreset.tv ? 12 : 22),
        );
        expect(swatch.right, _box(tester).right - spec.side);
        expect(swatch.center.dy, _box(tester).center.dy);
        expect(disc(tester).color, const Color(0xFFFFEB3B));
        expect(disc(tester).shape, BoxShape.circle);
        expect(_part('end'), findsNothing);
      });
    }

    testWidgets('has a rim that is seen on its ground, in every state', (
      tester,
    ) async {
      Widget row(String stop, {bool enabled = true}) => NfRow(
        title: 'Text colour',
        swatch: const Color(0xFF000000),
        onTap: () {},
        enabled: enabled,
        stopId: stop,
      );
      await pumpKit(
        tester,
        _list([row('row'), row('other'), row('off', enabled: false)]),
        preset: FormFactorPreset.tv,
      );
      stopNode('row')!.requestFocus();
      await tester.pumpAndSettle();
      Color rim(String stop) =>
          (disc(tester, stop).border! as Border).top.color;
      expect(rim('row'), const Color(0x47000000), reason: 'on the white');
      expect(rim('other'), const Color(0x52FFFFFF), reason: 'on the card');
      expect(rim('off').a, moreOrLessEquals(.38 * 0x52 / 255, epsilon: .01));
      expect(disc(tester, 'off').color!.a, moreOrLessEquals(.38));
    });

    testWidgets('gives way to the spinner, and no screen reader hears of it', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        NfRow row(NfRowEnd end) => NfRow(
          title: 'Text colour',
          line: 'Yellow',
          end: end,
          swatch: const Color(0xFFFFEB3B),
          onTap: () {},
          stopId: 'row',
        );
        await pumpKit(tester, _list([row(NfRowEnd.busy)]));
        expect(_part('swatch'), findsNothing);
        expect(find.byType(NfSpinner), findsOneWidget);
        await pumpKit(tester, _list([row(NfRowEnd.chevron)]));
        expect(
          tester.getSemantics(find.text('Text colour')),
          isSemantics(label: 'Text colour\nYellow', isButton: true),
        );
      });
    });
  });

  testWidgets('in right-to-left everything is mirrored', (tester) async {
    for (final preset in _specs.keys) {
      final spec = _specs[preset]!;
      await pumpKit(
        tester,
        _list([
          NfRow(
            title: 'Language',
            line: 'English',
            icon: NfIcons.globe,
            end: NfRowEnd.chevron,
            onTap: () {},
            stopId: 'row',
            order: 0,
          ),
          _Toggle(on: true).row(stop: 'toggle', order: 1),
        ]),
        preset: preset,
        direction: TextDirection.rtl,
      );
      final box = _box(tester);
      final tile = tester.getRect(_part('tile'));
      expect(tile.right, box.right - spec.side, reason: preset.name);
      final title = tester.renderObject<RenderParagraph>(_part('title'));
      expect(title.textDirection, TextDirection.rtl);
      expect(
        tester.getRect(_part('title')).right,
        tile.left - spec.gap,
        reason: preset.name,
      );
      expect(tester.getRect(_part('end')).left, box.left + spec.side);
      expect(
        tester.getRect(_part('state', 'toggle')).left,
        box.left + spec.side,
      );
      // The chevron points on, which is to the left here: its glyph mirrors.
      expect(
        tester.widget<Icon>(_part('end')).icon!.matchTextDirection,
        isTrue,
      );
    }
  });

  group('frames', () {
    /// Every kind of row, each with a stop of its own.
    List<Widget> all() => [
      NfRow(
        title: 'Language',
        line: 'English',
        icon: NfIcons.globe,
        end: NfRowEnd.chevron,
        place: NfRowPlace.first,
        onTap: () {},
        stopId: 'chevron',
        order: 0,
      ),
      NfRow(
        title: 'Website',
        end: NfRowEnd.external,
        place: NfRowPlace.middle,
        onTap: () {},
        stopId: 'external',
        order: 1,
      ),
      _Toggle(on: true).row(stop: 'toggle', order: 2),
      NfRow.toggle(
        title: 'Full screen',
        value: false,
        enabled: false,
        onChanged: (_) {},
        stopId: 'disabled',
        order: 3,
      ),
      const NfRow.fact(title: 'Version', value: '3.0.0'),
    ];

    testWidgets('a row at rest asks for none, with focus and without', (
      tester,
    ) async {
      for (final preset in _specs.keys) {
        await pumpKit(tester, _list(all()), preset: preset);
        await _expectAtRest(tester, '${preset.name}, no focus');
        await press(tester, 'D');
        expectFocus('chevron');
        await _expectAtRest(tester, '${preset.name}, a focused row');
        await press(tester, 'D D');
        expectFocus('toggle');
        await _expectAtRest(tester, '${preset.name}, a focused toggle');
      }
    });

    testWidgets('a focus move on a TV is drawn in one', (tester) async {
      await pumpKit(tester, _list(all()), preset: FormFactorPreset.tv);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('chevron');
      for (final next in ['external', 'toggle']) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expectFocus(next);
        expect(
          tester.binding.hasScheduledFrame,
          isFalse,
          reason: 'after the one frame that moves focus to $next',
        );
      }
    });
  });

  kitGolden('nf_row', () => const _RowSheet(), presets: _specs.keys.toList());
  kitGolden(
    'nf_row_swatch',
    () => const _SwatchSheet(),
    presets: _specs.keys.toList(),
  );
}

/// The swatches' sheet: black, white and a colour, each on the dark card, the
/// colour that can't be chosen, and white on the row that has the focus, which
/// is white on a TV.
class _SwatchSheet extends StatefulWidget {
  const _SwatchSheet();

  @override
  State<_SwatchSheet> createState() => _SwatchSheetState();
}

class _SwatchSheetState extends State<_SwatchSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      InputModalityScope.revealFocus(context);
      stopNode('focused')!.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: SizedBox(
      width: _width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: context.nf.sizes.rowsApart,
        children: [
          for (final (index, (stop, name, colour)) in const [
            ('black', 'Black', Color(0xFF000000)),
            ('white', 'White', Color(0xFFFFFFFF)),
            ('off', 'Yellow', Color(0xFFFFEB3B)),
            ('focused', 'White', Color(0xFFFFFFFF)),
          ].indexed)
            NfRow(
              title: 'Text colour',
              line: name,
              icon: NfIcons.settings,
              swatch: colour,
              place: _places(4)[index],
              enabled: stop != 'off',
              onTap: () {},
              stopId: stop,
            ),
        ],
      ),
    ),
  );
}

/// The golden's sheet: a caption over each of two groups, a danger row alone and
/// a note, in one column on a phone and in two elsewhere, as far apart as a page
/// lays them.
///
/// - Every kind of row: one that opens a page, one that leaves the app, a busy
///   one, a toggle that is on and one that is off, a fact, and a danger one;
///   with a tile and without, with a line and without.
/// - Every place of a group's card.
/// - Every state: the first row has focus, a mouse of the sheet's own is over
///   the toggle that is off, a finger is down on the row that leaves the app,
///   and two rows are disabled. On a TV the mouse shows a second white row, with
///   the switch on it.
///
/// The sheet puts its rows in their states after its first frame, as
/// `nf_interactive_test.dart` does, and lets its pointers go when the test ends.
class _RowSheet extends StatefulWidget {
  const _RowSheet();

  @override
  State<_RowSheet> createState() => _RowSheetState();
}

class _RowSheetState extends State<_RowSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _drive());
  }

  void _drive() {
    if (!mounted) return;
    Offset over(String stop) => stopNode(stop)!.rect.center;
    final pointers = GestureBinding.instance;
    final finger = TestPointer(901);
    final mouse = TestPointer(903, PointerDeviceKind.mouse, 903);
    // The finger first: a pointer that goes down hides focus, and the key below
    // shows it again.
    pointers
      ..handlePointerEvent(finger.down(over('external')))
      ..handlePointerEvent(mouse.addPointer(location: over('off')))
      ..handlePointerEvent(mouse.hover(over('off')));
    addTearDown(
      () => pointers
        ..handlePointerEvent(finger.cancel())
        ..handlePointerEvent(mouse.removePointer()),
    );
    // A game controller's Y steers, so it shows focus, and it moves nothing.
    const at = Duration.zero;
    HardwareKeyboard.instance
      ..handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.gameButtonY,
          logicalKey: LogicalKeyboardKey.gameButtonY,
          timeStamp: at,
        ),
      )
      ..handleKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.gameButtonY,
          logicalKey: LogicalKeyboardKey.gameButtonY,
          timeStamp: at,
        ),
      );
    stopNode('page')!.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final sizes = context.nf.sizes;
    final groups = SizedBox(height: sizes.groupsApart);
    Widget group(String caption, List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfRowCaption(caption),
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) SizedBox(height: sizes.rowsApart),
          row,
        ],
      ],
    );
    final settings = group('Appearance', [
      NfRow(
        title: 'Language',
        line: 'English',
        icon: NfIcons.globe,
        end: NfRowEnd.chevron,
        place: NfRowPlace.first,
        onTap: () {},
        stopId: 'page',
      ),
      NfRow.toggle(
        title: 'Full screen',
        line: 'Enabled',
        lineIsState: true,
        icon: NfIcons.monitor,
        value: true,
        place: NfRowPlace.middle,
        onChanged: (_) {},
        stopId: 'on',
      ),
      NfRow.toggle(
        title: 'Titles over posters',
        line: 'Disabled',
        lineIsState: true,
        icon: NfIcons.poster,
        value: false,
        place: NfRowPlace.middle,
        onChanged: (_) {},
        stopId: 'off',
      ),
      NfRow.toggle(
        title: 'Hardware decoding',
        line: 'This device has none',
        icon: NfIcons.film,
        value: true,
        enabled: false,
        place: NfRowPlace.last,
        onChanged: (_) {},
      ),
    ]);
    final about = [
      group('About', [
        const NfRow.fact(
          title: 'Version',
          value: '3.0.0',
          icon: NfIcons.info,
          place: NfRowPlace.first,
        ),
        NfRow(
          title: 'Community',
          icon: NfIcons.chat,
          end: NfRowEnd.external,
          place: NfRowPlace.middle,
          onTap: () {},
          stopId: 'external',
        ),
        NfRow(
          title: 'Clear the cache',
          line: 'Clearing',
          icon: NfIcons.storage,
          end: NfRowEnd.busy,
          place: NfRowPlace.middle,
          onTap: () {},
        ),
        NfRow(
          title: 'Licences',
          end: NfRowEnd.chevron,
          enabled: false,
          place: NfRowPlace.last,
          onTap: () {},
        ),
      ]),
      groups,
      NfRow(
        title: 'Reset the app',
        line: 'Everything you set goes back to how it was',
        icon: NfIcons.trash,
        danger: true,
        onTap: () {},
      ),
      groups,
      const NfInfoNote(
        'Some of these take effect the next time the app starts.',
      ),
    ];
    Widget column(List<Widget> children) => SizedBox(
      width: _width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: context.nf.device == DeviceClass.phone
          ? column([settings, groups, ...about])
          : Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 24,
              children: [
                column([settings]),
                column(about),
              ],
            ),
    );
  }
}
