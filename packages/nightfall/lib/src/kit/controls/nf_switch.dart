import 'dart:ui'
    show
        Canvas,
        Color,
        Offset,
        Paint,
        RRect,
        Radius,
        Size,
        TextDirection,
        lerpDouble;

import 'package:flutter/animation.dart' show Tween;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        CustomPaint,
        CustomPainter,
        Directionality,
        StatelessWidget,
        TweenAnimationBuilder,
        Widget;

import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext;

/// The switch of Nightfall (KC-SWITCH), as a drawing: a track with a thumb at
/// its end when it is on, and at its start when it is off.
///
/// It is never a target or a stop, and a screen reader hears nothing of it: the
/// row it sits in is the one control, flips it and says whether it is on (plan
/// 6A, R7). `NfRow.toggle` is that row.
///
/// ## What it draws
///
/// The track is `NfSizes.switchTrack`, 52 × 32, and 39 × 24 dp on a TV. The
/// thumb's centre goes from the centre of the track's round start to that of
/// its round end.
///
/// - **On:** the track is the person's accent, and the thumb is 24 across (18
///   dp on a TV), in the colour of the card the row lies on.
/// - **Off:** the track is surface-3 with an outline of 2 dp (1.5 on a TV), and
///   the thumb is 16 across (12) in text-3.
/// - **On the white of a focused TV row** ([onWhite]) the accent would vanish.
///   On is then a black track with a white thumb, and off a veil with its
///   outline and its thumb in on-white 3.
/// - **Of a disabled row** ([enabled] false) all of it is at 38 %, by its
///   colours, with no layer. What is on keeps its thumb, which is the card's
///   colour already.
///
/// It draws no tick and no cross (plan 6A §7): its place, its outline and its
/// colour say on or off, and the row's line says it in words.
///
/// Right-to-left mirrors it, so on is at the left there.
///
/// ## Motion
///
/// When [value] changes, the thumb slides to its new place as the kit's
/// standard movement does, in 240 ms on the standard curve, growing or
/// shrinking as it goes, and the colours follow it.
/// Under Reduce Motion it is there in the next frame. A switch that is built
/// stands where [value] says at once, so a list that scrolls slides nothing in,
/// and at rest it asks for no frame.
class NfSwitch extends StatelessWidget {
  /// A switch that is on when [value] is true.
  const NfSwitch(
    this.value, {
    super.key,
    this.onWhite = false,
    this.enabled = true,
  });

  /// Whether the switch is on.
  final bool value;

  /// Whether the switch lies on the white fill of a focused TV row.
  final bool onWhite;

  /// Whether the row it sits in can be used.
  final bool enabled;

  /// What it is painted with when it is off.
  _Look _off(NfColors colors, double strength) {
    final mark = onWhite ? colors.onWhite3 : colors.text3;
    return (
      track: _at(onWhite ? colors.veilOnWhite : colors.surface3, strength),
      outline: _at(onWhite ? colors.onWhite3 : colors.outline, strength),
      thumb: _at(mark, strength),
    );
  }

  /// What it is painted with when it is on: no outline, for the track is
  /// filled.
  _Look _on(NfColors colors, double strength) {
    final track = _at(onWhite ? colors.onWhite1 : colors.accent, strength);
    return (
      track: track,
      outline: track.withValues(alpha: 0),
      thumb: onWhite ? colors.text1 : colors.surface1,
    );
  }

  static Color _at(Color color, double strength) =>
      strength == 1 ? color : color.withValues(alpha: color.a * strength);

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final motion = tokens.motion;
    final direction = Directionality.of(context);
    final strength = enabled ? 1.0 : tokens.states.disabledContent;
    final off = _off(tokens.colors, strength);
    final on = _on(tokens.colors, strength);
    return TweenAnimationBuilder<double>(
      // With no start of its own a tween starts at its end: only a change of
      // the value slides the thumb.
      tween: Tween<double>(end: value ? 1 : 0),
      duration: NfMotion.reduced(context) ? Duration.zero : motion.standard,
      curve: motion.standardCurve,
      builder: (context, along, _) => CustomPaint(
        size: tokens.sizes.switchTrack,
        painter: _SwitchPainter(
          along: along,
          off: off,
          on: on,
          sizes: tokens.sizes,
          textDirection: direction,
        ),
      ),
    );
  }
}

/// The colours of a switch at one end of its slide.
typedef _Look = ({Color track, Color outline, Color thumb});

class _SwitchPainter extends CustomPainter {
  const _SwitchPainter({
    required this.along,
    required this.off,
    required this.on,
    required this.sizes,
    required this.textDirection,
  });

  /// How far the thumb is on its way: 0 at the start, off, and 1 at the end,
  /// on.
  final double along;

  final _Look off;
  final _Look on;
  final NfSizes sizes;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    // The radius of the track's round ends, and how far their centres lie in.
    final end = size.height / 2;
    final track = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(end),
    );
    canvas.drawRRect(
      track,
      Paint()..color = Color.lerp(off.track, on.track, along)!,
    );
    final outline = Color.lerp(off.outline, on.outline, along)!;
    if (outline.a > 0) {
      canvas.drawDRRect(
        track,
        track.deflate(sizes.switchBorder),
        Paint()..color = outline,
      );
    }
    final fromStart = lerpDouble(end, size.width - end, along)!;
    final across = lerpDouble(
      sizes.switchThumbOff,
      sizes.switchThumbOn,
      along,
    )!;
    canvas.drawCircle(
      Offset(switch (textDirection) {
        TextDirection.ltr => fromStart,
        TextDirection.rtl => size.width - fromStart,
      }, end),
      across / 2,
      Paint()..color = Color.lerp(off.thumb, on.thumb, along)!,
    );
  }

  @override
  bool shouldRepaint(_SwitchPainter oldDelegate) =>
      oldDelegate.along != along ||
      oldDelegate.off != off ||
      oldDelegate.on != on ||
      oldDelegate.sizes != sizes ||
      oldDelegate.textDirection != textDirection;

  // It says nothing to a screen reader, so a repaint is no reason to rebuild
  // the semantics tree, as `shouldRepaint` would have it.
  @override
  bool shouldRebuildSemantics(_SwitchPainter oldDelegate) => false;
}
