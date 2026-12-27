import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:meta/meta.dart';

import 'doh_adapter.dart';
import 'doh_client.dart';
import 'doh_message.dart';
import 'doh_provider.dart';
import 'doh_transport.dart';

/// What the user chose for DoH: whether it is on, which resolver answers, and,
/// for a custom resolver, its URL.
@immutable
class DohSettings {
  const DohSettings({
    this.enabled = false,
    this.provider = DohProvider.cloudflare,
    this.customUrl = '',
  });

  /// Whether lookups go through DoH at all.
  final bool enabled;

  /// The resolver that is asked.
  final DohProvider provider;

  /// The URL of the custom resolver. Only [DohProvider.custom] reads it.
  final String customUrl;

  DohSettings copyWith({
    bool? enabled,
    DohProvider? provider,
    String? customUrl,
  }) => DohSettings(
    enabled: enabled ?? this.enabled,
    provider: provider ?? this.provider,
    customUrl: customUrl ?? this.customUrl,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DohSettings &&
          other.enabled == enabled &&
          other.provider == provider &&
          other.customUrl == customUrl;

  @override
  int get hashCode => Object.hash(enabled, provider, customUrl);

  /// Names the custom resolver by its host only: its address may hold an id of
  /// the user's.
  @override
  String toString() =>
      'DohSettings(enabled: $enabled, provider: ${provider.name}, '
      'custom host: ${Uri.tryParse(customUrl)?.host ?? ''})';
}

/// Whether DoH is actually in effect right now.
///
/// The resolver falls back to the system resolver whenever DoH cannot answer,
/// so [degraded] lets a settings screen report a setting that is on but not
/// currently taking effect.
enum DohStatus {
  /// The user has DoH switched off.
  off,

  /// DoH is on and the endpoint is answering.
  active,

  /// DoH is on but the endpoint is unreachable, so lookups are going to the
  /// system resolver. The breaker retries on its own.
  degraded,
}

/// A DNS-over-HTTPS resolver: it asks the selected provider for the IPv4
/// address of a host, so that a connection can bypass a system resolver that is
/// blocked. How it asks is [DohClient]'s matter.
///
/// A resolver starts with DoH off. [apply] sets the settings, and [ready]
/// completes at the first call, so that a connection started before the
/// settings were loaded can wait for them.
///
/// [resolve] is on the hot path of every socket the app opens (see
/// `dohConnectionFactory`), so a blocked or black-holed endpoint is contained
/// three ways: a failed lookup is remembered for [kNegativeCacheTtl];
/// concurrent lookups for one host share a single query; and after
/// [kFailureThreshold] consecutive endpoint failures a circuit breaker skips
/// DoH for a cooldown that grows per trip, then lets one probe through. A
/// failure counts only if its question was asked after the breaker last opened
/// or closed, so many that fail together lengthen the cooldown once. The
/// breaker never latches for the session. [check] asks at once, whatever the
/// breaker says.
///
/// Time comes from the `clock` argument, which defaults to `clock.now()` from
/// `package:clock`, and from the timer behind `resolveTimeout`. Both follow
/// `fakeAsync`, so a test can drive the cache, the breaker and the lookup
/// budget in fake time.
class DohResolver {
  /// Creates a resolver with DoH off.
  ///
  /// [transport] is the client the lookups go through. The resolver owns it
  /// and closes it in [close]. It defaults to a client with a 5 second connect
  /// and receive timeout, which closes a connection that comes after its
  /// connect timeout as soon as it comes, as the client `createSkyDio` builds
  /// does. [resolveTimeout] caps one lookup as a whole. [systemLookup] is how
  /// [check] asks the system's resolver.
  DohResolver({
    Dio? transport,
    DateTime Function()? clock,
    this._resolveTimeout = kResolveTimeout,
    this._systemLookup = InternetAddress.lookup,
  }) : _transport = transport ?? dohTransport(),
       _now = clock ?? _systemNow;

  /// Hard ceiling on one DoH lookup. Dio's own connect and receive timeouts do
  /// not bound the total, and the system resolver is waiting right behind us.
  static const Duration kResolveTimeout = DohClient.kTimeout;

  /// How long a failed lookup is remembered before the network is tried again.
  static const Duration kNegativeCacheTtl = Duration(seconds: 60);

  /// Cooldown after the first trip of the breaker; it doubles per successive
  /// trip.
  static const Duration kBreakerCooldown = Duration(seconds: 30);

  /// Ceiling on the cooldown, so a recovery is still noticed within a few
  /// minutes without the user touching anything.
  static const Duration kBreakerMaxCooldown = Duration(minutes: 5);

