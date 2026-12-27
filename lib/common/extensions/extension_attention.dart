import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        IdleContext,
        IdlePriority,
        IdleScheduler,
        IdleTask;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureKinds,
        ExtensionFailureRecord,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore,
        ExtensionFailureStore,
        ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        ShelfRepository,
        ShelfView,
        catalogFaultOf,
        loadFaultOf;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_shelves.dart'
    show extensionShelfOf;
import 'package:skystream/common/extensions/extension_switches.dart'
    show extensionSystemSwitch;
import 'package:skystream/common/extensions/extension_waits.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/nuvio_passwords.dart'
    show nuvioPasswordsMissingProvider;

part 'extension_attention.g.dart';

/// How long nothing may have changed before it is counted.
const Duration _quiet = Duration(seconds: 2);

/// How much of each extension system waits for the person (contract 3; plan 6C,
/// R13), by the rule its hub counts by ([hubWaiting]). A system with nothing
/// isn't in it: `isNotEmpty` puts the dot on the Settings item, as a refused
/// debrid code does. A system that is switched off waits for nobody, whatever
/// failed in it, and is counted again once it is on.
///
/// It is empty, and reads nothing, until [start]: start-up calls that once the
/// app is idle after its first frame, and never for a launch that leaves the
/// extensions out.
///
/// **What it costs.** From then on it follows the failures and the
/// repositories, a few rows each, what is installed, and the sites' checks,
/// which tell of each request that meets one. A change that can't change the
/// count ends there, with a look at the sites that were met and at no extension.
/// While nothing can count, it reads no list. When something can, it reads the
/// system's shelf once for each change, on its worker, while the app is idle,
/// and keeps nothing of it. So the dot may come some seconds late, and never
/// during a film; it goes at once when nothing is left that can count.
///
/// Stremio's add-ons are repositories themselves, and only the manifest of one
/// says that it has to be set up: they are read once, and again when one is
/// another, or anything changes while something waits.
///
/// A database that fails leaves the count as it is until the next change.
@Riverpod(keepAlive: true)
class ExtensionAttention extends _$ExtensionAttention {
  final List<_Waits> _systems = [];

  @override
  Map<ExtensionSystem, int> build() {
    ref.onDispose(() {
      for (final one in _systems) {
        one.close();
      }
      _systems.clear();
    });
    return const {};
  }

  /// Follows the systems, from now on. Again, it does nothing.
  void start() {
    if (_systems.isNotEmpty) return;
    final repositories = ref.read(extensionRepositoryStoreProvider);
    final plugins = ref.read(extensionPluginStoreProvider);
    final failures = ref.read(extensionFailureStoreProvider);
    for (final system in ExtensionSystem.values) {
      _systems.add(
        _Waits(
          system,
          ref,
          repositories: repositories,
          plugins: plugins,
          failures: failures,
          onCount: (count) => _set(system, count),
        ),
      );
    }
  }

  /// [system]'s shelf for a page that opens before it is read: an empty one where
  /// the tables have told already that nothing is added or installed, so that the
  /// page stands from its first frame on as it stays. Null where something is
  /// there or nobody knows yet, as before [start].
  ShelfView? shelfAhead(ExtensionSystem system) =>
      _systems.any((one) => one.system == system && one.hasNothing)
      ? const ShelfView(installed: [], repositories: [])
      : null;

  void _set(ExtensionSystem system, int count) {
    final next = {...state}..remove(system);
    if (count > 0) next[system] = count;
    if (!mapEquals(next, state)) state = Map.unmodifiable(next);
  }
}

