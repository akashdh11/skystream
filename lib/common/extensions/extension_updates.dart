/// The extensions' passes: in the background, when a person asks for one, and
/// the reading of a page's unread lists (plans 2H-9 and 6C-3; Rulings 2H-8,
/// 2H-9 and 2H-10).
library;

import 'dart:async';
import 'dart:collection';

import 'package:clock/clock.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, IdleContext;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CatalogChecked,
        CatalogError,
        CatalogItemState,
        CatalogItemStep,
        CatalogListChange,
        CatalogPass,
        CatalogReachAll,
        CatalogReachOne,
        CatalogReachUnread,
        CatalogSkip,
        CatalogStep,
        CatalogSystemReport,
        CatalogUnexpected,
        CatalogUpdateReport,
        CatalogUpkeep,
        ExtensionCancelled,
        ExtensionCatalog,
        ExtensionLog;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_pass.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;

part 'extension_updates.g.dart';

/// Ties an idle run to the scope its calls share (gap 9): the scheduler gives
/// a run up past its limit, or cancels it, only by marking its context
/// cancelled, and a given-up run is left running.
///
/// The bridge looks at the context every [poll], 500 ms unless given, and
/// cancels [scope] at the first look that finds it cancelled, so the run's
/// calls are cancelled within [poll] of it. It then looks no more.
///
/// It looks only while a step may have a call in flight (Ruling 2H-58). The
/// pass [pause]s it while it waits for idle between steps, and [resume]s it
/// after: then no call is in flight, the run limit is stopped, and a cancel
/// of the run ends the wait by itself (`IdleContext.yieldNow`). So a pass that
/// waits for idle, in the background, behind the player or while the person
/// uses the app, keeps no timer. [close] stops the looking for good, for a run
/// that has ended: a cancel after it cancels nothing.
final class IdleScopeBridge {
  /// A bridge from [context] to a new [scope], looking every [poll] from now.
  IdleScopeBridge(
    IdleContext context, {
    Duration poll = const Duration(milliseconds: 500),
  }) : _context = context,
       _poll = poll {
    resume();
  }

  final IdleContext _context;
  final Duration _poll;
  final CallScope _scope = CallScope();
  Timer? _timer;
  bool _closed = false;

  /// The scope of the run's calls, cancelled once the run is.
  CallScope get scope => _scope;

  void _look() {
    if (!_context.isCancelled) return;
    _scope.cancel();
    close();
  }

  /// Stops looking until [resume]: for the wait for idle between steps.
  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  /// Looks again every poll from now, unless it is looking already, or is
  /// closed.
  void resume() {
    if (_closed || _timer != null) return;
    _timer = Timer.periodic(_poll, (_) => _look());
  }

  /// Stops looking at the context, for good. Doing it again does nothing.
  void close() {
    _closed = true;
    _timer?.cancel();
    _timer = null;
  }
}

