// Plan 4A (Task 4A-2a; contract 1): the chips a list of links is narrowed
// with. They are one row, whatever the width, which scrolls to the chip that
// has focus; the caller says which are on, and hears which was pressed.
import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show InitialFocus, NfButton, NfChip;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press, stopNode;
import 'package:skystream/common/sources/source_filter_strip.dart';

import '../../support/app_golden.dart';

/// A strip in a narrow box, whose filters a test changes as the panel does.
/// Focus starts on the first.
class _Host extends StatefulWidget {
  const _Host({super.key, required this.names, this.below});

  final List<String> names;

  /// What the strip stands over, in one scroller with it.
  final Widget? below;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late List<String> names = widget.names;
  final Set<String> on = {};
  final List<String> pressed = [];

  /// How often this was built, and by which build's callback each press was
  /// heard.
  int builds = 0;
  final List<int> heardBy = [];

  void show(List<String> next) => setState(() => names = next);

  /// Another link came in, and nothing about the chips changed.
  void again() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final build = ++builds;
    final strip = SourceFilterStrip(
      id: 'links',
      filters: [
        for (final name in names)
          SourceFilter(
            name: name,
            label: 'Chip $name',
            selected: on.contains(name),
          ),
      ],
      onToggle: (filter) => setState(() {
        heardBy.add(build);
        pressed.add(filter.name);
        if (!on.remove(filter.name)) on.add(filter.name);
      }),
    );
    final below = widget.below;
    return Center(
      child: SizedBox(
        width: 320,
        child: InitialFocus(
          stopId: 'links.${widget.names.firstOrNull}',
          child: below == null
              ? strip
              : SingleChildScrollView(child: Column(children: [strip, below])),
        ),
      ),
    );
  }
}

const _names = ['4k', '1080p', '720p', 'direct', 'torrent', 'app'];

/// In a page from right to left its text stands in a direction of its own.
Finder _chip(String name) => find.ancestor(
  of: find.textContaining('Chip $name'),
  matching: find.byType(NfChip),
);

