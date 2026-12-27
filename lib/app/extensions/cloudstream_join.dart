import 'dart:async'
    show Completer, StreamSubscription, scheduleMicrotask, unawaited;

import 'package:collection/collection.dart'
    show DeepCollectionEquality, IterableExtension;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureKinds,
        ExtensionFailureStore,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamLoad,
        CloudStreamPluginSource,
        CloudStreamProviderInfo,
        CloudStreamRepositoryAdded,
        CloudStreamRuntime,
        ExtensionFailure,
        ExtensionLog;
import 'package:skystream/app/extensions/cloudstream_notices.dart';
import 'package:skystream/app/extensions/cloudstream_screen_mount.dart';
import 'package:skystream/app/extensions/runtime_join.dart';
import 'package:skystream/common/riverpod/provider_failure.dart';

/// What the join compares of an installed row: its id, version and switch.
typedef _PluginKey = (String, String?, bool);

/// What the join compares of a repository row: its address, name, state and
/// switch, in the store's order.
typedef _RepositoryKey = (String, String?, String, bool);

/// One installed row and its details, as
/// [ExtensionPluginStore.installedWithDetails] reads them.
typedef _InstalledRow = (ExtensionPluginRecord, String?);

/// What a read of the installed rows makes: how many there were, the
/// switched-on ones by id, and the sources of those whose details read.
typedef _Sources = ({
  int installed,
  List<ExtensionId> on,
  List<CloudStreamPluginSource> sources,
});

