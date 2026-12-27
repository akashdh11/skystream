/// The registry of loaded SkyStream plugins over the JS pool (plan 2D-12).
library;

import 'dart:async';
import 'dart:convert';

import 'package:meta/meta.dart' show immutable, visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionDataStore, ExtensionFailureKinds, ExtensionFailureStore;

import '../catalog/load_fault.dart';
import '../js/bridge/main_bridge.dart'
    show kSkyStreamProvidersKey, kSkyStreamSavedKey;
import '../js/js_pool.dart';
import '../js/ports.dart';
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../runtime/registry_changes.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'skystream_form.dart';
import 'skystream_models.dart';
import 'skystream_plugin_source.dart';
import 'skystream_provider.dart';
import 'skystream_secrets.dart' show skyStreamSecretKeysOf;
import 'skystream_slot.dart';

/// One SkyStream plugin the runtime has registered, as
/// [SkyStreamRuntime.registered] lists it (Ruling 2J-4).
@immutable
final class SkyStreamRegistered {
  const SkyStreamRegistered({
    required this.plugin,
    required this.name,
    required this.registration,
    required this.providers,
  });

  /// The plugin: `skystream:<packageName>`.
  final ExtensionId plugin;

  /// Its manifest's name, else its package name.
  final String name;

  /// Which registration of the package this is (Ruling 2J-39 (3)): 1 for its
  /// first, and one more at each [SkyStreamRuntime.register] that makes it
  /// anew, of a changed source or after an [SkyStreamRuntime.unregister], and
  /// at each save of its settings ([SkyStreamRuntime.preferencesChanged]). A
  /// register of the source as it stands, or one refused, keeps it. So a
  /// reader tells a new registration from the one it saw, as it tells a
  /// dynamic plugin's list asked for one registration from the next.
  final int registration;

  /// The providers it serves, in its order, each a namespace the runtime has
  /// a provider for ([SkyStreamRuntime.provider]): the base provider alone
  /// for a one-provider plugin, else its sub-providers, those its manifest
  /// declares or, for a dynamic plugin, the list
  /// [SkyStreamRuntime.providersOf] gave, which may be empty. Null while a
  /// dynamic plugin's list is unread.
  ///
  /// Each namespace is listed once (Rulings 2J-35 and 2J-38): of two
  /// sub-providers that give one (an id repeated, or two ids that differ only
  /// where a namespace writes `_`), the last, the one the registry built for
  /// it, where the namespace first comes. The settings and bootstrap
  /// namespaces are never among them: a sub-provider whose id makes one of
  /// their names (`settings`, `bootstrap`) is left out.
  final List<SkyStreamServed>? providers;

  @override
  bool operator ==(Object other) =>
      other is SkyStreamRegistered &&
      other.plugin == plugin &&
      other.name == name &&
      other.registration == registration &&
      _sameServed(other.providers, providers);

  @override
  int get hashCode {
    final providers = this.providers;
    return Object.hash(
      plugin,
      name,
      registration,
      providers == null ? null : Object.hashAll(providers),
    );
  }

  /// Its label, its registration and its providers' namespaces: nothing a
  /// log must not hold.
  @override
  String toString() =>
      'SkyStreamRegistered(${plugin.label} #$registration, '
      '${providers ?? 'unread'})';
}

/// One provider a registered SkyStream plugin serves
/// ([SkyStreamRegistered.providers]).
@immutable
final class SkyStreamServed {
  const SkyStreamServed({
    required this.namespace,
    required this.name,
    this.subId,
  });

  /// Its namespace, which [SkyStreamRuntime.provider] takes: the package's
  /// [SkyStreamRuntime.baseNamespaceOf] for the base provider, else
  /// [SkyStreamRuntime.subNamespaceOf] the package and [subId].
  final String namespace;

  /// Its name: the plugin's own ([SkyStreamRegistered.name]) for the base
  /// provider, else the sub-provider's, or the plugin's when that name is
  /// blank (Ruling 2J-38).
  final String name;

  /// The sub-provider's id, as the plugin gave it; null for the base
  /// provider.
  final String? subId;

  @override
  bool operator ==(Object other) =>
      other is SkyStreamServed &&
      other.namespace == namespace &&
      other.name == name &&
      other.subId == subId;

  @override
  int get hashCode => Object.hash(namespace, name, subId);

  @override
  String toString() => 'SkyStreamServed($namespace)';
}