/// What waits in one [system].
final class _Waits {
  _Waits(
    this.system,
    this._ref, {
    required this._repositories,
    required this._plugins,
    required this._failures,
    required this._onCount,
  }) {
    _followed = [
      _repositories.watch(system).listen((rows) {
        _sources = [
          for (final one in rows)
            if (one.state == ExtensionRepository.activeState) one,
        ];
        if (_isOfAddOns) {
          _on = {
            for (final one in _sources!)
              if (one.enabled) ExtensionIds.stremio(one.url),
          };
        }
        _faultsChanged();
      }, onError: _missed),
      if (!_isOfAddOns) ...[
        _failures.watch(system: system).listen((rows) {
          _failed = rows;
          _faultsChanged();
        }, onError: _missed),
        _plugins.watch(system).listen(_installedAre, onError: _missed),
      ],
      _ref.read(hostChecksProvider).changes.listen((_) {
        if (!setEquals(_sitesNow(), _sites)) _changed();
      }),
      if (extensionSystemSwitch(system) case final key?)
        _ref.read(preferencesProvider).watch(key).listen((isOn) {
          if (isOn == _isSystemOn) return;
          _isSystemOn = isOn;
          _changed();
        }),
    ];
    if (system == ExtensionSystem.nuvio) {
      _missing = _ref.container.listen(
        nuvioPasswordsMissingProvider,
        (_, _) => _changed(),
      );
    }
  }

  final ExtensionSystem system;
  final Ref _ref;
  final ExtensionRepositoryStore _repositories;
  final ExtensionPluginStore _plugins;
  final ExtensionFailureStore _failures;
  final void Function(int count) _onCount;

  late final IdleScheduler _scheduler = _ref.read(idleSchedulerProvider);
  late final List<StreamSubscription<Object?>> _followed;
  bool _isClosed = false;

  /// Whether a count was asked for, and may still wait for its turn.
  bool _isAsked = false;

  /// Whether [system]'s extensions are Stremio's add-ons: each is a repository of
  /// its own. No row says that one is installed, and none why it doesn't load.
  bool get _isOfAddOns => system == ExtensionSystem.stremio;

  /// What the tables gave last; null until they have.
  late List<ExtensionFailureRecord>? _failed = _isOfAddOns ? const [] : null;
  List<ExtensionRepository>? _sources;

  /// What is installed, as far as the count goes by it.
  late Set<(String, {bool isOn, String? from})>? _there = _isOfAddOns
      ? const {}
      : null;

  /// Whether the tables have told that nothing is there: no repository or add-on,
  /// also none that is off, and no extension.
  bool get hasNothing =>
      (_sources?.isEmpty ?? false) && (_there?.isEmpty ?? false);

  /// What the manifests of the add-ons said at the last count, by their
  /// addresses: whether each has to be set up, and when it was written.
  Map<String, ({DateTime? at, bool needsSetup})> _manifests = const {};

  /// The sites as they were when anything changed last ([_sitesNow]).
  Set<String> _sites = const {};

  /// Whether [system] is switched on; true for one that has no switch.
  late bool _isSystemOn = switch (extensionSystemSwitch(system)) {
    final key? => _ref.read(preferencesProvider).peek(key),
    null => true,
  };

  /// Whether [system] installs its extensions. Nuvio doesn't: a scraper's row
  /// there is the person's choice, and one without a row is on when its list
  /// says so, which only the shelf knows.
  bool get _hasInstalls => system != ExtensionSystem.nuvio;

  /// Those that are on: nothing else counts, whatever is stored of it, or
  /// registered for a moment longer.
  Set<ExtensionId> _on = const {};

  /// Those that somebody switched off.
  Set<ExtensionId> _off = const {};

  /// Whether [id] is on, as far as the rows alone can say it.
  bool _isOn(ExtensionId id) =>
      _hasInstalls ? _on.contains(id) : !_off.contains(id);

  /// Nuvio's scrapers that wait for their password.
  ProviderSubscription<Set<ExtensionId>>? _missing;
  Set<ExtensionId> get _passwordsMissing => _missing?.read() ?? const {};

  /// The hosts the stored faults are about.
  Set<String> _faultHosts = const {};

  /// Who is registered, followed while a site wants a person that an extension
  /// has met ([_followRegistered]).
  StreamSubscription<Object?>? _registered;

  /// Whose such sites were at the last count ([_metNow]); null before the first.
  Map<String, Set<ExtensionId>>? _met;

  String get _task => 'extensions.attention.${system.name}';

  void close() {
    _isClosed = true;
    unawaited(_registered?.cancel());
    _missing?.close();
    for (final one in _followed) {
      unawaited(one.cancel());
    }
    if (_isAsked) _scheduler.cancel(_task);
  }