/// The passes over the four systems' catalogs, given in pass order: SkyStream,
/// CloudStream, Nuvio, then Stremio (Ruling 2H-8). Three things ask for one,
/// and one pass runs at a time in the whole app:
///
/// - **a check** ([checkForUpdates]): a person asks one system, or one of its
///   repositories, whether there is anything new. It runs at once, on any link,
///   and retries failed installs (Ruling 2H-9). A hub's own check of the day is
///   one too, which asks nobody anything, until a person presses for it;
/// - **a reading** ([readLists]): a page fetches the lists nobody has read yet,
///   on any link. Lists only: nothing is updated;
/// - **the background pass** ([runInBackground]): start-up's idle task
///   `extensions.update-pass` runs it over each system whose [cadence] is over,
///   on any link, yielding to the person between steps.
///
/// **Who goes first** (plan 6C-3, R6; Ruling 2H-10 had one check of all four
/// systems). A check stops the background pass, at whichever system it is, and
/// a reading, and runs once that has ended; what the pass has written stays,
/// and what it didn't reach stays due. Checks of two systems run in the order
/// they were asked for, and the second is told as waiting from then on
/// ([stateOf]). But **no person waits for a check that nobody pressed for**: a
/// person's goes before every hub's own of another system, and one of those that
/// runs is given up for it, starts again behind it, and reports what it had
/// brought until then too. Asked again while it waits or runs, a check gives
/// both callers the one report; so does one of a repository while its whole
/// system is checked. A reading lets every check go first and goes on after it,
/// or ends with it when that has read all of its lists; it stops the background
/// pass once there is a list to fetch, and not before; the page opened last
/// reads first. The background pass doesn't start while anything else runs or
/// waits.
///
/// **The upkeep** ([upkeep]) is no pass: it takes no network, and goes on
/// beside whatever runs.
///
/// **A page may ask for its lists at each change it is told of**, from its
/// `build` too. As long as somebody listens to the system ([listen]), all of
/// that is one reading: a list is tried once, and once more when a page asks
/// for it by name, until its row changes (`CatalogReachUnread`). An ask with
/// nothing left to fetch disturbs no other reading, and is told to nobody, so
/// it isn't followed by the next one. A page opened anew has the lists that
/// failed tried again.
///
/// **A system's part** is its catalog's `update`, which reports what it did:
/// - one that throws is that system's failure, a [CatalogUnexpected] named by
///   the error's type alone, never by its text; a throw that is a
///   [CatalogUnexpected] already is that failure as it is. The background pass
///   goes on to the next system;
/// - an `ExtensionCancelled`, from a pass that was given up, is a stop, never
///   a failure;
/// - a background pass that stops goes no further: once its scope is
///   cancelled, no later catalog is asked, and the next system is reported
///   stopped.
///
/// **Each system's [cadence]** is measured on a monotonic stopwatch of its own,
/// made by `newStopwatch`. A pass over the whole system, a check or the
/// background's, starts it anew as it ends, whatever came of it: one that a
/// throw ended early does too, and what it hadn't reached waits that long, or
/// for a check. One that was stopped leaves it, so the background pass tries
/// again after its task's floor; so does one that was skipped, for the system
/// is switched off.
///
/// **Safe start** (`skipExtensions`): no catalog is asked. The background pass
/// answers null, and the others report [CatalogSkip.safeStart].
///
/// **Teardown** ([close]), when the container goes: what runs is cancelled, what
/// waits ends as stopped, and nothing starts after it.
///
/// Its log lines carry system names, error kinds and types alone.
final class ExtensionUpdates {
  /// The passes over [catalogs], in their order, none of them under safe start
  /// ([skipExtensions]). [log] takes a line for each pass and a warning for
  /// each catalog that throws. [newStopwatch] makes a system's stopwatch:
  /// Dart's monotonic [Stopwatch] unless a test gives its own.
  ExtensionUpdates({
    required List<ExtensionCatalog> catalogs,
    required bool skipExtensions,
    ExtensionLog? log,
    Stopwatch Function() newStopwatch = Stopwatch.new,
  }) : _catalogs = List.unmodifiable(catalogs),
       _skipExtensions = skipExtensions,
       _log = log,
       _newStopwatch = newStopwatch;

  /// How long after a system's last whole pass the background pass leaves it
  /// alone. So a launch looks at each system once, and an app that stays open
  /// for days, as on a TV or a computer, looks again every six hours: sources
  /// change often, and an extension that is behind finds nothing.
  static const Duration cadence = Duration(hours: 6);

  final List<ExtensionCatalog> _catalogs;
  final bool _skipExtensions;
  final ExtensionLog? _log;
  final Stopwatch Function() _newStopwatch;

  /// Started when a system's first whole pass completed, and started again from
  /// zero at each later one: what its [cadence] is measured on. A system that
  /// isn't in it has had none.
  final Map<ExtensionSystem, Stopwatch> _sinceCompleted = {};

  /// How each system's last check ended, of those that weren't stopped.
  final Map<ExtensionSystem, ExtensionPassResult> _last = {};

  /// What nobody has been told yet ([ExtensionPassState.changes]).
  final Map<ExtensionSystem, Map<String, CatalogListChange>> _untold = {};

  /// The checks that wait or run: people's in the order they were asked for, then
  /// the app's own in theirs. One that runs is the first, but for an own one that
  /// is giving way ([_goFirst]).
  final List<_Job> _checks = [];

  /// The readings that wait or run, at most one a system, the one asked for
  /// last first.
  final List<_Job> _readings = [];

  /// What the readings of each system have tried: one for all of them as long
  /// as somebody listens to the system, else one for each.
  final Map<ExtensionSystem, CatalogReachUnread> _reaches = {};

  /// The one of [_checks] and [_readings] that has its turn, if any.
  _Job? _current;

  /// The background run going, if any.
  _BackgroundRun? _background;

  /// Whether [close] was called.
  bool _closed = false;

  /// Who listens to a system's passes ([listen]).
  final Map<ExtensionSystem, List<void Function()>> _listeners = {};

  /// The systems whose passes changed, until their listeners are told.
  final Set<ExtensionSystem> _changes = {};

