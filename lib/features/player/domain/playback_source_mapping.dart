/// Turning one resolved link into what an engine opens.
library;

import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show StreamResult, SubtitleFile;
import 'package:sky_net/sky_net.dart' show isWebAddress;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'clear_key.dart' show DrmObstacle, drmObstacleFor;
import 'hls_video_length.dart' show looksLikeHls;
import 'media_options.dart' show looksLikeDash;
import 'stream_resolver.dart' show headersBeside;
import 'written_uri.dart' show parseAsWritten;

/// How the stream at [uri] is delivered. The first of these to know decides:
///
/// 1. the extension: [declared] is its word, `StreamResult.mediaType`. Its
///    `progressive` decides nothing, since CloudStream writes that for every
///    link whose extension named no type;
/// 2. the ending of the path. It comes before the query, because a proxy that
///    turns DASH into HLS names both;
/// 3. a ClearKey key ([clearKey]), which comes with DASH;
/// 4. the query, where a proxy's address carries the real one;
/// 5. [contentType].
///
/// What none of them knows is progressive.
MediaType mediaTypeOf({
  String? declared,
  required Uri uri,
  String? contentType,
  bool clearKey = false,
}) {
  // Asked twice, since `inferMediaType` takes `progressive` for an answer.
  for (final word in [declared, null]) {
    final type = inferMediaType(declaredType: word, uri: uri);
    if (type != MediaType.progressive) return type;
  }
  if (clearKey || looksLikeDash(uri)) return MediaType.dash;
  if (looksLikeHls(uri)) return MediaType.hls;
  return inferMediaType(uri: uri, contentType: contentType);
}

/// What an engine opens for [stream], or null when it has no playable address.
///
/// - [headers] are `playbackHeaders(stream)`. Cookies stay among them: whether a
///   header needs the proxy is for `deliveryFor` to say. The subtitles and the
///   licence get theirs from [headersBeside].
/// - [playableUrl] is what `playableUrlFor` answered. [torrent] tells that it is
///   TorrServer's: the stream is a torrent, or a file picked out of one.
/// - [clearKeys] are the stream's, from `fetchClearKeys`.
/// - [isKnownFilm] is what [isFilmByEntry] says of the title.
/// - [windowsPaths] is `Platform.isWindows`: a drive path is a file there.
/// - [typed] is `isTypedLink`: on Windows a share on the network plays for the
///   person who typed its address, not for an extension.
/// - [ownFiles] are the paths of a copy that the app has saved itself, and of its
///   subtitles: those play from such a share, too.
/// - [interceptor] false leaves the extension's request interceptor out, for an
///   engine that plays such a link without it.
PlaybackSource? toPlaybackSource(
  StreamResult stream, {
  required Map<String, String> headers,
  required String playableUrl,
  bool torrent = false,
  Map<String, String> clearKeys = const {},
  bool? isLive,
  bool isKnownFilm = false,
  String? contentType,
  bool windowsPaths = false,
  bool typed = false,
  Set<String> ownFiles = const {},
}) {
  final uri = addressOf(
    playableUrl,
    windowsPaths: windowsPaths,
    typed: typed,
    own: ownFiles.contains(playableUrl),
  );
  if (uri == null) return null;
  final subtitles = [
    for (final file in stream.subtitles ?? const <SubtitleFile>[])
      if (addressOf(
            file.url,
            windowsPaths: windowsPaths,
            own: ownFiles.contains(file.url),
          )
          case final address?)
        if (!isSubtitlePlaylist(address))
          ExternalSubtitle(
            uri: address,
            language: file.lang,
            label: file.label,
            // A source's subtitles sit behind the same checks as its video. A
            // file on the device has no use for them.
            headers: isWebAddress(address)
                ? headersBeside(stream, address)
                : const {},
          ),
  ];
  if (torrent) return TorrentSource(uri, subtitles: subtitles);
  if (uri.isScheme('file') || uri.isScheme('content')) {
    return LocalSource(uri, subtitles: subtitles);
  }

  final drm = clearKeys.isNotEmpty
      ? DrmScheme.clearKey
      : drmObstacleFor(stream) == DrmObstacle.widevine
      ? DrmScheme.widevine
      : DrmScheme.none;
  // A link can say Widevine and name no server. A bare `com.widevine.alpha`
  // does as well.
  final licence = switch (stream.licenseUrl) {
    final address? when drm == DrmScheme.widevine => addressOf(
      address,
      windowsPaths: windowsPaths,
    ),
    _ => null,
  };
  final licenseUri = licence != null && isWebAddress(licence) ? licence : null;
  return RemoteSource(
    uri: uri,
    mediaType: mediaTypeOf(
      declared: stream.mediaType,
      uri: uri,
      contentType: contentType,
      clearKey: clearKeys.isNotEmpty,
    ),
    headers: headers,
    clearKeys: clearKeys,
    drm: drm,
    licenseUri: licenseUri,
    licenseHeaders: licenseUri == null
        ? const {}
        : headersBeside(stream, licenseUri, signIn: true),
    subtitles: subtitles,
    interceptorHandle: stream.interceptorHandle,
    isLiveHint: isLive,
    isKnownFilm: isKnownFilm,
  );
}

