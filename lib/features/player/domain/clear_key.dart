/// Turning what a plugin hands us into a usable ClearKey.
///
/// Plugins carry the key in whatever shape their upstream playlist used, and
/// the shapes genuinely differ: Kodi-style `inputstream.adaptive` props use
/// `kid:key` hex pairs, while W3C JWK sources emit base64url. Getting this
/// wrong does not throw — a wrong key decrypts to noise — so parsing is strict
/// and returns null rather than guessing.
///
/// The key does not have to be in the playlist. The W3C ClearKey licence
/// exchange is a plain JSON request/response with no CDM behind it, so
/// [fetchClearKeys] can complete it where [clearKeysFor] comes up empty.
///
/// ClearKey needs no CDM. Widevine is the engine's to play: Android's does, with
/// the system's own CDM, and the ones of Windows, Linux and Apple don't
/// (`EngineCapabilities.widevine`). PlayReady is out of reach everywhere,
/// regardless of what a manifest advertises.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:sky_core/sky_core.dart';
import 'package:sky_net/sky_net.dart' show isWebAddress;

import '../../../l10n/generated/app_localizations.dart';
import 'playback_source_mapping.dart' show addressOf;
import 'source_client.dart';
import 'stream_resolver.dart';

/// A 16-byte content key and the key ID it decrypts.
class ClearKey {
  const ClearKey({required this.keyId, required this.key});

  /// The KID the media declares in `tenc` / the manifest's `default_KID`.
  final Uint8List keyId;

  /// The 16-byte AES key.
  final Uint8List key;
}

/// Why a stream's DRM cannot be opened, for telling the user something useful.
enum DrmObstacle {
  /// It takes Widevine's CDM, which the engine may have.
  widevine,

  /// It takes PlayReady's CDM, which no engine here has. Never openable.
  playready,

  /// ClearKey, but the key must come from a licence server rather than the
  /// playlist. The one obstacle worth attempting - see [fetchClearKeys]; this
  /// is what remains when that attempt comes back empty, and when the engine got
  /// no licence that works.
  licenceServer,

  /// Encrypted, but nothing identifies how, or the keys that came with the link
  /// don't fit.
  unknown,
}

/// Classifies DRM that [clearKeysFor] finds no usable keys for.
///
/// Returns null when the stream is not encrypted, or when it brings usable keys
/// of its own: then it is ClearKey, whatever else it says. The distinction
/// matters: Widevine and PlayReady are out of reach without a CDM, while a
/// missing ClearKey is the source's fault, and a user told only "DRM" cannot
/// tell those apart.
///
/// What the link says of itself ([StreamResult.drmKind]) counts before its
/// licence's address: few of those have the system's name in them.
DrmObstacle? drmObstacleFor(StreamResult stream) {
  if (clearKeysFor(stream).isNotEmpty) return null;
  final kind = stream.drmKind;
  if (kind == DrmKind.widevine) return DrmObstacle.widevine;
  if (kind == DrmKind.playready) return DrmObstacle.playready;
  final licence = stream.licenseUrl;
  if (licence == null && stream.drmKey == null && stream.drmKid == null) {
    return null; // not encrypted at all
  }
  if (kind == null) {
    final lower = licence?.toLowerCase() ?? '';
    if (lower.contains('widevine')) return DrmObstacle.widevine;
    if (lower.contains('playready')) return DrmObstacle.playready;
  }
  if (licence != null && licence.isNotEmpty) return DrmObstacle.licenceServer;
  return DrmObstacle.unknown;
}

/// A short, honest explanation of [obstacle].
String describeDrmObstacle(AppLocalizations l10n, DrmObstacle obstacle) =>
    switch (obstacle) {
      DrmObstacle.widevine => l10n.playerDrmWidevine,
      DrmObstacle.playready => l10n.playerDrmPlayReady,
      DrmObstacle.licenceServer => l10n.playerDrmLicenceServer,
      DrmObstacle.unknown => l10n.playerDrmUnknown,
    };

/// Extracts a usable ClearKey from [stream], or null when there is not one.
///
/// Synchronous, so it stays usable on the path that builds the engine's media
/// options. Returns null for licence-server DRM, which costs a round trip -
/// [fetchClearKeys] is the one that goes and asks.
ClearKey? clearKeyFor(StreamResult stream) {
  final rawKey = stream.drmKey;
  final rawKid = stream.drmKid;
  if (rawKey == null || rawKey.isEmpty) return null;

  // Some plugins pack both halves into drmKey as "kid:key".
  var keyText = rawKey.trim();
  var kidText = rawKid?.trim();
  if (keyText.contains(':')) {
    final parts = keyText.split(':');
    if (parts.length == 2) {
      kidText ??= parts[0].trim();
      keyText = parts[1].trim();
    }
  }
  if (kidText == null || kidText.isEmpty) return null;

  final key = _decode16(keyText);
  final keyId = _decode16(kidText);
  if (key == null || keyId == null) return null;
  return ClearKey(keyId: keyId, key: key);
}

