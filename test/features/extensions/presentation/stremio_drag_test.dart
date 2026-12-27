// The person's add-ons on Stremio's page taken to another place by their grips (the
// owner's word of 26 December 2026, point 5): with a finger and with a mouse, also
// in a list that is scrolled, and what is left alone. That a remote, the keys and a
// screen reader move them from the menu and the detail is `stremio_page_test.dart`'s
// and `stremio_addon_detail_test.dart`'s.
import 'dart:async';
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui show Image;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId;
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/extensions.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/settings_frame.dart';
import '../domain/support/hub_shelf.dart' show faultOf;
import '../support/detail_world.dart' show settle;
import '../support/hub_pump.dart';
import '../support/stremio_stage.dart';

const _phone = FormFactorPreset.phonePortrait;
const _tablet = FormFactorPreset.tabletPortrait;
const _desktop = FormFactorPreset.desktop;

/// An add-on whose row is higher than the others: it says why it doesn't answer.
StagedAddon _high(String name) => StagedAddon(
  name,
  checkedAt: DateTime.now().subtract(const Duration(hours: 2)),
  fault: faultOf(CatalogFaultCode.timeout, host: '${name.toLowerCase()}.test'),
);

/// Five, of two heights.
final _five = [
  const StagedAddon('Nimbus'),
  _high('Orbit'),
  const StagedAddon('Quill'),
  _high('Reef'),
  const StagedAddon('Slate'),
];

/// [count] of two heights, each third one higher.
List<StagedAddon> _many(int count) => [
  for (final (at, one) in manyAddons(count).indexed)
    at % 3 == 1 ? _high(one.name) : one,
];

Future<void> _pump(
  WidgetTester tester,
  StremioStage stage, {
  FormFactorPreset preset = _phone,
  double textScale = 1,
  Locale? locale,
}) async {
  await pumpHub(
    tester,
    stage.hub,
    page: settingsPageAt('stremio'),
    more: stage.more,
    preset: preset,
    textScale: textScale,
    locale: locale,
  );
  await settle(tester);
}

Finder _grip(StagedAddon addon) =>
    find.byKey(ValueKey<String>('${addon.stop}.handle'));
final Finder _inHand = find.byKey(const ValueKey<String>('row-in-hand'));

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(StremioPage),
            matching: find.byWidgetPredicate(
              (it) => it is Scrollable && it.axis == Axis.vertical,
            ),
          )
          .first,
    )
    .position;

/// The part of the card that the row of [addon] has in the list.
Rect _card(WidgetTester tester, StagedAddon addon) =>
    tester.getRect(find.byKey(ValueKey<String>('${addon.stop}.fill')));

Rect _name(WidgetTester tester, StagedAddon addon) =>
    tester.getRect(find.byKey(ValueKey<String>('${addon.stop}.name')));

/// The names of [addons] as their rows stand on the screen, from the top.
List<String> _shown(WidgetTester tester, List<StagedAddon> addons) {
  final there = [
    for (final one in addons)
      if (addonRow(one).evaluate().isNotEmpty) one,
  ]..sort((a, b) => _card(tester, a).top.compareTo(_card(tester, b).top));
  return [for (final one in there) one.name];
}

List<String> _stored(StremioStage stage) => [
  for (final one in stage.addons) one.name,
];

/// Takes the row of [addon] by its grip, and moves it so little that it stays.
Future<TestGesture> _take(
  WidgetTester tester,
  StagedAddon addon, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final gesture = await tester.startGesture(
    tester.getCenter(_grip(addon)),
    kind: kind,
  );
  await tester.pump(const Duration(milliseconds: 20));
  await gesture.moveBy(const Offset(0, 6));
  await tester.pump();
  await tester.pump();
  return gesture;
}

/// Goes [by] further down in steps, as a hand does.
Future<void> _go(WidgetTester tester, TestGesture gesture, double by) async {
  const steps = 8;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(0, by / steps));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump();
}

