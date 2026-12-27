/// CloudStream's runtime (plan 2F-5, Rulings 2F-4 to 2F-7): the engine that
/// runs `.cs3` plugins, under the extension scheduler.
///
/// **Registration and loads.** [CloudStreamRuntime.register] keeps a plugin's
/// source and loads nothing. The engine starts on the first call that needs
/// it, and a plugin loads on the first call that needs it: once, however many
/// calls need it at once, and outside the lane, so a load holds no lane slot.
/// A load the engine never answers is given up after 10 minutes: the engine
/// bounds a plugin's `load()` at 120 s, but not its conversion or its wait
/// behind other loads. A changed version or path lets the old file go once
/// the plugin's calls end, and the calls waiting for a load of the old one
/// move on to the new one (Ruling 2F-96).
///
/// **Calls.** Each [CloudStreamRuntime.call] is one call on the scheduler's
/// `cloudstream` lane. Its timeout is a backstop above the engine's own clock,
/// which stands still while a person reads a plugin's screen or the app's
/// browser answers it (Ruling 2F-4): the engine's bound, plus
/// [kCloudStreamHold], plus [kCloudStreamMargin]; a background call's is the
/// bound plus the margin.
/// - A person's call (`load` and `loadLinks`, above `background`) has the
///   bound, the hold and the margin as the runtime's own backstop, which stands
///   still while one of its plugin's screens on its engine shows a full-screen
///   window, as the engine's clock does; the scheduler's timeout is then a
///   ceiling, [kCloudStreamPersonCeiling] (Rulings 2F-94 and 2F-99). Its
///   siblings under the same scope live on.
/// - Nobody waits for a `load` or a `loadLinks` in the `background`, such as the
///   links of the next episode while this one plays (Task 4B-10): it is told to
///   the engine as `ahead`, which then opens no screen of the plugin's for it.
/// - A call cancelled, or at its backstop, sends the engine `cancel{id}`, once
///   more after 100 ms when the first came too early. A person's call then
///   force-closes its plugin's waiting screens on its engine (through the
///   screens' link), unless another person call of that plugin runs there
///   (Ruling 2F-96): those screens come only from person calls.
/// - Its slot frees once the engine answers, or after the scheduler's grace.
///   The signals ([CloudStreamRuntime.personWaiting],
///   [CloudStreamRuntime.checkSourceFor]) let it go as its caller's call ends;
///   its plugin stays in use until the engine answers (Ruling 2F-96).
///
/// **Failures** are typed: out of memory, the engine's own timeout, a cancel,
/// the engine's death (`ExtensionCrashed('engine')`), or the plugin's own
/// error, redacted and cut.
/// - An out-of-memory error, a call's or a load's, or the engine's
///   `outOfMemory` event, writes a failure row of kind `load` with the app
///   version, once per incident, and unloads its plugin once its running calls
///   end (Ruling 2F-7).
/// - A plugin is remembered failing for the session (Rulings 2D-46, 2F-28 and
///   2F-30): after a load that fails in its own words or at the engine's own
///   bound, with the same row, and after it ran out of memory. Later calls and
///   loads fail at once, a call already queued fails at its slot without
///   reaching the engine, a load or reload that finishes after it ran out of
///   memory fails with that failure, and `prepareLinks` skips it, until its
///   source changes or [CloudStreamRuntime.reloadAfresh] runs. A load the
///   runtime gave up on (the 10-minute backstop) or cancelled is not
///   remembered.
/// - When the engine has forgotten a plugin (`no loaded provider`), the call
///   loads it again, once, and runs once more.
/// - The engine's death, or its worker's, fails every call it had. Its
///   plugins count as unloaded, and the next call starts another engine. The
///   stop is logged and reported with the client's own reason, redacted
///   (Ruling 2F-32); a worker's death is logged alone, since the client's
///   `onWorkerError` reports it, with its error and stack (Ruling 2F-49).
///
/// **The loaded set** follows [CloudStreamLoadPolicy] (Ruling 2F-5). A plugin
/// is in use while it loads, from the moment a call for it begins (its load
/// and its wait in the queue included) to its end, while one of its screens is
/// open (a screen the app opens from before its load ends), while a stream
/// plays through its interceptor, and, when it is extractor-only, while a
/// `loadLinks` is pending; nothing in use is unloaded by the runtime's own
/// choice.
/// - The RAM class's cap counts the plugins loaded or loading (Ruling 2F-93).
///   A call's load waits at a gate while the cap holds only plugins in use:
///   outside the lane, so a call holds no slot meanwhile, by its call's
///   priority, then its arrival, until its scope's cancel or its own timeout
///   (Ruling 2F-101). Each end of a use starts the waiting loads that fit.
/// - A person's Play or title (`loadLinks`, and `load` above `background`) is
///   not held there (Rulings 2F-98 and 2F-101): it is one call, never a
///   fan-out, and a Play's pending links keep the extractor-only plugins in
///   use, so it could wait on itself.
/// - A run its caller gave up on, which lasts past the scheduler's grace,
///   lingers: its plugin, and the extractor-only plugins its links keep, stay
///   in use, but hold no room under the cap (Ruling 2F-101).
/// - A load past the cap first unloads the least recently used plugins not in
///   use. As uses end, what passed the cap while in use comes back to it,
///   least recently used first (Ruling 2F-93).
/// - An idle tick, once a minute while anything is loaded, unloads the plugins
///   unused for 10 minutes. Once nothing is left it asks the engine for one
///   full collection, so the JVM's heap shrinks (Ruling 2F-1), and stops.
/// - Critical memory pressure unloads every plugin not in use, then collects.
///   Background pressure frees nothing.
///
/// **The switch** ([CloudStreamRuntime.setEnabled]) and
/// [CloudStreamRuntime.close] refuse calls as `ExtensionCancelled`. Off waits
/// for the engine's unloads for 10 s at most (Ruling 2F-31).
///
/// **An engine that outlives its runtime** (Android's and iOS's: the
/// process's one, Ruling 2F-95). An engine whose `hello` says it has plugins
/// loaded, which only a runtime before this one can have left, is told to
/// unload every registered plugin before any call; [CloudStreamRuntime.close]
/// on such an engine closes the runtime's screens and unloads what it loaded
/// before its client goes. Each waits 10 s at most, as the switch does.
///
/// **The engine's listeners** (Ruling 2F-50). The runtime keeps the engine's
/// lifecycle, and tells each [CloudStreamEngineListener] of an engine's start
/// (waited for before any call), of each of its events (after the runtime's
/// own), and of its stop; [CloudStreamRuntime.close] closes them: the web
/// port's link, the DNS link, the notices' link, the screens' link and the
/// pages' link.
///
/// **Notices** (plan 2F-8, Ruling 2F-54): the toasts, copies and links the JVM
/// engines' plugins ask for come on [CloudStreamRuntime.notices], each named
/// after its registered plugin, for the app to show.
///
/// **Screens** (plan 2F-9): a plugin's own screens, each a
/// [CloudStreamUiSession], through [CloudStreamUiLink]. The app opens a
/// plugin's settings ([CloudStreamRuntime.openSettings]) or its kept pop-ups
/// ([CloudStreamRuntime.openPopups]), loading it first; the engine opens a
/// screen by itself for a window the person waits on, which comes on
/// [CloudStreamRuntime.waitingScreens]. A screen's requests go straight to its
/// engine, outside the lane, as loads do: a person's answer to a waiting
/// screen must reach the engine while the call it holds keeps the lane's only
/// slot. Each open screen keeps its plugin in use until it ends, and a
/// settings screen that ends after the person's changes reloads its plugin
/// afresh. A removed plugin's screens, a switched-off CloudStream's, a dead
/// engine's and a closed runtime's end as `unloaded`, at once.
///
/// **Streams** (plan NP-05): a link can name an interceptor of its provider's,
/// by a handle: the engine keeps those used last, and none of a plugin it
/// unloads. A stream that plays through one holds the plugin
/// ([CloudStreamRuntime.holdVideo]) from before its first request to its end.
/// A removed, reloaded or unloaded plugin's holds, a switched-off
/// CloudStream's and a dead engine's end at once, as their handles do.
///
/// **The web port** ([CloudStreamWeb], plan 2F-7, Rulings 2F-41 to 2F-45):
/// [CloudStreamWebLink], built with the port when there is one. Every engine
/// start tells the engine, before any call, the app's repositories, language
/// and clearances; the clearances and the language are told again as they
/// change; the engine's site bookkeeping and web requests go to the port, and
/// every web request is answered. A bot check is filed under the provider
/// whose site, by the port's sites and moves, it is on
/// ([CloudStreamRuntime.checkSourceFor]).
///
/// **DNS over HTTPS** (plan NP-05, Task 15A): [CloudStreamDnsLink], built with
/// the app's [DohResolver] when there is one. Every engine start tells the
/// engine, before any call, whether it is on, and each change tells it again;
/// while it is on, the engine asks where a host is, and gets the resolver's
/// answer.
///
/// **Pages** (plan 2F-11, Ruling 2F-74): the pages a plugin's screen shows on
/// the JVM engines go to the app's [CloudStreamPages] through
/// [CloudStreamPageLink], which answers the engine that asked; with none, a
/// page request is answered at once. An engine's stop closes its pages, and
/// [CloudStreamRuntime.close] every page.
///
/// **For 2H** (plan 2H-7, Ruling 2H-15): a load tells the version it loaded
/// ([CloudStreamLoad.version]), so the join's write-back is fenced against an
/// update; [CloudStreamRuntime.load] and [CloudStreamRuntime.openSettings]
/// take their caller's scope, whose cancel ends that caller's wait alone;
/// [CloudStreamRuntime.repositoriesChanged] tells the running engine the
/// repositories again; the engine's `repositoryAdded` comes on
/// [CloudStreamRuntime.repositoriesAdded]; and each file the runtime lets go
/// of comes on [CloudStreamRuntime.releasedFiles], for the catalog to delete.
///
/// **For 2J** (plan 2J-4, Ruling 2J-4): [CloudStreamRuntime.registryChanged]
/// fires as what [CloudStreamRuntime.providers] lists may change, and as the
/// switch changes, which no list here shows: a reader takes the switch from
/// its preference, `PrefKeys.cloudStreamEnabled`.
///
/// Nothing stored or logged carries an engine's message before
/// `cloudStreamWords`: a desktop engine's death quotes plugins' own log lines.
/// The web port's work logs labels and error types alone: its values are
/// cookies, agents, headers, bodies and addresses.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cs3_engine/cs3_engine.dart'
    show Cs3Client, Cs3EngineException, Cs3Memory, Cs3Request, Cs3ResultParser;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, MemoryPressureLevel, RamClass, WorkerErrorReporter;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, ExtensionFailureStore;
import 'package:sky_net/sky_net.dart' show DohResolver;

import '../catalog/load_fault.dart';
import '../js/ports.dart' show StreamAddresses;
import '../logging/extension_log.dart';
import '../model/duration_text.dart';
import '../model/extension_failure.dart';
import '../runtime/extension_runtime.dart';
import '../runtime/registry_changes.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lanes.dart';
import 'cloudstream_dns_link.dart';
import 'cloudstream_ids.dart';
import 'cloudstream_load_gate.dart';
import 'cloudstream_load_policy.dart';
import 'cloudstream_plugin_source.dart';
import 'cloudstream_engine_listener.dart';
import 'cloudstream_notice_link.dart';
import 'cloudstream_person_backstop.dart';
import 'cloudstream_process_engine.dart';
import 'cloudstream_provider.dart';
import 'cloudstream_web.dart';
import 'cloudstream_web_link.dart';
import 'cloudstream_words.dart';
import 'ui/cloudstream_page_link.dart';
import 'ui/cloudstream_pages.dart';
import 'ui/cloudstream_ui_link.dart';
import 'ui/cloudstream_ui_session.dart';

/// Starts the engine's client (the app's runs `Cs3Client.start`). The runtime
/// calls it on the first call that needs the engine, and again after the
/// engine has died.
typedef Cs3EngineStarter = Future<Cs3Client> Function();

