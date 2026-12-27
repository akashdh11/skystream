/// The main side of the JS bridge (plan 2D-7): the calls a slot's script
/// forwards, answered on the calling isolate through the app's ports
/// ([ExtensionHttp], [ClearanceAccess]) and [ExtensionDataStore]. Each
/// physical slot has a [BridgeSlot] of its kind's (Ruling 2E-2):
/// - a `skyStream` slot's, [SkyStreamBridgeSlot], answers HTTP, storage,
///   preferences and captchas as v2's engine answered them
///   (`js_engine.dart:344-691`, facts §3.5);
/// - a `nuvio` slot's, `NuvioBridgeSlot`, answers a run's `fetch` and its
///   `Cloudflare.solve`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, redactAndCut;
import 'package:sky_data/sky_data.dart' show ExtensionDataStore;
import 'package:sky_net/sky_net.dart'
    show checkAddressOf, kDefaultBrowserUserAgent;

import '../../logging/extension_log.dart';
import '../../nuvio/nuvio_bridge_slot.dart';
import '../../scheduler/call_scope.dart';
import '../../skystream/skystream_secrets.dart';
import '../ports.dart';
import '../protocol.dart';
import 'fetch_limiter.dart';
import 'forwarded_channels.dart';
import 'page_check.dart';

/// The key, after `<packageName>:`, under which the SkyStream runtime caches a
/// dynamic plugin's providers list with its version (Rulings 2D-14 and 2D-44).
/// It is the runtime's, not the plugin's, so no preference snapshot holds it
/// ([MainBridge.preferencesOf]). v2 had no such key.
const String kSkyStreamProvidersKey = ExtensionDataStore.providersKey;

/// The key, after `<packageName>:`, of the mark that a save of the person's
/// leaves (6D-R3): a new one each time, in the save's own transaction. A list
/// under [kSkyStreamProvidersKey] names the mark it was asked for under, so one
/// that names another is old, also after the app has been closed. It is the
/// runtime's too, and in no snapshot.
const String kSkyStreamSavedKey = ExtensionDataStore.savedKey;

