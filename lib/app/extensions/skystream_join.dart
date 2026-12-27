import 'dart:async' show StreamSubscription, unawaited;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureStore,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        SettledSettings;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionCancelled,
        ExtensionLog,
        SkyStreamPluginSource,
        SkyStreamRuntime;
import 'package:skystream/app/extensions/runtime_join.dart';
import 'package:skystream/common/riverpod/provider_failure.dart';

/// What makes sources of the installed rows for a [SkyStreamJoin]:
/// [SkyStreamPluginSource.readAll], or a test's hold on it.
@visibleForTesting
typedef SkyStreamSourcesReader = Future<List<SkyStreamPluginSource>> Function(
  List<(ExtensionPluginRecord, String?)> rows, {
  required String pluginRoot,
  ExtensionLog? log,
});

/// What the join compares of an installed row: its id, version, switch,
/// custom base URL and repository.
typedef _RowKey = (String, String?, bool, String?, String?);

/// One installed row and its details, as
/// [ExtensionPluginStore.installedWithDetails] reads them.
typedef _InstalledRow = (ExtensionPluginRecord, String?);

/// What a read of the installed rows makes: the enabled rows it read, by
/// id, and the sources made of them, which leave out a row whose details
/// cannot be read.
typedef _Read = ({
  List<ExtensionId> enabled,
  List<SkyStreamPluginSource> sources,
});

/// The app's side of one SkyStream runtime, from start-up's
/// [SkyStreamJoin.attach] to its [SkyStreamJoin.dispose] (plan 2H-5, Rulings
/// 2H-1 and 2H-2): the installed plugins, registered on it from their rows as
/// they change. Rows are the truth: a catalog writes them, and never
/// registers.
///
/// - **Each change** of the installed SkyStream rows in the store (an
///   install, an update, an uninstall, a switch, a change of the custom base
///   URL or of the repository) reads the installed rows with their details,
///   in one query, makes sources of the enabled ones off the UI isolate
///   ([SkyStreamPluginSource.readAll]), registers them, and unregisters the
///   rest of what it registered. A source names its folder under the plugin
///   root, and holds none of its code: a plugin's `plugin.js` is read at its
///   first call.
/// - **What a change is:** a row's id, version, switch, custom base URL or
///   repository, among the installed rows. So a pin, or an install of the
///   same version from another repository, registers again, and the runtime
///   drains the old registration (Ruling 2H-17). A write that moves none of
///   them (a listing seen, a check, another system's rows) reads nothing.
/// - **The rows are followed** on the follower Stremio's and Nuvio's joins
///   share ([RowsFollower], Ruling 2H-35): a newer change makes an older
///   read stale at each of its steps, its result dropped and a failure of it
///   neither told nor kept, so the order the changes came in is the order
///   they take effect in. What a read makes is registered in one turn.
/// - **A read that fails** is warned of by its error's type: the runtime
///   keeps what it has, and the next emission reads again. A row whose
///   details cannot be read is left out, by its label, and the next emission
///   reads again too: its Retry installs the same version over it.
/// - **Its `load` rows** (plan 2J-5; Ruling 2J-23, M10; Ruling 2J-25,
///   C-M6), kept by the rule CloudStream's join shares ([JoinLoadRows]): an
///   enabled row a read leaves out gets a `load` row in the failure store, in
///   the join's own words ([JoinLoadRows.detailsUnreadable]), unless it has
///   one, so the searchable-providers view reads it failed, not pending for
///   good. A plugin it registers loses a `load` row in those words, whether
///   this join wrote it or one of an earlier run did. A `load` row in other
///   words, the runtime's or the pool's, stays until the plugin loads again,
///   which the runtime clears it for (plan 6C-2).
///   These writes run one read after another, in the order the reads were
///   registered.
///
/// - **Settings that a settling gave back** (plan 6C, 6C-13), of a swap that
///   never ended, are taken up as a save is
///   ([SkyStreamRuntime.preferencesChanged]): Home asks the plugin again. One
///   whose website address is another one too is registered anew by its row, so
///   nothing is told of it here: Home would ask twice.
///
/// Start-up attaches one to each runtime it joins, after the data layer is
/// ready, and disposes it when the runtime is built again, and when start-up
/// goes, unregistering then what it registered. Its log lines carry labels
/// and error types alone.
final class SkyStreamJoin {
  SkyStreamJoin._(
    this.runtime,
    ExtensionPluginStore Function() plugins,
    this._pluginRoot,
    ExtensionFailureStore Function() failures,
    Stream<SettledSettings> Function() settled,
    this._log,
    this._readSources,
    Future<void>? after,
  ) : _loadRows = JoinLoadRows(
        ExtensionSystem.skystream,
        failures: failures,
        log: _log,
        lines: _loadRowLines,
        after: after,
      ) {
    // First: where it can't be had, nothing is followed.
    final settlings = settled();
    _rows =
        RowsFollower<
          ExtensionPluginRecord,
          _RowKey,
          List<_InstalledRow>,
          _Read
        >(
          watch: () => plugins().watch(ExtensionSystem.skystream),
          keyOf: _keyOf,
          fetch: () =>
              plugins().installedWithDetails(ExtensionSystem.skystream),
          read: _sourcesOf,
          register: _register,
          failed: _warn,
          isWhole: (read) => read.sources.length == read.enabled.length,
        );
    _settled = settlings.listen((one) {
      if (!one.hasMovedAddress) runtime.preferencesChanged(one.id.id);
    });
  }