/// The app's side of one CloudStream runtime, from start-up's
/// [CloudStreamJoin.attach] to its [CloudStreamJoin.dispose] (plan 2F-8,
/// Ruling 2F-61; plan 2H-7, Rulings 2H-1, 2H-13 and 2H-15). Rows are the
/// truth: a catalog writes them, and never registers.
///
/// - **Its plugins** follow the installed CloudStream rows. Each change (an
///   install, an update, an uninstall, a switch) reads them with their
///   details in one query, makes sources of the switched-on ones off the UI
///   isolate, registers each one that is new or changed, and unregisters the
///   rest of what it registered. Nothing loads but a fresh install: a plugin
///   loads on its first call.
///   - **What a change is:** a row's id, version or switch, among the
///     installed rows that have their files. A write that moves none of them (a
///     listing seen, a check, another system's rows, a load's details) reads
///     nothing.
///   - **One whose file is gone** (`ExtensionPluginRecord.filesMissing`) stays
///     installed and is not registered, so no call for it reaches the engine;
///     it is registered again once its file is back (plan 6C-3, as SkyStream's
///     in 6C-4).
///   - **The rows are followed** on the follower the other joins share
///     ([RowsFollower]): a newer change makes an older read stale, and a read
///     that fails is warned of by its error's type, and the next change reads
///     again.
///   - **Its first read** logs how many it registered, and clears no `load`
///     row but its own (below). It loads only a plugin whose providers were
///     never learned (its details name no provider, link extractor or
///     settings screen) and that has no `load` row (Ruling 2J-40): a
///     learning load cancelled by a switch, a runtime built again or a quit
///     recovers so at the next launch. A plugin with a `load` row loads on
///     demand, as v2's did (Ruling 2H-13).
///   - **After it:** a plugin registered at a version other than the one last
///     registered for it has its `load` row cleared, so a row its old
///     version's load wrote goes, before this registration or after the
///     update's own clear. A plugin a change registers whose details name
///     neither providers nor link extractors, as a fresh install's don't, is
///     loaded once, so its providers are known at once, as v2 loaded it at
///     install (Ruling 2H-45): a reinstall in the same session is too, and a
///     plugin switched back on with either is not. A failure is the
///     runtime's to remember for the session.
/// - **Its own `load` rows** (plan 2J, Ruling 2J-39 (2), by the rule
///   SkyStream's join shares, [JoinLoadRows]: Ruling 2J-23, M10; Ruling
///   2J-25, C-M6): a switched-on row whose details a read cannot read gets a
///   `load` row in the join's own words ([JoinLoadRows.detailsUnreadable]),
///   unless it has one, so the searchable-providers view reads it failed,
///   not pending for good. A plugin a read registers, its first read's
///   included, loses a `load` row in those words, whether this join wrote it
///   or one of an earlier run did. A `load` row in other words, the
///   engine's, stays. These writes run one read after another, in the order
///   the reads were registered, and none after [dispose].
/// - **What a load tells** ([_keepLoad]): for the version registered, and
///   only that one, its settings screen, its providers and its link
///   extractors, where they are new, re-register the plugin as it stands and
///   go into its row's details at that version (`mergeDetails`). Its `load`
///   row is cleared in the same turn, on the same write queue, after the
///   write: it loaded, and a row recorded later stays (Ruling 2H-49). The
///   join's [CloudStreamJoin.detached] waits for both (Ruling 2J-42).
/// - **Its repositories:** a change of the CloudStream repository rows'
///   addresses, names, states or switches, after the first read, has the
///   runtime tell its engine the repositories again.
/// - **What it hands on:** the repositories the plugins add, and the files
///   the runtime lets go of, go to [CloudStreamJoin.attach]'s two callbacks,
///   whose throw is warned of by its type.
/// - **What was typed into its plugins' windows** (6D-4a): the runtime forgets
///   it as a plugin's row goes, and not while only its file is missing.
/// - **The messages its plugins keep** (6D-R11): how many each has, whenever
///   that changes, goes to [CloudStreamJoin.attach]'s `messagesKept`, since the
///   runtime tells them only as they change; and none for each once the join is
///   disposed, since a runtime that closes doesn't say that they went with it.
/// - **Its notices** (Rulings 2F-54 and 2F-55): the toasts, copies and links
///   its plugins ask for show through [CloudStreamNotices].
/// - **Its waiting screens** (plan 2F-10, Ruling 2F-67): the screens its
///   plugins open while a person waits show through [CloudStreamScreenMount].
///   They are heard from the attach, before any plugin is registered (Ruling
///   2F-64): the engine starts only for a call to a registered plugin, so no
///   waiting screen goes unheard.
///
/// Start-up attaches one to each runtime it joins, after the data layer is
/// ready, and keeps the hub itself: it disposes the join when the runtime is
/// built again, and when start-up goes. What else follows one runtime in the
/// app attaches here too, as a subscription of its own, which [dispose]
/// cancels.
///
/// Its log lines carry labels and error types alone.
final class CloudStreamJoin {
  /// Attaches to [runtime]: hears its loads, its notices, its waiting
  /// screens, which [notices] and [screens] show, the repositories its
  /// plugins add, which go to [repositoryAdded], and the files it lets go of,
  /// which go to [fileReleased], and how many messages each plugin keeps, which
  /// goes to [messagesKept]. Then it follows the installed plugins of
  /// [store], their files under [cloudStreamRoot], registering them on it,
  /// and the CloudStream repositories of [repositories]. A load's `load` row
  /// is cleared in [failures], where it keeps its own. The stores and the
  /// root are read where they are used. [log] takes the lines, at start-up's
  /// levels.
  ///
  /// [after] is the [detached] of the join this one replaces, a runtime's
  /// built again: its own `load` rows are kept, and its plugins never
  /// learned are learned, only once that join is detached, so none of its
  /// writes lands after this one's read of them (Ruling 2J-40, the review's
  /// M5).
  ///
  /// A store whose watch throws throws here: nothing is followed or heard.
  CloudStreamJoin.attach(
    this.runtime, {
    required ExtensionPluginStore Function() store,
    required String Function() cloudStreamRoot,
    required CloudStreamNotices notices,
    required CloudStreamScreenMount screens,
    required ExtensionLog log,
    required ExtensionFailureStore Function() failures,
    required ExtensionRepositoryStore Function() repositories,
    required Future<void> Function(CloudStreamRepositoryAdded event)
    repositoryAdded,
    required Future<void> Function(String path) fileReleased,
    required void Function(ExtensionId id, int count) messagesKept,
    Future<void>? after,
  }) : _store = store,
       _cloudStreamRoot = cloudStreamRoot,
       _failures = failures,
       _messagesKept = messagesKept,
       _log = log,
       _loadRows = JoinLoadRows(
         ExtensionSystem.cloudstream,
         failures: failures,
         log: log,
         lines: _loadRowLines,
         after: after,
       ) {
    debugOnAttach?.call(runtime);
    _subscriptions
      ..add(
        runtime.loads.listen((load) => unawaited(_keepLoad(load.$1, load.$2))),
      )
      ..add(runtime.notices.listen((notice) => unawaited(notices.show(notice))))
      // Before the plugins are registered (Ruling 2F-64).
      ..add(
        runtime.waitingScreens.listen(
          (session) => unawaited(screens.show(session)),
        ),
      )
      ..add(
        runtime.repositoriesAdded.listen(
          (event) => unawaited(
            _hand(
              () => repositoryAdded(event),
              'a repository a CloudStream plugin added',
            ),
          ),
        ),
      )
      ..add(
        runtime.releasedFiles.listen(
          (path) => unawaited(
            _hand(() => fileReleased(path), 'a file CloudStream let go of'),
          ),
        ),
      )
      ..add(runtime.popupTitles.listen((kept) => _keep(kept.$1, kept.$2)));
    try {
      _pluginRows = RowsFollower(
        watch: () => store().watch(ExtensionSystem.cloudstream).map((rows) {
          runtime.keepTypedOf({
            for (final row in rows)
              if (row.installed) row.id,
          });
          return rows;
        }),
        keyOf: _pluginKeyOf,
        fetch: () => store().installedWithDetails(ExtensionSystem.cloudstream),
        read: _sourcesOf,
        register: _register,
        failed: (error) => _note(
          'Start-up: the installed CloudStream plugins could not be read '
          '(${providerFailureCause(error).runtimeType})',
          warning: true,
        ),
        isWhole: (read) => read.sources.length == read.on.length,
      );
      // Nothing to read but the change itself: the engine reads the
      // repositories from the web port as it is told of them.
      _repositoryRows = RowsFollower(
        watch: () => repositories().watch(ExtensionSystem.cloudstream),
        keyOf: _repositoryKeyOf,
        fetch: () async {},
        read: (_) async {},
        register: (_) => _repositoriesChanged(),
        failed: (error) => _note(
          'Start-up: the CloudStream repositories could not be read '
          '(${providerFailureCause(error).runtimeType})',
          warning: true,
        ),
      );
    } on Object {
      // Not attached after all: nothing it began is left running.
      dispose();
      rethrow;
    }
  }