Rect _strip(WidgetTester tester) =>
    tester.getRect(find.byType(SourceFilterStrip));

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a press tells which chip it was, and the caller says which are '
      'on: several at once, and off again', (tester) async {
    final host = GlobalKey<_HostState>();
    await pumpAppScreen(tester, _Host(key: host, names: _names));
    await tester.tap(_chip('4k'));
    await tester.pump();
    await tester.tap(_chip('1080p'));
    await tester.pump();
    bool on(String name) => tester.widget<NfChip>(_chip(name)).selected;
    expect([on('4k'), on('1080p'), on('720p')], [true, true, false]);
    await tester.tap(_chip('4k'));
    await tester.pump();
    expect([on('4k'), on('1080p')], [false, true]);
    expect(host.currentState!.pressed, ['4k', '1080p', '4k']);
  });

  testWidgets('it is one row whatever its width, and each arrow brings the '
      'next chip whole into it, both ways, in right-to-left too', (
    tester,
  ) async {
    for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        final why = '${preset.name}, $locale';
        await pumpAppScreen(
          tester,
          _Host(key: UniqueKey(), names: _names),
          preset: preset,
          locale: locale,
        );
        await tester.pump();
        // On a desktop nothing has the focus until a key asks for it.
        if (preset == FormFactorPreset.desktop) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
        }
        expect(
          {for (final name in _names) tester.getRect(_chip(name)).center.dy},
          hasLength(1),
          reason: why,
        );
        final strip = _strip(tester);
        expect(
          strip.contains(tester.getRect(_chip('app')).center),
          isFalse,
          reason: '$why: the last chip starts out of sight',
        );
        final ltr = locale.languageCode == 'en';
        for (final name in _names) {
          expectFocus('links.$name');
          final chip = tester.getRect(_chip(name));
          expect(
            chip.left >= strip.left - 0.01 && chip.right <= strip.right + 0.01,
            isTrue,
            reason: '$why: $name at $chip in $strip',
          );
          await press(tester, ltr ? 'R' : 'L');
          await tester.pumpAndSettle();
        }
        // The end holds the focus, and the way back is the same.
        expectFocus('links.app');
        await press(tester, ltr ? 'L L L L L' : 'R R R R R');
        await tester.pumpAndSettle();
        expectFocus('links.4k');
        expect(
          strip.contains(tester.getRect(_chip('4k')).center),
          isTrue,
          reason: why,
        );
      }
    }
  });

  testWidgets('chips come and go while a list fills: the focus stays on its '
      'chip, and passes to its neighbour when that goes', (tester) async {
    final host = GlobalKey<_HostState>();
    await pumpAppScreen(
      tester,
      _Host(key: host, names: const ['1080p', 'direct', 'app']),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    await press(tester, 'R');
    expectFocus('links.direct');

    // A better tier arrives before it, and a kind after it.
    host.currentState!.show(['4k', '1080p', 'direct', 'torrent', 'app']);
    await tester.pump();
    await tester.pump();
    expectFocus('links.direct');
    await press(tester, 'L');
    expectFocus('links.1080p');
    await press(tester, 'R R');
    expectFocus('links.torrent');

    // It goes: the next takes over, and with none after it the one before.
    host.currentState!.show(['4k', '1080p', 'direct', 'app']);
    await tester.pump();
    await tester.pump();
    expectFocus('links.app');
    host.currentState!.show(['4k', '1080p', 'direct']);
    await tester.pump();
    await tester.pump();
    expectFocus('links.direct');
  });

  testWidgets('with no filter it takes no room and has no stop', (
    tester,
  ) async {
    await pumpAppScreen(tester, const _Host(names: []));
    expect(tester.getSize(find.byType(SourceFilterStrip)).height, 0);
    expect(focusedStopId(), isNull);
  });

  testWidgets('a screen reader hears a button that is on or off', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpAppScreen(tester, _Host(key: UniqueKey(), names: _names));
      await tester.tap(_chip('4k'));
      await tester.pump();
      for (final (name, selected) in [
        ('4k', Tristate.isTrue),
        ('1080p', Tristate.isFalse),
      ]) {
        final node = tester.getSemantics(find.text('Chip $name'));
        expect(node.label, 'Chip $name');
        expect(node.flagsCollection.isButton, isTrue, reason: name);
        expect(node.flagsCollection.isSelected, selected, reason: name);
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a mouse\'s wheel over the row moves it, both ways and in '
      'right-to-left too, and past its end moves what is round it', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final why = '$locale';
      await pumpAppScreen(
        tester,
        _Host(
          key: UniqueKey(),
          names: _names,
          below: const SizedBox(height: 3000),
        ),
        preset: FormFactorPreset.desktop,
        locale: locale,
      );
      await tester.pump();
      final strip = _strip(tester);
      Future<void> turn(double by) async {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: _strip(tester).centerLeft + const Offset(20, 0),
            scrollDelta: Offset(0, by),
          ),
        );
        await tester.pump();
      }

      bool shown(String name) =>
          strip.contains(tester.getRect(_chip(name)).center);
      expect((shown('4k'), shown('app')), (true, false), reason: why);
      await turn(2000);
      expect((shown('4k'), shown('app')), (false, true), reason: why);
      expect(_strip(tester).top, strip.top, reason: '$why: the page stays');
      // A little, so that the pointer stays over the row.
      await turn(10);
      expect(_strip(tester).top, strip.top - 10, reason: '$why: at its end');
      await turn(-2000);
      expect((shown('4k'), shown('app')), (true, false), reason: why);
      expect(_strip(tester).top, strip.top - 10, reason: '$why: the way back');
      // With Shift the wheel is Flutter's: one way or the other it goes to an
      // end, and it stays there.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      for (final by in const [2000.0, -2000.0]) {
        await turn(by);
        final at = tester.getRect(_chip('4k'));
        await turn(by);
        await turn(by);
        expect(tester.getRect(_chip('4k')), at, reason: '$why: Shift, $by');
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }
  });

  testWidgets('a click with a mouse that isn\'t held still is a press', (
    tester,
  ) async {
    final host = GlobalKey<_HostState>();
    await pumpAppScreen(
      tester,
      _Host(key: host, names: _names),
      preset: FormFactorPreset.desktop,
    );
    final click = await tester.startGesture(
      tester.getCenter(_chip('4k')),
      kind: PointerDeviceKind.mouse,
    );
    await click.moveBy(const Offset(4, 0));
    await click.up();
    await tester.pump();
    expect(host.currentState!.pressed, ['4k']);
  });

  testWidgets('a parent that builds again builds no chip again, and a press '
      'reaches the callback it gave last', (tester) async {
    final host = GlobalKey<_HostState>();
    await pumpAppScreen(tester, _Host(key: host, names: _names));
    NfChip first() => tester.widget<NfChip>(_chip('4k'));
    final before = first();
    final builds = host.currentState!.builds;
    host.currentState!.again();
    await tester.pump();
    expect(first(), same(before));
    await tester.tap(_chip('4k'));
    await tester.pump();
    expect(host.currentState!.pressed, ['4k']);
    expect(host.currentState!.heardBy, [builds + 1]);
    expect(first(), isNot(same(before)));
    expect(first().selected, isTrue);
  });

  test('filters are equal by value', () {
    // Two objects: a constant would be the same one.
    SourceFilter filter(String name, {bool selected = false}) =>
        SourceFilter(name: name, label: name, selected: selected);
    expect(filter('4k'), filter('4k'));
    expect(filter('4k').hashCode, filter('4k').hashCode);
    expect(filter('4k'), isNot(filter('4k', selected: true)));
    expect(filter('4k'), isNot(filter('2k')));
    expect(
      filter('4k'),
      isNot(const SourceFilter(name: '4k', label: 'Another')),
    );
  });

  testWidgets('one of which one is always on: it is in view at once, and the '
      'focus comes to it from outside', (tester) async {
    var on = '9';
    await pumpAppScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Center(
          child: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SourceFilterStrip(
                  id: 'links',
                  single: true,
                  filters: [
                    for (var i = 1; i <= 12; i++)
                      SourceFilter(
                        name: '$i',
                        label: 'Chip $i',
                        selected: '$i' == on,
                      ),
                  ],
                  onToggle: (filter) => setState(() => on = filter.name),
                ),
                NfButton(label: 'Below', stopId: 'below', onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    final strip = _strip(tester), chip = tester.getRect(_chip('9'));
    expect(chip.left, greaterThan(strip.left));
    expect(chip.right, lessThan(strip.right));

    stopNode('below')!.requestFocus();
    await press(tester, 'U');
    expectFocus('links.9');
    await press(tester, 'R');
    expectFocus('links.10');
    expect(on, '9', reason: 'only a press changes it');
    await press(tester, 'O');
    expect(on, '10');
    await press(tester, 'R R D U');
    expectFocus('links.10');
  });
}
