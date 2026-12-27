// The rows of the options panel: what a press asks for, what stands over them,
// and the row whose value goes up and down.
import 'dart:ui' show SemanticsAction;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfEmptyState,
        NfIconButton,
        NfIcons,
        NfInteractive,
        NfSpinner,
        NfStepperRow;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, hold, press, stopNode;
import 'package:skystream/features/player/presentation/screen/panel/panel_rows.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts, pumpAppScreen;
import '../support/effect_layers.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phoneLandscape;
const _desktop = FormFactorPreset.desktop;

/// A list in a panel's room, without the panel.
class _Stage implements PanelHost {
  _Stage(PanelContent<String> content) : content = ValueNotifier(content) {
    addTearDown(this.content.dispose);
  }

  final ValueNotifier<PanelContent<String>> content;
  final List<String> asked = [];
  final List<(PanelStep, bool)> steps = [];

  @override
  DeviceClass device = DeviceClass.tv;

  @override
  EdgeInsets get padding => const EdgeInsets.all(8);

  @override
  EdgeInsets get chips => EdgeInsets.zero;

  @override
  bool Function()? stepBack;

  Future<void> pump(
    WidgetTester tester,
    FormFactorPreset preset, {
    Locale? locale,
    double height = 390,
    double textScale = 1,
  }) {
    device = preset.device;
    return pumpAppScreen(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          height: height,
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: ValueListenableBuilder(
              valueListenable: content,
              builder: (context, content, _) => PanelRows<String>(
                panel: this,
                id: 'test',
                content: content,
                onPress: asked.add,
                onStep: (row, step, {required held}) {
                  steps.add((step, held));
                  change?.call(step);
                },
              ),
            ),
          ),
        ),
      ),
      preset: preset,
      locale: locale,
    );
  }

  void Function(PanelStep step)? change;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _stop(String row) => 'player.panel.test.$row';