/// How long the engine's clock can stand still under a call: while a plugin's
/// waiting screen is open, the engine holds every call's clock for up to 5
/// minutes (Ruling 2F-4).
const Duration kCloudStreamHold = Duration(minutes: 5);

/// What a call's backstop gives beyond the engine's own bound, so that the
/// engine's timeout answers first (Ruling 2F-4).
const Duration kCloudStreamMargin = Duration(seconds: 30);

/// The scheduler's timeout for a person's call (`load`, `loadLinks`), a
/// ceiling: its backstop is the runtime's own, which stands still while its
/// plugin's full-screen window shows, as the engine's clock does (Ruling
/// 2F-94).
const Duration kCloudStreamPersonCeiling = Duration(hours: 1);

/// What a plugin's load told: the version it loaded, its providers, its link
/// extractors, whether it has a settings screen, and how long it took.
@immutable
final class CloudStreamLoad {
  const CloudStreamLoad({
    required this.version,
    required this.providers,
    required this.extractors,
    required this.took,
    this.hasSettings,
  });

  /// The version of the source it loaded: what 2H's join fences its write of
  /// the load with, against an update registered meanwhile (plan 2H-7).
  final String version;

  final List<CloudStreamProviderInfo> providers;

  /// The link extractors it registered.
  final int extractors;

  /// Whether it has a settings screen; null when the engine didn't say.
  final bool? hasSettings;

  /// The engine's time for the load, or the runtime's wait when it didn't say.
  final Duration took;

  @override
  String toString() =>
      'CloudStreamLoad(${providers.length} providers, $extractors extractors)';
}

/// A repository one of the engine's plugins added (its `repositoryAdded`, as
/// TerraRepo's adds a whole list when it loads), for 2H's catalog: it fetches
/// the repository and adds its row, unless a row of it is there (Ruling
/// 2H-15).
@immutable
final class CloudStreamRepositoryAdded {
  const CloudStreamRepositoryAdded({required this.url, this.name, this.plugin});

  /// Its address, as the plugin gave it. It may carry a key: never logged.
  final String url;

  /// What the plugin called it.
  final String? name;

  /// The registered plugin that added it, when the engine named one.
  final ExtensionId? plugin;

  /// Its plugin alone: the address may carry a key.
  @override
  String toString() =>
      'CloudStreamRepositoryAdded(${plugin?.label ?? 'no plugin'})';
}

/// Where the engine fetches a stream's addresses through its plugin's
/// interceptor (plan NP-05): a [port] on this device, and the [token] that it
/// asks for.
@immutable
final class CloudStreamVideoEndpoint {
  const CloudStreamVideoEndpoint({required this.port, required this.token});

  final int port;

  /// Never logged.
  final String token;

  /// The port alone.
  @override
  String toString() => 'CloudStreamVideoEndpoint($port)';
}

/// One stream's claim on the plugin whose interceptor it plays through (plan
/// NP-05), from [CloudStreamRuntime.holdVideo]: the plugin is in use until
/// [close], as it is while one of its screens is open.
final class CloudStreamVideoHold {
  CloudStreamVideoHold._(this._runtime, this._plugin, this.endpoint);

  final CloudStreamRuntime _runtime;
  final ExtensionId _plugin;

  /// Null when it wasn't asked for.
  final CloudStreamVideoEndpoint? endpoint;

  /// The stream ended. A second call does nothing, nor does one after the
  /// plugin went, or its engine.
  void close() => _runtime._endVideo(this);

  @override
  String toString() => 'CloudStreamVideoHold(${_plugin.label})';
}

/// The CloudStream system's [ExtensionRuntime]: its plugins, its one engine,
/// and every call to them. See the library's doc.
final class CloudStreamRuntime implements ExtensionRuntime, RegistryChanges {
  /// A runtime whose calls run on [scheduler]'s `cloudstream` lane, on the
  /// engine [startEngine] starts. [addresses] serves the local addresses of
  /// what a provider's links carry (Ruling 2F-34). [failures] keeps the rows
  /// of failed loads and out-of-memory errors, with [appVersion]. [ramClass]
  /// sets how many plugins stay loaded. [log] takes its lines, [reportError]
  /// hears an engine that stopped by itself, unless its client's worker died,
  /// which the client's `onWorkerError` reports (Ruling 2F-49), and the idle
  /// time reads [clock]. [web] is the app's side of the engine's web work
  /// (Ruling 2F-8), linked to every engine through a [CloudStreamWebLink],
  /// which listens to its changes from here to [close]; with none, a new
  /// engine is told nothing, and a web request is answered with nothing.
  /// [pages] shows the pages a plugin's screen shows on the JVM engines,
  /// through a [CloudStreamPageLink]; with none, a page request is answered
  /// at once. [doh] finds the hosts of the engine's requests while DNS over
  /// HTTPS is on, through a [CloudStreamDnsLink]; with none, the engine is told
  /// nothing of it, and gets no address. The person calls' backstops count
  /// [monotonic]'s time, a monotonic clock's (Ruling 2F-99): a `Stopwatch`'s
  /// from here when null.
  CloudStreamRuntime({
    required this._scheduler,
    required this._startEngine,
    required this._addresses,
    required this._failures,
    required this._appVersion,
    required RamClass ramClass,
    this._log,
    this._reportError,
    Clock? clock,
    this._web,
    CloudStreamPages? pages,
    DohResolver? doh,
    Duration Function()? monotonic,
  }) : _monotonic = monotonic ?? _stopwatch(),
       _policy = CloudStreamLoadPolicy(
         maxLoaded: cloudStreamLoadedPluginLimit(ramClass),
         clock: clock,
       ) {
    _listeners
      ..add(_webLink)
      ..add(CloudStreamDnsLink(doh, log: _log))
      ..add(_noticeLink)
      ..add(_uiLink)
      ..add(CloudStreamPageLink(pages, log: _log));
  }

  final ExtensionScheduler _scheduler;
  final Cs3EngineStarter _startEngine;
  final StreamAddresses _addresses;
  final ExtensionFailureStore _failures;
  final String _appVersion;
  final ExtensionLog? _log;
  final WorkerErrorReporter? _reportError;
  final CloudStreamWeb? _web;
  final Duration Function() _monotonic;
  final CloudStreamLoadPolicy _policy;

  /// What follows every engine's start, events and stop, in order (Ruling
  /// 2F-50): the web port's link, the DNS link, the notices' link, the screens'
  /// link, then the pages' link.
  final _listeners = <CloudStreamEngineListener>[];

  /// The app's side of the engine's web work (Ruling 2F-8), and the
  /// repositories told again on a change ([repositoriesChanged]).
  late final _webLink = CloudStreamWebLink(
    _web,
    personWaiting: _personWaitingNow,
    checkSourceFor: checkSourceFor,
    log: _log,
  );

  /// The engine's toasts, copies and links, as [notices] (Ruling 2F-54).
  late final _noticeLink = CloudStreamNoticeLink(
    pluginOf: (path) => switch (_plugins[_idOf(path)]?.source) {
      final source? => (id: source.id, name: source.name),
      null => null,
    },
  );

  /// The plugins' screens, and their kept pop-ups' titles (plan 2F-9): each
  /// open screen counted in the policy, and the deferred unloads run as one
  /// ends.
  late final _uiLink = CloudStreamUiLink(
    load: _screenTarget,
    idOf: _idOf,
    nameOf: _nameOf,
    failureOf: (error, id) =>
        _failureOf(error, id, bound: CloudStreamUiLink.openBackstop),
    sessionOpened: _policy.sessionOpened,
    sessionClosed: (id) {
      _policy.sessionClosed(id);
      _unloadDue();
    },
    reloadAfresh: reloadAfresh,
    leftUnapplied: _toReload.add,
    windowsChanged: () => _backstops.check(),
    log: _log,
  );

  /// The registered plugins, by id.
  final _plugins = <ExtensionId, _Plugin>{};

  /// The registered plugins' ids, by their file's path with forward slashes:
  /// the engine's events name a plugin by its path, spelled its own way.
  final _byPath = <String, ExtensionId>{};

  /// The engine running now.
  _Engine? _engine;

  /// The engine's start, while one is under way.
  Future<_Engine>? _starting;

  /// The calls in flight, from their start to their end.
  final _calls = Set<_Call>.identity();

  /// The requests the engine is running for calls.
  final _running = Set<_Running>.identity();

  /// How often each plugin was reloaded, as [reloads] tells it: also of one
  /// taken away and registered again, so that no count comes twice.
  final _reloads = <ExtensionId, int>{};

  /// The plugins whose next load that succeeds counts there: asked to reload,
  /// or unloaded with something done in their settings screen, whose next load
  /// is the one that applies it.
  final _toReload = <ExtensionId>{};

  /// Plugins to unload once nothing uses them: those that ran out of memory.
  final _unloadWhenFree = <ExtensionId>{};

  /// The files of plugins' old versions, to unload from their engine once
  /// their plugin's calls end (Ruling 2F-96).
  final _oldFiles =
      <({ExtensionId id, _Engine engine, _Load load, String path})>[];

  /// The streams' holds that count in the policy ([holdVideo]).
  final _videos = Set<CloudStreamVideoHold>.identity();

  /// The gate a call's load waits at for room under the cap (Ruling 2F-93):
  /// a plugin with no load under way or done, registered and not refused,
  /// needs one, which starts once it fits, after room is made.
  late final _gate = CloudStreamLoadGate<_Plugin>(
    needsLoad: (plugin) {
      final current = plugin.load;
      return _registered(plugin) &&
          plugin.failure == null &&
          !(current != null && current.usable);
    },
    fits: (plugin) => _policy.fits(plugin.id),
    start: (plugin) {
      _makeRoom(plugin.id);
      _startLoad(plugin, afresh: false);
    },
  );

  /// The backstops of the person calls running (Ruling 2F-94).
  late final _backstops = CloudStreamPersonBackstops(_monotonic);

  final _loads = StreamController<(ExtensionId, CloudStreamLoad)>.broadcast();

  /// The repositories the engine's plugins add, as [repositoriesAdded].
  final _added = StreamController<CloudStreamRepositoryAdded>.broadcast();

  /// The files let go of, as [releasedFiles].
  final _released = StreamController<String>.broadcast();

  /// What [registryChanged] gives.
  final _changes = StreamController<void>.broadcast();

  /// The unloads sent and not yet answered, by path ([_pathKey]): a release
  /// of that path waits for them (Ruling 2H-49).
  final _unloading = <String, Future<void>>{};

  /// The reconcile at an engine's start and the leave at [close], for an
  /// engine that outlives its runtime (Ruling 2F-95).
  late final _processEngine = CloudStreamProcessEngine(
    helloWait: _helloWait,
    unloadWait: _switchWait,
    info: _info,
    warn: _warn,
    describe: _describe,
  );

  /// The idle tick: running while anything is loaded.
  Timer? _idleTimer;

  /// The engine's heap limit, as it last said.
  int? _maxMemoryMb;

  bool _enabled = true;
  bool _closed = false;

  static const _idleTick = Duration(minutes: 1);

  /// The engine's own bound on a plugin's `load()` (`LOAD_TIMEOUT_MS`).
  static const _engineLoadBound = Duration(seconds: 120);

  /// When a load the engine never answers is given up.
  static const _loadBackstop = Duration(minutes: 10);

  /// When a cancel the engine answered false goes once more.
  static const _cancelRetry = Duration(milliseconds: 100);

  /// The scheduler's grace after a cancel, `LaneScheduler`'s (Ruling 2B-2):
  /// a run its caller gave up on that lasts past it lingers (Ruling 2F-101).
  static const _cancelGrace = Duration(seconds: 10);

  /// A monotonic clock from now: a running `Stopwatch`'s time.
  static Duration Function() _stopwatch() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  /// How long [memory] waits for the engine.
  static const _memoryWait = Duration(seconds: 5);

  /// How long [holdVideo] waits for the engine: a person waits for the stream.
  static const _videoWait = Duration(seconds: 5);