  /// Attaches to [runtime]: it follows [plugins]' SkyStream rows, registering
  /// the installed, enabled plugins on [runtime], each in its folder under
  /// [pluginRoot], and keeps its `load` rows in [failures]. Each is read
  /// where it is used. [settled] is `ExtensionDataStore.settled`. [log] takes the
  /// lines. [readSources] makes sources of the rows: a test holds it.
  ///
  /// [after] is the [dispose] of the join this one replaces, a runtime's
  /// built again: its `load` rows are kept only once that join is detached,
  /// so none of its writes lands after this one's read of them (Ruling
  /// 2J-40, the review's M5).
  ///
  /// A store that throws at its watch, or at [settled], throws here: nothing is
  /// followed.
  static SkyStreamJoin attach(
    SkyStreamRuntime runtime, {
    required ExtensionPluginStore Function() plugins,
    required String Function() pluginRoot,
    required ExtensionFailureStore Function() failures,
    required Stream<SettledSettings> Function() settled,
    required ExtensionLog log,
    @visibleForTesting
    SkyStreamSourcesReader readSources = SkyStreamPluginSource.readAll,
    Future<void>? after,
  }) => SkyStreamJoin._(
    runtime,
    plugins,
    pluginRoot,
    failures,
    settled,
    log,
    readSources,
    after,
  );

  /// What its log says when a step of its `load` rows fails.
  static final LoadRowLines _loadRowLines = (
    readFailed: 'SkyStream load rows could not be read',
    notWritten: (id) =>
        'SkyStream plugin ${id.label}: its load row could not be written',
    notCleared: (id) =>
        'SkyStream plugin ${id.label}: its load row could not be cleared',
  );

  /// The runtime it registers on.
  final SkyStreamRuntime runtime;
  final String Function() _pluginRoot;
  final ExtensionLog _log;
  final SkyStreamSourcesReader _readSources;

  late final RowsFollower<
    ExtensionPluginRecord,
    _RowKey,
    List<_InstalledRow>,
    _Read
  >
  _rows;

  late final StreamSubscription<SettledSettings> _settled;

  /// The packages it registered on [runtime], by name.
  final Set<String> _registered = {};

  /// Its `load` rows, whose writes of the reads registered so far run one
  /// read's after another's, the first after the join this one replaces is
  /// detached.
  final JoinLoadRows _loadRows;

