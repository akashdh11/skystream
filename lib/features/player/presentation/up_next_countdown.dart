import 'dart:async';

import 'package:flutter/foundation.dart';

/// The seconds until the next episode starts by itself, one step at a time. It
/// waits while [waits]: whoever pauses at the credits is reading the card. The
/// button that skips a part counts its first seconds by one, too.
///
/// Whoever shows the card makes one and disposes of it with the card. [onEnd] is
/// called at most once, and never after [stop].
final class UpNextCountdown extends ValueNotifier<int> {
  UpNextCountdown(super.seconds, {required this.onEnd, bool waits = false})
    : _waits = waits {
    _run();
  }

  final VoidCallback onEnd;

  Timer? _tick;
  bool _over = false;

  bool get waits => _waits;
  bool _waits;
  set waits(bool waits) {
    if (waits == _waits) return;
    _waits = waits;
    _run();
  }

  /// Counts [seconds] once more.
  void begin(int seconds) {
    if (_over) return;
    value = seconds;
    _run();
  }

  /// The viewer has answered.
  void stop() {
    _over = true;
    _tick?.cancel();
  }

  void _run() {
    _tick?.cancel();
    if (_waits || _over) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      value--;
      if (value > 0) return;
      stop();
      onEnd();
    });
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
