import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

/// The queue a call waits in. Each lane has its own limit, so a slow kind of
/// work cannot hold up the others.
enum ExtensionLane {
  /// Calls that run in a JavaScript runtime.
  js,

  /// Calls that go through the CloudStream bridge.
  cloudstream,

  /// Plain network calls that need no runtime.
  http,
}

/// How many calls each lane runs at once.
@immutable
final class LaneLimits {
  /// Each limit must be at least 1, or the lane would never run anything.
  const LaneLimits({
    required int js,
    required int cloudstream,
    required int http,
  }) : assert(js >= 1, 'the js lane needs a limit of at least 1'),
       assert(cloudstream >= 1, 'the cloudstream lane needs at least 1'),
       assert(http >= 1, 'the http lane needs a limit of at least 1'),
       _js = js,
       _cloudstream = cloudstream,
       _http = http;

  /// The limits for a device of [ramClass]. The js and cloudstream lanes take
  /// theirs from [limits]. The http lane runs 4, 8 or 16 calls at once for a
  /// low, mid or high class.
  factory LaneLimits.forDevice(RuntimeLimits limits, RamClass ramClass) =>
      LaneLimits(
        js: limits.jsConcurrency,
        cloudstream: limits.cs3Concurrency,
        http: switch (ramClass) {
          RamClass.low => 4,
          RamClass.mid => 8,
          RamClass.high => 16,
        },
      );

  final int _js;
  final int _cloudstream;
  final int _http;

  /// The number of calls [lane] runs at once.
  int operator [](ExtensionLane lane) => switch (lane) {
    ExtensionLane.js => _js,
    ExtensionLane.cloudstream => _cloudstream,
    ExtensionLane.http => _http,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LaneLimits &&
          other._js == _js &&
          other._cloudstream == _cloudstream &&
          other._http == _http;

  @override
  int get hashCode => Object.hash(_js, _cloudstream, _http);

  @override
  String toString() =>
      'LaneLimits(js: $_js, cloudstream: $_cloudstream, http: $_http)';
}
