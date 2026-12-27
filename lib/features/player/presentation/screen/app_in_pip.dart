import 'dart:async';

import 'package:flutter/widgets.dart';

/// Whether the app itself is the small window just now, for whoever draws in it.
///
/// Android says it at one moment and changes the window's size at another, half a
/// second before or after, in whichever order. So for a moment longer than it
/// says the app counts as small: once the window has lost most of its size, and
/// until it has grown again. Without that the controls would flash in the
/// small window each time it comes and goes.
class AppInPip extends StatefulWidget {
  const AppInPip({
    super.key,
    required this.canBe,
    required this.now,
    required this.builder,
  });

  /// Whether this device makes the app itself its small window. Elsewhere
  /// nothing here looks at the window.
  final bool canBe;

  /// What the system has said last.
  final bool now;

  final Widget Function(BuildContext context, {required bool alone}) builder;

  /// How long the size and the word of the system may be apart. The system's own
  /// movement takes 0.4 s.
  static const apart = Duration(seconds: 1);

  @override
  State<AppInPip> createState() => _AppInPipState();
}

class _AppInPipState extends State<AppInPip> {
  /// Runs while the two may be apart.
  Timer? _moment;

  double _area = 0;

  /// How large the window was when it was last the app's own.
  double _whole = double.infinity;

  /// The system's small window is a third of the screen at most. One half of a
  /// split screen is a little less than half of it, for the bar between the two.
  bool get _small => _area < _whole * 2 / 5;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(AppInPip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.now != widget.now || oldWidget.canBe != widget.canBe) _look();
  }

  void _look() {
    if (!widget.canBe) return _settle();
    final Size(:width, :height) = MediaQuery.sizeOf(context);
    final first = _area == 0;
    _area = width * height;
    if (widget.now) return _settle();
    if (first || !_small) {
      _whole = _area;
      return _settle();
    }
    _moment ??= Timer(AppInPip.apart, () {
      // It is the viewer who has made it so small.
      setState(() {
        _moment = null;
        _whole = _area;
      });
    });
  }

  void _settle() {
    _moment?.cancel();
    _moment = null;
  }

  @override
  void dispose() {
    _moment?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, alone: widget.now || _moment != null);
}
