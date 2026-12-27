/// How far the downloads that run have come, from one moment to the next (plan
/// 5B, R17). It stays in memory: the database only hears of a new phase.
library;

import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_downloads/sky_downloads.dart'
    show ExecutorState, StateRunning;

part 'download_ticks.g.dart';

/// The numbers of one download now.
@immutable
final class DownloadTick {
  const DownloadTick({
    this.bytes,
    this.total,
    this.isTotalGuess = false,
    this.speed,
    this.timeLeft,
  });

  /// What [state] says of them.
  factory DownloadTick.of(ExecutorState state) => DownloadTick(
    bytes: state.bytes,
    total: state.total,
    isTotalGuess: state.isSizeGuess,
    speed: state is StateRunning ? state.speed : null,
    timeLeft: state is StateRunning ? state.timeLeft : null,
  );

  /// How much has arrived, and how much it is in all, where that is known.
  final int? bytes;
  final int? total;

  /// Whether [total] is a guess, as a stream's is.
  final bool isTotalGuess;

  /// Bytes a second, and how long it still takes: only of one that runs.
  final int? speed;
  final Duration? timeLeft;

  /// The same without how fast it is.
  DownloadTick get atRest =>
      DownloadTick(bytes: bytes, total: total, isTotalGuess: isTotalGuess);

  @override
  bool operator ==(Object other) =>
      other is DownloadTick &&
      other.bytes == bytes &&
      other.total == total &&
      other.isTotalGuess == isTotalGuess &&
      other.speed == speed &&
      other.timeLeft == timeLeft;

  @override
  int get hashCode => Object.hash(bytes, total, isTotalGuess, speed, timeLeft);

  @override
  String toString() => 'DownloadTick($bytes of $total, $speed, $timeLeft)';
}

/// The numbers of every download that runs or did in this run of the app, by
/// task id. Each listener hears of its own download alone.
class DownloadTicks {
  final Map<String, DownloadTick> _now = {};
  final Map<String, Set<void Function()>> _listeners = {};

  /// Told whether anybody listens, when that changes.
  void Function({required bool wanted})? onWanted;
  bool _saidWanted = false;

  /// Whether anybody listens. The executor counts nothing while nobody does.
  bool get isWanted => _listeners.isNotEmpty;

  /// The numbers of the download [id], or null when it has none: its row says
  /// how far it was.
  DownloadTick? operator [](String id) => _now[id];

  /// Keeps [tick] for the download [id], or none for null, and tells those who
  /// listen to it when that is a change.
  void put(String id, DownloadTick? tick) {
    if (_now[id] == tick) return;
    if (tick == null) {
      _now.remove(id);
    } else {
      _now[id] = tick;
    }
    for (final tell in [...?_listeners[id]]) {
      tell();
    }
  }

  /// Calls [tell] at each change of the download [id], until the answer is
  /// called.
  void Function() listen(String id, void Function() tell) {
    // A closure of its own, so that one listener can listen twice.
    void own() => tell();
    (_listeners[id] ??= {}).add(own);
    _sayWanted();
    return () {
      final those = _listeners[id];
      if (those == null || !those.remove(own)) return;
      if (those.isEmpty) _listeners.remove(id);
      _sayWanted();
    };
  }

  /// Says it when the present task is over: a page that stops listening and
  /// starts again at once is no news.
  void _sayWanted() => scheduleMicrotask(() {
    if (_saidWanted == isWanted) return;
    _saidWanted = isWanted;
    if (!isWanted) {
      // How fast it was will be long past when somebody looks again.
      _now.updateAll((_, tick) => tick.atRest);
    }
    onWanted?.call(wanted: isWanted);
  });
}

/// The app's one [DownloadTicks].
@Riverpod(keepAlive: true)
DownloadTicks downloadTicks(Ref ref) => DownloadTicks();

/// The numbers of the download with a task id, or null when it has none. While
/// it is listened to, the executor counts. A page that another one lies over
/// doesn't listen: its listeners rest until it shows again.
@riverpod
class DownloadTickNotifier extends _$DownloadTickNotifier {
  @override
  DownloadTick? build(String id) {
    final ticks = ref.watch(downloadTicksProvider);
    void follow() => state = ticks[id];
    void Function()? stop = ticks.listen(id, follow);
    void rest() {
      stop?.call();
      stop = null;
    }

    ref
      ..onCancel(rest)
      ..onResume(() {
        stop ??= ticks.listen(id, follow);
        // Nothing may change while a page only begins to listen.
        scheduleMicrotask(() {
          if (ref.mounted) follow();
        });
      })
      ..onDispose(rest);
    return ticks[id];
  }
}
