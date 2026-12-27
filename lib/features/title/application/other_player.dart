import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;
import 'package:skystream/common/downloads/link_problem.dart'
    show isProtectedLink, isTorrentLink;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart'
    show TitleKind, titleKindOf;
import 'package:skystream/common/playback/external_call.dart'
    show ExternalVideo, headersLostBy;
import 'package:skystream/common/playback/external_players.dart'
    show ExternalStart;
import 'package:skystream/common/playback/other_player.dart'
    show OtherPlayer, OtherPlayerNote;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;
import 'package:skystream/features/title/application/provider_links.dart'
    show PickedLink;
import 'package:skystream/features/title/application/title_seasons.dart'
    show seasonNumberOf;

export 'package:skystream/common/playback/other_player.dart'
    show OtherPlayer, OtherPlayerNote, otherPlayerProvider;

/// What a play in another player asks of the page it was pressed on.
abstract interface class OtherPlayerPage {
  /// Asks the provider of [request]'s title for its links, and has the person
  /// pick one for [player] where several will do. Null: nothing more happens.
  Future<PickedLink?> pickLink(SourcesRequest request, OtherPlayer player);

  /// Says that a torrent is prepared while [work] runs, and completes with what
  /// it gives. Null once the person has given up, or the page has gone: the scope
  /// that [work] was given is cancelled then, and nothing more happens.
  Future<T?> whilePreparing<T extends Object>(
    Future<T> Function(CallScope scope) work,
  );

  /// Tells the person [note] about [player].
  void tell(OtherPlayerNote note, OtherPlayer player);
}

/// What [start]'s player is handed for [link], a link of [request], to go on
/// [at] a place. Null when it stays with the app's own player:
///
/// - a protected link, since no other app gets its key, also where it only names
///   how it is protected, and one whose requests its extension takes in hand
///   itself, as only our player lets it;
/// - a torrent, which our own server hands out only while the app runs:
///   [torrentForOther] says where it goes;
/// - what our proxy makes itself, what a plugin serves on this device, and a
///   link behind our proxy whose headers don't reach that player for certain,
///   whose site changes its cookies as it plays, or whose mirrors need cookies
///   that only they may get: the proxy alone keeps up with that. Any other goes out as the real address with its headers and with
///   the cookies the extension names: the proxy ends with the app;
/// - anything but an address on the web. An extension could name a file of this
///   device, and the player would get the right to read it.
ExternalVideo? videoForOther(
  ExternalStart start,
  SourcesRequest request,
  StreamResult link, {
  Duration? at,
}) {
  if (isProtectedLink(link) || _has(link.interceptorHandle)) return null;
  if (isTorrentLink(link)) return null;
  final text = link.url.trim();
  if (!_onTheWeb.hasMatch(text)) return null;
  var address = text;
  var headers = link.headers ?? const <String, String>{};
  final uri = Uri.tryParse(text);
  if (uri != null && _isOnThisDevice(uri)) {
    final real = LocalProxyService.unwrap(uri);
    if (real == null || real.inline || _isOnThisDevice(real.url)) return null;
    headers = {...headers, ...real.headers};
    final sent = {
      for (final MapEntry(:key, :value) in headers.entries)
        key.trim().toLowerCase(): value,
    };
    // What the proxy adds where the link says none. What nothing asked for, a
    // browser's name and the site's own address, goes to a player that is sure
    // to send it, and is no reason to keep the link from another.
    void add(String name, String? value, {required bool isAsked}) {
      if (value == null || sent.containsKey(name.toLowerCase())) return;
      if (isAsked || headersLostBy(start, {name: value}).isEmpty) {
        headers = {...headers, name: value};
      }
    }

    final referer = real.rules.referer;
    final site = '${real.url.scheme}://${real.url.host}/';
    add('Referer', referer, isAsked: referer != site);
    add('User-Agent', kDefaultBrowserUserAgent, isAsked: false);
    final cookies = sent['cookie'] ?? '';
    bool isSent(String name) =>
        _all(cookies).any((cookie) => cookie.startsWith('$name='));
    final keep = real.rules.keep;
    if (!keep.every(isSent)) return null;
    // Our proxy sends the site's other cookies to its mirrors alone, which the
    // playlist or what it lists can be on. Another player sends what it gets to
    // every address of a playlist, so it gets the named ones; where a mirror
    // needs the others, the link stays here.
    final kept = _only(keep, cookies);
    if (kept.length < _all(cookies).length &&
        real.rules.mirrorHosts.isNotEmpty) {
      return null;
    }
    headers = {
      for (final MapEntry(:key, :value) in headers.entries)
        if (key.trim().toLowerCase() != 'cookie')
          key: value
        else if (kept.isNotEmpty)
          key: kept.join('; '),
    };
    if (headersLostBy(start, headers).isNotEmpty) return null;
    address = real.url.toString();
  }
  return ExternalVideo(
    address: address,
    title: _titleOf(request),
    at: at,
    headers: headers,
  );
}

/// What another player is handed for the torrent of [request] that our own server
/// hands out at [address] (`ExternalTorrent`), to go on [at] a place.
ExternalVideo torrentForOther(
  SourcesRequest request,
  Uri address, {
  Duration? at,
}) => ExternalVideo(address: '$address', title: _titleOf(request), at: at);

/// What another player is handed for [path], a file that is saved of [request], to
/// go on [at] a place.
ExternalVideo fileForOther(
  SourcesRequest request,
  String path, {
  Duration? at,
}) => ExternalVideo(address: path, title: _titleOf(request), at: at);

/// The cookies of a request's header, each as "name=value".
List<String> _all(String cookies) => [
  for (final cookie in cookies.split(';'))
    if (cookie.trim() case final it when it.isNotEmpty) it,
];

/// Those of [cookies] whose names are among [names].
List<String> _only(List<String> names, String cookies) => [
  for (final cookie in _all(cookies))
    if (names.contains(cookie.split('=').first)) cookie,
];

bool _has(String? value) => value != null && value.trim().isNotEmpty;

final _onTheWeb = RegExp(
  r'^(https?|rtmps?|rtsp|rtp|mms|ftp)://',
  caseSensitive: false,
);

/// Whether [uri] is on this device: our proxy's, our torrent server's, or one
/// of a plugin's. It ends with the app.
bool _isOnThisDevice(Uri uri) => switch (uri.host.toLowerCase()) {
  'localhost' || '::1' || '::' || '0.0.0.0' => true,
  final host => host.startsWith('127.'),
};

/// "Glass Harbor · S1 E4". The number as it is written everywhere, for the
/// title bar of another app; an entry without one, and a Special, which is in no
/// season, is called by its name.
String _titleOf(SourcesRequest request) {
  final title = request.title.item.title.trim();
  final episode = request.episode;
  if (episode == null || titleKindOf(request.title) != TitleKind.series) {
    return title;
  }
  final season = seasonNumberOf(request.title, episode);
  final name = episode.hasNumber && season > 0
      ? 'S$season E${episode.episode}'
      : episode.name.trim();
  return [title, name].where((it) => it.isNotEmpty).join(' · ');
}
