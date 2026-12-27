import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart'
    show ValueListenable, mapEquals, setEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        asciiAddressOf,
        publicHostOf,
        sameAddress;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionDataStore,
        ExtensionFailureKinds,
        ExtensionIds,
        ExtensionRepository,
        PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CatalogAlreadyAdded,
        CatalogChecked,
        CatalogCollections,
        CatalogData,
        CatalogError,
        CatalogErrorKind,
        CatalogFault,
        CatalogFaultCode,
        CatalogItemState,
        CatalogListChange,
        CatalogRemoval,
        CatalogRemovalChanged,
        CatalogUnexpected,
        ExtensionCancelled,
        ExtensionCatalog,
        ShelfInstalled,
        ShelfItem,
        ShelfRepository,
        ShelfView,
        shelfText,
        shelfTokenOf;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionDataStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_attention.dart'
    show ExtensionAttention, extensionAttentionProvider;
import 'package:skystream/common/extensions/extension_contents.dart';
import 'package:skystream/common/extensions/extension_pass.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/common/extensions/extension_updates.dart'
    show extensionPassProvider, extensionUpdatesProvider;
import 'package:skystream/common/extensions/extension_waits.dart'
    show hubChecksOf;
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider, updateBrowser;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/net/wifi_sign_in.dart' show wifiSignInProvider;
import 'package:skystream/common/settings/setting_value.dart'
    show storedPrefProvider;
import 'package:skystream/features/extensions/application/extension_installs.dart';
import 'package:skystream/features/extensions/application/extension_settings.dart';
import 'package:skystream/features/extensions/application/hub_runtime.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/application/left_settings.dart';
import 'package:skystream/features/extensions/application/new_sources.dart';
import 'package:skystream/features/extensions/application/repository_host.dart'
    show repositoryHostOf;
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_filter.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

part 'hub_controller.g.dart';

/// What the person asked for last with each of a system's extensions, as far as
/// it is, for as long as the app runs (plan 6C, R12): a failure stands on its
/// row, with its way on, also after the page was left and opened again.
///
/// The work itself goes on when the page is left: an install runs in the app's
/// own scope ([extensionInstallsProvider]).
@Riverpod(keepAlive: true)
class HubWorks extends _$HubWorks {
  @override
  Map<ExtensionId, HubWork> build(ExtensionSystem system) => const {};

  bool _owesCheck = false;

  /// Whether the system was switched on, and its hub has begun no check of its own
  /// since: its rows had said that a newer version installs then. It outlasts the
  /// page, for a person who leaves at once only puts that check off. A check that
  /// somebody else began meanwhile makes it a needless one.
  bool owesCheck() => _owesCheck;

  /// The system was switched, or a check begins ([owesCheck]).
  void setOwesCheck({required bool isOwed}) => _owesCheck = isOwed;

  /// The pages that show the person this system's extensions now, and which each
  /// of them is: a repository's token, or null for the hub's.
  final Map<Object, String?> _shownOn = {};

  /// Whether the person sees the rows: what ends then says so there, and
  /// otherwise in a toast (6C-R14).
  bool isShown() => _shownOn.isNotEmpty;

  /// [page], the one of the repository with the token [of] or the hub's, has the
  /// rows on the screen or, covered by another page or in a tab that isn't shown,
  /// not. A sheet over it covers nothing.
  void shows(Object page, {String? of, required bool isShown}) =>
      isShown ? _shownOn[page] = of : _shownOn.remove(page);

  /// Whether a page of the repository with the token [of], or the hub's, is on
  /// the screen now.
  bool showsOneOf(String? of) => _shownOn.containsValue(of);

  /// The installs whose rows are at work: a mark of each, and the stored address
  /// of its repository, which can hold a key.
  final Map<ExtensionId, ({Object mark, String url})> _installing = {};

  /// Every install from the repository stored at [url] was given up. Its row is
  /// free at once, for the next press too, though it may not have ended yet.
  void gaveUp(String url) {
    if (!ref.mounted) return;
    for (final MapEntry(key: id, value: one) in _installing.entries.toList()) {
      if (one.url != url) continue;
      _installing.remove(id);
      _tell(id, null);
    }
  }

  /// Installs [id] from the repository stored at [url], in place of the version
  /// [had] when there is one, and says what came of it. [from] is that
  /// repository's token, null when it is the extension's own, and [version] the
  /// one it lists.
  ///
  /// It waits for its turn in the app's queue ([ExtensionInstalls]). [isOwn] is a
  /// person's press on that extension, whose row is at work from then on. One of
  /// "Install all" goes behind those: its row is at work once its turn comes, and
  /// it is given up then when [isWanted] says no.
  ///
  /// Asked for twice, it is one install, and both askers hear its end. A press
  /// for another copy while [id] is at work does nothing: no row offers it then.
  Future<InstallEnd> install(
    ExtensionId id, {
    required String url,
    String? from,
    String? version,
    String? had,
    bool isOwn = true,
    bool Function()? isWanted,
  }) async {
    // The files of the version that is there, fetched again, are no update.
    final action = had != null && from == null && version != had
        ? HubAction.update
        : HubAction.install;
    final runs = HubWorkRuns(action: action, version: version, from: from);
    if (isOwn && _isAtWork(id) && state[id] != runs) {
      return const InstallDropped();
    }
    final mark = Object();
    void begin() {
      if (!ref.mounted || _isAtWork(id)) return;
      _installing[id] = (mark: mark, url: url);
      _tell(id, runs, url: url);
    }

    if (isOwn) begin();
    InstallEnd end;
    try {
      final catalog = _catalog;
      await ref
          .read(extensionInstallsProvider)
          .run(
            id,
            (scope, turn) => catalog.install(
              id,
              repositoryUrl: url,
              scope: scope,
              turn: turn,
            ),
            from: url,
            isOwn: isOwn,
            isWanted: isWanted,
            onTurn: begin,
          );
      // One that the person took back, a removal of its repository say, returns
      // as one that worked (plan 6C-3). What is there now says.
      final now = ref.mounted
          ? await ref.read(extensionPluginStoreProvider).get(id)
          : null;
      final installed = now?.installedVersion;
      end = installed == null || now?.repositoryUrl != url
          ? const InstallDropped()
          : InstallDone(installed);
    } on ExtensionCancelled {
      end = const InstallDropped();
    } on Object catch (error) {
      end = InstallFailed(_faultOf(error, action));
    }
    // Given up, its row may be another's by now.
    if (ref.mounted && identical(_installing[id]?.mark, mark)) {
      _installing.remove(id);
      _tell(id, switch (end) {
        InstallDone(version: final installed) => HubWorkDone(
          action: action,
          version: installed,
          from: from,
        ),
        // The person switched the system off while it ran, or waited: that is no
        // failure of the extension's, and once it is on, its row says Install.
        InstallFailed(fault: CatalogFault(code: CatalogFaultCode.systemOff)) =>
          null,
        InstallFailed(:final fault) => _failed(runs, fault, had),
        InstallDropped() => null,
      }, url: url);
    }
    return end;
  }

  /// Uninstalls [id], of the version [had]. What came of it; null when another
  /// work on it runs.
  Future<HubWork?> remove(ExtensionId id, {String? had}) =>
      _run(id, const HubWorkRuns(action: HubAction.remove), had: had, () async {
        await _catalog.uninstall(id);
        return const HubWorkDone(action: HubAction.remove);
      });

  /// Loads [id], which didn't load, once more. Its row in the store says why
  /// when it fails again.
  Future<HubWork?> load(ExtensionId id, {String? had}) =>
      _run(id, const HubWorkRuns(action: HubAction.load), had: had, () async {
        await ref.read(hubRuntimeProvider(system)).loadAgain(id);
        return const HubWorkDone(action: HubAction.load);
      });

  /// Tells that the own settings of [id] were saved. What it is at, and what
  /// failed, stay: those have more to say.
  void saved(ExtensionId id) {
    if (state[id] is HubWorkRuns || state[id] is HubWorkFailed) return;
    // Told anew each time: something else may have happened to it in between.
    _tell(id, null);
    _tell(id, const HubWorkDone(action: HubAction.save));
  }

  bool _isAtWork(ExtensionId id) => state[id] is HubWorkRuns;

  /// Does [work], and tells of [id] that it [runs], is done or has failed. Null
  /// of [work] is nothing to tell: the shelf knows.
  Future<HubWork?> _run(
    ExtensionId id,
    HubWorkRuns runs,
    Future<HubWorkDone?> Function() work, {
    required String? had,
  }) async {
    if (_isAtWork(id)) return null;
    _tell(id, runs);
    HubWork? end;
    try {
      end = await work();
    } on ExtensionCancelled {
      end = null;
    } on Object catch (error) {
      end = _failed(runs, _faultOf(error, runs.action), had);
    }
    if (ref.mounted) _tell(id, end);
    return end;
  }

  /// What came of the last work on [id]; null while one runs.
  HubWork? endOf(ExtensionId id) => switch (state[id]) {
    HubWorkRuns() || null => null,
    final end => end,
  };

  /// What a person is told of [error], and the log of one that nobody foresaw:
  /// its type alone, for its text may quote an address.
  CatalogFault _faultOf(Object error, HubAction action) {
    if (error is CatalogError) return error.fault;
    if (ref.mounted) {
      ref.read(extensionLogProvider)(
        '${system.name} hub: ${action.name} failed (${error.runtimeType})',
        warning: true,
      );
    }
    return CatalogFault(
      kind: CatalogErrorKind.unexpected,
      code: CatalogFaultCode.unexpected,
    );
  }

  static HubWorkFailed _failed(
    HubWorkRuns runs,
    CatalogFault fault,
    String? had,
  ) => HubWorkFailed(
    action: runs.action,
    fault: fault,
    version: runs.version,
    from: runs.from,
    had: had,
  );

  /// The token of the repository that each failed install is from: the
  /// extension's own too, which its row doesn't name.
  final Map<ExtensionId, String> _failedFrom = {};