  void _installedAre(List<ExtensionPluginRecord> rows) {
    final there = {
      for (final one in rows)
        if (one.installed || !_hasInstalls)
          (one.id.id, isOn: one.enabled, from: one.repositoryUrl),
    };
    if (setEquals(there, _there)) return;
    _there = there;
    _on = {
      for (final one in rows)
        if (one.installed && one.enabled) one.id,
    };
    _off = {
      for (final one in rows)
        if (!one.enabled) one.id,
    };
    _changed();
  }

  void _missed(Object error) => _ref.read(extensionLogProvider)(
    'attention: ${system.name} not read: ${error.runtimeType}',
    warning: true,
  );

  /// The sites' checks that the count goes by, each as one text: those that want
  /// a person, with who met them, and what became of those that a failure is
  /// about, or that something met that failed. It is asked at each request that
  /// meets a check, so it builds nothing for the others, and asks nobody which
  /// extension a source is.
  Set<String> _sitesNow() {
    final checks = _ref.read(hostChecksProvider).since(_runStart);
    if (checks.isEmpty) return const {};
    final hasFailed = _failed?.isNotEmpty ?? false;
    return {
      for (final check in checks)
        if (check.wantsPerson)
          '${check.host} ${(check.sources.toList()..sort()).join(' ')}'
        else if (hasFailed && check.sources.isNotEmpty ||
            _faultHosts.any(
              (host) => host == check.host || host.endsWith('.${check.host}'),
            ))
          '${check.host} ${check.state.name}',
    };
  }

  void _faultsChanged() {
    _faultHosts = {
      for (final one in _failed ?? const <ExtensionFailureRecord>[])
        ?catalogFaultOf(one.message).host,
      for (final one in _sources ?? const <ExtensionRepository>[])
        if (one.lastError case final error?) ?catalogFaultOf(error).host,
    };
    _changed();
  }

  /// Whether a site wants a person that something has met here.
  bool get _hasSite => _ref
      .read(hostChecksProvider)
      .since(_runStart)
      .any((one) => one.wantsPerson && one.sources.isNotEmpty);

  /// The extensions that have met each site that wants a person, of those that
  /// are registered now.
  Map<String, Set<ExtensionId>> _metNow() => {
    // It asks nobody who is registered while there is no such site.
    if (_hasSite)
      for (final MapEntry(key: host, value: check) in _checks().entries)
        if (check.wantsPerson) host: check.extensions,
  };

  static bool _isSame(
    Map<String, Set<ExtensionId>> one,
    Map<String, Set<ExtensionId>>? other,
  ) =>
      other != null &&
      one.length == other.length &&
      one.entries.every((site) => setEquals(site.value, other[site.key]));

  /// Whose such a site is goes by who is registered, and that follows the rows a
  /// moment later: a count that was made in between would stand for good. A whole
  /// shelf that registers asks for one count, and for none where such a site is
  /// nobody else's by it: an update pass registers every extension it updates.
  /// Whose an add-on's is, its row says.
  void _followRegistered() {
    if (_isOfAddOns) return;
    if (!_hasSite) {
      unawaited(_registered?.cancel());
      _registered = null;
      return;
    }
    _registered ??= _ref.read(skyStreamRuntimeProvider).registryChanged.listen((
      _,
    ) {
      if (!_isClosed && !_isAsked && !_isSame(_metNow(), _met)) _ask();
    });
  }

  void _changed() {
    if (_isClosed || _failed == null || _sources == null || _there == null) {
      return;
    }
    _sites = _sitesNow();
    _followRegistered();
    if (!_mayWait()) {
      if (_isAsked) _scheduler.cancel(_task);
      _isAsked = false;
      return _tell(0);
    }
    _ask();
  }

  /// Asks for a count once it is quiet. One that is pending is replaced, so a
  /// check of forty repositories, which writes forty times, is counted once, when
  /// it is over.
  void _ask() {
    _isAsked = true;
    _scheduler.schedule(
      IdleTask(
        id: _task,
        priority: IdlePriority.low,
        notBefore: clock.now().add(_quiet),
        run: _count,
      ),
    );
  }