  /// How long [setEnabled]'s off waits for the engine's unloads, and an
  /// engine's start and the runtime's close for theirs (Rulings 2F-31 and
  /// 2F-95).
  static const _switchWait = Duration(seconds: 10);

  /// How long an engine's start waits for its `hello` (Ruling 2F-95), as for
  /// each of what it is told (Ruling 2F-41).
  static const _helloWait = Duration(seconds: 10);

  /// The engine's person calls, by method (`Engine.kt`'s `personCall`), unless
  /// they are `ahead`: its waiting screens come from these alone.
  static const _personMethods = {'load', 'loadLinks'};

  static const _outOfMemoryType = 'java.lang.OutOfMemoryError';
  static const _timeoutType = 'java.util.concurrent.TimeoutException';
  static const _cancelledType = 'Cancelled';
  static const _parseErrorType = 'ParseError';

  /// What the engine itself says of an extension's screen, as that what was
  /// pressed is gone (its `EngineRefusal`).
  static const _refusalType = 'dev.akash.cs3engine.ui.EngineRefusal';

  /// The engine's words for [_timeoutType], where it sends no type.
  static final _timeoutWords = RegExp(r'^Timed out waiting for \d+ ms$');

  // -- Registration -----------------------------------------------------------

  /// Keeps [source], loading nothing. A changed version or path forgets the
  /// plugin's remembered failed load, and the next call loads the new one.
  /// The engine lets go of the old one once the plugin's calls end: its
  /// unload would close the old file under them (Ruling 2F-96). The calls
  /// waiting for a load of the old one move on to the new one. A new version
  /// at the old one's path is the engine's to replace, though, as soon as
  /// it loads, under any calls of the old one still running: 2H installs an
  /// update to a new path, or holds its first load until those calls end.
  /// The old file, once let go, comes on [releasedFiles].
  ///
  /// One whose load failed, registered again as it is, begins anew when
  /// somebody has taken its `load` row away since, as the switch does; one that
  /// ran out of memory, which is refused until it is reloaded, has its row back.
  ///
  /// A plugin new to the registry, or a source not equal to the one
  /// registered ([CloudStreamPluginSource.==], which covers every field),
  /// fires [registryChanged].
  void register(CloudStreamPluginSource source) {
    if (_closed) return;
    final id = source.id;
    final plugin = _plugins[id];
    if (plugin == null) {
      _plugins[id] = _Plugin(source);
      _byPath[_pathKey(source.filePath)] = id;
      _policy.markExtractorOnly(id, source.extractorOnly);
      _registryChanged();
      return;
    }
    final old = plugin.source;
    final changed = old != source;
    plugin.source = source;
    if (old.filePath != source.filePath) {
      if (_byPath[_pathKey(old.filePath)] == id) {
        _byPath.remove(_pathKey(old.filePath));
      }
      _byPath[_pathKey(source.filePath)] = id;
    }
    if (old.version != source.version || old.filePath != source.filePath) {
      // A new life: its remembered failure and its out-of-memory incident go
      // with the old one (Rulings 2F-7 and 2F-30).
      plugin
        ..failure = null
        ..last = null
        ..oomLatched = false;
      _unloadWhenFree.remove(id);
      _uiLink.pluginUpdated(id);
      if (plugin.load case final load?) {
        _replace(plugin, load, old.filePath);
      } else {
        // No engine holds it.
        _release(old.filePath);
      }
    }
    _policy.markExtractorOnly(id, plugin.extractorOnly);
    if (changed) {
      _registryChanged();
    } else if (plugin.failure case final failure?) {
      unawaited(_beginAnewIfCleared(plugin, failure));
    }
  }

  /// See [register]: [plugin] is remembered by [failure].
  Future<void> _beginAnewIfCleared(
    _Plugin plugin,
    ExtensionFailure failure,
  ) async {
    if (failure is ExtensionOutOfMemory) {
      return _record(plugin.id, failure, ifNone: true);
    }
    try {
      if (await _failures.has(plugin.id, kind: ExtensionFailureKinds.load)) {
        return;
      }
    } on Object catch (error) {
      _warn('${plugin.id.label}: its row was not read (${error.runtimeType})');
      return;
    }
    if (identical(plugin.failure, failure)) plugin.failure = null;
  }

  /// [plugin]'s source changed under [load], of the old file at [path]
  /// (Ruling 2F-96): the next call loads the new one. A load under way is
  /// given up, so the calls waiting for it move on to the new one, and the
  /// engine is told to unload it now; a finished one's file unloads once the
  /// plugin's calls end ([_unloadDue]), as an out-of-memory unload does. The
  /// file is released once its engine answers that unload, or at once when
  /// no engine holds it.
  void _replace(_Plugin plugin, _Load load, String path) {
    final id = plugin.id;
    plugin.load = null;
    _policy.unloaded(id);
    load.superseded = true;
    final engine = load.engine;
    if (!load.succeeded) {
      _abandonLoad(plugin, load, ExtensionCancelled(id));
      if (engine != null && engine.running) {
        _info('${id.label} was unloaded: a new version');
        unawaited(_unloadFile(engine, (path: path, id: id)));
      } else {
        _release(path);
      }
    } else if (engine != null && engine.running) {
      _oldFiles.add((id: id, engine: engine, load: load, path: path));
    } else {
      _release(path);
    }
    _unloadDue();
  }

  /// Forgets [id]: its calls in the engine end, its screens end as `unloaded`,
  /// it is unloaded, and later calls are refused as [ExtensionCancelled]. Its
  /// file comes on [releasedFiles] once its engine has answered the unload,
  /// or at once when no engine holds it. A plugin that was registered fires
  /// [registryChanged].
  void unregister(ExtensionId id) {
    final plugin = _plugins.remove(id);
    if (plugin == null) return;
    plugin.removed = true;
    final key = _pathKey(plugin.source.filePath);
    if (_byPath[key] == id) _byPath.remove(key);
    _registryChanged();
    _policy.markExtractorOnly(id, false);
    for (final running in [..._running]) {
      if (running.plugin == id) _giveUpCall(running);
    }
    // Its screens end now, whether or not the engine's uiClosed comes.
    _uiLink.pluginRemoved(id);
    _endVideos(id);
    final path = plugin.source.filePath;
    unawaited(
      _unload(plugin, why: 'it was removed').then((_) => _release(path)),
    );
    // Its calls at the gate are refused.
    _gate.pump();
  }

  /// Forgets what the person typed into the screens of every plugin not among
  /// [installed], which is otherwise kept in memory, to be cut out of what the
  /// plugins say. One that is installed and not registered keeps it: its file
  /// can come back.
  void keepTypedOf(Set<ExtensionId> installed) =>
      _uiLink.keepTypedOf(installed);

  /// The registered plugins' sources.
  List<CloudStreamPluginSource> get sources =>
      List.unmodifiable([for (final plugin in _plugins.values) plugin.source]);

  /// Every registered source's providers (Ruling 2F-35): sources in
  /// registration order, each plugin's providers in their order, from its last
  /// load this session when it has one, else from its stored list. It never
  /// starts the engine.
  List<CloudStreamProvider> providers() => [
    for (final plugin in _plugins.values)
      for (final info in _providerInfos(plugin)) _handle(plugin, info),
  ];

  /// The provider whose [CloudStreamProviderId.format] id is [id], or null.
  CloudStreamProvider? provider(String id) {
    final parsed = CloudStreamProviderId.parse(id);
    if (parsed == null) return null;
    final (pluginId, name) = parsed;
    final plugin = _plugins[pluginId];
    if (plugin == null) return null;
    for (final info in _providerInfos(plugin)) {
      if (info.name == name) return _handle(plugin, info);
    }
    return null;
  }

  /// [plugin]'s providers: its last load's this session, else its stored list.
  static List<CloudStreamProviderInfo> _providerInfos(_Plugin plugin) =>
      plugin.last?.providers ?? plugin.source.providers;

  CloudStreamProvider _handle(_Plugin plugin, CloudStreamProviderInfo info) =>
      CloudStreamProvider.internal(this, plugin.id, info, _addresses, _log);

  /// Fires after the registry changed (Ruling 2J-4):
  /// - a [register] of a plugin new to it, or of a source not equal to the
  ///   one registered ([CloudStreamPluginSource.==], every field). One
  ///   registered again as it stands fires nothing;
  /// - an [unregister] of a plugin registered;
  /// - a [setEnabled] that changed the switch;
  /// - each successful load, a reload's included: its providers may differ
  ///   from the stored list, and [providers] lists them from then on.
  ///
  /// [sources] and [providers] hold each change but the switch's: they list
  /// the same whether it is on or off, so a reader takes the switch from its
  /// preference, `PrefKeys.cloudStreamEnabled`, which [setEnabled] follows.
  /// A broadcast stream, which ends at [close].
  @override
  Stream<void> get registryChanged => _changes.stream;

  /// Tells [registryChanged]'s readers the registry changed: nobody, once
  /// the runtime is closed.
  void _registryChanged() {
    if (!_closed) _changes.add(null);
  }

  // -- Calls ------------------------------------------------------------------

  /// Calls [method] of [plugin] with [params], plus the plugin's path as
  /// `plugin`, and gives the engine's answer: what [parse] made of it in the
  /// client's worker, or the decoded `result`.
  ///
  /// It starts the engine on first use, and waits for the plugin's load
  /// outside the lane: first for room under the cap, for its timeout at most
  /// (Rulings 2F-93 and 2F-101), unless it is a person's Play or title
  /// (`loadLinks`, or `load` above `background`). Then it runs as one call on
  /// the `cloudstream` lane, with [priority] and the backstop of Ruling 2F-4
  /// above [engineBound], the engine's own timeout for [method]: a person
  /// call's the runtime's own, which stands still while the plugin's
  /// full-screen window shows (Ruling 2F-94).
  ///
  /// [scope]'s cancel, and the backstop, end it at once, as
  /// [ExtensionCancelled] and [ExtensionTimedOut]; the engine is told to stop
  /// it, and a person call's waiting screens close. Every other failure is
  /// typed (see the library's doc).
  Future<Object?> call(
    ExtensionId plugin,
    String method,
    Map<String, Object?> params, {
    required CallScope scope,
    required CallPriority priority,
    required Duration engineBound,
    Cs3ResultParser? parse,
  }) async {
    final entry = _usable(plugin);
    final links = method == 'loadLinks';
    final person =
        _personMethods.contains(method) && priority != CallPriority.background;
    // What the call times out at: a person call's backstop, or the
    // scheduler's (Rulings 2F-4 and 2F-94).
    final timeout = person
        ? engineBound + kCloudStreamHold + kCloudStreamMargin
        : _backstop(engineBound, priority);
    // A person's Play or title is one call, never a fan-out: its load is not
    // held at the gate, and makes room as it can (Rulings 2F-98 and 2F-101).
    // Nor is that of any links: they keep the extractor-only plugins in use,
    // so they could wait on themselves.
    final gated =
        !links && !(method == 'load' && priority != CallPriority.background);
    // In use from here until the engine has answered it: while it waits for
    // its load and in the queue too, so the loaded set never lets its plugin
    // go meanwhile, and after its caller gave up. In flight for the signals
    // until its caller's call ends (Ruling 2F-96), as v2 counted it.
    _policy.callStarted(plugin);
    if (links) _policy.linksStarted();
    final provider = params['provider'];
    final inFlight = _Call(
      person: person,
      provider: provider is String
          ? CloudStreamProviderId.format(plugin, provider)
          : null,
      mainUrl: _mainUrlOf(entry, provider),
    );
    _calls.add(inFlight);
    var started = false;
    var ended = false;
    var lingering = false;
    Timer? grace;
    // Its links end before it does, so its plugin, the one played from, is
    // the most recently used (Ruling 2F-99).
    void end() {
      if (ended) return;
      ended = true;
      grace?.cancel();
      if (lingering) _policy.lingerEnded(plugin, links: links);
      if (links) _policy.linksEnded();
      _policy.callEnded(plugin);
      _unloadDue();
    }

    // The call's own scope: a person call's backstop cancels it alone, and
    // its siblings under [scope] live on (Ruling 2F-94).
    final own = CallScope(parent: scope);
    CloudStreamPersonBackstop? backstop;
    try {
      final load = await _loaded(
        entry,
        scope,
        gate: gated ? (priority: priority, bound: timeout) : null,
      );
      return await _scheduler.run(
        ExtensionCall<Object?>(
          extension: plugin,
          lane: ExtensionLane.cloudstream,
          priority: priority,
          timeout: person ? kCloudStreamPersonCeiling : timeout,
          scope: own,
          run: (context) async {
            started = true;
            if (person) {
              backstop = _watch(plugin, load.engine!.client, engineBound, own);
            }
            try {
              return await _run(
                entry,
                load,
                method,
                params,
                engineBound,
                parse,
                context,
                person: person,
              );
            } finally {
              if (backstop case final watching?) _backstops.end(watching);
              end();
            }
          },
        ),
      );
    } on ExtensionCancelled {
      if (backstop case final watched? when watched.expired) {
        throw ExtensionTimedOut(plugin, watched.limit);
      }
      rethrow;
    } finally {
      // The caller's call has ended: the signals let it go, though its run
      // may go on until the engine answers (Ruling 2F-96).
      _calls.remove(inFlight);
      own.detach();
      // A call the scheduler never started ends here; a started one ends with
      // its run, which may outlast the caller's cancel. Past the scheduler's
      // grace after that, it lingers: its plugin stays in use, but holds no
      // room under the cap for it (Ruling 2F-101).
      if (!started) {
        end();
      } else if (!ended) {
        grace = Timer(_cancelGrace, () {
          if (ended) return;
          lingering = true;
          _policy.callLingers(plugin, links: links);
          _unloadDue();
        });
      }
    }
  }