  /// [url] is the repository's, of an install.
  void _tell(ExtensionId id, HubWork? work, {String? url}) {
    if (work is HubWorkFailed && url != null) {
      _failedFrom[id] = shelfTokenOf(url);
    } else {
      _failedFrom.remove(id);
    }
    final now = {...state};
    if (work == null) {
      now.remove(id);
    } else {
      now[id] = work;
    }
    state = Map.unmodifiable(now);
  }

  /// Forgets each failure that has nothing left to try again (6C-R12), by the
  /// lists of [shelf]: its repository has gone, or the extension, in another
  /// way than by [remove].
  void forgetGone(ShelfView shelf) {
    final lists = shelf.repositories;
    if (lists == null || state.isEmpty) return;
    final tokens = {for (final one in lists) one.token};
    final installed = {for (final one in shelf.installed) one.item.id};
    final gone = [
      for (final MapEntry(key: id, value: work) in state.entries)
        if (work is HubWorkFailed &&
            ((work.had != null && !installed.contains(id)) ||
                switch (_failedFrom[id]) {
                  final from? => !tokens.contains(from),
                  null => false,
                }))
          id,
    ];
    if (gone.isEmpty) return;
    gone.forEach(_failedFrom.remove);
    state = Map.unmodifiable({
      for (final MapEntry(key: id, value: work) in state.entries)
        if (!gone.contains(id)) id: work,
    });
  }

  ExtensionCatalog get _catalog => _catalogOf(ref, system);
}

ExtensionCatalog _catalogOf(Ref ref, ExtensionSystem system) => ref
    .read(extensionCatalogsProvider)
    .firstWhere((catalog) => catalog.system == system);

/// The time as a page says it, a minute at a time: "checked 2 h ago" moves on by
/// itself. It stands still while nobody looks.
@riverpod
class HubMinute extends _$HubMinute {
  Timer? _next;

  @override
  DateTime build() {
    ref
      ..onCancel(_stop)
      ..onResume(() {
        _start();
        // Riverpod lets nobody write inside a life-cycle.
        scheduleMicrotask(_tick);
      })
      ..onDispose(_stop);
    _start();
    return clock.now();
  }

  void _start() {
    _next?.cancel();
    _next = Timer.periodic(const Duration(minutes: 1), (_) => _tick());
  }

  void _stop() {
    _next?.cancel();
    _next = null;
  }

  void _tick() {
    if (ref.mounted) state = clock.now();
  }
}

/// What a system's hub shows, and what a person does there (plan 6C-6).
///
/// It puts together what others know, the shelf, the passes, the person's own
/// work, the sites' checks and the device's state, and has [hubRowsOf] and
/// [hubStatusOf] say what stands on the page. It decides nothing of that itself.
///
/// ## The visit
///
/// Rows keep their place for a visit (6C-R8). The page says when it comes and
/// goes ([opened], [closed]), when the person is there and not only looking on
/// ([choose]), when they touch it ([touched]), and where it stands ([scrolled]).
/// The visit ends when the page is left, with another query, when a repository's
/// page opens ([endVisit]), and when a check the person asked for is over while
/// the page still stands at its top.
///
/// The shelf reads on for a moment after a check, and after a page came back. So
/// its next step begins the visit once more, unless the person has touched the
/// page by then: a row must not go from under a finger.
///
/// The page of one repository ([openRepository]), or of all that is installed, is
/// a visit of its own, for as long as it is open. The hub isn't in sight
/// meanwhile, so each step of the shelf begins its visit anew: whoever comes back
/// finds the rows as they are, and the repositories where they stood. These take
/// their order as the hub is opened (`HubOrder`). All that is installed is sorted
/// anew as the hub's own rows are: when a check the person asked for ends while
/// the page stands at its top.
///
/// ## What it does by itself
///
/// Nothing while the page is only shown (6C-R7). Once it is chosen, for each
/// time the person comes: it has the lists fetched that nobody has read, on any
/// link, and then it checks once, when the last check is over a day old, or
/// reached nobody before the person came, on any link too. That check is the
/// app's own: it opens no site's check over what the person does, and "Check for
/// updates" makes it theirs.
///
/// ## How long it lives
///
/// As long as the shelf, [kShelfKept] after the page has gone. A person who comes
/// back in that time finds their query and the page as it was, in the first
/// frame.
@riverpod
class HubController extends _$HubController {
  /// How long the search waits after a key for the next one.
  static const Duration _searchWait = Duration(milliseconds: 100);

  /// How long after a check the shelf's next step still belongs to it.
  static const Duration _readingOn = Duration(seconds: 5);

  final HubSearcher _searcher = HubSearcher();

  ShelfView? _shelf;
  bool _shelfFailed = false;
  HubRows? _rows;

  /// The hub's own, also while [_rows] are what a search found.
  HubRows? _hubRows;
  HubFound? _found;
  String _typed = '';
  Timer? _searching;

  Map<String, HubCheck> _checks = const {};
  HubPass _pass = const HubPass();
  ExtensionPassResult? _lastEnded;

  /// How many pages of this hub stand: two for a moment, as a window turns.
  int _pages = 0;
  bool _wasLeft = false;
  bool _isChosen = false;

  /// Whether the look at the lists and at the last check is still to come.
  bool _isLookDue = false;

  /// Whether a person's check waits or runs. The hub's own isn't one: a press
  /// makes it the person's.
  bool _runsCheck = false;

  /// Until when the shelf's next step begins the visit anew; null for not.
  DateTime? _renewsUntil;

  /// Whether that is because the person has just come: the repositories take
  /// their order with it too.
  bool _comes = false;

  /// Whether the page of all that is installed begins its visit anew with it.
  bool _renewsPage = false;

  bool _atTop = true;
  bool _isPageAtTop = true;

  /// The new sources that the person is to be told of, and those they were told
  /// of in this visit, which the store has forgotten since: each extension's by
  /// its token.
  Map<ExtensionId, String> _newSources = const {};
  final Map<ExtensionId, String> _toldSources = {};

  /// Whether the app is in front.
  late ValueListenable<bool> _foreground;

  // The page of one repository, or of all that is installed.

  /// Its token (`HubRepositoryPage.token`), and how many pages of it stand: two
  /// for a moment, as a window turns.
  String? _page;
  int _pagesOfIt = 0;
  HubRepositoryPage? _repository;

  /// Whether its list was asked for, if nobody had read it.
  bool _isPageAsked = false;

  /// What was marked as seen there.
  final Set<ExtensionId> _marked = {};

  // Of a system without installs (`HubSystem.installs`).

  /// What the person switched, until the shelf says the same.
  Map<ExtensionId, bool> _switching = const {};

  /// The tests of this visit, and what ends each that runs.
  Map<ExtensionId, HubTrial> _trials = const {};
  final Map<ExtensionId, CallScope> _testing = {};

  /// The version each of [_trials] is of.
  final Map<ExtensionId, String?> _tried = {};

  /// What the checks changed since a person was last told here, by the token of
  /// the repository (6G-R5).
  Map<String, HubChange> _changed = const {};

  final HubSearcher _pageSearcher = HubSearcher();
  Timer? _pageSearching;
  String _pageTyped = '';
  ({String query, Set<ExtensionId> ids})? _pageFound;
  HubFilter _pageFilter = HubFilter.none;

  /// The row that the hub's focus goes to when the person comes back to it.
  String? _returnTo;

  @override
  HubState build(HubSystem hub) {
    final system = hub.system;
    final shelf = ref.listen(extensionShelfProvider(system), (_, next) {
      _shelfSays(next);
      _shelfStepped();
    });
    final pass = ref.listen(extensionPassProvider(system), (_, next) {
      _passStepped(next);
    });
    ref
      ..listen(hubWorksProvider(system), (before, now) {
        _forgetTestsOf(before, now);
        _tell();
      })
      ..listen(hubPasswordsMissingProvider(system), (_, _) => _tell())
      ..listen(_githubProxy, (_, _) => _tell())
      ..listen(wifiSignInProvider, (_, _) => _tell())
      ..listen(hubMinuteProvider, (_, _) => _tellStatus());
    if (hub.settings) ref.listen(_whatIsSet, (_, _) => _tell());
    if (hub.windows) _followWindows();
    if (!hub.installs) {
      ref.listen(hubLeftOutProvider(system), (_, _) => _tell());
    }
    if (hub.keepsSources) {
      final sources = ref.listen(newSourcesProvider, (_, next) {
        // One that fails says nothing: it is told another time.
        if (next.value case final now?) {
          _newSourcesAre(now);
          _tell();
        }
      });
      if (sources.read().value case final now?) _newSourcesAre(now);
    }
    if (hub.switched case final switched?) {
      ref.listen(switched.current, (_, isOn) => _switchedTo(isOn));
    }
    final checks = ref.read(hostChecksProvider).changes.listen((_) {
      final before = _checks;
      _readChecks();
      // Each request that meets a check tells of it again, dozens in a search.
      if (!mapEquals(before, _checks)) _tell();
    });
    // Who comes back to the app sees what came while it was away.
    final foreground = _foreground = ref
        .read(appLifecycleControllerProvider)
        .foreground;
    foreground.addListener(_sawSources);
    _keepForAWhile();
    ref.onDispose(() {
      _asking?.cancel();
      foreground.removeListener(_sawSources);
      _searching?.cancel();
      _searcher.stop();
      _pageSearching?.cancel();
      _pageSearcher.stop();
      _stopTests();
      unawaited(checks.cancel());
    });
    _shelfSays(shelf.read());
    final passes = pass.read();
    _runsCheck = passes.checking;
    _lastEnded = passes.last;
    _pass = HubPass(
      run: _runOf(passes.run),
      last: switch (passes.last) {
        final last? => _resultOf(last, here: false),
        null => null,
      },
    );
    _changesAre(passes);
    _readChecks();
    return _made();
  }

  static final _githubProxy = storedPrefProvider(PrefKeys.githubProxyEnabled);

