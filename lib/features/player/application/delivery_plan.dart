/// How one source reaches the engine, by the port's rules.
library;

import 'dart:isolate';

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../data/proxy/cookie_jar.dart' show holdsCheckCookie;

/// The way a source was handed over.
enum AppRoute { direct, proxy }

/// What becomes of a source. See [planDelivery].
@immutable
sealed class DeliveryPlan {
  const DeliveryPlan();
}

/// The engine opens [source].
final class Handed extends DeliveryPlan {
  const Handed(
    this.source, {
    this.via = AppRoute.direct,
    this.reason,
    this.degraded,
  });

  final PlaybackSource source;

  /// Anything but [AppRoute.direct] tells that the gateway made [source], and
  /// that it goes back there once nothing plays it.
  final AppRoute via;

  /// Why it goes through the proxy, with [AppRoute.proxy].
  final ProxyReason? reason;

  /// What is lost, for a source the engine plays only in part.
  final DegradedReason? degraded;
}

/// The engine can't play the source: on to the next mirror.
final class Skipped extends DeliveryPlan {
  const Skipped(this.reason, {this.interceptorGone = false});

  final UnplayableReason reason;

  /// Whether it is for want of the extension's interceptor it plays through: a
  /// new link brings another.
  final bool interceptorGone;
}

/// The engine plays the source only in part: it is kept for when nothing else
/// is left.
final class Deferred extends DeliveryPlan {
  const Deferred(this.reason);

  final DegradedReason reason;
}

/// Whether the manifest of [source] has to be read before its delivery is
/// decided: that of a DASH source, on an engine without live DASH or several
/// periods, or on one that takes one key where the source brought several.
bool needsMpd(PlaybackSource source, EngineCapabilities capabilities) =>
    source is RemoteSource &&
    source.mediaType == MediaType.dash &&
    (!capabilities.dashLive ||
        !capabilities.dashMultiPeriod ||
        (capabilities.clearKey &&
            !capabilities.clearKeyMultiKey &&
            source.clearKeys.length > 1));

/// Whether an engine with [capabilities] opens [source] itself and loses nothing
/// of it, as far as that can be told without its manifest: [planDelivery] asks no
/// gateway for it then.
bool opensAsItIs(
  PlaybackSource source,
  EngineCapabilities capabilities, {
  bool dnsOverHttps = false,
}) =>
    !needsMpd(source, capabilities) &&
    deliveryFor(source, capabilities, dnsOverHttps: dnsOverHttps) ==
        const Direct();

/// From how many characters on a manifest is read on an isolate of its own: 1.8
/// million took a fast Mac a tenth of a second.
const int _aside = 256 << 10;

/// What the DASH manifest [text] says of itself, or null when it is none: the
/// engine tells what is wrong with it.
Future<MpdSummary?> mpdSummaryOf(String text) async {
  try {
    return text.length < _aside
        ? MpdProbe.parse(text)
        : await Isolate.run(() => MpdProbe.parse(text));
  } on FormatException {
    return null;
  }
}

/// Why the app's proxy may open a source that an engine with [capabilities] has
/// failed to open by itself, or null when it would fail there as well. [kind]
/// and [httpStatus] are the engine's words for the failure, and [hasPlayed] says
/// whether it has shown a picture of the source by itself.
///
/// It is for one more try at the same link, before a new one is asked for and
/// before the next source gets its turn. What an engine can't do from the first
/// request on belongs into [deliveryFor]: no try is lost then.
ProxyReason? secondWayFor(
  RemoteSource source,
  EngineCapabilities capabilities, {
  required FailureKind kind,
  int? httpStatus,
  bool hasPlayed = false,
}) {
  if (isLoopback(source.uri)) return null;
  if (kind == FailureKind.tls) return ProxyReason.tls;
  // What has played had all it needs, whatever its server says now.
  if (hasPlayed || httpStatus == null) return null;
  // No engine knows why a server refuses. One that wants its cookie back says
  // the same as one whose link has run out, so this is worth a try and no more.
  // Or it sends whoever comes without the cookie round in a circle, and the last
  // word is a redirect.
  final wantsCookie =
      httpStatus == 401 ||
      httpStatus == 403 ||
      httpStatus >= 300 && httpStatus < 400;
  if (wantsCookie && !capabilities.serverCookies) return ProxyReason.cookies;
  // Or it is the name of who asks, or how. A server of keys that refuses says
  // nothing of the film's.
  if (kind == FailureKind.drm) return null;
  return switch (httpStatus) {
    403 || 428 when mayHaveOtherName(source) => ProxyReason.agent,
    400 || 416 when mayHaveOtherForm(source) => ProxyReason.parts,
    _ => null,
  };
}

