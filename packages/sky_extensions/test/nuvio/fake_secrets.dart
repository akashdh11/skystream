// A secure store in memory for the tests of what Nuvio's scrapers keep (plan 6G,
// 6G-R1), which can be as bad as a platform's. Every value in it is made up, and
// nothing here prints one.

import 'dart:async';

import 'package:sky_data/sky_data.dart' show SecureStore;

/// A [SecureStore] over a map, which refuses, stays silent, forgets or stops on
/// demand.
final class FakeSecrets implements SecureStore {
  /// What it holds, by name. A test compares it as truth values.
  final Map<String, String> held = {};

  /// The calls it was asked, `read`, `write` or `delete`, those that failed too.
  final List<String> calls = [];

  /// Whether every call fails, as a Mac build without its entitlement has it.
  bool refuses = false;

  /// Whether writes alone fail.
  bool refusesWrites = false;

  /// Whether a write says that it is done, and keeps nothing.
  bool forgets = false;

  /// While set, no call is answered before it completes.
  Completer<void>? silence;

  /// Called at the start of each call: a test stops the app there, or does
  /// something in between.
  FutureOr<void> Function(String call)? before;

  int count(String call) => calls.where((asked) => asked == call).length;

  Future<T> _asked<T>(String call, T Function() land) async {
    calls.add(call);
    await before?.call(call);
    if (silence case final silence?) await silence.future;
    if (refuses || (refusesWrites && call == 'write')) {
      throw StateError('the fake store refuses');
    }
    return land();
  }

  @override
  Future<String?> read(String key) => _asked('read', () => held[key]);

  @override
  Future<void> write(String key, String value) => _asked('write', () {
    if (!forgets) held[key] = value;
  });

  @override
  Future<void> delete(String key) => _asked('delete', () => held.remove(key));
}