  /// Keeps this for [kShelfKept] after its last page has gone.
  void _keepForAWhile() {
    var kept = ref.keepAlive();
    Timer? freeing;
    ref
      ..onCancel(() {
        freeing?.cancel();
        freeing = Timer(kShelfKept, () => kept.close());
      })
      ..onResume(() {
        freeing?.cancel();
        // Riverpod gives no link inside a life-cycle.
        scheduleMicrotask(() {
          if (!ref.mounted) return;
          final before = kept;
          kept = ref.keepAlive();
          before.close();
        });
      })
      ..onDispose(() => freeing?.cancel());
  }

  // What stands on the page.

  /// The shelf, and before its first step what is known of it already
  /// ([ExtensionAttention.shelfAhead]): an empty hub stands in its first frame as
  /// it stays, and nothing on it moves as the shelf comes.
  ShelfView? get _shown =>
      _shelf ??
      ref.read(extensionAttentionProvider.notifier).shelfAhead(hub.system);

  HubState _made({
    bool visitEnds = false,
    bool isOpened = false,
    bool pageEnds = false,
  }) {
    final facts = _factsNow();
    HubRows made(HubRows? last, HubFound? found) => hubRowsOf(
      system: hub,
      shelf: _shown,
      facts: facts,
      last: last,
      visitEnds: visitEnds,
      // Nobody looks at them without a page.
      isOpened: isOpened || _pages == 0,
      found: found,
    );
    final own = _hubRows = made(_hubRows, null);
    final found = _found;
    final rows = _rows = found == null ? own : made(_rows, found);
    _repository = _repositoryNow(facts, visitEnds: pageEnds);
    if (_repository case final page?) _pageFilter = page.filter;
    final open = _open;
    if (open != null) {
      _askWhatIsSet(open.item.id, facts);
      _lookForKept(_detail = _detailOf(open, facts, _visited, before: _detail));
    }
    return HubState(
      rows: rows,
      hub: own,
      status: _statusOf(facts),
      query: _typed,
      isResult: _found != null,
      searchable: _countOf(_shelf),
      isChecking: _runsCheck,
      isSafeStart: facts.safeStart,
      isOff: facts.isOff,
      canCheck: _canCheck,
      hasFailed: _shelfFailed && _shelf == null,
      mayWantSignIn:
          !facts.safeStart &&
          !facts.isOff &&
          facts.pass.run == null &&
          hubMayWantSignIn(_shelf),
      detail: _detail,
      repository: _repository,
    );
  }

  /// What the open page shows. With [visitEnds] all that is installed begins a
  /// new visit; what a repository lists stands by name, whatever happens.
  HubRepositoryPage? _repositoryNow(HubFacts facts, {bool visitEnds = false}) =>
      switch (_page) {
        HubRepositoryPage.installed => hubInstalledOf(
          system: hub,
          shelf: _shelf,
          facts: facts,
          last: visitEnds ? null : _repository,
          found: _pageFound,
          filter: _pageFilter,
        ),
        final token? => hubRepositoryOf(
          token,
          system: hub,
          shelf: _shelf,
          facts: facts,
          last: _repository,
          found: _pageFound,
          filter: _pageFilter,
        ),
        null => null,
      };

  /// The rows of the visit the person is on: the open page's, else the hub's.
  HubRows get _visited => _repository?.rows ?? _rows ?? state.rows;

  void _tell({
    bool visitEnds = false,
    bool isOpened = false,
    bool pageEnds = false,
  }) {
    if (!ref.mounted) return;
    state = _made(visitEnds: visitEnds, isOpened: isOpened, pageEnds: pageEnds);
    _sawSources();
  }

  void _tellStatus() {
    if (!ref.mounted) return;
    final HubState(
      :rows,
      hub: own,
      :query,
      :isResult,
      :searchable,
      :isChecking,
      :isSafeStart,
      :isOff,
      :canCheck,
      :hasFailed,
      :mayWantSignIn,
      :detail,
      :repository,
    ) = state;
    state = HubState(
      rows: rows,
      hub: own,
      status: _statusOf(_factsNow()),
      query: query,
      isResult: isResult,
      searchable: searchable,
      isChecking: isChecking,
      isSafeStart: isSafeStart,
      isOff: isOff,
      canCheck: canCheck,
      hasFailed: hasFailed,
      mayWantSignIn: mayWantSignIn,
      detail: detail,
      repository: repository,
    );
  }

  /// Whether a repository is there to check, as far as anybody knows yet, and
  /// the system is on, and extensions are in this launch.
  bool get _canCheck =>
      !_isOff &&
      !ref.read(safeStartDecisionProvider).skipExtensions &&
      (_shown?.repositories?.any((one) => one.enabled || hub.checksWhatIsOff) ??
          true);

  /// Whether the whole system is switched off, as it is stored: its catalog and
  /// its runtime go by that too.
  bool get _isOff => switch (hub.switched) {
    final switched? => !ref.read(switched.current),
    null => false,
  };

  /// The system was switched on or off, here or elsewhere. Switched on, the page
  /// has what it left out done now: the lists nobody has read, the day's check
  /// when it is due, and the updates that waited for it.
  void _switchedTo(bool isOn) {
    _works.setOwesCheck(isOwed: isOn);
    if (!isOn) _stopTests();
    _tell();
    if (!isOn) return;
    _isLookDue = _isChosen;
    _readRepository();
    unawaited(_look());
  }

  HubStatus? _statusOf(HubFacts facts) =>
      hubStatusOf(shelf: _shelf, facts: facts, now: clock.now());

  HubFacts _factsNow() => HubFacts(
    pass: _pass,
    work: ref.read(hubWorksProvider(hub.system)),
    checks: _checks,
    safeStart: ref.read(safeStartDecisionProvider).skipExtensions,
    isOff: _isOff,
    offerGithubProxy: !ref.read(_githubProxy),
    wantsSignIn: ref.read(wifiSignInProvider),
    settings: hub.settings ? ref.read(_whatIsSet) : const {},
    newSources: _toldSources.isEmpty
        ? _newSources
        : {..._toldSources, ..._newSources},
    left: _left.isEmpty
        ? const {}
        : {for (final one in _left.entries) one.key: one.value.row},
    contents: hub.windows ? ref.read(cloudStreamContentsProvider) : const {},
    windows: hub.windows ? ref.read(extensionWindowsProvider) : const {},
    messages: hub.windows ? ref.read(extensionMessagesProvider) : const {},
    links: {
      if (hub.windows)
        for (final MapEntry(key: id, value: link)
            in ref.read(extensionLinksProvider).entries)
          id: link.host,
    },
    addedBy: _addedBy,
    passwordsMissing: ref.read(hubPasswordsMissingProvider(hub.system)),
    switched: _switching,
    tests: _trials,
    leftOut: hub.installs ? const {} : ref.read(hubLeftOutProvider(hub.system)),
    changed: _changed,
  );

  /// Whether each extension has anything to set, as far as that is known.
  ProviderListenable<Map<ExtensionId, bool>> get _whatIsSet =>
      hub.hasForm ? extensionSettingsProvider : extensionsWithWindowsProvider;

  /// Which extension brought each repository, by the repository's token.
  Map<String, String> _addedBy = const {};

  /// What finds each extension beside its own words: the names of its providers,
  /// in small letters.
  Map<ExtensionId, String> _alsoFinds = const {};

  /// Follows what a system whose extensions have windows of their own tells of
  /// them ([HubSystem.windows]).
  void _followWindows() {
    void readContents(Map<ExtensionId, ExtensionContents> all) => _alsoFinds = {
      for (final MapEntry(key: id, value: one) in all.entries)
        if (one.providers.isNotEmpty)
          id: one.providers.join('\n').toLowerCase(),
    };
    final contents = ref.listen(cloudStreamContentsProvider, (_, next) {
      readContents(next);
      _tell();
      if (_typed.isNotEmpty) unawaited(_find());
      if (_pageTyped.isNotEmpty) unawaited(_findInPage());
    });
    readContents(contents.read());
    ref
      ..listen(extensionWindowsProvider, (_, _) => _tell())
      ..listen(extensionMessagesProvider, (_, _) => _tell())
      ..listen(extensionLinksProvider, (_, _) => _tell());
    final added = ref
        .read(extensionRepositoryStoreProvider)
        .addedBy(hub.system)
        .listen(
          (by) {
            _addedBy = {
              for (final MapEntry(key: url, value: id) in by.entries)
                shelfTokenOf(url): id,
            };
            _tell();
          },
          // Who added a repository is not said then.
          onError: (Object _) {},
        );
    ref.onDispose(() => unawaited(added.cancel()));
  }

  /// How many extensions there are in [shelf], each once however many list it.
  /// It counts again only when a list or an installed one is another.
  int _countOf(ShelfView? shelf) {
    if (shelf == null) return 0;
    final of = <Object?>[
      shelf.installed.length,
      for (final one in shelf.repositories ?? const <ShelfRepository>[])
        if (one.enabled) one.items,
    ];
    if (_countedOf.length == of.length) {
      var same = _countedOf[0] == of[0];
      for (var i = 1; same && i < of.length; i++) {
        same = identical(_countedOf[i], of[i]);
      }
      if (same) return _counted;
    }
    _countedOf = of;
    return _counted = {
      for (final one in shelf.installed) one.item.id,
      for (final items in of.skip(1))
        if (items is List<ShelfItem>)
          for (final item in items) item.id,
    }.length;
  }

  List<Object?> _countedOf = const [];
  int _counted = 0;

  // What others say.

  void _shelfSays(AsyncValue<ShelfView> next) {
    final before = _shelf;
    _shelf = next.value ?? before;
    _shelfFailed = next.hasError;
    if (_addOns.isNotEmpty) _readChecks();
    _settleSwitches();
    _settleTests(before);
  }

  void _shelfStepped() {
    if (_shelf case final shelf?) {
      ref.read(hubWorksProvider(hub.system).notifier).forgetGone(shelf);
    }
    final until = _renewsUntil;
    final renews = until != null && clock.now().isBefore(until);
    final comes = renews && _comes;
    final renewsPage = renews && _renewsPage;
    if (_shelf?.repositories != null) {
      _renewsUntil = null;
      _comes = _renewsPage = false;
    }
    _tell(
      visitEnds: renews || _page != null,
      isOpened: comes,
      pageEnds: renewsPage,
    );
    if (_typed.isNotEmpty) unawaited(_find());
    if (_pageTyped.isNotEmpty) unawaited(_findInPage());
    _readRepository();
    unawaited(_look());
  }

