import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show PlaybackState;

import '../application/playback_notifier.dart';

/// Whether the film stands still for want of data, long enough to say so: what
/// the spinner goes by. It comes [after] the wait has begun, since most seeks
/// land sooner, and goes at once.
///
/// It listens to [playback] only while somebody listens to it.
final class WaitSign extends ChangeNotifier implements ValueListenable<bool> {
  WaitSign(this.playback);

  static const after = Duration(milliseconds: 500);

  final PlaybackNotifier playback;
  Timer? _timer;
  bool _value = false;

  @override
  bool get value => _value;

  /// Without a first picture the start-up view stands there, and says more. But
  /// not while the film that has had one opens again.
  bool get _waits {
    if (playback.opensAgain) return !playback.value.paused;
    final now = playback.engine.current;
    return playback.value.pictured &&
        now.state == PlaybackState.buffering &&
        !now.paused;
  }

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      playback.addListener(_changed);
      _follow();
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    playback.removeListener(_changed);
    _timer?.cancel();
    _timer = null;
    _value = false;
  }

  void _changed() {
    final before = _value;
    _follow();
    if (_value != before) notifyListeners();
  }

  void _follow() {
    if (_waits) {
      _timer ??= Timer(after, _onLong);
      return;
    }
    _timer?.cancel();
    _timer = null;
    _value = false;
  }

  void _onLong() {
    _value = true;
    notifyListeners();
  }

  @override
  void dispose() {
    playback.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }
}
