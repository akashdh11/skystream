import 'package:flutter/semantics.dart' show SemanticsAction, SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';

// Plan 7C, the walk with TalkBack on a TV: the reader takes the arrows for
// itself, so the page hears no key. What it comes to takes the focus, and the
// page scrolls along; else all below the screen is out of reach.

/// What Android tells the control the reader has come to.
void _readerComesTo(WidgetTester tester, String label) {
  final node = tester.getSemantics(find.bySemanticsLabel(label).first);
  expect(_hears(node), isTrue, reason: label);
  node.owner!.performAction(node.id, SemanticsAction.didGainAccessibilityFocus);
}

bool _hears(SemanticsNode node) => node.getSemanticsData().hasAction(
  SemanticsAction.didGainAccessibilityFocus,
);

Widget _button(String name, {VoidCallback? onPressed, bool first = false}) =>
    NfButton(
      label: name,
      stopId: name,
      autofocus: first,
      onPressed: onPressed ?? () {},
    );

void main() {
  testWidgets('on a TV the page goes along with the reader, row by row, to its '
      'end', (tester) async {
    final handle = tester.ensureSemantics();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pumpKit(
      tester,
      SingleChildScrollView(
        controller: scroll,
        child: Column(
          children: [
            for (var row = 0; row < 12; row++)
              SizedBox(
                height: 300,
                child: _button('row $row', first: row == 0),
              ),
          ],
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    expect(focusedStopId(), 'row 0');
    for (var row = 1; row < 12; row++) {
      _readerComesTo(tester, 'row $row');
      // The page is there with the next frame: it jumps, and no time passes.
      await tester.pump();
      await tester.pump();
      final reached = scroll.offset;
      await tester.pumpAndSettle();
      expect(scroll.offset, reached, reason: 'row $row: a jump');
      expect(focusedStopId(), 'row $row');
      final at = tester.getRect(find.text('row $row'));
      final page = tester.getRect(find.byType(SingleChildScrollView));
      expect(
        page.contains(at.topLeft) && page.contains(at.bottomRight),
        isTrue,
      );
    }
    expect(scroll.offset, greaterThan(0));
    handle.dispose();
  });

  testWidgets('what comes next always shows, up and down: a reader goes to '
      'nothing that is out of sight', (tester) async {
    final handle = tester.ensureSemantics();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    // Three rows fill a screen of 540 dp, so the fourth lies right under it; and
    // a section fills nearly all of one.
    for (final (rows, height, sections) in [(3, 180.0, 5), (2, 250.0, 6)]) {
      final names = [
        for (var row = 0; row < rows * sections; row++) 'row $row',
      ];
      await pumpKit(
        tester,
        SingleChildScrollView(
          child: Column(
            children: [
              for (var section = 0; section < sections; section++)
                Column(
                  children: [
                    for (final name in names.skip(section * rows).take(rows))
                      SizedBox(
                        height: height,
                        child: _button(name, first: name == names.first),
                      ),
                  ],
                ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      bool shows(String name) => !tester
          .getSemantics(find.bySemanticsLabel(name))
          .getSemanticsData()
          .flagsCollection
          .isHidden;
      for (var row = 1; row < names.length; row++) {
        expect(shows(names[row]), isTrue, reason: 'down to ${names[row]}');
        _readerComesTo(tester, names[row]);
        await tester.pumpAndSettle();
      }
      for (var row = names.length - 2; row >= 0; row--) {
        expect(shows(names[row]), isTrue, reason: 'up to ${names[row]}');
        _readerComesTo(tester, names[row]);
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
    }
    handle.dispose();
  });

  testWidgets("an arrow the app sees is no reader's: with another service on, "
      'the page goes as ever', (tester) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final went = <bool, List<double>>{false: [], true: []};
    for (final MapEntry(key: helped, value: offsets) in went.entries) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(accessibleNavigation: helped);
      await pumpKit(
        tester,
        SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              for (var row = 0; row < 12; row++)
                SizedBox(
                  height: 180,
                  child: _button('row $row', first: row == 0),
                ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      for (final key in 'DDDDDDUUU'.split('')) {
        await press(tester, key);
        await tester.pumpAndSettle();
        offsets.add(scroll.offset);
      }
      expect(focusedStopId(), 'row 3');
      await tester.pumpWidget(const SizedBox());
    }
    expect(went[false], contains(greaterThan(0)));
    expect(went[true], went[false]);
  });

  testWidgets('a slider, a text to read and a field to type in take it too', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final text = TextEditingController();
    addTearDown(text.dispose);
    await pumpKit(
      tester,
      Column(
        children: [
          _button('first', first: true),
          NfSlider(
            value: 1,
            min: 0,
            max: 4,
            onChanged: (_) {},
            label: 'Size',
            describe: (value) => '$value',
            stopId: 'slider',
          ),
          NfTextField(controller: text, label: 'Address', stopId: 'field'),
          const SizedBox(
            height: 200,
            child: NfTextPage(
              parts: [NfTextPart('Words to read')],
              label: 'Notes',
              stopId: 'text',
            ),
          ),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    for (final (label, id) in [
      ('Size', 'slider'),
      ('Address', 'field'),
      ('Notes', 'text'),
      ('first', 'first'),
    ]) {
      _readerComesTo(tester, label);
      await tester.pump();
      expect(focusedStopId(), id);
    }
    handle.dispose();
  });

  testWidgets('no keyboard comes for a reader: neither at a field nor at the '
      "one of the system keyboard's page", (tester) async {
    final handle = tester.ensureSemantics();
    final text = TextEditingController(text: 'nimbus');
    addTearDown(text.dispose);
    for (final isDirect in [false, true]) {
      await pumpKit(
        tester,
        Column(
          children: [
            NfTextField(
              controller: text,
              label: 'Address',
              stopId: 'field',
              tvDirectEdit: isDirect,
            ),
            _button('ok', first: true),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expect(focusedStopId(), 'ok');
      final node = tester.getSemantics(find.bySemanticsLabel('Address').first);
      expect(_hears(node), !isDirect);
      if (!isDirect) _readerComesTo(tester, 'Address');
      await tester.pump();
      expect(focusedStopId(), isDirect ? 'ok' : 'field');
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.pumpWidget(const SizedBox());
    }
    handle.dispose();
  });

  testWidgets('it goes on from a control that is no stop', (tester) async {
    final handle = tester.ensureSemantics();
    final bare = FocusNode();
    addTearDown(bare.dispose);
    await pumpKit(
      tester,
      Column(
        children: [
          _button('one', first: true),
          NfButton(label: 'bare', focusNode: bare, onPressed: () {}),
          _button('two'),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    expect(focusedStopId(), 'one');
    _readerComesTo(tester, 'bare');
    await tester.pump();
    expect(bare.hasPrimaryFocus, isTrue);
    _readerComesTo(tester, 'two');
    await tester.pump();
    expect(focusedStopId(), 'two');
    handle.dispose();
  });

  testWidgets('a page whose first stop never comes is not closed to it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpKit(
      tester,
      InitialFocus(
        stopId: 'never',
        child: Column(children: [_button('back'), _button('more')]),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    _readerComesTo(tester, 'back');
    await tester.pump();
    expect(focusedStopId(), isNull, reason: 'where it settled by itself');
    _readerComesTo(tester, 'more');
    await tester.pump();
    expect(focusedStopId(), 'more');
    _readerComesTo(tester, 'back');
    await tester.pump();
    expect(focusedStopId(), 'back');
    handle.dispose();
  });

  testWidgets('off a TV nothing takes the focus: a finger only looks', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
    ]) {
      await pumpKit(
        tester,
        Column(children: [_button('one'), _button('two')]),
        preset: preset,
      );
      final node = tester.getSemantics(find.bySemanticsLabel('two').first);
      expect(_hears(node), isFalse, reason: preset.name);
    }
    handle.dispose();
  });

  testWidgets("where the reader settles as a page opens doesn't take the "
      "page's first focus", (tester) async {
    final handle = tester.ensureSemantics();
    final ready = ValueNotifier(false);
    addTearDown(ready.dispose);
    await pumpKit(
      tester,
      InitialFocus(
        stopId: 'play',
        child: Column(
          children: [
            _button('back'),
            ValueListenableBuilder(
              valueListenable: ready,
              builder: (context, isReady, _) =>
                  isReady ? _button('play') : const SizedBox(),
            ),
          ],
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    _readerComesTo(tester, 'back');
    await tester.pump();
    expect(focusedStopId(), isNull);
    ready.value = true;
    await tester.pump();
    await tester.pump();
    expect(focusedStopId(), 'play');
    handle.dispose();
  });

  testWidgets("a late first stop doesn't pull a person back who has moved on", (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final ready = ValueNotifier(false);
    addTearDown(ready.dispose);
    await pumpKit(
      tester,
      InitialFocus(
        stopId: 'play',
        child: Column(
          children: [
            _button('back', first: true),
            _button('search'),
            ValueListenableBuilder(
              valueListenable: ready,
              builder: (context, isReady, _) =>
                  isReady ? _button('play') : const SizedBox(),
            ),
          ],
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    expect(focusedStopId(), 'back');
    _readerComesTo(tester, 'search');
    await tester.pump();
    ready.value = true;
    await tester.pump();
    await tester.pump();
    expect(focusedStopId(), 'search');
    handle.dispose();
  });
}
