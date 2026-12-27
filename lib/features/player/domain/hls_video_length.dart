/// Whether [uri] names an HLS playlist, directly or through the local proxy,
/// which carries the real address in its query.
bool looksLikeHls(Uri uri) {
  final path = uri.path.toLowerCase();
  return path.endsWith('.m3u8') ||
      path.endsWith('.m3u') ||
      uri.query.toLowerCase().contains('.m3u8');
}