  bool _disposed = false;

  /// The installed rows of [rows], by id, as the join compares them. One whose
  /// files are missing is none until they are back (plan 6C-4): it is
  /// unregistered as it goes, and registered again as it comes back, though
  /// its version is the same.
  static List<_RowKey> _keyOf(List<ExtensionPluginRecord> rows) => [
    for (final row in rows)
      if (row.usable)
        (
          row.id.id,
          row.installedVersion,
          row.enabled,
          row.customBaseUrl,
          row.repositoryUrl,
        ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  /// Stops following: a read already running then registers nothing, and its
  /// failure is not told, and no `load` row is written or cleared from then
  /// on. With [unregister], the plugins it registered are unregistered too:
  /// start-up is going, and [runtime] may outlive it. A runtime built again
  /// needs none of that, since its provider has closed it. A second call
  /// does nothing.
  Future<void> dispose({bool unregister = false}) async {
    if (_disposed) return;
    _disposed = true;
    _loadRows.close();
    final names = [..._registered];
    _registered.clear();
    await Future.wait<void>([
      _rows.dispose(),
      _settled.cancel(),
      _loadRows.written,
      if (unregister)
        for (final name in names) _unregister(name),
    ]);
  }

  /// The sources of [rows]' enabled plugins, and those plugins: none, with
  /// nothing read, when none is enabled. One whose files are missing is left
  /// out, and gets no `load` row for it.
  Future<_Read> _sourcesOf(List<_InstalledRow> rows) async {
    final enabled = [
      for (final row in rows)
        if (row.$1.enabled && row.$1.usable) row,
    ];
    final ids = [for (final (record, _) in enabled) record.id];
    if (enabled.isEmpty) {
      return (enabled: ids, sources: const <SkyStreamPluginSource>[]);
    }
    final sources = await _readSources(
      enabled,
      pluginRoot: _pluginRoot(),
      log: _log,
    );
    return (enabled: ids, sources: sources);
  }

  /// Registers [read]'s sources and unregisters the rest of what it
  /// registered, in this turn: the runtime's registry changes before each
  /// call first waits, so no newer change can come between them. Then its
  /// `load` rows are kept, after the earlier reads'.
  void _register(_Read read) {
    final sources = read.sources;
    final names = {for (final source in sources) source.packageName};
    for (final source in sources) {
      unawaited(
        _quietly(
          runtime.register(source),
          'SkyStream plugin ${source.id.label} could not be registered',
        ),
      );
    }
    for (final name in _registered.difference(names)) {
      unawaited(_unregister(name));
    }
    _registered
      ..clear()
      ..addAll(names);
    final registered = {for (final source in sources) source.id};
    final skipped = [
      for (final id in read.enabled)
        if (!registered.contains(id)) id,
    ];
    _loadRows.queue(() => _loadRows.keep(skipped, registered));
  }

  Future<void> _unregister(String packageName) => _quietly(
    runtime.unregister(packageName),
    'SkyStream plugin '
    '${ExtensionId(ExtensionSystem.skystream, packageName).label} could not '
    'be unregistered',
  );

  /// [work], whose failure is warned of as [failed], with the error's type,
  /// while the join stands. A closed runtime's refusal, [ExtensionCancelled],
  /// is not: only a runtime whose provider let it go is closed, and its join
  /// goes with it.
  Future<void> _quietly(Future<void> work, String failed) async {
    try {
      await work;
    } on ExtensionCancelled {
      return;
    } on Object catch (error) {
      if (_disposed) return;
      _note('$failed (${error.runtimeType})');
    }
  }

  /// Warns of a read that failed, by its error's type.
  void _warn(Object error) => _note(
    'SkyStream plugins could not be read '
    '(${providerFailureCause(error).runtimeType})',
  );

  void _note(String line) {
    try {
      _log(line, warning: true);
    } on Object {
      // A log that throws must not stop the join.
    }
  }
}