  /// For tests: told each runtime a join attaches to, first; one that throws
  /// makes the attach throw, as start-up's order is tested against
  /// (Ruling 2G-32, the final review's M9).
  @visibleForTesting
  static void Function(CloudStreamRuntime runtime)? debugOnAttach;

  /// What its log says when a step of its own `load` rows fails.
  static final LoadRowLines _loadRowLines = (
    readFailed: 'Start-up: the CloudStream load rows could not be read',
    notWritten: (id) => 'Start-up: the load row of ${id.label} was not written',
    notCleared: (id) => 'Start-up: the load row of ${id.label} was not cleared',
  );

  /// Completes once [dispose] has been called and the join's last write has
  /// landed: its own `load` rows', and a load's write-back, begun before the
  /// dispose (Ruling 2J-42). From then on it writes none. Start-up hands it
  /// to the join of a runtime built again ([CloudStreamJoin.attach]'s
  /// `after`), whose own writes then come after.
  Future<void> get detached => _detached.future;
  final _detached = Completer<void>();

  final CloudStreamRuntime runtime;
  final ExtensionPluginStore Function() _store;
  final String Function() _cloudStreamRoot;
  final ExtensionFailureStore Function() _failures;
  final void Function(ExtensionId id, int count) _messagesKept;
  final ExtensionLog _log;

  /// The plugins it has told to keep messages.
  final Set<ExtensionId> _keeping = {};

  /// What it hears of [runtime], until [dispose].
  final List<StreamSubscription<Object?>> _subscriptions = [];

