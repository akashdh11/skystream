/// A plugin's special stream addresses (plan 2D-12, facts §4.6): v2's
/// `JsBasedProvider._resolveMagicUrl`, split in two.
///
/// - **In the worker**, the parse of a call's value decodes each address
///   ([parseSkyStreamAddress]): a `magic_m3u8:` playlist's base64, and a
///   `MAGIC_PROXY` address's base64 and JSON. So no decode runs on the main
///   isolate (Review Focus 5).
/// - **On the main isolate**, where the local proxy is, each decoded address
///   is resolved through the app's [StreamAddresses]
///   ([resolveSkyStreamAddress]), with the plugin site's clearance merged.
///
/// v2's rule holds throughout: an address that will not decode, or will not
/// resolve, is returned as the plugin gave it. Any other address is returned
/// unchanged. Each such failure is warned of by the error's type alone, never
/// by the address, which can carry a credential.
library;

import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:sky_net/sky_net.dart' show mirrorHostMatches;

import '../js/ports.dart';

/// A stream's or a subtitle's address, as the worker decoded it.
@immutable
sealed class SkyStreamAddress {
  const SkyStreamAddress(this.original);

  /// The address as the plugin gave it: what is kept when it will not
  /// resolve.
  final String original;
}

/// An address the player opens as it is: an ordinary one, or a special one
/// that would not decode.
final class SkyStreamPlainAddress extends SkyStreamAddress {
  const SkyStreamPlainAddress(super.original, {this.decodeFailure});

  /// The type of the error a special address would not decode with, in the
  /// worker, which the main isolate warns of: null for an ordinary address.
  final String? decodeFailure;
}

/// A `magic_m3u8:<base64>` address: a playlist the local proxy serves.
final class SkyStreamInlinePlaylist extends SkyStreamAddress {
  const SkyStreamInlinePlaylist(super.original, this.playlist);

  /// The playlist's text, decoded.
  final String playlist;
}

/// A `MAGIC_PROXY_v1<base64 url>`, `MAGIC_PROXY:<base64 url>` or
/// `MAGIC_PROXY_v2<base64 JSON>` address: one the local proxy serves.
final class SkyStreamProxiedAddress extends SkyStreamAddress {
  const SkyStreamProxiedAddress(
    super.original, {
    required this.url,
    this.headers,
    this.rules,
  });

  /// The address the proxy fetches.
  final String url;

  /// The headers to send it with before the site's clearance is merged: a v2
  /// address's own, else the stream entry's. Null when there are none.
  final Map<String, String>? headers;

  /// A v2 address's `options`, or null when it has none.
  final ProxyRules? rules;
}

const _magicM3u8 = 'magic_m3u8:';
const _proxyV1 = 'MAGIC_PROXY_v1';
const _proxyColon = 'MAGIC_PROXY:';
const _proxyV2 = 'MAGIC_PROXY_v2';

/// What [address] is, decoded as v2 decoded it, for a stream entry whose
/// headers are [headers]. It runs in the worker, in the parse of
/// `loadStreams`' answer. An address that will not decode is plain.
SkyStreamAddress parseSkyStreamAddress(
  String address,
  Map<String, String>? headers,
) {
  try {
    if (address.startsWith(_magicM3u8)) {
      final encoded = address.substring(_magicM3u8.length);
      return SkyStreamInlinePlaylist(
        address,
        utf8.decode(base64.decode(encoded)),
      );
    }
    if (address.startsWith(_proxyV1) || address.startsWith(_proxyColon)) {
      final prefix = address.startsWith(_proxyV1) ? _proxyV1 : _proxyColon;
      return SkyStreamProxiedAddress(
        address,
        url: utf8.decode(base64Decode(address.substring(prefix.length))),
        headers: headers == null ? null : Map.of(headers),
      );
    }
    if (address.startsWith(_proxyV2)) {
      final config = jsonDecode(
        utf8.decode(base64Decode(address.substring(_proxyV2.length))),
      ) as Map<String, dynamic>;
      final url = config['url'] as String;
      final own = config['headers'] != null
          ? Map<String, String>.from(config['headers'] as Map<dynamic, dynamic>)
          : (headers == null ? null : Map.of(headers));
      final options = config['options'] != null
          ? _rulesOf(config['options'] as Map<String, dynamic>)
          : null;
      return SkyStreamProxiedAddress(
        address,
        url: url,
        headers: own,
        rules: options,
      );
    }
  } on Object catch (error) {
    // v2 kept an address that would not decode as the plugin gave it. Its
    // error's type goes along for the warning; its text could quote it.
    return SkyStreamPlainAddress(
      address,
      decodeFailure: '${error.runtimeType}',
    );
  }
  return SkyStreamPlainAddress(address);
}

/// v2's `ProxyOptions.fromJson`.
ProxyRules _rulesOf(Map<String, dynamic> json) => ProxyRules(
  mirrorHosts:
      (json['mirrorHosts'] as List<dynamic>?)?.map((e) => '$e').toList() ??
      const [],
  keepCookies:
      (json['keepCookies'] as List<dynamic>?)?.map((e) => '$e').toList() ??
      const [],
  referer: (json['referer'] as Object?)?.toString(),
);

