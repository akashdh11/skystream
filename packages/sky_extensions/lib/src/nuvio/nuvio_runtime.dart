/// The Nuvio runtime (plan 2E-6): the repositories and switches, each
/// scraper's runs on the pool, the streams fan-out, the result cache,
/// settings, and the TMDB lookup.
///
/// - **The registry** (Ruling 2E-10) holds the repositories as the join hands
///   them over ([NuvioRuntime.setRepositories]), in their positions' order,
///   with the person's choices and the global switch. Registering fetches
///   nothing. The scrapers it runs are [pickNuvioScrapers]'s, the one pick,
///   which the catalog's pass shares to find case clashes (Ruling 2H-16).
///   Each hand-over fires [NuvioRuntime.registryChanged] (Ruling 2J-4).
/// - **A run** (Rulings 2E-1, 2E-3, 2E-8, 2E-9, 2E-50, 2E-60, 2E-64 and
///   2H-16) holds its code file, makes it present, then, for a stream run,
///   takes a place at the runtime's one gate, which lets one run of a scraper
///   through at a time; it reads its code and lets its file go, opens a fresh
///   `nuvio` slot with the run's snapshot, loads the scraper's wrapper, makes
///   one call on the scheduler's `js` lane, and closes its slot, however it
///   ends. A settings run, on-screen work, passes the gate by, marking its
///   scraper busy there while it runs. A file whose load fails is fetched
///   again, once per scraper and version. A run that answers links, or none,
///   takes the scraper's `load` failure away.
/// - **A test** (6G-R2, [NuvioRuntime.test]) is a stream run of any scraper this
///   device can run, past the switch and the cache, which leaves nothing
///   behind.
/// - **The fan-out** (`nuvio_streams.dart`) runs every active scraper for a
///   title, with progress, from the result cache when it can (Ruling 2E-12).
/// - **Settings** are the `NuvioSettingsVault`'s, which keeps their passwords
///   encrypted, and belong to the scraper's repository: another one that lists
///   the same id gets none of them, but for what those that were there before
///   share of v2's (6G-R18). A scraper whose password can't be read isn't run
///   ([ExtensionPasswordUnread]).
///
/// **Secrets** (Review Focus 5). The TMDB key and a scraper's settings, which
/// can hold a debrid key, reach the scraper's run only, through its slot's
/// snapshot. No log line, failure message, cache key or check source holds
/// them: a failure's text, the scraper's own words included, is read in its
/// first 64 KiB, where every one of them is replaced (`NuvioSecrets`, the
/// scrub the worker's console uses) before it is redacted and cut
/// ([nuvioFailureText]), in an isolate of its own when it is long; a cache
/// key holds the settings' hash; and the check source is the scraper's
/// label.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate' show Isolate;

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        MemoryPressureLevel,
        RamClass,
        redactAndCut;
import 'package:sky_data/sky_data.dart' show NuvioSettingsRow, isDataStoreFull;

import '../js/js_pool.dart';
import '../js/ports.dart';
import '../js/protocol.dart' show JsSlotKind;
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../runtime/extension_runtime.dart';
import '../runtime/extension_worker.dart';
import '../runtime/registry_changes.dart';
import '../runtime/registry_start.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lane_gate.dart';
import '../scheduler/lanes.dart';
import 'nuvio_cache.dart';
import 'nuvio_code_store.dart';
import 'nuvio_limits.dart';
import 'nuvio_models.dart';
import 'nuvio_results.dart';
import 'nuvio_secrets.dart';
import 'nuvio_settings_vault.dart';
import 'nuvio_standing.dart';
import 'nuvio_streams.dart';
import 'nuvio_wrapper.dart';

/// One repository the runtime runs scrapers from: a `nuvio` repository row
/// of 2C's, as the join reads it.
@immutable
final class NuvioRepository {
  const NuvioRepository({
    required this.manifestUrl,
    this.manifest,
    this.position = 0,
  });

  /// The repository's address as its row stores it: its scrapers' ids hash
  /// it as it is.
  final String manifestUrl;

  /// Its manifest, read from the row's listing; null when it has none yet,
  /// and then it lists no scraper.
  final NuvioManifest? manifest;

  /// Its place among the repositories: the lower first.
  final int position;
}

/// The scrapers of [repositories] a fan-out runs on [platform], with the
/// person's [choices]: Nuvio's one pick, which the runtime's
/// `activeScrapers` is and the catalog's pass reports clashes by.
///
/// 1. **The pick** (Rulings 2E-10 and 2E-23): the repositories in their
///    positions' order, the lower first (two at one position in the order
///    given), each manifest's entries in its order; per id, the first entry
///    this platform supports (`isSupportedOn`) that is switched on, its
///    choice's say, else its manifest's.
/// 2. **The clash** (Ruling 2H-16): a picked entry whose code file name
///    ([nuvioScraperFileName], the code store's own) differs from an earlier
///    picked entry's of its manifest, but equals it ignoring case
///    ([nuvioCaselessName], the fold the store's prune uses), goes to
///    [clashes], not [active]: on a disk that ignores case the two would
///    share one file. It is so on every platform: files move between disks,
///    and a clash is an authoring error. Entries of one id and version share
///    one file, and are no clash: the pick takes one of them. [beside] holds,
///    for each of [clashes] by its id, the entry that came first.
({
  List<NuvioScraper> active,
  List<NuvioScraper> clashes,
  Map<ExtensionId, NuvioScraper> beside,
})
pickNuvioScrapers(
  List<NuvioRepository> repositories,
  Map<ExtensionId, bool> choices, {
  required String platform,
}) {
  final taken = <ExtensionId>{};
  final active = <NuvioScraper>[];
  final clashes = <NuvioScraper>[];
  final beside = <ExtensionId, NuvioScraper>{};
  for (final repository in _inOrder(repositories)) {
    // This manifest's picked entries, by their file names' spelling in lower
    // case, and those names.
    final firsts = <String, (String, NuvioScraper)>{};
    for (final scraper
        in repository.manifest?.scrapers ?? const <NuvioScraper>[]) {
      if (!scraper.isSupportedOn(platform) ||
          !(choices[scraper.id] ?? scraper.manifestEnabled) ||
          !taken.add(scraper.id)) {
        continue;
      }
      final name = nuvioScraperFileName(scraper);
      final (first, holder) = firsts.putIfAbsent(
        nuvioCaselessName(name),
        () => (name, scraper),
      );
      if (first == name) {
        active.add(scraper);
      } else {
        clashes.add(scraper);
        beside[scraper.id] = holder;
      }
    }
  }
  return (
    active: List.unmodifiable(active),
    clashes: List.unmodifiable(clashes),
    beside: Map.unmodifiable(beside),
  );
}