  void _passStepped(ExtensionPassState next) {
    final before = _pass;
    final last = next.last;
    final run = _runOf(next.run);
    _runsCheck = next.checking;
    _pass = HubPass(
      run: run,
      last: last == null
          ? null
          : identical(last, _lastEnded)
          ? before.last
          : _resultOf(last, here: _isHere),
    );
    _changesAre(next);
    _lastEnded = last;
    if (run != null) {
      _sawWindows([
        // A window that was asked for since its update stays told.
        for (final MapEntry(key: id, value: item) in run.items.entries)
          if (item.done && !(before.run?.items[id]?.done ?? false)) id,
      ]);
    }
    final ends = hubVisitEnds(before: before, now: _pass, atTop: _atTop);
    final pageEnds = hubVisitEnds(
      before: before,
      now: _pass,
      atTop: _isPageAtTop,
    );
    if (ends || pageEnds) {
      _renewsUntil = clock.now().add(_readingOn);
      _renewsPage = pageEnds;
    }
    _tell(visitEnds: ends, pageEnds: pageEnds);
    if (run == null) unawaited(_look());
  }

  HubPassRun? _runOf(ExtensionPassRun? run) => run == null
      ? null
      : HubPassRun(
          asker: _askerOf(run.kind),
          only: _tokenOf(run.only),
          waiting: run.waiting,
          checked: run.checked,
          total: run.total,
          items: {
            for (final item in run.items)
              if (item.state == CatalogItemState.updating ||
                  item.state == CatalogItemState.updated)
                item.id: HubPassItem(
                  version: item.version,
                  done: item.state == CatalogItemState.updated,
                ),
          },
        );

  void _changesAre(ExtensionPassState passes) => _changed = hub.installs
      ? const {}
      : Map.unmodifiable({
          for (final MapEntry(key: url, value: one) in passes.changes.entries)
            shelfTokenOf(url): HubChange(
              updated: one.updated,
              fresh: one.added.length,
              gone: one.removed.length,
            ),
        });

  HubPassResult _resultOf(ExtensionPassResult last, {required bool here}) {
    final report = last.report;
    int changed(int Function(CatalogListChange change) of) =>
        report.changes.fold(0, (sum, one) => sum + of(one));
    return HubPassResult(
      asker: _askerOf(last.kind),
      at: last.at,
      only: _tokenOf(last.only),
      here: here,
      stopped: report.stopped,
      updated: hub.installs
          ? report.updated.length
          : changed((one) => one.updated.length),
      fresh: hub.installs
          ? report.newPlugins.values.fold(0, (sum, of) => sum + of.length)
          : changed((one) => one.added.length),
      repositories: report.addedRepositories.values.fold(
        0,
        (sum, of) => sum + of.length,
      ),
      // A report names what failed by its host or its label. Nothing is looked
      // up by these: they say that something did, a moment before the shelf.
      failed: {
        for (final failure in report.failures) shelfTokenOf(failure.subject),
      },
      reachedNothing: report.reachedNothing,
    );
  }

  static HubAsker _askerOf(ExtensionPassKind kind) => switch (kind) {
    ExtensionPassKind.check => HubAsker.person,
    ExtensionPassKind.reading => HubAsker.page,
    ExtensionPassKind.background => HubAsker.app,
  };

  static String? _tokenOf(String? url) =>
      url == null ? null : shelfTokenOf(url);

  /// The add-ons on the shelf, each its own repository: a check's source names
  /// them by their hosts.
  Iterable<ExtensionId> get _addOns => [
    for (final one in _shelf?.repositories ?? const <ShelfRepository>[])
      if (one.kind == ExtensionRepository.addonKind)
        ExtensionIds.stremio(one.url),
  ];

  void _readChecks() {
    final all = ref.read(hostChecksProvider).since(_appStart);
    if (all.isEmpty && _checks.isEmpty) return;
    final before = _checks;
    _checks = hubChecksOf(
      all,
      registered: () => ref.read(hubRuntimeProvider(hub.system)).registered,
      addOns: _addOns,
    );
    if (_trials.isEmpty) return;
    // Of a test that got no source before its site's check was passed, nothing is
    // said now. One that still runs goes on behind the check.
    _forgetTests([
      for (final MapEntry(key: host, value: check) in _checks.entries)
        if (check.state == HostCheckState.cleared &&
            (before[host]?.state ?? check.state) != check.state)
          for (final id in check.extensions)
            if (_trials[id]?.test case final test?
                when test is! HubTestRuns && test is! HubTestGave)
              id,
    ]);
  }

  void _newSourcesAre(Map<String, String> tokens) => _newSources = {
    for (final MapEntry(key: name, value: token) in tokens.entries)
      ExtensionId(hub.system, name): token,
  };

  /// The person has what is installed before them, on its page or as what a
  /// search found, and the app in front: each new source that a row says there is
  /// told, and the store forgets it at once, for the app may end at any time. The
  /// row says it for the rest of the visit. One that another line stands in front
  /// of isn't told yet.
  void _sawSources() {
    if (_newSources.isEmpty ||
        !_isHere ||
        !_foreground.value ||
        !_works.isShown()) {
      return;
    }
    final shown = _page == null ? _rows : _repository?.rows;
    final seen = <ExtensionId, String>{
      for (final row
          in shown?.section(HubSectionKind.installed)?.rows ?? const <HubRow>[])
        if (row
            case HubExtensionRow(:final item, note: HubNewSource(:final source))
            when _newSources[item.id] == source.token)
          item.id: source.token,
    };
    if (seen.isEmpty) return;
    _toldSources.addAll(seen);
    _newSources = {
      for (final MapEntry(key: id, value: token) in _newSources.entries)
        if (seen[id] != token) id: token,
    };
    unawaited(_forgetSources(seen));
  }

  Future<void> _forgetSources(Map<ExtensionId, String> seen) async {
    try {
      await ref.read(extensionDataStoreProvider).sawSources({
        for (final MapEntry(key: id, value: token) in seen.entries)
          id.id: token,
      });
    } on Object catch (error) {
      // It is said once more, to whoever comes back.
      if (!ref.mounted) return;
      ref.read(extensionLogProvider)(
        '${hub.system.name} hub: a new source could not be marked as told '
        '(${error.runtimeType})',
        warning: true,
      );
    }
  }

  /// Before any check: they are this launch's alone.
  static final DateTime _appStart = DateTime.fromMillisecondsSinceEpoch(0);

  // The visit.

  /// Whether the person is at this hub, and doesn't only look on.
  bool get _isHere => _pages > 0 && _isChosen;

  /// A page of this hub stands.
  void opened() {
    _pages++;
    if (_pages > 1 || !_wasLeft) return;
    // The shelf may have changed while nobody looked.
    _wasLeft = false;
    _comes = _renewsPage = true;
    _renewsUntil = clock.now().add(_readingOn);
  }

  /// A page of this hub has gone. One that takes its place in this very moment,
  /// as a window turns, goes on with the visit.
  void closed() {
    _pages--;
    scheduleMicrotask(() {
      if (_pages > 0 || !ref.mounted) return;
      final wasHere = _isChosen;
      _isChosen = _isLookDue = false;
      _keepsData.clear();
      _kept.clear();
      _left.clear();
      _leaveSwitches(wasHere: wasHere);
      _wasLeft = true;
      _renewsUntil = null;
      endVisit();
    });
  }

  /// The person is at this hub now: it is the place, or they pressed inside it.
  void choose() {
    if (_isChosen) return;
    _isChosen = _isLookDue = true;
    _sawSources();
    unawaited(_look());
  }

  /// The hub is scrolled, and stands at its top or not.
  void scrolled({required bool atTop}) => _atTop = atTop;

  /// As [scrolled] says it, of the open page.
  void pageScrolled({required bool atTop}) => _isPageAtTop = atTop;

  /// The person did something on the page: no row changes its place until the
  /// visit ends.
  void touched() => _renewsUntil = null;

  /// A new visit begins: the rows stand in their order again, and what happened
  /// in the last one isn't said any more.
  void endVisit() {
    _toldSources.clear();
    _beginVisit();
  }

  void _beginVisit() {
    if (hub.windows) _sawWindows(ref.read(extensionWindowsProvider).keys);
    final last = _pass.last;
    if (last != null && last.here) {
      _pass = HubPass(
        run: _pass.run,
        last: HubPassResult(
          asker: last.asker,
          at: last.at,
          only: last.only,
          here: false,
          stopped: last.stopped,
          updated: last.updated,
          fresh: last.fresh,
          repositories: last.repositories,
          failed: last.failed,
          reachedNothing: last.reachedNothing,
        ),
      );
    }
    _tell(visitEnds: true);
  }

  /// Has the unread lists fetched, and checks once, when that is due or a newer
  /// version waited for the system to be on. It waits for the lists that are
  /// stored, for a pass that runs, and for the system to be on.
  Future<void> _look() async {
    final lists = _shelf?.repositories;
    if (!_isLookDue || !_isHere || lists == null || _pass.run != null) return;
    if (_isOff || lists.any((one) => one.isComing)) return;
    _isLookDue = false;
    if (ref.read(safeStartDecisionProvider).skipExtensions) return;
    final active = [
      for (final one in lists)
        if (one.enabled) one,
    ];
    if (active.isEmpty) return;
    final isUnread = active.any((one) => !one.isRead);
    final isDue =
        _works.owesCheck() && hubHasWaitingUpdate(_shelf) ||
        hubIsCheckDue(shelf: _shelf, last: _pass.last, now: clock.now());
    final updates = ref.read(extensionUpdatesProvider);
    if (isUnread) {
      final last = _pass.last;
      await updates.readLists(hub.system);
      // Somebody checked meanwhile, or does.
      if (!ref.mounted || _pass.last != last) return;
    }
    if (!isDue) return;
    if (!_isHere || _isOff || _pass.run != null) return;
    _works.setOwesCheck(isOwed: false);
    // Nobody pressed for it, so no site's check comes up over what they do.
    await updates.checkForUpdates(hub.system, byPerson: false);
  }