/// Whether [a] and [b] list the same providers in the same order: both null,
/// or equal one by one.
bool _sameServed(List<SkyStreamServed>? a, List<SkyStreamServed>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The SkyStream plugins the app has loaded, each a package with one runtime
/// slot on the pool (Ruling 2D-4), and the provider of each of its namespaces.
///
/// **Namespaces**, as v2's `ExtensionManager` named them
/// (`extension_manager.dart:93-133, 368-579`):
/// - a one-provider plugin has its own namespace, [baseNamespaceOf];
/// - a plugin that declares sub-providers has one namespace each,
///   [subNamespaceOf], and none of its own;
/// - a dynamic plugin (`"providers": []`) asks [bootstrapNamespaceOf] for its
///   sub-providers ([providersOf]), and then has one namespace each;
/// - every plugin has its settings namespace, [settingsNamespaceOf].
///
/// The plugin's own namespace and its settings take the person's custom base
/// URL. A sub-provider takes its own base URL, or its id as
/// `manifest.providerId` when it has none. The bootstrap namespace takes
/// neither.
///
/// **Laziness** (Ruling 2D-14). Registering a plugin evaluates nothing: the
/// package's slot opens on the first call of any of its namespaces, and each
/// namespace is evaluated into it on its own first call. Code compiles in the
/// worker.
///
/// **The slot** (Ruling 2D-44) is one per package, shared by its providers
/// ([SkyStreamSlot]). [preferencesChanged] and [unregister] close it through
/// the pool, so its running calls end [ExtensionCancelled].
///
/// **What it can be set to** (plan 6D, 6D-R2): [formOf] and [hasForm]. After a
/// save, [preferencesChanged]; after a load that failed, [loadAgain].
///
/// **One that doesn't load has a `load` row** (plan 6C, 6C-R3), which says why:
/// its script threw, or took too long. It is one failure for each time the
/// package's slot opens, however many of its namespaces were asked. The row goes
/// as soon as the package loads again: after an update, a save, another try, or
/// in the next run of the app. The pool writes the rows of one that ran out of
/// memory, or hung.
///
/// **An update drains** (plan 2H-5, Ruling 2H-17). A package registered again
/// with other code takes the new code at once, and the slot of the old one
/// stays open only for the calls it has in flight, which answer on the old
/// code: it closes once they have ended. Such a slot is the package's still:
/// [preferencesChanged], [unregister], a change of its custom base URL alone,
/// and [close] end its calls as they end the package's own.
///
/// **What it lists** (Ruling 2J-4): [registered], each package with the
/// providers it serves, and [registryChanged], which fires as that changes.
final class SkyStreamRuntime implements RegistryChanges {
  /// A registry over [pool], whose slots take their preference snapshots from
  /// the pool's own bridge (Ruling 2D-49). [data] keeps the providers lists,
  /// [addresses] resolves the plugins' stream addresses, and [clearance]
  /// gives their sites' clearance. Warnings go to [log], by label. [failures]
  /// has the plugins' `load` rows. A form waits [formLimit] for the script.
  SkyStreamRuntime({
    required this._pool,
    required this._data,
    required this._addresses,
    required this._clearance,
    this._log,
    this._failures,
    @visibleForTesting this._formLimit = const Duration(seconds: 20),
  });

  final JsPool _pool;
  final ExtensionDataStore _data;
  final StreamAddresses _addresses;
  final ClearanceAccess _clearance;
  final ExtensionLog? _log;
  final ExtensionFailureStore? _failures;

  /// How long a form waits for a plugin's script from its opening on, the load
  /// included (6D-R2).
  final Duration _formLimit;

  /// The runtime's own scope (Ruling 2D-43): each package's asks run under a
  /// child of it, which [unregister] cancels, and [close] cancels it all.
  final _scope = CallScope();

  /// The packages registered, by package name.
  final _packages = <String, _Package>{};

  /// The number of the last registration of each package ever registered
  /// here, by package name: kept across an [unregister], so a package
  /// registered again takes the next ([SkyStreamRegistered.registration]).
  final _registrations = <String, int>{};

  /// The provider of each namespace registered.
  final _providers = <String, SkyStreamProvider>{};

  /// The slots of registrations an update replaced whose calls still run, by
  /// package name: each closes once they have ended, and leaves then.
  final _draining = <String, Set<SkyStreamSlot>>{};
  bool _closed = false;

  /// What [registryChanged] gives.
  final _changes = StreamController<void>.broadcast();

  /// Fires after the registry changed (Ruling 2J-4):
  /// - a [register] that changed it: a package new to it, or one whose source
  ///   changed. A source registered again unchanged fires nothing, and
  ///   neither does one refused;
  /// - an [unregister] of a package registered;
  /// - a dynamic plugin's list that [providersOf] gave where none was, or
  ///   that differs from the one before. An ask that fails gives none;
  /// - a save of a package's settings ([preferencesChanged]).
  ///
  /// [registered] holds the change. A broadcast stream, which ends at
  /// [close].
  @override
  Stream<void> get registryChanged => _changes.stream;

  /// Every package registered, in registration order (one registered again
  /// keeps its place, and one registered after its [unregister] comes last),
  /// each with the providers it serves ([SkyStreamRegistered.providers]). It
  /// reads nothing and runs nothing: a dynamic plugin's list is unread until
  /// [providersOf] gives it. Unmodifiable, as each list in it is.
  List<SkyStreamRegistered> get registered => List.unmodifiable([
    for (final package in _packages.values)
      SkyStreamRegistered(
        plugin: package.source.id,
        name: package.name,
        registration: package.registration,
        providers: package.served,
      ),
  ]);

  /// [packageName] as a namespace: every character outside `[A-Za-z0-9]` is
  /// `_`. A one-provider plugin's namespace.
  static String baseNamespaceOf(String packageName) =>
      packageName.replaceAll(_notAlphanumeric, '_');

  /// The namespace of [packageName]'s settings.
  static String settingsNamespaceOf(String packageName) =>
      '${baseNamespaceOf(packageName)}__settings';

  /// The namespace a dynamic plugin [packageName] is asked for its
  /// sub-providers in.
  static String bootstrapNamespaceOf(String packageName) =>
      '${baseNamespaceOf(packageName)}__bootstrap';

  /// The namespace of [packageName]'s sub-provider [subId].
  static String subNamespaceOf(String packageName, String subId) =>
      '${baseNamespaceOf(packageName)}__${subId.replaceAll(_notAlphanumeric, '_')}';

  static final _notAlphanumeric = RegExp('[^a-zA-Z0-9]');

  /// Registers [source], and the providers of the namespaces it declares. It
  /// evaluates nothing, and reads no code (Rulings 2D-14 and 2H-2).
  ///
  /// A package registered before with an unchanged source (the same version,
  /// script or folder, manifest and custom base URL, so the same wrapped text)
  /// keeps its registration and its slot: its calls go on, and nothing loads
  /// again. But when its script failed to load and somebody has taken the
  /// `load` row away since, as the switch does, it begins anew: its next call
  /// loads it, and says what comes of it.
  ///
  /// One whose source changed is replaced, and its namespaces are the new
  /// source's at once:
  /// - **its code changed** (its version, script, folder or manifest): an ask
  ///   of its providers that runs is cancelled, and its slot drains
  ///   (Ruling 2H-17). Its calls in flight answer on the old code, and the
  ///   slot closes once they have ended ([SkyStreamSlot.closeWhenIdle]). This
  ///   waits for that close only when none was in flight, when it comes at
  ///   once, and never for a call;
  /// - **its custom base URL alone changed:** its slot closes, so its running
  ///   calls end [ExtensionCancelled], as a slot of it that still drains does.
  ///
  /// The registry changes before this first waits, so sources registered one
  /// after another in one turn take effect together. It fires
  /// [registryChanged] then, unless the source was unchanged.
  ///
  /// A source whose providers list cannot be read fails with its
  /// [FormatException] and changes nothing: the list is read before anything
  /// else, so a registration before it stays whole.
  Future<void> register(SkyStreamPluginSource source) async {
    if (_closed) throw ExtensionCancelled(source.id);
    final packageName = source.packageName;
    final earlier = _packages[packageName];
    if (earlier != null && _unchanged(earlier.source, source)) {
      _beginAnewIfCleared(earlier);
      return;
    }
    final declared = source.declaredProviders;
    if (earlier != null) _forgetNamespaces(earlier);
    // The list a dynamic plugin made serves on through a change of its website
    // address, a save's, until it has made another (6D-R3).
    final made = earlier != null && _sameCode(earlier.source, source)
        ? earlier.subProviders
        : null;
    late final _Package package;
    package = _Package(
      source,
      SkyStreamSlot(
        pool: _pool,
        owner: source.id,
        opening: () => _learnSecrets(
          source.id,
          readSkyStreamFields(source.manifest['settings']),
        ),
        loadTold: (failure) => _loadTold(package, failure),
      ),
      CallScope(parent: _scope),
      declared == null
          ? null
          : List<SkyStreamSubProvider>.unmodifiable(declared),
      name: _nameOf(source),
      registration: _nextRegistrationOf(packageName),
    );
    _packages[packageName] = package;
    if (declared == null) {
      final base = baseNamespaceOf(packageName);
      _add(package, base, customBaseUrl: source.customBaseUrl);
      package.served = List<SkyStreamServed>.unmodifiable([
        SkyStreamServed(namespace: base, name: package.name),
      ]);
    } else {
      for (final sub in declared) {
        _addSub(package, sub);
      }
      // A dynamic plugin's stay unread until providersOf gives them.
      if (declared.isNotEmpty) {
        package.served = _servedOf(packageName, package.name, declared);
      } else if (made != null) {
        _setDynamic(package, made);
        package
          ..subProviders = made
          ..listIsOld = true;
      }
    }
    _add(
      package,
      settingsNamespaceOf(packageName),
      customBaseUrl: source.customBaseUrl,
    );
    _registryChanged();
    // Switched off and on again, or updated: its row went, and it still
    // doesn't run before the app starts again.
    if (_pool.isRefused(source.id)) {
      package.loadRow = _pool.keepRefusal(source.id);
    }
    if (package.listIsOld) _askListAgain(package);
    if (earlier == null) return;
    if (_sameCode(earlier.source, source)) {
      // Its custom base URL alone: 2D's cancel, for the old slot and any that
      // still drains.
      await Future.wait([_drop(earlier), _closeDraining(packageName)]);
      return;
    }
    earlier.scope.cancel();
    final idle = earlier.slot.callsInFlight == 0;
    final closed = _drain(packageName, earlier.slot);
    if (idle) {
      await closed;
    } else {
      unawaited(closed);
    }
  }

  /// The provider of [namespace], or null when no package registered has it.
  /// A dynamic plugin's sub-providers are known once [providersOf] has given
  /// them.
  SkyStreamProvider? provider(String namespace) => _providers[namespace];

  /// [packageName]'s sub-providers, whose namespaces are known from then on:
  /// - a plugin that declares them gives its manifest's, and one with a single
  ///   provider gives none, running nothing;
  /// - a dynamic plugin gives the list cached under
  ///   `<packageName>:`[kSkyStreamProvidersKey] for its version. With none
  ///   cached, it asks its bootstrap namespace's `getProviders()` once, at
  ///   [CallPriority.background] under the runtime's scope, and caches the
  ///   answer with the version (Rulings 2D-14, 2D-43 and 2D-44). Asks that
  ///   overlap share that one call. The list it read or asked for is kept for
  ///   the registration, so later calls neither read nor decode the store;
  ///   [register] of a changed source, and [unregister], drop it.
  ///
  /// An empty answer is given, and not cached: v2 loaded no sub-provider for
  /// it, and asked again at its next sync. A failed ask fails with its own
  /// [ExtensionFailure], and is not cached either. [unregister] cancels an ask
  /// that runs. A package that is not registered fails with a [StateError].
  ///
  /// **After a save** of the plugin's settings its list is old (6D-R3), also
  /// after the app was closed ([kSkyStreamSavedKey]). The old list is given, and
  /// serves, while another ask runs behind it at background, one at a time: the
  /// save's own, then one at the list's first read after a start and at each
  /// later call of this. An ask that fails, or answers nothing, leaves the old
  /// list as it is.
  ///
  /// Every list it gives is unmodifiable: its callers share it.
  Future<List<SkyStreamSubProvider>> providersOf(String packageName) {
    final id = ExtensionId(ExtensionSystem.skystream, packageName);
    if (_closed) return Future.error(ExtensionCancelled(id));
    final package = _packages[packageName];
    if (package == null) {
      return Future.error(StateError('${id.label} is not registered'));
    }
    final declared = package.declared;
    if (declared == null) return Future.value(const []);
    if (declared.isNotEmpty) return Future.value(declared);
    final known = package.subProviders;
    if (known != null) {
      if (package.listIsOld) _askListAgain(package);
      return Future.value(known);
    }
    final running = package.asking;
    if (running != null) return running;
    final scope = package.listScope;
    late final Future<List<SkyStreamSubProvider>> asking;
    return package.asking = asking = _dynamicProviders(package, scope)
        .whenComplete(() {
          if (!identical(package.asking, asking)) return;
          package.asking = null;
          if (package.listIsOld) _askListAgain(package);
        });
  }

  /// What [packageName] can be set to (6D-R2): what its manifest says at once,
  /// then the whole, once its script has answered `getSettings()`, at
  /// [CallPriority.onScreen]. One value when the script has answered already.
  ///
  /// - **It never fails.** When the script throws, hangs or can't be loaded, the
  ///   manifest's part comes again, with why ([SkyStreamForm.fault]). A package
  ///   that is not registered gives an empty form with a fault: ask
  ///   [SkyStreamForm.ofDetails] for one that is off.
  /// - **It waits 20 s** from its opening, the load included, and the pool gets
  ///   that limit, so that a script in a loop frees its worker then. A cancel of
  ///   [scope] ends the stream at once, with nothing more, and the ask too when
  ///   no other form waits for it: forms that open together share one.
  /// - **An answer is kept** for the registration, until a save
  ///   ([preferencesChanged]). A failure isn't: the next form asks again, for
  ///   what is missing alone, and loads a script anew that couldn't be loaded.
  /// - **A dynamic plugin's list** is part of it, so one that can't be had is a
  ///   fault too. An old one is asked for again ([providersOf]), and serves here
  ///   too until then.
  /// - **A save, or an update,** while it waits: it goes on with what the package
  ///   is now, its manifest's part first.
  Stream<SkyStreamForm> formOf(
    String packageName, {
    required CallScope scope,
  }) async* {
    var package = _packages[packageName];
    if (_closed || package == null) {
      yield const SkyStreamForm(version: 0).withFault(
        ExtensionCancelled(ExtensionId(ExtensionSystem.skystream, packageName)),
      );
      return;
    }
    while (true) {
      final asked = package!;
      final registration = asked.registration;
      if (asked.listIsOld) _askListAgain(asked);
      final known = _formNow(asked);
      if (known.complete) {
        yield known;
        return;
      }
      // Before the first value: the time runs from the opening.
      final answer = _untilNobodyWaits(asked, scope);
      yield known;
      final fault = await answer;
      if (scope.isCancelled) return;
      package = _packages[packageName];
      if (fault is ExtensionCancelled &&
          package != null &&
          package.registration != registration) {
        continue;
      }
      final form = _formNow(asked);
      yield fault == null ? form : form.withFault(fault);
      return;
    }
  }

  /// Whether [packageName] has anything to set: true when its manifest says so,
  /// or its script has; false when neither has, and the script has answered all
  /// it was asked. Null when only the script knows and hasn't answered ([formOf]
  /// asks), and for a package that isn't registered. It runs nothing.
  bool? hasForm(String packageName) {
    final package = _packages[packageName];
    if (package == null) return null;
    final form = _formNow(package);
    return form.isEmpty ? (form.complete ? false : null) : true;
  }

  /// The person's own website address [packageName] is registered with, null
  /// for none, or for a package that isn't registered ([isRegistered]).
  String? addressOf(String packageName) =>
      _packages[packageName]?.source.customBaseUrl;

  /// Whether [packageName] is registered: installed and on, and read.
  bool isRegistered(String packageName) => _packages.containsKey(packageName);

  /// Whether [loadAgain] can help [packageName]: it is registered, and not
  /// refused until the app starts again for having hung twice.
  bool canLoadAgain(String packageName) =>
      !_closed &&
      _packages.containsKey(packageName) &&
      !_pool.isRefused(ExtensionId(ExtensionSystem.skystream, packageName));

  /// Forgets that [packageName]'s script failed to load, and loads it now
  /// (6D-R7), as its first provider, or, for a dynamic plugin whose list is not
  /// known, by asking for the list. Its slot and its running calls stay.
  ///
  /// It completes once the script is loaded and the package's `load` row is
  /// gone. Its registration counts one up, and [registryChanged] fires, so that
  /// Home asks it again and drops the failure it had kept; a list that nobody
  /// had tells that by itself.
  ///
  /// It fails with the load's own [ExtensionFailure], which becomes the
  /// `load` row, so that the row says why anew. For a package that is refused
  /// ([canLoadAgain]) the row stays as the pool wrote it, and a cancel of
  /// [scope] writes nothing. A package that is not registered fails with a
  /// [StateError].
  Future<void> loadAgain(String packageName, {required CallScope scope}) async {
    final id = ExtensionId(ExtensionSystem.skystream, packageName);
    if (_closed || scope.isCancelled) throw ExtensionCancelled(id);
    final package = _packages[packageName];
    if (package == null) throw StateError('${id.label} is not registered');
    package.slot.forgetLoadFailures();
    final asksList = package.makesList && package.subProviders == null;
    try {
      if (asksList) {
        await _raced(id, scope, () => providersOf(packageName));
      }
      // A list that was stored says nothing of the script.
      if (!package.slot.toldOfLoad) {
        final first = package.served?.firstOrNull?.namespace;
        final provider =
            package.providers[first] ??
            package.providers[settingsNamespaceOf(packageName)]!;
        await provider.loadScript(scope: scope);
      }
    } on ExtensionFailure catch (failure) {
      // The load's own failure has its row by now, from the slot or the pool.
      // What is left ended the try another way: a worker that died, or a list
      // that nobody could make.
      if (failure.keep &&
          identical(_packages[packageName], package) &&
          !_pool.isRefused(id) &&
          !package.slot.toldLoadFailed &&
          failure is! ExtensionOutOfMemory &&
          failure is! ExtensionTooLarge) {
        _keepLoadFailure(package, failure);
      }
      await package.loadRow;
      rethrow;
    }
    await package.loadRow;
    if (!asksList && identical(_packages[packageName], package)) {
      package.registration = _nextRegistrationOf(packageName);
      _registryChanged();
    }
  }

  /// [package] was registered again as it is. Its slot stays, with the load
  /// that failed in it, but the row may have gone: somebody switched the
  /// extension off and on, faster than the rows were read. Then its next call
  /// tries again; one that is refused until the app starts again has its row
  /// back.
  void _beginAnewIfCleared(_Package package) {
    final id = package.source.id;
    if (_pool.isRefused(id)) {
      package.loadRow = _pool.keepRefusal(id);
    } else if (package.slot.toldLoadFailed) {
      package.loadRow = _keepLoadRow(id, (failures) async {
        if (await failures.has(id, kind: ExtensionFailureKinds.load)) return;
        package.slot.forgetLoadFailures();
      });
    }
  }

  /// What [package]'s slot tells of its loads: [failure], or null once they
  /// work, when the row of a failure before goes, whoever wrote it. The code an
  /// update has replaced says nothing of the new one.
  void _loadTold(_Package package, ExtensionFailure? failure) {
    final id = package.source.id;
    if (!identical(_packages[id.id], package)) return;
    if (failure != null) return _keepLoadFailure(package, failure);
    package.loadRow = _keepLoadRow(
      id,
      (failures) => failures.clear(id, kind: ExtensionFailureKinds.load),
    );
  }

  /// Keeps [failure] as [package]'s `load` row, without the passwords among the
  /// plugin's preferences (6D-R5).
  void _keepLoadFailure(_Package package, ExtensionFailure failure) {
    final id = package.source.id;
    final told = failure is ExtensionFailed
        ? failure.scrubbed(_pool.bridge.secretsOf(id).scrub)
        : failure;
    package.loadRow = _keepLoadRow(
      id,
      (failures) => failures.record(
        id,
        ExtensionFailureKinds.load,
        storedLoadFailure(told),
      ),
    );
  }

  /// Runs [write] on the failure rows, for [id]'s `load` row. One that fails is
  /// warned of by its error's type: the load ended as it did.
  Future<void> _keepLoadRow(
    ExtensionId id,
    Future<void> Function(ExtensionFailureStore failures) write,
  ) async {
    final failures = _failures;
    if (failures == null) return;
    try {
      await write(failures);
    } on Object catch (error) {
      _warn('${id.label}: its load row failed (${error.runtimeType})');
    }
  }

  /// Unloads [packageName]: its slot closes, so its running calls end
  /// [ExtensionCancelled], an ask of its providers that runs is cancelled,
  /// and its namespaces go. A slot of it that still drains closes too, ending
  /// its calls the same way: nothing of the package runs on. A provider of it
  /// that a caller kept refuses every later call. A package that was
  /// registered fires [registryChanged]. Once nothing of it runs, what was known
  /// of its passwords goes too, unless it is registered again by then.
  Future<void> unregister(String packageName) async {
    final draining = _closeDraining(packageName);
    final package = _packages.remove(packageName);
    if (package == null) return draining;
    _forgetNamespaces(package);
    _registryChanged();
    await Future.wait<void>([_drop(package), draining]);
    if (!_packages.containsKey(packageName)) {
      _pool.bridge.forgetSecretsOf(package.source.id);
    }
  }

  /// The bytes [packageName]'s runtime holds now: QuickJS's own count of its
  /// heap, read in its worker through [JsPool.usedBytesOf] (Ruling 2D-50).
  /// Null when the package is not registered, or has no slot open: no call
  /// has opened one yet, or it was closed, unloaded, or on a worker that is
  /// gone. It opens nothing.
  Future<int?> usedBytesOf(String packageName) =>
      _packages[packageName]?.slot.usedBytes() ?? Future.value();

  /// Takes up a save of [packageName]'s settings (6D-R3), once its values are
  /// stored: its open slot is closed, so its running calls end
  /// [ExtensionCancelled], and its next call opens it again with a fresh
  /// preference snapshot (Ruling 2D-26). A slot of it that still drains
  /// closes too: its calls hold the old snapshot.
  ///
  /// Its registration counts one up, and [registryChanged] fires: by that count
  /// Home asks it again. So this is not for a save that moved the plugin's
  /// website address, which the join registers anew: that is one count already.
  ///
  /// What its script said of its settings is forgotten, and a dynamic plugin is
  /// asked for its list again ([providersOf]), an ask that runs dropped.
  void preferencesChanged(String packageName) {
    unawaited(_closeDraining(packageName));
    final package = _packages[packageName];
    if (package == null) return;
    package
      ..registration = _nextRegistrationOf(packageName)
      ..forgetAsks();
    unawaited(package.slot.refresh());
    _registryChanged();
    if (package.makesList) {
      package.listIsOld = package.subProviders != null;
      _askListAgain(package);
    }
  }

  /// The number of [packageName]'s next registration, counted.
  int _nextRegistrationOf(String packageName) =>
      _registrations.update(packageName, (last) => last + 1, ifAbsent: () => 1);

  // -- Its settings ------------------------------------------------------------

  /// What is known of [package]'s settings now: its manifest's, with its
  /// script's once that has answered, and the list it made.
  SkyStreamForm _formNow(_Package package) {
    final script = package.script;
    final made = package.subProviders;
    final form = script == null
        ? package.manifestForm
        : package.manifestForm.withScript(
            script,
            complete: package.listIsKnown,
          );
    return made == null ? form : form.withProviders(made);
  }

  /// Waits for [package]'s script to say what can be set, as long as [scope]
  /// stands, and gives why it didn't, or null when it did. The ask that runs is
  /// shared, and cancelled when all who waited have left. It never fails.
  Future<ExtensionFailure?> _untilNobodyWaits(
    _Package package,
    CallScope scope,
  ) async {
    final ask = package.settingsAsk ??= _askSettings(package);
    ask.waiting++;
    try {
      return await _raced(package.source.id, scope, () => ask.answer);
    } on ExtensionFailure catch (failure) {
      return failure;
    } finally {
      if (--ask.waiting == 0) {
        if (identical(package.settingsAsk, ask)) package.settingsAsk = null;
        // One that has given its answer cancels nothing: a call that hangs is
        // the pool's to end, and only one nobody cancelled tells it that the
        // worker hangs (Ruling 2D-30).
        if (ask.isOver) {
          ask.scope.detach();
        } else {
          ask.scope.cancel();
        }
      }
    }
  }

  /// An ask of [package]'s script what can be set, which ends in [_formLimit]
  /// from now, whatever the script does.
  _SettingsAsk _askSettings(_Package package) {
    // A person asks: a load that failed before is tried again.
    package.slot.forgetLoadFailures();
    final ask = _SettingsAsk(CallScope(parent: package.scope));
    ask.answer = _settingsAnswer(package, ask)
        .timeout(
          _formLimit,
          onTimeout: () => ExtensionTimedOut(package.source.id, _formLimit),
        )
        .whenComplete(() => ask.isOver = true);
    return ask;
  }

  /// Asks [package]'s script for its settings, unless it has answered that, and
  /// a dynamic plugin for a list nobody has read yet, and keeps the answers.
  /// Gives why one is missing, or null. The pool ends the call at [_formLimit].
  Future<ExtensionFailure?> _settingsAnswer(
    _Package package,
    _SettingsAsk ask,
  ) async {
    final id = package.source.id;
    try {
      if (package.script == null) {
        final settings =
            package.providers[settingsNamespaceOf(package.source.packageName)]!;
        final script = await settings.getSettings(
          scope: ask.scope,
          timeout: _formLimit,
        );
        // A save since then: what it was asked under is gone.
        if (!identical(package.settingsAsk, ask)) return ExtensionCancelled(id);
        _learnSecrets(id, script);
        package.script = script;
      }
      if (!package.listIsKnown) {
        await _raced(
          id,
          ask.scope,
          () => providersOf(package.source.packageName),
        );
      }
      return null;
    } on ExtensionTimedOut {
      return ExtensionTimedOut(id, _formLimit);
    } on ExtensionFailure catch (failure) {
      return failure;
    } on Object catch (error) {
      return ExtensionFailed(
        id,
        'its settings could not be read (${error.runtimeType})',
        isOurs: true,
      );
    }
  }

  /// Tells the pool which of [id]'s preferences are passwords, by [fields].
  void _learnSecrets(ExtensionId id, List<SkyStreamField> fields) =>
      _pool.bridge.secretsOf(id).learn(skyStreamSecretKeysOf(fields));

  /// What [work] gives, unless [scope] is cancelled first, which fails it
  /// [ExtensionCancelled] at once. [work] runs on.
  static Future<T> _raced<T>(
    ExtensionId id,
    CallScope scope,
    Future<T> Function() work,
  ) async {
    if (scope.isCancelled) throw ExtensionCancelled(id);
    final wait = CallScope(parent: scope);
    try {
      return await Future.any([
        work(),
        wait.whenCancelled.then<T>((_) => throw ExtensionCancelled(id)),
      ]);
    } finally {
      wait.detach();
    }
  }

  /// Unloads every package and refuses what comes later: running calls and
  /// asks end [ExtensionCancelled], the calls of slots that still drain too.
  /// [registryChanged] ends.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _scope.cancel();
    final packages = [..._packages.values];
    final draining = [for (final slots in _draining.values) ...slots];
    _packages.clear();
    _providers.clear();
    _draining.clear();
    // Its readers hear the end; the close waits for none of them.
    unawaited(_changes.close());
    await Future.wait([
      for (final package in packages) package.slot.close(),
      for (final slot in draining) slot.close(),
    ]);
  }

  // -- Providers -------------------------------------------------------------

  SkyStreamProvider _add(
    _Package package,
    String namespace, {
    String? customBaseUrl,
    String? providerId,
  }) {
    final kept = package.providers[namespace];
    if (kept != null &&
        kept.customBaseUrl == customBaseUrl &&
        kept.providerId == providerId) {
      return kept;
    }
    final provider = SkyStreamProvider(
      pool: _pool,
      slot: package.slot,
      source: package.source,
      namespace: namespace,
      addresses: _addresses,
      clearance: _clearance,
      customBaseUrl: customBaseUrl,
      providerId: providerId,
      log: _log,
    );
    package.providers[namespace] = provider;
    final other = _providers[namespace];
    if (other != null && other.owner != provider.owner) {
      _warn(
        '${provider.owner.label} names a namespace that '
        '${other.owner.label} named; it is now the newer one',
      );
    }
    _providers[namespace] = provider;
    return provider;
  }

  /// The provider of [sub], as v2 built a sub-provider: its own base URL, or
  /// its id as `manifest.providerId` when it has none.
  SkyStreamProvider _addSub(_Package package, SkyStreamSubProvider sub) => _add(
    package,
    subNamespaceOf(package.source.packageName, sub.id),
    customBaseUrl: sub.baseUrl,
    providerId: sub.baseUrl == null ? sub.id : null,
  );

  /// Makes [subs] a dynamic package's sub-providers: their namespaces are
  /// registered, and those of an earlier list that are not in it go. They
  /// are the providers it serves, and [registryChanged] fires when they were
  /// unread or differ.
  void _addDynamic(_Package package, List<SkyStreamSubProvider> subs) {
    if (_setDynamic(package, subs)) _registryChanged();
  }

  /// [_addDynamic], which tells nobody. Whether the providers it serves are
  /// others now, or were unread.
  bool _setDynamic(_Package package, List<SkyStreamSubProvider> subs) {
    final namespaces = {
      for (final sub in subs) _addSub(package, sub).namespace,
    };
    for (final gone in package.dynamicNamespaces.difference(namespaces)) {
      final provider = package.providers.remove(gone);
      if (identical(_providers[gone], provider)) _providers.remove(gone);
    }
    package.dynamicNamespaces
      ..clear()
      ..addAll(namespaces);
    final served = _servedOf(package.source.packageName, package.name, subs);
    if (_sameServed(package.served, served)) return false;
    package.served = served;
    return true;
  }

  /// [subs] of [packageName], whose plugin is called [pluginName], as the
  /// providers it serves, in their order, one entry per namespace (Rulings
  /// 2J-35 and 2J-38):
  /// - when an id is repeated, or two ids differ only where [subNamespaceOf]
  ///   writes `_`, the namespace is listed where it first comes, as the last
  ///   sub-provider to give it: the one the registry built for it (`_add`
  ///   makes the provider anew for each), so its label names the provider a
  ///   call reaches;
  /// - a sub-provider whose namespace is the settings or the bootstrap one
  ///   (an id of `settings` or `bootstrap`) is left out: search never calls
  ///   an internal namespace;
  /// - a sub-provider whose name is blank is named by [pluginName].
  static List<SkyStreamServed> _servedOf(
    String packageName,
    String pluginName,
    List<SkyStreamSubProvider> subs,
  ) {
    final internal = {
      settingsNamespaceOf(packageName),
      bootstrapNamespaceOf(packageName),
    };
    final served = <String, SkyStreamServed>{};
    for (final sub in subs) {
      final namespace = subNamespaceOf(packageName, sub.id);
      if (internal.contains(namespace)) continue;
      // A key already there keeps its place; the entry is the later one.
      served[namespace] = SkyStreamServed(
        namespace: namespace,
        name: sub.name.trim().isEmpty ? pluginName : sub.name,
        subId: sub.id,
      );
    }
    return List.unmodifiable(served.values);
  }

  /// [source]'s name: its manifest's, unless that is no text or is blank,
  /// else its package name.
  static String _nameOf(SkyStreamPluginSource source) =>
      switch (source.manifest['name']) {
        final String name when name.trim().isNotEmpty => name,
        _ => source.packageName,
      };

  /// Tells [registryChanged]'s readers the registry changed: nobody, once
  /// the runtime is closed.
  void _registryChanged() {
    if (!_closed) _changes.add(null);
  }

  /// Takes [package]'s namespaces out of the registry, where they are still
  /// its own.
  void _forgetNamespaces(_Package package) {
    for (final MapEntry(key: namespace, value: provider)
        in package.providers.entries) {
      if (identical(_providers[namespace], provider)) {
        _providers.remove(namespace);
      }
    }
  }

  /// Whether [next] is [registered] again: the same code ([_sameCode]) and
  /// custom base URL, so every wrapped text is the same.
  static bool _unchanged(
    SkyStreamPluginSource registered,
    SkyStreamPluginSource next,
  ) =>
      identical(registered, next) ||
      (registered.customBaseUrl == next.customBaseUrl &&
          _sameCode(registered, next));

  /// Whether [next] has [registered]'s code: the same version, script or
  /// folder (by its path), and manifest, its keys in the same order, told by
  /// the manifests' keys ([SkyStreamPluginSource.manifestKey]). The join's
  /// sources made theirs on the worker that decoded them, so nothing is
  /// encoded here, on the calling isolate, at an emission (the final review's
  /// M1). A manifest that will not encode counts as changed.
  static bool _sameCode(
    SkyStreamPluginSource registered,
    SkyStreamPluginSource next,
  ) =>
      registered.version == next.version &&
      registered.script == next.script &&
      registered.folder?.path == next.folder?.path &&
      registered.manifestKey == next.manifestKey;

  /// Closes [package]'s slot for good, and cancels its asks.
  Future<void> _drop(_Package package) {
    package.scope.cancel();
    return package.slot.close();
  }

  /// Lets [slot], [packageName]'s slot of a registration an update replaced,
  /// drain: it is kept with the package's draining slots until it closes,
  /// once its calls in flight have ended.
  Future<void> _drain(String packageName, SkyStreamSlot slot) {
    final draining = _draining.putIfAbsent(packageName, () => {})..add(slot);
    return slot.closeWhenIdle().whenComplete(() {
      draining.remove(slot);
      if (draining.isEmpty && identical(_draining[packageName], draining)) {
        _draining.remove(packageName);
      }
    });
  }

  /// Closes [packageName]'s slots that still drain, now: their calls end
  /// [ExtensionCancelled].
  Future<void> _closeDraining(String packageName) {
    final draining = _draining.remove(packageName);
    if (draining == null) return Future.value();
    return Future.wait([
      for (final slot in [...draining]) slot.close(),
    ]);
  }

  // -- The providers list ------------------------------------------------------

  /// [package]'s list, which this registration has not read yet: the one kept
  /// for its version, else the plugin's own answer, under [scope].
  Future<List<SkyStreamSubProvider>> _dynamicProviders(
    _Package package,
    CallScope scope,
  ) async {
    final source = package.source;
    String? text;
    String? mark;
    try {
      text = await _data.get('${source.packageName}:$kSkyStreamProvidersKey');
      mark = await _data.get('${source.packageName}:$kSkyStreamSavedKey');
    } on Object catch (error) {
      _warn(
        '${source.id.label}: its providers list could not be read '
        '(${error.runtimeType}); it is asked for',
      );
    }
    _stopIfGone(package, scope);
    final cached = _cachedProviders(text, source.version);
    if (cached != null) {
      _addDynamic(package, cached.providers);
      package.listIsOld = cached.mark != mark;
      return package.subProviders = List<SkyStreamSubProvider>.unmodifiable(
        cached.providers,
      );
    }
    final providers = await _askList(package, scope, mark);
    _addDynamic(package, providers);
    final given = List<SkyStreamSubProvider>.unmodifiable(providers);
    // An empty answer is not kept, as it is not cached: the next call asks.
    if (given.isEmpty) {
      package.madeNone = true;
    } else {
      package.subProviders = given;
    }
    return given;
  }

  /// Asks [package], whose list is old or was being asked for, for another,
  /// behind the one it has: one ask at a time. An ask that fails or answers
  /// nothing changes nothing, and the list stays old (6D-R3).
  void _askListAgain(_Package package) {
    if (_closed || package.asking != null) return;
    if (package.subProviders == null) {
      // None is known: whoever needs it asks, and hears how that ended.
      unawaited(
        providersOf(package.source.packageName)
            .then<void>((_) {}, onError: (Object _) {}),
      );
      return;
    }
    late final Future<List<SkyStreamSubProvider>> asking;
    package.asking = asking = _listAgain(package, package.listScope)
        .whenComplete(() {
          if (identical(package.asking, asking)) package.asking = null;
        });
    asking.ignore();
  }

  Future<List<SkyStreamSubProvider>> _listAgain(
    _Package package,
    CallScope scope,
  ) async {
    // Read before the call: a save while it runs leaves another mark, so the
    // list it brings is old at once.
    final mark = await _data.get(
      '${package.source.packageName}:$kSkyStreamSavedKey',
    );
    _stopIfGone(package, scope);
    final providers = await _askList(package, scope, mark);
    if (providers.isEmpty) return providers;
    _addDynamic(package, providers);
    package.listIsOld = false;
    return package.subProviders = List<SkyStreamSubProvider>.unmodifiable(
      providers,
    );
  }

  /// Asks [package]'s bootstrap namespace for its list, and keeps one that
  /// isn't empty for its version, with the [mark] of the save it was asked
  /// under.
  Future<List<SkyStreamSubProvider>> _askList(
    _Package package,
    CallScope scope,
    String? mark,
  ) async {
    final source = package.source;
    // Its settings may be another address's by the time it answers, and so
    // would the list be that is kept with them.
    final hands = package.slot.hands;
    final bootstrap = package.bootstrap ??= SkyStreamProvider(
      pool: _pool,
      slot: package.slot,
      source: source,
      namespace: bootstrapNamespaceOf(source.packageName),
      addresses: _addresses,
      clearance: _clearance,
      log: _log,
    );
    final providers = await bootstrap.getProviders(
      scope: scope,
      priority: CallPriority.background,
    );
    _stopIfGone(package, scope);
    if (providers.isNotEmpty) {
      try {
        await _data.set(
          '${source.packageName}:$kSkyStreamProvidersKey',
          jsonEncode({
            'version': source.version,
            'providers': [for (final sub in providers) sub.toJson()],
            'saved': ?mark,
          }),
          onlyIf: () => package.slot.hands == hands,
        );
      } on Object catch (error) {
        _warn(
          '${source.id.label}: its providers list could not be kept '
          '(${error.runtimeType})',
        );
      }
      _stopIfGone(package, scope);
    }
    return providers;
  }

  /// The list cached in [text] for [version], with the mark of the save it was
  /// asked under, or null for none: a missing key, another version, an empty
  /// list, or text that is not the runtime's (the key is in the plugin's own
  /// preferences, where it can write).
  static ({List<SkyStreamSubProvider> providers, String? mark})?
  _cachedProviders(String? text, int version) {
    if (text == null) return null;
    try {
      final json = jsonDecode(text);
      if (json is! Map || json['version'] != version) return null;
      final list = json['providers'];
      if (list is! List) return null;
      final providers = parseSkyStreamSubProviders(list);
      if (providers.isEmpty) return null;
      return (
        providers: providers,
        mark: switch (json['saved']) {
          final String mark => mark,
          _ => null,
        },
      );
    } on Object {
      return null;
    }
  }

  /// Throws [ExtensionCancelled] once [package] is no longer the registered
  /// one (unregistered, replaced, or the runtime closed), or [scope], its ask's
  /// own, is cancelled: a save dropped the ask.
  void _stopIfGone(_Package package, CallScope scope) {
    if (scope.isCancelled ||
        !identical(_packages[package.source.packageName], package)) {
      throw ExtensionCancelled(package.source.id);
    }
  }

  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // A log that throws must not stop the runtime.
    }
  }
}

