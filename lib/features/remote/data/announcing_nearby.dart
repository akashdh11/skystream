import 'dart:convert';

import 'package:flutter/foundation.dart' show protected, visibleForTesting;
import 'package:skystream/features/remote/domain/nearby.dart';

/// Takes back what was announced.
typedef TakeBack = Future<void> Function();

/// [Nearby] on a computer, which is steered and looks for nobody.
///
/// Announcing and taking back happen one after the other, whoever asks for the
/// next thing meanwhile.
abstract base class AnnouncingNearby implements Nearby {
  TakeBack? _takeBack;
  Future<void> _last = Future.value();

  /// Has the system announce it. Ends once the system has taken it. Whatever
  /// goes wrong means that the system has no such service.
  @protected
  Future<TakeBack> say({
    required String name,
    required String id,
    required int port,
  });

  @override
  Future<void> announce({
    required String name,
    required String id,
    required int port,
  }) => _inTurn(() async {
    await _end();
    try {
      _takeBack = await say(name: serviceNameOf(name), id: id, port: port);
    } on Object {
      throw NearbyFault.unavailable;
    }
  });

  @override
  Future<void> withdraw() => _inTurn(_end);

  Future<void> _end() async {
    final takeBack = _takeBack;
    _takeBack = null;
    await takeBack?.call();
  }

  Future<void> _inTurn(Future<void> Function() act) {
    final mine = _last.then((_) => act());
    _last = mine.then((_) {}, onError: (Object _) {});
    return mine;
  }

  @override
  Stream<List<NearbyHost>> find() => Stream.value(const []);
}

/// What a service can be called: 63 bytes at most (RFC 6763, 4.1.1), and no
/// control characters. The systems refuse a longer name instead of cutting it.
@visibleForTesting
String serviceNameOf(String name) {
  final plain = name.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').trim();
  final kept = StringBuffer();
  var bytes = 0;
  for (final rune in plain.runes) {
    final sign = String.fromCharCode(rune);
    bytes += utf8.encode(sign).length;
    if (bytes > 63) break;
    kept.write(sign);
  }
  final cut = '$kept'.trim();
  return cut.isEmpty ? 'SkyStream' : cut;
}