  /// Asks [system] whether there is anything new (Ruling 2H-9; plan 6C-3, R6),
  /// or only its repository stored at [only]: at once, on any link, at
  /// `CallPriority.onScreen`, so a person is asked about a bot check, with
  /// failed installs retried (`CatalogPass.retryFailed`).
  ///
  /// One that no person pressed for, a hub's own of the day, isn't [byPerson]:
  /// it runs at `CallPriority.background`, so it asks nobody and gives way to
  /// what is on the screen, it leaves failed installs alone, and it is told as
  /// [ExtensionPassKind.background]. A person who asks while it waits or runs
  /// makes it theirs: one that runs starts again, for the sites that wanted a
  /// person, and its report has what it had brought until then too.
  ///
  /// It stops a background pass and a reading, and waits for their end, and for
  /// the checks asked for before; a person's goes before those that no person
  /// asked for. A check of the same that waits or runs is
  /// joined: both callers get its report. So is one of the whole system by one
  /// of a repository; and a check of one repository that still waits grows to
  /// the whole system when that is asked for.
  ///
  /// It never fails, and always ends: under safe start it is skipped,
  /// [CatalogSkip.safeStart]; once closed, it is stopped; and a throw, a
  /// catalog's or any other, is a failure in the report.
  Future<CatalogSystemReport> checkForUpdates(
    ExtensionSystem system, {
    String? only,
    bool byPerson = true,
  }) {
    if (_refusal(system) case final refused?) return Future.value(refused);
    for (final job in _checks) {
      if (job.system != system) continue;
      if (only == null && job.only != null && !job.running) {
        job.only = null;
        _changed(system);
      }
      if (job.only != null && job.only != only) continue;
      if (byPerson && job.kind != ExtensionPassKind.check) {
        job.becomePersons();
        _goFirst(job);
        _changed(system);
      }
      return job.report;
    }
    final job = _Job(
      system,
      byPerson ? ExtensionPassKind.check : ExtensionPassKind.background,
      only: only,
    );
    _checks.add(job);
    if (byPerson) _goFirst(job);
    _background?.scope.cancel();
    if (_current case final current? when current.reach != null) current.stop();
    _changed(system);
    unawaited(_run());
    return job.report;
  }

  /// A person waits for the check [job] now: it goes before the app's own checks,
  /// and one of those that runs gives way to it.
  void _goFirst(_Job job) {
    bool isOwn(_Job one) => one.kind != ExtensionPassKind.check;
    final at = _checks.indexWhere(isOwn);
    if (at >= 0 && at < _checks.indexOf(job)) {
      _checks
        ..remove(job)
        ..insert(at, job);
    }
    if (_current case final current?
        when current.reach == null && isOwn(current)) {
      current.giveWay();
    }
  }

  /// Fetches the lists of [system]'s repositories that nobody has read yet
  /// (plan 6C-3, R10), one after another, that of the repository stored at
  /// [first] before the others: on any link, at `CallPriority.background`, so
  /// nobody is asked about a bot check. Lists only. With none unread it sends
  /// nothing, disturbs nobody, and is told to nobody.
  ///
  /// Asked again while it waits or runs, it is the same reading, and [first]
  /// comes next: at once, for the list being fetched is given up and comes
  /// again later. A reading of another system waits until this one is over. It
  /// answers what failed; it is skipped, stopped or fails as
  /// [checkForUpdates] does.
  ///
  /// A page may ask at each change it is told of, from its `build` too: a list
  /// that fails is tried once as long as somebody listens to [system], and once
  /// more for a [first], until its row changes. An ask that brings nothing new
  /// takes nobody's turn.
  Future<CatalogSystemReport> readLists(
    ExtensionSystem system, {
    String? first,
  }) {
    if (_refusal(system) case final refused?) return Future.value(refused);
    var job = _readings.where((job) => job.system == system).firstOrNull;
    final isOpened = !_reaches.containsKey(system);
    final reach = _reaches[system] ??= job?.reach ?? CatalogReachUnread();
    final counts = first != null && reach.askFor(first);
    if (job == null) {
      job = _Job(system, ExtensionPassKind.reading, reach: reach);
      _readings.add(job);
    }
    if (counts) job.askedAgain++;
    if (isOpened || counts) {
      _readings
        ..remove(job)
        ..insert(0, job);
      final current = _current;
      if (current != null && current.reach != null) {
        final at = current.reach!.current;
        final givesWay =
            !identical(current, job) || (counts && at != null && at != first);
        if (givesWay) current.stop();
      }
    }
    unawaited(_run());
    return job.report;
  }

