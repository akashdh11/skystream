import 'package:meta/meta.dart';

import 'ram_class.dart';
import 'runtime_limits.dart';

/// What the app knows about the device it runs on: the facts that class it by
/// RAM and set its [limits].
@immutable
final class DeviceFacts {
  const DeviceFacts({
    required this.isTv,
    required this.isDesktopOs,
    required this.osLowRamFlag,
    required this.is32BitUserland,
    required this.totalRamMb,
  });

  /// True on a television or a TV box.
  final bool isTv;

  /// True on macOS, Windows or Linux.
  final bool isDesktopOs;

  /// Android's own low-RAM verdict, `ActivityManager.isLowRamDevice()`. When
  /// it is set, the device is [RamClass.low] whatever its RAM.
  final bool osLowRamFlag;

  /// True when the app runs as a 32-bit process, as it does on many cheap TV
  /// sticks. It changes neither [ramClass] nor [limits].
  final bool is32BitUserland;

  /// Total RAM, in MB. It is never unknown here: when the platform reports
  /// none, whoever builds the facts supplies a stand-in.
  final int totalRamMb;

  /// The OEM's low-RAM flag decides first; without it, [totalRamMb] does.
  RamClass get ramClass =>
      osLowRamFlag ? RamClass.low : RamClass.fromTotalMb(totalRamMb);

  /// Whether the device is of the low RAM class, whatever kind it is: a cheap
  /// TV stick or an old phone. The player reads it: nothing moves over the
  /// picture there, and the seek bar does not draw what is loaded.
  bool get isWeak => ramClass == RamClass.low;

  /// Whether the device is TV-low: a TV of the low RAM class, the OEM-flagged
  /// included, whatever else it is (plan 3E, Ruling 3E-24). TV-low's one
  /// predicate (plan 3G, Ruling 3G-13), which Home and Search read: there
  /// Home's page and Search's results build no rail beyond their view (lever
  /// 1; plan 3G, Ruling 3G-20), and Home's hero decodes each backdrop at
  /// [kTvLowBackdropDecodeScale] (lever 2).
  bool get isTvLow => isTv && isWeak;

  /// The limits for this device's [ramClass] and [totalRamMb], a TV's on a TV
  /// ([isTv]): TV-low ([isTvLow]) has an image cache cap of its own (plan 3E,
  /// N9).
  RuntimeLimits get limits => RuntimeLimits.forDevice(
    ramClass: ramClass,
    totalRamMb: totalRamMb,
    isTv: isTv,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceFacts &&
          other.isTv == isTv &&
          other.isDesktopOs == isDesktopOs &&
          other.osLowRamFlag == osLowRamFlag &&
          other.is32BitUserland == is32BitUserland &&
          other.totalRamMb == totalRamMb;

  @override
  int get hashCode =>
      Object.hash(isTv, isDesktopOs, osLowRamFlag, is32BitUserland, totalRamMb);

  /// One line for the session log, such as
  /// `TV · 1024 MB · low · 32-bit · low-RAM flag`.
  ///
  /// The parts, in order:
  /// - the kind: `TV` when [isTv], else `desktop` when [isDesktopOs], else
  ///   `mobile`, a phone or a tablet, which the facts do not tell apart;
  /// - the RAM, as `<totalRamMb> MB`;
  /// - the [ramClass], so a flagged device reads `low` whatever its RAM;
  /// - `32-bit`, only when [is32BitUserland];
  /// - `low-RAM flag`, only when [osLowRamFlag].
  @override
  String toString() => [
    if (isTv) 'TV' else if (isDesktopOs) 'desktop' else 'mobile',
    '$totalRamMb MB',
    ramClass.name,
    if (is32BitUserland) '32-bit',
    if (osLowRamFlag) 'low-RAM flag',
  ].join(' · ');
}