  /// Consecutive endpoint failures that trip the breaker.
  static const int kFailureThreshold = 3;

  /// The most answers the cache holds. Past it the expired ones go first, and
  /// if that is not enough the whole cache goes.
  static const int kMaxCacheEntries = 512;

  final Dio _transport;
  final DateTime Function() _now;
  final Duration _resolveTimeout;
  final Future<List<InternetAddress>> Function(String host) _systemLookup;

  /// The client the lookups go through: the one given, or [dohTransport]. For
  /// a test to pin what a resolver given none sends through (1H's Ruling 35
  /// (f)).
  @visibleForTesting
  Dio get debugTransport => _transport;

  /// What asks the endpoint of the settings in force. A change of settings puts
  /// a new one in its place, so a question that still holds the old one has
  /// nothing left to change: see [_isInForce].
  late DohClient _client = _newClient();

  // In-memory cache: host -> (ip or null for a negative entry, expiry)
  final Map<String, _CacheEntry> _cache = {};

  // host -> the query already on the wire for it.
  final Map<String, Future<String?>> _inFlight = {};

  int _consecutiveFailures = 0;
  DateTime? _breakerOpenUntil;
  int _breakerTrips = 0;

  /// How many times the breaker has opened or closed. A question remembers the
  /// number it was asked at, and its failure counts only while that is still the
  /// number.
  int _breakerTurns = 0;
  bool _halfOpenProbeInFlight = false;
  bool _isKnownBroken = false;

  /// The [check] that is running.
  Future<void>? _check;

  final StreamController<DohStatus> _changes =
      StreamController<DohStatus>.broadcast();
  final StreamController<DohSettings> _settingsChanges =
      StreamController<DohSettings>.broadcast();
  final Completer<void> _ready = Completer<void>();

  DohStatus _status = DohStatus.off;
  DohSettings _settings = const DohSettings();
  bool _closed = false;

  /// Completes the first time [apply] is called (or [close] is), whatever the
  /// settings are. It never completes with an error.
  Future<void> get ready => _ready.future;

  /// The settings in effect.
  DohSettings get settings => _settings;

  /// Whether DoH is switched on, which says nothing of whether it is working
  /// (see [status]).
  bool get enabled => _settings.enabled;

  /// True while the breaker is holding DoH off.
  bool get isDegraded => _breakerOpenUntil != null;

  /// Whether the last [check] found the endpoint at fault, and nothing has come
  /// from it since.
  ///
  /// A page that blames the endpoint goes by this and not by [status]: lookups
  /// that fail because the device has no network open the breaker too.
  bool get isKnownBroken => _isKnownBroken;

  /// When the breaker lets the next lookup through, or null while it lets all
  /// of them through. It stays in place until the endpoint has been asked again,
  /// so it can be a moment that has passed.
  DateTime? get pausedUntil => _breakerOpenUntil;

  /// Whether DoH is in effect right now. It changes only when the settings
  /// change or the breaker opens or closes, never on the per-lookup path.
  DohStatus get status => _status;

  /// The status each time it changes, and only then. A broadcast stream that
  /// replays nothing: read [status] for the current value.
  Stream<DohStatus> get statusChanges => _changes.stream;

  /// The endpoint other resolvers use for DoH: the selected provider's https
  /// address while DoH is on. Null while DoH is off, or when the address is
  /// not an https one with a host.
  ///
  /// A player engine that looks hosts up by itself does it here, so that its
  /// streams reach the hosts the app's own requests reach.
  Uri? get activeEndpoint {
    if (!_settings.enabled) return null;
    final Uri endpoint = _endpoint;
    if (endpoint.scheme != 'https' || endpoint.host.isEmpty) return null;
    return endpoint;
  }

  /// The address of the selected provider, an empty one if it can't be read.
  Uri get _endpoint =>
      Uri.tryParse(_settings.provider.endpoint(_settings.customUrl)) ?? Uri();

  /// The settings each time [apply] changes them, and only then. A broadcast
  /// stream that replays nothing: read [settings] for the current value.
  Stream<DohSettings> get settingsChanges => _settingsChanges.stream;

  /// Sets the settings, and completes [ready] if this is the first call.
  ///
  /// A change of settings gives the new endpoint a clean slate: the cache and
  /// the breaker start over. The questions still on their way to the old one end
  /// at once, and whoever waits for them has no address. A closed resolver
  /// ignores the call.
  void apply(DohSettings settings) {
    if (_closed) return;
    final changed = settings != _settings;
    _settings = settings;
    // The old endpoint's failures say nothing about a new one, and nor does the
    // way to it.
    if (changed) _forgetAll();
    _publishStatus();
    if (changed) _settingsChanges.add(settings);
    if (!_ready.isCompleted) _ready.complete();
  }

