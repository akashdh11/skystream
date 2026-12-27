/// CloudStream provider ids and episode tokens (plan 2F-3, Ruling 2F-9).
///
/// Both are user data: history, bookmarks and downloads store them, so their
/// shapes are v2's, byte for byte.
library;

import 'dart:convert';

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

/// A CloudStream provider's id: `cs3:<slug>/<internalName>/<providerName>`.
///
/// The first two parts are the plugin's [ExtensionId] (a repository slug and
/// the plugin's internal name, which the same plugin in two repositories
/// shares); the last is the MainAPI's name, which may hold a slash.
abstract final class CloudStreamProviderId {
  /// Every CloudStream provider id starts with this.
  static const String prefix = 'cs3:';

  /// The id of [providerName], a provider of [plugin].
  static String format(ExtensionId plugin, String providerName) =>
      '$prefix${plugin.id}/$providerName';

  /// The plugin and the provider [id] names, or null when it is no CloudStream
  /// provider id or names no plugin or no provider.
  static (ExtensionId plugin, String providerName)? parse(String id) {
    if (!id.startsWith(prefix)) return null;
    final rest = id.substring(prefix.length);
    final first = rest.indexOf('/');
    if (first <= 0) return null;
    final second = rest.indexOf('/', first + 1);
    if (second < 0 || second == first + 1 || second == rest.length - 1) {
      return null;
    }
    return (
      ExtensionId(ExtensionSystem.cloudstream, rest.substring(0, second)),
      rest.substring(second + 1),
    );
  }
}

/// How CloudStream's episode data travels through SkyStream: it can be
/// anything (a path, JSON...), and the player treats some strings (`/...`,
/// `magnet:`) as playable already, so it is wrapped (v2's `token`).
abstract final class CloudStreamTokens {
  static const String _episode = 'cs3data';
  static const String _torrent = 'cs3torrent';

  /// `cs3data:<base64url>`: [data] wrapped.
  static String episode(String data) => _wrap(_episode, data);

  /// `cs3torrent:<base64url>`: a magnet link or torrent address, wrapped.
  static String torrent(String magnet) => _wrap(_torrent, magnet);

  /// Whether [token] is a torrent's.
  static bool isTorrent(String token) => token.startsWith('$_torrent:');

  /// [token]'s data, and whether it was a torrent's. A string that is neither
  /// token comes back as it is (v2's `decodeToken`).
  static ({String data, bool torrent}) decodeEpisode(String token) {
    final colon = token.indexOf(':');
    final scheme = colon < 0 ? '' : token.substring(0, colon);
    if (scheme != _episode && scheme != _torrent) {
      return (data: token, torrent: false);
    }
    return (
      data: utf8.decode(base64Url.decode(token.substring(colon + 1))),
      torrent: scheme == _torrent,
    );
  }

  static String _wrap(String scheme, String data) =>
      '$scheme:${base64Url.encode(utf8.encode(data))}';
}