/// [repositories] in their positions' order, the lower first, two at one
/// position in the order given.
List<NuvioRepository> _inOrder(List<NuvioRepository> repositories) {
  final ordered = [...repositories.indexed]
    ..sort((a, b) {
      final byPosition = a.$2.position.compareTo(b.$2.position);
      return byPosition != 0 ? byPosition : a.$1.compareTo(b.$1);
    });
  return [for (final (_, repository) in ordered) repository];
}

/// The Nuvio scrapers the app runs: an [ExtensionRuntime] over the pool's
/// `nuvio` slots and the scheduler's `js` lane.
final class NuvioRuntime
    with RegistryStart
    implements ExtensionRuntime, RegistryChanges {
  /// A runtime whose runs open slots on [pool] and call on [scheduler]'s
  /// `js` lane, whose code comes from [code], and whose TMDB lookups go
  /// through [http] on the `http` lane. [vault] keeps the settings.
  ///
  /// - [tmdbKey] gives the key a run and a lookup use, read each time:
  ///   `PrefKeys.nuvioTmdbApiKey`, else the app's (Ruling 2E-10).
  /// - [platform] is the name a scraper's platforms are matched against
  ///   (`android`, `ios`, `macos`, `windows`, `linux`).
  /// - [ramClass] sizes a run's HTML budget (Ruling 2E-28) and the result
  ///   cache's byte budget ([nuvioResultCacheBytes]).
  /// - [log] takes the runtime's warnings, by label or host.
  /// - [clock] is what the result cache's time is read from.
  /// - [runBudget] is a stream run's own time, 60 s (Ruling 2E-3), and
  ///   [maxCheckWait] the most of a run's time a check may hold, 2 minutes:
  ///   tests scale them down, since a real pool can't run in fake time.
  NuvioRuntime({
    required this._pool,
    required this._scheduler,
    required this._http,
    required this._vault,
    required this._code,
    required this._tmdbKey,
    required this._platform,
    required this._ramClass,
    this._log,
    Clock? clock,
    @visibleForTesting this.runBudget = const Duration(seconds: 60),
    @visibleForTesting this.maxCheckWait = const Duration(minutes: 2),
  }) : _cache = NuvioResultCache(
         maxBytes: nuvioResultCacheBytes(_ramClass),
         clock: clock,
       );

  final JsPool _pool;
  final ExtensionScheduler _scheduler;
  final ExtensionHttp _http;
  final NuvioSettingsVault _vault;
  final NuvioCodeStore _code;
  final String Function() _tmdbKey;
  final String _platform;
  final RamClass _ramClass;
  final ExtensionLog? _log;

  /// A stream run's own time, on its worker's deadline: 60 s, v2's
  /// (Ruling 2E-3). Time a check holds the run's clock is not counted.
  final Duration runBudget;

  /// The most of a run's time a check may hold its clock: 2 minutes, v2's.
  /// It goes to the run's slot ([NuvioRuntime] snapshot's `maxCheckWaitMs`)
  /// and into every call's backstop.
  final Duration maxCheckWait;

  final NuvioResultCache _cache;
  final _memo = NuvioIdMemo();

  /// The one gate every stream run goes through, of every fan-out
  /// (Ruling 2E-8): at most `max(1, js limit - 1)` of them hold a slot, and
  /// at most one of a scraper (Ruling 2E-64), since the pool runs one call of
  /// a scraper's namespace at a time. A waiting run holds nothing. A settings
  /// run, on-screen work, the reserve the gate keeps room for, passes it by
  /// (Ruling 2E-60), and holds its scraper there while it runs, so that no
  /// stream run of the scraper is let through meanwhile.
  late final LaneGate _gate = LaneGate(
    _scheduler,
    ExtensionLane.js,
    onePerOwner: true,
  );

  late final NuvioStreamResolver _resolver = NuvioStreamResolver(
    activeScrapers: () => _active,
    resolveId: _resolveId,
    settingsOf: _settingsForRun,
    run: _streamRun,
    cache: _cache,
    isClosed: () => _closed,
    live: _live,
  );

  /// Null until the first [setRepositories].
  List<NuvioRepository>? _repositories;
  List<NuvioScraper> _scrapers = const [];
  List<NuvioScraper> _active = const [];

  /// Where each scraper stands ([standingOf]), made when it is first asked for
  /// after a hand-over.
  Map<ExtensionId, NuvioStanding>? _standings;

  /// Null until the first [setChoices].
  Map<ExtensionId, bool>? _choices;
  bool _enabled = true;
  bool _closed = false;

  /// What [registryChanged] gives.
  final _changes = StreamController<void>.broadcast();

  /// The scrapers whose saved password can't be read any more
  /// ([withoutPassword]), and what tells of a change of them.
  final _withoutPassword = <ExtensionId>{};
  final _passwordChanges = StreamController<void>.broadcast();

  /// The scrapers and versions whose code file was fetched again, after a
  /// load of it failed: each once per runtime, never kept across launches
  /// (Ruling 2H-16).
  final _refetched = <(ExtensionId, String)>{};

  /// What [close] cancels: each fan-out's scope and each run's.
  final _live = <CallScope>{};

  /// The slots open now, which [close] closes.
  final _open = <JsSlotRef>{};

  /// A settings run's own time (v2's `settingsLayout`).
  static const _settingsBudget = Duration(seconds: 20);

  /// The titles a [test] asks for, by their TMDB ids: v2's film (The Matrix),
  /// and for a scraper without films a show whose first episode there is (Game
  /// of Thrones). v2 asked for a show under the film's id.
  static const _testFilm = '603';
  static const _testShow = '1399';

  /// What every call's backstop adds to its budget and the check wait: v2's
  /// backstop (facts-v2 §2.6), so 60 + 120 + 15 = 195 s (Ruling 2E-3).
  static const _backstop = Duration(seconds: 15);

  /// The TMDB lookup's host, address and time (v2's `nuvio_tmdb.dart`).
  static const _tmdbHost = 'api.themoviedb.org';
  static const _lookupTimeout = Duration(seconds: 15);

  /// The most of a `/find` answer read: a few kilobytes in practice.
  static const _lookupMaxBytes = 256 * 1024;

  /// What the lookup's calls are made for: its label is its host.
  static const _tmdb = ExtensionId(ExtensionSystem.nuvio, 'https://$_tmdbHost');

  @override
  String get name => 'nuvio';

  // -- The registry -----------------------------------------------------------

  /// Registers [repositories], in their positions' order, the lower first
  /// (two at one position in the order given). Nothing is fetched.
  void setRepositories(List<NuvioRepository> repositories) {
    _repositories = List.unmodifiable(repositories);
    _scrapers = List.unmodifiable([
      for (final repository in _inOrder(repositories))
        ...?repository.manifest?.scrapers,
    ]);
    _refresh();
  }

  /// The person's choices (Ruling 2E-10): a scraper whose row says false is
  /// off and one whose row says true is on, whatever its manifest says; with
  /// no row, its manifest decides. One that is on and refused has its `load`
  /// row again, which the switch took ([JsPool.keepRefusal]).
  void setChoices(Map<ExtensionId, bool> choices) {
    _choices = Map.unmodifiable(choices);
    _refresh();
    if (_closed) return;
    for (final MapEntry(key: scraper, value: on) in choices.entries) {
      if (on) unawaited(_pool.keepRefusal(scraper));
    }
  }

  /// The global switch, `PrefKeys.nuvioEnabled`: off, no scraper is active.
  void setEnabled(bool enabled) {
    _enabled = enabled;
    _refresh();
  }

  /// Registers what [previous] holds, the runtime this one is built in the
  /// place of (start-up's hand-on), closed as it is: its repositories and the
  /// person's choices, each only if it was told them.
  void takeOverFrom(NuvioRuntime previous) {
    if (previous._repositories case final repositories?) {
      setRepositories(repositories);
    }
    if (previous._choices case final choices?) setChoices(choices);
    _withoutPassword.addAll(previous._withoutPassword);
    _forgetUnlisted();
  }

  /// The repositories registered ([setRepositories]), as they were given.
  List<NuvioRepository> get repositories => _repositories ?? const [];

  /// The person's choices registered ([setChoices]).
  Map<ExtensionId, bool> get choices => _choices ?? const {};

  /// Every scraper of every repository, in the repositories' order and each
  /// manifest's, entries that share an id included.
  List<NuvioScraper> get scrapers => _scrapers;

  /// The scrapers a fan-out runs, in [scrapers]' order: none when switched
  /// off; otherwise [pickNuvioScrapers]' active ones: per id, the first
  /// entry this platform supports (`isSupportedOn`, v2's rule) that is
  /// switched on (v2's three states, facts-v2 §5.3), so a manifest may list
  /// an id once per platform (Ruling 2E-23), less the ones whose file name
  /// clashes with another's ignoring case (Ruling 2H-16).
  List<NuvioScraper> get activeScrapers => _active;

  /// Whether each scraper has settings of its own, as its manifest says: of
  /// entries that share an id, the one a run takes. No script is asked.
  Map<ExtensionId, bool> get haveSettings {
    final have = {for (final one in _active) one.id: one.hasSettings};
    for (final one in _scrapers) {
      if (one.isSupportedOn(_platform)) {
        have.putIfAbsent(one.id, () => one.hasSettings);
      }
    }
    for (final one in _scrapers) {
      have.putIfAbsent(one.id, () => one.hasSettings);
    }
    return have;
  }

  /// Where [scraper] stands: on, off, not for this platform, or left out beside
  /// another; null when it isn't registered. It is so while Nuvio is off too,
  /// and while the runtime is closed.
  NuvioStanding? standingOf(ExtensionId scraper) =>
      (_standings ??= _standingsNow())[scraper];

  Map<ExtensionId, NuvioStanding> _standingsNow() {
    final pick = pickNuvioScrapers(repositories, choices, platform: _platform);
    final standings = <ExtensionId, NuvioStanding>{
      for (final scraper in pick.active) scraper.id: const NuvioStandsOn(),
      for (final MapEntry(key: id, value: first) in pick.beside.entries)
        id: NuvioLeftOut(first),
    };
    // One entry of an id that runs here is enough for it to be off, not away.
    for (final scraper in _scrapers) {
      if (scraper.isSupportedOn(_platform)) {
        standings.putIfAbsent(scraper.id, () => const NuvioStandsOff());
      }
    }
    for (final scraper in _scrapers) {
      standings.putIfAbsent(scraper.id, () => const NuvioNotHere());
    }
    return standings;
  }

  /// Fires after each [setRepositories], [setChoices] and [setEnabled]
  /// (Ruling 2J-4), one that leaves the registry as it was included:
  /// [activeScrapers] holds what it registered. A broadcast stream, which
  /// ends at [close].
  @override
  Stream<void> get registryChanged => _changes.stream;

  /// Picks [activeScrapers] anew after a hand-over, and fires
  /// [registryChanged]: not once the runtime is closed, which still takes
  /// what it is handed. The registry is ready ([isRegistryReady]) with the
  /// repositories and the choices: with the first alone, a scraper the person
  /// switched off would count as on.
  void _refresh() {
    _standings = null;
    _forgetUnlisted();
    _active = _enabled
        ? pickNuvioScrapers(repositories, choices, platform: _platform).active
        : const [];
    if (_repositories != null && _choices != null) registryIsReady();
    if (!_closed) _changes.add(null);
  }

  // -- Streams ----------------------------------------------------------------

  /// The links to [request]'s title from every active scraper that answers
  /// its type, narrowed to [only] when it is given, as snapshots
  /// ([NuvioStreamResolver.streams]). Each scraper's answer is kept in the
  /// result cache, which [fresh] skips (after a check one met is cleared,
  /// say). A person waits on the runs unless [priority] is background.
  ///
  /// A cancel of [scope], or of the subscription, closes the running slots
  /// and starts no queued run. Once the runtime is closed, the stream closes
  /// with no event.
  Stream<NuvioStreamsProgress> streams(
    NuvioStreamRequest request, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
    Set<ExtensionId>? only,
    bool fresh = false,
  }) => _resolver.streams(
    request,
    scope: scope,
    priority: priority,
    only: only,
    fresh: fresh,
  );

  /// A stream run of [scraper] for the fan-out: `run` with [args], in
  /// [runBudget].
  Future<NuvioRunAnswer> _streamRun(
    NuvioScraper scraper, {
    required List<Object?> args,
    required Map<String, Object?>? settings,
    required CallPriority priority,
    required CallScope scope,
    void Function()? onStart,
  }) => _runOnce(
    scraper,
    export: 'run',
    args: args,
    settings: settings,
    streamRun: true,
    priority: priority,
    scope: scope,
    budget: runBudget,
    onStart: onStart,
  );

  // -- A test -----------------------------------------------------------------

  /// Runs [scraper] once, also one that is off, for one title, and says what it
  /// gave (6G-R2): a film, or the first episode of a show for a scraper without
  /// films. It is a stream run like any other ([_runOnce]), with a person
  /// waiting on it, so a site check may show; but it is never answered from the
  /// result cache, and leaves nothing behind: nothing registered, no answer
  /// kept, and no `load` row when it fails. One that works takes the row of an
  /// earlier failure away, as every run does.
  ///
  /// It doesn't run, and says [NuvioTestOff], while Nuvio is off or not started;
  /// for a scraper that isn't registered or isn't for this platform; and for one
  /// whose code file another's may stand for ([_codeClashOf]). A scraper whose
  /// password can't be read doesn't run either, and has failed.
  ///
  /// A cancel of [scope], or the runtime's close, ends it at once, as
  /// [ExtensionCancelled]; nothing else is thrown.
  Future<NuvioTestResult> test(
    ExtensionId scraper, {
    required CallScope scope,
  }) {
    if (scope.isCancelled) return Future.error(ExtensionCancelled(scraper));
    if (_closed || !_enabled) return Future.value(const NuvioTestOff());
    final entry = _entryOf(scraper);
    if (entry == null || !entry.isSupportedOn(_platform)) {
      return Future.value(const NuvioTestOff());
    }
    if (_codeClashOf(entry) case final other?) {
      return Future.value(NuvioTestOff(beside: other));
    }
    return Future.any([
      _test(entry, scope),
      // Whatever it waits for: the keychain, say, which no cancel reaches.
      scope.whenCancelled.then((_) => throw ExtensionCancelled(scraper)),
    ]);
  }

  Future<NuvioTestResult> _test(NuvioScraper scraper, CallScope scope) async {
    final film = scraper.supportsType('movie');
    try {
      final settings = scraper.hasSettings
          ? await _settingsForRun(scraper, anew: true)
          : null;
      final answer = await _runOnce(
        scraper,
        export: 'run',
        args: film ? const [_testFilm, 'movie', null, null] : _testEpisode,
        settings: settings,
        streamRun: true,
        priority: CallPriority.onScreen,
        scope: scope,
        budget: runBudget,
        isTest: true,
      );
      return switch (answer) {
        NuvioStreamsAnswer(:final streams) => nuvioTestResultOf(streams),
        _ => const NuvioTestNone(),
      };
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure catch (failure) {
      return NuvioTestFailed(failure);
    } on Object catch (error) {
      return NuvioTestFailed(
        ExtensionFailed(
          scraper.id,
          'the run failed (${error.runtimeType})',
          isOurs: true,
        ),
      );
    }
  }

  static const _testEpisode = <Object?>[_testShow, 'tv', 1, 1];

  /// The scraper whose code file a test of [scraper] could meet in the place of
  /// its own: another entry of its list for this platform, whose file name is
  /// the same but for the case. On a disk that ignores case the two share one
  /// file. A scraper a search runs has the file to itself, so it has none
  /// ([pickNuvioScrapers]).
  NuvioScraper? _codeClashOf(NuvioScraper scraper) {
    if (_active.contains(scraper)) return null;
    final name = nuvioScraperFileName(scraper);
    final caseless = nuvioCaselessName(name);
    for (final repository in repositories) {
      final entries = repository.manifest?.scrapers ?? const <NuvioScraper>[];
      if (!entries.contains(scraper)) continue;
      for (final other in entries) {
        if (!other.isSupportedOn(_platform)) continue;
        final file = nuvioScraperFileName(other);
        if (file != name && nuvioCaselessName(file) == caseless) return other;
      }
    }
    return null;
  }

  // -- Settings ---------------------------------------------------------------

  /// [scraper]'s settings form: its `onSettings()`, read in one run
  /// (v2's `settingsLayout`). The run is on screen, in 20 s, with nobody
  /// waiting on it and no check it may start (Ruling 2E-36). It passes the
  /// gate by: it is the on-screen work the gate keeps room for
  /// (Ruling 2E-60). While it runs it holds its scraper at the gate, so that
  /// no stream run of the scraper is let through meanwhile (Ruling 2E-64). A
  /// scraper with no form has an empty one.
  ///
  /// The form has to open for a password to be entered again, so one that can't
  /// be read is left out of the run's settings, and doesn't stop it. Where the
  /// script fails then, it is run once more with no settings at all.
  ///
  /// It fails as the scraper's run does, and [ExtensionFailed] for a scraper
  /// not registered. A cancel of [scope] ends it as [ExtensionCancelled].
  Future<List<NuvioSettingsField>> settingsLayout(
    ExtensionId scraper, {
    required CallScope scope,
  }) async {
    if (_closed) throw ExtensionCancelled(scraper);
    final entry = _entryOf(scraper);
    if (entry == null) {
      throw ExtensionFailed(
        scraper,
        'no such scraper is registered',
        isOurs: true,
      );
    }
    final saved = entry.hasSettings ? await _vault.open(entry.id) : null;
    Future<NuvioRunAnswer> run(Map<String, Object?>? settings) => _runOnce(
      entry,
      export: 'settings',
      args: const [],
      settings: settings,
      streamRun: false,
      priority: CallPriority.onScreen,
      scope: scope,
      budget: _settingsBudget,
    );
    NuvioRunAnswer answer;
    try {
      answer = await run(saved?.values);
    } on ExtensionFailed {
      // Maybe over the password that it wasn't given. Then only the form can
      // help, so it is asked for the one it has on its first day.
      if (saved == null ||
          saved.state == NuvioSettingsState.fine ||
          saved.values.isEmpty) {
        rethrow;
      }
      answer = await run(const {});
    }
    final layout = switch (answer) {
      NuvioLayoutAnswer(:final layout) => layout,
      // A form that is no list is no form (2E-3's parser), and `{streams}`
      // is none either.
      _ => const <NuvioSettingsField>[],
    };
    // What the form says is a password may lie in the clear still.
    if (entry.hasSettings) unawaited(_vault.mark(entry.id, layout));
    return layout;
  }

  /// What is saved for [scraper]'s settings, and whether its passwords can be
  /// read.
  Future<NuvioSavedSettings> settingsOf(ExtensionId scraper) async {
    if (_closed) throw ExtensionCancelled(scraper);
    final saved = await _vault.open(scraper, anew: true);
    _notePassword(scraper, saved.state);
    return saved;
  }

  /// Saves [values] as [scraper]'s settings, and drops the results kept for it,
  /// and for those that may share them. A saved password that neither [values] nor
  /// [remove] names stays (`NuvioSettingsVault.save`), but for one that can't be
  /// read any more and isn't among [form], the names on the form.
  ///
  /// It fails [ExtensionPasswordUnread], with nothing saved, while the key of
  /// the saved passwords can't be read and [values] hold a password. [anyway]
  /// saves then too, at the price of every other scraper's password, each of
  /// which is among [withoutPassword] then. Values that are no JSON fail
  /// [ExtensionFailed], and so do a write that fails and one for a repository that
  /// has been removed meanwhile; one that there is no room for fails as the store
  /// says it (`isDataStoreFull`).
  Future<void> saveSettings(
    ExtensionId scraper,
    Map<String, Object?> values, {
    Set<String> remove = const {},
    Set<String>? form,
    bool anyway = false,
  }) async {
    if (_closed) throw ExtensionCancelled(scraper);
    final NuvioSettingsRow? savedIn;
    try {
      savedIn = await _vault.save(
        scraper,
        values,
        remove: remove,
        form: form,
        anyway: anyway,
      );
    } on NuvioKeyUnreadable {
      throw ExtensionPasswordUnread(scraper, missing: false);
    } on JsonUnsupportedObjectError catch (error) {
      throw ExtensionFailed(
        scraper,
        'its settings are not JSON (${error.runtimeType})',
        isOurs: true,
      );
    } on Object catch (error) {
      // The new key may be made by now, which costs the others their passwords.
      if (anyway) await _lookAtPasswords(at: _withSettings);
      // It holds no value, and the form knows what helps then.
      if (isDataStoreFull(error)) rethrow;
      throw ExtensionFailed(
        scraper,
        'its settings could not be saved (${error.runtimeType})',
        isOurs: true,
      );
    }
    if (savedIn == null) {
      throw ExtensionFailed(
        scraper,
        'its repository has been removed',
        isOurs: true,
      );
    }
    _cache.dropScraper(scraper, isShared: savedIn.isShared);
    await _lookAtPasswords(at: anyway ? _withSettings : _withoutPassword);
  }

  /// The registered scrapers whose saved password can't be read any more, so
  /// that they don't run until it is entered again (6G-R1).
  ///
  /// It is what a run, a test or a form has found out, and what a save has
  /// settled since: nobody asks the secure store for it. One whose store only
  /// doesn't answer now isn't among them.
  Set<ExtensionId> get withoutPassword => Set.unmodifiable(_withoutPassword);

  /// Fires after each change of [withoutPassword]. A broadcast stream, which
  /// ends at [close].
  Stream<void> get withoutPasswordChanged => _passwordChanges.stream;

  /// Takes down how it stands with the password of [scraper].
  void _notePassword(ExtensionId scraper, NuvioSettingsState state) {
    final hasChanged = switch (state) {
      NuvioSettingsState.fine => _withoutPassword.remove(scraper),
      NuvioSettingsState.missing => _withoutPassword.add(scraper),
      // The store is asked again another time.
      NuvioSettingsState.unreadable => false,
    };
    if (hasChanged && !_closed) _passwordChanges.add(null);
  }

  /// The registered scrapers that say they have settings.
  Iterable<ExtensionId> get _withSettings => {
    for (final scraper in _scrapers)
      if (scraper.hasSettings) scraper.id,
  };

  /// Looks again at the passwords of the scrapers [at], after a save of one: those
  /// of [withoutPassword], or all, when it may have cost others theirs.
  Future<void> _lookAtPasswords({required Iterable<ExtensionId> at}) async {
    for (final scraper in [...at]) {
      if (_closed) return;
      final saved = await _vault.open(scraper);
      _notePassword(scraper, saved.state);
    }
  }

  /// Forgets those of [withoutPassword] that no repository lists any more.
  void _forgetUnlisted() {
    if (_withoutPassword.isEmpty) return;
    final listed = {for (final scraper in _scrapers) scraper.id};
    final before = _withoutPassword.length;
    _withoutPassword.retainAll(listed);
    if (_withoutPassword.length != before && !_closed) {
      _passwordChanges.add(null);
    }
  }

  /// The settings a stream run of [scraper] gets. It fails
  /// [ExtensionPasswordUnread] when a password among them can't be read: a run
  /// without it would end like one with a wrong password, or with no links.
  ///
  /// A person's test asks the secure store [anew], as each press does. A search
  /// takes a refusal of the last minutes for an answer.
  Future<Map<String, Object?>> _settingsForRun(
    NuvioScraper scraper, {
    bool anew = false,
  }) async {
    final saved = await _vault.open(scraper.id, anew: anew);
    _notePassword(scraper.id, saved.state);
    if (saved.state == NuvioSettingsState.fine) return saved.values;
    throw ExtensionPasswordUnread(
      scraper.id,
      missing: saved.state == NuvioSettingsState.missing,
    );
  }

  /// The entry of [scraper] a run of it runs: the active one, else the
  /// first this platform supports, else the first.
  NuvioScraper? _entryOf(ExtensionId scraper) {
    for (final entry in _active) {
      if (entry.id == scraper) return entry;
    }
    NuvioScraper? first;
    for (final entry in _scrapers) {
      if (entry.id != scraper) continue;
      if (entry.isSupportedOn(_platform)) return entry;
      first ??= entry;
    }
    return first;
  }

  // -- A run ------------------------------------------------------------------

  /// One run of [scraper] (Rulings 2E-1, 2E-8, 2E-9, 2E-50, 2E-60, 2E-64
  /// and 2H-16): [export] called with [args], in a fresh slot. Its order:
  ///
  /// 1. **The code.** The run holds the scraper's code file
  ///    (`NuvioCodeStore.hold`), so a prune leaves it until the run has read
  ///    it. The file is made present, fetched when the code store keeps
  ///    none, before the run holds a place, and not read: a slow code host
  ///    holds no place, and the runs waiting at the gate hold no code
  ///    (`NuvioCodeStore.fetchIfMissing`).
  /// 2. **The gate**, for a stream run: it waits for a place at the
  ///    runtime's gate, which lets one run of a scraper through at a time,
  ///    the most urgent first, then the first to come; a waiting run holds
  ///    no place. A settings run is on-screen work, the reserve the gate
  ///    keeps room for, and goes straight to the `js` lane, holding its
  ///    scraper at the gate while it runs, so that no stream run of it is let
  ///    through meanwhile. Then [onStart] is told.
  /// 3. **The slot:** the code read from its file, and the file let go of; a
  ///    `nuvio` slot for [scraper] with the run's snapshot ([_snapshotOf]),
  ///    and its wrapper loaded under its namespace.
  /// 4. **The call:** one on the scheduler's `js` lane at [priority], with
  ///    [budget] on the worker's deadline and `budget + maxCheckWait + 15 s`
  ///    for the scheduler, its answer read in the worker by
  ///    `parseNuvioRun`, which is told the scraper's name.
  /// 5. **The close:** the slot is closed however the run ends, then the
  ///    gate's place, or the hold, is given back. A run that ends sooner
  ///    gives back only what it took.
  ///
  /// **Out of memory** (Ruling 2E-81). When the load or the call fails
  /// [ExtensionOutOfMemory], the pool has raised the scraper's limit for the
  /// session. The run then goes again, alone and whole, in a fresh slot that
  /// opens at the raised limit: steps 3 to 5 again, with the same code and
  /// snapshot, a budget of its own and the same place at the gate, so
  /// [onStart] is told once. It goes on until a run answers or fails another
  /// way; [ExtensionTooLarge], at the safe maximum, ends it. Each run opens
  /// higher than the one before, so it ends.
  ///
  /// **A damaged file** (Ruling 2H-16). When the wrapper's load fails
  /// [ExtensionFailed], the file may be damaged: cut short, say. Once per
  /// scraper id and version in this runtime's life, it is fetched again
  /// (`NuvioCodeStore.refetch`), and the run goes again, whole, in a fresh
  /// slot, steps 3 to 5 with the new code. A load that fails again, or one
  /// whose file was fetched again already, fails the run as a load fails.
  ///
  /// A cancel of [scope], or the runtime's close, starts nothing further at
  /// any step: a fetch or a wait at the gate ends at once, an open slot is
  /// closed at once, which ends its load, its call and its requests, and no
  /// run goes again for memory or a damaged file. The run fails
  /// [ExtensionCancelled].
  ///
  /// It answers the run's answer. The scraper's `{error}` fails as
  /// [ExtensionFailed] in its words, and so does a load that fails; every
  /// other failure is the code store's or the pool's own. A failure's text
  /// is told by [nuvioFailureText], with the run's secrets, built once: in an
  /// isolate of its own when it is over 4 KiB, here when shorter (the final
  /// review's M1), once the run has left the gate.
  ///
  /// **The `load` row.** Streams answered, even none, take the scraper's away
  /// ([JsPool.noteWorked]). One that is refused for having hung twice has it
  /// again ([JsPool.keepRefusal]). A test ([isTest]) writes none, for that or
  /// for memory.
  Future<NuvioRunAnswer> _runOnce(
    NuvioScraper scraper, {
    required String export,
    required List<Object?> args,
    required Map<String, Object?>? settings,
    required bool streamRun,
    required CallPriority priority,
    required CallScope scope,
    required Duration budget,
    bool isTest = false,
    void Function()? onStart,
  }) async {
    final owner = scraper.id;
    if (_closed) throw ExtensionCancelled(owner);
    // A settings run is on-screen work, the reserve the gate keeps room for
    // (Ruling 2E-60).
    final gated = streamRun;
    // The run's own scope: a cancel of [scope], or the runtime's close,
    // reaches the run through it.
    final run = CallScope(parent: scope);
    _live.add(run);
    var tmdbKey = '';
    // The run's secrets, built at its first failure's text, and only once.
    NuvioSecrets? secrets;
    // The passwords among the settings, which go however short they are.
    final passwords = settings == null
        ? const <String>[]
        : _vault.secretsIn(scraper.id, settings);
    NuvioSecrets secretsOfRun() =>
        secrets ??= NuvioSecrets(tmdbKey, settings, passwords: passwords);
    Object? answer;
    // Held from before its fetch to after its read: a prune that drops the
    // scraper meanwhile leaves the file (Ruling 2H-16).
    final letGo = _code.hold(scraper);
    try {
      await _code.fetchIfMissing(scraper, scope: run, priority: priority);
      _stopIfCancelled(owner, run);
      if (gated) {
        final wait = _gate.enter(owner, priority, run);
        if (wait != null) await wait;
      } else {
        _gate.hold(owner);
      }
      try {
        _stopIfCancelled(owner, run);
        onStart?.call();
        tmdbKey = _tmdbKey();
        final snapshot = _snapshotOf(
          scraper,
          settings: settings,
          passwords: passwords,
          tmdbKey: tmdbKey,
          streamRun: streamRun,
          priority: priority,
        );
        var code = await _code.codeFor(scraper, scope: run, priority: priority);
        letGo();
        while (true) {
          // A cancel, or the runtime's close, starts no run, and no run
          // again for memory or a damaged file.
          _stopIfCancelled(owner, run);
          try {
            answer = await _inSlot(
              scraper,
              code: code,
              export: export,
              args: args,
              snapshot: snapshot,
              priority: priority,
              run: run,
              budget: budget,
              isTest: isTest,
            );
            break;
          } on ExtensionOutOfMemory {
            // The pool has raised the scraper's limit for the session: the
            // run goes again, whole, in a fresh slot that opens there.
          } on _LoadFailed catch (load) {
            // A damaged file is fetched again once per scraper and version,
            // and the run goes again, whole, in a fresh slot: a second
            // failure fails the run as a load fails (Ruling 2H-16).
            _stopIfCancelled(owner, run);
            if (!_refetched.add((owner, scraper.version))) throw load.failure;
            code = await _code.refetch(scraper, scope: run, priority: priority);
          }
        }
      } finally {
        if (gated) {
          _gate.leave(owner);
        } else {
          _gate.release(owner);
        }
      }
    } on ExtensionHttpFailed {
      // Of its code file: a number and a host, and no word of the scraper's.
      rethrow;
    } on ExtensionFailed catch (failure) {
      throw ExtensionFailed(
        owner,
        await _toldOf(failure.message, secretsOfRun()),
        isOurs: failure.isOurs,
      );
    } on ExtensionCrashed {
      if (!isTest) unawaited(_pool.keepRefusal(owner));
      rethrow;
    } finally {
      letGo();
      _live.remove(run);
      run.detach();
    }
    if (answer case NuvioErrorAnswer(:final message)) {
      throw ExtensionFailed(owner, await _toldOf(message, secretsOfRun()));
    }
    if (answer is NuvioStreamsAnswer) unawaited(_pool.noteWorked(owner));
    return switch (answer) {
      final NuvioRunAnswer known => known,
      _ => throw ExtensionFailed(
        owner,
        'the run answered nothing readable',
        isOurs: true,
      ),
    };
  }

  /// What a run's failure tells of [text], with the run's [secrets]
  /// ([nuvioFailureText]): told in an isolate of its own when [text] is over
  /// 4 KiB, so a long scraper text is never scrubbed and redacted on this
  /// isolate, and here when shorter (the final review's M1). Only the 64 KiB
  /// window the telling reads is sent. An isolate that cannot be had tells
  /// none of the text.
  Future<String> _toldOf(String text, NuvioSecrets secrets) async {
    if (text.length <= _failureToldHere) {
      debugNuvioFailureToldOn = Isolate.current.debugName;
      return nuvioFailureText(text, secrets);
    }
    try {
      final (told, isolate) = await _tellAway(_windowOf(text), secrets);
      debugNuvioFailureToldOn = isolate;
      return told;
    } on Object catch (error) {
      _warn('a failure text could not be told (${error.runtimeType})');
      return 'its failure could not be told';
    }
  }

  /// Steps 3 to 5 of [_runOnce] for one run of [code], past the gate: the
  /// slot, the load, the call, and the slot's close. A load that fails
  /// [ExtensionFailed] is thrown as [_LoadFailed], for [_runOnce] to fetch
  /// the file again.
  Future<Object?> _inSlot(
    NuvioScraper scraper, {
    required String code,
    required String export,
    required List<Object?> args,
    required Map<String, String> snapshot,
    required CallPriority priority,
    required CallScope run,
    required Duration budget,
    required bool isTest,
  }) async {
    final owner = scraper.id;
    final slot = await _pool.openSlot(
      owner,
      JsSlotKind.nuvio,
      preferences: snapshot,
      leavesNoRow: isTest,
    );
    _open.add(slot);
    // A cancel closes the slot at once: its load and its call end, and its
    // bridge slot cancels its requests. Closing twice does nothing.
    unawaited(run.whenCancelled.then((_) => _pool.closeSlot(slot)));
    try {
      _stopIfCancelled(owner, run);
      final namespace = nuvioNamespaceOf(owner);
      try {
        await _pool.evalIn(
          slot,
          namespace,
          buildNuvioWrapper(code, namespace: namespace),
        );
      } on ExtensionFailed catch (failure) {
        throw _LoadFailed(failure);
      }
      return await _pool.invoke(
        slot,
        namespace,
        export,
        args,
        priority: priority,
        scope: run,
        budget: budget,
        timeout: budget + maxCheckWait + _backstop,
        keyedParse: parseNuvioRun,
        parseKey: scraper.name,
      );
    } finally {
      _open.remove(slot);
      await _pool.closeSlot(slot);
    }
  }

  /// A run's snapshot (Rulings 2E-1, 2E-5, 2E-28, 2E-30 and 2E-36), every
  /// value as text: the scraper; its [settings], only when it takes them
  /// (v2's `hasSettings` rule); the [passwords] among them, for the console's
  /// scrub and not for the scraper; the TMDB key; whether a person waits (a
  /// stream run at onScreen or sources) and whether it may start a check (a
  /// stream run); the check source, its label; the HTML budget of this
  /// device's class; and the check wait, in whole milliseconds.
  Map<String, String> _snapshotOf(
    NuvioScraper scraper, {
    required Map<String, Object?>? settings,
    required List<String> passwords,
    required String tmdbKey,
    required bool streamRun,
    required CallPriority priority,
  }) => {
    'scraperId': scraper.scraperId,
    'scraperName': scraper.name,
    if (settings != null) 'settings': jsonEncode(settings),
    if (passwords.isNotEmpty) kNuvioPasswordsKey: jsonEncode(passwords),
    'tmdbKey': tmdbKey,
    'personWaiting': '${streamRun && priority != CallPriority.background}',
    'mayStartChecks': '$streamRun',
    'checkSource': scraper.id.label,
    kNuvioHtmlBudgetKey: '${nuvioHtmlBudget(_ramClass)}',
    'maxCheckWaitMs': '${maxCheckWait.inMilliseconds}',
  };

  /// Throws [ExtensionCancelled] once [run] is cancelled or the runtime is
  /// closed.
  void _stopIfCancelled(ExtensionId owner, CallScope run) {
    if (run.isCancelled || _closed) throw ExtensionCancelled(owner);
  }

  // -- The TMDB lookup --------------------------------------------------------

  /// [request]'s id as a run gets it: v2's normalising, and an IMDb id
  /// looked up through TMDB's `/find` (Ruling 2E-13).
  ///
  /// **The lookup** is v2's (`nuvio_tmdb.dart:99-133`): a GET of
  /// `/3/find/<imdb id>` with the key and `external_source=imdb_id` in the
  /// query, the only place the key goes; read from any status below 500;
  /// `tv_results` for a show and `movie_results` else, each falling back to
  /// the other; the first result's `id`. It is one call on the `http` lane
  /// at [priority], in 15 s, under [scope].
  ///
  /// **The memo** keeps what it finds, by id and type, 256 at most, the
  /// least recently used going first. With no key, an answer with no id, or a
  /// failure (a key that cannot be read among them), the IMDb id stays
  /// (v2's), and nothing is kept; a failure is logged by the host and its
  /// kind. It throws only [ExtensionCancelled].
  Future<String> _resolveId(
    NuvioStreamRequest request, {
    required CallScope scope,
    required CallPriority priority,
  }) async {
    final id = request.normalizedId;
    if (!id.startsWith('tt')) return id;
    final type = request.type;
    final known = _memo.lookup(id, type);
    if (known != null) return known;
    final String? found;
    try {
      // Read here, so a key that cannot be read is a failure like any other.
      final key = _tmdbKey();
      if (key.isEmpty) return id;
      found = await _scheduler.run(
        ExtensionCall<String?>(
          extension: _tmdb,
          lane: ExtensionLane.http,
          priority: priority,
          timeout: _lookupTimeout,
          scope: scope,
          run: (context) => _find(id, type, key, context.scope),
        ),
      );
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure catch (failure) {
      _warn('${_tmdb.label}: the TMDB lookup failed (${failure.kind})');
      return id;
    } on Object catch (error) {
      _warn('${_tmdb.label}: the TMDB lookup failed (${error.runtimeType})');
      return id;
    }
    if (found == null || found.isEmpty) return id;
    _memo.store(id, type, found);
    return found;
  }

  /// The TMDB id `/find` gives [imdbId] as a [type], asked with [key] under
  /// [scope]; null when the answer has none. A request that fails, or a
  /// status of 500 or more, fails with no text of the request's: its address
  /// holds the key.
  Future<String?> _find(
    String imdbId,
    String type,
    String key,
    CallScope scope,
  ) async {
    final ExtensionHttpResponse response;
    try {
      response = await _http.send(
        ExtensionHttpRequest(
          method: 'GET',
          url: Uri.https(_tmdbHost, '/3/find/$imdbId', {
            'api_key': key,
            'external_source': 'imdb_id',
          }),
          headers: const {},
          maxBytes: _lookupMaxBytes,
          timeout: _lookupTimeout,
        ),
        scope: scope,
      );
    } on ExtensionHttpException catch (error) {
      throw ExtensionNetworkFailed(
        _tmdb,
        error.connectionFailed ? 'no connection' : 'the request failed',
      );
    }
    final status = response.statusCode;
    if (status >= 500) throw ExtensionFailed(_tmdb, 'HTTP $status');
    final Object? json;
    try {
      json = jsonDecode(
        utf8.decode(
          response.body.materialize().asUint8List(),
          allowMalformed: true,
        ),
      );
    } on FormatException {
      return null;
    }
    return _tmdbIdIn(json, type);
  }

  /// v2's reading of a `/find` answer, [json], for a [type].
  static String? _tmdbIdIn(Object? json, String type) {
    if (json is! Map<Object?, Object?>) return null;
    List<Object?> listAt(String key) => switch (json[key]) {
      final List<Object?> list => list,
      _ => const [],
    };
    var results = listAt(type == 'tv' ? 'tv_results' : 'movie_results');
    if (results.isEmpty) results = listAt('movie_results');
    if (results.isEmpty) results = listAt('tv_results');
    if (results.isEmpty) return null;
    final first = results.first;
    if (first is! Map<Object?, Object?>) return null;
    final id = first['id'];
    if (id == null) return null;
    final text = '$id';
    return text.isEmpty ? null : text;
  }

  // -- The hooks --------------------------------------------------------------

  /// Lets go of memory as [level] asks: `critical` drops the result cache
  /// and the TMDB memo, which the next fan-out fills again; `background`
  /// frees nothing (overview §2).
  @override
  void onMemoryPressure(MemoryPressureLevel level) {
    switch (level) {
      case MemoryPressureLevel.background:
        return;
      case MemoryPressureLevel.critical:
        _cache.clear();
        _memo.clear();
    }
  }

  /// Holds nothing back: the scheduler's pause holds background calls.
  @override
  void pause() {}

  /// Nothing was held back.
  @override
  void resume() {}

  /// Closes the runtime: the running slots close at once, which ends their
  /// requests; the runs waiting at the gate leave it without starting; a
  /// fan-out in flight closes, making no snapshot after it; and the cache
  /// and the memo empty. Every later call is refused as
  /// [ExtensionCancelled], and a later fan-out closes with no event.
  /// [registryChanged] ends. Closing again does nothing.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    registryIsReady();
    // Its readers hear the end; the close waits for none of them.
    unawaited(_changes.close());
    unawaited(_passwordChanges.close());
    final live = [..._live];
    _live.clear();
    for (final scope in live) {
      scope.cancel();
    }
    final open = [..._open];
    _open.clear();
    await Future.wait([for (final slot in open) _pool.closeSlot(slot)]);
    _cache.clear();
    _memo.clear();
  }

  /// The result cache, for tests.
  @visibleForTesting
  NuvioResultCache get debugResultCache => _cache;

  /// The gate, for tests: its places, its waiting runs and its marks.
  @visibleForTesting
  LaneGate get debugGate => _gate;

  // -- Helpers ----------------------------------------------------------------

  /// Writes [line] to the log as a warning. A log that throws does no harm.
  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // Nothing more to do.
    }
  }
}