  /// A call's timeout (Ruling 2F-4), but a person call's: see [_watch].
  static Duration _backstop(Duration bound, CallPriority priority) =>
      priority == CallPriority.background
      ? bound + kCloudStreamMargin
      : bound + kCloudStreamHold + kCloudStreamMargin;

  /// A person call's backstop, on [plugin]'s engine [client], from its start
  /// on the lane (Ruling 2F-94): the engine's [bound], the hold and the
  /// margin, whatever its priority. It stands still while one of [plugin]'s
  /// screens on [client] shows a full-screen window, as the engine's clock
  /// does for the call, and counts again once the window goes (Ruling 2F-99).
  /// At its end it cancels [scope], the call's own.
  CloudStreamPersonBackstop _watch(
    ExtensionId plugin,
    Cs3Client client,
    Duration bound,
    CallScope scope,
  ) => _backstops.start(
    bound + kCloudStreamHold + kCloudStreamMargin,
    standsStill: () => _uiLink.showsFullScreen(plugin, client),
    expire: scope.cancel,
  );

  /// The run of one call on the lane: its request, and the one reload and
  /// retry when the engine has forgotten the plugin.
  Future<Object?> _run(
    _Plugin plugin,
    _Load load,
    String method,
    Map<String, Object?> params,
    Duration bound,
    Cs3ResultParser? parse,
    CallContext context, {
    required bool person,
  }) async {
    final id = plugin.id;
    var current = load;
    var reloaded = false;
    while (true) {
      // Switched off, removed or cancelled while it waited in the queue.
      if (!_registered(plugin) || context.isCancelled) {
        throw ExtensionCancelled(id);
      }
      // Remembered failing meanwhile (Rulings 2F-28 and 2F-30): it fails here,
      // at its slot, without reaching the engine.
      if (plugin.failure case final failure?) throw failure;
      final engine = current.engine!;
      final request = engine.client.request(method, {
        ...params,
        'plugin': plugin.source.filePath,
        if (!person && _personMethods.contains(method)) 'ahead': true,
      }, parse: parse);
      final running = _Running(
        id,
        engine,
        request,
        person: person,
        mayHaveScreens: _personMethods.contains(method),
      );
      _running.add(running);
      unawaited(context.whenCancelled.then((_) => _giveUpCall(running)));
      Object failure;
      try {
        return await request.result;
      } on Object catch (error) {
        failure = error;
      } finally {
        running.answered = true;
        _running.remove(running);
      }
      if (!reloaded &&
          _forgotten(failure) &&
          _registered(plugin) &&
          !context.isCancelled) {
        // The engine forgot the plugin: one reload, then one more try.
        reloaded = true;
        _forget(plugin, current);
        current = await _loaded(plugin, context.scope);
        continue;
      }
      throw _failureOf(failure, id, bound: bound);
    }
  }

  /// Gives up on [running]: the engine is told to stop it. A person call
  /// force-closes its plugin's waiting screens on that engine too, which it
  /// may be held by, unless another person call of that plugin runs there,
  /// which may be held by them instead: those screens come from person calls
  /// alone (Ruling 2F-96). So does a `load` or a `loadLinks` that nobody waits
  /// for: an engine that doesn't know `ahead` opens them for that one too.
  void _giveUpCall(_Running running) {
    if (running.answered || running.givenUp) return;
    running.givenUp = true;
    unawaited(_cancel(running.request, () => !running.answered));
    if (!running.mayHaveScreens) return;
    for (final other in _running) {
      if (other.person &&
          !other.answered &&
          !other.givenUp &&
          other.plugin == running.plugin &&
          identical(other.engine, running.engine)) {
        return;
      }
    }
    _uiLink.closeWaitingScreens(running.plugin, running.engine.client);
  }

  /// Sends `cancel{id}` for [request]. A cancel that overtook its request,
  /// which the engine had not begun, answers false: it goes once more after
  /// 100 ms while [pending], then the request is let be, and runs to its end.
  Future<void> _cancel(Cs3Request request, bool Function() pending) async {
    if (await request.cancel()) return;
    await Future<void>.delayed(_cancelRetry);
    if (pending()) await request.cancel();
  }

  // -- Loads ------------------------------------------------------------------

  /// Loads [id], or gives what its load told when it is loaded, for 2H. A
  /// remembered failed load fails at once. [scope]'s cancel ends this wait
  /// at once, as [ExtensionCancelled]: the load goes on for its other
  /// waiters, and comes on [loads]. One cancelled already starts none.
  Future<CloudStreamLoad> load(ExtensionId id, {CallScope? scope}) async {
    final plugin = _usable(id);
    if (scope?.isCancelled ?? false) throw ExtensionCancelled(id);
    return (await _loaded(plugin, scope ?? CallScope())).result!;
  }

  /// Unloads [id] and loads it again on the engine, so its `load()` runs anew:
  /// what its settings saved applies (Ruling 2F-6). It forgets a remembered
  /// failure, and an out-of-memory incident, first (Ruling 2F-30).
  Future<CloudStreamLoad> reloadAfresh(ExtensionId id) async {
    final plugin = _plugins[id];
    if (_closed || !_enabled || plugin == null) throw ExtensionCancelled(id);
    plugin
      ..failure = null
      ..oomLatched = false;
    // The reload replaces what an unload once free would have let go.
    _unloadWhenFree.remove(id);
    _toReload.add(id);
    _startLoad(plugin, afresh: true);
    _endVideos(id);
    return (await _loaded(plugin, CallScope())).result!;
  }

  /// How often [id] was loaded again by [reloadAfresh], as after a change of
  /// its settings: one more each time that succeeded, just before
  /// [registryChanged] tells of it, and none when it failed. The first load of
  /// one that was unloaded with something done in its settings screen counts
  /// too: it is what applies that. With its source's
  /// version it says which code and settings its providers answer with. It
  /// only grows as long as the runtime lives, and is 0 for a plugin never
  /// reloaded, or unknown.
  int reloads(ExtensionId id) => _reloads[id] ?? 0;

  /// Whether [id] has a settings screen of its own: as its last load of this
  /// session told, else as its source keeps it, else as the version before it
  /// had (plan 6D-R8). Null when none of them knows, and for a plugin that
  /// isn't registered. It asks no engine. It can change with
  /// each [registryChanged].
  bool? hasSettings(ExtensionId id) {
    final plugin = _plugins[id];
    return plugin?.last?.hasSettings ??
        plugin?.source.hasSettings ??
        plugin?.source.hadSettings;
  }

  /// Unloads [id] now, in use or not; its next call loads it again.
  Future<void> unload(ExtensionId id) async {
    final plugin = _plugins[id];
    if (plugin == null) return;
    // Before its streams' holds end, which can bring the set back to the cap:
    // that must not unload it first, with nobody waiting here.
    final unloaded = _unload(plugin, why: 'asked to');
    _endVideos(id);
    await unloaded;
  }

  /// Every successful load, with its plugin.
  Stream<(ExtensionId, CloudStreamLoad)> get loads => _loads.stream;

  /// The app's CloudStream repositories changed (Ruling 2H-15): the running
  /// engine is told them again, through the web port. With no engine running
  /// nobody is, and none is started for it: the next one is told them as it
  /// starts.
  void repositoriesChanged() {
    if (!_closed) _webLink.repositoriesChanged();
  }

  /// The repositories the engine's plugins add (`repositoryAdded`), each with
  /// the registered plugin that added it when the engine names one (Ruling
  /// 2H-15). A broadcast stream, which ends at [close].
  Stream<CloudStreamRepositoryAdded> get repositoriesAdded => _added.stream;

  /// Each file the runtime lets go of, by its path, for 2H's catalog to delete
  /// when no installed row names it (Ruling 2H-15): an old version's once the
  /// plugin's calls have ended and its engine has answered the unload, and
  /// an unregistered plugin's once its engine has answered the unload; either
  /// at once when no engine holds it. Never while an unload of it the runtime
  /// sent, on its own or not, is unanswered (Ruling 2H-49). A path a
  /// registered plugin's file is at is never told. A broadcast stream, which
  /// ends at [close].
  Stream<String> get releasedFiles => _released.stream;

  /// The links the engine's plugins open, which the app opens itself (Ruling
  /// 2F-54), and the JVM engines' toasts and copies, as Android shows its own.
  /// Each is named after its registered plugin. A broadcast stream, which ends
  /// at [close].
  Stream<CloudStreamNotice> get notices => _noticeLink.notices;

  /// Loads the extractor-only plugins not loaded, one at a time, before a
  /// `loadLinks` (Ruling 2F-6): unloading a plugin takes its extractors with
  /// it. One that fails to load is left out. [scope]'s cancel, the call's,
  /// ends it at once, as [ExtensionCancelled]: the load under way goes on, and
  /// the rest don't start (Ruling 2F-96).
  Future<void> prepareLinks({CallScope? scope}) async {
    if (_closed || !_enabled) return;
    final wanted = [
      for (final plugin in _plugins.values)
        if (plugin.extractorOnly &&
            plugin.failure == null &&
            !(plugin.load?.succeeded == true && plugin.load!.usable))
          plugin,
    ];
    if (wanted.isEmpty) return;
    final waiting = scope ?? CallScope();
    // The links pend from here: the ones loaded first stay while the rest
    // load.
    _policy.linksStarted();
    try {
      for (final plugin in wanted) {
        if (waiting.isCancelled) throw ExtensionCancelled(plugin.id);
        if (!_registered(plugin) || plugin.failure != null) continue;
        try {
          await _loaded(plugin, waiting);
        } on Object {
          if (waiting.isCancelled) throw ExtensionCancelled(plugin.id);
          // Its own failure, remembered and logged by its load.
        }
      }
    } finally {
      _policy.linksEnded();
      _unloadDue();
    }
  }

