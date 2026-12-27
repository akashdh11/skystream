import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureRecord,
        ExtensionFailureStore,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamShelf,
        ExtensionLog,
        ExtensionShelf,
        NuvioShelf,
        ShelfView,
        SkyStreamShelf,
        StremioShelf;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioPlatformName;

part 'extension_shelves.g.dart';

/// How long a shelf that nobody looks at is kept: a person who goes from a hub
/// into a title and back finds it as it was.
const Duration kShelfKept = Duration(minutes: 2);

/// How long a shelf waits after a change for the next one: a commit changes up
/// to four tables, and each tells for itself.
const Duration _quiet = Duration(milliseconds: 40);

/// The reader of [system]'s shelf over these stores. It keeps what it made of the
/// lists it read for its next reading.
ExtensionShelf extensionShelfOf(
  ExtensionSystem system, {
  required ExtensionRepositoryStore repositories,
  required ExtensionPluginStore plugins,
  required ExtensionFailureStore failures,
}) => switch (system) {
  ExtensionSystem.skystream => SkyStreamShelf(
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => failures,
  ),
  ExtensionSystem.cloudstream => CloudStreamShelf(
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => failures,
  ),
  ExtensionSystem.nuvio => NuvioShelf(
    platform: nuvioPlatformName(),
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => failures,
  ),
  ExtensionSystem.stremio => StremioShelf(
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => failures,
  ),
};

/// What [system]'s hub shows (plan 6C, R1 and R2): the steps of its first
/// reading, then a whole view after each change of its repositories, its
/// extensions or its failures, and of what was noted as seen, for Nuvio, whose
/// extensions' rows don't say it. No step takes back or moves a row that an
/// earlier one gave.
///
/// While nobody listens, or every listener is paused under another page, it
/// reads nothing and follows nothing. It is freed [kShelfKept] after the last
/// listener went; one that comes back before gets what was there, and then what
/// changed meanwhile.
///
/// A database that fails leaves the last view as it is, and the next change is
/// read again. Before the first view it is this provider's error, and Riverpod
/// makes it anew.
@riverpod
Stream<ShelfView> extensionShelf(Ref ref, ExtensionSystem system) {
  final repositories = ref.watch(extensionRepositoryStoreProvider);
  final plugins = ref.watch(extensionPluginStoreProvider);
  final failures = ref.watch(extensionFailureStoreProvider);
  final shelf = extensionShelfOf(
    system,
    repositories: repositories,
    plugins: plugins,
    failures: failures,
  );
  final follower = _ShelfFollower(system, shelf, (
    repositories,
    plugins,
    failures,
  ), ref.read(extensionLogProvider));
  var kept = ref.keepAlive();
  Timer? freeing;
  ref
    ..onCancel(() {
      follower.stop();
      freeing?.cancel();
      // By its name, for it may be another one by then.
      freeing = Timer(kShelfKept, () => kept.close());
    })
    ..onResume(() {
      freeing?.cancel();
      follower.start();
      // One that was paused for longer has closed its link and lives by its
      // listener alone. Riverpod gives none inside a life-cycle.
      scheduleMicrotask(() {
        if (!ref.mounted) return;
        final before = kept;
        kept = ref.keepAlive();
        before.close();
      });
    })
    ..onDispose(() {
      freeing?.cancel();
      follower.close();
    });
  follower.start();
  return follower.views;
}

/// Reads [shelf] again after each change of [system]'s rows, one reading at a
/// time, each with the last view it gave and the rows as they are.
final class _ShelfFollower {
  _ShelfFollower(this.system, this.shelf, this._stores, this._log);

  final ExtensionSystem system;
  final ExtensionShelf shelf;
  final (ExtensionRepositoryStore, ExtensionPluginStore, ExtensionFailureStore)
  _stores;
  final ExtensionLog _log;

  final StreamController<ShelfView> _views = StreamController();
  final List<StreamSubscription<Object?>> _followed = [];
  StreamSubscription<ShelfView>? _reading;
  Timer? _wait;
  ShelfView? _last;

  /// What the tables gave last.
  List<ExtensionPluginRecord> _plugins = const [];
  List<ExtensionFailureRecord> _failures = const [];

  /// How many of the followed tables haven't given their first rows.
  int _unheard = 0;

  /// Whether a change came while a reading ran.
  bool _again = false;

  Stream<ShelfView> get views => _views.stream;

  /// Follows the rows, and reads once each table has given its first: whatever
  /// is written after that is heard.
  void start() {
    if (_views.isClosed || _followed.isNotEmpty) return;
    final (repositories, plugins, failures) = _stores;
    final hasNotes = system == ExtensionSystem.nuvio;
    _unheard = hasNotes ? 4 : 3;
    if (hasNotes) _follow(repositories.watchSeen(system), (_) {});
    _follow(repositories.watch(system), (_) {});
    _follow(plugins.watch(system), (rows) => _plugins = rows);
    _follow(failures.watch(system: system), (rows) => _failures = rows);
  }

  void _follow<T>(Stream<List<T>> table, void Function(List<T> rows) keep) {
    List<T>? before;
    var heard = false;
    void changed() {
      if (heard) return _changed();
      heard = true;
      if (--_unheard == 0) _read();
    }

    _followed.add(
      table.listen(
        (rows) {
          // The database tells of every write to a table, another system's
          // too.
          if (before case final last? when listEquals(last, rows)) return;
          before = rows;
          keep(rows);
          changed();
        },
        onError: (Object error, StackTrace stack) {
          _failed(error, stack);
          // Its rows of before stand, and the other tables are not held up.
          if (_last != null && !heard) changed();
        },
      ),
    );
  }

  /// Tells of [error] only while there is no view: a provider that has one is
  /// made anew after an error, and would decode every list again.
  void _failed(Object error, StackTrace stack) {
    if (_last == null) return _views.addError(error, stack);
    // By its type alone: its text may quote an address.
    _log(
      '${system.name} shelf: not read (${error.runtimeType})',
      warning: true,
    );
  }

  /// Stops reading and following; [start] goes on from the last view.
  void stop() {
    _wait?.cancel();
    _wait = null;
    _again = false;
    unawaited(_reading?.cancel());
    _reading = null;
    for (final table in _followed) {
      unawaited(table.cancel());
    }
    _followed.clear();
  }

  void close() {
    stop();
    unawaited(_views.close());
  }

  void _changed() {
    // The first reading comes when every table was heard.
    if (_unheard > 0) return;
    if (_reading != null) {
      _again = true;
      return;
    }
    _wait?.cancel();
    _wait = Timer(_quiet, _read);
  }

  void _read() {
    _wait = null;
    _reading = shelf
        .read(last: _last, rows: () => (plugins: _plugins, failures: _failures))
        .listen(
          (view) => _views.add(_last = view),
          onError: _failed,
          onDone: () {
            _reading = null;
            if (!_again) return;
            _again = false;
            _changed();
          },
        );
  }
}