  /// The installed rows, and the repository rows, followed until [dispose].
  RowsFollower<
    ExtensionPluginRecord,
    _PluginKey,
    List<_InstalledRow>,
    _Sources
  >?
  _pluginRows;
  RowsFollower<ExtensionRepository, _RepositoryKey, void, void>?
  _repositoryRows;

  /// The plugins it registered on [runtime], each as it registered it last.
  final Map<ExtensionId, CloudStreamPluginSource> _registered = {};

  /// The version it last registered of each plugin it ever registered on
  /// [runtime], for the clear at a new version.
  final Map<ExtensionId, String> _versions = {};

  /// Whether the first read of the installed rows, and of the repository
  /// rows, has been registered.
  bool _pluginsRead = false;
  bool _repositoriesRead = false;

  /// Its own `load` rows, and the one queue of its writes of the failure
  /// rows and of what a load told: its own `load` rows' of the reads
  /// registered so far, one read's after another's, the first after the join
  /// this one replaces is detached; and each load's write-back, as it is
  /// begun.
  final JoinLoadRows _loadRows;

  bool _disposed = false;

  /// Lets go of [runtime]: its rows are no longer followed, its loads no
  /// longer written back, its notices, its waiting screens, its added
  /// repositories and its released files no longer heard, and nothing more
  /// is registered on it. A screen already shown stays until it ends, as the
  /// runtime ends it when it closes or the screen's plugin goes. With
  /// [unregister], the plugins it registered are unregistered too: start-up
  /// is going, and [runtime] may outlive it. A runtime built again needs none
  /// of that, since its provider has closed it. A second call does nothing.
  void dispose({bool unregister = false}) {
    if (_disposed) return;
    _disposed = true;
    _loadRows.close();
    unawaited(_loadRows.written.then((_) => _detached.complete()));
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    if (_keeping.isNotEmpty) {
      final gone = [..._keeping];
      _keeping.clear();
      // A moment later: the app may be taking its widgets down right now, and
      // nothing they show may change then. By then the app's container may be
      // gone: whoever is told looks whether it still is.
      scheduleMicrotask(() {
        for (final id in gone) {
          _messagesKept(id, 0);
        }
      });
    }
    if (_pluginRows case final rows?) unawaited(rows.dispose());
    if (_repositoryRows case final rows?) unawaited(rows.dispose());
    if (!unregister) return;
    for (final id in _registered.keys) {
      runtime.unregister(id);
    }
  }

