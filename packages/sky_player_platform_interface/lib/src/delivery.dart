import 'package:meta/meta.dart';

import 'capabilities.dart';
import 'dash/mpd_probe.dart';
import 'media_type.dart';
import 'playback_source.dart';
import 'value_type.dart';

/// Why a source goes through the app's own proxy.
enum ProxyReason {
  /// The source needs a request header the engine can't send.
  headers,

  /// An extension wants to see the source's requests, and the engine can't let
  /// it.
  interceptor,

  /// The viewer chose a DNS resolver the engine can't use.
  dnsOverHttps,

  /// The engine shares no TLS version with the server. [deliveryFor] never
  /// answers this: it is for the caller, once the engine has said
  /// `FailureKind.tls`.
  tls,

  /// The server may want a cookie back that it has set itself, and the engine
  /// doesn't send it (`EngineCapabilities.serverCookies`). [deliveryFor] never
  /// answers this: it is for the caller, once the server has refused the source.
  cookies,

  /// The source has an `Authorization`, and the engine might show it to another
  /// server that a playlist or a manifest leads to
  /// (`EngineCapabilities.authorizationStays`).
  authorization,

  /// The server gives each connection less than the film needs, and the proxy
  /// reads over several at once. [deliveryFor] never answers this: it is for the
  /// caller, once a film loads more slowly than it plays and the proxy has
  /// measured that several bring more.
  slowHost,

  /// The server may refuse the source for the name of who asks: some take no
  /// browsers, others nobody else. The proxy asks once more under another.
  /// [deliveryFor] never answers this: it is for the caller, once the server has
  /// refused the source, or is known to do so.
  agent,

  /// Nothing has come of the source, and its server answers over IPv4. In some
  /// networks IPv6 takes a connection and leads nowhere, which no engine need
  /// notice. The proxy takes IPv4 first. [deliveryFor] never answers this: it is
  /// for the caller, once the engine has given up.
  silence,

  /// The server may refuse how the engine asks: some send nothing without an end
  /// (`bytes=0-`), others no more than so many bytes at once. The proxy asks in
  /// those forms. [deliveryFor] never answers this: it is for the caller, once
  /// the engine was refused, or the server is known to do so.
  parts,
}

/// Why an engine can't play a source at all.
enum UnplayableReason {
  hls,
  dash,
  dashLive,
  clearKey,
  clearKeyMultiKey,
  widevine,

  /// The source needs the proxy, and the proxy can't serve it
  /// ([ProxyUnavailable]). [deliveryFor] never answers this: it is for the
  /// caller, once [ProxyGateway.wrap] has failed.
  proxy,
}

/// What a source loses on an engine that still plays it.
enum DegradedReason {
  /// Only the longest of the manifest's periods plays.
  dashLongestPeriodOnly,
}

/// How a source reaches an engine. See [deliveryFor].
@immutable
sealed class Delivery with ValueType {
  const Delivery();
}

/// The engine opens the source as it is.
final class Direct extends Delivery {
  const Direct({this.degraded});

  /// Null when nothing is lost.
  final DegradedReason? degraded;

  @override
  List<Object?> get fields => [degraded];
}

/// The engine opens what [ProxyGateway.wrap] makes of the source.
final class ViaProxy extends Delivery {
  const ViaProxy(this.reason);
  final ProxyReason reason;

  @override
  List<Object?> get fields => [reason];
}

/// The engine can't play the source.
final class Unplayable extends Delivery {
  const Unplayable(this.reason);
  final UnplayableReason reason;

  @override
  List<Object?> get fields => [reason];
}

