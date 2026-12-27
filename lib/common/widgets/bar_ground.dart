import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FormFactor, NavChrome, NfContext, NfTokens;

/// The page's own colour behind what stays at its top as it scrolls: from the
/// window's edge to the foot of the bar (`NfSizes.barFoot`), the size it is given.
///
/// Over the bottom pill it is a bar, with a hairline at its foot. In every other
/// window what stays lies on the navigation's line, so a bar there would be 80 dp
/// high: the ground has no edge then and runs out in its last 16 dp, below the words
/// on that line. What scrolls goes out under it, and never shows
/// between Back and the name beside it (the owner, 27 December 2026).
///
/// It is a painter, so that a tap on it is not the page's under it.
class BarGround extends CustomPainter {
  BarGround._(
    this._base,
    this._own,
    this._line,
    this._lineHeight,
    this._runsOut,
  ) : super(repaint: _own);

  /// The ground for the window that [context] is in, on a page that has [color] in
  /// its black, or none.
  factory BarGround.of(BuildContext context, {ValueListenable<Color>? color}) {
    final NfTokens(:colors, :sizes, :spacing) = context.nf;
    final isBar = FormFactor.of(context).navChrome == NavChrome.bottomPill;
    return BarGround._(
      colors.base,
      color,
      colors.hairline,
      sizes.hairline,
      isBar ? 0 : spacing.s16,
    );
  }

  final Color _base;
  final ValueListenable<Color>? _own;
  Color get _color => _own?.value ?? _base;
  final Color _line;
  final double _lineHeight;

  /// Over how much of its foot the ground runs out, or 0 for one with an edge.
  final double _runsOut;

  /// How much of the ground is there, down the part that runs out. It goes slowly
  /// at first and at last, so that no line is seen where it begins or ends, and
  /// more slowly at first: a name in the largest text hangs down into its upper
  /// half, and is read there over whatever goes by.
  static const List<(double, double)> _stops = [
    (0, 1),
    (.25, .94),
    (.5, .72),
    (.75, .3),
    (1, 0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final foot = size.height - _runsOut;
    canvas.drawRect(
      Offset.zero & Size(size.width, foot),
      Paint()..color = _color,
    );
    if (_runsOut == 0) {
      canvas.drawRect(
        Rect.fromLTRB(0, size.height - _lineHeight, size.width, size.height),
        Paint()..color = _line,
      );
      return;
    }
    final end = Rect.fromLTRB(0, foot, size.width, size.height);
    canvas.drawRect(
      end,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            for (final (_, alpha) in _stops) _color.withValues(alpha: alpha),
          ],
          stops: [for (final (at, _) in _stops) at],
        ).createShader(end),
    );
  }

  @override
  bool shouldRepaint(BarGround old) =>
      _base != old._base ||
      _own != old._own ||
      _line != old._line ||
      _lineHeight != old._lineHeight ||
      _runsOut != old._runsOut;
}