/// A load of a scraper's wrapper that failed [ExtensionFailed]: its file may
/// be damaged (Ruling 2H-16). It is no failure of its own, so it passes a
/// run's handler of [ExtensionFailed] by, to the run's loop, which fetches
/// the file again or fails the run with [failure].
final class _LoadFailed implements Exception {
  const _LoadFailed(this.failure);

  final ExtensionFailed failure;
}

/// How much of a failure's text is read: its first 64 KiB (Ruling 2E-69).
/// A scraper's own error can be any size its heap holds, and every step
/// after this one is linear in what it is given.
const int _failureWindow = 64 * 1024;

/// How much of a failure's text is told: `redactAndCut`'s cut.
const int _failureTold = 500;

/// The longest failure text told on the calling isolate, in UTF-16 code
/// units: 4 KiB. A longer one is told in an isolate of its own (the final
/// review's M1): the scrub and the redaction took 7 to 47 ms on a Mac for a
/// crafted 64 KiB text, five to ten times that on a TV stick.
const int _failureToldHere = 4 * 1024;

/// The name of the isolate a long failure text is told in, and, for tests,
/// of the isolate the last failure text was told in: `nuvio failure` when it
/// was one of its own.
@visibleForTesting
String? debugNuvioFailureToldOn;

/// [text]'s first 64 KiB, never cut inside a surrogate pair: the window
/// [nuvioFailureText] reads.
String _windowOf(String text) {
  if (text.length <= _failureWindow) return text;
  final cut = (text.codeUnitAt(_failureWindow - 1) & 0xFC00) == 0xD800
      ? _failureWindow - 1
      : _failureWindow;
  return text.substring(0, cut);
}