/// Answers the forwarded calls of the pool's slots on the main isolate. The
/// pool [attach]es each slot it opens, and hands the slot's [BridgeCall]s to
/// the [BridgeSlot] it gets back, which is its kind's. It is a base class so
/// that a test can record what the pool attaches.
base class MainBridge {
  MainBridge({
    required this._http,
    required this._clearance,
    required this._data,
    this._log,
  });

  final ExtensionHttp _http;
  final ClearanceAccess _clearance;
  final ExtensionDataStore _data;
  final ExtensionLog? _log;

  /// Mints the tokens: 192 bits each, as v2's were.
  final _random = Random.secure();

  /// The passwords among each package's preferences, as far as this side has
  /// seen them, by package name (6D-R5).
  final _secrets = <String, SkyStreamSecrets>{};

  /// The passwords among the preferences of [owner], a SkyStream package:
  /// those of every snapshot taken of them ([preferencesOf]), and those its
  /// script has written since. Whatever tells what [owner] said goes through
  /// its scrub first.
  SkyStreamSecrets secretsOf(ExtensionId owner) =>
      _secrets[owner.id] ??= SkyStreamSecrets();

  /// Forgets [secretsOf] a package that is gone, none of whose code runs.
  void forgetSecretsOf(ExtensionId owner) => _secrets.remove(owner.id);

  /// How often the settings of [owner] have changed hands
  /// (`ExtensionDataStore.handsOf`): they go with the address its code comes
  /// from (plan 6C, 6C-13). What was read of them, or of the package's folder,
  /// at another number may be another address's. Of a scraper nobody counts it.
  int handsOf(ExtensionId owner) =>
      owner.system == ExtensionSystem.skystream ? _data.handsOf(owner.id) : 0;

  /// The website address the person gave [owner], a SkyStream package, as it is
  /// stored now (`ExtensionDataStore.addressOf`).
  Future<String?> addressOf(ExtensionId owner) => _data.addressOf(owner);

  /// Each package's last store call, by package name. Every slot of the
  /// package queues behind it, so the package's next slot, and its snapshot,
  /// come after the writes of the slot before, even of one that has closed.
  final _storeTails = <String, Completer<void>>{};

  /// The bridge of a slot of [kind] that runs [owner], opened with the
  /// snapshot [preferences] (Ruling 2E-2). Each answer goes back through
  /// [reply], which sends it to the slot's worker, and [holdClock] holds the
  /// slot's run clock, or lets a hold go (Ruling 2E-3).
  /// - **`skyStream`:** a [SkyStreamBridgeSlot] for the package [owner] (its
  ///   id is the package name). It reads its preferences from the store
  ///   itself, and never holds the clock.
  /// - **`nuvio`:** a `NuvioBridgeSlot` for the scraper [owner], one run's,
  ///   whose values are [preferences].
  BridgeSlot attach(
    ExtensionId owner, {
    required JsSlotKind kind,
    required Map<String, String> preferences,
    required void Function(BridgeReply reply) reply,
    required void Function({required bool held}) holdClock,
  }) => switch (kind) {
    JsSlotKind.skyStream => SkyStreamBridgeSlot._(this, owner, reply),
    JsSlotKind.nuvio => NuvioBridgeSlot(
      owner,
      http: _http,
      clearance: _clearance,
      preferences: preferences,
      reply: reply,
      holdClock: holdClock,
      log: _log,
    ),
  };

  /// The preference snapshot of [owner]'s slot (Ruling 2D-12a): every
  /// `<packageName>:<key>` value, by its plugin's own key, read after every
  /// write the package's slots queued before it.
  ///
  /// A package whose name is a storage namespace shares its owner with the
  /// storage keys, `<packageName>::<key>`, which are no preferences and are left
  /// out: its own (`myplugin`), or those of the name with the dots (`com_a`,
  /// where they are `com.a`'s). For any other package (`com.a`, whose storage is
  /// `com_a::`), `<packageName>::<key>` is the preference `:<key>`, and is kept.
  ///
  /// The runtime's own providers cache, `<packageName>:`
  /// [kSkyStreamProvidersKey], is left out too (Ruling 2D-44).
  Future<Map<String, String>> preferencesOf(ExtensionId owner) async {
    final packageName = owner.id;
    final pending = _storeTails[packageName];
    if (pending != null) await pending.future;
    final preferences = preferencesIn(
      packageName,
      await _data.valuesOf(packageName),
    );
    secretsOf(owner).noteAll(preferences);
    return preferences;
  }

  /// The preferences of [packageName] by its plugin's own keys, as
  /// [preferencesOf] says, among [values], all that its owner's rows hold
  /// (`ExtensionDataStore.valuesOf`).
  static Map<String, String> preferencesIn(
    String packageName,
    Map<String, String> values,
  ) {
    final namespace = ExtensionDataStore.v2StorageNamespace(packageName);
    final prefix = '$packageName:';
    final storage = namespace == packageName ? '$packageName::' : null;
    final providersCache = '$prefix$kSkyStreamProvidersKey';
    final saved = '$prefix$kSkyStreamSavedKey';
    return {
      for (final MapEntry(:key, :value) in values.entries)
        if (key.startsWith(prefix) &&
            (storage == null || !key.startsWith(storage)) &&
            key != providersCache &&
            key != saved)
          key.substring(prefix.length): value,
    };
  }
}

/// The bridge of one physical slot, on the main isolate: what answers the
/// calls its script forwards. Each kind has its own (Ruling 2E-2), and the
/// pool [MainBridge.attach]es one per physical slot it opens, so a reply never
/// reaches a later slot's call of the same id.
abstract interface class BridgeSlot {
  /// The package, or the scraper, the slot runs.
  ExtensionId get owner;