Future<void> _focus(WidgetTester tester, String row) async {
  stopNode(_stop(row))!.requestFocus();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// The row with the text [name], where it can be pressed.
Finder _row(String name) => find
    .ancestor(of: find.text(name), matching: find.byType(NfInteractive))
    .hitTestable();

Finder _button(IconData icon) => find.widgetWithIcon(NfIconButton, icon);

PanelOption<String> _option(
  String id, {
  bool? chosen,
  bool busy = false,
  String? line,
}) => PanelOption(
  id: id,
  does: 'ask $id',
  title: id,
  chosen: chosen,
  busy: busy,
  line: line,
);

PanelStepper<String> _delay({
  String? less = '−50 ms',
  String? more = '+50 ms',
  bool canReset = false,
  String? does = 'open',
}) => PanelStepper(
  id: 'delay',
  does: does,
  title: 'Audio delay',
  value: '0 ms',
  less: less,
  more: more,
  widest: const ['−10000 ms'],
  canReset: canReset,
);

PanelContent<String> _only(PanelRow<String> row) => PanelContent([
  PanelSection(rows: [_option('first'), row, _option('last')]),
]);

void main() {
  // What fits in a row hangs on them.
  setUpAll(loadAppTestFonts);

  testWidgets('A press asks for what the row does', (tester) async {
    final stage = _Stage(
      PanelContent([
        PanelSection(
          rows: [
            _option('a'),
            _option('b', busy: true),
            const PanelOption(id: 'c', does: null, title: 'c'),
          ],
        ),
      ]),
    );
    await stage.pump(tester, _tv);
    await _focus(tester, 'a');
    await press(tester, 'O D O');
    expectFocus(_stop('b'));
    expect(stage.asked, ['ask a'], reason: 'a busy one waits');
    await press(tester, 'D O');
    expectFocus(_stop('c'));
    expect(stage.asked, ['ask a'], reason: 'nothing to ask for');
    expect(find.byType(NfSpinner), findsOneWidget);
  });

  testWidgets('A click takes the focus along where the list has it, and a '
      'finger brings none in', (tester) async {
    final stage = _Stage(
      PanelContent([
        PanelSection(rows: [_option('a'), _option('b'), _option('c')]),
      ]),
    );
    await stage.pump(tester, _desktop);
    await tester.tap(_row('c'), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(focusedStopId(), isNull);
    await _focus(tester, 'a');
    await tester.tap(_row('b'), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expectFocus(_stop('b'));
    expect(stage.asked, ['ask c', 'ask b']);
  });

  testWidgets('It opens on the chosen row, in the first frame', (tester) async {
    final stage = _Stage(
      PanelContent([
        PanelSection(
          caption: 'Tracks',
          rows: [for (var i = 0; i < 80; i++) _option('$i', chosen: i == 50)],
        ),
      ]),
    );
    await stage.pump(tester, _phone);
    expect(_row('50'), findsOneWidget);
    expect(find.byIcon(NfIcons.check), findsOneWidget);
    expect(find.text('Tracks'), findsNothing);
  });

  testWidgets('What stands over a row comes and goes with nothing moving', (
    tester,
  ) async {
    PanelContent<String> of({required bool note}) => PanelContent([
      PanelSection(
        caption: 'Tracks',
        notes: [if (note) const PanelNote('Not in your language')],
        rows: [for (var i = 0; i < 30; i++) _option('$i')],
      ),
      PanelSection(caption: 'More', rows: [_option('z')]),
    ]);
    final stage = _Stage(of(note: false));
    await stage.pump(tester, _tv);
    await _focus(tester, '0');
    await press(tester, 'D D D');
    await tester.pumpAndSettle();
    final at = tester.getRect(find.text('3'));
    stage.content.value = of(note: true);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('3')), at);
    expectFocus(_stop('3'));
    await press(tester, 'U U U');
    await tester.pumpAndSettle();
    expect(find.text('Tracks').hitTestable(), findsOneWidget);
    expect(find.text('Not in your language').hitTestable(), findsOneWidget);
  });

  testWidgets('Without rows it says why, and Retry is a row under that', (
    tester,
  ) async {
    final stage = _Stage(
      const PanelContent([PanelSection(blank: PanelBlank.reading())]),
    );
    await stage.pump(tester, _tv);
    expect(find.byType(NfSpinner), findsOneWidget);
    stage.content.value = const PanelContent([
      PanelSection(blank: PanelBlank.empty('No tracks', icon: NfIcons.info)),
    ]);
    await tester.pump();
    expect(find.byType(NfEmptyState), findsOneWidget);
    expect(find.text('No tracks'), findsOneWidget);
    stage.content.value = PanelContent([
      PanelSection(
        blank: const PanelBlank.failed('Could not be read'),
        rows: [_option('Retry')],
      ),
    ]);
    await tester.pump();
    expect(find.text('Could not be read'), findsOneWidget);
    await _focus(tester, 'Retry');
    await press(tester, 'O');
    expect(stage.asked, ['ask Retry']);
  });

  testWidgets('While it is being read it turns a small sign, and fades nothing '
      'over the film', (tester) async {
    final stage = _Stage(
      const PanelContent([PanelSection(blank: PanelBlank.reading())]),
    );
    await stage.pump(tester, _tv);
    expect(find.byType(NfSpinner), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      for (final layer in effectLayers(
        tester,
        find.byType(PanelRows<String>),
      )) {
        expect(layer.width * layer.height, lessThan(.4 * 960 * 540));
      }
    }
  });

  testWidgets('The same said again draws no row again', (tester) async {
    PanelContent<String> of(String line) => PanelContent([
      PanelSection(
        rows: [
          _option('a', line: line),
          _option('b'),
        ],
      ),
    ]);
    final stage = _Stage(of('one'));
    await stage.pump(tester, _phone);
    final a = tester.widget(find.text('a')), b = tester.widget(find.text('b'));
    stage.content.value = of('one');
    await tester.pump();
    expect(tester.widget(find.text('a')), same(a));
    stage.content.value = of('two');
    await tester.pump();
    expect(find.text('two'), findsOneWidget);
    expect(tester.widget(find.text('b')), same(b));
  });

  testWidgets('A screen reader hears a row as one button', (tester) async {
    final handle = tester.ensureSemantics();
    final stage = _Stage(
      PanelContent([
        PanelSection(
          rows: [
            const PanelOption(
              id: 'a',
              does: 'a',
              title: 'English',
              line: 'AAC',
              chosen: true,
              tags: [PanelTag('5.1')],
            ),
            _delay(),
          ],
        ),
      ]),
    );
    await stage.pump(tester, _phone);
    expect(
      tester.getSemantics(find.text('English')),
      isSemantics(
        label: 'English, AAC, 5.1',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Audio delay')),
      isSemantics(
        label: 'Audio delay',
        value: '0 ms',
        increasedValue: '+50 ms',
        decreasedValue: '−50 ms',
        isSlider: true,
      ),
    );
    handle.dispose();
  });

  group('A value that goes up and down', () {
    testWidgets('is the kit’s row on a TV: ← and → step, OK opens', (
      tester,
    ) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _tv);
      expect(find.byType(NfStepperRow), findsOneWidget);
      await _focus(tester, 'first');
      await press(tester, 'D');
      expectFocus(_stop('delay'));
      await press(tester, 'R L O');
      expect(stage.steps, [(PanelStep.more, false), (PanelStep.less, false)]);
      expect(stage.asked, ['open']);
      await press(tester, 'D');
      expectFocus(_stop('last'));
    });

    testWidgets('steps by a keyboard elsewhere, and in Arabic mirrored', (
      tester,
    ) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _desktop);
      await _focus(tester, 'delay');
      await press(tester, 'R');
      await hold(tester, 'L', repeats: 2);
      expect(stage.steps, [
        (PanelStep.more, false),
        (PanelStep.less, false),
        (PanelStep.less, true),
        (PanelStep.less, true),
      ]);
      expectFocus(_stop('delay'));

      stage.steps.clear();
      await stage.pump(tester, _desktop, locale: const Locale('ar'));
      await _focus(tester, 'delay');
      await press(tester, 'R');
      expect(stage.steps, [(PanelStep.less, false)]);
    });

    testWidgets('at its end an arrow is used up, and − is off', (tester) async {
      final stage = _Stage(_only(_delay(less: null)));
      await stage.pump(tester, _desktop);
      await _focus(tester, 'delay');
      await press(tester, 'L');
      expect(stage.steps, isEmpty);
      expectFocus(_stop('delay'));
      await tester.tap(_button(NfIcons.dash));
      expect(stage.steps, isEmpty);
    });

    testWidgets('has − and + for a finger, each large enough', (tester) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      await tester.tap(_button(NfIcons.add));
      await tester.tap(_button(NfIcons.dash));
      expect(stage.steps, [(PanelStep.more, false), (PanelStep.less, false)]);
      expect(stage.asked, isEmpty, reason: 'the row itself was not pressed');
      final less = tester.getCenter(_button(NfIcons.dash));
      final more = tester.getCenter(_button(NfIcons.add));
      expect(more.dx - less.dx, greaterThanOrEqualTo(48));
      // The whole of 48 dp counts.
      await tester.tapAt(more + const Offset(22, 22));
      expect(stage.steps, hasLength(3));
    });

    testWidgets('is stepped by a screen reader too, which is told what its '
        'buttons do and offered nothing past an end', (tester) async {
      final handle = tester.ensureSemantics();
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      final row = find.semantics.byLabel('Audio delay');
      tester.semantics.increase(row);
      tester.semantics.decrease(row);
      expect(stage.steps, [(PanelStep.more, false), (PanelStep.less, false)]);
      stage.steps.clear();
      for (final name in ['Increase', 'Decrease']) {
        final button = find.semantics.byLabel(name);
        expect(button.evaluate().single.flagsCollection.isButton, isTrue);
        tester.semantics.tap(button);
        await tester.pump();
      }
      expect(stage.steps, [(PanelStep.more, false), (PanelStep.less, false)]);

      stage.content.value = _only(_delay(more: null));
      await tester.pump();
      final data = row.evaluate().single.getSemanticsData();
      expect(data.hasAction(SemanticsAction.decrease), isTrue);
      expect(data.hasAction(SemanticsAction.increase), isFalse);
      handle.dispose();
    });

    testWidgets('goes on while a finger stays, and stops at the end', (
      tester,
    ) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      final finger = await tester.startGesture(
        tester.getCenter(_button(NfIcons.add)),
      );
      await tester.pump(const Duration(milliseconds: 390));
      expect(stage.steps, isEmpty);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(stage.steps, List.filled(3, (PanelStep.more, true)));
      stage.content.value = _only(_delay(more: null));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(stage.steps, hasLength(3));
      await finger.up();
      await tester.pump();
      expect(stage.steps, hasLength(3), reason: 'the end of it is no tap');
    });

    testWidgets('a held + keeps its name to itself', (tester) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      final finger = await tester.startGesture(
        tester.getCenter(_button(NfIcons.add)),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Increase'), findsNothing);
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('Increase'), findsNothing);
    });

    testWidgets('a value in long words stands under the title, and a step '
        'moves nothing', (tester) async {
      const long = 'Central European (Windows-1250)';
      PanelStepper<String> encoding(String value) => PanelStepper(
        id: 'encoding',
        title: 'Encoding of the text',
        value: value,
        less: 'Auto',
        more: long,
        widest: const ['Auto', long],
        canReset: true,
      );
      for (final (preset, scale) in [
        (_phone, 1.0),
        (_phone, 2.0),
        (_desktop, 1.0),
      ]) {
        final stage = _Stage(_only(encoding('Auto')));
        await stage.pump(tester, preset, textScale: scale);
        expect(tester.takeException(), isNull);
        final less = tester.getCenter(_button(NfIcons.dash));
        final title = tester.getRect(find.text('Encoding of the text'));
        // As far under it as a row's line is.
        expect(tester.getRect(find.text('Auto').last).top, title.bottom + 2);
        stage.content.value = _only(encoding(long));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(tester.getCenter(_button(NfIcons.dash)), less);
        expect(tester.getRect(find.text('Encoding of the text')), title);
        expect(tester.getRect(find.text(long).last).left, title.left);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a word of the title that has no room beside a value is not '
        'broken: the value stands under it', (tester) async {
      const title = 'Transparency';
      final stage = _Stage(
        _only(
          const PanelStepper(
            id: 'opacity',
            title: title,
            value: '50 %',
            less: '45 %',
            more: '55 %',
            widest: ['100 %'],
          ),
        ),
      );
      await stage.pump(tester, _phone, textScale: 2);
      final name = tester.getRect(find.text(title));
      expect(tester.getRect(find.text('50 %')).top, name.bottom + 2);
      expect(
        name.right,
        lessThanOrEqualTo(tester.getRect(_button(NfIcons.dash)).left),
      );
    });

    testWidgets('the buttons of short values stand under each other', (
      tester,
    ) async {
      PanelStepper<String> row(String id, String value) => PanelStepper(
        id: id,
        title: id,
        value: value,
        less: 'less',
        more: 'more',
        widest: [value],
      );
      final stage = _Stage(
        PanelContent([
          PanelSection(rows: [row('size', '22'), row('colour', 'White')]),
        ]),
      );
      for (final scale in [1.0, 1.3]) {
        await stage.pump(tester, _phone, textScale: scale);
        final less = _button(NfIcons.dash);
        expect(less, findsNWidgets(2));
        expect(
          tester.getCenter(less.first).dx,
          tester.getCenter(less.last).dx,
          reason: 'at $scale',
        );
      }
    });

    testWidgets('a number stands between − and +', (tester) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      final value = tester.getCenter(find.text(_delay().value).last);
      expect(value.dx, greaterThan(tester.getCenter(_button(NfIcons.dash)).dx));
      expect(value.dx, lessThan(tester.getCenter(_button(NfIcons.add)).dx));
    });

    testWidgets('stops as the finger scrolls away', (tester) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      final finger = await tester.startGesture(
        tester.getCenter(_button(NfIcons.add)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await finger.moveBy(const Offset(0, 40));
      await tester.pump(const Duration(seconds: 1));
      expect(stage.steps, isEmpty);
      await finger.up();
    });

    testWidgets('goes on only by the left button', (tester) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _desktop);
      final right = await tester.startGesture(
        tester.getCenter(_button(NfIcons.add)),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pump(const Duration(seconds: 1));
      await right.moveBy(const Offset(0, 4));
      await right.up();
      await tester.pump();
      expect(stage.steps, isEmpty);
    });

    testWidgets('a hold that the system ends leaves the next press alone', (
      tester,
    ) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      final finger = await tester.startGesture(
        tester.getCenter(_button(NfIcons.add)),
      );
      await tester.pump(const Duration(milliseconds: 450));
      expect(stage.steps, [(PanelStep.more, true)]);
      await finger.cancel();
      await tester.pump();
      // A screen reader's press has no finger before it.
      tester.widget<NfIconButton>(_button(NfIcons.add)).onPressed!();
      expect(stage.steps.last, (PanelStep.more, false));
    });

    testWidgets('out of sight an arrow brings the row back and steps nothing', (
      tester,
    ) async {
      for (final far in [300.0, 4000.0]) {
        final stage = _Stage(
          PanelContent([
            PanelSection(
              rows: [_delay(), for (var i = 0; i < 80; i++) _option('$i')],
            ),
          ]),
        );
        await stage.pump(tester, _desktop);
        await _focus(tester, 'delay');
        final mouse = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
        await tester.sendEventToBinding(mouse.scroll(Offset(0, far)));
        await tester.pumpAndSettle();
        expect(_button(NfIcons.add).hitTestable(), findsNothing);
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(stage.steps, isEmpty, reason: 'scrolled by $far');
        expect(
          _button(NfIcons.add).hitTestable(),
          findsOneWidget,
          reason: 'scrolled by $far',
        );
        await press(tester, 'R');
        expect(stage.steps, [(PanelStep.more, false)]);
      }
    });

    testWidgets('has a way back while there is one, and nothing moves by it', (
      tester,
    ) async {
      final stage = _Stage(_only(_delay()));
      await stage.pump(tester, _phone);
      expect(_button(NfIcons.reset).hitTestable(), findsNothing);
      final less = tester.getCenter(_button(NfIcons.dash));
      stage.content.value = _only(_delay(canReset: true));
      await tester.pump();
      expect(tester.getCenter(_button(NfIcons.dash)), less);
      await tester.tap(_button(NfIcons.reset));
      expect(stage.steps, [(PanelStep.reset, false)]);
    });

    testWidgets('gives the focus on when it goes', (tester) async {
      for (final preset in [_tv, _desktop]) {
        final stage = _Stage(_only(_delay()));
        await stage.pump(tester, preset);
        await _focus(tester, 'delay');
        await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
        stage.content.value = PanelContent([
          PanelSection(rows: [_option('first'), _option('last')]),
        ]);
        await tester.pumpAndSettle();
        expectFocus(_stop('last'));
      }
    });
  });
}
