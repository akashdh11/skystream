import 'dart:async' show StreamSubscription, unawaited;
import 'dart:convert' show jsonDecode;
import 'dart:isolate' show Isolate;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionLog, NuvioManifest, NuvioRepository, NuvioRuntime;
import 'package:skystream/app/extensions/runtime_join.dart';
import 'package:skystream/common/riverpod/provider_failure.dart';

/// The name of the isolate the repositories' manifests were last read on, for
/// tests: `nuvio manifests` when they went to a worker.
@visibleForTesting
String? debugNuvioManifestsReadOn;

/// What reads the repository rows' manifests for a [NuvioJoin]:
/// [readNuvioManifests], or a test's hold on it.
@visibleForTesting
typedef NuvioManifestsReader = Future<List<NuvioManifest?>> Function(
  List<({String url, String? listing})> rows,
);

/// The app's side of one Nuvio runtime, from start-up's [NuvioJoin.attach] to
/// its [NuvioJoin.dispose] (plan 2E-7): the person's repositories and their
/// switches, registered on it as they change.
///
/// - **Each change** of Nuvio's repository rows in the store (a repository
///   added, removed, moved, or its listing refreshed) reads the active
///   `repository` rows with their listings, in one query and in order, parses
///   each manifest off the UI isolate, and registers them
///   ([NuvioRuntime.setRepositories]).
/// - **The rows are followed** as [RepositoryRowsFollower] follows them, the
///   follower Stremio's join shares: a change that alters none of the rows'
///   url, kind, state, switch, position or `lastUpdatedAt` reads and parses
///   nothing, so **a writer that changes a listing must change that time with
///   it** (Ruling 2G-32); and a newer change makes an older read's result
///   stale, so the order the changes came in is the order they take effect in.
/// - **The choices** are Nuvio's plugin rows (Ruling 2E-10): a row's switch
///   is the person's choice for that scraper, and a scraper with no row is
///   left to its manifest. Each change of them is registered
///   ([NuvioRuntime.setChoices]) unless it changes none.
/// - **A read that fails** is warned of by its error's type, and the runtime
///   keeps what it has.
///
/// Start-up attaches one to each runtime it joins, and disposes it when the
/// runtime is built again and when start-up goes. Its log lines carry error
/// types alone.
final class NuvioJoin implements RuntimeJoin<NuvioRuntime> {
  NuvioJoin._(
    this.runtime,
    ExtensionRepositoryStore Function() repositories,
    ExtensionPluginStore Function() plugins,
    this._log,
    this._manifestReader,
  ) {
    _rows = RepositoryRowsFollower<List<NuvioRepository>>(
      ExtensionSystem.nuvio,
      store: repositories,
      read: _repositoriesOf,
      register: runtime.setRepositories,
      failed: (error) => _warn('repositories', error),
    );
    try {
      _switches = plugins().watch(ExtensionSystem.nuvio).listen((records) {
        final choices = _choicesOf(records);
        if (_sameChoices(choices, _choices)) return;
        _choices = choices;
        runtime.setChoices(choices);
      }, onError: (Object error, StackTrace _) => _choicesFailed(error));
    } on Object {
      // Not attached after all: the first follower is let go.
      unawaited(_rows.dispose());
      rethrow;
    }
  }

  /// Attaches to [runtime]: it follows the `nuvio` repository rows of
  /// [repositories] and the `nuvio` plugin rows of [plugins], registering them
  /// on [runtime]. Both stores are read where they are used. [log] takes the
  /// lines. [readManifests] reads the rows' manifests: a test holds it.
  static NuvioJoin attach(
    NuvioRuntime runtime, {
    required ExtensionRepositoryStore Function() repositories,
    required ExtensionPluginStore Function() plugins,
    required ExtensionLog log,
    @visibleForTesting NuvioManifestsReader readManifests = readNuvioManifests,
  }) => NuvioJoin._(runtime, repositories, plugins, log, readManifests);

  @override
  final NuvioRuntime runtime;
  final ExtensionLog _log;
  final NuvioManifestsReader _manifestReader;

  late final RepositoryRowsFollower<List<NuvioRepository>> _rows;
  late final StreamSubscription<Object?> _switches;

  /// The choices last registered: null until some are, and after a read of
  /// them that failed, so the next emission is registered whatever it holds.
  Map<ExtensionId, bool>? _choices;

  static Map<ExtensionId, bool> _choicesOf(List<ExtensionPluginRecord> rows) =>
      {for (final row in rows) row.id: row.enabled};

  static bool _sameChoices(
    Map<ExtensionId, bool> a,
    Map<ExtensionId, bool>? b,
  ) {
    if (b == null || a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  bool _disposed = false;

  /// Stops following the rows and the choices. A read already running then
  /// registers nothing. A second call does nothing.
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await Future.wait([_rows.dispose(), _switches.cancel()]);
  }

  /// The active `repository` rows of [rows] as the runtime takes them, each
  /// with its manifest, read off the UI isolate.
  Future<List<NuvioRepository>> _repositoriesOf(
    List<RepositoryRowRead> rows,
  ) async {
    final kept = [
      for (final (:row, :listingJson) in rows)
        if (row.kind == ExtensionRepository.repositoryKind &&
            row.state == ExtensionRepository.activeState)
          (url: row.url, position: row.position, listing: listingJson),
    ];
    final manifests = await _manifestReader([
      for (final row in kept) (url: row.url, listing: row.listing),
    ]);
    return [
      for (final (i, row) in kept.indexed)
        NuvioRepository(
          manifestUrl: row.url,
          manifest: manifests[i],
          position: row.position,
        ),
    ];
  }

  void _choicesFailed(Object error) {
    _choices = null;
    _warn('choices', error);
  }

  void _warn(String what, Object error) {
    try {
      _log(
        'Nuvio $what could not be read '
        '(${providerFailureCause(error).runtimeType})',
        warning: true,
      );
    } on Object {
      // A log that throws must not stop the join.
    }
  }
}

/// Each of [rows]' listing read as the manifest of its repository: null for
/// a row with no listing, or one that will not read. It runs on a worker
/// isolate, `nuvio manifests`, whenever a listing is there, and never throws
/// but when that worker cannot run.
///
/// A top-level function, so that the closure it sends captures [rows] alone.
@visibleForTesting
Future<List<NuvioManifest?>> readNuvioManifests(
  List<({String url, String? listing})> rows,
) async {
  if (rows.every((row) => row.listing == null)) {
    return List.filled(rows.length, null);
  }
  final read = await Isolate.run(
    () => _readManifests(rows),
    debugName: 'nuvio manifests',
  );
  debugNuvioManifestsReadOn = read.isolate;
  return read.manifests;
}

/// Reads each of [rows]. It never throws.
({List<NuvioManifest?> manifests, String? isolate}) _readManifests(
  List<({String url, String? listing})> rows,
) => (
  manifests: [for (final row in rows) _manifestOf(row.url, row.listing)],
  isolate: Isolate.current.debugName,
);

NuvioManifest? _manifestOf(String url, String? listing) {
  if (listing == null) return null;
  try {
    return NuvioManifest.parse(jsonDecode(listing), repositoryUrl: url);
  } on Object {
    return null;
  }
}