/// One registered package: its source, its shared slot, its asks' scope, and
/// the providers of its namespaces.
final class _Package {
  _Package(
    this.source,
    this.slot,
    this.scope,
    this.declared, {
    required this.name,
    required this.registration,
  });

  final SkyStreamPluginSource source;
  final SkyStreamSlot slot;

  /// The plugin's name ([SkyStreamRegistered.name]).
  final String name;

  /// Which registration of the package it is
  /// ([SkyStreamRegistered.registration]): one more at each save.
  int registration;

  /// The providers it serves ([SkyStreamRegistered.providers]),
  /// unmodifiable: null while a dynamic plugin's list is unread.
  List<SkyStreamServed>? served;

  /// The sub-providers its manifest declares, read once at register and
  /// unmodifiable: null for a one-provider plugin, empty for a dynamic one.
  final List<SkyStreamSubProvider>? declared;

  /// Its asks' scope, a child of the runtime's.
  final CallScope scope;

  /// The last write of its `load` row.
  Future<void> loadRow = Future.value();

  /// The provider of each of its namespaces.
  final providers = <String, SkyStreamProvider>{};

  /// The namespaces of its dynamic sub-providers, from its last list.
  final dynamicNamespaces = <String>{};

  /// Its bootstrap namespace's provider, made at its first ask.
  SkyStreamProvider? bootstrap;

