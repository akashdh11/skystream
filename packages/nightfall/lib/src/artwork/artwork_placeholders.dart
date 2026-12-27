import 'dart:math' as math;
import 'dart:ui' show Canvas, Color, Offset, Paint;

import 'package:flutter/animation.dart' show Animation;
import 'package:flutter/painting.dart'
    show BoxDecoration, EdgeInsets, FontWeight, Size, TextAlign, TextOverflow;
import 'package:flutter/rendering.dart' show CustomPainter;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        Column,
        DecoratedBox,
        Flexible,
        Icon,
        IconData,
        MainAxisSize,
        Padding,
        SizedBox,
        Text,
        ValueKey,
        Widget;

import '../adaptive/adaptive_types.dart' show DeviceClass;
import '../kit/text/nf_own_way.dart' show NfOwnWay;
import '../kit/text/nf_whole_words.dart' show NfWholeWords;
import '../tokens/nf_caps.dart' show nfCaps;
import '../tokens/nf_tinted_ground.dart' show NfTintedGround;
import '../tokens/nf_tokens.dart' show NfContext;

// What `NfArtwork` shows in place of a picture, and the painter of the surface
// that leaves with the picture's fade (spec §5.8, CARD-15). They are the kit's
// own: the barrel does not export this file (1F Ruling 39).

/// The key of the box that paints a placeholder's fill: the part that the kit's
/// test probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The failed placeholder's glyph: 32 dp, and 24 dp on a TV (CARD-15).
const double _glyph = 32;
const double _glyphTv = 24;

/// The glyph's opacity: white at 32 % (CARD-15).
const double _glyphAlpha = 0.32;

/// How high a box has to be for a failed placeholder to show the title under
/// its glyph: a glyph and two lines of caption, on a phone, are 68 dp.
const double _titleMinHeight = 70;

/// The lines of the title a failed placeholder shows, and of the title that
/// stands for artwork that has no URL.
const int _failedTitleLines = 2;
const int _noUrlTitleLines = 3;

/// Paints the surface under a picture that is fading in: [color] at one minus
/// the fade, so whole before the picture's first frame, and nothing at all once
/// the fade is over (1F Ruling 16).
///
/// It repaints on the fade, and the widget that holds it is not built for a
/// frame of it: the fade is paint alone, and pushes no layer.
class ArtworkSurfacePainter extends CustomPainter {
  ArtworkSurfacePainter({required this.color, required this.fade})
    : super(repaint: fade);

  final Color color;
  final Animation<double> fade;

  @override
  void paint(Canvas canvas, Size size) {
    final opacity = 1 - fade.value;
    if (opacity <= 0) return;
    // A paint of its own for each frame, which is the one that a recorded call
    // keeps.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = color.withValues(alpha: color.a * opacity),
    );
  }

  @override
  bool shouldRepaint(ArtworkSurfacePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.fade != fade;
}

/// A placeholder's fill, `NfColors.surface2`. It is the loading placeholder as
/// it is, which a logo has none of, and the others lay their content on it.
Widget artworkSurface(BuildContext context, {Widget? child}) => DecoratedBox(
  key: _surfaceKey,
  decoration: BoxDecoration(
    color: NfTintedGround.fillIn(context, context.nf.colors.surface2),
  ),
  child: child,
);

/// The placeholder of artwork that has no URL: its [title], if it has one, in
/// capitals, bold, in the secondary text colour, in up to three lines.
Widget artworkNoUrlPlaceholder(BuildContext context, {String? title}) {
  if (title == null || title.isEmpty) return artworkSurface(context);
  final tokens = context.nf;
  final text = nfCaps(title);
  final style = tokens.typography.caption.copyWith(
    fontWeight: FontWeight.w700,
    color: tokens.colors.text2,
  );
  return artworkSurface(
    context,
    child: Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spacing.s8),
        child: NfWholeWords(
          texts: [(text, style)],
          isName: true,
          builder: (scaler) => Text(
            text,
            maxLines: _noUrlTitleLines,
            overflow: TextOverflow.ellipsis,
            textDirection: NfOwnWay.ofName(context, text).textDirection,
            textAlign: TextAlign.center,
            style: style,
            textScaler: scaler,
          ),
        ),
      ),
    ),
  );
}

/// The placeholder of a picture that did not load, in a [box] that the artwork
/// decided for: the glyph [icon], and the [title] under it where the box is tall
/// enough for it. A box the glyph is too large for, as an add-on's icon beside
/// its name is, has one as large as it takes.
Widget artworkFailedPlaceholder(
  BuildContext context, {
  required Size box,
  required IconData icon,
  String? title,
}) {
  final tokens = context.nf;
  final shown =
      box.height >= _titleMinHeight && title != null && title.isNotEmpty
      ? title
      : null;
  final glyph = Icon(
    icon,
    size: math.min(
      tokens.device == DeviceClass.tv ? _glyphTv : _glyph,
      box.shortestSide,
    ),
    color: tokens.colors.text1.withValues(alpha: _glyphAlpha),
  );
  if (shown == null) {
    return artworkSurface(context, child: Center(child: glyph));
  }
  return artworkSurface(
    context,
    child: Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spacing.s8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            glyph,
            SizedBox(height: tokens.spacing.s4),
            // The title gives way to the glyph when the room is short.
            Flexible(
              child: Text(
                shown,
                maxLines: _failedTitleLines,
                overflow: TextOverflow.ellipsis,
                textDirection: NfOwnWay.ofName(context, shown).textDirection,
                textAlign: TextAlign.center,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