  /// Resolves [host] to an IPv4 address using DNS over HTTPS.
  ///
  /// Completes with null if DoH is off, the lookup fails or the name has no
  /// A record; the caller then falls back to the system resolver. It never
  /// completes with an error. No question goes out for a [host] that is no name
  /// DNS can be asked for, and none is counted.
  Future<String?> resolve(String host) {
    if (_closed || !_settings.enabled || !isDnsName(host)) {
      return Future<String?>.value();
    }

    final now = _now();

    final cached = _cache[host];
    if (cached != null && cached.expiry.isAfter(now)) {
      // Serves negative entries too: a host that just failed returns null
      // without re-paying the timeout.
      return Future<String?>.value(cached.ip);
    }

    final pending = _inFlight[host];
    if (pending != null) return pending;

    if (!_breakerAdmits(now)) return Future<String?>.value();

    final future = _lookup(host);
    _inFlight[host] = future;
    return future;
  }

  /// Asks the endpoint once, now, whatever the cache and the breaker say, and
  /// sets the breaker by the outcome. For a settings page, which shows whether
  /// DoH works before anything has been looked up.
  ///
  /// The question is for `example.com`, a name that exists for good. With an
  /// address for it the breaker closes. Without one, the endpoint is at fault,
  /// and the breaker opens at once, as after [kFailureThreshold] failures. A
  /// pause that is running already stays as it is.
  ///
  /// Only when nothing answered at all may the device itself be offline. Then
  /// the system's resolver is asked too, and if it doesn't know the name
  /// either, the breaker stays as it is. [isKnownBroken] tells the two apart.
  ///
  /// It is nobody's lookup: its answer isn't cached, and its failure isn't
  /// counted. A call while another one runs shares it. With DoH off it does
  /// nothing. It never completes with an error.
  Future<void> check() {
    if (_closed || !_settings.enabled) return Future<void>.value();
    return _check ??= _checkEndpoint();
  }

  /// Forgets that DoH gave [address] for [host], because nothing could be
  /// reached there. The host then has no address for [kNegativeCacheTtl], as
  /// after a failed lookup, and connections to it go by its name.
  ///
  /// The endpoint has answered, so the breaker hears nothing of it. If [host]
  /// has another address by now, that one stays.
  void forgetAddress(String host, String address) {
    if (_cache[host]?.ip != address) return;
    _cache[host] = _CacheEntry(ip: null, expiry: _now().add(kNegativeCacheTtl));
  }

  /// Starts over with the settings in force, for a device that has a network
  /// again, or another one: neither the answers nor the failures of the last one
  /// say anything about it, and the connection to the endpoint is gone with it.
  ///
  /// The next lookup asks the endpoint, whatever the breaker said. The questions
  /// still on their way end at once, as after a change of the settings, and
  /// whoever waits for them has no address.
  void startOver() {
    if (_closed) return;
    _forgetAll();
    _publishStatus();
  }

  /// Ends the resolver: [statusChanges] and [settingsChanges] end, the
  /// transport is closed, and [ready] completes if it had not. A lookup still
  /// on the wire ends quietly. Closing again does nothing.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (!_ready.isCompleted) _ready.complete();
    _client.close();
    _transport.close(force: true);
    await _changes.close();
    await _settingsChanges.close();
  }

  /// Whether the breaker will let one more query onto the wire.
  bool _breakerAdmits(DateTime now) {
    final openUntil = _breakerOpenUntil;
    if (openUntil == null) return true;
    if (openUntil.isAfter(now)) return false;
    // Cooldown lapsed: half-open. Exactly one probe goes out and everyone else
    // keeps using the system resolver until it lands, so a still-broken
    // endpoint costs one timeout per cooldown rather than one per request.
    if (_halfOpenProbeInFlight) return false;
    _halfOpenProbeInFlight = true;
    return true;
  }

  DohClient _newClient() =>
      DohClient(transport: _transport, timeout: _resolveTimeout);

  /// Whether the settings that [client] asks for are still the ones in force.
  bool _isInForce(DohClient client) => !_closed && identical(client, _client);