  /// [plugin]'s links, for `CloudStreamProvider.loadStreams`: the
  /// extractor-only plugins not loaded load first ([prepareLinks], until
  /// [scope]'s cancel), then `loadLinks` runs with [params] as [call] runs
  /// it. The links pend from before those load to the call's end, so they
  /// stay in use all along (Ruling 2F-5): nothing that makes room or brings
  /// the set back to the cap (Ruling 2F-93) lets one go between its load and
  /// the call. [plugin] is in use as long, and its use ends after the links
  /// do, so it is the most recently used: the plugin played from is not the
  /// first the trim takes (Ruling 2F-99). A cancel while they load fails as
  /// [plugin]'s [ExtensionCancelled].
  @internal
  Future<Object?> callLinks(
    ExtensionId plugin,
    Map<String, Object?> params, {
    required CallScope scope,
    required CallPriority priority,
    required Duration engineBound,
    Cs3ResultParser? parse,
  }) async {
    _policy
      ..callStarted(plugin)
      ..linksStarted();
    try {
      try {
        await prepareLinks(scope: scope);
      } on ExtensionCancelled {
        throw ExtensionCancelled(plugin);
      }
      return await call(
        plugin,
        'loadLinks',
        params,
        scope: scope,
        priority: priority,
        engineBound: engineBound,
        parse: parse,
      );
    } finally {
      _policy
        ..linksEnded()
        ..callEnded(plugin);
      _unloadDue();
    }
  }

  /// [plugin]'s load, waited for: the one under way or done on the running
  /// engine, or a new one. A load a newer one replaced (a reload, or a new
  /// version's) hands its waiters to the newer one. [scope]'s cancel ends the
  /// wait, not the load. A remembered failure fails it, and starts no load;
  /// so does one an out-of-memory incident left while the load ran (Ruling
  /// 2F-30), even though the load itself succeeded.
  ///
  /// With [gate], a call's priority and timeout, a new load waits for room
  /// under the cap first, at [CloudStreamLoadGate] (Ruling 2F-93), and fails
  /// as the call would at its timeout (Ruling 2F-101). Never with a lane slot
  /// held: a call holding one would wait on the calls queued behind it.
  Future<_Load> _loaded(
    _Plugin plugin,
    CallScope scope, {
    ({CallPriority priority, Duration bound})? gate,
  }) async {
    while (true) {
      if (plugin.failure case final failure?) throw failure;
      final current = plugin.load;
      final _Load load;
      if (current != null && current.usable) {
        load = current;
      } else if (gate == null) {
        load = _startLoad(plugin, afresh: false);
      } else {
        if (!_registered(plugin)) throw ExtensionCancelled(plugin.id);
        if (!_gate.admits(plugin)) {
          final waited = await _gate.wait(
            plugin,
            gate.priority,
            scope,
            gate.bound,
          );
          if (waited == CloudStreamGateWait.cancelled) {
            throw ExtensionCancelled(plugin.id);
          }
          if (waited == CloudStreamGateWait.timedOut) {
            throw ExtensionTimedOut(plugin.id, gate.bound);
          }
          continue;
        }
        _makeRoom(plugin.id);
        load = _startLoad(plugin, afresh: false);
      }
      if (load.succeeded) return load;
      try {
        await _race(load.future, scope);
      } on _Stopped {
        throw ExtensionCancelled(plugin.id);
      } on Object {
        // A new version replaced it (Ruling 2F-96): on to the new one.
        if (load.superseded) continue;
        final newer = plugin.load;
        if (newer != null && !identical(newer, load) && newer.usable) continue;
        rethrow;
      }
      final newer = plugin.load;
      if (newer != null &&
          !identical(newer, load) &&
          newer.usable &&
          !newer.succeeded) {
        continue;
      }
      // Refused while it loaded: whoever waited hears it, as later calls do.
      if (plugin.failure case final failure?) throw failure;
      return load;
    }
  }

  _Load _startLoad(_Plugin plugin, {required bool afresh}) {
    final id = plugin.id;
    final load = _Load();
    plugin.load = load;
    // In use while it loads, as 2D's loads are (Ruling 2D-41): a reload of a
    // loaded plugin is never unloaded by the runtime's own choice meanwhile.
    // And under the cap, as a loaded plugin is (Ruling 2F-93).
    _policy.loadStarted(id);
    void ended() {
      _policy.loadEnded(id);
      _unloadDue();
    }

    load.future = _runLoad(plugin, load, afresh: afresh)
      ..then<void>((_) => ended(), onError: (Object _) => ended());
    return load;
  }

  /// One load of [plugin] on the engine: `loadPlugin`, or `reloadPlugin` when
  /// [afresh]. Room is made first.
  Future<CloudStreamLoad> _runLoad(
    _Plugin plugin,
    _Load load, {
    required bool afresh,
  }) async {
    final id = plugin.id;
    final source = plugin.source;
    final _Engine engine;
    try {
      engine = await _first(_engineNow(), load);
    } on Object catch (error, stack) {
      // The engine's start failed, not the plugin's load: it is not
      // remembered, and the next call starts the engine again.
      if (identical(plugin.load, load)) {
        plugin.load = null;
        _policy.unloaded(id);
      }
      Error.throwWithStackTrace(
        _failureOf(error, id, bound: _engineLoadBound),
        stack,
      );
    }
    load.engine = engine;
    try {
      if (!_wanted(plugin, load)) throw ExtensionCancelled(id);
      _makeRoom(id);
      final request = engine.client.request(
        afresh ? 'reloadPlugin' : 'loadPlugin',
        {'path': source.filePath, 'url': ?source.url},
        parse: _parseLoad,
      );
      load.request = request;
      _watchLate(id, load, request, engine, source.filePath);
      final watch = Stopwatch()..start();
      final backstop = Timer(
        _loadBackstop,
        () => _abandonLoad(plugin, load, ExtensionTimedOut(id, _loadBackstop)),
      );
      final _LoadAnswer answer;
      try {
        answer = (await _first(request.result, load))! as _LoadAnswer;
      } finally {
        backstop.cancel();
      }
      if (!_wanted(plugin, load)) {
        // Given up, switched off or removed as it answered: let it go. A
        // newer load of it keeps it.
        _unloadUnwanted(id, engine, source.filePath);
        throw ExtensionCancelled(id);
      }
      final result = CloudStreamLoad(
        version: source.version,
        providers: answer.providers,
        extractors: answer.extractors,
        hasSettings: answer.hasSettings,
        took: answer.ms == null
            ? watch.elapsed
            : Duration(milliseconds: answer.ms!),
      );
      load.result = result;
      plugin.last = result;
      // A new life, unless it ran out of memory while this load ran: then a
      // late event of that incident must not count as another.
      if (plugin.failure == null) plugin.oomLatched = false;
      _policy
        ..markExtractorOnly(id, plugin.extractorOnly)
        ..loaded(id);
      _armIdle();
      // Of one that ran out of memory meanwhile, the reload fails after all.
      if (plugin.failure == null && _toReload.remove(id)) {
        _reloads[id] = (_reloads[id] ?? 0) + 1;
      }
      if (!_loads.isClosed) _loads.add((id, result));
      // What providers() lists may differ from the stored list now.
      _registryChanged();
      return result;
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(
        _loadFailed(plugin, load, error, source),
        stack,
      );
    }
  }

  /// What [load] of [plugin] failed with. The failure of a load still wanted,
  /// in the plugin's own words or at the engine's own bound on a load, is
  /// remembered for the session with a `load` row (Rulings 2F-7 and 2F-28).
  /// Out of memory is remembered where it is told ([_outOfMemory]). A load
  /// given up (the 10-minute backstop) or cancelled is not.
  ExtensionFailure _loadFailed(
    _Plugin plugin,
    _Load load,
    Object error,
    CloudStreamPluginSource source,
  ) {
    final current = identical(plugin.load, load);
    if (current) {
      // A failed reload leaves nothing loaded either.
      plugin.load = null;
      _policy.unloaded(plugin.id);
    }
    final failure = _failureOf(
      error,
      plugin.id,
      bound: _engineLoadBound,
      where: 'load',
    );
    if ((failure is ExtensionFailed || failure is ExtensionTimedOut) &&
        current &&
        !load.givenUp &&
        plugin.failure == null &&
        identical(plugin.source, source) &&
        _registered(plugin)) {
      plugin.failure = failure;
      _warn('${plugin.id.label} failed to load: ${failure.message}');
      unawaited(_record(plugin.id, failure));
    }
    return failure;
  }

  /// Gives [load] up with [failure], which its waiters then fail with, and
  /// tells the engine to stop it. The engine's answer is watched for
  /// ([_watchLate]).
  void _abandonLoad(_Plugin plugin, _Load load, ExtensionFailure failure) {
    if (load.givenUp || load.succeeded) return;
    load._givenUp.complete(failure);
    if (identical(plugin.load, load)) {
      // A reload given up leaves nothing the runtime can count on: the engine's
      // answer, should it come, unloads what is left.
      plugin.load = null;
      _policy.unloaded(plugin.id);
    }
    final request = load.request;
    if (request != null && !load.answered) {
      unawaited(_cancel(request, () => !load.answered));
    }
  }

  /// Watches the engine's answer to [load]'s [request]. A load given up whose
  /// answer still comes, loaded or `Cancelled` (which doesn't say whether the
  /// plugin changed), is unloaded, so the engine and the runtime agree.
  void _watchLate(
    ExtensionId id,
    _Load load,
    Cs3Request request,
    _Engine engine,
    String path,
  ) {
    request.result.then<void>(
      (_) {
        load.answered = true;
        if (load.givenUp) _unloadUnwanted(id, engine, path);
      },
      onError: (Object error) {
        load.answered = true;
        if (load.givenUp &&
            error is Cs3EngineException &&
            error.type == _cancelledType) {
          _unloadUnwanted(id, engine, path);
        }
      },
    );
  }

  /// Unloads [path] from [engine], unless [id]'s registration wants it loaded
  /// (a newer load of it is under way or done).
  void _unloadUnwanted(ExtensionId id, _Engine engine, String path) {
    final current = _plugins[id];
    if (current?.load != null && _enabled && !_closed) return;
    unawaited(_unloadOnly(engine, (path: path, id: id)));
  }

  /// Unloads the least recently used plugins not in use, so that [incoming]
  /// fits under the cap (Ruling 2F-5). Fewer when the rest are in use.
  void _makeRoom(ExtensionId incoming) {
    for (final id in _policy.evictFor(incoming)) {
      final plugin = _plugins[id];
      if (plugin == null) {
        _policy.unloaded(id);
        continue;
      }
      unawaited(_unload(plugin, why: 'to make room for ${incoming.label}'));
    }
  }

  /// Unloads [plugin] now, from the runtime's books first, then from the
  /// engine; a load under way is given up. [always] sends the engine its
  /// unload even when the runtime holds no load of it (out of memory). Never
  /// fails: the engine's failure is logged.
  Future<void> _unload(
    _Plugin plugin, {
    String? why,
    bool always = false,
    String? path,
  }) async {
    final id = plugin.id;
    final load = plugin.load;
    _unloadWhenFree.remove(id);
    plugin.load = null;
    // The books agree whatever was held, so the idle tick can see them empty.
    _policy.unloaded(id);
    // Room for a call's load at the gate, maybe.
    _gate.pump();
    if (load == null && !always) return;
    if (load != null && !load.succeeded) {
      _abandonLoad(plugin, load, ExtensionCancelled(id));
    }
    final engine = load?.engine ?? _engine;
    if (engine == null || !engine.running) return;
    if (why != null) _info('${id.label} was unloaded: $why');
    await _unloadOnly(engine, (path: path ?? plugin.source.filePath, id: id));
  }

  /// What runs as a use ends (a call's, a load's, a screen's, a stream's, the
  /// links'): each plugin that ran out of memory unloads once nothing uses it,
  /// and so does an old version's file (Ruling 2F-96); the calls' loads at the
  /// gate that fit now start; and what passed the cap while in use comes back
  /// to it, least recently used first (Ruling 2F-93).
  void _unloadDue() {
    for (final id in _unloadWhenFree.toList()) {
      if (_policy.inUse(id)) continue;
      _unloadWhenFree.remove(id);
      final plugin = _plugins[id];
      if (plugin != null) unawaited(_unload(plugin, always: true));
    }
    for (final old in [..._oldFiles]) {
      if (_policy.inUse(old.id)) continue;
      _oldFiles.remove(old);
      if (!old.engine.running) {
        // It died, and the file went with it.
        _release(old.path);
        continue;
      }
      // A new version that loads at the same path replaces the old one in
      // the engine: unloading the path would unload the new one.
      final plugin = _plugins[old.id];
      if (plugin?.load case final current?
          when identical(current.engine ?? _engine, old.engine) &&
              _pathKey(plugin!.source.filePath) == _pathKey(old.path)) {
        continue;
      }
      _info('${old.id.label} was unloaded: a new version');
      unawaited(_unloadFile(old.engine, (path: old.path, id: old.id)));
    }
    _gate.pump();
    for (final id in _policy.overCap()) {
      final plugin = _plugins[id];
      if (plugin == null) {
        _policy.unloaded(id);
        continue;
      }
      unawaited(
        _unload(
          plugin,
          why: 'more than ${_policy.maxLoaded} plugins were loaded',
        ),
      );
    }
  }

