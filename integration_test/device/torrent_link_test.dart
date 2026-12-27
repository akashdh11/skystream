/// A link to a `.torrent` on a site whose certificate the torrent server in the
/// app can't check (plan NP-05). On Android 7.0 that is every site with a
/// certificate of Let's Encrypt; here it is one that only the app was told to
/// trust, so any Android device shows it. The app fetches the file and hands it
/// over.
///
/// ```
/// flutter test integration_test/device/torrent_link_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview
/// ```
///
/// The torrent is made up: nobody has it, and the server is told to look for
/// nobody. The line `TORRENT_LINK {json}` says who asked the site for it.
// The printed line is the test's report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:skystream/core/services/torrent_service.dart';

import '../support/certificates.dart';

const _offline = <String, Object?>{
  'DisableDHT': true,
  'DisablePEX': true,
  'DisableUPNP': true,
  'RetrackersMode': 0,
};

/// One film of 64 KB in four pieces, with sums that no file has.
final List<int> _torrent = [
  ...ascii.encode(
    'd4:infod6:lengthi65536e4:name8:film.mp412:piece lengthi16384e'
    '6:pieces80:',
  ),
  ...List.filled(80, 0x61),
  ...ascii.encode('ee'),
];

/// A site that gives [_torrent] to whoever asks. No [HttpServer]: that keeps to
/// itself who has refused its certificate.
final class _Site {
  _Site._(this._sockets, this._context) {
    _sockets.listen((socket) => unawaited(_serves(socket)));
  }

  static Future<_Site> open(SecurityContext? context) async => _Site._(
    await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    context,
  );

  final ServerSocket _sockets;
  final SecurityContext? _context;

  /// How often it was asked, and how often somebody hung up on its certificate.
  int asked = 0, refused = 0;

  Uri get link => Uri(
    scheme: _context == null ? 'http' : 'https',
    host: _sockets.address.address,
    port: _sockets.port,
    path: 'film.torrent',
  );

  Future<void> _serves(Socket plain) async {
    final Socket socket;
    try {
      socket = _context == null
          ? plain
          : await SecureSocket.secureServer(plain, _context);
    } on IOException {
      refused++;
      return plain.destroy();
    }
    socket.done.ignore();
    final head = StringBuffer();
    socket.listen((some) {
      head.write(latin1.decode(some));
      if (!'$head'.endsWith('\r\n\r\n')) return;
      asked++;
      socket
        ..write('HTTP/1.1 200 OK\r\nContent-Length: ${_torrent.length}\r\n')
        ..write('Connection: close\r\n\r\n')
        ..add(_torrent);
      unawaited(socket.close());
    }, onError: (_) {});
  }

  Future<void> close() => _sockets.close();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  SecurityContext.defaultContext.setTrustedCertificatesBytes(
    utf8.encode(testAuthority),
  );
  final torrents = TorrentService();

  Future<Map<String, Object?>> settings(Map<String, Object?> body) async {
    final answer = await http.post(
      Uri.parse('${torrents.serverUrl}/settings'),
      headers: {
        'Content-Type': 'application/json',
        FlutterTorrentServer.authTokenHeader: FlutterTorrentServer().authToken!,
      },
      body: jsonEncode(body),
    );
    expect(answer.statusCode, 200);
    return answer.body.isEmpty
        ? const {}
        : jsonDecode(answer.body) as Map<String, Object?>;
  }

  testWidgets(
    'a torrent opens from a site that only the app trusts, and from none that '
    'nobody trusts',
    skip: !Platform.isAndroid,
    (_) async {
      await torrents.start();
      addTearDown(torrents.stop);
      final had = await settings(const {'action': 'get'});
      await settings({
        'action': 'set',
        'sets': {...had, ..._offline},
      });
      addTearDown(() => settings({'action': 'set', 'sets': had}));

      final said = <String, Object?>{};
      for (final certificate in [null, ...SiteCertificate.values]) {
        final site = await _Site.open(certificate?.context);
        final url = await torrents.getStreamUrl('${site.link}');
        await site.close();
        said[certificate?.name ?? 'none'] = {
          'opens': url != null,
          'asked': site.asked,
          'wasRefused': site.refused > 0,
        };
      }
      print('TORRENT_LINK ${jsonEncode(said)}');
      expect(said, {
        'none': {'opens': true, 'asked': 1, 'wasRefused': false},
        // The server first, and then the app.
        'good': {'opens': true, 'asked': 1, 'wasRefused': true},
        'expired': {'opens': false, 'asked': 0, 'wasRefused': true},
        'selfSigned': {'opens': false, 'asked': 0, 'wasRefused': true},
      });
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
