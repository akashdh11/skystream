/// A computer stays awake while it downloads (plan 5D, 5D-10).
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/app/desktop/linux_awake.dart';
import 'package:skystream/app/desktop/system_awake.dart';
import 'package:skystream/app/desktop/windows_awake.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'awake.g.dart';

/// This computer's own, or null on a phone and a TV.
@Riverpod(keepAlive: true)
SystemAwake? systemAwake(Ref ref) => switch (defaultTargetPlatform) {
  TargetPlatform.macOS => const MacAwake(),
  TargetPlatform.windows => WindowsAwake(),
  TargetPlatform.linux => LinuxAwake(),
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => null,
};

/// Holds [SystemAwake] while a download runs or tries a busy site again, and for
/// [patience] longer while one waits: for its turn, a link or the network. With
/// nothing to do it lets go at once.
final class AwakeForDownloads {
  AwakeForDownloads(
    this._system, {
    required this._isAtWork,
    required this._isRunning,
  }) {
    _isAtWork.addListener(_look);
    _isRunning.addListener(_look);
    _look();
  }

  /// A network that is gone for longer doesn't come back because the computer is
  /// awake.
  static const Duration patience = Duration(minutes: 5);

  /// How often the system is asked again while it is held: the charger may have
  /// been pulled out or put in, or it may have failed. Many a laptop sleeps after
  /// five minutes.
  static const Duration again = Duration(minutes: 2);

  final SystemAwake _system;
  final ValueListenable<bool> _isAtWork;
  final ValueListenable<bool> _isRunning;

  Timer? _waiting;
  bool _hasWaited = false;

  /// Runs while the system is held.
  Timer? _asking;

  /// What the system was told last. One order waits for the one before.
  Future<void> _told = Future.value();

  void _look() {
    final runs = _isRunning.value;
    final waits = !runs && _isAtWork.value;
    if (!waits) {
      _waiting?.cancel();
      _waiting = null;
      _hasWaited = false;
    } else if (!_hasWaited) {
      _waiting ??= Timer(patience, () {
        _hasWaited = true;
        _look();
      });
    }
    final holds = runs || waits && !_hasWaited;
    if (holds == (_asking != null)) return;
    _asking?.cancel();
    _asking = holds ? Timer.periodic(again, (_) => _tell(_system.hold)) : null;
    _tell(holds ? _system.hold : _system.release);
  }

  void _tell(Future<void> Function() order) {
    _told = _told.then((_) => order()).catchError((Object error) {
      talker.warning(
        'Downloads: the computer was not kept awake: ${error.runtimeType}',
      );
    });
  }

  /// Lets go, and hears of no download any more.
  void close() {
    _isAtWork.removeListener(_look);
    _isRunning.removeListener(_look);
    _waiting?.cancel();
    if (_asking == null) return;
    _asking?.cancel();
    _asking = null;
    _tell(_system.release);
  }
}