  /// The ask of its providers that runs, which overlapping asks share.
  Future<List<SkyStreamSubProvider>>? asking;

  /// The scope of that ask, a child of [scope]: a save drops the ask alone.
  late CallScope listScope = CallScope(parent: scope);

  /// Whether [subProviders] was asked for before the last save: it serves until
  /// another ask has brought one.
  bool listIsOld = false;

  /// Whether its script makes its list of providers (a dynamic plugin).
  bool get makesList => declared?.isEmpty ?? false;

  /// Whether its script answered that it has no provider, since the last save.
  /// The next call for the list asks again all the same.
  bool madeNone = false;

  /// Whether its providers are known: no form has to ask for them.
  bool get listIsKnown => !makesList || subProviders != null || madeNone;

  /// What its manifest says can be set, read at the first form.
  late final SkyStreamForm manifestForm = SkyStreamForm.ofManifest(
    source.manifest,
    version: source.version,
  );

  /// What its script answered `getSettings()`: null until it has.
  List<SkyStreamField>? script;

  /// The ask of [script] that runs.
  _SettingsAsk? settingsAsk;

  /// Forgets what its script said under the values of before a save, and drops
  /// what is being asked of it.
  void forgetAsks() {
    script = null;
    madeNone = false;
    settingsAsk?.scope.cancel();
    settingsAsk = null;
    listScope.cancel();
    listScope = CallScope(parent: scope);
    asking = null;
  }

  /// Its dynamic sub-providers, as [SkyStreamRuntime.providersOf] last read
  /// them from the cache or asked for them: kept for the registration, which
  /// holds one version, so later calls neither read nor decode the store. A
  /// new registration starts without.
  List<SkyStreamSubProvider>? subProviders;
}

/// One ask of a package's script what can be set, which the forms that wait for
/// it share.
final class _SettingsAsk {
  _SettingsAsk(this.scope);

  /// Its scope, a child of the package's.
  final CallScope scope;

  /// Why there is no answer, or null once the package has it. It never fails.
  late final Future<ExtensionFailure?> answer;

  /// How many forms wait for it.
  int waiting = 0;

  /// Whether [answer] has been given.
  bool isOver = false;
}