  // The search.

  /// Looks for [typed] everywhere, [_searchWait] after the last key. Nothing to
  /// look for brings the whole hub back at once.
  void search(String typed) {
    touched();
    _typed = typed;
    _searching?.cancel();
    if (hubQueryOf(typed).isEmpty) {
      _searcher.stop();
      _found = null;
      return _tell();
    }
    _searching = Timer(_searchWait, () => unawaited(_find()));
  }

  Future<void> _find() async {
    final shelf = _shelf;
    if (shelf == null || _searching?.isActive == true) return;
    final found = await _searcher.find(shelf, _typed, also: _alsoFinds);
    if (found == null || !ref.mounted || hubQueryOf(_typed) != found.query) {
      return;
    }
    _found = found;
    _tell();
  }

  // The page of one repository, or of all that is installed.

  /// The page of the repository with the token [token], or of all that is
  /// installed (`HubRepositoryPage.installed`), stands, and what it shows, for its
  /// first frame; from then on [HubState.repository] says it. One
  /// is open at a time: with another, that is the one.
  ///
  /// It ends the hub's visit. A list that nobody has read is fetched at once,
  /// before the others that wait, on any link.
  HubRepositoryPage openRepository(String token) {
    if (_page == token) {
      _pagesOfIt++;
    } else {
      _forgetPage();
      _page = token;
      _pagesOfIt = 1;
      _returnTo = token;
      // Of the visit that ends. What this page tells of, it does from its first
      // frame, which is before the rest of this.
      _toldSources.clear();
      // Riverpod lets nobody write while the page is being built.
      scheduleMicrotask(() {
        if (!ref.mounted || _page != token) return;
        _left.clear();
        _beginVisit();
        _readRepository();
      });
    }
    return _repository ??= _repositoryNow(_factsNow())!;
  }

  /// A page of the repository with the token [token] has gone.
  void closeRepository(String token) {
    if (_page != token) return;
    _pagesOfIt--;
    scheduleMicrotask(() {
      if (!ref.mounted || _page != token || _pagesOfIt > 0) return;
      _forgetPage();
      endVisit();
    });
  }

  void _forgetPage() {
    _page = null;
    _repository = null;
    _pageFound = null;
    _isPageAsked = false;
    _isPageAtTop = true;
    _pageTyped = '';
    _pageFilter = HubFilter.none;
    _pageSearching?.cancel();
    _pageSearcher.stop();
    _marked.clear();
  }

  ShelfRepository? _repositoryOf(String? token) {
    for (final one in _shelf?.repositories ?? const <ShelfRepository>[]) {
      if (one.token == token) return one;
    }
    return null;
  }

  /// Has the open repository's list fetched, if nobody has read it: once for
  /// each time its page is opened, and not before the system is on, nor before the
  /// shelf has read the one that is stored.
  void _readRepository() {
    final one = _repositoryOf(_page);
    if (one == null || one.isComing || _isPageAsked || _isOff) return;
    _isPageAsked = true;
    if (one.isRead || !one.enabled || state.isSafeStart) return;
    unawaited(
      ref.read(extensionUpdatesProvider).readLists(hub.system, first: one.url),
    );
  }

  /// The person has the rows of the open repository before them: what is new
  /// there counts as seen. The page keeps its marks until it is left.
  Future<void> sawRepository() async {
    final one = _repositoryOf(_page);
    if (one == null) return;
    final fresh = [
      for (final item in one.items ?? const <ShelfItem>[])
        if (item.isNew && _marked.add(item.id)) item.id,
    ];
    if (fresh.isEmpty) return;
    try {
      await _catalog.markSeen(one.url);
    } on Object catch (error) {
      if (!ref.mounted) return;
      _marked.removeAll(fresh);
      ref.read(extensionLogProvider)(
        '${hub.system.name} hub: what is new could not be marked as seen '
        '(${error.runtimeType})',
        warning: true,
      );
    }
  }

  /// Narrows the rows of the open page to what [filter] takes. The last choice
  /// counts: where nothing is left of it with the ones before, those go.
  void filterPage(HubFilter filter) {
    touched();
    final page = _repository;
    if (page == null) return;
    final before = _pageFilter;
    final language = filter.language;
    _pageFilter = page.leavesAny(filter)
        ? filter
        : language != before.language && language != null
        ? HubFilter(language: language)
        : filter.withLanguage(null);
    _tell();
  }

  /// What stands in the search field of the open page: a page that takes
  /// another's place, as a window turns, goes on with it.
  String typedInRepository() => _pageTyped;

  /// Looks for [typed] on the open page, [_searchWait] after the last key.
  /// Nothing to look for brings all of it back at once.
  void searchRepository(String typed) {
    touched();
    _pageTyped = typed;
    _pageSearching?.cancel();
    if (hubQueryOf(typed).isEmpty) {
      _pageSearcher.stop();
      _pageFound = null;
      return _tell();
    }
    _pageSearching = Timer(_searchWait, () => unawaited(_findInPage()));
  }

  Future<void> _findInPage() async {
    final shelf = _shelf, page = _page;
    if (shelf == null || page == null || _pageSearching?.isActive == true) {
      return;
    }
    final one = _repositoryOf(page);
    final isInstalled = page == HubRepositoryPage.installed;
    if (one == null && !isInstalled) return;
    final found = await _pageSearcher.find(
      isInstalled
          ? shelf
          : ShelfView(installed: const [], repositories: [?one]),
      _pageTyped,
      also: _alsoFinds,
      onlyInstalled: isInstalled,
    );
    if (found == null ||
        !ref.mounted ||
        page != _page ||
        hubQueryOf(_pageTyped) != found.query) {
      return;
    }
    final query = _pageTyped.trim();
    _pageFound = (
      query: query,
      ids: {
        // A row that was found stays where it is once it is removed or off.
        if (_pageFound case final before? when before.query == query)
          ...before.ids,
        ...found.installed,
        for (final hit in found.listed) hit.id,
      },
    );
    _tell();
  }

  /// The key of the row beside the repository's with the token [token]: the one
  /// that takes its place when it goes, else the one before; null for none.
  String? rowBeside(String token) {
    final rows = [
      ...?_rows?.section(HubSectionKind.inUse)?.rows,
      ...?_rows?.section(HubSectionKind.repositories)?.rows,
      ...?_rows?.section(HubSectionKind.collections)?.rows,
    ];
    final at = rows.indexWhere((row) => row.key == token);
    if (at < 0 || rows.length < 2) return null;
    return rows[at + 1 < rows.length ? at + 1 : at - 1].key;
  }

  /// The hub's focus goes to the row with the key [key] when the person comes
  /// back to it; without one it stays where it was.
  void returnTo(String? key) => _returnTo = key;

  /// The row that the focus goes to now that the person is back, once.
  String? takeReturn() {
    final key = _returnTo;
    _returnTo = null;
    return key;
  }

  // The detail.

  /// The extension whose detail is open, as its row was when it was opened, and
  /// where that row took it from.
  HubExtensionRow? _open;
  HubDetail? _detail;

  /// Whether each extension that was removed here left settings behind.
  final Map<ExtensionId, bool> _keepsData = {};

  /// The addresses that settings are kept for of each extension that was looked
  /// at, and the copy that was there then, with the address its code is from and
  /// the one its own settings are for, null until that is read: another copy has
  /// others (plan 6C, 6C-13). An address can hold a key: it goes to the catalog
  /// alone.
  final Map<
    ExtensionId,
    ({
      String version,
      String? from,
      String? code,
      ({String? address})? home,
      List<String> of,
    })
  >
  _kept = {};

  /// The readings of those that are under way.
  final Map<ExtensionId, Future<void>> _readingKept = {};

  /// [row]'s detail is open: [HubState.detail] follows it from now on, wherever
  /// its row goes. One is open at a time.
  void openDetail(HubExtensionRow row) {
    touched();
    _open = row;
    _detail = null;
    _stopAsking();
    // A pass may have changed its source since the last time.
    _kept.remove(row.item.id);
    _tell();
  }

  void closeDetail() {
    _open = _detail = null;
    _stopAsking();
    _tell();
  }

  /// Whether the extension of the open detail was asked if it has anything to
  /// set, and what ends that while it runs.
  bool _wasAsked = false;
  CallScope? _asking;

  /// Has the extension [id], whose detail is open, say whether it has anything to
  /// set, when nobody knows: once each time the detail is opened (6D-R8). No row
  /// asks, for that would load every extension there is. One that is off or
  /// doesn't load isn't asked, nor is any while nothing runs.
  void _askWhatIsSet(ExtensionId id, HubFacts facts) {
    final own = installedOf(id);
    if (_wasAsked ||
        !hub.settings ||
        facts.isOff ||
        facts.safeStart ||
        facts.settings[id] != null ||
        facts.work[id] is HubWorkRuns ||
        own == null ||
        !own.enabled ||
        own.filesMissing ||
        own.failure?.kind == ExtensionFailureKinds.load) {
      return;
    }
    _wasAsked = true;
    final scope = _asking = CallScope();
    // What it tells comes to the page, which may be being built now.
    unawaited(
      Future.microtask(() async {
        try {
          if (scope.isCancelled || !ref.mounted) return;
          if (hub.hasForm) {
            await ref
                .read(extensionSettingsProvider.notifier)
                .ask(id, scope: scope);
          } else {
            await ref
                .read(extensionWindowsProvider.notifier)
                .ask(id, scope: scope);
          }
        } on Object {
          // Why it doesn't load, its row says. Nothing is known then.
        }
        if (!identical(_asking, scope)) return;
        _asking = null;
        _tell();
      }),
    );
  }

  void _stopAsking() {
    _asking?.cancel();
    _asking = null;
    _wasAsked = false;
  }