  /// The script the pool evaluates after each load of [namespace], as text:
  /// it hands the namespace what its installer waits for. It is never cached
  /// as bytecode.
  String installScript(String namespace);

  /// Marks a call of [namespace]'s [export] as open, until the function it
  /// returns is called: when the call answers, is cancelled or times out.
  /// Calling that function again does nothing. Nobody waits for a call in the
  /// [background] (`CallPriority.background`), whatever it asks for.
  void Function() openCall(
    String namespace,
    String export, {
    bool background = false,
  });

  /// Answers [call]. The future completes when it is answered, or dropped,
  /// and never with an error. The pool need not wait for it. A call with no
  /// `id` gets no answer.
  Future<void> handle(BridgeCall call);

  /// Closes the bridge: its requests are cancelled, and later calls are
  /// dropped.
  void close();
}

/// The bridge of one `skyStream` slot: one SkyStream package's runtime, whose
/// sub-providers and settings are namespaces inside it (Ruling 2D-4).
///
/// **Attribution.** A call belongs to its slot, so to its package: its storage
/// is `<storage's owner>::<key>` (`ExtensionDataStore.skyStreamOwners`) and its
/// preferences `<packageName>:<key>` (facts §4.4), as long as they are those of
/// the address its code came from: once they have changed hands, reads answer
/// null and writes are dropped, also one that was queued before
/// ([MainBridge.handsOf]). A call that carries one of the slot's tokens
/// ([tokenFor])
/// also belongs to that token's namespace, which holds its HTTP scope, says
/// whether a person waits, and names it to a bot check. Then:
/// - **storage and preferences** without such a token are refused, as in v2:
///   reads answer null, and writes are dropped;
/// - **HTTP and captchas** without one belong to the whole slot
///   (Ruling 2D-23). Their HTTP is cancelled only when the slot closes, and a
///   person waits while any open call of the slot opens a title.
///
/// **HTTP dies with its call.** A namespace's requests are cancelled when its
/// last open call ends ([openCall]), and every request of the slot when it
/// closes ([close]).
///
/// **In flight** (Ruling 2E-82). Every request of the slot, an
/// `http_request` and each of an `http_parallel`'s, takes a place among the
/// slot's requests in flight before it is sent, at most 8, 4 to one host
/// ([FetchLimiter]), and keeps it through its page check and the request
/// sent again after it. A request waiting for a place ends, as cancelled,
/// with its scope or the slot.
final class SkyStreamBridgeSlot implements BridgeSlot {
  SkyStreamBridgeSlot._(this._bridge, this.owner, this._reply)
    : _packageName = owner.id,
      _storageOwner = ExtensionDataStore.skyStreamOwners(owner.id).last,
      _hands = _bridge.handsOf(owner),
      _packageSource =
          'js:${owner.id.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';

  final MainBridge _bridge;

  /// The package this slot runs.
  @override
  final ExtensionId owner;

  final void Function(BridgeReply reply) _reply;
  final String _packageName;
  final String _storageOwner;

  /// How often the package's settings had changed hands as the slot opened: it
  /// has them for as long as that stands.
  final int _hands;

  /// The check source of a call with no namespace: the package's base
  /// namespace, which is a one-provider plugin's own (`js:<base>`).
  final String _packageSource;

  final _namespaceOfToken = <String, String>{};
  final _tokenOfNamespace = <String, String>{};

  /// Each namespace's open calls: for each, whether a person waits on it, since
  /// it opens a title or its streams, and not in the background.
  final _open = <String, List<bool>>{};

  /// The scope of each namespace's requests, a child of [_scope], made with
  /// its first request or captcha and cancelled when its last open call ends.
  final _scopes = <String, CallScope>{};

  /// The slot's scope: its own requests', and its namespaces' parent.
  final _scope = CallScope();

  /// The slot's requests in flight (Ruling 2E-82).
  late final _inFlight = FetchLimiter(owner);

  bool _closed = false;

