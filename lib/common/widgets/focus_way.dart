import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show kFocusRevealCurve, kFocusRevealDuration;

/// The way of a scroll view to the row that has the focus: the kit's glide,
/// over a list that may move meanwhile (phase 4, 4A-R2).
///
/// The focus engine glides by Flutter's own scroll, which ends at the offset it
/// was started for. A list whose rows come, go and grow under way has another
/// row there by then. This way is moved with the list ([shift]): it still ends
/// on the same row, with no jerk before.
class FocusWay {
  _Glide? _glide;

  /// Where the glide under way ends; null while there is none.
  double? get end => _glide?.end;

  /// Takes [position] to the offset [to]: by a [glide], or at once.
  void go(ScrollPosition position, double to, {required bool glide}) {
    if (position case final ScrollActivityDelegate delegate when glide) {
      final way = _Glide(position.pixels, to);
      position.beginActivity(
        _Gliding(
          delegate,
          way,
          vsync: position.context.vsync,
          onOver: () {
            if (identical(_glide, way)) _glide = null;
          },
        ),
      );
      _glide = way;
    } else {
      position.jumpTo(to);
    }
  }

  /// Moves what is left of the way by [distance], as the view's offset just
  /// was.
  void shift(double distance) => _glide?.shift(distance);

  /// Has the way go no further than [most], where the view can scroll to now.
  /// It gets there as it would have, and stays.
  void endBy(double most) => _glide?._most = most;
}

class _Glide extends Simulation {
  _Glide(this._from, this._to);

  double _from;
  double _to;
  double _most = double.infinity;

  double get end => math.min(_to, _most);

  static final double _seconds =
      kFocusRevealDuration.inMicroseconds / Duration.microsecondsPerSecond;

  void shift(double distance) {
    _from += distance;
    _to += distance;
    _most += distance;
  }

  @override
  double x(double time) => math.min(
    _most,
    _from +
        (_to - _from) *
            kFocusRevealCurve.transform((time / _seconds).clamp(0.0, 1.0)),
  );

  @override
  double dx(double time) {
    const step = 0.001;
    return (x(time + step) - x(time - step)) / (2 * step);
  }

  @override
  bool isDone(double time) => time >= _seconds;
}

/// The scroll along a [_Glide]. It says at once when it is over, at its end as
/// well as when another scroll takes its place.
class _Gliding extends DrivenScrollActivity {
  _Gliding(
    super.delegate,
    _Glide super.way, {
    required super.vsync,
    required this.onOver,
  }) : super.simulation();

  final VoidCallback onOver;

  @override
  void dispose() {
    onOver();
    super.dispose();
  }
}