  /// What can be done with [row]'s extension now: for its menu, and for the
  /// question before another copy takes its place.
  Future<HubDetail> detailOf(HubExtensionRow row) async {
    HubDetail now() => _detailOf(row, _factsNow(), _visited, before: null);
    if (_open == null) _kept.remove(row.item.id);
    var detail = now();
    final reading = _mayHaveKept(detail)
        ? _readKeptOf(detail.item.id)
        : _readingKept[detail.item.id];
    if (reading != null) {
      await reading;
      if (!ref.mounted) return detail;
      detail = now();
    }
    if (!_mayKeepData(detail)) return detail;
    await _readKept(detail.item.id);
    return ref.mounted ? now() : detail;
  }

  HubDetail _detailOf(
    HubExtensionRow row,
    HubFacts facts,
    HubRows rows, {
    required HubDetail? before,
  }) {
    final id = row.item.id;
    final last = before?.row ?? row;
    final from = (last.source ?? row.source)?.token;
    final detail = hubDetailOf(
      hubExtensionOf(
        last,
        place: from == null
            ? null
            : HubListing(repository: from, id: id, key: last.key),
        system: hub,
        shelf: _shelf,
        facts: facts,
        rows: rows,
      ),
      system: hub,
      shelf: _shelf,
      facts: facts,
      gone: rows.goneOf(id),
      keepsData: _keepsData[id] ?? false,
      kept: _keptOf(id),
      settingsOf: switch (_kept[id]?.home) {
        final home? when _isOfItsCopy(id) => (source: _sourceAt(home.address)),
        _ => null,
      },
      isAsking: _asking != null && _open?.item.id == id,
      before: before,
    );
    if (before != null && _mayKeepData(detail)) {
      unawaited(
        _readKept(id).then((_) {
          if (_open?.item.id == id) _tell();
        }),
      );
    }
    return detail;
  }

  /// Whether [detail] is of an extension that was removed here, and nobody has
  /// looked yet what it left.
  bool _mayKeepData(HubDetail detail) {
    if (detail.isInstalled) _keepsData.remove(detail.item.id);
    return !detail.isInstalled &&
        detail.row.note == const HubSaid(HubDone.removed) &&
        !_keepsData.containsKey(detail.item.id);
  }

  Future<void> _readKept(ExtensionId id) async {
    final catalog = _catalog;
    // One reading is enough.
    _keepsData[id] = false;
    if (catalog is! CatalogData) return;
    try {
      final keeps = await (catalog as CatalogData).keepsData(id);
      if (ref.mounted) _keepsData[id] = keeps;
    } on Object catch (error) {
      // Nothing is offered that may not be there.
      if (!ref.mounted) return;
      ref.read(extensionLogProvider)(
        '${hub.system.name} hub: what ${id.label} left could not be read '
        '(${error.runtimeType})',
        warning: true,
      );
    }
  }

  /// What is kept of [id] for other sources' copies than the one that is there,
  /// as far as anybody looked.
  List<HubKept> _keptOf(ExtensionId id) => [
    if (_kept[id] case final kept? when _isOfItsCopy(id))
      for (final address in kept.of)
        HubKept(
          token: _keptTokenOf(address),
          name: _sourceAt(address)?.name,
          to: _sourceAt(kept.code),
        ),
  ];

  /// Whether what is known to be kept of [id] was read for the copy it has now.
  bool _isOfItsCopy(ExtensionId id) {
    final copy = installedOf(id);
    final last = _kept[id];
    return copy != null &&
        last != null &&
        last.version == copy.version &&
        last.from == copy.repository;
  }

  /// What names [address], one that something is kept for: as its repository is
  /// named, while there is one.
  String _keptTokenOf(String address) =>
      _sourceAt(address)?.token ?? shelfTokenOf(address);

  /// What is at [address], which a repository here may still have, and may spell
  /// another way; null where nobody knows it, as that of one that was removed.
  HubSource? _sourceAt(String? address) {
    if (address == null || ExtensionDataStore.isUnknownAddress(address)) {
      return null;
    }
    for (final one in _shelf?.repositories ?? const <ShelfRepository>[]) {
      if (sameAddress(one.url, address)) {
        return HubSource(token: one.token, name: HubName.of(one));
      }
    }
    return HubSource(token: shelfTokenOf(address), name: HubName.at(address));
  }

  /// Whether nobody has looked yet what is kept of [detail]'s extension, since
  /// its copy came.
  bool _mayHaveKept(HubDetail detail) =>
      hub.keepsSources &&
      detail.isInstalled &&
      !detail.isAtWork &&
      installedOf(detail.item.id) != null &&
      !_isOfItsCopy(detail.item.id) &&
      !_factsNow().safeStart;

  /// Looks what is kept of [detail]'s extension, which is open, and says it.
  void _lookForKept(HubDetail detail) {
    if (!_mayHaveKept(detail)) return;
    final id = detail.item.id;
    unawaited(
      _readKeptOf(id).then((_) {
        // Also where nothing is kept: whose code it is, is known now.
        if (_open?.item.id == id) _tell();
      }),
    );
  }

  Future<void> _readKeptOf(ExtensionId id) {
    final reading = _askKeptOf(id);
    _readingKept[id] = reading;
    return reading.whenComplete(() {
      if (identical(_readingKept[id], reading)) _readingKept.remove(id);
    });
  }

  Future<void> _askKeptOf(ExtensionId id) async {
    final catalog = _catalog;
    final copy = installedOf(id);
    if (copy == null) return;
    // One reading is enough for a copy.
    _kept[id] = (
      version: copy.version,
      from: copy.repository,
      code: null,
      home: null,
      of: const [],
    );
    if (catalog is! CatalogData) return;
    try {
      final (:code, :home, :of) = await (catalog as CatalogData).keptFrom(id);
      if (!ref.mounted) return;
      _kept[id] = (
        version: copy.version,
        from: copy.repository,
        code: code,
        home: (address: home),
        of: of,
      );
    } on Object catch (error) {
      if (!ref.mounted) return;
      // Nothing is offered that may not be there, and nothing promised.
      _kept[id] = (
        version: copy.version,
        from: copy.repository,
        code: null,
        home: (address: null),
        of: const [],
      );
      ref.read(extensionLogProvider)(
        '${hub.system.name} hub: what is kept of ${id.label} could not be read '
        '(${error.runtimeType})',
        warning: true,
      );
    }
  }

  /// Gives the copy of [id] that is from [HubKept.to] the settings that [kept]
  /// names: the person agreed that its code can read them. What it had goes.
  /// Nothing is done, and nothing went wrong, where nobody knows whose the copy
  /// is, where it is another source's by now, or where they aren't there any
  /// more: the detail says what is.
  Future<({bool isDone, CatalogError? error})> useKept(
    ExtensionId id,
    HubKept kept,
  ) async {
    final catalog = _catalog;
    final code = _kept[id]?.code;
    final address = _kept[id]?.of
        .where((one) => _keptTokenOf(one) == kept.token)
        .firstOrNull;
    var isDone = false;
    CatalogError? error;
    if (catalog is CatalogData &&
        address != null &&
        _sourceAt(code)?.token == kept.to?.token) {
      error = await _try(id.label, () async {
        // It looks once more under its lock whose the copy is.
        isDone = await (catalog as CatalogData).useKept(
          id,
          address,
          code: code,
        );
        // Home asks it again, and its providers' list is read anew.
        if (isDone && ref.mounted) {
          ref.read(hubRuntimeProvider(hub.system)).settingsChanged(id);
        }
      });
    }
    if (error == null && ref.mounted) {
      _kept.remove(id);
      _tell();
    }
    return (isDone: isDone, error: error);
  }

  /// Deletes what [id], which was removed, left: its settings, its passwords
  /// among them. What went wrong, or null.
  Future<CatalogError?> removeData(ExtensionId id) async {
    final catalog = _catalog;
    if (catalog is! CatalogData) return null;
    final error = await _try(
      id.label,
      () => (catalog as CatalogData).removeData(id),
    );
    if (error == null && ref.mounted) {
      _keepsData[id] = false;
      for (final one in _left.values) {
        one.forget(id);
      }
      _tell();
    }
    return error;
  }

  /// What the extensions left behind that went with each repository that was
  /// removed here, by its token, until the hub is left or a repository's page
  /// opens (6C-14).
  final Map<String, LeftSettings> _left = {};

  /// What they left that went with the repository with the token [repository];
  /// null for nothing.
  LeftSettings? leftBy(String repository) => switch (_left[repository]) {
    final left? when left.row.of.isNotEmpty => left,
    _ => null,
  };

  /// Looks who of [goes] keeps anything, right before the repository with the
  /// token [repository] goes with them: that takes nothing of it, and what stands
  /// in the hub then, and where the focus goes, is known as it goes. Of others
  /// too, what was kept only for this repository's copy. It is one reading for
  /// all, and without an answer in time nothing is offered. It answers what is
  /// to be offered, too: the hub may be left before the repository has gone, and
  /// then forgets it.
  Future<LeftSettings?> _lookWhatIsLeft(
    String repository,
    Set<ExtensionId> goes,
  ) async {
    // It may have gone before, and come back since.
    _left.remove(repository);
    final one = _repositoryOf(repository);
    final catalog = _catalog;
    if (one == null || catalog is! CatalogData) return null;
    final keeper = catalog as CatalogData;
    final log = ref.read(extensionLogProvider);
    final Set<ExtensionId> left;
    try {
      left = await keeper
          .leavingData(goes, goesWith: one.url)
          .timeout(LeftSettings.patience);
    } on Object catch (error) {
      log(
        '${hub.system.name} hub: what a repository leaves behind could not be '
        'read (${error.runtimeType})',
        warning: true,
      );
      return null;
    }
    if (left.isEmpty) return null;
    final settings = _left[repository] = LeftSettings(
      HubLeft(name: HubName.of(one), description: one.description, of: left),
      system: hub.system,
      catalog: keeper,
      log: log,
      onChanged: (deleted) {
        if (!ref.mounted) return;
        for (final id in deleted) {
          _keepsData[id] = false;
        }
        _tell();
      },
    );
    // Its row stands on: whoever removed it on its page comes back to that.
    if (_page == repository) _returnTo = repository;
    return settings;
  }

  // An extension's own windows (plan 6D, R9 and R11).