  /// The background pass, over each system whose [cadence] is over, in the idle
  /// run of [context]; or nothing, answering null at once, when there is none,
  /// under safe start, once closed, while a check or a reading runs or waits,
  /// or while another background run has not ended.
  ///
  /// It runs on any link, mobile data too (the owner, 26 December): an
  /// extension is small, a megabyte by the owner's count, and one that is
  /// behind finds nothing.
  ///
  /// Each step's call runs at `CallPriority.background`, under one scope,
  /// which an [IdleScopeBridge] cancels within 500 ms of the run being given
  /// up. Before each step, holding no lock, it answers whether the pass goes
  /// on:
  /// 1. not when the scope or the run reads cancelled;
  /// 2. it waits for the next idle moment ([IdleContext.yieldNow]), or the
  ///    scope's cancel, whichever comes first, so a cancel never waits for
  ///    idle. The bridge sleeps meanwhile: no call is in flight then;
  /// 3. not when the scope or the run reads cancelled then.
  Future<CatalogUpdateReport?> runInBackground(IdleContext context) async {
    if (_skipExtensions ||
        _closed ||
        _background != null ||
        _checks.isNotEmpty ||
        _readings.isNotEmpty) {
      return null;
    }
    final due = [
      for (final catalog in _catalogs)
        if (_isDue(catalog.system)) catalog,
    ];
    if (due.isEmpty) return null;
    final bridge = IdleScopeBridge(context);
    final run = _background = _BackgroundRun(bridge.scope);
    final systems = <CatalogSystemReport>[];
    try {
      for (final catalog in due) {
        final system = catalog.system;
        if (run.scope.isCancelled) {
          systems.add(CatalogSystemReport(system: system, stopped: true));
          break;
        }
        final job = run.job = _Job(system, ExtensionPassKind.background)
          ..begin(run.scope);
        _changed(system);
        final report = await _askOf(
          catalog,
          CatalogPass(
            scope: run.scope,
            priority: CallPriority.background,
            beforeStep: () => _beforeStep(context, bridge),
            onStep: (step) => _stepped(job, step),
          ),
        );
        run.job = null;
        systems.add(report);
        _ended(job, report);
        if (report.stopped) break;
      }
      final report = CatalogUpdateReport(List.unmodifiable(systems));
      _note('the background pass', report.systems);
      return report;
    } finally {
      bridge.close();
      _background = null;
      run.ended.complete();
    }
  }

  /// Has each catalog begin its own work that takes no network
  /// ([CatalogUpkeep]), in the idle run of [context]: start-up's idle task
  /// `extensions.upkeep`, once a day. A pass does it too, but not of a system
  /// that is switched off, nor of one it didn't get to. Nothing waits for that
  /// work, this run neither: a store that is silent would hold it, and every
  /// idle task behind it, until the scheduler gives it up.
  ///
  /// Before each catalog it waits for the next idle moment, so not while a film
  /// plays; it ends once the run is given up. Under safe start, and once
  /// closed, it does nothing.
  Future<void> upkeep(IdleContext context) async {
    bool isOver() => _closed || context.isCancelled;
    for (final catalog in _catalogs) {
      if (catalog is! CatalogUpkeep) continue;
      if (_skipExtensions || isOver()) return;
      await context.yieldNow();
      if (isOver()) return;
      unawaited((catalog as CatalogUpkeep).upkeep(stop: isOver));
    }
  }

  /// Ends what runs and what waits, for a container that goes (a Restart): the
  /// calls of what runs are cancelled, so it stops at its next step, and no
  /// later catalog is asked, even when the close lands between two calls. Who
  /// waits for a pass gets a stopped report, one that joined it too. Nothing
  /// starts after it. Doing it again does nothing.
  void close() {
    if (_closed) return;
    _closed = true;
    _background?.scope.cancel();
    _current?.stop();
    for (final job in [..._checks, ..._readings]) {
      if (identical(job, _current)) continue;
      job.end(CatalogSystemReport(system: job.system, stopped: true));
    }
    _checks.removeWhere((job) => !identical(job, _current));
    _readings.removeWhere((job) => !identical(job, _current));
  }

  /// [system]'s passes, as they are now. A reading is one of them once it has
  /// found a list to fetch.
  ExtensionPassState stateOf(ExtensionSystem system) {
    bool ours(_Job job) => job.system == system;
    final background = _background?.job;
    final job =
        _checks.where(ours).firstOrNull ??
        (background != null && ours(background) ? background : null) ??
        _readings.where((job) => ours(job) && job.isTold).firstOrNull;
    return ExtensionPassState(
      run: job?.run,
      last: _last[system],
      changes: _untold[system] ?? const {},
    );
  }

