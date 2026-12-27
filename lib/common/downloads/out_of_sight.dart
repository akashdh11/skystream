/// What goes on while the app is out of sight, and what rests (plan 5D, R13 and
/// R15).
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, ValueNotifier, defaultTargetPlatform;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Pausable;

part 'out_of_sight.g.dart';

/// Whether the extensions rest whenever the app is out of sight, and the
/// searches for a download's link with them.
///
/// On a computer they don't while a download is at work ([downloadsGoOn]): a
/// window is minimized there for a whole night, and the season is to be there in
/// the morning.
@Riverpod(keepAlive: true)
bool restsOutOfSight(Ref ref) => switch (defaultTargetPlatform) {
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => false,
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => true,
};

/// Whether a download is at work: it runs, or waits for its turn, for a link or
/// for the network. One that is paused, has failed or is done isn't.
///
/// The download manager writes it. Whoever listens to it makes no manager, so
/// that nothing is opened or read for it as the app starts; until there is a
/// manager nothing is at work. It holds nothing, so nobody has to dispose it: the
/// manager's last word can come after the end of whoever listens.
@Riverpod(keepAlive: true)
Raw<ValueNotifier<bool>> downloadsGoOn(Ref ref) => ValueNotifier(false);

/// Whether one of them runs, or tries a busy site again: that passes, and the
/// engine gives up after about an hour. One that waits for anything else doesn't.
/// The download manager writes it too, and [downloadsGoOn] says how. A computer
/// stays awake by it (plan 5D, 5D-10).
@Riverpod(keepAlive: true)
Raw<ValueNotifier<bool>> downloadsRun(Ref ref) => ValueNotifier(false);

/// Rests while the app is out of sight and no download is at work, and only then:
/// it also begins to rest, or comes back, when that changes meanwhile. What it
/// stands for is paused and resumed once each time.
final class RestsWithoutDownloads implements Pausable {
  RestsWithoutDownloads(this._inner, this._isAtWork) {
    _isAtWork.addListener(_look);
  }

  final Pausable _inner;
  final ValueListenable<bool> _isAtWork;
  bool _isOutOfSight = false;
  bool _isResting = false;

  @override
  void pause() {
    _isOutOfSight = true;
    _look();
  }

  @override
  void resume() {
    _isOutOfSight = false;
    _look();
  }

  /// Hears of no download any more. What it stands for stays as it is.
  void close() => _isAtWork.removeListener(_look);

  void _look() {
    final rests = _isOutOfSight && !_isAtWork.value;
    if (rests == _isResting) return;
    _isResting = rests;
    rests ? _inner.pause() : _inner.resume();
  }
}