  /// Opens the window that [id] has for its settings, or for the [messages] it
  /// keeps. Its row says what comes of it, and this is what that was at the end;
  /// null for nothing to say, and while the system is off.
  Future<HubAtWindow?> openWindow(
    ExtensionId id, {
    bool messages = false,
  }) async {
    if (!hub.windows || _isOff || state.isSafeStart) return null;
    touched();
    final windows = ref.read(extensionWindowsProvider.notifier);
    _windowsFrom[id] = _works.showsOneOf(results) ? results : _page;
    await (messages ? windows.support(id) : windows.open(id));
    // The page may be gone by now, and this with it: its window was not.
    return HubAtWindow.of(windows.last(id));
  }

  /// The last link that [id] offered, when it is still one of the site [shown] on
  /// the button that was pressed: an extension may have offered another since.
  Uri? linkOf(ExtensionId id, {required String? shown}) {
    touched();
    final link = ref.read(extensionLinksProvider)[id];
    return link != null && link.host == shown ? link.address : null;
  }

  /// Gives up the opening of [id]'s window.
  void cancelWindow(ExtensionId id) {
    if (hub.windows) ref.read(extensionWindowsProvider.notifier).cancel(id);
  }

  /// What stands for the search of the whole hub beside its repositories, where a
  /// page is named by its repository's token ([shows], [left]).
  static const String results = 'search';

  /// The page that each extension's last window was asked for on: a repository's
  /// token, [results], or null for the hub's.
  final Map<ExtensionId, String?> _windowsFrom = {};

  /// The person left the page of the repository with the token [of], or the hub's:
  /// a window that they asked for there comes up over nothing else, be it another
  /// page of this hub.
  void _leaveWindows(String? of) {
    if (!hub.windows) return;
    scheduleMicrotask(() {
      // It was only built anew, in a window of another width.
      if (!ref.mounted || _works.showsOneOf(of)) return;
      for (final MapEntry(key: id, value: window)
          in ref.read(extensionWindowsProvider).entries) {
        if (window is ExtensionWindowOpening && _windowsFrom[id] == of) {
          cancelWindow(id);
        }
      }
    });
  }

  /// What came of the last window of each of [ids] is told, or no longer so.
  void _sawWindows(Iterable<ExtensionId> ids) {
    if (!hub.windows) return;
    final windows = ref.read(extensionWindowsProvider);
    for (final id in ids.toList()) {
      if (windows.containsKey(id)) {
        ref.read(extensionWindowsProvider.notifier).seen(id);
      }
    }
  }

  // What a person does.

  /// Reads the page again, after it couldn't be read at all.
  void retry() => ref.invalidate(extensionShelfProvider(hub.system));

  /// "Check for updates": every repository, or the one with the token
  /// [repository] alone. It is done when the check is.
  Future<void> check({String? repository}) async {
    final url = repository == null ? null : urlOf(repository);
    if (_isOff || (repository == null ? !state.canCheck : url == null)) return;
    await ref
        .read(extensionUpdatesProvider)
        .checkForUpdates(hub.system, only: url);
  }

  /// What [row]'s control does when it is pressed, and what came of it, for an
  /// extension. Null of [HubWay.way] [FaultWay.network] and [FaultWay.signIn]:
  /// those pages are the caller's to open, and so is the form of [HubSettings].
  Future<HubWork?> press(HubRow row) async {
    touched();
    return switch (row.control) {
      HubNoControl() || HubBusy() || HubSettings() => null,
      HubCancel() => _cancelOpening(row),
      HubInstall(:final from) =>
        row is HubExtensionRow ? await install(row, from: from) : null,
      HubUpdate(:final version, :final from) =>
        row is HubExtensionRow
            ? await install(row, from: from, version: version)
            : null,
      final HubWay way => switch (way.way) {
        FaultWay.none || FaultWay.network || FaultWay.signIn => null,
        FaultWay.retry => await again(row, way),
        FaultWay.verify => await _verify(row, way),
        FaultWay.browser => await _updateBrowser(),
      },
    };
  }

  /// Opens the store. Back from it with a newer browser, the app takes the
  /// site's check for passed, and the row says what is left.
  Future<HubWork?> _updateBrowser() async {
    await updateBrowser();
    return null;
  }

  HubWork? _cancelOpening(HubRow row) {
    if (row is HubExtensionRow) cancelWindow(row.item.id);
    return null;
  }

  /// Installs [row]'s extension from the repository with the token [from], which
  /// lists it as [version], [row]'s own unless given. What came of it; null when
  /// it was taken back, and while the system is off.
  Future<HubWork?> install(
    HubExtensionRow row, {
    required String from,
    String? version,
  }) async {
    final url = urlOf(from);
    if (url == null || _isOff) return null;
    final id = row.item.id;
    final own = installedOf(id);
    final works = _works;
    _sawWindows([id]);
    final end = await works.install(
      id,
      url: url,
      from: own != null && own.fromOwn && own.repository == from ? null : from,
      version: version ?? row.item.version,
      had: own?.version,
    );
    return end is InstallDropped ? null : works.endOf(id);
  }

  HubWorks get _works => ref.read(hubWorksProvider(hub.system).notifier);

  /// [page], the one of the repository with the token [of] or the hub's, shows
  /// this hub's extensions now, or doesn't: see [HubWorks.shows].
  void shows(Object page, {String? of, required bool isShown}) {
    _works.shows(page, of: of, isShown: isShown);
    isShown ? _sawSources() : _leaveWindows(of);
  }

  /// [page] is going, and shows nothing from now on. Whether the person leaves
  /// with it is said once another page could stand in its place: [left].
  void goes(Object page) => _works.shows(page, isShown: false);

  /// The page of the repository with the token [of], or the hub's, has gone
  /// ([goes]), and what could take its place is there. This may have ended
  /// meanwhile.
  void left({String? of}) {
    if (!ref.mounted) return;
    _leaveWindows(of);
    closed();
  }

  /// Does [way]'s same again for [row]. What came of it, for an extension. While
  /// the system is off, only a removal can be tried again.
  Future<HubWork?> again(HubRow row, HubWay way) async {
    if (_isOff && way.again != HubAgain.remove) return null;
    switch ((row, way.again)) {
      case (_, null):
        return null;
      case (HubRepositoryRow(:final key), _):
        await check(repository: key);
        return null;
      case (final HubExtensionRow one, HubAgain.install):
        final from = way.from;
        return from == null ? null : await install(one, from: from);
      case (HubExtensionRow(:final item), HubAgain.load):
        _sawWindows([item.id]);
        return await _works.load(item.id, had: installedOf(item.id)?.version);
      case (HubExtensionRow(:final item), HubAgain.remove):
        return await remove(item.id);
      case (HubExtensionRow(:final item), HubAgain.check):
        if (installedOf(item.id)?.repository case final from?) {
          await check(repository: from);
        }
        return null;
    }
  }

  /// Shows the person the site's check, unless they have left the hub's pages
  /// before it comes, and once it is passed does what it stood in the way of. A
  /// host with a `…` in a key's place can't be opened: the same again meets the
  /// check anew.
  Future<HubWork?> _verify(HubRow row, HubWay way) async {
    if (_isOff) return null;
    final host = way.host;
    if (host == null || host.contains('…')) return again(row, way);
    final tested = switch (row) {
      HubExtensionRow(:final item) when _trials.containsKey(item.id) => item.id,
      _ => null,
    };
    final isPassed = await ref
        .read(hostChecksProvider)
        .verify(host, stillWanted: _works.isShown);
    if (!isPassed || !ref.mounted) return null;
    // The check was in the way of the test: that goes on, or begins again.
    if (tested != null && _isHere) unawaited(test(tested));
    return again(row, way);
  }

  /// Uninstalls [id]. What came of it.
  Future<HubWork?> remove(ExtensionId id) =>
      _works.remove(id, had: installedOf(id)?.version);

  /// Switches [id] on or off. What went wrong, or null.
  Future<CatalogError?> setEnabled(ExtensionId id, bool enabled) async {
    if (hub.installs) _sawWindows([id]);
    touched();
    // The shelf says it a moment after the write. A second press by then is on
    // what the first one asked for.
    _switching = {..._switching, id: enabled};
    _tell();
    final error = await _try(id.label, () => _catalog.setEnabled(id, enabled));
    if (error != null && ref.mounted && _switching[id] == enabled) {
      _switching = {..._switching}..remove(id);
      _tell();
    }
    return error;
  }

  /// Switches all that the repository with the token [repository] lists and this
  /// device can run on or off, in one write. How many that switched, and what
  /// went wrong; null when nothing was asked for: while the whole system is off,
  /// they can only be switched off.
  Future<({int count, CatalogError? error})?> setAllEnabled(
    String repository,
    bool enabled,
  ) async {
    final one = _repositoryOf(repository);
    if (one == null || enabled && _isOff) return null;
    touched();
    // What was pressed before this is over with it.
    final own = {for (final item in one.items ?? const <ShelfItem>[]) item.id};
    _switching = {
      for (final MapEntry(:key, :value) in _switching.entries)
        if (!own.contains(key)) key: value,
    };
    var count = 0;
    final error = await _try(hub.system.name, () async {
      count = await ref
          .read(hubRuntimeProvider(hub.system))
          .setAllEnabled(enabled, url: one.url);
    });
    return (count: count, error: error);
  }

  /// Forgets each switch that the shelf shows as the person left it, and each of
  /// an extension that is gone, or that no repository lists any more.
  void _settleSwitches() {
    if (_switching.isEmpty) return;
    if (hub.installs) {
      _switching = {
        for (final MapEntry(key: id, value: isOn) in _switching.entries)
          if (installedOf(id) case final own? when own.enabled != isOn)
            id: isOn,
      };
      return;
    }
    final lists = _shelf?.repositories;
    if (lists == null) return;
    final listed = {
      for (final one in lists)
        for (final item in one.items ?? const <ShelfItem>[])
          if (_switching.containsKey(item.id)) item.id,
    };
    _switching = {
      for (final MapEntry(key: id, value: isOn) in _switching.entries)
        if (listed.contains(id) && (installedOf(id) != null) != isOn) id: isOn,
    };
  }