  /// The token of [namespace]: minted the first time, the same after. It is
  /// 24 random bytes in base64url, as v2's was, and lives as long as the
  /// slot. It is handed to the plugin by [installScript] only.
  String tokenFor(String namespace) {
    final known = _tokenOfNamespace[namespace];
    if (known != null) return known;
    final token = base64Url.encode([
      for (var i = 0; i < 24; i++) _bridge._random.nextInt(256),
    ]);
    _tokenOfNamespace[namespace] = token;
    _namespaceOfToken[token] = namespace;
    return token;
  }

  /// The one-line script that hands [namespace]'s token to the installer its
  /// wrapper published, v2's (`js_based_provider.dart:315-365`). The pool
  /// evaluates it after the wrapper. It is the only text the token is in, so
  /// it is never cached as bytecode.
  ///
  /// It takes the installer off `globalThis` first, so it runs once. And it
  /// reads the slot as a descriptor, handing the token over only to a plain,
  /// configurable function there: an accessor squatted at the name fails
  /// closed. The plugin body then never runs, and a warning names the slot.
  @override
  String installScript(String namespace) {
    final installer = '$kBridgeInstallerPrefix$namespace';
    final key = jsonEncode(installer);
    final warning = jsonEncode(
      "[bridge] installer slot $installer is not this plugin's own — "
      'refusing to hand over its capability token',
    );
    return '(function(){'
        'var __d = Object.getOwnPropertyDescriptor(globalThis, $key);'
        'if (!__d) return;'
        'try { delete globalThis[$key]; } catch (e) {}'
        'if (typeof __d.value !== "function" || !__d.configurable) {'
        'try { console.error($warning); } catch (e) {} return; }'
        '__d.value(${jsonEncode(tokenFor(namespace))});'
        '})();';
  }

  /// Marks a call of [namespace]'s [export] as open, until the function it
  /// returns is called: when the call answers, is cancelled or times out.
  /// Calling it again does nothing. When a namespace's last open call ends,
  /// its requests are cancelled (v2's `_retireInvoke`).
  @override
  void Function() openCall(
    String namespace,
    String export, {
    bool background = false,
  }) {
    if (_closed) return _nothing;
    final awaited = !background && _opensTitle.contains(export);
    (_open[namespace] ??= []).add(awaited);
    var ended = false;
    return () {
      if (ended) return;
      ended = true;
      final calls = _open[namespace];
      if (calls == null || !calls.remove(awaited) || calls.isNotEmpty) return;
      _open.remove(namespace);
      _scopes.remove(namespace)?.cancel();
    };
  }

  /// Answers [call]. The future completes when it is answered, or dropped,
  /// and never with an error. The pool need not wait for it. A call with no
  /// `id` gets no answer, as in v2.
  @override
  Future<void> handle(BridgeCall call) async {
    if (_closed) return;
    final payload = call.payload;
    final id = switch (payload['id']) {
      final String id => id,
      _ => null,
    };
    final namespace = switch (payload[kBridgeTokenField]) {
      final String token => _namespaceOfToken[token],
      _ => null,
    };
    try {
      switch (call.channel) {
        case ForwardedChannel.httpRequest:
          final result = await _fetch(payload, namespace);
          if (id != null) {
            _send(
              BridgeReply(
                call.bridgeId,
                value: result.value,
                bytes: result.body,
              ),
            );
          }
        case ForwardedChannel.httpParallel:
          await _fetchAll(call, id, namespace);
        case ForwardedChannel.getStorage:
          await _read(call, id, namespace, _storageKey);
        case ForwardedChannel.setStorage:
          await _write(call, namespace, _storageKey);
        case ForwardedChannel.getPreference:
          await _read(call, id, namespace, _preferenceKey);
        case ForwardedChannel.setPreference:
          // Now, not in its turn: the script can quote it before it is stored.
          if ((payload['key'], storedValueOf(payload['value']))
              case (final String key, final String value)
              when namespace != null) {
            _bridge.secretsOf(owner).note(key, value);
          }
          await _write(call, namespace, _preferenceKey);
        case ForwardedChannel.solveCaptcha:
          await _solveCaptcha(call, id, namespace);
        default:
          _warn('a call on ${call.channel}, which is no forwarded channel');
          if (id != null) _send(BridgeReply(call.bridgeId));
      }
    } on Object catch (error) {
      // The bridge's own failure: each channel catches the plugin's.
      _warn('${call.channel} failed (${error.runtimeType})');
      if (id != null) {
        _send(BridgeReply(call.bridgeId, error: 'the bridge failed'));
      }
    }
  }

