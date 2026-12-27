/// How a remote source is delivered.
enum MediaType { hls, dash, progressive }

/// The delivery type of [uri].
///
/// [declaredType] is what the extension said (CloudStream's `M3U8`, `DASH`,
/// `VIDEO`; or this enum's own names). It wins when it is one of those.
/// Otherwise the path's ending decides, then [contentType], then progressive.
MediaType inferMediaType({
  String? declaredType,
  required Uri uri,
  String? contentType,
}) {
  switch (declaredType?.trim().toUpperCase()) {
    case 'M3U8' || 'HLS':
      return MediaType.hls;
    case 'DASH' || 'MPD':
      return MediaType.dash;
    case 'VIDEO' || 'PROGRESSIVE':
      return MediaType.progressive;
  }
  final path = uri.path.toLowerCase();
  if (path.endsWith('.m3u8') || path.endsWith('.m3u')) return MediaType.hls;
  if (path.endsWith('.mpd')) return MediaType.dash;
  final type = contentType?.toLowerCase() ?? '';
  if (type.contains('mpegurl')) return MediaType.hls;
  if (type.contains('dash+xml')) return MediaType.dash;
  return MediaType.progressive;
}
