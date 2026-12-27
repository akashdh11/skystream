import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionPluginStore,
        MergeOutcome,
        PrefKeys,
        Preferences,
        removedKeyOf;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, CatalogRepositoryView, ExtensionCatalog;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider, preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_updates.dart'
    show ExtensionUpdates, extensionUpdatesProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'extensions_after_merge.g.dart';

/// Installs the extensions that another device, or a backup, has and this one
/// hasn't (`MergeOutcome.wantedExtensions`): a merge brings where they come from,
/// and never their code.
///
/// **Only from where the person had it,** since nobody presses anything here: a
/// second repository may have another extension of the same name. An origin that
/// was told once stays, whatever a later merge leaves out. Where none is known it
/// is left to the person, in its hub.
///
/// It works by itself, one extension after another, and stands still while the
/// player is up. What can't be installed, for its repository isn't here or its
/// system is switched off, stays wanted: it is tried again with the next [take]
/// that names it or brings a repository, and at the next start. What a sync
/// wanted is over with the sync ([forgetSynced]). A launch that leaves the
/// extensions out tries nothing.
final class ExtensionsAfterMerge {
  ExtensionsAfterMerge({
    required this._settings,
    required this._catalogs,
    required this._updates,
    required this._plugins,
    required this._playerUp,
    required this._skipExtensions,
  });

  final Preferences _settings;
  final List<ExtensionCatalog> Function() _catalogs;
  final ExtensionUpdates Function() _updates;
  final ExtensionPluginStore Function() _plugins;
  final ValueListenable<bool> _playerUp;
  final bool _skipExtensions;

  final CallScope _scope = CallScope();

  /// What didn't work in this launch, until something new is known.
  final Set<ExtensionId> _failed = {};
  bool _isRunning = false;
  bool _runsAgain = false;

  /// Goes on with what an earlier launch left.
  void start() => _begin();

  /// Takes up what the [outcome] of a restore wants, and returns at once.
  void take(MergeOutcome outcome) {
    want(outcome).ignore();
    _begin();
  }

  /// Keeps what [outcome] wants, for the next [start]. It is kept when the future
  /// is over. With [isSynced] it came from another device.
  Future<void> want(MergeOutcome outcome, {bool isSynced = false}) async {
    if (outcome.haveRepositoriesChanged) _failed.clear();
    final wanted = _wanted;
    final named = {
      // An add-on is its address, which came with the repositories.
      for (final id in outcome.wantedExtensions)
        if (id.system != ExtensionSystem.stremio)
          if (outcome.wantedFrom[id] ?? wanted[id]?.origin case final origin?)
            id: (
              origin: origin,
              isSynced: isSynced && (wanted[id]?.isSynced ?? true),
            ),
    };
    _failed.removeAll(named.keys);
    if (named.isNotEmpty) await _keep({...wanted, ...named});
  }

  /// Wants nothing any more that a sync has named: it has ended.
  Future<void> forgetSynced() async {
    final wanted = _wanted;
    final left = {
      for (final MapEntry(key: id, value: one) in wanted.entries)
        if (!one.isSynced) id: one,
    };
    if (left.length < wanted.length) await _keep(left);
  }

  /// Stops at once. What is still wanted stays so.
  void close() => _scope.cancel();

  /// What is wanted, by what stands for the repository of each.
  Map<ExtensionId, _Wanted> get _wanted => {
    for (final text in _settings.peek(PrefKeys.extensionsWanted))
      if (_entry.firstMatch(text) case final RegExpMatch match)
        ExtensionId(ExtensionSystem.values.byName(match[3]!), match[4]!): (
          origin: match[2]!,
          isSynced: match[1] != null,
        ),
  };

  /// Its origin and `system:id`, after a word for one that a sync has named.
  static final RegExp _entry = RegExp(
    r'^(sync )?(removed:[0-9a-f]+) (skystream|cloudstream|nuvio):(.+)$',
  );

