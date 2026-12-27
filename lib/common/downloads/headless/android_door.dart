import 'dart:async';
import 'dart:isolate';

import 'package:sky_downloads/sky_downloads.dart' show EngineDoor, EngineName;
import 'package:skystream/common/downloads/headless/engine_channel.dart';
import 'package:skystream/common/downloads/headless/engine_name.dart';

/// What the app hears of the engine without a screen, beside the way to it.
abstract interface class HeadlessDoor implements EngineDoor {
  /// Whether an engine has the name now. It may be one that has died.
  bool get isThere;

  /// Has [pauseAll] called when the notification's button was pressed and no
  /// engine was there to hear it. Ends with a call of what this gives.
  void Function() onPauseAll(Future<void> Function() pauseAll);
}

/// The app's way to the engine without a screen: by its name, and through
/// Kotlin when nobody is there (plan 5C, R1).
final class AndroidDoor implements HeadlessDoor {
  AndroidDoor({
    AppChannel? channel,
    this._name = const IsolateName(),
    this._answersWithin = const Duration(seconds: 2),
    this._opensWithin = const Duration(seconds: 40),
  }) : _kotlin = channel ?? AppChannel.app;

  final AppChannel _kotlin;
  final EngineName _name;

  /// How long whoever has the name may take to answer. When that is too short
  /// once, since both engines share a busy thread, Kotlin says where it is.
  final Duration _answersWithin;

  /// How long Kotlin may take. After that it is asked anew.
  final Duration _opensWithin;

  Future<SendPort>? _opening;

  @override
  Stream<SendPort?> get engines =>
      _kotlin.engines.map((isThere) => isThere ? _name.lookUp() : null);

  @override
  bool get isThere => _name.lookUp() != null;

  @override
  void Function() onPauseAll(Future<void> Function() pauseAll) =>
      _kotlin.onPauseAll(pauseAll);

  @override
  Future<SendPort> open() =>
      _opening ??= _open().whenComplete(() => _opening = null);

  Future<SendPort> _open() async {
    if (await _whoIsThere() case final engine?) return engine;
    await _kotlin.open().timeout(_opensWithin);
    return _name.lookUp() ?? (throw StateError('No engine has come.'));
  }

  /// The engine that has the name, if it lives. The name stays there when its
  /// engine has died, and an order to a dead one waits for nothing.
  Future<SendPort?> _whoIsThere() async {
    final engine = _name.lookUp();
    if (engine == null) return null;
    final answer = ReceivePort();
    engine.send(['there', answer.sendPort]);
    try {
      await answer.first.timeout(_answersWithin);
      return engine;
    } on TimeoutException {
      return null;
    } finally {
      answer.close();
    }
  }
}