  // -- Screens ----------------------------------------------------------------

  /// The screens the engine opens by itself (`uiOpened`), each for a window
  /// a plugin showed while the person waits on it (a title opening, its
  /// links): the app shows each, and nothing reloads after. Never a screen
  /// the app opened itself ([openSettings], [openPopups]), and never one twice.
  /// A broadcast stream, which ends at [close].
  Stream<CloudStreamUiSession> get waitingScreens => _uiLink.waitingScreens;

  /// Opens [id]'s own settings screen, loading the plugin first, and gives its
  /// session once the engine answers; its first windows may have come before.
  /// The screen keeps the plugin in use from before its load ends to its end.
  /// When it ends after the person's actions, or after the plugin asked to
  /// restart, the plugin reloads afresh ([reloadAfresh]), so what its settings
  /// saved applies, and the new load comes on [loads]. Fails typed: refused as
  /// [load] is, the engine's refusal (no screen, it threw),
  /// [ExtensionShowedNothing] when nothing showed, or [ExtensionTimedOut] when
  /// the engine doesn't answer within a minute. [scope]'s cancel ends the wait
  /// at once, as [ExtensionCancelled], during the load, which goes on, or the
  /// engine's open, whose screen is closed when it comes (plan 2H-7): until
  /// then the plugin stays in use.
  Future<CloudStreamUiSession> openSettings(
    ExtensionId id, {
    CallScope? scope,
  }) => _uiLink.openSettings(id, scope: scope);

  /// Opens [id]'s kept pop-ups as a screen, as its Support button does,
  /// loading the plugin first, as [openSettings] does; nothing reloads after.
  /// Fails as [openSettings] does, and when it has none kept; [scope]'s cancel
  /// ends the wait as there.
  Future<CloudStreamUiSession> openPopups(ExtensionId id, {CallScope? scope}) =>
      _uiLink.openPopups(id, scope: scope);

  /// Each plugin's kept pop-ups' titles, newest first, whenever they change
  /// (what its Support button offers): none once its engine stops, or it is
  /// updated or removed. A title is the plugin's words: shown, never logged. A
  /// broadcast stream, which ends at [close].
  Stream<(ExtensionId, List<String>)> get popupTitles => _uiLink.popupTitles;

  /// Where a screen of [id] opens: its plugin loaded, its engine, its file
  /// and its name. Refused as [load] is.
  Future<CloudStreamUiTarget> _screenTarget(ExtensionId id) async {
    final plugin = _usable(id);
    final load = await _loaded(plugin, CallScope());
    return (
      client: load.engine!.client,
      path: plugin.source.filePath,
      name: plugin.source.name,
    );
  }

  // -- Streams ----------------------------------------------------------------

  /// Holds the plugin whose interceptor [handle] names, for a stream that is
  /// about to play through it: from here to the hold's
  /// [CloudStreamVideoHold.close] it is in use, so only what the person does
  /// unloads it (removing, reloading or unloading it, or the switch). It may
  /// be another plugin than the one that gave the link. With [endpoint], for a
  /// player that can't take the interceptor itself, the hold has the engine's
  /// endpoint, which the engine starts for it; without, it has none. The
  /// engine keeps the handles used last, and a hold doesn't change that.
  /// Whoever asked closes the hold, also one that comes when its stream is no
  /// longer wanted: left open, it keeps the plugin loaded until the app ends.
  ///
  /// Null when there is nothing to hold, and the links load anew: closed or
  /// switched off; no engine runs (none is started for it: the handles went
  /// with the last one); the engine doesn't know [handle], fails, or hasn't
  /// answered within 5 s; or the plugin was unloaded meanwhile. Never fails.
  Future<CloudStreamVideoHold?> holdVideo(
    String handle, {
    required bool endpoint,
  }) async {
    final engine = _engine;
    if (_closed || !_enabled || engine == null || !engine.running) return null;
    final before = _loadedOn(engine);
    final Object? answer;
    try {
      answer = await engine.client
          .request('video', {'handle': handle, 'endpoint': endpoint})
          .result
          .timeout(_videoWait);
    } on Object catch (error) {
      if (engine.running) {
        // By its type alone: its words could name the handle.
        final type = error is Cs3EngineException
            ? error.type
            : error.runtimeType;
        _warn("a stream's plugin could not be held ($type)");
      }
      return null;
    }
    final (path, at) = switch (answer) {
      {
        'plugin': final String path,
        'port': final int port,
        'token': final String token,
      }
          when endpoint =>
        (path, CloudStreamVideoEndpoint(port: port, token: token)),
      {'plugin': final String path} when !endpoint => (path, null),
      _ => (null, null),
    };
    if (path == null) return null;
    // Nothing is waited for from here on: what is loaded now is in use before
    // anything can unload it. It must be the load from before the question,
    // since the answer can be older than a reload, which dropped the handle.
    final key = _pathKey(path);
    final file = _loadedOn(engine)[key];
    if (file == null || file != before[key] || !_registered(file.plugin)) {
      return null;
    }
    final hold = CloudStreamVideoHold._(this, file.plugin.id, at);
    _videos.add(hold);
    _policy.sessionOpened(file.plugin.id);
    return hold;
  }

  /// What is loaded on [engine], by its file's path ([_pathKey]): the plugins,
  /// and the old versions still in use, whose handles are good until they go.
  Map<String, ({_Plugin plugin, _Load load})> _loadedOn(_Engine engine) => {
    for (final old in _oldFiles)
      if (_plugins[old.id] case final plugin?
          when identical(old.engine, engine))
        _pathKey(old.path): (plugin: plugin, load: old.load),
    for (final plugin in _plugins.values)
      if (plugin.load case final load?
          when load.succeeded && identical(load.engine, engine))
        _pathKey(plugin.source.filePath): (plugin: plugin, load: load),
  };

  /// Gives [hold]'s count back, once, whichever ends it first: its stream or
  /// [_endVideos].
  void _endVideo(CloudStreamVideoHold hold) {
    if (!_videos.remove(hold)) return;
    _policy.sessionClosed(hold._plugin);
    _unloadDue();
  }

  /// Ends the holds of [id]'s streams, or all of them, as what they play
  /// through goes: a stream that hasn't noticed yet keeps nothing of the
  /// plugin's next life in use.
  void _endVideos([ExtensionId? id]) {
    for (final hold in [..._videos]) {
      if (id == null || hold._plugin == id) _endVideo(hold);
    }
  }

  // -- The switch -------------------------------------------------------------

  /// Follows CloudStream's switch (Ruling 2F-11). Off ends the calls in the
  /// engine, ends the plugins' screens as `unloaded`, unloads every plugin,
  /// and refuses calls as [ExtensionCancelled] until it is on again. The
  /// refusal is at once; the returned future waits for the engine's unloads
  /// for 10 s at most (Ruling 2F-31). A change of the switch fires
  /// [registryChanged], at once, though [providers] and [sources] list the
  /// same either way: a reader takes the switch from its preference.
  Future<void> setEnabled(bool enabled) async {
    if (_closed || enabled == _enabled) return;
    _enabled = enabled;
    _registryChanged();
    if (enabled) {
      _info('CloudStream is on');
      return;
    }
    for (final running in [..._running]) {
      _giveUpCall(running);
    }
    _uiLink.switchedOff();
    // The calls at the gate are refused.
    _gate.pump();
    final unloads = [
      for (final plugin in [..._plugins.values])
        if (plugin.load != null) _unload(plugin),
    ];
    _endVideos();
    _info('CloudStream is off: ${_count(unloads.length, 'plugin')} unloaded');
    // The engine's unload waits on a running load and on the plugin's own
    // code: 10 s at most here (Ruling 2F-31). The rest go on, and log their
    // failures.
    await Future.wait(unloads).timeout(
      _switchWait,
      onTimeout: () {
        _warn(
          'CloudStream is off; the engine has not answered every unload in '
          '${durationText(_switchWait)}, and those go on',
        );
        return const <void>[];
      },
    );
  }

  // -- Signals ----------------------------------------------------------------

  /// Whether a person waits on a call: a `load` or a `loadLinks` above
  /// `background` is in flight, counted as v2 counted it, from the call's start
  /// (its plugin's load included) to its end.
  bool get personWaiting => _calls.any((call) => call.person);

  /// [personWaiting] for a web request that comes now (plan 4A, Ruling
  /// 4A-R7): null when nobody waits, else what says later whether they still
  /// do. The engine doesn't say which call sent a request, so it counts as
  /// waited for while any person's call in flight now still is; one that
  /// starts later doesn't count.
  bool Function()? _personWaitingNow() {
    if (!personWaiting) return null;
    final waiting = [
      for (final call in _calls)
        if (call.person) call,
    ];
    return () => waiting.any(_calls.contains);
  }

  /// Which provider a bot check on [url] belongs to, by its id
  /// ([CloudStreamProviderId]), as v2 filed it: the provider in flight whose
  /// site [url] is on, else the only provider in flight, else none in
  /// particular (`cs3`).
  ///
  /// With the web port (Ruling 2F-44), a site is the port's
  /// ([CloudStreamWeb.siteOf]), and a provider whose site moved to [url]'s
  /// counts too, by the moves in [CloudStreamWeb.clearances]: v2's
  /// `cloudStreamCheckSource`. Without one, a site is the host without
  /// `www.`, and moves are unknown.
  String checkSourceFor(String url) {
    final running = [
      for (final call in _calls)
        if (call.provider case final provider?)
          (provider: provider, mainUrl: call.mainUrl),
    ];
    final web = _web;
    if (web == null) {
      return cloudStreamCheckSource(
        url,
        running,
        siteOf: (address) => _siteOf(Uri.tryParse(address)?.host ?? ''),
      );
    }
    return cloudStreamCheckSource(
      url,
      running,
      siteOf: web.siteOf,
      moves: cloudStreamMovesOf(web.clearances()),
    );
  }

  /// The engine's Java heap, or null when no engine runs (none is started for
  /// it) or it doesn't answer within 5 s.
  Future<Cs3Memory?> memory() async {
    final engine = _engine;
    if (_closed || engine == null || !engine.running) return null;
    try {
      final memory = await engine.client.memory().timeout(_memoryWait);
      _maxMemoryMb = memory.maxMb;
      return memory;
    } on Object {
      return null;
    }
  }

  // -- The runtime's hooks ----------------------------------------------------

  @override
  String get name => 'cloudstream';

  /// Lets go of memory as [level] asks, and returns at once: the engine's work
  /// runs on.
  /// - **`critical`** unloads every plugin not in use, then asks the engine
  ///   for a full collection.
  /// - **`background`** frees nothing: it is no sign the process is going
  ///   (overview §2).
  @override
  void onMemoryPressure(MemoryPressureLevel level) {
    switch (level) {
      case MemoryPressureLevel.background:
        return;
      case MemoryPressureLevel.critical:
        _freeForPressure();
    }
  }

  void _freeForPressure() {
    if (_closed) return;
    final unloads = <Future<void>>[];
    for (final id in _policy.onCritical()) {
      final plugin = _plugins[id];
      if (plugin == null) {
        _policy.unloaded(id);
        continue;
      }
      unloads.add(_unload(plugin));
    }
    if (_policy.empty) _stopIdle();
    _info('memory pressure: ${_count(unloads.length, 'plugin')} unloaded');
    unawaited(Future.wait(unloads).then((_) => _collect()));
  }

