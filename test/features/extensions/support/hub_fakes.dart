// What stands round an extension hub in its controller's and its page's tests
// (plan 6C-6): a shelf the test puts there, a catalog whose passes the test
// takes step by step, the plugin rows, the sites' checks and the link. The
// updates over them are the app's own, so a check, a reading and what gives way
// to what are as they are in the app.
//
// Every host is made up and ends in `.test`; each repository's address holds a
// key (`addressOf`), and nothing of it may show anywhere.
import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionId, ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionDataStore,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CatalogChecked,
        CatalogError,
        CatalogItemState,
        CatalogItemStep,
        CatalogListChange,
        CatalogPass,
        CatalogReachUnread,
        CatalogSkip,
        CatalogSystemReport,
        ExtensionCatalog,
        ShelfView;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionDataStoreProvider,
        extensionPluginStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_attention.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show AppLifecycleController, appLifecycleControllerProvider;
import 'package:skystream/features/extensions/application/extension_settings.dart';
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;

import '../../../app/support/test_js_pool.dart';
import '../../../common/home/support/home_fakes.dart' show FakeHostChecks;
import '../domain/support/hub_shelf.dart';
import 'cloudstream_hub.dart' show CloudStreamSide;
import 'extension_page_fakes.dart';

/// A launch that follows two failed starts, and leaves extensions out.
const SafeStartDecision hubSafeStart = SafeStartDecision(
  skipExtensions: true,
  failedStarts: 2,
);

/// A hub, SkyStream's unless it is said to be another [system]'s, with
/// everything round it in the test's hands.
final class HubStage {
  HubStage({ShelfView? shelf, ExtensionSystem system = .skystream})
    : _view = shelf,
      catalog = FakeCatalog(system) {
    catalog.onUpdate = (pass) {
      final staged = StagedPass._(pass, system);
      passes.add(staged);
      return staged._report.future;
    };
  }

  final FakeCatalog catalog;

  /// Every pass the catalog was given, in order. Each runs until the test
  /// [StagedPass.end]s it, or something stops it.
  final List<StagedPass> passes = [];

  final FakeHostChecks checks = FakeHostChecks();
  final HubPluginRows plugins = HubPluginRows();

  /// What the app wrote into its log.
  final List<String> log = [];

  /// Which extensions have settings of their own, and which have none; the
  /// others are those nobody can say it of.
  final StagedSettings settings = StagedSettings();

  /// What only CloudStream's hub has round it.
  final CloudStreamSide cloudStream = CloudStreamSide();

  ShelfView? _view;
  Object? _error;
  final List<MultiStreamController<ShelfView>> _readers = [];

  /// What the store has to tell of new sources.
  final NewSources sources = NewSources();

  /// Whether the app is in front.
  final ValueNotifier<bool> isInFront = ValueNotifier(true);

  /// How often the shelf was read from its start.
  int shelfReads = 0;

  /// The pass that runs, or ran last.
  StagedPass get pass => passes.last;

  /// Puts [view] on the shelf.
  void shelve(ShelfView view) {
    _view = view;
    _error = null;
    for (final reader in _readers) {
      reader.add(view);
    }
  }

  /// The shelf can't be read.
  void breakShelf(Object error) {
    _error = error;
    for (final reader in _readers) {
      reader.addError(error);
    }
  }

  /// A site of [host] is in [state]; [met] are the extensions that met it.
  void siteCheck(
    String host,
    HostCheckState state, {
    String? elsewhere,
    Set<String> met = const {},
    bool canUpdate = false,
  }) {
    final now = DateTime(2026, 12, 23);
    final check = HostCheck(
      host: host,
      state: state,
      since: now,
      metAt: now,
      elsewhere: elsewhere,
      canUpdate: canUpdate,
      sources: met,
    );
    final at = checks.checks.indexWhere((one) => one.host == host);
    if (at < 0) {
      checks.checks.add(check);
    } else {
      checks.checks[at] = check;
    }
    checks.emit();
  }

  /// Those that a real app takes too, whose own services stay as they are: the
  /// suites on a device start it with them (`integration_test/perf`). Its tables
  /// are empty there, and know nothing of what this stage has on its shelf.
  List<Override> get onDevice => [
    ..._shelfAndCatalogs,
    extensionAttentionProvider.overrideWith(_TablesApart.new),
  ];

