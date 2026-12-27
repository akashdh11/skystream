/// What opening a link takes beside the link.
library;

/// How far behind the live edge every engine is asked to play live HLS and DASH:
/// two segments of 4 s. Closer in, a jittery link has less to go on with.
const int kLiveDelayMs = 8000;

/// Whether [uri] names a DASH manifest, directly or through the local proxy,
/// which carries the real address in its query.
bool looksLikeDash(Uri uri) {
  final path = uri.path.toLowerCase();
  return path.endsWith('.mpd') || uri.query.toLowerCase().contains('.mpd');
}
