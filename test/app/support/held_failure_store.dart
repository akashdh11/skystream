// The extensions' failure rows over a test's database, which a test can hold
// or fail (plan 2J-5): the joins' and the searchable-providers view's tests
// time their reads and writes against a runtime rebuilt, or a view's first
// value, with it.
import 'dart:async' show Completer;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureRecord, ExtensionFailureStore;

/// The real failure store over its database, whose [list]s and [record]s a
/// test can hold, and whose [list]s it can fail.
final class HeldFailureStore extends ExtensionFailureStore {
  HeldFailureStore(super.db);

  /// While set, each [list] waits for it.
  Completer<void>? holdLists;

  /// When set, each [list] fails with it.
  Object? listError;

  /// While set, each [record] waits for it before it writes: a write already
  /// begun lands when the hold is released.
  Completer<void>? holdRecords;

  /// How many [record]s are waiting for [holdRecords].
  int recordsWaiting = 0;

  @override
  Future<List<ExtensionFailureRecord>> list({ExtensionSystem? system}) async {
    await holdLists?.future;
    final error = listError;
    if (error != null) throw error;
    return super.list(system: system);
  }

  @override
  Future<void> record(
    ExtensionId id,
    String kind,
    String message, {
    String? appVersion,
    bool ifNone = false,
  }) async {
    if (holdRecords case final hold?) {
      recordsWaiting++;
      await hold.future;
      recordsWaiting--;
    }
    await super.record(
      id,
      kind,
      message,
      appVersion: appVersion,
      ifNone: ifNone,
    );
  }
}
