import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

/// How a JS runtime's memory limit starts and how far it may be raised
/// (Ruling 2D-7).
@immutable
final class JsMemoryPolicy {
  const JsMemoryPolicy({required this.startMb, required this.safeMaxMb});

  /// The policy for a device's [limits]. The start is the class's start
  /// heap, but never above the safe maximum.
  factory JsMemoryPolicy.forLimits(RuntimeLimits limits) => JsMemoryPolicy(
    startMb: math.min(limits.jsHeapStartMb, limits.jsHeapSafeMaxMb),
    safeMaxMb: limits.jsHeapSafeMaxMb,
  );

  /// The limit, in MB, that a runtime starts with.
  final int startMb;

  /// The most, in MB, that a runtime may be raised to.
  final int safeMaxMb;

  /// The next limit after [limitMb]: double it, up to the safe maximum.
  int raised(int limitMb) => math.min(2 * limitMb, safeMaxMb);

  /// Whether [limitMb] has room to be raised.
  bool canRaise(int limitMb) => limitMb < safeMaxMb;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsMemoryPolicy &&
          other.startMb == startMb &&
          other.safeMaxMb == safeMaxMb;

  @override
  int get hashCode => Object.hash(startMb, safeMaxMb);

  @override
  String toString() =>
      'JsMemoryPolicy(startMb: $startMb, safeMaxMb: $safeMaxMb)';
}
