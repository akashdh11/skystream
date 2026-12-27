import 'dart:collection' show Queue;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderCustomPaint;
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/interaction/nf_focus_ring.dart'
    show NfFocusRing;

// How a kit test reads a control. The kit marks the parts a test needs with
// keys, so the probes find them without knowing how a component is built:
//
//   nf.surface  the DecoratedBox that paints a part's fill and outline
//   nf.scale    the AnimatedScale that scales a part (every kit scale is one)
//   nf.scroll   the CustomPaint that draws a list's scroll thumb
//
// A probe takes a finder for one widget, the control or one of its parts, and
// throws the finder's own error when it matches none or several.
//
// It also holds the kit gate's two motion helpers, which the kit's tests of
// what moves at rest share (plan 3C, Ruling 3C-67): controllersAtFullLength
// and movingBoxes.

/// The key of the `DecoratedBox` that paints a part's fill and outline.
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The key of the `AnimatedScale` that scales a part.
const ValueKey<String> _scaleKey = ValueKey<String>('nf.scale');

/// The key of the `CustomPaint` that draws a scroll thumb.
const ValueKey<String> _scrollKey = ValueKey<String>('nf.scroll');

/// The fill of [f]'s surface: the colour of the `DecoratedBox` that is [f]'s
/// own widget, else of the first `DecoratedBox` keyed `nf.surface` below it.
///
/// Null when that box has no colour, and when there is no such box.
Color? surfaceColor(WidgetTester t, Finder f) => _surface(t, f)?.color;

/// The outline of [f]'s surface, read where [surfaceColor] reads the fill.
///
/// Null when that box has no border, and when there is no such box.
BoxBorder? surfaceBorder(WidgetTester t, Finder f) => _surface(t, f)?.border;

BoxDecoration? _surface(WidgetTester t, Finder f) {
  final element = t.element(f);
  final own = element.widget;
  final box = own is DecoratedBox
      ? own
      : _firstBelow(element, _isSurface)?.widget as DecoratedBox?;
  final decoration = box?.decoration;
  if (decoration == null) return null;
  if (decoration is BoxDecoration) return decoration;
  throw StateError(
    'The surface of $f draws a ${decoration.runtimeType}, '
    'and the probes read a BoxDecoration.',
  );
}

bool _isSurface(Widget w) => w is DecoratedBox && w.key == _surfaceKey;

/// The scale [f] is drawn at: the target `scale` of the nearest `AnimatedScale`
/// keyed `nf.scale` at or below [f], else the nearest above it.
///
/// It is the scale the part is going to, not the one a frame in the middle of
/// its animation draws. 1.0 when there is no such widget, so a part that never
/// scales reads 1.0.
double visualScale(WidgetTester t, Finder f) {
  final element = t.element(f);
  Element? scaled = _nearestAtOrBelow(element, _isScale);
  if (scaled == null) {
    element.visitAncestorElements((ancestor) {
      if (!_isScale(ancestor.widget)) return true;
      scaled = ancestor;
      return false;
    });
  }
  return scaled == null ? 1.0 : (scaled!.widget as AnimatedScale).scale;
}

bool _isScale(Widget w) => w is AnimatedScale && w.key == _scaleKey;

/// Whether a focus ring at or below [f] is on: an `NfFocusRing` there has
/// `visible: true`.
///
/// False when [f] holds no ring, as a TV control does not, which shows focus by
/// its fill and its scale.
bool ringVisible(WidgetTester t, Finder f) {
  var visible = false;
  void visit(Element element) {
    final widget = element.widget;
    if (widget is NfFocusRing && widget.visible) visible = true;
    if (!visible) element.visitChildren(visit);
  }

  visit(t.element(f));
  return visible;
}

/// Where the scroll thumb of the one list on screen is drawn, in the window's
/// coordinates, or null when none is. It is read from what the thumb's painter
/// draws, so there has to be a painter for one: a list with no `NfScrollThumb`
/// is an error, and not a list without a thumb.
Rect? scrollThumb(WidgetTester t) {
  final strip = t.renderObject<RenderCustomPaint>(find.byKey(_scrollKey));
  final canvas = TestRecordingCanvas();
  strip.painter!.paint(canvas, strip.size);
  final drawn = [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawRRect)
        (call.invocation.positionalArguments.first as RRect).outerRect,
  ];
  return drawn.isEmpty
      ? null
      : drawn.single.shift(strip.localToGlobal(Offset.zero));
}

