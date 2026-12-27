import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

/// What [link] itself says against saving it, with no site asked. Null:
/// nothing does, and the site has the next word (`TitleDownloads.check`).
///
/// [DownloadProblem.unsupported] is the only other answer, for:
///
/// - a torrent: a magnet, a `.torrent` file, or our torrent server's address;
/// - a protected link: one that says so, or has a licence server or a key;
/// - a DASH playlist. An HLS one can be saved, or its lists say why not;
/// - an address that is neither `http` nor `https`, and none at all.
///
/// An address of our own proxy is judged by the one behind it. One that an
/// earlier start of the app made leads nowhere any more: only asking finds that
/// out, so this says nothing against it.
///
/// With [hasDebrid] nothing speaks against a magnet: the person's debrid service
/// makes a file's address of it.
DownloadProblem? problemOf(StreamResult link, {bool hasDebrid = false}) {
  if (hasDebrid && isMagnet(link)) return null;
  final address = webAddressOf(link);
  if (address == null || _isTorrent(address) || _isProtected(link, address)) {
    return DownloadProblem.unsupported;
  }
  return _isDash(link, address) ? DownloadProblem.unsupported : null;
}

/// Where [link] leads, past our own proxy: null unless it is a web address.
Uri? webAddressOf(StreamResult link) {
  final uri = Uri.tryParse(link.url.trim());
  if (uri == null) return null;
  // An address the proxy holds a playlist under stays as it is: it ends in
  // `.m3u8`, and there is nothing behind it.
  final real = LocalProxyService.unwrap(uri)?.url ?? uri;
  final isWeb = real.isScheme('http') || real.isScheme('https');
  return isWeb && real.host.isNotEmpty ? real : null;
}

/// Whether [link] is a magnet: of the torrents the one kind that debrid takes.
bool isMagnet(StreamResult link) =>
    link.url.trimLeft().toLowerCase().startsWith('magnet:');

/// Whether the film of [link] is made only once somebody asks for it, as by a debrid
/// service behind an extension: the asking alone puts a torrent into the person's
/// account there. Its address names the torrent, or the service: the one that is
/// asked in the end, behind our own proxy, however it is written.
bool isMadeWhenAsked(StreamResult link) {
  final address = '${webAddressOf(link) ?? link.url}';
  // Sign by sign, and never `Uri.decodeComponent`: one that is written wrong would
  // hide all the others.
  final plain = address.replaceAllMapped(
    _written,
    (sign) => String.fromCharCode(int.parse(sign[1]!, radix: 16)),
  );
  return _madeWhenAsked.hasMatch(address) || _madeWhenAsked.hasMatch(plain);
}

/// A sign as an address can write it: "%2F".
final RegExp _written = RegExp('%([0-9a-fA-F]{2})');

final RegExp _madeWhenAsked = RegExp(
  '(?<![0-9a-z])[0-9a-f]{40}(?![0-9a-z])|/(?:resolve|playback)/|'
  'debrid|torbox|premiumize|offcloud|pikpak',
  caseSensitive: false,
);

/// Whether [link] is a torrent: a magnet, a `.torrent` file, or our torrent
/// server's address.
bool isTorrentLink(StreamResult link) {
  if (isMagnet(link)) return true;
  final address = webAddressOf(link);
  return address != null && _isTorrent(address);
}

/// Whether [address] is a torrent's file, or a file of a torrent that our
/// server hands out (`/stream?link=…&index=…&play` on this device).
bool _isTorrent(Uri address) =>
    address.path.toLowerCase().endsWith('.torrent') ||
    _isOurs(address, '/stream', 'link');

/// Whether [link] says that it is protected: it names how, or has a licence
/// server or a key. Only our own player has what opens one.
bool isProtectedLink(StreamResult link) =>
    link.drmKind != null ||
    _has(link.licenseUrl) ||
    _has(link.drmKid) ||
    _has(link.drmKey);

/// Whether [link] is one, or [address] is the one our proxy opened such a link
/// under in version 2 (`/cenc?url=…`): a stored download may still have it.
bool _isProtected(StreamResult link, Uri address) =>
    isProtectedLink(link) || _isOurs(address, '/cenc', 'url');

bool _has(String? value) => value != null && value.trim().isNotEmpty;

/// Whether [address] is [path] on this device, asked with [parameter]. The
/// query is only looked through, since taking it apart throws for a broken one.
bool _isOurs(Uri address, String path, String parameter) =>
    address.host == '127.0.0.1' &&
    address.path == path &&
    '&${address.query}'.contains('&$parameter=');

/// Whether [link], which leads to [address], is a DASH playlist, as its address
/// or its source says.
bool _isDash(StreamResult link, Uri address) =>
    link.mediaType?.trim().toLowerCase() == 'dash' ||
    address.path.toLowerCase().endsWith('.mpd');
