import 'dart:async';

import 'package:skystream/features/player/data/system_volume.dart';

/// The platform's media volume, faked.
///
/// A handset has its volume here and not in the engine: this is where the level
/// a viewer chose lands.
class FakeSystemVolume implements SystemVolume {
  /// Starts at full, which is where the engine's own default of 100 % puts the
  /// joined level. A fake that started halfway would make every relative
  /// gesture in these tests start from a different place than it does on a
  /// device.
  double level = 1;
  final StreamController<double> _changes =
      StreamController<double>.broadcast();
  bool disposed = false;

  /// Every level this app has written, in order.
  final List<double> writes = <double>[];

  int reads = 0;

  @override
  Future<double?> read() async {
    reads++;
    return level;
  }

  @override
  Future<void> write(double value) async {
    level = value;
    writes.add(value);
  }

  @override
  Stream<double> get changes => _changes.stream;

  /// Android's isVolumeFixed: Chromebooks, some TV boxes.
  bool fixed = false;

  @override
  Future<bool> isFixed() async => fixed;

  /// Every player-shown call, in order.
  final List<bool> shown = <bool>[];

  @override
  Future<void> setPlayerShown(bool value) async => shown.add(value);

  /// The hardware rocker, which moves the stream with no call from the app.
  void rocker(double value) {
    level = value;
    _changes.add(value);
  }

  @override
  void dispose() {
    disposed = true;
    unawaited(_changes.close());
  }
}
