import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart'
    show clampDouble, precisionErrorTolerance;
import 'package:flutter/gestures.dart'
    show DragStartBehavior, PointerDeviceKind;
import 'package:flutter/widgets.dart';

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_units.dart' show tvPx;

/// How far the thumb keeps from each end of its list.
const double _margin = 2;

/// How long the thumb is at the least, beside a list of thousands of lines:
/// enough to see it, and to take it with a mouse. In a view too low for that it
/// is half as long as the way it has.
const double _least = 32;

/// Where a thumb lies in its strip: how far down it starts, how long it is, and
/// how far it goes from one end of the list to the other.
typedef _Place = ({double top, double length, double run});

/// A thin thumb beside a long list, which says that the list goes on, and where
/// in it one is. It is there while the list is higher than its view of it, and
/// there is none while all of the list shows.
///
/// It stays: it fades neither in nor out on any device, so it is seen before
/// anything has moved. It takes the place of the bar that a desktop puts on
/// every list (`NfScrollBehavior`), which shows only as the list moves or under
/// a pointer, and which is off in [child].
///
/// The thumb is `NfColors.scrollThumb`, 4 dp wide and 3 on a TV, fully round,
/// and as long beside the list as what shows of it is of the whole. It lies in
/// the middle of [room], a strip along the end edge of [child], which is the
/// left one in right-to-left text. The list keeps that strip free, by a padding
/// of its own, so the thumb is never over what a row says. In a strip under 6 dp
/// the thumb is narrower, and a dp stays free at each side of it.
///
/// Off a TV a mouse can drag it. The whole strip takes the mouse, and a drag
/// that starts over the thumb or under it brings its nearer end along. A list
/// that still flies stops as the mouse is pressed there. The list hears
/// everything else there, the wheel and a finger, as anywhere in it.
///
/// It reads the list's scroll position alone. It builds no row and measures
/// none, so it suits a list of thousands of lines as it does one of forty, and
/// as the list scrolls nothing but the strip is painted for it.
///
/// It is no focus stop, and a screen reader is told nothing of it: the list says
/// itself where it is.
///
/// Internal to the kit: the barrel does not export it.
class NfScrollThumb extends StatefulWidget {
  /// The thumb of [child], a list that [controller] scrolls.
  const NfScrollThumb({
    super.key,
    required this.controller,
    required this.room,
    required this.child,
  });

  /// The controller of the list, and of no other.
  final ScrollController controller;

  /// How wide the strip is that the list leaves free at its end.
  final double room;

  /// The list: a scroll view that goes down.
  final Widget child;

  @override
  State<NfScrollThumb> createState() => _NfScrollThumbState();
}

class _NfScrollThumbState extends State<NfScrollThumb> {
  /// How far the list can scroll and how much of it shows, as it was last laid
  /// out. They can change with no scroll, as when lines come in at its end, and
  /// the thumb changes with them.
  final ValueNotifier<({double past, double view})?> _extent = ValueNotifier(
    null,
  );

  /// How far down the thumb the mouse holds it.
  double _grip = 0;

  @override
  void dispose() {
    _extent.dispose();
    super.dispose();
  }

  bool _laidOut(ScrollMetricsNotification notification) {
    if (notification.depth == 0) {
      final ScrollMetrics(:minScrollExtent, :maxScrollExtent) =
          notification.metrics;
      _extent.value = (
        past: maxScrollExtent - minScrollExtent,
        view: notification.metrics.viewportDimension,
      );
    }
    return false;
  }

  /// Where the thumb lies now in its strip, which is [height] high, or null for
  /// no thumb: while all of the list shows, and while there is no list.
  _Place? _placeIn(double height) {
    final way = height - 2 * _margin;
    if (way <= 0 || !widget.controller.hasClients) return null;
    final at = widget.controller.position;
    final past = at.maxScrollExtent - at.minScrollExtent;
    if (past <= precisionErrorTolerance) return null;
    final length = clampDouble(
      way * at.viewportDimension / (at.viewportDimension + past),
      math.min(_least, way / 2),
      way,
    );
    // A list that is pulled past an end, as on an iPhone, is at that end.
    final share = clampDouble((at.pixels - at.minScrollExtent) / past, 0, 1);
    final run = way - length;
    return (top: _margin + share * run, length: length, run: run);
  }

  /// Stops the list, so that the thumb stays under the mouse that takes it.
  void _hold(DragDownDetails _) {
    final at = widget.controller.position;
    at.jumpTo(at.pixels);
  }

  void _grab(DragStartDetails details) {
    final place = _placeIn(context.size!.height);
    if (place == null) return;
    _grip = clampDouble(details.localPosition.dy - place.top, 0, place.length);
  }

  void _drag(DragUpdateDetails details) {
    final place = _placeIn(context.size!.height);
    if (place == null) return;
    final share = (details.localPosition.dy - _grip - _margin) / place.run;
    final at = widget.controller.position;
    at.jumpTo(
      lerpDouble(
        at.minScrollExtent,
        at.maxScrollExtent,
        clampDouble(share, 0, 1),
      )!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _laidOut,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: widget.child,
          ),
          PositionedDirectional(
            end: 0,
            top: 0,
            bottom: 0,
            width: widget.room,
            child: RepaintBoundary(
              child: ValueListenableBuilder(
                valueListenable: _extent,
                // With no thumb a drag there is somebody else's, as the sheet's
                // that the list is in.
                builder: (_, extent, thumb) => IgnorePointer(
                  ignoring:
                      tv || (extent?.past ?? 0) <= precisionErrorTolerance,
                  child: thumb,
                ),
                child: GestureDetector(
                  // The list under the strip is hit too.
                  behavior: HitTestBehavior.translucent,
                  supportedDevices: const {PointerDeviceKind.mouse},
                  excludeFromSemantics: true,
                  dragStartBehavior: DragStartBehavior.down,
                  onVerticalDragDown: _hold,
                  onVerticalDragStart: _grab,
                  onVerticalDragUpdate: _drag,
                  child: CustomPaint(
                    key: const ValueKey<String>('nf.scroll'),
                    painter: _ThumbPainter(
                      place: _placeIn,
                      width: math.min(tv ? tvPx(6) : 4, widget.room - 2),
                      color: tokens.colors.scrollThumb,
                      repaint: Listenable.merge([widget.controller, _extent]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints a thumb [width] wide in the middle of a strip, where [place] says that
/// it lies as it is painted: after the list has been laid out, so in the frame
/// that changes the list and not in the next.
class _ThumbPainter extends CustomPainter {
  const _ThumbPainter({
    required this.place,
    required this.width,
    required this.color,
    required super.repaint,
  });

  final _Place? Function(double height) place;

  final double width;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final place = this.place(size.height);
    if (place == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH((size.width - width) / 2, place.top, width, place.length),
        Radius.circular(width / 2),
      ),
      Paint()..color = color,
    );
  }

  // The strip is painted, and the pointer there is the detector's round it, and
  // the list's under it.
  @override
  bool hitTest(Offset position) => false;

  // What it reads is the list, which has been laid out anew when this is asked.
  @override
  bool shouldRepaint(_ThumbPainter oldDelegate) => true;

  @override
  bool shouldRebuildSemantics(_ThumbPainter oldDelegate) => false;
}
