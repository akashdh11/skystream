import 'dart:math' as math;
import 'dart:ui'
    show
        Canvas,
        Color,
        Offset,
        Paint,
        PaintingStyle,
        Rect,
        SemanticsRole,
        Size,
        StrokeCap;

import 'package:flutter/animation.dart' show Animation, AnimationController;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        CustomPaint,
        CustomPainter,
        RepaintBoundary,
        Semantics,
        SingleTickerProviderStateMixin,
        SizedBox,
        State,
        StatefulWidget,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext;

/// The four sizes of an [NfSpinner] (FB-SPINNER).
///
/// The diameters are 16, 20, 32 and 48 dp, and 12, 15, 24 and 36 dp on a TV
/// (24, 30, 48 and 72 board px). `NfSizes` holds them, with the stroke that
/// goes with each.
enum NfSpinnerSize {
  /// 16 dp: inside a button, in a field and in a line of status text.
  xs,

  /// 20 dp: the trailing control of a row, and the pull to refresh.
  s,

  /// 32 dp: a busy alert, and a page that is opening.
  m,

  /// 48 dp: a whole page that is waiting for its data.
  l,
}

/// The spinner of Nightfall (FB-SPINNER): a ring, and an arc a quarter of its
/// length that turns round it, for a wait that has no end in sight.
///
/// The ring is white at 12 % (`NfColors.spinnerRing`) and the arc is the
/// person's accent, with round ends. The arc makes one turn every
/// `NfMotion.spinnerTurn`, 800 ms, at a steady pace and clockwise in both text
/// directions: it shows that work is going on, not which way to read, so
/// right-to-left does not mirror it. The stroke is `NfSizes.spinnerStroke*`
/// for the [size], and it lies inside the diameter, so the spinner is exactly
/// as big as [size] says.
///
/// The spinner is as big as its [size] when its parent allows it. A parent
/// that forces a larger box, a tight one, gets the spinner at its own size in
/// the middle of that box, as an `Icon` is in the box it is given.
///
/// ## It turns under Reduce Motion
///
/// This is on purpose. Reduce Motion asks the kit to stop what moves for show,
/// and the kit's Reduce Motion check (1C Ruling 18) asserts that nothing
/// decorative animates. The spinner is the one exemption: it marks a real
/// wait, and a spinner that holds still reads as a hang. It makes no slide,
/// scale or fade, and it turns at the same pace as without Reduce Motion.
///
/// ## What it costs
///
/// - The arc is painted from the controller: the painter listens to it
///   (`CustomPainter.repaint`), so a frame of the turn repaints this one
///   layer and rebuilds nothing.
/// - The spinner is its own `RepaintBoundary`, so those repaints stay inside
///   it and a busy page behind it is left alone.
/// - The ticker belongs to the `State`, so it is muted while `TickerMode` is
///   off: a page below another, an off-stage route, and a test of a screen at
///   rest all draw no frame for it. The kit has one loop beside it, the arc of
///   an `NfDownloadRing` whose progress nobody knows.
/// - A spinner that is built but out of view still turns, and asks for a frame
///   for each step: a lazy list keeps the items of its cache extent built, past
///   its edges, with `TickerMode` on. A list of rows that each hold one spends
///   frames on the ones out of view.
///
/// ## Colours and the label
///
/// [onWhite] is for the white fill that a focused TV control takes (IX-09,
/// IX-11): the ring turns black at 15 % and the arc black. [color] replaces
/// the arc's colour, for a spinner that should take the colour of the text it
/// stands beside. The ring stays as [onWhite] says.
///
/// The spinner says nothing to a screen reader unless it is given a
/// [semanticLabel]: most spinners sit inside a control or a status line that
/// already says what is going on. A page-level spinner is given one, and
/// announces it as a live region. The label is a parameter because the kit
/// holds no strings.
class NfSpinner extends StatefulWidget {
  /// A spinner of [size].
  const NfSpinner({
    super.key,
    this.size = NfSpinnerSize.m,
    this.onWhite = false,
    this.color,
    this.semanticLabel,
  });

  /// How big the spinner is: [NfSpinnerSize.m], 32 dp, unless told otherwise.
  final NfSpinnerSize size;

  /// Whether the spinner sits on the white of a focused TV control: a black
  /// arc on a ring of black at 15 %.
  final bool onWhite;