  List<Override> get _shelfAndCatalogs => [
    extensionShelfProvider.overrideWith((ref, system) {
      shelfReads++;
      return Stream.multi((reader) {
        _readers.add(reader);
        reader.onCancel = () => _readers.remove(reader);
        if (_error case final error?) {
          reader.addError(error);
        } else if (_view case final view?) {
          reader.add(view);
        }
      });
    }),
    extensionCatalogsProvider.overrideWithValue(
      List<ExtensionCatalog>.unmodifiable([
        catalog,
        for (final system in ExtensionSystem.values)
          if (system != catalog.system) FakeCatalog(system),
      ]),
    ),
  ];

  /// The overrides a page or a container of this stage takes, over [prefs].
  List<Override> overrides(
    Preferences prefs, {
    SafeStartDecision decision = SafeStartDecision.normal,
    DeviceFacts facts = const DeviceFacts(
      isTv: false,
      isDesktopOs: false,
      osLowRamFlag: false,
      is32BitUserland: false,
      totalRamMb: 4000,
    ),
  }) => [
    ..._shelfAndCatalogs,
    safeStartDecisionProvider.overrideWithValue(decision),
    extensionLogProvider.overrideWithValue(
      (line, {warning = false}) => log.add(line),
    ),
    extensionPluginStoreProvider.overrideWithValue(plugins),
    extensionDataStoreProvider.overrideWithValue(sources),
    hostChecksProvider.overrideWithValue(checks),
    subtitleLanguageNameProvider.overrideWithValue(languageNameOf),
    preferencesProvider.overrideWithValue(prefs),
    appLifecycleControllerProvider.overrideWithValue(_Lifecycle(isInFront)),
    deviceFactsProvider.overrideWithValue(facts),
    jsPoolProvider.overrideWith(testJsPool),
    // It runs no plugin, and has none: "Try again" of one fails.
    skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
    extensionSettingsProvider.overrideWith(() => _KnownSettings(settings)),
    if (catalog.system == ExtensionSystem.cloudstream) ...cloudStream.overrides,
    searchableProvidersProvider.overrideWith(
      (ref) => Stream.value(const SearchableProviders([])),
    ),
  ];
}

/// The app knows already that nothing is installed in any system, before a page
/// has read its shelf.
final Override nothingIsInstalled = extensionAttentionProvider.overrideWith(
  _NothingThere.new,
);

class _NothingThere extends ExtensionAttention {
  @override
  void start() {}

  @override
  ShelfView shelfAhead(ExtensionSystem system) =>
      const ShelfView(installed: [], repositories: []);
}

/// It counts by the app's own tables, and says nothing of a shelf that isn't
/// theirs.
class _TablesApart extends ExtensionAttention {
  @override
  ShelfView? shelfAhead(ExtensionSystem system) => null;
}

/// The app, in front or away as the test says it.
final class _Lifecycle extends Fake implements AppLifecycleController {
  _Lifecycle(this.foreground);

  @override
  final ValueNotifier<bool> foreground;
}

/// Whether an extension has settings, as the test says it.
final class StagedSettings {
  Map<ExtensionId, bool> _known = const {};
  _KnownSettings? _shown;

  /// How often a form that closed had it look again.
  int looked = 0;

  /// Whose script a page had asked, with what gives each question up.
  final List<({ExtensionId id, CallScope scope})> questions = [];

  /// How each question ends; at once when null.
  Future<void> Function(ExtensionId id)? onAsk;

  /// Those called [has] have settings, and those called [none] have none.
  void know({Set<String> has = const {}, Set<String> none = const {}}) =>
      knowOf({
        for (final id in has) idOf(id): true,
        for (final id in none) idOf(id): false,
      });

  /// Whether each of these has settings, of whichever system it is.
  void knowOf(Map<ExtensionId, bool> known) {
    _known = known;
    _shown?._tell();
  }
}

class _KnownSettings extends ExtensionSettings {
  _KnownSettings(this._stage);

  final StagedSettings _stage;

  @override
  Map<ExtensionId, bool> build() {
    _stage._shown = this;
    return _stage._known;
  }

  @override
  void look() => _stage.looked++;

