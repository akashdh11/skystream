/// Tells the rows of a long page when it rests, so that the ones a fast scroll
/// only passes ask for nothing (plan 3S, decision 21).
library;

import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show VoidCallback;

/// Whether a page rests: no step of a scroll for [after]. The page says of each
/// step that it [moved], and a row asks through [whenAtRest].
///
/// A held Down on a TV and a fling move at every frame or two, so nothing is
/// asked until they are over. A page nobody has scrolled rests from the start.
class PageRest {
  PageRest({this.after = const Duration(milliseconds: 150)});

  /// How long after its last step the page rests: longer than a held key takes
  /// between two presses, and too short to be noticed before a row's titles.
  final Duration after;

  Timer? _timer;

  /// What waits for the rest, in the order it came.
  final _waiting = <Object, VoidCallback>{};

  /// The page has scrolled a step.
  void moved() {
    _timer?.cancel();
    _timer = Timer(after, () {
      _timer = null;
      final due = [..._waiting.values];
      _waiting.clear();
      for (final ask in due) {
        ask();
      }
    });
  }

  /// Calls [ask] now if the page rests, else once it does. What it returns
  /// takes that back, and does nothing after the call.
  VoidCallback whenAtRest(VoidCallback ask) {
    if (_timer == null) {
      ask();
      return () {};
    }
    final key = Object();
    _waiting[key] = ask;
    return () => _waiting.remove(key);
  }

  /// The page is gone: nothing that waits is called.
  void dispose() {
    _timer?.cancel();
    _waiting.clear();
  }
}