  void _tell(int count) {
    _met = _metNow();
    _onCount(count);
  }

  Future<void> _count(IdleContext idle) async {
    _isAsked = false;
    if (_isClosed) return;
    if (!_mayWait()) return _tell(0);
    // A row that changes while it is read is read again.
    final dates = {for (final one in _sources!) one.url: _dateOf(one)};
    try {
      // Its own reader, for this once: what it made of the lists goes with it.
      final shelf = extensionShelfOf(
        system,
        repositories: _repositories,
        plugins: _plugins,
        failures: _failures,
      );
      ShelfView? view;
      await for (final step in shelf.read(
        goesOn: () async {
          // A film starts, say, or somebody presses a key: the next list waits
          // until the app is idle again.
          if (idle.shouldYield) await idle.yieldNow();
          return !_isClosed && !idle.isCancelled;
        },
      )) {
        view = step;
      }
      // Without its last step it was ended: whoever did that wants no count.
      if (_isClosed || view == null || view.repositories == null) return;
      if (_isOfAddOns) {
        _manifests = {
          for (final one in view.repositories ?? const <ShelfRepository>[])
            one.url: (at: dates[one.url], needsSetup: hubNeedsSetup(one)),
        };
      }
      // What changed meanwhile is counted next.
      _tell(
        _mayWait()
            ? hubWaiting(view, _checks(), passwordsMissing: _passwordsMissing)
            : 0,
      );
    } on Object catch (error) {
      if (!_isClosed) _missed(error);
    }
  }

  Map<String, HubCheck> _checks() => hubChecksOf(
    _ref.read(hostChecksProvider).since(_runStart),
    registered: () =>
        _isOfAddOns ? const [] : _ref.read(skyStreamRuntimeProvider).registered,
    addOns: _isOfAddOns ? _on : const {},
  );

  /// Whether anything here may count, as far as the rows alone can say it. A no
  /// is one; a yes is for [hubWaiting] to decide, with the lists.
  bool _mayWait() {
    if (!_isSystemOn) return false;
    late final sites = HubSites(_checks());
    return _failed!.any((row) => _isOn(row.id) && _mayCount(row)) ||
        _passwordsMissing.any(_isOn) ||
        _sources!.any((one) {
          if (!one.enabled) return false;
          if (_isOfAddOns && _mayNeedSetup(one)) return true;
          final fault = catalogFaultOf(one.lastError ?? '');
          return _wantsPerson(fault.code) &&
              (sites.ofFault(fault)?.wantsPerson ?? false);
        }) ||
        // Whose a site is takes a walk over all that is registered.
        _hasSite &&
            _checks().values.any(
              (check) =>
                  check.wantsPerson &&
                  check.extensions.any(
                    (id) => id.system == system && _isOn(id),
                  ),
            );
  }

  /// Whether [one] has to be set up, or its manifest is another than the one that
  /// was read.
  bool _mayNeedSetup(ExtensionRepository one) => switch (_manifests[one.url]) {
    (:final at, :final needsSetup) when at == _dateOf(one) => needsSetup,
    _ => true,
  };

  /// What moves whenever the list of [one] is another.
  static DateTime? _dateOf(ExtensionRepository one) =>
      one.lastUpdatedAt ?? one.lastCheckedAt;

  static bool _mayCount(ExtensionFailureRecord row) {
    if (row.attempts >= 2) return true;
    return switch (row.kind) {
      // Of one that is installed, it says that its files are missing.
      ExtensionFailureKinds.install => true,
      ExtensionFailureKinds.load => switch (loadFaultOf(row.message)
          .fault
          .code) {
        CatalogFaultCode.hung => true,
        final code => _wantsPerson(code),
      },
      _ => _wantsPerson(catalogFaultOf(row.message).code),
    };
  }

  static bool _wantsPerson(CatalogFaultCode? code) =>
      code == CatalogFaultCode.needsPerson;

  /// Before any check: they are this launch's alone.
  static final DateTime _runStart = DateTime.fromMillisecondsSinceEpoch(0);
}
