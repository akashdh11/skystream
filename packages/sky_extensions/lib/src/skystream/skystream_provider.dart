/// SkyStream's providers on the JS pool (plan 2D-12): one plugin namespace's
/// six exports, called as v2 called them, with their results parsed in the
/// worker.
library;

import 'dart:async';

import 'package:sky_core/sky_core.dart'
    show ExtensionId, MultimediaItem, StreamResult, SubtitleFile;

import '../js/js_pool.dart';
import '../js/ports.dart';
import '../js/protocol.dart';
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'skystream_models.dart';
import 'skystream_plugin_source.dart';
import 'skystream_results.dart';
import 'skystream_slot.dart';
import 'skystream_wrapper.dart';
import 'special_addresses.dart';

/// One namespace of a SkyStream plugin on the pool: v2's `JsBasedProvider`.
///
/// **The calls** are v2's: the arguments, then `cb` last (facts §4.1). The
/// plugin answers through `cb`, by returning a value, or by returning a
/// promise.
/// - `search` is called `(query, cb)`, or `(query, 1, cb)` when the export
///   declares three parameters or more (Ruling 2D-12c, in the wrapper).
/// - The void sentinel, the `success` envelope and the error envelope are
///   unwrapped as v2 did (facts §3.6). An error envelope fails the call as
///   [ExtensionFailed] with the plugin's message, v2's `JsPluginException`.
/// - The caps are v2's: 5,000 items in a list and in each home section, 200
///   streams, and the first 100 settings. Streams resolve 8 at a time.
///
/// **Where the work runs.** Each result is parsed in the worker, into
/// `sky_core` entities (Rulings 2D-13 and 2D-42): only they cross back. The
/// special addresses (`magic_m3u8:`, `MAGIC_PROXY_v1`, `MAGIC_PROXY:`,
/// `MAGIC_PROXY_v2`) are decoded there too, and resolved here through
/// [StreamAddresses], with the site's clearance merged (facts §4.6).
///
/// **Failures are typed.** A call fails with its [ExtensionFailure]: the
/// plugin's error, a parse that failed, a timeout, a cancel, a crash. v2 gave
/// an empty list or a placeholder item for most of these instead.
///
/// **Its code** comes at its first call ([SkyStreamPluginSource.loadScript]:
/// a plugin in its folder reads its `plugin.js` then, off the UI isolate),
/// and is wrapped once. The provider keeps the wrapper, and the source keeps
/// nothing (Ruling 2H-2). A `plugin.js` that cannot be read fails the call as
/// [ExtensionFailed], and the next call reads it again.
///
/// **The scope.** [load] and [loadStreams] mark their namespace as having a
/// person waiting while they run, so a bot check or captcha they meet may ask
/// the person (the bridge reads the open calls' exports, Ruling 2D-23). In the
/// [CallPriority.background] nobody waits for them, as for the streams of the
/// next episode while this one plays: they ask nobody (Task 4B-10).
///
/// **Priorities and timeouts** (Ruling 2D-43). Each method takes a
/// [CallPriority]: [CallPriority.sources] for [loadStreams] and
/// [CallPriority.onScreen] for the rest, by default. A
/// [CallPriority.background] call, such as an update check or a warm-up, gets
/// [backgroundTimeout]; the others get the pool's own. The calls of a
/// namespace run one at a time (Ruling 2D-34), so a person's call waits for a
/// background call of its namespace that runs, for at most that call's
/// timeout.
final class SkyStreamProvider {
  /// The provider of [namespace], a namespace of [source]'s package, on
  /// [pool], in the package's shared [slot].
  ///
  /// Its wrapper's `manifest` takes [customBaseUrl] for its base URL, and
  /// [providerId], as v2's `ExtensionManager` gave them: the plugin's own
  /// namespace and its settings take the person's custom base URL, a
  /// sub-provider takes its own base URL, or its id as [providerId] when it
  /// has none, and the bootstrap namespace takes neither (`SkyStreamRuntime`).
  ///
  /// Warnings go to [log], under the package's label: a stream address that
  /// would not decode or resolve, by its error's type.
  SkyStreamProvider({
    required this._pool,
    required this._slot,
    required this.source,
    required this.namespace,
    required this._addresses,
    required this._clearance,
    this.customBaseUrl,
    this.providerId,
    this._log,
  });

