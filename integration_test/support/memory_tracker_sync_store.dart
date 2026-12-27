/// The trackers' marks in memory (plan 6E, task 6E-5b), which the host tests and
/// the device suites share, as `memory_secure_store.dart` is for their tokens: a
/// suite that signs Home in to Trakt's stand-in needs both, since the app asks
/// the marks who is signed in and reads no secret to find out.
/// The host tests reach it through `test/support/memory_tracker_sync_store.dart`.
library;

import 'package:sky_data/sky_data.dart' show TrackerSyncStore;

/// A [TrackerSyncStore] over a map.
///
/// As the app's, it answers [peek] and [secretsImported] once it is warm, which
/// the data layer sees to at start-up.
final class MemoryTrackerSyncStore implements TrackerSyncStore {
  /// A store holding a copy of [values].
  MemoryTrackerSyncStore([Map<(String, String), String> values = const {}])
    : values = {...values};

  /// What it holds, by service and key.
  final Map<(String, String), String> values;

  bool _warm = false;

  @override
  bool get isWarm => _warm;

  @override
  Future<void> warm() async => _warm = true;

  /// Never: no suite comes from v2.
  @override
  bool get secretsImported => _warmed(() => false);

  @override
  String? peek(String service, String key) =>
      _warmed(() => values[(service, key)]);

  @override
  Future<String?> read(String service, String key) async =>
      values[(service, key)];

  @override
  Future<void> write(String service, String key, String? value) async {
    if (value == null) {
      values.remove((service, key));
    } else {
      values[(service, key)] = value;
    }
  }

  T _warmed<T>(T Function() answer) =>
      _warm ? answer() : throw StateError('the marks are not warm');
}
