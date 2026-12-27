import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/painting.dart';

/// A button of the window itself, in the order that they stand towards the
/// window's end.
enum WindowButton {
  pin,
  fullScreen,
  minimize,
  maximize,
  close;

  /// Those that always stand there. The other two come at their start while the
  /// mouse is in the strip.
  static const always = {minimize, maximize, close};
}

/// Where a button is pressed, and where it is drawn.
typedef WindowButtonPlace = ({Rect target, Rect face});

/// The strip at the top of a window on Windows and Linux, which draw no title bar
/// for it: how high it is, and where the window's own buttons stand in its upper
/// corner and how they look (the owner, 29 December 2026).
///
/// The app's window and the film's both go by this, so that nothing jumps when
/// one takes the other's place. It holds measures and draws on a canvas, no more:
/// the app's are widgets, and the film's lie in a picture of the player's.
///
/// What is at a window's top begins under the strip, as under a phone's status
/// bar, and nothing of ours ever stands under the buttons. A window in full screen
/// has no strip.
enum WindowStrip {
  /// Three boxes, flush in the corner, so that the corner itself closes a window
  /// that is maximised.
  windows(32),

  /// Three discs, 10 from each other and from the window's side. They are pressed
  /// up to the edge.
  linux(40);

  const WindowStrip(this.height);

  /// The one of [platform], or null where the system draws the title bar or there
  /// is no window.
  static WindowStrip? of(TargetPlatform platform) => switch (platform) {
    TargetPlatform.windows => windows,
    TargetPlatform.linux => linux,
    _ => null,
  };

  /// That of the platform the app runs on.
  static WindowStrip? get here => of(defaultTargetPlatform);

  /// How much the strip keeps clear of the window's top.
  final double height;

  static const Size _box = Size(46, 32);
  static const double _disc = 24;
  static const double _gap = 10;

  /// The fine line round a window that is neither maximised nor in full screen,
  /// where the system draws none.
  static const Color edge = Color(0x2EFFFFFF);
  static const double edgeWidth = 1;

  /// Where the buttons [shown] stand in a window [width] wide: in the corner at its
  /// end, which is the left one when it is [mirrored].
  Map<WindowButton, WindowButtonPlace> placesIn(
    double width, {
    required bool mirrored,
    Set<WindowButton> shown = WindowButton.always,
  }) {
    WindowButtonPlace at(int fromEnd) {
      final Rect target, face;
      switch (this) {
        case windows:
          target = face = Offset(width - (fromEnd + 1) * _box.width, 0) & _box;
        case linux:
          face = Rect.fromCircle(
            center: Offset(
              width - _gap - _disc / 2 - fromEnd * (_disc + _gap),
              height / 2,
            ),
            radius: _disc / 2,
          );
          target = Rect.fromLTRB(
            face.left - _gap / 2,
            0,
            fromEnd == 0 ? width : face.right + _gap / 2,
            height,
          );
      }
      Rect side(Rect box) => mirrored
          ? Rect.fromLTRB(
              width - box.right,
              box.top,
              width - box.left,
              box.bottom,
            )
          : box;
      return (target: side(target), face: side(face));
    }

    final row = WindowButton.values.where(shown.contains).toList();
    return {
      for (final (index, button) in row.indexed)
        button: at(row.length - 1 - index),
    };
  }

  /// Draws [button] on [face]. It [isOn] where a press would take something back:
  /// the window is maximised, in full screen, or kept above the others.
  ///
  /// Its sign is white, so a picture under it needs a shade.
  void paint(
    Canvas canvas,
    WindowButton button,
    Rect face, {
    bool isOn = false,
    bool isHovered = false,
    bool isPressed = false,
  }) {
    final ground = groundOf(button, isHovered: isHovered, isPressed: isPressed);
    if (ground != null) {
      final paint = Paint()..color = ground;
      switch (this) {
        case windows:
          canvas.drawRect(face, paint);
        case linux:
          canvas.drawCircle(face.center, face.width / 2, paint);
      }
    }
    canvas
      ..save()
      ..translate(face.center.dx - 5, face.center.dy - 5);
    _sign(canvas, button, isOn: isOn);
    canvas.restore();
  }