/// Every ClearKey key [stream] carries, as the player's port takes them:
/// lowercase hex key ID to lowercase hex key.
///
/// The pair [clearKeyFor] takes is taken the same way. Several come as a JWK
/// Set (`{"keys":[{"kid":…,"k":…}]}`), as an object of IDs and keys, or as
/// `kid:key` pairs with commas, semicolons or white space between them.
///
/// Empty when there is none, and when one of several can't be read: a wrong key
/// decrypts to noise, so nothing is guessed.
Map<String, String> clearKeysFor(StreamResult stream) {
  if (clearKeyFor(stream) case final one?) return _inHex([one]);
  final keys = [
    for (final (kid, key) in _pairsIn(stream.drmKey?.trim() ?? ''))
      _pair(kid, key, null),
  ];
  return keys.contains(null) ? const {} : _inHex(keys.nonNulls);
}

/// The IDs and keys in [text], as they are written there. A part that is no
/// pair gives two nulls.
Iterable<(Object?, Object?)> _pairsIn(String text) {
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    decoded = null; // Not JSON.
  }
  if (decoded is Map) {
    final entries = decoded['keys'];
    return entries is List
        ? entries.map(
            (entry) => entry is Map
                ? (entry['kid'], entry['k'] ?? entry['key'])
                : (null, null),
          )
        : decoded.entries.map((entry) => (entry.key, entry.value));
  }
  return text
      // White space parts two pairs, but not an ID from its key.
      .replaceAll(RegExp(r'\s*:\s*'), ':')
      .split(RegExp(r'[,;\s]+'))
      .where((pair) => pair.isNotEmpty)
      .map(
        (pair) => switch (pair.split(':')) {
          [final kid, final key] => (kid, key),
          _ => (null, null),
        },
      );
}

/// [keys] in hex, by their IDs. Of two for one ID, the first stays.
Map<String, String> _inHex(Iterable<ClearKey> keys) {
  String hex(Uint8List bytes) =>
      [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();
  final byId = <String, String>{};
  for (final pair in keys) {
    byId.putIfAbsent(hex(pair.keyId), () => hex(pair.key));
  }
  return byId;
}

/// Decodes a 16-byte value written as hex or base64url.
///
/// Hex is tried first, with hyphens removed so a UUID-form KID works. That
/// stripping must NOT happen before the base64url attempt: `-` is a legal
/// base64url character, and removing it silently corrupts the value into a
/// key that decrypts to noise instead of failing.
Uint8List? _decode16(String value) {
  final trimmed = value.trim();

  final hex = trimmed.replaceAll('-', '');
  if (hex.length == 32) {
    final out = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      final byte = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
      if (byte == null) return null;
      out[i] = byte;
    }
    return out;
  }

  // base64url, with or without padding, on the ORIGINAL text.
  try {
    final padded = trimmed.padRight((trimmed.length + 3) & ~3, '=');
    final bytes = base64Url.decode(padded);
    return bytes.length == 16 ? Uint8List.fromList(bytes) : null;
  } catch (_) {
    return null;
  }
}

/// Every key [stream] carries ([clearKeysFor]), else every key its licence
/// server answers with.
///
/// The W3C ClearKey exchange is deliberately trivial - POST the KIDs you want,
/// get a JWK Set back - which makes it the one licence flow a player with no
/// CDM can finish. Streams whose key lives on a server were previously refused
/// outright, so this is the difference between playing and not.
///
/// Empty when there is none to be had. Never throws and never hangs: every
/// failure is an empty answer, because the caller's fallback is
/// [describeDrmObstacle] and a stream that was already unplayable must not be
/// able to take playback down with it.
///
/// [client] is injected for tests; when omitted a client is created and closed
/// here.
Future<Map<String, String>> fetchClearKeys(
  StreamResult stream, {
  http.Client? client,
  Duration timeout = const Duration(seconds: 6),
}) async {
  final inline = clearKeysFor(stream);
  if (inline.isNotEmpty) return inline;
  final answer = await _licenceAnswer(stream, client, timeout);
  if (answer == null) return const {};
  return _clearKeysFromLicence(answer, _declaredKid(stream));
}

/// The key ID the media declares, when [stream] tells it.
Uint8List? _declaredKid(StreamResult stream) =>
    stream.drmKid == null ? null : _decode16(stream.drmKid!);