/// [nuvioFailureText] of [window] with [secrets], in an isolate of its own,
/// with that isolate's name. The closure captures only the two values: one
/// made inside a method can share its context with that method's other
/// closures, and then cannot be sent.
Future<(String, String?)> _tellAway(String window, NuvioSecrets secrets) =>
    runExtensionWorker(
      () => (nuvioFailureText(window, secrets), Isolate.current.debugName),
      debugName: _failureIsolateName,
    );

const _failureIsolateName = 'nuvio failure';

/// What a run's failure tells of [text] (Rulings 2E-9, 2E-66 and 2E-69),
/// in one order for every text:
/// 1. **the window:** its first 64 KiB, never cut inside a surrogate pair;
/// 2. **the scrub:** the run's [secrets], its TMDB key and every text among
///    its settings, each replaced in place, whole, in JSON's form, or as the
///    start of one that the window's end cut; nothing is cut here, so the
///    quotes around a secret stay for the redaction;
/// 3. **the redaction** (`redactSecrets`, `redactAddresses`);
/// 4. **the cut** to 500 characters.
///
/// The redaction reads all the window holds, so a credential that crosses
/// what is told is still redacted whole, never told in part. With no
/// [secrets] the scrub is skipped.
@visibleForTesting
String nuvioFailureText(String text, NuvioSecrets? secrets) {
  final window = _windowOf(text);
  return redactAndCut(
    window,
    max: _failureTold,
    scrub: secrets == null
        ? null
        : (whole) => secrets.scrub(whole, keep: whole.length),
  );
}