  Future<void> _keep(Map<ExtensionId, _Wanted> wanted) =>
      _settings.set(PrefKeys.extensionsWanted, [
        for (final MapEntry(key: id, value: (:origin, :isSynced))
            in wanted.entries)
          '${isSynced ? 'sync ' : ''}$origin ${id.key}',
      ]);

  void _begin() {
    if (_skipExtensions || _scope.isCancelled) return;
    if (_isRunning) {
      _runsAgain = true;
    } else {
      unawaited(_run());
    }
  }

  Future<void> _run() async {
    _isRunning = true;
    do {
      _runsAgain = false;
      for (final catalog in _catalogs()) {
        try {
          await _install(catalog);
        } on Object catch (error) {
          // Its text could name what somebody watches from.
          talker.warning(
            'Extensions of another device: ${catalog.system.name} failed '
            '(${error.runtimeType})',
          );
        }
        if (_scope.isCancelled) return;
      }
    } while (_runsAgain);
    _isRunning = false;
  }

  /// Installs what is wanted of [catalog]'s system.
  Future<void> _install(ExtensionCatalog catalog) async {
    Iterable<ExtensionId> open() => _wanted.keys.where(
      (id) => id.system == catalog.system && !_failed.contains(id),
    );
    if (open().isEmpty) return;
    await _playerGone();
    if (_scope.isCancelled) return;
    // A repository that a merge brought hasn't been read yet.
    await _updates().readLists(catalog.system);
    if (_scope.isCancelled) return;
    final repositories = await catalog.repositories();
    for (final id in open().toList()) {
      await _playerGone();
      if (_scope.isCancelled) return;
      // The sync has ended meanwhile.
      final wanted = _wanted[id];
      if (wanted == null) continue;
      final (url, isHere) = _from(repositories, id, wanted.origin);
      // For a Nuvio scraper an install is its switch: one that is off elsewhere
      // came as switched off, and stays so.
      final isOff =
          id.system == ExtensionSystem.nuvio &&
          (await _plugins().get(id))?.enabled == false;
      if (url != null && !isHere && !isOff) {
        try {
          await catalog.install(id, repositoryUrl: url, scope: _scope);
        } on Object catch (error) {
          if (_scope.isCancelled) return;
          _failed.add(id);
          talker.warning(
            'An extension of another device wasn’t installed '
            '(${catalog.system.name}, ${error.runtimeType})',
          );
          continue;
        }
      }
      if (url == null) {
        _failed.add(id);
      } else {
        await _keep(_wanted..remove(id));
      }
    }
  }

  /// The repository to install [id] from, or null for none, and whether it is
  /// installed already, from wherever.
  static (String?, bool) _from(
    List<CatalogRepositoryView> repositories,
    ExtensionId id,
    String origin,
  ) {
    String? source;
    for (final repository in repositories) {
      for (final package in repository.packages) {
        if (package.id != id) continue;
        if (package.installedVersion != null) return (repository.url, true);
        if (repository.enabled && removedKeyOf(repository.url) == origin) {
          source ??= repository.url;
        }
      }
    }
    return (source, false);
  }

  Future<void> _playerGone() async {
    if (!_playerUp.value) return;
    final gone = Completer<void>();
    void look() {
      if (!_playerUp.value && !gone.isCompleted) gone.complete();
    }

    _playerUp.addListener(look);
    await Future.any<void>([gone.future, _scope.whenCancelled]);
    _playerUp.removeListener(look);
  }
}

typedef _Wanted = ({String origin, bool isSynced});

/// The app's one [ExtensionsAfterMerge]. Hand each restore's outcome to `take`.
@Riverpod(keepAlive: true)
ExtensionsAfterMerge extensionsAfterMerge(Ref ref) {
  final after = ExtensionsAfterMerge(
    settings: ref.watch(preferencesProvider),
    catalogs: () => ref.read(extensionCatalogsProvider),
    updates: () => ref.read(extensionUpdatesProvider),
    plugins: () => ref.read(extensionPluginStoreProvider),
    playerUp: ref.watch(playerUpProvider),
    skipExtensions: ref.read(safeStartDecisionProvider).skipExtensions,
  );
  ref.onDispose(after.close);
  return after;
}