/// Whether the subtitle at [address] is an HLS playlist, which names a film's
/// lines in parts. No engine joins them: the app does, and gives the engine one
/// file.
bool isSubtitlePlaylist(Uri address) => looksLikeHls(address);

/// [raw] as an address, or null when it is none. Extensions hand over links and
/// bare file paths alike; a path on a drive is one with [windowsPaths]. A web
/// address keeps its escapes as they are written ([parseAsWritten]): a site that
/// signs the text of its links refuses another spelling.
///
/// A file on another machine is no address, on any platform: Windows offers
/// that machine the person's sign-in. With [windowsPaths] nothing else that can
/// lead there is one either ([_pathSchemes]), unless the person [typed] it: the
/// machine may be their own. And `//host/x.vtt` is no path, but a link that
/// lost its scheme.
///
/// The app's [own] file is one wherever it is: the person chose the folder for
/// their downloads, and it has looked there before. Nobody but the app may name
/// it so ([PlayerLaunch.isSavedCopy]).
Uri? addressOf(
  String raw, {
  required bool windowsPaths,
  bool typed = false,
  bool own = false,
}) {
  final value = raw.trim();
  if (own && windowsPaths && isShared(value)) return _sharedFile(value);
  if (value.startsWith('//')) {
    final link = parseAsWritten('https:$value');
    return link != null && isWebAddress(link) ? link : null;
  }
  final Uri? uri;
  if (value.startsWith('/') || (windowsPaths && value.startsWith(_drivePath))) {
    try {
      uri = Uri.file(value, windows: windowsPaths);
    } on ArgumentError {
      // Windows can't have such a path: `/subs/en.vtt?x=1` is what is left of a
      // link without its host.
      return null;
    } on FormatException {
      // Nor such a machine: `/\host:8443/x`.
      return null;
    }
  } else {
    uri = parseAsWritten(value);
  }
  if (uri == null || !uri.hasScheme) return null;
  if (windowsPaths && !typed && _pathSchemes.contains(uri.scheme)) return null;
  final elsewhere =
      uri.isScheme('file') &&
      (uri.host.isNotEmpty || uri.path.startsWith(_twoSlashes));
  return elsewhere ? null : uri;
}

/// Whether [path] is one of Windows' to a file on another machine,
/// `\\machine\share\film.mkv`. A long one can begin with `\\?\UNC\`, and with
/// `\\?\C:\` it is on this one.
bool isShared(String path) =>
    path.startsWith(r'\\') && !path.startsWith(_drivePath);

Uri? _sharedFile(String path) {
  try {
    final uri = Uri.file(path, windows: true);
    return uri.host.isEmpty ? null : uri;
  } on ArgumentError {
    return null; // `\\machine\a:b`: no such name can be there.
  } on FormatException {
    return null; // Nor such a machine.
  }
}

/// How long a machine has to say whether it has a file. One that is off says
/// nothing for longer than anybody waits.
const Duration _sharedAnswers = Duration(seconds: 5);

/// Whether the app's own file at [path], which [isShared], is there. Only ever
/// for such a one: to look is enough for Windows to sign in.
Future<bool> sharedFileIsThere(String path) async {
  final uri = _sharedFile(path);
  if (uri == null) return false;
  try {
    return await File(uri.toFilePath(windows: true))
        .exists()
        .timeout(_sharedAnswers, onTimeout: () => false);
  } catch (_) {
    return false;
  }
}

/// Whether paths are Windows' here.
bool get hasWindowsPaths => debugHasWindowsPaths ?? Platform.isWindows;

/// Set by a test that plays Windows.
@visibleForTesting
bool? debugHasWindowsPaths;

/// Whether [raw] names a file of this device that is no longer there.
///
/// Through [addressOf], for [raw] may be an extension's link: on Windows only
/// looking for `//host/film.mkv` offers that machine the person's sign-in.
bool savedFileIsGone(String raw, {required bool windowsPaths}) {
  final file = addressOf(raw, windowsPaths: windowsPaths);
  if (file == null || !file.isScheme('file')) return false;
  try {
    return !File.fromUri(file).existsSync();
  } catch (_) {
    // `file:///film.mkv?x=1`: no path a file can have, so nothing to play.
    return true;
  }
}

/// The schemes besides `file` whose address a player may open as a path: on
/// Windows `stream://host/share/x` can be `\\host\share\x` just as `smb:` is.
const _pathSchemes = {
  'smb',
  'any',
  'avio',
  'stream',
  'dir',
  'directory',
  'dvd',
  'dvdnav',
  'dvdread',
  'dvdsimple',
  'bluray',
  'dcp',
  'vcd',
  'svcd',
  'cdda',
  'cddasimple',
  'vdr',
};

/// How a path on a Windows drive starts: `C:\` or `C:/`, or `\\?\C:\` when it
/// is a long one.
final _drivePath = RegExp(r'(\\\\\?\\)?[a-zA-Z]:[\\/]');

/// How the path of a file on another machine starts, `\\host\share`, in a
/// [Uri]. The encoded slashes count: a path is decoded before it is opened.
final _twoSlashes = RegExp('(/|%2F|%5C){2}');