  /// The app left the foreground. Nothing is held back: the scheduler's pause
  /// holds background calls, and the idle tick runs on.
  @override
  void pause() {}

  /// The app is back. Nothing was held back.
  @override
  void resume() {}

  /// Closes the engine's client and refuses later calls as
  /// [ExtensionCancelled]. Calls in flight end so too. The engine's listeners
  /// close: the web port's changes are no longer heard, and [notices] ends.
  /// [registryChanged] ends at once.
  ///
  /// An engine that outlives its client (Android's and iOS's, the process's)
  /// is first told to close the runtime's screens and unload what it loaded,
  /// 10 s at most (Ruling 2F-95): the runtime that follows knows none of it.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    // Its readers hear the end; the close waits for none of them.
    unawaited(_changes.close());
    _stopIdle();
    final engine = _engine;
    final leaving =
        engine != null && engine.running && engine.client.processWide
        ? _processEngine.leave(
            screens: _uiLink.closeScreensOn(engine.client),
            files: _filesOn(engine),
            unload: (file) => _unloadOnly(engine, file),
          )
        : null;
    // Begun first, waited for last.
    final listenersClosing = [
      for (final listener in _listeners) _closeListener(listener),
    ];
    for (final plugin in _plugins.values) {
      final load = plugin.load;
      if (load != null && !load.succeeded) {
        _abandonLoad(plugin, load, ExtensionCancelled(plugin.id));
      }
    }
    // The calls at the gate are refused.
    _gate.pump();
    _engine = null;
    final starting = _starting;
    if (leaving != null) await leaving;
    if (engine != null) await _closeEngine(engine);
    if (starting != null) {
      // It sees the runtime closed, and closes its client itself.
      await starting.then<void>((_) {}, onError: (Object _) {});
    }
    await Future.wait(listenersClosing);
    await _loads.close();
    await _added.close();
    await _released.close();
  }

  /// What this runtime loaded on [engine], an old version's file included,
  /// each path once: what a close leaves of it (Ruling 2F-95).
  List<CloudStreamEngineFile> _filesOn(_Engine engine) => [
    for (final MapEntry(key: path, value: id) in <String, ExtensionId>{
      for (final plugin in _plugins.values)
        if (plugin.load case final load?
            when identical(load.engine ?? engine, engine))
          plugin.source.filePath: plugin.id,
      for (final old in _oldFiles)
        if (identical(old.engine, engine)) old.path: old.id,
    }.entries)
      (path: path, id: id),
  ];

  /// Closes [listener]; its failure is logged.
  Future<void> _closeListener(CloudStreamEngineListener listener) async {
    try {
      await listener.close();
    } on Object catch (error) {
      _warn('an engine listener did not close (${error.runtimeType})');
    }
  }

  // -- The idle tick ----------------------------------------------------------

  void _armIdle() {
    if (_closed || _idleTimer != null) return;
    _idleTimer = Timer.periodic(_idleTick, (_) => _idleLook());
  }

  void _stopIdle() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  /// Unloads the plugins unused for the idle time. Once nothing is loaded, the
  /// tick stops and the engine collects, once.
  void _idleLook() {
    if (_closed) return _stopIdle();
    final unloads = <Future<void>>[];
    for (final id in _policy.idleExpired()) {
      final plugin = _plugins[id];
      if (plugin == null) {
        _policy.unloaded(id);
        continue;
      }
      unloads.add(
        _unload(plugin, why: 'idle for ${durationText(_policy.idleUnload)}'),
      );
    }
    if (!_policy.empty) return;
    _stopIdle();
    unawaited(Future.wait(unloads).then((_) => _collect()));
  }

  /// Asks the engine for a full collection: on the JVM engines the heap then
  /// shrinks (Rulings 2F-1 and 2F-15).
  Future<void> _collect() async {
    final engine = _engine;
    if (_closed || engine == null || !engine.running) return;
    try {
      final memory = await engine.client.gc();
      _maxMemoryMb = memory.maxMb;
      _info(
        'the CloudStream engine collected: ${memory.usedMb} of '
        '${memory.maxMb} MB in use',
      );
    } on Object catch (error) {
      if (engine.running) {
        _warn('the CloudStream engine did not collect (${_describe(error)})');
      }
    }
  }

  // -- The engine -------------------------------------------------------------

  /// The running engine, started when there is none. A start under way is
  /// waited for, what it tells the new engine included, so no call goes
  /// before that (Ruling 2F-41).
  Future<_Engine> _engineNow() {
    final starting = _starting;
    if (starting != null) return starting;
    final current = _engine;
    if (current != null && current.running) return Future.value(current);
    // Dead, before its exit was heard.
    if (current != null) _onExit(current);
    final start = _start();
    _starting = start;
    // Not remembered: a later call starts it again.
    unawaited(
      start.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
        if (identical(_starting, start)) _starting = null;
      }),
    );
    return start;
  }

  Future<_Engine> _start() async {
    final client = await _startEngine();
    if (_closed) {
      await _closeEngine(_Engine(client));
      throw StateError('the CloudStream runtime was closed');
    }
    final engine = _Engine(client);
    engine.events = client.events.listen(
      (event) => _onEvent(engine, event),
      onError: (Object _) {},
    );
    _engine = engine;
    unawaited(client.exited.then((_) => _onExit(engine)));
    // A new engine is told what it needs before any call: here, what a
    // runtime before this one left in it (Ruling 2F-95), and its listeners'
    // sends (Ruling 2F-41).
    await _hello(engine);
    _info('the CloudStream engine started');
    for (final listener in _listeners) {
      try {
        await listener.engineStarted(client);
      } on Object catch (error) {
        _warn(
          'an engine listener failed as the engine started '
          '(${error.runtimeType})',
        );
      }
    }
    return engine;
  }

  /// Asks [engine] its `hello`, and unloads every registered plugin first
  /// when a runtime before this one left plugins in it (Ruling 2F-95):
  /// [CloudStreamProcessEngine.hello].
  Future<void> _hello(_Engine engine) => _processEngine.hello(
    engine.client,
    maxMemory: (limit) => _maxMemoryMb = limit,
    registered: () => [
      for (final plugin in _plugins.values)
        (path: plugin.source.filePath, id: plugin.id),
    ],
    unload: (file) => _unloadOnly(engine, file),
  );

  Future<void> _closeEngine(_Engine engine) async {
    await engine.events?.cancel();
    try {
      await engine.client.close();
    } on Object catch (error) {
      _warn('the CloudStream engine did not close (${error.runtimeType})');
    }
  }

  /// [engine] stopped: its plugins went with it, and the next call starts
  /// another. One that stopped by itself is reported.
  void _onExit(_Engine engine) {
    unawaited(engine.events?.cancel());
    if (!identical(_engine, engine)) return;
    _engine = null;
    for (final listener in _listeners) {
      try {
        listener.engineStopped(engine.client);
      } on Object catch (error) {
        _warn('an engine listener failed on its stop (${error.runtimeType})');
      }
    }
    var lost = 0;
    for (final plugin in _plugins.values) {
      final load = plugin.load;
      if (load != null && identical(load.engine, engine)) {
        plugin.load = null;
        lost++;
      }
      // Nothing loaded is left; a load under way on a newer engine isn't yet.
      if (plugin.load?.succeeded != true) _policy.unloaded(plugin.id);
    }
    _endVideos();
    if (_policy.empty) _stopIdle();
    // Room for the calls' loads at the gate, on the next engine.
    _gate.pump();
    if (_closed) return;
    // The client's own reason, whatever was pending (Ruling 2F-32): the
    // desktops' exit code and last error lines, which can quote plugins' logs.
    final reason = switch (engine.client.stopReason) {
      null => '',
      final why => ': ${_engineWords(why, max: 300)}',
    };
    final stopped = 'the CloudStream engine stopped$reason';
    _warn(
      '$stopped; ${_count(lost, 'plugin')} went with it, and the next call '
      'starts another',
    );
    // A worker that died is the client's to report, through its
    // onWorkerError, with the worker's own error and stack: reported once
    // (Ruling 2F-49).
    if (engine.client.workerDied) return;
    try {
      _reportError?.call('cs3-engine', StateError(stopped), null);
    } on Object catch (error) {
      _warn("the engine's stop could not be reported (${error.runtimeType})");
    }
  }

  /// An event of [engine]: the runtime's own first, then every listener's
  /// turn. An earlier engine's events are not heard.
  void _onEvent(_Engine engine, Map<String, dynamic> event) {
    if (!identical(_engine, engine)) return;
    try {
      switch (event['event']) {
        case 'outOfMemory':
          _onOutOfMemoryEvent(event);
        case 'repositoryAdded':
          _onRepositoryAdded(event);
      }
    } on Object catch (error) {
      _warn('an engine event could not be read (${error.runtimeType})');
    }
    for (final listener in _listeners) {
      try {
        listener.onEvent(engine.client, event);
      } on Object catch (error) {
        _warn('an engine event could not be read (${error.runtimeType})');
      }
    }
  }

  /// A plugin added a repository: it comes on [repositoriesAdded], with the
  /// registered plugin at the event's path. One the engine gives no address
  /// for is left out, with a line that names its plugin alone.
  void _onRepositoryAdded(Map<String, dynamic> event) {
    final url = event['url'];
    final id = _idOf(event['plugin']);
    if (url is! String || url.isEmpty) {
      _warn(
        '${id?.label ?? 'a plugin not registered'} added a repository with '
        'no address',
      );
      return;
    }
    final name = event['name'];
    if (_added.isClosed) return;
    _added.add(
      CloudStreamRepositoryAdded(
        url: url,
        name: name is String ? name : null,
        plugin: id,
      ),
    );
  }

  void _onOutOfMemoryEvent(Map<String, dynamic> event) {
    final where = event['where'] is String ? event['where'] as String : '?';
    final reported = event['maxMemoryMb'];
    if (reported is num) _maxMemoryMb = reported.toInt();
    final id = _idOf(event['plugin']);
    if (id == null) {
      _warn(
        'the CloudStream engine ran out of memory ($where), in no registered '
        'plugin it could name',
      );
      return;
    }
    _outOfMemory(id, _maxMemoryMb ?? 0, where);
  }

  /// [id] ran out of memory, at [limitMb] (Rulings 2F-7 and 2F-30), and the
  /// failure it is remembered by. Once per incident, which a call's error and
  /// the engine's event both tell: a `load` row with the app version, the
  /// failure remembered for the session (later calls and loads fail at once
  /// with it, until a reload or a changed source), and an unload once its
  /// running calls end.
  ExtensionOutOfMemory _outOfMemory(ExtensionId id, int limitMb, String where) {
    final plugin = _plugins[id];
    final known = plugin?.failure;
    if (plugin == null || plugin.oomLatched) {
      return known is ExtensionOutOfMemory
          ? known
          : ExtensionOutOfMemory(id, limitMb);
    }
    plugin.oomLatched = true;
    final failure = ExtensionOutOfMemory(id, limitMb);
    plugin.failure ??= failure;
    _warn(
      '${id.label} ran out of memory (limit $limitMb MB, where: $where); it '
      'is refused until it is reloaded, and unloads once nothing uses it',
    );
    unawaited(_record(id, failure));
    if (_policy.inUse(id)) {
      _unloadWhenFree.add(id);
    } else {
      unawaited(_unload(plugin, always: true));
    }
    return failure;
  }

  /// Unloads [file] from [engine], its failure logged by its plugin's label,
  /// and keeps it in [_unloading] until the engine has answered. Never fails.
  Future<void> _unloadOnly(_Engine engine, CloudStreamEngineFile file) {
    final sent = _send(engine, 'unloadPlugin', {
      'path': file.path,
    }, '${file.id.label}: its unload');
    final key = _pathKey(file.path);
    final before = _unloading[key];
    final Future<void> pending = before == null
        ? sent
        : Future.wait([before, sent]);
    _unloading[key] = pending;
    unawaited(
      pending.whenComplete(() {
        if (identical(_unloading[key], pending)) _unloading.remove(key);
      }),
    );
    return sent;
  }

  /// Unloads [file], a file let go of, from [engine], and tells
  /// [releasedFiles] of it once the engine has answered. Never fails.
  Future<void> _unloadFile(_Engine engine, CloudStreamEngineFile file) async {
    await _unloadOnly(engine, file);
    _release(file.path);
  }

  /// Tells [releasedFiles] that no engine of this runtime holds [path] any
  /// more, once the unloads of it in flight have been answered (Ruling
  /// 2H-49), unless a registered plugin's file is at [path] then: that one is
  /// in use.
  void _release(String path) {
    if (_released.isClosed) return;
    final key = _pathKey(path);
    if (_unloading[key] case final pending?) {
      unawaited(pending.then((_) => _release(path)));
      return;
    }
    if (_byPath.containsKey(key)) return;
    _released.add(path);
  }

  /// Sends [method] with [params] to [engine], and logs its failure as [what].
  /// Never fails.
  Future<void> _send(
    _Engine engine,
    String method,
    Map<String, Object?> params,
    String what,
  ) async {
    if (!engine.running) return;
    try {
      await engine.client.request(method, params).result;
    } on Object catch (error) {
      if (engine.running) _warn('$what failed (${_describe(error)})');
    }
  }

  // -- Failures ---------------------------------------------------------------

  /// What [error], an engine call's or a load's ([where]) for [id], fails it
  /// with. [bound] is the engine's own timeout for it.
  ExtensionFailure _failureOf(
    Object error,
    ExtensionId id, {
    required Duration bound,
    String where = 'call',
  }) {
    if (_closed || !_enabled || _plugins[id] == null) {
      return ExtensionCancelled(id);
    }
    if (error is ExtensionFailure) return error;
    // The engine or its worker died; [_onExit] logs why, from the client.
    if (error is StateError) return ExtensionCrashed(id, 'engine');
    if (error is! Cs3EngineException) {
      return ExtensionFailed(
        id,
        'the engine could not be asked (${error.runtimeType})',
        isOurs: true,
      );
    }
    if (error.outOfMemory || error.type == _outOfMemoryType) {
      if (error.maxMemoryMb case final limit?) _maxMemoryMb = limit;
      return _outOfMemory(id, _maxMemoryMb ?? 0, where);
    }
    return switch (error.type) {
      _timeoutType => ExtensionTimedOut(id, bound),
      _cancelledType => ExtensionCancelled(id),
      // A parser's throw: its message is the error's type only.
      _parseErrorType => ExtensionFailed(
        id,
        "the engine's answer could not be read (${error.message})",
        isOurs: true,
      ),
      _refusalType => ExtensionFailed(id, error.message, isOurs: true),
      _ => ExtensionFailed(
        id,
        cloudStreamWords(
          error.message.isEmpty ? error.type : error.message,
          scrub: (text) => _uiLink.withoutTyped(id, text),
        ),
      ),
    };
  }

  /// What a part of an answer of [id]'s fails with, whose error the engine sent
  /// inside the answer as [words] alone, a home's section: typed and cleaned as
  /// a failed call's. [bound] is the engine's own timeout for the part.
  @internal
  ExtensionFailure failureInAnswer(
    ExtensionId id,
    String words, {
    required Duration bound,
  }) => _failureOf(
    Cs3EngineException(
      _timeoutWords.hasMatch(words) ? _timeoutType : 'Exception',
      words,
    ),
    id,
    bound: bound,
  );

  /// Keeps [failure], which ended [id]'s load or its memory, as its `load` row;
  /// with [ifNone] only when it has none.
  Future<void> _record(
    ExtensionId id,
    ExtensionFailure failure, {
    bool ifNone = false,
  }) async {
    try {
      await _failures.record(
        id,
        ExtensionFailureKinds.load,
        storedLoadFailure(failure),
        appVersion: _appVersion,
        ifNone: ifNone,
      );
    } on Object catch (error) {
      _warn('${id.label}: its failure row failed (${error.runtimeType})');
    }
  }

  // -- Helpers ----------------------------------------------------------------

  /// [id]'s plugin, for a call or a load: refused as [ExtensionCancelled]
  /// while switched off, closed or unregistered; a remembered failed load
  /// fails at once.
  _Plugin _usable(ExtensionId id) {
    final plugin = _plugins[id];
    if (_closed || !_enabled || plugin == null) throw ExtensionCancelled(id);
    if (plugin.failure case final failure?) throw failure;
    return plugin;
  }

  /// Whether [plugin] may still run: registered, switched on, not closed.
  bool _registered(_Plugin plugin) =>
      !_closed &&
      _enabled &&
      !plugin.removed &&
      identical(_plugins[plugin.id], plugin);

  /// Whether [load] is still the one [plugin] waits for.
  bool _wanted(_Plugin plugin, _Load load) =>
      _registered(plugin) && !load.givenUp && identical(plugin.load, load);

  /// The engine has forgotten [plugin]'s load.
  void _forget(_Plugin plugin, _Load load) {
    if (!identical(plugin.load, load)) return;
    plugin.load = null;
    _policy.unloaded(plugin.id);
  }

  static bool _forgotten(Object error) =>
      error is Cs3EngineException &&
      error.message.contains('no loaded provider');

  ExtensionId? _idOf(Object? path) =>
      path is String ? _byPath[_pathKey(path)] : null;

  /// The name of the registered plugin whose file is [path], for a notice.
  String? _nameOf(String path) => _plugins[_idOf(path)]?.source.name;

  /// A path as the engine and the store both spell it (v2's `pathKey`).
  static String _pathKey(String path) => path.replaceAll(r'\', '/');

  /// The home address of [plugin]'s provider named [provider], for
  /// [checkSourceFor].
  static String _mainUrlOf(_Plugin plugin, Object? provider) {
    if (provider is! String) return '';
    for (final info in plugin.last?.providers ?? plugin.source.providers) {
      if (info.name == provider) return info.mainUrl;
    }
    return '';
  }

  /// The site a host is on, for [checkSourceFor]: the host without `www.`.
  static String _siteOf(String host) {
    final lower = host.toLowerCase();
    return lower.startsWith('www.') ? lower.substring(4) : lower;
  }

  /// [error] as a log line may quote it: an engine's message redacted and cut.
  String _describe(Object error) => switch (error) {
    Cs3EngineException(:final type, :final message) => _engineWords(
      '$type: $message',
      max: 200,
    ),
    StateError(:final message) => _engineWords(message, max: 200),
    _ => '${error.runtimeType}',
  };

  /// [text], the engine's own words, which can quote any plugin's: without what
  /// was typed into the screens of any, redacted, and cut to [max].
  String _engineWords(String text, {required int max}) =>
      cloudStreamWords(text, max: max, scrub: _uiLink.withoutAnyTyped);

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  void _info(String line) {
    try {
      _log?.call(line);
    } on Object {
      // A log that throws must not stop the runtime.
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

/// [work]'s outcome, unless [load] is given up first, which fails it with the
/// give-up's failure.
Future<T> _first<T>(Future<T> work, _Load load) {
  final outcome = Completer<T>();
  work.then<void>(
    (value) {
      if (!outcome.isCompleted) outcome.complete(value);
    },
    onError: (Object error, StackTrace stack) {
      if (!outcome.isCompleted) outcome.completeError(error, stack);
    },
  );
  load._givenUp.future.then<void>((failure) {
    if (!outcome.isCompleted) outcome.completeError(failure);
  });
  return outcome.future;
}

/// [work]'s outcome, unless [scope] is cancelled first, which fails it with
/// [_Stopped]. The wait hangs on a child scope of its own, detached after.
Future<T> _race<T>(Future<T> work, CallScope scope) {
  if (scope.isCancelled) return Future.error(const _Stopped());
  final wait = CallScope(parent: scope);
  final outcome = Completer<T>();
  work.then<void>(
    (value) {
      if (!outcome.isCompleted) outcome.complete(value);
    },
    onError: (Object error, StackTrace stack) {
      if (!outcome.isCompleted) outcome.completeError(error, stack);
    },
  );
  wait.whenCancelled.then<void>((_) {
    if (!outcome.isCompleted) outcome.completeError(const _Stopped());
  });
  return outcome.future.whenComplete(wait.detach);
}

/// A wait whose scope was cancelled.
final class _Stopped implements Exception {
  const _Stopped();
}

/// What `loadPlugin` and `reloadPlugin` answer, as the worker reads it.
typedef _LoadAnswer = ({
  List<CloudStreamProviderInfo> providers,
  int extractors,
  bool? hasSettings,
  int? ms,
});

/// Reads a load's answer in the client's worker (a [Cs3ResultParser]). A
/// provider the engine couldn't describe without its name is left out.
_LoadAnswer _parseLoad(Map<String, dynamic> result) => (
  providers: [
    for (final provider in (result['providers'] as List?) ?? const [])
      if (provider is Map<String, dynamic> && provider['name'] is String)
        CloudStreamProviderInfo.fromJson(provider),
  ],
  extractors: (result['extractors'] as num?)?.toInt() ?? 0,
  hasSettings: result['hasSettings'] as bool?,
  ms: (result['ms'] as num?)?.toInt(),
);

/// One engine the runtime started.
final class _Engine {
  _Engine(this.client);

  final Cs3Client client;
  StreamSubscription<Map<String, dynamic>>? events;

  bool get running => client.isRunning;
}

/// One registered plugin.
final class _Plugin {
  _Plugin(this.source);

  CloudStreamPluginSource source;

  ExtensionId get id => source.id;

  /// Its load on the engine: under way, or done. Null when not loaded.
  _Load? load;

  /// Why it is refused for the session (Rulings 2D-46, 2F-28 and 2F-30): a
  /// load that failed in its own words or at the engine's own bound, or an
  /// out-of-memory failure. Cleared by a reload or a changed source.
  ExtensionFailure? failure;

  /// What its last load in this session told.
  CloudStreamLoad? last;

  /// It ran out of memory since it last loaded.
  bool oomLatched = false;

  /// It was unregistered.
  bool removed = false;

  /// It only contributes link extractors, as its last load or its source says.
  bool get extractorOnly {
    final last = this.last;
    if (last == null) return source.extractorOnly;
    return last.providers.isEmpty && last.extractors > 0;
  }
}

/// One load of a plugin.
final class _Load {
  late final Future<CloudStreamLoad> future;

  /// The engine it runs on, once started.
  _Engine? engine;
  Cs3Request? request;

  /// What it told, once it succeeded.
  CloudStreamLoad? result;

  /// Whether the engine has answered it.
  bool answered = false;

  /// A new version of its plugin replaced it (Ruling 2F-96): its waiters move
  /// on to the new one.
  bool superseded = false;

  /// Completes when the runtime gives it up, with what its waiters fail with.
  final _givenUp = Completer<ExtensionFailure>();

  bool get succeeded => result != null;
  bool get givenUp => _givenUp.isCompleted;

  /// Whether calls can still use it: not given up, and its engine running.
  bool get usable => !givenUp && (engine?.running ?? true);
}

/// One request the engine runs for a call.
final class _Running {
  _Running(
    this.plugin,
    this.engine,
    this.request, {
    required this.person,
    required this.mayHaveScreens,
  });

  final ExtensionId plugin;
  final _Engine engine;
  final Cs3Request request;

  /// It is a person's call (`load`, `loadLinks`, above `background`): the
  /// engine's waiting screens come from these alone.
  final bool person;

  /// It is a `load` or a `loadLinks`, whoever asked for it.
  final bool mayHaveScreens;
  bool answered = false;
  bool givenUp = false;
}

/// One call in flight, for [CloudStreamRuntime.personWaiting] and
/// [CloudStreamRuntime.checkSourceFor].
final class _Call {
  _Call({required this.person, required this.provider, required this.mainUrl});

  /// Whether a person waits for it, as for a title or its links.
  final bool person;

  /// The id of the provider it calls, when it names one.
  final String? provider;

  /// That provider's home address.
  final String mainUrl;
}