  /// How long a [CallPriority.background] call may run (Ruling 2D-43): long
  /// enough for one slow request of 15 s, and short enough that a person's
  /// call never waits long behind it.
  static const Duration backgroundTimeout = Duration(seconds: 20);

  /// How many streams resolve at once (v2's `_kStreamFanoutConcurrency`).
  static const int streamConcurrency = 8;

  final JsPool _pool;
  final SkyStreamSlot _slot;
  final StreamAddresses _addresses;
  final ClearanceAccess _clearance;
  final ExtensionLog? _log;

  /// The plugin.
  final SkyStreamPluginSource source;

  /// The plugin namespace this provider calls.
  final String namespace;

  /// The base URL in its wrapper's manifest, in place of the manifest's own.
  final String? customBaseUrl;

  /// `manifest.providerId` in its wrapper, for a sub-provider with no base
  /// URL.
  final String? providerId;

  /// The plugin's package, whose slot this provider runs in.
  ExtensionId get owner => _slot.owner;

  /// The namespace's installer: the plugin wrapped as v2 wrapped it. Built
  /// once, on the first call, from the source's script, or from what
  /// [SkyStreamPluginSource.loadScript] reads for a source in its folder, and
  /// kept, so every load of the namespace hands the pool the same text, which
  /// it compares by identity first (Ruling 2H-2). Null until then.
  String? _wrapped;

  /// What [SkyStreamSlot.hands] was as [_wrapped] was read from the source's
  /// folder. The code there is another address's once that has changed (plan 6C,
  /// 6C-13), and it is read anew.
  int _wrappedAt = 0;

  /// The read and build of [_wrapped] under way, for a source in its folder,
  /// which the calls that need it at once share. One that fails leaves
  /// nothing: the next call reads again.
  Future<String>? _wrapping;

  /// [_wrapped], built now when the source holds its script, or null when its
  /// folder's `plugin.js` must be read first ([_read]).
  String? _wrappedNow() {
    final wrapped = _wrapped;
    final script = source.script;
    if (wrapped != null && (script != null || _wrappedAt == _slot.hands)) {
      return wrapped;
    }
    return script == null ? null : _wrapped = _wrap(script);
  }

  /// [_wrapped], once the source's `plugin.js` is read, raced against
  /// [scope].
  Future<String> _read(CallScope scope) {
    final wrapping = _wrapping ??= _readAndWrap();
    return _untilCancelled(scope, () => wrapping);
  }

  /// Reads what [_wrapped] is made of. The settings may change hands meanwhile,
  /// which begins before the folder's files are replaced, and is counted again
  /// once they stand: then nobody can tell whose code was read, and it is not
  /// kept.
  Future<String> _readAndWrap() async {
    try {
      final hands = _slot.hands;
      final script = await source.loadScript();
      final isIts = await _hasItsAddress(hands);
      if (!isIts || _slot.hands != hands) throw ExtensionCancelled(owner);
      _wrappedAt = hands;
      return _wrapped = _wrap(script);
    } finally {
      _wrapping = null;
    }
  }

  /// Whether the website address [source] was made with is the plugin's yet. The
  /// person's address goes with the settings too, and until the join has followed
  /// a swap, this is still the provider of the code before it. Nothing is asked
  /// while none have changed hands.
  Future<bool> _hasItsAddress(int hands) async {
    if (hands == 0) return true;
    try {
      return await _pool.bridge.addressOf(owner) == source.customBaseUrl;
    } on Object {
      return false;
    }
  }

