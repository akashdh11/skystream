/// Playlists that an extension has written itself (plan 5D, R1).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_downloads/sky_downloads.dart'
    show HlsFault, HlsMaster, HlsMedia, hlsBytesMost, readHls;
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, skyHttpClient;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

/// A playlist that stands nowhere on the web. An extension has written it, and
/// our own proxy hands it out for as long as this start of the app lasts.
final class MadeUpList {
  const MadeUpList(this.text, {required this.first});

  final String text;

  /// The first address in it. It stands for the link: it says which site the
  /// film is from.
  final Uri first;

  /// Says nothing of it: it is full of addresses.
  @override
  String toString() => 'MadeUpList(hidden)';
}

/// Whether [link] is such a playlist.
bool isMadeUp(StreamResult link) => _addressOf(link) != null;

/// Where our proxy hands out the playlist of [link], or null when it isn't one.
Uri? _addressOf(StreamResult link) {
  final uri = Uri.tryParse(link.url.trim());
  if (uri == null) return null;
  final behind = LocalProxyService.unwrap(uri);
  return behind != null && behind.inline ? behind.url : null;
}

/// Reads the playlist of [link] from our own proxy. Null when it has none, or
/// one without a first address on the web.
Future<MadeUpList?> readMadeUp(
  StreamResult link, {
  Duration within = const Duration(seconds: 10),
}) async {
  final address = _addressOf(link);
  if (address == null) return null;
  final client = skyHttpClient(const SkyHttpConfig())
    ..findProxy = (_) => 'DIRECT';
  try {
    final text = await _textAt(address, client).timeout(within);
    final first = text == null ? null : _firstIn(text, address);
    return first == null ? null : MadeUpList(text!, first: first);
  } on TimeoutException {
    return null;
  } on IOException {
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<String?> _textAt(Uri address, HttpClient client) async {
  final answer = await (await client.getUrl(address)).close();
  if (answer.statusCode != HttpStatus.ok) return null;
  final bytes = BytesBuilder(copy: false);
  await for (final piece in answer) {
    bytes.add(piece);
    if (bytes.length > hlsBytesMost) return null;
  }
  return utf8.decode(bytes.takeBytes(), allowMalformed: true);
}

/// The first address that [text] names. One that needs the playlist's own to be
/// whole leads to our proxy, and nowhere.
Uri? _firstIn(String text, Uri address) {
  try {
    final first = switch (readHls(text, address)) {
      HlsMaster(:final pictures) => pictures.first.address,
      HlsMedia(:final parts) => parts.first.address,
    };
    final isOurs = first.host == address.host && first.port == address.port;
    return isOurs ? null : first;
  } on HlsFault {
    return null;
  }
}