/// Whether something is drawn in [place] of the screen as it is now: a text on its
/// ground has more than one colour.
Future<bool Function(Rect place)> _inked(WidgetTester tester) async {
  RenderObject? at = tester.renderObject(find.byType(StremioPage));
  while (at is! RenderRepaintBoundary) {
    at = at!.parent;
  }
  final corner = at.localToGlobal(Offset.zero);
  final boundary = at;
  final (ui.Image image, ByteData? bytes) = (await tester.runAsync(() async {
    final image = await boundary.toImage();
    return (image, await image.toByteData());
  }))!;
  final width = image.width, height = image.height;
  image.dispose();
  return (Rect place) {
    final here = place.shift(-corner).deflate(1);
    final colours = <int>{};
    for (var y = here.top.ceil(); y < here.bottom && y < height; y++) {
      for (var x = here.left.ceil(); x < here.right && x < width; x++) {
        if (x >= 0 && y >= 0) {
          colours.add(bytes!.getUint32((y * width + x) * 4));
        }
      }
    }
    return colours.length > 4;
  };
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final (preset, kind) in [
    (_phone, PointerDeviceKind.touch),
    (_tablet, PointerDeviceKind.touch),
    (_desktop, PointerDeviceKind.mouse),
  ]) {
    for (final locale in [null, const Locale('ar')]) {
      testWidgets('a row follows ${kind.name} on ${preset.name} '
          '${locale ?? 'en'}: the others make room, and it stays where it is let '
          'go', (tester) async {
        final stage = StremioStage(addons: _five);
        await _pump(tester, stage, preset: preset, locale: locale);
        final before = _card(tester, _five.first);
        final name = _name(tester, _five.first);
        expect(_inHand, findsNothing);
        final gesture = await _take(tester, _five.first, kind: kind);
        expect(tester.getRect(_inHand).left, before.left);
        expect(tester.getSize(_inHand), before.size);
        expect(tester.getRect(_inHand).top, before.top + 6);

        // Two down, of two heights.
        final by =
            _card(tester, _five[1]).height + _card(tester, _five[2]).height;
        await _go(tester, gesture, by);
        expect(tester.getRect(_inHand).top, closeTo(before.top + 6 + by, .01));
        const now = ['Orbit', 'Quill', 'Nimbus', 'Reef', 'Slate'];
        await settle(tester);
        expect(_shown(tester, _five), now);
        expect(stage.moves, isEmpty, reason: 'it is in the hand');
        // The list has kept its room for it, under the hand. The card's top, which
        // it had over it, stays with the first place.
        expect(_name(tester, _five.first).top, closeTo(name.top + by, .01));

        await gesture.up();
        await tester.pump();
        expect(stage.moves, [('Nimbus', 2)]);
        expect(_shown(tester, _five), now);
        await settle(tester);
        expect(_inHand, findsNothing);
        expect(_shown(tester, _five), now);
        expect(_stored(stage), now);
        expect(_scroll(tester).pixels, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'up in a list that is scrolled: the page stands still, and the row '
    'lies under the hand',
    (tester) async {
      for (final (preset, kind) in [
        (_phone, PointerDeviceKind.touch),
        (_desktop, PointerDeviceKind.mouse),
      ]) {
        final all = _many(30);
        final stage = StremioStage(addons: all);
        await _pump(tester, stage, preset: preset);
        _scroll(tester).jumpTo(900);
        await settle(tester);
        final there = _shown(tester, all);
        // Clear of what lies over the list, and in the middle of the view.
        final middle = tester.getRect(find.byType(StremioPage)).center.dy;
        final at = [
          for (final one in all)
            if (there.contains(one.name)) one,
        ].firstWhere((one) => _card(tester, one).top > middle);
        final index = all.indexOf(at);
        // A mouse that rests on a row holds it still else.
        if (kind == PointerDeviceKind.mouse) {
          final mouse = await tester.createGesture(kind: kind);
          await mouse.addPointer(location: tester.getCenter(_grip(at)));
          addTearDown(mouse.removePointer);
          await tester.pump();
        }
        final from = _card(tester, at);
        final by =
            _card(tester, all[index - 1]).height +
            _card(tester, all[index - 2]).height;
        final gesture = await _take(tester, at, kind: kind);
        await _go(tester, gesture, -by - 6);
        await settle(tester);
        expect(_scroll(tester).pixels, 900, reason: '$preset, in the hand');
        await gesture.up();
        await settle(tester);
        expect(_scroll(tester).pixels, 900, reason: '$preset, let go');
        expect(stage.moves, [(at.name, -2)]);
        expect(_card(tester, at).top, closeTo(from.top - by, 2));
        expect(
          _card(tester, at).contains(from.center.translate(0, -by)),
          isTrue,
        );
      }
    },
  );

  for (final (preset, kind) in [
    (_phone, PointerDeviceKind.touch),
    (_desktop, PointerDeviceKind.mouse),
  ]) {
    testWidgets(
      'the page scrolls on as soon as the row\'s own edge is over the '
      'view\'s, on ${preset.name}',
      (tester) async {
        final all = _many(40);
        await _pump(tester, StremioStage(addons: all), preset: preset);
        final view = tester.getRect(find.byType(StremioPage));
        final gesture = await _take(tester, all[1], kind: kind);
        Future<double> heldAt(double y) async {
          await gesture.moveTo(Offset(tester.getCenter(_inHand).dx, y));
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          return _scroll(tester).pixels;
        }

        // More than a finger, which alone the page went by before.
        final half = tester.getRect(_inHand).height / 2;
        expect(half, inInclusiveRange(37, 60));
        // It lies at the edge, and hangs over it.
        expect(await heldAt(view.bottom - half - 4), 0);
        expect(await heldAt(view.bottom - half + 12), greaterThan(100));

        // Up it goes by the foot of what stays at the view's top, with its gap.
        final top = tester.getRect(find.byType(NfTextField)).bottom + 16;
        final down = await heldAt(view.center.dy);
        expect(await heldAt(top + half + 4), down);
        expect(await heldAt(top + half - 8), lessThan(down));
        await gesture.up();
        await settle(tester);
      },
    );
  }

  for (final (how, first, then) in [
    ('is moved there', 6.0, 6.0),
    ('comes back from further up', -200.0, 194.0),
  ]) {
    testWidgets(
      'one that is taken where it hangs over the edge doesn\'t scroll '
      'the page before it $how',
      (tester) async {
        final all = _many(40);
        await _pump(tester, StremioStage(addons: all));
        final view = tester.getRect(find.byType(StremioPage));
        final last = all.lastWhere(
          (it) =>
              addonRow(it).evaluate().isNotEmpty &&
              tester.getCenter(_grip(it)).dy < view.bottom,
        );
        // Its grip is twenty above the view's end.
        final by = tester.getCenter(_grip(last)).dy - view.bottom + 20;
        _scroll(tester).jumpTo(_scroll(tester).pixels + by);
        await tester.pump();
        final before = _scroll(tester).pixels;
        final gesture = await tester.startGesture(
          tester.getCenter(_grip(last)),
        );
        Future<double> movedBy(double by) async {
          await gesture.moveBy(Offset(0, by));
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          return _scroll(tester).pixels;
        }

        expect(await movedBy(first), before);
        expect(_inHand, findsOne);
        expect(await movedBy(then), greaterThan(before));
        await gesture.up();
        await settle(tester);
      },
    );
  }

  testWidgets('in a very low window the page scrolls to both sides', (
    tester,
  ) async {
    final all = _many(40);
    await _pump(
      tester,
      StremioStage(addons: all),
      preset: FormFactorPreset.phoneLandscape,
      textScale: 2,
    );
    tester.view.physicalSize =
        const Size(720, 250) * tester.view.devicePixelRatio;
    await settle(tester);
    _scroll(tester).jumpTo(900);
    await tester.pump();
    final view = tester.getRect(find.byType(StremioPage));
    final top = tester.getRect(find.byType(NfTextField)).bottom + 16;
    // One whose grip is in the middle of what isn't covered.
    final one = all.firstWhere((it) => _grip(it).evaluate().isNotEmpty);
    final by = tester.getCenter(_grip(one)).dy - (top + view.bottom) / 2;
    _scroll(tester).jumpTo(_scroll(tester).pixels + by);
    await tester.pump();
    final gesture = await _take(tester, one);
    Future<double> heldAt(double y) async {
      await gesture.moveTo(Offset(tester.getCenter(_grip(one)).dx, y));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      return _scroll(tester).pixels;
    }

    final middle = await heldAt((top + view.bottom) / 2);
    expect(await heldAt((top + view.bottom) / 2 + 1), middle);
    final down = await heldAt(view.bottom - 2);
    expect(down, greaterThan(middle));
    expect(await heldAt(top + 2), lessThan(down));
    await gesture.up();
    await settle(tester);
  });

  testWidgets(
    'held at the foot of the view the page scrolls on, and back at its '
    'top, and the row goes along',
    (tester) async {
      final all = _many(40);
      final stage = StremioStage(addons: all);
      await _pump(tester, stage);
      final view = tester.getRect(find.byType(StremioPage));
      final gesture = await _take(tester, all[1]);
      await gesture.moveTo(Offset(40, view.bottom - 4));
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final down = _scroll(tester).pixels;
      expect(down, greaterThan(600));
      final hand = tester.getRect(_inHand);
      expect(hand.contains(Offset(hand.center.dx, view.bottom - 4)), isTrue);
      // Its room in the list is where it is held.
      expect((_card(tester, all[1]).top - hand.top).abs(), lessThan(70));

      // Under the search, which stays at the view's top.
      final search = tester.getRect(find.byType(NfTextField));
      expect(search.top, greaterThanOrEqualTo(view.top));
      await gesture.moveTo(Offset(40, search.bottom + 16));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_scroll(tester).pixels, lessThan(down));
      await gesture.moveTo(view.center);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(milliseconds: 40));
      final rests = _scroll(tester).pixels;
      await gesture.up();
      await settle(tester);
      expect(_scroll(tester).pixels, rests);
      expect(stage.moves, hasLength(1));
      expect(_stored(stage).indexOf(all[1].name), 1 + stage.moves.single.$2);
      expect(stage.moves.single.$2, greaterThan(2));
      expect(_card(tester, all[1]).top, lessThan(view.bottom));
      expect(_card(tester, all[1]).bottom, greaterThan(view.top));
    },
  );

  for (final (to, from) in [('down', 0), ('up', 4)]) {
    testWidgets(
      'on the way $to every row that makes room is seen all the time',
      (tester) async {
        final stage = StremioStage(addons: _five);
        await _pump(tester, stage);
        final others = [
          for (final (at, one) in _five.indexed)
            if (at != from) one,
        ];
        final before = {for (final one in others) one: _name(tester, one).top};
        final gesture = await _take(tester, _five[from]);
        // Past three of them within one frame, as a fast hand goes.
        final by = [
          for (final (at, one) in _five.indexed)
            if ((at - from).abs() case > 0 && < 4) _card(tester, one).height,
        ].reduce((a, b) => a + b);
        await gesture.moveBy(Offset(0, from == 0 ? by : -by));
        await tester.pump();
        var moving = 0;
        for (var frame = 0; frame < 12; frame++) {
          final hand = tester.getRect(_inHand).inflate(2);
          final isInked = await _inked(tester);
          for (final one in others) {
            final name = _name(tester, one);
            if (frame == 0) {
              expect(name.top, closeTo(before[one]!, .01), reason: one.name);
            }
            if (hand.overlaps(name)) continue;
            if (name.top != before[one]) moving++;
            expect(
              isInked(name),
              isTrue,
              reason: '${one.name} in frame $frame',
            );
          }
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(moving, greaterThan(10));
        await gesture.up();
        await settle(tester);
        expect(stage.moves, [(_five[from].name, from == 0 ? 3 : -3)]);
      },
    );
  }

  testWidgets('moved on and let go within one frame it lies where it was let '
      'go', (tester) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage);
    final heights = [
      for (final one in _five.skip(1)) _card(tester, one).height,
    ];
    final gesture = await _take(tester, _five.first);
    for (final height in heights) {
      await gesture.moveBy(Offset(0, height));
    }
    await gesture.up();
    await settle(tester);
    expect(stage.moves, [('Nimbus', 4)]);
    expect(_shown(tester, _five).last, 'Nimbus');
    expect(_inHand, findsNothing);
  });

  testWidgets('of two fingers on two grips each has its own row or none', (
    tester,
  ) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage);
    final first = await tester.startGesture(tester.getCenter(_grip(_five[0])));
    final second = await tester.startGesture(
      tester.getCenter(_grip(_five[2])),
      pointer: 7,
    );
    await _go(tester, first, 120);
    expect(_inHand, findsNothing, reason: 'the second has the third row');
    final at = _card(tester, _five[2]);
    await _go(tester, second, 10);
    expect(tester.getRect(_inHand).left, at.left);
    expect(tester.getRect(_inHand).top, closeTo(at.top + 10, .01));
    await _go(tester, first, 60);
    expect(tester.getRect(_inHand).top, closeTo(at.top + 10, .01));
    await first.up();
    await tester.pump();
    expect(_inHand, findsOneWidget);
    await _go(tester, second, _card(tester, _five[3]).height);
    await second.up();
    await settle(tester);
    expect(stage.moves, [('Quill', 1)]);
  });

  testWidgets('one that stands alone beside a removed one has no grip, until '
      'that is back', (tester) async {
    final two = _five.sublist(0, 2);
    final stage = StremioStage(addons: two);
    await _pump(tester, stage);
    final grips = find.byIcon(NfIcons.dragHandle);
    expect(grips, findsNWidgets(2));
    final page = stremioPageOf(tester);
    unawaited(page.remove(two.last.token));
    await settle(tester);
    expect(addonRow(two.last), findsOneWidget);
    expect(grips, findsNothing);
    unawaited(page.addAgain(two.last.token));
    await settle(tester);
    expect(grips, findsNWidgets(2));
    final gesture = await _take(tester, two.first);
    await _go(tester, gesture, _card(tester, two.last).height);
    await gesture.up();
    await settle(tester);
    expect(stage.moves, [('Nimbus', 1)]);
  });

  testWidgets('a wheel turns the page under the row in the hand', (
    tester,
  ) async {
    final all = _many(30);
    final stage = StremioStage(addons: all);
    await _pump(tester, stage, preset: _desktop);
    const mouse = PointerDeviceKind.mouse;
    final gesture = await _take(tester, all[3], kind: mouse);
    await _go(tester, gesture, 40);
    final hand = tester.getRect(_inHand);
    final wheel = TestPointer(9, mouse)..hover(hand.center);
    for (var i = 0; i < 4; i++) {
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 100)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle(tester);
    expect(_scroll(tester).pixels, 400);
    expect(tester.getRect(_inHand), hand, reason: 'it is where the pointer is');
    final (:top, :height) = (
      top: _card(tester, all[3]).top,
      height: hand.height,
    );
    expect((top - hand.top).abs(), lessThan(height * .7));
    await gesture.up();
    await settle(tester);
    expect(_scroll(tester).pixels, 400);
    expect(stage.moves.single.$1, all[3].name);
    expect(stage.moves.single.$2, greaterThan(3));
  });

  for (final cancelled in [false, true]) {
    testWidgets('as others go and come over it, it is '
        '${cancelled ? 'put back beside its neighbour' : 'let go where it is '
                  'held'}', (tester) async {
      final stage = StremioStage(addons: _five);
      await _pump(tester, stage);
      final gesture = await _take(tester, _five[3]);
      await _go(tester, gesture, -_card(tester, _five[2]).height);
      stage.put(_five.sublist(1));
      await settle(tester);
      final now = [..._five.sublist(1), const StagedAddon('Umber')];
      stage.put(now);
      await settle(tester);
      expect(_inHand, findsOneWidget);
      if (cancelled) {
        // Over the first of those that are there.
        await gesture.moveTo(_card(tester, _five[1]).topCenter);
        await tester.pump();
        await tester.pump();
        await gesture.cancel();
        await tester.pump();
        // Its line waits between its neighbours while it glides there.
        double line(int at) => tester.getRect(addonRow(_five[at])).top;
        expect(line(3), inExclusiveRange(line(2), line(4)));
        await settle(tester);
        expect(stage.moves, isEmpty);
        expect(_shown(tester, now), [for (final one in now) one.name]);
      } else {
        // Under its neighbour: as far down as it was before the first one went.
        await gesture.moveTo(
          _card(tester, _five[4]).bottomCenter - const Offset(0, 4),
        );
        await tester.pump();
        await tester.pump();
        await gesture.up();
        await settle(tester);
        expect(stage.moves, [('Reef', 1)]);
        expect(_shown(tester, now), [
          'Orbit',
          'Quill',
          'Slate',
          'Reef',
          'Umber',
        ]);
        expect(_stored(stage), _shown(tester, now));
      }
      expect(_inHand, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a finger that the system takes away puts it back', (
    tester,
  ) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage);
    final gesture = await _take(tester, _five[3]);
    await _go(tester, gesture, -200);
    await settle(tester);
    expect(_shown(tester, _five), isNot(_stored(stage)));
    await gesture.cancel();
    await settle(tester);
    expect(stage.moves, isEmpty);
    expect(_inHand, findsNothing);
    expect(_shown(tester, _five), _stored(stage));
  });

  testWidgets(
    'let go where it was, or only pressed or held, it changes nothing '
    'and opens nothing',
    (tester) async {
      final stage = StremioStage(addons: _five);
      await _pump(tester, stage);
      final passes = stage.hub.passes.length;
      final menus = find.byType(FocusStop).evaluate().length;
      await tester.tap(_grip(_five[1]));
      await settle(tester);
      await tester.longPress(_grip(_five[1]));
      await settle(tester);
      var gesture = await _take(tester, _five[1]);
      await gesture.up();
      await settle(tester);
      // Down and back, over the page's top too: it is no pull for a check.
      gesture = await _take(tester, _five.first);
      await _go(tester, gesture, 150);
      await _go(tester, gesture, -150);
      await gesture.up();
      await settle(tester);
      expect(stage.moves, isEmpty);
      expect(stage.hub.passes, hasLength(passes));
      expect(find.byType(FocusStop).evaluate(), hasLength(menus));
      expect(_shown(tester, _five), [for (final one in _five) one.name]);
      expect(_scroll(tester).pixels, 0);
    },
  );

  testWidgets('a move that could not be kept is told, and the row goes back', (
    tester,
  ) async {
    final stage = StremioStage(addons: _five)
      ..error = CatalogUnexpected(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        cause: StateError(_five.first.url),
      );
    await _pump(tester, stage);
    final gesture = await _take(tester, _five.first);
    await _go(tester, gesture, 200);
    await gesture.up();
    await settle(tester);
    expect(stage.moves, hasLength(1));
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(_shown(tester, _five), [for (final one in _five) one.name]);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('one that was removed keeps its line and has no grip, and the '
      'others go past it', (tester) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage);
    unawaited(stremioPageOf(tester).remove(_five[1].token));
    await settle(tester);
    expect(_grip(_five[1]), findsNothing);
    final line = _card(tester, _five[1]).top;
    final gesture = await _take(tester, _five.first);
    await _go(
      tester,
      gesture,
      _card(tester, _five[1]).height + _card(tester, _five[2]).height,
    );
    await gesture.up();
    await settle(tester);
    expect(stage.moves, [('Nimbus', 1)]);
    expect(_shown(tester, _five), [
      'Quill',
      'Orbit',
      'Nimbus',
      'Reef',
      'Slate',
    ]);
    expect(_card(tester, _five[1]).top, closeTo(line, 2));
  });

  testWidgets('one that goes while it is in the hand leaves it empty', (
    tester,
  ) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage);
    final gesture = await _take(tester, _five[2]);
    await _go(tester, gesture, -120);
    stage.put([
      for (final one in _five)
        if (one != _five[2]) one,
    ]);
    await settle(tester);
    expect(_inHand, findsNothing);
    await _go(tester, gesture, -60);
    await gesture.up();
    await settle(tester);
    expect(stage.moves, isEmpty);
    expect(_shown(tester, _five), ['Nimbus', 'Orbit', 'Reef', 'Slate']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page that is left with a row in the hand is left', (
    tester,
  ) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage);
    final gesture = await _take(tester, _five[2]);
    await _go(tester, gesture, 90);
    await tester.pumpWidget(const SizedBox.shrink());
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));
    expect(stage.moves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the next one can be taken while the last still goes to its '
      'place', (tester) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage, preset: _desktop);
    const mouse = PointerDeviceKind.mouse;
    var gesture = await _take(tester, _five.first, kind: mouse);
    await _go(tester, gesture, _card(tester, _five[1]).height);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_inHand, findsOneWidget);
    gesture = await _take(tester, _five.last, kind: mouse);
    await _go(tester, gesture, -_card(tester, _five[3]).height - 6);
    await gesture.up();
    await settle(tester);
    expect(stage.moves, [('Nimbus', 1), ('Slate', -1)]);
    const now = ['Orbit', 'Nimbus', 'Quill', 'Slate', 'Reef'];
    expect(_stored(stage), now);
    expect(_shown(tester, _five), now);
  });

  testWidgets('without motion the others and the row are there at once', (
    tester,
  ) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage);
    // What the page was pumped with is that motion is wanted.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          disableAnimations: true,
          reduceMotion: true,
        );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    final to = _card(tester, _five.first).top;
    final gesture = await _take(tester, _five.first);
    await gesture.moveBy(Offset(0, _card(tester, _five[1]).height));
    await tester.pump();
    expect(_card(tester, _five[1]).top, to);
    expect(_name(tester, _five[1]).top - to, inInclusiveRange(5, 30));
    await gesture.up();
    await tester.pump();
    expect(_inHand, findsNothing);
    expect(_shown(tester, _five).first, 'Orbit');
  });

  testWidgets('the keys\' focus stays on its row, wherever that goes', (
    tester,
  ) async {
    final stage = StremioStage(addons: _five);
    await _pump(tester, stage, preset: _desktop);
    final control = '${_five[1].stop}.toggle';
    for (var i = 0; i < 40 && focusedStopId() != control; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expectFocus(control);
    final gesture = await _take(
      tester,
      _five[1],
      kind: PointerDeviceKind.mouse,
    );
    await _go(tester, gesture, _card(tester, _five[2]).height);
    expectFocus(control);
    await gesture.up();
    await settle(tester);
    expect(stage.moves, [('Orbit', 1)]);
    expectFocus(control);
  });

  testWidgets(
    'no grip where the order can\'t be changed: for one add-on, for what '
    'a search found, in Discover, and on a TV',
    (tester) async {
      final grips = find.byIcon(NfIcons.dragHandle);
      await _pump(tester, StremioStage(addons: [_five.first]));
      expect(grips, findsNothing);

      final all = manyAddons(20);
      final stage = StremioStage(addons: all)
        ..lists(manyAddons(9, prefix: 'Reef'));
      await _pump(tester, stage);
      expect(grips, findsWidgets);
      await tester.enterText(find.byType(EditableText).first, 'addon 001');
      await settle(tester);
      expect(addonRow(all[12]), findsOneWidget);
      expect(grips, findsNothing);
      await tester.enterText(find.byType(EditableText).first, '');
      await settle(tester);
      expect(grips, findsWidgets);
      _scroll(tester).jumpTo(0);
      await tester.pump();
      await tester.tap(hubStop('$stremioTabs.${StremioTab.discover.name}'));
      await settle(tester);
      expect(grips, findsNothing);

      await _pump(
        tester,
        StremioStage(addons: _five),
        preset: FormFactorPreset.tv,
      );
      expect(addonRow(_five.first), findsOneWidget);
      expect(grips, findsNothing);
    },
  );
}
