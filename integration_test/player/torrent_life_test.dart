/// TorrServer's life in the app (plan NP-05, Tasks 19 and 20). It starts with
/// the first torrent, is still there 55 s after the last one was let go, and
/// gone 10 s later. Then twenty of its lives in a row, each stopped in the
/// middle of a read: nothing crashes, its port closes each time, and the app's
/// memory stays where it was.
///
/// The torrent is the suite's own seeder's (`tool/qoe/seeder/main.go`), which
/// dials the device's port 47000:
///
///     seeder -file tool/qoe/media/prog.mp4 -torrent /tmp/prog.torrent -rate 8
///     adb forward tcp:47000 tcp:47000    (an emulator; a simulator needs none)
///     flutter test integration_test/player/torrent_life_test.dart
///         --flavor preview --dart-define=QOE_SEED_HASH=<the hash it prints>
///
/// Without the hash it does nothing. Its figures are in one line, TORRENT_LIFE.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:skystream/core/services/torrent_service.dart';

const _hash = String.fromEnvironment('QOE_SEED_HASH');
const _magnet = 'magnet:?xt=urn:btih:$_hash&dn=film.mp4';

/// Nothing of this test's torrent leaves the machine.
const _offline = <String, Object?>{
  'PeersListenPort': 47000,
  'DisableDHT': true,
  'DisablePEX': true,
  'DisableUPNP': true,
  'RetrackersMode': 0,
};

const _lives = 20;

/// How much more memory the last lives may leave than the first ones: less
/// than one cache, which a life that leaks would leave each time.
const _roomMb = 40;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final torrents = TorrentService();
  final figures = <String, Object?>{};

  Future<Map<String, Object?>> settings(Map<String, Object?> body) async {
    final answer = await http
        .post(
          Uri.parse('${torrents.serverUrl}/settings'),
          headers: {
            'Content-Type': 'application/json',
            FlutterTorrentServer.authTokenHeader:
                FlutterTorrentServer().authToken!,
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    expect(answer.statusCode, 200);
    return answer.body.isEmpty
        ? const {}
        : jsonDecode(answer.body) as Map<String, Object?>;
  }

  /// Writes [change] into the server's settings, which it keeps for its next
  /// lives, and gives what stood there before.
  Future<Map<String, Object?>> write(Map<String, Object?> change) async {
    final had = await settings(const {'action': 'get'});
    await settings({
      'action': 'set',
      'sets': {...had, ...change},
    });
    return {for (final name in change.keys) name: had[name]};
  }

  Future<bool> listens(int port) async {
    try {
      final socket = await Socket.connect(
        '127.0.0.1',
        port,
        timeout: const Duration(seconds: 1),
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  /// Opens the torrent and reads its first [megabytes]; the port it plays from.
  /// The reading goes on while [stop] runs, and has to end with it.
  Future<int> play(int megabytes, {Future<void> Function()? stop}) async {
    final url = await torrents.getStreamUrl(_magnet);
    expect(url, isNotNull, reason: 'the torrent opens: does the seeder run?');
    final client = HttpClient();
    try {
      final answer = await (await client.getUrl(Uri.parse(url!))).close();
      var read = 0;
      final enough = Completer<void>();
      final over = answer
          .listen((bytes) {
            read += bytes.length;
            if (read >= megabytes << 20 && !enough.isCompleted) {
              enough.complete();
            }
          })
          .asFuture<void>()
          .then((_) {}, onError: (Object _) {});
      await Future.any([enough.future, over]);
      expect(read, greaterThanOrEqualTo(megabytes << 20));
      if (stop != null) {
        await stop();
        await over.timeout(const Duration(seconds: 5));
        expect(read, lessThan(answer.contentLength), reason: 'it was cut');
      }
    } finally {
      client.close(force: true);
    }
    return Uri.parse(url).port;
  }

  int rssMb() => ProcessInfo.currentRss >> 20;

  group('TorrServer', skip: _hash.isEmpty ? 'no QOE_SEED_HASH' : null, () {
    late Map<String, Object?> before;

    setUpAll(() async {
      figures['rssAtLaunch'] = rssMb();
      await torrents.start();
      before = await write(_offline);
      await torrents.stop();
    });
    tearDownAll(() async {
      await torrents.start();
      await write(before);
      await torrents.stop();
      // ignore: avoid_print
      print('TORRENT_LIFE ${jsonEncode(figures)}');
    });

    testWidgets('stays a minute after the last torrent, and ends', (_) async {
      final claim = await torrents.hold('test');
      final port = await play(32);
      figures['rssPlaying'] = rssMb();
      final watch = Stopwatch()..start();
      await torrents.release(claim);
      await Future<void>.delayed(const Duration(seconds: 55) - watch.elapsed);
      expect(await listens(port), isTrue, reason: '55 s after');

      // The next torrent within the minute finds the same server, and what is
      // left of the minute doesn't end it.
      final next = await torrents.hold('test');
      expect(await play(8), port);
      await Future<void>.delayed(const Duration(seconds: 10));
      expect(await listens(port), isTrue, reason: 'held again');

      watch.reset();
      await torrents.release(next);
      await Future<void>.delayed(const Duration(seconds: 65) - watch.elapsed);
      expect(await listens(port), isFalse, reason: '65 s after');
      figures['rssAfterMinute'] = rssMb();
    }, timeout: const Timeout(Duration(minutes: 6)));

    testWidgets('leaves nothing behind, life after life', (_) async {
      final left = <int>[];
      final startMs = <int>[];
      final stopMs = <int>[];
      for (var life = 0; life < _lives; life++) {
        final watch = Stopwatch()..start();
        final port = await play(
          8,
          stop: () async {
            startMs.add(watch.elapsedMilliseconds);
            watch.reset();
            await torrents.stop();
            stopMs.add(watch.elapsedMilliseconds);
          },
        );
        expect(await listens(port), isFalse, reason: 'life $life');
        left.add(rssMb());
      }
      figures.addAll({'left': left, 'startMs': startMs, 'stopMs': stopMs});
      final first = left.sublist(2, 7).reduce(min);
      final last = left.sublist(_lives - 5).reduce(min);
      expect(last - first, lessThan(_roomMb), reason: '$left');
    }, timeout: const Timeout(Duration(minutes: 15)));
  });
}