  @override
  Future<void> ask(ExtensionId id, {required CallScope scope}) async {
    _stage.questions.add((id: id, scope: scope));
    await _stage.onAsk?.call(id);
  }

  void _tell() {
    if (ref.mounted) state = _stage._known;
  }
}

/// One pass over the hub's system, as the catalog goes through it: the test says
/// each step.
final class StagedPass {
  StagedPass._(this.asked, this._system) {
    unawaited(asked.scope.whenCancelled.then((_) => end(stopped: true)));
  }

  final CatalogPass asked;
  final ExtensionSystem _system;
  final Completer<CatalogSystemReport> _report = Completer();

  /// Whether it only fetches the lists that nobody has read.
  bool get isReading => asked.reach is CatalogReachUnread;
  bool get isOver => _report.isCompleted;

  /// [checked] lists of [total] are looked at.
  void checked(int checked, int total) =>
      asked.onStep?.call(CatalogChecked(checked, total));

  /// [id] is brought to [version].
  void updating(String id, String version) => _item(id, version, false);
  void updated(String id, String version) => _item(id, version, true);

  void _item(String id, String version, bool done) => asked.onStep?.call(
    CatalogItemStep(
      id: idOf(id),
      name: id,
      version: version,
      state: done ? CatalogItemState.updated : CatalogItemState.updating,
    ),
  );

  /// It is over, with what it brought: [fresh] new ones of one repository, the
  /// [repositories] by who brought them, and the [changes] it found in the lists.
  void end({
    List<String> updated = const [],
    int fresh = 0,
    Map<String, List<String>> repositories = const {},
    List<CatalogListChange> changes = const [],
    List<CatalogError> failures = const [],
    int checked = 1,
    int unreached = 0,
    bool stopped = false,
    CatalogSkip? skipped,
  }) {
    if (isOver) return;
    _report.complete(
      CatalogSystemReport(
        system: _system,
        updated: updated,
        newPlugins: {
          if (fresh > 0) 'one': [for (var i = 0; i < fresh; i++) 'new $i'],
        },
        addedRepositories: repositories,
        changes: changes,
        failures: failures,
        checked: checked,
        unreached: unreached,
        stopped: stopped,
        skipped: skipped,
      ),
    );
  }
}

/// The store of what extensions keep, as far as a hub asks it: which sources are
/// new, until somebody has seen them.
final class NewSources extends Fake implements ExtensionDataStore {
  final List<MultiStreamController<Map<String, String>>> _readers = [];

  /// The token of each new source, by package name.
  Map<String, String> stored = const {};

  /// Each telling, in order.
  final List<Map<String, String>> seen = [];

  /// What [sawSources] fails with, when set.
  Object? fault;

  /// A pass took the updates of [id] to the repository [to].
  void moves(String id, {required String to}) =>
      _store({...stored, idOf(id).id: tokenOf(to)});

  void _store(Map<String, String> now) {
    stored = now;
    for (final reader in _readers) {
      reader.add(now);
    }
  }

  @override
  Stream<Map<String, String>> get newSources => Stream.multi((reader) {
    _readers.add(reader);
    reader
      ..onCancel = (() => _readers.remove(reader))
      ..add(stored);
  });

  @override
  Future<void> sawSources(Map<String, String> tokens) async {
    if (fault case final fault?) throw fault;
    seen.add(tokens);
    _store({
      for (final MapEntry(key: id, value: token) in stored.entries)
        if (tokens[id] != token) id: token,
    });
  }
}

/// The plugin rows an install leaves: [get] gives what the test put in [rows].
final class HubPluginRows extends Fake implements ExtensionPluginStore {
  final Map<ExtensionId, ExtensionPluginRecord> rows = {};

  /// [id] is installed at [version], from the repository [from].
  void put(String id, {required String version, String? from}) =>
      rows[idOf(id)] = ExtensionPluginRecord(
        id: idOf(id),
        name: id,
        repositoryUrl: from == null ? null : addressOf(from),
        installedVersion: version,
      );

  /// [id] was removed again, and came from the repository [from]: its row stays.
  void left(String id, {String? from}) =>
      rows[idOf(id)] = ExtensionPluginRecord(
        id: idOf(id),
        name: id,
        repositoryUrl: from == null ? null : addressOf(from),
      );

  @override
  Future<ExtensionPluginRecord?> get(ExtensionId id) async => rows[id];
}