  /// Closes the bridge: every request of the slot is cancelled, the tokens
  /// are revoked, and later calls are dropped. A write already queued still
  /// runs, as one the plugin made while it was open; a read already queued
  /// reads nothing, since nobody gets its answer.
  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _inFlight.close();
    _scope.cancel();
    _scopes.clear();
    _open.clear();
    _namespaceOfToken.clear();
    _tokenOfNamespace.clear();
  }

  // -- Storage and preferences -----------------------------------------------

  String _storageKey(String key) => '$_storageOwner::$key';

  /// The key of the preference [key], or null where that would be a key of
  /// another plugin's storage (`ExtensionDataStore.isAnothersStorage`).
  String? _preferenceKey(String key) =>
      key.startsWith(':') && ExtensionDataStore.isAnothersStorage(_packageName)
      ? null
      : '$_packageName:$key';

  /// Whether the package's settings are still those of this slot's code.
  bool get _hasSettings => _bridge.handsOf(owner) == _hands;

  /// A read, in its turn in the package's queue. One whose turn comes after
  /// the slot closed reads nothing: nobody gets its answer, and the package's
  /// next snapshot waits for it.
  Future<void> _read(
    BridgeCall call,
    String? id,
    String? namespace,
    String? Function(String key) keyOf,
  ) async {
    final value = await _inOrder(call.channel, () async {
      if (_closed) return null;
      final key = _admitted(call, namespace, keyOf);
      final value = key == null ? null : await _bridge._data.get(key);
      // They may have changed hands while it was read.
      return _hasSettings ? value : null;
    });
    if (id != null) _send(BridgeReply(call.bridgeId, value: value));
  }

  Future<void> _write(
    BridgeCall call,
    String? namespace,
    String? Function(String key) keyOf,
  ) => _inOrder(call.channel, () async {
    final key = _admitted(call, namespace, keyOf);
    if (key == null) return;
    await _bridge._data.set(
      key,
      storedValueOf(call.payload['value']),
      onlyIf: () => _hasSettings,
    );
  });

  /// The store's key that [call] may use, as [keyOf] forms it: null when it
  /// carries no token of this slot, a key that is not text, or one that is not
  /// the package's. A refusal is logged, as v2 warned of one.
  String? _admitted(
    BridgeCall call,
    String? namespace,
    String? Function(String key) keyOf,
  ) {
    if (namespace == null) {
      _warn('${call.channel} refused: the call carries no token of its slot');
      return null;
    }
    final key = bridgeKeyOf(call.payload['key']);
    if (key == null) {
      _warn('${call.channel} refused: its key is not text');
      return null;
    }
    final stored = keyOf(key);
    if (stored == null) {
      _warn("${call.channel} refused: its key is another plugin's");
    }
    return stored;
  }

  /// Runs [action] after every store call the package's slots took before it,
  /// so a plugin reads its own writes in the order it made them: v2's store
  /// answered at once, and [ExtensionDataStore.get] does not wait for the
  /// writes queued before it. The queue is the package's, not the slot's, so
  /// a write left queued by a slot that closed comes before the next slot's
  /// snapshot ([MainBridge.preferencesOf]). A failure is logged by kind, and
  /// gives null.
  Future<T?> _inOrder<T>(String channel, Future<T> Function() action) async {
    final tails = _bridge._storeTails;
    final previous = tails[_packageName];
    final done = Completer<void>();
    tails[_packageName] = done;
    try {
      if (previous != null) await previous.future;
      return await action();
    } on Object catch (error) {
      _warn('$channel failed (${error.runtimeType})');
      return null;
    } finally {
      done.complete();
      if (identical(tails[_packageName], done)) tails.remove(_packageName);
    }
  }

  // -- HTTP -------------------------------------------------------------------

  Future<void> _fetchAll(BridgeCall call, String? id, String? namespace) async {
    final requests = call.payload['requests'];
    if (requests is! List) {
      _warn('http_parallel refused: its requests are not a list');
      if (id != null) {
        _send(
          BridgeReply(
            call.bridgeId,
            error: 'http_parallel takes a list of requests',
          ),
        );
      }
      return;
    }
    final results = await Future.wait([
      for (final request in requests) _fetch(request, namespace),
    ]);
    if (id == null) return;
    _send(
      BridgeReply(
        call.bridgeId,
        value: [
          // Each body travels in its own result: one bytes field could carry
          // them all only after a copy here.
          for (final result in results)
            switch (result.body) {
              null => result.value,
              final body => {...result.value, 'body': body},
            },
        ],
      ),
    );
  }

  /// One request of the plugin's: v2's `_handleHttp` (`js_engine.dart:594-691`).
  /// It never throws: a failure is v2's failure shape. It is sent once it has
  /// a place among the slot's requests in flight, keyed by its host, which it
  /// keeps to its end (Ruling 2E-82).
  Future<({Map<String, Object?> value, TransferableTypedData? body})> _fetch(
    Object? raw,
    String? namespace,
  ) async {
    final scope = _scopeOf(namespace);
    try {
      final request = _requestOf(raw, namespace);
      return await _inFlight.run(request.url.host, scope, () async {
        final http = _bridge._http;
        var response = await http.send(request, scope: scope);
        if (mayBeCheckPage(response)) {
          // A check that answers 200 (Anubis, HostAdmin) is in the body,
          // which the client never reads while it streams. Its marks are in
          // the page's head, so only the head the port kept aside is decoded
          // here, and the body itself is never read on this isolate (Rulings
          // 2D-24 and 2D-28). What is no page load has its check at the site's
          // root: its address can hold a key from the plugin's settings.
          final cleared = await _bridge._clearance.clearPageCheck(
            checkAddressOf(
              request.url,
              method: request.method,
              header: (name) => _header(request.headers, name),
            ),
            response.statusCode,
            headTextOf(response),
            headers: response.headers,
            personWaiting: request.personWaiting,
            stillWaiting: () => _stillWaiting(namespace, scope),
            checkSource: request.checkSource,
          );
          if (cleared) {
            // Solved: sent once more, with its clearance, marked as the retry
            // (Ruling 2D-27, v2's `ClearanceExtra.retried`), and answered as
            // it is.
            response = await http.send(
              request.copyWith(retried: true),
              scope: scope,
            );
          }
        }
        // The body crosses as the port gave it: no copy, no read
        // (Ruling 2D-28).
        return (value: _success(response), body: response.body);
      });
    } on Object catch (error) {
      // A request its call stopped waiting for fails as cancelled, which is
      // the cancel working, not a failure to report.
      if (!scope.isCancelled) {
        // Its text can quote a header the plugin made of a password.
        final told = redactAndCut(
          '$error',
          max: 300,
          scrub: _bridge.secretsOf(owner).scrub,
        );
        _warn('http_request failed: $told');
      }
      return (value: _failure('$error'), body: null);
    }
  }

  /// The request [raw] describes, with v2's defaults. Throws a
  /// [FormatException] for a request that cannot be made, which v2's cast
  /// errors also turned into a failure.
  ExtensionHttpRequest _requestOf(Object? raw, String? namespace) {
    if (raw is! Map) throw const FormatException('the request is no object');
    final method = switch (raw['method']) {
      null => 'GET',
      final String method => method,
      _ => throw const FormatException('the method is not text'),
    };
    final url = switch (raw['url']) {
      final String url => Uri.tryParse(url),
      _ => null,
    };
    if (url == null) {
      throw const FormatException('the address is missing, or is no address');
    }
    final headers = <String, String>{};
    switch (raw['headers']) {
      case null:
        break;
      case final Map<Object?, Object?> given:
        for (final MapEntry(:key, :value) in given.entries) {
          if (value == null) continue;
          headers['$key'] = switch (value) {
            final String text => text,
            final Iterable<Object?> values => values.join(', '),
            _ => '$value',
          };
        }
      default:
        throw const FormatException('the headers are no object');
    }
    // The agent playback will use: a CDN can tie a signed address to the
    // agent that resolved it (http_defaults.dart).
    if (_header(headers, 'user-agent') == null) {
      headers['User-Agent'] = kDefaultBrowserUserAgent;
    }
    if (_header(headers, 'accept-encoding') == null) {
      headers['Accept-Encoding'] = 'identity';
    }
    final body = raw['body'];
    var contentType = _header(headers, 'content-type');
    if (contentType == null && (method == 'POST' || method == 'PUT')) {
      contentType = _formType;
      headers['Content-Type'] = contentType;
    }
    // Then v2's client implied one from the body, as every dio client does
    // (ImplyContentTypeInterceptor, which createSkyDio keeps): JSON for a map
    // or text. A decoded list is no List<Map>, so it is given none.
    if (contentType == null &&
        (body is Map ||
            body is String ||
            body is List<Map<Object?, Object?>>)) {
      contentType = _jsonType;
      headers['Content-Type'] = contentType;
    }
    return ExtensionHttpRequest(
      method: method,
      url: url,
      headers: headers,
      body: _bodyText(body, contentType),
      personWaiting: _personWaiting(namespace),
      checkSource: _checkSource(namespace),
    );
  }

  /// Whether a person waits on [namespace]'s calls: one of them opens a title
  /// or its streams, and not in the background (Task 4B-10). With no
  /// namespace, any call of the slot (Ruling 2D-23).
  bool _personWaiting(String? namespace) => namespace == null
      ? _open.values.any((calls) => calls.contains(true))
      : _open[namespace]?.contains(true) ?? false;

  /// Whether the person who waited on [namespace]'s calls while [scope] was
  /// theirs still does: the calls have not all ended since, nor the slot
  /// closed, and one of them opens a title.
  bool _stillWaiting(String? namespace, CallScope scope) =>
      !scope.isCancelled && _personWaiting(namespace);

  /// The scope of [namespace]'s requests now; with no namespace, the slot's.
  CallScope _scopeOf(String? namespace) => namespace == null
      ? _scope
      : _scopes[namespace] ??= CallScope(parent: _scope);

  String _checkSource(String? namespace) =>
      namespace == null ? _packageSource : 'js:$namespace';

  // -- Captchas ---------------------------------------------------------------

  Future<void> _solveCaptcha(
    BridgeCall call,
    String? id,
    String? namespace,
  ) async {
    final siteKey = call.payload['siteKey'];
    final page = call.payload['url'];
    final scope = _scopeOf(namespace);
    String? token;
    String? error;
    try {
      token = await _bridge._clearance.solveCaptcha(
        siteKey is String ? siteKey : '',
        Uri.tryParse(page is String ? page : '') ?? Uri(),
        personWaiting: _personWaiting(namespace),
        stillWaiting: () => _stillWaiting(namespace, scope),
        checkSource: _checkSource(namespace),
      );
      if (token == null) error = 'No token';
    } on ExtensionHttpException catch (failure) {
      error = failure.message;
    } on Object catch (failure) {
      error = '$failure';
    }
    if (id == null) return;
    _send(
      BridgeReply(
        call.bridgeId,
        value: error == null ? token : null,
        error: error,
      ),
    );
  }

  // -- Answers and logs -------------------------------------------------------

  /// Sends [reply] to the slot's worker, unless the slot is closed. The
  /// pool's callback failing is logged, so [handle] never fails for it.
  void _send(BridgeReply reply) {
    if (_closed) return;
    try {
      _reply(reply);
    } on Object catch (error) {
      _warn('an answer could not be sent (${error.runtimeType})');
    }
  }

  /// Logs [line] under the package's label: a channel and a kind, never a
  /// key, value, token, address or body.
  void _warn(String line) =>
      _bridge._log?.call('${owner.label}: $line', warning: true);

  static void _nothing() {}

  static const _opensTitle = {'load', 'loadStreams'};

  static const _formType = 'application/x-www-form-urlencoded';

  static const _jsonType = 'application/json';

  /// The value of header [name] in [headers], whatever its case, or null.
  /// Several values come joined with `,`.
  static String? _header(Map<String, Object> headers, String name) {
    for (final MapEntry(:key, :value) in headers.entries) {
      if (key.toLowerCase() != name) continue;
      return value is List ? value.join(',') : '$value';
    }
    return null;
  }

  /// v2's answer to a request (`js_engine.dart:664-679`), its keys in v2's
  /// order. The body crosses as bytes beside it (Ruling 2D-11), and the worker
  /// puts its text in the body's place.
  static Map<String, Object?> _success(ExtensionHttpResponse response) {
    final status = response.statusCode;
    return {
      'code': status,
      'statusCode': status,
      'status': status,
      'body': '',
      'headers': {
        for (final MapEntry(:key, :value) in response.headers.entries)
          key: key.toLowerCase() == 'set-cookie'
              ? List<String>.of(value)
              : value.join(','),
      },
      'finalUrl': '${response.finalUrl}',
    };
  }

  /// v2's failure (`js_engine.dart:680-690`): it resolves, never rejects.
  static Map<String, Object?> _failure(String error) => {
    'code': 0,
    'statusCode': 0,
    'status': 0,
    'body': '',
    'error': error,
  };

  /// A request body as dio's transform wrote what v2 handed it (dio 5,
  /// `Transformer.defaultTransformRequest`): text as it is, anything with a
  /// JSON type as JSON, a map as a form, and anything else as Dart writes it.
  static String? _bodyText(Object? body, String? contentType) => switch (body) {
    null => null,
    final String text => text,
    _ when _isJson(contentType) => jsonEncode(body),
    final Map<Object?, Object?> map => _formEncoded(map),
    _ => '$body',
  };

  /// dio's `Transformer.isJsonMimeType`.
  static bool _isJson(String? contentType) {
    if (contentType == null) return false;
    final mime = contentType.split(';').first.trim().toLowerCase();
    final slash = mime.indexOf('/');
    if (slash <= 0 || slash == mime.length - 1) return false;
    return mime == 'application/json' ||
        mime == 'text/json' ||
        mime.substring(slash + 1).endsWith('+json');
  }

  /// dio's `Transformer.urlEncodeMap` with its default `ListFormat.multi`: a
  /// list repeats its key, and a nested map or list goes in encoded brackets.
  static String _formEncoded(Map<Object?, Object?> map) {
    final out = StringBuffer();
    var first = true;
    void encode(Object? value, String path) {
      switch (value) {
        case final List<Object?> items:
          for (final (i, item) in items.indexed) {
            final nested = item is Map || item is List;
            encode(item, nested ? '$path%5B$i%5D' : path);
          }
        case final Map<Object?, Object?> fields:
          for (final MapEntry(:key, value: field) in fields.entries) {
            final name = Uri.encodeQueryComponent('$key');
            encode(field, path.isEmpty ? name : '$path%5B$name%5D');
          }
        default:
          final pair = value == null
              ? path
              : '$path=${Uri.encodeQueryComponent('$value')}';
          final written = pair.trim().isNotEmpty;
          if (!first && written) out.write('&');
          first = false;
          if (written) out.write(pair);
      }
    }

    encode(map, '');
    return '$out';
  }
}