/// How [source] reaches an engine with [capabilities].
///
/// Give what `PlayerEngine.capabilitiesFor` answered for this source, and
/// [mpd] when the source is DASH and its manifest was read. [dnsOverHttps]
/// tells whether the viewer chose a resolver.
///
/// A proxy stands in front of a stream only when the engine can't do without:
/// one that sends every header gets a `Cookie` directly.
Delivery deliveryFor(
  PlaybackSource source,
  EngineCapabilities capabilities, {
  MpdSummary? mpd,
  bool dnsOverHttps = false,
}) {
  // TorrServer serves a torrent, and a file needs no server.
  if (source is! RemoteSource) return const Direct();

  final unplayable = _unplayable(source, capabilities, mpd);
  if (unplayable != null) return Unplayable(unplayable);

  // A loopback address is one of the app's own servers already, or a proxy a
  // plugin asked for.
  if (!isLoopback(source.uri)) {
    if (source.interceptorHandle != null && !capabilities.videoInterceptor) {
      return const ViaProxy(ProxyReason.interceptor);
    }
    if (dnsOverHttps && !capabilities.dnsOverHttps) {
      return const ViaProxy(ProxyReason.dnsOverHttps);
    }
    if (!source.headers.keys.every(capabilities.headers._sends)) {
      return const ViaProxy(ProxyReason.headers);
    }
    // A file in one piece leads nowhere else.
    if (source.mediaType != MediaType.progressive &&
        !capabilities.authorizationStays &&
        source.headers.keys.any((it) => it.toLowerCase() == 'authorization')) {
      return const ViaProxy(ProxyReason.authorization);
    }
  }

  final severalPeriods =
      source.mediaType == MediaType.dash && (mpd?.periodCount ?? 1) > 1;
  if (severalPeriods && !capabilities.dashMultiPeriod) {
    return const Direct(degraded: DegradedReason.dashLongestPeriodOnly);
  }
  return const Direct();
}

UnplayableReason? _unplayable(
  RemoteSource source,
  EngineCapabilities capabilities,
  MpdSummary? mpd,
) {
  if (source.mediaType == MediaType.hls && !capabilities.hls) {
    return UnplayableReason.hls;
  }
  if (source.mediaType == MediaType.dash) {
    if (!capabilities.dash) return UnplayableReason.dash;
    final live = mpd?.isLive ?? source.isLiveHint ?? false;
    if (live && !capabilities.dashLive) return UnplayableReason.dashLive;
  }
  if (source.drm == DrmScheme.widevine && !capabilities.widevine) {
    return UnplayableReason.widevine;
  }
  if (source.clearKeys.isNotEmpty) {
    if (!capabilities.clearKey) return UnplayableReason.clearKey;
    if (keyCountOf(source, mpd) > 1 && !capabilities.clearKeyMultiKey) {
      return UnplayableReason.clearKeyMultiKey;
    }
  }
  return null;
}

/// How many ClearKey keys [source] is played with: as many as its manifest
/// names. Where that names none, or was not read, every key the source brought
/// may be needed.
int keyCountOf(RemoteSource source, MpdSummary? mpd) => switch (mpd) {
  MpdSummary(:final defaultKids) when defaultKids.isNotEmpty =>
    defaultKids.length,
  _ => source.clearKeys.length,
};

/// Whether [uri] is on this device: `127.0.0.1`, `localhost` or `::1`.
bool isLoopback(Uri uri) =>
    const {'127.0.0.1', 'localhost', '::1'}.contains(uri.host);

extension on HeaderSupport {
  bool _sends(String header) => switch (this) {
    HeaderSupport.all => true,
    HeaderSupport.none => false,
    HeaderSupport.userAgentAndReferer => const {
      'user-agent',
      'referer',
    }.contains(header.toLowerCase()),
    HeaderSupport.userAgentAndCookie => const {
      'user-agent',
      'cookie',
    }.contains(header.toLowerCase()),
  };
}

/// The app's proxy, as the player sees it.
abstract interface class ProxyGateway {
  /// [source] as the proxy serves it: its address is a loopback one, and so is
  /// that of each of its subtitles that a server has. It names no interceptor,
  /// and it carries only the headers the engine must still send. Its keys, its
  /// type and its live hint stay.
  ///
  /// What is on this device already stays as it is: a source whose address is a
  /// loopback one comes back unchanged, an interceptor it names included, and a
  /// `file:` subtitle keeps its address. But for a playlist that the proxy holds
  /// itself: what that one names is on the web.
  ///
  /// Throws [ProxyUnavailable] when the proxy can't serve it. Another mirror
  /// may still play.
  Future<RemoteSource> wrap(RemoteSource source, ProxyReason reason);

  /// Lets go of what [wrapped] needs, once nothing plays it any more. A source
  /// this gateway didn't wrap is left alone.
  void release(RemoteSource wrapped);
}

/// The proxy can't serve a source.
final class ProxyUnavailable implements Exception {
  const ProxyUnavailable(this.reason, this.message);

  /// Why the source needed the proxy.
  final ProxyReason reason;

  /// What went wrong. It holds no address and no header.
  final String message;

  @override
  String toString() => 'ProxyUnavailable(${reason.name}): $message';
}