/// The test's mouse, one for each test: the same device for every [hover].
final Expando<TestGesture> _mice = Expando<TestGesture>('the test mouse');

/// Moves the test's mouse to the centre of [f] and pumps a frame, so what the
/// pointer enters, or leaves, has answered when this returns.
///
/// The mouse is device 1. It is added on the first call of a test and removed
/// when the test ends, and it stays where it is across the test's own
/// `pumpKit` calls, so a later tree is drawn with the mouse over it.
///
/// Device 1 is also the mouse of the tester's own gestures, such as
/// `tapAt(kind: PointerDeviceKind.mouse)`, which leave it where they let go. A
/// first call after one of them moves that mouse rather than adding it again,
/// which the mouse tracker does not allow.
Future<void> hover(WidgetTester t, Finder f) async {
  final at = t.getCenter(f);
  final mouse = _mice[t] ?? await _addMouse(t, at);
  await mouse.moveTo(at);
  await t.pump();
}

/// The device of the test's mouse, and of the tester's own mouse gestures.
const int _mouseDevice = 1;

Future<TestGesture> _addMouse(WidgetTester t, Offset at) async {
  final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
  _mice[t] = mouse;
  addTearDown(() async {
    // A test that runs once for each variant keeps one tester through all of
    // them, so the next run must add a mouse of its own.
    _mice[t] = null;
    await mouse.removePointer();
  });
  // The tracker keeps a cursor for each mouse it knows: one for device 1 means
  // that a gesture of the test's own has left it connected.
  final connected =
      t.binding.mouseTracker.debugDeviceActiveCursor(_mouseDevice) != null;
  if (!connected) await mouse.addPointer(location: at);
  return mouse;
}

/// Checks that [actual] is the colour [argb] (0xAARRGGBB), with each of the
/// four channels allowed to be 1 off: a colour that passes through a blend or
/// an animation lands a step away from the one a design file states. A
/// [reason] goes before the message.
void expectColor(Color actual, int argb, {String? reason}) {
  final got = actual.toARGB32();
  for (final (name, shift) in const [
    ('alpha', 24),
    ('red', 16),
    ('green', 8),
    ('blue', 0),
  ]) {
    expect(
      (got >> shift) & 0xFF,
      closeTo((argb >> shift) & 0xFF, 1),
      reason:
          '${reason == null ? '' : '$reason: '}'
          'the $name of ${_hex(got)}, expected ${_hex(argb)} '
          '(each channel within 1)',
    );
  }
}

/// Runs every `AnimationController` at its full length, while the kit still
/// reads Reduce Motion as on.
///
/// `pumpNf` turns Reduce Motion on through `disableAnimations`, which also runs
/// every normal controller at 5 % of its length, so an animation that ignored
/// Reduce Motion would end before it is read. iOS reports Reduce Motion without
/// that flag (1C Ruling 144). The flag goes back to the platform's when the
/// test ends.
void controllersAtFullLength() {
  debugSemanticsDisableAnimations = false;
  addTearDown(() => debugSemanticsDisableAnimations = null);
}

/// The render boxes whose transform to the root changes over the next five
/// 16 ms frames. A page at rest has none (1C Ruling 133).
Future<List<RenderBox>> movingBoxes(WidgetTester tester) async {
  Map<RenderBox, Matrix4> transforms() => {
    for (final e in find.byWidgetPredicate((_) => true).evaluate())
      if (e.renderObject case final RenderBox b when b.attached && b.hasSize)
        b: b.getTransformTo(null),
  };
  final before = transforms();
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  final after = transforms();
  return [
    for (final MapEntry(:key, :value) in before.entries)
      if (after.containsKey(key) && after[key] != value) key,
  ];
}

String _hex(int argb) =>
    '0x${argb.toRadixString(16).toUpperCase().padLeft(8, '0')}';

/// The first widget below [root] that [matches], in tree order.
Element? _firstBelow(Element root, bool Function(Widget) matches) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (matches(element.widget)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  root.visitChildren(visit);
  return found;
}

/// The widget at or below [root] that [matches] and sits nearest to it: the
/// least deep, and the first of equals in tree order.
Element? _nearestAtOrBelow(Element root, bool Function(Widget) matches) {
  final queue = Queue<Element>()..add(root);
  while (queue.isNotEmpty) {
    final element = queue.removeFirst();
    if (matches(element.widget)) return element;
    element.visitChildren(queue.add);
  }
  return null;
}
