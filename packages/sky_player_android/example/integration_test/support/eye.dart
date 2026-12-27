import 'dart:developer';
import 'dart:math';

import 'package:flutter/services.dart';

import 'party_rows.dart';

const _device = MethodChannel('dev.akash.skyplayer.example/device');
const _pictures = BasicMessageChannel<Object?>(
  'dev.akash.skyplayer.example/pictures',
  StandardMessageCodec(),
);

/// Reads the picture off the screen, and hears from Media3 when each one is due
/// there. `EyeProbe.kt` answers.
final class ScreenEye implements PartyEye {
  ScreenEye._();

  static Future<ScreenEye> open() async {
    final eye = ScreenEye._();
    _pictures.setMessageHandler(
      (picture) async => eye._add((picture! as List).cast<int>()),
    );
    await _device.invokeMethod<void>('openEye');
    return eye;
  }

  /// The place in the film of the last pictures, and when each was due by the
  /// system's clock, in microseconds. Media3 tells it up to 50 ms ahead.
  final _due = <({int place, int at})>[];

  void _add(List<int> picture) {
    final [place, at] = picture;
    _due.add((place: place, at: at));
    if (_due.length > 16) _due.removeAt(0);
  }

  /// Another film is opened: what was seen says nothing about it.
  void forget() => _due.clear();

  @override
  Future<int?> number() => _device.invokeMethod<int>('number');

  @override
  ({Duration place, double rate})? clock() {
    final now = Timeline.now;
    final index = _due.lastIndexWhere((it) => it.at <= now);
    if (index < 0) return null;
    final last = _due[index];
    final since = now - last.at;
    // How far apart they are, by the one before or the one after.
    final next = index + 1 < _due.length ? _due[index + 1] : null;
    final other = next ?? (index > 0 ? _due[index - 1] : null);
    final apart = other == null ? 0 : (other.place - last.place).abs();
    // The next one isn't there when it should be: the picture stands.
    if (apart == 0 || apart > 100000 || since > apart * 1.5) {
      return (place: Duration(microseconds: last.place), rate: 0);
    }
    final took = (other!.at - last.at).abs();
    final rate = took == 0 ? 1.0 : apart / took;
    final further = min(since * rate, apart.toDouble());
    return (
      place: Duration(microseconds: last.place + further.round()),
      rate: rate,
    );
  }
}