  String _wrap(String script) => buildSkyStreamWrapper(
    script,
    namespace: namespace,
    manifest: source.manifest,
    customBaseUrl: customBaseUrl,
    providerId: providerId,
  );

  /// The plugin's site, where its clearance is (v2's `mainUrl`): the custom
  /// base URL, else the manifest's. Null when the manifest's is not text,
  /// which in v2 failed every proxied address.
  String? get _mainUrl {
    final custom = customBaseUrl;
    if (custom != null) return custom;
    final base = source.manifest['baseUrl'];
    return base == null ? '' : (base is String ? base : null);
  }

  /// The plugin's home sections, each a list of items.
  Future<Map<String, List<MultimediaItem>>> getHome({
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async =>
      await _call('getHome', const [], parseSkyStreamHome, scope, priority)
          as Map<String, List<MultimediaItem>>;

  /// The plugin's home cut for Home's feed (Ruling 3D-10): [getHome]'s call,
  /// whose answer the worker cuts to the first [kHomeFeedMaxSections]
  /// sections that hold an item with an address, and of each the first
  /// [kHomeFeedMaxItems] items with one ([parseSkyStreamHomeFeed]), so no
  /// more crosses to this isolate. [getHome] stays whole.
  Future<Map<String, List<MultimediaItem>>> getHomeFeed({
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async =>
      await _call('getHome', const [], parseSkyStreamHomeFeed, scope, priority)
          as Map<String, List<MultimediaItem>>;

  /// The one section of the plugin's home that [key] names, for its own grid
  /// (a View all; plan 3E, Ruling 3E-17): [getHome]'s call, whose answer the
  /// worker reads for that section alone, its name and [key] each with every
  /// leading U+FEFF taken off, and of it the first [kHomeSectionMaxItems]
  /// items with an address, each title cut as Home's feed cuts it
  /// ([parseSkyStreamHomeSection]). So one section of at most that many
  /// crosses to this isolate, where [getHome] brings every section whole.
  /// Null when the home has no such section.
  ///
  /// The plugin's `getHome` takes no key, so the key rides the call beside
  /// its parser, as data (the pool's keyed parse).
  Future<List<MultimediaItem>?> getHomeSection(
    String key, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async => await _call(
    'getHome',
    const [],
    null,
    scope,
    priority,
    keyedParse: parseSkyStreamHomeSection,
    parseKey: key,
  ) as List<MultimediaItem>?;

  /// The plugin's items for [query].
  Future<List<MultimediaItem>> search(
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async =>
      await _call('search', [query], parseSkyStreamSearch, scope, priority)
          as List<MultimediaItem>;

  /// The details of the title at [url]. One that names no address of its own
  /// gets [url], as in v2.
  Future<MultimediaItem> load(
    String url, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final loaded = await _call(
      'load',
      [url],
      parseSkyStreamLoad,
      scope,
      priority,
    ) as SkyStreamLoaded;
    return loaded.needsUrl ? loaded.item.copyWith(url: url) : loaded.item;
  }

  /// The streams of the title or episode at [url], each address resolved.
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
  }) async {
    final pending = await _call(
      'loadStreams',
      [url],
      parseSkyStreamStreams,
      scope,
      priority,
    ) as List<SkyStreamPendingStream>;
    return _untilCancelled(scope, () => _resolveAll(pending));
  }

  /// The sub-providers the plugin serves now: a dynamic plugin's list.
  Future<List<SkyStreamSubProvider>> getProviders({
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async => await _call(
    'getProviders',
    const [],
    parseSkyStreamProviders,
    scope,
    priority,
  ) as List<SkyStreamSubProvider>;

  /// The settings the plugin declares, read leniently ([SkyStreamField.read]).
  ///
  /// [timeout] is for all of it, from now: the read of its script, its load and
  /// the call, which the pool gives what is left then. So a script that hangs
  /// frees its worker when a form stops waiting for it (6D-R2). A load alone
  /// keeps the pool's own limit.
  Future<List<SkyStreamField>> getSettings({
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
    Duration? timeout,
  }) async => await _call(
    'getSettings',
    const [],
    parseSkyStreamSettings,
    scope,
    priority,
    timeout: timeout,
  ) as List<SkyStreamField>;

  /// Loads the plugin's script in this namespace and calls nothing: it fails as
  /// a call would whose load fails, and does nothing when it is loaded.
  Future<void> loadScript({required CallScope scope}) => _telling(
    () => _slot.use(() async {
      final (_, loaded) = await _loading(scope);
      await _untilCancelled(scope, () => loaded);
    }),
  );

  /// Calls [export] with [args] in the package's slot, its result parsed in
  /// the worker by [parse], or by [keyedParse] given [parseKey] (plan 3E,
  /// Ruling 3E-17): one of the two. The slot opens on the first call of any
  /// of the package's namespaces, and the namespace is evaluated into it on
  /// its own first call: the pool keeps one load per namespace, and
  /// [JsPool.invoke] waits for it, raced against [scope] (Ruling 2D-35).
  ///
  /// The call is one of the slot's in flight from its start to its end
  /// ([SkyStreamSlot.use]), so a slot an update replaced closes only once it
  /// has answered (Ruling 2H-17), and a slot that closes so takes no new one.
  Future<Object?> _call(
    String export,
    List<Object?> args,
    JsResultParser? parse,
    CallScope scope,
    CallPriority priority, {
    JsKeyedResultParser? keyedParse,
    String? parseKey,
    Duration? timeout,
  }) => _telling(() async {
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final spent = Stopwatch()..start();
    return _slot.use(() async {
      final (slot, loaded) = await _loading(scope);
      var allowed = priority == CallPriority.background
          ? backgroundTimeout
          : null;
      if (timeout != null) {
        // The pool counts from the call's start, which comes after its load. A
        // load that fails is the call's failure, here: the pool keeps none, so
        // the call would say that its function is missing.
        await _untilCancelled(scope, () => loaded);
        allowed = timeout - spent.elapsed;
        if (allowed <= Duration.zero) throw ExtensionTimedOut(owner, timeout);
      }
      final value = await _pool.invoke(
        slot,
        namespace,
        export,
        args,
        priority: priority,
        scope: scope,
        timeout: allowed,
        parse: parse,
        keyedParse: keyedParse,
        parseKey: parseKey,
      );
      if (value is SkyStreamPluginError) {
        throw ExtensionFailed(owner, value.message);
      }
      return value;
    });
  });

  /// The package's slot, opened first when it is not open, with this
  /// namespace's text, and the load of it there, which nobody has to wait for:
  /// its failure is the call's, through the invoke's wait, and the slot
  /// remembers it, and hears of a load that worked. It loads nothing once the
  /// namespace is loaded in the slot.
  Future<(JsSlotRef, Future<void>)> _loading(CallScope scope) async {
    // At once when the text is had, so the open below starts within this
    // call, as it always did; a source in its folder reads it first, once.
    final wrapped = _wrappedNow() ?? await _read(scope);
    // A load of this text that failed in this slot fails the call at once:
    // nothing opens and nothing compiles (Ruling 2D-46). It is looked for
    // again after the open, which a load of another call can fail meanwhile.
    _throwIfLoadFailed(wrapped);
    final slot = await _untilCancelled(scope, _slot.open);
    // The text was read before the slot opened: with the same number now, both
    // are of the address whose settings the slot has.
    if (source.script == null && _wrappedAt != _slot.hands) {
      throw ExtensionCancelled(owner);
    }
    _throwIfLoadFailed(wrapped);
    final loaded = _pool.evalIn(slot, namespace, wrapped);
    unawaited(
      loaded.then<void>(
        (_) => _slot.noteLoaded(slot, namespace),
        onError: (Object error) =>
            _slot.rememberLoadFailure(slot, namespace, wrapped, error),
      ),
    );
    return (slot, loaded);
  }

  /// What [work], a call or a load of the plugin's, gives. The passwords among
  /// the plugin's preferences are cut out of an error of its own first, while
  /// its text is whole (6D-R5): the script reads them itself, so it can quote
  /// one, and what fails here is shown, stored and logged.
  Future<T> _telling<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on ExtensionFailed catch (failure, stack) {
      final told = failure.scrubbed(_pool.bridge.secretsOf(owner).scrub);
      if (identical(told, failure)) rethrow;
      Error.throwWithStackTrace(told, stack);
    }
  }

  /// Throws the [ExtensionFailed] this namespace's text, [wrapped], failed to
  /// load with in the package's slot, when it did (Ruling 2D-46).
  void _throwIfLoadFailed(String wrapped) {
    final failed = _slot.loadFailureOf(namespace, wrapped);
    if (failed != null) throw failed;
  }

  /// [pending]'s streams with their addresses resolved, [streamConcurrency]
  /// at a time and in their order, as v2's `_processInChunks` resolved them.
  Future<List<StreamResult>> _resolveAll(
    List<SkyStreamPendingStream> pending,
  ) async {
    final mainUrl = _mainUrl;
    final streams = <StreamResult>[];
    for (var i = 0; i < pending.length; i += streamConcurrency) {
      final end = i + streamConcurrency < pending.length
          ? i + streamConcurrency
          : pending.length;
      streams.addAll(
        await Future.wait([
          for (var j = i; j < end; j++) _resolve(pending[j], mainUrl),
        ]),
      );
    }
    return streams;
  }

  Future<StreamResult> _resolve(
    SkyStreamPendingStream stream,
    String? mainUrl,
  ) async {
    final url = await _address(stream.address, mainUrl);
    final pendingSubtitles = stream.subtitles;
    List<SubtitleFile>? subtitles;
    if (pendingSubtitles != null) {
      subtitles = [];
      for (final subtitle in pendingSubtitles) {
        final file = subtitle.file;
        final resolved = await _address(subtitle.address, mainUrl);
        subtitles.add(
          resolved == file.url
              ? file
              : SubtitleFile(url: resolved, label: file.label, lang: file.lang),
        );
      }
    }
    return StreamResult(
      url: url,
      source: stream.source,
      quality: stream.quality,
      headers: stream.headers,
      subtitles: subtitles,
      drmKid: stream.drmKid,
      drmKey: stream.drmKey,
      licenseUrl: stream.licenseUrl,
    );
  }

  Future<String> _address(SkyStreamAddress address, String? mainUrl) =>
      resolveSkyStreamAddress(
        address,
        addresses: _addresses,
        clearance: _clearance,
        mainUrl: mainUrl,
        warn: _warn,
      );

  /// Logs [line] under the package's label: never an address, a value or
  /// the plugin's text.
  void _warn(String line) {
    try {
      _log?.call('${owner.label}: $line', warning: true);
    } on Object {
      // A log that throws must not fail the call.
    }
  }

  /// What [work] gives, unless [scope] is cancelled first, which fails it
  /// [ExtensionCancelled] at once. A scope cancelled already starts no work.
  /// The wait hangs on a child scope detached after, so a long-lived [scope]
  /// keeps nothing of it.
  Future<T> _untilCancelled<T>(
    CallScope scope,
    Future<T> Function() work,
  ) async {
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final wait = CallScope(parent: scope);
    try {
      return await Future.any([
        work(),
        wait.whenCancelled.then<T>((_) => throw ExtensionCancelled(owner)),
      ]);
    } finally {
      wait.detach();
    }
  }

  @override
  String toString() => 'SkyStreamProvider(${owner.label}, $namespace)';
}