  /// The person has left the hub: nothing of theirs runs on there, and nothing
  /// of this visit is said in the next. One who only passed by, as a remote goes
  /// along the sections, was told nothing ([wasHere]).
  void _leaveSwitches({required bool wasHere}) {
    _forgetTests([..._trials.keys]);
    _switching = const {};
    if (hub.installs || !wasHere) return;
    _changed = const {};
    ref.read(extensionUpdatesProvider).toldChanges(hub.system);
  }

  // Test (6G-R2).

  /// Runs [id] once, also one that is off, and has its row say what it gives. It
  /// ends with [stopTest], and when the person leaves the hub: nothing is said of
  /// it then. A site's check over the page is no leaving.
  Future<void> test(ExtensionId id) async {
    if (!hub.tests || _isOff || state.isSafeStart || _testing.containsKey(id)) {
      return;
    }
    touched();
    final scope = _testing[id] = CallScope();
    final failure = installedOf(id)?.failure;
    _tried[id] = _versionsOf({id})[id];
    void say(HubTest? test) {
      _trials = {..._trials}..remove(id);
      if (test != null) {
        final now = installedOf(id)?.failure;
        _trials[id] = (test: test, failure: now == null ? null : failure);
      }
      _tell();
    }

    say(const HubTestRuns());
    HubTest? end;
    try {
      end = await ref
          .read(hubRuntimeProvider(hub.system))
          .test(id, scope: scope);
    } on ExtensionCancelled {
      end = null;
    } on Object catch (error) {
      end = HubTestFailed(
        CatalogUnexpected(
          system: hub.system,
          subject: id.label,
          cause: error,
        ).fault,
      );
    }
    if (!ref.mounted || !identical(_testing[id], scope)) return;
    _testing.remove(id);
    say(end);
  }

  /// Ends the test of [id], which says nothing then.
  void stopTest(ExtensionId id) {
    if (!_testing.containsKey(id)) return;
    touched();
    _forgetTests([id]);
    _tell();
  }

  /// Ends those tests of [ids] that still run, and says no more what the others
  /// gave.
  void _forgetTests(List<ExtensionId> ids) {
    if (ids.isEmpty) return;
    final now = {..._trials};
    for (final id in ids) {
      _testing.remove(id)?.cancel();
      _tried.remove(id);
      now.remove(id);
    }
    _trials = now;
  }

  void _stopTests() => _forgetTests([..._testing.keys]);

  /// The settings of an extension were closed. They asked the protected storage
  /// anew, so that a password couldn't be read as it was tested may be true no
  /// more, of this one and of every other: one key opens them all.
  void settingsClosed() {
    if (!ref.mounted) return;
    final shut = [
      for (final MapEntry(key: id, value: trial) in _trials.entries)
        if (trial.test case HubTestLocked(isLost: false)) id,
    ];
    if (shut.isEmpty) return;
    _forgetTests(shut);
    _tell();
  }

  /// What a test gives is of the settings that were there as it began: once others
  /// are saved, it ends and nothing of it is said. Repositories may share the
  /// settings of a scraper that each of them has (v2's rows), so it goes for its
  /// namesakes too.
  void _forgetTestsOf(
    Map<ExtensionId, HubWork>? before,
    Map<ExtensionId, HubWork> now,
  ) {
    if (_trials.isEmpty) return;
    String nameOf(ExtensionId id) => ExtensionIds.nuvioParts(id).scraperId;
    final saved = {
      for (final MapEntry(key: id, value: work) in now.entries)
        if (work != before?[id] && work.action == HubAction.save) nameOf(id),
    };
    _forgetTests([
      for (final id in _trials.keys)
        if (saved.contains(nameOf(id))) id,
    ]);
  }

  /// The same of the shelf, [before] its last step: nothing is said of another
  /// version, nor of one that no list has any more, whose test ends. That one
  /// can't run beside another is said until anything is switched.
  void _settleTests(ShelfView? before) {
    final shelf = _shelf;
    if (_trials.isEmpty || shelf?.repositories == null) return;
    final versions = _versionsOf({..._trials.keys});
    late final isSwitched =
        before != null &&
        !setEquals(
          {for (final one in before.installed) one.item.id},
          {for (final one in shelf!.installed) one.item.id},
        );
    _forgetTests([
      for (final MapEntry(key: id, value: trial) in _trials.entries)
        if (!versions.containsKey(id) ||
            versions[id] != _tried[id] ||
            trial.test is HubTestBeside && isSwitched)
          id,
    ]);
    // Once it has worked, the same failure is a new one.
    _trials = {
      for (final MapEntry(key: id, value: trial) in _trials.entries)
        id: switch (installedOf(id)) {
          final now? when now.failure == null => (
            test: trial.test,
            failure: null,
          ),
          _ => trial,
        },
    };
  }

  /// The version of each of [ids] that a list has.
  Map<ExtensionId, String?> _versionsOf(Set<ExtensionId> ids) => {
    for (final one in _shelf?.repositories ?? const <ShelfRepository>[])
      for (final item in one.items ?? const <ShelfItem>[])
        if (ids.contains(item.id)) item.id: item.version,
  };

  /// Adds the repository at [address], under its form's [scope], and says what
  /// came of it. [onRead] is told how many [of] a collection's repositories have
  /// been read. It never throws.
  Future<AddOutcome> add(
    String address, {
    required CallScope scope,
    void Function(int read, int of)? onRead,
  }) async {
    if (state.isSafeStart) return const AddDropped();
    try {
      final catalog = _catalog;
      final typed = asciiAddressOf(address.trim());
      final before = {
        for (final one in _shelf?.repositories ?? const <ShelfRepository>[])
          one.token,
      };
      final view = await switch (catalog) {
        final CatalogCollections follows => follows.addRepository(
          typed,
          scope: scope,
          onStep: (step) {
            if (step case CatalogChecked(:final checked, :final total)) {
              onRead?.call(checked, total);
            }
          },
        ),
        _ => catalog.addRepository(typed, scope: scope),
      };
      final token = shelfTokenOf(view.url);
      final name = _nameOf(view.name, view.url);
      final isCollection = view.kind == ExtensionRepository.collectionKind;
      // One that is followed already is read once more. With nothing new in it,
      // nothing was added.
      if (isCollection &&
          before.contains(token) &&
          view.brought.isEmpty &&
          view.skipped.isEmpty) {
        return AddAlready(token: token, name: name);
      }
      return AddDone(
        token: token,
        name: name,
        lists: view.packages.length,
        isCollection: isCollection,
        brought: [for (final url in view.brought) shelfTokenOf(url)],
        skipped: view.skipped,
      );
    } on ExtensionCancelled {
      return const AddDropped();
    } on CatalogAlreadyAdded catch (error) {
      final url = error.url;
      return AddAlready(
        token: url == null ? null : shelfTokenOf(url),
        name: _nameOf(error.name, url ?? address),
      );
    } on CatalogError catch (error) {
      return AddRefused(error.fault);
    } on Object catch (error) {
      return AddRefused(
        CatalogUnexpected(
          system: hub.system,
          subject: hub.system.name,
          cause: error,
        ).fault,
      );
    }
  }

  /// What removing the repository with the token [repository] would do now
  /// (6C-R15); null when it isn't there any more.
  Future<CatalogRemoval?> planRemoval(String repository) async {
    final url = urlOf(repository);
    return url == null ? null : await _catalog.planRemoval(url);
  }

  /// What a person is told a repository is called: its own [name], short and on
  /// one line, else the host of its address, without what looks like a key.
  static String _nameOf(String? name, String url) {
    if (shelfText(name, max: _nameLength) case final own?) return own;
    final host = repositoryHostOf(url);
    return host.isEmpty ? host : publicHostOf(host);
  }

  /// As the shelf cuts a name.
  static const int _nameLength = 80;

  /// Removes the repository with the token [repository], and what is installed
  /// from it alone. What went wrong, or null. What was being installed from it
  /// is given up.
  ///
  /// [planned] is what the person was told: when it would do something else by
  /// now, it does nothing and throws a `CatalogRemovalChanged`. `left` is what
  /// those left that went with it, null for nothing: also once the hub was left
  /// meanwhile, when [leftBy] knows nothing any more.
  Future<({CatalogError? error, LeftSettings? left})> removeRepository(
    String repository, {
    CatalogRemoval? planned,
  }) async {
    final url = urlOf(repository);
    if (url == null) return (error: null, left: null);
    final catalog = _catalog;
    final installs = ref.read(extensionInstallsProvider);
    final works = ref.read(hubWorksProvider(hub.system).notifier);
    final updates = ref.read(extensionUpdatesProvider);
    final left = await _lookWhatIsLeft(repository, planned?.goes ?? const {});
    var isGone = false;
    try {
      final error = await _try(hub.system.name, () async {
        await catalog.removeRepository(url, planned: planned);
        isGone = true;
        installs.giveUp(hub.system, from: url);
        works.gaveUp(url);
        updates.toldChanges(hub.system, only: url);
      });
      return (error: error, left: isGone ? left : null);
    } finally {
      if (!isGone) _left.remove(repository);
    }
  }

  Future<CatalogError?> _try(
    String subject,
    Future<void> Function() act,
  ) async {
    final system = hub.system;
    try {
      await act();
      return null;
    } on ExtensionCancelled {
      return null;
    } on CatalogRemovalChanged {
      rethrow;
    } on CatalogError catch (error) {
      return error;
    } on Object catch (error) {
      return CatalogUnexpected(system: system, subject: subject, cause: error);
    }
  }

  /// The address of the repository with the token [repository], for a call that
  /// takes one. It can hold a key: it is never shown nor logged.
  String? urlOf(String repository) => _repositoryOf(repository)?.url;

  /// [id] as it is installed; null when it isn't.
  ShelfInstalled? installedOf(ExtensionId id) {
    for (final one in _shelf?.installed ?? const <ShelfInstalled>[]) {
      if (one.item.id == id) return one;
    }
    return null;
  }

  ExtensionCatalog get _catalog => _catalogOf(ref, hub.system);
}
