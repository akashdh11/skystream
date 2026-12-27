/// Who the app takes a site's word from: a certificate that nobody vouches for,
/// or one that has run out, opens nothing. That holds for each of the three that
/// ask sites for something: Dart, the player's engine and a CloudStream
/// extension. On Android 7.0 the app trusts two roots more than the system does
/// (`trustNewerRoots`, `network_security_config.xml`), and this shows that
/// nothing else gets in with them.
///
/// ```
/// python3 -m http.server 8765 --bind 127.0.0.1 \
///   --directory packages/cs3_engine/engine/test-fixtures
/// flutter test integration_test/device/site_certificate_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=CS3_TEST_EXTENSION=http://10.0.2.2:8765/SkyStreamTest.cs3
/// ```
///
/// No device trusts who signed the test's certificates, so by itself the one
/// that has run out is refused for its signer already, and a refusal looks like
/// any other broken connection. To see it refused for its date alone, give an
/// emulator with root (up to Android 13) the signer first: write
/// [testAuthority] into the system's folder of roots as `0df11324.0`. Then the
/// site with the good certificate has to open, for all three.
///
/// The line `CERTIFICATES {json}` says who opened which site.
// The printed line is the test's report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cs3_engine/cs3_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sky_net/sky_net.dart' show trustNewerRoots;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../support/certificates.dart';
import '../support/silent_wav.dart';

/// Where SkyStream's own test extension is served.
const _extension = String.fromEnvironment('CS3_TEST_EXTENSION');

/// Where a device has the signer of the good certificate, if it was given it.
const _signer = '/system/etc/security/cacerts/0df11324.0';

/// Whether somebody got the film at an address, or was refused for the site's
/// certificate. Whatever else goes wrong is thrown.
typedef _Opens = Future<bool> Function(Uri film);

void main() {
  // Frames come by themselves, as in the app: the film's surface needs them.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  trustNewerRoots();

  testWidgets(
    'a site is refused for a certificate that is nobody\'s or out of date',
    (tester) async {
      final folder = await Directory.systemTemp.createTemp('certificates_');
      addTearDown(() => folder.delete(recursive: true));
      final askers = <String, _Opens>{
        'dart': _dartOpens,
        'engine': await _engine(tester),
        if (_extension.isNotEmpty) 'extension': await _extensionIn(folder),
      };

      Future<Map<String, bool>> whoOpens(SiteCertificate? certificate) async {
        final site = await _Site.start(certificate);
        try {
          final opened = <String, bool>{};
          for (final MapEntry(key: who, value: opens) in askers.entries) {
            final before = site.requests;
            opened[who] = await opens(site.film);
            expect(
              site.requests > before,
              opened[who],
              reason: '$who: a refused site gets no request',
            );
          }
          return opened;
        } finally {
          await site.close();
        }
      }

      final opened = {
        for (final certificate in [null, ...SiteCertificate.values])
          certificate?.name ?? 'none': await whoOpens(certificate),
      };
      print('CERTIFICATES ${jsonEncode(opened)}');
      Map<String, bool> all({required bool open}) => {
        for (final who in askers.keys) who: open,
      };
      expect(opened, {
        'none': all(open: true),
        'good': all(open: File(_signer).existsSync()),
        'expired': all(open: false),
        'selfSigned': all(open: false),
      });
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// A site on this device with a minute of silence as its film.
final class _Site {
  _Site._(this._server, this._scheme) {
    // A client that refuses the certificate is an error here.
    _server.listen(_answer, onError: (_) {});
  }

  static Future<_Site> start(SiteCertificate? certificate) async {
    final here = InternetAddress.loopbackIPv4;
    return certificate == null
        ? _Site._(await HttpServer.bind(here, 0), 'http')
        : _Site._(
            await HttpServer.bindSecure(here, 0, certificate.context),
            'https',
          );
  }

  final HttpServer _server;
  final String _scheme;
  final _film = silentWav(const Duration(minutes: 1));

  /// How many requests came through.
  int requests = 0;

  Uri get film => Uri.parse('$_scheme://127.0.0.1:${_server.port}/film.wav');

  Future<void> close() => _server.close(force: true);

  void _answer(HttpRequest request) {
    requests++;
    final response = request.response
      ..headers.contentType = ContentType('audio', 'wav')
      ..contentLength = _film.length
      ..add(_film);
    // Whoever has heard enough hangs up.
    unawaited(response.close().then((_) {}, onError: (_) {}));
  }
}

Future<bool> _dartOpens(Uri film) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(film)).close();
    await response.drain<void>();
    return response.statusCode == HttpStatus.ok;
  } on HandshakeException {
    return false;
  } finally {
    client.close(force: true);
  }
}

/// The player's engine, on screen.
Future<_Opens> _engine(WidgetTester tester) async {
  final engine = SkyPlayerPlatform.create();
  addTearDown(engine.dispose);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Builder(builder: engine.buildSurface),
    ),
  );
  return (Uri film) async {
    final outcome = Completer<bool>();
    final events = engine.events.listen((event) {
      if (event is! Failed || event.recoverable || outcome.isCompleted) return;
      // The port has no word of its own for a certificate.
      event.kind == FailureKind.network && event.httpStatus == null
          ? outcome.complete(false)
          : outcome.completeError('the engine: $event');
    });
    final snapshots = engine.snapshots.listen((it) {
      if (it.clock.playing && !outcome.isCompleted) {
        outcome.complete(true);
      }
    });
    try {
      await engine.open(
        RemoteSource(uri: film, mediaType: MediaType.progressive),
        budget: BufferBudget.test,
      );
      return await outcome.future.timeout(const Duration(minutes: 1));
    } finally {
      await snapshots.cancel();
      await events.cancel();
      await engine.stop();
    }
  };
}

/// The test extension in an engine of its own, with [folder] for its files. It
/// reads an address as any extension reads its site.
Future<_Opens> _extensionIn(Directory folder) async {
  final file = File('${folder.path}/SkyStreamTest.cs3');
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(_extension))).close();
    expect(response.statusCode, HttpStatus.ok, reason: _extension);
    await response.pipe(file.openWrite());
  } finally {
    client.close();
  }
  final engine = await Cs3Client.start(dataDir: '${folder.path}/engine');
  addTearDown(engine.close);
  await engine.request('loadPlugin', {
    'path': file.path,
    'url': _extension,
  }).result;
  return (Uri film) async {
    try {
      final answer = await engine.request('loadLinks', {
        'provider': 'SkyStream Test A',
        'data': '$film#fetch',
        'timeoutMs': 30000,
      }).result;
      return ((answer! as Map<String, dynamic>)['links'] as List).isNotEmpty;
    } on Cs3EngineException catch (error) {
      if (error.type == 'javax.net.ssl.SSLHandshakeException') return false;
      rethrow;
    }
  };
}