  /// A person was told what the checks changed in [system]'s lists: that isn't
  /// said again. With [only], the repository stored there was removed: what was
  /// found in its list is nobody's news, by a check that still runs neither.
  void toldChanges(ExtensionSystem system, {String? only}) {
    if (only != null) {
      for (final job in [..._checks, ?_background?.job]) {
        if (job.system == system && job.running) job.gone.add(only);
      }
    }
    final now = _untold[system];
    if (now == null || only != null && !now.containsKey(only)) return;
    _untold[system] = only == null
        ? const {}
        : Map.unmodifiable({...now}..remove(only));
    _changed(system);
  }

  /// Adds [changes] of [system]'s lists to what nobody was told yet.
  void _noteChanges(ExtensionSystem system, List<CatalogListChange> changes) {
    if (changes.isEmpty) return;
    _untold[system] = Map.unmodifiable({
      for (final one in _joinedChanges([...?_untold[system]?.values], changes))
        one.url: one,
    });
  }

  /// Calls [listener] after each change of [system]'s passes, until the answer
  /// is called. It is called soon after a change, never inside the call that
  /// made it, and once for several changes at a time: it reads [stateOf]. One
  /// that throws stops nothing, and nobody else's.
  void Function() listen(ExtensionSystem system, void Function() listener) {
    final listeners = _listeners[system] ??= [];
    // Its own entry, so one that listens twice is heard, and gone, twice.
    void heard() => listener();
    listeners.add(heard);
    return () {
      listeners.remove(heard);
      _forgetReach(system);
    };
  }

  /// Forgets what [system]'s readings have tried, unless somebody listens to it:
  /// the next page that asks has it tried again.
  void _forgetReach(ExtensionSystem system) {
    if (_listeners[system]?.isEmpty ?? true) _reaches.remove(system);
  }

  /// Notes that [system]'s passes changed, and tells who listens.
  void _changed(ExtensionSystem system) {
    if (_changes.isEmpty) scheduleMicrotask(_tell);
    _changes.add(system);
  }

  void _tell() {
    final changed = _changes.toList();
    _changes.clear();
    for (final system in changed) {
      final listeners = _listeners[system];
      if (listeners == null) continue;
      for (final listener in listeners.toList()) {
        // One that another has taken away meanwhile isn't called.
        if (!listeners.contains(listener)) continue;
        try {
          listener();
        } on Object {
          // The listener's own trouble.
        }
      }
    }
  }

  /// Why no pass of [system] is run at all, or null.
  CatalogSystemReport? _refusal(ExtensionSystem system) => _skipExtensions
      ? CatalogSystemReport(system: system, skipped: CatalogSkip.safeStart)
      : _closed
      ? CatalogSystemReport(system: system, stopped: true)
      : null;

  /// Whether [system]'s [cadence] is over: no whole pass of it has completed
  /// less than that ago.
  bool _isDue(ExtensionSystem system) {
    final since = _sinceCompleted[system];
    return since == null || since.elapsed >= cadence;
  }

  /// Runs what was asked for, one after another, checks before readings, until
  /// nothing is left. Only one of these runs.
  Future<void> _run() async {
    if (_current != null) return;
    for (;;) {
      final job = _checks.firstOrNull ?? _readings.firstOrNull;
      if (job == null) return;
      _current = job;
      try {
        await (job.reach == null ? _check(job) : _read(job));
      } on Object catch (error) {
        // No catalog's throw, which [_askOf] reports: a catalog that isn't
        // there, say. Left in its list, the job would keep its turn for good,
        // and every later pass of its system would join it.
        _checks.remove(job);
        _endReading(job);
        job.end(_failed(job.system, error));
        if (job.isTold) _changed(job.system);
      } finally {
        _current = null;
      }
    }
  }

  Future<void> _check(_Job job) async {
    await _background?.ended.future;
    if (job.givesWay && !_closed) {
      // A person's came before it had begun.
      job.givesWay = false;
      return;
    }
    final only = job.only;
    CatalogSystemReport report;
    do {
      final last = await _checkOnce(job);
      report = switch (job.before) {
        final before? => _joined(before, last),
        null => last,
      };
      job.before = report;
      if (job.givesWay && !_closed && (job.startsAgain || report.stopped)) {
        // It has its next turn once the person's check is done.
        job.wait();
        _changed(job.system);
        return;
      }
    } while (job.startsAgain);
    _checks.remove(job);
    _ended(job, report);
    _note(
      only == null
          ? 'a check of ${job.system.name}'
          : 'a check of one repository of ${job.system.name}',
      [report],
    );
    if (only == null && !report.stopped) {
      // It has read every list there was.
      for (final reading in _readings.toList()) {
        if (reading.system != job.system) continue;
        _endReading(reading);
        reading.end(report);
      }
    }
    job.end(report);
  }

