import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';

/// A glide of a page to a place of its own, which goes on where it is when the
/// page's offset is corrected on its way.
///
/// Flutter's own (`ScrollPosition.animateTo`) goes through the places that it
/// reckoned as it began. A page whose offset is corrected meanwhile, as a row above
/// what is in view comes or goes (`ScrollPosition.correctBy`), would be back at the
/// old ones a frame later, and jump by the row. So whoever corrects it says so here
/// ([corrected]).
abstract final class PageGlide {
  static final Expando<_Glide> _glides = Expando('PageGlide');

  /// Glides [position] to [to] over [duration] along [curve].
  static void start(
    ScrollPosition position,
    double to, {
    required Duration duration,
    required Curve curve,
  }) => _go(position, (to: to, duration: duration, way: _Way(curve)));

  static void _go(ScrollPosition position, _Glide glide) {
    _glides[position] = glide;
    unawaited(
      position
          .animateTo(
            glide.to,
            duration: glide.duration * (1 - glide.way.since),
            curve: glide.way,
          )
          .whenComplete(() {
            // A finger, another glide or its own end: this one is over.
            if (identical(_glides[position], glide)) _glides[position] = null;
          }),
    );
  }

  /// Says that the frame being built moves the offset of [position] by [by],
  /// before it does, as something [at] down the page comes or goes. A glide under
  /// way goes on from there once the frame is done: to its place, which has moved
  /// too where it lies below that.
  static void corrected(
    ScrollPosition position,
    double by, {
    required double at,
  }) {
    final glide = _glides[position];
    if (glide == null) return;
    final now = glide.way.now;
    final to = glide.to > at ? glide.to + by : glide.to;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!identical(_glides[position], glide)) return;
      // Its last moment is too short to glide.
      if (now > .99) return position.jumpTo(_within(position, to));
      _go(position, (
        to: _within(position, to),
        duration: glide.duration,
        way: _Way(glide.way.curve, since: now),
      ));
    }, debugLabel: 'PageGlide.corrected');
  }

  static double _within(ScrollPosition position, double to) =>
      clampDouble(to, position.minScrollExtent, position.maxScrollExtent);
}

/// Where a glide goes, how long all of it takes, and how.
typedef _Glide = ({double to, Duration duration, _Way way});

/// What is left of [curve] from [since] on, a part of its time: a glide that begins
/// anew half way goes on as fast as it was. It notes how far it has come ([now]).
class _Way extends Curve {
  _Way(this.curve, {this.since = 0});

  final Curve curve;
  final double since;

  /// How far it was as it was last asked: a curve has nothing that changes.
  final _Last _last = _Last();

  /// How much of all its time is over.
  double get now => since + _last.at * (1 - since);

  @override
  double transformInternal(double t) {
    _last.at = t;
    final from = curve.transform(since);
    final left = 1 - from;
    return left == 0 ? 1 : (curve.transform(now) - from) / left;
  }
}

class _Last {
  double at = 0;
}