  /// The colour of the arc, or null for the accent (black when [onWhite]).
  final Color? color;

  /// What a screen reader says for the spinner, or null for nothing.
  final String? semanticLabel;

  @override
  State<NfSpinner> createState() => _NfSpinnerState();
}

class _NfSpinnerState extends State<NfSpinner>
    with SingleTickerProviderStateMixin {
  // Made in didChangeDependencies: the turn's length is a theme token, and a
  // State cannot read the theme in initState.
  AnimationController? _turn;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final length = context.nf.motion.spinnerTurn;
    final turn = _turn ??= AnimationController(vsync: this);
    if (turn.duration != length) {
      turn.duration = length;
      turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes, colors = tokens.colors;
    final (diameter, stroke) = switch (widget.size) {
      NfSpinnerSize.xs => (sizes.spinnerXs, sizes.spinnerStrokeXs),
      NfSpinnerSize.s => (sizes.spinnerS, sizes.spinnerStrokeS),
      NfSpinnerSize.m => (sizes.spinnerM, sizes.spinnerStrokeM),
      NfSpinnerSize.l => (sizes.spinnerL, sizes.spinnerStrokeL),
    };
    final onWhite = widget.onWhite;
    final spinner = RepaintBoundary(
      child: SizedBox.square(
        dimension: diameter,
        child: CustomPaint(
          painter: _SpinnerPainter(
            turn: _turn!,
            diameter: diameter,
            stroke: stroke,
            ring: onWhite ? colors.spinnerRingOnWhite : colors.spinnerRing,
            arc: widget.color ?? (onWhite ? colors.onWhite1 : colors.accent),
          ),
        ),
      ),
    );
    final label = widget.semanticLabel;
    return label == null
        ? spinner
        : Semantics(
            label: label,
            role: SemanticsRole.loadingSpinner,
            liveRegion: true,
            child: spinner,
          );
  }
}

const double _fullTurn = 2 * math.pi;
const double _quarterTurn = math.pi / 2;

/// Where the arc starts when the turn begins: twelve o'clock. Angles run
/// clockwise from three o'clock.
const double _twelveOClock = -math.pi / 2;

/// Paints the ring and the arc of a spinner, and repaints with [turn], which
/// is the controller of the spinner's `State`.
///
/// Both strokes are inside the circle of [diameter] that is centred in the
/// box. The two [Paint]s are made once, with the painter, so a frame of the
/// turn allocates a `Rect` and nothing else.
class _SpinnerPainter extends CustomPainter {
  _SpinnerPainter({
    required Animation<double> turn,
    required this.diameter,
    required this.stroke,
    required this.ring,
    required this.arc,
  }) : _turn = turn,
       _ringPaint = Paint()
         ..style = PaintingStyle.stroke
         ..strokeWidth = stroke
         ..color = ring,
       _arcPaint = Paint()
         ..style = PaintingStyle.stroke
         ..strokeWidth = stroke
         ..strokeCap = StrokeCap.round
         ..color = arc,
       super(repaint: turn);

  final Animation<double> _turn;

  /// The diameter of the spinner, stroke included.
  final double diameter;

  /// The stroke of the ring and of the arc.
  final double stroke;

  /// The colour of the ring.
  final Color ring;

  /// The colour of the arc.
  final Color arc;

  final Paint _ringPaint;
  final Paint _arcPaint;

  @override
  void paint(Canvas canvas, Size size) {
    // The centre line of the strokes: half a stroke in from the diameter.
    final inside = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: diameter - stroke,
      height: diameter - stroke,
    );
    canvas.drawArc(inside, 0, _fullTurn, false, _ringPaint);
    canvas.drawArc(
      inside,
      _twelveOClock + _turn.value * _fullTurn,
      _quarterTurn,
      false,
      _arcPaint,
    );
  }

  @override
  bool shouldRepaint(_SpinnerPainter oldDelegate) =>
      oldDelegate._turn != _turn ||
      oldDelegate.diameter != diameter ||
      oldDelegate.stroke != stroke ||
      oldDelegate.ring != ring ||
      oldDelegate.arc != arc;

  // The spinner paints no semantics of its own.
  @override
  bool shouldRebuildSemantics(_SpinnerPainter oldDelegate) => false;
}