  /// One run of the check [job], as who asks for it now has it.
  Future<CatalogSystemReport> _checkOnce(_Job job) async {
    final scope = CallScope();
    job.begin(scope);
    _changed(job.system);
    if (_closed) return CatalogSystemReport(system: job.system, stopped: true);
    final isPersons = job.kind == ExtensionPassKind.check;
    return _askOf(
      _catalogOf(job.system),
      CatalogPass(
        scope: scope,
        priority: isPersons ? CallPriority.onScreen : CallPriority.background,
        beforeStep: () async => !scope.isCancelled,
        retryFailed: isPersons,
        reach: switch (job.only) {
          final only? => CatalogReachOne(only),
          null => const CatalogReachAll(),
        },
        onStep: (step) => _stepped(job, step),
      ),
    );
  }

  /// [last], the report of a check that was started again, with what its run
  /// [before] had brought. What that had looked at was looked at again.
  static CatalogSystemReport _joined(
    CatalogSystemReport before,
    CatalogSystemReport last,
  ) {
    Map<String, List<String>> both(
      Map<String, List<String>> one,
      Map<String, List<String>> other,
    ) => {
      ...one,
      for (final MapEntry(:key, :value) in other.entries)
        key: [...?one[key], ...value],
    };
    return CatalogSystemReport(
      system: last.system,
      updated: [...before.updated, ...last.updated],
      addedRepositories: both(before.addedRepositories, last.addedRepositories),
      newPlugins: both(before.newPlugins, last.newPlugins),
      changes: _joinedChanges(before.changes, last.changes),
      failures: last.failures,
      checked: last.checked,
      unreached: last.unreached,
      skipped: last.skipped,
      stopped: last.stopped,
    );
  }

  /// [last] behind [before], as one entry for each repository.
  static List<CatalogListChange> _joinedChanges(
    List<CatalogListChange> before,
    List<CatalogListChange> last,
  ) {
    final byUrl = {for (final change in before) change.url: change};
    for (final change in last) {
      byUrl.update(
        change.url,
        (earlier) => earlier.followedBy(change),
        ifAbsent: () => change,
      );
    }
    return [
      for (final change in byUrl.values)
        if (!change.isEmpty) change,
    ];
  }

  Future<void> _read(_Job job) async {
    final scope = CallScope();
    final asked = job.askedAgain;
    job.begin(scope);
    if (job.isTold) _changed(job.system);
    final report = await _askOf(
      _catalogOf(job.system),
      CatalogPass(
        scope: scope,
        priority: CallPriority.background,
        // There is a list to fetch: now the background pass gives way.
        beforeStep: () async {
          if (_background case final background?) {
            background.scope.cancel();
            await background.ended.future;
          }
          return !scope.isCancelled;
        },
        reach: job.reach!,
        onStep: (step) => _stepped(job, step),
      ),
    );
    job
      ..wait()
      ..add(report);
    // It gave way, or was asked for more as it ended: it goes on, when its
    // turn comes.
    final goesOn =
        !_closed &&
        (report.stopped ? scope.isCancelled : job.askedAgain != asked);
    if (!goesOn) {
      _endReading(job);
      final whole = job.whole(stopped: report.stopped, skipped: report.skipped);
      if (whole.checked > 0 || whole.failures.isNotEmpty) {
        _note("a reading of ${job.system.name}'s lists", [whole]);
      }
      job.end(whole);
    }
    if (job.isTold) _changed(job.system);
  }

  /// Takes the reading [job], which is over, out of the line.
  void _endReading(_Job job) {
    if (_readings.remove(job)) _forgetReach(job.system);
  }

  /// Notes how [job], a check or the background pass's part, ended: [report],
  /// and, when it covered its whole system, the start of a new [cadence]. One
  /// that was stopped, or skipped since its system is off, looked at nothing:
  /// what is known stays as it was, and a system that is switched on again is
  /// due.
  void _ended(_Job job, CatalogSystemReport report) {
    final system = job.system;
    _changed(system);
    _noteChanges(system, [
      for (final change in report.changes)
        if (!job.gone.contains(change.url)) change,
    ]);
    if (report.stopped || report.skipped != null) return;
    _last[system] = ExtensionPassResult(
      kind: job.kind,
      only: job.only,
      report: report,
      at: clock.now(),
    );
    if (job.only == null) {
      (_sinceCompleted[system] ??= _newStopwatch())
        ..reset()
        ..start();
    }
  }