/// Whether the proxy may ask for [source] under another name than its own. It does
/// so neither for what holds under this one alone, a site's check, nor for an
/// extension's interceptor.
bool mayHaveOtherName(RemoteSource source) =>
    source.interceptorHandle == null && !holdsCheckCookie(source.headers);

/// Whether the proxy may ask for [source] in another form than the engine does:
/// a film in one file. What an extension's interceptor answers is its own.
bool mayHaveOtherForm(RemoteSource source) =>
    source.mediaType == MediaType.progressive &&
    source.interceptorHandle == null;

/// How [source] reaches an engine with [capabilities], and through [gateway]
/// where it has to.
///
/// [mpd] is its manifest's, when [needsMpd] asked for it. [allowDegraded] hands
/// over a source the engine plays only in part, instead of deferring it.
/// [secondWay] is what [secondWayFor] said of it, or that its server slows each
/// connection: what the engine would fetch by itself goes through [gateway]
/// then.
Future<DeliveryPlan> planDelivery(
  PlaybackSource source,
  EngineCapabilities capabilities, {
  required ProxyGateway gateway,
  MpdSummary? mpd,
  bool dnsOverHttps = false,
  bool allowDegraded = false,
  ProxyReason? secondWay,
}) async {
  if (source is RemoteSource &&
      capabilities.clearKey &&
      !capabilities.clearKeyMultiKey) {
    source = _withNamedKey(source, mpd);
  }

  switch (deliveryFor(
    source,
    capabilities,
    mpd: mpd,
    dnsOverHttps: dnsOverHttps,
  )) {
    case Unplayable(:final reason):
      return Skipped(reason);
    case ViaProxy(:final reason):
      try {
        return Handed(
          await gateway.wrap(source as RemoteSource, reason),
          via: AppRoute.proxy,
          reason: reason,
        );
      } on ProxyUnavailable {
        // The DNS setting is an aid: where it can't be had the source plays
        // without it, as the app's own requests do. What else a proxy is for,
        // the source can't do without.
        if (reason != ProxyReason.dnsOverHttps) {
          return Skipped(
            UnplayableReason.proxy,
            interceptorGone: reason == ProxyReason.interceptor,
          );
        }
        return planDelivery(
          source,
          capabilities,
          gateway: gateway,
          mpd: mpd,
          allowDegraded: allowDegraded,
          secondWay: secondWay,
        );
      }
    case Direct(:final degraded):
      if (degraded != null && !allowDegraded) return Deferred(degraded);
      // [deliveryFor] leaves what is on this device alone. A playlist that an
      // extension has written is there, and what it names is on the web, which
      // this engine looks up without the viewer's DNS.
      if (dnsOverHttps &&
          !capabilities.dnsOverHttps &&
          source is RemoteSource) {
        try {
          final wrapped = await gateway.wrap(source, ProxyReason.dnsOverHttps);
          if (!identical(wrapped, source)) {
            return Handed(
              wrapped,
              via: AppRoute.proxy,
              reason: ProxyReason.dnsOverHttps,
              degraded: degraded,
            );
          }
        } on ProxyUnavailable {
          // It plays without, as any other source does.
        }
      }
      if (secondWay != null &&
          source is RemoteSource &&
          !isLoopback(source.uri)) {
        try {
          return Handed(
            await gateway.wrap(source, secondWay),
            via: AppRoute.proxy,
            reason: secondWay,
            degraded: degraded,
          );
        } on ProxyUnavailable {
          // The engine can play it, only more slowly.
          if (secondWay != ProxyReason.slowHost) {
            return Skipped(
              UnplayableReason.proxy,
              interceptorGone: source.interceptorHandle != null,
            );
          }
        }
      }
      return Handed(source, degraded: degraded);
  }
}

/// [source] with the one key its manifest names, for an engine that takes one.
/// As it is when the manifest names none or several, or one it hasn't got.
RemoteSource _withNamedKey(RemoteSource source, MpdSummary? mpd) {
  if (source.clearKeys.length <= 1) return source;
  final kid = mpd?.defaultKids.singleOrNull;
  final key = source.clearKeys[kid];
  return key == null ? source : source.copyWith(clearKeys: {kid!: key});
}
