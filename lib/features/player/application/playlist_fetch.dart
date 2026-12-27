/// The playlist, or the DASH manifest, that an engine plays: read by the player
/// as well, for what it says and the engine doesn't.
library;

import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/source_reader.dart';

/// The text at an address, asked for with its headers; null when there is none
/// to be had.
typedef PlaylistFetch = Future<String?> Function(
  Uri url,
  Map<String, String> headers,
);

/// How the player reads a playlist. A provider, so a test can answer for the
/// server.
final playlistTextProvider = Provider<PlaylistFetch>(
  (ref) =>
      (url, headers) =>
          fetchPlaylistText(ref.read(sourceReaderProvider), url, headers),
);

/// How long a playlist may take to answer, and to go on once it has begun.
const Duration _kPlaylistTimeout = Duration(seconds: 8);

/// How much of an answer is read before deciding whether it is a playlist at
/// all, and the most of one that is read: a three-hour media playlist is
/// under 2 MB.
const int _kPlaylistHeadBytes = 64;
const int _kPlaylistMaxBytes = 4 << 20;

/// One playlist or DASH manifest, asked for with the headers its source came
/// with.
///
/// Read as it arrives, and only while it is one: an address marked adaptive
/// can answer with a film, which read as text would be held in memory
/// whole. Null for an answer that doesn't start `#EXTM3U`, `<?xml` or
/// `<MPD`, or runs past [_kPlaylistMaxBytes].
Future<String?> fetchPlaylistText(
  SourceReader reader,
  Uri url,
  Map<String, String> headers,
) async {
  final body = await reader.open(url, headers, patience: _kPlaylistTimeout);
  if (body == null) return null;
  final bytes = BytesBuilder(copy: false);
  var looked = false;
  try {
    // Leaving the loop hangs up the rest.
    await for (final chunk in body) {
      bytes.add(chunk);
      if (bytes.length > _kPlaylistMaxBytes) return null;
      if (!looked && bytes.length >= _kPlaylistHeadBytes) {
        if (!_startsAsPlaylist(bytes.toBytes())) return null;
        looked = true;
      }
    }
  } catch (_) {
    return null;
  }
  final all = bytes.takeBytes();
  return looked || _startsAsPlaylist(all)
      ? utf8.decode(all, allowMalformed: true)
      : null;
}

/// Whether [bytes] open the way an HLS playlist or a DASH manifest does,
/// past any byte order mark and blank lines.
bool _startsAsPlaylist(List<int> bytes) {
  final head = utf8
      .decode(bytes.take(_kPlaylistHeadBytes).toList(), allowMalformed: true)
      .replaceFirst('\uFEFF', '')
      .trimLeft();
  return head.startsWith('#EXTM3U') ||
      head.startsWith('<?xml') ||
      head.startsWith('<MPD');
}
