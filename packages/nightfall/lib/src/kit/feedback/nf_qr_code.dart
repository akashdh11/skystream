import 'dart:convert' show utf8;

import 'package:flutter/rendering.dart' show CustomPainter;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Canvas,
        Color,
        CustomPaint,
        MediaQuery,
        Offset,
        Paint,
        Path,
        RRect,
        Radius,
        Rect,
        Semantics,
        Size,
        State,
        StatefulWidget,
        Widget;
import 'package:qr/qr.dart' show QrCode, QrImage, QrPayload;

import '../../tokens/nf_tokens.dart' show NfContext;

/// A QR code of [data], black on white in every theme, for a phone's camera
/// (plan 6E §5): the address that a TV can't open itself.
///
/// It is [size] wide and high, and its white border of four dots, which a
/// camera needs to find the code (ISO/IEC 18004), is part of that. A dot is a
/// whole number of the screen's own pixels, so all of them are as large and
/// their edges are sharp; what is left over goes to the border. A code is read
/// from about ten times its width.
///
/// It is a picture to a screen reader, named by [semanticLabel]. It is no
/// button and no focus stop. The address stands beside it in letters too: not
/// everybody can scan.
class NfQrCode extends StatefulWidget {
  /// A code of [data], [size] wide and high.
  const NfQrCode({
    super.key,
    required this.data,
    required this.size,
    required this.semanticLabel,
  });

  /// What the camera reads.
  final String data;

  /// The width and the height, with the white border.
  final double size;

  /// What it is, for a screen reader ("QR code for this address"). It is a
  /// parameter because the kit holds no strings.
  final String semanticLabel;

  /// The longest text, in bytes, that [canHold] says yes to: with more, a code
  /// has over 57 dots on a side.
  static const int _most = 213;

  /// Whether [data] makes a code whose dots a camera can tell apart from where
  /// one sits before a TV. Leave the code out where it is longer.
  static bool canHold(String data) => utf8.encode(data).length <= _most;

  @override
  State<NfQrCode> createState() => _NfQrCodeState();
}

class _NfQrCodeState extends State<NfQrCode> {
  late QrImage _grid = _gridOf(widget.data);

  static QrImage _gridOf(String data) =>
      QrImage(QrCode(payload: QrPayload.fromString(data)));

  @override
  void didUpdateWidget(NfQrCode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) _grid = _gridOf(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Semantics(
      container: true,
      image: true,
      label: widget.semanticLabel,
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _QrPainter(
          grid: _grid,
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
          dark: tokens.colors.onWhite1,
          light: tokens.colors.text1,
          radius: tokens.radii.card,
        ),
      ),
    );
  }
}

/// Draws the white square and the dots on it.
class _QrPainter extends CustomPainter {
  const _QrPainter({
    required this.grid,
    required this.pixelRatio,
    required this.dark,
    required this.light,
    required this.radius,
  });

  final QrImage grid;

  /// How many of the screen's pixels a logical one is.
  final double pixelRatio;

  final Color dark;
  final Color light;

  /// The radius of the square's corners, which stay inside the white border.
  final double radius;

  /// How wide the white border is at the least, in dots.
  static const int _border = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      Paint()..color = light,
    );
    final count = grid.moduleCount;
    final room = size.width * pixelRatio;
    final whole = (room / (count + 2 * _border)).floorToDouble();
    // Less than a pixel for a dot: a screen that nothing can scan.
    if (whole < 1) return;
    final dot = whole / pixelRatio;
    final from = ((room - count * whole) / 2).floorToDouble() / pixelRatio;
    // One path, so that no seam shows between two dots where the square itself
    // lies between two pixels.
    final dots = Path();
    for (var row = 0; row < count; row++) {
      for (var start = 0; start < count; start++) {
        if (!grid.isDark(row, start)) continue;
        var end = start + 1;
        while (end < count && grid.isDark(row, end)) {
          end++;
        }
        dots.addRect(
          Rect.fromLTWH(
            from + start * dot,
            from + row * dot,
            (end - start) * dot,
            dot,
          ),
        );
        start = end;
      }
    }
    canvas.drawPath(dots, Paint()..color = dark);
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) =>
      oldDelegate.grid != grid ||
      oldDelegate.pixelRatio != pixelRatio ||
      oldDelegate.dark != dark ||
      oldDelegate.light != light ||
      oldDelegate.radius != radius;

  // It says nothing to a screen reader, so a change of it is none for one.
  @override
  bool shouldRebuildSemantics(_QrPainter oldDelegate) => false;
}