/// The address the player opens for [address], resolved on the main isolate
/// through [addresses], as v2's `_resolveMagicUrl` resolved it:
/// - a plain address is itself;
/// - a playlist is served by the local proxy;
/// - a proxied address goes through the local proxy with its headers, the
///   clearance of its own site merged in (`ClearanceAccess.withClearance`,
///   which leaves them as they are when the site holds none), and the names
///   of the clearance's cookies. v2 sent the cookies of the plugin's site
///   there, on whatever site the stream was: now only those that the plugin's
///   options name for it ([_ofThePluginsSite]).
///
/// [mainUrl] is the plugin's site: its custom base URL, else its manifest's
/// (v2's `mainUrl`). A stream for which neither the plugin nor its own site's
/// clearance names an agent gets the one this site was cleared with: some
/// servers bind a link to the agent that asked for it. Empty or no address, it
/// holds no clearance. Null means it could not be read, which in v2 failed
/// every proxied address.
///
/// Whatever fails keeps the address as the plugin gave it, and is told to
/// [warn] by the error's type only: an address that would not decode in the
/// worker, one that would not resolve here, and a proxied one of a plugin
/// whose base URL is not text.
Future<String> resolveSkyStreamAddress(
  SkyStreamAddress address, {
  required StreamAddresses addresses,
  required ClearanceAccess clearance,
  required String? mainUrl,
  void Function(String line)? warn,
}) async {
  try {
    switch (address) {
      case SkyStreamPlainAddress(:final original, :final decodeFailure):
        if (decodeFailure != null) {
          warn?.call(
            'a stream address would not decode ($decodeFailure); it is kept '
            'as given',
          );
        }
        return original;
      case SkyStreamInlinePlaylist(:final playlist):
        return await addresses.servePlaylist(playlist);
      case SkyStreamProxiedAddress(:final url, :final headers, :final rules):
        if (mainUrl == null) {
          warn?.call(
            "a proxied stream address is kept as given: the plugin's base URL "
            'is not text',
          );
          return address.original;
        }
        final stream = Uri.tryParse(url);
        final sticky = headers ?? const <String, String>{};
        final fromHome = stream == null || rules == null
            ? const <String, String>{}
            : _ofThePluginsSite(clearance, mainUrl, stream, rules);
        final sent = stream == null
            ? sticky
            : clearance.withClearance(stream, _withCookies(sticky, fromHome));
        final agent = _agentOf(sent) == null
            ? _agentOfSite(clearance, mainUrl)
            : null;
        return await addresses.proxy(
          url,
          headers: agent == null ? sent : {...sent, 'User-Agent': agent},
          rules: rules,
          clearanceCookies: stream == null
              ? const []
              : {
                  ...fromHome.keys,
                  ...clearanceCookieNames(clearance, stream),
                }.toList(),
        );
    }
  } on Object catch (error) {
    warn?.call(
      'a stream address would not resolve (${error.runtimeType}); it is kept '
      'as given',
    );
    return address.original;
  }
}

/// The cookies of the clearance that the site at [mainUrl] holds and that
/// [rules] send to [stream] as well: all of them to a mirror host, and to any
/// other those that it keeps.
Map<String, String> _ofThePluginsSite(
  ClearanceAccess clearance,
  String mainUrl,
  Uri stream,
  ProxyRules rules,
) {
  final site = Uri.tryParse(mainUrl);
  if (site == null || site.host.isEmpty) return const {};
  // As the stream is asked: over http without those for https alone.
  final held = _cookiesIn(
    clearance.withClearance(site.replace(scheme: stream.scheme), const {}),
  );
  final toMirror = rules.mirrorHosts.any(
    (entry) => mirrorHostMatches(stream.host, entry),
  );
  return {
    for (final MapEntry(key: name, :value) in held.entries)
      if (toMirror || rules.keepCookies.contains(name)) name: value,
  };
}

/// [headers] with [cookies] among their own, which give way to them.
Map<String, String> _withCookies(
  Map<String, String> headers,
  Map<String, String> cookies,
) {
  if (cookies.isEmpty) return headers;
  final all = {..._cookiesIn(headers), ...cookies};
  return {
    for (final MapEntry(:key, :value) in headers.entries)
      if (key.toLowerCase() != 'cookie') key: value,
    'Cookie': [for (final MapEntry(:key, :value) in all.entries) '$key=$value']
        .join('; '),
  };
}

/// The cookies that [headers] send, by name.
Map<String, String> _cookiesIn(Map<String, String> headers) => {
  for (final MapEntry(:key, :value) in headers.entries)
    if (key.toLowerCase() == 'cookie')
      for (final pair in value.split(';'))
        if (pair.indexOf('=') case final at when at > 0)
          pair.substring(0, at).trim(): pair.substring(at + 1).trim(),
};

String? _agentOf(Map<String, String> headers) => headers.entries
    .where((header) => header.key.toLowerCase() == 'user-agent')
    .firstOrNull
    ?.value;

/// The agent that the site at [mainUrl] was cleared with, null when it holds no
/// clearance. Asked over https: over http a clearance may show nothing.
String? _agentOfSite(ClearanceAccess clearance, String mainUrl) {
  final site = Uri.tryParse(mainUrl);
  if (site == null || site.host.isEmpty) return null;
  return _agentOf(
    clearance.withClearance(site.replace(scheme: 'https'), const {}),
  );
}

/// The names of the cookies [site]'s clearance holds (v2's
/// `Clearance.forUri(site)?.cookies.keys`), read from the Cookie header
/// [ClearanceAccess.withClearance] gives for no headers of the plugin's: every
/// cookie there is the clearance's. None when the site holds no clearance.
List<String> clearanceCookieNames(ClearanceAccess clearance, Uri site) =>
    _cookiesIn(clearance.withClearance(site, const {})).keys.toList();
