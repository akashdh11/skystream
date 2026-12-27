import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/animation.dart' show Curve, Curves;
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:sky_player_mpv/osd.dart';

import 'osd_host.dart' show OsdLayer, OsdView;

/// A layer that takes a moment to come and to go, where anything may move.
abstract interface class OsdMoves implements OsdView {
  /// Null for what comes and goes at once.
  OsdMotion? get motion;

  /// [scene] with so much of it there, from 0 to 1.
  OsdScene moved(OsdScene scene, double there);
}

/// A layer that is a part of [on] and is drawn more often: what turns in the
/// panel. It is where that one is while it comes, and has no way of its own.
abstract interface class OsdRides implements OsdView {
  OsdLayer get on;
}

/// How a layer moves, as it does in the app's own window.
enum OsdMotion {
  /// The bars (`PlayerFade`).
  fade,

  /// The options panel (`PlayerPanel`).
  slide;

  static const time = Duration(milliseconds: 200);

  Curve way({required bool comes}) => switch (this) {
    fade => Curves.linear,
    slide => comes ? Curves.fastOutSlowIn : Curves.fastOutSlowIn.flipped,
  };
}

/// How much of a layer is there while it comes and goes.
final class OsdWay {
  OsdWay(this._view, {required this._onStep});

  final OsdMoves _view;

  /// Asks for the next picture.
  final VoidCallback _onStep;

  /// No more pictures than a layer is drawn.
  static const _step = Duration(milliseconds: 34);
  Timer? _steps;

  /// Since it was last turned round, and how much was there then.
  late final _since = clock.stopwatch()..start();
  double _from = 0;
  double _there = 0;
  bool _comes = false;
  OsdScene? _last;

  /// What is drawn for [scene]. Once that is null it is the last one, until
  /// nothing of it is left. At once, unless it [moves].
  OsdScene? on(OsdScene? scene, {required bool moves}) {
    final last = scene ?? _last;
    if (last == null || !moves) return _end(scene);
    final comes = scene != null;
    if (comes != _comes) {
      _comes = comes;
      _from = _there;
      _since.reset();
    }
    final to = comes ? 1.0 : 0.0;
    // The first picture has a step behind it already: without one it is empty.
    final part =
        (_since.elapsed + _step).inMicroseconds /
        (OsdMotion.time.inMicroseconds * (to - _from).abs());
    if (part >= 1) return _end(scene);
    final way = (_view.motion ?? OsdMotion.fade).way(comes: comes);
    _there = _from + (to - _from) * way.transform(part);
    _last = last;
    _steps ??= Timer.periodic(_step, _next);
    return _view.moved(last, _there);
  }

  /// A picture that goes wrong never gets to the end, so this has one of its own,
  /// with a last picture: an app that stood still for so long is only half way.
  void _next(Timer steps) {
    if (_since.elapsed >= OsdMotion.time * 4) {
      steps.cancel();
      _steps = null;
    }
    _onStep();
  }

  /// [scene], which rides on this one, where that is now.
  OsdScene carry(OsdScene scene) =>
      _there < 1 ? _view.moved(scene, _there) : scene;

  OsdScene? _end(OsdScene? scene) {
    _steps?.cancel();
    _steps = null;
    _last = scene;
    _comes = scene != null;
    _from = _there = _comes ? 1 : 0;
    return scene;
  }

  /// Ends the way it is on. What was made for another screen has no place on
  /// this one.
  void end() => _end(_comes ? _last : null);
}