  /// The installed rows of [rows] that have their files, by id, as the join
  /// compares them: one whose file is gone is a change, and one whose file is
  /// back, though its version is the same.
  static List<_PluginKey> _pluginKeyOf(List<ExtensionPluginRecord> rows) => [
    for (final row in rows)
      if (row.usable) (row.id.id, row.installedVersion, row.enabled),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  /// [rows] as the join compares them, in the store's order.
  static List<_RepositoryKey> _repositoryKeyOf(
    List<ExtensionRepository> rows,
  ) => [for (final row in rows) (row.url, row.name, row.state, row.enabled)];

  /// The sources of [rows]' switched-on plugins that have their files, made off
  /// the UI isolate: none, with nothing read, when there is none.
  Future<_Sources> _sourcesOf(List<_InstalledRow> rows) async {
    final on = [
      for (final row in rows)
        if (row.$1.enabled && row.$1.usable) row,
    ];
    return (
      installed: rows.length,
      on: [for (final (record, _) in on) record.id],
      sources: on.isEmpty
          ? const <CloudStreamPluginSource>[]
          : await CloudStreamPluginSource.readAll(
              on,
              cloudStreamRoot: _cloudStreamRoot(),
              log: _log,
            ),
    );
  }

  /// Registers [read]'s sources and unregisters the rest of what it
  /// registered, in this turn: see the class's doc. One registered as it
  /// stands is not registered again, so what a load taught it stays.
  void _register(_Sources read) {
    final first = !_pluginsRead;
    _pluginsRead = true;
    final now = <ExtensionId, CloudStreamPluginSource>{};
    // The first read's plugins whose providers were never learned: learned
    // once their load rows are read (Ruling 2J-40).
    final unlearned = <ExtensionId>{};
    for (final source in read.sources) {
      final id = source.id;
      final last = _registered[id];
      if (last != null &&
          last.version == source.version &&
          last.filePath == source.filePath) {
        now[id] = last;
        continue;
      }
      runtime.register(source);
      now[id] = source;
      final before = _versions[id];
      _versions[id] = source.version;
      if (first) {
        if (_neverLearned(source)) unlearned.add(id);
        continue;
      }
      if (before != null && before != source.version) {
        unawaited(_clearLoad(id));
      }
      if (source.providers.isEmpty && source.extractors == 0) {
        unawaited(_learn(id));
      }
    }
    for (final id in _registered.keys) {
      if (!now.containsKey(id)) runtime.unregister(id);
    }
    _registered
      ..clear()
      ..addAll(now);
    if (first && read.installed > 0) {
      final n = read.sources.length;
      _note(
        'Start-up: $n installed CloudStream plugin${n == 1 ? '' : 's'} '
        'registered',
      );
    }
    final skipped = [
      for (final id in read.on)
        if (!now.containsKey(id)) id,
    ];
    final registered = now.keys.toSet();
    _loadRows.queue(
      () => _keepRowsThenLearn(skipped, registered, unlearned: unlearned),
    );
  }

  /// Whether [source]'s details tell nothing a load would have: no provider,
  /// no link extractor, and no settings screen, which every load tells. Its
  /// learning load was never made, or never ended: cancelled by a switch
  /// turned off, a runtime built again, or the app quitting.
  static bool _neverLearned(CloudStreamPluginSource source) =>
      source.providers.isEmpty &&
      source.extractors == 0 &&
      source.hasSettings == null;

  /// Keeps its own `load` rows of one read ([JoinLoadRows.keep]): each of
  /// [skipped], a switched-on row the read could not read, gets one in the
  /// join's words unless it has one; each of [registered] loses one in those
  /// words. Then each of [unlearned], the first read's plugins whose
  /// providers were never learned, is loaded to learn them unless a `load`
  /// row in other words says a load of it failed, which loads on demand
  /// (Ruling 2H-13). Nothing is written or loaded once the join is disposed,
  /// and nothing is loaded when the rows could not be read. It never throws:
  /// the next read's rows wait for it.
  Future<void> _keepRowsThenLearn(
    List<ExtensionId> skipped,
    Set<ExtensionId> registered, {
    Set<ExtensionId> unlearned = const {},
  }) async {
    final messages = await _loadRows.keep(skipped, registered);
    if (messages == null) return;
    for (final id in unlearned) {
      if (_disposed) return;
      final message = messages[id];
      if (message != null && message != JoinLoadRows.detailsUnreadable) {
        continue;
      }
      unawaited(_learn(id));
    }
  }

  /// The repository rows changed: the runtime tells its engine them again.
  /// Not at the first read: an engine is told them as it starts.
  void _repositoriesChanged() {
    if (_repositoriesRead) {
      runtime.repositoriesChanged();
    } else {
      _repositoriesRead = true;
    }
  }

  /// Loads [id], whose details name neither providers nor link extractors
  /// (a fresh install's), once, so its providers are known: the load comes
  /// on the runtime's loads, which [_keepLoad] writes. A failure is the
  /// runtime's to remember and record for the session (2F's memory), and is
  /// not tried again here until a change registers [id] again.
  Future<void> _learn(ExtensionId id) async {
    try {
      await runtime.load(id);
    } on ExtensionFailure {
      // Remembered, recorded and logged by the runtime.
    } on Object catch (error) {
      if (_disposed) return;
      _note(
        'Start-up: ${id.label} was not loaded to learn its providers '
        '(${providerFailureCause(error).runtimeType})',
        warning: true,
      );
    }
  }

  /// Keeps what [load] told of [id] (Rulings 2H-13 and 2H-15), when [load]
  /// is of the version registered now: a load of another version (an update
  /// registered meanwhile) is dropped, and writes nothing. What it told
  /// that the registered source lacks (its settings screen, its providers,
  /// its link extractors) re-registers [id] with it, under the same version
  /// and file, which keeps it loaded, and goes into the row's details, in
  /// one update of the row installed at that version: a row uninstalled or
  /// updated meanwhile is left as it is. [id]'s `load` row is cleared in the
  /// same turn, both on the one write queue, the write first: a row recorded
  /// while the write waits (an out-of-memory incident) is recorded after the
  /// clear, and stays (Ruling 2H-49). Both are chained onto the join's own
  /// writes, so [detached] waits for them (Ruling 2J-42). Each failure is
  /// warned of by its type.
  Future<void> _keepLoad(ExtensionId id, CloudStreamLoad load) async {
    if (_disposed) return;
    final source = runtime.sources.firstWhereOrNull((s) => s.id == id);
    if (source == null || source.version != load.version) return;
    final told = <String, Object?>{
      if (load.hasSettings case final hasSettings?
          when hasSettings != source.hasSettings)
        'hasSettings': hasSettings,
      if (!_same(load.providers, source.providers))
        'providers': [for (final provider in load.providers) provider.toJson()],
      if (load.extractors != source.extractors) 'extractors': load.extractors,
    };
    if (told.isNotEmpty) {
      final learned = source.copyWith(
        hasSettings: load.hasSettings,
        providers: load.providers,
        extractors: load.extractors,
      );
      runtime.register(learned);
      if (_registered.containsKey(id)) _registered[id] = learned;
    }
    // Both queued in this turn, the write first (Ruling 2H-49), and chained
    // onto the join's write queue, so [detached] waits for them: nothing a
    // load began before [dispose] lands after it (Ruling 2J-42).
    final merged = told.isEmpty ? null : _merge(id, load.version, told);
    final cleared = _clearLoad(id);
    final written = Future.wait<void>([?merged, cleared]);
    _loadRows.queue(() => written);
    await written;
  }

  /// Writes [fields], what a load of [id] at [version] told, into the row's
  /// details at that version. A failure is warned of by its type.
  Future<void> _merge(
    ExtensionId id,
    String version,
    Map<String, Object?> fields,
  ) async {
    try {
      await _store().mergeDetails(id, version: version, fields: fields);
    } on Object catch (error) {
      if (_disposed) return;
      _note(
        "Start-up: what ${id.label}'s load told was not kept "
        '(${providerFailureCause(error).runtimeType})',
        warning: true,
      );
    }
  }

  /// Clears [id]'s `load` row. A failure is warned of by its type.
  Future<void> _clearLoad(ExtensionId id) async {
    try {
      await _failures().clear(id, kind: ExtensionFailureKinds.load);
    } on Object catch (error) {
      if (_disposed) return;
      _note(
        'Start-up: the load row of ${id.label} was not cleared '
        '(${providerFailureCause(error).runtimeType})',
        warning: true,
      );
    }
  }

  /// [id] keeps the messages of [titles] now, whose words go no further.
  void _keep(ExtensionId id, List<String> titles) {
    if (titles.isEmpty) {
      _keeping.remove(id);
    } else {
      _keeping.add(id);
    }
    _messagesKept(id, titles.length);
  }

  /// Hands [what] on through [handOn]. A throw, its own or its future's, is
  /// warned of by its type alone.
  Future<void> _hand(Future<void> Function() handOn, String what) async {
    try {
      await handOn();
    } on Object catch (error) {
      if (_disposed) return;
      _note(
        'Start-up: $what was not handed on '
        '(${providerFailureCause(error).runtimeType})',
        warning: true,
      );
    }
  }

  /// Whether [a] and [b] are the same providers, as a row's details keep
  /// them.
  static bool _same(
    List<CloudStreamProviderInfo> a,
    List<CloudStreamProviderInfo> b,
  ) => const DeepCollectionEquality().equals(
    [for (final provider in a) provider.toJson()],
    [for (final provider in b) provider.toJson()],
  );

  void _note(String line, {bool warning = false}) {
    try {
      _log(line, warning: warning);
    } on Object {
      // A log that throws must not stop the join.
    }
  }
}
