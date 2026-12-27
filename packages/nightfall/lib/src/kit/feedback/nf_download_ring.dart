import 'package:flutter/widgets.dart';

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_units.dart' show tvPx;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import 'nf_ring_painter.dart' show NfRingPainter;

/// What a ring means beside how full it is.
enum NfRingTone {
  /// It is under way, or waits: a track, and an arc in the accent.
  plain,

  /// It ended well: the glyph in the success colour on a disc tinted with it.
  success,

  /// It failed: the glyph in the danger colour on a disc tinted with it.
  danger,
}

/// What an [NfDownloadRing] shows round its glyph.
@immutable
final class NfRing {
  const NfRing({this.progress = 0, this.text, this.tone = NfRingTone.plain})
    : assert(
        progress == null || (progress >= 0 && progress <= 1),
        'progress is 0 to 1, or null when it is unknown',
      );

  /// How far it has come, from 0 to 1: the length of the arc, none at 0. Null
  /// while nobody knows: a quarter of the ring, which turns.
  final double? progress;

  /// A few letters for the glyph's place, "37%". The glyph stays where they
  /// don't fit ([NfDownloadRing]).
  final String? text;

  final NfRingTone tone;

  @override
  bool operator ==(Object other) =>
      other is NfRing &&
      other.progress == progress &&
      other.text == text &&
      other.tone == tone;

  @override
  int get hashCode => Object.hash(progress, text, tone);
}

/// The smallest type that is still read.
const double _leastText = 9;

/// A glyph in a ring that fills, for something that takes minutes: a download
/// (CARD-08). It knows nothing of one: [icon] and [ring] are all it shows.
///
/// ```dart
/// NfDownloadRing(
///   icon: NfIcons.download,
///   ring: NfRing(progress: 0.37, text: '37%'),
/// )
/// ```
///
/// ## Its size
///
/// [diameterOf]: 28 dp round a glyph of 20, and 20 round one of 14 on a TV. A
/// button that has one in its glyph's place gives it its own ([size]), and the
/// glyph and the stroke go with that. It is the same at every text size.
///
/// ## Its text
///
/// It takes the glyph's place where it is 9 dp high at the least and fits into
/// the ring, at the person's text size. So a small ring, a TV's, and one beside
/// large text have the glyph: whoever holds the ring says the number elsewhere.
///
/// ## What it costs
///
/// - The arc is painted. A step of [NfRing.progress] paints it again and builds
///   no widget of its own.
/// - **It asks for a frame only while it turns**: with a progress that nobody
///   knows. Under Reduce Motion that stands still at a quarter, unlike an
///   `NfSpinner`: here words beside it, or its glyph, say what goes on. And it
///   rests while `TickerMode` is off.
/// - One under way is its own `RepaintBoundary`, so what stands round it isn't
///   painted again with each step.
///
/// It fills clockwise from twelve o'clock, also where people read right to left,
/// as a clock does there.
///
/// A screen reader hears nothing of it: whoever holds it says what it means.
class NfDownloadRing extends StatefulWidget {
  const NfDownloadRing({
    super.key,
    required this.icon,
    this.ring = const NfRing(),
    this.size,
    this.onWhite = false,
    this.color,
  });

  /// The glyph in the middle.
  final IconData icon;

  /// What is round it.
  final NfRing ring;

  /// How wide it is, or null for [diameterOf].
  final double? size;

  /// Whether it lies on the white of a TV's focused control: black on white.
  final bool onWhite;

  /// The colour of the glyph and the text, or null for the page's own. A tone
  /// has its own, but not [onWhite].
  final Color? color;

  /// How wide a ring is that nobody gives a size.
  static double diameterOf(NfTokens tokens) =>
      tokens.device == DeviceClass.tv ? tvPx(40) : 28;

  @override
  State<NfDownloadRing> createState() => _NfDownloadRingState();
}

class _NfDownloadRingState extends State<NfDownloadRing>
    with SingleTickerProviderStateMixin {
  /// Made when it turns for the first time.
  AnimationController? _turn;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keepTurning();
  }

  @override
  void didUpdateWidget(NfDownloadRing old) {
    super.didUpdateWidget(old);
    _keepTurning();
  }

  void _keepTurning() {
    if (widget.ring.progress != null || NfMotion.reduced(context)) {
      _turn?.reset();
      return;
    }
    final length = context.nf.motion.spinnerTurn;
    final turn = _turn ??= AnimationController(vsync: this);
    if (turn.isAnimating && turn.duration == length) return;
    turn
      ..duration = length
      ..repeat();
  }

  @override
  void dispose() {
    _turn?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final NfDownloadRing(:icon, :ring, :onWhite) = widget;
    final diameter = widget.size ?? NfDownloadRing.diameterOf(tokens);
    final stroke = diameter * 2.5 / 28;
    final ink = widget.color ?? (onWhite ? colors.onWhite1 : colors.text1);
    final progress = ring.progress;
    final (glyph, disc) = switch (ring.tone) {
      NfRingTone.plain => (ink, null),
      _ when onWhite => (ink, colors.spinnerRingOnWhite),
      NfRingTone.success => (colors.success, colors.successTint),
      NfRingTone.danger => (colors.dangerText, colors.dangerTonal),
    };
    final style = tokens.typography.caption.copyWith(
      fontSize: diameter * 9.5 / 28,
      height: 1,
      fontWeight: FontWeight.w700,
      color: glyph,
    );
    final text = ring.text;
    final showsText =
        text != null &&
        style.fontSize! >= _leastText &&
        nfLabelWidthOf(context, text, style) <= diameter - 2 * stroke;
    final painted = SizedBox.square(
      dimension: diameter,
      child: CustomPaint(
        painter: NfRingPainter(
          turn: progress == null ? _turn : null,
          progress: progress,
          stroke: stroke,
          track: onWhite ? colors.spinnerRingOnWhite : colors.barTrack,
          arc: onWhite ? colors.onWhite1 : colors.accent,
          disc: disc,
        ),
        child: Center(
          child: ExcludeSemantics(
            child: showsText
                ? Text(text, maxLines: 1, softWrap: false, style: style)
                : Icon(
                    icon,
                    size: diameter * 20 / 28,
                    color: glyph,
                    applyTextScaling: false,
                  ),
          ),
        ),
      ),
    );
    return progress == null || progress > 0 && progress < 1
        ? RepaintBoundary(child: painted)
        : painted;
  }
}