  Future<String?> _lookup(String host) async {
    final client = _client;
    final turn = _breakerTurns;
    // Null if the endpoint gave no answer. One without an address says that the
    // name does not exist, and does not feed the breaker.
    DohAnswer? answer;
    try {
      answer = await client.ask(_endpoint, host);
    } on DohFailure {
      // Counted below.
    }
    if (!_isInForce(client)) return null;
    _dropInFlight(host);
    _halfOpenProbeInFlight = false;

    final now = _now();
    final ip = answer?.address;
    _cache[host] = _CacheEntry(
      ip: ip,
      expiry: now.add(ip == null ? kNegativeCacheTtl : answer!.lifetime),
    );
    _prune(now);

    if (answer != null) {
      _recordEndpointSuccess();
    } else if (turn == _breakerTurns) {
      _recordEndpointFailure(now);
    }

    return ip; // null -> caller falls back to normal DNS
  }

  Future<void> _checkEndpoint() async {
    const name = 'example.com';
    final client = _client;
    final turn = _breakerTurns;
    var works = false;
    var hasAnswered = true;
    try {
      works = (await client.ask(_endpoint, name)).address != null;
    } on DohFailure catch (failure) {
      hasAnswered = failure.reason != DohFailureReason.noAnswer;
    }
    if (!_isInForce(client)) return;
    final isOffline = !hasAnswered && !await _systemKnows(name);
    if (!_isInForce(client)) return;
    _check = null;

    if (works) return _recordEndpointSuccess();
    // A lookup that was answered meanwhile has closed the breaker.
    final isUnturned = turn == _breakerTurns;
    _isKnownBroken = !isOffline && (isUnturned || isDegraded);
    if (_isKnownBroken && isUnturned) {
      final now = _now();
      // A pause that is still running says the same already.
      if (!(_breakerOpenUntil?.isAfter(now) ?? false)) _openBreaker(now);
    }
  }

  Future<bool> _systemKnows(String name) async {
    try {
      final addresses = await _systemLookup(name).timeout(_resolveTimeout);
      return addresses.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// `Map.remove` returns the stored `Future`, which trips `unawaited_futures`
  /// at the call site; the future is the one this call is already inside.
  void _dropInFlight(String host) {
    _inFlight.remove(host);
  }

  void _recordEndpointSuccess() {
    _consecutiveFailures = 0;
    _closeBreaker();
    _publishStatus();
  }

  void _recordEndpointFailure(DateTime now) {
    _consecutiveFailures++;
    if (_breakerOpenUntil != null ||
        _consecutiveFailures >= kFailureThreshold) {
      _openBreaker(now);
    }
  }

  void _openBreaker(DateTime now) {
    // Successive trips back off, capped, so a long outage costs almost nothing
    // while a brief one is noticed again quickly.
    _breakerTrips = math.min(_breakerTrips + 1, 8);
    final millis = math.min(
      kBreakerCooldown.inMilliseconds * (1 << (_breakerTrips - 1)),
      kBreakerMaxCooldown.inMilliseconds,
    );
    _breakerOpenUntil = now.add(Duration(milliseconds: millis));
    _breakerTurns++;
    _consecutiveFailures = 0;
    _publishStatus();
  }

  void _closeBreaker() {
    _isKnownBroken = false;
    if (_breakerOpenUntil == null) return;
    _breakerOpenUntil = null;
    _breakerTurns++;
    _breakerTrips = 0;
  }

  /// A clean slate: no answer, no failure, no question on its way, and nothing
  /// known of the way to the endpoint.
  void _forgetAll() {
    _client.close();
    _client = _newClient();
    _inFlight.clear();
    _check = null;
    _cache.clear();
    _consecutiveFailures = 0;
    _closeBreaker();
    _halfOpenProbeInFlight = false;
    if (_transport.httpClientAdapter case final DohAdapter adapter) {
      adapter.forget();
    }
  }

  /// Announces the status if it has changed. A lookup that ends after [close]
  /// may change it, and the closed stream cannot take the event.
  void _publishStatus() {
    final next = !_settings.enabled
        ? DohStatus.off
        : (_breakerOpenUntil != null ? DohStatus.degraded : DohStatus.active);
    if (next == _status) return;
    _status = next;
    if (!_closed) _changes.add(next);
  }

  void _prune(DateTime now) {
    if (_cache.length <= kMaxCacheEntries) return;
    _cache.removeWhere((_, entry) => !entry.expiry.isAfter(now));
    if (_cache.length > kMaxCacheEntries) _cache.clear();
  }
}

DateTime _systemNow() => clock.now();

class _CacheEntry {
  _CacheEntry({required this.ip, required this.expiry});

  /// Null for a negative entry: the lookup was attempted and did not yield an
  /// address, so do not attempt it again until [expiry].
  final String? ip;
  final DateTime expiry;
}
