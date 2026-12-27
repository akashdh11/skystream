import 'dart:ui' as ui show Gradient;
import 'dart:ui'
    show BlendMode, Canvas, Color, Offset, Paint, Size, TextDirection;

import 'package:flutter/animation.dart' show AnimationController;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/rendering.dart' show CustomPainter;
import 'package:flutter/widgets.dart'
    show
        AnimationBehavior,
        BuildContext,
        CustomPaint,
        Directionality,
        RepaintBoundary,
        SingleTickerProviderStateMixin,
        State,
        StatefulWidget,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext;
import 'hero_layout.dart' show HeroFrame, HeroLayout;
import 'hero_scrim.dart'
    show HeroScrimStop, HeroWords, heroShadeOf, heroWordsBetween, sideShadeOf;
import 'shade_mesh.dart' show shadeMesh;

/// What darkens a hero's art, in `NfColors.base`: down it, and behind the words at
/// its start (`heroShadeOf`, `sideShadeOf`). It is as high and as wide as the words
/// that show, and goes softly over to the next slide's, or to a logo's own height
/// once that is known: evenly, for on a curve that starts fast the light over the
/// words fell by three quarters from one frame to the next.
///
/// It lies in a layer of its own, so that nothing else is drawn again meanwhile,
/// and asks for no frame at rest.
///
/// Internal to the hero: the barrel does not export it.
class HeroShade extends StatefulWidget {
  const HeroShade({
    super.key,
    required this.layout,
    required this.words,
    this.cuts = 0,
    this.bar = 0,
    this.above = 0,
    this.smallAbove = 0,
  });

  final HeroLayout layout;

  /// Where the words of the slide that shows stand.
  final HeroWords words;

  /// How many changes of slides were cut short: with one more the shade is where it
  /// was going, as the picture is, so that a change asks for no frame after its end.
  final int cuts;

  /// The foot of the system's bar, and of the large and the small words that the
  /// screen lays over the art's top.
  final double bar;
  final double above;
  final double smallAbove;

  @override
  State<HeroShade> createState() => _HeroShadeState();
}

class _HeroShadeState extends State<HeroShade>
    with SingleTickerProviderStateMixin {
  /// From one slide's words to the next's, in less than the change's own fade, whose
  /// end is the last frame that the hero asks for. Reduce Motion keeps it, as it
  /// does every fade.
  late final AnimationController _way = AnimationController(
    vsync: this,
    duration: context.nf.motion.pageFade,
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );
  late HeroWords _from = widget.words;

  HeroWords get _now => heroWordsBetween(_from, widget.words, _way.value);

  @override
  void didUpdateWidget(HeroShade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout.art != widget.layout.art ||
        oldWidget.cuts != widget.cuts) {
      _way.value = 1;
      return;
    }
    final old = oldWidget.words;
    if (old == widget.words) return;
    _from = heroWordsBetween(_from, old, _way.value);
    _way.forward(from: 0);
  }

  @override
  void dispose() {
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _HeroShadePainter(
        shade: widget,
        words: () => _now,
        color: context.nf.colors.base,
        direction: Directionality.of(context),
        repaint: _way,
      ),
    ),
  );
}

class _HeroShadePainter extends CustomPainter {
  _HeroShadePainter({
    required this.shade,
    required this.words,
    required this.color,
    required this.direction,
    required Listenable super.repaint,
  });

  final HeroShade shade;

  /// Where the words stand by now.
  final HeroWords Function() words;

  final Color color;

  /// Which side the words start on.
  final TextDirection direction;

  /// The shade down the art, where it doesn't go by the words.
  ui.Gradient? _still;

  @override
  void paint(Canvas canvas, Size size) {
    final art = Offset.zero & size;
    final layout = shade.layout;
    final words = this.words();
    List<Color> colors(List<HeroScrimStop> stops) => [
      for (final stop in stops) color.withValues(alpha: stop.alpha),
    ];
    if (sideShadeOf(layout: layout, words: words) case (
      :final down,
      :final across,
    )) {
      final mesh = shadeMesh(
        down: down,
        across: across,
        size: size,
        isLtr: direction == TextDirection.ltr,
        color: color,
      );
      canvas
        ..save()
        ..clipRect(art, doAntiAlias: false)
        ..drawVertices(mesh, BlendMode.dst, Paint())
        ..restore();
      mesh.dispose();
    }
    // A TV's card has none.
    if (layout.frame == HeroFrame.tv) return;
    ui.Gradient down() {
      final stops = heroShadeOf(
        layout: layout,
        words: words,
        bar: shade.bar,
        above: shade.above,
        smallAbove: shade.smallAbove,
      );
      return ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        colors(stops),
        [for (final stop in stops) stop.at],
      );
    }

    canvas.drawRect(
      art,
      Paint()
        ..shader = layout.frame == HeroFrame.compact
            ? down()
            : _still ??= down(),
    );
  }

  @override
  bool shouldRepaint(_HeroShadePainter old) {
    final (was, now) = (old.shade, shade);
    return was.words != now.words ||
        was.layout.art != now.layout.art ||
        was.layout.frame != now.layout.frame ||
        was.layout.lift != now.layout.lift ||
        was.layout.actionRow != now.layout.actionRow ||
        was.bar != now.bar ||
        was.above != now.above ||
        was.smallAbove != now.smallAbove ||
        old.color != color ||
        old.direction != direction;
  }
}