  /// What [button] lies on under the mouse, and on Linux always.
  Color? groundOf(
    WindowButton button, {
    required bool isHovered,
    required bool isPressed,
  }) => switch (this) {
    windows when button == WindowButton.close && (isHovered || isPressed) =>
      isPressed ? const Color(0xE6C42B1C) : const Color(0xFFC42B1C),
    windows when isPressed => const Color(0x0FFFFFFF),
    windows => isHovered ? const Color(0x1AFFFFFF) : null,
    linux when isPressed => const Color(0x59FFFFFF),
    linux => isHovered ? const Color(0x40FFFFFF) : const Color(0x26FFFFFF),
  };

  /// The lines of [button]'s sign in a square of 10, each 1 wide and from point to
  /// point. One whose last point is its first is closed, and filled where the sign
  /// [isFilled]. They are the same on both.
  static ({List<List<Offset>> lines, bool isFilled}) signOf(
    WindowButton button, {
    required bool isOn,
  }) => switch (button) {
    WindowButton.minimize => (
      lines: const [
        [Offset(0, 5.5), Offset(10, 5.5)],
      ],
      isFilled: false,
    ),
    // One window before another, whose nearer corner is hidden.
    WindowButton.maximize when isOn => (
      lines: [
        _square(const Rect.fromLTRB(.5, 2.5, 7.5, 9.5)),
        [
          const Offset(2.5, 2.5),
          ..._corner(const Offset(3.7, 1.7), 2),
          ..._corner(const Offset(8.3, 1.7), 3),
          ..._corner(const Offset(8.3, 6.3), 0),
          const Offset(7.5, 7.5),
        ],
      ],
      isFilled: false,
    ),
    WindowButton.maximize => (
      lines: [_square(const Rect.fromLTRB(.5, .5, 9.5, 9.5))],
      isFilled: false,
    ),
    WindowButton.close => (
      lines: const [
        [Offset(.4, .4), Offset(9.6, 9.6)],
        [Offset(9.6, .4), Offset(.4, 9.6)],
      ],
      isFilled: false,
    ),
    // Four corners, which point out, and in to leave it.
    WindowButton.fullScreen => (
      lines: [
        for (final (right, below) in const [
          (false, false),
          (true, false),
          (false, true),
          (true, true),
        ])
          [
            for (final (x, y)
                in isOn
                    ? const [(3.5, .5), (3.5, 3.5), (.5, 3.5)]
                    : const [(.5, 3.5), (.5, .5), (3.5, .5)])
              Offset(right ? 10 - x : x, below ? 10 - y : y),
          ],
      ],
      isFilled: false,
    ),
    WindowButton.pin => (
      lines: const [
        [
          Offset(3.5, .5),
          Offset(3.5, 3.7),
          Offset(1.5, 6.5),
          Offset(8.5, 6.5),
          Offset(6.5, 3.7),
          Offset(6.5, .5),
          Offset(3.5, .5),
        ],
        [Offset(2.5, .5), Offset(7.5, .5)],
        [Offset(5, 6.5), Offset(5, 10)],
      ],
      isFilled: isOn,
    ),
  };

  /// A box with round corners.
  static List<Offset> _square(Rect box) {
    final inside = box.deflate(_round);
    final line = [
      ..._corner(inside.bottomRight, 0),
      ..._corner(inside.bottomLeft, 1),
      ..._corner(inside.topLeft, 2),
      ..._corner(inside.topRight, 3),
    ];
    return [...line, line.first];
  }

  static const double _round = 1.2;

  /// A quarter of a circle round [center], clockwise: the one at the lower right,
  /// and so many [quarters] on. Its steps are smaller than anybody sees.
  static List<Offset> _corner(Offset center, int quarters) => [
    for (var step = 0; step <= 4; step++)
      center +
          Offset.fromDirection((quarters + step / 4) * math.pi / 2, _round),
  ];

  static void _sign(Canvas canvas, WindowButton button, {required bool isOn}) {
    final (:lines, :isFilled) = signOf(button, isOn: isOn);
    final path = Path();
    final closed = Path();
    for (final line in lines) {
      line.first == line.last
          ? closed.addPolygon(line.sublist(1), true)
          : path.addPolygon(line, false);
    }
    const color = Color(0xFFFFFFFF);
    if (isFilled) canvas.drawPath(closed, Paint()..color = color);
    canvas.drawPath(
      path..addPath(closed, Offset.zero),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }
}