  /// [step] of [job]'s pass was told.
  void _stepped(_Job job, CatalogStep step) {
    if (job.take(step) && job.isTold) _changed(job.system);
  }

  ExtensionCatalog _catalogOf(ExtensionSystem system) =>
      _catalogs.firstWhere((catalog) => catalog.system == system);

  /// What [catalog]'s update reports of [pass]; when it throws, the system's
  /// failure, named by the error's type alone; when it is cancelled, a stop.
  Future<CatalogSystemReport> _askOf(
    ExtensionCatalog catalog,
    CatalogPass pass,
  ) async {
    final system = catalog.system;
    try {
      return await catalog.update(pass);
    } on ExtensionCancelled {
      return CatalogSystemReport(system: system, stopped: true);
    } on Object catch (error) {
      return _failed(system, error);
    }
  }

  /// What is reported of a pass of [system] that threw [error]: the system's
  /// failure, named by the error's type alone.
  CatalogSystemReport _failed(ExtensionSystem system, Object error) {
    final failure = error is CatalogUnexpected
        ? error
        : CatalogUnexpected(system: system, subject: system.name, cause: error);
    // The message of an unexpected failure is its cause's type alone.
    _say(
      'Extension updates: ${system.name} failed (${failure.message})',
      warning: true,
    );
    return CatalogSystemReport(system: system, failures: [failure]);
  }

  /// Whether the background pass goes on to its next step (see
  /// [runInBackground]).
  Future<bool> _beforeStep(IdleContext context, IdleScopeBridge bridge) async {
    final scope = bridge.scope;
    if (scope.isCancelled || context.isCancelled) return false;
    // The bridge sleeps while the pass waits for idle: no call is in flight,
    // the run limit is stopped, and a cancel of the run ends the wait.
    bridge.pause();
    try {
      await Future.any<void>([context.yieldNow(), scope.whenCancelled]);
    } finally {
      bridge.resume();
    }
    return !scope.isCancelled && !context.isCancelled;
  }

  /// One line for [pass], which did [reports]: whether it completed or where it
  /// stopped, the systems skipped and why, and each failure by its system
  /// and kind.
  void _note(String pass, List<CatalogSystemReport> reports) {
    String? stoppedAt;
    final skipped = <String>[];
    final failed = <String>[];
    for (final system in reports) {
      final name = system.system.name;
      if (system.stopped) stoppedAt = name;
      if (system.skipped case final why?) skipped.add('$name (${why.name})');
      for (final failure in system.failures) {
        failed.add('$name (${failure.kind})');
      }
    }
    _say(
      [
        'Extension updates: $pass '
            '${stoppedAt == null ? 'completed' : 'stopped at $stoppedAt'}',
        if (skipped.isNotEmpty) 'skipped: ${skipped.join(', ')}',
        if (failed.isNotEmpty) 'failed: ${failed.join(', ')}',
      ].join('; '),
    );
  }

  /// Writes [line] to the log. A log that throws does no harm: who waits for a
  /// pass is answered, and the next one has its turn.
  void _say(String line, {bool warning = false}) {
    try {
      _log?.call(line, warning: warning);
    } on Object {
      // The log's own trouble.
    }
  }
}

/// One system's pass, from when it is asked for until its end.
final class _Job {
  _Job(this.system, this.kind, {this.only, this.reach});

  final ExtensionSystem system;

  /// Who it is for. A check that nobody asked for is the app's own
  /// ([ExtensionPassKind.background]) until a person does.
  ExtensionPassKind kind;

  /// The one repository a check is about; null for all of them.
  String? only;

  /// What a reading has still to read; null for anything else.
  final CatalogReachUnread? reach;

  /// How many times a reading was asked for a list by name.
  int askedAgain = 0;

  /// The addresses of the repositories that were removed while it ran.
  final Set<String> gone = {};

  /// The scope of its calls while it runs.
  CallScope? _scope;
  int _checked = 0;
  int _total = 0;
  final Map<ExtensionId, CatalogItemStep> _items = {};

  /// What a reading did in its turns, up to the last.
  final List<CatalogError> _failures = [];
  int _checks = 0;
  int _unreached = 0;

  final Completer<CatalogSystemReport> _done = Completer();

