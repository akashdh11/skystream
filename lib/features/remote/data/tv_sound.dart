import 'package:device_levels/device_levels.dart' show DeviceVolume;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The volume of the TV itself, in percent.
abstract interface class TvSound {
  /// Null where apps can't change it: a TV whose sound a receiver makes, say.
  Future<int?> read();

  Future<void> write(int percent);

  /// Each change, by whatever.
  Stream<int> get changes;
}

/// Android's media volume.
final class DeviceTvSound implements TvSound {
  const DeviceTvSound();

  @override
  Future<int?> read() async {
    try {
      if (await DeviceVolume.isFixed()) return null;
      return _percent(await DeviceVolume.read());
    } on Object catch (error) {
      talker.warning('Remote: the volume is not read (${error.runtimeType})');
      return null;
    }
  }

  @override
  Future<void> write(int percent) async {
    try {
      await DeviceVolume.write((percent / 100).clamp(0, 1).toDouble());
    } on Object catch (error) {
      talker.warning('Remote: the volume is not set (${error.runtimeType})');
    }
  }

  @override
  Stream<int> get changes =>
      DeviceVolume.changes.map((level) => (level * 100).round());

  static int? _percent(double? level) =>
      level == null ? null : (level * 100).round();
}