/// What the licence server of [stream] answers when it is asked for a key. Null
/// when there is nobody to ask, and on every failure.
Future<String?> _licenceAnswer(
  StreamResult stream,
  http.Client? client,
  Duration timeout,
) async {
  // Widevine and PlayReady servers want a CDM challenge we cannot build, so
  // asking them is a wasted round trip in front of the same refusal.
  if (drmObstacleFor(stream) != DrmObstacle.licenceServer) return null;

  final uri = addressOf(stream.licenseUrl!, windowsPaths: false);
  if (uri == null || !isWebAddress(uri)) return null;

  final declaredKid = _declaredKid(stream);

  // One identity across probe, licence and engine: a CDN that ties a signed
  // URL to its requester will 403 the odd one out.
  final headers = headersBeside(stream, uri, signIn: true);

  final owned = client == null;
  final agent = client ?? sourceClient();
  final deadline = DateTime.now().add(timeout);
  Duration remaining() {
    final left = deadline.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  try {
    http.Response? response;
    if (declaredKid != null) {
      response = await _send(
        () => agent.post(
          uri,
          headers: {...headers, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'kids': [_base64Url(declaredKid)],
            'type': 'temporary',
          }),
        ),
        remaining(),
      );
    }

    // The POST is what the spec says, but a good number of IPTV "licence
    // servers" are a static JSON file behind a CDN that answers 405 to it.
    response ??= await _send(
      () => agent.get(uri, headers: headers),
      remaining(),
    );
    if (response == null) return null;

    // Not `response.body`, which throws when the server's type header is wrong.
    // Every shape of a key is ASCII.
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  } finally {
    if (owned) agent.close();
  }
}

/// Runs one licence request under [budget], flattening every failure - socket,
/// timeout, non-2xx - into a null so the caller only has one case to handle.
Future<http.Response?> _send(
  Future<http.Response> Function() request,
  Duration budget,
) async {
  try {
    final response = await request().timeout(budget);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    return response;
  } catch (_) {
    return null;
  }
}

/// Reads a licence response into a key.
///
/// The spec's answer is a JWK Set of base64url `k`/`kid` pairs, but real
/// servers also send hex under `key`, a single flat object, or just the pair
/// as text. Each of those is unambiguous, and [_decode16] rejects anything
/// that is not sixteen bytes, so accepting them costs no correctness.
ClearKey? _clearKeyFromLicence(String body, Uint8List? declaredKid) {
  final trimmed = body.trim();
  if (trimmed.isEmpty) return null;

  Object? decoded;
  try {
    decoded = jsonDecode(trimmed);
  } catch (_) {
    decoded = null; // Not JSON; the text shapes below still might work.
  }

  if (decoded is Map) {
    final entries = decoded['keys'];
    if (entries is List) {
      // A manifest that encrypts audio and video separately gets several
      // entries back, and only the declared KID's key decrypts this media.
      for (final entry in entries) {
        if (entry is! Map) continue;
        final pair = _pair(
          entry['kid'],
          entry['k'] ?? entry['key'],
          declaredKid,
        );
        if (pair != null) return pair;
      }
      return null;
    }
    return _pair(decoded['kid'], decoded['k'] ?? decoded['key'], declaredKid);
  }

  return _pairFromText(decoded is String ? decoded : trimmed, declaredKid);
}

/// Reads every key in a licence response: the one [_clearKeyFromLicence] takes,
/// and with it the rest of its JWK Set, each under the ID it names. Sound and
/// picture can have keys of their own.
///
/// Empty when that one is refused. An answer without the declared KID's key
/// can't play the media, whatever else is in it.
Map<String, String> _clearKeysFromLicence(String body, Uint8List? declaredKid) {
  final one = _clearKeyFromLicence(body, declaredKid);
  if (one == null) return const {};
  return _inHex([
    one,
    for (final (kid, key) in _pairsIn(body)) ?_pair(kid, key, null),
  ]);
}

/// Pairs one licence entry's key with the KID it belongs to.
///
/// A key used against the wrong KID decrypts to noise instead of failing, so a
/// server that names a KID we did not ask for is refused rather than tried.
ClearKey? _pair(Object? rawKid, Object? rawKey, Uint8List? declaredKid) {
  if (rawKey is! String) return null;
  final key = _decode16(rawKey);
  if (key == null) return null;

  final kid = rawKid is String ? _decode16(rawKid) : null;
  if (declaredKid != null) {
    if (kid != null && !_sameBytes(kid, declaredKid)) return null;
    return ClearKey(keyId: declaredKid, key: key);
  }
  if (kid == null) return null; // nothing anywhere says what this key opens
  return ClearKey(keyId: kid, key: key);
}

/// A response that is not JSON: either `kid:key`, or - when the media already
/// declares its KID - the bare key on its own.
ClearKey? _pairFromText(String text, Uint8List? declaredKid) {
  final trimmed = text.trim();
  final parts = trimmed.split(':');
  if (parts.length == 2) {
    return _pair(parts[0].trim(), parts[1].trim(), declaredKid);
  }
  if (declaredKid == null) return null;
  final key = _decode16(trimmed);
  return key == null ? null : ClearKey(keyId: declaredKid, key: key);
}

/// base64url with the padding stripped, which is how the W3C request carries
/// its KIDs.
String _base64Url(Uint8List bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