  /// How it ends.
  Future<CatalogSystemReport> get report => _done.future;

  bool get running => _scope != null;

  /// Whether what runs is given up to run once more: a person asked for it
  /// meanwhile.
  bool startsAgain = false;

  /// Whether what runs is given up to run once more behind a person's check of
  /// another system.
  bool givesWay = false;

  /// What a check had brought in its runs until now.
  CatalogSystemReport? before;

  /// A person asks for this check, which was the app's own.
  void becomePersons() {
    kind = ExtensionPassKind.check;
    if (!running) return;
    startsAgain = true;
    stop();
  }

  /// A person waits for another check: this one, which runs, is the app's own.
  void giveWay() {
    givesWay = true;
    stop();
  }

  /// Whether who listens is told of it: a reading that has found nothing to
  /// fetch is nobody's matter.
  bool get isTold => reach == null || _hasLists;
  bool _hasLists = false;

  /// Its turn has come: its calls run under [scope].
  void begin(CallScope scope) {
    _scope = scope;
    startsAgain = givesWay = false;
    _checked = _total = 0;
    _forgetUnderWay();
  }

  /// Its turn is over, and it waits for another. Nothing is under way for it
  /// meanwhile, however long that takes.
  void wait() {
    _scope = null;
    _forgetUnderWay();
  }

  /// What a run was at as it was given up is begun anew, or was done unheard.
  void _forgetUnderWay() =>
      _items.removeWhere((_, step) => step.state == CatalogItemState.updating);

  /// Cancels its calls, if it runs.
  void stop() => _scope?.cancel();

  void end(CatalogSystemReport report) {
    if (!_done.isCompleted) _done.complete(report);
  }

  /// Takes what its pass told; false when that changes nothing.
  bool take(CatalogStep step) {
    if (_scope?.isCancelled ?? true) return false;
    switch (step) {
      case CatalogChecked(:final checked, :final total):
        _checked = checked;
        _total = total;
        if (total > 0) _hasLists = true;
      case CatalogItemStep(:final id, state: CatalogItemState.dropped):
        return _items.remove(id) != null;
      case CatalogItemStep(:final id):
        _items[id] = step;
    }
    return true;
  }

  /// Adds what one turn of a reading did.
  void add(CatalogSystemReport report) {
    _failures.addAll(report.failures);
    _checks += report.checked;
    _unreached += report.unreached;
  }

  /// What all turns of a reading did.
  CatalogSystemReport whole({
    required bool stopped,
    required CatalogSkip? skipped,
  }) => CatalogSystemReport(
    system: system,
    failures: List.unmodifiable(_failures),
    checked: _checks,
    unreached: _unreached,
    stopped: stopped,
    skipped: skipped,
  );

  /// It as a page sees it.
  ExtensionPassRun get run => ExtensionPassRun(
    kind: kind,
    only: only,
    waiting: !running,
    checked: _checked,
    total: _total,
    items: UnmodifiableListView([..._items.values]),
  );
}

/// A background run while it goes: the scope its calls share, the system it is
/// at, and its end.
final class _BackgroundRun {
  _BackgroundRun(this.scope);

  final CallScope scope;
  _Job? job;

  /// Completed once the run has ended.
  final Completer<void> ended = Completer<void>();
}

/// The passes over the app's four catalogs ([extensionCatalogsProvider]),
/// kept alive and built once, so each system's day and the one pass at a time
/// hold for the container. Safe start's decision (`skipExtensions`) is read as
/// it is built. It is closed when the container goes, so a pass under way stops
/// at its next step instead of running on over the old container's catalogs.
@Riverpod(keepAlive: true)
ExtensionUpdates extensionUpdates(Ref ref) {
  final updates = ExtensionUpdates(
    catalogs: ref.watch(extensionCatalogsProvider),
    skipExtensions: ref.read(safeStartDecisionProvider).skipExtensions,
    log: ref.read(extensionLogProvider),
  );
  ref.onDispose(updates.close);
  return updates;
}

/// What runs, or waits, for a system, and how its last check ended (plan 6C-3,
/// R6 and R14): what a hub's button and its lines say. Leaving the page ends
/// nothing: [extensionUpdatesProvider] keeps it, and the page opened again
/// finds it here.
@riverpod
class ExtensionPass extends _$ExtensionPass {
  @override
  ExtensionPassState build(ExtensionSystem system) {
    final updates = ref.watch(extensionUpdatesProvider);
    ref.onDispose(
      updates.listen(system, () => state = updates.stateOf(system)),
    );
    return updates.stateOf(system);
  }
}
