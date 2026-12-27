/// The site checks that the start-up view reads, as a test says them.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:skystream/common/extensions/host_checks.dart';

/// Checks that are there at once. The app's own open a file before they are, and
/// a widget test can't wait for that.
class StandInHostChecks implements HostChecks {
  final _changes = StreamController<void>.broadcast();
  final List<HostCheck> _met = [];

  /// Each host that [verify] was asked for.
  final List<String> verified = [];

  /// Whether whoever asked for the last of them still waits for it.
  bool Function()? stillWanted;

  /// Whether a host clears once somebody has seen to it.
  FutureOr<bool> Function(String host) clears = (_) => true;

  /// [source]'s request met [host]'s check, which stands at [state], just now or
  /// [ago].
  void met(
    String host, {
    required String source,
    HostCheckState state = HostCheckState.checking,
    Duration ago = Duration.zero,
  }) {
    final now = DateTime.now().subtract(ago);
    _met
      ..removeWhere((check) => check.host == host)
      ..add(
        HostCheck(
          host: host,
          state: state,
          // By the test's own time, in which the page counts its seconds.
          since: clock.now().subtract(ago),
          metAt: now,
          sources: {source},
        ),
      );
    _changes.add(null);
  }

  @override
  Stream<void> get changes => _changes.stream;

  @override
  HostCheck? latestFor(String checkSource, {required DateTime since}) =>
      this.since(since, sources: {checkSource}).lastOrNull;

  @override
  List<HostCheck> since(DateTime since, {Set<String>? sources}) => [
    for (final check in _met)
      if (!check.metAt.isBefore(since) &&
          (sources == null || sources.any(check.metBy)))
        check,
  ];

  @override
  Future<bool> verify(String host, {bool Function()? stillWanted}) async {
    verified.add(host);
    this.stillWanted = stillWanted;
    return clears(host);
  }

  @override
  void unsilence(String host) {}
}
